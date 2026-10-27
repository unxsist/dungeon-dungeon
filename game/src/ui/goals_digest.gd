class_name GoalsDigest
extends PanelContainer
## What the console's file box shows while nothing is picked or hovered: the open goals of
## every ObjectivesPanel in the HUD's objectives slot (the mission checklist, Orientation Day's
## step, "What now?"), a few rows each, with their action buttons (Got it, Skip step...). Rows
## with a place jump there; "All goals" opens the Goals tab. Rebuilt only when a panel changes.

signal open_goals

## Open rows shown for the first panel, and for each one after it.
const FIRST_ROWS := 3
const OTHER_ROWS := 1

var slot: Control
var _list: VBoxContainer
var _dirty := true
var _hooked := {}


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 3)
	add_child(_list)


## Panels in this slot are summed up.
func watch(objectives_slot: Control) -> void:
	slot = objectives_slot
	slot.child_entered_tree.connect(func(_n: Node) -> void: _dirty = true)
	slot.child_exiting_tree.connect(func(_n: Node) -> void: _dirty = true)


func _panels() -> Array[ObjectivesPanel]:
	var out: Array[ObjectivesPanel] = []
	if slot:
		for ch in slot.get_children():
			if ch is ObjectivesPanel and not ch.is_queued_for_deletion():
				out.append(ch)
				if not _hooked.has(ch.get_instance_id()):
					_hooked[ch.get_instance_id()] = true
					(ch as ObjectivesPanel).changed.connect(func() -> void: _dirty = true)
	return out


func _process(_delta: float) -> void:
	if _dirty and is_visible_in_tree():
		_dirty = false
		_rebuild()


func _rebuild() -> void:
	for ch in _list.get_children():
		_list.remove_child(ch)
		ch.queue_free()
	var panels := _panels()
	if panels.is_empty():
		var l := Label.new()
		l.theme_type_variation = "Small"
		l.text = "Click a room for its file, or right-click a type on the Staff tab to find one of them."
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_list.add_child(l)
		return
	for n in panels.size():
		var p := panels[n]
		# One action fits on the header line; more (the tutorial's) get their own row.
		var inline := p.actions.size() == 1
		var head := _header(p, n == 0)
		if inline:
			head.add_child(_actions(p))
		_list.add_child(head)
		var shown := 0
		var hinted := n > 0
		var budget := (FIRST_ROWS if panels.size() == 1 else 2) if n == 0 else OTHER_ROWS
		for r: Dictionary in p.items:
			if shown >= budget:
				break
			if bool(r.get("done", false)):
				continue
			var hint: bool = not hinted and not r.get("title", false)
			hinted = hinted or hint
			_list.add_child(_row(p, r, hint))
			shown += 1
		if shown == 0 and not p.items.is_empty():
			_list.add_child(_row(p, {"text": "All done", "done": true}, false))
		if not p.actions.is_empty() and not inline:
			_list.add_child(_actions(p))


func _header(p: ObjectivesPanel, first: bool) -> Control:
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 6)
	hb.add_child(_pic(p.icon, 24))
	var t := Label.new()
	t.theme_type_variation = "Title"
	t.add_theme_font_size_override("font_size", 18)
	t.text = p.title
	t.clip_text = true
	t.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(t)
	if p.count != "":
		var c := Label.new()
		c.theme_type_variation = "Small"
		c.add_theme_font_override("font", UiTheme.font(600))
		c.add_theme_font_size_override("font_size", 14)
		c.text = p.count
		hb.add_child(c)
	if first:
		var all := Button.new()
		all.name = "AllGoals"
		all.theme_type_variation = "RowButton"
		all.focus_mode = Control.FOCUS_NONE
		all.text = "All goals ▸"
		all.add_theme_font_size_override("font_size", 14)
		all.add_theme_color_override("font_color", UiTheme.DEEP_RED)
		all.pressed.connect(func() -> void: open_goals.emit())
		hb.add_child(all)
	return hb


func _row(p: ObjectivesPanel, r: Dictionary, with_hint: bool) -> Control:
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 6)
	var tex: Texture2D = r.get("icon", null)
	if tex == null:
		tex = ObjectivesPanel.art("check_done" if r.get("done", false) else "check_empty")
	var check := _pic(tex, 20)
	check.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	hb.add_child(check)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", -4)
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(vb)
	var t := Label.new()
	t.theme_type_variation = "Bold"
	t.add_theme_font_size_override("font_size", 15)
	if r.get("title", false):
		t.add_theme_color_override("font_color", UiTheme.DEEP_RED)
	t.text = String(r.get("text", ""))
	t.clip_text = true
	t.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(t)
	var hint := String(r.get("hint", ""))
	if with_hint and hint != "":
		var h := Label.new()
		h.theme_type_variation = "Small"
		h.add_theme_font_size_override("font_size", 13)
		h.text = hint
		h.clip_text = true
		h.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		h.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.add_child(h)
	var at := int(r.get("at", -1))
	if at >= 0:
		hb.mouse_filter = Control.MOUSE_FILTER_STOP
		hb.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		hb.add_child(_pic(UiTheme.icon("ping"), 18))
		hb.gui_input.connect(func(e: InputEvent) -> void:
			if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
				p.jump.emit(at))
	return hb


func _actions(p: ObjectivesPanel) -> Control:
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 6)
	hb.alignment = BoxContainer.ALIGNMENT_END
	for a: Array in p.actions:
		var b := Button.new()
		b.text = a[1]
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_size_override("font_size", 14)
		b.custom_minimum_size = Vector2(0, 28)
		var sb_normal := UiTheme.frame("button", Vector4(24, 20, 24, 26), Vector4(12, 3, 12, 8))
		b.add_theme_stylebox_override("normal", sb_normal)
		b.add_theme_stylebox_override("hover", UiTheme.frame("button", Vector4(24, 20, 24, 26), Vector4(12, 3, 12, 8), Color(1.0, 0.94, 0.84)))
		b.add_theme_stylebox_override("pressed", UiTheme.frame("button", Vector4(24, 20, 24, 26), Vector4(12, 5, 12, 6), Color(1.0, 0.8, 0.55)))
		var id: String = a[0]
		b.pressed.connect(func() -> void: p.action.emit(id))
		hb.add_child(b)
	return hb


func _pic(tex: Texture2D, px: float) -> TextureRect:
	var pic := TextureRect.new()
	pic.texture = tex
	pic.custom_minimum_size = Vector2(px, px)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return pic
