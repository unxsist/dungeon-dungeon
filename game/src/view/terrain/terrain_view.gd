class_name TerrainView
extends Node3D
## Renders the grid as chunked meshes and rebuilds dirty chunks incrementally.

const MAX_REBUILDS_PER_FRAME := 4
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


func setup(g: Grid, faction: int, faction_list: Array[Faction]) -> void:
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
	for cy in chh:
		for cx in cw:
			_rebuild(Vector2i(cx, cy))
	_place_lava_lights()
	_build_skirt()
	if not wall_deco:
		wall_deco = WallDeco.new()
		wall_deco.name = "WallDeco"
		add_child(wall_deco)
	wall_deco.setup(grid, factions)


## Mark the chunk containing p (and neighbouring chunks when p is on an edge) dirty.
func mark_dirty(p: Vector2i) -> void:
	var c := TerrainMesher.CHUNK
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			var q := p + Vector2i(dx, dy)
			if grid.in_bounds(q):
				_dirty[Vector2i(q.x / c, q.y / c)] = true
	if wall_deco:
		wall_deco.mark_dirty()


func _process(_delta: float) -> void:
	var n := 0
	for key in _dirty.keys():
		_dirty.erase(key)
		_rebuild(key)
		n += 1
		if n >= MAX_REBUILDS_PER_FRAME:
			break


func _rebuild(chunk: Vector2i) -> void:
	var res := _mesher.build_chunk(chunk.x, chunk.y)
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
	var color: Color = factions[f].color if f < factions.size() else Color.WHITE
	var mat: ShaderMaterial
	if key.begins_with("claimed_"):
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


static func _tex(tex_name: String) -> Texture2D:
	return load(TEX + tex_name + ".png")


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


## Room floors: a distinct procedural pattern per room type with a trim along the outline.
## [style, color_a, color_b, trim, glow]
const ROOM_FLOORS := {
	Defs.Room.TREASURY: [0, Color(0.95, 0.72, 0.2), Color(0.75, 0.25, 0.15), Color(0.35, 0.18, 0.08), Color(1.0, 0.8, 0.3)],
	Defs.Room.LAIR: [1, Color(0.42, 0.2, 0.6), Color(0.6, 0.38, 0.8), Color(0.22, 0.1, 0.3), Color(0.8, 0.5, 1.0)],
	Defs.Room.BREAK_ROOM: [2, Color(0.9, 0.88, 0.8), Color(0.15, 0.6, 0.55), Color(0.1, 0.32, 0.3), Color(0.3, 1.0, 0.85)],
	Defs.Room.LIBRARY: [3, Color(0.55, 0.32, 0.16), Color(0.36, 0.2, 0.1), Color(0.15, 0.2, 0.45), Color(0.45, 0.6, 1.0)],
	Defs.Room.WORKSHOP: [4, Color(0.66, 0.66, 0.7), Color(0.46, 0.46, 0.5), Color(1.0, 0.75, 0.1), Color(1.0, 0.55, 0.15)],
	Defs.Room.TRAINING: [2, Color(0.78, 0.2, 0.2), Color(0.55, 0.1, 0.13), Color(0.95, 0.85, 0.85), Color(1.0, 0.35, 0.3)],
}


func _room_material(room: int) -> ShaderMaterial:
	var spec: Array = ROOM_FLOORS.get(room, ROOM_FLOORS[Defs.Room.TREASURY])
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/room_floor_style.gdshader")
	m.set_shader_parameter("style", spec[0])
	m.set_shader_parameter("color_a", spec[1])
	m.set_shader_parameter("color_b", spec[2])
	m.set_shader_parameter("trim_color", spec[3])
	m.set_shader_parameter("glow_color", spec[4])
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
		if grid.kind[i] != Defs.Tile.LAVA or seen.has(i):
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
