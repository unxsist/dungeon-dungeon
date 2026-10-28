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
## Material key -> [tops Buf, sides Buf] of the chunk being built.
var _bufs: Dictionary = {}
## Is there lava around the tile being emitted? (skips the per-vertex heat search)
var _hot := false
## Lava tiles within 3 of the tile being emitted (the reach of _heat from its vertices), and
## within 3 of the chunk being built.
var _lava_near: Array[Vector2i] = []
var _lava_chunk: Array[Vector2i] = []
## The local keeper's bit in grid.explored (0: no fog) and the layer as of this build.
var _fog_bit := 0
var _ex := PackedByteArray()
## Tile index -> the tile's geometry ([material key, part (0 tops, 1 sides), Buf], ...), kept
## by rebuilds (build_chunk with `cache`) until invalidate() drops it: digging out one tile
## recomputes the tiles around it, not the whole chunk.
var _cache: Dictionary = {}
## Lava tiles (index -> true) as of the last invalidate(): their heat reaches 3 tiles.
var _lava_tiles: Dictionary = {}


## The vertices of one material in a chunk, indexed. Tops and side faces go in separate Bufs:
## their normals are smoothed apart, so the top edge of a wall stays crisp.
class Buf:
	var v := PackedVector3Array()
	var c := PackedColorArray()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var idx := PackedInt32Array()

	## Append another Buf's vertices (and its indices, shifted).
	func add(o: Buf) -> void:
		var off := v.size()
		v.append_array(o.v)
		c.append_array(o.c)
		uv.append_array(o.uv)
		uv2.append_array(o.uv2)
		if off == 0:
			idx.append_array(o.idx)
		else:
			for k in o.idx:
				idx.append(k + off)

	## A SurfaceTool holding these vertices with smoothed normals and tangents.
	func tool() -> SurfaceTool:
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = v
		a[Mesh.ARRAY_COLOR] = c
		a[Mesh.ARRAY_TEX_UV] = uv
		a[Mesh.ARRAY_TEX_UV2] = uv2
		a[Mesh.ARRAY_INDEX] = idx
		var st := SurfaceTool.new()
		st.create_from_arrays(a)
		# Normals and tangents per face corner, then merge what is still identical: the outer
		# corner of a wall keeps each face's own tangent.
		st.deindex()
		st.generate_normals()
		st.generate_tangents()
		st.index()
		return st


## Stable pseudo-random value in [0, 1) for a tile.
static func tile_seed(p: Vector2i) -> float:
	var h := (p.x * 73856093) ^ (p.y * 19349663) ^ 0x5bd1e995
	h = (h ^ (h >> 13)) * 1274126177
	return float((h >> 8) & 0xffff) / 65536.0


func _init(g: Grid, faction: int) -> void:
	grid = g
	local_faction = faction
	for i in grid.kind.size():
		if grid.kind[i] == Defs.Tile.LAVA:
			_lava_tiles[i] = true


## Tile p changed: forget the cached geometry around it. Returns how far (tiles) the change
## reaches into other tiles' meshes: 1, or 3 when lava came or went (its heat glow); 0 when
## only its dig mark changed (`mark_only`: that is just the tile's own material).
func invalidate(p: Vector2i, mark_only: bool = false) -> int:
	var i := grid.idx(p)
	if mark_only:
		_cache.erase(i)
		return 0
	var lava := grid.kind[i] == Defs.Tile.LAVA
	var r := 3 if lava or _lava_tiles.has(i) else 1
	if lava:
		_lava_tiles[i] = true
	else:
		_lava_tiles.erase(i)
	if not _cache.is_empty():
		for y in range(maxi(p.y - r, 0), mini(p.y + r + 1, grid.height)):
			for x in range(maxi(p.x - r, 0), mini(p.x + r + 1, grid.width)):
				_cache.erase(y * grid.width + x)
	return r


## Forget every cached tile (e.g. the whole fog lifted).
func clear_cache() -> void:
	_cache.clear()


## Build the mesh for chunk (cx, cy). Returns [ArrayMesh, Array of material keys per surface].
## The vertex work happens once per distinct vertex (a tile top is a 5x5 grid shared by its 16
## quads); SurfaceTool does the normals and tangents in native code. With `cache`, tiles keep
## their geometry for the next rebuild (see invalidate()); the first build of a map skips that.
func build_chunk(cx: int, cy: int, cache: bool = false) -> Array:
	_bufs.clear()
	_ex = grid.explored
	_fog_bit = (1 << local_faction) if local_faction >= 0 and local_faction < Defs.MAX_FACTIONS and not _ex.is_empty() else 0
	_lava_chunk.clear()
	for ty in range(maxi(cy * CHUNK - 3, 0), mini((cy + 1) * CHUNK + 3, grid.height)):
		for tx in range(maxi(cx * CHUNK - 3, 0), mini((cx + 1) * CHUNK + 3, grid.width)):
			var i := ty * grid.width + tx
			if grid.kind[i] == Defs.Tile.LAVA and _known(i):
				_lava_chunk.append(Vector2i(tx, ty))
	for ty in range(cy * CHUNK, mini((cy + 1) * CHUNK, grid.height)):
		for tx in range(cx * CHUNK, mini((cx + 1) * CHUNK, grid.width)):
			var i := ty * grid.width + tx
			var geo: Array = _cache.get(i, []) if cache else []
			if geo.is_empty():
				geo = _emit_tile(Vector2i(tx, ty))
				if cache:
					_cache[i] = geo
			for seg: Array in geo:
				_buf(seg[0], seg[1]).add(seg[2])
	var mesh := ArrayMesh.new()
	var keys := []
	for key: String in _bufs:
		var pair: Array = _bufs[key]
		var st: SurfaceTool = null
		for b: Buf in pair:
			if b.v.is_empty():
				continue
			var bst := b.tool()
			if st:
				st.append_from(bst.commit(), 0, Transform3D.IDENTITY)
			else:
				st = bst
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


## How tile p's top undulates over _base_y(p), as in _surface_y: (noise scale, x offset,
## amplitude; 0 = flat).
func _undulation(p: Vector2i) -> Vector3:
	var i := grid.idx(p)
	if not _known(i):
		return Vector3(1.6, 70.0, FOG_NOISE_AMP)
	var k := grid.kind[i]
	if Defs.is_solid(k):
		return Vector3(2.5, 0.0, WALL_NOISE_AMP)
	if k == Defs.Tile.LAVA:
		return Vector3.ZERO
	return Vector3(4.0, 300.0, FLOOR_NOISE_AMP)


func _lava_at(i: int) -> bool:
	return grid.kind[i] == Defs.Tile.LAVA and _known(i)


## The tops (part 0) or side faces (part 1) buffer of a material.
func _buf(key: String, part: int) -> Buf:
	var pair: Array = _bufs.get(key, [])
	if pair.is_empty():
		pair = [Buf.new(), Buf.new()]
		_bufs[key] = pair
	return pair[part]


## The geometry of tile p: [material key, part (0 tops, 1 sides), Buf], ...
func _emit_tile(p: Vector2i) -> Array:
	var g := grid
	var solid := _solid_at(g.idx(p))
	var key := material_key(p)
	var ts := Defs.TILE_SIZE
	var seed_x := tile_seed(p)
	_hot = _near_lava(p)
	var nz := noise()

	# Top surface grid: (SUB + 1)^2 vertices shared by SUB^2 quads.
	var my_y := _base_y(p)
	var und := _undulation(p)
	# Fake ambient occlusion: how much higher each of the 8 neighbours stands (< 0.5: none).
	var rises := PackedFloat32Array()
	if not solid:
		rises.resize(8)
		for k in 8:
			var q := p + Grid.DIRS8[k]
			rises[k] = _base_y(q) - my_y if g.in_bounds(q) else 0.0
	var open := _outline_open(p)
	var b := Buf.new()
	var geo: Array = [[key, 0, b]]
	var first := 0
	var top := PackedVector3Array()
	top.resize((SUB + 1) * (SUB + 1))
	for z in SUB + 1:
		for x in SUB + 1:
			var wx := (p.x + float(x) / SUB) * ts
			var wz := (p.y + float(z) / SUB) * ts
			var y := my_y
			if und.z > 0.0:
				y = my_y + nz.get_noise_2d(wx * und.x + und.y, wz * und.x) * und.z
			var v := Vector3(wx, y, wz)
			top[z * (SUB + 1) + x] = v
			var o := 1.0 if solid else _floor_ao(p, v, rises)
			b.v.append(v)
			b.c.append(Color(o, o, o, _heat(v) if _hot else 0.0))
			b.uv.append(Vector2(v.x / ts, v.z / ts))
			b.uv2.append(Vector2(seed_x, _outline_at(p, v, open)))
	for z in SUB:
		for x in SUB:
			var i := first + z * (SUB + 1) + x
			b.idx.append(i)
			b.idx.append(i + 1)
			b.idx.append(i + SUB + 2)
			b.idx.append(i)
			b.idx.append(i + SUB + 2)
			b.idx.append(i + SUB + 1)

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
		var q_y := 0.0 if outside else _base_y(q)
		var q_und := Vector3.ZERO if outside else _undulation(q)
		for v in edge:
			var by := SKIRT_Y
			if not outside:
				by = q_y
				if q_und.z > 0.0:
					by = q_y + nz.get_noise_2d(v.x * q_und.x + q_und.y, v.z * q_und.x) * q_und.z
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
		var wobble_start := solid and _face_continues(p, d, Grid.DIRS4[(di + 3) % 4])
		var wobble_end := solid and _face_continues(p, d, Grid.DIRS4[(di + 1) % 4])
		var sb := Buf.new()
		_side(sb, edge, bottom, Vector3(d.x, 0, d.y), solid, wobble_start, wobble_end, seed_x)
		geo.append([side_key, 1, sb])
	return geo


## Edge vertices of the top grid in direction index di, ordered along the edge.
func _edge(top: PackedVector3Array, di: int) -> Array[Vector3]:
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


func _side(b: Buf, edge: Array[Vector3], bottom: Array[Vector3], normal: Vector3,
		wobble: bool, wobble_start: bool, wobble_end: bool, seed_x: float) -> void:
	var ts := Defs.TILE_SIZE
	var along_x := absf(normal.x) <= 0.5  # the texture runs along x on faces towards z
	var first := b.v.size()
	var grid_v := PackedVector3Array()
	for r in ROWS + 1:
		var f := float(r) / ROWS
		var ao := _side_ao(f)
		var band := Vector2(seed_x, SIDE_BASE + f)
		for j in SUB + 1:
			var v := edge[j].lerp(bottom[j], f)
			if wobble and r > 0 and r < ROWS:
				var allow := (j > 0 or wobble_start) and (j < SUB or wobble_end)
				if allow:
					var nv := noise().get_noise_3d(v.x * 1.7, v.y * 1.7, v.z * 1.7)
					v += normal * (nv * FACE_WOBBLE + FACE_WOBBLE * 0.5) * sin(PI * f)
			grid_v.append(v)
			b.v.append(v)
			b.c.append(Color(ao, ao, ao, _heat(v) if _hot else 0.0))
			b.uv.append(Vector2((v.x if along_x else v.z) / ts, -v.y / ts))
			b.uv2.append(band)
	for r in ROWS:
		for j in SUB:
			var i := r * (SUB + 1) + j
			var a := grid_v[i]
			var k := first + i
			# Wind each quad to face outwards.
			if (grid_v[i + SUB + 1] - a).cross(grid_v[i + 1] - a).dot(normal) < 0.0:
				b.idx.append_array(PackedInt32Array([k, k + SUB + 1, k + SUB + 2, k, k + SUB + 2, k + 1]))
			else:
				b.idx.append_array(PackedInt32Array([k, k + 1, k + SUB + 2, k, k + SUB + 2, k + SUB + 1]))


## The directions (Grid.DIRS8) across the tile's outline, for _outline_at (see the class doc).
## Rooms: neighbours outside the room. Claimed floor: walkable neighbours that are not ours.
## Walls: open (non-solid) or lower neighbours. Uncharted: explored neighbours.
func _outline_open(p: Vector2i) -> Array[Vector2i]:
	var open: Array[Vector2i] = []
	var i := grid.idx(p)
	var room := grid.room[i]
	var fog := not _known(i)
	var solid := _solid_at(i)
	var is_room := not fog and room != Defs.Room.NONE and room != Defs.Room.HEART
	var claimed := not solid and not is_room and grid.owner[i] > 0
	if not (is_room or claimed or solid):
		return open
	var my_y := _base_y(p)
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
	return open


## Distance (world units) from top vertex v of tile p to its outline (9 = none nearby).
func _outline_at(p: Vector2i, v: Vector3, open: Array[Vector2i]) -> float:
	if open.is_empty():
		return 9.0
	var ts := Defs.TILE_SIZE
	var lx := v.x / ts - p.x
	var lz := v.z / ts - p.y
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
	return dist


## Any lava in the 5x5 block around p? Also notes the lava within 3 tiles for _heat.
func _near_lava(p: Vector2i) -> bool:
	_lava_near.clear()
	var hot := false
	for q: Vector2i in _lava_chunk:
		var dx := absi(q.x - p.x)
		var dy := absi(q.y - p.y)
		if dx <= 3 and dy <= 3:
			_lava_near.append(q)
			if dx <= 2 and dy <= 2:
				hot = true
	return hot


## Lava heat at a world position: 1 on or touching lava, fading out over HEAT_REACH tiles.
## Depends only on the position, so vertices shared between tiles agree. Looks at the lava in
## the 5x5 tiles around the position, from _lava_near (every vertex of the tile being emitted
## lies within one tile of it, wobble included).
func _heat(v: Vector3) -> float:
	var ts := Defs.TILE_SIZE
	var fx := v.x / ts
	var fz := v.z / ts
	var cx := floori(fx)
	var cz := floori(fz)
	var best := 9.0
	for q: Vector2i in _lava_near:
		if absi(q.x - cx) > 2 or absi(q.y - cz) > 2:
			continue
		var ex := maxf(maxf(q.x - fx, fx - q.x - 1.0), 0.0)
		var ez := maxf(maxf(q.y - fz, fz - q.y - 1.0), 0.0)
		best = minf(best, sqrt(ex * ex + ez * ez))
	return clampf(1.0 - best / HEAT_REACH, 0.0, 1.0)


## Darken side faces towards their base.
func _side_ao(f: float) -> float:
	return 1.0 - 0.45 * f * f


## Fake ambient occlusion on floors near walls and higher ground. rises: how much higher each
## Grid.DIRS8 neighbour stands than p (from _emit_tile).
func _floor_ao(p: Vector2i, v: Vector3, rises: PackedFloat32Array) -> float:
	var ts := Defs.TILE_SIZE
	var occ := 0.0
	for k in 8:
		var rise := rises[k]
		if rise < 0.5:
			continue
		var q := p + Grid.DIRS8[k]
		# Distance (in tiles) from the vertex to tile q's rectangle.
		var lx := v.x / ts - q.x
		var lz := v.z / ts - q.y
		var dx := maxf(maxf(-lx, lx - 1.0), 0.0)
		var dz := maxf(maxf(-lz, lz - 1.0), 0.0)
		var dist := sqrt(dx * dx + dz * dz)
		occ = maxf(occ, (1.0 - clampf(dist / 0.55, 0.0, 1.0)) * clampf(rise / 2.0, 0.4, 1.0))
	return 1.0 - 0.5 * occ
