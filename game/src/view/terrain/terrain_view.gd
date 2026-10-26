class_name TerrainView
extends Node3D
## Renders the grid as chunked meshes and rebuilds dirty chunks incrementally.

const MAX_REBUILDS_PER_FRAME := 4
const MAX_LAVA_LIGHTS := 24

var grid: Grid
var local_faction := Defs.NO_FACTION
var factions: Array[Faction] = []

var _materials: Dictionary = {}
## Vector2i chunk -> MeshInstance3D
var _chunks: Dictionary = {}
var _dirty: Dictionary = {}
var _mesher: TerrainMesher
var _lava_lights: Array[OmniLight3D] = []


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


## Mark the chunk containing p (and neighbouring chunks when p is on an edge) dirty.
func mark_dirty(p: Vector2i) -> void:
	var c := TerrainMesher.CHUNK
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			var q := p + Vector2i(dx, dy)
			if grid.in_bounds(q):
				_dirty[Vector2i(q.x / c, q.y / c)] = true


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
		mat = _wall_material(load("res://shaders/diggable_wall.gdshader"), load("res://assets/textures/claimed_wall.png"),
			Color(0.95, 0.85, 0.8).lerp(color, 0.12), 0.35)
		mat.set_shader_parameter("top_darkening", 0.35)
	elif key.begins_with("portal_"):
		mat = _portal_material(true, color)
	else:
		mat = _materials["floor"]
	_materials[key] = mat
	return mat


func _build_materials() -> void:
	_materials.clear()
	var wall_shader := load("res://shaders/diggable_wall.gdshader")
	var earth_tex := load("res://assets/textures/diggable_wall.png")

	var rock := ShaderMaterial.new()
	rock.shader = load("res://shaders/rock.gdshader")
	rock.set_shader_parameter("albedo_texture", load("res://assets/textures/rock.png"))
	rock.set_shader_parameter("texture_scale", 1.0)
	rock.set_shader_parameter("roughness", 0.9)
	rock.set_shader_parameter("top_darkening", 0.2)
	rock.set_shader_parameter("normal_strength", 1.2)
	rock.set_shader_parameter("deformation_strength", 0.3)
	rock.set_shader_parameter("brightness_variation", 0.05)
	_materials["rock"] = rock
	_materials["bank"] = rock

	var earth := _wall_material(wall_shader, earth_tex, Color(0.5, 0.3, 0.26), 0.85)
	_materials["earth"] = earth
	var earth_marked: ShaderMaterial = earth.duplicate()
	earth_marked.set_shader_parameter("mark_strength", 1.0)
	_materials["earth_marked"] = earth_marked

	var gold := _wall_material(wall_shader, earth_tex, Color(0.6, 0.45, 0.38), 0.65)
	gold.set_shader_parameter("gold_amount", 1.0)
	_materials["gold"] = gold
	var gold_marked: ShaderMaterial = gold.duplicate()
	gold_marked.set_shader_parameter("mark_strength", 1.0)
	_materials["gold_marked"] = gold_marked

	var cliff := _wall_material(wall_shader, earth_tex, Color(0.55, 0.38, 0.32), 0.7)
	cliff.set_shader_parameter("top_darkening", 0.0)
	_materials["cliff"] = cliff

	var floor_mat := ShaderMaterial.new()
	floor_mat.shader = load("res://shaders/unclaimed_floor.gdshader")
	floor_mat.set_shader_parameter("albedo_texture", load("res://assets/textures/unclaimed_floor.png"))
	floor_mat.set_shader_parameter("texture_scale", 1.0)
	floor_mat.set_shader_parameter("tint_color", Color(0.7, 0.5, 0.42))
	floor_mat.set_shader_parameter("tint_strength", 0.5)
	floor_mat.set_shader_parameter("roughness", 0.85)
	floor_mat.set_shader_parameter("deformation_strength", 1.2)
	floor_mat.set_shader_parameter("brightness_variation", 0.1)
	_materials["floor"] = floor_mat

	_materials["portal"] = _portal_material(false, Color.WHITE)

	var lava := ShaderMaterial.new()
	lava.shader = load("res://shaders/lava.gdshader")
	_materials["lava"] = lava


func _wall_material(shader: Shader, tex: Texture2D, tint: Color, tint_strength: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = shader
	m.set_shader_parameter("albedo_texture", tex)
	m.set_shader_parameter("texture_scale", 1.0)
	m.set_shader_parameter("tint_color", tint)
	m.set_shader_parameter("tint_strength", tint_strength)
	m.set_shader_parameter("roughness", 0.85)
	m.set_shader_parameter("normal_strength", 1.2)
	m.set_shader_parameter("deformation_strength", 0.5)
	m.set_shader_parameter("procedural_blend", 0.3)
	m.set_shader_parameter("brightness_variation", 0.08)
	m.set_shader_parameter("top_darkening", 0.5)
	return m


func _claimed_material(color: Color) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/claimed_floor.gdshader")
	m.set_shader_parameter("albedo_texture", load("res://assets/textures/claimed_player.png"))
	m.set_shader_parameter("faction_color", color)
	m.set_shader_parameter("faction_mix", 0.08)
	m.set_shader_parameter("color_replace_strength", 0.8)
	m.set_shader_parameter("emission_strength", 0.04)
	m.set_shader_parameter("emission_tint", Color(1.0, 0.5, 0.3))
	return m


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
		light.light_energy = 2.5
		light.omni_range = 8.0 + sqrt(tiles.size()) * 4.0
		light.omni_attenuation = 1.2
		light.position = center + Vector3(0, 1.5, 0)
		add_child(light)
		_lava_lights.append(light)
