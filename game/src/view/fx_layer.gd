class_name FxLayer
extends Node3D
## Cosmetic one-shot effects driven by FX events.

## What staff grumble about, per complaint reason. Creature-specific lines win.
const GRIPES := {
	"unpaid": ["Where's my paycheck?!", "No pay, no play.", "I have bills too, you know!"],
	"hungry": ["Is there no snack in this hellhole?", "I'm STARVING.", "Feed me or else."],
	"tired": ["I need a nap. NOW.", "*yawn* This job...", "Can't... keep... eyes open..."],
	"no_bed": ["I slept on the FLOOR!", "Where's my bed?!", "My back is killing me."],
	"no_work": ["There's nothing for me to do here!", "Where's my office?", "I was promised a career."],
	"grumpy": ["Hmph.", "I hate Mondays.", "This place is the worst."],
	"strike": ["STRIKE! STRIKE!", "Pay up or shut down!", "Union says NO!"],
}
const KIND_GRIPES := {
	Defs.Creature.HELLHOUND: {"hungry": ["GRRR... *stomach growls*", "WOOF! (feed me)"], "grumpy": ["Grrrr...", "*growls*"]},
	Defs.Creature.SUCCUBUS: {"unpaid": ["I'm filing a formal complaint.", "This is a hostile workplace."],
		"no_work": ["Where am I supposed to do paperwork?"], "grumpy": ["Per my last memo...", "Let's circle back. Never."]},
	Defs.Creature.TROLL: {"unpaid": ["Where's my overtime?!", "Union rules: pay first!"], "grumpy": ["Grievance filed.", "Break time. Union rules."]},
	Defs.Creature.GOBLIN: {"unpaid": ["The numbers don't add up!", "I audited my own salary: zero!"],
		"no_work": ["No treasury? What do I count?!"], "grumpy": ["*nervous sweating*", "This is fiscally irresponsible."]},
}

## What heroes say when they come through the gate, per kind.
const HERO_LINES := {
	Defs.Creature.ANGEL: ["This is a routine audit.", "Your paperwork is a sin.", "Clause 7.3: no torment without forms!"],
	Defs.Creature.PALADIN: ["COMPLIANCE!", "By the Handbook!", "HR has received complaints."],
	Defs.Creature.CHERUB: ["Is this the break room?", "My first day! :)", "Do I get a lanyard?"],
}
const DEFEAT_LINES := ["Case closed!", "Audit failed!", "Filed under 'Oops'.", "Escalating to management..."]

var client: Client
var creatures: CreatureLayer
## Screen-space banner for big moments (waves, defeat, victory).
## TODO(ui): the UI part may replace these with proper HUD banners.
var _banner_layer: CanvasLayer
var _banner: Label
var _banner_tw: Tween
## Per faction: floating Heart HP bar {root, fg}
var _heart_bars: Array = []
var _coin_tex: Texture2D
var _star_tex: Texture2D
var _slap_tex: Texture2D


func setup(c: Client, creature_layer: CreatureLayer) -> void:
	client = c
	creatures = creature_layer
	_coin_tex = load("res://assets/fx/coin.svg")
	_star_tex = load("res://assets/fx/star.svg")
	_slap_tex = load("res://assets/fx/slap.svg")
	for b in _heart_bars:
		b["root"].queue_free()
	_heart_bars.clear()
	for f in client.state.factions:
		_heart_bars.append(_make_heart_bar(f))
	if not _banner_layer:
		_banner_layer = CanvasLayer.new()
		_banner_layer.layer = 5
		add_child(_banner_layer)
		_banner = Label.new()
		_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_banner.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_banner.set_anchors_preset(Control.PRESET_TOP_WIDE)
		_banner.offset_top = 110
		_banner.offset_bottom = 230
		_banner.add_theme_font_size_override("font_size", 64)
		_banner.add_theme_constant_override("outline_size", 22)
		_banner.add_theme_color_override("font_outline_color", Color(0.15, 0.02, 0.05))
		_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_banner.visible = false
		_banner_layer.add_child(_banner)


func on_event(ev: Dictionary) -> void:
	if ev["t"] != GameState.Ev.FX:
		return
	var g := client.state.grid
	var p: Vector2i = ev.get("p", Vector2i(-1, -1))
	if not g.in_bounds(p):
		return
	var at := TerrainMesher.tile_center(g, p)
	match ev["fx"]:
		"hit":
			var cr := client.state.get_creature(ev.get("id", -1))
			var from := TerrainMesher.tile_center(g, cr.tile) if cr else at
			var face := from.lerp(at, 0.5) + Vector3(0, 1.2, 0)
			var gold := g.get_kind(p) == Defs.Tile.GOLD
			_burst(face, Color(0.55, 0.32, 0.2), 8, 0.18, 3.0, 0.5)
			if gold:
				_burst(face, Color(1.0, 0.8, 0.25), 5, 0.12, 4.0, 0.6, true)
		"dug":
			_burst(at + Vector3(0, 1.5, 0), Color(0.5, 0.3, 0.2), 30, 0.32, 5.0, 0.9)
		"claim":
			var f: int = ev.get("f", 0)
			var col: Color = client.state.factions[f].color if f < client.state.factions.size() else Color.WHITE
			_burst(at + Vector3(0, 0.2, 0), col.lightened(0.3), 16, 0.12, 3.0, 0.8, true)
		"coins":
			_textured_burst(at + Vector3(0, 1.5, 0), _coin_tex, 12, 0.35, 5.0, 1.0)
		"summon":
			_burst(at + Vector3(0, 0.6, 0), Color(0.9, 0.3, 1.0), 40, 0.2, 4.0, 0.8, true)
		"portal_spawn":
			_burst(at + Vector3(0, 1.0, 0), Color(0.75, 0.35, 1.0), 70, 0.25, 6.0, 1.1, true)
			_burst(at + Vector3(0, 0.3, 0), Color(1.0, 0.6, 0.2), 30, 0.18, 3.0, 0.8, true)
		"build":
			var r: int = ev.get("r", Defs.Room.TREASURY)
			_burst(at + Vector3(0, 0.5, 0), Defs.room_prop(r, "color"), 40, 0.18, 4.0, 0.9, true)
		"eat":
			_burst(at + Vector3(0, 0.8, 0), Color(1.0, 0.65, 0.3), 10, 0.1, 2.0, 0.6)
		"reinforce":
			_burst(at + Vector3(0, 1.5, 0), Color(0.7, 0.68, 0.65), 18, 0.2, 3.0, 0.7)
		"drop":
			_burst(at + Vector3(0, 0.1, 0), Color(0.6, 0.45, 0.35), 14, 0.2, 2.5, 0.5)
		"complain":
			var cr := client.state.get_creature(ev.get("id", -1))
			var puppet := creatures.get_puppet(ev.get("id", -1))
			if cr and puppet:
				var line := _gripe(cr.kind, String(ev.get("why", "grumpy")))
				_float_text(puppet.global_position + Vector3(0, 3.2 if cr.kind == Defs.Creature.TROLL else 2.6, 0),
					line, Color(1, 1, 1), Color(0.25, 0.05, 0.1), 3.0, 1.5)
		"paid":
			var puppet := creatures.get_puppet(ev.get("id", -1))
			var pos := puppet.global_position if puppet else at
			_textured_burst(pos + Vector3(0, 1.6, 0), _coin_tex, 8, 0.3, 4.0, 0.8)
			_float_text(pos + Vector3(0, 2.4, 0), "+%d paid" % int(ev.get("amount", 0)), Color(1.0, 0.85, 0.3), Color(0.3, 0.15, 0.0), 1.4, 0.8)
		"audit":
			_textured_burst(at + Vector3(0, 1.2, 0), _coin_tex, 3, 0.25, 2.5, 0.6)
		"fight":
			var victim := creatures.get_puppet(ev.get("victim", -1))
			var pos := victim.global_position if victim else at
			if victim:
				victim.play_slap()
			_textured_burst(pos + Vector3(0, 1.3, 0), _star_tex, 5, 0.22, 4.0, 0.5)
		"quit":
			_burst(at + Vector3(0, 1.0, 0), Color(0.75, 0.35, 1.0), 50, 0.22, 5.0, 1.0, true)
			_float_text(at + Vector3(0, 2.6, 0), "I QUIT!", Color(1.0, 0.4, 0.35), Color(0.2, 0.0, 0.05), 2.0, 1.2)
		"ko":
			_burst(at + Vector3(0, 0.8, 0), Color(0.8, 0.8, 0.85), 30, 0.25, 4.0, 0.8)
			_textured_burst(at + Vector3(0, 1.2, 0), _star_tex, 8, 0.25, 5.0, 0.8)
			_float_text(at + Vector3(0, 2.2, 0), "K.O.!", Color(1.0, 0.9, 0.3), Color(0.3, 0.0, 0.0), 1.6, 1.2)
		"slap":
			var puppet := creatures.get_puppet(ev.get("id", -1))
			var pos := puppet.global_position if puppet else at
			_pop(pos + Vector3(0, 1.4, 0), _slap_tex, 0.9)
			_textured_burst(pos + Vector3(0, 1.4, 0), _star_tex, 6, 0.2, 4.0, 0.6)
		_:
			_combat_fx(ev, at)


# --- Combat, heroes and waves ---------------------------------------------------

func _combat_fx(ev: Dictionary, at: Vector3) -> void:
	var mine: bool = int(ev.get("f", -99)) == client.faction
	match ev["fx"]:
		"strike":
			var victim := creatures.get_puppet(ev.get("victim", -1))
			var vc := client.state.get_creature(ev.get("victim", -1))
			var pos := victim.global_position if victim else at
			var holy := vc != null and Defs.is_hero(vc.kind)
			_textured_burst(pos + Vector3(0, 1.2, 0), _star_tex, 4, 0.22, 4.0, 0.45)
			_burst(pos + Vector3(0, 1.0, 0), Color(1.0, 0.95, 0.7) if holy else Color(0.9, 0.15, 0.1), 8, 0.12, 3.5, 0.4, holy)
			_float_text(pos + Vector3(randf_range(-0.3, 0.3), 2.0, 0), "-%d" % int(ev.get("dmg", 0)),
				Color(0.6, 0.9, 1.0) if holy else Color(1.0, 0.4, 0.3), Color(0.1, 0.0, 0.05), 0.9, 0.8)
		"down":
			_burst(at + Vector3(0, 0.6, 0), Color(0.8, 0.75, 0.7), 26, 0.25, 3.5, 0.8)
			_textured_burst(at + Vector3(0, 1.2, 0), _star_tex, 8, 0.25, 5.0, 0.8)
			_float_text(at + Vector3(0, 2.2, 0), "K.O.!", Color(1.0, 0.9, 0.3), Color(0.3, 0.0, 0.0), 1.6, 1.2)
		"death":
			_burst(at + Vector3(0, 0.8, 0), Color(0.35, 0.3, 0.32), 40, 0.3, 3.0, 1.2)
			_burst(at + Vector3(0, 0.5, 0), Color(0.75, 0.2, 0.15), 16, 0.18, 4.0, 0.7)
			_float_text(at + Vector3(0, 2.2, 0), "R.I.P.", Color(0.85, 0.85, 0.9), Color(0.1, 0.05, 0.1), 2.0, 1.1)
		"defeated":
			_burst(at + Vector3(0, 1.0, 0), Color(1.0, 0.95, 0.75), 60, 0.22, 6.0, 1.1, true)
			_burst(at + Vector3(0, 1.4, 0), Color(1.0, 1.0, 1.0), 24, 0.3, 2.5, 1.6)  # feathers
			_float_text(at + Vector3(0, 2.6, 0), DEFEAT_LINES[randi() % DEFEAT_LINES.size()],
				Color(1.0, 0.95, 0.6), Color(0.15, 0.2, 0.4), 2.0, 1.2)
		"bounty":
			_burst(at + Vector3(0, 1.4, 0), Color(0.75, 0.35, 1.0), 30, 0.18, 4.0, 1.0, true)
			_float_text(at + Vector3(0, 3.2, 0), "+%d souls" % int(ev.get("amount", 0)), Color(0.85, 0.6, 1.0),
				Color(0.15, 0.0, 0.25), 2.0, 1.1)
		"hero_arrive":
			_burst(at + Vector3(0, 1.5, 0), Color(1.0, 0.92, 0.6), 50, 0.2, 5.0, 1.0, true)
			_burst(at + Vector3(0, 0.3, 0), Color(0.6, 0.85, 1.0), 20, 0.25, 2.0, 0.9, true)
			var kind: int = ev.get("kind", Defs.Creature.ANGEL)
			if randf() < 0.6 and HERO_LINES.has(kind):
				var lines: Array = HERO_LINES[kind]
				_float_text(at + Vector3(randf_range(-1.5, 1.5), randf_range(2.6, 4.2), 0), lines[randi() % lines.size()], Color(0.2, 0.3, 0.6),
					Color(1.0, 1.0, 0.95), 2.5, 1.2)
		"hero_leave":
			_burst(at + Vector3(0, 1.2, 0), Color(1.0, 0.95, 0.7), 40, 0.18, 4.0, 1.0, true)
			_float_text(at + Vector3(0, 2.6, 0), "Report filed. Bye!", Color(0.2, 0.3, 0.6), Color(1, 1, 0.95), 2.0, 1.1)
		"heart_hit":
			_burst(at + Vector3(0, 2.0, 0), Color(1.0, 0.2, 0.1), 18, 0.25, 5.0, 0.6, true)
			_flash_light(at + Vector3(0, 2.0, 0), Color(1.0, 0.15, 0.1), 6.0, 0.35)
			_float_text(at + Vector3(randf_range(-0.6, 0.6), 4.0, 0), "-%d" % int(ev.get("dmg", 0)), Color(1.0, 0.3, 0.2),
				Color(0.2, 0.0, 0.0), 1.0, 1.0)
		"level_up":
			var puppet := creatures.get_puppet(ev.get("id", -1))
			var pos := puppet.global_position if puppet else at
			_burst(pos + Vector3(0, 0.3, 0), Color(1.0, 0.85, 0.25), 50, 0.16, 5.0, 1.0, true)
			_flash_light(pos + Vector3(0, 1.5, 0), Color(1.0, 0.8, 0.3), 4.0, 0.6)
			_float_text(pos + Vector3(0, 2.8, 0), "LEVEL %d!" % int(ev.get("lv", 2)), Color(1.0, 0.88, 0.3),
				Color(0.35, 0.1, 0.0), 2.2, 1.4)
		"wave_warning":
			_pillar(at, 6.0)
			if mine:
				_show_banner("WAVE INCOMING!", Color(0.6, 0.88, 1.0), 4.0)
		"wave":
			_pillar(at, 3.0)
			_burst(at + Vector3(0, 2.0, 0), Color(1.0, 0.95, 0.7), 90, 0.25, 7.0, 1.4, true)
			if mine:
				_show_banner("WAVE %d: HEAVENLY AUDIT!" % int(ev.get("n", 1)), Color(1.0, 0.92, 0.55), 3.5)
		"wave_cleared":
			if mine:
				_show_banner("WAVE %d REPELLED!" % int(ev.get("n", 1)), Color(1.0, 0.55, 0.25), 3.5)
		"keeper_defeated":
			_burst(at + Vector3(0, 2.0, 0), Color(1.0, 0.95, 0.75), 160, 0.35, 9.0, 2.0, true)
			_burst(at + Vector3(0, 1.0, 0), Color(0.3, 0.25, 0.25), 80, 0.4, 5.0, 2.5)
			_flash_light(at + Vector3(0, 3.0, 0), Color(1.0, 0.95, 0.8), 12.0, 1.5)
			var f: int = ev.get("f", 0)
			if mine:
				_show_banner("DEFEAT: BRANCH CLOSED", Color(1.0, 0.35, 0.3), 8.0)
			elif f < client.state.factions.size():
				_show_banner("%s SHUT DOWN" % client.state.factions[f].display_name.to_upper(), Color(1.0, 0.9, 0.6), 4.0)
		"victory":
			if mine:
				_show_banner("VICTORY!", Color(1.0, 0.85, 0.3), 8.0)


func _process(_delta: float) -> void:
	if not client or not client.is_ready():
		return
	var cam := get_viewport().get_camera_3d()
	for f in client.state.factions:
		if f.id >= _heart_bars.size():
			break
		var bar: Dictionary = _heart_bars[f.id]
		var root: Node3D = bar["root"]
		root.visible = f.alive and f.heart_hp < Defs.HEART_HP
		if not root.visible:
			continue
		if cam:
			root.global_basis = cam.global_basis
		var frac := clampf(float(f.heart_hp) / Defs.HEART_HP, 0.0, 1.0)
		var fg: MeshInstance3D = bar["fg"]
		fg.scale.x = maxf(frac, 0.001)
		fg.position.x = -2.4 * (1.0 - frac) * 0.5
		(fg.material_override as StandardMaterial3D).albedo_color = Color(1.0, 0.75, 0.2).lerp(Color(1.0, 0.15, 0.1), 1.0 - frac)


func _make_heart_bar(f: Faction) -> Dictionary:
	var root := Node3D.new()
	root.position = TerrainMesher.tile_center(client.state.grid, f.heart) + Vector3(0, 5.6, 0)
	root.visible = false
	add_child(root)
	var bg := _quad(Vector2(2.56, 0.36), Color(0.12, 0.03, 0.04), 0)
	root.add_child(bg)
	var fg := _quad(Vector2(2.4, 0.22), Color(1.0, 0.75, 0.2), 1)
	fg.position.z = 0.01
	root.add_child(fg)
	var l := Label3D.new()
	l.text = "HEART"
	l.font_size = 48
	l.outline_size = 12
	l.pixel_size = 0.006
	l.no_depth_test = true
	l.render_priority = 2
	l.modulate = Color(1.0, 0.85, 0.6)
	l.outline_modulate = Color(0.2, 0.0, 0.0)
	l.position = Vector3(0, 0.4, 0.02)
	root.add_child(l)
	return {"root": root, "fg": fg}


func _quad(size: Vector2, color: Color, priority: int) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = size
	mi.mesh = q
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = color
	m.no_depth_test = true
	m.render_priority = priority
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


## A short-lived light, e.g. the heart flashing red when hit.
func _flash_light(at: Vector3, color: Color, energy: float, life: float) -> void:
	var l := OmniLight3D.new()
	l.light_color = color
	l.light_energy = energy
	l.omni_range = 10.0
	l.position = at
	add_child(l)
	var tw := create_tween()
	tw.tween_property(l, "light_energy", 0.0, life)
	tw.tween_callback(l.queue_free)


## A column of holy light over the Pearly Gate.
func _pillar(at: Vector3, life: float) -> void:
	var mi := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 1.1
	cyl.bottom_radius = 1.5
	cyl.height = 14.0
	mi.mesh = cyl
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(1.0, 0.95, 0.75, 0.35)
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = at + Vector3(0, 7.0, 0)
	add_child(mi)
	_flash_light(at + Vector3(0, 3.0, 0), Color(1.0, 0.95, 0.75), 6.0, life)
	var tw := create_tween()
	tw.tween_property(m, "albedo_color:a", 0.0, life).set_ease(Tween.EASE_IN)
	tw.tween_callback(mi.queue_free)


func _show_banner(text: String, color: Color, life: float) -> void:
	if not _banner:
		return
	_banner.text = text
	_banner.add_theme_color_override("font_color", color)
	_banner.visible = true
	_banner.modulate.a = 1.0
	_banner.pivot_offset = _banner.size * 0.5
	_banner.scale = Vector2(0.6, 0.6)
	if _banner_tw:
		_banner_tw.kill()
	_banner_tw = create_tween()
	_banner_tw.tween_property(_banner, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_banner_tw.tween_interval(life)
	_banner_tw.tween_property(_banner, "modulate:a", 0.0, 0.6)
	_banner_tw.tween_callback(func() -> void: _banner.visible = false)


func _burst(at: Vector3, color: Color, amount: int, size: float, speed: float, life: float,
		glow: bool = false) -> void:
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
	if glow:
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_energy_multiplier = 2.0
	mesh.material = mat
	p.mesh = mesh
	p.position = at
	add_child(p)
	p.emitting = true
	get_tree().create_timer(life + 0.2).timeout.connect(p.queue_free)


func _textured_burst(at: Vector3, tex: Texture2D, amount: int, size: float, speed: float, life: float) -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 0.9
	p.amount = amount
	p.lifetime = life
	p.direction = Vector3.UP
	p.spread = 50.0
	p.initial_velocity_min = speed * 0.6
	p.initial_velocity_max = speed
	p.gravity = Vector3(0, -12.0, 0)
	var mesh := QuadMesh.new()
	mesh.size = Vector2(size, size)
	var mat := StandardMaterial3D.new()
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.albedo_texture = tex
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mesh.material = mat
	p.mesh = mesh
	p.position = at
	add_child(p)
	p.emitting = true
	get_tree().create_timer(life + 0.2).timeout.connect(p.queue_free)


func _gripe(kind: int, why: String) -> String:
	var lines: Array = KIND_GRIPES.get(kind, {}).get(why, GRIPES.get(why, GRIPES["grumpy"]))
	return lines[randi() % lines.size()]


## Floating comic text that rises and fades.
func _float_text(at: Vector3, text: String, color: Color, outline: Color, life: float, scale: float) -> void:
	var l := Label3D.new()
	l.text = text
	l.font_size = 64
	l.outline_size = 18
	l.modulate = color
	l.outline_modulate = outline
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.pixel_size = 0.006 * scale
	l.position = at
	add_child(l)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(l, "position:y", at.y + 1.2, life)
	tw.tween_property(l, "modulate:a", 0.0, life * 0.4).set_delay(life * 0.6)
	tw.tween_property(l, "outline_modulate:a", 0.0, life * 0.4).set_delay(life * 0.6)
	tw.chain().tween_callback(l.queue_free)


## A sprite that pops in and fades (comic "SLAP!").
func _pop(at: Vector3, tex: Texture2D, life: float) -> void:
	var s := Sprite3D.new()
	s.texture = tex
	s.pixel_size = 0.008
	s.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	s.shaded = false
	s.no_depth_test = true
	s.position = at
	s.scale = Vector3.ONE * 0.2
	add_child(s)
	var tw := create_tween()
	tw.tween_property(s, "scale", Vector3.ONE * 1.2, 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(s, "modulate:a", 0.0, life)
	tw.tween_callback(s.queue_free)
