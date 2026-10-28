class_name RosterPanel
extends GridContainer
## The console's Staff tab: one tile per creature type you employ (portrait, head count, what
## they are up to, average mood, a warning when wages are owed), recruits first, then imps, and
## a "Fighters" tile first.
##   click ........... pick one of that type up (idle ones first, then the nearest to the camera)
##   shift-click ..... pick up as many as the hand holds
##   right-click ..... find the next one (the camera jumps there and the console's file shows it)
## "Fighters" grabs every fighter it can hold, for dropping them where an audit or a raid lands.

signal creature_clicked(id: int)

const REFRESH_SEC := 0.3
## Tiles per row (two rows fit the console; a third scrolls).
const COLUMNS := CommandPanel.COLUMNS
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
## The console's command panel: the tiles follow its columns and card size.
var commands: CommandPanel
var _wide := false

var _grab_all: Button
var _grab_count: Label
var _rows: Dictionary = {}  # creature kind -> {button, name, count, act, mood, owed}
var _cycle: Dictionary = {}
var _pending: Dictionary = {}  # creature id -> msec it was asked for
var _timer := 0.0
var _staff_count := 0


func setup(c: Client, h: HandController, tip: UiTooltip) -> void:
	client = c
	hand = h
	tooltip = tip
	tooltip.attach(_grab_all, func() -> Dictionary: return {
		"title": "Grab all fighters", "icon": UiTheme.icon("grab_fighters"),
		"body": "Picks up every fighter your hand can hold (%d), idle ones first. Right-click on your territory to drop them one by one, where the trouble is." % Defs.HAND_CAPACITY,
		"lines": [["staff", "Fighters ready: %d" % grab_candidates(-1).size()], ["staff", "%d on payroll" % _staff_count]],
		"hint": "Imps and Accountant Goblins don't fight."}, get_parent())


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	columns = COLUMNS
	add_theme_constant_override("h_separation", 6)
	add_theme_constant_override("v_separation", 4)
	size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	var parts := _tile()
	_grab_all = parts[0]
	_grab_all.name = "Fighters"
	(parts[1] as TextureRect).texture = UiTheme.icon("grab_fighters")
	(parts[2] as Label).text = "Fighters"
	_grab_count = parts[3]
	(parts[4] as Control).visible = false
	_grab_all.pressed.connect(grab_fighters)
	add_child(_grab_all)


func _process(delta: float) -> void:
	if not client or not client.is_ready():
		return
	_timer -= delta
	if _timer > 0.0:
		return
	_timer = REFRESH_SEC
	_follow_layout()
	_refresh()


## Same columns and card size as the console's grids; wide cards get the wide tile layout.
func _follow_layout() -> void:
	if not commands:
		return
	columns = commands.columns
	var wide := commands.card_size.x >= CommandButton.WIDE_MIN
	if wide != _wide:
		_wide = wide
		# Rebuild the tiles in the other layout.
		for kind: int in _rows.keys():
			(_rows[kind]["button"] as Node).queue_free()
		_rows.clear()
		_restyle_tile(_grab_all)
	for ch in get_children():
		(ch as Control).custom_minimum_size = commands.card_size


func _restyle_tile(b: Button) -> void:
	var box: BoxContainer = b.get_child(0)
	var parts: Array = [box.get_child(0), box.get_child(1)]
	for p: Control in parts:
		box.remove_child(p)
	box.queue_free()
	var nb := _layout_box(b)
	for p: Control in parts:
		nb.add_child(p)
	var pic := parts[0] as TextureRect
	pic.custom_minimum_size = Vector2(40, 40) if _wide else Vector2(28, 28)
	pic.size_flags_vertical = Control.SIZE_SHRINK_CENTER if _wide else Control.SIZE_EXPAND_FILL
	var vb := parts[1] as VBoxContainer
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for l in vb.get_children():
		if l is Label:
			(l as Label).horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if _wide else HORIZONTAL_ALIGNMENT_CENTER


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


# --- Tiles ----------------------------------------------------------------------------------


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
	_staff_count = staff
	var kinds: Array = by_kind.keys()
	# Recruits first, imps last.
	kinds.sort_custom(func(a: int, b: int) -> bool:
		var wa: bool = Defs.creature_prop(a, "worker")
		var wb: bool = Defs.creature_prop(b, "worker")
		return wb if wa != wb else a < b)
	var order: Array[Control] = [_grab_all]
	for kind: int in kinds:
		var list: Array = by_kind[kind]
		var row: Dictionary = _rows.get(kind, {})
		if row.is_empty():
			row = _make_row(kind)
		_fill_row(row, kind, list)
		order.append(row["button"])
	for kind: int in _rows.keys():
		if not by_kind.has(kind):
			(_rows[kind]["button"] as Node).queue_free()
			_rows.erase(kind)
	for i in order.size():
		move_child(order[i], i)
	var ready := grab_candidates(-1).size()
	_grab_count.text = "%d ready" % ready
	# Dimmed (not disabled: the theme has no paper look for that) when nobody can be grabbed.
	_grab_all.modulate.a = 0.5 if ready == 0 else 1.0


func _fill_row(row: Dictionary, kind: int, list: Array) -> void:
	var worker: bool = Defs.creature_prop(kind, "worker")
	(row["count"] as Label).text = "%d" % list.size()
	var counts := {}
	var mood := 0.0
	var owed := false
	var trouble := false
	var selected := false
	for c: Creature in list:
		var verb := _short_activity(c)
		counts[verb] = int(counts.get(verb, 0)) + 1
		mood += c.mood
		owed = owed or c.owed > 0
		trouble = trouble or c.state in [Defs.CState.FIGHT, Defs.CState.STRIKE, Defs.CState.DOWN]
		selected = selected or c.id == selected_id
	# The commonest activity, and whatever is alarming.
	var top := ""
	for verb: String in counts:
		if top == "" or int(counts[verb]) > int(counts[top]):
			top = verb
	var act: Label = row["act"]
	act.text = "%d %s" % [counts[top], top] if counts.size() == 1 else "%d %s +" % [counts[top], top]
	act.add_theme_color_override("font_color", UiTheme.BAD if trouble else UiTheme.TEXT_2)
	var bar: ProgressBar = row["mood"]
	bar.visible = not worker
	if not worker:
		mood /= maxf(1.0, list.size())
		bar.value = mood
		(bar.get_meta("fill") as StyleBoxFlat).bg_color = UiCatalog.mood_color(mood)
	(row["owed"] as Control).visible = owed
	row["summary"] = counts
	(row["button"] as Button).set_pressed_no_signal(selected)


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


## A blank tile: [button, picture, name, small line, mood bar]. Wide tiles put the portrait left
## of the text, compact ones on top.
func _tile() -> Array:
	var b := Button.new()
	b.toggle_mode = true
	b.focus_mode = Control.FOCUS_NONE
	b.theme_type_variation = "ToolCard"
	b.custom_minimum_size = commands.card_size if commands else CommandButton.SIZE
	b.button_mask = MOUSE_BUTTON_MASK_LEFT | MOUSE_BUTTON_MASK_RIGHT
	var box := _layout_box(b)
	var pic := _pic(null, 28)
	pic.size_flags_vertical = Control.SIZE_EXPAND_FILL if not _wide else Control.SIZE_SHRINK_CENTER
	pic.size_flags_horizontal = Control.SIZE_FILL
	if _wide:
		pic.custom_minimum_size = Vector2(40, 40)
	box.add_child(pic)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 1 if _wide else 0)
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(vb)
	var title := Label.new()
	title.theme_type_variation = "Bold"
	title.add_theme_font_size_override("font_size", 14 if _wide else 13)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if _wide else HORIZONTAL_ALIGNMENT_CENTER
	title.clip_text = true
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(title)
	var act := Label.new()
	act.theme_type_variation = "Small"
	act.add_theme_font_size_override("font_size", 12)
	act.add_theme_constant_override("line_spacing", -4)
	act.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if _wide else HORIZONTAL_ALIGNMENT_CENTER
	act.clip_text = true
	act.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	act.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(act)
	var mood := ProgressBar.new()
	mood.show_percentage = false
	mood.custom_minimum_size = Vector2(0, 4)
	mood.max_value = 100
	var fill := UiTheme.flat(UiTheme.GOOD, Color(0, 0, 0, 0), 0, 999, Vector4.ZERO)
	mood.add_theme_stylebox_override("fill", fill)
	mood.set_meta("fill", fill)
	mood.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(mood)
	return [b, pic, title, act, mood]


func _layout_box(b: Button) -> BoxContainer:
	var box: BoxContainer = HBoxContainer.new() if _wide else VBoxContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	box.offset_top = 6 if _wide else 5
	box.offset_bottom = -7
	box.offset_left = 10 if _wide else 6
	box.offset_right = -8 if _wide else -6
	box.add_theme_constant_override("separation", 8 if _wide else 0)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(box)
	b.move_child(box, 0)
	return box


func _make_row(kind: int) -> Dictionary:
	var parts := _tile()
	var b: Button = parts[0]
	b.name = "Staff_%d" % kind
	(parts[1] as TextureRect).texture = UiTheme.portrait(kind)
	var worker: bool = Defs.creature_prop(kind, "worker")
	(parts[2] as Label).text = "Imps" if worker else String(Defs.creature_prop(kind, "name"))
	b.gui_input.connect(_on_row_input.bind(kind))
	add_child(b)
	# Head count: an ink badge on the portrait's corner.
	# Head count: a pill in the corner.
	var count := Label.new()
	count.theme_type_variation = "PillText"
	count.add_theme_font_override("font", UiTheme.font("tnum"))
	count.add_theme_color_override("font_color", UiTheme.TEXT)
	count.add_theme_stylebox_override("normal", UiTheme.flat(UiTheme.SURFACE_3, UiTheme.LINE_2, 1, 999, Vector4(7, 0, 7, 1)))
	count.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(count)
	var place := func() -> void:
		count.reset_size()
		count.position = Vector2(b.size.x - count.size.x - 6, 6)
	b.resized.connect(place)
	count.resized.connect(place)
	var owed := _pic(UiTheme.icon("broke"), 20)
	owed.position = Vector2(4, 4)
	owed.size = Vector2(20, 20)
	b.add_child(owed)
	var row := {"button": b, "name": parts[2], "count": count, "act": parts[3], "mood": parts[4], "owed": owed}
	_rows[kind] = row
	if tooltip:
		tooltip.attach(b, _row_tip.bind(kind), get_parent())
	return row


func _row_tip(kind: int) -> Dictionary:
	var n := grab_candidates(kind).size()
	var lines: Array = [["hand", "%d ready to pick up" % n]]
	var row: Dictionary = _rows.get(kind, {})
	var counts: Dictionary = row.get("summary", {})
	if not counts.is_empty():
		var parts: Array[String] = []
		for verb: String in counts:
			parts.append("%d %s" % [counts[verb], verb])
		lines.append(["staff", ", ".join(parts)])
	var wage: int = Defs.cprop(kind, "wage", 0)
	if wage > 0:
		lines.append(["gold", "Wage: %d gold per payday" % wage])
	var owed := 0
	for c: Creature in client.state.creatures.values():
		if c.faction == client.faction and c.kind == kind:
			owed += c.owed
	if owed > 0:
		lines.append(["broke", "Owed: %d gold" % owed, UiTheme.BAD])
	lines.append_array(ProfileRows.roster_lines(client, kind))  # DRAMA: who they are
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


func _pic(tex: Texture2D, px: float) -> TextureRect:
	var pic := TextureRect.new()
	pic.texture = tex
	pic.custom_minimum_size = Vector2(px, px)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return pic
