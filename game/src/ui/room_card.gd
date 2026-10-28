class_name RoomCard
extends PanelContainer
## Info card for a room, a portal or the Boss (RoomInfo.describe) in the console's file box (a
## HellOS card): icon, title, a meter (beds, snacks, gold, research, crafting, HP) and its lines in two
## columns. Shows while the pointer rests on the room; a click on the room pins it (× closes).

signal closed

var _icon: TextureRect
var _title: Label
var _sub: Label
var _close: Button
var _bar: ProgressBar
var _bar_fill: StyleBoxTexture
var _bar_text: Label
var _bar_box: Control
var _lines: GridContainer
var _rows: Array = []
var _body: Label
var _last: Dictionary = {}


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 4)
	add_child(vb)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	vb.add_child(head)
	_icon = TextureRect.new()
	_icon.custom_minimum_size = Vector2(44, 44)
	_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	head.add_child(_icon)
	var info := VBoxContainer.new()
	info.add_theme_constant_override("separation", -2)
	info.alignment = BoxContainer.ALIGNMENT_CENTER
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(info)
	_title = Label.new()
	_title.theme_type_variation = "Heading"
	_title.add_theme_font_size_override("font_size", 19)
	_title.clip_text = true
	_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	info.add_child(_title)
	_sub = Label.new()
	_sub.theme_type_variation = "TextMuted"
	_sub.add_theme_font_size_override("font_size", 13)
	_sub.clip_text = true
	_sub.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	info.add_child(_sub)
	_close = Button.new()
	_close.text = "×"
	_close.theme_type_variation = "RowButton"
	_close.add_theme_font_size_override("font_size", 26)
	_close.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_close.focus_mode = Control.FOCUS_NONE
	_close.pressed.connect(func() -> void: closed.emit())
	head.add_child(_close)

	# The meter: its value on the left, a slim bar beside it.
	var bar_row := HBoxContainer.new()
	bar_row.add_theme_constant_override("separation", 10)
	vb.add_child(bar_row)
	_bar_box = bar_row
	_bar_text = Label.new()
	_bar_text.theme_type_variation = "Small"
	_bar_text.add_theme_font_override("font", UiTheme.font("tnum"))
	_bar_text.add_theme_font_size_override("font_size", 13)
	_bar_text.add_theme_color_override("font_color", UiTheme.INK)
	bar_row.add_child(_bar_text)
	_bar = ProgressBar.new()
	_bar.show_percentage = false
	_bar.max_value = 1.0
	_bar.step = 0.001
	_bar.custom_minimum_size = Vector2(0, 11)
	_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_bar_fill = UiTheme.bar_fill(UiTheme.GOOD)
	_bar.add_theme_stylebox_override("fill", _bar_fill)
	bar_row.add_child(_bar)

	_lines = GridContainer.new()
	_lines.columns = 2
	_lines.add_theme_constant_override("h_separation", 10)
	_lines.add_theme_constant_override("v_separation", 0)
	vb.add_child(_lines)
	_body = Label.new()
	_body.theme_type_variation = "TextMuted"
	_body.add_theme_font_size_override("font_size", 13)
	_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.max_lines_visible = 2
	_body.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_body.custom_minimum_size = Vector2(200, 0)
	vb.add_child(_body)


func show_info(d: Dictionary, pinned: bool) -> void:
	_close.visible = pinned
	if d == _last:
		return
	_last = d
	_icon.texture = d.get("icon")
	_title.text = d.get("title", "")
	_sub.text = d.get("sub", "")
	_sub.visible = _sub.text != ""
	var bar: Array = d.get("bar", [])
	_bar_box.visible = not bar.is_empty()
	if not bar.is_empty():
		_bar.value = clampf(float(bar[0]), 0.0, 1.0)
		_bar_fill.modulate_color = (bar[1] as Color).lightened(0.08)
		_bar_text.text = bar[2]
	var lines: Array = d.get("lines", [])
	while _rows.size() < lines.size():
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 5)
		hb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var ic := TextureRect.new()
		ic.custom_minimum_size = Vector2(18, 18)
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ic.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		hb.add_child(ic)
		var l := Label.new()
		l.theme_type_variation = "Body"
		l.add_theme_font_size_override("font_size", 13)
		l.add_theme_constant_override("line_spacing", -2)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.max_lines_visible = 2
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.custom_minimum_size = Vector2(150, 0)
		hb.add_child(l)
		_lines.add_child(hb)
		_rows.append([hb, ic, l])
	for i in _rows.size():
		var row: Array = _rows[i]
		(row[0] as Control).visible = i < lines.size()
		if i < lines.size():
			var line: Array = lines[i]
			(row[1] as TextureRect).texture = UiTheme.kpi_icon(line[0]) if line[0] is String else line[0]
			(row[2] as Label).text = line[1]
			(row[2] as Label).add_theme_color_override("font_color", UiTheme.ink_of(line[2]) if line.size() > 2 else UiTheme.INK)
	# Long lists of lines take one column each and leave no room for the blurb.
	_lines.columns = 1 if lines.size() <= 2 else 2
	_body.text = d.get("body", "")
	_body.visible = _body.text != "" and lines.size() <= 4
