class_name RoomLife
extends Node3D
## Makes room furniture feel alive. RoomDecor registers every prop it places; this node
## then drives the moving parts named in props.py (spin_/sway_/bob_/flame_), spawns a few
## CPU particles at the fx_ markers (steam, sparks, smoke, embers, sparkle, motes) and
## hands a small pool of key lights to the light_ markers nearest the camera.
## Shader animation (flames, coals, LEDs, lava lamps, magic) needs no CPU at all.
##
## Props react to use: a prop's "tiles" are where its users stand. While a creature works,
## eats or sleeps there, gears and orbs speed up, dummies and bags wobble harder, the forge
## flares (sparks, bigger flames, brighter light) and anvils throw sparks.

const MAX_LIGHTS := 6
const ACTIVITY_SEC := 0.25
const CULL_SEC := 0.5
const FX_RANGE := 70.0
## kind -> [colour, energy, range, flickers]
const LIGHTS := {
	"gold": [Color(1.0, 0.8, 0.4), 1.6, 9.0, false],
	"fire": [Color(1.0, 0.55, 0.22), 2.2, 10.0, true],
	"forge": [Color(1.0, 0.5, 0.15), 2.4, 11.0, true],
	"magic": [Color(0.5, 0.7, 1.0), 2.2, 10.0, false],
	"candle": [Color(1.0, 0.72, 0.4), 1.2, 7.0, true],
	"fun": [Color(0.85, 1.0, 0.95), 1.2, 10.0, false],
	"ring": [Color(1.0, 0.95, 0.85), 1.4, 11.0, false],
}
## Particle systems that only run while the prop is in use.
const ON_USE_FX := ["sparks"]

enum Move { SPIN, SWAY, BOB, FLAME }

var client: Client
var _props: Array[Dictionary] = []
var _lights: Array[OmniLight3D] = []
var _t := 0.0
var _activity_timer := 0.0
var _cull_timer := 0.0
var _busy: Dictionary = {}   # tile index -> true while a creature uses it

static var _tex_soft: Texture2D
static var _tex_star: Texture2D


func setup(c: Client) -> void:
	client = c
	if _lights.is_empty():
		for k in MAX_LIGHTS:
			var l := OmniLight3D.new()
			l.shadow_enabled = false
			l.visible = false
			l.omni_attenuation = 1.4
			add_child(l)
			_lights.append(l)


## Track a freshly placed prop. `tiles` are the tile indices whose users make it react.
func add(node: Node3D, model: String, tiles: Array) -> void:
	var entry := {"node": node, "model": model, "tiles": tiles, "use": 0.0, "movers": [], "fx": [], "lights": []}
	for n: Node in node.find_children("*", "", true, false):
		var parts := String(n.name).split("_")
		match parts[0]:
			"spin":
				_add_mover(entry, n, Move.SPIN, parts, float(parts[2]) if parts.size() > 2 else 30.0, 0.0)
			"sway":
				_add_mover(entry, n, Move.SWAY, parts, float(parts[2]) if parts.size() > 2 else 5.0,
					float(parts[3]) / 1000.0 if parts.size() > 3 else 2.0)
			"bob":
				_add_mover(entry, n, Move.BOB, parts, float(parts[1]) / 100.0 if parts.size() > 1 else 0.1,
					float(parts[2]) / 1000.0 if parts.size() > 2 else 2.0)
			"flame":
				_add_mover(entry, n, Move.FLAME, parts, 1.0, 1.0)
			"fx":
				if parts.size() > 1:
					_add_fx(entry, n as Node3D, parts[1])
			"light":
				if parts.size() > 1 and LIGHTS.has(parts[1]):
					entry["lights"].append({"marker": n, "kind": parts[1]})
	if entry["movers"].is_empty() and entry["fx"].is_empty() and entry["lights"].is_empty():
		return
	_props.append(entry)


func _add_mover(entry: Dictionary, n: Node, kind: Move, parts: PackedStringArray, a: float, period: float) -> void:
	var node := n as Node3D
	if not node:
		return
	var axis := Vector3.UP
	if kind == Move.SPIN or kind == Move.SWAY:
		axis = {"x": Vector3.RIGHT, "y": Vector3.UP, "z": Vector3.BACK}.get(parts[1], Vector3.UP)
	var h := float(hash(entry["node"].get_instance_id() + n.get_index())) / 4294967295.0
	entry["movers"].append({
		"n": node, "k": kind, "axis": axis, "a": a, "period": maxf(period, 0.1), "ph": h * TAU,
		"base": node.transform, "angle": h * TAU, "bounce": parts[parts.size() - 1] == "ball",
	})


func _add_fx(entry: Dictionary, marker: Node3D, kind: String) -> void:
	var p := _make_particles(kind)
	if not p:
		return
	marker.add_child(p)
	entry["fx"].append({"p": p, "kind": kind, "marker": marker})


func _process(delta: float) -> void:
	if not client or not client.is_ready():
		return
	_t += delta
	_activity_timer -= delta
	if _activity_timer <= 0.0:
		_activity_timer = ACTIVITY_SEC
		_update_activity()
	var cam := get_viewport().get_camera_3d()
	_cull_timer -= delta
	var cull := _cull_timer <= 0.0
	if cull:
		_cull_timer = CULL_SEC
		_props = _props.filter(func(e: Dictionary) -> bool: return is_instance_valid(e["node"]))
	var look := _look_point(cam)
	var light_spots: Array = []
	# POLISH: props out of FX_RANGE only update on the cull passes (twice a second); their light
	# markers stay candidates for the light pool from the last pass.
	if cull:
		_far_lights.clear()
	else:
		light_spots.append_array(_far_lights)
	for e in _props:
		if not is_instance_valid(e["node"]):
			continue
		var node: Node3D = e["node"]
		if not node.is_inside_tree():
			continue
		if not cull and not e.get("near", true):
			continue
		var target := 0.0
		for i: int in e["tiles"]:
			if _busy.has(i):
				target = 1.0
				break
		var near := node.global_position.distance_to(look) < FX_RANGE
		e["use"] = move_toward(e["use"], target, (delta if near or not cull else CULL_SEC) * 1.5)
		var use: float = e["use"]
		if near and node.visible:
			_animate(e, delta, use)
		if cull:
			for fx: Dictionary in e["fx"]:
				var p: CPUParticles3D = fx["p"]
				var on: bool = near and node.visible and (use > 0.3 or not ON_USE_FX.has(fx["kind"]))
				if p.emitting != on:
					p.emitting = on
		if node.visible:
			for l: Dictionary in e["lights"]:
				light_spots.append([l, use])
				if cull and not near:
					_far_lights.append([l, use])
		if cull:
			e["near"] = near
	_update_lights(light_spots, look)


var _far_lights: Array = []


func _animate(e: Dictionary, delta: float, use: float) -> void:
	for m: Dictionary in e["movers"]:
		var n: Node3D = m["n"]
		var base: Transform3D = m["base"]
		match m["k"]:
			Move.SPIN:
				m["angle"] = fmod(m["angle"] + deg_to_rad(m["a"]) * delta * (1.0 + 2.5 * use), TAU)
				n.transform = Transform3D(base.basis * Basis(m["axis"], m["angle"]), base.origin)
			Move.SWAY:
				var w := sin(TAU * _t / m["period"] * (1.0 + 0.8 * use) + m["ph"])
				n.transform = Transform3D(base.basis * Basis(m["axis"], deg_to_rad(m["a"]) * (1.0 + 2.0 * use) * w), base.origin)
			Move.BOB:
				var s := sin(TAU * _t / m["period"] + m["ph"])
				var y: float = (absf(s) * 2.0 - 1.0) * m["a"] if m["bounce"] else s * m["a"]
				n.transform = Transform3D(base.basis, base.origin + Vector3(0, y, 0))
			Move.FLAME:
				n.transform = Transform3D(base.basis.scaled(Vector3.ONE * (1.0 + 0.45 * use)), base.origin)


## Creatures busy on a tile (working, eating, sleeping, training) make its props react.
func _update_activity() -> void:
	_busy.clear()
	var g := client.state.grid
	for c: Creature in client.state.creatures.values():
		match c.state:
			Defs.CState.WORK, Defs.CState.EAT, Defs.CState.SLEEP:
				if g.in_bounds(c.tile):
					_busy[g.idx(c.tile)] = true
			Defs.CState.IDLE, Defs.CState.DOWN, Defs.CState.REINFORCE:
				# Rooms part: meetings, HR captives and fire fighting count as use too.
				if g.in_bounds(c.tile) and g.get_room(c.tile) in [Defs.Room.CONFERENCE, Defs.Room.HR_OFFICE, Defs.Room.SERVER] \
						and (c.state != Defs.CState.IDLE or RoomRules.meeting_on(client.state.tick)):
					_busy[g.idx(c.tile)] = true


## The ground point the camera looks at (where effects matter most).
func _look_point(cam: Camera3D) -> Vector3:
	if not cam:
		return Vector3.ZERO
	var o := cam.global_position
	var f := -cam.global_basis.z
	if f.y > -0.05:
		return o
	return o + f * (o.y / -f.y)


## Give the pool of key lights to the light markers nearest the camera's focus.
func _update_lights(spots: Array, look: Vector3) -> void:
	# QA: far markers are kept between cull passes; a room rebuilt since then freed some of them.
	spots = spots.filter(func(sp: Array) -> bool: return is_instance_valid(sp[0]["marker"]))
	spots.sort_custom(func(a: Array, b: Array) -> bool:
		return (a[0]["marker"] as Node3D).global_position.distance_squared_to(look) \
			< (b[0]["marker"] as Node3D).global_position.distance_squared_to(look))
	for k in _lights.size():
		var l := _lights[k]
		if k >= spots.size():
			l.visible = false
			continue
		var spot: Dictionary = spots[k][0]
		var use: float = spots[k][1]
		var spec: Array = LIGHTS[spot["kind"]]
		var marker: Node3D = spot["marker"]
		l.visible = true
		l.global_position = marker.global_position
		l.light_color = spec[0]
		l.omni_range = spec[2]
		var energy: float = spec[1] * (1.0 + 0.6 * use)
		if spec[3]:
			var ph := marker.global_position.x * 1.3 + marker.global_position.z * 0.7
			energy *= 0.85 + 0.1 * sin(_t * 9.0 + ph) + 0.06 * sin(_t * 23.0 + ph * 2.0)
		l.light_energy = energy


# --- particles -------------------------------------------------------------------

func _make_particles(kind: String) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.local_coords = false
	var quad := QuadMesh.new()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = _soft_texture()
	mat.disable_receive_shadows = true
	quad.material = mat
	p.mesh = quad
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var ramp := Gradient.new()
	match kind:
		"steam":
			quad.size = Vector2(0.45, 0.45)
			p.amount = 8
			p.lifetime = 2.4
			p.direction = Vector3.UP
			p.spread = 12.0
			p.initial_velocity_min = 0.35
			p.initial_velocity_max = 0.6
			p.gravity = Vector3(0.08, 0.15, 0)
			p.scale_amount_min = 0.6
			p.scale_amount_max = 1.0
			p.scale_amount_curve = _curve([0.4, 1.0, 1.8])
			ramp.colors = PackedColorArray([Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.55), Color(1, 1, 1, 0.0)])
			ramp.offsets = PackedFloat32Array([0.0, 0.2, 1.0])
		"smoke":
			quad.size = Vector2(0.8, 0.8)
			p.amount = 8
			p.lifetime = 3.6
			p.direction = Vector3.UP
			p.spread = 15.0
			p.initial_velocity_min = 0.5
			p.initial_velocity_max = 0.9
			p.gravity = Vector3(0.12, 0.1, 0)
			p.scale_amount_curve = _curve([0.5, 1.2, 2.2])
			ramp.colors = PackedColorArray([Color(0.3, 0.27, 0.27, 0.0), Color(0.3, 0.27, 0.27, 0.6), Color(0.2, 0.18, 0.18, 0.0)])
			ramp.offsets = PackedFloat32Array([0.0, 0.15, 1.0])
		"sparks":
			quad.size = Vector2(0.09, 0.09)
			mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			p.amount = 24
			p.lifetime = 0.8
			p.explosiveness = 0.55
			p.direction = Vector3.UP
			p.spread = 50.0
			p.initial_velocity_min = 2.5
			p.initial_velocity_max = 4.5
			p.gravity = Vector3(0, -9.0, 0)
			ramp.colors = PackedColorArray([Color(1.6, 1.4, 0.7, 1.0), Color(1.4, 0.6, 0.15, 1.0), Color(1.0, 0.2, 0.05, 0.0)])
			ramp.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
		"embers":
			quad.size = Vector2(0.09, 0.09)
			mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			p.amount = 12
			p.lifetime = 2.0
			p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
			p.emission_sphere_radius = 0.35
			p.direction = Vector3.UP
			p.spread = 25.0
			p.initial_velocity_min = 0.6
			p.initial_velocity_max = 1.3
			p.gravity = Vector3(0, 0.2, 0)
			p.angular_velocity_min = -90.0
			p.angular_velocity_max = 90.0
			ramp.colors = PackedColorArray([Color(1.5, 0.9, 0.3, 1.0), Color(1.3, 0.4, 0.1, 0.9), Color(0.8, 0.15, 0.05, 0.0)])
			ramp.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
		"sparkle":
			quad.size = Vector2(0.38, 0.38)
			mat.albedo_texture = _star_texture()
			mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			p.amount = 3
			p.lifetime = 1.4
			p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
			p.emission_sphere_radius = 0.9
			p.gravity = Vector3.ZERO
			p.initial_velocity_max = 0.0
			p.scale_amount_curve = _curve([0.0, 1.0, 0.0])
			p.angle_min = 0.0
			p.angle_max = 45.0
			ramp.colors = PackedColorArray([Color(1.8, 1.6, 0.9, 1.0), Color(1.8, 1.6, 0.9, 1.0)])
		"motes":
			quad.size = Vector2(0.14, 0.14)
			mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			p.amount = 18
			p.lifetime = 3.2
			p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
			p.emission_sphere_radius = 1.6
			p.direction = Vector3.UP
			p.spread = 40.0
			p.initial_velocity_min = 0.2
			p.initial_velocity_max = 0.5
			p.gravity = Vector3(0, 0.1, 0)
			p.orbit_velocity_min = 0.08
			p.orbit_velocity_max = 0.15
			p.scale_amount_curve = _curve([0.0, 1.0, 0.0])
			ramp.colors = PackedColorArray([Color(0.6, 0.9, 1.6, 1.0), Color(1.0, 0.7, 1.6, 1.0)])
		"confetti":
			# Shredded paper spilling out of the Recycling shredder (rooms part).
			quad.size = Vector2(0.14, 0.05)
			mat.albedo_texture = null
			p.amount = 16
			p.lifetime = 1.6
			p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
			p.emission_box_extents = Vector3(0.45, 0.05, 0.1)
			p.direction = Vector3(0, -0.3, 1)
			p.spread = 35.0
			p.initial_velocity_min = 0.4
			p.initial_velocity_max = 1.0
			p.gravity = Vector3(0, -2.5, 0)
			p.angular_velocity_min = -300.0
			p.angular_velocity_max = 300.0
			mat.billboard_mode = BaseMaterial3D.BILLBOARD_DISABLED
			mat.cull_mode = BaseMaterial3D.CULL_DISABLED
			ramp.colors = PackedColorArray([Color(1, 0.98, 0.9, 1.0), Color(0.95, 0.92, 0.85, 1.0), Color(0.9, 0.88, 0.8, 0.0)])
			ramp.offsets = PackedFloat32Array([0.0, 0.8, 1.0])
		"bubbles":
			quad.size = Vector2(0.08, 0.08)
			p.amount = 5
			p.lifetime = 1.2
			p.direction = Vector3.UP
			p.initial_velocity_min = 0.4
			p.initial_velocity_max = 0.6
			p.gravity = Vector3.ZERO
			ramp.colors = PackedColorArray([Color(0.8, 0.95, 1.0, 0.8), Color(0.8, 0.95, 1.0, 0.0)])
		_:
			return null
	p.color_ramp = ramp
	return p


static func _curve(points: Array) -> Curve:
	var c := Curve.new()
	c.max_value = 3.0
	for k in points.size():
		c.add_point(Vector2(float(k) / (points.size() - 1), points[k]))
	return c


static func _soft_texture() -> Texture2D:
	if not _tex_soft:
		var g := Gradient.new()
		g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
		var t := GradientTexture2D.new()
		t.gradient = g
		t.fill = GradientTexture2D.FILL_RADIAL
		t.fill_from = Vector2(0.5, 0.5)
		t.fill_to = Vector2(1.0, 0.5)
		t.width = 64
		t.height = 64
		_tex_soft = t
	return _tex_soft


## A four-pointed glint for treasure sparkle.
static func _star_texture() -> Texture2D:
	if not _tex_star:
		var n := 64
		var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
		for y in n:
			for x in n:
				var u := (x + 0.5) / n * 2.0 - 1.0
				var v := (y + 0.5) / n * 2.0 - 1.0
				var ray := maxf(1.0 - absf(u) * 9.0 - absf(v) * 1.1, 0.0) + maxf(1.0 - absf(v) * 9.0 - absf(u) * 1.1, 0.0)
				var core := maxf(1.0 - sqrt(u * u + v * v) * 3.0, 0.0)
				var a := clampf(ray + core, 0.0, 1.0)
				img.set_pixel(x, y, Color(1, 1, 1, a))
		_tex_star = ImageTexture.create_from_image(img)
	return _tex_star
