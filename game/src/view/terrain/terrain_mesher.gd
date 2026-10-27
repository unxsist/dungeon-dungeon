class_name TerrainMesher
extends RefCounted
## Builds terrain chunk meshes from the grid, with elevation.
##
## Every vertex height comes from surface_y(), which only depends on the tile and
## the world position. Shared edges between tiles therefore always match, and
## side faces (walls, cliffs, lava banks) close gaps exactly.
##
## Vertex data read by the terrain shaders:
##   COLOR.rgb  baked ambient occlusion
##   COLOR.a    lava heat (1 = touching lava, 0 = more than ~1 tile away)
##   UV2.x      per-tile random seed in [0, 1)
##   UV2.y      tops: distance (world units) to the tile's outline: the room outline for room
##              tiles, the territory outline for claimed floor, the open edge for walls
##              (9 = far away). Side faces: 10 + height fraction (0 at the top, 1 at the bottom).
##
## Fog of war: tiles the local keeper has not explored (grid.explored) are built as "uncharted"
## blocks, a little higher than a wall, whatever they really are (material "fog"); their outline
## distance runs to the explored tiles next to them, for the shader's torn-paper edge.

const CHUNK := 8
const SUB := 4          ## Subdivisions per tile edge
const ROWS := 3         ## Vertical subdivisions of side faces
const WALL_NOISE_AMP := 0.3
const FLOOR_NOISE_AMP := 0.08
const FACE_WOBBLE := 0.22
const LAVA_DEPTH := 0.75
## Map edge walls drop down to this height (the surrounding skirt plane sits there).
const SKIRT_Y := 2.2
const SIDE_BASE := 10.0
## How far (in tiles) lava heat reaches.
const HEAT_REACH := 1.1
## Uncharted blocks stand this much higher than a wall, with a gentler wobble.
const FOG_LIFT := 0.35
const FOG_NOISE_AMP := 0.18

const UP := Vector3.UP

static var _noise: FastNoiseLite


static func noise() -> FastNoiseLite:
	if not _noise:
		_noise = FastNoiseLite.new()
		_noise.seed = 1337
		_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		_noise.frequency = 0.12
	return _noise


## Height a creature stands at on tile p.
static func stand_y(g: Grid, p: Vector2i) -> float:
	return g.elev[g.idx(p)] * Defs.LEVEL_HEIGHT


## Flat height of a tile's top surface (no detail noise).
static func base_y(g: Grid, p: Vector2i) -> float:
	var i := g.idx(p)
	var y := g.elev[i] * Defs.LEVEL_HEIGHT
	var k := g.kind[i]
	if Defs.is_solid(k):
		return y + Defs.WALL_HEIGHT
	if k == Defs.Tile.LAVA:
		return y - LAVA_DEPTH
	return y


## Detailed surface height of tile p at world position (wx, wz).
static func surface_y(g: Grid, p: Vector2i, wx: float, wz: float) -> float:
	var k := g.kind[g.idx(p)]
	var y := base_y(g, p)
	if Defs.is_solid(k):
		return y + noise().get_noise_2d(wx * 2.5, wz * 2.5) * WALL_NOISE_AMP
	if k == Defs.Tile.LAVA:
		return y
	return y + noise().get_noise_2d(wx * 4.0 + 300.0, wz * 4.0) * FLOOR_NOISE_AMP


## A point on the face of wall p towards direction index di (Grid.DIRS4), `f` of the way
## down (0 = top, a multiple of 1/ROWS lands on a mesh vertex), at the middle of the edge.
## Matches the wobble applied in _side(), so decoration sits flush on the wall.
static func face_point(g: Grid, p: Vector2i, di: int, f: float) -> Vector3:
	var d := Grid.DIRS4[di]
	var ts := Defs.TILE_SIZE
	var c := (Vector2(p) + Vector2(0.5, 0.5) + Vector2(d) * 0.5) * ts
	var top := surface_y(g, p, c.x, c.y)
	var q := p + d
	var bottom := SKIRT_Y if not g.in_bounds(q) else surface_y(g, q, c.x, c.y)
	var v := Vector3(c.x, lerpf(top, bottom, f), c.y)
	var nv := noise().get_noise_3d(v.x * 1.7, v.y * 1.7, v.z * 1.7)
	return v + Vector3(d.x, 0, d.y) * (nv * FACE_WOBBLE + FACE_WOBBLE * 0.5) * sin(PI * f)


static func tile_center(g: Grid, p: Vector2i) -> Vector3:
	return Vector3((p.x + 0.5) * Defs.TILE_SIZE, stand_y(g, p), (p.y + 0.5) * Defs.TILE_SIZE)


var grid: Grid
var local_faction := Defs.NO_FACTION
var _tools: Dictionary = {}
## Is there lava around the tile being emitted? (skips the per-vertex heat search)
var _hot := false
## The local keeper's bit in grid.explored (0: no fog) and the layer as of this build.
var _fog_bit := 0
var _ex := PackedByteArray()


## Stable pseudo-random value in [0, 1) for a tile.
static func tile_seed(p: Vector2i) -> float:
	var h := (p.x * 73856093) ^ (p.y * 19349663) ^ 0x5bd1e995
	h = (h ^ (h >> 13)) * 1274126177
	return float((h >> 8) & 0xffff) / 65536.0


func _init(g: Grid, faction: int) -> void:
	grid = g
	local_faction = faction


## Build the mesh for chunk (cx, cy). Returns [ArrayMesh, Array of material keys per surface].
func build_chunk(cx: int, cy: int) -> Array:
	_tools.clear()
	_ex = grid.explored
	_fog_bit = (1 << local_faction) if local_faction >= 0 and local_faction < Defs.MAX_FACTIONS and not _ex.is_empty() else 0
	for ty in range(cy * CHUNK, mini((cy + 1) * CHUNK, grid.height)):
		for tx in range(cx * CHUNK, mini((cx + 1) * CHUNK, grid.width)):
			_emit_tile(Vector2i(tx, ty))
	var mesh := ArrayMesh.new()
	var keys := []
	for key in _tools:
		var st: SurfaceTool = _tools[key]
		st.generate_normals()
		st.generate_tangents()
		st.commit(mesh)
		keys.append(key)
	return [mesh, keys]


func material_key(p: Vector2i) -> String:
	var i := grid.idx(p)
	var o := grid.owner[i] - 1
	if not _known(i):
		return "fog_marked" if _marked(i) else "fog"
	match grid.kind[i]:
		Defs.Tile.GEM:
			return "gem_marked" if _marked(i) else "gem"
		Defs.Tile.ROCK:
			return "rock"
		Defs.Tile.EARTH:
			if _marked(i):
				return "earth_marked"
			return "earth" if o < 0 else "reinforced_%d" % o
		Defs.Tile.GOLD:
			return "gold_marked" if _marked(i) else "gold"
		Defs.Tile.LAVA:
			return "lava"
		Defs.Tile.PORTAL:
			return "portal" if o < 0 else "portal_%d" % o
		_:
			var room := grid.room[i]
			if room != Defs.Room.NONE and room != Defs.Room.HEART:
				return ("ruin_%d" if o < 0 else "room_%d") % room  # ruin: an abandoned office (Explore)
			return "floor" if o < 0 else "claimed_%d" % o


func _marked(i: int) -> bool:
	return local_faction >= 0 and (grid.marks[i] & (1 << local_faction)) != 0


# --- Fog of war: what the local keeper knows about a tile ---

func _known(i: int) -> bool:
	return _fog_bit == 0 or (_ex[i] & _fog_bit) != 0


## Solid as far as the mesh goes: walls, and every uncharted tile.
func _solid_at(i: int) -> bool:
	return Defs.is_solid(grid.kind[i]) or not _known(i)


func _base_y(p: Vector2i) -> float:
	var i := grid.idx(p)
	if not _known(i):
		return grid.elev[i] * Defs.LEVEL_HEIGHT + Defs.WALL_HEIGHT + FOG_LIFT
	return base_y(grid, p)


func _surface_y(p: Vector2i, wx: float, wz: float) -> float:
	if not _known(grid.idx(p)):
		return _base_y(p) + noise().get_noise_2d(wx * 1.6 + 70.0, wz * 1.6) * FOG_NOISE_AMP
	return surface_y(grid, p, wx, wz)


func _lava_at(i: int) -> bool:
	return grid.kind[i] == Defs.Tile.LAVA and _known(i)


func _tool(key: String) -> SurfaceTool:
	var st: SurfaceTool = _tools.get(key)
	if not st:
		st = SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_tools[key] = st
	return st


func _emit_tile(p: Vector2i) -> void:
	var g := grid
	var solid := _solid_at(g.idx(p))
	var key := material_key(p)
	var ts := Defs.TILE_SIZE
	var seed_uv := Vector2(tile_seed(p), 0.0)
	_hot = _near_lava(p)

	# Top surface grid
	var top: Array[Vector3] = []
	top.resize((SUB + 1) * (SUB + 1))
	for z in SUB + 1:
		for x in SUB + 1:
			var wx := (p.x + float(x) / SUB) * ts
			var wz := (p.y + float(z) / SUB) * ts
			top[z * (SUB + 1) + x] = Vector3(wx, _surface_y(p, wx, wz), wz)
	var ao := PackedFloat32Array()
	ao.resize(top.size())
	for i in top.size():
		ao[i] = 1.0 if solid else _floor_ao(p, top[i])
	var border := _outline_distance(p, top)
	var st := _tool(key)
	st.set_smooth_group(0)
	for z in SUB:
		for x in SUB:
			var i := z * (SUB + 1) + x
			var j := [i, i + 1, i + SUB + 2, i + SUB + 1]
			_quad(st, top[j[0]], top[j[1]], top[j[2]], top[j[3]], UP, seed_uv, true,
				[ao[j[0]], ao[j[1]], ao[j[2]], ao[j[3]]],
				[border[j[0]], border[j[1]], border[j[2]], border[j[3]]])

	# Side faces towards lower neighbours
	for di in 4:
		var d := Grid.DIRS4[di]
		var q := p + d
		var outside := not g.in_bounds(q)
		var qk := Defs.Tile.ROCK if outside else g.kind[g.idx(q)]
		var q_solid := outside or _solid_at(g.idx(q))
		if not solid and q_solid:
			continue  # the wall renders its own face
		var edge := _edge(top, di)
		var bottom: Array[Vector3] = []
		var visible := false
		for v in edge:
			var by := SKIRT_Y if outside else _surface_y(q, v.x, v.z)
			bottom.append(Vector3(v.x, by, v.z))
			if v.y - by > 0.02:
				visible = true
		if not visible:
			continue
		var side_key := key
		if not solid:
			side_key = "bank" if qk == Defs.Tile.LAVA and _known(g.idx(q)) else "cliff"
		elif outside:
			side_key = "rock"
		var sst := _tool(side_key)
		sst.set_smooth_group(1)
		var wobble_start := solid and _face_continues(p, d, Grid.DIRS4[(di + 3) % 4])
		var wobble_end := solid and _face_continues(p, d, Grid.DIRS4[(di + 1) % 4])
		_side(sst, edge, bottom, Vector3(d.x, 0, d.y), solid, wobble_start, wobble_end, seed_uv)


## Edge vertices of the top grid in direction index di, ordered along the edge.
func _edge(top: Array[Vector3], di: int) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for j in SUB + 1:
		match di:
			0: out.append(top[j])                              # north, x increasing
			1: out.append(top[j * (SUB + 1) + SUB])            # east, z increasing
			2: out.append(top[SUB * (SUB + 1) + (SUB - j)])    # south, x decreasing
			3: out.append(top[(SUB - j) * (SUB + 1)])          # west, z decreasing
	return out


## Does the wall face of p in direction d continue into the tile at p + along?
func _face_continues(p: Vector2i, d: Vector2i, along: Vector2i) -> bool:
	var n := p + along
	if not grid.in_bounds(n) or not grid.in_bounds(n + d):
		return false
	return _solid_at(grid.idx(n)) and not _solid_at(grid.idx(n + d)) \
		and grid.elev[grid.idx(n)] == grid.elev[grid.idx(p)] and _known(grid.idx(n)) == _known(grid.idx(p))


func _side(st: SurfaceTool, edge: Array[Vector3], bottom: Array[Vector3], normal: Vector3,
		wobble: bool, wobble_start: bool, wobble_end: bool, seed_uv: Vector2) -> void:
	var grid_v: Array[Vector3] = []
	for r in ROWS + 1:
		var f := float(r) / ROWS
		for j in SUB + 1:
			var v := edge[j].lerp(bottom[j], f)
			if wobble and r > 0 and r < ROWS:
				var allow := (j > 0 or wobble_start) and (j < SUB or wobble_end)
				if allow:
					var nv := noise().get_noise_3d(v.x * 1.7, v.y * 1.7, v.z * 1.7)
					v += normal * (nv * FACE_WOBBLE + FACE_WOBBLE * 0.5) * sin(PI * f)
			grid_v.append(v)
	for r in ROWS:
		var f0 := float(r) / ROWS
		var f1 := float(r + 1) / ROWS
		var a0 := _side_ao(f0)
		var a1 := _side_ao(f1)
		var b0 := SIDE_BASE + f0
		var b1 := SIDE_BASE + f1
		for j in SUB:
			var i := r * (SUB + 1) + j
			_quad(st, grid_v[i], grid_v[i + 1], grid_v[i + SUB + 2], grid_v[i + SUB + 1], normal, seed_uv, false,
				[a0, a0, a1, a1], [b0, b0, b1, b1])


## Distance (world units) from each top vertex to the tile's outline (see the class doc).
## Rooms: neighbours outside the room. Claimed floor: walkable neighbours that are not ours.
## Walls: open (non-solid) or lower neighbours. 9 = no outline nearby.
func _outline_distance(p: Vector2i, top: Array[Vector3]) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(top.size())
	out.fill(9.0)
	var i := grid.idx(p)
	var room := grid.room[i]
	var fog := not _known(i)
	var solid := _solid_at(i)
	var is_room := not fog and room != Defs.Room.NONE and room != Defs.Room.HEART
	var claimed := not solid and not is_room and grid.owner[i] > 0
	if not (is_room or claimed or solid):
		return out
	var my_y := _base_y(p)
	var open := []  # directions whose neighbour is across the outline
	for d in Grid.DIRS8:
		var q := p + d
		if not grid.in_bounds(q):
			if is_room:
				open.append(d)
			continue
		var qi := grid.idx(q)
		var qk := grid.kind[qi]
		if fog:
			# Uncharted: the torn edge runs along every explored neighbour.
			if _known(qi):
				open.append(d)
		elif is_room:
			if grid.room[qi] != room or grid.owner[qi] != grid.owner[i]:
				open.append(d)
		elif claimed:
			if not _solid_at(qi) and qk != Defs.Tile.LAVA and qk != Defs.Tile.HEART \
					and grid.owner[qi] != grid.owner[i]:
				open.append(d)
		elif not _solid_at(qi) or _base_y(q) < my_y - 0.5:
			open.append(d)
	if open.is_empty():
		return out
	var ts := Defs.TILE_SIZE
	for v in top.size():
		var lx := top[v].x / ts - p.x
		var lz := top[v].z / ts - p.y
		var dist := 9.0
		for d: Vector2i in open:
			var dx := 0.0
			var dz := 0.0
			if d.x != 0:
				dx = (lx if d.x < 0 else 1.0 - lx)
			if d.y != 0:
				dz = (lz if d.y < 0 else 1.0 - lz)
			var e := maxf(dx, dz) if (d.x != 0 and d.y != 0) else (dx if d.x != 0 else dz)
			dist = minf(dist, e * ts)
		out[v] = dist
	return out


## Any lava in the 5x5 block around p? (the reach of _heat from p's vertices)
func _near_lava(p: Vector2i) -> bool:
	for dy in range(-2, 3):
		for dx in range(-2, 3):
			var q := p + Vector2i(dx, dy)
			if grid.in_bounds(q) and _lava_at(grid.idx(q)):
				return true
	return false


## Lava heat at a world position: 1 on or touching lava, fading out over HEAT_REACH tiles.
## Depends only on the position, so vertices shared between tiles agree.
func _heat(v: Vector3) -> float:
	var ts := Defs.TILE_SIZE
	var fx := v.x / ts
	var fz := v.z / ts
	var c := Vector2i(floori(fx), floori(fz))
	var best := 9.0
	for dy in range(-2, 3):
		for dx in range(-2, 3):
			var q := c + Vector2i(dx, dy)
			if not grid.in_bounds(q) or not _lava_at(grid.idx(q)):
				continue
			var ex := maxf(maxf(q.x - fx, fx - q.x - 1.0), 0.0)
			var ez := maxf(maxf(q.y - fz, fz - q.y - 1.0), 0.0)
			best = minf(best, sqrt(ex * ex + ez * ez))
	return clampf(1.0 - best / HEAT_REACH, 0.0, 1.0)


## Add a quad (a, b, c, d in loop order), flipping winding to face `facing`.
## ao holds one occlusion factor per corner; border the UV2.y value per corner.
func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, facing: Vector3,
		seed_uv: Vector2, is_top: bool, ao: Array, border: Array = [9.0, 9.0, 9.0, 9.0]) -> void:
	var vs := [a, b, c, d]
	var order := [0, 1, 2, 0, 2, 3]
	if (d - a).cross(b - a).dot(facing) < 0.0:
		order = [0, 3, 2, 0, 2, 1]
	for k in order:
		var v: Vector3 = vs[k]
		var o: float = ao[k]
		st.set_color(Color(o, o, o, _heat(v) if _hot else 0.0))
		st.set_uv(_uv(v, facing, is_top))
		st.set_uv2(Vector2(seed_uv.x, border[k]))
		st.add_vertex(v)


## Darken side faces towards their base.
func _side_ao(f: float) -> float:
	return 1.0 - 0.45 * f * f


## Fake ambient occlusion on floors near walls and higher ground.
func _floor_ao(p: Vector2i, v: Vector3) -> float:
	var ts := Defs.TILE_SIZE
	var my_y := _base_y(p)
	var occ := 0.0
	for d in Grid.DIRS8:
		var q := p + d
		if not grid.in_bounds(q):
			continue
		var rise := _base_y(q) - my_y
		if rise < 0.5:
			continue
		# Distance (in tiles) from the vertex to tile q's rectangle.
		var lx := v.x / ts - q.x
		var lz := v.z / ts - q.y
		var dx := maxf(maxf(-lx, lx - 1.0), 0.0)
		var dz := maxf(maxf(-lz, lz - 1.0), 0.0)
		var dist := sqrt(dx * dx + dz * dz)
		occ = maxf(occ, (1.0 - clampf(dist / 0.55, 0.0, 1.0)) * clampf(rise / 2.0, 0.4, 1.0))
	return 1.0 - 0.5 * occ


func _uv(v: Vector3, facing: Vector3, is_top: bool) -> Vector2:
	var ts := Defs.TILE_SIZE
	if is_top:
		return Vector2(v.x / ts, v.z / ts)
	if absf(facing.x) > 0.5:
		return Vector2(v.z / ts, -v.y / ts)
	return Vector2(v.x / ts, -v.y / ts)
