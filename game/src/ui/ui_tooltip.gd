class_name UiTooltip
extends PanelContainer
## Rich tooltip (a paper index card, its own paper surface) drawn inside the HUD (so it scales with it and shows in screenshots).
## attach(control, provider): provider() returns
##   {title, body, icon (Texture2D), lines: [[icon_name, text, color?], ...], hint}
## The tooltip never takes the mouse (every part ignores it, so it can't steal the hover from
## its control), reuses its line rows, and only re-lays itself out when the text changed.

const WIDTH := 380.0
## Seconds before a tooltip fades in (Settings > Gameplay; GameSettings.apply sets it).
static var delay := 0.0

var _target: Control
var _provider: Callable
## Optional control the tooltip must clear vertically (e.g. the whole command panel).
var _above: Control
var _icon: TextureRect
var _title: Label
var _body: Label
var _lines: VBoxContainer
var _hint: Label
## Line rows, reused: [HBoxContainer, TextureRect, Label]
var _rows: Array = []
var _last: Dictionary = {}


func _ready() -> void:
	theme_type_variation = "Tooltip"
	UiTheme.paper(self)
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
	_icon.custom_minimum_size = Vector2(50, 50)
	_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	head.add_child(_icon)
	_title = Label.new()
	_title.theme_type_variation = "Title"
	_title.add_theme_font_size_override("font_size", 25)
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	head.add_child(_title)
	_body = Label.new()
	_body.theme_type_variation = "Body"
	_body.add_theme_font_size_override("font_size", 17)
	_body.add_theme_color_override("font_color", UiTheme.INK_2)
	_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.custom_minimum_size = Vector2(WIDTH - 36, 0)
	vb.add_child(_body)
	_lines = VBoxContainer.new()
	_lines.add_theme_constant_override("separation", 2)
	vb.add_child(_lines)
	_hint = Label.new()
	_hint.theme_type_variation = "TextMuted"
	_hint.add_theme_font_size_override("font_size", 15)
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint.custom_minimum_size = Vector2(WIDTH - 36, 0)
	vb.add_child(_hint)
	_ignore_mouse(self)


static func _ignore_mouse(n: Node) -> void:
	if n is Control:
		(n as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	for ch in n.get_children():
		_ignore_mouse(ch)


func attach(c: Control, provider: Callable, above: Control = null) -> void:
	c.mouse_entered.connect(func() -> void: show_for(c, provider, above))
	c.mouse_exited.connect(func() -> void:
		if _target == c:
			hide_tip())


func show_for(c: Control, provider: Callable, above: Control = null) -> void:
	_target = c
	_above = above
	_provider = provider
	_last = {}
	_refresh()
	visible = true
	_place()
	if delay > 0.0:
		modulate.a = 0.0
		create_tween().tween_property(self, "modulate:a", 1.0, 0.08).set_delay(delay)


func hide_tip() -> void:
	_target = null
	visible = false


## Pull the content again; returns true when it changed (and was applied).
func _refresh() -> bool:
	var d: Dictionary = _provider.call()
	if d == _last:
		return false
	_last = d
	_title.text = d.get("title", "")
	_icon.texture = d.get("icon")
	_icon.visible = _icon.texture != null
	_body.text = d.get("body", "")
	_body.visible = _body.text != ""
	var lines: Array = d.get("lines", [])
	while _rows.size() < lines.size():
		_rows.append(_make_row())
	for i in _rows.size():
		var row: Array = _rows[i]
		(row[0] as Control).visible = i < lines.size()
		if i >= lines.size():
			continue
		var line: Array = lines[i]
		(row[1] as TextureRect).texture = UiTheme.kpi_icon(line[0]) if line[0] is String else line[0]
		var l: Label = row[2]
		l.text = line[1]
		l.add_theme_color_override("font_color", UiTheme.ink_of(line[2]) if line.size() > 2 else UiTheme.INK)
	_lines.visible = not lines.is_empty()
	_hint.text = d.get("hint", "")
	_hint.visible = _hint.text != ""
	size = Vector2.ZERO
	return true


func _make_row() -> Array:
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 8)
	var ic := TextureRect.new()
	ic.custom_minimum_size = Vector2(24, 24)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	hb.add_child(ic)
	var l := Label.new()
	l.theme_type_variation = "Bold"
	l.add_theme_font_size_override("font_size", 16)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(WIDTH - 76, 0)
	hb.add_child(l)
	_lines.add_child(hb)
	_ignore_mouse(hb)
	return [hb, ic, l]


func _process(_delta: float) -> void:
	if not visible or not is_instance_valid(_target) or not _target.is_visible_in_tree():
		if visible:
			hide_tip()
		return
	if Engine.get_process_frames() % 10 == 0:
		_refresh()
	_place()


## Above the control (or below when it sits at the top), inside the parent, never under the
## pointer.
func _place() -> void:
	var parent := get_parent() as Control
	if not parent or not is_instance_valid(_target):
		return
	var to_parent := parent.get_global_transform().affine_inverse() * _target.get_global_transform()
	var tl := to_parent * Vector2.ZERO
	var br := to_parent * _target.size
	var sz := get_combined_minimum_size()
	if size != sz:
		size = sz
	if _above and _above.is_visible_in_tree():
		var to_p := parent.get_global_transform().affine_inverse() * _above.get_global_transform()
		tl.y = minf(tl.y, (to_p * Vector2.ZERO).y)
	var pos := Vector2((tl.x + br.x) * 0.5 - sz.x * 0.5, tl.y - sz.y - 10)
	if pos.y < 8:
		pos.y = br.y + 10
	pos.x = clampf(pos.x, 8, parent.size.x - sz.x - 8)
	pos.y = clampf(pos.y, 8, parent.size.y - sz.y - 8)
	# Squeezed onto the pointer: move it beside the control instead.
	var mouse := parent.get_local_mouse_position()
	if Rect2(pos, sz).grow(6).has_point(mouse):
		pos.x = tl.x - sz.x - 12 if tl.x - sz.x - 12 >= 8 else br.x + 12
		pos.x = clampf(pos.x, 8, parent.size.x - sz.x - 8)
	position = pos.round()
