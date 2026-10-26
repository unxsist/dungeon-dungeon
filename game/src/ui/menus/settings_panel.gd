class_name SettingsPanel
extends PanelContainer
## Settings memo: master volume, per-bus audio mix, fullscreen, UI scale, edge panning. Saves on every change.

signal changed
signal closed

var _volume_value: Label
var _scale_value: Label


func _ready() -> void:
	custom_minimum_size = Vector2(560, 0)
	add_theme_stylebox_override("panel", UiTheme.paper_panel(34))
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 18)
	add_child(vb)
	var title := Label.new()
	title.theme_type_variation = "Title"
	title.text = "Settings"
	title.add_theme_font_size_override("font_size", 38)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(title)
	var sub := Label.new()
	sub.theme_type_variation = "Small"
	sub.text = "Form HR-27b: Workplace Preferences"
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(sub)

	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 18)
	grid.add_theme_constant_override("v_separation", 20)
	vb.add_child(grid)

	var vol := _slider(grid, "Master volume", 0.0, 1.0, 0.05, GameSettings.master_volume)
	_volume_value = vol[1]
	(vol[0] as HSlider).value_changed.connect(func(v: float) -> void:
		GameSettings.master_volume = v
		_refresh_values()
		_commit())
	# Per-bus mixer (AudioDirector buses; saved in user://audio.cfg).
	for bus in [["Music", "Music"], ["Effects", "SFX"], ["Ambience", "Ambience"], ["Narrator", "Voice"],
			["Interface", "UI"]]:
		var bus_name: String = bus[1]
		var row := _slider(grid, bus[0], 0.0, 1.0, 0.05, AudioDirector.get_volume(bus_name))
		var val: Label = row[1]
		val.text = "%d%%" % roundi(AudioDirector.get_volume(bus_name) * 100)
		(row[0] as HSlider).value_changed.connect(func(v: float) -> void:
			AudioDirector.set_volume(bus_name, v)
			AudioDirector.save_settings()
			val.text = "%d%%" % roundi(v * 100))
	var ui := _slider(grid, "UI scale", 0.75, 1.25, 0.05, GameSettings.ui_scale)
	_scale_value = ui[1]
	(ui[0] as HSlider).drag_ended.connect(func(_c: bool) -> void:
		GameSettings.ui_scale = (ui[0] as HSlider).value
		_refresh_values()
		_commit())
	(ui[0] as HSlider).value_changed.connect(func(v: float) -> void:
		_scale_value.text = "%d%%" % roundi(v * 100))
	_check(grid, "Fullscreen", GameSettings.fullscreen, func(on: bool) -> void:
		GameSettings.fullscreen = on
		_commit())
	_check(grid, "Edge panning", GameSettings.edge_pan, func(on: bool) -> void:
		GameSettings.edge_pan = on
		_commit())
	Subtitles.load_settings()
	_check(grid, "Subtitles", Subtitles.enabled, Subtitles.set_enabled)
	_refresh_values()

	var back := Button.new()
	back.text = "Done"
	back.theme_type_variation = "BigButton"
	back.custom_minimum_size = Vector2(240, 70)
	back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	back.pressed.connect(func() -> void:
		if not is_equal_approx(GameSettings.ui_scale, (ui[0] as HSlider).value):
			GameSettings.ui_scale = (ui[0] as HSlider).value
			_commit()
		closed.emit())
	vb.add_child(back)


func _label(parent: Control, text: String) -> void:
	var l := Label.new()
	l.theme_type_variation = "Bold"
	l.add_theme_font_size_override("font_size", 21)
	l.text = text
	l.custom_minimum_size = Vector2(170, 0)
	parent.add_child(l)


func _slider(parent: Control, text: String, lo: float, hi: float, step: float, value: float) -> Array:
	_label(parent, text)
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.value = value
	s.custom_minimum_size = Vector2(250, 30)
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	parent.add_child(s)
	var v := Label.new()
	v.theme_type_variation = "Small"
	v.add_theme_font_override("font", UiTheme.font(600))
	v.custom_minimum_size = Vector2(60, 0)
	parent.add_child(v)
	return [s, v]


func _check(parent: Control, text: String, on: bool, action: Callable) -> void:
	_label(parent, text)
	var c := CheckBox.new()
	c.button_pressed = on
	c.text = "On" if on else "Off"
	c.focus_mode = Control.FOCUS_NONE
	c.toggled.connect(func(v: bool) -> void:
		c.text = "On" if v else "Off"
		action.call(v))
	parent.add_child(c)
	parent.add_child(Control.new())


func _refresh_values() -> void:
	_volume_value.text = "%d%%" % roundi(GameSettings.master_volume * 100)
	_scale_value.text = "%d%%" % roundi(GameSettings.ui_scale * 100)


func _commit() -> void:
	GameSettings.save_settings()
	GameSettings.apply(not get_viewport() is SubViewport)
	changed.emit()
