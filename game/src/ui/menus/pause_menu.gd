class_name PauseMenu
extends Control
## Esc menu ("Coffee Break"): the branch is out to lunch. The OUT TO LUNCH sign hangs over a leather
## folio of painted plates (Back to work, then Save, Load, Settings, Handbook, Main menu and Quit),
## and the Imp has his feet up with a coffee beside it.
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
## The match's client (Hud sets it): the rules section lists its mutators and site layout.
var client: Client
var _paused_tree := false
var _main: VBoxContainer
## The coffee break page (the sign, the folio, the Imp); hidden while Settings or the files are up.
var _stack: Control
var _settings: SettingsPanel
var _files: SaveLoadPanel
var _card: PanelContainer
var _sign: TextureRect
var _save_btn: Button
var _load_btn: Button
var _note: Label
var _confirm: PanelContainer
var _confirm_text: Label
var _confirm_go: Callable
var _mascot: TextureRect
var _t := 0.0
var _grid: GridContainer
var _rules: VBoxContainer

const NOTES := [
	"Your staff pretend to work.",
	"The coffee is hot. It's always hot. It's Hell.",
	"Somewhere, an imp is napping on the clock.",
	"Fifteen minutes, then back to the grind(stone).",
]


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(UiTheme.BG, 0.74)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	var page := HBoxContainer.new()
	page.name = "CoffeeBreak"
	page.add_theme_constant_override("separation", 6)
	center.add_child(page)
	_stack = page
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", -26)
	page.add_child(col)
	# The sign hangs over the folio (its chain reaches up out of view).
	_sign = TextureRect.new()
	_sign.texture = UiTheme.paint_tex("menu_lunch_sign")
	_sign.custom_minimum_size = Vector2(500, 358)
	_sign.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_sign.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_sign.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_sign.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(_sign)

	_card = PanelContainer.new()
	_card.name = "Folio"
	_card.add_theme_stylebox_override("panel", UiTheme.paint("panel_dark", Vector4(30, 30, 30, 30)))
	_card.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	col.add_child(_card)
	_sign.z_index = 1  # (over the folio's top edge)
	_main = VBoxContainer.new()
	_main.add_theme_constant_override("separation", 14)
	_card.add_child(_main)
	var back := MenuPlates.plate("Back to work", "mi_coffee", NOTES[0], 620.0, 96.0)
	back.name = "Resume"
	back.pressed.connect(close)
	_main.add_child(back)
	_note = back.find_child("Caption", true, false) as Label
	# QA: the match's rules (site layout and mutators), as in the top bar's pills but spelled out.
	_rules = VBoxContainer.new()
	_rules.name = "MatchRules"
	_rules.add_theme_constant_override("separation", 6)
	_main.add_child(_rules)
	_grid = GridContainer.new()
	_grid.columns = 2
	_grid.add_theme_constant_override("h_separation", 12)
	_grid.add_theme_constant_override("v_separation", 12)
	_main.add_child(_grid)
	_save_btn = _button("Save", "mi_save", func() -> void: _open_files(SaveLoadPanel.Mode.SAVE), _grid)
	_load_btn = _button("Load", "mi_load", func() -> void: _open_files(SaveLoadPanel.Mode.LOAD), _grid)
	_button("Settings", "mi_settings", show_settings, _grid)
	_button("Handbook", "mi_handbook", func() -> void:
		close()
		handbook.emit(), _grid)
	_button("Main menu", "mi_back", func() -> void:
		_leave(func() -> void:
			_unpause()
			quit_to_menu.emit()), _grid)
	_button("Quit to desktop", "mi_quit", func() -> void:
		_leave(func() -> void: get_tree().quit()), _grid)

	_confirm = _build_confirm()
	_main.add_child(_confirm)

	# The Imp on his break, feet up, beside the folio.
	_mascot = TextureRect.new()
	_mascot.texture = UiTheme.paint_tex("menu_lunch")
	_mascot.custom_minimum_size = Vector2(430, 540)
	_mascot.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_mascot.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_mascot.size_flags_vertical = Control.SIZE_SHRINK_END
	_mascot.pivot_offset = Vector2(215, 540)
	_mascot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page.add_child(_mascot)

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


func _button(text: String, icon_name: String, action: Callable, into: Container = null) -> Button:
	var b := MenuPlates.small(text, icon_name, 64.0, 24)
	b.custom_minimum_size = Vector2(304, 64)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.pressed.connect(func() -> void:
		MenuFx.squash(b)
		action.call())
	(into if into else _main).add_child(b)
	return b


func _build_confirm() -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UiTheme.paint("memo", Vector4(46, 16, 22, 14)))
	UiTheme.paper(p)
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
	save_go.theme_type_variation = "PrimaryButton"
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
	go.theme_type_variation = "DangerButton"
	go.focus_mode = Control.FOCUS_NONE
	go.pressed.connect(func() -> void:
		_confirm.visible = false
		_confirm_go.call())
	hb.add_child(go)
	var stay := Button.new()
	stay.text = "Stay"
	stay.theme_type_variation = "GhostButton"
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
	_fill_rules()
	var why := director.why_not() if director else "Saving isn't available here."
	_save_btn.disabled = why != ""
	_save_btn.tooltip_text = why
	_load_btn.disabled = SaveSlots.list().is_empty() or Session.enet != null
	_confirm.visible = false
	if director and why == "":
		# The thumbnail for a save from this menu: the dungeon as it was, without the menu.
		await director.prepare_thumbnail()
	visible = true
	_show(_stack)
	MenuFx.sfx(self, "ui_lock")


## The site layout (other than Classic) and every mutator of the match, each with what it changes.
func _fill_rules() -> void:
	for ch in _rules.get_children():
		ch.queue_free()
	var rows: Array = []
	if client and client.is_ready():
		var layout := client.state.layout
		if MapGen.LAYOUTS.has(layout) and layout != MapGen.CLASSIC:
			rows.append([null, "%s site" % MapGen.layout_title(layout), String(MapGen.LAYOUTS[layout]["text"])])
		for mid: String in Mutators.normalized(client.state.mutators):
			rows.append([UiTheme.icon(Mutators.icon_name(mid)), Mutators.title(mid), Mutators.text(mid)])
	_rules.visible = not rows.is_empty()
	if rows.is_empty():
		return
	_rules.add_child(ChallengeCard.label("THIS MATCH'S RULES", "Caption"))
	for r: Array in rows:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		_rules.add_child(row)
		if r[0]:
			row.add_child(ChallengeCard.icon_rect(r[0], 30))
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", -2)
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(col)
		col.add_child(ChallengeCard.label(r[1], "Bold", 15))
		col.add_child(ChallengeCard.wrapped(r[2], "TextMuted", 470.0, 13))


func show_settings() -> void:
	_stack.visible = false
	_mascot.visible = false
	_settings.visible = true
	_show(_settings)


func _open_files(m: SaveLoadPanel.Mode) -> void:
	_stack.visible = false
	_mascot.visible = false
	_files.save_fn = func(slot: String) -> Error: return await director.save_to(slot)
	_files.visible = true
	_files.open(m)
	_show(_files)


## A page arriving: shrunk to fit short screens (UI scale), then fluttering in.
func _show(c: Control) -> void:
	(func() -> void:
		MenuFx.fit(c, size)
		MenuFx.flutter_in(c)).call_deferred()


func _back() -> void:
	_settings.visible = false
	_files.visible = false
	_stack.visible = true
	_mascot.visible = true


func close() -> void:
	if visible:
		MenuFx.sfx(self, "ui_unlock")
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
	# The sign swings a little on its chain; the Imp sips.
	_sign.pivot_offset = Vector2(_sign.size.x * 0.5, 0)
	_sign.rotation = sin(_t * 1.4) * 0.018
	for page: Control in [_stack, _settings, _files]:
		if page.visible:
			MenuFx.fit(page, size)  # (the window may have been resized)


func _unhandled_input(event: InputEvent) -> void:
	if visible and event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_ESCAPE:
		if _settings.visible or _files.visible:
			_back()
		elif _confirm.visible:
			_confirm.visible = false
		else:
			close()
		get_viewport().set_input_as_handled()
