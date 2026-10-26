class_name TutorialGuide
extends Node
## Runs Orientation Day on the UI side: works out the current step from the replicated state
## (Tutorial.check on the client mirror, plus facts latched from events and the view), shows the
## step's goals in the ObjectivesPanel, has Head Office read the step's line (with subtitles),
## points at what to click (TutorialPointer), pops the mascot in (TutorialCard), and tells the
## TutorialHost (single player) when a step starts so it can lend a hand.
##
## Goals stay done once met, so steps the player got ahead of are skipped silently. The panel
## offers "Skip step" (marks the step done; the host still makes sure later steps have staff)
## and "Leave Orientation" (the match carries on as a normal game with the advisor).

signal left
signal step_changed(index: int)

const UPDATE_SEC := 0.2
## The camera counts as moved once its focus travelled this far (world units) or turned.
const CAMERA_MOVE := 6.0

var client: Client
var hud: Hud
var world: WorldView
var narrator: Narrator
var host: TutorialHost
var panel: ObjectivesPanel
var pointer: TutorialPointer
var card: TutorialCard

## Current step (index into Tutorial.STEPS); STEPS.size() - 1 is the closing "done" step.
var step := -1
## goal id -> true once met
var done := {}
## Latched observations (see Tutorial.check).
var facts := {}
var active := true

var _timer := 0.0
var _cam_start := Transform3D()
var _cam_set := false
## The camera glides into place when the match starts: look for movement after this.
var _cam_wait := 1.5
var _down_ids := {}
var _payday_hooked := false
## A new step glides the camera to its spot in the dungeon if that is off screen.
var _look_pending := false
var _started := false


func setup(c: Client, h: Hud, w: WorldView, n: Narrator, host_side: TutorialHost, objectives: ObjectivesPanel) -> void:
	client = c
	hud = h
	world = w
	narrator = n
	host = host_side
	panel = objectives
	pointer = TutorialPointer.new()
	pointer.name = "TutorialPointer"
	hud.add_child(pointer)
	card = TutorialCard.new()
	card.name = "TutorialCard"
	hud.add_child(card)
	panel.action.connect(_on_action)
	client.events_applied.connect(_on_events)
	client.announce.connect(func(key: String) -> void:
		if key == "rescued":
			facts["rescued"] = true
		elif key == "payday_paid" or key == "payday_unpaid":
			facts["payday"] = true)


## Begin at step `from` (dev: --tutorial-step=N); earlier steps count as done.
func start(from := 0) -> void:
	_started = true
	var me := client.my_faction()
	facts["start_gold"] = me.gold if me else 0
	from = clampi(from, 0, Tutorial.STEPS.size() - 1)
	for i in from:
		for g in Tutorial.goal_ids(i):
			done[g] = true
		facts["camera"] = true
	_update()


func _process(delta: float) -> void:
	if not active or not _started or not client.is_ready():
		return
	_watch_camera()
	_hook_payday()
	_timer -= delta
	if _timer <= 0.0:
		_timer = UPDATE_SEC
		_update()
	_aim()


func _update() -> void:
	var st := client.state
	var f := client.faction
	if st == null or f < 0:
		return
	_track_down(st, f)
	for i in Tutorial.STEPS.size():
		for g in Tutorial.goal_ids(i):
			if not done.get(g, false) and Tutorial.check(g, st, f, facts):
				done[g] = true
	var next := _first_open()
	if next != step:
		_enter(next)
	_refresh_panel()


func _first_open() -> int:
	for i in Tutorial.STEPS.size():
		for g in Tutorial.goal_ids(i):
			if not done.get(g, false):
				return i
	return Tutorial.STEPS.size() - 1


func _enter(i: int) -> void:
	var prev := step
	step = i
	_look_pending = true
	var s: Dictionary = Tutorial.STEPS[i]
	if host:
		# Steps passed over on the way were all done already.
		for k in range(maxi(prev + 1, 0), i):
			host.enter(Tutorial.STEPS[k]["id"], true)
		host.enter(s["id"])
	if narrator:
		narrator.clear_queue("tut_")
		if prev >= 0 and i > prev:
			narrator.say("tut_good")
		narrator.say(s["say"])
	var last := i == Tutorial.STEPS.size() - 1
	if last:
		card.show_card("clipboard", s["title"], "Orientation Day", true)
	elif prev >= 0 and i > prev:
		card.show_card("thumbs", s["title"], "Step %d of %d" % [i + 1, Tutorial.STEPS.size() - 1])
	else:
		card.show_card("point", s["title"], "Step %d of %d" % [i + 1, Tutorial.STEPS.size() - 1])
	step_changed.emit(i)


func _refresh_panel() -> void:
	var s: Dictionary = Tutorial.STEPS[step]
	var last := step == Tutorial.STEPS.size() - 1
	panel.set_header("Orientation Day", ObjectivesPanel.art("orientation"),
		"" if last else "%d / %d" % [step + 1, Tutorial.STEPS.size() - 1])
	var rows: Array = [{"text": s["title"], "icon": ObjectivesPanel.art("objective"), "title": true}]
	for g: Array in s["goals"]:
		rows.append({"text": g[1], "hint": g[2], "done": bool(done.get(g[0], false)) and not last})
	if last:
		rows.back()["done"] = true
	panel.set_items(rows)
	var acts: Array = []
	if bool(s.get("ack", false)):
		acts.append(["ack", "Got it"])
	if not last:
		acts.append(["skip", "Skip step"])
	acts.append(["leave", "Close" if last else "Leave Orientation"])
	panel.set_actions(acts)


func _on_action(id: String) -> void:
	match id:
		"ack", "skip":
			for g in Tutorial.goal_ids(step):
				done[g] = true
			if id == "ack":
				facts["payday"] = true
			_update()
		"leave":
			leave()


## Stop guiding (the match goes on).
func leave() -> void:
	active = false
	pointer.clear()
	card.hide_card()
	if narrator:
		narrator.clear_queue("tut_")
	left.emit()


# --- Facts from events and the view -------------------------------------------------

func _on_events(events: Array) -> void:
	var st := client.state
	var f := client.faction
	for ev: Dictionary in events:
		match ev["t"]:
			GameState.Ev.HAND:
				if int(ev["f"]) == f and not (ev["hand"] as Array).is_empty():
					facts["pick"] = true
			GameState.Ev.SPELL_CD:
				if int(ev["f"]) == f and int(ev["s"]) != Defs.Spell.SUMMON_IMP:
					facts["cast"] = true
			GameState.Ev.FX:
				var fx := String(ev["fx"])
				var c := st.get_creature(int(ev.get("id", -1)))
				var mine := c != null and c.faction == f
				match fx:
					"drop":
						if mine:
							facts["drop"] = true
					"slap":
						if mine:
							facts["slap"] = true
					"rescue_drop", "headhunt_start":
						if mine:
							facts["rescued"] = true
					"meeting", "rally":
						var p: Variant = ev.get("p")
						if int(ev.get("f", -1)) == f and p is Vector2i and st.grid.in_bounds(p):
							var o := st.grid.get_owner(p)
							if o >= 0 and o != f:
								facts["flag"] = true


## Knocked-out staff of yours: back on their feet, or lying in your Lair, counts as rescued.
func _track_down(st: GameState, f: int) -> void:
	var carried: int = Defs.CState.get("CARRIED", -1)
	for c: Creature in st.creatures.values():
		if c.faction == f and c.state == Defs.CState.DOWN:
			_down_ids[c.id] = true
	for id: int in _down_ids.keys():
		var c := st.get_creature(id)
		if c == null or c.faction != f:
			_down_ids.erase(id)
			continue
		var in_lair := st.grid.get_room(c.tile) == Defs.Room.LAIR and st.grid.is_owned_by(c.tile, f)
		var up := c.state != Defs.CState.DOWN and c.state != Defs.CState.HELD and c.state != carried
		if up or (in_lair and c.state != Defs.CState.HELD and c.state != carried):
			facts["rescued"] = true
			_down_ids.erase(id)


func _watch_camera() -> void:
	if facts.get("camera", false) or not world or not world.rig or not world.rig.camera:
		return
	if _cam_wait > 0.0:
		_cam_wait -= get_process_delta_time()
		return
	var xf := world.rig.camera.global_transform
	if not _cam_set:
		_cam_start = xf
		_cam_set = true
		return
	if xf.origin.distance_to(_cam_start.origin) > CAMERA_MOVE or not xf.basis.is_equal_approx(_cam_start.basis):
		facts["camera"] = true


func _hook_payday() -> void:
	if _payday_hooked:
		return
	var box := _payday_box()
	if box:
		_payday_hooked = true
		box.mouse_entered.connect(func() -> void:
			if step == Tutorial.step_index("payday"):
				facts["payday"] = true)


# --- What to point at ---------------------------------------------------------------

func _aim() -> void:
	if step < 0 or step >= Tutorial.STEPS.size() - 1:
		pointer.clear()
		return
	var goal := ""
	for g in Tutorial.goal_ids(step):
		if not done.get(g, false):
			goal = g
			break
	var st := client.state
	var f := client.faction
	var me := client.my_faction()
	match goal:
		"mark_gold":
			_point_tile(Tutorial.seam(st, f), "Gold")
		"gold_in":
			_point_tile(me.heart, "The Boss")
		"treasury":
			_point_room(Defs.Room.TREASURY)
		"lair":
			_point_room(Defs.Room.LAIR)
		"break_room":
			_point_room(Defs.Room.BREAK_ROOM)
		"library":
			_point_room(Defs.Room.LIBRARY)
		"workshop":
			_point_room(Defs.Room.WORKSHOP)
		"portal", "recruit":
			_point_tile(Tutorial.portal(st, f), "Portal")
		"payday":
			var box := _payday_box()
			if box:
				pointer.point_control(box)
		"cast":
			if hud.hand.mode == HandController.Mode.SPELL and hud.hand.spell == Defs.Spell.OVERTIME:
				_point_creature(_a_recruit(), "")
			else:
				_point_spell(Defs.Spell.OVERTIME)
		"pick", "slap":
			if goal == "pick" and not me.hand.is_empty():
				pointer.clear()
			else:
				_point_creature(_a_recruit(), "")
		"drop":
			if me.hand.is_empty():
				_point_creature(_a_recruit(), "")
			else:
				_point_tile(_a_room_tile(Defs.Room.LAIR, me.heart), "Drop here")
		"trap":
			if hud.hand.mode == HandController.Mode.TRAP:
				pointer.clear()
			else:
				_point_trap()
		"armed":
			pointer.clear()
		"guard":
			_point_tile(me.heart, "The Boss")
		"repel":
			var hero := _nearest_hero(me.heart)
			if hero:
				_point_creature(hero, "Auditor")
			else:
				var gate := me.gate
				if st.grid.in_bounds(gate):
					_point_tile(gate, "Pearly Gate")
				else:
					pointer.clear()
		"rescue":
			var down := _a_down()
			if down:
				_point_creature(down, "Out cold")
			else:
				pointer.clear()
		"flag":
			if hud.hand.mode == HandController.Mode.SPELL and String(Defs.spell_prop(hud.hand.spell, "target", "")) == "flag":
				_point_tile(Tutorial.rival_ground(st, f), "Rival ground")
			else:
				_point_spell(TutorialHost._flag_spell())
		"close":
			var r := Tutorial.rival(st, f)
			if r >= 0:
				_point_tile(st.factions[r].heart, "Rival Boss")
		_:
			pointer.clear()


func _point_tile(p: Vector2i, label: String) -> void:
	var g := client.state.grid
	if not g.in_bounds(p):
		pointer.clear()
		return
	_point_world(TerrainMesher.tile_center(g, p) + Vector3(0, 1.0, 0), label)


func _point_creature(c: Creature, label: String) -> void:
	if c == null:
		pointer.clear()
		return
	var puppet := world.creatures.get_puppet(c.id) if world.creatures else null
	if puppet:
		_point_world(puppet.global_position + Vector3(0, 2.2, 0), label)
	else:
		_point_tile(c.tile, label)


func _point_world(pos: Vector3, label: String) -> void:
	pointer.camera = world.rig.camera
	pointer.point_world(pos, label)
	if _look_pending:
		_look_pending = false
		var cam := world.rig.camera
		var vp := cam.get_viewport().get_visible_rect().grow(-80.0)
		if cam.is_position_behind(pos) or not vp.has_point(cam.unproject_position(pos)):
			world.rig.focus(pos)


## A room button on the Rooms tab (or the tab itself while another tab is open).
func _point_room(room: int) -> void:
	_look_pending = false
	if hud.hand.mode == HandController.Mode.BUILD and hud.hand.build_room == room:
		pointer.clear()
		return
	var btns: Variant = hud.commands.get("_room_btns")
	if btns is Dictionary and (btns as Dictionary).has(room):
		var b: Control = btns[room]
		if b.is_visible_in_tree():
			pointer.point_control(b)
			return
	_point_tab(CommandPanel.Tab.ROOMS, "Rooms")


func _point_spell(spell: int) -> void:
	var btns: Variant = hud.commands.get("_spell_btns")
	if btns is Array:
		for b: Control in btns:
			if b.get_meta("spell", -1) == spell and b.is_visible_in_tree():
				pointer.point_control(b)
				return
	_point_tab(CommandPanel.Tab.SPELLS, "Spells")


func _point_trap() -> void:
	var btns: Variant = hud.commands.get("_trap_btns")
	if btns is Dictionary and (btns as Dictionary).has(Defs.Trap.RED_TAPE):
		var b: Control = btns[Defs.Trap.RED_TAPE]
		if b.is_visible_in_tree():
			pointer.point_control(b)
			return
	_point_tab(CommandPanel.Tab.TRAPS, "Traps")


func _point_tab(i: int, text: String) -> void:
	var tabs: Variant = hud.commands.get("_tabs")
	if tabs is Array and i < (tabs as Array).size():
		pointer.point_control(tabs[i])
		return
	var b := _find_button(hud.commands, text)
	if b:
		pointer.point_control(b)
	else:
		pointer.clear()


func _payday_box() -> Control:
	var items: Variant = hud.resources.get("_items")
	if items is Dictionary and (items as Dictionary).has("payday"):
		var box: Variant = items["payday"].get("box")
		if box is Control:
			return box
	return null


static func _find_button(root: Node, text: String) -> Control:
	for n in root.find_children("*", "BaseButton", true, false):
		if n is Button and String((n as Button).text).to_lower().begins_with(text.to_lower()):
			return n
	return null


func _a_recruit() -> Creature:
	var best: Creature = null
	for c: Creature in client.state.creatures.values():
		if c.faction == client.faction and Tutorial.is_recruit(c) and c.state != Defs.CState.HELD and c.state != Defs.CState.DOWN:
			if best == null or c.id < best.id:
				best = c
	if best == null:
		for c: Creature in client.state.creatures.values():
			if c.faction == client.faction and c.state != Defs.CState.HELD:
				return c
	return best


func _a_down() -> Creature:
	for c: Creature in client.state.creatures.values():
		if c.faction == client.faction and c.state == Defs.CState.DOWN:
			return c
	return null


func _nearest_hero(from: Vector2i) -> Creature:
	var best: Creature = null
	var bd := 1 << 30
	for c: Creature in client.state.creatures.values():
		if c.faction == Defs.HEROES:
			var d := maxi(absi(c.tile.x - from.x), absi(c.tile.y - from.y))
			if d < bd:
				bd = d
				best = c
	return best


func _a_room_tile(room: int, near: Vector2i) -> Vector2i:
	var g := client.state.grid
	var best := near + Vector2i(0, 2)
	var bd := 1 << 30
	for i in g.room.size():
		if g.room[i] == room and g.owner[i] == client.faction + 1:
			var p := g.pos(i)
			var d := maxi(absi(p.x - near.x), absi(p.y - near.y))
			if d < bd:
				bd = d
				best = p
	return best
