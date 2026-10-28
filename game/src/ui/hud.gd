class_name Hud
extends UiRoot
## In-game HUD, laid out like Dungeon Keeper 2's (a slim top bar and one bottom console, and an
## otherwise clean view of the dungeon), painted as the furniture of a demonic CEO's office
## (UiTheme: oxblood lacquer and brass, paper cards). Reads the client mirror only; tools go
## through the HandController.
##
##   top bar ........ a chunky lacquer bar with a brass rail: the logo and branch plate, the
##                    resources as big painted icons with numbers in the display face (ResourceBar),
##                    the Boss's portrait, painted health meter and uptime, the audit countdown
##                    (BranchStatus), game speed and the handbook / coffee break glyph buttons
##   info line ...... a paper sign hanging under the bar's middle: the tool in hand and its hint,
##                    or what the pointer is on (a creature, a room) in one line
##   console ........ the lacquer desk, everything inside it: left the site plan in a square brass
##                    well (Minimap); then a column of lacquer nav plates with icons (CommandPanel:
##                    Rooms, Spells, Traps, Staff = RosterPanel, Goals = objectives_slot) beside two
##                    rows of paper tool tiles on the leather; right the memo ticker (a sunken groove:
##                    the alert badges (WarningsStrip), Head Office's newest memo and the fax,
##                    NoticeLog) over the file box: the creature or room under the pointer or picked
##                    (CreatureCard: a personnel file with a polaroid; RoomCard), else a digest of the
##                    goals (GoalsDigest), all on paper. The file box takes the width the tray
##                    leaves. The hand's creatures sit on a brass plate on the console's rail.
##   in the world ... edge arrows and rings (AlertLayer), event banners (EventBanner) under the
##                    info line, Head Office's subtitles over the console, the tutorial's pointer
##   modal .......... help (F1), the pause menu (Esc), the results screen; debug overlay (F3)
##
## For pointers at the HUD (tutorial, campaign unlocks): command_button(kind, id) and
## console_tab(name).

signal quit_to_menu
signal play_again

## Seconds between your branch closing (or winning) and the results screen.
const RESULTS_DELAY := 2.5
## Seconds the pointer rests on a room before its card shows.
const ROOM_HOVER_SEC := 0.45
## The fog is everywhere: its Uncharted card waits for a longer rest of the pointer.
const FOG_HOVER_SEC := 1.4
## Layout, in 1920x1080 design units: the top bar's height, the console's height (everything in
## the console sits inside it), the site plan's well padding, the file box's width (it takes what
## the tray leaves, within these), the screen-edge margin, the console's inner padding (top: under
## its brass rail).
const TOP_H := 64.0
const CONSOLE_H := 264.0
const MAP_PAD := 15.0
const DETAIL_W := 470.0
const DETAIL_MIN_W := 420.0
const DETAIL_MAX_W := 540.0
const EDGE := 12.0
## The memo ticker's height (over the file box).
const TICKER_H := 46.0
const CONSOLE_TOP := 18.0
const CONSOLE_BOTTOM := 10.0
## The site plan: the square well's side (the console's inner height).
const MAP_W := CONSOLE_H - CONSOLE_TOP - CONSOLE_BOTTOM
const MAP_PX := MAP_W - MAP_PAD * 2.0
## Narrower than this (a big UI scale), the nav sidebar folds to icons.
const NAV_FOLD_W := 1700.0

var client: Client
var hand: HandController
## Creature picked on the Staff tab; the file box shows it when nothing is hovered.
var selected_id := -1

var tooltip: UiTooltip
var resources: ResourceBar
var commands: CommandPanel
var minimap: Minimap
var roster: RosterPanel
var card: CreatureCard
var notices: NoticeLog
var pause_menu: PauseMenu
var status: BranchStatus
var banners: EventBanner
var results: ResultsScreen
var warnings: WarningsStrip
var alerts: AlertLayer
var room_card: RoomCard
var digest: GoalsDigest
## The Goals tab's row of objectives panels (the mission checklist, Orientation Day, "What now?").
var objectives_slot: HBoxContainer
## Room card pinned by clicking a room ((-1, -1): none).
var pinned_room := Vector2i(-1, -1)
var _room_hover := Vector2i(-1, -1)
var _room_hover_time := 0.0

var _top: PanelContainer
var _console_bg: Panel
var _console: HBoxContainer
var _map_frame: PanelContainer
## The console's right column: the ticker over the file box.
var _right: VBoxContainer
## The creatures in your hand, in the leather between the site plan and the tray (when there's room).
var _hand_box: PanelContainer
var _hand_grid: HBoxContainer
var _hand_caption: Label
var _hand_sig := ""
var _speed: GameSpeedWidget
var _speed_slot: Control
var _plate: PanelContainer
## The info line (it was the hand's mode banner).
var _banner: PanelContainer
var _banner_icon: TextureRect
var _banner_title: Label
var _banner_hint: Label
var _info_tile := Vector2i(-1, -1)
var _info_room: Dictionary = {}
var _info_timer := 0.0
## Dev: show this creature in the info line as if hovered (--ui-info).
var _info_override := -1
var _branch: Label
var _help: Control
var _debug: Label
var _connecting: PanelContainer
var _connect_label: Label
var _not_ready_time := 0.0
var _results_at := -1.0
var _results_shown := false
## QA: the open "Terminate ...?" box (one at a time).
var _fire_box: Hell95Dialog


func setup(c: Client, hand_controller: HandController) -> void:
	client = c
	if pause_menu:
		pause_menu.client = c  # QA
	hand = hand_controller
	client.notice.connect(show_notice)
	client.events_applied.connect(_on_events)
	client.desync.connect(func(t: int) -> void: show_notice("Desync at tick %d!" % t))
	client.alert.connect(_on_alert)
	hand.mode_changed.connect(func(_m: int, _r: int) -> void: _update_banner())
	hand.tile_clicked.connect(_on_tile_clicked)
	hand.fire_asked.connect(ask_fire)  # QA: firing needs a Yes
	resources.setup(client, tooltip)
	commands.setup(client, hand, tooltip)
	minimap.setup(client, hand)
	roster.setup(client, hand, tooltip)
	banners.watch(client)  # corporate events and discoveries (Explore)
	status.setup(client, tooltip)
	warnings.setup(client, tooltip)
	notices.tooltip = tooltip
	_speed.use_tooltip(tooltip)
	# COMBAT: sides readouts over fights and rival keepers' calls (fight_readout.gd, rival_card.gd).
	FightReadout.mount(self)
	RivalCard.mount(self)
	tooltip.attach(_plate, func() -> Dictionary:
		var me := client.my_faction()
		return {"title": me.display_name if me else "Your branch", "icon": UiTheme.texture("res://assets/ui/logo_small.png"),
			"body": "Your franchise of Hell, Inc. Head Office expects growth."})
	MutatorPills.mount(_plate, client, tooltip)  # REPLAY: the match's mutators next to the branch plate


func _ready() -> void:
	_build_top()
	_build_banner()

	banners = EventBanner.new()
	_place(banners, Control.PRESET_CENTER_TOP, Vector2(0, 150), Control.GROW_DIRECTION_BOTH, Control.GROW_DIRECTION_END)
	banners.jump.connect(jump_to)
	add_child(banners)

	_build_console()
	add_child(RequestCard.new())  # DRAMA: Head Office requests, a toast under the top bar

	_help = _build_help()
	_help.visible = false
	add_child(_help)

	_debug = Label.new()
	_debug.position = Vector2(20, 120)
	_debug.add_theme_color_override("font_color", Color(1, 1, 1, 0.9))
	_debug.add_theme_color_override("font_outline_color", Color.BLACK)
	_debug.add_theme_constant_override("outline_size", 6)
	_debug.add_theme_font_size_override("font_size", 16)
	_debug.visible = false
	add_child(_debug)

	_connecting = PanelContainer.new()
	_connecting.theme_type_variation = "CardRaised"
	_connecting.add_theme_stylebox_override("panel", UiTheme.raised(28, 18))
	_place(_connecting, Control.PRESET_CENTER, Vector2.ZERO, Control.GROW_DIRECTION_BOTH, Control.GROW_DIRECTION_BOTH)
	var cv := VBoxContainer.new()
	cv.add_theme_constant_override("separation", 16)
	_connecting.add_child(cv)
	var crow := HBoxContainer.new()
	crow.add_theme_constant_override("separation", 14)
	cv.add_child(crow)
	var spin := HellosSpinner.new()
	spin.custom_minimum_size = Vector2(40, 40)
	crow.add_child(spin)
	_connect_label = Label.new()
	_connect_label.theme_type_variation = "Heading"
	_connect_label.text = "Connecting to Head Office…"
	_connect_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	crow.add_child(_connect_label)
	var cancel := Button.new()
	cancel.theme_type_variation = "GhostButton"
	cancel.text = "Back to the main menu"
	cancel.pressed.connect(func() -> void: quit_to_menu.emit())
	cv.add_child(cancel)
	_connecting.visible = false
	add_child(_connecting)

	# Over the bars (its arrows are clickable), under the tooltip and the menus.
	alerts = AlertLayer.new()
	alerts.jump.connect(jump_to)
	add_child(alerts)
	alerts.pinged.connect(minimap.ping)

	tooltip = UiTooltip.new()
	add_child(tooltip)

	pause_menu = PauseMenu.new()
	pause_menu.visible = false
	pause_menu.client = client  # QA: lists the match's mutators (setup() sets it too)
	pause_menu.quit_to_menu.connect(func() -> void: quit_to_menu.emit())
	pause_menu.settings_changed.connect(_on_settings_changed)
	add_child(pause_menu)

	results = ResultsScreen.new()
	results.visible = false
	results.z_index = 5
	results.play_again.connect(func() -> void: play_again.emit())
	results.quit_to_menu.connect(func() -> void: quit_to_menu.emit())
	add_child(results)


## The slim top bar: logo and branch plate, resources, the Boss and audits, speed and menus.
func _build_top() -> void:
	_top = PanelContainer.new()
	_top.name = "TopBar"
	_top.add_theme_stylebox_override("panel", UiTheme.topbar_panel())
	_top.mouse_filter = Control.MOUSE_FILTER_STOP
	_top.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_top.offset_left = 0
	_top.offset_right = 0
	_top.offset_top = 0
	_top.offset_bottom = TOP_H
	add_child(_top)
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 10)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_top.add_child(bar)
	# The branch's name plate, with the company's devil medallion.
	_plate = PanelContainer.new()
	_plate.add_theme_stylebox_override("panel", UiTheme.paint("logo_plate", Vector4(58, 6, 26, 8)))
	_plate.custom_minimum_size = Vector2(0, 50)
	_plate.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_plate.mouse_filter = Control.MOUSE_FILTER_STOP
	bar.add_child(_plate)
	var plate_row := HBoxContainer.new()
	plate_row.add_theme_constant_override("separation", 8)
	plate_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_plate.add_child(plate_row)
	var plate_text := VBoxContainer.new()
	plate_text.add_theme_constant_override("separation", -2)
	plate_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plate_row.add_child(plate_text)
	_branch = Label.new()
	_branch.theme_type_variation = "Title"
	_branch.add_theme_font_size_override("font_size", 25)
	_branch.add_theme_color_override("font_color", UiTheme.TEXT)
	_branch.text = "Branch"
	plate_text.add_child(_branch)
	bar.add_child(_rule(4))

	resources = ResourceBar.new()
	resources.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.add_child(resources)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_child(spacer)
	status = BranchStatus.new()
	status.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.add_child(status)
	# Game speed (single player; MENUS): a child of the HUD itself, kept over this placeholder.
	_speed_slot = Control.new()
	_speed_slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_speed_slot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.add_child(_speed_slot)
	bar.add_child(_corner_button("?", "Employee handbook (F1)", toggle_help, "hud_glyph_help"))
	bar.add_child(_corner_button("II", "Coffee break (Esc)", open_pause, "hud_glyph_menu"))
	_speed = GameSpeedWidget.new()
	_speed.name = "GameSpeed"
	add_child(_speed)


## A gap in the header (the lacquer needs no rules).
func _rule(h: float) -> Control:
	var r := Control.new()
	r.custom_minimum_size = Vector2(6, h)
	r.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


## The bottom console, the workspace: the Site Plan widget, the nav and its page, the memo toasts
## and the file box.
func _build_console() -> void:
	_console_bg = Panel.new()
	_console_bg.name = "Console"
	_console_bg.add_theme_stylebox_override("panel", UiTheme.console_panel())
	_console_bg.mouse_filter = Control.MOUSE_FILTER_STOP
	_console_bg.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_console_bg.offset_left = 0
	_console_bg.offset_right = 0
	_console_bg.offset_top = -CONSOLE_H
	_console_bg.offset_bottom = 0
	add_child(_console_bg)

	# The site plan: a square sunken brass-rimmed well at the console's left end.
	_map_frame = PanelContainer.new()
	_map_frame.name = "SitePlan"
	_map_frame.add_theme_stylebox_override("panel", UiTheme.paint("well", Vector4(MAP_PAD, MAP_PAD, MAP_PAD, MAP_PAD)))
	_map_frame.mouse_filter = Control.MOUSE_FILTER_STOP
	_map_frame.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_map_frame.offset_left = EDGE
	_map_frame.offset_right = EDGE + MAP_W
	_map_frame.offset_bottom = -CONSOLE_BOTTOM
	_map_frame.offset_top = -CONSOLE_BOTTOM - MAP_W
	add_child(_map_frame)
	minimap = Minimap.new()
	minimap.custom_minimum_size = Vector2(MAP_PX, MAP_PX)
	_map_frame.add_child(minimap)

	_console = HBoxContainer.new()
	_console.add_theme_constant_override("separation", 14)
	_console.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_console.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_console.offset_left = EDGE + MAP_W + 14
	_console.offset_right = -EDGE
	_console.offset_top = -CONSOLE_H + CONSOLE_TOP
	_console.offset_bottom = -CONSOLE_BOTTOM
	add_child(_console)

	commands = CommandPanel.new()
	commands.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_console.add_child(commands)

	roster = RosterPanel.new()
	roster.commands = commands
	roster.creature_clicked.connect(select_creature)
	var staff_scroll := _page_scroll()
	staff_scroll.add_child(roster)
	commands.set_page(CommandPanel.Tab.STAFF, staff_scroll)
	roster.size_flags_horizontal = Control.SIZE_SHRINK_CENTER | Control.SIZE_EXPAND

	var goals_scroll := _page_scroll()
	goals_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	objectives_slot = HBoxContainer.new()
	objectives_slot.name = "Objectives"
	objectives_slot.add_theme_constant_override("separation", 12)
	objectives_slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	objectives_slot.size_flags_horizontal = Control.SIZE_SHRINK_CENTER | Control.SIZE_EXPAND
	goals_scroll.add_child(objectives_slot)
	commands.set_page(CommandPanel.Tab.GOALS, goals_scroll)

	# The hand: a brass name plate standing on the console's rail over the nav, the held
	# creatures' portraits on it.
	_hand_box = PanelContainer.new()
	_hand_box.name = "InHand"
	_hand_box.add_theme_stylebox_override("panel", UiTheme.paint("plate", Vector4(16, 6, 22, 7)))
	_hand_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hand_box.visible = false
	add_child(_hand_box)
	var hand_row := HBoxContainer.new()
	hand_row.add_theme_constant_override("separation", 8)
	hand_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hand_box.add_child(hand_row)
	var hand_ic := TextureRect.new()
	hand_ic.texture = UiTheme.paint_tex("hud_hand") if UiTheme.paint_tex("hud_hand") else UiTheme.icon("hand")
	hand_ic.custom_minimum_size = Vector2(34, 34)
	hand_ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	hand_ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	hand_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hand_row.add_child(hand_ic)
	_hand_caption = Label.new()
	_hand_caption.theme_type_variation = "Value"
	_hand_caption.add_theme_font_size_override("font_size", 20)
	_hand_caption.add_theme_color_override("font_color", UiTheme.GOLD)
	_hand_caption.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hand_row.add_child(_hand_caption)
	_hand_grid = HBoxContainer.new()
	_hand_grid.add_theme_constant_override("separation", -10)
	_hand_grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hand_row.add_child(_hand_grid)

	_right = VBoxContainer.new()
	_right.custom_minimum_size = Vector2(DETAIL_W, 0)
	_right.add_theme_constant_override("separation", 8)
	_right.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_console.add_child(_right)
	# The ticker: a sunken brass-rimmed groove with the alert badges, Head Office's newest memo and
	# the fax machine (the memo history).
	var ticker := PanelContainer.new()
	ticker.name = "Ticker"
	ticker.add_theme_stylebox_override("panel", UiTheme.paint("hud_ticker", Vector4(10, 3, 6, 3)))
	ticker.custom_minimum_size = Vector2(0, TICKER_H)
	ticker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_right.add_child(ticker)
	notices = NoticeLog.new()
	notices.jump.connect(jump_to)
	ticker.add_child(notices)
	warnings = WarningsStrip.new()
	warnings.jump.connect(jump_to)
	notices.add_child(warnings)
	notices.move_child(warnings, 0)
	var box := Control.new()
	box.name = "File"
	box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_right.add_child(box)

	digest = GoalsDigest.new()
	digest.add_theme_stylebox_override("panel", UiTheme.paint("card", Vector4(18, 12, 18, 10)))
	UiTheme.paper(digest)
	digest.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	digest.watch(objectives_slot)
	digest.open_goals.connect(func() -> void: commands.show_tab(CommandPanel.Tab.GOALS))
	box.add_child(digest)
	card = CreatureCard.new()
	card.add_theme_stylebox_override("panel", UiTheme.paint("card", Vector4(14, 12, 16, 10)))
	UiTheme.paper(card)
	card.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	card.visible = false
	card.closed.connect(func() -> void:
		selected_id = -1
		roster.selected_id = -1)
	box.add_child(card)
	room_card = RoomCard.new()
	room_card.add_theme_stylebox_override("panel", UiTheme.paint("card", Vector4(16, 12, 16, 10)))
	UiTheme.paper(room_card)
	room_card.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	room_card.visible = false
	room_card.closed.connect(func() -> void: pinned_room = Vector2i(-1, -1))
	box.add_child(room_card)


## The creatures in your hand, like the hand panel of Dungeon Keeper 2: an avatar stack on the
## console's edge, over the nav sidebar.
func _update_hand(me: Faction) -> void:
	var held: Array = me.hand if me else []
	_hand_box.visible = not held.is_empty()
	if not _hand_box.visible:
		return
	var sig := str(held)
	if sig != _hand_sig:
		_hand_sig = sig
		for ch in _hand_grid.get_children():
			ch.queue_free()
		for id: int in held:
			var c := client.state.get_creature(id)
			if not c:
				continue
			var pic := TextureRect.new()
			pic.texture = UiTheme.portrait(c.kind)
			pic.custom_minimum_size = Vector2(40, 40)
			pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_hand_grid.add_child(pic)
		_hand_caption.text = "%d / %d" % [held.size(), Defs.HAND_CAPACITY]
	var sz := _hand_box.get_combined_minimum_size()
	_hand_box.size = sz
	var inv := get_global_transform().affine_inverse()
	var at := inv * commands.get_global_rect().position
	_hand_box.position = Vector2(at.x, size.y - CONSOLE_H - sz.y + 8)


func _page_scroll() -> ScrollContainer:
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	sc.mouse_filter = Control.MOUSE_FILTER_PASS
	return sc


## Anchor a control at a preset with an offset, growing in the given directions.
func _place(c: Control, preset: Control.LayoutPreset, at: Vector2, grow_h: int, grow_v: int) -> void:
	c.set_anchors_preset(preset)
	c.grow_horizontal = grow_h
	c.grow_vertical = grow_v
	c.offset_left = at.x
	c.offset_right = at.x
	c.offset_top = at.y
	c.offset_bottom = at.y


## A square lacquer button on the top bar: its painted glyph, else the text in the display face.
func _corner_button(text: String, tip: String, action: Callable, glyph := "") -> Button:
	var b := Button.new()
	var tex := UiTheme.paint_tex(glyph) if glyph != "" else null
	if tex:
		b.icon = tex
		b.expand_icon = true
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.add_theme_constant_override("icon_max_width", 28)
	else:
		b.text = text
		b.add_theme_font_size_override("font_size", 22)
	b.focus_mode = Control.FOCUS_NONE
	b.theme_type_variation = "IconButton"
	b.custom_minimum_size = Vector2(48, 48)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.pressed.connect(action)
	tooltip_later(b, tip)
	return b


func tooltip_later(b: Control, text: String) -> void:
	# Tooltip is created after the corner buttons; hook up on the next frame.
	(func() -> void: tooltip.attach(b, func() -> Dictionary: return {"title": text})).call_deferred()


# --- Pointing at the HUD (tutorial, campaign unlocks) ------------------------------------------

## The console button for a room, spell, trap or staff type (kind "room" | "spell" | "trap" |
## "staff", id = the Defs enum value; room -1 = Sell, trap -1 = Dismantle), or null. It may sit
## on a tab that isn't open: check is_visible_in_tree() and point at console_tab() instead.
func command_button(kind: String, id: int) -> Control:
	match kind:
		"room":
			return commands._room_btns.get(id)
		"spell":
			for b in commands._spell_btns:
				if int(b.get_meta("spell")) == id:
					return b
		"trap":
			return commands._trap_btns.get(id)
		"staff":
			return roster._rows.get(id, {}).get("button")
	return null


## A console tab plate by name: "rooms", "spells", "traps", "staff", "goals" ("map": the site
## plan), or null.
func console_tab(tab_name: String) -> Control:
	if tab_name == "map":
		return _map_frame
	return commands.tab_button(tab_name)


## Open a console tab by name (or index).
func show_console_tab(tab: Variant) -> void:
	if tab is int or (tab is String and String(tab).is_valid_int()):
		commands.show_tab(clampi(int(tab), 0, CommandPanel.Tab.size() - 1))
		return
	for i in CommandPanel.TABS.size():
		if String(CommandPanel.TABS[i][2]) == String(tab):
			commands.show_tab(i)


# --- The info line -----------------------------------------------------------------------------

func _build_banner() -> void:
	_banner = PanelContainer.new()
	_banner.name = "InfoLine"
	_banner.add_theme_stylebox_override("panel", UiTheme.paint("sign" if UiTheme.paint_tex("sign") else "tooltip", Vector4(30, 12, 34, 10)))
	UiTheme.paper(_banner)
	_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_place(_banner, Control.PRESET_CENTER_TOP, Vector2(0, TOP_H - 4), Control.GROW_DIRECTION_BOTH, Control.GROW_DIRECTION_END)
	add_child(_banner)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 10)
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner.add_child(hb)
	_banner_icon = TextureRect.new()
	_banner_icon.custom_minimum_size = Vector2(36, 36)
	_banner_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_banner_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_banner_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(_banner_icon)
	_banner_title = Label.new()
	_banner_title.theme_type_variation = "Title"
	_banner_title.add_theme_font_size_override("font_size", 23)
	_banner_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hb.add_child(_banner_title)
	var dot := Label.new()
	dot.text = "–"
	dot.theme_type_variation = "Title"
	dot.add_theme_font_size_override("font_size", 22)
	dot.add_theme_color_override("font_color", UiTheme.INK_3)
	dot.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hb.add_child(dot)
	_banner_hint = Label.new()
	_banner_hint.theme_type_variation = "Bold"
	_banner_hint.add_theme_font_size_override("font_size", 18)
	_banner_hint.add_theme_color_override("font_color", UiTheme.INK_2)
	_banner_hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hb.add_child(_banner_hint)
	_banner.visible = false


func _update_banner() -> void:
	if not hand or not client or not client.is_ready():
		return
	var info := _info()
	_banner.visible = not info.is_empty()
	if info.is_empty():
		return
	_banner_icon.texture = info[0]
	if _banner_title.text != info[1] or _banner_hint.text != info[2]:
		_banner_title.text = info[1]
		_banner_hint.text = info[2]
		_banner.reset_size()
		_banner.offset_left = -_banner.size.x / 2.0
		_banner.offset_right = _banner.size.x / 2.0


## What the info line says: [icon, title, rest] or [] for nothing. The tool in hand first, then
## what the pointer is on, then the creatures in the hand.
func _info() -> Array:
	var me := client.my_faction()
	var held := me.hand.size() if me else 0
	match hand.mode:
		HandController.Mode.BUILD:
			return [UiCatalog.room_icon(hand.build_room), "Build " + UiCatalog.room_name(hand.build_room),
				"Drag on your claimed floor  ·  %d gold per tile  ·  Right-click to stop" % Mutators.room_cost_of(client.state, hand.build_room)]
		HandController.Mode.SELL:
			return [UiTheme.icon("sell"), "Sell Rooms", "Drag over your rooms  ·  %d%% refund  ·  Right-click to stop" % int(Defs.SELL_REFUND * 100)]
		HandController.Mode.SUMMON:
			var cost := Defs.summon_imp_cost(client.state.count_creatures(client.faction, Defs.Creature.IMP))
			return [UiTheme.icon("spell_summon_imp"), "Summon Imp", "Click on your territory  ·  %d souls  ·  Right-click to stop" % cost]
		HandController.Mode.SPELL:
			var s := hand.spell
			return [UiCatalog.spell_icon(s), UiCatalog.spell_name(s),
				"%s  ·  %d souls  ·  Right-click to stop" % [UiCatalog.spell_how(s).trim_suffix("."), UiCatalog.spell_cost(s, client)]]
		HandController.Mode.TRAP:
			return [UiCatalog.trap_icon(hand.trap_kind), "Order: " + UiCatalog.trap_name(hand.trap_kind),
				"Click on your claimed floor%s  ·  %d crafting points  ·  Right-click to stop" % [
				" (a 1-wide corridor)" if Defs.is_door(hand.trap_kind) else "", int(Defs.trap_prop(hand.trap_kind, "craft"))]]
		HandController.Mode.DISMANTLE:
			return [UiTheme.icon("sell"), "Dismantle",
				"Click on your trap or door  ·  %d%% of its crafting points back  ·  Right-click to stop" % int(Defs.TRAP_REFUND * 100)]
	var hovered := _info_override if _info_override >= 0 else hand.hover_creature
	var c := client.state.get_creature(hovered) if hovered >= 0 else null
	if c:
		return [UiTheme.portrait(c.kind), ProfileRows.display_name(c), creature_line(client, c)]  # DRAMA: names
	if held > 0 and hand.mode == HandController.Mode.HAND and hand.fire_target(hand.hover_tile) >= 0:
		# QA: the portal under a held employee: say what a drop does there.
		var top := client.state.get_creature(int(me.hand.back()))
		return [UiTheme.icon("drama_fired"), "Drop here to fire %s" % ProfileRows.display_name(top),
			"Head Office asks first  ·  Right-click elsewhere on your territory to put them down"]
	var room := _hover_room()
	if not room.is_empty():
		var parts: Array[String] = []
		if String(room.get("sub", "")) != "":
			parts.append(String(room["sub"]))
		var bar: Array = room.get("bar", [])
		if not bar.is_empty():
			parts.append(String(bar[2]))
		var lines: Array = room.get("lines", [])
		if parts.size() < 2 and not lines.is_empty():
			parts.append(String(lines[0][1]))
		return [room.get("icon"), String(room.get("title", "")), "  ·  ".join(parts)]
	if held > 0:
		return [UiTheme.icon("hand"), "Holding %d / %d" % [held, Defs.HAND_CAPACITY],
			"Right-click on your territory to drop one  ·  Grab more on the Staff tab"]
	return []


## One line about a creature: "Lv 3  ·  Working in the Workshop  ·  Grumpy  ·  Owed 40 gold".
static func creature_line(c_client: Client, c: Creature) -> String:
	var parts: Array[String] = ["Lv %d" % c.level, UiCatalog.activity(c)]
	if ProfileRows.info_part(c) != "":
		parts.insert(1, ProfileRows.info_part(c))  # DRAMA: job title and traits
	var st := c_client.state
	if c.faction == Defs.NEUTRAL:
		parts.append("Heavenly field office" if Defs.is_hero(c.kind) else "Unaffiliated")
	elif Defs.is_hero(c.kind):
		parts.append("Heaven")
	elif c.faction != c_client.faction and c.faction >= 0 and c.faction < st.factions.size():
		parts.append(st.factions[c.faction].display_name)
	var max_hp := Defs.max_hp(c.kind, c.level)
	if c.hp < max_hp:
		parts.append("HP %d / %d" % [c.hp, max_hp] if c.hp > 0 else "Knocked out")
	if c.faction == c_client.faction and Defs.creature_prop(c.kind, "needs"):
		parts.append("Mood: " + UiCatalog.mood_word(c.mood).to_lower())
	if c.owed > 0:
		parts.append("Owed %d gold" % c.owed)
	return "  ·  ".join(parts)


## The room, portal or point of interest under the pointer (cached; rooms can be big).
func _hover_room() -> Dictionary:
	if hand.mode != HandController.Mode.HAND or hand.hover_creature >= 0:
		return {}
	var t := hand.hover_tile
	var g := client.state.grid
	if not g.in_bounds(t) or not Explore.known(client.state, client.faction, g.idx(t)):
		return {}
	if g.get_room(t) == Defs.Room.NONE and g.get_kind(t) != Defs.Tile.PORTAL and not RoomInfo.has_poi_card(client, t):
		return {}
	_info_timer -= get_process_delta_time()
	if t != _info_tile or _info_timer <= 0.0:
		_info_tile = t
		_info_timer = 0.3
		_info_room = RoomInfo.describe(client, t)
	return _info_room


## The Employee Handbook (F1): a "Keyboard shortcuts" sheet, each key as a key cap.
func _build_help() -> Control:
	var memo := PanelContainer.new()
	memo.theme_type_variation = "CardRaised"
	memo.add_theme_stylebox_override("panel", UiTheme.paper_raised(30))
	UiTheme.paper(memo)
	memo.set_anchors_preset(Control.PRESET_CENTER)
	memo.grow_horizontal = Control.GROW_DIRECTION_BOTH
	memo.grow_vertical = Control.GROW_DIRECTION_BOTH
	memo.custom_minimum_size = Vector2(640, 0)
	memo.mouse_filter = Control.MOUSE_FILTER_STOP
	memo.z_index = 1  # over the narrator's subtitles
	memo.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed:
			memo.visible = false)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	memo.add_child(vb)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 12)
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(head)
	var ic := TextureRect.new()
	ic.texture = UiTheme.kpi_icon("research")
	ic.custom_minimum_size = Vector2(44, 44)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_child(ic)
	var titles := VBoxContainer.new()
	titles.add_theme_constant_override("separation", -2)
	titles.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_child(titles)
	var crumb := Label.new()
	crumb.theme_type_variation = "Caption"
	crumb.text = "EMPLOYEE HANDBOOK  ›  CHAPTER 666"
	titles.add_child(crumb)
	var title := Label.new()
	title.theme_type_variation = "Title"
	title.text = "Keyboard shortcuts"
	title.add_theme_font_size_override("font_size", 30)
	titles.add_child(title)
	vb.add_child(HSeparator.new())
	var rows := [
		["Left drag", "mark earth or gold to dig"],
		["Left click", "pick up your creature / room info"],
		["Right click", "drop / slap a creature"],
		["Staff tab", "click: grab one, shift: grab many"],
		[Keybinds.label(&"tool_summon"), "Summon Imp"],
		[_room_keys_text(), "build rooms (drag on floor)"],
		[_room_keys_text(true), "the office floor: HR to Servers"],
		[Keybinds.label(&"tool_sell"), "sell rooms"],
		["Spells / Traps tabs", "cast, order traps and doors"],
		[_first_key(&"next_tab"), "switch command tab"],
		["Memos, badges", "click to go there"],
		["%s / middle drag" % _keys_of([&"cam_forward", &"cam_left", &"cam_back", &"cam_right"], ""), "move the camera"],
		["Wheel / %s" % _keys_of([&"cam_rotate_left", &"cam_rotate_right"], " "), "zoom / rotate"],
		[_first_key(&"cam_home"), "back to the Boss"],
		["Esc", "cancel tool / coffee break"],
		["%s  %s" % [_first_key(&"handbook"), _first_key(&"debug")], "this memo / debug"],
	]
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 18)
	grid.add_theme_constant_override("v_separation", 7)
	grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(grid)
	for r: Array in rows:
		var keys := HBoxContainer.new()
		keys.add_theme_constant_override("separation", 4)
		keys.custom_minimum_size = Vector2(200, 0)
		keys.alignment = BoxContainer.ALIGNMENT_END
		keys.mouse_filter = Control.MOUSE_FILTER_IGNORE
		grid.add_child(keys)
		var cap := PanelContainer.new()
		cap.theme_type_variation = "Kbd"
		cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
		keys.add_child(cap)
		var k := Label.new()
		k.theme_type_variation = "KbdText"
		k.text = r[0]
		k.add_theme_font_size_override("font_size", 14)
		cap.add_child(k)
		var d := Label.new()
		d.theme_type_variation = "Body"
		d.text = r[1]
		d.add_theme_font_size_override("font_size", 17)
		d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		d.custom_minimum_size = Vector2(360, 0)
		d.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(d)
	var foot := Label.new()
	foot.theme_type_variation = "TextMuted"
	foot.text = "Click to close. Failure to comply will be noted on your record."
	foot.add_theme_font_size_override("font_size", 14)
	foot.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(foot)
	return memo


## The primary key of a Keybinds action ("—" when unbound).
static func _first_key(action: StringName) -> String:
	var ks := Keybinds.keys(action)
	return Keybinds.key_name(ks[0] if not ks.is_empty() else KEY_NONE)


## Several actions' primary keys joined ("WASD", "Q E").
static func _keys_of(actions: Array, sep: String) -> String:
	var names: Array[String] = []
	for a: StringName in actions:
		names.append(_first_key(a))
	return sep.join(names)


## The room hotkeys as the player has bound them, as compact ranges ("2 - 6, 8"); with shift,
## the ones on Shift ("Shift+2 - 5").
static func _room_keys_text(shift := false) -> String:
	var keys: Array = []
	for room: int in HandController.ROOM_ACTIONS:
		var ks := Keybinds.keys(HandController.ROOM_ACTIONS[room])
		if not ks.is_empty() and ((ks[0] & KEY_MASK_SHIFT) != 0) == shift:
			keys.append(ks[0] & KEY_CODE_MASK)
	keys.sort()
	var parts: Array[String] = []
	var i := 0
	while i < keys.size():
		var j := i
		while j + 1 < keys.size() and int(keys[j + 1]) == int(keys[j]) + 1:
			j += 1
		var a := OS.get_keycode_string(keys[i])
		parts.append(a if j == i else "%s - %s" % [a, OS.get_keycode_string(keys[j])])
		i = j + 1
	return ("Shift+" if shift and not parts.is_empty() else "") + ", ".join(parts)


func toggle_help() -> void:
	if not _help.visible and _help.get_meta("keys_rev", -1) != Keybinds.revision:
		# Rebuilt with the current key bindings (Settings > Controls).
		var fresh := _build_help()
		fresh.visible = false
		fresh.set_meta("keys_rev", Keybinds.revision)
		var at := _help.get_index()
		_help.queue_free()
		add_child(fresh)
		move_child(fresh, at)
		_help = fresh
	_help.visible = not _help.visible


func open_pause() -> void:
	if pause_menu.visible:
		return
	_help.visible = false  # (the handbook draws over everything else)
	pause_menu.open(Session.enet == null)


func select_creature(id: int) -> void:
	selected_id = id
	pinned_room = Vector2i(-1, -1)
	roster.selected_id = id
	var c := client.state.get_creature(id)
	if c:
		hand.rig.focus(TerrainMesher.tile_center(client.state.grid, c.tile))


## A memo from the host. Refusals (an illegal order: not enough gold, not your territory) pop up
## as a Hell 95 error box and only go into the memo history.
func show_notice(text: String) -> void:
	if UiCatalog.is_refusal(text):
		Hell95Dialog.toast(self, text, "Hell 95 - Request denied")
		notices.push(text, true)
		return
	notices.push(text)


## Dropping creature id on your portal at tile fires it: ask first (a Hell 95 box), then send the
## drop with "fire". No keeps it in the hand.
func ask_fire(id: int, tile: Vector2i) -> void:
	var c := client.state.get_creature(id)
	if not c or is_instance_valid(_fire_box):
		return
	var who := ProfileRows.display_name(c)
	_fire_box = Hell95Dialog.ask(self, "Hell 95 - Human Resources",
		"Terminate %s's employment?\n\nDropping staff on your Portal fires them for good, and their coworkers will sulk." % who,
		["Yes, fire", "No"], func(i: int) -> void:
			_fire_box = null
			if i == 0 and client.is_ready():
				client.send_command({"c": Simulation.Cmd.DROP, "p": tile, "fire": true, "id": id}))


## Move the camera to a tile.
func jump_to(tile: Vector2i) -> void:
	if client and client.is_ready() and client.state.grid.in_bounds(tile):
		hand.rig.focus(TerrainMesher.tile_center(client.state.grid, tile))


## A notice that happened somewhere: pin the memo, ping the map, point at it.
func _on_alert(key: String, at: int) -> void:
	if not client.is_ready() or at < 0:
		return
	var tile := client.state.grid.pos(at)
	notices.tag_newest(tile)
	if AlertLayer.KINDS.has(key):
		alerts.raise(tile, key)
	else:
		minimap.ping(tile, UiTheme.GOLD)


func _on_tile_clicked(tile: Vector2i) -> void:
	var d := RoomInfo.describe(client, tile)
	pinned_room = tile if not d.is_empty() else Vector2i(-1, -1)
	if not d.is_empty():
		selected_id = -1
		roster.selected_id = -1


## The room card to show: a room the pointer rests on, else the pinned one ({} for none).
func _room_info(delta: float) -> Dictionary:
	var t := hand.hover_tile if hand.mode == HandController.Mode.HAND and hand.hover_creature < 0 else Vector2i(-1, -1)
	var g := client.state.grid
	var key := Vector2i(-1, -1)
	if g.in_bounds(t) and (g.get_room(t) != Defs.Room.NONE or g.get_kind(t) == Defs.Tile.PORTAL or RoomInfo.has_poi_card(client, t)):
		key = t
	if key != _room_hover:
		# Moving within the same room (or the same fog) keeps the card up.
		if key.x >= 0 and _room_hover.x >= 0 and _room_hover_time >= ROOM_HOVER_SEC and RoomInfo.same_card(client, _room_hover, key):
			_room_hover = key
		else:
			_room_hover = key
			_room_hover_time = 0.0
	_room_hover_time += delta
	var wait := ROOM_HOVER_SEC
	if g.in_bounds(_room_hover) and not Explore.known(client.state, client.faction, g.idx(_room_hover)):
		wait = FOG_HOVER_SEC
	if _room_hover.x >= 0 and _room_hover_time >= wait and _room_hover != pinned_room:
		var d := RoomInfo.describe(client, _room_hover)
		if not d.is_empty():
			d["pinned"] = false
			return d
	if pinned_room.x >= 0:
		var d := RoomInfo.describe(client, pinned_room)
		if d.is_empty():
			pinned_room = Vector2i(-1, -1)
		else:
			d["pinned"] = true
		return d
	return {}


## Keep an anchored panel hugging its anchor (the side it grows away from) as its content
## shrinks and grows.
static func _hug_corner(c: Control) -> void:
	var m := c.get_combined_minimum_size()
	if c.grow_horizontal == Control.GROW_DIRECTION_BEGIN:
		c.offset_left = c.offset_right - m.x
	else:
		c.offset_right = c.offset_left + m.x
	if c.grow_vertical == Control.GROW_DIRECTION_BEGIN:
		c.offset_top = c.offset_bottom - m.y
	else:
		c.offset_bottom = c.offset_top + m.y


## The file box takes the width the tray doesn't need (six columns of the widest tiles), within
## DETAIL_MIN_W..DETAIL_MAX_W.
func _fit_console() -> void:
	var nav := commands.tab_row.get_combined_minimum_size().x + 12.0
	var tray := CommandPanel.COLUMNS * CommandPanel.CARD_MAX_W + (CommandPanel.COLUMNS - 1) * CommandPanel.GAP + CommandPanel.TRAY_PAD * 2.0 + 8.0
	var free := size.x - (EDGE + MAP_W + 14.0) - nav - tray - 14.0 - EDGE
	var w := clampf(free, DETAIL_MIN_W, DETAIL_MAX_W)
	if absf(_right.custom_minimum_size.x - w) > 0.5:
		_right.custom_minimum_size.x = w


## The Pearly Gate your audits come through, else the Boss.
func _my_gate() -> Vector2i:
	var me := client.my_faction()
	if not me:
		return Vector2i(-1, -1)
	return me.gate if client.state.grid.in_bounds(me.gate) else me.heart


## Big moments get a banner (audits, raids, branches closing); fights, Boss attacks and
## knock-outs involving your staff get an alert (edge arrow, minimap ping).
func _on_events(events: Array) -> void:
	var st := client.state
	for ev: Dictionary in events:
		if ev["t"] != GameState.Ev.FX:
			continue
		var f := int(ev.get("f", -1))
		var mine := f == client.faction
		match String(ev["fx"]):
			"heart_hit":
				if mine:
					alerts.raise(client.my_faction().heart, "heart")
			"strike":
				var a := st.get_creature(int(ev.get("id", -1)))
				var v := st.get_creature(int(ev.get("victim", -1)))
				if a and v and (a.faction == client.faction) != (v.faction == client.faction):
					alerts.raise(ev["p"], "fight")
			"down":
				var c := st.get_creature(int(ev.get("id", -1)))
				if c and c.faction == client.faction:
					alerts.raise(ev["p"], "down")
			"wave_warning":
				if mine:
					banners.show_banner("AUDIT INCOMING!", "The Heavenly Compliance Department arrives in %d seconds" % (Defs.WAVE_WARNING_TICKS / Defs.TICK_RATE), "audit", Color("bfeeff"), 3.5, _my_gate())
			"wave":
				if mine:
					banners.show_banner("AUDIT %d!" % int(ev.get("n", 1)), "Heroes are coming through your Pearly Gate", "audit", Color("ffe08a"), 3.5, _my_gate())
					alerts.raise(_my_gate(), "wave")
			"spell_unlocked":
				if mine:
					var spell := int(ev.get("s", 0))
					banners.show_banner("NEW SPELL: %s" % String(Defs.spell_prop(spell, "name")).to_upper(),
						"R&D cleared it for use. Find it on the Spells tab", "research", Color("e2c2ff"))
			"wave_cleared":
				if mine:
					banners.show_banner("AUDIT %d REPELLED!" % int(ev.get("n", 1)), "Heaven will file a strongly worded report", "halo_broken", Color("ffd36a"))
			"raid":
				var target := int(ev.get("target", -1))
				var at: Vector2i = ev.get("p", Vector2i(-1, -1))
				if target == client.faction and f >= 0 and f < st.factions.size():
					banners.show_banner("HOSTILE TAKEOVER!", "%s is raiding your branch. Defend the Boss!" % st.factions[f].display_name, "raid", Color("ff9a7a"), 3.5, at)
					alerts.raise(at, "raided")
				elif mine and target >= 0 and target < st.factions.size():
					banners.show_banner("RAID!", "Your staff are charging %s's Boss" % st.factions[target].display_name, "raid", Color("ffe08a"), 2.5, st.factions[target].heart)
			"keeper_defeated":
				if not mine and f >= 0 and f < st.factions.size():
					var by := int(ev.get("by", Defs.HEROES))
					var who := "Heavenly Compliance" if by == Defs.HEROES else ("you" if by == client.faction else st.factions[by].display_name)
					banners.show_banner("%s CLOSED" % st.factions[f].display_name.to_upper(), "Shut down by %s" % who, "trophy" if by == client.faction else "raid", UiTheme.CREAM, 4.0, st.factions[f].heart)


func _check_results(delta: float) -> void:
	if _results_shown:
		return
	var st := client.state
	var me := client.my_faction()
	var decided := (me != null and (not me.alive or st.winner == client.faction)) or (me == null and st.ended_at >= 0)
	if not decided:
		return
	if _results_at < 0.0:
		_results_at = RESULTS_DELAY
	_results_at -= delta
	if _results_at <= 0.0:
		_results_shown = true
		show_results(st)


func show_results(st: GameState) -> void:
	pause_menu.close()
	results.open(st, client.faction, Session.enet == null)


func _on_settings_changed() -> void:
	if hand and hand.rig and not get_viewport() is SubViewport:
		hand.rig.edge_pan = GameSettings.edge_pan


func _unhandled_input(event: InputEvent) -> void:
	event = Keybinds.translate(event)  # rebound keys (Settings > Controls) arrive as their defaults
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	match event.physical_keycode:
		KEY_F3:
			_debug.visible = not _debug.visible
		KEY_F1:
			toggle_help()
		KEY_TAB:
			commands.cycle_tab()
			get_viewport().set_input_as_handled()
		KEY_ESCAPE:
			# Esc first cancels a tool (the hand handles that), then opens the pause menu.
			if _help.visible:
				_help.visible = false
				get_viewport().set_input_as_handled()
			elif hand and hand.mode == HandController.Mode.HAND:
				open_pause()
				get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if hand and hand.creatures:
		hand.creatures.selected_id = selected_id  # the selected creature shows its HP bar
	if not client or not client.is_ready():
		_not_ready_time += delta
		_connecting.visible = _not_ready_time > 0.6
		if _not_ready_time > 10.0:
			_connect_label.text = "Head office isn't answering.\nCheck the address and try again."
		_connecting.reset_size()
		_connecting.offset_left = 0
		_connecting.offset_right = 0
		return
	_connecting.visible = false
	if not alerts.camera:
		alerts.camera = hand.rig.camera
	alerts.grid = client.state.grid
	_check_results(delta)
	banners.visible = not (_help.visible or pause_menu.visible or results.visible)
	var me := client.my_faction()
	if me:
		_branch.text = me.display_name
	# Narrow (a big UI scale): the branch switcher gives way to the numbers, the nav folds to icons.
	_plate.visible = size.x >= 1660.0
	commands.set_nav_folded(size.x < NAV_FOLD_W)
	status.set_compact(size.x < NAV_FOLD_W)
	resources.set_compact(size.x < NAV_FOLD_W)
	_fit_console()
	_speed_slot.custom_minimum_size = _speed.get_combined_minimum_size() if _speed.visible else Vector2.ZERO
	_speed.size = _speed.get_combined_minimum_size()
	_speed.position = get_global_transform().affine_inverse() * _speed_slot.get_global_rect().position
	_update_banner()
	_update_hand(me)
	# The file box: a hovered creature, else a room the pointer rests on, else the selected
	# creature or the pinned room (picking one drops the other), else the goals.
	var shown: Creature = null
	var pinned := false
	if hand.hover_creature >= 0:
		shown = client.state.get_creature(hand.hover_creature)
	var room := _room_info(delta) if not shown else {}
	if not shown and selected_id >= 0:
		var sel := client.state.get_creature(selected_id)
		if not sel:
			selected_id = -1
			roster.selected_id = -1
		elif room.is_empty() or room["pinned"]:
			shown = sel
			pinned = true
			room = {}
	card.visible = shown != null
	room_card.visible = not shown and not room.is_empty()
	digest.visible = not card.visible and not room_card.visible
	if shown:
		card.show_creature(shown, pinned)
	elif room_card.visible:
		room_card.show_info(room, room["pinned"])
	if _debug.visible:
		_debug.text = "FPS %d\ntick %d (render %.1f)\nfaction %d  creatures %d\ndesyncs %d" % [
			Engine.get_frames_per_second(), client.state.tick, client.render_tick(),
			client.faction, client.state.creatures.size(), client.desync_count]


## Dev flags for screenshots: --ui-tip=room:N|spell:N|trap:N|sell|staff:N|grab|gold|payday|boss,
## --ui-select=KIND, --ui-pause, --ui-settings, --ui-help, --ui-memos (the memo history),
## --ui-tab=N|rooms|spells|traps|staff|goals, --ui-info=KIND (the info line on one of yours),
## --ui-banner=wave|warning|cleared|raid|closed, --ui-results=victory|defeat (shows the review
## on a local copy of the state with that outcome; the match itself carries on underneath),
## --ui-roomcard=ROOM|portal|boss (pins the card of your first such room), --ui-alerts (fake
## alerts: a fight off-screen, a pinned memo, minimap pings), --ui-grab=KIND|fighters (grabs
## from the Staff tab), --ui-expand=KIND (the Staff tab, with the first of that type picked),
## --ui-scale=X (Settings > UI scale for this run, 0.75-1.25; not saved), --ui-error (a refused order:
## the Hell 95 box), --ui-fire (the "Terminate ...?" box for one of your staff).
func dev(args: Dictionary) -> void:
	if args.has("ui-scale"):
		GameSettings.ui_scale = clampf(float(args["ui-scale"]), 0.75, 1.25)
	# Scenario creatures arrive with the next ticks.
	await get_tree().create_timer(0.5).timeout
	if args.has("ui-banner"):
		var f := client.faction
		var other := (f + 1) % client.state.factions.size()
		var fx: Array = {"warning": ["wave_warning", f], "wave": ["wave", f], "cleared": ["wave_cleared", f],
			"raid": ["raid", other], "closed": ["keeper_defeated", other]}.get(String(args["ui-banner"]), ["wave", f])
		_on_events([{"t": GameState.Ev.FX, "fx": fx[0], "f": fx[1], "target": f, "by": f, "n": client.state.wave + 1}])
	if args.has("ui-results"):
		var st := GameState.from_dict(client.state.to_dict())
		var won := String(args["ui-results"]) != "defeat"
		for fac in st.factions:
			var out := (fac.id != client.faction) == won
			if out:
				fac.alive = false
				fac.defeated_at = maxi(0, st.tick - 600 * (fac.id + 1))
				fac.defeated_by = client.faction if won and fac.id % 2 == 1 else (Defs.HEROES if won else (client.faction + 1) % st.factions.size())
		st.winner = client.faction if won else (client.faction + 1) % st.factions.size()
		st.ended_at = st.tick
		_results_shown = true
		show_results(st)
	if args.has("ui-request"):
		RequestCard.dev(str(args["ui-request"]))  # DRAMA: --ui-request[=ID[:active|won|lost]]
	if args.has("ui-tab"):
		show_console_tab(String(args["ui-tab"]))
	if args.has("ui-info"):
		for c: Creature in client.state.creatures.values():
			if c.faction == client.faction and c.kind == int(args["ui-info"]):
				_info_override = c.id
				break
	if args.has("ui-select"):
		for c: Creature in client.state.creatures.values():
			if c.faction == client.faction and c.kind == int(args["ui-select"]):
				select_creature(c.id)
				break
	if args.has("ui-roomcard"):
		var want := String(args["ui-roomcard"])
		var g := client.state.grid
		for i in g.room.size():
			var hit := false
			match want:
				"portal":
					hit = g.kind[i] == Defs.Tile.PORTAL
				"boss":
					hit = g.room[i] == Defs.Room.HEART and g.owner[i] == client.faction + 1
				_:
					hit = g.room[i] == int(want) and g.owner[i] == client.faction + 1
			if hit:
				_on_tile_clicked(g.pos(i))
				break
	if args.has("ui-alerts"):
		var me := client.my_faction()
		var g := client.state.grid
		var far := Vector2i(g.width - 1 - me.heart.x, g.height - 1 - me.heart.y)
		alerts.raise(far, "fight")
		alerts.raise(me.heart + Vector2i(1, 2), "heart")
		alerts.raise(Vector2i(me.heart.x, g.height - 4), "raided")
		show_notice("Your Hellhound was knocked out by a Paladin! Get it out of there before they finish the job.")
		_on_alert("down", g.idx(far))
		minimap.ping(far, Color("ffb23a"))
	if args.has("ui-grab"):
		await get_tree().create_timer(0.3).timeout
		var what := String(args["ui-grab"])
		roster.grab(-1 if what == "fighters" else int(what), Defs.HAND_CAPACITY)
	if args.has("ui-expand"):
		commands.show_tab(CommandPanel.Tab.STAFF)
		roster.cycle_kind(int(args["ui-expand"]))
	if args.has("ui-error"):
		show_notice("Not enough gold. A Lair tile costs 50.")
	if args.has("ui-fire"):
		# QA: the "Terminate ...?" box, for the first employee you could fire, over your portal.
		var g := client.state.grid
		for c: Creature in client.state.creatures.values():
			if c.faction == client.faction and OfficeDrama.can_fire(client.state, c):
				for i in g.kind.size():
					if g.kind[i] == Defs.Tile.PORTAL and g.owner[i] == client.faction + 1:
						ask_fire(c.id, g.pos(i))
						break
				break
	if args.has("ui-help"):
		_help.visible = true
	if args.has("ui-memos"):
		notices.set_expanded(true)
	if args.has("ui-pause") or args.has("ui-settings"):
		open_pause()
		if args.has("ui-settings"):
			pause_menu.show_settings()
	if args.has("ui-tip"):
		await get_tree().process_frame
		var spec := String(args["ui-tip"]).split(":")
		var target: Control = null
		match spec[0]:
			"room":
				target = commands._room_btns.get(int(spec[1]) if spec.size() > 1 else Defs.Room.LAIR)
			"sell":
				target = commands._room_btns.get(-1)
			"spell":
				commands.show_tab(CommandPanel.Tab.SPELLS)
				target = commands._spell_btns[int(spec[1]) if spec.size() > 1 else 0]
			"trap":
				commands.show_tab(CommandPanel.Tab.TRAPS)
				target = commands._trap_btns.get(int(spec[1]) if spec.size() > 1 else 0)
			"staff":
				target = roster._rows.get(int(spec[1]) if spec.size() > 1 else 0, {}).get("button")
			"grab":
				target = roster._grab_all
			"boss":
				target = status
			"gold", "payday", "souls", "research", "craft":
				target = resources._items[spec[0]]["box"]
		if target:
			target.mouse_entered.emit()
