class_name Props
extends Node3D
## Landmarks (models from art/blender/landmarks.py): each faction's Dungeon Heart ("Branch
## Furnace") with its dressed heart room, and the recruitment portals. Everything here is
## animated in code: the heart's core beats (lub-dub) with its light and the floor sigil,
## rings and chains orbit it, braziers flicker, portals swirl, their debris floats, the NOW
## HIRING marquee chases, and a portal flares when a creature arrives through it.

const NEUTRAL := Color(0.7, 0.3, 1.0)
const CORE_Y := 4.45
const BEAT_PERIOD := 1.15            ## seconds per heartbeat (~52 bpm)
const BRAZIER_OFFSET := 9.0          ## corner pillars sit this far from the heart (room is 5x5 tiles)
const SIGIL_SIZE := 17.0
const VORTEX_Y := 2.5                ## vortex centre in model units
const PORTAL_SCALE := 1.2

var client: Client
var _hearts: Array[Dictionary] = []
var _portals: Dictionary = {}  # Vector2i -> Dictionary
var _t := 0.0
var _soft_tex: Texture2D


func setup(c: Client) -> void:
	client = c
	for n in get_children():
		n.queue_free()
	_hearts.clear()
	_portals.clear()
	if not client.events_applied.is_connected(_on_events):
		client.events_applied.connect(_on_events)
	var g := client.state.grid
	for f in client.state.factions:
		_hearts.append(_make_heart(f))
	for i in g.kind.size():
		if g.kind[i] == Defs.Tile.PORTAL:
			var p := g.pos(i)
			_portals[p] = _make_portal(p)
			_color_portal(p, g.get_owner(p))
		elif g.kind[i] == Defs.Tile.GATE:
			_make_gate(g.pos(i))


## Called by WorldView for tile changes (a portal changing owner).
func on_event(ev: Dictionary) -> void:
	if ev["t"] == GameState.Ev.TILE and _portals.has(ev["p"]):
		_color_portal(ev["p"], ev["o"])


## View hook for heart damage (0 = intact, 1 = about to fall): cracks in the core, a
## flickering light, smoke and wobbling rings. Purely cosmetic.
func set_heart_damage(faction: int, fraction: float) -> void:
	for h in _hearts:
		if h["faction"] == faction:
			h["damage"] = clampf(fraction, 0.0, 1.0)
			(h["core_mat"] as ShaderMaterial).set_shader_parameter("damage", h["damage"])
			(h["smoke"] as CPUParticles3D).emitting = h["damage"] > 0.25


## Lub-dub: a strong beat and a softer echo, 0..1.
static func heartbeat(t: float) -> float:
	var ph := fposmod(t, BEAT_PERIOD) / BEAT_PERIOD
	var lub := exp(-pow(minf(ph, 1.0 - ph) / 0.05, 2.0))
	var dub := exp(-pow((ph - 0.2) / 0.06, 2.0)) * 0.6
	return clampf(lub + dub, 0.0, 1.0)


func _on_events(events: Array) -> void:
	for ev: Dictionary in events:
		if ev["t"] == GameState.Ev.FX and ev["fx"] == "portal_spawn" and _portals.has(ev.get("p")):
			_flare(_portals[ev["p"]])


func _process(delta: float) -> void:
	_t += delta
	var beat := heartbeat(_t)
	var wave := fposmod(_t, BEAT_PERIOD) / BEAT_PERIOD * 1.5
	for h in _hearts:
		var fac: Faction = client.state.factions[h["faction"]]
		# Heroes wear the heart down; a closed branch's furnace goes cold.
		var dmg := 1.0 - clampf(float(fac.heart_hp) / Defs.HEART_HP, 0.0, 1.0)
		if absf(dmg - float(h["damage"])) > 0.01:
			set_heart_damage(h["faction"], dmg)
		_animate_heart(h, beat if fac.alive else 0.0, wave if fac.alive else 0.0)
		if not fac.alive:
			(h["light"] as OmniLight3D).light_energy = 0.15
	for p: Dictionary in _portals.values():
		_animate_portal(p, delta)


# --- the heart -------------------------------------------------------------------------

func _make_heart(f: Faction) -> Dictionary:
	var root := Node3D.new()
	root.name = "Heart_%d" % f.id
	root.position = TerrainMesher.tile_center(client.state.grid, f.heart)
	add_child(root)
	var model := Models.instance("heart")
	model.name = "Model"
	Models.tint(model, "faction", f.color, 0.5)
	root.add_child(model)

	var core: MeshInstance3D = model.find_child("Core", true, false)
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var core_mat := ShaderMaterial.new()
	core_mat.shader = load("res://shaders/landmark_core.gdshader")
	for s in core.mesh.get_surface_count():
		if core.get_active_material(s).resource_name.begins_with("heart_core"):
			core.set_surface_override_material(s, core_mat)

	# The core light sits inside the cage, so it must not cast shadows (the collar would
	# black out the room); a second, higher light gives the heart its shadow on the floor.
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.5, 0.18)
	light.omni_range = 15.0
	light.omni_attenuation = 1.2
	light.position = Vector3(0, CORE_Y, 0.4)
	root.add_child(light)
	var key := OmniLight3D.new()
	key.light_color = Color(1.0, 0.62, 0.3)
	key.light_energy = 0.6
	key.omni_range = 18.0
	key.shadow_enabled = true
	key.position = Vector3(0, 8.5, 1.5)
	root.add_child(key)

	var sigil := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(SIGIL_SIZE, SIGIL_SIZE)
	sigil.mesh = plane
	sigil.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sigil.position.y = 0.1
	var sigil_mat := ShaderMaterial.new()
	sigil_mat.shader = load("res://shaders/landmark_sigil.gdshader")
	sigil_mat.set_shader_parameter("tint", f.color)
	sigil.material_override = sigil_mat
	root.add_child(sigil)

	var braziers: Array[Dictionary] = []
	for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		braziers.append(_make_brazier(root, corner * BRAZIER_OFFSET, f.color))

	var embers: Array[CPUParticles3D] = []
	for m in ["EmberL", "EmberR"]:
		var at: Node3D = model.find_child(m, true, false)
		embers.append(_embers(at, Color(1.0, 0.55, 0.15), 10, 0.16))
	var smoke := _smoke(model.find_child("EmberL", true, false))
	var core_fx: Node3D = model.find_child("CoreFx", true, false)
	var sparks := _embers(core_fx, Color(1.0, 0.7, 0.25), 18, 0.1)
	sparks.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE_SURFACE
	sparks.emission_sphere_radius = 1.3
	sparks.initial_velocity_min = 0.3
	sparks.initial_velocity_max = 0.9
	sparks.lifetime = 1.4

	return {
		"faction": f.id, "root": root, "model": model, "core": core, "core_mat": core_mat,
		"ring_a": model.find_child("RingA", true, false), "ring_b": model.find_child("RingB", true, false),
		"light": light, "sigil_mat": sigil_mat, "braziers": braziers, "smoke": smoke,
		"mouths": _own_materials(model, "glow"), "damage": 0.0,
	}


func _make_brazier(parent: Node3D, offset: Vector2, color: Color) -> Dictionary:
	var b := Models.instance("landmark_brazier")
	b.position = Vector3(offset.x, 0, offset.y)
	b.rotation.y = atan2(-offset.x, -offset.y)  # banner faces the heart
	Models.tint(b, "faction", color, 0.35)
	parent.add_child(b)
	var flame: MeshInstance3D = b.find_child("Flame", true, false)
	var fm := ShaderMaterial.new()
	fm.shader = load("res://shaders/landmark_flame.gdshader")
	fm.set_shader_parameter("seed", randf() * 10.0)
	for s in flame.mesh.get_surface_count():
		var inner := flame.get_active_material(s).resource_name.begins_with("flame_inner")
		var m := fm if not inner else fm.duplicate() as ShaderMaterial
		if inner:
			m.set_shader_parameter("edge", Color(1.0, 0.62, 0.12))
			m.set_shader_parameter("core", Color(1.0, 0.95, 0.6))
			m.render_priority = 1
		flame.set_surface_override_material(s, m)
	flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_embers(b.find_child("FlameFx", true, false), Color(1.0, 0.6, 0.2), 6, 0.12)
	return {"flame": flame, "banner": b.find_child("Banner", true, false), "phase": randf() * TAU}


func _animate_heart(h: Dictionary, beat: float, wave: float) -> void:
	var dmg: float = h["damage"]
	var core: Node3D = h["core"]
	core.scale = Vector3.ONE * (1.0 + beat * 0.09)
	(h["core_mat"] as ShaderMaterial).set_shader_parameter("beat", beat)
	var flicker := 1.0
	if dmg > 0.0:
		flicker = lerpf(1.0, 0.55 + 0.45 * absf(sin(_t * 23.0) * sin(_t * 7.0)), dmg)
	(h["light"] as OmniLight3D).light_energy = (1.5 + beat * 2.2) * flicker
	var sigil: ShaderMaterial = h["sigil_mat"]
	sigil.set_shader_parameter("beat", beat)
	sigil.set_shader_parameter("wave", wave)
	for m: StandardMaterial3D in h["mouths"]:
		m.emission_energy_multiplier = (1.6 + beat * 1.8 + sin(_t * 9.0) * 0.3) * flicker
	var wobble := dmg * 0.12 * sin(_t * 5.0)
	var ra: Node3D = h["ring_a"]
	ra.basis = Basis(Vector3.UP, _t * 0.35) * Basis(Vector3.RIGHT, 0.3 + wobble) * Basis(Vector3.UP, _t * 0.8)
	var rb: Node3D = h["ring_b"]
	rb.basis = Basis(Vector3.UP, -_t * 0.22) * Basis(Vector3.BACK, 0.2 - wobble) * Basis(Vector3.UP, -_t * 0.45)
	for b: Dictionary in h["braziers"]:
		var ph: float = b["phase"]
		var s := 1.0 + sin(_t * 11.0 + ph) * 0.06 + sin(_t * 17.3 + ph * 2.0) * 0.04
		(b["flame"] as Node3D).scale = Vector3(s, 1.0 + (s - 1.0) * 2.5 + beat * 0.06, s)
		(b["banner"] as Node3D).rotation.x = sin(_t * 1.4 + ph) * 0.07


# --- portals -----------------------------------------------------------------------------

func _make_portal(p: Vector2i) -> Dictionary:
	var root := Node3D.new()
	root.name = "Portal_%d_%d" % [p.x, p.y]
	root.position = TerrainMesher.tile_center(client.state.grid, p)
	add_child(root)
	var model := Models.instance("portal")
	model.name = "Model"
	model.scale = Vector3.ONE * PORTAL_SCALE
	root.add_child(model)

	var vortex: MeshInstance3D = model.find_child("Vortex", true, false)
	vortex.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var vortex_mat := ShaderMaterial.new()
	vortex_mat.shader = load("res://shaders/landmark_vortex.gdshader")
	vortex.set_surface_override_material(0, vortex_mat)

	var light := OmniLight3D.new()
	light.light_color = NEUTRAL
	light.omni_range = 13.0
	light.position = Vector3(0, VORTEX_Y, 1.3) * PORTAL_SCALE
	root.add_child(light)

	var debris: Array[Dictionary] = []
	for d in model.find_children("Debris*", "", true, false):
		var n := d as Node3D
		debris.append({"node": n, "r": Vector2(n.position.x, n.position.z).length(),
			"a": atan2(n.position.z, n.position.x), "y": n.position.y, "phase": randf() * TAU})

	# Motes spiralling into the vortex. The particle node's Y axis is the disc normal, so the
	# (Y-based) tangential acceleration swirls them around the disc.
	var swirl := _particles(Color.WHITE, 36, 1.3, 0.13)
	swirl.local_coords = true
	swirl.position = Vector3(0, VORTEX_Y, 0.05)
	swirl.rotation.x = PI / 2
	swirl.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	swirl.emission_ring_axis = Vector3.UP
	swirl.emission_ring_radius = 1.9
	swirl.emission_ring_inner_radius = 1.4
	swirl.emission_ring_height = 0.1
	swirl.gravity = Vector3.ZERO
	swirl.initial_velocity_min = 0.0
	swirl.initial_velocity_max = 0.2
	swirl.radial_accel_min = -3.5
	swirl.radial_accel_max = -2.0
	swirl.tangential_accel_min = 3.0
	swirl.tangential_accel_max = 4.5
	model.add_child(swirl)

	return {
		"root": root, "model": model, "vortex": vortex, "vortex_mat": vortex_mat, "light": light,
		"debris": debris, "swirl": swirl, "bulbs_a": _own_materials(model, "bulb_a"),
		"bulbs_b": _own_materials(model, "bulb_b"), "flare": 0.0, "color": NEUTRAL,
		"phase": randf() * TAU,
	}


func _color_portal(p: Vector2i, o: int) -> void:
	var col: Color = client.state.factions[o].color if o >= 0 else NEUTRAL
	var d: Dictionary = _portals[p]
	d["color"] = col
	var model: Node3D = d["model"]
	Models.tint(model, "portal_rune", col.lerp(Color.WHITE, 0.1), 1.4)
	Models.tint(model, "portal_crystal", col.lerp(Color.WHITE, 0.2), 0.9)
	(d["vortex_mat"] as ShaderMaterial).set_shader_parameter("tint", col)
	(d["light"] as OmniLight3D).light_color = col
	var swirl: CPUParticles3D = d["swirl"]
	swirl.color_ramp = _fade_ramp(col.lerp(Color.WHITE, 0.4))


func _animate_portal(d: Dictionary, delta: float) -> void:
	var flare: float = maxf(0.0, d["flare"] - delta * 0.9)
	d["flare"] = flare
	var ph: float = d["phase"]
	(d["vortex_mat"] as ShaderMaterial).set_shader_parameter("flare", flare)
	(d["light"] as OmniLight3D).light_energy = 2.4 + sin(_t * 2.2 + ph) * 0.4 + flare * 7.0
	(d["vortex"] as Node3D).scale = Vector3.ONE * (1.0 + sin(_t * 3.0 + ph) * 0.015 + flare * 0.08)
	for b: Dictionary in d["debris"]:
		var n: Node3D = b["node"]
		var a: float = b["a"] + _t * 0.25
		var r: float = b["r"] * (1.0 + flare * 0.25)
		n.position = Vector3(cos(a) * r, b["y"] + sin(_t * 1.3 + b["phase"]) * 0.18 + flare * 0.4, sin(a) * r)
		n.rotation = Vector3(_t * 0.4 + b["phase"], _t * 0.7, 0.0)
	# Marquee bulbs chase: the two sets swap three times a second.
	var on_a := int(_t * 3.0 + ph) % 2 == 0
	for m: StandardMaterial3D in d["bulbs_a"]:
		m.emission_energy_multiplier = 4.0 if on_a else 0.4
	for m: StandardMaterial3D in d["bulbs_b"]:
		m.emission_energy_multiplier = 0.4 if on_a else 4.0


## A creature stepped out: the vortex flares and spins up, debris scatters, a ring of light
## bursts outwards.
func _flare(d: Dictionary) -> void:
	d["flare"] = 1.0
	var col: Color = d["color"]
	_shock(d, Vector3(0, VORTEX_Y, 0.15), PI / 2, 1.55, 1.6, 0.45, col)
	_shock(d, Vector3(0, 0.3, 0), 0.0, 2.0, 2.6, 0.8, col)
	var burst := _particles(col.lerp(Color.WHITE, 0.3), 40, 0.9, 0.18)
	burst.one_shot = true
	burst.explosiveness = 0.9
	burst.position = Vector3(0, VORTEX_Y, 0.3)
	burst.direction = Vector3.BACK
	burst.spread = 75.0
	burst.initial_velocity_min = 3.0
	burst.initial_velocity_max = 6.0
	burst.gravity = Vector3(0, -3.0, 0)
	(d["model"] as Node3D).add_child(burst)
	burst.emitting = true
	burst.finished.connect(burst.queue_free)


## An expanding, fading ring of light (vertical around the vortex or flat on the floor).
func _shock(d: Dictionary, at: Vector3, tilt: float, radius: float, grow: float, life: float, col: Color) -> void:
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = radius - 0.08
	torus.outer_radius = radius + 0.08
	torus.rings = 48
	ring.mesh = torus
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(col.lerp(Color.WHITE, 0.35) * 1.6, 0.9)
	ring.material_override = m
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.position = at
	ring.rotation.x = tilt
	(d["model"] as Node3D).add_child(ring)
	var tw := ring.create_tween().set_parallel(true)
	tw.tween_property(ring, "scale", Vector3(grow, 1.0, grow), life).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(m, "albedo_color:a", 0.0, life).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(ring.queue_free)


# --- helpers -------------------------------------------------------------------------------

## Per-instance copies of the materials named `prefix*`, so they can be animated alone.
func _own_materials(node: Node3D, prefix: String) -> Array[StandardMaterial3D]:
	var out: Array[StandardMaterial3D] = []
	for mi: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		for s in mi.mesh.get_surface_count():
			var m := mi.get_active_material(s) as StandardMaterial3D
			if m and m.resource_name.begins_with(prefix):
				var c: StandardMaterial3D = m.duplicate()
				mi.set_surface_override_material(s, c)
				out.append(c)
	return out


func _soft() -> Texture2D:
	if not _soft_tex:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		var t := GradientTexture2D.new()
		t.gradient = g
		t.fill = GradientTexture2D.FILL_RADIAL
		t.fill_from = Vector2(0.5, 0.5)
		t.fill_to = Vector2(0.5, 0.0)
		t.width = 32
		t.height = 32
		_soft_tex = t
	return _soft_tex


func _fade_ramp(col: Color) -> Gradient:
	var g := Gradient.new()
	g.set_color(0, Color(col, 0.0))
	g.set_color(1, Color(col, 0.0))
	g.add_point(0.15, col)
	g.add_point(0.7, Color(col, 0.8))
	return g


func _particles(col: Color, amount: int, life: float, size: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = amount
	p.lifetime = life
	p.color_ramp = _fade_ramp(col)
	var mesh := QuadMesh.new()
	mesh.size = Vector2(size, size)
	var m := StandardMaterial3D.new()
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = _soft()
	m.albedo_color = Color(2.5, 2.5, 2.5)
	mesh.material = m
	p.mesh = mesh
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p


## Embers rising from a marker.
func _embers(at: Node3D, col: Color, amount: int, size: float) -> CPUParticles3D:
	var p := _particles(col, amount, 2.0, size)
	p.direction = Vector3.UP
	p.spread = 20.0
	p.initial_velocity_min = 1.0
	p.initial_velocity_max = 2.2
	p.gravity = Vector3(0, 0.4, 0)
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.15
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.3
	at.add_child(p)
	return p


func _smoke(at: Node3D) -> CPUParticles3D:
	var p := _particles(Color(0.25, 0.22, 0.24), 16, 3.0, 0.9)
	((p.mesh as QuadMesh).material as StandardMaterial3D).albedo_color = Color(1, 1, 1, 0.8)
	p.direction = Vector3.UP
	p.spread = 15.0
	p.initial_velocity_min = 1.0
	p.initial_velocity_max = 1.6
	p.gravity = Vector3(0.3, 0.2, 0)
	p.scale_amount_min = 0.8
	p.scale_amount_max = 1.6
	var curve := Curve.new()
	curve.add_point(Vector2(0, 0.5))
	curve.add_point(Vector2(1, 2.0))
	p.scale_amount_curve = curve
	p.emitting = false
	at.add_child(p)
	return p


# --- heroes' Pearly Gate -----------------------------------------------------------------

const GATE_SCALE := 1.1


func _make_gate(p: Vector2i) -> void:
	var root := Node3D.new()
	root.name = "Gate_%d_%d" % [p.x, p.y]
	root.position = TerrainMesher.tile_center(client.state.grid, p)
	add_child(root)
	var model := Models.instance("pearly_gate")
	model.scale = Vector3.ONE * GATE_SCALE
	root.add_child(model)
	var light := OmniLight3D.new()
	light.light_color = Color(0.85, 0.92, 1.0)
	light.light_energy = 1.4
	light.omni_range = 10.0
	light.position = Vector3(0, 2.5, 1.6)
	root.add_child(light)
