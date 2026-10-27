class_name GameSpeedWidget
extends PanelContainer
## Single player game speed in the HUD: pause, 1x, 2x and 3x (Session.set_speed), with keys
## (Keybinds speed_pause / speed_down / speed_up). Paused, "FROZEN" pulses next to it; the world
## keeps rendering and you can still give orders. Hidden in LAN matches.

const ICONS := ["speed_pause", "speed_1", "speed_2", "speed_3"]
const TIPS := ["Pause (%s)", "Normal speed", "Double time (%s faster)", "Triple time: overtime, unpaid"]

var _buttons: Array[Button] = []
var _caption: Label
var _frozen: Label
var _t := 0.0


func _ready() -> void:
	add_theme_stylebox_override("panel", UiTheme.paper_panel(8))
	mouse_filter = Control.MOUSE_FILTER_STOP
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 3)
	add_child(hb)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", -4)
	col.custom_minimum_size = Vector2(62, 0)
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	hb.add_child(col)
	_caption = Label.new()
	_caption.theme_type_variation = "Title"
	_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_caption.add_theme_font_size_override("font_size", 22)
	col.add_child(_caption)
	_frozen = Label.new()
	_frozen.theme_type_variation = "Small"
	_frozen.text = "TIME"
	_frozen.add_theme_font_override("font", UiTheme.font(700))
	_frozen.add_theme_font_size_override("font_size", 12)
	_frozen.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(_frozen)
	var group := ButtonGroup.new()
	var off := UiTheme.flat(Color(1, 1, 1, 0), Color(0, 0, 0, 0), 0, 8, Vector4(2, 2, 2, 2))
	var hover := UiTheme.flat(Color(1, 0.96, 0.86, 0.9), UiTheme.GOLD, 2, 8, Vector4(2, 2, 2, 2))
	var on := UiTheme.flat(Color(1, 0.86, 0.55), UiTheme.RED, 2, 8, Vector4(2, 2, 2, 2))
	for i in Session.SPEEDS.size():
		var b := Button.new()
		b.toggle_mode = true
		b.button_group = group
		b.focus_mode = Control.FOCUS_NONE
		b.icon = UiTheme.texture("res://assets/ui/menu/%s.png" % ICONS[i])
		b.expand_icon = true
		b.custom_minimum_size = Vector2(42, 42)
		b.add_theme_stylebox_override("normal", off)
		b.add_theme_stylebox_override("hover", hover)
		b.add_theme_stylebox_override("pressed", on)
		b.add_theme_stylebox_override("hover_pressed", on)
		var tip: String = TIPS[i]
		match i:
			0:
				tip = tip % Keybinds.label(&"speed_pause")
			2:
				tip = tip % Keybinds.label(&"speed_up")
		b.tooltip_text = tip
		var s: float = Session.SPEEDS[i]
		b.pressed.connect(func() -> void:
			MenuFx.sfx(self, "ui_speed" if s > 1.0 else "ui_click")
			Session.set_speed(s))
		hb.add_child(b)
		_buttons.append(b)
	Session.speed_changed.connect(func(_s: float) -> void: _sync())
	_sync()


func _sync() -> void:
	var i := Session.SPEEDS.find(Session.speed)
	for j in _buttons.size():
		_buttons[j].set_pressed_no_signal(j == i)
	_caption.text = "II" if Session.speed <= 0.0 else "%dx" % int(Session.speed)
	_frozen.text = "FROZEN" if Session.speed <= 0.0 else "TIME"
	_frozen.add_theme_color_override("font_color", UiTheme.DEEP_RED if Session.speed <= 0.0 else UiTheme.MUTED)
	_frozen.modulate.a = 1.0


func _process(delta: float) -> void:
	visible = Session.enet == null and Session.host != null
	if Session.speed <= 0.0:
		_t += delta
		_frozen.modulate.a = 0.55 + 0.45 * absf(sin(_t * 2.5))


func _unhandled_input(event: InputEvent) -> void:
	if not visible or get_tree().paused:
		return
	if Keybinds.pressed(event, &"speed_pause"):
		Session.toggle_pause()
	elif Keybinds.pressed(event, &"speed_up"):
		Session.step_speed(1)
		MenuFx.sfx(self, "ui_speed")
	elif Keybinds.pressed(event, &"speed_down"):
		Session.step_speed(-1)
	else:
		return
	get_viewport().set_input_as_handled()
