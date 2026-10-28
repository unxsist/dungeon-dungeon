class_name MainMenu
extends UiRoot
## The front door over a live attract-mode dungeon: the Hell, Inc. logo plate, the menu as lacquer
## plates with a brass icon socket and a sub-caption (Continue: the newest save; Career, when the
## campaign is in this build; Skirmish, a match against AI rivals; Challenges; Orientation Day, the
## tutorial; Multiplayer, LAN host / join, Steam later), then Load, Settings and Quit as small brass
## plates (Quit asks first, on a pink slip). On the right the Imp, the branch manager, presents it all
## with his clipboard: he points at what you hover and has a line for it, and a new joke every so
## often (click him for one). The setup dialogs are forms on letterhead; Settings is the binder,
## Load the filing cabinet.
## Emits start(boot) with a boot dictionary for main.gd, or load_slot(slot) for a save:
##   {"mode": "single", + MatchConfig keys} | {"mode": "tutorial"}
##   | {"mode": "host", "port": P, + MatchConfig keys} | {"mode": "join", "address": A, "port": P}
##   | a CampaignScreen mission boot (passed through as it is)

signal start(boot: Dictionary)
signal load_slot(slot: String)

const CAMPAIGN_SCREEN := "res://src/campaign/campaign_screen.gd"
## The menu column's width and a plate's height (design units at 1080 high).
const CARD_W := 640.0
const PLATE_H := 92.0
## The Imp's stage (bottom right): its design size; it and the column shrink on short screens.
const STAGE := Vector2(1060, 1080)
## Seconds between the Imp's jokes when nobody is pointing at anything.
const QUIP_EVERY := 11.0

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
var _campaign: Control
var _address: LineEdit
var _seed_edit: LineEdit
var _summary: Label
## The setup dialogs' Audits boxes (Audit Season ticks and locks them).
var _audit_boxes: Array[CheckButton] = []
## Settings being edited in the New Game / Host LAN dialogs (MatchConfig keys).
var _cfg := MatchConfig.defaults()
## The front page: the logo and menu column (left), the Imp and his bubble (the stage, right).
var _column: VBoxContainer
var _logo: TextureRect
var _stage: Control
var _mascot: TextureRect
var _bubble_panel: PanelContainer
var _bubble: Label
var _tail: TextureRect
var _foot: Control
var _polaroid: Control
## Dims the dungeon behind an open dialog.
var _scrim: ColorRect
var _t := 0.0
var _leaving := false
var _quip := 0
var _quip_t := 0.0
var _mascot_kick := 0.0
## The plate under the pointer ("" none), and when the Imp goes back to presenting.
var _hovered := ""
var _pose_until := 0.0
## The plate lit while nothing is hovered (Continue, else the first entry), as a resting selection.
var _lit: Button

const QUIPS := [
	"The Boss is asleep.\nLet's keep it that way.",
	"Quarterly torment targets\nwon't meet themselves!",
	"Remember: unpaid interns\nare still interns.",
	"HR says morale is \"fine\".\nHR is a succubus.",
	"Synergy! Leverage! Brimstone!\nI love Mondays.",
	"Heaven sends auditors.\nWe send them home.",
	"Free coffee in the Break Room!\n(The coffee is lava.)",
	"The fire exits are decorative.\nPlease do not use them.",
	"Casual Friday is cancelled.\nIt was never going to happen.",
	"Your soul has been renewed\nfor another eternity.",
]
## What the Imp says about the plate under the pointer.
const HOVER_LINES := {
	"Continue": "Your desk is just as you left it.\nStill on fire.",
	"Career": "In Hell, a promotion\nmeans going DOWN.",
	"Skirmish": "You versus the other branches.\nCrush them. Legally.",
	"Challenges": "Short assessments.\nMedals for the overachievers.",
	"Tutorial": "First day? Orientation\nis mandatory. And unpaid.",
	"Multiplayer": "Bring colleagues.\nBackstabbing encouraged.",
	"Load": "Something in the\nfiling cabinet for you?",
	"Settings": "Adjust your workplace.\nWithin reason.",
	"Quit": "Leaving early?\nI'll make a note of that.",
}


func _ready() -> void:
	var args := Session.parse_args()
	if args.has("ui-scale"):
		GameSettings.ui_scale = clampf(float(args["ui-scale"]), 0.75, 1.25)  # (dev: screenshots at another UI scale)
		_fit()
	# The live dungeon stays bright on the right; the left darkens under the menu, the bottom a little.
	add_child(_shade(Vector2(0, 0.5), Vector2(1, 0.5), [[0.0, 0.88], [0.32, 0.62], [0.62, 0.0]]))
	add_child(_shade(Vector2(0.5, 1), Vector2(0.5, 0), [[0.0, 0.55], [0.3, 0.0]]))

	_column = VBoxContainer.new()
	_column.name = "Column"
	_column.add_theme_constant_override("separation", 10)
	_column.position = Vector2(64, 22)
	_column.custom_minimum_size = Vector2(CARD_W, 0)
	add_child(_column)
	_logo = TextureRect.new()
	_logo.texture = UiTheme.paint_tex("menu_logo")
	_logo.custom_minimum_size = Vector2(CARD_W, 290)
	_logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_column.add_child(_logo)

	_menu = VBoxContainer.new()
	_menu.name = "Menu"
	_menu.add_theme_constant_override("separation", 10)
	_column.add_child(_menu)
	var cont := _button("Continue", "mi_continue", _continue, "Back to work", "Continue")
	cont.visible = not SaveSlots.latest().is_empty()
	_button("Career", "mi_career", _open_career, "Down the corporate ladder", "Career")
	_button("Skirmish", "mi_skirmish", func() -> void: _open(_new_dialog), "You vs. AI rival branches", "Skirmish")
	_button("Challenges", "mi_challenges", func() -> void: ChallengeScreen.open_on(self), "Medals in short assessments", "Challenges")  # REPLAY
	_button("Orientation Day", "mi_orientation", func() -> void: _go({"mode": "tutorial"}), "Your first day on the job", "Tutorial")
	_button("Multiplayer", "mi_multiplayer", func() -> void: _open(_multi_dialog), "LAN: you and colleagues", "Multiplayer")
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 4)
	_column.add_child(gap)
	_extras = HBoxContainer.new()
	_extras.name = "Extras"
	_extras.add_theme_constant_override("separation", 14)
	_column.add_child(_extras)
	_small_button("Load", "mi_load", func() -> void: _open(_files), "Load")
	_small_button("Settings", "mi_settings", open_settings, "Settings")
	_small_button("Quit", "mi_quit", _confirm_quit, "Quit")
	_polaroid = _build_polaroid(cont)

	_foot = _build_foot()
	_build_stage()

	_scrim = ColorRect.new()
	_scrim.color = Color(UiTheme.BG, 0.6)
	_scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_scrim)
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
		Hell95Dialog.ask(self, "Connection", "That didn't work:\n%s" % why, ["OK"], func(_i: int) -> void: pass)
	_intro()


## A darkening gradient over the dungeon (a functional scrim, not art): [offset, alpha] stops.
func _shade(from: Vector2, to: Vector2, stops: Array) -> TextureRect:
	var r := TextureRect.new()
	var tex := GradientTexture2D.new()
	tex.fill_from = from
	tex.fill_to = to
	tex.width = 256
	tex.height = 256
	var g := Gradient.new()
	g.offsets = PackedFloat32Array()
	g.colors = PackedColorArray()
	for s: Array in stops:
		g.add_point(s[0], Color(UiTheme.BG, s[1]))
	tex.gradient = g
	r.texture = tex
	r.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_SCALE
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


## The footer: the franchise licence between two brass rules.
func _build_foot() -> Control:
	var hb := HBoxContainer.new()
	hb.name = "Foot"
	hb.add_theme_constant_override("separation", 16)
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	hb.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	hb.grow_horizontal = Control.GROW_DIRECTION_BOTH
	hb.grow_vertical = Control.GROW_DIRECTION_BEGIN
	hb.offset_bottom = -14
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(hb)
	for i in 3:
		if i == 1:
			var l := Label.new()
			l.text = "Franchise licence #666  ·  Not affiliated with Heaven, LLC"
			l.theme_type_variation = "Small"
			l.add_theme_font_override("font", UiTheme.font(700))
			l.add_theme_font_size_override("font_size", 17)
			l.add_theme_color_override("font_color", UiTheme.TEXT_3)
			l.add_theme_color_override("font_outline_color", Color(UiTheme.BG, 0.8))
			l.add_theme_constant_override("outline_size", 5)
			hb.add_child(l)
			continue
		var rule := TextureRect.new()
		rule.texture = UiTheme.paint_tex("menu_rule")
		rule.custom_minimum_size = Vector2(120, 4)
		rule.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		rule.stretch_mode = TextureRect.STRETCH_SCALE
		rule.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hb.add_child(rule)
	return hb


## The Imp (bottom right) and his speech bubble, on a stage that keeps its design size.
func _build_stage() -> void:
	_stage = Control.new()
	_stage.name = "Stage"
	_stage.size = STAGE
	_stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_stage)
	_mascot = TextureRect.new()
	_mascot.name = "Imp"
	_mascot.texture = UiTheme.paint_tex("mascot_wave")
	_mascot.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_mascot.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_mascot.size = Vector2(600, 860)
	_mascot.position = Vector2(STAGE.x - 640, STAGE.y - 840)
	_mascot.pivot_offset = Vector2(300, 850)
	_mascot.mouse_filter = Control.MOUSE_FILTER_STOP
	_mascot.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			_next_quip(true))
	_stage.add_child(_mascot)

	_bubble_panel = PanelContainer.new()
	_bubble_panel.name = "Bubble"
	_bubble_panel.add_theme_stylebox_override("panel", UiTheme.paint("menu_bubble", Vector4(40, 26, 40, 30)))
	UiTheme.paper(_bubble_panel)
	_bubble_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage.add_child(_bubble_panel)
	_bubble = Label.new()
	_bubble.add_theme_font_override("font", UiTheme.font("title"))
	_bubble.add_theme_font_size_override("font_size", 36)
	_bubble.add_theme_color_override("font_color", UiTheme.INK)
	_bubble.add_theme_constant_override("line_spacing", -2)
	_bubble.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_bubble.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_quip = 0 if randf() < 0.5 else randi() % QUIPS.size()
	_bubble.text = QUIPS[_quip]
	_bubble_panel.add_child(_bubble)
	# The tail tucks under the bubble's bottom edge and points down at the Imp's head.
	_tail = TextureRect.new()
	_tail.texture = UiTheme.paint_tex("menu_bubble_tail")
	_tail.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_tail.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_tail.size = Vector2(80, 100)
	_tail.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage.add_child(_tail)
	_stage.move_child(_tail, _bubble_panel.get_index())
	_place_bubble()


## The bubble sits above-left of the Imp's head, its tail at the bottom right.
func _place_bubble() -> void:
	_bubble_panel.reset_size()
	var bs := _bubble_panel.get_combined_minimum_size()
	var anchor := Vector2(STAGE.x - 470, 205)  # the bubble's bottom-right corner, over the Imp's horns
	_bubble_panel.position = anchor - bs
	_bubble_panel.pivot_offset = Vector2(bs.x * 0.85, bs.y)
	_tail.position = Vector2(anchor.x - 150, anchor.y - 14)


## Keep the column and the stage at design size on tall screens, scaled down to fit short ones.
func _layout() -> void:
	var k := minf(1.0, minf(size.y / 1080.0, size.x / 1920.0 * 1.12))
	_column.scale = Vector2(k, k)
	_column.position = Vector2(64, 22) * k
	_stage.scale = Vector2(k, k)
	_stage.position = size - STAGE * k
	_polaroid.scale = Vector2(k, k)
	_polaroid.position = Vector2(64 + CARD_W + 30, 300) * k
	_foot.scale = Vector2(k, k)
	_foot.pivot_offset = _foot.size * Vector2(0.5, 1.0)


## The opening: the logo drops in, the plates slide in one after the other, the Imp pops up waving.
func _intro() -> void:
	_logo.modulate.a = 0.0
	_logo.pivot_offset = Vector2(CARD_W * 0.5, 145)
	_logo.scale = Vector2(0.86, 0.86)
	var tw := _logo.create_tween().set_parallel(true)
	tw.tween_property(_logo, "scale", Vector2.ONE, 0.55).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT).set_delay(0.05)
	tw.tween_property(_logo, "modulate:a", 1.0, 0.25).set_delay(0.05)
	var i := 0
	for c: Control in _menu.get_children() + _extras.get_children():
		if not c.visible:
			continue
		c.modulate.a = 0.0
		c.create_tween().tween_property(c, "modulate:a", 1.0, 0.25).set_delay(0.2 + i * 0.05)
		i += 1
	_mascot.modulate.a = 0.0
	_mascot.scale = Vector2(0.7, 0.7)
	var mt := _mascot.create_tween().set_parallel(true)
	mt.tween_property(_mascot, "modulate:a", 1.0, 0.25).set_delay(0.35)
	mt.tween_property(_mascot, "scale", Vector2.ONE, 0.5).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT).set_delay(0.35)
	_pose_until = 2.2  # waves hello, then presents
	_bubble_panel.modulate.a = 0.0
	_tail.modulate.a = 0.0
	for n: Control in [_bubble_panel, _tail]:
		n.create_tween().tween_property(n, "modulate:a", 1.0, 0.25).set_delay(0.85)
	if not Session.has_meta("signed_in"):
		Session.set_meta("signed_in", true)
		get_tree().create_timer(0.25).timeout.connect(func() -> void: MenuFx.sfx(self, "ui_signin"))


## The Imp says something, in a pose ("present", "wave", "think", "point"), with a little hop.
func _say(text: String, pose := "think") -> void:
	if _bubble.text != text:
		_bubble.text = text
		_place_bubble()
		_bubble_panel.scale = Vector2(0.92, 0.92)
		_bubble_panel.create_tween().tween_property(_bubble_panel, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_pose(pose, 2.6)
	_quip_t = 0.0


func _pose(pose: String, secs: float) -> void:
	var tex := UiTheme.paint_tex("mascot_" + pose)
	if tex and _mascot.texture != tex:
		_mascot.texture = tex
		_mascot_kick = 1.0
	_pose_until = _t + secs


func _next_quip(clicked := false) -> void:
	_quip = (_quip + 1) % QUIPS.size()
	_say(QUIPS[_quip], "wave" if clicked and _quip % 3 == 0 else "think" if clicked else "present")
	if clicked:
		MenuFx.sfx(self, "ui_hover")


## A menu plate (MenuPlates.plate): the brass socket with its icon, the title and a caption under
## it. The caption label is named "Caption" (Continue's names the newest save; _build_polaroid fills
## it in).
func _button(text: String, icon_name: String, action: Callable, caption := "", node_name := "") -> Button:
	var b := MenuPlates.plate(text, icon_name, caption, CARD_W, PLATE_H)
	b.name = node_name if node_name != "" else text
	b.pressed.connect(func() -> void:
		MenuFx.squash(b)
		action.call())
	_hover(b)
	_menu.add_child(b)
	return b


func _small_button(text: String, icon_name: String, action: Callable, node_name: String) -> Button:
	var b := MenuPlates.small(text, icon_name)
	b.name = node_name
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.pressed.connect(func() -> void:
		MenuFx.squash(b)
		action.call())
	_hover(b)
	_extras.add_child(b)
	return b


## Hovering a plate: the Imp points at it and has a line for it (Continue also shows the newest
## save's photo).
func _hover(b: Button) -> void:
	b.mouse_entered.connect(func() -> void:
		if b.disabled:
			return
		_hovered = String(b.name)
		if b.name == "Continue":
			_polaroid.visible = true
		_say(String(HOVER_LINES.get(String(b.name), QUIPS[_quip])), "point")
		MenuFx.sfx(self, "ui_hover"))
	b.mouse_exited.connect(func() -> void:
		if _hovered == String(b.name):
			_hovered = ""
		if b.name == "Continue":
			_polaroid.visible = false
		_pose_until = minf(_pose_until, _t + 0.8))


## Quit asks first, on a pink slip.
func _confirm_quit() -> void:
	Hell95Dialog.ask(self, "Clocking out?", "Leave the office for today?\nYour soul will be kept on file.",
		["Clock out", "Stay"], func(i: int) -> void:
			if i == 0:
				get_tree().quit())


## The newest save as a snapshot clipped to a card next to Continue (shown on hover), and its caption.
func _build_polaroid(cont: Button) -> Control:
	var slot := SaveSlots.latest()
	var p := Control.new()
	p.name = "Snapshot"
	p.rotation = deg_to_rad(2.0)
	p.z_index = 5
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.visible = false
	add_child(p)
	if slot == "":
		return p
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UiTheme.paint("card", Vector4(18, 18, 18, 16)))
	UiTheme.paper(card)
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(card)
	var meta := SaveSlots.meta(slot)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(vb)
	var img := TextureRect.new()
	img.texture = SaveSlots.thumbnail(slot)
	img.custom_minimum_size = Vector2(340, 191)
	img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	img.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if not img.texture:
		img.texture = UiTheme.paint_tex("menu_logo_small")
		img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	vb.add_child(img)
	var l := Label.new()
	l.theme_type_variation = "Bold"
	l.add_theme_font_size_override("font_size", 18)
	l.text = "%s  ·  %s in office" % [String(meta.get("title", "")), SaveGame.time_text(int(meta.get("tick", 0)))]
	vb.add_child(l)
	var clip := TextureRect.new()
	clip.texture = UiTheme.paint_tex("paperclip")
	clip.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	clip.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	clip.size = Vector2(34, 64)
	clip.position = Vector2(300, -22)
	clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(clip)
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


## A form on letterhead in a brass frame: the form number, the title, a line under it and the
## wax seal in the corner; then the content (paper: everything in it reads in ink).
func _dialog(title_text: String, sub_text: String, form := "FORM 1") -> Array:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UiTheme.paint("card_raised", Vector4(48, 38, 48, 36)))
	UiTheme.paper(p)
	p.custom_minimum_size = Vector2(700, 0)
	_dialogs.add_child(p)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 18)
	p.add_child(vb)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 18)
	vb.add_child(top)
	var head := VBoxContainer.new()
	head.add_theme_constant_override("separation", 0)
	head.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(head)
	var crumb := Label.new()
	crumb.theme_type_variation = "Caption"
	crumb.text = "HELL, INC.  ·  " + form
	crumb.add_theme_font_size_override("font_size", 14)
	crumb.add_theme_color_override("font_color", UiTheme.INK_BAD)
	head.add_child(crumb)
	var t := Label.new()
	t.theme_type_variation = "Title"
	t.text = title_text
	t.add_theme_font_size_override("font_size", 50)
	head.add_child(t)
	var s := Label.new()
	s.theme_type_variation = "Body"
	s.text = sub_text
	s.add_theme_font_size_override("font_size", 19)
	s.add_theme_color_override("font_color", UiTheme.INK_2)
	s.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	s.custom_minimum_size = Vector2(560, 0)
	head.add_child(s)
	var seal := MenuPlates.tilted("wax_seal", Vector2(84, 84), -12.0)
	seal.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	top.add_child(seal)
	vb.add_child(HSeparator.new())
	return [p, vb]


func _row_buttons(vb: VBoxContainer, ok_text: String, ok: Callable, back := Callable()) -> void:
	var hb := HBoxContainer.new()
	hb.alignment = BoxContainer.ALIGNMENT_END
	hb.add_theme_constant_override("separation", 14)
	vb.add_child(hb)
	var cancel := Button.new()
	cancel.text = "Back" if back.is_valid() else "Cancel"
	cancel.theme_type_variation = "Button"
	cancel.add_theme_font_override("font", UiTheme.font("title"))
	cancel.add_theme_font_size_override("font_size", 24)
	cancel.custom_minimum_size = Vector2(170, 60)
	cancel.pressed.connect(back if back.is_valid() else _close_dialogs)
	hb.add_child(cancel)
	if ok_text == "":
		return
	var go := Button.new()
	go.text = ok_text
	go.theme_type_variation = "BigButton"
	go.add_theme_font_size_override("font_size", 28)
	go.custom_minimum_size = Vector2(250, 60)
	go.pressed.connect(ok)
	hb.add_child(go)


func _build_new_game() -> PanelContainer:
	var d := _dialog("Skirmish: New Branch", "Head Office needs a few details before your grand opening.", "FORM SK-1: BRANCH OPENING")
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
	seed_row.add_theme_constant_override("separation", 10)
	grid.add_child(seed_row)
	_seed_edit = LineEdit.new()
	_seed_edit.placeholder_text = "random"
	_seed_edit.custom_minimum_size = Vector2(250, 50)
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
	dice.theme_type_variation = "Button"
	dice.tooltip_text = "Pick a seed for me"
	dice.custom_minimum_size = Vector2(96, 50)
	dice.focus_mode = Control.FOCUS_NONE
	dice.pressed.connect(func() -> void: _seed_edit.text = str(randi() % 100000))
	seed_row.add_child(dice)
	_summary = Label.new()
	_summary.theme_type_variation = "Body"
	_summary.add_theme_color_override("font_color", UiTheme.INK_2)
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
	grid.add_theme_constant_override("h_separation", 22)
	grid.add_theme_constant_override("v_separation", 14)
	grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	vb.add_child(grid)
	return grid


func _row_label(grid: GridContainer, text: String) -> Label:
	var l := Label.new()
	l.theme_type_variation = "Heading"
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
	hb.add_theme_constant_override("separation", 10)
	grid.add_child(hb)
	var segs := HBoxContainer.new()
	segs.add_theme_constant_override("separation", 6)
	hb.add_child(segs)
	var group := ButtonGroup.new()
	for o: Array in options:
		var b := Button.new()
		b.text = String(str(o[1]))
		b.toggle_mode = true
		b.button_group = group
		b.theme_type_variation = "Segment"
		b.add_theme_font_override("font", UiTheme.font("title"))
		b.add_theme_font_size_override("font_size", 22)
		b.focus_mode = Control.FOCUS_NONE
		b.button_pressed = str(_cfg.get(key)) == str(o[0])
		b.custom_minimum_size = Vector2(118 if String(str(o[1])).length() > 2 else 62, 48)
		var value: Variant = o[0]
		b.set_meta("key", key)
		b.set_meta("value", value)
		b.pressed.connect(func() -> void:
			_cfg[key] = value
			_update_summary())
		segs.add_child(b)
	if caption != "":
		var c := Label.new()
		c.theme_type_variation = "Body"
		c.add_theme_color_override("font_color", UiTheme.INK_3)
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
	var d := _dialog("Multiplayer", "Run rival branches with colleagues. Mutual backstabbing encouraged.", "FORM MP-2: INTER-BRANCH RELATIONS")
	var vb: VBoxContainer = d[1]
	var hb := HBoxContainer.new()
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	hb.add_theme_constant_override("separation", 18)
	vb.add_child(hb)
	_mp_card(hb, "Host LAN", "mi_host", "Open a branch on your network. The AI minds empty desks.", func() -> void: _open(_host_dialog))
	_mp_card(hb, "Join LAN", "mi_join", "Walk into a colleague's branch by address.", func() -> void: _open(_join_dialog))
	var steam := _mp_card(hb, "Steam", "mi_phone", "Online with friends. Legal is still reading the contract.", Callable())
	steam.disabled = true
	var soon := Label.new()
	soon.theme_type_variation = "PillText"
	soon.text = "COMING SOON"
	soon.add_theme_font_size_override("font_size", 14)
	soon.add_theme_color_override("font_color", UiTheme.INK_BAD)
	soon.add_theme_stylebox_override("normal", UiTheme.pill(UiTheme.WARN, Vector4(10, 2, 10, 3), true))
	soon.position = Vector2(14, 14)
	soon.rotation = deg_to_rad(-4)
	soon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	steam.add_child(soon)
	_row_buttons(vb, "", Callable())
	return d[0]


func _mp_card(parent: Control, title: String, icon_name: String, text: String, action: Callable) -> Button:
	var b := Button.new()
	b.name = title.replace(" ", "")
	b.theme_type_variation = "ToolCard"
	b.custom_minimum_size = Vector2(230, 270)
	b.focus_mode = Control.FOCUS_NONE
	if action.is_valid():
		b.pressed.connect(action)
	var vb := VBoxContainer.new()
	vb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vb.offset_left = 16
	vb.offset_right = -16
	vb.offset_top = 16
	vb.offset_bottom = -16
	vb.add_theme_constant_override("separation", 8)
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(vb)
	var s := MenuPlates.socket(icon_name, 104.0)
	s.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	vb.add_child(s)
	var t := Label.new()
	t.theme_type_variation = "Heading"
	t.text = title
	t.add_theme_font_size_override("font_size", 28)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(t)
	var l := Label.new()
	l.theme_type_variation = "Body"
	l.text = text
	l.add_theme_font_size_override("font_size", 16)
	l.add_theme_color_override("font_color", UiTheme.INK_2)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.custom_minimum_size = Vector2(196, 0)
	vb.add_child(l)
	if not action.is_valid():
		vb.modulate.a = 0.62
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
	var d := _dialog("Host a LAN game", "Open a branch for colleagues on your network (port %d). The AI minds empty desks until they arrive." % EnetLinks.DEFAULT_PORT,
		"FORM MP-2a: OPEN HOUSE")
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
	var d := _dialog("Join a LAN game", "Enter the host's address. Bring your own stapler.", "FORM MP-2b: VISITOR PASS")
	var vb: VBoxContainer = d[1]
	_address = LineEdit.new()
	_address.text = "127.0.0.1"
	_address.placeholder_text = "192.168.1.20"
	_address.custom_minimum_size = Vector2(0, 64)
	_address.add_theme_font_override("font", UiTheme.font("title"))
	_address.add_theme_font_size_override("font_size", 30)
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
	var d := _dialog("Career", "Your career path is being drafted by a committee. It will be ready next quarter (any quarter now).", "FORM CR-0: PENDING")
	var vb: VBoxContainer = d[1]
	var img := TextureRect.new()
	img.texture = UiTheme.paint_tex("mi_career")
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


## Show or hide the front page (the logo and menu column, the Imp and his bubble).
func _set_front(on: bool) -> void:
	_column.visible = on
	_stage.visible = on
	_foot.visible = on
	_scrim.visible = not on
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
	(func() -> void:
		MenuFx.fit(dialog, size)
		MenuFx.flutter_in(dialog)).call_deferred()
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
## credits, career, settings[:TAB], continue (the newest save's photo next to Continue), quit (the
## pink slip that asks first).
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
		"quit":
			_confirm_quit()
		"continue":
			var cont: Button = _menu.get_node("Continue")
			_polaroid.visible = cont.visible
			if cont.visible:
				cont.mouse_entered.emit()


func _process(delta: float) -> void:
	_t += delta
	_layout()
	# The Imp breathes and bobs, hops when he has something new to say, and goes back to presenting
	# the menu when nothing is pointed at; every so often he has a new joke.
	_mascot_kick = maxf(0.0, _mascot_kick - delta * 2.4)
	_mascot.rotation = sin(_t * 1.3) * 0.012 + sin(_t * 16.0) * 0.03 * _mascot_kick
	_mascot.position.y = STAGE.y - 840 + sin(_t * 2.0) * 5.0 - 18.0 * sin(_mascot_kick * PI)
	_mascot.scale = Vector2(1.0, 1.0 + sin(_t * 2.0 + 0.6) * 0.006)
	if _hovered == "" and _t > _pose_until and _mascot.texture != UiTheme.paint_tex("mascot_present"):
		_mascot.texture = UiTheme.paint_tex("mascot_present")
	for d: Control in _dialogs.get_children():
		if d.visible:
			MenuFx.fit(d, size)  # (the window may have been resized)
	var want: Button = null
	if _hovered == "":
		for b: Button in _menu.get_children():
			if b.visible:
				want = b
				break
	if want != _lit:
		if _lit:
			MenuPlates.set_lit(_lit, false)
		_lit = want
		if _lit:
			MenuPlates.set_lit(_lit, true)
	_quip_t += delta
	if _hovered == "" and _quip_t > QUIP_EVERY and _stage.visible:
		_next_quip()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.physical_keycode == KEY_ESCAPE:
		if _host_dialog.visible or _join_dialog.visible:
			_open(_multi_dialog)
		else:
			_close_dialogs()
		get_viewport().set_input_as_handled()
