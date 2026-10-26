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
	var new_game: Button = menu._menu.get_child(0)
	new_game.pressed.emit()
	check(menu._new_dialog.visible and started.is_empty(), "New Game opens the setup dialog")
	# Small site, 3 keepers, hard rivals, no heroes, seed 77.
	for b: Button in menu._new_dialog.find_children("*", "Button", true, false):
		if b is CheckButton:
			b.button_pressed = false
		elif b.has_meta("value") and str(b.get_meta("value")) in ["small", "3", "hard"]:
			b.pressed.emit()
	menu._seed_edit.text = "77"
	menu._start_single()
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
	check(hud.status.visible, "the Heart / audit status shows")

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
