class_name GameSpeedWidget
extends PanelContainer
## Single player game speed in the HUD's top bar: pause, 1x, 2x and 3x (Session.set_speed), with keys
## (Keybinds speed_pause / speed_down / speed_up). Paused, "FROZEN" pulses next to it; the world
## keeps rendering and you can still give orders. Hidden in LAN matches.

const LABELS := ["II", "1×", "2×", "3×"]
## paint-hud: the painted glyphs on the buttons (the labels are the fallback).
const GLYPHS := ["hud_glyph_pause", "hud_glyph_play", "hud_glyph_ff", "hud_glyph_fff"]
const TIPS := ["Pause (%s)", "Normal speed", "Double time (%s faster)", "Triple time: overtime, unpaid"]

var _buttons: Array[Button] = []
var _caption: Label
var _frozen: Label
var _t := 0.0


func _ready() -> void:
	# A row of lacquer buttons in the header (paint-hud: no frame of its own).
	theme_type_variation = "Kpi"
	add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	mouse_filter = Control.MOUSE_FILTER_STOP
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 2)
	add_child(hb)
	# "FROZEN" shows beside the segments while paused.
	var col := VBoxContainer.new()
	col.name = "State"
	col.add_theme_constant_override("separation", -2)
	col.custom_minimum_size = Vector2(52, 0)
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	hb.add_child(col)
	_caption = Label.new()
	_caption.theme_type_variation = "Value"
	_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_caption.add_theme_font_size_override("font_size", 20)
	col.add_child(_caption)
	_frozen = Label.new()
	_frozen.theme_type_variation = "Caption"
	_frozen.text = "SPEED"
	_frozen.add_theme_font_size_override("font_size", 13)
	_frozen.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(_frozen)
	var group := ButtonGroup.new()
	for i in Session.SPEEDS.size():
		var b := Button.new()
		b.toggle_mode = true
		b.button_group = group
		b.focus_mode = Control.FOCUS_NONE
		var glyph := UiTheme.paint_tex(GLYPHS[i])
		if glyph:
			b.icon = glyph
			b.expand_icon = true
			b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
			b.add_theme_constant_override("icon_max_width", 20)
		else:
			b.text = LABELS[i]
			b.add_theme_font_size_override("font_size", 18)
		b.theme_type_variation = "Segment"
		b.custom_minimum_size = Vector2(38, 38)
		# paint-float: bare glyphs on the HUD's capsule; a lacquer plate on hover, the ember plate on
		# the speed in use.
		var pad := Vector4(5, 4, 5, 5)
		var bare := StyleBoxEmpty.new()
		bare.set_content_margin_all(5)
		b.add_theme_stylebox_override("normal", bare)
		b.add_theme_stylebox_override("hover", UiTheme.paint("icon_btn_hover", pad))
		for st in ["pressed", "hover_pressed"]:
			b.add_theme_stylebox_override(st, UiTheme.paint("nav_on", pad))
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


## Use the HUD's own tooltip instead of Godot's (whose popup swallows the next key press,
## Esc included).
func use_tooltip(tip: UiTooltip) -> void:
	for b in _buttons:
		var text := b.tooltip_text
		b.tooltip_text = ""
		tip.attach(b, func() -> Dictionary: return {"title": text})


func _sync() -> void:
	var i := Session.SPEEDS.find(Session.speed)
	for j in _buttons.size():
		_buttons[j].set_pressed_no_signal(j == i)
	_caption.text = "Paused" if Session.speed <= 0.0 else "%d×" % int(Session.speed)
	_caption.add_theme_color_override("font_color", UiTheme.WARN if Session.speed <= 0.0 else UiTheme.TEXT)
	_frozen.text = "FROZEN" if Session.speed <= 0.0 else "SPEED"
	_frozen.add_theme_color_override("font_color", UiTheme.WARN if Session.speed <= 0.0 else UiTheme.TEXT_3)
	_frozen.modulate.a = 1.0
	(_caption.get_parent() as Control).visible = Session.speed <= 0.0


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
