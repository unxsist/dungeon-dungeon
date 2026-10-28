class_name Hell95Dialog
extends PanelContainer
## Head Office's paperwork for errors and confirmations: a pink HR slip (Form 95) with a
## perforated top, a red rule, the title in red and the message in ink. Refusals (toast(): a small
## slip that drops in and goes away by itself) get a red DENIED rubber stamp; confirmations (ask():
## buttons, a callback with the pressed button's index; Esc or × is -1) a wax seal. (The class
## keeps its old name: the callers' API is unchanged.)
##   Hell95Dialog.ask(parent, "Shut down?", "Unsaved souls will be lost.", ["Shut down", "Cancel"], cb)
##   Hell95Dialog.toast(parent, "Not enough gold. A Lair tile costs 50.")

signal answered(index: int)

## Seconds a toast stays up.
const TOAST_SEC := 2.6
## Old window-title prefixes the callers still pass ("Hell 95 - Human Resources").
const PREFIXES := ["Hell 95 - ", "Hell 95 – ", "HellOS - "]

var _title: Label
var _form: Label
var _text: Label
var _buttons: HBoxContainer
var _icon: TextureRect
var _stamp: TextureRect
var _until := -1.0
var _t := 0.0


func _init() -> void:
	theme_type_variation = "DialogRetro"
	add_theme_stylebox_override("panel", UiTheme.paint("pink_slip", Vector4(26, 34, 24, 18)))
	UiTheme.paper(self)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	add_child(vb)
	# The form's head: form number, the title in red, the × in the corner; the stamp floats over it.
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	vb.add_child(head)
	_icon = TextureRect.new()
	_icon.texture = UiTheme.paint_tex("wax_seal")
	_icon.custom_minimum_size = Vector2(40, 40)
	_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(_icon)
	var titles := VBoxContainer.new()
	titles.add_theme_constant_override("separation", -4)
	titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(titles)
	_form = Label.new()
	_form.theme_type_variation = "Caption"
	_form.text = "HELL, INC.  ·  FORM 95"
	_form.add_theme_color_override("font_color", UiTheme.INK_BAD)
	titles.add_child(_form)
	_title = Label.new()
	_title.theme_type_variation = "Heading"
	_title.add_theme_font_size_override("font_size", 21)
	_title.add_theme_color_override("font_color", UiTheme.DEEP_RED)
	titles.add_child(_title)
	var close := Button.new()
	close.theme_type_variation = "RowButton"
	close.text = "×"
	close.focus_mode = Control.FOCUS_NONE
	close.add_theme_font_size_override("font_size", 24)
	close.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	close.pressed.connect(func() -> void: _answer(-1))
	head.add_child(close)
	var stamp_at := Control.new()
	stamp_at.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_child(stamp_at)
	_stamp = TextureRect.new()
	_stamp.texture = UiTheme.paint_tex("stamp_denied")
	_stamp.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_stamp.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_stamp.size = Vector2(140, 58)
	_stamp.position = Vector2(-205, -14)
	_stamp.modulate.a = 0.88
	_stamp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stamp.visible = false
	stamp_at.add_child(_stamp)
	_text = Label.new()
	_text.theme_type_variation = "Body"
	_text.add_theme_font_size_override("font_size", 18)
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.custom_minimum_size = Vector2(340, 0)
	_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_child(_text)
	_buttons = HBoxContainer.new()
	_buttons.alignment = BoxContainer.ALIGNMENT_END
	_buttons.add_theme_constant_override("separation", 10)
	vb.add_child(_buttons)


func setup(title: String, text: String, buttons: Array = []) -> Hell95Dialog:
	for prefix: String in PREFIXES:
		title = title.trim_prefix(prefix)
	_title.text = title
	_text.text = text
	for ch in _buttons.get_children():
		ch.queue_free()
	for i in buttons.size():
		var b := Button.new()
		b.theme_type_variation = "PrimaryButton" if i == 0 and buttons.size() > 1 else "Button"
		b.text = String(buttons[i])
		b.focus_mode = Control.FOCUS_ALL
		b.custom_minimum_size = Vector2(110, 40)
		var idx := i
		b.pressed.connect(func() -> void: _answer(idx))
		_buttons.add_child(b)
	_buttons.visible = not buttons.is_empty()
	return self


## A confirmation box, centred on the parent; cb(index) gets the button pressed (-1: closed).
static func ask(parent: Control, title: String, text: String, buttons: Array, cb: Callable) -> Hell95Dialog:
	var d := Hell95Dialog.new()
	d.setup(title, text, buttons)
	d.answered.connect(cb)
	d.z_index = 60
	parent.add_child(d)
	d._center.call_deferred()
	d._pop()
	MenuFx.sfx(parent, "ui_error")
	return d


## An error that goes away by itself (illegal actions); a new one replaces the last.
static func toast(parent: Control, text: String, title := "HellOS") -> Hell95Dialog:
	for ch in parent.get_children():
		if ch is Hell95Dialog and (ch as Hell95Dialog)._until > 0.0:
			ch.queue_free()
	var d := Hell95Dialog.new()
	d.setup(title, text, [])
	d._stamp.visible = true
	d._icon.visible = false
	d._text.custom_minimum_size.x = 380
	d.answered.connect(func(_i: int) -> void: pass)
	d.z_index = 40
	d._until = TOAST_SEC
	d.mouse_filter = Control.MOUSE_FILTER_STOP
	parent.add_child(d)
	d._place_toast.call_deferred()
	d._pop()
	# The DENIED stamp lands a beat after the slip, with a thump.
	parent.get_tree().create_timer(0.14).timeout.connect(func() -> void:
		if is_instance_valid(d):
			MenuFx.sfx(d, "ui_stamp"))
	return d


func _center() -> void:
	var p := get_parent() as Control
	size = get_combined_minimum_size()
	if p:
		position = ((p.size - size) * 0.5).round()
	var first := _buttons.get_child(0) as Button if _buttons.get_child_count() > 0 else null
	if first:
		first.grab_focus()


## Toasts sit under the header's middle, clear of the info line and of event banners.
func _place_toast() -> void:
	var p := get_parent() as Control
	size = get_combined_minimum_size()
	if p:
		position = Vector2(roundf((p.size.x - size.x) * 0.5), 290.0)
	# The stamp lands a beat after the slip.
	_stamp.scale = Vector2(1.6, 1.6)
	_stamp.pivot_offset = _stamp.size * 0.5
	_stamp.rotation = -0.12
	_stamp.modulate.a = 0.0
	var tw := _stamp.create_tween().set_parallel()
	tw.tween_property(_stamp, "scale", Vector2.ONE, 0.12).set_delay(0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_property(_stamp, "modulate:a", 0.88, 0.05).set_delay(0.12)


func _pop() -> void:
	pivot_offset = get_combined_minimum_size() * 0.5
	scale = Vector2(0.9, 0.9)
	modulate.a = 0.0
	var tw := create_tween().set_parallel()
	tw.tween_property(self, "scale", Vector2.ONE, 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(self, "modulate:a", 1.0, 0.06)


func _answer(i: int) -> void:
	answered.emit(i)
	queue_free()


func _process(delta: float) -> void:
	if _until <= 0.0:
		return
	_t += delta
	if _t > _until:
		modulate.a = maxf(0.0, 1.0 - (_t - _until) / 0.2)
		if modulate.a <= 0.0:
			queue_free()


func _unhandled_input(event: InputEvent) -> void:
	if _until <= 0.0 and event is InputEventKey and event.pressed and event.physical_keycode == KEY_ESCAPE:
		_answer(-1)
		get_viewport().set_input_as_handled()
