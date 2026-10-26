class_name UiTooltip
extends PanelContainer
## Rich paper tooltip drawn inside the HUD (so it scales with it and shows in screenshots).
## attach(control, provider): provider() returns
##   {title, body, icon (Texture2D), lines: [[icon_name, text, color?], ...], hint}

const WIDTH := 340.0

var _target: Control
var _provider: Callable
## Optional control the tooltip must clear vertically (e.g. the whole command panel).
var _above: Control
var _icon: TextureRect
var _title: Label
var _body: Label
var _lines: VBoxContainer
var _hint: Label


func _ready() -> void:
	theme_type_variation = "Tooltip"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_level = false
	visible = false
	z_index = 50
	custom_minimum_size = Vector2(WIDTH, 0)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(vb)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	vb.add_child(head)
	_icon = TextureRect.new()
	_icon.custom_minimum_size = Vector2(52, 52)
	_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	head.add_child(_icon)
	_title = Label.new()
	_title.theme_type_variation = "Title"
	_title.add_theme_font_size_override("font_size", 26)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	head.add_child(_title)
	_body = Label.new()
	_body.theme_type_variation = "Body"
	_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.custom_minimum_size = Vector2(WIDTH - 36, 0)
	vb.add_child(_body)
	_lines = VBoxContainer.new()
	_lines.add_theme_constant_override("separation", 2)
	vb.add_child(_lines)
	_hint = Label.new()
	_hint.theme_type_variation = "Small"
	_hint.add_theme_color_override("font_color", UiTheme.MUTED)
	_hint.add_theme_font_size_override("font_size", 15)
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint.custom_minimum_size = Vector2(WIDTH - 36, 0)
	vb.add_child(_hint)


func attach(c: Control, provider: Callable, above: Control = null) -> void:
	c.mouse_entered.connect(func() -> void:
		show_for(c, provider)
		_above = above)
	c.mouse_exited.connect(func() -> void:
		if _target == c:
			hide_tip())


func show_for(c: Control, provider: Callable) -> void:
	_target = c
	_above = null
	_provider = provider
	_refresh()
	visible = true


func hide_tip() -> void:
	_target = null
	visible = false


func _refresh() -> void:
	var d: Dictionary = _provider.call()
	_title.text = d.get("title", "")
	_icon.texture = d.get("icon")
	_icon.visible = _icon.texture != null
	_body.text = d.get("body", "")
	_body.visible = _body.text != ""
	for ch in _lines.get_children():
		ch.queue_free()
	for line: Array in d.get("lines", []):
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 8)
		var ic := TextureRect.new()
		ic.texture = UiTheme.icon(line[0]) if line[0] is String else line[0]
		ic.custom_minimum_size = Vector2(26, 26)
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		hb.add_child(ic)
		var l := Label.new()
		l.theme_type_variation = "Bold"
		l.text = line[1]
		l.add_theme_font_size_override("font_size", 17)
		if line.size() > 2:
			l.add_theme_color_override("font_color", line[2])
		hb.add_child(l)
		_lines.add_child(hb)
	_lines.visible = _lines.get_child_count() > 0
	_hint.text = d.get("hint", "")
	_hint.visible = _hint.text != ""
	reset_size()


func _process(_delta: float) -> void:
	if not visible or not is_instance_valid(_target) or not _target.is_visible_in_tree():
		if visible:
			hide_tip()
		return
	if Engine.get_process_frames() % 10 == 0:
		_refresh()
	# Place above the control (or below when it sits at the top), inside the parent.
	var parent := get_parent() as Control
	var to_parent := parent.get_global_transform().affine_inverse() * _target.get_global_transform()
	var tl := to_parent * Vector2.ZERO
	var br := to_parent * _target.size
	reset_size()
	var sz := size
	if _above and _above.is_visible_in_tree():
		var to_p := parent.get_global_transform().affine_inverse() * _above.get_global_transform()
		tl.y = minf(tl.y, (to_p * Vector2.ZERO).y)
	var pos := Vector2((tl.x + br.x) * 0.5 - sz.x * 0.5, tl.y - sz.y - 10)
	if pos.y < 8:
		pos.y = br.y + 10
	pos.x = clampf(pos.x, 8, parent.size.x - sz.x - 8)
	pos.y = clampf(pos.y, 8, parent.size.y - sz.y - 8)
	position = pos
