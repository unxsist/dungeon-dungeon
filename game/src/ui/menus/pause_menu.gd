class_name PauseMenu
extends Control
## Esc menu ("Coffee Break"): resume, settings, quit to the main menu or the desktop.
## Pauses the tree in single player; in LAN games the world keeps running.

signal quit_to_menu
signal settings_changed

var _paused_tree := false
var _main: VBoxContainer
var _settings: SettingsPanel
var _card: PanelContainer


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0.08, 0.02, 0.02, 0.62)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", -18)
	center.add_child(stack)

	var ribbon := PanelContainer.new()
	ribbon.theme_type_variation = "Ribbon"
	ribbon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	ribbon.z_index = 1
	stack.add_child(ribbon)
	var title := Label.new()
	title.theme_type_variation = "TitleLight"
	title.text = "Coffee Break"
	title.add_theme_font_size_override("font_size", 40)
	ribbon.add_child(title)

	_card = PanelContainer.new()
	_card.add_theme_stylebox_override("panel", UiTheme.paper_panel(40))
	stack.add_child(_card)
	_main = VBoxContainer.new()
	_main.add_theme_constant_override("separation", 14)
	_card.add_child(_main)
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 14)
	_main.add_child(spacer)
	var note := Label.new()
	note.theme_type_variation = "Small"
	note.text = "The furnace is idling. Your staff pretend to work."
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_main.add_child(note)
	_button("Back to work", "hand", close)
	_button("Settings", "craft", show_settings)
	_button("Quit to main menu", "exit", func() -> void:
		_unpause()
		quit_to_menu.emit())
	_button("Quit to desktop", "warning", func() -> void: get_tree().quit())

	_settings = SettingsPanel.new()
	_settings.visible = false
	_settings.closed.connect(func() -> void:
		_settings.visible = false
		stack.visible = true)
	_settings.changed.connect(func() -> void: settings_changed.emit())
	var sc := CenterContainer.new()
	sc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	sc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sc.add_child(_settings)
	add_child(sc)
	_settings.set_meta("stack", stack)


func _button(text: String, icon_name: String, action: Callable) -> void:
	var b := Button.new()
	b.text = text
	b.icon = UiTheme.icon(icon_name)
	b.expand_icon = true
	b.add_theme_constant_override("icon_max_width", 40)
	b.theme_type_variation = "BigButton"
	b.add_theme_font_size_override("font_size", 28)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size = Vector2(420, 76)
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(action)
	_main.add_child(b)


func open(pause_tree: bool) -> void:
	visible = true
	_settings.visible = false
	(_settings.get_meta("stack") as Control).visible = true
	_paused_tree = pause_tree
	if pause_tree:
		get_tree().paused = true


func show_settings() -> void:
	(_settings.get_meta("stack") as Control).visible = false
	_settings.visible = true


func close() -> void:
	visible = false
	_unpause()


func _unpause() -> void:
	if _paused_tree:
		get_tree().paused = false
		_paused_tree = false


func _unhandled_input(event: InputEvent) -> void:
	if visible and event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_ESCAPE:
		if _settings.visible:
			_settings.closed.emit()
		else:
			close()
		get_viewport().set_input_as_handled()
