class_name MainMenu
extends UiRoot
## The front door, HellOS's sign-in desktop over a live attract-mode dungeon: an OS menu bar
## (the clock, "3 unread memos"), the Hell, Inc. logo, and the sign-in card: your employee badge,
## Continue (the newest save), and the apps: Career (CampaignScreen, when the campaign is in this
## build), Skirmish (a match against AI rivals), Orientation Day (the tutorial), Multiplayer (LAN
## host / join; Steam later), then Load, Settings and Quit (a Hell 95 box asks first). Impclip, the
## office assistant, has something to say (click him for more).
## Emits start(boot) with a boot dictionary for main.gd, or load_slot(slot) for a save:
##   {"mode": "single", + MatchConfig keys} | {"mode": "tutorial"}
##   | {"mode": "host", "port": P, + MatchConfig keys} | {"mode": "join", "address": A, "port": P}
##   | a CampaignScreen mission boot (passed through as it is)

signal start(boot: Dictionary)
signal load_slot(slot: String)

const CAMPAIGN_SCREEN := "res://src/campaign/campaign_screen.gd"
## The sign-in card's width.
const CARD_W := 600.0

var _menu: HFlowContainer
var _extras: HBoxContainer
var _dialogs: CenterContainer
var _settings: SettingsPanel
var _files: SaveLoadPanel
var _new_dialog: PanelContainer
var _host_dialog: PanelContainer
var _join_dialog: PanelContainer
var _multi_dialog: PanelContainer
var _career_dialog: PanelContainer
var _campaign: Control
var _address: LineEdit
var _seed_edit: LineEdit
var _summary: Label
## The setup dialogs' Audits boxes (Audit Season ticks and locks them).
var _audit_boxes: Array[CheckButton] = []
var _bubble_panel: Control
## Settings being edited in the New Game / Host LAN dialogs (MatchConfig keys).
var _cfg := MatchConfig.defaults()
var _bubble: Label
var _mascot: TextureRect
var _logo: TextureRect
## The sign-in card (the menu lives in it).
var _sign: Control
var _osbar: Control
var _clock: Label
var _polaroid: Control
var _t := 0.0
var _leaving := false
var _quip := 0
var _memo := 0
var _mascot_kick := 0.0

const QUIPS := [
	"It looks like you're trying to run a branch of Hell!\nWould you like help with that?",
	"It looks like you're trying to summon a demon!\nHave you tried turning it off and on again?",
	"Quarterly torment targets won't meet themselves!",
	"Remember: unpaid interns are still interns.",
	"HR says morale is \"fine\". HR is a succubus.",
	"First day? Orientation Day is mandatory.\nAnd unpaid.",
	"Synergy! Leverage! Brimstone!\nI love Mondays.",
	"The Boss is asleep. Let's keep it that way.",
	"Heaven sends auditors.\nWe send them home. In pieces.",
	"Free coffee in the Break Room!\n(The coffee is lava.)",
]
## The unread memos, read out by Impclip when you click the bell.
const MEMOS := [
	"Memo 1 of 3: The fire exits are decorative.\nPlease do not use them.",
	"Memo 2 of 3: Casual Friday is cancelled.\nIt was never going to happen.",
	"Memo 3 of 3: Your soul has been renewed\nfor another eternity. No action needed.",
]
## App tiles: colour behind each app's icon.
const APP_COLORS := {
	"Career": Color("3a2416"), "Skirmish": Color("4a1814"), "Tutorial": Color("1d3a2c"),
	"Multiplayer": Color("1d2e44"), "Continue": Color("ff6a47"),
}


func _ready() -> void:
	# Darken the live dungeon behind the desktop, most on the left where the card sits.
	var shade := TextureRect.new()
	var grad := GradientTexture2D.new()
	grad.fill = GradientTexture2D.FILL_RADIAL
	grad.fill_from = Vector2(0.72, 0.5)
	grad.fill_to = Vector2(1.3, 1.15)
	var g := Gradient.new()
	g.set_color(0, Color(UiTheme.BG, 0.1))
	g.set_color(1, Color(UiTheme.BG, 0.92))
	grad.gradient = g
	shade.texture = grad
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(shade)
	var left := TextureRect.new()
	var lgrad := GradientTexture2D.new()
	var lg := Gradient.new()
	lg.set_color(0, Color(UiTheme.BG, 0.85))
	lg.set_color(1, Color(UiTheme.BG, 0.0))
	lg.add_point(0.6, Color(UiTheme.BG, 0.6))
	lgrad.gradient = lg
	lgrad.width = 256
	lgrad.height = 4
	left.texture = lgrad
	left.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	left.stretch_mode = TextureRect.STRETCH_SCALE
	left.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	left.offset_right = 1100
	left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(left)

	_osbar = _build_osbar()
	_logo = _art("res://assets/ui/logo.png", Vector2(84, 76), Vector2(440, 220))
	_logo.pivot_offset = _logo.size * 0.5

	_sign = PanelContainer.new()
	_sign.name = "SignIn"
	_sign.add_theme_stylebox_override("panel", UiTheme.raised(26, 20))
	_sign.position = Vector2(84, 318)
	_sign.custom_minimum_size = Vector2(CARD_W, 0)
	add_child(_sign)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 14)
	_sign.add_child(col)
	var over := Label.new()
	over.theme_type_variation = "Caption"
	over.text = "SIGN IN TO HELL, INC."
	col.add_child(over)
	col.add_child(_badge())
	var rule := ColorRect.new()
	rule.color = UiTheme.LINE
	rule.custom_minimum_size = Vector2(0, 1)
	col.add_child(rule)

	_menu = HFlowContainer.new()
	_menu.add_theme_constant_override("h_separation", 12)
	_menu.add_theme_constant_override("v_separation", 12)
	col.add_child(_menu)
	var cont := _button("Continue", "app_continue", _continue, "", "Continue")
	cont.visible = not SaveSlots.latest().is_empty()
	_button("Career", "app_career", _open_career, "Down the corporate ladder", "Career")
	_button("Skirmish", "app_skirmish", func() -> void: _open(_new_dialog), "You vs. AI rival branches", "Skirmish")
	_button("Challenges", "", func() -> void: ChallengeScreen.open_on(self), "Medals in short assessments", "Challenges", UiTheme.icon("challenges"))  # REPLAY
	_button("Orientation Day", "app_orientation", func() -> void: _go({"mode": "tutorial"}), "Your first day on the job",
		"Tutorial")
	_button("Multiplayer", "app_multiplayer", func() -> void: _open(_multi_dialog), "LAN: you and colleagues", "Multiplayer")
	_extras = HBoxContainer.new()
	_extras.add_theme_constant_override("separation", 10)
	_extras.custom_minimum_size = Vector2(CARD_W - 52, 0)
	_menu.add_child(_extras)
	_small_button("Load", "app_load", func() -> void: _open(_files), "Load")
	_small_button("Settings", "app_settings", open_settings, "Settings")
	_small_button("Quit", "app_quit", _confirm_quit, "Quit")
	# The unread memos: Impclip reads them out.
	var memos := Button.new()
	memos.name = "Memos"
	memos.theme_type_variation = "RowButton"
	memos.focus_mode = Control.FOCUS_NONE
	memos.icon = UiTheme.hellos("bell")
	memos.expand_icon = true
	memos.add_theme_constant_override("icon_max_width", 20)
	memos.text = "3 unread memos from Head Office"
	memos.add_theme_font_size_override("font_size", 15)
	memos.alignment = HORIZONTAL_ALIGNMENT_LEFT
	memos.pressed.connect(func() -> void:
		_say(MEMOS[_memo % MEMOS.size()])
		_memo += 1
		memos.text = "%d unread memo%s from Head Office" % [maxi(0, 3 - _memo), "" if 3 - _memo == 1 else "s"] if _memo < 3 else "Inbox zero. Suspicious.")
	col.add_child(memos)
	_polaroid = _build_polaroid(cont)

	var foot := Label.new()
	foot.text = "HellOS 6.66  ·  Franchise licence #666  ·  Not affiliated with Heaven, LLC"
	foot.theme_type_variation = "TextMuted"
	foot.add_theme_font_size_override("font_size", 14)
	foot.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	foot.position = Vector2(86, -40)
	add_child(foot)

	# Impclip, the office assistant, bottom right with a speech bubble (click him for more).
	_mascot = TextureRect.new()
	_mascot.texture = UiTheme.hellos("impclip_idle")
	_mascot.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_mascot.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_mascot.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_mascot.offset_left = -330
	_mascot.offset_top = -400
	_mascot.offset_right = -90
	_mascot.offset_bottom = -60
	_mascot.pivot_offset = Vector2(120, 330)
	_mascot.mouse_filter = Control.MOUSE_FILTER_STOP
	_mascot.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed:
			_quip = (_quip + 1) % QUIPS.size()
			_say(QUIPS[_quip]))
	add_child(_mascot)
	var bubble := PanelContainer.new()
	var bsb := UiTheme.raised(20, 18)
	bsb.bg_color = Color("fff6e6")
	bsb.border_color = Color("e8d6b8")
	bubble.add_theme_stylebox_override("panel", bsb)
	bubble.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	bubble.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	bubble.grow_vertical = Control.GROW_DIRECTION_BEGIN
	bubble.offset_right = -300
	bubble.offset_bottom = -330
	bubble.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bubble)
	_bubble_panel = bubble
	var bcol := VBoxContainer.new()
	bcol.add_theme_constant_override("separation", 8)
	bubble.add_child(bcol)
	_bubble = Label.new()
	_bubble.theme_type_variation = "Bold"
	_bubble.add_theme_font_size_override("font_size", 19)
	_bubble.add_theme_color_override("font_color", Color("2a1414"))
	_quip = 0 if randf() < 0.5 else randi() % QUIPS.size()
	_bubble.text = QUIPS[_quip]
	bcol.add_child(_bubble)
	var hint := Label.new()
	hint.theme_type_variation = "Small"
	hint.text = "Impclip, your office assistant  ·  click me"
	hint.add_theme_font_size_override("font_size", 13)
	hint.add_theme_color_override("font_color", Color("8a6a5a"))
	bcol.add_child(hint)
	var tail := Polygon2D.new()
	tail.polygon = PackedVector2Array([Vector2(0, 0), Vector2(30, 0), Vector2(52, 30)])
	tail.color = Color("fff6e6")
	tail.set_meta("bubble", bubble)
	bubble.add_child(tail)
	bubble.set_meta("tail", tail)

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
	_close_dialogs()

	ChallengeScreen.resume_on.call_deferred(self)  # REPLAY: back from a challenge to the list
	if Session.has_meta("menu_notice"):
		var why := String(Session.get_meta("menu_notice"))
		Session.remove_meta("menu_notice")
		Hell95Dialog.ask(self, "Hell 95 - Connection", "That didn't work:\n%s" % why, ["OK"], func(_i: int) -> void: pass)
	_intro()


## The OS menu bar across the top: HellOS, its menus (decoration), the memos, the clock.
func _build_osbar() -> Control:
	var bar := PanelContainer.new()
	bar.add_theme_stylebox_override("panel", UiTheme.topbar_panel())
	bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	bar.offset_bottom = 38
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bar)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 22)
	bar.add_child(hb)
	var mark := TextureRect.new()
	mark.texture = UiTheme.hellos("hellos_mark")
	mark.custom_minimum_size = Vector2(22, 22)
	mark.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	mark.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	mark.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hb.add_child(mark)
	for i in 6:
		var m := Label.new()
		m.text = ["HellOS", "File", "Edit", "Damnation", "Window", "Help"][i]
		m.theme_type_variation = "Bold" if i == 0 else "Small"
		m.add_theme_font_size_override("font_size", 15)
		m.add_theme_color_override("font_color", UiTheme.TEXT if i == 0 else UiTheme.TEXT_2)
		hb.add_child(m)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(spacer)
	for t in ["Wi-Fire  ▲▲▲", "Soul battery 666%"]:
		var l := Label.new()
		l.text = t
		l.theme_type_variation = "Small"
		l.add_theme_font_size_override("font_size", 14)
		hb.add_child(l)
	_clock = Label.new()
	_clock.theme_type_variation = "Bold"
	_clock.add_theme_font_override("font", UiTheme.font("tnum"))
	_clock.add_theme_font_size_override("font_size", 15)
	hb.add_child(_clock)
	return bar


## The employee badge: your photo, rank and number, signed in.
func _badge() -> Control:
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 16)
	var photo := TextureRect.new()
	photo.texture = UiTheme.portrait(Defs.Creature.IMP)
	photo.custom_minimum_size = Vector2(64, 64)
	photo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	photo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	hb.add_child(photo)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 0)
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(vb)
	var hello := Label.new()
	hello.theme_type_variation = "Title"
	hello.text = _greeting()
	hello.add_theme_font_size_override("font_size", 34)
	vb.add_child(hello)
	var who := Label.new()
	who.theme_type_variation = "TextMuted"
	who.text = "Keeper, Branch 666  ·  Employee no. 000000666"
	who.add_theme_font_size_override("font_size", 15)
	vb.add_child(who)
	var pill := PanelContainer.new()
	pill.theme_type_variation = "PillGood"
	pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hb.add_child(pill)
	var on := Label.new()
	on.theme_type_variation = "TextGood"
	on.text = "● Signed in"
	on.add_theme_font_size_override("font_size", 13)
	pill.add_child(on)
	return hb


## "Good morning." by the player's clock (Hell keeps everyone's hours).
static func _greeting() -> String:
	var h := int(Time.get_time_dict_from_system().get("hour", 12))
	if h < 5:
		return "Working late?"
	if h < 12:
		return "Good morning."
	if h < 18:
		return "Good afternoon."
	return "Good evening."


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


## The opening: the card slides up, the logo drops in, the apps cascade, Impclip pops up.
func _intro() -> void:
	var to_y := _logo.position.y
	_logo.position.y = to_y - 40
	_logo.modulate.a = 0.0
	var tw := _logo.create_tween().set_parallel(true)
	tw.tween_property(_logo, "position:y", to_y, 0.6).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT).set_delay(0.1)
	tw.tween_property(_logo, "modulate:a", 1.0, 0.3).set_delay(0.1)
	var card_y := _sign.position.y
	_sign.position.y = card_y + 30
	_sign.modulate.a = 0.0
	var ct := _sign.create_tween().set_parallel(true)
	ct.tween_property(_sign, "position:y", card_y, 0.45).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	ct.tween_property(_sign, "modulate:a", 1.0, 0.3)
	_mascot.modulate.a = 0.0
	_mascot.scale = Vector2(0.6, 0.6)
	var mt := _mascot.create_tween().set_parallel(true)
	mt.tween_property(_mascot, "modulate:a", 1.0, 0.3).set_delay(0.5)
	mt.tween_property(_mascot, "scale", Vector2.ONE, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT).set_delay(0.5)
	_bubble_panel.modulate.a = 0.0
	_bubble_panel.create_tween().tween_property(_bubble_panel, "modulate:a", 1.0, 0.25).set_delay(0.9)
	# The sign-in chime, once per run (coming back from a match is no fresh login).
	if not Session.has_meta("signed_in"):
		Session.set_meta("signed_in", true)
		get_tree().create_timer(0.25).timeout.connect(func() -> void: MenuFx.sfx(self, "ui_signin"))


func _say(text: String) -> void:
	_bubble.text = text
	_bubble_panel.reset_size()
	_bubble_panel.pivot_offset = _bubble_panel.size * Vector2(0.85, 1.0)
	_bubble_panel.scale = Vector2(0.9, 0.9)
	_bubble_panel.create_tween().tween_property(_bubble_panel, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_mascot_kick = 1.0
	_mascot.texture = UiTheme.hellos("impclip_point" if text.begins_with("Memo") else "impclip_think")
	MenuFx.sfx(self, "ui_hover")


## An app: an icon on a coloured tile, its name and a caption. Continue is the wide primary one.
func _button(text: String, icon_name: String, action: Callable, caption := "", node_name := "", tex: Texture2D = null) -> Button:
	var primary := node_name == "Continue"
	var b := Button.new()
	b.name = node_name if node_name != "" else text
	b.theme_type_variation = "PrimaryButton" if primary else "ToolCard"
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(CARD_W - 52, 66) if primary else Vector2((CARD_W - 52 - 12) / 2.0, 84)
	b.pressed.connect(func() -> void:
		MenuFx.squash(b)
		action.call())
	var hb := HBoxContainer.new()
	hb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hb.offset_left = 14
	hb.offset_right = -14
	hb.add_theme_constant_override("separation", 14)
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(hb)
	var tile := PanelContainer.new()
	tile.add_theme_stylebox_override("panel", UiTheme.flat(APP_COLORS.get(node_name, UiTheme.SURFACE_3) if not primary else Color(1, 1, 1, 0.16),
		Color(1, 1, 1, 0.08), 1, 12, Vector4(7, 7, 7, 7)))
	tile.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tile.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(tile)
	var ic := TextureRect.new()
	ic.texture = tex if tex != null else UiTheme.hellos(icon_name)
	ic.custom_minimum_size = Vector2(36, 36) if primary else Vector2(42, 42)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tile.add_child(ic)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 0)
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(vb)
	var t := Label.new()
	t.name = "Title"
	t.theme_type_variation = "Heading"
	t.text = text
	t.add_theme_font_size_override("font_size", 22 if primary else 19)
	if primary:
		t.add_theme_color_override("font_color", Color("fff6ee"))
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(t)
	# The caption (Continue's names the save; _build_polaroid fills it in).
	var tag := Label.new()
	tag.name = "Caption"
	tag.text = caption
	tag.theme_type_variation = "TextMuted"
	tag.add_theme_font_size_override("font_size", 14)
	if primary:
		tag.add_theme_color_override("font_color", Color(1, 0.95, 0.9, 0.8))
	tag.clip_text = true
	tag.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(tag)
	if primary:
		var go := Label.new()
		go.text = "↵"
		go.theme_type_variation = "Heading"
		go.add_theme_color_override("font_color", Color("fff6ee"))
		go.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hb.add_child(go)
	_hover_nudge(b)
	_menu.add_child(b)
	return b


func _small_button(text: String, icon_name: String, action: Callable, node_name: String) -> Button:
	var b := Button.new()
	b.name = node_name
	b.text = text
	b.theme_type_variation = "GhostButton"
	b.focus_mode = Control.FOCUS_NONE
	b.icon = UiTheme.hellos(icon_name)
	b.expand_icon = true
	b.add_theme_constant_override("icon_max_width", 24)
	b.add_theme_font_size_override("font_size", 16)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.custom_minimum_size = Vector2(0, 46)
	b.pressed.connect(func() -> void:
		MenuFx.squash(b)
		action.call())
	_extras.add_child(b)
	return b


func _hover_nudge(b: Button) -> void:
	b.mouse_entered.connect(func() -> void:
		if b.name == "Continue":
			_polaroid.visible = true)
	b.mouse_exited.connect(func() -> void:
		if b.name == "Continue":
			_polaroid.visible = false)


## Quit asks first, in a Hell 95 box.
func _confirm_quit() -> void:
	Hell95Dialog.ask(self, "Shut Down HellOS", "Are you sure you want to shut down?\nYour soul will be kept on file.",
		["Shut down", "Cancel"], func(i: int) -> void:
			if i == 0:
				get_tree().quit())


## The newest save as a file preview next to Continue (shown on hover), and its caption.
func _build_polaroid(cont: Button) -> Control:
	var slot := SaveSlots.latest()
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UiTheme.raised(10, 14))
	p.position = Vector2(84 + CARD_W + 20, 330)
	p.z_index = 5
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.visible = false
	add_child(p)
	if slot == "":
		return p
	var meta := SaveSlots.meta(slot)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(vb)
	var img := TextureRect.new()
	img.texture = SaveSlots.thumbnail(slot)
	img.custom_minimum_size = Vector2(320, 180)
	img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	img.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if not img.texture:
		img.texture = UiTheme.texture("res://assets/ui/logo_small.png")
		img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	vb.add_child(img)
	var l := Label.new()
	l.theme_type_variation = "Bold"
	l.add_theme_font_size_override("font_size", 15)
	l.text = "%s  ·  %s in office" % [String(meta.get("title", "")), SaveGame.time_text(int(meta.get("tick", 0)))]
	vb.add_child(l)
	var tag: Label = cont.find_child("Caption", true, false) as Label
	if tag:
		tag.text = "%s  ·  %s" % [SaveSlots.title(slot), SaveSlots.date_text(int(meta.get("saved", 0)))]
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


## A HellOS app window: a breadcrumb, the title and a line under it, then the content.
func _dialog(title_text: String, sub_text: String) -> Array:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UiTheme.raised(32, 20))
	p.custom_minimum_size = Vector2(640, 0)
	_dialogs.add_child(p)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 18)
	p.add_child(vb)
	var head := VBoxContainer.new()
	head.add_theme_constant_override("separation", 2)
	vb.add_child(head)
	var crumb := Label.new()
	crumb.theme_type_variation = "Caption"
	crumb.text = "HELLOS  ›  " + title_text.get_slice(":", 0).to_upper()
	head.add_child(crumb)
	var t := Label.new()
	t.theme_type_variation = "Title"
	t.text = title_text
	t.add_theme_font_size_override("font_size", 36)
	head.add_child(t)
	var s := Label.new()
	s.theme_type_variation = "TextMuted"
	s.text = sub_text
	s.add_theme_font_size_override("font_size", 16)
	s.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	s.custom_minimum_size = Vector2(560, 0)
	head.add_child(s)
	var rule := ColorRect.new()
	rule.color = UiTheme.LINE
	rule.custom_minimum_size = Vector2(0, 1)
	vb.add_child(rule)
	return [p, vb]


func _row_buttons(vb: VBoxContainer, ok_text: String, ok: Callable, back := Callable()) -> void:
	var hb := HBoxContainer.new()
	hb.alignment = BoxContainer.ALIGNMENT_END
	hb.add_theme_constant_override("separation", 12)
	vb.add_child(hb)
	var cancel := Button.new()
	cancel.text = "Back" if back.is_valid() else "Cancel"
	cancel.theme_type_variation = "GhostButton"
	cancel.custom_minimum_size = Vector2(140, 52)
	cancel.pressed.connect(back if back.is_valid() else _close_dialogs)
	hb.add_child(cancel)
	if ok_text == "":
		return
	var go := Button.new()
	go.text = ok_text
	go.theme_type_variation = "PrimaryButton"
	go.custom_minimum_size = Vector2(220, 52)
	go.pressed.connect(ok)
	hb.add_child(go)


func _build_new_game() -> PanelContainer:
	var d := _dialog("Skirmish: New Branch", "Head office needs a few details before your grand opening.")
	var vb: VBoxContainer = d[1]
	var grid := _setup_grid(vb)
	_choice_row(grid, "Site", "size", [["small", "Small"], ["medium", "Medium"], ["large", "Large"]])
	_choice_row(grid, "Keepers", "keepers", [[2, "2"], [3, "3"], [4, "4"]], "you + AI rivals")
	_choice_row(grid, "Rivals", "ai", [["easy", "Easy"], ["normal", "Normal"], ["hard", "Hard"]])
	_audits_row(grid, true)
	_explore_rows(grid)
	var picker := MutatorPicker.mount(grid, _cfg)  # REPLAY: site layout and mutators
	var label := _row_label(grid, "Seed")
	label.tooltip_text = "Same seed, same map. Leave empty for a fresh one."
	var seed_row := HBoxContainer.new()
	seed_row.add_theme_constant_override("separation", 8)
	grid.add_child(seed_row)
	_seed_edit = LineEdit.new()
	_seed_edit.placeholder_text = "random"
	_seed_edit.custom_minimum_size = Vector2(250, 46)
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
	picker.seed_edit = _seed_edit  # QA: the preview draws the typed seed
	if Session.parse_args().has("menu-seed"):
		_seed_edit.text = String(Session.parse_args()["menu-seed"])  # QA: --menu-seed=N (screenshots)
	picker.changed.connect(_update_summary)
	var dice := Button.new()
	dice.text = "Roll"
	dice.theme_type_variation = "GhostButton"
	dice.tooltip_text = "Pick a seed for me"
	dice.custom_minimum_size = Vector2(80, 46)
	dice.focus_mode = Control.FOCUS_NONE
	dice.pressed.connect(func() -> void: _seed_edit.text = str(randi() % 100000))
	seed_row.add_child(dice)
	_summary = Label.new()
	_summary.theme_type_variation = "TextMuted"
	_summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_summary.custom_minimum_size = Vector2(440, 0)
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
	# QA: Audit Season turns audits on whatever the box says, so the box says so too.
	var forced := "audit_season" in Mutators.normalized(_cfg.get("mutators", []))
	for cb in _audit_boxes:
		cb.disabled = forced
		cb.set_pressed_no_signal(forced or bool(_cfg.get("heroes", true)))
		cb.text = "Heavenly hero waves (Audit Season: always on)" if forced else "Heavenly hero waves"
	if not _summary:
		return
	var rivals := int(_cfg["keepers"]) - 1
	_summary.text = "%s site, %d rival branch%s. The AI %s.%s" % [MatchConfig.SIZE_TITLES.get(_cfg["size"], "Medium"),
		rivals, "" if rivals == 1 else "es", RIVAL_NOTES.get(_cfg["ai"], ""),
		" Audit Season: Heaven audits early and often." if forced else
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
	l.theme_type_variation = "Bold"
	l.add_theme_font_size_override("font_size", 17)
	l.add_theme_color_override("font_color", UiTheme.TEXT_2)
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	l.custom_minimum_size = Vector2(110, 0)
	l.mouse_filter = Control.MOUSE_FILTER_PASS
	grid.add_child(l)
	return l


## A row of toggle buttons that sets _cfg[key]; an optional caption follows the buttons.
func _choice_row(grid: GridContainer, title: String, key: String, options: Array, caption := "") -> void:
	_row_label(grid, title)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 10)
	grid.add_child(hb)
	# The options as a segmented control.
	var seg := PanelContainer.new()
	seg.add_theme_stylebox_override("panel", UiTheme.flat(UiTheme.SURFACE, UiTheme.LINE, 1, 12, Vector4(4, 4, 4, 4)))
	hb.add_child(seg)
	var segs := HBoxContainer.new()
	segs.add_theme_constant_override("separation", 4)
	seg.add_child(segs)
	var group := ButtonGroup.new()
	for o: Array in options:
		var b := Button.new()
		b.text = String(str(o[1]))
		b.toggle_mode = true
		b.button_group = group
		b.theme_type_variation = "Segment"
		b.add_theme_font_size_override("font_size", 17)
		b.focus_mode = Control.FOCUS_NONE
		b.button_pressed = str(_cfg.get(key)) == str(o[0])
		b.custom_minimum_size = Vector2(108 if String(str(o[1])).length() > 2 else 56, 42)
		var value: Variant = o[0]
		b.set_meta("key", key)
		b.set_meta("value", value)
		b.pressed.connect(func() -> void:
			_cfg[key] = value
			_update_summary())
		segs.add_child(b)
	if caption != "":
		var c := Label.new()
		c.theme_type_variation = "TextMuted"
		c.text = caption
		c.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		hb.add_child(c)


func _audits_row(grid: GridContainer, mutators := false) -> void:
	_row_label(grid, "Audits")
	var cb := CheckButton.new()
	cb.text = "Heavenly hero waves"
	cb.button_pressed = bool(_cfg.get("heroes", true))
	cb.focus_mode = Control.FOCUS_NONE
	cb.set_meta("key", "heroes")
	if mutators:
		_audit_boxes.append(cb)  # (the Skirmish dialog's: Audit Season locks it)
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
	steam.modulate.a = 0.6
	steam.disabled = true
	var sticker := Label.new()
	sticker.text = "Coming soon"
	sticker.theme_type_variation = "TextWarn"
	sticker.add_theme_font_size_override("font_size", 12)
	sticker.add_theme_stylebox_override("normal", UiTheme.pill(UiTheme.WARN, Vector4(8, 1, 8, 2)))
	sticker.position = Vector2(12, 12)
	sticker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	steam.add_child(sticker)
	_row_buttons(vb, "", Callable())
	return d[0]


func _mp_card(parent: Control, title: String, icon_name: String, text: String, action: Callable) -> Button:
	var b := Button.new()
	b.name = title.replace(" ", "")
	b.theme_type_variation = "ToolCard"
	b.custom_minimum_size = Vector2(200, 220)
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
	icon.custom_minimum_size = Vector2(64, 64)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(icon)
	var t := Label.new()
	t.theme_type_variation = "Heading"
	t.text = title
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(t)
	var s := Label.new()
	s.theme_type_variation = "TextMuted"
	s.text = text
	s.add_theme_font_size_override("font_size", 14)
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
		# QA: the Host dialog offers no layouts or mutators: don't carry the last skirmish's over unseen.
		cfg["layout"] = MapGen.CLASSIC
		cfg["mutators"] = []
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
	img.texture = UiTheme.hellos("app_career")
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


## Show or hide the front page (the sign-in card, logo, Impclip and his bubble).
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
		"career":
			_open_career()
		"challenges":  # REPLAY
			ChallengeScreen.open_on(self)
		"settings":
			open_settings()
			if parts.size() > 1:
				_settings.show_tab(int(parts[1]))
		"continue":
			_polaroid.visible = _menu.get_node("Continue").visible


func _process(delta: float) -> void:
	_t += delta
	# Impclip bobs, and hops when he says something.
	_mascot_kick = maxf(0.0, _mascot_kick - delta * 2.0)
	_mascot.rotation = sin(_t * 1.6) * 0.03 + sin(_t * 18.0) * 0.06 * _mascot_kick
	var bob := sin(_t * 2.2) * 4.0 - 14.0 * _mascot_kick
	_mascot.offset_top = -400.0 + bob
	_mascot.offset_bottom = -60.0 + bob
	var tail: Polygon2D = _bubble_panel.get_meta("tail")
	tail.position = Vector2(_bubble_panel.size.x - 70, _bubble_panel.size.y - 2)
	var now := Time.get_datetime_dict_from_system()
	_clock.text = "%s %02d:%02d" % [["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"][int(now.get("weekday", 0))], int(now.get("hour", 0)), int(now.get("minute", 0))]


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.physical_keycode == KEY_ESCAPE:
		if _host_dialog.visible or _join_dialog.visible:
			_open(_multi_dialog)
		else:
			_close_dialogs()
		get_viewport().set_input_as_handled()
