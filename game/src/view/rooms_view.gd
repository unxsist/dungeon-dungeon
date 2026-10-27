class_name RoomsView
extends Node3D
## The living parts of the HR Office, Shredding & Recycling, the Conference Room and the Server
## Room that aren't furniture (RoomDecor lays out the furniture and owns this node):
##   - remains (GameState.remains): a body bag where someone fell, or over an imp's shoulder
##   - burning server racks (room_val 1 on a Server Room tile): a rack_fire model per tile
##   - the MEETING IN PROGRESS banner lights up while a meeting is on (RoomRules.meeting_on)
##   - one-shot effects for the rooms' FX events (recycling confetti, fires, interviews, meetings)

const SYNC_SEC := 0.25
const SHOULDER := 1.9
const MEETING_LINES := ["Let's take this offline.", "Can everyone see my screen?", "You're on mute.",
	"Per my last email...", "Let's circle back.", "Synergy!", "Quick sync?", "Who's taking minutes?",
	"Let's park that.", "Low-hanging fruit!", "Is this a hard stop?", "Ping me after."]
const INTERVIEW_LINES := ["Why are you leaving Heaven?", "Rate your halo, 1 to 5.", "Any feedback for management?",
	"Where do you see yourself in eternity?", "Describe your ideal smite.", "Please sign here. And here.",
	"Was it the harp music?", "Would you recommend Heaven to a friend?"]
const SOUL_COLOR := Color(0.55, 0.9, 1.0)

var client: Client
## remains id -> Node3D (a body bag)
var _bags: Dictionary = {}
## burning tile index -> Node3D (rack_fire)
var _fires: Dictionary = {}
var _sync := 0.0
var _t := 0.0
var _bound := false
var _sign_on := -1


func setup(c: Client) -> void:
	client = c
	for n: Node3D in _bags.values():
		n.queue_free()
	_bags.clear()
	for n: Node3D in _fires.values():
		n.queue_free()
	_fires.clear()
	if not _bound:
		_bound = true
		client.events_applied.connect(_on_events)


func _decor() -> RoomDecor:
	return get_parent() as RoomDecor


func _puppet(id: int) -> Node3D:
	var wv := get_parent().get_parent() as WorldView if get_parent() else null
	if wv and wv.creatures:
		return wv.creatures.get_puppet(id)
	return null


func _process(delta: float) -> void:
	if not client or not client.is_ready():
		return
	_t += delta
	_sync -= delta
	if _sync <= 0.0:
		_sync = SYNC_SEC
		_sync_bags()
		_sync_fires()
	_place_bags(delta)
	_light_meeting_sign()


# --- remains ------------------------------------------------------------------------------

func _sync_bags() -> void:
	var rem := client.state.remains
	for id: int in _bags.keys():
		if not rem.has(id):
			(_bags[id] as Node3D).queue_free()
			_bags.erase(id)
	for id: int in rem:
		if _bags.has(id):
			continue
		var r: Dictionary = rem[id]
		var hero := Defs.is_hero(int(r["k"]))
		var node := Models.instance("body_bag_hero" if hero else "body_bag")
		if not hero:
			Models.tint(node, "faction", GameSettings.keeper_color(int(r["f"]), client.state))
		var big := Defs.CREATURE_PROPS.has(int(r["k"])) and int(Defs.creature_prop(int(r["k"]), "hp")) >= 150
		node.scale = Vector3.ONE * (1.15 if big else 0.9)
		node.rotation.y = float(posmod(id * 37, 628)) / 100.0
		add_child(node)
		_bags[id] = node
		node.position = _rest_pos(id, r)


func _rest_pos(id: int, r: Dictionary) -> Vector3:
	var g := client.state.grid
	var h := float((id * 2654435761) & 0xffff) / 65535.0
	return TerrainMesher.tile_center(g, r["p"]) + Vector3(cos(h * TAU), 0.02, sin(h * TAU)) * 0.5


func _place_bags(delta: float) -> void:
	var rem := client.state.remains
	for id: int in _bags:
		if not rem.has(id):
			continue
		var r: Dictionary = rem[id]
		var node: Node3D = _bags[id]
		var by := int(r["by"])
		var carrier := _puppet(by) if by >= 0 else null
		if carrier:
			var want := carrier.global_position + Vector3(0, SHOULDER, 0)
			node.position = want if node.position.distance_to(want) > 6.0 else node.position.lerp(want, minf(1.0, delta * 14.0))
			node.rotation = Vector3(0.0, 0.0, 0.35 + 0.08 * sin(_t * 9.0 + id))
		else:
			var rest := _rest_pos(id, r)
			if node.position.distance_to(rest) > 0.05:
				node.position = node.position.lerp(rest, minf(1.0, delta * 10.0))
			node.rotation = Vector3(0.0, float(posmod(id * 37, 628)) / 100.0, 0.0)


# --- server fires -------------------------------------------------------------------------

func _sync_fires() -> void:
	var g := client.state.grid
	var burning := {}
	for i in g.room.size():
		if g.room[i] == Defs.Room.SERVER and g.room_val[i] == 1:
			burning[i] = true
	for i: int in _fires.keys():
		if not burning.has(i):
			(_fires[i] as Node3D).queue_free()
			_fires.erase(i)
	for i: int in burning:
		if _fires.has(i):
			continue
		var node := Models.instance("rack_fire")
		node.position = TerrainMesher.tile_center(g, g.pos(i)) + Vector3(0, 0.05, 0)
		add_child(node)
		_fires[i] = node
		var decor := _decor()
		if decor and decor.life:
			decor.life.add(node, "rack_fire", [i])


## The MEETING IN PROGRESS banner (shared by every Conference Room) lights up during meetings.
func _light_meeting_sign() -> void:
	var m := RoomDecor._poster_mats.get("banner_meeting") as StandardMaterial3D
	if not m:
		return
	var on := RoomRules.meeting_on(client.state.tick)
	if int(on) != _sign_on:
		_sign_on = int(on)
		m.emission_enabled = on
		m.emission_texture = m.albedo_texture
		m.emission = Color.WHITE
		m.albedo_color = Color.WHITE if on else Color(0.45, 0.4, 0.42)
	if on:
		m.emission_energy_multiplier = 0.9 + 0.35 * (0.5 + 0.5 * sin(_t * 5.0))


# --- effects ---------------------------------------------------------------------------------

func _on_events(events: Array) -> void:
	for ev in events:
		if ev["t"] == GameState.Ev.FX:
			_on_fx(ev)


func _on_fx(ev: Dictionary) -> void:
	var g := client.state.grid
	var p: Vector2i = ev.get("p", Vector2i(-1, -1))
	if not g.in_bounds(p):
		return
	var at := TerrainMesher.tile_center(g, p)
	var who := _puppet(int(ev.get("id", -1)))
	var head := (who.global_position if who else at) + Vector3(0, 2.6, 0)
	match String(ev["fx"]):
		"recycle":
			_burst(at + Vector3(0, 1.4, 0), Color(0.97, 0.95, 0.88), 40, 0.16, 5.0, 1.4)
			_burst(at + Vector3(0, 1.0, 0), Color(0.58, 0.8, 0.26), 16, 0.14, 4.0, 1.0, true)
			_float_text(at + Vector3(0, 2.6, 0), "+%d souls" % int(ev.get("amount", 0)), SOUL_COLOR, Color(0.05, 0.15, 0.3), 1.8, 1.0)
		"body_pickup":
			_burst(at + Vector3(0, 0.3, 0), Color(0.55, 0.45, 0.4), 10, 0.18, 2.0, 0.5)
		"remains_gone":
			_burst(at + Vector3(0, 0.4, 0), Color(0.6, 0.58, 0.55), 18, 0.25, 1.5, 1.0)
		"server_fire":
			_burst(at + Vector3(0, 1.5, 0), Color(1.0, 0.55, 0.15), 30, 0.18, 5.0, 0.9, true)
			_float_text(at + Vector3(0, 3.2, 0), "FIRE!", Color(1.0, 0.45, 0.2), Color(0.3, 0.02, 0.0), 2.0, 1.4)
		"extinguish":
			_burst(at + Vector3(0, 1.2, 0), Color(0.92, 0.97, 1.0), 40, 0.22, 4.0, 1.2)
		"extinguished":
			_burst(at + Vector3(0, 1.6, 0), Color(0.85, 0.88, 0.9), 30, 0.35, 2.0, 1.6)
			_float_text(at + Vector3(0, 3.0, 0), "Fire out!", Color(0.8, 0.95, 1.0), Color(0.05, 0.15, 0.3), 1.6, 1.0)
		"meltdown":
			_burst(at + Vector3(0, 1.0, 0), Color(0.15, 0.13, 0.13), 50, 0.5, 3.0, 2.0)
			_burst(at + Vector3(0, 1.0, 0), Color(1.0, 0.4, 0.1), 30, 0.15, 6.0, 1.0, true)
			_float_text(at + Vector3(0, 3.4, 0), "MELTDOWN!", Color(1.0, 0.3, 0.2), Color(0.2, 0.0, 0.0), 2.4, 1.6)
		"hr_intake":
			var line := "EXIT INTERVIEW" if bool(ev.get("hero", false)) else "ONBOARDING..."
			_float_text(at + Vector3(0, 2.6, 0), line, Color(1.0, 0.6, 0.8), Color(0.25, 0.05, 0.2), 2.2, 1.2)
			_burst(at + Vector3(0, 0.8, 0), Color(1.0, 0.55, 0.75), 20, 0.15, 3.0, 0.9, true)
		"hr_interview":
			_float_text(at + Vector3(0, 3.0, 0), INTERVIEW_LINES[randi() % INTERVIEW_LINES.size()], Color(1, 1, 1),
				Color(0.3, 0.08, 0.25), 2.6, 0.9)
			if int(ev.get("f", -1)) == client.faction:
				_float_text(at + Vector3(0.6, 1.6, 0), "+souls", SOUL_COLOR, Color(0.05, 0.15, 0.3), 1.4, 0.7)
		"hr_processed":
			_burst(at + Vector3(0, 1.0, 0), Color(1.0, 0.9, 0.6), 30, 0.2, 4.0, 1.0, true)
			_float_text(at + Vector3(0, 2.8, 0), "PROCESSED", Color(1.0, 0.35, 0.45), Color(0.25, 0.0, 0.05), 2.2, 1.4)
		"hr_escape":
			_float_text(head, "I'm out of here!", Color(1.0, 0.95, 0.6), Color(0.3, 0.2, 0.0), 2.0, 1.1)
		"meeting_start":
			_float_text(at + Vector3(0, 3.2, 0), "MEETING!", Color(1.0, 0.5, 0.35), Color(0.3, 0.05, 0.0), 2.4, 1.4)
		"meeting_end":
			_float_text(at + Vector3(0, 3.0, 0), "Let's circle back.", Color(0.95, 0.9, 0.8), Color(0.25, 0.15, 0.05), 2.2, 1.0)
		"meeting_talk":
			_float_text(head, MEETING_LINES[randi() % MEETING_LINES.size()], Color(1, 1, 1), Color(0.25, 0.15, 0.05), 2.4, 0.9)
		"rally_meeting":
			_float_text(at + Vector3(0, 3.6, 0), "Counts as a meeting! +morale", Color(0.6, 1.0, 0.6), Color(0.05, 0.2, 0.05), 2.4, 1.0)


func _burst(at: Vector3, color: Color, amount: int, size: float, speed: float, life: float, glow: bool = false) -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 0.9
	p.amount = amount
	p.lifetime = life
	p.direction = Vector3.UP
	p.spread = 70.0
	p.initial_velocity_min = speed * 0.5
	p.initial_velocity_max = speed
	p.gravity = Vector3(0, -6.0, 0)
	p.angular_velocity_min = -200.0
	p.angular_velocity_max = 200.0
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.2
	var mesh := QuadMesh.new()
	mesh.size = Vector2(size, size * 0.7)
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
