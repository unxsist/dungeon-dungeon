class_name MainMenu
extends UiRoot
## Title screen over a live attract-mode dungeon: logo, New Game, Orientation Day (the
## tutorial), Host LAN, Join LAN, Settings, Quit. New Game and Host LAN open a setup dialog (map
## size, keepers, AI rivals, seed, hero waves). Emits start(boot) with a boot dictionary for main.gd:
##   {"mode": "single", + MatchConfig keys} | {"mode": "tutorial"}
##   | {"mode": "host", "port": P, + MatchConfig keys} | {"mode": "join", "address": A, "port": P}

signal start(boot: Dictionary)

var _menu: VBoxContainer
var _dialogs: CenterContainer
var _settings: SettingsPanel
var _new_dialog: PanelContainer
var _host_dialog: PanelContainer
var _join_dialog: PanelContainer
var _address: LineEdit
var _seed_edit: LineEdit
var _summary: Label
var _bubble_panel: Control
## Settings being edited in the New Game / Host LAN dialogs (MatchConfig keys).
var _cfg := MatchConfig.defaults()
var _bubble: Label
var _mascot: TextureRect
var _t := 0.0
var _tail: Polygon2D

const QUIPS := [
	"Welcome to your new branch!\nPlease don't burn it down.",
	"Quarterly torment targets\nwon't meet themselves!",
	"Remember: unpaid interns\nare still interns.",
	"HR says morale is \"fine\".\nHR is a succubus.",
	"First day? Orientation Day\nis mandatory. And unpaid.",
]


func _ready() -> void:
	# Darken the edges of the live dungeon behind the menu.
	var shade := TextureRect.new()
	var grad := GradientTexture2D.new()
	grad.fill = GradientTexture2D.FILL_RADIAL
	grad.fill_from = Vector2(0.62, 0.45)
	grad.fill_to = Vector2(1.25, 1.1)
	var g := Gradient.new()
	g.set_color(0, Color(0.1, 0.02, 0.02, 0.05))
	g.set_color(1, Color(0.08, 0.01, 0.01, 0.92))
	grad.gradient = g
	shade.texture = grad
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(shade)
	var left := TextureRect.new()
	var lgrad := GradientTexture2D.new()
	var lg := Gradient.new()
	lg.set_color(0, Color(0.09, 0.02, 0.02, 0.7))
	lg.set_color(1, Color(0.09, 0.02, 0.02, 0.0))
	lg.add_point(0.55, Color(0.09, 0.02, 0.02, 0.55))
	lgrad.gradient = lg
	lgrad.width = 256
	lgrad.height = 4
	left.texture = lgrad
	left.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	left.stretch_mode = TextureRect.STRETCH_SCALE
	left.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	left.offset_right = 980
	left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(left)

	var logo := TextureRect.new()
	logo.texture = UiTheme.texture("res://assets/ui/logo.png")
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	logo.position = Vector2(70, 30)
	logo.size = Vector2(600, 392)
	logo.pivot_offset = logo.size * 0.5
	logo.rotation = -0.03
	logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(logo)

	_menu = VBoxContainer.new()
	_menu.position = Vector2(150, 420)
	_menu.add_theme_constant_override("separation", 12)
	add_child(_menu)
	_button("New Game", "heart", func() -> void: _open(_new_dialog))
	_button("Orientation Day", "", func() -> void: start.emit({"mode": "tutorial"}),
		UiTheme.texture("res://assets/ui/tutorial/orientation.png"), "Tutorial: your first day on the job")
	_button("Host LAN", "staff", func() -> void: _open(_host_dialog))
	_button("Join LAN", "exit", func() -> void: _open(_join_dialog))
	_button("Settings", "craft", func() -> void: _open(_settings))
	_button("Quit", "warning", func() -> void: get_tree().quit())

	var foot := Label.new()
	foot.text = "Franchise licence #666  ·  Milestone 1 build  ·  Not affiliated with Heaven, LLC"
	foot.theme_type_variation = "Caption"
	foot.add_theme_font_size_override("font_size", 16)
	foot.add_theme_color_override("font_color", Color(UiTheme.CREAM, 0.7))
	foot.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	foot.position = Vector2(40, -44)
	add_child(foot)

	# The branch manager waves from the right, with a speech bubble.
	_mascot = TextureRect.new()
	_mascot.texture = UiTheme.texture("res://assets/ui/mascot.png")
	_mascot.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_mascot.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_mascot.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_mascot.offset_left = -560
	_mascot.offset_top = -700
	_mascot.offset_right = -90
	_mascot.offset_bottom = -20
	_mascot.pivot_offset = Vector2(235, 680)
	_mascot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_mascot)
	var bubble := PanelContainer.new()
	var bsb := UiTheme.flat(Color("fffaf0"), UiTheme.INK, 4, 26, Vector4(26, 16, 26, 18))
	bsb.shadow_color = Color(0, 0, 0, 0.35)
	bsb.shadow_size = 6
	bsb.shadow_offset = Vector2(3, 5)
	bubble.add_theme_stylebox_override("panel", bsb)
	bubble.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	bubble.offset_left = -900
	bubble.offset_right = -440
	bubble.offset_top = -830
	bubble.offset_bottom = -720
	bubble.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bubble)
	_bubble_panel = bubble
	_bubble = Label.new()
	_bubble.theme_type_variation = "Bold"
	_bubble.add_theme_font_size_override("font_size", 23)
	_bubble.text = QUIPS[randi() % QUIPS.size()]
	bubble.add_child(_bubble)
	var tail := Polygon2D.new()
	tail.polygon = PackedVector2Array([Vector2(0, 0), Vector2(40, 0), Vector2(70, 44)])
	tail.color = Color("fffaf0")
	tail.set_meta("bubble", bubble)
	_tail = tail
	var tail_line := Line2D.new()
	tail_line.points = PackedVector2Array([Vector2(0, 2), Vector2(70, 44), Vector2(40, 2)])
	tail_line.width = 4
	tail_line.default_color = UiTheme.INK
	tail.add_child(tail_line)
	bubble.add_child(tail)

	_dialogs = CenterContainer.new()
	_dialogs.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dialogs.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_dialogs)
	_settings = SettingsPanel.new()
	_settings.closed.connect(_close_dialogs)
	_dialogs.add_child(_settings)
	_cfg = MatchConfig.normalized(GameSettings.last_match)
	_cfg["seed"] = -1
	_new_dialog = _build_new_game()
	_host_dialog = _build_host()
	_join_dialog = _build_join()
	_close_dialogs()


func _button(text: String, icon_name: String, action: Callable, tex: Texture2D = null, caption := "") -> void:
	var b := Button.new()
	b.text = text
	b.icon = tex if tex else UiTheme.icon(icon_name)
	b.expand_icon = true
	b.add_theme_constant_override("icon_max_width", 46)
	b.theme_type_variation = "BigButton"
	b.add_theme_font_size_override("font_size", 34)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size = Vector2(440, 84)
	b.pressed.connect(action)
	if caption != "":
		# A small sticker in the corner says what it is.
		var tag := Label.new()
		tag.text = caption
		tag.theme_type_variation = "Small"
		tag.add_theme_font_override("font", UiTheme.font(700))
		tag.add_theme_font_size_override("font_size", 14)
		tag.add_theme_color_override("font_color", UiTheme.DEEP_RED)
		tag.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
		tag.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		tag.grow_vertical = Control.GROW_DIRECTION_BEGIN
		tag.offset_right = -22
		tag.offset_bottom = -6
		tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(tag)
	b.mouse_entered.connect(func() -> void:
		b.create_tween().tween_property(b, "position:x", 14.0, 0.12))
	b.mouse_exited.connect(func() -> void:
		b.create_tween().tween_property(b, "position:x", 0.0, 0.12))
	_menu.add_child(b)


func _dialog(title_text: String, sub_text: String) -> Array:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UiTheme.paper_panel(34))
	p.custom_minimum_size = Vector2(560, 0)
	_dialogs.add_child(p)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 16)
	p.add_child(vb)
	var t := Label.new()
	t.theme_type_variation = "Title"
	t.text = title_text
	t.add_theme_font_size_override("font_size", 38)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(t)
	var s := Label.new()
	s.theme_type_variation = "Small"
	s.text = sub_text
	s.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	s.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(s)
	return [p, vb]


func _row_buttons(vb: VBoxContainer, ok_text: String, ok: Callable) -> void:
	var hb := HBoxContainer.new()
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	hb.add_theme_constant_override("separation", 16)
	vb.add_child(hb)
	var cancel := Button.new()
	cancel.text = "Cancel"
	cancel.custom_minimum_size = Vector2(180, 64)
	cancel.pressed.connect(_close_dialogs)
	hb.add_child(cancel)
	var go := Button.new()
	go.text = ok_text
	go.theme_type_variation = "BigButton"
	go.custom_minimum_size = Vector2(240, 64)
	go.pressed.connect(ok)
	hb.add_child(go)


func _build_new_game() -> PanelContainer:
	var d := _dialog("New Branch", "Head office needs a few details before your grand opening.")
	var vb: VBoxContainer = d[1]
	var grid := _setup_grid(vb)
	_choice_row(grid, "Site", "size", [["small", "Small"], ["medium", "Medium"], ["large", "Large"]])
	_choice_row(grid, "Keepers", "keepers", [[2, "2"], [3, "3"], [4, "4"]], "you + AI rivals")
	_choice_row(grid, "Rivals", "ai", [["easy", "Easy"], ["normal", "Normal"], ["hard", "Hard"]])
	_audits_row(grid)
	_explore_rows(grid)
	var label := _row_label(grid, "Seed")
	label.tooltip_text = "Same seed, same map. Leave empty for a fresh one."
	_seed_edit = LineEdit.new()
	_seed_edit.placeholder_text = "random"
	_seed_edit.add_theme_color_override("font_placeholder_color", Color(UiTheme.INK, 0.4))
	_seed_edit.custom_minimum_size = Vector2(250, 52)
	_seed_edit.max_length = 9
	_seed_edit.text_changed.connect(func(t: String) -> void:
		var digits := ""
		for ch in t:
			if ch >= "0" and ch <= "9":
				digits += ch
		if digits != t:
			_seed_edit.text = digits
			_seed_edit.caret_column = digits.length())
	_seed_edit.text_submitted.connect(func(_t: String) -> void: _start_single())
	grid.add_child(_seed_edit)
	_summary = Label.new()
	_summary.theme_type_variation = "Small"
	_summary.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_summary.custom_minimum_size = Vector2(440, 0)
	_summary.add_theme_color_override("font_color", UiTheme.MUTED)
	vb.add_child(_summary)
	_update_summary()
	_row_buttons(vb, "Open branch", _start_single)
	return d[0]


const RIVAL_NOTES := {
	"easy": "takes its time and attacks late",
	"normal": "builds steadily and attacks after about ten minutes",
	"hard": "reacts fast, builds big and attacks early",
}


func _update_summary() -> void:
	if not _summary:
		return
	var rivals := int(_cfg["keepers"]) - 1
	_summary.text = "%s site, %d rival branch%s. The AI %s.%s" % [MatchConfig.SIZE_TITLES.get(_cfg["size"], "Medium"),
		rivals, "" if rivals == 1 else "es", RIVAL_NOTES.get(_cfg["ai"], ""),
		" Heaven audits everyone every few minutes." if _cfg["heroes"] else " No heavenly audits."]


func _start_single() -> void:
	var cfg := _cfg.duplicate()
	cfg["seed"] = int(_seed_edit.text) if _seed_edit.text.is_valid_int() else -1
	_remember(cfg)
	cfg["mode"] = "single"
	start.emit(cfg)


func _remember(cfg: Dictionary) -> void:
	var keep := cfg.duplicate()
	keep.erase("seed")
	GameSettings.last_match = keep
	GameSettings.save_settings()


func _setup_grid(vb: VBoxContainer) -> GridContainer:
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 18)
	grid.add_theme_constant_override("v_separation", 12)
	grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	vb.add_child(grid)
	return grid


func _row_label(grid: GridContainer, text: String) -> Label:
	var l := Label.new()
	l.theme_type_variation = "Title"
	l.add_theme_font_size_override("font_size", 24)
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	l.custom_minimum_size = Vector2(120, 0)
	l.mouse_filter = Control.MOUSE_FILTER_PASS
	grid.add_child(l)
	return l


## A row of toggle buttons that sets _cfg[key]; an optional caption follows the buttons.
func _choice_row(grid: GridContainer, title: String, key: String, options: Array, caption := "") -> void:
	_row_label(grid, title)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 8)
	grid.add_child(hb)
	var group := ButtonGroup.new()
	for o: Array in options:
		var b := Button.new()
		b.text = String(str(o[1]))
		b.toggle_mode = true
		b.button_group = group
		b.focus_mode = Control.FOCUS_NONE
		b.button_pressed = str(_cfg.get(key)) == str(o[0])
		b.custom_minimum_size = Vector2(118 if String(str(o[1])).length() > 2 else 64, 54)
		var value: Variant = o[0]
		b.set_meta("key", key)
		b.set_meta("value", value)
		b.pressed.connect(func() -> void:
			_cfg[key] = value
			_update_summary())
		hb.add_child(b)
	if caption != "":
		var c := Label.new()
		c.theme_type_variation = "Small"
		c.text = caption
		c.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		hb.add_child(c)


func _audits_row(grid: GridContainer) -> void:
	_row_label(grid, "Audits")
	var cb := CheckButton.new()
	cb.text = "Heavenly hero waves"
	cb.button_pressed = bool(_cfg.get("heroes", true))
	cb.focus_mode = Control.FOCUS_NONE
	cb.set_meta("key", "heroes")
	cb.toggled.connect(func(on: bool) -> void:
		_cfg["heroes"] = on
		_update_summary())
	grid.add_child(cb)


## --- Explore: fog of war and corporate events (MatchConfig "fog", "events").
func _explore_rows(grid: GridContainer) -> void:
	for row: Array in [["Fog", "fog", "Uncharted dungeon (fog of war)"], ["Events", "events", "Corporate events (fire drills, parties...)"]]:
		_row_label(grid, row[0])
		var cb := CheckButton.new()
		cb.text = row[2]
		cb.button_pressed = bool(_cfg.get(row[1], true))
		cb.focus_mode = Control.FOCUS_NONE
		cb.set_meta("key", row[1])
		var key: String = row[1]
		cb.toggled.connect(func(on: bool) -> void:
			_cfg[key] = on
			_update_summary())
		grid.add_child(cb)


func _build_host() -> PanelContainer:
	var d := _dialog("Host a LAN game", "Open a branch for colleagues on your network (port %d). The AI minds empty desks until they arrive." % EnetLinks.DEFAULT_PORT)
	var vb: VBoxContainer = d[1]
	var grid := _setup_grid(vb)
	_choice_row(grid, "Keepers", "keepers", [[2, "2"], [3, "3"], [4, "4"]])
	_choice_row(grid, "Site", "size", [["small", "Small"], ["medium", "Medium"], ["large", "Large"]])
	_choice_row(grid, "AI", "ai", [["easy", "Easy"], ["normal", "Normal"], ["hard", "Hard"]])
	_audits_row(grid)
	_explore_rows(grid)
	_row_buttons(vb, "Open branch", func() -> void:
		var cfg := _cfg.duplicate()
		cfg["seed"] = -1
		_remember(cfg)
		cfg["mode"] = "host"
		cfg["port"] = EnetLinks.DEFAULT_PORT
		start.emit(cfg))
	return d[0]


func _build_join() -> PanelContainer:
	var d := _dialog("Join a LAN game", "Enter the host's address. Bring your own stapler.")
	var vb: VBoxContainer = d[1]
	_address = LineEdit.new()
	_address.text = "127.0.0.1"
	_address.placeholder_text = "192.168.1.20"
	_address.custom_minimum_size = Vector2(0, 56)
	_address.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_address.text_submitted.connect(func(_t: String) -> void: _join())
	vb.add_child(_address)
	_row_buttons(vb, "Connect", _join)
	return d[0]


func _join() -> void:
	var addr := _address.text.strip_edges()
	if addr == "":
		return
	var port := EnetLinks.DEFAULT_PORT
	if ":" in addr:
		port = int(addr.get_slice(":", 1))
		addr = addr.get_slice(":", 0)
	start.emit({"mode": "join", "address": addr, "port": port})


func _open(dialog: Control) -> void:
	_close_dialogs()
	_menu.visible = false
	_bubble_panel.visible = false
	dialog.visible = true
	if dialog == _join_dialog:
		_address.grab_focus()
	_sync_choices(dialog)
	_update_summary()


## Both setup dialogs edit the same settings: refresh their toggles when one opens.
func _sync_choices(dialog: Control) -> void:
	for b: Button in dialog.find_children("*", "Button", true, false):
		if not b.has_meta("key"):
			continue
		var v: Variant = _cfg.get(b.get_meta("key"))
		if b is CheckButton:
			b.set_pressed_no_signal(bool(v))
		else:
			b.set_pressed_no_signal(str(v) == str(b.get_meta("value")))


func _close_dialogs() -> void:
	for d in _dialogs.get_children():
		(d as Control).visible = false
	if _menu:
		_menu.visible = true
		_bubble_panel.visible = true


func open_settings() -> void:
	_open(_settings)


func _process(delta: float) -> void:
	_t += delta
	_mascot.rotation = sin(_t * 1.6) * 0.025
	var bubble: Control = _tail.get_meta("bubble")
	_tail.position = Vector2(bubble.size.x - 150, bubble.size.y - 4)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.physical_keycode == KEY_ESCAPE:
		_close_dialogs()
		get_viewport().set_input_as_handled()
