class_name Models
extends RefCounted
## Loads the Blender-built props (assets/models/*.glb), adds an ink outline to every
## material and hands out instances. Material names from props.py drive behaviour:
## "faction" takes an owner colour, "snack_window" can be dimmed, and the animated ones
## ("flame", "coals", "led", "lava_lamp", "magic", "hot_metal") are swapped for shaders,
## shared by every instance (each instance gets its own phase from its world position).

const DIR := "res://assets/models/"

## material name -> [shader, mode] for prop_glow.gdshader (flame has its own shader).
const ANIMATED := {
	"coals": 0, "hot_metal": 0, "led": 1, "lava_lamp": 2, "magic": 3,
	"led_cyan": 1, "led_green": 1,   # server racks (rooms part)
}
## No ink on these: tiny gold coins would drown in it, flames are light.
const NO_OUTLINE := ["gold", "flame", "lamp", "magic"]

static var _scenes: Dictionary = {}
static var _outlined: Dictionary = {}   # source material -> material with outline pass
static var _tinted: Dictionary = {}     # [material, colour, emission] -> tinted copy
static var _aabbs: Dictionary = {}
static var _outline: ShaderMaterial


static func instance(name: String) -> Node3D:
	if not _scenes.has(name):
		_scenes[name] = load(DIR + name + ".glb")
	var node: Node3D = (_scenes[name] as PackedScene).instantiate()
	for mi in node.find_children("*", "MeshInstance3D", true, false):
		_outline_mesh(mi as MeshInstance3D)
	return node


static func exists(name: String) -> bool:
	return ResourceLoader.exists(DIR + name + ".glb")


## Local bounds of a model (all meshes, at their rest transforms).
static func aabb(name: String) -> AABB:
	if _aabbs.has(name):
		return _aabbs[name]
	var node := instance(name)
	var box := AABB()
	var first := true
	for mi: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		var xf := Transform3D.IDENTITY
		var n: Node = mi
		while n and n != node:
			xf = (n as Node3D).transform * xf
			n = n.get_parent()
		var b := xf * mi.mesh.get_aabb()
		box = b if first else box.merge(b)
		first = false
	node.free()
	_aabbs[name] = box
	return box


static func _outline_mesh(mi: MeshInstance3D) -> void:
	if not _outline:
		_outline = ShaderMaterial.new()
		_outline.shader = load("res://shaders/ink_outline.gdshader")
		_outline.set_shader_parameter("width", 0.035 if GameSettings.outlines else 0.0)  # Settings > Video
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	for s in mi.mesh.get_surface_count():
		var src := mi.get_active_material(s)
		if not src:
			continue
		if src.resource_name.begins_with("flame"):
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.set_surface_override_material(s, _flame_material(mi.mesh.get_aabb().end.y))
			continue
		if not _outlined.has(src):
			_outlined[src] = _make_material(src)
		mi.set_surface_override_material(s, _outlined[src])


static func _make_material(src: Material) -> Material:
	var mat_name := src.resource_name
	var base := Color.WHITE
	if src is BaseMaterial3D:
		base = (src as BaseMaterial3D).albedo_color
	var m: Material
	if ANIMATED.has(mat_name):
		var sm := ShaderMaterial.new()
		sm.shader = load("res://shaders/prop_glow.gdshader")
		sm.set_shader_parameter("mode", ANIMATED[mat_name])
		sm.set_shader_parameter("base_color", base)
		sm.resource_name = mat_name
		m = sm
	else:
		m = src.duplicate()
		# Plain colours are baked into vertex colours (see props.py); only the shared
		# "paint", "gloss" and "metal" materials read them.
		if m is BaseMaterial3D:
			(m as BaseMaterial3D).vertex_color_use_as_albedo = mat_name in ["paint", "gloss", "metal"]
			(m as BaseMaterial3D).vertex_color_is_srgb = true
	var outline := true
	for prefix: String in NO_OUTLINE:
		if mat_name.begins_with(prefix):
			outline = false
	if outline:
		m.next_pass = _outline
	return m


## Flames share one material per size (the shader needs the flame's height).
static func _flame_material(height: float) -> ShaderMaterial:
	var key := "flame_%d" % roundi(height * 20.0)
	if not _outlined.has(key):
		var m := ShaderMaterial.new()
		m.shader = load("res://shaders/flame.gdshader")
		m.set_shader_parameter("flame_h", maxf(0.05, roundi(height * 20.0) / 20.0))
		_outlined[key] = m
	return _outlined[key]


## Give every surface named `material_name` a copy with a new albedo/emission colour.
## Copies are shared per colour, so a hundred beds in four colours cost four materials.
static func tint(node: Node3D, material_name: String, color: Color, emission: float = 0.0) -> void:
	for mi: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		for s in mi.mesh.get_surface_count():
			var m := mi.get_active_material(s) as StandardMaterial3D
			if not m or not m.resource_name.begins_with(material_name):
				continue
			var key := [m, color, emission]
			if not _tinted.has(key):
				var c: StandardMaterial3D = m.duplicate()
				c.albedo_color = color
				if emission > 0.0:
					c.emission_enabled = true
					c.emission = color
					c.emission_energy_multiplier = emission
				_tinted[key] = c
			mi.set_surface_override_material(s, _tinted[key])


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
