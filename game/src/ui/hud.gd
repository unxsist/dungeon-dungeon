class_name Hud
extends UiRoot
## In-game HUD: resource bar, Heart and audit status, tabbed command panel, mode banner, event
## banners, minimap, staff directory, creature card, memo log, tooltips, help (F1), debug
## overlay (F3), the pause menu (Esc) and the results screen when the match is decided for you.
## Reads the client mirror only; tools go through the HandController.

signal quit_to_menu
signal play_again

## Seconds between your branch closing (or winning) and the results screen.
const RESULTS_DELAY := 2.5

var client: Client
var hand: HandController
## Creature picked in the staff directory (or the Staff tab); the card shows it when nothing
## is hovered.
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

var _banner: PanelContainer
var _banner_icon: TextureRect
var _banner_title: Label
var _banner_hint: Label
var _branch: Label
var _help: Control
var _debug: Label
var _connecting: PanelContainer
var _connect_label: Label
var _not_ready_time := 0.0
var _results_at := -1.0
var _results_shown := false


func setup(c: Client, hand_controller: HandController) -> void:
	client = c
	hand = hand_controller
	client.notice.connect(show_notice)
	client.events_applied.connect(_on_events)
	client.desync.connect(func(t: int) -> void: show_notice("Desync at tick %d!" % t))
	hand.mode_changed.connect(func(_m: int, _r: int) -> void: _update_banner())
	resources.setup(client, tooltip)
	commands.setup(client, hand, tooltip)
	commands.creature_requested.connect(select_creature)
	minimap.setup(client, hand)
	roster.client = client
	status.setup(client, tooltip)


func _ready() -> void:
	# Top left: franchise badge.
	var badge := HBoxContainer.new()
	badge.position = Vector2(14, 8)
	badge.add_theme_constant_override("separation", -14)
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(badge)
	var logo := TextureRect.new()
	logo.texture = UiTheme.texture("res://assets/ui/logo_small.png")
	logo.custom_minimum_size = Vector2(74, 78)
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	logo.z_index = 1
	logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.add_child(logo)
	var ribbon := PanelContainer.new()
	ribbon.theme_type_variation = "Ribbon"
	ribbon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ribbon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.add_child(ribbon)
	_branch = Label.new()
	_branch.theme_type_variation = "TitleLight"
	_branch.add_theme_font_size_override("font_size", 24)
	_branch.add_theme_constant_override("outline_size", 6)
	_branch.text = "Branch"
	ribbon.add_child(_branch)

	resources = ResourceBar.new()
	_place(resources, Control.PRESET_CENTER_TOP, Vector2(0, 8), Control.GROW_DIRECTION_BOTH, Control.GROW_DIRECTION_END)
	add_child(resources)

	_build_banner()

	status = BranchStatus.new()
	status.position = Vector2(16, 92)
	add_child(status)

	banners = EventBanner.new()
	_place(banners, Control.PRESET_CENTER_TOP, Vector2(0, 176), Control.GROW_DIRECTION_BOTH, Control.GROW_DIRECTION_END)
	add_child(banners)

	notices = NoticeLog.new()
	notices.position = Vector2(18, 178)
	add_child(notices)

	# Bottom left: the map.
	var map_panel := PanelContainer.new()
	map_panel.add_theme_stylebox_override("panel", UiTheme.paper_panel(14))
	_place(map_panel, Control.PRESET_BOTTOM_LEFT, Vector2(14, -14), Control.GROW_DIRECTION_END, Control.GROW_DIRECTION_BEGIN)
	add_child(map_panel)
	var map_box := VBoxContainer.new()
	map_box.add_theme_constant_override("separation", 4)
	map_panel.add_child(map_box)
	var map_title := Label.new()
	map_title.theme_type_variation = "Title"
	map_title.text = "Site Plan"
	map_title.add_theme_font_size_override("font_size", 20)
	map_box.add_child(map_title)
	minimap = Minimap.new()
	minimap.custom_minimum_size = Vector2(250, 250)
	map_box.add_child(minimap)

	commands = CommandPanel.new()
	_place(commands, Control.PRESET_CENTER_BOTTOM, Vector2(0, -10), Control.GROW_DIRECTION_BOTH, Control.GROW_DIRECTION_BEGIN)
	add_child(commands)

	# Right column: menu buttons, staff directory, creature card.
	var corner := HBoxContainer.new()
	corner.add_theme_constant_override("separation", 8)
	_place(corner, Control.PRESET_TOP_RIGHT, Vector2(-14, 12), Control.GROW_DIRECTION_BEGIN, Control.GROW_DIRECTION_END)
	add_child(corner)
	corner.add_child(_corner_button("?", "Employee handbook (F1)", toggle_help))
	corner.add_child(_corner_button("II", "Coffee break (Esc)", open_pause))

	roster = RosterPanel.new()
	_place(roster, Control.PRESET_TOP_RIGHT, Vector2(-14, 92), Control.GROW_DIRECTION_BEGIN, Control.GROW_DIRECTION_END)
	roster.creature_clicked.connect(select_creature)
	add_child(roster)

	card = CreatureCard.new()
	_place(card, Control.PRESET_BOTTOM_RIGHT, Vector2(-14, -14), Control.GROW_DIRECTION_BEGIN, Control.GROW_DIRECTION_BEGIN)
	card.visible = false
	card.closed.connect(func() -> void: selected_id = -1)
	add_child(card)

	_help = _build_help()
	_help.visible = false
	add_child(_help)

	_debug = Label.new()
	_debug.position = Vector2(20, 640)
	_debug.add_theme_color_override("font_color", Color(1, 1, 1, 0.9))
	_debug.add_theme_color_override("font_outline_color", Color.BLACK)
	_debug.add_theme_constant_override("outline_size", 6)
	_debug.add_theme_font_size_override("font_size", 16)
	_debug.visible = false
	add_child(_debug)

	_connecting = PanelContainer.new()
	_place(_connecting, Control.PRESET_CENTER, Vector2.ZERO, Control.GROW_DIRECTION_BOTH, Control.GROW_DIRECTION_BOTH)
	var cv := VBoxContainer.new()
	cv.add_theme_constant_override("separation", 14)
	_connecting.add_child(cv)
	_connect_label = Label.new()
	_connect_label.theme_type_variation = "Title"
	_connect_label.text = "Connecting to head office..."
	cv.add_child(_connect_label)
	var cancel := Button.new()
	cancel.text = "Back to the main menu"
	cancel.pressed.connect(func() -> void: quit_to_menu.emit())
	cv.add_child(cancel)
	_connecting.visible = false
	add_child(_connecting)

	tooltip = UiTooltip.new()
	add_child(tooltip)

	pause_menu = PauseMenu.new()
	pause_menu.visible = false
	pause_menu.quit_to_menu.connect(func() -> void: quit_to_menu.emit())
	pause_menu.settings_changed.connect(_on_settings_changed)
	add_child(pause_menu)

	results = ResultsScreen.new()
	results.visible = false
	results.z_index = 5
	results.play_again.connect(func() -> void: play_again.emit())
	results.quit_to_menu.connect(func() -> void: quit_to_menu.emit())
	add_child(results)


## Anchor a control at a preset with an offset, growing in the given directions.
func _place(c: Control, preset: Control.LayoutPreset, at: Vector2, grow_h: int, grow_v: int) -> void:
	c.set_anchors_preset(preset)
	c.grow_horizontal = grow_h
	c.grow_vertical = grow_v
	c.offset_left = at.x
	c.offset_right = at.x
	c.offset_top = at.y
	c.offset_bottom = at.y


func _corner_button(text: String, tip: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.theme_type_variation = "BigButton"
	b.add_theme_font_size_override("font_size", 26)
	b.custom_minimum_size = Vector2(64, 62)
	b.pressed.connect(action)
	tooltip_later(b, tip)
	return b


func tooltip_later(b: Control, text: String) -> void:
	# Tooltip is created after the corner buttons; hook up on the next frame.
	(func() -> void: tooltip.attach(b, func() -> Dictionary: return {"title": text})).call_deferred()


func _build_banner() -> void:
	_banner = PanelContainer.new()
	_banner.theme_type_variation = "Ribbon"
	_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_place(_banner, Control.PRESET_CENTER_TOP, Vector2(0, 98), Control.GROW_DIRECTION_BOTH, Control.GROW_DIRECTION_END)
	add_child(_banner)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 12)
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner.add_child(hb)
	_banner_icon = TextureRect.new()
	_banner_icon.custom_minimum_size = Vector2(54, 54)
	_banner_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_banner_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_banner_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(_banner_icon)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", -4)
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(vb)
	_banner_title = Label.new()
	_banner_title.theme_type_variation = "TitleLight"
	_banner_title.add_theme_font_size_override("font_size", 28)
	_banner_title.add_theme_constant_override("outline_size", 7)
	vb.add_child(_banner_title)
	_banner_hint = Label.new()
	_banner_hint.add_theme_color_override("font_color", UiTheme.CREAM)
	_banner_hint.add_theme_font_override("font", UiTheme.font(600))
	_banner_hint.add_theme_font_size_override("font_size", 16)
	vb.add_child(_banner_hint)
	_banner.visible = false


func _update_banner() -> void:
	if not hand or not client or not client.is_ready():
		return
	var me := client.my_faction()
	var held := me.hand.size() if me else 0
	var show := true
	match hand.mode:
		HandController.Mode.BUILD:
			_banner_icon.texture = UiCatalog.room_icon(hand.build_room)
			_banner_title.text = "Build " + UiCatalog.room_name(hand.build_room)
			_banner_hint.text = "Drag on your claimed floor  ·  %d gold per tile  ·  Right-click to stop" % int(Defs.room_prop(hand.build_room, "cost"))
		HandController.Mode.SELL:
			_banner_icon.texture = UiTheme.icon("sell")
			_banner_title.text = "Sell Rooms"
			_banner_hint.text = "Drag over your rooms  ·  %d%% refund  ·  Right-click to stop" % int(Defs.SELL_REFUND * 100)
		HandController.Mode.SUMMON:
			var cost := Defs.summon_imp_cost(client.state.count_creatures(client.faction, Defs.Creature.IMP))
			_banner_icon.texture = UiTheme.icon("spell_summon_imp")
			_banner_title.text = "Summon Imp"
			_banner_hint.text = "Click on your territory  ·  %d souls  ·  Right-click to stop" % cost
		HandController.Mode.SPELL:
			var s := hand.spell
			_banner_icon.texture = UiCatalog.spell_icon(s)
			_banner_title.text = UiCatalog.spell_name(s)
			var what: String = {"own_creature": "Click on your creature", "own_down": "Click on your knocked-out creature",
				"area": "Click: your creatures in the square", "flag": "Click to plant the flag"}.get(
				String(Defs.spell_prop(s, "target", "")), "Click on a tile")
			_banner_hint.text = "%s  ·  %d souls  ·  Right-click to stop" % [what, UiCatalog.spell_cost(s, client)]
		HandController.Mode.TRAP:
			_banner_icon.texture = UiCatalog.trap_icon(hand.trap_kind)
			_banner_title.text = "Order: " + UiCatalog.trap_name(hand.trap_kind)
			_banner_hint.text = "Click on your claimed floor%s  ·  %d crafting points  ·  Right-click to stop" % [
				" (a 1-wide corridor)" if Defs.is_door(hand.trap_kind) else "", int(Defs.trap_prop(hand.trap_kind, "craft"))]
		HandController.Mode.DISMANTLE:
			_banner_icon.texture = UiTheme.icon("sell")
			_banner_title.text = "Dismantle"
			_banner_hint.text = "Click on your trap or door  ·  %d%% of its crafting points back  ·  Right-click to stop" % int(Defs.TRAP_REFUND * 100)
		_:
			show = held > 0
			_banner_icon.texture = UiTheme.icon("hand")
			_banner_title.text = "Holding %d / %d" % [held, Defs.HAND_CAPACITY]
			_banner_hint.text = "Right-click on your territory to drop  ·  Left-click to grab more"
	_banner.visible = show
	_banner.reset_size()
	_banner.offset_left = 0
	_banner.offset_right = 0


func _build_help() -> Control:
	var memo := TextureRect.new()
	memo.texture = UiTheme.texture("res://assets/ui/memo.png")
	memo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	memo.stretch_mode = TextureRect.STRETCH_SCALE
	memo.set_anchors_preset(Control.PRESET_CENTER)
	memo.offset_left = -256
	memo.offset_right = 256
	memo.offset_top = -370
	memo.offset_bottom = 298
	memo.mouse_filter = Control.MOUSE_FILTER_STOP
	memo.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed:
			memo.visible = false)
	var vb := VBoxContainer.new()
	vb.position = Vector2(46, 124)
	vb.size = Vector2(420, 480)
	vb.add_theme_constant_override("separation", 9)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	memo.add_child(vb)
	var title := Label.new()
	title.theme_type_variation = "Title"
	title.text = "Employee Handbook"
	title.add_theme_font_size_override("font_size", 30)
	vb.add_child(title)
	var rows := [
		["Left drag", "mark earth or gold to dig"],
		["Left click", "pick up your creature"],
		["Right click", "drop / slap a creature"],
		["1", "Summon Imp"],
		[_room_keys_text(), "build rooms (drag on floor)"],
		[OS.get_keycode_string(HandController.SELL_KEY), "sell rooms"],
		["Spells / Traps tabs", "cast, order traps and doors"],
		["Tab", "switch command tab"],
		["WASD / middle drag", "move the camera"],
		["Wheel / Q E", "zoom / rotate"],
		["Space", "back to the heart"],
		["Esc", "cancel tool / coffee break"],
		["F1  F3", "this memo / debug"],
	]
	for r: Array in rows:
		var hb := HBoxContainer.new()
		hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var k := Label.new()
		k.theme_type_variation = "Bold"
		k.text = r[0]
		k.add_theme_color_override("font_color", UiTheme.DEEP_RED)
		k.add_theme_font_size_override("font_size", 18)
		k.custom_minimum_size = Vector2(176, 0)
		hb.add_child(k)
		var d := Label.new()
		d.theme_type_variation = "Body"
		d.text = r[1]
		d.add_theme_font_size_override("font_size", 18)
		hb.add_child(d)
		vb.add_child(hb)
	var foot := Label.new()
	foot.theme_type_variation = "Small"
	foot.text = "Click to close. Failure to comply will be noted on your record."
	foot.add_theme_font_size_override("font_size", 14)
	foot.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(foot)
	return memo


## The room hotkeys as compact ranges ("2 - 6, 8"), from HandController.ROOM_KEYS.
static func _room_keys_text() -> String:
	var keys: Array = HandController.ROOM_KEYS.keys()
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
	return ", ".join(parts)


func toggle_help() -> void:
	_help.visible = not _help.visible


func open_pause() -> void:
	if pause_menu.visible:
		return
	pause_menu.open(Session.enet == null)


func select_creature(id: int) -> void:
	selected_id = id
	roster.selected_id = id
	var c := client.state.get_creature(id)
	if c:
		hand.rig.focus(TerrainMesher.tile_center(client.state.grid, c.tile))


func show_notice(text: String) -> void:
	notices.push(text)


## Big moments get a banner: audits, raids, branches closing.
func _on_events(events: Array) -> void:
	for ev: Dictionary in events:
		if ev["t"] != GameState.Ev.FX:
			continue
		var f := int(ev.get("f", -1))
		var mine := f == client.faction
		match String(ev["fx"]):
			"wave_warning":
				if mine:
					banners.show_banner("AUDIT INCOMING!", "The Heavenly Compliance Department arrives in %d seconds" % (Defs.WAVE_WARNING_TICKS / Defs.TICK_RATE), "audit", Color("bfeeff"))
			"wave":
				if mine:
					banners.show_banner("AUDIT %d!" % int(ev.get("n", 1)), "Heroes are coming through your Pearly Gate", "audit", Color("ffe08a"))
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
				var st := client.state
				if target == client.faction and f >= 0 and f < st.factions.size():
					banners.show_banner("HOSTILE TAKEOVER!", "%s is raiding your branch. Defend the Heart!" % st.factions[f].display_name, "raid", Color("ff9a7a"))
				elif mine and target >= 0 and target < st.factions.size():
					banners.show_banner("RAID!", "Your staff are charging %s's Heart" % st.factions[target].display_name, "raid", Color("ffe08a"), 2.5)
			"keeper_defeated":
				var st := client.state
				if not mine and f >= 0 and f < st.factions.size():
					var by := int(ev.get("by", Defs.HEROES))
					var who := "Heavenly Compliance" if by == Defs.HEROES else ("you" if by == client.faction else st.factions[by].display_name)
					banners.show_banner("%s CLOSED" % st.factions[f].display_name.to_upper(), "Shut down by %s" % who, "trophy" if by == client.faction else "raid", UiTheme.CREAM, 4.0)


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
	_check_results(delta)
	banners.visible = not (_help.visible or pause_menu.visible or results.visible)
	var me := client.my_faction()
	if me:
		_branch.text = me.display_name
	_update_banner()
	# Card: the hovered creature, else the selected one.
	var shown: Creature = null
	var pinned := false
	if hand.hover_creature >= 0:
		shown = client.state.get_creature(hand.hover_creature)
	if not shown and selected_id >= 0:
		shown = client.state.get_creature(selected_id)
		pinned = shown != null
		if not shown:
			selected_id = -1
			roster.selected_id = -1
	card.visible = shown != null
	if shown:
		card.show_creature(shown, pinned)
	if _debug.visible:
		_debug.text = "FPS %d\ntick %d (render %.1f)\nfaction %d  creatures %d\ndesyncs %d" % [
			Engine.get_frames_per_second(), client.state.tick, client.render_tick(),
			client.faction, client.state.creatures.size(), client.desync_count]


## Dev flags for screenshots: --ui-tip=room:N|spell:N|trap:N|sell|staff:N|gold|payday,
## --ui-select=KIND, --ui-pause, --ui-settings, --ui-help, --ui-memos, --ui-tab=N,
## --ui-banner=wave|warning|cleared|raid|closed, --ui-results=victory|defeat (shows the review
## on a local copy of the state with that outcome; the match itself carries on underneath).
func dev(args: Dictionary) -> void:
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
	if args.has("ui-tab"):
		commands.show_tab(int(args["ui-tab"]))
	if args.has("ui-select"):
		for c: Creature in client.state.creatures.values():
			if c.faction == client.faction and c.kind == int(args["ui-select"]):
				select_creature(c.id)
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
				commands.show_tab(CommandPanel.Tab.STAFF)
				target = commands._staff_btns.get(int(spec[1]) if spec.size() > 1 else 0)
			"gold", "payday", "souls":
				target = resources._items[spec[0]]["box"]
		if target:
			target.mouse_entered.emit()
