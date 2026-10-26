class_name EventBanner
extends Control
## Big ribbon banner for the moments that matter (hero waves, raids, a branch closing): it
## pops in under the resource bar with a sticker icon and a memo-slip subtitle, stays a few
## seconds and folds away. Banners that arrive meanwhile wait their turn (at most a few).
## A banner about a place (at) can be clicked to go there.

signal jump(tile: Vector2i)

const MAX_QUEUE := 3

var _queue: Array = []
var _busy := false
var _stack: VBoxContainer
var _ribbon: PanelContainer
var _icon: TextureRect
var _title: Label
var _slip: PanelContainer
var _sub: Label
var _at := Vector2i(-1, -1)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stack = VBoxContainer.new()
	_stack.add_theme_constant_override("separation", -10)
	_stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stack.visible = false
	_stack.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT and _at.x >= 0:
			jump.emit(_at)
			_stack.accept_event())
	add_child(_stack)
	_ribbon = PanelContainer.new()
	_ribbon.theme_type_variation = "Ribbon"
	_ribbon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_ribbon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ribbon.z_index = 1
	_stack.add_child(_ribbon)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 14)
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ribbon.add_child(hb)
	_icon = TextureRect.new()
	_icon.custom_minimum_size = Vector2(72, 72)
	_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_icon.pivot_offset = Vector2(36, 36)
	_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(_icon)
	_title = Label.new()
	_title.theme_type_variation = "TitleLight"
	_title.add_theme_font_size_override("font_size", 48)
	_title.add_theme_constant_override("outline_size", 10)
	_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(_title)
	_slip = PanelContainer.new()
	var sb := UiTheme.flat(UiTheme.PAPER, UiTheme.INK, 3, 8, Vector4(22, 12, 22, 8))
	sb.shadow_color = Color(0, 0, 0, 0.3)
	sb.shadow_size = 4
	sb.shadow_offset = Vector2(2, 4)
	_slip.add_theme_stylebox_override("panel", sb)
	_slip.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_slip.rotation = -0.012
	_slip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stack.add_child(_slip)
	_sub = Label.new()
	_sub.theme_type_variation = "Bold"
	_sub.add_theme_font_size_override("font_size", 21)
	_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_slip.add_child(_sub)


## Queue a banner. tint colours the title (cream by default); at: the tile it is about.
func show_banner(title: String, sub: String, icon_name: String, tint := UiTheme.CREAM, secs := 3.5, at := Vector2i(-1, -1)) -> void:
	if _queue.size() >= MAX_QUEUE:
		return
	_queue.append([title, sub, icon_name, tint, secs, at])
	if not _busy:
		_next()


func _next() -> void:
	if _queue.is_empty():
		_busy = false
		_stack.visible = false
		return
	_busy = true
	var b: Array = _queue.pop_front()
	_at = b[5]
	_stack.mouse_filter = Control.MOUSE_FILTER_STOP if _at.x >= 0 else Control.MOUSE_FILTER_IGNORE
	_stack.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_title.text = b[0]
	_title.add_theme_color_override("font_color", b[3])
	_sub.text = b[1] + ("   (click to go there)" if _at.x >= 0 else "")
	_slip.visible = b[1] != ""
	_icon.texture = UiTheme.icon(b[2])
	_stack.visible = true
	_stack.reset_size()
	var sz := _stack.get_combined_minimum_size()
	_stack.size = sz
	_stack.position = Vector2(-sz.x / 2.0, 0)
	_stack.pivot_offset = Vector2(sz.x / 2.0, 30)
	_stack.scale = Vector2(0.55, 0.55)
	_stack.modulate.a = 0.0
	_stack.rotation = -0.05
	_icon.rotation = 0.0
	var tw := create_tween()
	tw.tween_property(_stack, "scale", Vector2.ONE, 0.38).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(_stack, "modulate:a", 1.0, 0.18)
	tw.parallel().tween_property(_stack, "rotation", 0.0, 0.45).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(_icon, "rotation", 0.18, 0.12)
	tw.tween_property(_icon, "rotation", -0.1, 0.16)
	tw.tween_property(_icon, "rotation", 0.0, 0.2)
	tw.tween_interval(float(b[4]))
	tw.tween_property(_stack, "scale:y", 0.0, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tw.parallel().tween_property(_stack, "modulate:a", 0.0, 0.25)
	tw.tween_callback(_next)
