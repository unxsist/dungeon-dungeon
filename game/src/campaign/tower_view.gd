class_name TowerView
extends Node3D
## Hell, Inc.'s headquarters as a 3D cross-section of the ground: the career map's world
## (CampaignScreen renders it in a SubViewport with its own World3D). In Hell, promotion means
## going down: up top a drab office block on a night street (tower_surface), under it the earth cut
## open (tower_strata: bands of rock from the soil under the paving down to the ice), one basement
## level per mission carved into it, B1 to B12, each dressed for its theme
## (art/blender/tower.py, tower_floor_<theme>.glb), and at the bottom the core, the Executive
## Suite (tower_core). Locked levels are dark behind dust sheets and hazard tape, open ones lit,
## completed ones carry a brass plaque with the grade and stars by their nameplate.
##
## The player's paper imp rides an open brass elevator car down the shaft on the left: ride_to(n)
## closes the scissor gate, rides (the dial's needle and the camera follow), dings and opens the
## gate at level n, then emits `arrived`. Level 0 is the street, Campaign.count() + 1 the core.

signal arrived(n: int)
## A level passed (or reached) on the way: the level indicator follows it.
signal passing(n: int)

# The level frame (keep in step with art/blender/tower.py).
const ROOM_W := 8.5
const ROOM_D := 7.0
const ROOM_H := 5.2
const SLAB := 1.5
const FLOOR_H := ROOM_H + SLAB
## The ground is cut this far in front of the rooms (z = FACE is the cut face).
const FACE := 1.6
## B1's ceiling under the street, and the extra rock between B12 and the core.
const TOPSOIL := 4.0
const CORE_GAP := 3.0
## tower_strata is laid out for this many levels (tower.py COUNT).
const STRATA_LEVELS := 12
const SHAFT_X1 := -ROOM_W - 0.6
const SHAFT_X0 := SHAFT_X1 - 5.4
const CAR_X := (SHAFT_X0 + SHAFT_X1) / 2.0
const LEFT := SHAFT_X0 - 0.8
const RIGHT := ROOM_W + 0.8
const MID_X := (LEFT + RIGHT) / 2.0
const CAR_H := 3.7
## The highest the camera looks (the street building fills the top of the view), and the top of
## everything (the aerial on the roof) for the overview.
const SURFACE_LOOK := 6.0
const SURFACE_TOP := 19.0
## Floor themes in campaign order: the fallback for missions without a `theme` key.
const THEMES: Array[String] = ["limbo", "sloth", "gluttony", "lust", "heresy", "envy", "wrath", "lava",
	"greed", "pride", "fraud", "frozen"]
## Region words that name a theme (missions from before the `theme` key).
const REGION_THEMES := {"limbo": "limbo", "sloth": "sloth", "glutton": "gluttony", "lust": "lust",
	"heresy": "heresy", "envy": "envy", "wrath": "wrath", "lava": "lava", "greed": "greed", "pride": "pride",
	"fraud": "fraud", "frozen": "frozen"}
## light_<kind>_<n> markers in the models -> lamp colour, energy and (optionally) range.
const LIGHTS := {
	"warm": [Color(1.0, 0.78, 0.5), 1.6], "cold": [Color(0.78, 0.88, 1.0), 1.5], "dim": [Color(1.0, 0.6, 0.45), 1.2],
	"pink": [Color(1.0, 0.5, 0.68), 1.6], "fire": [Color(1.0, 0.55, 0.2), 1.9], "green": [Color(0.75, 1.0, 0.6), 1.4],
	"red": [Color(1.0, 0.4, 0.3), 1.5], "lava": [Color(1.0, 0.42, 0.12), 2.0], "spot": [Color(1.0, 0.92, 0.72), 1.6],
	"car": [Color(1.0, 0.85, 0.6), 1.0], "ice": [Color(0.62, 0.82, 1.0), 1.7],
	"street": [Color(1.0, 0.68, 0.36), 2.2, 13.0],
}
## Render layers: each level's lamps light only that level (three layers in turn, so a lamp
## never reaches through the slab into the next one); the street, the car and the rock have their
## own.
const LAYER_LOBBY := 1 << 5
const LAYER_CAR := 1 << 6
const LAYER_STRATA := 1 << 7


static func floor_layer(n: int) -> int:
	return 1 << (2 + posmod(n, 3))


## The camera's view height in world units (about four levels) and its tilt.
const VIEW_H := 31.0
const FOV := 30.0
const PITCH := -7.0

var career: Dictionary = {}
var camera: Camera3D
var car: Node3D
var imp: PaperPuppet
## The level the car stopped at last (it may be riding away from it).
var car_floor := 1
## The level the car is heading for.
var target_floor := 1
var riding := false
var hovered := -1
## 1: the camera frames the whole cross-section; 0: it follows the car.
var overview := 0.0
## 1: the camera looks at the street; 0: at the car. The screen glides from 1 to 0 when it opens
## (glide_in()): down from the street to wherever the car is.
var descent := 0.0
## A level built still under excavation although it is open (unveil() reveals it), and a
## completed level whose plaque isn't up yet (stamp_plaque()): the return from a won mission.
var veiled := 0
var stamped := 0
## Dev/art review: level n wears themes[n - 1] instead of its mission's (--campaign-themes).
var themes: Array = []

var _floors: Dictionary = {}      # n -> {node, lights: [OmniLight3D], label: Label3D, state, spill: Color}
var _gate: Node3D
var _needle: Node3D
var _wheel: Node3D
var _cable: MeshInstance3D
var _cable_top := 16.0
var _dim: ShaderMaterial
var _strata: ShaderMaterial
var _ride: Tween
var _gate_open := 1.0
var _shown_floor := -1
var _cam_y := 0.0
var _zoom := 1.0
var _t := 0.0
var _bank: SoundBank
var _hum: AudioStreamPlayer
var _players: Array[AudioStreamPlayer] = []


## The theme of mission n: its `theme` key, else a word of its region, else the campaign order.
static func theme_of(n: int) -> String:
	if n >= 1 and n <= Campaign.count():
		var t := String(Campaign.MISSIONS[n - 1].get("theme", ""))
		if t != "":
			return t
		var region := String(Campaign.level(n)["mission"].get("region", "")).to_lower()
		for word: String in REGION_THEMES:
			if region.contains(word):
				return REGION_THEMES[word]
		if n <= THEMES.size():
			return THEMES[n - 1]
	return "office"


## The floor of level n: 0 is the street, 1..count() the basement levels going down, count() + 1
## the core (a little deeper again).
static func floor_y(n: int) -> float:
	if n <= 0:
		return 0.0
	var c := Campaign.count()
	var y := -(TOPSOIL + ROOM_H) - (mini(n, c) - 1) * FLOOR_H
	if n > c:
		y -= FLOOR_H + CORE_GAP
	return y


## The level at height y as a fraction (0: the street, 1: B1, ... count() + 1: the core).
static func level_at(y: float) -> float:
	var c := Campaign.count()
	if y >= floor_y(1):
		return clampf((floor_y(0) - y) / (floor_y(0) - floor_y(1)), 0.0, 1.0)
	if y >= floor_y(c):
		return 1.0 + (floor_y(1) - y) / FLOOR_H
	return minf(float(c) + (floor_y(c) - y) / (floor_y(c) - floor_y(c + 1)), float(c + 1))


## "done", "open" or "locked".
func state_of(n: int) -> String:
	if n > Campaign.count():
		return "done" if Campaign.next_mission(career) > Campaign.count() else "locked"
	if (career["completed"] as Dictionary).has(n):
		return "done"
	return "open" if Campaign.is_open(career, n) else "locked"


func top_floor() -> int:
	return Campaign.count() + 1


# --- Building -------------------------------------------------------------------------

## Build the cross-section for a career with the car stopped at level `at`.
func setup(c: Dictionary, at: int, veil := 0, stamp := 0) -> void:
	career = c
	veiled = veil
	stamped = stamp
	_bank = SoundBank.new()
	_dim = ShaderMaterial.new()
	_dim.shader = load("res://shaders/tower_dim.gdshader")
	_build_environment()
	_build_backdrop()
	_build_strata()
	var street := Models.instance("tower_surface")
	street.name = "Surface"
	add_child(street)
	_sign(street)
	_set_layers(street, LAYER_LOBBY)
	_add_lights(street, 0, true, LAYER_LOBBY | LAYER_CAR)
	_wheel = street.find_child("Wheel", true, false) as Node3D
	if _wheel:
		_cable_top = _wheel.position.y - 1.1
	for n in range(1, Campaign.count() + 1):
		_build_floor(n)
	_build_floor(top_floor())
	_build_car()
	car_floor = clampi(at, 0, top_floor())
	target_floor = car_floor
	car.position.y = floor_y(car_floor)
	_cam_y = _cam_target()
	_place_camera()
	_set_needle(level_at(car.position.y))
	_set_gate(1.0)
	_shown_floor = car_floor


## A single level of a theme, lit, with a close camera (TowerPhotos).
func setup_photo(theme: String) -> void:
	career = {"completed": {}, "grades": {}, "stars": {}, "times": {}, "last": 1}
	_dim = ShaderMaterial.new()
	_dim.shader = load("res://shaders/tower_dim.gdshader")
	_build_environment()
	var node := Models.instance("tower_floor_" + theme if Models.exists("tower_floor_" + theme) else "tower_floor_office")
	add_child(node)
	_set_layers(node, floor_layer(1))
	_add_lights(node, 1, true, floor_layer(1))
	# The level above's slab (in the map, the next model up) as the ceiling.
	var ceiling := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(ROOM_W * 2.0 + 2.0, SLAB, ROOM_D + 2.0)
	ceiling.mesh = bm
	var cm := StandardMaterial3D.new()
	cm.albedo_color = Color(0.2, 0.19, 0.2)
	ceiling.material_override = cm
	ceiling.position = Vector3(0.0, ROOM_H + SLAB / 2.0, -ROOM_D / 2.0)
	add_child(ceiling)
	camera.fov = 46.0
	camera.position = Vector3(0.4, ROOM_H * 0.62, 3.6)
	camera.look_at(Vector3(0.4, ROOM_H * 0.42, -ROOM_D * 0.55))


## Rebuild the levels' states (after the career changed, e.g. a reset).
func refresh(c: Dictionary) -> void:
	career = c
	for n: int in _floors.keys():
		(_floors[n]["node"] as Node).queue_free()
	_floors.clear()
	for n in range(1, Campaign.count() + 1):
		_build_floor(n)
	_build_floor(top_floor())


func _build_environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sm := ShaderMaterial.new()
	sm.shader = load("res://shaders/tower_sky.gdshader")
	sky.sky_material = sm
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.48, 0.48, 0.62)
	env.ambient_light_energy = 0.42
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.05
	env.glow_enabled = true
	env.glow_intensity = 0.5
	env.glow_bloom = 0.02
	env.glow_hdr_threshold = 1.0
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.05
	env.adjustment_contrast = 1.05
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	# A cool key light from the upper left (the night), and a warm one from below (the heat
	# underground).
	var key := DirectionalLight3D.new()
	key.light_color = Color(0.88, 0.9, 1.0)
	key.light_energy = 0.55
	key.rotation = Vector3(deg_to_rad(-38), deg_to_rad(-24), 0)
	key.shadow_enabled = true
	key.shadow_opacity = 0.6
	key.directional_shadow_max_distance = 120.0
	key.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	add_child(key)
	var under := DirectionalLight3D.new()
	under.light_color = Color(1.0, 0.42, 0.18)
	under.light_energy = 0.3
	under.rotation = Vector3(deg_to_rad(35), deg_to_rad(15), 0)
	add_child(under)
	camera = Camera3D.new()
	camera.fov = FOV
	camera.near = 1.0
	camera.far = 700.0
	camera.current = true
	add_child(camera)


## The city on the horizon behind the street: low hills, plain office blocks, lit windows.
func _build_backdrop() -> void:
	if not Models.exists("tower_skyline"):
		return
	var sky := Models.instance("tower_skyline")
	add_child(sky)
	var layers := {"Far": [Vector3(0, -2.0, -420.0), 2.4, Color(0.07, 0.075, 0.13)],
		"Mid": [Vector3(0, -1.0, -230.0), 1.25, Color(0.04, 0.045, 0.08)],
		"Windows": [Vector3(0, -1.0, -230.0), 1.25, Color(1.0, 0.72, 0.4)]}
	for name: String in layers:
		var n := sky.find_child(name, true, false) as Node3D
		if not n:
			continue
		var spec: Array = layers[name]
		n.position = spec[0] + Vector3(MID_X, 0, 0)
		n.scale = Vector3.ONE * float(spec[1])
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = spec[2]
		for mi: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false) + ([n] if n is MeshInstance3D else []):
			mi.material_override = m
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## The cut face of the ground (one node per depth band), drawn by the strata shader.
func _build_strata() -> void:
	if not Models.exists("tower_strata"):
		return
	_strata = ShaderMaterial.new()
	_strata.shader = load("res://shaders/tower_strata.gdshader")
	_strata.set_shader_parameter("room_x0", -ROOM_W)
	_strata.set_shader_parameter("room_x1", ROOM_W)
	_strata.set_shader_parameter("room_h", ROOM_H)
	_strata.set_shader_parameter("shaft", Vector2(SHAFT_X0, SHAFT_X1))
	_strata.set_shader_parameter("face_z", FACE)
	var rock := Models.instance("tower_strata")
	rock.name = "Strata"
	add_child(rock)
	for mi: MeshInstance3D in rock.find_children("*", "MeshInstance3D", true, false):
		mi.layers = LAYER_STRATA
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for s in mi.mesh.get_surface_count():
			var m := mi.get_active_material(s)
			if m and m.resource_name == "strata":
				mi.set_surface_override_material(s, _strata)
	_add_lights(rock, 0, true, LAYER_STRATA)


func _build_floor(n: int) -> void:
	var top := n > Campaign.count()
	var theme := String(themes[n - 1]) if n - 1 < themes.size() else theme_of(n)
	var model := "tower_core" if top else "tower_floor_" + theme
	if not Models.exists(model):
		model = "tower_floor_office"
	var node := Models.instance(model)
	node.name = "Floor%d" % n
	node.position.y = floor_y(n)
	add_child(node)
	var state := state_of(n)
	var look := "locked" if n == veiled else state
	var info := {"node": node, "state": state, "lights": [] as Array[OmniLight3D], "glow": 0.0 if n == veiled else 1.0}
	_floors[n] = info
	if look == "locked" and not top:
		for mi: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
			if not mi.name.begins_with("flame"):
				mi.material_overlay = _dim
			else:
				mi.visible = false
		if not top and Models.exists("tower_tape"):
			var tape := Models.instance("tower_tape")
			tape.name = "Tape"
			node.add_child(tape)
			_sheets(tape)
			var sign := _label("UNDER\nEXCAVATION", Vector3(0, 1.85, 0.12), 0.0052, Color(UiTheme.DEEP_RED), 0)
			tape.add_child(sign)
			info["tape"] = tape
	_set_layers(node, floor_layer(n))
	info["lights"] = _add_lights(node, n, state != "locked", floor_layer(n))
	var spill := Color(1.0, 0.78, 0.5)
	for m: Node in node.find_children("light_*", "", true, false):
		spill = (LIGHTS.get(String(m.name).split("_")[1], LIGHTS["warm"]) as Array)[0]
		break
	info["spill"] = spill
	_band(node, n, look)


## Put every mesh of a model on these render layers (its lamps light only them).
func _set_layers(node: Node3D, bits: int) -> void:
	for vi: VisualInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		vi.layers = bits


## Dust sheets are see-through.
func _sheets(tape: Node3D) -> void:
	for mi: MeshInstance3D in tape.find_children("*", "MeshInstance3D", true, false):
		for s in mi.mesh.get_surface_count():
			var m := mi.get_active_material(s) as StandardMaterial3D
			if m and m.resource_name.begins_with("sheet"):
				var c: StandardMaterial3D = m.duplicate()
				c.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				c.albedo_color = Color(0.62, 0.6, 0.66, 0.38)
				c.next_pass = null
				c.cull_mode = BaseMaterial3D.CULL_DISABLED
				mi.set_surface_override_material(s, c)
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## OmniLights at the model's light_<kind>_<n> markers.
func _add_lights(node: Node3D, _n: int, lit: bool, mask: int) -> Array[OmniLight3D]:
	var out: Array[OmniLight3D] = []
	if not lit:
		return out
	for m: Node in node.find_children("light_*", "", true, false):
		var kind := String(m.name).split("_")[1] if String(m.name).split("_").size() > 1 else "warm"
		var spec: Array = LIGHTS.get(kind, LIGHTS["warm"])
		var l := OmniLight3D.new()
		l.light_color = spec[0]
		l.light_energy = float(spec[1])
		l.omni_range = float(spec[2]) if spec.size() > 2 else 9.0
		l.omni_attenuation = 1.3
		l.light_cull_mask = mask
		l.set_meta("energy", float(spec[1]))
		(m as Node3D).add_child(l)
		out.append(l)
	return out


## The nameplates under a level, on the cut face: its number (B1..), its region and, when
## completed, the grade plaque beside them.
func _band(node: Node3D, n: int, state: String) -> void:
	var y := -SLAB / 2.0
	var z := FACE + 0.18
	var top := n > Campaign.count()
	var locked := state == "locked"
	var gold := Color(1.0, 0.8, 0.36) if not locked else Color(0.5, 0.4, 0.32)
	var num := _label(level_name(n), Vector3(SHAFT_X1 + 0.9, y, z), 0.0075, gold, 0)
	node.add_child(num)
	_floors[n]["num"] = num
	var text := "EXECUTIVE SUITE" if top else String(Campaign.level(n)["mission"].get("region", "")).to_upper()
	var name := _label(text, Vector3((SHAFT_X1 + RIGHT) / 2.0 - 0.6, y, z), 0.0064,
		Color(0.98, 0.9, 0.74) if not locked else Color(0.46, 0.38, 0.36), 0)
	name.name = "BandName"
	node.add_child(name)
	_floors[n]["label"] = name
	if state == "done" and not top and Models.exists("tower_plaque"):
		var plaque := Models.instance("tower_plaque")
		plaque.position = Vector3(RIGHT - 2.1, y, FACE + 0.06)
		node.add_child(plaque)
		_floors[n]["plaque"] = plaque
		if n == stamped:
			plaque.scale = Vector3.ONE * 0.01
		var g := String(career["grades"].get(n, ""))
		plaque.add_child(_label(g, Vector3(-0.75, 0.0, 0.14), 0.0075, Color(1.0, 0.32, 0.22), 0))
		var stars := int(career["stars"].get(n, 1))
		for i in 3:
			var s := Sprite3D.new()
			s.texture = CampaignArt.tex("star" if i < stars else "star_empty")
			s.pixel_size = 0.42 / maxf(1.0, float(s.texture.get_width())) if s.texture else 0.01
			s.position = Vector3(0.05 + i * 0.42, 0.0, 0.13)
			s.shaded = false
			s.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
			plaque.add_child(s)


## What the lift calls a level: G (the street), B1..B12, HQ (the core).
static func level_name(n: int) -> String:
	if n <= 0:
		return "G"
	if n > Campaign.count():
		return "HQ"
	return "B%d" % n


func _label(text: String, at: Vector3, px: float, color: Color, outline: int) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font = UiTheme.font("title")
	l.font_size = 72
	l.pixel_size = px
	l.modulate = color
	l.outline_size = outline
	l.outline_modulate = Color(0.1, 0.03, 0.03)
	l.position = at
	l.shaded = false
	l.double_sided = false
	l.line_spacing = -18.0
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return l


## HELL, INC. on the street building's sign board.
func _sign(street: Node3D) -> void:
	var at := street.find_child("sign_1", true, false) as Node3D
	var l := _label("HELL, INC.", (at.position if at else Vector3(-4.5, 4.7, 0.2)) + Vector3(0, 0, 0.02), 0.0072,
		Color(1.0, 0.86, 0.6), 0)
	street.add_child(l)


func _build_car() -> void:
	car = Node3D.new()
	car.name = "Car"
	car.position = Vector3(CAR_X, 0, 0)
	add_child(car)
	var body := Models.instance("tower_car")
	car.add_child(body)
	_gate = body.find_child("Gate", true, false) as Node3D
	_needle = body.find_child("Needle", true, false) as Node3D
	_set_layers(body, LAYER_CAR)
	_add_lights(body, 0, true, LAYER_CAR)
	imp = PaperPuppet.new(Defs.Creature.IMP)
	imp.position = Vector3(0.2, 0.05, -1.8)
	car.add_child(imp)
	imp.set_tie(true, UiTheme.RED)
	imp.set_facing(1.0)
	# The hoist cable up to the winding wheel in the motor room on the roof.
	_cable = MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.09, 1.0, 0.09)
	_cable.mesh = bm
	var cm := StandardMaterial3D.new()
	cm.albedo_color = Color(0.12, 0.1, 0.1)
	_cable.material_override = cm
	add_child(_cable)


# --- The ride --------------------------------------------------------------------------

## Send the car to level n (0: the street .. top_floor(): the core). Retargets a ride already
## under way.
func ride_to(n: int) -> void:
	n = clampi(n, 0, top_floor())
	if n == target_floor and (riding or is_equal_approx(car.position.y, floor_y(n))):
		return
	target_floor = n
	if _ride:
		_ride.kill()
	_ride = create_tween()
	if _gate_open > 0.02:
		sfx("elevator_gate", -2.0)
		_ride.tween_method(_set_gate, _gate_open, 0.0, 0.3 * _gate_open)
	var from := car.position.y
	var to := floor_y(n)
	var dur := clampf(0.55 + absf(to - from) / FLOOR_H * 0.28, 0.6, 3.0)
	_ride.tween_callback(func() -> void:
		riding = true
		_hum_start())
	_ride.tween_method(_set_car_y, from, to, dur).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_ride.tween_callback(_arrive.bind(n))
	_ride.tween_method(_set_gate, 0.0, 1.0, 0.45).set_delay(0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func _arrive(n: int) -> void:
	riding = false
	car_floor = n
	_hum_stop()
	sfx("elevator_ding")
	sfx("elevator_gate", -4.0)
	if imp:
		var tw := create_tween()
		tw.tween_property(imp, "hop", 0.45, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_property(imp, "hop", 0.0, 0.2).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_shown_floor = n
	passing.emit(n)
	arrived.emit(n)


## The excavation of a veiled level is done: the tape drops away, the dimming lifts and the lamps
## fade up.
func unveil(n: int) -> void:
	if not _floors.has(n) or n != veiled:
		return
	veiled = 0
	var info: Dictionary = _floors[n]
	var node: Node3D = info["node"]
	sfx("spell_unlocked")
	var tape: Node3D = info.get("tape")
	if tape:
		info.erase("tape")
		var tw := create_tween()
		tw.tween_property(tape, "position:y", -ROOM_H, 0.55).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
		tw.tween_callback(tape.queue_free)
	for mi: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		mi.material_overlay = null
		mi.visible = true
	var lit := create_tween()
	lit.tween_method(func(v: float) -> void: info["glow"] = v, 0.0, 1.0, 0.9).set_delay(0.25)
	(info["num"] as Label3D).modulate = Color(1.0, 0.8, 0.36)
	(info["label"] as Label3D).modulate = Color(0.98, 0.9, 0.74)


## The grade plaque of a just-completed level is stamped on beside its nameplate.
func stamp_plaque(n: int) -> void:
	if not _floors.has(n) or not _floors[n].has("plaque"):
		return
	stamped = 0
	var plaque: Node3D = _floors[n]["plaque"]
	sfx("ui_stamp")
	plaque.scale = Vector3.ONE * 1.6
	var tw := create_tween()
	tw.tween_property(plaque, "scale", Vector3.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## Jump there at once (no ride).
func place_at(n: int) -> void:
	if _ride:
		_ride.kill()
	riding = false
	car_floor = clampi(n, 0, top_floor())
	target_floor = car_floor
	_set_car_y(floor_y(car_floor))
	_set_gate(1.0)


func _set_car_y(y: float) -> void:
	car.position.y = y
	var lv := level_at(y)
	var f := roundi(lv)
	_set_needle(lv)
	if f != _shown_floor and absf(y - floor_y(f)) < FLOOR_H * 0.3:
		_shown_floor = f
		passing.emit(f)
		if riding and f != target_floor:
			sfx("elevator_click", -10.0)


func _set_gate(open: float) -> void:
	_gate_open = open
	if _gate:
		_gate.scale.x = lerpf(1.0, 0.1, open)


func _set_needle(f: float) -> void:
	if _needle:
		_needle.rotation.z = deg_to_rad(lerpf(80.0, -80.0, clampf(f / float(top_floor()), 0.0, 1.0)))


## A shake of the car: "that level is closed".
func refuse() -> void:
	sfx("ui_error")
	var x := car.position.x
	var tw := create_tween()
	for i in 4:
		tw.tween_property(car, "position:x", x + (0.12 if i % 2 == 0 else -0.12), 0.05)
	tw.tween_property(car, "position:x", x, 0.05)


# --- Camera, hover, picking ------------------------------------------------------------------

## The height the camera looks at: the car's room, but never above the street (the building then
## fills the top of the view).
func _cam_target() -> float:
	return minf(car.position.y + ROOM_H * 0.42, SURFACE_LOOK)


func _place_camera() -> void:
	var view_h := VIEW_H * _zoom
	var look := _cam_y
	if descent > 0.0:
		# Down from the street: pulled back a little on the way.
		var d := descent * descent * (3.0 - 2.0 * descent)
		look = lerpf(look, SURFACE_LOOK, d)
		view_h *= 1.0 + 0.22 * sin(PI * d)
	if overview > 0.0:
		# Everything, from the Chairman's eyes to the aerial on the roof (with a little sky).
		var bottom := floor_y(top_floor()) - 10.0
		var top := SURFACE_TOP + 5.0
		var t := overview * overview * (3.0 - 2.0 * overview)
		view_h = lerpf(view_h, (top - bottom) * 1.04, t)
		look = lerpf(look, (top + bottom) / 2.0, t)
	var dist := (view_h * 0.5) / tan(deg_to_rad(FOV * 0.5))
	var pitch := deg_to_rad(PITCH)
	camera.position = Vector3(MID_X, look - sin(pitch) * dist, cos(pitch) * dist)
	camera.rotation = Vector3(pitch, 0, 0)


## Open at the street and glide down to the car.
func glide_in(delay := 0.25, duration := 1.5) -> void:
	descent = 1.0
	var tw := create_tween()
	tw.tween_interval(delay)
	tw.tween_property(self, "descent", 0.0, duration).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


func set_hovered(n: int) -> void:
	if n == hovered:
		return
	hovered = n
	for k: int in _floors:
		var l: Label3D = _floors[k].get("label")
		if l and _floors[k]["state"] != "locked" and k != veiled:
			l.modulate = Color(1.0, 0.82, 0.36) if k == n else Color(0.98, 0.9, 0.74)


## The level under a point of the viewport (pixels): 1..count, top_floor() for the core, 0 for
## the street, -1 for nothing.
func floor_at(screen: Vector2) -> int:
	if not camera:
		return -1
	var o := camera.project_ray_origin(screen)
	var d := camera.project_ray_normal(screen)
	if absf(d.z) < 0.0001:
		return -1
	var t := -o.z / d.z
	var p := o + d * t
	if p.x < LEFT - 0.5 or p.x > RIGHT + 0.5:
		return -1
	if p.y > floor_y(1) + ROOM_H:
		return 0 if p.y < SURFACE_TOP else -1
	for n in range(1, top_floor() + 1):
		if p.y >= floor_y(n) - SLAB and p.y < floor_y(n) + ROOM_H:
			return n
	return -1


## Where a level's centre right edge lands on the viewport (pixels), for UI anchoring.
func band_point(n: int) -> Vector2:
	return camera.unproject_position(Vector3(RIGHT, floor_y(n) + ROOM_H * 0.5, 0.0))


func _process(delta: float) -> void:
	if not camera or not car:
		return
	_t += delta
	var k := 1.0 - exp(-delta * (5.0 if riding else 3.5))
	_cam_y = lerpf(_cam_y, _cam_target(), k)
	_zoom = lerpf(_zoom, 1.1 if riding else 1.0, 1.0 - exp(-delta * 2.5))
	_place_camera()
	var down := floor_y(target_floor) < car.position.y
	if _wheel and riding:
		_wheel.rotation.z += delta * 3.0 * (1.0 if down else -1.0)
	if _cable:
		var bottom := car.position.y + CAR_H + 1.3
		_cable.position = Vector3(CAR_X, (_cable_top + bottom) / 2.0, -1.6)
		_cable.scale.y = maxf(0.01, _cable_top - bottom)
	if _hum and _hum.playing:
		# The hum drops as the car goes deeper.
		_hum.pitch_scale = lerpf(1.0, 0.72, clampf(level_at(car.position.y) / float(top_floor()), 0.0, 1.0))
	# Lamps flicker a little; the hovered open level brightens.
	for n: int in _floors:
		var boost := (1.3 if n == hovered else 1.0) * float(_floors[n].get("glow", 1.0))
		for l: OmniLight3D in _floors[n]["lights"]:
			var e := float(l.get_meta("energy", 1.0))
			l.light_energy = e * boost * (1.0 + 0.04 * sin(_t * 7.0 + n * 1.7))
	_update_strata()


## The rock around the lit levels glows in their lamps' colour (the shader's spill).
func _update_strata() -> void:
	if not _strata:
		return
	var lv := PackedVector4Array()
	var sp := PackedVector4Array()
	for n in range(1, top_floor() + 1):
		if not _floors.has(n):
			continue
		var info: Dictionary = _floors[n]
		var lit := 0.0 if (info["lights"] as Array).is_empty() else float(info.get("glow", 1.0))
		lit *= 1.35 if n == hovered else 1.0
		lv.append(Vector4(floor_y(n), lit, 0.0, 0.0))
		var c: Color = info.get("spill", Color(1.0, 0.78, 0.5))
		sp.append(Vector4(c.r, c.g, c.b, 1.0))
	_strata.set_shader_parameter("levels", lv)
	_strata.set_shader_parameter("spill", sp)
	_strata.set_shader_parameter("level_count", lv.size())
	_strata.set_shader_parameter("car_y", car.position.y)


# --- Sound -------------------------------------------------------------------------------

func sfx(id: String, vol_db := 0.0) -> void:
	if not _bank or not is_inside_tree():
		return
	var streams := _bank.variants(id)
	if streams.is_empty():
		return
	var p: AudioStreamPlayer = null
	for q in _players:
		if not q.playing:
			p = q
			break
	if not p:
		if _players.size() >= 6:
			p = _players[0]
		else:
			p = AudioStreamPlayer.new()
			add_child(p)
			_players.append(p)
	var d := SoundBank.def(id)
	p.stream = streams[randi() % streams.size()]
	p.bus = String(d.get("bus", "SFX")) if AudioServer.get_bus_index(String(d.get("bus", "SFX"))) >= 0 else "Master"
	p.volume_db = float(d.get("vol", -8.0)) + vol_db
	p.pitch_scale = 1.0 + randf_range(-1.0, 1.0) * float(d.get("pitch", 0.0))
	p.play()


func _hum_start() -> void:
	if not _bank:
		return
	var streams := _bank.variants("elevator_hum")
	if streams.is_empty():
		return
	if not _hum:
		_hum = AudioStreamPlayer.new()
		_hum.bus = "UI" if AudioServer.get_bus_index("UI") >= 0 else "Master"
		add_child(_hum)
	if _hum.playing:
		return
	_hum.stream = streams[0]
	_hum.volume_db = float(SoundBank.def("elevator_hum").get("vol", -14.0))
	_hum.play()


func _hum_stop() -> void:
	if _hum and _hum.playing:
		var tw := create_tween()
		tw.tween_property(_hum, "volume_db", -40.0, 0.35)
		tw.tween_callback(_hum.stop)
