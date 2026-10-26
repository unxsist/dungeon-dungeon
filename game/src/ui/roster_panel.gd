class_name RosterPanel
extends PanelContainer
## Staff directory, one compact row per creature type (portrait, head count, what they are up
## to, average mood, wages owed), recruits first, then imps.
##   click ........... pick one of that type up (idle ones first, then the nearest to the camera)
##   shift-click ..... pick up as many as the hand holds
##   right-click ..... find the next one (the camera jumps there and the card shows it)
##   ▸ ............... list them one by one (click one to select it, shift-click to pick it up)
## "Fighters" grabs every fighter it can hold, for dropping them where an audit or a raid lands.

signal creature_clicked(id: int)

const REFRESH_SEC := 0.3
## States worth interrupting first when grabbing: lower is better.
const GRAB_ORDER := {
	Defs.CState.IDLE: 0, Defs.CState.WALK: 1, Defs.CState.TRAIN: 2, Defs.CState.STRIKE: 2,
	Defs.CState.EAT: 3, Defs.CState.SLEEP: 3, Defs.CState.WORK: 4, Defs.CState.DIG: 4,
	Defs.CState.CLAIM: 4, Defs.CState.REINFORCE: 4, Defs.CState.FIGHT: 5, Defs.CState.DAZED: 6,
}
## A pickup counts as pending until the hand shows it (commands apply with the next tick).
const PENDING_SEC := 0.6

var client: Client
var hand: HandController
var tooltip: UiTooltip
var selected_id := -1

var _list: VBoxContainer
var _count: Label
var _toggle: Button
var _grab_all: Button
var _rows: Dictionary = {}  # creature kind -> {button, name, act, mood, owed, expand, sub}
var _person_rows: Dictionary = {}  # creature id -> {button, title, act}
var _expanded: Dictionary = {}  # creature kind -> true
var _cycle: Dictionary = {}
var _pending: Dictionary = {}  # creature id -> msec it was asked for
var _timer := 0.0
var _collapsed := false


func setup(c: Client, h: HandController, tip: UiTooltip) -> void:
	client = c
	hand = h
	tooltip = tip
	tooltip.attach(_grab_all, func() -> Dictionary: return {
		"title": "Grab all fighters", "icon": UiTheme.icon("grab_fighters"),
		"body": "Picks up every fighter your hand can hold (%d), idle ones first. Right-click on your territory to drop them one by one, where the trouble is." % Defs.HAND_CAPACITY,
		"lines": [["staff", "Fighters ready: %d" % grab_candidates(-1).size()]],
		"hint": "Imps and Accountant Goblins don't fight."}, self)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size = Vector2(300, 0)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 4)
	add_child(vb)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 6)
	vb.add_child(head)
	var ic := TextureRect.new()
	ic.texture = UiTheme.icon("staff")
	ic.custom_minimum_size = Vector2(28, 28)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	head.add_child(ic)
	var t := Label.new()
	t.text = "Staff"
	t.theme_type_variation = "Title"
	t.add_theme_font_size_override("font_size", 21)
	head.add_child(t)
	_count = Label.new()
	_count.theme_type_variation = "Small"
	_count.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_count.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	head.add_child(_count)
	_grab_all = Button.new()
	_grab_all.theme_type_variation = "RowButton"
	_grab_all.text = "Fighters"
	_grab_all.icon = UiTheme.icon("grab_fighters")
	_grab_all.add_theme_constant_override("icon_max_width", 30)
	_grab_all.add_theme_font_size_override("font_size", 15)
	_grab_all.focus_mode = Control.FOCUS_NONE
	_grab_all.pressed.connect(grab_fighters)
	head.add_child(_grab_all)
	_toggle = Button.new()
	_toggle.theme_type_variation = "RowButton"
	_toggle.text = "–"
	_toggle.focus_mode = Control.FOCUS_NONE
	_toggle.add_theme_font_size_override("font_size", 22)
	_toggle.pressed.connect(func() -> void: set_collapsed(not _collapsed))
	head.add_child(_toggle)
	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 2)
	vb.add_child(_list)


func set_collapsed(on: bool) -> void:
	_collapsed = on
	_list.visible = not on
	_toggle.text = "+" if on else "–"


func _process(delta: float) -> void:
	if not client or not client.is_ready():
		return
	_timer -= delta
	if _timer > 0.0:
		return
	_timer = REFRESH_SEC
	_refresh()


# --- Grabbing -------------------------------------------------------------------------------


## Can the hand take this creature now?
func can_grab(c: Creature) -> bool:
	return c.faction == client.faction and c.state != Defs.CState.HELD and c.state != Defs.CState.DOWN \
		and c.state != int(Defs.CState.get("CARRIED", -1)) and not _pending.has(c.id)


## Your creatures of a kind (-1: every fighter) the hand could take, best first: idle before
## busy, then the nearest to the camera's focus.
func grab_candidates(kind: int) -> Array[Creature]:
	var out: Array[Creature] = []
	if not client or not client.is_ready():
		return out
	for c: Creature in client.state.creatures.values():
		if not can_grab(c):
			continue
		if (kind >= 0 and c.kind == kind) or (kind < 0 and Spells.is_fighter(c.kind)):
			out.append(c)
	var focus := Vector2.ZERO
	if hand and hand.rig:
		focus = Vector2(hand.rig.position.x, hand.rig.position.z) / Defs.TILE_SIZE
	out.sort_custom(func(a: Creature, b: Creature) -> bool:
		var oa := int(GRAB_ORDER.get(a.state, 3))
		var ob := int(GRAB_ORDER.get(b.state, 3))
		if oa != ob:
			return oa < ob
		var da := focus.distance_squared_to(Vector2(a.tile))
		var db := focus.distance_squared_to(Vector2(b.tile))
		return da < db if da != db else a.id < b.id)
	return out


## Room left in the hand, counting pickups that haven't arrived yet.
func hand_room() -> int:
	var me := client.my_faction()
	if not me:
		return 0
	var now := Time.get_ticks_msec()
	for id: int in _pending.keys():
		if me.hand.has(id) or now - int(_pending[id]) > PENDING_SEC * 1000.0:
			_pending.erase(id)
	return Defs.HAND_CAPACITY - me.hand.size() - _pending.size()


## Pick up to n creatures of a kind (-1: fighters). Returns how many were asked for.
func grab(kind: int, n: int) -> int:
	var room := hand_room()
	if room <= 0:
		# Let the host say so (the hand_full memo and voice line).
		var any := grab_candidates(kind)
		if not any.is_empty():
			client.send_command({"c": Simulation.Cmd.PICKUP, "id": any[0].id})
		return 0
	var picked := 0
	for c in grab_candidates(kind):
		if picked >= mini(n, room):
			break
		client.send_command({"c": Simulation.Cmd.PICKUP, "id": c.id})
		_pending[c.id] = Time.get_ticks_msec()
		picked += 1
	return picked


func grab_fighters() -> int:
	return grab(-1, Defs.HAND_CAPACITY)


func grab_one(id: int) -> void:
	var c := client.state.get_creature(id)
	if c and can_grab(c) and hand_room() > 0:
		client.send_command({"c": Simulation.Cmd.PICKUP, "id": id})
		_pending[id] = Time.get_ticks_msec()


## Select the next creature of a kind (the camera follows).
func cycle_kind(kind: int) -> void:
	var ids: Array[int] = []
	for c: Creature in client.state.creatures.values():
		if c.faction == client.faction and c.kind == kind:
			ids.append(c.id)
	if ids.is_empty():
		return
	ids.sort()
	var i := (int(_cycle.get(kind, -1)) + 1) % ids.size()
	_cycle[kind] = i
	creature_clicked.emit(ids[i])


# --- Rows -----------------------------------------------------------------------------------


func _refresh() -> void:
	var by_kind := {}
	var staff := 0
	for c: Creature in client.state.creatures.values():
		if c.faction != client.faction:
			continue
		if not by_kind.has(c.kind):
			by_kind[c.kind] = []
		(by_kind[c.kind] as Array).append(c)
		if not Defs.creature_prop(c.kind, "worker"):
			staff += 1
	_count.text = "%d on payroll" % staff
	var kinds: Array = by_kind.keys()
	# Recruits first, imps last.
	kinds.sort_custom(func(a: int, b: int) -> bool:
		var wa: bool = Defs.creature_prop(a, "worker")
		var wb: bool = Defs.creature_prop(b, "worker")
		return wb if wa != wb else a < b)
	var order: Array[Control] = []
	var seen_people := {}
	for kind: int in kinds:
		var list: Array = by_kind[kind]
		list.sort_custom(func(a: Creature, b: Creature) -> bool: return a.id < b.id)
		var row: Dictionary = _rows.get(kind, {})
		if row.is_empty():
			row = _make_row(kind)
		_fill_row(row, kind, list)
		order.append(row["button"])
		var open := _expanded.has(kind)
		(row["expand"] as Button).text = "▾" if open else "▸"
		if open:
			for c: Creature in list:
				seen_people[c.id] = true
				var pr: Dictionary = _person_rows.get(c.id, {})
				if pr.is_empty():
					pr = _make_person(c.id)
				_fill_person(pr, c)
				order.append(pr["button"])
	for kind: int in _rows.keys():
		if not by_kind.has(kind):
			(_rows[kind]["button"] as Node).queue_free()
			_rows.erase(kind)
	for id: int in _person_rows.keys():
		if not seen_people.has(id):
			(_person_rows[id]["button"] as Node).queue_free()
			_person_rows.erase(id)
	for i in order.size():
		_list.move_child(order[i], i)
	# Dimmed (not disabled: the theme has no paper look for that) when nobody can be grabbed.
	_grab_all.modulate.a = 0.45 if grab_candidates(-1).is_empty() else 1.0


func _fill_row(row: Dictionary, kind: int, list: Array) -> void:
	var worker: bool = Defs.creature_prop(kind, "worker")
	(row["name"] as Label).text = ("Imps" if worker else String(Defs.creature_prop(kind, "name"))) + "  ×%d" % list.size()
	var counts := {}
	var mood := 0.0
	var owed := false
	var trouble := false
	for c: Creature in list:
		var verb := _short_activity(c)
		counts[verb] = int(counts.get(verb, 0)) + 1
		mood += c.mood
		owed = owed or c.owed > 0
		trouble = trouble or c.state in [Defs.CState.FIGHT, Defs.CState.STRIKE, Defs.CState.DOWN]
	var parts: Array[String] = []
	for verb: String in counts:
		parts.append("%d %s" % [counts[verb], verb])
	var act: Label = row["act"]
	act.text = " · ".join(parts)
	act.add_theme_color_override("font_color", UiTheme.BAD if trouble else UiTheme.INK.lightened(0.3))
	var bar: ProgressBar = row["mood"]
	bar.visible = not worker
	if not worker:
		mood /= maxf(1.0, list.size())
		bar.value = mood
		(bar.get_meta("fill") as StyleBoxFlat).bg_color = UiCatalog.mood_color(mood)
	(row["owed"] as Control).visible = owed


## One or two words per state, for the per-type summary.
static func _short_activity(c: Creature) -> String:
	match c.state:
		Defs.CState.IDLE, Defs.CState.WALK:
			return "hauling" if c.carry > 0 else "idle"
		Defs.CState.DIG, Defs.CState.CLAIM, Defs.CState.REINFORCE, Defs.CState.WORK:
			return "working"
		Defs.CState.SLEEP:
			return "asleep"
		Defs.CState.EAT:
			return "snacking"
		Defs.CState.TRAIN:
			return "training"
		Defs.CState.FIGHT:
			return "fighting"
		Defs.CState.STRIKE:
			return "on strike"
		Defs.CState.DOWN:
			return "knocked out"
		Defs.CState.HELD:
			return "in hand"
	return "busy"


func _make_row(kind: int) -> Dictionary:
	var b := Button.new()
	b.theme_type_variation = "RowButton"
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, 50)
	b.button_mask = MOUSE_BUTTON_MASK_LEFT | MOUSE_BUTTON_MASK_RIGHT
	b.gui_input.connect(_on_row_input.bind(kind))
	_list.add_child(b)
	var hb := HBoxContainer.new()
	hb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hb.offset_left = 2
	hb.offset_right = -2
	hb.add_theme_constant_override("separation", 6)
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(hb)
	hb.add_child(_pic(UiTheme.portrait(kind), 44))
	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", -2)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(vb)
	var title := Label.new()
	title.theme_type_variation = "Bold"
	title.add_theme_font_size_override("font_size", 16)
	title.clip_text = true
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(title)
	var act := Label.new()
	act.theme_type_variation = "Small"
	act.add_theme_font_size_override("font_size", 13)
	act.clip_text = true
	act.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	act.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(act)
	var mood := ProgressBar.new()
	mood.show_percentage = false
	mood.custom_minimum_size = Vector2(0, 6)
	mood.max_value = 100
	var fill := UiTheme.flat(UiTheme.GOOD, UiTheme.INK, 1, 3, Vector4.ZERO)
	mood.add_theme_stylebox_override("fill", fill)
	mood.add_theme_stylebox_override("background", UiTheme.flat(Color("d9c49c"), UiTheme.INK, 1, 3, Vector4.ZERO))
	mood.set_meta("fill", fill)
	mood.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(mood)
	var owed := _pic(UiTheme.icon("warning"), 24)
	hb.add_child(owed)
	var expand := Button.new()
	expand.theme_type_variation = "RowButton"
	expand.text = "▸"
	expand.focus_mode = Control.FOCUS_NONE
	expand.add_theme_font_size_override("font_size", 18)
	expand.add_theme_color_override("font_color", UiTheme.INK)
	expand.custom_minimum_size = Vector2(28, 0)
	expand.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	expand.pressed.connect(func() -> void:
		if _expanded.has(kind):
			_expanded.erase(kind)
		else:
			_expanded[kind] = true
		_refresh())
	hb.add_child(expand)
	var row := {"button": b, "name": title, "act": act, "mood": mood, "owed": owed, "expand": expand}
	_rows[kind] = row
	if tooltip:
		tooltip.attach(b, _row_tip.bind(kind), self)
	return row


func _row_tip(kind: int) -> Dictionary:
	var n := grab_candidates(kind).size()
	var lines: Array = [["hand", "%d ready to pick up" % n]]
	var wage: int = Defs.cprop(kind, "wage", 0)
	if wage > 0:
		lines.append(["gold", "Wage: %d gold per payday" % wage])
	var title := "Imps" if Defs.creature_prop(kind, "worker") else Defs.creature_title(kind)
	return {"title": title, "icon": UiTheme.portrait(kind), "body": UiCatalog.CREATURE_BLURBS.get(kind, ""), "lines": lines,
		"hint": "Click: pick one up  ·  Shift-click: as many as you can hold  ·  Right-click: find the next one"}


func _on_row_input(event: InputEvent, kind: int) -> void:
	if not (event is InputEventMouseButton and event.pressed):
		return
	var mb := event as InputEventMouseButton
	if mb.button_index == MOUSE_BUTTON_LEFT:
		grab(kind, Defs.HAND_CAPACITY if mb.shift_pressed else 1)
		accept_event()
	elif mb.button_index == MOUSE_BUTTON_RIGHT:
		cycle_kind(kind)
		accept_event()


func _make_person(id: int) -> Dictionary:
	var b := Button.new()
	b.theme_type_variation = "RowButton"
	b.toggle_mode = true
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, 34)
	b.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			if e.shift_pressed:
				grab_one(id)
			else:
				creature_clicked.emit(id)
			accept_event())
	_list.add_child(b)
	var hb := HBoxContainer.new()
	hb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hb.offset_left = 30
	hb.offset_right = -6
	hb.add_theme_constant_override("separation", 8)
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(hb)
	var title := Label.new()
	title.theme_type_variation = "Bold"
	title.add_theme_font_size_override("font_size", 14)
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(title)
	var act := Label.new()
	act.theme_type_variation = "Small"
	act.add_theme_font_size_override("font_size", 13)
	act.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	act.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	act.clip_text = true
	act.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	act.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(act)
	var row := {"button": b, "title": title, "act": act}
	_person_rows[id] = row
	return row


func _fill_person(row: Dictionary, c: Creature) -> void:
	(row["title"] as Label).text = "Lv %d" % c.level + ("  OWED" if c.owed > 0 else "")
	var act: Label = row["act"]
	act.text = UiCatalog.activity(c)
	var bad := c.state in [Defs.CState.FIGHT, Defs.CState.STRIKE, Defs.CState.DOWN] or c.mood < Defs.MOOD_FIGHT
	act.add_theme_color_override("font_color", UiTheme.BAD if bad else UiTheme.INK.lightened(0.3))
	(row["button"] as Button).set_pressed_no_signal(c.id == selected_id)


func _pic(tex: Texture2D, px: float) -> TextureRect:
	var pic := TextureRect.new()
	pic.texture = tex
	pic.custom_minimum_size = Vector2(px, px)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return pic
