class_name SettingsPanel
extends PanelContainer
## Settings as HellOS's Control Panel: a sidebar (Gameplay, Video, Audio, Controls, Accessibility)
## beside one form page at a time (each its own HR form: "Form HR-27b").
## Every change applies right away and is saved (GameSettings, AudioDirector buses, Keybinds);
## main.gd notices GameSettings.revision and applies the rest to the running match.

signal changed
signal closed

enum Tab { GAMEPLAY, VIDEO, AUDIO, CONTROLS, ACCESS }
const TABS := [["Gameplay", "tab_gameplay"], ["Video", "tab_video"], ["Audio", "tab_audio"],
	["Controls", "tab_controls"], ["Accessibility", "tab_access"]]
const LABEL_W := 230.0
const PAGE := Vector2(940, 640)
## Fallback icons for tabs whose HellOS art is missing.
const TAB_FALLBACK := {"tab_audio": "bell", "tab_controls": "app_handbook", "tab_access": "uptime"}

var tab := Tab.GAMEPLAY
var _tabs: Array[Button] = []
var _pages: Array[Control] = []
var _sub: Label
var _crumb: Label
var _page_title: Label
## Video detail rows, refreshed when a preset is picked: name -> Callable(refresh)
var _refreshers: Array[Callable] = []
var _preset_row: HBoxContainer
## Controls: the key button waiting for a key ([action, slot, button]), and its rows.
var _listening: Array = []
var _key_buttons: Dictionary = {}  # [action, slot] -> Button
var _conflict_labels: Dictionary = {}  # action -> its title Label (red when double-booked)
var _conflict_head: Label


func _ready() -> void:
	add_theme_stylebox_override("panel", UiTheme.raised(0, 20))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 0)
	add_child(row)
	# The sidebar.
	var side := PanelContainer.new()
	var side_sb := UiTheme.flat(UiTheme.SURFACE, Color(0, 0, 0, 0), 0, 20, Vector4(16, 24, 16, 20))
	side_sb.corner_radius_top_right = 0
	side_sb.corner_radius_bottom_right = 0
	side.add_theme_stylebox_override("panel", side_sb)
	side.custom_minimum_size = Vector2(250, 0)
	row.add_child(side)
	var bar := VBoxContainer.new()
	bar.add_theme_constant_override("separation", 4)
	side.add_child(bar)
	var app := HBoxContainer.new()
	app.add_theme_constant_override("separation", 10)
	bar.add_child(app)
	var app_icon := TextureRect.new()
	app_icon.texture = UiTheme.hellos("app_settings")
	app_icon.custom_minimum_size = Vector2(34, 34)
	app_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	app_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	app.add_child(app_icon)
	var title := Label.new()
	title.theme_type_variation = "Heading"
	title.text = "Control Panel"
	title.add_theme_font_size_override("font_size", 22)
	app.add_child(title)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 14)
	bar.add_child(gap)
	var group := ButtonGroup.new()
	for i in TABS.size():
		var b := Button.new()
		b.text = TABS[i][0]
		var tex := UiTheme.hellos(TABS[i][1])
		if not tex:
			tex = UiTheme.hellos(String(TAB_FALLBACK.get(TABS[i][1], "app_settings")))
		b.icon = tex
		b.expand_icon = true
		b.add_theme_constant_override("icon_max_width", 24)
		b.add_theme_constant_override("h_separation", 12)
		b.add_theme_font_size_override("font_size", 17)
		b.theme_type_variation = "NavButton"
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.toggle_mode = true
		b.button_group = group
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(0, 44)
		b.pressed.connect(show_tab.bind(i))
		bar.add_child(b)
		_tabs.append(b)
	var fill := Control.new()
	fill.size_flags_vertical = Control.SIZE_EXPAND_FILL
	bar.add_child(fill)
	var ver := Label.new()
	ver.theme_type_variation = "TextMuted"
	ver.text = "HellOS 6.66 (build 666)\nLicensed to Branch 666"
	ver.add_theme_font_size_override("font_size", 12)
	bar.add_child(ver)
	var line := ColorRect.new()
	line.color = UiTheme.LINE
	line.custom_minimum_size = Vector2(1, 0)
	row.add_child(line)

	# The page: breadcrumb, form number, the rows, Done.
	var pad := MarginContainer.new()
	for side_name in ["left", "right"]:
		pad.add_theme_constant_override("margin_" + side_name, 30)
	pad.add_theme_constant_override("margin_top", 24)
	pad.add_theme_constant_override("margin_bottom", 22)
	row.add_child(pad)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	pad.add_child(vb)
	_crumb = Label.new()
	_crumb.theme_type_variation = "Caption"
	vb.add_child(_crumb)
	_page_title = Label.new()
	_page_title.theme_type_variation = "Title"
	_page_title.add_theme_font_size_override("font_size", 32)
	vb.add_child(_page_title)
	_sub = Label.new()
	_sub.theme_type_variation = "TextMuted"
	_sub.add_theme_font_size_override("font_size", 15)
	vb.add_child(_sub)
	var well := PanelContainer.new()
	well.add_theme_stylebox_override("panel", UiTheme.flat(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 0, Vector4(0, 6, 4, 6)))
	vb.add_child(well)
	well.custom_minimum_size = PAGE
	for i in TABS.size():
		var scroll := ScrollContainer.new()
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		well.add_child(scroll)
		var page := VBoxContainer.new()
		page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		page.add_theme_constant_override("separation", 12)
		scroll.add_child(page)
		_pages.append(scroll)
	_build_gameplay(_pages[Tab.GAMEPLAY].get_child(0))
	_build_video(_pages[Tab.VIDEO].get_child(0))
	_build_audio(_pages[Tab.AUDIO].get_child(0))
	_build_controls(_pages[Tab.CONTROLS].get_child(0))
	_build_access(_pages[Tab.ACCESS].get_child(0))

	var foot := HBoxContainer.new()
	foot.alignment = BoxContainer.ALIGNMENT_END
	foot.add_theme_constant_override("separation", 16)
	vb.add_child(foot)
	var saved := Label.new()
	saved.theme_type_variation = "TextMuted"
	saved.text = "Changes are saved as you go. HR keeps a copy."
	saved.add_theme_font_size_override("font_size", 14)
	saved.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(saved)
	var back := Button.new()
	back.text = "Done"
	back.theme_type_variation = "PrimaryButton"
	back.custom_minimum_size = Vector2(180, 52)
	back.pressed.connect(func() -> void:
		_stop_listening()
		closed.emit())
	foot.add_child(back)
	show_tab(tab)


func show_tab(i: int) -> void:
	tab = clampi(i, 0, TABS.size() - 1) as Tab
	_stop_listening()
	for j in _pages.size():
		_pages[j].visible = j == tab
		_tabs[j].set_pressed_no_signal(j == tab)
	_sub.text = ["Form HR-27b: Workplace Preferences", "Form IT-404: Display Requisition",
		"Form AV-13: Noise Complaint", "Form KB-101: Keyboard Allocation",
		"Form EQ-1: Reasonable Accommodations"][tab]
	_page_title.text = String(TABS[tab][0])
	_crumb.text = "HELLOS  ›  CONTROL PANEL  ›  " + String(TABS[tab][0]).to_upper()


# --- Pages ------------------------------------------------------------------------

func _build_gameplay(page: VBoxContainer) -> void:
	var g := _grid(page, "Camera")
	_slider(g, "Pan speed", 0.25, 3.0, 0.05, GameSettings.pan_speed, _pct, func(v: float) -> void:
		GameSettings.pan_speed = v
		_commit())
	_slider(g, "Rotate speed", 0.25, 3.0, 0.05, GameSettings.rotate_speed, _pct, func(v: float) -> void:
		GameSettings.rotate_speed = v
		_commit())
	_check(g, "Edge panning", GameSettings.edge_pan, func(on: bool) -> void:
		GameSettings.edge_pan = on
		_commit(), "Move the camera by pushing the mouse against the screen edge.")
	_check(g, "Invert zoom wheel", GameSettings.invert_zoom, func(on: bool) -> void:
		GameSettings.invert_zoom = on
		_commit())
	g = _grid(page, "Interface")
	_slider(g, "Tooltip delay", 0.0, 1.5, 0.05, GameSettings.tooltip_delay, func(v: float) -> String: return "%.2f s" % v,
		func(v: float) -> void:
			GameSettings.tooltip_delay = v
			_commit())
	Subtitles.load_settings()
	_check(g, "Subtitles", Subtitles.enabled, Subtitles.set_enabled, "Head Office's lines, written out.")
	_check(g, "\"What now?\" advisor", GameSettings.advisor, func(on: bool) -> void:
		GameSettings.advisor = on
		_commit(), "The memo under the Boss bar that suggests your next move.")
	g = _grid(page, "Time and files")
	var autos: Array = []
	for m: int in GameSettings.AUTOSAVE_CHOICES:
		autos.append([m, "Off" if m == 0 else "%d min" % m])
	_choice(g, "Autosave", autos, func() -> Variant: return GameSettings.autosave_minutes, func(v: Variant) -> void:
		GameSettings.autosave_minutes = int(v)
		_commit())
	_check(g, "Pause when the window loses focus", GameSettings.pause_on_focus_loss, func(on: bool) -> void:
		GameSettings.pause_on_focus_loss = on
		_commit(), "Single player: the coffee break opens by itself.")


func _build_video(page: VBoxContainer) -> void:
	var g := _grid(page, "Display")
	_choice(g, "Window", GameSettings.WINDOW_MODES, func() -> Variant: return GameSettings.window_mode, func(v: Variant) -> void:
		GameSettings.window_mode = String(v)
		_commit())
	var res: Array = []
	for r: Vector2i in GameSettings.RESOLUTIONS:
		res.append([r, "Automatic" if r.x <= 0 else "%d × %d" % [r.x, r.y]])
	_stepper(g, "Window size", res, func() -> Variant: return GameSettings.resolution, func(v: Variant) -> void:
		GameSettings.resolution = v
		_commit())
	_check(g, "VSync", GameSettings.vsync, func(on: bool) -> void:
		GameSettings.vsync = on
		_commit())
	var caps: Array = []
	for c: int in GameSettings.FPS_CAPS:
		caps.append([c, "Unlimited" if c == 0 else "%d fps" % c])
	_stepper(g, "Frame rate cap", caps, func() -> Variant: return GameSettings.fps_cap, func(v: Variant) -> void:
		GameSettings.fps_cap = int(v)
		_commit())
	var ui := _slider(g, "UI scale", 0.75, 1.25, 0.05, GameSettings.ui_scale, _pct, Callable())
	# The layout follows the slider only on release (rescaling under the pointer is unpleasant).
	(ui as HSlider).drag_ended.connect(func(_c: bool) -> void:
		GameSettings.ui_scale = (ui as HSlider).value
		_commit())
	g = _grid(page, "Quality")
	_preset_row = _choice(g, "Preset", GameSettings.PRESET_TITLES, func() -> Variant: return GameSettings.quality,
		func(v: Variant) -> void:
			GameSettings.set_quality(String(v))
			for r in _refreshers:
				r.call()
			_commit())
	_refreshers.append(_check(g, "Shadows", GameSettings.shadows, func(on: bool) -> void:
		GameSettings.shadows = on
		_custom()))
	_refreshers.append(_slider_r(g, "Particles", 0.25, 1.0, 0.05, func() -> float: return GameSettings.particles, _pct,
		func(v: float) -> void:
			GameSettings.particles = v
			_custom()))
	_refreshers.append(_check(g, "Ink outlines", GameSettings.outlines, func(on: bool) -> void:
		GameSettings.outlines = on
		_custom(), "The inked edge on furniture and landmarks."))
	_refreshers.append(_choice_r(g, "Anti-aliasing", [[0, "Off"], [2, "2x"], [4, "4x"]], func() -> Variant: return GameSettings.msaa,
		func(v: Variant) -> void:
			GameSettings.msaa = int(v)
			_custom()))
	_refreshers.append(_slider_r(g, "Render scale", 0.5, 1.0, 0.05, func() -> float: return GameSettings.render_scale, _pct,
		func(v: float) -> void:
			GameSettings.render_scale = v
			_custom()))


## A detail changed by hand: the preset becomes Custom.
func _custom() -> void:
	GameSettings.quality = "custom"
	_sync_choice(_preset_row, "custom")
	_commit()


func _build_audio(page: VBoxContainer) -> void:
	var g := _grid(page, "Mixing desk")
	_slider(g, "Master volume", 0.0, 1.0, 0.05, GameSettings.master_volume, _pct, func(v: float) -> void:
		GameSettings.master_volume = v
		_commit())
	# Per-bus mixer (AudioDirector buses; saved in user://audio.cfg).
	for bus in [["Music", "Music"], ["Effects", "SFX"], ["Ambience", "Ambience"], ["Narrator", "Voice"],
			["Interface", "UI"]]:
		var bus_name: String = bus[1]
		_slider(g, bus[0], 0.0, 1.0, 0.05, AudioDirector.get_volume(bus_name), _pct, func(v: float) -> void:
			AudioDirector.set_volume(bus_name, v)
			AudioDirector.save_settings())
	# POLISH: how much Head Office talks (Narrator.chatter; user://narrator.cfg).
	_choice(g, "Head Office chatter", Narrator.CHATTER_TITLES, func() -> Variant: return Narrator.get_chatter(),
		func(v: Variant) -> void: Narrator.set_chatter(int(v) as Narrator.Chatter))
	_note(page, "The narrator is Head Office. Turning it off will be noted on your record.")


func _build_controls(page: VBoxContainer) -> void:
	Keybinds.ensure()
	_conflict_head = Label.new()
	_conflict_head.theme_type_variation = "Bold"
	_conflict_head.add_theme_color_override("font_color", UiTheme.BAD)
	_conflict_head.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_conflict_head.custom_minimum_size = Vector2(900, 0)
	page.add_child(_conflict_head)
	# Two columns of key groups: the camera and the interface left, tools, time and files right.
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 40)
	page.add_child(cols)
	var sides: Array[VBoxContainer] = []
	for i in 2:
		var side := VBoxContainer.new()
		side.add_theme_constant_override("separation", 10)
		cols.add_child(side)
		sides.append(side)
	var group := ""
	var g: GridContainer = null
	for a: Array in Keybinds.ACTIONS:
		if a[2] != group:
			group = a[2]
			g = _grid(sides[0 if group in ["Camera", "Interface"] else 1], group, 3)
		var action: StringName = a[0]
		var l := Label.new()
		l.theme_type_variation = "Bold"
		l.add_theme_font_size_override("font_size", 16)
		l.text = a[1]
		l.custom_minimum_size = Vector2(200, 0)
		l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		g.add_child(l)
		_conflict_labels[action] = l
		for slot in 2:
			var b := Button.new()
			b.custom_minimum_size = Vector2(104, 38)
			b.focus_mode = Control.FOCUS_NONE
			b.add_theme_font_override("font", UiTheme.font("mono"))
			b.add_theme_font_size_override("font_size", 15)
			b.pressed.connect(_listen.bind(action, slot, b))
			b.tooltip_text = "Primary key" if slot == 0 else "Alternate key"
			g.add_child(b)
			_key_buttons[[action, slot]] = b
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 14)
	page.add_child(hb)
	var reset := Button.new()
	reset.text = "Reset to defaults"
	reset.theme_type_variation = "GhostButton"
	reset.custom_minimum_size = Vector2(200, 46)
	reset.focus_mode = Control.FOCUS_NONE
	reset.pressed.connect(func() -> void:
		Keybinds.reset()
		_refresh_keys())
	hb.add_child(reset)
	_note(hb, "Click a key, then press the new one. Esc cancels, Backspace clears. Esc itself always opens the coffee break.")
	_refresh_keys()


func _build_access(page: VBoxContainer) -> void:
	var g := _grid(page, "Seeing")
	_check(g, "Colourblind-safe keeper colours", GameSettings.colorblind, func(on: bool) -> void:
		GameSettings.colorblind = on
		_commit(), "Orange, blue, yellow and pink keepers instead of red and green, on this computer. Walls and landmarks of a running match change next match.")
	_slider(g, "Text size", 1.0, 1.4, 0.05, GameSettings.text_scale, _pct, func(v: float) -> void:
		GameSettings.text_scale = v
		_commit())
	g = _grid(page, "Comfort")
	_check(g, "Reduce screen shake", GameSettings.reduce_shake, func(on: bool) -> void:
		GameSettings.reduce_shake = on
		_commit(), "Big hits (the Boss under attack, smites, broken doors) jolt the camera. Not any more.")
	_check(g, "Reduce flashes", GameSettings.reduce_flashes, func(on: bool) -> void:
		GameSettings.reduce_flashes = on
		_commit(), "Dimmer lightning, smites and spell bursts.")
	_note(page, "HR reminds you that reasonable accommodations are a legal requirement, even down here.")


# --- Key rebinding -------------------------------------------------------------------

func _listen(action: StringName, slot: int, b: Button) -> void:
	_stop_listening()
	_listening = [action, slot, b]
	b.text = "Press a key..."
	b.modulate = Color(1.0, 0.8, 0.6)


func _stop_listening() -> void:
	if _listening.is_empty():
		return
	(_listening[2] as Button).modulate = Color.WHITE
	_listening = []
	_refresh_keys()


func _input(event: InputEvent) -> void:
	if _listening.is_empty() or not visible:
		return
	if not (event is InputEventKey and event.pressed and not event.echo):
		if event is InputEventMouseButton and event.pressed:
			_stop_listening()
		return
	get_viewport().set_input_as_handled()
	# POLISH: a held key (show every tag) may be a modifier on its own, like Alt.
	if Keybinds.is_modifier((event as InputEventKey).physical_keycode) and _listening[0] != &"show_tags":
		return  # Shift on its own: wait for the key it goes with
	var k := Keybinds.code_of(event as InputEventKey) & (KEY_CODE_MASK if Keybinds.is_modifier((event as InputEventKey).physical_keycode) else ~0)
	var action: StringName = _listening[0]
	var slot: int = _listening[1]
	if k == KEY_ESCAPE:
		_stop_listening()
		return
	if k == KEY_BACKSPACE:
		k = KEY_NONE
	Keybinds.bind(action, slot, k)
	Keybinds.save_settings()
	MenuFx.sfx(self, "ui_click")
	_stop_listening()


func _refresh_keys() -> void:
	var clashes := Keybinds.all_conflicts()
	for key: Array in _key_buttons:
		var ks := Keybinds.keys(key[0])
		var b: Button = _key_buttons[key]
		var k: int = ks[key[1]] if key[1] < ks.size() else KEY_NONE
		b.text = Keybinds.key_name(k) if k != KEY_NONE else "—"
		var clash := clashes.has(k)
		b.modulate = Color(1.0, 0.62, 0.55) if clash else Color.WHITE
		var others: Array[String] = []
		for o: StringName in clashes.get(k, []):
			if o != key[0]:
				others.append(Keybinds.title(o))
		b.tooltip_text = ("Also: %s" % ", ".join(others)) if clash else ("Primary key" if key[1] == 0 else "Alternate key")
	for action: StringName in _conflict_labels:
		var bad := false
		for k in Keybinds.keys(action):
			bad = bad or clashes.has(k)
		(_conflict_labels[action] as Label).add_theme_color_override("font_color", UiTheme.BAD if bad else UiTheme.INK)
	var names: Array[String] = []
	for k: int in clashes:
		var titles: Array[String] = []
		for a: StringName in clashes[k]:
			titles.append(Keybinds.title(a))
		names.append("%s (%s)" % [Keybinds.key_name(k), " and ".join(titles)])
	_conflict_head.text = "" if clashes.is_empty() else "Double-booked: %s. Only one of them will answer." % "; ".join(names)
	_conflict_head.visible = not clashes.is_empty()


# --- Rows -----------------------------------------------------------------------------

func _grid(page: Control, heading: String, columns := 3) -> GridContainer:
	if page.get_child_count() > 0:
		var gap := Control.new()
		gap.custom_minimum_size = Vector2(0, 6)
		page.add_child(gap)
	var h := Label.new()
	h.theme_type_variation = "Caption"
	h.text = heading.to_upper()
	h.add_theme_font_size_override("font_size", 12)
	h.add_theme_color_override("font_color", UiTheme.LAVA_HI)
	page.add_child(h)
	var rule := ColorRect.new()
	rule.color = UiTheme.LINE
	rule.custom_minimum_size = Vector2(0, 1)
	page.add_child(rule)
	var g := GridContainer.new()
	g.columns = columns
	g.add_theme_constant_override("h_separation", 16)
	g.add_theme_constant_override("v_separation", 10)
	page.add_child(g)
	return g


func _label(parent: Control, text: String, tip := "") -> void:
	var l := Label.new()
	l.theme_type_variation = "Bold"
	l.add_theme_font_size_override("font_size", 17)
	l.text = text
	l.custom_minimum_size = Vector2(LABEL_W, 0)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if tip != "":
		l.tooltip_text = tip
		l.mouse_filter = Control.MOUSE_FILTER_PASS
	parent.add_child(l)


func _note(parent: Control, text: String) -> void:
	var l := Label.new()
	l.theme_type_variation = "TextMuted"
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.custom_minimum_size = Vector2(400, 0)
	parent.add_child(l)


func _value_label(parent: Control) -> Label:
	var v := Label.new()
	v.theme_type_variation = "Small"
	v.add_theme_font_override("font", UiTheme.font("tnum"))
	v.custom_minimum_size = Vector2(80, 0)
	v.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	parent.add_child(v)
	return v


static func _pct(v: float) -> String:
	return "%d%%" % roundi(v * 100)


## A slider row; on_change (if valid) runs on every move. Returns the slider.
func _slider(parent: Control, text: String, lo: float, hi: float, step: float, value: float, fmt: Callable,
		on_change: Callable) -> HSlider:
	_label(parent, text)
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.value = value
	s.custom_minimum_size = Vector2(280, 30)
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	s.focus_mode = Control.FOCUS_NONE
	parent.add_child(s)
	var v := _value_label(parent)
	v.text = fmt.call(value)
	s.value_changed.connect(func(x: float) -> void:
		v.text = fmt.call(x)
		if on_change.is_valid():
			on_change.call(x))
	return s


## A slider whose value can be refreshed from outside (presets); returns the refresher.
func _slider_r(parent: Control, text: String, lo: float, hi: float, step: float, get_v: Callable, fmt: Callable,
		on_change: Callable) -> Callable:
	var s := _slider(parent, text, lo, hi, step, get_v.call(), fmt, Callable())
	var v: Label = parent.get_child(parent.get_child_count() - 1)
	var quiet := [false]
	s.value_changed.connect(func(x: float) -> void:
		if not quiet[0]:
			on_change.call(x))
	return func() -> void:
		quiet[0] = true
		s.value = get_v.call()
		v.text = fmt.call(s.value)
		quiet[0] = false


## A tick box row; returns a refresher that re-reads `on` through the action's setting.
func _check(parent: Control, text: String, on: bool, action: Callable, tip := "") -> Callable:
	_label(parent, text, tip)
	var c := CheckButton.new()
	c.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	c.button_pressed = on
	c.text = "On" if on else "Off"
	c.focus_mode = Control.FOCUS_NONE
	c.toggled.connect(func(v: bool) -> void:
		c.text = "On" if v else "Off"
		action.call(v))
	parent.add_child(c)
	var hint := Label.new()
	hint.theme_type_variation = "TextMuted"
	hint.add_theme_font_size_override("font_size", 13)
	hint.text = tip
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.custom_minimum_size = Vector2(250, 0)
	hint.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	parent.add_child(hint)
	return func() -> void:
		var want := _video_flag(text)
		c.set_pressed_no_signal(want)
		c.text = "On" if want else "Off"


## The current value of a Video tick box, for presets.
static func _video_flag(text: String) -> bool:
	match text:
		"Shadows":
			return GameSettings.shadows
		"Ink outlines":
			return GameSettings.outlines
	return false


## A row of toggle buttons (options: [[value, label], ...]); returns the button row.
func _choice(parent: Control, text: String, options: Array, get_v: Callable, on_pick: Callable) -> HBoxContainer:
	_label(parent, text)
	var seg := PanelContainer.new()
	seg.add_theme_stylebox_override("panel", UiTheme.flat(UiTheme.SURFACE, UiTheme.LINE, 1, 12, Vector4(4, 4, 4, 4)))
	seg.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	parent.add_child(seg)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 4)
	seg.add_child(hb)
	var group := ButtonGroup.new()
	for o: Array in options:
		var b := Button.new()
		b.text = String(o[1])
		b.toggle_mode = true
		b.button_group = group
		b.theme_type_variation = "Segment"
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(maxf(56.0, 10.0 * String(o[1]).length() + 24.0), 38)
		b.add_theme_font_size_override("font_size", 16)
		b.set_meta("value", o[0])
		var value: Variant = o[0]
		b.pressed.connect(func() -> void: on_pick.call(value))
		hb.add_child(b)
	_sync_choice(hb, get_v.call())
	parent.add_child(Control.new())
	return hb


func _choice_r(parent: Control, text: String, options: Array, get_v: Callable, on_pick: Callable) -> Callable:
	var hb := _choice(parent, text, options, get_v, on_pick)
	return func() -> void: _sync_choice(hb, get_v.call())


func _sync_choice(hb: HBoxContainer, v: Variant) -> void:
	for b: Button in hb.get_children():
		b.set_pressed_no_signal(str(b.get_meta("value")) == str(v))


## [<] value [>] for longer lists (window sizes, frame caps).
func _stepper(parent: Control, text: String, options: Array, get_v: Callable, on_pick: Callable) -> void:
	_label(parent, text)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 6)
	parent.add_child(hb)
	var shown := Label.new()
	shown.theme_type_variation = "Bold"
	shown.add_theme_font_size_override("font_size", 17)
	shown.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	shown.custom_minimum_size = Vector2(170, 0)
	shown.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var at := [0]
	for i in options.size():
		if str(options[i][0]) == str(get_v.call()):
			at[0] = i
	var show := func() -> void: shown.text = String(options[at[0]][1])
	for dir in [-1, 1]:
		var b := Button.new()
		b.text = "‹" if dir < 0 else "›"
		b.theme_type_variation = "IconButton"
		b.custom_minimum_size = Vector2(40, 40)
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(func() -> void:
			at[0] = posmod(at[0] + dir, options.size())
			show.call()
			on_pick.call(options[at[0]][0]))
		hb.add_child(b)
		if dir < 0:
			hb.add_child(shown)
	show.call()
	parent.add_child(Control.new())


func _commit() -> void:
	GameSettings.save_settings()
	GameSettings.apply(not get_viewport() is SubViewport)
	changed.emit()
