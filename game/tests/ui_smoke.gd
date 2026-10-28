extends SceneTree
## UI smoke test: main menu -> new game -> HUD tools -> pause -> back to the menu.
## Note: no Hud / MainMenu type hints here; they use the Session autoload, which a -s script
## compiles before autoloads exist.
##   godot --headless --path game -s res://tests/ui_smoke.gd

var _fails := 0


func check(cond: bool, what: String) -> void:
	print(("  ok   " if cond else "  FAIL ") + what)
	if not cond:
		_fails += 1


func _initialize() -> void:
	_run.call_deferred()


func _wait(sec: float) -> void:
	await create_timer(sec).timeout


func _boot(boot: Dictionary) -> Node:
	var session: Node = root.get_node("Session")
	session.set_meta("boot", boot)
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await _wait(0.6)
	return current_scene


func _key(code: Key) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = code
	ev.keycode = code
	ev.pressed = true
	root.push_input(ev)
	var up := ev.duplicate()
	up.pressed = false
	root.push_input(up)


## Every descendant of n ignores the mouse.
func _all_ignore(n: Node) -> bool:
	for ch in n.get_children():
		if (ch is Control and (ch as Control).mouse_filter != Control.MOUSE_FILTER_IGNORE) or not _all_ignore(ch):
			return false
	return true


## Tooltips, grabbing from the staff panel, room cards, warnings, alerts and memo jumps.
func _hud_checks(hud: Node, client: Client) -> void:
	var sim: Simulation = root.get_node("Session").host.sim
	var me := client.my_faction()
	var f := client.faction
	var g := client.state.grid

	# A tooltip holds still: same size and place frame after frame (it refreshes every 10),
	# and nothing in it can take the mouse from the button under it.
	hud.commands.show_tab(CommandPanel.Tab.SPELLS)
	var btn: Control = hud.commands._spell_btns[Defs.Spell.REVIEW]
	btn.mouse_entered.emit()
	await process_frame
	var tip: UiTooltip = hud.tooltip
	var rect := Rect2(tip.position, tip.size)
	var steady := true
	for i in 25:
		await process_frame
		steady = steady and Rect2(tip.position, tip.size) == rect
	check(tip.visible and steady, "the tooltip holds still while it refreshes (%s)" % rect)
	check(_all_ignore(tip) and tip.mouse_filter == Control.MOUSE_FILTER_IGNORE, "nothing in the tooltip takes the mouse")
	check(not (tip._body.text as String).is_empty() and "damage" in tip._body.text, "spell tooltips say what the spell does")
	btn.mouse_exited.emit()
	hud.commands.show_tab(CommandPanel.Tab.ROOMS)

	# Grab from the staff panel: one, then as many as fit, then all fighters.
	for k in 3:
		sim.spawn_creature(Defs.Creature.HELLHOUND, f, me.heart + Vector2i(2, -2 + k))
	sim.spawn_creature(Defs.Creature.GOBLIN, f, me.heart + Vector2i(-2, 2))
	await _wait(0.4)
	var roster: RosterPanel = hud.roster
	roster.grab(Defs.Creature.IMP, 1)
	await _wait(0.3)
	check(me.hand.size() == 1 and client.state.get_creature(me.hand[0]).kind == Defs.Creature.IMP, "clicking a type in the staff panel grabs one")
	var imps := client.state.count_creatures(f, Defs.Creature.IMP)
	roster.grab(Defs.Creature.IMP, Defs.HAND_CAPACITY)
	await _wait(0.3)
	check(me.hand.size() == mini(imps, Defs.HAND_CAPACITY), "shift-click grabs as many as fit (%d)" % me.hand.size())
	for i in me.hand.size():
		client.send_command({"c": Simulation.Cmd.DROP, "p": me.heart + Vector2i(1, 2)})
	await _wait(0.3)
	check(me.hand.is_empty(), "dropped them again")
	roster.grab_fighters()
	await _wait(0.3)
	var hounds := 0
	for id in me.hand:
		var c := client.state.get_creature(id)
		if c.kind == Defs.Creature.HELLHOUND:
			hounds += 1
		check(Spells.is_fighter(c.kind), "grab all fighters takes only fighters (%s)" % Defs.creature_title(c.kind))
	check(hounds == 3, "grab all fighters takes every hound (%d)" % hounds)
	for i in 3:
		roster.grab(Defs.Creature.IMP, Defs.HAND_CAPACITY)
	await _wait(0.3)
	check(me.hand.size() <= Defs.HAND_CAPACITY, "the hand never overflows")
	for i in me.hand.size():
		client.send_command({"c": Simulation.Cmd.DROP, "p": me.heart + Vector2i(-1, 2)})
	await _wait(0.3)

	# Room cards: the Boss, the portal, and why nobody comes.
	hud._on_tile_clicked(me.heart)
	await process_frame
	await process_frame
	check(hud.room_card.visible and hud.room_card._title.text == "The Boss", "clicking the Boss's room shows his card")
	check("HP" in String(hud.room_card._bar_text.text), "the Boss card shows his HP")
	var portal := Vector2i(-1, -1)
	for i in g.kind.size():
		if g.kind[i] == Defs.Tile.PORTAL:
			portal = g.pos(i)
			break
	var pd := RoomInfo.describe(client, portal)
	check(pd.get("title") == "Portal" and not (pd["lines"] as Array).is_empty(), "the portal has a card")
	check(RoomInfo.recruit_block(client) != "", "with no Lair the portal says why nobody comes (%s)" % RoomInfo.recruit_block(client))
	hud.room_card.closed.emit()
	await process_frame
	check(not hud.room_card.visible, "× closes the room card")

	# Warnings: the Boss under attack, intruders, staff with no bed.
	sim.spawn_creature(Defs.Creature.CHERUB, Defs.HEROES, me.heart + Vector2i(2, 2))
	await _wait(0.3)
	var keys := []
	for w: Dictionary in WarningsStrip.compute(client, true):
		keys.append(w["key"])
	check("boss" in keys and "intruders" in keys and "lair" in keys, "warnings: the Boss, intruders, no beds (%s)" % [keys])
	await _wait(0.6)
	check(hud.warnings.get_child_count() >= 2, "the warnings strip shows chips")

	# Alerts: an arrow points off-screen, and clicking it moves the camera there.
	var far := Vector2i(g.width - 1 - me.heart.x, g.height - 1 - me.heart.y)
	hud.alerts.raise(far, "fight")
	await process_frame
	await process_frame
	var arrow: TextureButton = hud.alerts.alerts[0]["button"]
	check(arrow.visible, "an off-screen fight gets an edge arrow")
	arrow.pressed.emit()
	await _wait(0.6)
	var rig: CameraRig = hud.hand.rig
	check(Vector2(rig.position.x, rig.position.z).distance_to(Vector2(far) * Defs.TILE_SIZE) < 6.0, "clicking the arrow goes there")
	hud.alerts.clear()

	# A memo that happened somewhere can be clicked to go there.
	hud.show_notice("Your Hellhound was knocked out by a Paladin!")
	hud.notices.tag_newest(me.heart)
	var slip: Control = hud.notices._recent.get_child(hud.notices._recent.get_child_count() - 1)
	var jumped := []
	hud.notices.jump.connect(func(t: Vector2i) -> void: jumped.append(t))
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	slip.gui_input.emit(click)
	check(slip.mouse_filter == Control.MOUSE_FILTER_STOP and jumped == [me.heart], "clicking a pinned memo jumps there")


## The floating layout: clusters in the corners and the tray at the bottom, nothing along the
## screen's edges, the world between them; it still fits at a big UI scale.
func _layout_checks(hud: Node) -> void:
	for ui_scale in [1.0, 1.25]:
		GameSettings.ui_scale = ui_scale
		await process_frame
		await process_frame
		await process_frame
		var view: Vector2 = hud.size
		var inv: Transform2D = hud.get_global_transform().affine_inverse()
		var rect := func(c: Control) -> Rect2: return Rect2(inv * c.global_position, c.size)
		var top_l: Rect2 = rect.call(hud._top)
		var top_r: Rect2 = rect.call(hud._top_right)
		var map: Rect2 = rect.call(hud._map_frame)
		var tray: Rect2 = rect.call(hud.commands)
		var file: Rect2 = rect.call(hud._right)
		var screen := Rect2(Vector2.ZERO, view).grow(-8.0)
		var floating := true
		for r: Rect2 in [top_l, top_r, map, tray, file]:
			floating = floating and screen.encloses(r) and r.size.x < view.x * 0.7
		check(floating, "x%.2f: every cluster floats clear of the screen's edges, none runs across it" % ui_scale)
		check(top_l.end.y <= hud.TOP_H + 2 and top_r.end.y <= hud.TOP_H + 2 and top_l.end.x + 10 <= top_r.position.x,
			"x%.2f: the top's clusters sit in its corners with a gap between them (%d..%d)" % [ui_scale, top_l.end.x, top_r.position.x])
		check(map.end.x < tray.position.x and tray.end.x < file.position.x and file.end.x <= view.x,
			"x%.2f: site plan, tray and file sit side by side (%d..%d, %d..%d, %d..%d of %d)" % [
			ui_scale, map.position.x, map.end.x, tray.position.x, tray.end.x, file.position.x, file.end.x, view.x])
		check(tray.size.y <= 310 and map.position.y > view.y * 0.6 and tray.position.y > view.y * 0.6,
			"x%.2f: the bottom clusters stay low (tray %d high)" % [ui_scale, tray.size.y])
		check(hud.mouse_filter == Control.MOUSE_FILTER_IGNORE and hud._top.mouse_filter == Control.MOUSE_FILTER_IGNORE
			and hud._right.mouse_filter == Control.MOUSE_FILTER_IGNORE, "x%.2f: the world takes the mouse between the clusters" % ui_scale)
	GameSettings.ui_scale = 1.0
	await process_frame
	# Pointing at the console (tutorial, campaign unlocks).
	var lair: Control = hud.command_button("room", Defs.Room.LAIR)
	check(lair == hud.commands._room_btns[Defs.Room.LAIR], "command_button finds a room's button")
	check(hud.command_button("spell", Defs.Spell.REVIEW) == hud.commands._spell_btns[Defs.Spell.REVIEW]
		and hud.command_button("trap", Defs.Trap.SHREDDER) == hud.commands._trap_btns[Defs.Trap.SHREDDER], "...and spells' and traps'")
	for tab in ["rooms", "spells", "traps", "staff", "goals", "map"]:
		check(hud.console_tab(tab) is Control and hud.console_tab(tab).is_visible_in_tree(), "console_tab(%s) is on screen" % tab)
	hud.show_console_tab("staff")
	await _wait(0.4)
	var imp_tile: Control = hud.command_button("staff", Defs.Creature.IMP)
	check(imp_tile != null and imp_tile.is_visible_in_tree(), "the Staff tab has an Imps tile")
	hud.show_console_tab("goals")
	await process_frame
	check(hud.objectives_slot.is_visible_in_tree(), "the Goals tab holds the objectives slot")
	hud.show_console_tab("rooms")
	# The info line: the tool in hand, else what the pointer is on.
	for c: Creature in hud.client.state.creatures.values():
		if c.faction == hud.client.faction and c.kind == Defs.Creature.IMP:
			hud._info_override = c.id
			break
	await process_frame
	# DRAMA: the title is the creature's name ("Imp" before it has a file).
	var named: String = ProfileRows.display_name(hud.client.state.get_creature(hud._info_override))
	check(hud._banner.visible and hud._banner_title.text == named and "Lv" in String(hud._banner_hint.text),
		"the info line describes a creature under the pointer (%s: %s)" % [hud._banner_title.text, hud._banner_hint.text])
	hud._info_override = -1
	await process_frame
	check(not hud._banner.visible, "and hides when the pointer is on nothing")
	check(hud.digest.visible and not hud.card.visible, "with nothing picked, the file box shows the goals")


## Settings that act on the running match (Settings > Video / Accessibility).
func _settings_checks(main: Node, hud: Node, client: Client) -> void:
	var world: WorldView = main.get_node("World")
	# Colourblind keeper colours: one palette for every view, read live.
	var was := GameSettings.colorblind
	GameSettings.colorblind = true
	check(GameSettings.keeper_color(1, client.state) == GameSettings.COLORBLIND_FACTIONS[1], "colourblind keepers get the safe palette")
	GameSettings.colorblind = false
	check(GameSettings.keeper_color(1, client.state) == client.state.factions[1].color, "otherwise the match's own colours")
	check(GameSettings.keeper_color(Defs.HEROES, client.state) == Defs.side_color(Defs.HEROES), "heroes keep Heaven's colour")
	GameSettings.colorblind = was
	# Screen shake follows big hits, unless reduced.
	var rig := world.rig
	rig.focus(TerrainMesher.tile_center(client.state.grid, client.my_faction().heart), true)
	GameSettings.reduce_shake = false
	world.fx.on_event({"t": GameState.Ev.FX, "fx": "heart_hit", "p": client.my_faction().heart, "f": 1})
	check(rig.shaking(), "a hit on your Boss shakes the camera")
	await _wait(1.0)
	check(not rig.shaking(), "the shake settles")
	GameSettings.reduce_shake = true
	rig.shake(1.0)
	check(not rig.shaking(), "Reduce screen shake stops it")
	GameSettings.reduce_shake = false
	# Video details apply to the running world: outlines and particle density.
	GameSettings.outlines = false
	GameSettings.particles = 0.5
	GameSettings.apply_view(null, world)
	check(Models._outline == null or float(Models._outline.get_shader_parameter("width")) == 0.0, "ink outlines turn off")
	var fx_parts := world.find_children("*", "CPUParticles3D", true, false)
	var halved := true
	for n: CPUParticles3D in fx_parts:
		halved = halved and n.amount == maxi(1, roundi(int(n.get_meta("base_amount", n.amount)) * 0.5))
	check(halved, "running particle emitters follow the density (%d)" % fx_parts.size())
	GameSettings.set_quality("high")
	GameSettings.apply_view(null, world)
	# The handbook lists the office rooms' keys.
	hud.toggle_help()
	var help_text := ""
	for l: Label in hud._help.find_children("*", "Label", true, false):
		help_text += l.text + "\n"
	check(hud._help.visible and help_text.contains("Shift+2 - 5"), "the handbook opens and lists the office room keys")
	hud.toggle_help()
	check(not hud._help.visible, "and closes again")


func _run() -> void:
	var session: Node = root.get_node("Session")

	# Main menu over the attract-mode dungeon.
	var main := await _boot({"mode": "menu"})
	var menu: Node = main.get_node("UI/MainMenu")
	check(menu != null, "main menu shows")
	check(not main.has_node("UI/Hud"), "no HUD behind the menu")
	check(session.client.is_ready(), "attract dungeon is running")
	var started: Array = []
	menu.start.connect(func(b: Dictionary) -> void: started.append(b))
	for entry in ["Career", "Skirmish", "Tutorial", "Multiplayer"]:
		check(menu._menu.has_node(entry), "the menu has %s" % entry)
	for entry in ["Load", "Settings", "Quit"]:
		check(menu._extras.has_node(entry), "the menu has %s" % entry)
	var new_game: Button = menu._menu.get_node("Skirmish")
	new_game.pressed.emit()
	check(menu._new_dialog.visible and started.is_empty(), "Skirmish opens the setup dialog")
	# Small site, 3 keepers, hard rivals, no heroes, seed 77.
	for b: Button in menu._new_dialog.find_children("*", "Button", true, false):
		if b is CheckButton:
			b.button_pressed = false
		elif b.has_meta("value") and str(b.get_meta("value")) in ["small", "3", "hard"]:
			b.pressed.emit()
	menu._seed_edit.text = "77"
	menu._start_single()
	await _wait(0.4)  # the menu fades out first
	check(started.size() == 1 and started[0]["mode"] == "single", "the dialog asks for a single player boot")
	var cfg: Dictionary = started[0] if not started.is_empty() else {}
	check(cfg.get("size") == "small" and int(cfg.get("keepers", 0)) == 3 and cfg.get("ai") == "hard" \
		and cfg.get("heroes") == false and int(cfg.get("seed", -1)) == 77, "the setup reaches the boot dictionary (%s)" % cfg)

	# The menu restarts the scene into a game.
	await _wait(1.0)
	main = current_scene
	check(main.has_node("UI/Hud"), "New Game boots into the HUD")
	var hud: Node = main.get_node("UI/Hud")
	var client: Client = session.client
	check(client.is_ready() and client.my_faction() != null, "single player session started")
	var st: GameState = client.state
	check(st.factions.size() == 3 and st.grid.width == MatchConfig.SIZES["small"] and st.map_seed == 77 and st.next_wave < 0,
		"the match uses the dialog's settings")
	check(st.factions[1].ai == KeeperAI.Level.HARD and st.factions[2].ai == KeeperAI.Level.HARD and st.factions[0].ai == -1,
		"the rivals are hard AI keepers, you are not")
	check(hud.status.visible, "the Boss / audit status shows")

	# Data-driven rooms tab: one button per buildable room plus Sell.
	check(hud.commands._room_btns.size() == Defs.BUILDABLE_ROOMS.size() + 1, "rooms tab lists every buildable room + sell")
	var lair: Button = hud.commands._room_btns[Defs.Room.LAIR]
	lair.button_pressed = true
	check(hud.hand.mode == HandController.Mode.BUILD and hud.hand.build_room == Defs.Room.LAIR, "room button enters build mode")
	await process_frame
	check(hud._banner.visible, "mode banner shows while building")
	hud.hand.set_mode(HandController.Mode.SUMMON)
	await process_frame
	check(not lair.button_pressed and hud.commands._spell_btns[0].button_pressed, "hotkey modes sync the buttons")
	hud.hand.set_mode(HandController.Mode.HAND)

	# Data-driven spells and traps tabs.
	check(hud.commands._spell_btns.size() == Defs.SPELL_PROPS.size(), "spells tab lists every spell")
	check(hud.commands._trap_btns.size() == Defs.TRAP_PROPS.size() + 1, "traps tab lists every trap and door + dismantle")
	await process_frame
	var overtime: Button = hud.commands._spell_btns[Defs.Spell.OVERTIME]
	check(overtime.disabled, "spells are locked until researched")
	var shredder: Button = hud.commands._trap_btns[Defs.Trap.SHREDDER]
	shredder.button_pressed = true
	check(hud.hand.mode == HandController.Mode.TRAP and hud.hand.trap_kind == Defs.Trap.SHREDDER, "trap button enters trap mode")
	await process_frame
	check(hud._banner.visible and hud.commands._tab == 2, "trap mode shows the banner and the Traps tab")
	hud.hand.set_mode(HandController.Mode.SPELL, Defs.Spell.REVIEW)
	await process_frame
	check(hud.commands._spell_btns[Defs.Spell.REVIEW].button_pressed and not shredder.button_pressed, "spell mode syncs the buttons")
	hud.hand.set_mode(HandController.Mode.HAND)

	# Notices land in the memo log.
	hud.show_notice("Payday! Everyone got paid. Morale is up.")
	check(hud.notices._entries.size() >= 1 and hud.notices._entries[0]["icon"] == "clock", "notices go to the memo log with an icon")

	# Selecting a creature pins the card.
	var imp_id := -1
	for c: Creature in client.state.creatures.values():
		if c.faction == client.faction:
			imp_id = c.id
			break
	hud.select_creature(imp_id)
	await process_frame
	check(hud.card.visible, "selected creature shows the card")

	await _hud_checks(hud, client)
	hud.card.closed.emit()
	await _layout_checks(hud)
	await _settings_checks(main, hud, client)

	# Results: when your heart falls, the review shows after a moment and pauses the game.
	session.host.sim.combat.defeat_keeper(client.faction, 1)
	await _wait(3.4)
	check(hud.results.visible and paused, "defeat shows the results screen")
	check(hud.results._ribbon_title.text == "DEFEAT", "it says DEFEAT")
	hud.results.close()
	await process_frame
	check(not paused, "keep watching closes it and resumes")

	# Esc in hand mode opens the coffee break and pauses single player.
	_key(KEY_ESCAPE)
	await process_frame
	check(hud.pause_menu.visible and paused, "Esc opens the pause menu and pauses")
	_key(KEY_ESCAPE)
	await process_frame
	check(not hud.pause_menu.visible and not paused, "Esc again resumes")

	# Quit to the main menu.
	hud.open_pause()
	hud.pause_menu.quit_to_menu.emit()
	await _wait(1.0)
	main = current_scene
	check(main.has_node("UI/MainMenu") and not paused, "quit to menu returns to the main menu")

	print("UI SMOKE: ", "PASSED" if _fails == 0 else "FAILED (%d)" % _fails)
	quit(1 if _fails > 0 else 0)
