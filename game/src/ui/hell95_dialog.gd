class_name Hell95Dialog
extends PanelContainer
## The retro gag in HellOS: a "Hell 95" message box, bevelled grey with a crimson title bar, the
## horned error icon and chunky buttons. Used for errors and illegal actions (toast(): a small one
## that pops up and goes away by itself) and for confirmations (ask(): buttons, a callback with
## the pressed button's index; Esc or × is -1).
##   Hell95Dialog.ask(parent, "Shut down HellOS?", "Unsaved souls will be lost.", ["Shut down", "Cancel"], cb)
##   Hell95Dialog.toast(parent, "Not enough gold. A Lair tile costs 50.")

signal answered(index: int)

## Seconds a toast stays up.
const TOAST_SEC := 2.6

var _title: Label
var _text: Label
var _buttons: HBoxContainer
var _icon: TextureRect
var _until := -1.0
var _t := 0.0


func _init() -> void:
	theme_type_variation = "DialogRetro"
	mouse_filter = Control.MOUSE_FILTER_STOP
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 0)
	add_child(vb)
	# The title bar: a crimson gradient strip with the title and a × button.
	var bar := PanelContainer.new()
	bar.theme_type_variation = "DialogRetroTitle"
	vb.add_child(bar)
	var grad := TextureRect.new()
	var g := Gradient.new()
	g.set_color(0, Color("6e1010"))
	g.set_color(1, Color("d8452c"))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.width = 64
	gt.height = 4
	grad.texture = gt
	grad.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	grad.stretch_mode = TextureRect.STRETCH_SCALE
	grad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_child(grad)
	var title_row := HBoxContainer.new()
	title_row.add_theme_constant_override("separation", 6)
	bar.add_child(title_row)
	_title = Label.new()
	_title.theme_type_variation = "RetroText"
	_title.add_theme_color_override("font_color", Color.WHITE)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_row.add_child(_title)
	var close := Button.new()
	close.theme_type_variation = "ButtonRetro"
	close.text = "×"
	close.focus_mode = Control.FOCUS_NONE
	close.custom_minimum_size = Vector2(22, 20)
	for st in ["normal", "hover", "pressed", "hover_pressed"]:
		var sb := (UiTheme.get_theme().get_stylebox(st, "ButtonRetro") as StyleBoxTexture).duplicate() as StyleBoxTexture
		sb.content_margin_left = 4
		sb.content_margin_right = 4
		sb.content_margin_top = 0
		sb.content_margin_bottom = 1
		close.add_theme_stylebox_override(st, sb)
	close.pressed.connect(func() -> void: _answer(-1))
	title_row.add_child(close)
	# The body: the error icon and the message.
	var body := MarginContainer.new()
	for side in ["left", "right"]:
		body.add_theme_constant_override("margin_" + side, 18)
	body.add_theme_constant_override("margin_top", 16)
	body.add_theme_constant_override("margin_bottom", 12)
	vb.add_child(body)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 14)
	body.add_child(col)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	col.add_child(row)
	_icon = TextureRect.new()
	_icon.texture = UiTheme.hellos("hell95_error")
	_icon.custom_minimum_size = Vector2(40, 40)
	_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_icon.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	row.add_child(_icon)
	_text = Label.new()
	_text.theme_type_variation = "RetroText"
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.custom_minimum_size = Vector2(300, 0)
	_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(_text)
	_buttons = HBoxContainer.new()
	_buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	_buttons.add_theme_constant_override("separation", 10)
	col.add_child(_buttons)


func setup(title: String, text: String, buttons: Array = []) -> Hell95Dialog:
	_title.text = title
	_text.text = text
	for ch in _buttons.get_children():
		ch.queue_free()
	for i in buttons.size():
		var b := Button.new()
		b.theme_type_variation = "ButtonRetro"
		b.text = String(buttons[i])
		b.focus_mode = Control.FOCUS_ALL
		b.custom_minimum_size = Vector2(96, 30)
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
	d.setup(title, text, ["OK"])
	d.answered.connect(func(_i: int) -> void: pass)
	d.z_index = 40
	d._until = TOAST_SEC
	d.mouse_filter = Control.MOUSE_FILTER_STOP
	parent.add_child(d)
	d._place_toast.call_deferred()
	d._pop()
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
