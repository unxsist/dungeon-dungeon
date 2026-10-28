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
	# STAFF part
	Defs.Creature.VAMPIRE: {"unpaid": ["My retainer is OVERDUE.", "I bill extra for late payment."],
		"no_work": ["No HR Office? I'll sue."], "grumpy": ["I'll see you in court.", "Objection!"],
		"tired": ["Too much daylight in here..."], "no_bed": ["Where is my coffin?!"]},
	Defs.Creature.MINOTAUR: {"unpaid": ["This isn't in the budget!"], "no_work": ["Where do I hold my meetings?!"],
		"grumpy": ["Let's put a pin in morale.", "Who moved my stapler?"], "hungry": ["Is there cake in the break room?"]},
	Defs.Creature.GREMLIN: {"unpaid": ["No pay, no Wi-Fi."], "no_work": ["Where are the servers?!"],
		"grumpy": ["Did you clear your cache?", "User error. Again."], "tired": ["Need... more... coffee..."]},
	Defs.Creature.SKELETON: {"grumpy": ["Is this permanent? Please?", "I have a bone to pick."]},
}

## What heroes say when they come through the gate, per kind.
const HERO_LINES := {
	Defs.Creature.ANGEL: ["This is a routine audit.", "Your paperwork is a sin.", "Clause 7.3: no torment without forms!"],
	Defs.Creature.PALADIN: ["COMPLIANCE!", "By the Handbook!", "HR has received complaints."],
	Defs.Creature.CHERUB: ["Is this the break room?", "My first day! :)", "Do I get a lanyard?"],
	Defs.Creature.SERAPH: ["Inspection time.", "Fire exits: none. Noted.", "Where are your permits?"],
	Defs.Creature.ARCHANGEL: ["I flew in from Regional.", "Let's talk about your numbers.", "Who's in charge here?"],
}
const DEFEAT_LINES := ["Case closed!", "Audit failed!", "Filed under 'Oops'.", "Escalating to management..."]

## Camera shake per effect (CameraRig.shake; it fades with distance from the camera's focus).
const SHAKES := {"heart_hit": 0.32, "smite": 0.45, "smite_holy": 0.5, "door_break": 0.35, "trap_fire": 0.16,
	"keeper_defeated": 0.9, "regional_arrives": 0.55, "ko": 0.12,
	# COMBAT: knock-outs, drops onto enemies and the battle spells land with a kick.
	"down": 0.14, "drop_splash": 0.24, "mandatory_fun": 0.18, "team_building": 0.1}

var client: Client
var creatures: CreatureLayer
var rig: CameraRig
## Per faction: floating Heart HP bar {root, fg}
var _heart_bars: Array = []
var _coin_tex: Texture2D
var _star_tex: Texture2D
var _slap_tex: Texture2D
var _impact_tex: Texture2D
var _stamp_tex: Texture2D
var _ring_tex: Texture2D
## COMBAT: hit-stop, knockback, damage numbers, fight zones, flee flags (view-only juice).
var feel: CombatFeel


func setup(c: Client, creature_layer: CreatureLayer) -> void:
	client = c
	creatures = creature_layer
	if not feel:
		feel = CombatFeel.new()
		feel.name = "CombatFeel"
		add_child(feel)
	feel.setup(c, creature_layer, rig)
	_coin_tex = load("res://assets/fx/coin.svg")
	_star_tex = load("res://assets/fx/star.svg")
	_slap_tex = load("res://assets/fx/slap.svg")
	_impact_tex = load("res://assets/fx/overlay/impact.png")
	_stamp_tex = load("res://assets/fx/overlay/stamp.png")
	_ring_tex = load("res://assets/fx/overlay/ring.png")
	for b in _heart_bars:
		b["root"].queue_free()
	_heart_bars.clear()
	for f in client.state.factions:
		_heart_bars.append(_make_heart_bar(f))


func on_event(ev: Dictionary) -> void:
	if ev["t"] != GameState.Ev.FX:
		return
	if in_fog(ev):
		return
	if rig and SHAKES.has(ev["fx"]) and ev.get("p") is Vector2i and client.state.grid.in_bounds(ev["p"]):
		rig.shake(SHAKES[ev["fx"]], TerrainMesher.tile_center(client.state.grid, ev["p"]))
	if feel and feel.on_event(ev):
		return
	if _staff_fx(ev):
		return
	if _creature_fx(ev):
		return
	var g := client.state.grid
	var p: Vector2i = ev.get("p", Vector2i(-1, -1))
	if not g.in_bounds(p):
		return
	var at := TerrainMesher.tile_center(g, p)
	var mine: bool = int(ev.get("f", -99)) == client.faction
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
			var col: Color = GameSettings.keeper_color(f, client.state) if f < client.state.factions.size() else Color.WHITE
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
		"down":
			# (COMBAT: the K.O.! sticker comes from CombatFeel.)
			_burst(at + Vector3(0, 0.6, 0), Color(0.8, 0.75, 0.7), 26, 0.25, 3.5, 0.8)
			_textured_burst(at + Vector3(0, 1.2, 0), _star_tex, 8, 0.25, 5.0, 0.8)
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
		# The HUD shows the banners for these (Hud._on_events).
		"wave_warning":
			_pillar(at, 6.0)
		"wave":
			_pillar(at, 3.0)
			_burst(at + Vector3(0, 2.0, 0), Color(1.0, 0.95, 0.7), 90, 0.25, 7.0, 1.4, true)
		"keeper_defeated":
			_burst(at + Vector3(0, 2.0, 0), Color(1.0, 0.95, 0.75), 160, 0.35, 9.0, 2.0, true)
			_burst(at + Vector3(0, 1.0, 0), Color(0.3, 0.25, 0.25), 80, 0.4, 5.0, 2.5)
			_flash_light(at + Vector3(0, 3.0, 0), Color(1.0, 0.95, 0.8), 12.0, 1.5)
		"victory":
			_burst(at + Vector3(0, 3.0, 0), Color(1.0, 0.85, 0.3), 140, 0.3, 8.0, 2.0, true)
			_flash_light(at + Vector3(0, 3.0, 0), Color(1.0, 0.85, 0.4), 10.0, 1.5)
		"raid":
			var raider: int = ev.get("f", 0)
			var col: Color = GameSettings.keeper_color(raider, client.state)
			_burst(at + Vector3(0, 0.4, 0), col.lightened(0.2), 50, 0.22, 5.0, 0.9, true)
			_float_text(at + Vector3(0, 3.0, 0), "CHARGE!", col.lightened(0.4), Color(0.2, 0.02, 0.02), 2.0, 1.4)
		_:
			_power_fx(ev, at, mine)


func _process(_delta: float) -> void:
	if not client or not client.is_ready():
		return
	_update_powers(_delta)
	_update_staff(_delta)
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
	root.position = TerrainMesher.tile_center(client.state.grid, f.heart) + Vector3(0, 9.0, 0)
	root.visible = false
	add_child(root)
	var bg := _quad(Vector2(2.56, 0.36), Color(0.12, 0.03, 0.04), 0)
	root.add_child(bg)
	var fg := _quad(Vector2(2.4, 0.22), Color(1.0, 0.75, 0.2), 1)
	fg.position.z = 0.01
	root.add_child(fg)
	var l := Label3D.new()
	l.text = "THE BOSS"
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
func _pop(at: Vector3, tex: Texture2D, life: float, pixel_size: float = 0.008) -> void:
	var s := Sprite3D.new()
	s.texture = tex
	s.pixel_size = pixel_size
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


# --- Keeper powers: spells, traps and doors ------------------------------------------

const REVIEW_LINES := ["Does not meet expectations!", "Needs improvement.", "See me.", "PIP initiated!", "Rated: 1/5"]
const SICK_LINES := ["Doctor's note!", "Sick day!", "Going home...", "Off to bed!"]
const OVERTIME_LINES := ["OVERTIME!", "No breaks!", "Unpaid, of course.", "Hustle!"]

## Per faction: the "Call a Meeting" flag {node, at}
var _flags: Dictionary = {}
## creature id -> aura node (overtime sparks / red tape loops)
var _auras: Dictionary = {}
var _power_t := 0.0


func _power_fx(ev: Dictionary, at: Vector3, mine: bool) -> void:
	match ev["fx"]:
		"smite":
			_smite(at)
		"coffee":
			var r := int(ev.get("r", 3))
			for n in 10:
				var q := at + Vector3(randf_range(-r, r) * Defs.TILE_SIZE * 0.8, 0.4, randf_range(-r, r) * Defs.TILE_SIZE * 0.8)
				_steam(q, Color(0.97, 0.93, 0.88, 0.75), 9, 1.8)
			_ground_ring(at, (r + 0.5) * Defs.TILE_SIZE, Color(0.45, 1.0, 0.7), 0.9)
			_float_text(at + Vector3(0, 3.0, 0), "COFFEE BREAK!", Color(0.95, 0.75, 0.45), Color(0.25, 0.12, 0.05), 2.0, 1.4)
		"coffee_sip":
			var puppet := creatures.get_puppet(ev.get("id", -1))
			var pos := puppet.global_position if puppet else at
			_plus_burst(pos + Vector3(0, 1.4, 0), Color(0.45, 1.0, 0.6))
			_steam(pos + Vector3(0, 2.0, 0), Color(1, 1, 1, 0.5), 4, 1.0)
		"overtime":
			var puppet := creatures.get_puppet(ev.get("id", -1))
			var pos := puppet.global_position if puppet else at
			_burst(pos + Vector3(0, 1.0, 0), Color(1.0, 0.85, 0.2), 40, 0.16, 5.0, 0.8, true)
			_flash_light(pos + Vector3(0, 2.0, 0), Color(1.0, 0.85, 0.3), 4.0, 0.5)
			_float_text(pos + Vector3(0, 2.8, 0), OVERTIME_LINES[randi() % OVERTIME_LINES.size()], Color(1.0, 0.88, 0.3),
				Color(0.35, 0.1, 0.0), 2.0, 1.2)
		"sick_day":
			_burst(at + Vector3(0, 1.0, 0), Color(1.0, 1.0, 1.0), 40, 0.3, 3.0, 0.9)
			_burst(at + Vector3(0, 1.0, 0), Color(1.0, 0.5, 0.55), 16, 0.18, 4.0, 0.8, true)
			_float_text(at + Vector3(0, 2.4, 0), SICK_LINES[randi() % SICK_LINES.size()], Color(1.0, 0.75, 0.8), Color(0.3, 0.05, 0.1), 2.0, 1.2)
		"sick_day_home":
			_burst(at + Vector3(0, 1.0, 0), Color(1.0, 1.0, 1.0), 30, 0.28, 2.5, 0.8)
			_float_text(at + Vector3(0, 2.4, 0), "Zzz", Color(0.8, 0.85, 1.0), Color(0.1, 0.1, 0.3), 2.0, 1.2)
		"meeting":
			_burst(at + Vector3(0, 0.4, 0), Color(0.6, 0.45, 0.3), 30, 0.25, 4.0, 0.8)
			_burst(at + Vector3(0, 3.5, 0), GameSettings.keeper_color(int(ev.get("f", 0)), client.state), 30, 0.16, 4.0, 0.9, true)
			_float_text(at + Vector3(0, 4.6, 0), "MANDATORY MEETING!", Color(1.0, 0.9, 0.6), Color(0.3, 0.05, 0.05), 2.5, 1.3)
		"meeting_over":
			_burst(at + Vector3(0, 2.0, 0), Color(0.9, 0.85, 0.75), 30, 0.2, 3.0, 0.8)
			_float_text(at + Vector3(0, 3.6, 0), "Meeting adjourned.", Color(1.0, 0.95, 0.85), Color(0.2, 0.1, 0.05), 2.0, 1.1)
		# "spell_unlocked" gets a HUD banner (Hud._on_events).
		"blueprint":
			_burst(at + Vector3(0, 0.3, 0), Color(0.6, 0.85, 1.0), 16, 0.12, 2.0, 0.6, true)
		"crafted":
			if mine:
				_burst(at + Vector3(0, 1.5, 0), Color(1.0, 0.65, 0.2), 24, 0.14, 4.0, 0.8, true)
				_float_text(at + Vector3(0, 2.8, 0), "%s ready!" % Defs.trap_prop(int(ev.get("k", 0)), "name"),
					Color(1.0, 0.8, 0.45), Color(0.3, 0.12, 0.0), 2.0, 1.0)
		"trap_pickup":
			_burst(at + Vector3(0, 1.0, 0), Color(0.7, 0.55, 0.35), 10, 0.14, 2.5, 0.5)
		"trap_installed":
			_burst(at + Vector3(0, 0.4, 0), Color(0.75, 0.7, 0.65), 24, 0.2, 3.0, 0.7)
			_burst(at + Vector3(0, 1.0, 0), GameSettings.keeper_color(int(ev.get("f", 0)), client.state), 18, 0.12, 3.5, 0.7, true)
		"dismantle", "trap_lost":
			_burst(at + Vector3(0, 0.6, 0), Color(0.6, 0.45, 0.3), 26, 0.22, 3.5, 0.8)
		"trap_fire":
			_trap_fire(int(ev.get("k", 0)), at)
		"door_hit":
			_burst(at + Vector3(0, 1.4, 0), Color(0.55, 0.35, 0.2), 8, 0.16, 3.5, 0.5)
			_textured_burst(at + Vector3(0, 1.8, 0), _star_tex, 2, 0.22, 3.0, 0.4)
		"door_break":
			_burst(at + Vector3(0, 1.4, 0), Color(0.55, 0.35, 0.2), 60, 0.3, 6.0, 1.2)
			_burst(at + Vector3(0, 1.0, 0), Color(0.35, 0.33, 0.38), 30, 0.22, 5.0, 1.0)
			_float_text(at + Vector3(0, 3.2, 0), "CRASH!", Color(1.0, 0.85, 0.4), Color(0.3, 0.05, 0.0), 1.6, 1.4)
		_:
			_battle_spell_fx(ev, at)


func _trap_fire(kind: int, at: Vector3) -> void:
	match kind:
		Defs.Trap.RED_TAPE:
			_burst(at + Vector3(0, 0.6, 0), Color(0.95, 0.15, 0.15), 30, 0.2, 4.0, 0.9)
			_float_text(at + Vector3(0, 2.6, 0), "RED TAPE!", Color(1.0, 0.35, 0.3), Color(0.25, 0.0, 0.0), 1.6, 1.2)
		Defs.Trap.SHREDDER:
			_burst(at + Vector3(0, 0.8, 0), Color(0.98, 0.96, 0.9), 50, 0.22, 6.0, 1.2)
			_burst(at + Vector3(0, 0.8, 0), Color(1.0, 0.8, 0.4), 20, 0.08, 7.0, 0.4, true)
			_float_text(at + Vector3(0, 2.6, 0), "SHRED!", Color(1.0, 1.0, 0.95), Color(0.2, 0.2, 0.25), 1.4, 1.3)
		Defs.Trap.ALARM:
			_flash_light(at + Vector3(0, 3.0, 0), Color(1.0, 0.2, 0.1), 8.0, 1.5)
			_float_text(at + Vector3(0, 3.8, 0), "RING RING RING!", Color(1.0, 0.85, 0.3), Color(0.3, 0.05, 0.0), 2.5, 1.4)


## Performance Review: a jagged bolt of red tape from the ceiling, a flash and a shockwave.
func _smite(at: Vector3) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pts: Array[Vector3] = []
	var y := 16.0
	var x := randf_range(-1.0, 1.0)
	while y > 0.0:
		pts.append(Vector3(x, y, 0))
		y -= randf_range(1.4, 2.4)
		x = clampf(x + randf_range(-1.4, 1.4), -1.8, 1.8)
	pts.append(Vector3(0, 0.1, 0))
	for i in pts.size() - 1:
		var a := pts[i]
		var b := pts[i + 1]
		var w0 := 0.22 * (0.5 + float(i) / pts.size())
		var w1 := 0.22 * (0.5 + float(i + 1) / pts.size())
		for v in [a - Vector3(w0, 0, 0), a + Vector3(w0, 0, 0), b + Vector3(w1, 0, 0),
				a - Vector3(w0, 0, 0), b + Vector3(w1, 0, 0), b - Vector3(w1, 0, 0)]:
			st.add_vertex(v)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(1.0, 0.18, 0.15, 1.0)
	m.emission_enabled = true
	m.emission = Color(1.0, 0.2, 0.12)
	m.emission_energy_multiplier = 3.0
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = at
	add_child(mi)
	var tw := create_tween()
	tw.tween_interval(0.12)
	tw.tween_property(m, "albedo_color:a", 0.0, 0.45)
	tw.tween_callback(mi.queue_free)
	_flash_light(at + Vector3(0, 3.0, 0), Color(1.0, 0.25, 0.15), 14.0, 0.6)
	_burst(at + Vector3(0, 0.5, 0), Color(0.95, 0.12, 0.12), 50, 0.24, 7.0, 1.0)
	_burst(at + Vector3(0, 0.5, 0), Color(0.98, 0.95, 0.88), 30, 0.2, 6.0, 1.0)
	_ground_ring(at, Defs.TILE_SIZE * 1.6, Color(1.0, 0.3, 0.2), 0.5)
	_float_text(at + Vector3(0, 3.4, 0), REVIEW_LINES[randi() % REVIEW_LINES.size()], Color(1.0, 0.4, 0.35), Color(0.2, 0.0, 0.0), 2.0, 1.4)


## Slow puffs rising (coffee steam).
func _steam(at: Vector3, color: Color, amount: int, life: float) -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 0.3
	p.amount = amount
	p.lifetime = life
	p.direction = Vector3.UP
	p.spread = 20.0
	p.initial_velocity_min = 0.8
	p.initial_velocity_max = 1.6
	p.gravity = Vector3(0, 0.6, 0)
	p.scale_amount_min = 0.8
	p.scale_amount_max = 1.6
	var curve := Curve.new()
	curve.add_point(Vector2(0, 0.4))
	curve.add_point(Vector2(1, 1.4))
	p.scale_amount_curve = curve
	var mesh := SphereMesh.new()
	mesh.radius = 0.42
	mesh.height = 0.84
	mesh.radial_segments = 8
	mesh.rings = 4
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = color
	mesh.material = mat
	p.mesh = mesh
	p.position = at
	add_child(p)
	p.emitting = true
	get_tree().create_timer(life + 0.3).timeout.connect(p.queue_free)


## Little green plus signs popping up (healing).
func _plus_burst(at: Vector3, color: Color) -> void:
	for n in 3:
		_float_text(at + Vector3(randf_range(-0.6, 0.6), randf_range(0.0, 0.6), 0), "+", color, Color(0.05, 0.25, 0.1), 1.2, 1.6)


## An expanding ring on the floor.
func _ground_ring(at: Vector3, radius: float, color: Color, life: float) -> void:
	var mi := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.85
	torus.outer_radius = 1.0
	torus.rings = 32
	torus.ring_segments = 6
	mi.mesh = torus
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = color
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = 1.5
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = at + Vector3(0, 0.25, 0)
	mi.scale = Vector3(0.2, 0.2, 0.2)
	add_child(mi)
	var tw := create_tween().set_parallel()
	tw.tween_property(mi, "scale", Vector3(radius, 1.0, radius), life).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(m, "albedo_color:a", 0.0, life).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(mi.queue_free)


## Rally flags, overtime auras and red tape loops follow the replicated state.
func _update_powers(delta: float) -> void:
	_power_t += delta
	var a := client.state.arsenal
	var g := client.state.grid
	for f in client.state.factions.size():
		var p := a.rally_of(f)
		var flag: Dictionary = _flags.get(f, {})
		if p.x < 0:
			if not flag.is_empty():
				flag["node"].queue_free()
				flag["ring"].queue_free()
				_flags.erase(f)
			continue
		if flag.is_empty():
			var node := Models.instance("rally_flag")
			Models.tint(node, "faction", GameSettings.keeper_color(f, client.state), 0.3)
			node.scale = Vector3.ONE * RALLY_FLAG_SCALE
			add_child(node)
			var ring := _ring_decal(GameSettings.keeper_color(f, client.state), 2.6)
			add_child(ring)
			flag = {"node": node, "cloth": node.find_child("Flag", true, false), "ring": ring}
			_flags[f] = flag
		var n: Node3D = flag["node"]
		var centre := TerrainMesher.tile_center(g, p)
		n.position = centre + Vector3(-0.8, 0, 0.6)
		var cloth: Node3D = flag["cloth"]
		if cloth:
			cloth.rotation.y = sin(_power_t * 3.1 + f) * 0.18
			cloth.rotation.x = sin(_power_t * 5.3 + f) * 0.04
		# A slow beacon ring on the floor: grows and fades, over and over.
		var ring: MeshInstance3D = flag["ring"]
		var k := fmod(_power_t * 0.6 + f * 0.3, 1.0)
		ring.position = centre + Vector3(0, 0.08, 0)
		ring.scale = Vector3.ONE * lerpf(0.6, 1.6, k)
		ring.transparency = k
	var tick := client.state.tick
	for id: int in _auras.keys():
		if not a.effects.has(id) or not creatures.get_puppet(id):
			_auras[id]["node"].queue_free()
			_auras.erase(id)
	for id: int in a.effects:
		var puppet := creatures.get_puppet(id)
		if not puppet:
			continue
		var overtime := a.has_effect(id, "overtime", tick)
		var slow := a.has_effect(id, "slow", tick)
		var key := int(overtime) | int(slow) << 1
		var aura: Dictionary = _auras.get(id, {})
		if aura.is_empty() or aura["key"] != key:
			if not aura.is_empty():
				aura["node"].queue_free()
			aura = {"node": _make_aura(overtime, slow), "key": key}
			_auras[id] = aura
		var node: Node3D = aura["node"]
		node.visible = puppet.visible
		node.position = puppet.global_position
		node.rotation.y = _power_t * 2.5


func _make_aura(overtime: bool, slow: bool) -> Node3D:
	var root := Node3D.new()
	add_child(root)
	if overtime:
		var p := CPUParticles3D.new()
		p.amount = 14
		p.lifetime = 0.7
		p.direction = Vector3.UP
		p.spread = 25.0
		p.initial_velocity_min = 1.5
		p.initial_velocity_max = 3.0
		p.gravity = Vector3.ZERO
		p.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
		p.emission_ring_axis = Vector3.UP
		p.emission_ring_radius = 0.7
		p.emission_ring_inner_radius = 0.5
		p.emission_ring_height = 0.0
		var mesh := QuadMesh.new()
		mesh.size = Vector2(0.1, 0.32)
		var mat := StandardMaterial3D.new()
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = Color(1.0, 0.85, 0.25)
		mat.emission_enabled = true
		mat.emission = Color(1.0, 0.8, 0.2)
		mat.emission_energy_multiplier = 2.0
		mesh.material = mat
		p.mesh = mesh
		p.position = Vector3(0, 0.2, 0)
		root.add_child(p)
	if slow:
		# Loops of red tape wrapped around the legs.
		for k in 2:
			var mi := MeshInstance3D.new()
			var torus := TorusMesh.new()
			torus.inner_radius = 0.55 + k * 0.08
			torus.outer_radius = 0.68 + k * 0.08
			torus.rings = 20
			torus.ring_segments = 4
			mi.mesh = torus
			var m := StandardMaterial3D.new()
			m.albedo_color = Color(0.92, 0.12, 0.14)
			m.roughness = 0.35
			mi.material_override = m
			mi.position = Vector3(0, 0.45 + k * 0.35, 0)
			mi.rotation = Vector3(0.25 * (1 - 2 * k), 0, 0.2)
			root.add_child(mi)
	return root


# --- Creature overlays: rescues, headhunting, rallies (SIM contract FX) ----------------

## Rally flags stand this much taller than the model, so they read across the dungeon.
const RALLY_FLAG_SCALE := 1.4


## FX about a creature (id), placed at its puppet; returns false for every other FX.
## Fog of war: an effect of someone else's doing that happens entirely out of the local keeper's
## current sight (FogSight) doesn't show. Effects without a place (or of your own doing) always do.
func in_fog(ev: Dictionary) -> bool:
	var fog: FogSight = creatures.fog if creatures else null
	if fog == null or not fog.active() or int(ev.get("f", -99)) == client.faction:
		return false
	var spots: Array[Vector2i] = []
	if ev.get("p") is Vector2i:
		spots.append(ev["p"])
	for key in ["id", "victim", "v"]:
		var c := client.state.get_creature(int(ev.get(key, -1))) if ev.get(key) is int else null
		if c:
			if c.faction == client.faction:
				return false
			spots.append(c.tile)
			spots.append(c.from_tile)
	if spots.is_empty():
		return false
	for at in spots:
		if fog.in_sight(at):
			return false
	return true


func _creature_fx(ev: Dictionary) -> bool:
	var fx := String(ev["fx"])
	if not fx in ["rescue_pickup", "rescue_drop", "headhunt_start", "headhunted", "rally"]:
		return false
	var g := client.state.grid
	var p: Vector2i = ev.get("p", Vector2i(-1, -1))
	var puppet: PaperPuppet = null if fx == "rally" else creatures.get_puppet(int(ev.get("v" if fx == "rescue_drop" else "id", -1)))
	var at := puppet.global_position if puppet else (TerrainMesher.tile_center(g, p) if g.in_bounds(p) else Vector3.ZERO)
	if not puppet and not g.in_bounds(p):
		return true
	match fx:
		"rescue_pickup":
			_burst(at + Vector3(0, 0.2, 0), Color(0.6, 0.45, 0.35), 12, 0.2, 2.5, 0.5)
			_float_text(at + Vector3(0, 3.0, 0), "Hup!", Color(1.0, 0.95, 0.8), Color(0.25, 0.1, 0.05), 1.2, 0.9)
		"rescue_drop":
			_burst(at + Vector3(0, 0.2, 0), Color(0.6, 0.45, 0.35), 16, 0.22, 2.5, 0.6)
			_plus_burst(at + Vector3(0, 1.4, 0), Color(0.45, 1.0, 0.6))
		"headhunt_start":
			_burst(at + Vector3(0, 1.2, 0), Color(0.98, 0.95, 0.85), 24, 0.2, 3.0, 0.8)
		"headhunted":
			var f := int(ev.get("f", 0))
			var col := GameSettings.keeper_color(f, client.state)
			_stamp(at + Vector3(0, 2.0, 0))
			_burst(at + Vector3(0, 1.2, 0), col.lightened(0.3), 50, 0.2, 5.0, 1.0, true)
			_burst(at + Vector3(0, 1.4, 0), Color(0.98, 0.95, 0.85), 24, 0.24, 4.0, 1.0)
		"rally":
			var f := int(ev.get("f", 0))
			var col := GameSettings.keeper_color(f, client.state)
			for n in 3:
				_ring_pulse(at, col, 3.5 + n * 1.5, 1.0 + n * 0.25, n * 0.18)
			_burst(at + Vector3(0, 0.5, 0), col.lightened(0.3), 40, 0.18, 6.0, 1.0, true)
			_flash_light(at + Vector3(0, 3.0, 0), col, 6.0, 0.8)
			_float_text(at + Vector3(0, 4.6, 0), "ALL-HANDS MEETING!", Color(1.0, 0.9, 0.6), Color(0.3, 0.05, 0.05), 2.5, 1.3)
	return true


## The HIRED! stamp: slams down from big, wobbles, then fades.
func _stamp(at: Vector3) -> void:
	var s := Sprite3D.new()
	s.texture = _stamp_tex
	s.pixel_size = 0.0055
	s.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	s.shaded = false
	s.no_depth_test = true
	s.render_priority = 8
	s.position = at
	s.scale = Vector3.ONE * 2.6
	s.modulate.a = 0.0
	add_child(s)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(s, "scale", Vector3.ONE, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_property(s, "modulate:a", 1.0, 0.12)
	tw.chain().tween_property(s, "scale", Vector3.ONE * 1.12, 0.08)
	tw.chain().tween_property(s, "scale", Vector3.ONE, 0.1)
	tw.chain().tween_interval(1.2)
	tw.chain().tween_property(s, "modulate:a", 0.0, 0.5)
	tw.chain().tween_callback(s.queue_free)


## A flat painted ring on the floor in a keeper's colour (ring.png), radius in world units.
func _ring_decal(color: Color, radius: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(radius * 2.0, radius * 2.0)
	q.orientation = PlaneMesh.FACE_Y
	mi.mesh = q
	var m := StandardMaterial3D.new()
	m.albedo_texture = _ring_tex
	m.albedo_color = Color(color.lightened(0.2), 0.8)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	m.render_priority = 1
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


## One expanding ring decal that fades out (rally flag planted).
func _ring_pulse(at: Vector3, color: Color, radius: float, life: float, delay: float) -> void:
	var mi := _ring_decal(color, radius)
	mi.position = at + Vector3(0, 0.1, 0)
	mi.scale = Vector3.ONE * 0.1
	add_child(mi)
	var tw := create_tween()
	tw.tween_interval(delay)
	tw.tween_property(mi, "scale", Vector3.ONE, life).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.parallel().tween_property(mi, "transparency", 1.0, life).set_ease(Tween.EASE_IN)
	tw.tween_callback(mi.queue_free)


# --- STAFF part: projectiles, hero abilities, the new employees' work ------------------------

const LAWSUIT_LINES := ["Objection!", "See you in court!", "Billable hours!", "Emotional damages!", "Sustained."]
const MICRO_LINES := ["Per my last email...", "Quick sync?", "Let's circle back.", "Is this on the roadmap?",
	"Can you loop me in?", "Just checking in!", "Any updates?", "Let's take this offline."]
const MEETING_LINES := ["Quick sync, everyone!", "Mandatory meeting!", "Bring your laptops!", "This could've been an email."]
const IT_LINES := ["Have you tried turning it off and on again?", "Rebooting...", "Works on my machine.", "Ticket closed!"]
const TEMP_LINES := ["Contract expired.", "Thanks for nothing!", "Back to the agency...", "*crumbles*"]
const INSPECT_LINES := ["Hmm. Non-compliant.", "Is this up to code?", "Where's the permit?"]
const REGIONAL_LINES := ["Let's talk about your numbers.", "I'm not mad. I'm disappointed.", "Synergy. Now."]

var _staff_tex := {}
## creature id -> training binder sprite over its head
var _binders: Dictionary = {}


func _stex(name: String) -> Texture2D:
	if not _staff_tex.has(name):
		_staff_tex[name] = load("res://assets/fx/staff/%s.png" % name)
	return _staff_tex[name]


## Head-height point of a creature's puppet (or the tile), for overlays.
func _over(id: int, fallback: Vector3, k: float = 1.0) -> Vector3:
	var puppet := creatures.get_puppet(id)
	if puppet:
		return puppet.global_position + Vector3(0, puppet.top() * k, 0)
	return fallback + Vector3(0, 1.6 * k, 0)


func _staff_fx(ev: Dictionary) -> bool:
	var fx := String(ev["fx"])
	if not fx in ["shot", "drain", "smite_mark", "smite_holy", "hero_heal", "healed", "training", "micromanage",
			"meeting_call", "lawsuit", "legal_onboard", "reboot", "it_zap", "hacked", "condemned", "inspect",
			"temp_hired", "crumble", "regional_arrives"]:
		return false
	var g := client.state.grid
	var p: Vector2i = ev.get("p", Vector2i(-1, -1))
	if not g.in_bounds(p):
		return true
	var at := TerrainMesher.tile_center(g, p)
	var id := int(ev.get("id", -1))
	match fx:
		"shot":
			_shot(ev, at)
		"drain":
			var from := _over(int(ev.get("victim", -1)), at, 0.6)
			var to := _over(id, at, 0.6)
			for n in 3:
				_fly(_stex("drain"), from + Vector3(randf_range(-0.3, 0.3), randf_range(-0.2, 0.3), 0), to, 0.45 + n * 0.08,
					0.0028, 1.2, n * 0.07)
		"smite_mark":
			var r := float(ev.get("r", 1)) + 0.5
			var secs := float(ev.get("d", 20)) / Defs.TICK_RATE
			_sigil(at, r * Defs.TILE_SIZE, secs)
		"smite_holy":
			_pillar(at, 0.9)
			_burst(at + Vector3(0, 0.8, 0), Color(1.0, 0.95, 0.65), 70, 0.25, 8.0, 1.0, true)
			_ground_ring(at, (float(ev.get("r", 1)) + 0.5) * Defs.TILE_SIZE, Color(1.0, 0.9, 0.5), 0.8)
			_float_text(at + Vector3(0, 3.4, 0), "SMITE!", Color(1.0, 0.95, 0.6), Color(0.15, 0.2, 0.45), 1.6, 1.6)
		"hero_heal":
			_ground_ring(at, (float(ev.get("r", 4)) + 0.5) * Defs.TILE_SIZE, Color(1.0, 0.95, 0.6), 1.0)
			_float_text(_over(id, at) + Vector3(0, 0.6, 0), "Team-building!", Color(1.0, 0.95, 0.7), Color(0.15, 0.2, 0.45), 1.8, 1.1)
		"healed":
			_pop(_over(id, at, 0.8), _stex("heal"), 0.8, 0.006)
			_burst(_over(id, at, 0.5), Color(1.0, 0.95, 0.6), 14, 0.12, 2.5, 0.8, true)
		"training":
			_ring_pulse(at, Color(0.56, 0.83, 1.0), (float(ev.get("r", 3)) + 0.5) * Defs.TILE_SIZE, 0.9, 0.0)
			_float_text(_over(id, at) + Vector3(0, 0.8, 0), "MANDATORY COMPLIANCE TRAINING!", Color(0.6, 0.85, 1.0),
				Color(0.1, 0.1, 0.3), 2.6, 1.3)
		"micromanage":
			var from := _over(id, at, 0.8)
			var to := _over(int(ev.get("v", -1)), at, 0.8)
			_fly(_stex("memo"), from, to, 0.6, 0.004, 1.6, 0.0)
			_float_text(from + Vector3(0, 0.5, 0), MICRO_LINES[randi() % MICRO_LINES.size()], Color(1.0, 0.92, 0.55),
				Color(0.3, 0.15, 0.0), 2.2, 0.9)
		"meeting_call":
			_float_text(_over(id, at) + Vector3(0, 0.5, 0), MEETING_LINES[randi() % MEETING_LINES.size()], Color(1.0, 0.85, 0.55),
				Color(0.3, 0.12, 0.0), 2.4, 1.1)
		"lawsuit":
			var pos := _over(id, at)
			_textured_burst(pos, _coin_tex, 6, 0.3, 4.0, 0.8)
			_float_text(pos + Vector3(0, 0.5, 0), "%s +%d" % [LAWSUIT_LINES[randi() % LAWSUIT_LINES.size()], int(ev.get("amount", 0))],
				Color(1.0, 0.85, 0.3), Color(0.3, 0.0, 0.05), 2.0, 1.0)
		"legal_onboard":
			_fly(_stex("letter"), _over(id, at, 0.7), _over(int(ev.get("v", -1)), at, 0.3), 0.7, 0.003, 1.0, 0.0)
		"reboot":
			_burst(at + Vector3(0, 0.8, 0), Color(0.3, 0.9, 1.0), 24, 0.12, 4.0, 0.7, true)
			_float_text(at + Vector3(0, 2.8, 0), IT_LINES[randi() % IT_LINES.size()], Color(0.55, 0.95, 1.0), Color(0.0, 0.15, 0.25), 2.4, 1.0)
		"it_zap":
			_burst(at + Vector3(randf_range(-0.4, 0.4), 0.7, randf_range(-0.4, 0.4)), Color(0.35, 0.9, 1.0), 6, 0.08, 3.5, 0.3, true)
		"hacked":
			_burst(at + Vector3(0, 1.0, 0), Color(0.35, 0.95, 0.5), 40, 0.14, 5.0, 0.9, true)
			_float_text(at + Vector3(0, 2.8, 0), "HACKED!", Color(0.45, 1.0, 0.55), Color(0.0, 0.2, 0.05), 1.8, 1.3)
		"condemned":
			_stamp(at + Vector3(0, 1.6, 0))
			_float_text(at + Vector3(0, 3.0, 0), "OUT OF ORDER", Color(1.0, 0.95, 0.85), Color(0.5, 0.05, 0.05), 2.4, 1.2)
		"inspect":
			_float_text(_over(id, at) + Vector3(0, 0.4, 0), INSPECT_LINES[randi() % INSPECT_LINES.size()], Color(0.2, 0.3, 0.6),
				Color(1.0, 1.0, 0.95), 2.0, 1.0)
		"temp_hired":
			_burst(at + Vector3(0, 0.6, 0), Color(0.95, 0.92, 0.8), 30, 0.2, 4.0, 0.8)
			_float_text(at + Vector3(0, 2.8, 0), "TEMP!", Color(1.0, 0.9, 0.3), Color(0.25, 0.15, 0.0), 1.6, 1.2)
		"crumble":
			_burst(at + Vector3(0, 0.8, 0), Color(0.93, 0.9, 0.8), 50, 0.2, 3.0, 1.2)
			_burst(at + Vector3(0, 0.4, 0), Color(0.6, 0.55, 0.5), 30, 0.3, 1.5, 1.4)
			_float_text(at + Vector3(0, 2.4, 0), TEMP_LINES[randi() % TEMP_LINES.size()], Color(0.95, 0.92, 0.85), Color(0.15, 0.1, 0.1), 2.0, 1.0)
		"regional_arrives":
			_pillar(at, 5.0)
			_float_text(at + Vector3(0, 5.0, 0), REGIONAL_LINES[randi() % REGIONAL_LINES.size()], Color(1.0, 0.95, 0.6),
				Color(0.15, 0.2, 0.45), 3.0, 1.5)
	return true


## A paper projectile from the attacker to the victim: a fluttering letter, a jittery zap, or a beam.
func _shot(ev: Dictionary, at: Vector3) -> void:
	var from := _over(int(ev.get("id", -1)), at, 0.62)
	var to := _over(int(ev.get("victim", -1)), at, 0.5)
	var secs := maxf(0.1, float(ev.get("ticks", 4)) / Defs.TICK_RATE)
	match String(ev.get("kind", "letter")):
		"beam":
			_beam(from, to, 0.35)
			_flash_light(from, Color(1.0, 0.95, 0.7), 3.0, 0.3)
		"zap":
			_fly(_stex("zap"), from, to, secs, 0.0032, 0.4, 0.0, true)
		_:
			_fly(_stex("letter"), from, to, secs, 0.0034, 1.4, 0.0)


## A billboard sprite flying from a to b along a little arc (arc: height in world units); flutter
## flips it like paper, jitter shakes it like electricity.
func _fly(tex: Texture2D, a: Vector3, b: Vector3, secs: float, pixel: float, arc: float, delay: float,
		jitter: bool = false) -> void:
	if not tex:
		return
	var s := Sprite3D.new()
	s.texture = tex
	s.pixel_size = pixel
	s.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	s.shaded = false
	s.no_depth_test = true
	s.render_priority = 6
	s.position = a
	s.visible = delay <= 0.0
	add_child(s)
	var flip := b.x < a.x
	var tw := create_tween()
	if delay > 0.0:
		tw.tween_interval(delay)
		tw.tween_callback(func() -> void: s.visible = true)
	tw.tween_method(func(t: float) -> void:
		var q := a.lerp(b, t) + Vector3(0, sin(t * PI) * arc, 0)
		if jitter:
			q += Vector3(randf_range(-0.15, 0.15), randf_range(-0.15, 0.15), 0)
		s.position = q
		var k := cos(t * 18.0) if not jitter else 1.0
		s.scale = Vector3((-1.0 if flip else 1.0) * (0.6 + 0.4 * absf(k)), 1.0, 1.0), 0.0, 1.0, secs)
	tw.tween_callback(s.queue_free)


## A straight beam of holy light between two points, facing the camera; fades out.
func _beam(a: Vector3, b: Vector3, life: float) -> void:
	var cam := get_viewport().get_camera_3d()
	var d := b - a
	var length := d.length()
	if length < 0.1:
		return
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(length, 0.9)
	mi.mesh = q
	var m := StandardMaterial3D.new()
	m.albedo_texture = _stex("beam")
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.no_depth_test = true
	m.render_priority = 5
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mid := (a + b) * 0.5
	var x := d / length
	var to_cam := (cam.global_position - mid).normalized() if cam else Vector3.UP
	var z := (to_cam - x * to_cam.dot(x)).normalized()
	if z.length() < 0.01:
		z = Vector3.UP
	var y := z.cross(x).normalized()
	mi.transform = Transform3D(Basis(x, y, z), mid)
	add_child(mi)
	var tw := create_tween()
	tw.tween_property(m, "albedo_color:a", 0.0, life).set_ease(Tween.EASE_IN)
	tw.tween_callback(mi.queue_free)


## The smite target: a golden sigil on the floor that grows until the blast lands.
func _sigil(at: Vector3, size: float, secs: float) -> void:
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(size * 2.0, size * 2.0)
	q.orientation = PlaneMesh.FACE_Y
	mi.mesh = q
	var m := StandardMaterial3D.new()
	m.albedo_texture = _stex("smite")
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	m.render_priority = 2
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = at + Vector3(0, 0.12, 0)
	mi.scale = Vector3.ONE * 0.3
	add_child(mi)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(mi, "scale", Vector3.ONE, secs).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(mi, "rotation:y", TAU * 0.5, secs + 0.4)
	tw.chain().tween_property(m, "albedo_color:a", 0.0, 0.4)
	tw.chain().tween_callback(mi.queue_free)
	_flash_light(at + Vector3(0, 1.5, 0), Color(1.0, 0.9, 0.5), 3.0, secs)


## Training binders over stunned creatures (creature effect "training").
func _update_staff(_delta: float) -> void:
	var a := client.state.arsenal
	var tick := client.state.tick
	for id: int in _binders.keys():
		if not a.has_effect(id, "training", tick) or not creatures.get_puppet(id):
			_binders[id].queue_free()
			_binders.erase(id)
	for id: int in a.effects:
		if not a.has_effect(id, "training", tick) or _binders.has(id):
			continue
		var puppet := creatures.get_puppet(id)
		if not puppet:
			continue
		var s := Sprite3D.new()
		s.texture = _stex("training")
		s.pixel_size = 0.0045
		s.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		s.shaded = false
		s.no_depth_test = true
		s.render_priority = 6
		add_child(s)
		_binders[id] = s
	for id: int in _binders:
		var puppet := creatures.get_puppet(id)
		var s: Sprite3D = _binders[id]
		s.visible = puppet.visible
		s.position = puppet.global_position + Vector3(0, puppet.top() + 0.6 + sin(_power_t * 4.0 + id) * 0.12, 0)



# --- COMBAT: battle spells ---------------------------------------------------------------------

const TEAM_LINES := ["TEAM BUILDING!", "SYNERGY!", "Trust fall!", "Go team!"]
const FUN_LINES := ["MANDATORY FUN!", "Fun is compulsory!", "Party time. Or else."]
const RETREAT_LINES := ["FALL BACK!", "Strategic retreat!", "Regroup at the office!"]


func _battle_spell_fx(ev: Dictionary, at: Vector3) -> void:
	var f := int(ev.get("f", 0))
	var col := GameSettings.keeper_color(f, client.state) if f >= 0 and f < client.state.factions.size() else Color.WHITE
	var r := float(ev.get("r", 2)) + 0.5
	match String(ev["fx"]):
		"team_building":
			_ground_ring(at, r * Defs.TILE_SIZE, Color(1.0, 0.55, 0.2), 0.8)
			_ring_pulse(at, col, r * Defs.TILE_SIZE, 0.9, 0.0)
			_burst(at + Vector3(0, 1.2, 0), Color(1.0, 0.7, 0.25), 50, 0.16, 6.0, 0.9, true)
			_flash_light(at + Vector3(0, 2.5, 0), Color(1.0, 0.6, 0.25), 6.0, 0.6)
			_float_text(at + Vector3(0, 3.6, 0), TEAM_LINES[randi() % TEAM_LINES.size()], Color(1.0, 0.8, 0.4), Color(0.3, 0.08, 0.0), 2.0, 1.4)
		"mandatory_fun":
			for c: Color in [Color(1.0, 0.85, 0.2), Color(0.45, 1.0, 0.7), Color(1.0, 0.4, 0.55), Color(0.5, 0.75, 1.0)]:
				_burst(at + Vector3(randf_range(-1.5, 1.5), 1.5, randf_range(-1.5, 1.5)), c, 22, 0.14, 6.5, 1.3)
			_ring_pulse(at, Color(1.0, 0.85, 0.3), r * Defs.TILE_SIZE, 0.8, 0.0)
			_textured_burst(at + Vector3(0, 1.6, 0), _star_tex, 10, 0.3, 5.0, 1.0)
			_float_text(at + Vector3(0, 3.6, 0), FUN_LINES[randi() % FUN_LINES.size()], Color(1.0, 0.9, 0.45), Color(0.35, 0.05, 0.25), 2.2, 1.4)
		"retreat":
			_ring_pulse(at, Color(0.95, 0.95, 0.9), r * Defs.TILE_SIZE, 0.9, 0.0)
			_burst(at + Vector3(0, 1.0, 0), Color(0.97, 0.97, 0.93), 36, 0.2, 4.0, 0.8)
			_float_text(at + Vector3(0, 3.6, 0), RETREAT_LINES[randi() % RETREAT_LINES.size()], Color(0.95, 0.97, 1.0), Color(0.1, 0.12, 0.3), 2.0, 1.3)
