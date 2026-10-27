class_name Props
extends Node3D
## Landmarks (models from art/blender/landmarks.py): each keeper's Heart tile is the Boss's
## corner office (his desk, rug, floor lamps and easels, and the Boss himself: BossView), and
## the recruitment portals. Animated in code: the Boss sleeps, wakes up angry when hit and
## packs his things when the branch closes, the phone rattles, the lamp flickers as he takes
## damage; portals swirl, their debris floats, the NOW HIRING marquee chases, and a portal
## flares when a creature arrives through it.

const NEUTRAL := Color(0.7, 0.3, 1.0)
const BEAT_PERIOD := 1.15            ## seconds per heartbeat (~52 bpm)
const CORNER_OFFSET := 8.6           ## corner lamps and easels sit this far from the desk (room is 5x5 tiles)
const BOSS_TEX := "res://assets/textures/boss/"
## The motivational poster on the second easel, per keeper.
const POSTERS := ["poster_leadership.jpg", "poster_door.jpg"]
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


## View hook for heart damage (0 = intact, 1 = about to fall): the Boss sweats and his tie
## loosens, the desk cracks and smokes, the lamp flickers. Purely cosmetic.
func set_heart_damage(faction: int, fraction: float) -> void:
	for h in _hearts:
		if h["faction"] == faction:
			h["damage"] = clampf(fraction, 0.0, 1.0)
			(h["boss"] as BossView).set_damage(h["damage"])
			(h["cracks"] as Node3D).visible = h["damage"] > 0.6
			(h["smoke"] as CPUParticles3D).emitting = h["damage"] > 0.75 and h["alive"]


## The Boss of a keeper (null if there is none), e.g. for sounds that follow his mood.
func boss_of(faction: int) -> BossView:
	for h in _hearts:
		if h["faction"] == faction:
			return h["boss"]
	return null


## Lub-dub: a strong beat and a softer echo, 0..1. (The old heart's pulse; kept for callers.)
static func heartbeat(t: float) -> float:
	var ph := fposmod(t, BEAT_PERIOD) / BEAT_PERIOD
	var lub := exp(-pow(minf(ph, 1.0 - ph) / 0.05, 2.0))
	var dub := exp(-pow((ph - 0.2) / 0.06, 2.0)) * 0.6
	return clampf(lub + dub, 0.0, 1.0)


func _on_events(events: Array) -> void:
	for ev: Dictionary in events:
		if ev["t"] != GameState.Ev.FX:
			continue
		if ev["fx"] == "portal_spawn" and _portals.has(ev.get("p")):
			_flare(_portals[ev["p"]])
		elif ev["fx"] in ["heart_hit", "boss_wake"]:
			_boss_hit(int(ev.get("f", -1)))


func _process(delta: float) -> void:
	_t += delta
	for h in _hearts:
		var fac: Faction = client.state.factions[h["faction"]]
		# Heroes and raiders wear the Boss down; a closed branch's Boss packs his things.
		if fac.alive != h["alive"]:
			h["alive"] = fac.alive
			(h["boss"] as BossView).set_defeated(not fac.alive)
			(h["fired_box"] as Node3D).visible = not fac.alive
		var dmg := 1.0 - clampf(float(fac.heart_hp) / Defs.HEART_HP, 0.0, 1.0)
		if absf(dmg - float(h["damage"])) > 0.01:
			set_heart_damage(h["faction"], dmg)
		_animate_heart(h, delta)
	for p: Dictionary in _portals.values():
		_animate_portal(p, delta)


# --- the Boss's desk ---------------------------------------------------------------------

func _make_heart(f: Faction) -> Dictionary:
	var root := Node3D.new()
	root.name = "Heart_%d" % f.id
	root.position = TerrainMesher.tile_center(client.state.grid, f.heart)
	add_child(root)
	var model := Models.instance("heart")
	model.name = "Model"
	Models.tint(model, "faction", GameSettings.keeper_color(f.id, client.state), 0.3)
	_picture(model, "nameplate", "nameplate.jpg")
	_picture(model, "photo", "portrait_eon_old.jpg")
	_picture(model, "box_label", "box_label.jpg")
	root.add_child(model)
	var fired_box: Node3D = model.find_child("FiredBox", true, false)
	fired_box.visible = false
	var cracks: Node3D = model.find_child("Cracks", true, false)
	cracks.visible = false

	# The banker's lamp lights the desk; a higher key light gives the office its shadows.
	var lamp_at: Node3D = model.find_child("LampFx", true, false)
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.78, 0.45)
	light.light_energy = 1.6
	light.omni_range = 9.0
	light.omni_attenuation = 1.3
	lamp_at.add_child(light)
	var key := OmniLight3D.new()
	key.light_color = Color(1.0, 0.7, 0.45)
	key.light_energy = 0.9
	key.omni_range = 20.0
	key.shadow_enabled = GameSettings.shadows
	key.add_to_group(GameSettings.SHADOW_GROUP)  # Settings > Video > Shadows
	key.position = Vector3(0, 10.5, 4.0)
	root.add_child(key)

	var seat: Node3D = model.find_child("BossSeat", true, false)
	var boss := BossView.new(GameSettings.keeper_color(f.id, client.state))
	boss.name = "Boss"
	boss.position = seat.position
	root.add_child(boss)

	# Corner office: floor lamps in front, the Employee of the Eon portrait and a motivational
	# poster on easels at the back, all turned half towards the desk.
	var corners: Array[Node3D] = []
	for c: Vector2 in [Vector2(-1, 1), Vector2(1, 1), Vector2(-1, -1), Vector2(1, -1)]:
		var off := c * CORNER_OFFSET
		var piece := Models.instance("landmark_lamp" if c.y > 0 else "landmark_easel")
		piece.position = Vector3(off.x, 0, off.y)
		piece.rotation.y = atan2(-off.x, -off.y) * 0.5 if c.y < 0 else 0.0
		Models.tint(piece, "faction", GameSettings.keeper_color(f.id, client.state), 0.3)
		if c.y < 0:
			_picture(piece, "canvas", "portrait_eon.jpg" if c.x < 0 else POSTERS[f.id % POSTERS.size()])
		root.add_child(piece)
		corners.append(piece)

	var steam := _particles(Color(1, 1, 1, 0.5), 8, 2.2, 0.35)
	((steam.mesh as QuadMesh).material as StandardMaterial3D).albedo_color = Color(1.4, 1.4, 1.4, 0.5)
	steam.direction = Vector3.UP
	steam.spread = 8.0
	steam.initial_velocity_min = 0.35
	steam.initial_velocity_max = 0.6
	steam.gravity = Vector3(0.05, 0.1, 0)
	(model.find_child("MugFx", true, false) as Node3D).add_child(steam)
	var smoke := _smoke(cracks)
	smoke.position = Vector3(0, 0.2, 0.4)

	return {
		"faction": f.id, "root": root, "model": model, "boss": boss, "light": light, "smoke": smoke,
		"handset": model.find_child("Handset", true, false), "shade": model.find_child("Shade", true, false),
		"fired_box": fired_box, "cracks": cracks, "steam": steam, "corners": corners,
		"bulbs": _own_materials(model, "lamp_bulb"), "damage": 0.0, "alive": true,
	}


## Put an office texture (assets/textures/boss/) on every surface named `material_name`.
func _picture(node: Node3D, material_name: String, file: String) -> void:
	var tex: Texture2D = load(BOSS_TEX + file)
	for mi: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		for s in mi.mesh.get_surface_count():
			var m := mi.get_active_material(s) as StandardMaterial3D
			if m and m.resource_name.begins_with(material_name):
				var c: StandardMaterial3D = m.duplicate()
				c.albedo_texture = tex
				c.albedo_color = Color.WHITE
				c.next_pass = null
				mi.set_surface_override_material(s, c)


func _boss_hit(faction: int) -> void:
	for h in _hearts:
		if h["faction"] == faction:
			(h["boss"] as BossView).hit()
			h["ring"] = 1.2


func _animate_heart(h: Dictionary, delta: float) -> void:
	var dmg: float = h["damage"]
	var boss: BossView = h["boss"]
	var alive: bool = h["alive"]
	var flicker := 1.0
	if dmg > 0.0:
		flicker = lerpf(1.0, 0.55 + 0.45 * absf(sin(_t * 23.0) * sin(_t * 7.0)), dmg)
	(h["light"] as OmniLight3D).light_energy = (1.6 if alive else 0.25) * flicker
	for m: StandardMaterial3D in h["bulbs"]:
		m.emission_energy_multiplier = (4.0 if alive else 0.3) * flicker
	# Head Office rings while he is being hit: the handset rattles on its cradle.
	var ring: float = maxf(0.0, float(h.get("ring", 0.0)) - delta)
	h["ring"] = ring
	var handset: Node3D = h["handset"]
	var buzz := sin(_t * 60.0) * 0.08 * minf(ring, 1.0) if fposmod(_t, 0.5) < 0.3 else 0.0
	handset.rotation = Vector3(buzz, 0, buzz * 0.6)
	handset.position.y = absf(buzz) * 0.5
	(h["shade"] as Node3D).rotation.z = sin(_t * 30.0) * 0.03 * dmg * flicker
	(h["steam"] as CPUParticles3D).emitting = alive and boss.mood != BossView.Mood.ANGRY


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
	var col: Color = GameSettings.keeper_color(o, client.state) if o >= 0 else NEUTRAL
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
