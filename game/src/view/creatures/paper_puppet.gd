class_name PaperPuppet
extends Node3D
## A Paper Mario-style cut-out puppet: flat paper parts on pivots, animated in code.
##
## The rig is data (RIGS below): every part has a texture, the pivot pixel inside
## that texture, where the pivot sits in puppet space and a draw layer. Coordinates
## are SVG viewBox units, y up, origin between the feet. Textures are rasterized
## at 2x, so sprite pixel_size is half the world size per unit.

const UNIT := 0.0078        ## world units per viewBox unit
const RASTER_SCALE := 2.0
const LAYER_GAP := 0.012
## Lean the paper back towards the camera by this fraction of the camera pitch.
const CAMERA_LEAN := 0.55

const RIGS := {
	Defs.Creature.IMP: {
		"dir": "res://assets/puppets/imp/",
		"parts": [
			# name, texture, pivot in texture, position (relative to parent pivot), layer, parent, back
			["tail", "tail", Vector2(14, 82), Vector2(-34, 95), 0, "", true],
			["leg_back", "leg", Vector2(33, 10), Vector2(-10, 72), 1, "", true],
			["arm_back", "arm", Vector2(30, 12), Vector2(-24, 150), 2, "", true],
			["sack", "sack", Vector2(55, 60), Vector2(-46, 128), 2.5, "", false],
			["body", "body", Vector2(70, 118), Vector2(0, 72), 3, "", false],
			["leg_front", "leg", Vector2(33, 10), Vector2(10, 72), 4, "", false],
			["head", "head", Vector2(112, 172), Vector2(4, 160), 5, "", false],
			["pickaxe", "pickaxe", Vector2(75, 118), Vector2(0, -84), 5.6, "arm_front", false],
			["arm_front", "arm", Vector2(30, 12), Vector2(26, 148), 6, "", false],
		],
	},
}

## Paper puppets are unlit (like Paper Mario); this tints them slightly warm.
const PAPER_TINT := Color(1.0, 0.94, 0.9)

static var _tex_cache: Dictionary = {}
static var _mat_cache: Dictionary = {}

var kind := Defs.Creature.IMP
var anim_state := Defs.CState.IDLE
var carrying := false
var slapped := false
var highlighted := false
## Additional vertical offset (hops), world units
var hop := 0.0

var _lean: Node3D
var _flip: Node3D
var _body_root: Node3D
var _pivots: Dictionary = {}
var _sprites: Array[Sprite3D] = []
var _shadow: MeshInstance3D
var _stars: Node3D
var _t := 0.0
var _facing := 1.0
var _dig_phase := 0.0
var _squash := 0.0
var _flash := 0.0


func _init(creature_kind: int = Defs.Creature.IMP) -> void:
	kind = creature_kind


func _ready() -> void:
	_t = randf() * 10.0
	_shadow = _make_shadow()
	add_child(_shadow)
	_lean = Node3D.new()
	add_child(_lean)
	_flip = Node3D.new()
	_lean.add_child(_flip)
	_body_root = Node3D.new()
	_flip.add_child(_body_root)

	var rig: Dictionary = RIGS[kind]
	# Pickaxe is parented to the front arm, so build parents first.
	var pending: Array = rig["parts"].duplicate()
	var guard := 0
	while not pending.is_empty() and guard < 100:
		guard += 1
		var part: Array = pending.pop_front()
		var parent_name: String = part[5]
		if parent_name != "" and not _pivots.has(parent_name):
			pending.push_back(part)
			continue
		_make_part(rig["dir"], part)
	_pivots["sack"].visible = false
	_stars = _make_stars()
	_body_root.add_child(_stars)


func _make_part(dir: String, part: Array) -> void:
	var name_: String = part[0]
	var pivot_px: Vector2 = part[2]
	var pos: Vector2 = part[3]
	var layer: float = part[4]
	var parent_name: String = part[5]
	var back: bool = part[6]
	var tex := _texture(dir + part[1] + ".svg")
	var pivot := Node3D.new()
	pivot.name = name_
	var parent: Node3D = _pivots[parent_name] if parent_name != "" else _body_root
	var parent_layer := 0.0
	if parent_name != "":
		parent_layer = parent.get_meta("layer", 0.0)
	pivot.position = Vector3(pos.x * UNIT, pos.y * UNIT, (layer - parent_layer) * LAYER_GAP)
	pivot.set_meta("layer", layer)
	parent.add_child(pivot)

	var s := Sprite3D.new()
	s.texture = tex
	s.pixel_size = UNIT / RASTER_SCALE
	s.centered = true
	var size := tex.get_size() / RASTER_SCALE
	s.offset = Vector2(size.x * 0.5 - pivot_px.x, pivot_px.y - size.y * 0.5) * RASTER_SCALE
	s.material_override = _paper_material(tex)
	s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if back:
		s.modulate = Color(0.78, 0.72, 0.72)
	s.set_meta("base_modulate", s.modulate)
	pivot.add_child(s)
	_pivots[name_] = pivot
	_sprites.append(s)


static func _paper_material(tex: Texture2D) -> StandardMaterial3D:
	if _mat_cache.has(tex):
		return _mat_cache[tex]
	var m := StandardMaterial3D.new()
	m.albedo_texture = tex
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	m.alpha_scissor_threshold = 0.5
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = PAPER_TINT
	_mat_cache[tex] = m
	return m


static func _texture(path: String) -> Texture2D:
	if not _tex_cache.has(path):
		_tex_cache[path] = load(path)
	return _tex_cache[path]


func _make_shadow() -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(1.3, 0.8)
	quad.orientation = PlaneMesh.FACE_Y
	mi.mesh = quad
	var grad := Gradient.new()
	grad.set_color(0, Color(0, 0, 0, 0.55))
	grad.set_color(1, Color(0, 0, 0, 0.0))
	var gt := GradientTexture2D.new()
	gt.gradient = grad
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = gt
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mi.material_override = mat
	mi.position.y = 0.04
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


func _make_stars() -> Node3D:
	var n := Node3D.new()
	n.position = Vector3(0, 340 * UNIT, 0.1)
	var tex := _texture("res://assets/fx/star.svg")
	for i in 3:
		var s := Sprite3D.new()
		s.texture = tex
		s.pixel_size = 0.004
		s.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
		s.shaded = false
		n.add_child(s)
	n.visible = false
	return n


## Face right (+1) or left (-1) relative to the screen. Turning is a paper flip.
func set_facing(dir: float) -> void:
	if absf(dir) > 0.01:
		_facing = signf(dir)


## Sync the pickaxe swing to an actual hit from the simulation.
func play_hit() -> void:
	_dig_phase = 0.3
	_squash = 0.5


func land() -> void:
	_squash = 1.0


func play_slap() -> void:
	_flash = 1.0
	_squash = 0.9


func _process(delta: float) -> void:
	var speed := 1.6 if slapped else 1.0
	_t += delta * speed
	_squash = move_toward(_squash, 0.0, delta * 4.0)
	_flash = move_toward(_flash, 0.0, delta * 2.5)

	# Face the camera (yaw), lean back a bit so the paper reads from above.
	var cam := get_viewport().get_camera_3d()
	if cam:
		var cam_basis := cam.global_transform.basis
		var yaw := atan2(cam_basis.z.x, cam_basis.z.z)
		var pitch := -cam.global_rotation.x
		_lean.global_rotation = Vector3(-pitch * CAMERA_LEAN, yaw, 0.0)
		_shadow.global_rotation = Vector3(0, yaw, 0)

	# Paper flip
	var sx := move_toward(_flip.scale.x, _facing, delta * 9.0)
	_flip.scale.x = sx if absf(sx) > 0.02 else 0.02 * signf(_facing)

	_pivots["sack"].visible = carrying
	_stars.visible = anim_state == Defs.CState.DAZED
	_animate(delta * speed)

	var sq := sin(_squash * PI) * 0.25
	_body_root.scale = Vector3(1.0 + sq, 1.0 - sq, 1.0)
	_body_root.position.y = hop

	var tint := Color(1.6, 0.6, 0.6) if _flash > 0.0 else Color.WHITE
	var hi := 1.35 if highlighted else 1.0
	for s in _sprites:
		var base: Color = s.get_meta("base_modulate")
		var c := base.lerp(base * tint, _flash) * hi
		c.a = 1.0
		s.modulate = c


func _rot(part: String, deg: float) -> void:
	_pivots[part].rotation.z = deg_to_rad(deg)


func _animate(delta: float) -> void:
	var t := _t
	var body_y := 0.0
	var body_rot := 0.0
	match anim_state:
		Defs.CState.WALK:
			var w := t * 14.0
			_rot("leg_front", sin(w) * 30.0)
			_rot("leg_back", -sin(w) * 30.0)
			_rot("arm_front", -sin(w) * 28.0 + 8.0)
			_rot("arm_back", sin(w) * 28.0)
			_rot("head", sin(w * 2.0) * 3.0)
			_rot("tail", sin(w) * 16.0)
			_rot("pickaxe", 20.0)
			body_y = absf(sin(w)) * 6.0
			body_rot = -6.0
		Defs.CState.DIG:
			_dig_phase = fmod(_dig_phase + delta * 2.0, 1.0)  # one swing per HIT_TICKS (0.5 s)
			var a := 0.0
			if _dig_phase < 0.25:
				a = lerpf(60.0, 165.0, _ease(_dig_phase / 0.25))
			elif _dig_phase < 0.35:
				a = lerpf(165.0, 15.0, (_dig_phase - 0.25) / 0.1)
			else:
				a = lerpf(15.0, 60.0, _ease((_dig_phase - 0.35) / 0.65))
			_rot("arm_front", a)
			_rot("pickaxe", -10.0)
			_rot("arm_back", a * 0.4)
			_rot("leg_front", -6.0)
			_rot("leg_back", 8.0)
			_rot("head", -a * 0.04)
			_rot("tail", sin(t * 6.0) * 10.0)
			body_rot = lerpf(6.0, -12.0, a / 165.0)
		Defs.CState.CLAIM:
			_rot("arm_front", 150.0 + sin(t * 12.0) * 22.0)
			_rot("arm_back", 150.0 - sin(t * 12.0) * 22.0)
			_rot("leg_front", sin(t * 12.0) * 8.0)
			_rot("leg_back", -sin(t * 12.0) * 8.0)
			_rot("head", sin(t * 6.0) * 8.0)
			_rot("tail", sin(t * 10.0) * 25.0)
			_rot("pickaxe", 0.0)
			body_y = absf(sin(t * 6.0)) * 10.0
			body_rot = sin(t * 6.0) * 5.0
		Defs.CState.HELD:
			_rot("leg_front", sin(t * 18.0) * 40.0)
			_rot("leg_back", -sin(t * 18.0) * 40.0)
			_rot("arm_front", 160.0 + sin(t * 9.0) * 18.0)
			_rot("arm_back", 160.0 - sin(t * 9.0) * 18.0)
			_rot("head", sin(t * 4.0) * 10.0)
			_rot("tail", sin(t * 14.0) * 30.0)
			body_rot = sin(t * 3.0) * 12.0
		Defs.CState.DAZED:
			_rot("leg_front", 4.0)
			_rot("leg_back", -4.0)
			_rot("arm_front", 15.0 + sin(t * 3.0) * 10.0)
			_rot("arm_back", -10.0)
			_rot("head", sin(t * 5.0) * 14.0)
			_rot("tail", -20.0)
			body_rot = sin(t * 5.0) * 8.0
			_stars.rotation.y = t * 4.0
			var i := 0
			for s: Sprite3D in _stars.get_children():
				var ang := t * 4.0 + i * TAU / 3.0
				s.position = Vector3(cos(ang) * 0.35, sin(t * 6.0 + i) * 0.05, sin(ang) * 0.35)
				i += 1
		_:
			_rot("leg_front", 0.0)
			_rot("leg_back", 0.0)
			_rot("arm_front", 6.0 + sin(t * 2.0) * 4.0)
			_rot("arm_back", -4.0 - sin(t * 2.0) * 4.0)
			_rot("head", sin(t * 1.5) * 4.0)
			_rot("tail", sin(t * 4.0) * 14.0)
			_rot("pickaxe", 10.0)
			body_y = sin(t * 3.0) * 2.0
	var body: Node3D = _pivots["body"]
	body.position.y = (72.0 + body_y) * UNIT
	_body_root.rotation.z = deg_to_rad(body_rot)
	# Upper body follows the torso bob.
	for part in ["head", "arm_front", "arm_back", "sack", "tail"]:
		var base_y: float = _base_y(part)
		_pivots[part].position.y = (base_y + body_y) * UNIT


func _base_y(part: String) -> float:
	for p: Array in RIGS[kind]["parts"]:
		if p[0] == part:
			return p[3].y
	return 0.0


static func _ease(x: float) -> float:
	return x * x * (3.0 - 2.0 * x)
