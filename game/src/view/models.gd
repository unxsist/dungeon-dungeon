class_name Models
extends RefCounted
## Loads the Blender-built props (assets/models/*.glb), adds an ink outline to every
## material and hands out instances. Material names from props.py drive behaviour:
## "faction" takes an owner colour, "snack_window" can be dimmed.

const DIR := "res://assets/models/"

static var _scenes: Dictionary = {}
static var _outlined: Dictionary = {}   # source material -> material with outline pass
static var _outline: ShaderMaterial


static func instance(name: String) -> Node3D:
	if not _scenes.has(name):
		_scenes[name] = load(DIR + name + ".glb")
	var node: Node3D = (_scenes[name] as PackedScene).instantiate()
	for mi in node.find_children("*", "MeshInstance3D", true, false):
		_outline_mesh(mi as MeshInstance3D)
	return node


static func _outline_mesh(mi: MeshInstance3D) -> void:
	if not _outline:
		_outline = ShaderMaterial.new()
		_outline.shader = load("res://shaders/ink_outline.gdshader")
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	for s in mi.mesh.get_surface_count():
		var src := mi.get_active_material(s)
		if not src:
			continue
		if not _outlined.has(src):
			var m: Material = src.duplicate()
			# Gold coins are tiny: an outline on each would swamp the heap in ink.
			if not src.resource_name.begins_with("gold"):
				m.next_pass = _outline
			_outlined[src] = m
		mi.set_surface_override_material(s, _outlined[src])


## Give every surface named `material_name` its own copy with a new albedo/emission colour.
static func tint(node: Node3D, material_name: String, color: Color, emission: float = 0.0) -> void:
	for mi: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		for s in mi.mesh.get_surface_count():
			var m := mi.get_active_material(s) as StandardMaterial3D
			if not m or not m.resource_name.begins_with(material_name):
				continue
			var c: StandardMaterial3D = m.duplicate()
			c.albedo_color = color
			if emission > 0.0:
				c.emission_enabled = true
				c.emission = color
				c.emission_energy_multiplier = emission
			mi.set_surface_override_material(s, c)


## Scale the emission of every surface named `material_name` (each instance owns its copy).
static func set_glow(node: Node3D, material_name: String, energy: float) -> void:
	for mi: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		for s in mi.mesh.get_surface_count():
			var m := mi.get_active_material(s) as StandardMaterial3D
			if not m or not m.resource_name.begins_with(material_name):
				continue
			if not m.has_meta("own"):
				m = m.duplicate()
				m.set_meta("own", true)
				mi.set_surface_override_material(s, m)
			m.emission_energy_multiplier = energy
			m.albedo_color = Color(0.75, 0.92, 1.0) if energy > 0.5 else Color(0.2, 0.22, 0.26)
