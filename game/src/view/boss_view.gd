class_name BossView
extends Node3D
## The Boss: a giant demon CEO, asleep at his desk on the Heart tile (one per keeper; Props
## builds him behind the desk model). A paper puppet with its own small rig (the parts come from
## the art notesboss_build.py: assets/puppets/boss/), turned towards the camera like the creatures.
##
## Moods: asleep (breathing, nodding, snore Zs), awake and annoyed, angry (woken by a hit: he
## jolts up, shakes a fist and the phone rattles), hurt (the hit face when he is badly damaged)
## and defeated (slumped, crying, a FIRED stamp). He dozes off again a while after the last hit.
## Damage (0..1) loosens his tie and makes him sweat. The tie wears the owner's colour.

enum Mood { ASLEEP, AWAKE, ANGRY, HURT, DEFEATED }

const DIR := "res://assets/puppets/boss/"
## World units per texture pixel (the torso is ~600 px: a 4.4-unit-wide CEO).
const PX := 0.0072
## Height of the torso's top (the collar) above the seat point on the desk top.
const COLLAR_Y := 2.8
const LAYER_GAP := 0.02
const SIL_Z := -0.05
const LEAN := 0.3   ## like PaperPuppet.CAMERA_LEAN
## Part layout in texture pixels relative to the collar (x right, y up): [part, x, y, layer, deg].
const LAYOUT := [
	["torso", 0.0, 0.0, 0.0, 0.0],
	["tie", 0.0, -18.0, 0.5, 0.0],
	["head", 0.0, -62.0, 1.0, 0.0],
	["arm_r", -222.0, -70.0, 2.0, 14.0],
	["arm_l", 222.0, -70.0, 2.0, -14.0],
]
## His forearms rest on the desk, towards the camera: the arms are squashed (foreshortened).
const ARM_REST := Vector3(0.95, 0.62, 1.0)
const FACES := {Mood.ASLEEP: "head", Mood.AWAKE: "head_awake", Mood.ANGRY: "head_angry", Mood.HURT: "head_hurt",
	Mood.DEFEATED: "head_defeated"}
## Seconds of quiet after the last hit before he is merely annoyed, and before he dozes off.
const CALM_AFTER := 3.0
const SLEEP_AFTER := 14.0

var mood := Mood.ASLEEP
var damage := 0.0
var defeated := false

var _lean: Node3D
var _rig: Node3D
var _pivots: Dictionary = {}   # part -> Node3D
var _sprites: Dictionary = {}  # part -> Sprite3D
var _sils: Dictionary = {}     # part -> Sprite3D
var _base: Dictionary = {}     # part -> Vector3
var _textures: Dictionary = {} # face name -> [tex, sil]
var _stamp: Sprite3D
var _sweat: CPUParticles3D
var _t := 0.0
var _since_hit := 1000.0
var _jolt := 0.0
var _slump := 0.0
var _z_timer := 1.0


func _init(color: Color = Color.WHITE) -> void:
	_lean = Node3D.new()
	add_child(_lean)
	_rig = Node3D.new()
	_rig.position.y = COLLAR_Y
	_lean.add_child(_rig)
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DIR + "boss.json"))
	var parts: Dictionary = data["parts"]
	for l: Array in LAYOUT:
		var part: String = l[0]
		var d: Dictionary = parts[part]
		var pivot := Node3D.new()
		pivot.name = part
		pivot.position = Vector3(float(l[1]) * PX, float(l[2]) * PX, float(l[3]) * LAYER_GAP)
		pivot.rotation.z = deg_to_rad(float(l[4]))
		_rig.add_child(pivot)
		_pivots[part] = pivot
		_base[part] = pivot.position
		var size := Vector2(d["size"][0], d["size"][1])
		var pv := Vector2(d["pivot"][0], d["pivot"][1])
		var offset := Vector2(size.x * 0.5 - pv.x, pv.y - size.y * 0.5)
		var s := _sprite(DIR + part + ".png", offset, false)
		pivot.add_child(s)
		_sprites[part] = s
		var sil := _sprite(DIR + part + "_sil.png", offset, true)
		sil.position.z = SIL_Z - float(l[3]) * LAYER_GAP
		pivot.add_child(sil)
		_sils[part] = sil
	(_sprites["tie"] as Sprite3D).modulate = color.lerp(Color.WHITE, 0.08)
	for face: String in FACES.values():
		_textures[face] = [PaperPuppet.texture(DIR + face + ".png"), PaperPuppet.texture(DIR + face + "_sil.png")]

	_stamp = Sprite3D.new()
	_stamp.texture = PaperPuppet.texture(DIR + "stamp.png")
	_stamp.material_override = PaperPuppet.paper_material(_stamp.texture)
	_stamp.pixel_size = PX * 0.75
	_stamp.position = Vector3(0, -150.0 * PX, 4.0 * LAYER_GAP)
	_stamp.rotation.z = 0.2
	_stamp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_stamp.visible = false
	_rig.add_child(_stamp)

	_sweat = CPUParticles3D.new()
	_sweat.amount = 6
	_sweat.lifetime = 1.0
	var drop := SphereMesh.new()
	drop.radius = 0.07
	drop.height = 0.2
	var dm := StandardMaterial3D.new()
	dm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dm.albedo_color = Color(0.55, 0.85, 1.0)
	drop.material = dm
	_sweat.mesh = drop
	_sweat.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_sweat.emission_box_extents = Vector3(1.4, 0.4, 0.1)
	_sweat.direction = Vector3(0, 1, 0)
	_sweat.spread = 50.0
	_sweat.initial_velocity_min = 1.0
	_sweat.initial_velocity_max = 2.0
	_sweat.gravity = Vector3(0, -6.0, 0)
	_sweat.position = Vector3(0, 220.0 * PX, 3.0 * LAYER_GAP)
	_sweat.emitting = false
	_sweat.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_rig.add_child(_sweat)
	_t = randf() * 10.0
	_apply_face()


func _sprite(path: String, offset: Vector2, sil: bool) -> Sprite3D:
	var s := Sprite3D.new()
	s.texture = PaperPuppet.texture(path)
	s.pixel_size = PX
	s.offset = offset
	s.material_override = PaperPuppet.silhouette_material(s.texture) if sil else PaperPuppet.paper_material(s.texture)
	s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return s


## Woken by a hit on the Heart (FX heart_hit / boss_wake).
func hit() -> void:
	if defeated:
		return
	_since_hit = 0.0
	_jolt = 1.0


func set_damage(fraction: float) -> void:
	damage = clampf(fraction, 0.0, 1.0)
	_sweat.emitting = damage > 0.35 and not defeated
	_sweat.amount = 4 + int(damage * 8.0)


func set_defeated(on: bool) -> void:
	if on == defeated:
		return
	defeated = on
	_sweat.emitting = false
	_stamp.visible = on
	if on:
		_stamp.scale = Vector3.ONE * 3.0
		var tw := create_tween()
		tw.tween_property(_stamp, "scale", Vector3.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)


## Asleep, merely annoyed, or fuming: what the snoring and grumbling sounds follow.
func is_asleep() -> bool:
	return mood == Mood.ASLEEP


func _apply_face() -> void:
	var want: String = FACES[mood]
	var tex: Array = _textures[want]
	var s: Sprite3D = _sprites["head"]
	if s.texture == tex[0]:
		return
	s.texture = tex[0]
	s.material_override = PaperPuppet.paper_material(tex[0])
	var sil: Sprite3D = _sils["head"]
	sil.texture = tex[1]
	sil.material_override = PaperPuppet.silhouette_material(tex[1])


func _update_mood() -> void:
	var m := Mood.ASLEEP
	if defeated:
		m = Mood.DEFEATED
	elif _since_hit < CALM_AFTER:
		m = Mood.HURT if damage > 0.5 else Mood.ANGRY
	elif _since_hit < SLEEP_AFTER:
		m = Mood.AWAKE
	if m != mood:
		mood = m
		_apply_face()


func _process(delta: float) -> void:
	_t += delta
	_since_hit += delta
	_jolt = move_toward(_jolt, 0.0, delta * 2.5)
	_slump = move_toward(_slump, 1.0 if defeated else 0.0, delta * 1.5)
	_update_mood()

	var cam := get_viewport().get_camera_3d()
	if cam:
		var cb := cam.global_transform.basis
		_lean.global_rotation = Vector3(cam.global_rotation.x * LEAN, atan2(cb.z.x, cb.z.z), 0.0)

	var head: Node3D = _pivots["head"]
	var torso: Node3D = _pivots["torso"]
	var arm_r: Node3D = _pivots["arm_r"]
	var arm_l: Node3D = _pivots["arm_l"]
	var tie: Node3D = _pivots["tie"]
	var hb: Vector3 = _base["head"]
	var rest_r := deg_to_rad(14.0)
	var rest_l := deg_to_rad(-14.0)
	var fist := mood == Mood.ANGRY or mood == Mood.HURT
	arm_r.scale = arm_r.scale.lerp(Vector3.ONE if fist else ARM_REST, minf(1.0, delta * 10.0))
	arm_l.scale = ARM_REST
	match mood:
		Mood.ASLEEP:
			# Slow breathing; every few breaths the head nods down and jerks back up.
			var breath := sin(_t * 1.3)
			var nod := pow(maxf(0.0, sin(_t * 0.31)), 6.0)
			torso.scale = Vector3(1.0 + breath * 0.012, 1.0 + breath * 0.02, 1.0)
			head.position = hb + Vector3(0, breath * 0.05 - nod * 0.28, 0)
			head.rotation.z = sin(_t * 0.31) * 0.06 + nod * 0.08
			arm_r.rotation.z = rest_r + breath * 0.01
			arm_l.rotation.z = rest_l - breath * 0.01
			_snore_zs(delta)
		Mood.ANGRY, Mood.HURT:
			# Furious: a jolt upwards, a shaking fist, quick heavy breathing.
			var shake := sin(_t * 38.0) * 0.04
			torso.scale = Vector3.ONE * (1.0 + _jolt * 0.06)
			head.position = hb + Vector3(shake * 0.5, _jolt * 0.35 + absf(sin(_t * 9.0)) * 0.06, 0)
			head.rotation.z = shake
			arm_r.rotation.z = -2.5 + sin(_t * 16.0) * 0.25
			arm_l.rotation.z = rest_l + sin(_t * 5.0) * 0.05
		Mood.AWAKE:
			# Glaring at whoever is in his office, tapping his claws.
			torso.scale = Vector3.ONE
			head.position = hb + Vector3(0, sin(_t * 1.6) * 0.03, 0)
			head.rotation.z = sin(_t * 0.8) * 0.05
			arm_r.rotation.z = rest_r + sin(_t * 10.0) * 0.03
			arm_l.rotation.z = rest_l
		Mood.DEFEATED:
			torso.scale = Vector3(1.0, 1.0 - _slump * 0.05, 1.0)
			head.position = hb + Vector3(0, -_slump * 0.45 + sin(_t * 7.0) * 0.015, 0)
			head.rotation.z = _slump * 0.12
			arm_r.rotation.z = rest_r - _slump * 0.12
			arm_l.rotation.z = rest_l + _slump * 0.12
	_rig.position.y = COLLAR_Y - _slump * 0.35
	# The worse it gets, the looser the tie.
	tie.rotation.z = damage * 0.25 + sin(_t * 2.0) * 0.02 * damage
	tie.position = (_base["tie"] as Vector3) + Vector3(damage * 0.12, -damage * 0.1, 0)


## Snore letters drift up from his head while he sleeps.
func _snore_zs(delta: float) -> void:
	_z_timer -= delta
	if _z_timer > 0.0:
		return
	_z_timer = 1.4
	var z := Label3D.new()
	z.text = "Z" if randf() < 0.6 else "z"
	z.font_size = 130
	z.outline_size = 30
	z.modulate = Color(0.85, 0.9, 1.0)
	z.outline_modulate = Color(0.1, 0.05, 0.2)
	z.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	z.pixel_size = 0.006
	z.position = Vector3(1.6, COLLAR_Y + 1.9, 0.3)
	_lean.add_child(z)
	var tw := z.create_tween().set_parallel(true)
	tw.tween_property(z, "position", z.position + Vector3(randf_range(0.6, 1.3), 2.0, 0), 2.6).set_trans(Tween.TRANS_SINE)
	tw.tween_property(z, "modulate:a", 0.0, 2.6).set_ease(Tween.EASE_IN)
	tw.tween_property(z, "outline_modulate:a", 0.0, 2.6).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(z.queue_free)
