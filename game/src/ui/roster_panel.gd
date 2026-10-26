class_name RosterPanel
extends PanelContainer
## Staff directory: one row per recruit (portrait, title, activity, mood, wages owed) and a
## row for the imps. Clicking a row selects that creature and moves the camera to it.

signal creature_clicked(id: int)

const REFRESH_SEC := 0.3

var client: Client
var selected_id := -1

var _list: VBoxContainer
var _scroll: ScrollContainer
var _count: Label
var _toggle: Button
var _rows: Dictionary = {}  # creature id (or -1 for imps) -> {button, title, act, mood, owed}
var _timer := 0.0
var _imp_cycle := 0
var _collapsed := false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size = Vector2(340, 0)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	add_child(vb)
	var head := HBoxContainer.new()
	vb.add_child(head)
	var ic := TextureRect.new()
	ic.texture = UiTheme.icon("staff")
	ic.custom_minimum_size = Vector2(34, 34)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	head.add_child(ic)
	var t := Label.new()
	t.text = "Staff Directory"
	t.theme_type_variation = "Title"
	t.add_theme_font_size_override("font_size", 23)
	head.add_child(t)
	_count = Label.new()
	_count.theme_type_variation = "Small"
	_count.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_count.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	head.add_child(_count)
	_toggle = Button.new()
	_toggle.theme_type_variation = "RowButton"
	_toggle.text = "–"
	_toggle.focus_mode = Control.FOCUS_NONE
	_toggle.add_theme_font_size_override("font_size", 24)
	_toggle.pressed.connect(func() -> void: set_collapsed(not _collapsed))
	head.add_child(_toggle)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.custom_minimum_size = Vector2(0, 60)
	vb.add_child(_scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 2)
	_scroll.add_child(_list)


func set_collapsed(on: bool) -> void:
	_collapsed = on
	_scroll.visible = not on
	_toggle.text = "+" if on else "–"
	reset_size()


func _process(delta: float) -> void:
	if not client or not client.is_ready():
		return
	_timer -= delta
	if _timer > 0.0:
		return
	_timer = REFRESH_SEC
	_refresh()


func _refresh() -> void:
	var staff: Array[Creature] = []
	var imps: Array[Creature] = []
	for c: Creature in client.state.creatures.values():
		if c.faction != client.faction:
			continue
		if Defs.creature_prop(c.kind, "worker"):
			imps.append(c)
		else:
			staff.append(c)
	staff.sort_custom(func(a: Creature, b: Creature) -> bool: return a.kind < b.kind or (a.kind == b.kind and a.id < b.id))
	_count.text = "  %d on payroll" % staff.size()
	var seen := {}
	var order: Array = []
	for c in staff:
		seen[c.id] = true
		order.append(c.id)
		var row: Dictionary = _rows.get(c.id, {})
		if row.is_empty():
			row = _make_row(c.id, UiTheme.portrait(c.kind))
		(row["title"] as Label).text = Defs.creature_title(c.kind)
		(row["lvl"] as Label).text = "Lv %d" % c.level
		var verb := UiCatalog.activity(c)
		var act: Label = row["act"]
		act.text = verb
		var bad := c.state in [Defs.CState.FIGHT, Defs.CState.STRIKE] or c.mood < Defs.MOOD_FIGHT
		act.add_theme_color_override("font_color", UiTheme.BAD if bad else UiTheme.INK.lightened(0.3))
		var mood: ProgressBar = row["mood"]
		mood.value = c.mood
		(mood.get_meta("fill") as StyleBoxFlat).bg_color = UiCatalog.mood_color(c.mood)
		(row["owed"] as Control).visible = c.owed > 0
		(row["button"] as Button).set_pressed_no_signal(c.id == selected_id)
	# Imps share one row.
	if not imps.is_empty():
		seen[-1] = true
		order.append(-1)
		var row: Dictionary = _rows.get(-1, {})
		if row.is_empty():
			row = _make_row(-1, UiTheme.portrait(Defs.Creature.IMP))
			(row["mood"] as Control).visible = false
		var counts := {}
		for c in imps:
			var verb := UiCatalog.activity(c)
			counts[verb] = int(counts.get(verb, 0)) + 1
		var parts: Array[String] = []
		for verb: String in counts:
			parts.append("%d %s" % [counts[verb], verb.to_lower()])
		(row["title"] as Label).text = "Imps"
		(row["lvl"] as Label).text = "×%d" % imps.size()
		(row["act"] as Label).text = ", ".join(parts)
		(row["owed"] as Control).visible = false
	for id: int in _rows.keys():
		if not seen.has(id):
			(_rows[id]["button"] as Node).queue_free()
			_rows.erase(id)
	for i in order.size():
		_list.move_child(_rows[order[i]]["button"], i)
	var rows := order.size()
	_scroll.custom_minimum_size.y = clampf(rows * 66.0, 60.0, 66.0 * 6)
	reset_size()


func _make_row(id: int, portrait: Texture2D) -> Dictionary:
	var b := Button.new()
	b.theme_type_variation = "RowButton"
	b.toggle_mode = true
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, 64)
	b.pressed.connect(_on_row.bind(id))
	_list.add_child(b)
	var hb := HBoxContainer.new()
	hb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hb.offset_left = 4
	hb.offset_right = -6
	hb.add_theme_constant_override("separation", 8)
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(hb)
	var pic := TextureRect.new()
	pic.texture = portrait
	pic.custom_minimum_size = Vector2(56, 56)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(pic)
	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 0)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(vb)
	var top := HBoxContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(top)
	var title := Label.new()
	title.theme_type_variation = "Bold"
	title.add_theme_font_size_override("font_size", 17)
	title.clip_text = true
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(title)
	var lvl := Label.new()
	lvl.theme_type_variation = "Small"
	lvl.add_theme_font_size_override("font_size", 14)
	lvl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(lvl)
	var act := Label.new()
	act.theme_type_variation = "Small"
	act.add_theme_font_size_override("font_size", 14)
	act.clip_text = true
	act.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	act.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(act)
	var mood := ProgressBar.new()
	mood.show_percentage = false
	mood.custom_minimum_size = Vector2(0, 8)
	mood.max_value = 100
	var fill := UiTheme.flat(UiTheme.GOOD, UiTheme.INK, 1, 4, Vector4.ZERO)
	mood.add_theme_stylebox_override("fill", fill)
	mood.add_theme_stylebox_override("background", UiTheme.flat(Color("d9c49c"), UiTheme.INK, 1, 4, Vector4.ZERO))
	mood.set_meta("fill", fill)
	mood.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(mood)
	var owed := TextureRect.new()
	owed.texture = UiTheme.icon("warning")
	owed.custom_minimum_size = Vector2(30, 30)
	owed.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	owed.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	owed.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	owed.tooltip_text = ""
	owed.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(owed)
	var row := {"button": b, "title": title, "lvl": lvl, "act": act, "mood": mood, "owed": owed}
	_rows[id] = row
	return row


func _on_row(id: int) -> void:
	if id >= 0:
		creature_clicked.emit(id)
		return
	# The imp row cycles through your imps.
	var imps: Array[int] = []
	for c: Creature in client.state.creatures.values():
		if c.faction == client.faction and Defs.creature_prop(c.kind, "worker"):
			imps.append(c.id)
	imps.sort()
	if imps.is_empty():
		return
	_imp_cycle = (_imp_cycle + 1) % imps.size()
	creature_clicked.emit(imps[_imp_cycle])
