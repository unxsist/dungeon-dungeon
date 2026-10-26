class_name MainMenu
extends UiRoot
## Title screen over a live attract-mode dungeon: logo, New Game, Host LAN, Join LAN,
## Settings, Quit. Emits start(boot) with a boot dictionary for main.gd:
##   {"mode": "single"} | {"mode": "host", "players": N, "port": P} | {"mode": "join", "address": A, "port": P}

signal start(boot: Dictionary)

var _menu: VBoxContainer
var _dialogs: CenterContainer
var _settings: SettingsPanel
var _host_dialog: PanelContainer
var _join_dialog: PanelContainer
var _address: LineEdit
var _players := 2
var _bubble: Label
var _mascot: TextureRect
var _t := 0.0
var _tail: Polygon2D

const QUIPS := [
	"Welcome to your new branch!\nPlease don't burn it down.",
	"Quarterly torment targets\nwon't meet themselves!",
	"Remember: unpaid interns\nare still interns.",
	"HR says morale is \"fine\".\nHR is a succubus.",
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
	_menu.position = Vector2(150, 430)
	_menu.add_theme_constant_override("separation", 14)
	add_child(_menu)
	_button("New Game", "heart", func() -> void: start.emit({"mode": "single"}))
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
	_host_dialog = _build_host()
	_join_dialog = _build_join()
	_close_dialogs()


func _button(text: String, icon_name: String, action: Callable) -> void:
	var b := Button.new()
	b.text = text
	b.icon = UiTheme.icon(icon_name)
	b.expand_icon = true
	b.add_theme_constant_override("icon_max_width", 46)
	b.theme_type_variation = "BigButton"
	b.add_theme_font_size_override("font_size", 34)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size = Vector2(440, 84)
	b.pressed.connect(action)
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


func _build_host() -> PanelContainer:
	var d := _dialog("Host a LAN game", "Open a branch for colleagues on your network (port %d)." % EnetLinks.DEFAULT_PORT)
	var vb: VBoxContainer = d[1]
	var hb := HBoxContainer.new()
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	hb.add_theme_constant_override("separation", 10)
	vb.add_child(hb)
	var l := Label.new()
	l.theme_type_variation = "Bold"
	l.text = "Keepers"
	hb.add_child(l)
	var group := ButtonGroup.new()
	for n in [2, 3, 4]:
		var b := Button.new()
		b.text = str(n)
		b.toggle_mode = true
		b.button_group = group
		b.button_pressed = n == _players
		b.custom_minimum_size = Vector2(70, 60)
		b.pressed.connect(func() -> void: _players = n)
		hb.add_child(b)
	_row_buttons(vb, "Open branch", func() -> void:
		start.emit({"mode": "host", "players": _players, "port": EnetLinks.DEFAULT_PORT}))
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
	dialog.visible = true
	if dialog == _join_dialog:
		_address.grab_focus()


func _close_dialogs() -> void:
	for d in _dialogs.get_children():
		(d as Control).visible = false
	if _menu:
		_menu.visible = true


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
