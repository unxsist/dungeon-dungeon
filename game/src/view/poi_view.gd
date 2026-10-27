class_name PoiView
extends Node3D
## Points of interest in 3D (Explore): Lost Property crates, soul vents, gem crystals, Heavenly
## field offices and the clutter of abandoned branch offices, plus their effects and sounds.
## Uncharted ones show as an inked "?" scroll floating over the fog; explored ones get their
## prop. The fog flutters away in paper flakes where tiles get explored near the camera.
## Child of TerrainView; reads the client mirror only.

const MARK_SIZE := 4.2
const FLAKE_MAX_PER_SEC := 14
const FLAKE_RANGE := 46.0
## FX name -> [sound, dB]
const FX_SOUNDS := {
	"poi_found": ["poi_found", -2.0], "crate_open": ["crate_open", 0.0], "walk_in": ["walk_in", -2.0],
	"rehired": ["walk_in", -4.0], "outpost_wake": ["holy_wake", 0.0], "ruin_wake": ["babble_troll_grumble", -2.0],
	"vent_claimed": ["vent_whoosh", 0.0], "ruin_claimed": ["build", -2.0], "home": ["summon", -6.0],
}
## Corporate event FX -> sound (played flat, for everyone).
const CORP_SOUNDS := {
	"fire_drill": "fire_alarm", "office_party": "party_horn", "black_friday": "cash_register",
	"casual_friday": "party_horn", "power_cut": "power_down", "team_retreat": "bus_horn",
	"hellhound_day": "hound_bark", "inspection": "hero_arrive", "quarter_end": "cash_register",
}
## Loot -> icon popping out of an opened crate.
const LOOT_ICON := {
	Defs.Loot.GOLD: "gold", Defs.Loot.SOULS: "soul", Defs.Loot.IMP: "imp", Defs.Loot.BLUEPRINT: "craft",
	Defs.Loot.RESEARCH: "research", Defs.Loot.MIMIC: "poi_mimic", Defs.Loot.OUTPOST: "halo_broken",
}

var client: Client
var terrain: TerrainView
## tile index -> {kind, node (prop or null), mark (Sprite3D or null), extra: Array[Node]}
var _items: Dictionary = {}
var _flake_budget := 0.0
var _flake_mesh: QuadMesh
var _soul_flame: ShaderMaterial
var _soul_core: ShaderMaterial
var _audio: AudioDirector
var _clock := 0.0
var _power_was := false
var _hide_t := 0.0
var _hid_any := false


func setup(c: Client, t: TerrainView) -> void:
	client = c
	terrain = t
	if not client.events_applied.is_connected(_on_events):
		client.events_applied.connect(_on_events)
	refresh_all()


func refresh_all() -> void:
	for i: int in _items.keys():
		_drop(i)
	var g := client.state.grid
	for i in g.kind.size():
		if _wants_item(g, i):
			_sync(i)


## A tile that shows something: a point of interest, or an abandoned office tile.
static func _wants_item(g: Grid, i: int) -> bool:
	return Explore.is_poi_kind(g.kind[i]) or Explore.is_ruin(g, i)


func on_revealed(tiles: PackedInt32Array) -> void:
	var g := client.state.grid
	for i in tiles:
		if _items.has(i) or _wants_item(g, i):
			_sync(i)
	_flutter(tiles)


func _on_events(events: Array) -> void:
	var g := client.state.grid
	for ev: Dictionary in events:
		match ev["t"]:
			GameState.Ev.TILE, GameState.Ev.ROOM:
				var i := g.idx(ev["p"])
				if _items.has(i) or _wants_item(g, i):
					_sync(i)
			GameState.Ev.FX:
				_on_fx(ev)


# --- Props and marks -------------------------------------------------------------------------

func _sync(i: int) -> void:
	var g := client.state.grid
	var kind := g.kind[i]
	var want := ""
	if Explore.is_poi_kind(kind):
		want = "k%d" % kind
	elif Explore.is_ruin(g, i):
		want = "ruin"
	var known := terrain.known(i)
	var it: Dictionary = _items.get(i, {})
	if want == "":
		_drop(i)
		return
	var key := "%s:%s" % [want, known]
	if not it.is_empty() and it["key"] == key:
		return
	_drop(i)
	it = {"key": key, "nodes": []}
	_items[i] = it
	var p := g.pos(i)
	if not known:
		# Only one mark per site: crates, vents and outposts, and the first tile of a gem seam / office.
		if want == "ruin" or kind == Defs.Tile.GEM:
			if not _first_of_site(g, i):
				return
		_add(it, _question_mark(p))
		return
	var at := TerrainMesher.tile_center(g, p)
	match kind:
		Defs.Tile.CRATE:
			var n := _model("deco_poi_crate", at, TerrainMesher.tile_seed(p) * 0.6 - 0.3, 1.6)
			_add(it, n)
		Defs.Tile.VENT:
			var n := _model("deco_poi_vent", at + Vector3(0, 0.02, 0), TerrainMesher.tile_seed(p) * TAU, 1.0)
			_soulfire(n)
			_add(it, n)
			_add(it, _wisps(at + Vector3(0, 0.4, 0)))
			var l := OmniLight3D.new()
			l.light_color = Color(0.4, 1.0, 0.55)
			l.light_energy = 1.4
			l.omni_range = 7.0
			l.position = at + Vector3(0, 1.6, 0)
			_add(it, l)
		Defs.Tile.OUTPOST:
			var n := _model("deco_poi_outpost", at, PI, 1.25)
			_add(it, n)
			var l := OmniLight3D.new()
			l.light_color = Color(1.0, 0.92, 0.7)
			l.light_energy = 1.6
			l.omni_range = 9.0
			l.position = at + Vector3(0, 4.2, 0)
			_add(it, l)
		Defs.Tile.GEM:
			# Crystals on the top of the seam (only where open air can see them).
			if _open_next_to(g, p) or TerrainMesher.tile_seed(p) < 0.5:
				var top := Vector3(at.x, g.elev[i] * Defs.LEVEL_HEIGHT + Defs.WALL_HEIGHT - 0.1, at.z)
				var n := _model("deco_poi_gem", top + Vector3((TerrainMesher.tile_seed(p) - 0.5) * 1.2, 0, 0),
					TerrainMesher.tile_seed(p + Vector2i(3, 1)) * TAU, 1.3)
				_add(it, n)
				_add(it, _sparkles(top + Vector3(0, 0.6, 0)))
		_:
			if want == "ruin":
				var s := TerrainMesher.tile_seed(p + Vector2i(11, 5))
				if s < 0.34:
					_add(it, _model("deco_poi_rubble", at + Vector3((s - 0.17) * 3.0, 0.02, 0.6), s * 9.0, 1.2))
				if _first_of_site(g, i) and g.owner[i] == 0:
					_add(it, _model("deco_poi_sign", at + Vector3(0, 0, 1.4), 0.15, 1.3))


func _add(it: Dictionary, n: Node3D) -> void:
	if not n:
		return
	add_child(n)
	(it["nodes"] as Array).append(n)


func _drop(i: int) -> void:
	var it: Dictionary = _items.get(i, {})
	for n: Node in it.get("nodes", []):
		if is_instance_valid(n):
			n.queue_free()
	_items.erase(i)


func _model(model: String, at: Vector3, yaw: float, scale_k: float) -> Node3D:
	if not Models.exists(model):
		return null
	var n := Models.instance(model)
	n.position = at
	n.rotation.y = yaw
	n.scale = Vector3.ONE * scale_k
	return n


## Is p the top-left-most tile of its gem seam or abandoned office (so a site gets one mark)?
func _first_of_site(g: Grid, i: int) -> bool:
	var p := g.pos(i)
	var k := g.kind[i]
	var room := g.room[i]
	for d in [Vector2i(-1, 0), Vector2i(0, -1), Vector2i(-1, -1), Vector2i(1, -1)]:
		var q: Vector2i = p + d
		if not g.in_bounds(q):
			continue
		var qi := g.idx(q)
		if k == Defs.Tile.GEM and g.kind[qi] == Defs.Tile.GEM:
			return false
		if room != Defs.Room.NONE and g.room[qi] == room and g.owner[qi] == g.owner[i]:
			return false
	return true


static func _open_next_to(g: Grid, p: Vector2i) -> bool:
	for d in Grid.DIRS4:
		var q := p + d
		if g.in_bounds(q) and not Defs.is_solid(g.get_kind(q)):
			return true
	return false


## The inked "?" scroll floating over an uncharted point of interest.
func _question_mark(p: Vector2i) -> Sprite3D:
	var g := client.state.grid
	var tex := UiTheme.icon("poi_unknown")
	if not tex:
		return null
	var s := Sprite3D.new()
	s.texture = tex
	s.pixel_size = MARK_SIZE / tex.get_width()
	s.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	s.shaded = false
	s.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	s.modulate = Color(1, 1, 1, 0.92)
	s.position = TerrainMesher.tile_center(g, p) + Vector3(0, Defs.WALL_HEIGHT + TerrainMesher.FOG_LIFT + 1.5, 0)
	s.set_meta("bob", s.position.y)
	s.set_meta("phase", TerrainMesher.tile_seed(p) * TAU)
	return s


## Soul fire: the vent's flame pieces flicker green.
func _soulfire(n: Node3D) -> void:
	if not _soul_flame:
		var sh: Shader = load("res://shaders/deco_flame.gdshader")
		_soul_flame = ShaderMaterial.new()
		_soul_flame.shader = sh
		_soul_flame.set_shader_parameter("base_color", Color(0.1, 0.85, 0.3))
		_soul_flame.set_shader_parameter("tip_color", Color(0.35, 1.0, 0.75))
		_soul_flame.set_shader_parameter("energy", 1.0)
		_soul_core = ShaderMaterial.new()
		_soul_core.shader = sh
		_soul_core.set_shader_parameter("base_color", Color(0.6, 1.0, 0.5))
		_soul_core.set_shader_parameter("tip_color", Color(0.2, 0.95, 0.6))
		_soul_core.set_shader_parameter("energy", 1.3)
	for mi: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
		for s in mi.mesh.get_surface_count():
			var m := mi.get_active_material(s)
			if not m:
				continue
			if m.resource_name.begins_with("soulfire_core"):
				mi.set_surface_override_material(s, _soul_core)
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			elif m.resource_name.begins_with("soulfire"):
				mi.set_surface_override_material(s, _soul_flame)
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _soft_quad(size: float, col: Color) -> QuadMesh:
	var mesh := QuadMesh.new()
	mesh.size = Vector2(size, size)
	var m := StandardMaterial3D.new()
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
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
	m.albedo_texture = t
	m.albedo_color = col
	mesh.material = m
	return mesh


func _ramp(col: Color) -> Gradient:
	var g := Gradient.new()
	g.set_color(0, Color(col, 0.0))
	g.set_color(1, Color(col, 0.0))
	g.add_point(0.2, col)
	g.add_point(0.7, Color(col, 0.7))
	return g


## Little souls drifting up out of a vent.
func _wisps(at: Vector3) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = 10
	p.lifetime = 2.6
	p.mesh = _soft_quad(0.45, Color(2.0, 2.4, 2.2))
	p.color_ramp = _ramp(Color(0.55, 1.0, 0.85))
	p.direction = Vector3.UP
	p.spread = 25.0
	p.initial_velocity_min = 0.6
	p.initial_velocity_max = 1.2
	p.gravity = Vector3(0, 0.4, 0)
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.6
	p.position = at
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p


func _sparkles(at: Vector3) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = 5
	p.lifetime = 1.4
	p.mesh = _soft_quad(0.28, Color(3.0, 3.0, 3.0))
	p.color_ramp = _ramp(Color(1.0, 0.75, 1.0))
	p.direction = Vector3.UP
	p.spread = 60.0
	p.initial_velocity_min = 0.1
	p.initial_velocity_max = 0.4
	p.gravity = Vector3.ZERO
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.9
	p.position = at
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p


# --- Per frame ---------------------------------------------------------------------------------

func _process(delta: float) -> void:
	if not client or not client.is_ready():
		return
	_clock += delta
	_flake_budget = minf(FLAKE_MAX_PER_SEC, _flake_budget + delta * FLAKE_MAX_PER_SEC)
	for it: Dictionary in _items.values():
		for n: Node in it["nodes"]:
			if n is Sprite3D and is_instance_valid(n) and n.has_meta("bob"):
				var s := n as Sprite3D
				s.position.y = float(s.get_meta("bob")) + sin(_clock * 1.6 + float(s.get_meta("phase"))) * 0.18
	_power_cut_flicker()
	_hide_t -= delta
	if _hide_t <= 0.0:
		_hide_t = 0.3
		_hide_uncharted()


## Landmarks (Bosses, portals, Pearly Gates) and room furniture on uncharted ground would poke
## out of the fog: hide them until the tile they stand on is explored.
func _hide_uncharted() -> void:
	var world := terrain.get_parent() as WorldView if terrain else null
	if not world or not Explore.fog_on(client.state):
		if world and _hid_any:
			_hid_any = false
			for n in world.props.get_children() + world.room_decor.get_children():
				if n is Node3D:
					(n as Node3D).visible = true
		return
	_hid_any = true
	for n in world.props.get_children():
		if n is Node3D:
			(n as Node3D).visible = _known_at((n as Node3D).global_position)
	for n in world.room_decor.get_children():
		if not n is Node3D or n.get_child_count() == 0:
			continue
		var any := false
		for piece in n.get_children():
			if piece is Node3D and _known_at((piece as Node3D).global_position):
				any = true
				break
		(n as Node3D).visible = any


func _known_at(at: Vector3) -> bool:
	var g := client.state.grid
	var p := Vector2i(floori(at.x / Defs.TILE_SIZE), floori(at.z / Defs.TILE_SIZE))
	return not g.in_bounds(p) or terrain.known(g.idx(p))


## Power cut: the wall torches and lava lamps sputter (corporate event).
func _power_cut_flicker() -> void:
	var on := CorpEvents.running(client.state, "power_cut")
	if not on and not _power_was:
		return
	_power_was = on
	if not terrain or not terrain.wall_deco:
		return
	for l in terrain.wall_deco.find_children("*", "OmniLight3D", true, false):
		var light := l as OmniLight3D
		if not light.has_meta("base_energy"):
			light.set_meta("base_energy", light.light_energy)
		var base: float = light.get_meta("base_energy")
		if on:
			var k := 0.15 + 0.35 * maxf(0.0, sin(_clock * 23.0 + light.position.x)) * float(fmod(_clock * 3.7 + light.position.z, 1.0) > 0.6)
			light.light_energy = base * k
		else:
			light.light_energy = base
			light.remove_meta("base_energy")


## Paper flakes where the fog lifts near the camera.
func _flutter(tiles: PackedInt32Array) -> void:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if not cam:
		return
	var g := client.state.grid
	var focus := cam.global_position + (-cam.global_transform.basis.z) * 30.0
	for i in tiles:
		if _flake_budget < 1.0:
			return
		var at := TerrainMesher.tile_center(g, g.pos(i))
		if Vector2(at.x - focus.x, at.z - focus.z).length() > FLAKE_RANGE:
			continue
		_flake_budget -= 1.0
		var p := CPUParticles3D.new()
		p.one_shot = true
		p.explosiveness = 0.7
		p.amount = 6
		p.lifetime = 1.4
		if not _flake_mesh:
			_flake_mesh = QuadMesh.new()
			_flake_mesh.size = Vector2(0.55, 0.4)
			var m := StandardMaterial3D.new()
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
			m.vertex_color_use_as_albedo = true
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
			_flake_mesh.material = m
		p.mesh = _flake_mesh
		var ramp := Gradient.new()
		ramp.set_color(0, Color(0.36, 0.25, 0.22, 1.0))
		ramp.set_color(1, Color(0.85, 0.72, 0.52, 0.0))
		p.color_ramp = ramp
		p.direction = Vector3.UP
		p.spread = 50.0
		p.initial_velocity_min = 1.5
		p.initial_velocity_max = 3.0
		p.gravity = Vector3(0.6, -1.5, 0.3)
		p.angular_velocity_min = -360.0
		p.angular_velocity_max = 360.0
		p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		p.emission_box_extents = Vector3(1.6, 0.2, 1.6)
		p.position = Vector3(at.x, g.elev[i] * Defs.LEVEL_HEIGHT + Defs.WALL_HEIGHT + TerrainMesher.FOG_LIFT, at.z)
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(p)
		p.emitting = true
		get_tree().create_timer(1.8).timeout.connect(p.queue_free)


# --- Effects ---------------------------------------------------------------------------------

func _on_fx(ev: Dictionary) -> void:
	var fx := String(ev["fx"])
	if fx == "corp_warning" or fx == "corp_start" or fx == "corp_end":
		_corp_fx(fx, String(ev.get("e", "")))
		return
	if not FX_SOUNDS.has(fx) and fx != "hit":
		return
	var g := client.state.grid
	var p: Vector2i = ev.get("p", Vector2i(-1, -1))
	if not g.in_bounds(p):
		return
	var at := TerrainMesher.tile_center(g, p)
	var mine := int(ev.get("f", -99)) == client.faction
	match fx:
		"hit":
			if g.get_kind(p) == Defs.Tile.GEM:
				_burst(at + Vector3(0, 1.6, 0), Color(1.0, 0.45, 0.9), 8, 0.16, 4.0, 0.6)
				_burst(at + Vector3(0, 1.6, 0), Color(0.4, 0.95, 1.0), 6, 0.14, 4.0, 0.6)
				_play("gem_hit", at, -6.0)
			return
		"poi_found":
			if not mine:
				return
			_ring(at + Vector3(0, 0.4, 0), Color(1.0, 0.85, 0.45), 5.0)
		"crate_open":
			_burst(at + Vector3(0, 1.0, 0), Color(0.74, 0.54, 0.32), 26, 0.3, 6.0, 1.0)
			var loot := int(ev.get("loot", 0))
			if loot == Defs.Loot.MIMIC:
				_burst(at + Vector3(0, 1.0, 0), Color(0.9, 0.15, 0.2), 20, 0.25, 5.0, 0.9)
				_play("mimic_bite", at, 0.0)
			_pop_icon(at + Vector3(0, 1.8, 0), String(LOOT_ICON.get(loot, "gold")))
		"walk_in", "rehired":
			for col in [Color(1.0, 0.85, 0.3), Color(0.95, 0.3, 0.4), Color(0.4, 0.8, 1.0)]:
				_burst(at + Vector3(0, 1.4, 0), col, 10, 0.18, 5.0, 1.0)
			_pop_icon(at + Vector3(0, 2.6, 0), "portal")
		"outpost_wake":
			_ring(at + Vector3(0, 0.5, 0), Color(1.0, 0.95, 0.7), 7.0)
			_burst(at + Vector3(0, 2.0, 0), Color(1.0, 0.95, 0.75), 30, 0.25, 5.0, 1.2)
		"ruin_wake":
			_burst(at + Vector3(0, 1.8, 0), Color(0.4, 0.35, 0.35), 20, 0.4, 3.0, 1.2)
		"vent_claimed":
			_burst(at + Vector3(0, 0.8, 0), Color(0.45, 1.0, 0.6), 40, 0.25, 6.0, 1.2)
		"ruin_claimed":
			_burst(at + Vector3(0, 0.6, 0), Color(0.75, 0.68, 0.6), 24, 0.35, 3.5, 1.0)
		"home":
			_burst(at + Vector3(0, 1.0, 0), Color(1.0, 0.6, 0.3), 16, 0.3, 3.0, 0.8)
	var snd: Array = FX_SOUNDS[fx]
	_play(String(snd[0]), at, float(snd[1]))


func _corp_fx(fx: String, e: String) -> void:
	var a := _audio_director()
	if not a:
		return
	if fx == "corp_warning":
		a.play_2d("corp_memo", -2.0)
	elif fx == "corp_start" and CORP_SOUNDS.has(e):
		a.play_2d(String(CORP_SOUNDS[e]), -3.0)


func _audio_director() -> AudioDirector:
	if not _audio or not is_instance_valid(_audio):
		_audio = null
		var world := terrain.get_parent() if terrain else null
		if world:
			for n in world.get_children():
				if n is AudioDirector:
					_audio = n
	return _audio


func _play(id: String, at: Vector3, db: float) -> void:
	var a := _audio_director()
	if a and SoundBank.sounds.has(id):
		a.play_at(id, at + Vector3(0, 1.0, 0), db)


func _burst(at: Vector3, color: Color, amount: int, size: float, speed: float, life: float) -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 0.95
	p.amount = amount
	p.lifetime = life
	p.direction = Vector3.UP
	p.spread = 70.0
	p.initial_velocity_min = speed * 0.5
	p.initial_velocity_max = speed
	p.gravity = Vector3(0, -9.0, 0)
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.2
	var mesh := QuadMesh.new()
	mesh.size = Vector2(size, size)
	var mat := StandardMaterial3D.new()
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.albedo_color = color
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mesh.material = mat
	p.mesh = mesh
	p.position = at
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	p.emitting = true
	get_tree().create_timer(life + 0.2).timeout.connect(p.queue_free)


## An expanding flat ring on the ground (a find, a waking outpost).
func _ring(at: Vector3, col: Color, radius: float) -> void:
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(1, 1)
	q.orientation = PlaneMesh.FACE_Y
	mi.mesh = q
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.7, 0.82, 0.92, 1.0])
	g.colors = PackedColorArray([Color(col, 0.0), Color(col, 0.0), Color(col, 0.9), Color(col, 0.5), Color(col, 0.0)])
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	var m := StandardMaterial3D.new()
	m.albedo_texture = t
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(1.6, 1.6, 1.6)
	mi.material_override = m
	mi.position = at
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	mi.scale = Vector3.ONE * 0.5
	var tw := create_tween()
	tw.tween_property(mi, "scale", Vector3.ONE * radius * 2.0, 0.9).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.parallel().tween_property(m, "albedo_color:a", 0.0, 0.9)
	tw.tween_callback(mi.queue_free)


## An icon sticker popping up and fading (what came out of the crate, a new hire).
func _pop_icon(at: Vector3, icon_name: String) -> void:
	var tex := UiTheme.icon(icon_name)
	if not tex:
		return
	var s := Sprite3D.new()
	s.texture = tex
	s.pixel_size = 1.6 / tex.get_width()
	s.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	s.shaded = false
	s.no_depth_test = true
	s.render_priority = 10
	s.position = at
	s.scale = Vector3.ONE * 0.3
	add_child(s)
	var tw := create_tween()
	tw.tween_property(s, "scale", Vector3.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(s, "position:y", at.y + 1.6, 1.6).set_ease(Tween.EASE_OUT)
	tw.tween_property(s, "modulate:a", 0.0, 0.5)
	tw.tween_callback(s.queue_free)
