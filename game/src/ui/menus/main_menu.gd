class_name MainMenu
extends UiRoot
## The front door, over a live attract-mode dungeon: office-party bunting, the logo dropping in,
## a swinging NOW HIRING sign and the branch manager with something to say. Entries:
## Continue (the newest save), Career (CampaignScreen, when the campaign is in this build),
## Skirmish (a match against AI rivals), Orientation Day (the tutorial), Multiplayer (LAN host /
## join; Steam later), then Load Game, Settings, Credits ("Employee Directory") and Quit.
## Emits start(boot) with a boot dictionary for main.gd, or load_slot(slot) for a save:
##   {"mode": "single", + MatchConfig keys} | {"mode": "tutorial"}
##   | {"mode": "host", "port": P, + MatchConfig keys} | {"mode": "join", "address": A, "port": P}
##   | a CampaignScreen mission boot (passed through as it is)

signal start(boot: Dictionary)
signal load_slot(slot: String)

const CAMPAIGN_SCREEN := "res://src/campaign/campaign_screen.gd"

var _menu: VBoxContainer
var _extras: HBoxContainer
var _dialogs: CenterContainer
var _settings: SettingsPanel
var _files: SaveLoadPanel
var _new_dialog: PanelContainer
var _host_dialog: PanelContainer
var _join_dialog: PanelContainer
var _multi_dialog: PanelContainer
var _career_dialog: PanelContainer
var _credits: CreditsRoll
var _campaign: Control
var _address: LineEdit
var _seed_edit: LineEdit
var _summary: Label
var _bubble_panel: Control
## Settings being edited in the New Game / Host LAN dialogs (MatchConfig keys).
var _cfg := MatchConfig.defaults()
var _bubble: Label
var _mascot: TextureRect
var _logo: TextureRect
var _sign: TextureRect
var _bunting: Control
var _polaroid: Control
var _t := 0.0
var _tail: Polygon2D
var _leaving := false
var _quip := 0
var _sign_kick := 0.0

const QUIPS := [
	"Welcome to your new branch!\nPlease don't burn it down.",
	"Quarterly torment targets\nwon't meet themselves!",
	"Remember: unpaid interns\nare still interns.",
	"HR says morale is \"fine\".\nHR is a succubus.",
	"First day? Orientation Day\nis mandatory. And unpaid.",
	"Synergy! Leverage! Brimstone!\nI love Mondays.",
	"The Boss is asleep.\nLet's keep it that way.",
	"Heaven sends auditors.\nWe send them home. In pieces.",
	"Free coffee in the Break Room!\n(The coffee is lava.)",
]
const SIGN_QUIPS := [
	"Applications are processed\nin the order they are lost.",
	"Benefits include: eternal\nemployment. Literally.",
	"We are an equal opportunity\ntormentor.",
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
	lg.set_color(0, Color(0.09, 0.02, 0.02, 0.75))
	lg.set_color(1, Color(0.09, 0.02, 0.02, 0.0))
	lg.add_point(0.55, Color(0.09, 0.02, 0.02, 0.6))
	lgrad.gradient = lg
	lgrad.width = 256
	lgrad.height = 4
	left.texture = lgrad
	left.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	left.stretch_mode = TextureRect.STRETCH_SCALE
	left.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	left.offset_right = 1000
	left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(left)

	# Office-party bunting: two strings sagging across the top.
	_bunting = Control.new()
	_bunting.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bunting.position = Vector2(0, -30)
	add_child(_bunting)
	for i in 2:
		var b := _art("res://assets/ui/menu/bunting.png", Vector2(380 + i * 760, -6 + i * 10), Vector2(820, 163))
		b.flip_h = i == 1
		b.pivot_offset = Vector2(410, 0)
		b.rotation = 0.02 if i == 0 else -0.015
		remove_child(b)
		_bunting.add_child(b)

	_logo = _art("res://assets/ui/logo.png", Vector2(60, 34), Vector2(560, 280))
	_logo.pivot_offset = _logo.size * 0.5

	_menu = VBoxContainer.new()
	_menu.position = Vector2(110, 340)
	_menu.add_theme_constant_override("separation", 10)
	add_child(_menu)
	var cont := _button("Continue", "menu_continue", _continue, "", "Continue")
	cont.visible = not SaveSlots.latest().is_empty()
	_button("Career", "menu_career", _open_career, "Climb the corporate ladder", "Career")
	_button("Skirmish", "menu_skirmish", func() -> void: _open(_new_dialog), "You vs. AI rival branches", "Skirmish")
	_button("Orientation Day", "", func() -> void: _go({"mode": "tutorial"}), "Tutorial: your first day on the job",
		"Tutorial", UiTheme.texture("res://assets/ui/tutorial/orientation.png"))
	_button("Multiplayer", "menu_multiplayer", func() -> void: _open(_multi_dialog), "LAN: you and colleagues", "Multiplayer")
	_extras = HBoxContainer.new()
	_extras.add_theme_constant_override("separation", 10)
	_menu.add_child(_extras)
	_small_button("Load", "menu_load", func() -> void: _open(_files), "Load")
	_small_button("Settings", "menu_settings", open_settings, "Settings")
	_small_button("Credits", "menu_credits", _open_credits, "Credits")
	_small_button("Quit", "menu_quit", func() -> void: get_tree().quit(), "Quit")
	_polaroid = _build_polaroid(cont)

	var foot := Label.new()
	foot.text = "Franchise licence #666  ·  Milestone 2 build  ·  Not affiliated with Heaven, LLC"
	foot.theme_type_variation = "Caption"
	foot.add_theme_font_size_override("font_size", 16)
	foot.add_theme_color_override("font_color", Color(UiTheme.CREAM, 0.7))
	foot.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	foot.position = Vector2(40, -44)
	add_child(foot)

	# NOW HIRING, hanging from a nail and swinging a little (click it).
	_sign = _art("res://assets/ui/menu/now_hiring.png", Vector2.ZERO, Vector2(400, 300))
	_sign.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_sign.offset_left = -1250
	_sign.offset_right = -900
	_sign.offset_top = 150
	_sign.offset_bottom = 480
	_sign.pivot_offset = Vector2(175, 10)
	_sign.mouse_filter = Control.MOUSE_FILTER_STOP
	_sign.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed:
			_sign_kick = 1.0
			_say(SIGN_QUIPS[randi() % SIGN_QUIPS.size()]))

	# The branch manager waves from the right, with a speech bubble (click him for more).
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
	_mascot.mouse_filter = Control.MOUSE_FILTER_STOP
	_mascot.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed:
			_quip = (_quip + 1) % QUIPS.size()
			_say(QUIPS[_quip]))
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
	_quip = randi() % QUIPS.size()
	_bubble.text = QUIPS[_quip]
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
	_files = SaveLoadPanel.new()
	_files.closed.connect(_close_dialogs)
	_files.load_slot.connect(func(slot: String) -> void:
		_leave(func() -> void: load_slot.emit(slot)))
	_dialogs.add_child(_files)
	_cfg = MatchConfig.normalized(GameSettings.last_match)
	_cfg["seed"] = -1
	_new_dialog = _build_new_game()
	_host_dialog = _build_host()
	_join_dialog = _build_join()
	_multi_dialog = _build_multiplayer()
	_career_dialog = _build_career_soon()
	_credits = CreditsRoll.new()
	_credits.visible = false
	_credits.closed.connect(_close_dialogs)
	add_child(_credits)
	_close_dialogs()

	if Session.has_meta("menu_notice"):
		_say("That didn't work:\n%s" % String(Session.get_meta("menu_notice")))
		Session.remove_meta("menu_notice")
	_intro()


func _art(path: String, at: Vector2, sz: Vector2) -> TextureRect:
	var r := TextureRect.new()
	r.texture = UiTheme.texture(path)
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.position = at
	r.size = sz
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(r)
	return r


## The opening: bunting slides down, the logo drops in with a bounce, the buttons follow.
func _intro() -> void:
	_bunting.position.y = -260
	_bunting.create_tween().tween_property(_bunting, "position:y", -30.0, 0.7).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var to_y := _logo.position.y
	_logo.position.y = -320
	_logo.rotation = -0.2
	var tw := _logo.create_tween().set_parallel(true)
	tw.tween_property(_logo, "position:y", to_y, 0.75).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT).set_delay(0.15)
	tw.tween_property(_logo, "rotation", -0.03, 0.9).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT).set_delay(0.15)
	_sign.rotation = 0.35
	_sign_kick = 1.2
	_mascot.modulate.a = 0.0
	_mascot.create_tween().tween_property(_mascot, "modulate:a", 1.0, 0.4).set_delay(0.4)
	(func() -> void: MenuFx.cascade(_menu)).call_deferred()


func _say(text: String) -> void:
	_bubble.text = text
	_bubble_panel.pivot_offset = _bubble_panel.size * Vector2(0.8, 1.0)
	_bubble_panel.scale = Vector2(0.85, 0.85)
	_bubble_panel.create_tween().tween_property(_bubble_panel, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	MenuFx.sfx(self, "ui_hover")


func _button(text: String, icon_name: String, action: Callable, caption := "", node_name := "", tex: Texture2D = null) -> Button:
	var b := Button.new()
	b.name = node_name if node_name != "" else text
	b.text = text
	b.icon = tex if tex else UiTheme.texture("res://assets/ui/menu/%s.png" % icon_name)
	b.expand_icon = true
	b.add_theme_constant_override("icon_max_width", 52)
	b.theme_type_variation = "BigButton"
	b.add_theme_font_size_override("font_size", 34)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size = Vector2(470, 82)
	b.pressed.connect(func() -> void:
		MenuFx.squash(b)
		action.call())
	if caption != "":
		# A small sticker in the corner says what it is.
		var tag := Label.new()
		tag.name = "Caption"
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
	_hover_nudge(b)
	_menu.add_child(b)
	return b


func _small_button(text: String, icon_name: String, action: Callable, node_name: String) -> Button:
	var b := Button.new()
	b.name = node_name
	b.text = text
	b.icon = UiTheme.texture("res://assets/ui/menu/%s.png" % icon_name)
	b.expand_icon = true
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
	b.add_theme_constant_override("icon_max_width", 44)
	b.add_theme_font_size_override("font_size", 17)
	b.custom_minimum_size = Vector2(110, 92)
	b.pressed.connect(func() -> void:
		MenuFx.squash(b)
		action.call())
	b.mouse_entered.connect(func() -> void:
		b.pivot_offset = b.size * 0.5
		b.create_tween().tween_property(b, "rotation", deg_to_rad(-3), 0.1))
	b.mouse_exited.connect(func() -> void: b.create_tween().tween_property(b, "rotation", 0.0, 0.12))
	_extras.add_child(b)
	return b


func _hover_nudge(b: Button) -> void:
	b.mouse_entered.connect(func() -> void:
		b.create_tween().tween_property(b, "position:x", 16.0, 0.12)
		if b.name == "Continue":
			_polaroid.visible = true)
	b.mouse_exited.connect(func() -> void:
		b.create_tween().tween_property(b, "position:x", 0.0, 0.12)
		if b.name == "Continue":
			_polaroid.visible = false)


## The newest save as a pinned photo next to Continue (shown on hover), and its caption.
func _build_polaroid(cont: Button) -> Control:
	var slot := SaveSlots.latest()
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UiTheme.flat(Color("fffaf0"), UiTheme.INK, 3, 4, Vector4(10, 10, 10, 26)))
	p.position = Vector2(610, 330)
	p.rotation = deg_to_rad(4)
	p.z_index = 5
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.visible = false
	add_child(p)
	if slot == "":
		return p
	var meta := SaveSlots.meta(slot)
	var vb := VBoxContainer.new()
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(vb)
	var img := TextureRect.new()
	img.texture = SaveSlots.thumbnail(slot)
	img.custom_minimum_size = Vector2(288, 162)
	img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	img.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if not img.texture:
		img.texture = UiTheme.texture("res://assets/ui/logo_small.png")
		img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	vb.add_child(img)
	var l := Label.new()
	l.theme_type_variation = "Bold"
	l.add_theme_font_size_override("font_size", 16)
	l.text = "%s · %s in office" % [String(meta.get("title", "")), SaveGame.time_text(int(meta.get("tick", 0)))]
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(l)
	var tag: Label = cont.get_node("Caption") if cont.has_node("Caption") else null
	if not tag:
		tag = Label.new()
		tag.name = "Caption"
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
		cont.add_child(tag)
	tag.text = "%s · %s" % [SaveSlots.title(slot), SaveSlots.date_text(int(meta.get("saved", 0)))]
	return p


func _continue() -> void:
	var slot := SaveSlots.latest()
	if slot == "":
		return
	var why := SaveGame.check(SaveSlots.read(slot))
	if why != "":
		_say("That file won't open:\n%s" % why)
		return
	MenuFx.sfx(self, "ui_punch_clock")
	_leave(func() -> void: load_slot.emit(slot))


## Leave the menu: fade it out, then go.
func _leave(go: Callable) -> void:
	if _leaving:
		return
	_leaving = true
	var tw := create_tween()
	tw.tween_property(self, "modulate:a", 0.0, 0.22)
	tw.tween_callback(go)


func _go(boot: Dictionary) -> void:
	_leave(func() -> void: start.emit(boot))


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


func _row_buttons(vb: VBoxContainer, ok_text: String, ok: Callable, back := Callable()) -> void:
	var hb := HBoxContainer.new()
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	hb.add_theme_constant_override("separation", 16)
	vb.add_child(hb)
	var cancel := Button.new()
	cancel.text = "Back" if back.is_valid() else "Cancel"
	cancel.custom_minimum_size = Vector2(180, 64)
	cancel.pressed.connect(back if back.is_valid() else _close_dialogs)
	hb.add_child(cancel)
	if ok_text == "":
		return
	var go := Button.new()
	go.text = ok_text
	go.theme_type_variation = "BigButton"
	go.custom_minimum_size = Vector2(240, 64)
	go.pressed.connect(ok)
	hb.add_child(go)


func _build_new_game() -> PanelContainer:
	var d := _dialog("Skirmish: New Branch", "Head office needs a few details before your grand opening.")
	var vb: VBoxContainer = d[1]
	var grid := _setup_grid(vb)
	_choice_row(grid, "Site", "size", [["small", "Small"], ["medium", "Medium"], ["large", "Large"]])
	_choice_row(grid, "Keepers", "keepers", [[2, "2"], [3, "3"], [4, "4"]], "you + AI rivals")
	_choice_row(grid, "Rivals", "ai", [["easy", "Easy"], ["normal", "Normal"], ["hard", "Hard"]])
	_audits_row(grid)
	_explore_rows(grid)
	var label := _row_label(grid, "Seed")
	label.tooltip_text = "Same seed, same map. Leave empty for a fresh one."
	var seed_row := HBoxContainer.new()
	seed_row.add_theme_constant_override("separation", 8)
	grid.add_child(seed_row)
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
	seed_row.add_child(_seed_edit)
	var dice := Button.new()
	dice.text = "Roll"
	dice.tooltip_text = "Pick a seed for me"
	dice.custom_minimum_size = Vector2(80, 52)
	dice.focus_mode = Control.FOCUS_NONE
	dice.pressed.connect(func() -> void: _seed_edit.text = str(randi() % 100000))
	seed_row.add_child(dice)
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
	MenuFx.sfx(self, "ui_punch_clock")
	_go(cfg)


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


## Multiplayer: host or join on the LAN; Steam is coming.
func _build_multiplayer() -> PanelContainer:
	var d := _dialog("Multiplayer", "Run rival branches with colleagues. Mutual backstabbing encouraged.")
	var vb: VBoxContainer = d[1]
	var hb := HBoxContainer.new()
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	hb.add_theme_constant_override("separation", 14)
	vb.add_child(hb)
	_mp_card(hb, "Host LAN", "staff", "Open a branch on your network. The AI minds empty desks.", func() -> void: _open(_host_dialog))
	_mp_card(hb, "Join LAN", "exit", "Walk into a colleague's branch by address.", func() -> void: _open(_join_dialog))
	var steam := _mp_card(hb, "Steam", "clock", "Online with friends. Legal is still reading the contract.", Callable())
	steam.disabled = true
	var sticker := Label.new()
	sticker.text = "COMING SOON"
	sticker.theme_type_variation = "TitleLight"
	sticker.add_theme_font_size_override("font_size", 22)
	sticker.rotation = deg_to_rad(-12)
	sticker.position = Vector2(18, 70)
	sticker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	steam.add_child(sticker)
	_row_buttons(vb, "", Callable())
	return d[0]


func _mp_card(parent: Control, title: String, icon_name: String, text: String, action: Callable) -> Button:
	var b := Button.new()
	b.name = title.replace(" ", "")
	b.custom_minimum_size = Vector2(230, 230)
	b.focus_mode = Control.FOCUS_NONE
	if action.is_valid():
		b.pressed.connect(action)
	var vb := VBoxContainer.new()
	vb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vb.offset_left = 14
	vb.offset_right = -14
	vb.offset_top = 14
	vb.offset_bottom = -14
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(vb)
	var icon := TextureRect.new()
	icon.texture = UiTheme.icon(icon_name)
	icon.custom_minimum_size = Vector2(80, 80)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(icon)
	var t := Label.new()
	t.theme_type_variation = "Title"
	t.text = title
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(t)
	var s := Label.new()
	s.theme_type_variation = "Small"
	s.text = text
	s.add_theme_font_size_override("font_size", 15)
	s.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	s.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	s.custom_minimum_size = Vector2(190, 0)
	vb.add_child(s)
	parent.add_child(b)
	return b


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
		_go(cfg), func() -> void: _open(_multi_dialog))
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
	_row_buttons(vb, "Connect", _join, func() -> void: _open(_multi_dialog))
	return d[0]


func _join() -> void:
	var addr := _address.text.strip_edges()
	if addr == "":
		return
	var port := EnetLinks.DEFAULT_PORT
	if ":" in addr:
		port = int(addr.get_slice(":", 1))
		addr = addr.get_slice(":", 0)
	_go({"mode": "join", "address": addr, "port": port})


## Career without the campaign in this build: a polite memo.
func _build_career_soon() -> PanelContainer:
	var d := _dialog("Career", "Your career path is being drafted by a committee. It will be ready next quarter (any quarter now).")
	var vb: VBoxContainer = d[1]
	var img := TextureRect.new()
	img.texture = UiTheme.texture("res://assets/ui/menu/menu_career.png")
	img.custom_minimum_size = Vector2(0, 150)
	img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	vb.add_child(img)
	_row_buttons(vb, "Skirmish instead", func() -> void: _open(_new_dialog))
	return d[0]


## Career: the campaign screen (CAMPAIGN branch) if it is in this build.
func _open_career() -> void:
	if not ResourceLoader.exists(CAMPAIGN_SCREEN):
		_open(_career_dialog)
		return
	if not _campaign:
		var script: Script = load(CAMPAIGN_SCREEN)
		_campaign = script.new() as Control
		if not _campaign:
			_open(_career_dialog)
			return
		_campaign.name = "CampaignScreen"
		add_child(_campaign)
		if _campaign.has_signal("start_mission"):
			_campaign.connect("start_mission", func(boot: Dictionary) -> void: _go(boot))
		if _campaign.has_signal("closed"):
			_campaign.connect("closed", _close_dialogs)
	_close_dialogs()
	_set_front(false)
	_campaign.visible = true
	MenuFx.sfx(self, "ui_whoosh")


func _open_credits() -> void:
	_close_dialogs()
	_set_front(false)
	_credits.open()
	MenuFx.sfx(self, "ui_whoosh")


## Show or hide the front page (menu, logo, sign, bubble).
func _set_front(on: bool) -> void:
	_menu.visible = on
	_bubble_panel.visible = on
	_logo.visible = on
	_sign.visible = on
	_mascot.visible = on
	if not on:
		_polaroid.visible = false


func _open(dialog: Control) -> void:
	_close_dialogs()
	_set_front(false)
	dialog.visible = true
	if dialog == _join_dialog:
		_address.grab_focus()
	if dialog == _files:
		_files.open(SaveLoadPanel.Mode.LOAD)
	_sync_choices(dialog)
	_update_summary()
	(func() -> void: MenuFx.flutter_in(dialog)).call_deferred()
	MenuFx.sfx(self, "ui_whoosh")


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
	if _credits:
		_credits.visible = false
	if _campaign:
		_campaign.visible = false
	if _menu:
		_set_front(true)
		_extras.get_node("Load").disabled = SaveSlots.list().is_empty()


func open_settings() -> void:
	_open(_settings)


## A dialog by name (dev flag --menu-dialog): skirmish (new), multiplayer, host, join, load,
## credits, career, settings[:TAB], continue (the newest save's photo next to Continue).
func open_dialog(dialog_name: String) -> void:
	var parts := dialog_name.split(":")
	match parts[0]:
		"new", "skirmish":
			_open(_new_dialog)
		"multiplayer":
			_open(_multi_dialog)
		"host":
			_open(_host_dialog)
		"join":
			_open(_join_dialog)
		"load":
			_open(_files)
		"credits":
			_open_credits()
		"career":
			_open_career()
		"settings":
			open_settings()
			if parts.size() > 1:
				_settings.show_tab(int(parts[1]))
		"continue":
			_polaroid.visible = _menu.get_node("Continue").visible


func _process(delta: float) -> void:
	_t += delta
	_mascot.rotation = sin(_t * 1.6) * 0.025
	var bubble: Control = _tail.get_meta("bubble")
	_tail.position = Vector2(bubble.size.x - 150, bubble.size.y - 4)
	# The logo breathes, the bunting sways, the sign swings (harder after a click).
	if _logo.position.y > 0.0:
		var k := 1.0 + sin(_t * 2.1) * 0.012
		_logo.scale = Vector2(k, k)
	_bunting.rotation = sin(_t * 0.9) * 0.006
	_sign_kick = maxf(0.0, _sign_kick - delta * 0.6)
	_sign.rotation += (sin(_t * 1.7) * (0.035 + 0.25 * _sign_kick) - _sign.rotation) * minf(1.0, delta * 6.0)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.physical_keycode == KEY_ESCAPE:
		if _host_dialog.visible or _join_dialog.visible:
			_open(_multi_dialog)
		else:
			_close_dialogs()
		get_viewport().set_input_as_handled()
