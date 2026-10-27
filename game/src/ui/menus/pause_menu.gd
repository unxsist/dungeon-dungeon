class_name PauseMenu
extends Control
## Esc menu ("Coffee Break"): Back to work, Save, Load, Settings, Handbook, Main menu and Quit.
## Pauses the tree in single player; in LAN games the world keeps running (and there is no
## saving yet). Save and Load open the filing cabinet (SaveLoadPanel) through the match's
## SaveDirector (main.gd sets `director`). Leaving a match that changed since its last save
## asks first.

signal quit_to_menu
signal settings_changed
## Load a save (main.gd restarts the scene into it).
signal load_requested(slot: String)
## The handbook (Hud's help memo) was asked for.
signal handbook

var director: SaveDirector
var _paused_tree := false
var _main: VBoxContainer
var _stack: VBoxContainer
var _settings: SettingsPanel
var _files: SaveLoadPanel
var _card: PanelContainer
var _save_btn: Button
var _load_btn: Button
var _note: Label
var _confirm: PanelContainer
var _confirm_text: Label
var _confirm_go: Callable
var _mascot: TextureRect
var _t := 0.0

const NOTES := [
	"The furnace is idling. Your staff pretend to work.",
	"Coffee is hot. The coffee is always hot. It's Hell.",
	"Somewhere, an imp is napping on the clock.",
	"Fifteen minutes, then back to the grind(stone).",
]


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0.08, 0.02, 0.02, 0.62)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)

	# The branch manager on his break, next to the menu.
	_mascot = TextureRect.new()
	_mascot.texture = UiTheme.texture("res://assets/ui/menu/mascot_coffee.png")
	_mascot.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_mascot.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_mascot.set_anchors_preset(Control.PRESET_CENTER)
	_mascot.offset_left = 300
	_mascot.offset_right = 740
	_mascot.offset_top = -150
	_mascot.offset_bottom = 330
	_mascot.pivot_offset = Vector2(220, 470)
	_mascot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_mascot)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	_stack = VBoxContainer.new()
	_stack.add_theme_constant_override("separation", -18)
	center.add_child(_stack)

	var ribbon := PanelContainer.new()
	ribbon.theme_type_variation = "Ribbon"
	ribbon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	ribbon.z_index = 1
	_stack.add_child(ribbon)
	var title := Label.new()
	title.theme_type_variation = "TitleLight"
	title.text = "Coffee Break"
	title.add_theme_font_size_override("font_size", 40)
	ribbon.add_child(title)

	_card = PanelContainer.new()
	_card.add_theme_stylebox_override("panel", UiTheme.paper_panel(36))
	_stack.add_child(_card)
	_main = VBoxContainer.new()
	_main.add_theme_constant_override("separation", 10)
	_card.add_child(_main)
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 14)
	_main.add_child(spacer)
	_note = Label.new()
	_note.theme_type_variation = "Small"
	_note.text = NOTES[0]
	_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_main.add_child(_note)
	_button("Back to work", "res://assets/ui/icons/hand.png", close)
	_save_btn = _button("Save", "res://assets/ui/menu/menu_save.png", func() -> void: _open_files(SaveLoadPanel.Mode.SAVE))
	_load_btn = _button("Load", "res://assets/ui/menu/menu_load.png", func() -> void: _open_files(SaveLoadPanel.Mode.LOAD))
	_button("Settings", "res://assets/ui/menu/menu_settings.png", show_settings)
	_button("Employee handbook", "res://assets/ui/icons/research.png", func() -> void:
		close()
		handbook.emit())
	_button("Quit to main menu", "res://assets/ui/icons/exit.png", func() -> void:
		_leave(func() -> void:
			_unpause()
			quit_to_menu.emit()))
	_button("Quit to desktop", "res://assets/ui/menu/menu_quit.png", func() -> void:
		_leave(func() -> void: get_tree().quit()))

	_confirm = _build_confirm()
	_main.add_child(_confirm)

	_settings = SettingsPanel.new()
	_settings.visible = false
	_settings.closed.connect(_back)
	_settings.changed.connect(func() -> void: settings_changed.emit())
	_files = SaveLoadPanel.new()
	_files.visible = false
	_files.confirm_load = true
	_files.closed.connect(_back)
	_files.load_slot.connect(func(slot: String) -> void:
		_unpause()
		load_requested.emit(slot))
	for panel: Control in [_settings, _files]:
		var sc := CenterContainer.new()
		sc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		sc.mouse_filter = Control.MOUSE_FILTER_IGNORE
		sc.add_child(panel)
		add_child(sc)


func _button(text: String, icon_path: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.icon = UiTheme.texture(icon_path)
	b.expand_icon = true
	b.add_theme_constant_override("icon_max_width", 40)
	b.theme_type_variation = "BigButton"
	b.add_theme_font_size_override("font_size", 27)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size = Vector2(430, 66)
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(action)
	_main.add_child(b)
	return b


func _build_confirm() -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UiTheme.flat(Color("fff3dc"), UiTheme.RED, 3, 12, Vector4(14, 10, 14, 10)))
	p.visible = false
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	p.add_child(vb)
	_confirm_text = Label.new()
	_confirm_text.theme_type_variation = "Bold"
	_confirm_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_confirm_text.custom_minimum_size = Vector2(400, 0)
	vb.add_child(_confirm_text)
	var hb := HBoxContainer.new()
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	hb.add_theme_constant_override("separation", 10)
	vb.add_child(hb)
	var save_go := Button.new()
	save_go.text = "Save, then go"
	save_go.focus_mode = Control.FOCUS_NONE
	save_go.pressed.connect(func() -> void:
		if director and director.can_save():
			await director.save_to(SaveSlots.QUICK)
		_confirm.visible = false
		_confirm_go.call())
	save_go.name = "SaveGo"
	hb.add_child(save_go)
	var go := Button.new()
	go.text = "Just go"
	go.focus_mode = Control.FOCUS_NONE
	go.pressed.connect(func() -> void:
		_confirm.visible = false
		_confirm_go.call())
	hb.add_child(go)
	var stay := Button.new()
	stay.text = "Stay"
	stay.focus_mode = Control.FOCUS_NONE
	stay.pressed.connect(func() -> void: _confirm.visible = false)
	hb.add_child(stay)
	return p


## Leaving: ask first when the match has moved on since it was last filed.
func _leave(go: Callable) -> void:
	var unsaved := director != null and director.can_save() and director.unsaved_seconds() > 60.0
	if not unsaved:
		go.call()
		return
	_confirm_go = go
	_confirm_text.text = "You haven't filed this branch for %s. Leave anyway?" % _ago(director.unsaved_seconds())
	_confirm.visible = true
	MenuFx.sfx(self, "ui_notify")


static func _ago(secs: float) -> String:
	var m := int(secs / 60.0)
	return "%d minute%s" % [m, "" if m == 1 else "s"] if m < 60 else "%d hours" % (m / 60)


func open(pause_tree: bool) -> void:
	_back()
	_paused_tree = pause_tree
	if pause_tree:
		get_tree().paused = true
	_note.text = NOTES[randi() % NOTES.size()]
	var why := director.why_not() if director else "Saving isn't available here."
	_save_btn.disabled = why != ""
	_save_btn.tooltip_text = why
	_load_btn.disabled = SaveSlots.list().is_empty() or Session.enet != null
	_confirm.visible = false
	if director and why == "":
		# The thumbnail for a save from this menu: the dungeon as it was, without the menu.
		await director.prepare_thumbnail()
	visible = true
	MenuFx.flutter_in(_card)
	MenuFx.sfx(self, "ui_whoosh")


func show_settings() -> void:
	_stack.visible = false
	_mascot.visible = false
	_settings.visible = true
	MenuFx.flutter_in(_settings)


func _open_files(m: SaveLoadPanel.Mode) -> void:
	_stack.visible = false
	_mascot.visible = false
	_files.save_fn = func(slot: String) -> Error: return await director.save_to(slot)
	_files.visible = true
	_files.open(m)
	MenuFx.flutter_in(_files)


func _back() -> void:
	_settings.visible = false
	_files.visible = false
	_stack.visible = true
	_mascot.visible = true


func close() -> void:
	visible = false
	_unpause()


func _unpause() -> void:
	if _paused_tree:
		get_tree().paused = false
		_paused_tree = false


func _process(delta: float) -> void:
	if not visible:
		return
	_t += delta
	_mascot.rotation = sin(_t * 1.3) * 0.02


func _unhandled_input(event: InputEvent) -> void:
	if visible and event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_ESCAPE:
		if _settings.visible or _files.visible:
			_back()
		elif _confirm.visible:
			_confirm.visible = false
		else:
			close()
		get_viewport().set_input_as_handled()
