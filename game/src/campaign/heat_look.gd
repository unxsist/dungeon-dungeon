class_name HeatLook
extends Node3D
## The furnace's look for a match (a level's `[mission] look = furnace`: mission 12, The Burn
## Rate). Added under the WorldView by CampaignRuntime; view-only, it changes no state. The
## light warms (ambient, sun, a glow from below, fog the colour of smoke) and embers drift up
## around wherever the camera looks. The level's lava pits do the rest.

const AMBIENT := Color(0.74, 0.5, 0.44)
const SUN := Color(1.0, 0.76, 0.56)
const BACKGROUND := Color(0.09, 0.025, 0.015)
const FOG := Color(0.26, 0.08, 0.035)

var _embers: CPUParticles3D


func _ready() -> void:
	var world := get_parent()
	for c in world.get_children():
		if c is WorldEnvironment and (c as WorldEnvironment).environment:
			var env := (c as WorldEnvironment).environment
			env.ambient_light_color = env.ambient_light_color.lerp(AMBIENT, 0.6)
			env.background_color = BACKGROUND
			env.fog_light_color = FOG
			env.fog_density = maxf(env.fog_density, 0.004)
			env.glow_intensity = maxf(env.glow_intensity, 0.68)
		elif c is DirectionalLight3D and c.name == "Sun":
			(c as DirectionalLight3D).light_color = SUN
	# The glow of the lava, from below.
	var under := DirectionalLight3D.new()
	under.name = "FurnaceGlow"
	under.light_color = Color(1.0, 0.42, 0.16)
	under.light_energy = 0.24
	under.rotation = Vector3(deg_to_rad(50), deg_to_rad(-20), 0)
	add_child(under)
	_embers = CPUParticles3D.new()
	_embers.amount = 70
	_embers.lifetime = 6.0
	_embers.preprocess = 6.0
	_embers.randomness = 0.6
	_embers.local_coords = false
	_embers.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_embers.emission_box_extents = Vector3(18.0, 0.5, 12.0)
	_embers.direction = Vector3(0, 1, 0)
	_embers.spread = 20.0
	_embers.gravity = Vector3(0.0, 0.25, 0.0)
	_embers.initial_velocity_min = 0.4
	_embers.initial_velocity_max = 1.2
	_embers.scale_amount_min = 0.4
	_embers.scale_amount_max = 1.0
	_embers.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_embers.extra_cull_margin = 32.0
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1.0, 0.6, 0.2, 0.0))
	ramp.set_color(1, Color(0.8, 0.15, 0.05, 0.0))
	ramp.add_point(0.15, Color(1.0, 0.62, 0.22, 1.0))
	ramp.add_point(0.7, Color(1.0, 0.32, 0.08, 0.8))
	_embers.color_ramp = ramp
	var mesh := QuadMesh.new()
	mesh.size = Vector2(0.14, 0.14)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = TowerView.ember_dot()
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mesh.material = m
	_embers.mesh = mesh
	add_child(_embers)


func _process(_delta: float) -> void:
	# The embers follow the point the camera looks at (on the floor).
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if not cam or not _embers:
		return
	var o := cam.global_position
	var d := -cam.global_basis.z
	if d.y > -0.05:
		return
	_embers.global_position = o + d * ((0.3 - o.y) / d.y)
