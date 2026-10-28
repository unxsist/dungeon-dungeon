class_name TerrainView
extends Node3D
## Renders the grid as chunked meshes and rebuilds dirty chunks incrementally.

## Dirty chunks rebuild nearest the camera first, within this much time a frame (at least one).
const REBUILD_BUDGET_MS := 5.0
## Dirty chunks out of the camera's reach rebuild one per this many seconds.
const FAR_EVERY := 0.2
var _far_t := 0.0
## While the map is still filling in after setup(), a frame may spend this much.
const FILL_BUDGET_MS := 12.0
## setup() builds the chunks this close (in chunks) to the starting view at once; the rest of
## the map streams in over the next frames, nearest first (no freeze on loading or joining).
const SETUP_RADIUS := 2
const MAX_LAVA_LIGHTS := 24
const SKIRT_MARGIN := 80.0

var grid: Grid
var local_faction := Defs.NO_FACTION
var factions: Array[Faction] = []

var _materials: Dictionary = {}
## Vector2i chunk -> MeshInstance3D
var _chunks: Dictionary = {}
var _dirty: Dictionary = {}
var _mesher: TerrainMesher
var _lava_lights: Array[OmniLight3D] = []
var _skirt: MeshInstance3D
var wall_deco: WallDeco
## Points of interest, "?" marks over uncharted ones, and the fog's reveal flutter (Explore).
var pois: PoiView
var client: Client
var _lava_dirty := false
var _lava_t := 0.0
## Tile heights as the meshes have them (uncharted tiles change nothing else; see mark_dirty).
var _fog_elev := PackedByteArray()


## focus: the tile the camera starts on (-1: the whole map at once).
func setup(g: Grid, faction: int, faction_list: Array[Faction], focus: Vector2i = Vector2i(-1, -1)) -> void:
	grid = g
	local_faction = faction
	factions = faction_list
	_mesher = TerrainMesher.new(grid, local_faction)
	_build_materials()
	for c in _chunks.values():
		c.queue_free()
	_chunks.clear()
	_dirty.clear()
	var cw := ceili(float(grid.width) / TerrainMesher.CHUNK)
	var chh := ceili(float(grid.height) / TerrainMesher.CHUNK)
	_fog_elev = grid.elev.duplicate()
	var at := focus / TerrainMesher.CHUNK
	for cy in chh:
		for cx in cw:
			var key := Vector2i(cx, cy)
			if focus.x < 0 or (absi(cx - at.x) <= SETUP_RADIUS and absi(cy - at.y) <= SETUP_RADIUS):
				_rebuild(key)
			else:
				_dirty[key] = true
	_place_lava_lights()
	_build_skirt()
	if not wall_deco:
		wall_deco = WallDeco.new()
		wall_deco.name = "WallDeco"
		add_child(wall_deco)
	wall_deco.fog_bit = (1 << local_faction) if local_faction >= 0 and local_faction < Defs.MAX_FACTIONS else 0
	wall_deco.setup(grid, factions)
	if not pois:
		pois = PoiView.new()
		pois.name = "Pois"
		add_child(pois)


## Follow the client's events for the fog of war (WorldView calls this after setup).
func bind_client(c: Client) -> void:
	client = c
	if not client.events_applied.is_connected(_on_events):
		client.events_applied.connect(_on_events)
	pois.setup(client, self)


func _on_events(events: Array) -> void:
	for ev: Dictionary in events:
		if ev["t"] == GameState.Ev.REVEAL:
			on_reveal(ev)


## Tiles were explored: rebuild their chunks (the fog lifts there).
func on_reveal(ev: Dictionary) -> void:
	var f: int = ev["f"]
	if f < 0:
		_mesher.clear_cache()
		for key: Vector2i in _chunks:
			_dirty[key] = true
		_lava_dirty = true
		if wall_deco:
			wall_deco.mark_dirty()
		if pois:
			pois.refresh_all()
		return
	if f != local_faction:
		return
	var tiles: PackedInt32Array = ev["i"]
	for i in tiles:
		var p := grid.pos(i)
		mark_dirty(p)
		if grid.kind[i] == Defs.Tile.LAVA:
			_lava_dirty = true
	if pois:
		pois.on_revealed(tiles)


## Is tile index i explored by the local keeper (always without fog)?
func known(i: int) -> bool:
	var ex := grid.explored
	return ex.is_empty() or local_faction < 0 or local_faction >= Defs.MAX_FACTIONS or (ex[i] & (1 << local_faction)) != 0


## Tile p changed: mark the chunks whose meshes it reaches dirty (its own, and neighbouring
## chunks when p is near an edge). mark_only: only its dig mark changed (its own chunk).
func mark_dirty(p: Vector2i, mark_only: bool = false) -> void:
	var c := TerrainMesher.CHUNK
	# Uncharted ground is drawn as a fog block whatever it really is: a rival digging or claiming
	# out there changes no mesh (until the tile is revealed, which marks it again). Only a
	# changed height would show.
	if not mark_only and not known(grid.idx(p)) and _fog_elev.size() == grid.elev.size() \
			and _fog_elev[grid.idx(p)] == grid.elev[grid.idx(p)]:
		return
	if _fog_elev.size() == grid.elev.size():
		_fog_elev[grid.idx(p)] = grid.elev[grid.idx(p)]
	var r := _mesher.invalidate(p, mark_only)
	var lo := Vector2i(maxi(p.x - r, 0), maxi(p.y - r, 0)) / c
	var hi := Vector2i(mini(p.x + r, grid.width - 1), mini(p.y + r, grid.height - 1)) / c
	for cy in range(lo.y, hi.y + 1):
		for cx in range(lo.x, hi.x + 1):
			_dirty[Vector2i(cx, cy)] = true
	if wall_deco and not mark_only:
		wall_deco.mark_dirty(p)


func _process(_delta: float) -> void:
	_lava_t -= _delta
	if _lava_dirty and _lava_t <= 0.0:
		_lava_dirty = false
		_lava_t = 1.0
		_place_lava_lights()
	if _dirty.is_empty():
		return
	# Nearest the camera's focus first, until the frame's budget is spent.
	var keys: Array = _dirty.keys()
	var at := _focus_chunk()
	keys.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return (a - at).length_squared() < (b - at).length_squared())
	var filling := pending_fill() > 0
	var budget := (FILL_BUDGET_MS if filling else REBUILD_BUDGET_MS) * 1000.0
	var reach := _view_reach()
	_far_t -= _delta
	var t0 := Time.get_ticks_usec()
	for key: Vector2i in keys:
		# Out of sight (a rival digging across the map): a few a second will do.
		var far := not filling and maxi(absi(key.x - at.x), absi(key.y - at.y)) > reach
		if far:
			if _far_t > 0.0:
				break
			_far_t = FAR_EVERY
		_dirty.erase(key)
		# (The first build of a chunk keeps no tile cache: most chunks never change again.)
		_rebuild(key, _chunks.has(key))
		if Time.get_ticks_usec() - t0 > budget:
			break


## Chunks of the map not built yet (setup() streams them in).
func pending_fill() -> int:
	var cw := ceili(float(grid.width) / TerrainMesher.CHUNK) if grid else 0
	var chh := ceili(float(grid.height) / TerrainMesher.CHUNK) if grid else 0
	return cw * chh - _chunks.size()


## How many chunks around the focus the camera may see (it sees more when zoomed out).
func _view_reach() -> int:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if not cam or not cam.get_parent() is Node3D:
		return 99
	return 2 + ceili(cam.global_position.distance_to((cam.get_parent() as Node3D).global_position) / 22.0)


## The chunk under the camera's focus point.
func _focus_chunk() -> Vector2i:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if not cam:
		return Vector2i.ZERO
	var at := (cam.get_parent() as Node3D).global_position if cam.get_parent() is CameraRig else cam.global_position
	return Vector2i(floori(at.x / Defs.TILE_SIZE), floori(at.z / Defs.TILE_SIZE)) / TerrainMesher.CHUNK


func _rebuild(chunk: Vector2i, cache: bool = false) -> void:
	var res := _mesher.build_chunk(chunk.x, chunk.y, cache)
	var mesh: ArrayMesh = res[0]
	var keys: Array = res[1]
	for i in keys.size():
		mesh.surface_set_material(i, _material(keys[i]))
	var mi: MeshInstance3D = _chunks.get(chunk)
	if not mi:
		mi = MeshInstance3D.new()
		mi.name = "Chunk_%d_%d" % [chunk.x, chunk.y]
		add_child(mi)
		_chunks[chunk] = mi
	mi.mesh = mesh


func _material(key: String) -> Material:
	if _materials.has(key):
		return _materials[key]
	# Faction-dependent materials are created on demand.
	var parts := key.split("_")
	var f := int(parts[parts.size() - 1])
	var color: Color = (GameSettings.keeper_color(f) if GameSettings.colorblind else factions[f].color) if f < factions.size() else Color.WHITE
	var mat: ShaderMaterial
	if key.begins_with("ruin_"):
		mat = _ruin_material(f)
	elif key.begins_with("claimed_"):
		mat = _claimed_material(color)
	elif key.begins_with("room_"):
		mat = _room_material(f)
	elif key.begins_with("reinforced_"):
		mat = _reinforced_material(color)
	elif key.begins_with("portal_"):
		mat = _portal_material(true, color)
	else:
		mat = _materials["floor"]
	_materials[key] = mat
	return mat


const TEX := "res://assets/textures/terrain/"


## POLISH: kept across scene restarts (menu -> match -> menu), so a new match or a loaded save
## does not read every terrain texture from disk again (over a second on the first build).
static var _tex_cache: Dictionary = {}


static func _tex(tex_name: String) -> Texture2D:
	if not _tex_cache.has(tex_name):
		_tex_cache[tex_name] = load(TEX + tex_name + ".png")
	return _tex_cache[tex_name]


## A wall material: side faces use face_tex, tops top_tex (names under TEX, with _n normals).
func _wall(face_tex: String, top_tex: String, face_tint: Color, top_tint: Color) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/terrain_wall.gdshader")
	m.set_shader_parameter("face_texture", _tex(face_tex))
	m.set_shader_parameter("face_normal", _tex(face_tex + "_n"))
	m.set_shader_parameter("top_texture", _tex(top_tex))
	m.set_shader_parameter("top_normal", _tex(top_tex + "_n"))
	m.set_shader_parameter("face_tint", face_tint)
	m.set_shader_parameter("top_tint", top_tint)
	return m


func _build_materials() -> void:
	_materials.clear()

	# Bedrock: dark, cool and glowing in its cracks, clearly not diggable.
	var rock := _wall("rock", "rock", Color(0.72, 0.66, 0.8), Color(0.6, 0.55, 0.68))
	rock.set_shader_parameter("crack_glow", 0.9)
	rock.set_shader_parameter("saturation", 0.8)
	rock.set_shader_parameter("top_saturation", 0.8)
	rock.set_shader_parameter("rim_color", Color(0.75, 0.7, 0.95))
	rock.set_shader_parameter("rim_strength", 0.35)
	rock.set_shader_parameter("face_repeat", Vector2(0.75, 0.75))
	rock.set_shader_parameter("top_repeat", 0.75)
	_materials["rock"] = rock

	# Diggable earth: warm strata on the faces, a darker soil cap.
	var earth := _wall("earth_face", "earth_top", Color(1.0, 0.9, 0.82), Color(0.85, 0.7, 0.62))
	earth.set_shader_parameter("saturation", 0.95)
	earth.set_shader_parameter("top_saturation", 1.1)
	earth.set_shader_parameter("block_seam", 1.0)
	_materials["earth"] = earth
	var earth_marked: ShaderMaterial = earth.duplicate()
	earth_marked.set_shader_parameter("mark_strength", 1.0)
	_materials["earth_marked"] = earth_marked

	var gold := _wall("gold_vein", "gold_vein", Color(1.0, 0.95, 0.9), Color(0.8, 0.7, 0.65))
	gold.set_shader_parameter("gold_amount", 1.0)
	gold.set_shader_parameter("top_repeat", 0.9)
	gold.set_shader_parameter("block_seam", 1.0)
	_materials["gold"] = gold
	var gold_marked: ShaderMaterial = gold.duplicate()
	gold_marked.set_shader_parameter("mark_strength", 1.0)
	_materials["gold_marked"] = gold_marked

	# Faces between floor levels, and lava banks.
	var cliff := _wall("earth_face", "earth_top", Color(0.95, 0.85, 0.8), Color(0.6, 0.5, 0.48))
	cliff.set_shader_parameter("lip_strength", 0.2)
	_materials["cliff"] = cliff
	var bank := _wall("rock", "rock", Color(0.55, 0.45, 0.5), Color(0.4, 0.36, 0.45))
	bank.set_shader_parameter("crack_glow", 1.4)
	bank.set_shader_parameter("heat_glow", 1.0)
	_materials["bank"] = bank

	var floor_mat := ShaderMaterial.new()
	floor_mat.shader = load("res://shaders/unclaimed_floor.gdshader")
	floor_mat.set_shader_parameter("albedo_texture", _tex("dug_floor"))
	floor_mat.set_shader_parameter("normal_texture", _tex("dug_floor_n"))
	_materials["floor"] = floor_mat

	_materials["portal"] = _portal_material(false, Color.WHITE)

	var lava := ShaderMaterial.new()
	lava.shader = load("res://shaders/lava.gdshader")
	lava.set_shader_parameter("lava_texture", _tex("lava"))
	lava.set_shader_parameter("lava_normal", _tex("lava_n"))
	_materials["lava"] = lava

	# --- Explore: gem seams sparkle like gold, in magenta and cyan; uncharted tiles are fog.
	var gem := _wall("gem_seam", "gem_seam", Color(1.0, 0.95, 1.0), Color(0.85, 0.78, 0.9))
	gem.set_shader_parameter("top_repeat", 0.8)
	gem.set_shader_parameter("block_seam", 1.0)
	gem.set_shader_parameter("gem_amount", 1.0)
	gem.set_shader_parameter("rim_color", Color(0.85, 0.6, 1.0))
	_materials["gem"] = gem
	var gem_marked: ShaderMaterial = gem.duplicate()
	gem_marked.set_shader_parameter("mark_strength", 1.0)
	_materials["gem_marked"] = gem_marked
	var fog := ShaderMaterial.new()
	fog.shader = load("res://shaders/terrain_fog.gdshader")
	fog.set_shader_parameter("parchment", _tex("fog_parchment"))
	fog.set_shader_parameter("parchment_normal", _tex("fog_parchment_n"))
	_materials["fog"] = fog
	var fog_marked: ShaderMaterial = fog.duplicate()
	fog_marked.set_shader_parameter("mark_strength", 1.0)
	_materials["fog_marked"] = fog_marked


## Reinforced walls: renovated office brick with the owner's colour on a trim band.
func _reinforced_material(color: Color) -> ShaderMaterial:
	# The cap is clean office capstone: renovated walls stand out from raw earth from above too.
	var m := _wall("brick", "capstone", Color(0.92, 0.8, 0.78), Color(0.7, 0.62, 0.68))
	m.set_shader_parameter("trim_amount", 1.0)
	m.set_shader_parameter("trim_color", color)
	m.set_shader_parameter("saturation", 0.85)
	m.set_shader_parameter("tile_variation", 0.03)
	m.set_shader_parameter("rim_strength", 0.5)
	m.set_shader_parameter("rim_color", Color(0.9, 0.88, 0.85))
	return m


func _claimed_material(color: Color) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/claimed_floor.gdshader")
	m.set_shader_parameter("albedo_texture", _tex("claimed_floor"))
	m.set_shader_parameter("normal_texture", _tex("claimed_floor_n"))
	m.set_shader_parameter("faction_color", color)
	return m


## Bedrock skirt around the map that fades into the dark.
func _build_skirt() -> void:
	if _skirt:
		_skirt.queue_free()
	var w := grid.width * Defs.TILE_SIZE
	var h := grid.height * Defs.TILE_SIZE
	var m := SKIRT_MARGIN
	var y := TerrainMesher.SKIRT_Y
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.UP)
	# Four rectangles: north, south, west, east (corners belong to north and south).
	var rects := [Rect2(-m, -m, w + 2 * m, m), Rect2(-m, h, w + 2 * m, m), Rect2(-m, 0, m, h), Rect2(w, 0, m, h)]
	for r: Rect2 in rects:
		var a := Vector3(r.position.x, y, r.position.y)
		var b := Vector3(r.end.x, y, r.position.y)
		var c := Vector3(r.end.x, y, r.end.y)
		var d := Vector3(r.position.x, y, r.end.y)
		for v: Vector3 in [a, b, c, a, c, d]:
			st.set_uv(Vector2(v.x, v.z) / Defs.TILE_SIZE)
			st.add_vertex(v)
	st.generate_tangents()
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/map_border.gdshader")
	mat.set_shader_parameter("albedo_texture", _tex("rock"))
	mat.set_shader_parameter("normal_texture", _tex("rock_n"))
	mat.set_shader_parameter("bounds_max", Vector3(w, 0, h))
	_skirt = MeshInstance3D.new()
	_skirt.name = "Skirt"
	_skirt.mesh = st.commit()
	_skirt.material_override = mat
	_skirt.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_skirt)


## Room floors: a distinct procedural pattern per room type (see RoomFloors).
func _room_material(room: int) -> ShaderMaterial:
	return RoomFloors.material(room)


## An abandoned branch office's floor: the room's pattern, dusty, faded and unlit.
func _ruin_material(room: int) -> ShaderMaterial:
	var m := RoomFloors.material(room)
	var dust := Color(0.42, 0.34, 0.3)
	for k in ["color_a", "color_b"]:
		var c: Color = m.get_shader_parameter(k)
		var grey := c.get_luminance()
		m.set_shader_parameter(k, Color(grey, grey, grey).lerp(c, 0.35).lerp(dust, 0.35) * 0.7)
	m.set_shader_parameter("trim_color", (m.get_shader_parameter("trim_color") as Color) * 0.6)
	m.set_shader_parameter("glow", 0.0)
	return m


func _portal_material(claimed: bool, color: Color) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/portal.gdshader")
	m.set_shader_parameter("is_claimed", 1.0 if claimed else 0.0)
	if claimed:
		m.set_shader_parameter("claimed_color", color)
	return m


## One warm light per lava pool (clustered), capped for performance.
func _place_lava_lights() -> void:
	for l in _lava_lights:
		l.queue_free()
	_lava_lights.clear()
	var seen := {}
	var pools := []
	for i in grid.kind.size():
		if grid.kind[i] != Defs.Tile.LAVA or seen.has(i) or not known(i):
			continue
		var tiles := []
		var stack := [i]
		seen[i] = true
		while not stack.is_empty():
			var j: int = stack.pop_back()
			tiles.append(j)
			var p := grid.pos(j)
			for d in Grid.DIRS4:
				var q := p + d
				if grid.in_bounds(q):
					var qi := grid.idx(q)
					if not seen.has(qi) and grid.kind[qi] == Defs.Tile.LAVA:
						seen[qi] = true
						stack.append(qi)
		pools.append(tiles)
	pools.sort_custom(func(a: Array, b: Array) -> bool: return a.size() > b.size())
	for tiles: Array in pools.slice(0, MAX_LAVA_LIGHTS):
		var center := Vector3.ZERO
		for j: int in tiles:
			center += TerrainMesher.tile_center(grid, grid.pos(j))
		center /= tiles.size()
		var light := OmniLight3D.new()
		light.light_color = Color(1.0, 0.45, 0.15)
		light.light_energy = 1.3
		light.omni_range = 8.0 + sqrt(tiles.size()) * 4.0
		light.omni_attenuation = 1.2
		light.position = center + Vector3(0, 1.5, 0)
		add_child(light)
		_lava_lights.append(light)
