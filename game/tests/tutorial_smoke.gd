extends SceneTree
## Orientation Day end to end: boots the tutorial like the main menu does, then plays every
## step through commands (as the hand would) and host ticks, checking that the guide moves on,
## Head Office speaks (with subtitles) and the host lends its hand. Ends with the victory
## results screen and "Main menu" (the restart that crashed on macOS). Also checks the advisor
## and the narrator's subtitles-only path.
##   godot --headless --path game -s res://tests/tutorial_smoke.gd
## No Hud / Narrator type hints: -s scripts compile before the Session autoload exists.

var _fails := 0
var session: Node
var client: Client
var guide: Node
var main: Node


func check(cond: bool, what: String) -> void:
	print(("  ok   " if cond else "  FAIL ") + what)
	if not cond:
		_fails += 1


func _initialize() -> void:
	_run.call_deferred()


func _wait(sec: float) -> void:
	await create_timer(sec).timeout


func _boot(boot: Dictionary) -> Node:
	session.set_meta("boot", boot)
	var m: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(m)
	current_scene = m
	await _wait(0.8)
	return current_scene


## Run the host for n ticks (as fast as possible), then let the guide look.
func _ticks(n: int) -> void:
	for i in n:
		session.host.step_once()
	await _wait(0.25)


## Tick until cond() holds (or max ticks), in chunks; true if it held.
func _until(cond: Callable, max_ticks: int) -> bool:
	var t := 0
	while t < max_ticks:
		if cond.call():
			return true
		await _ticks(100)
		t += 100
	return cond.call()


func _cmd(c: Dictionary) -> void:
	client.send_command(c)


func _step_id() -> String:
	return Tutorial.STEPS[guide.step]["id"] if guide.step >= 0 else ""


func _at(id: String) -> bool:
	return _step_id() == id


func _mine(pred: Callable) -> Creature:
	for c: Creature in client.state.creatures.values():
		if c.faction == client.faction and pred.call(c):
			return c
	return null


func _run() -> void:
	session = root.get_node("Session")
	main = await _boot({"mode": "tutorial"})
	client = session.client
	guide = main.get_node_or_null("TutorialGuide")
	check(guide != null, "the tutorial boot runs a TutorialGuide")
	if guide == null:
		_finish()
		return
	session.host.auto_tick = false
	var st: GameState = client.state
	var f := client.faction
	var rival := Tutorial.rival(st, f)
	await _wait(0.4)
	check(st.grid.width == Tutorial.SIZE and st.map_seed == Tutorial.SEED and st.factions.size() == 2, "the fixed Orientation Day map")
	check(st.next_wave < 0 and st.factions[rival].ai == -1 and not session.host.sim.keepers.has(rival), "no hero waves, an idle rival")
	check(Tutorial.room_tiles(st, rival, Defs.Room.LAIR) > 0 and _count(rival) >= 3, "the rival has a base and staff")
	check(st.grid.get_kind(Tutorial.seam(st, f)) == Defs.Tile.GOLD and st.grid.get_kind(Tutorial.portal(st, f)) == Defs.Tile.PORTAL,
		"the seam and portal are where the tutorial points")
	check(session.host.sim.heroes.gate_for(f).x >= 0, "you have a Pearly Gate for the audit")
	check(_at("camera"), "it starts at step 1 (%s)" % _step_id())
	var hud: Node = main.get_node("UI/Hud")
	var panel: Node = hud.find_child("ObjectivesPanel", true, false)
	check(panel != null and panel.visible, "the objectives memo shows")
	await _wait(2.2)
	var narrator: Node = main.get_node("Narrator")
	var subs: Node = main.get_node("UI/Hud/Subtitles")
	check(narrator.said.has("tut_welcome") and not narrator.said.has("welcome"), "Head Office opens with the tutorial briefing")
	check(subs.current_text().begins_with("Head Office: Welcome to Orientation Day"), "with subtitles (%s)" % subs.current_text())

	# 1. Camera.
	var world: Node = main.get_node("World")
	world.rig.focus(world.rig.camera.global_position + Vector3(40, 0, 40), true)
	await _wait(0.5)
	check(_at("dig"), "moving the camera completes step 1 (%s)" % _step_id())
	# 2. Mark the seam.
	var s := Tutorial.seam(st, f)
	check(guide.pointer.is_pointing(), "the pointer shows the seam")
	_cmd({"c": Simulation.Cmd.MARK_DIG, "a": s + Vector2i(-1, -1), "b": s + Vector2i(1, 0), "on": true})
	await _ticks(2)
	check(_at("haul"), "marking the gold completes step 2 (%s)" % _step_id())
	# 3. Imps haul gold in.
	check(await _until(func() -> bool: return not _at("haul"), 4000), "imps dig and haul %d gold (%s)" % [Tutorial.HAUL_GOLD, _step_id()])
	# 4-5. Rooms on claimed floor (claim it the quick way, then build like the hand does).
	var th: TutorialHost = main._tutorial_host
	var h := st.factions[f].heart
	var dir := Tutorial.toward_centre(st.grid, h)
	var o := func(dx: int, dy: int) -> Vector2i: return h + Vector2i(dx * dir.x, dy * dir.y)
	th._claim_block(f, o.call(3, -2), o.call(10, 10))
	th._claim_block(f, o.call(-2, 3), o.call(2, 8))
	_cmd({"c": Simulation.Cmd.CHEAT, "gold": 3000})
	await _ticks(2)
	check(_at("treasury"), "next: a Treasury (%s)" % _step_id())
	await _wait(0.3)
	var treasury_tile: Control = hud.command_button("room", Defs.Room.TREASURY)
	check(treasury_tile != null and guide.pointer._control == treasury_tile, "the pointer shows the Treasury tile on the console")
	hud.show_console_tab("spells")
	await _wait(0.3)
	check(guide.pointer._control == hud.console_tab("rooms"), "on another tab it points at the Rooms tab plate")
	hud.show_console_tab("rooms")
	_cmd({"c": Simulation.Cmd.BUILD_ROOM, "a": o.call(3, -2), "b": o.call(5, 0), "r": Defs.Room.TREASURY})
	await _ticks(2)
	check(_at("rooms"), "the Treasury completes step 4 (%s)" % _step_id())
	_cmd({"c": Simulation.Cmd.BUILD_ROOM, "a": o.call(3, 2), "b": o.call(5, 4), "r": Defs.Room.LAIR})
	await _ticks(2)
	check(_at("rooms") and guide.done.get("lair", false), "a Lair ticks one box, the step waits for the Break Room")
	_cmd({"c": Simulation.Cmd.BUILD_ROOM, "a": o.call(6, -2), "b": o.call(8, 0), "r": Defs.Room.BREAK_ROOM})
	await _ticks(2)
	check(_at("portal"), "both rooms complete step 5 (%s)" % _step_id())
	# 6. The claimed portal hires someone.
	check(await _until(func() -> bool: return not _at("portal"), 1600), "a recruit arrives through the claimed portal (%s)" % _step_id())
	# 7. Payday: acknowledged.
	check(_at("payday") and guide.pointer.is_pointing(), "payday points at the clock")
	check(guide.pointer._control == hud.resources._items["payday"]["box"], "...in the top bar")
	panel.action.emit("ack")
	await _wait(0.1)
	check(_at("library"), "Got it completes the payday step (%s)" % _step_id())
	# Built early: the Workshop's goal stays done until its step comes.
	_cmd({"c": Simulation.Cmd.BUILD_ROOM, "a": o.call(6, 2), "b": o.call(7, 4), "r": Defs.Room.WORKSHOP})
	_cmd({"c": Simulation.Cmd.BUILD_ROOM, "a": o.call(-2, 3), "b": o.call(1, 5), "r": Defs.Room.LIBRARY})
	await _ticks(2)
	check(_at("spell") and guide.done.get("workshop", false), "the Library completes step 8; the early Workshop is noted")
	await _ticks(Defs.TICK_RATE + 2)
	check(st.arsenal.is_unlocked(f, Defs.Spell.OVERTIME), "Head Office grants the research for Overtime")
	var recruit := _mine(func(c: Creature) -> bool: return Tutorial.is_recruit(c))
	_cmd({"c": Simulation.Cmd.CAST, "s": Defs.Spell.OVERTIME, "id": recruit.id})
	await _ticks(2)
	check(_at("hand"), "casting Overtime completes step 9 (%s)" % _step_id())
	# 10. Pick up, drop, slap.
	_cmd({"c": Simulation.Cmd.PICKUP, "id": recruit.id})
	await _ticks(2)
	_cmd({"c": Simulation.Cmd.DROP, "p": o.call(4, 3)})
	await _ticks(2)
	check(guide.done.get("pick", false) and guide.done.get("drop", false), "picking up and dropping tick their boxes")
	_cmd({"c": Simulation.Cmd.SLAP, "id": recruit.id})
	await _ticks(2)
	check(_at("workshop"), "a slap completes step 10 (%s)" % _step_id())
	# 11. A trap: funded by Head Office, installed by an imp.
	_cmd({"c": Simulation.Cmd.PLACE_TRAP, "k": Defs.Trap.RED_TAPE, "p": o.call(5, 7)})
	await _ticks(2)
	check(guide.done.get("trap", false), "ordering a trap ticks its box")
	check(await _until(func() -> bool: return not _at("workshop"), 3000), "an imp installs it (%s)" % _step_id())
	# 12. The audit (the host's setup reaches the mirror with the next tick).
	await _ticks(2)
	check(_at("audit") and st.next_wave > st.tick, "the audit is scheduled (%d ticks)" % (st.next_wave - st.tick))
	check(_count(f, true) >= 2, "the temp agency made sure of two fighters")
	check(await _until(func() -> bool: return st.wave >= 1, TutorialHost.AUDIT_DELAY * Defs.TICK_RATE + 200), "the auditors arrive")
	await _ticks(2)
	check(st.next_wave < 0, "and only one audit is booked")
	for c: Creature in client.state.creatures.values():
		if c.faction == f and Tutorial.is_fighter(c) and c.state != Defs.CState.HELD:
			_cmd({"c": Simulation.Cmd.PICKUP, "id": c.id})
	await _ticks(2)
	for i in st.factions[f].hand.size():
		_cmd({"c": Simulation.Cmd.DROP, "p": h + Vector2i(1, 2)})
	await _ticks(2)
	check(guide.done.get("guard", false), "fighters by the Boss tick the guard box")
	var repelled: bool = await _until(func() -> bool: return guide.done.get("repel", false), 6000)
	if not repelled:
		for c: Creature in client.state.creatures.values().duplicate():
			if c.faction == Defs.HEROES:
				session.host.sim.despawn_creature(session.host.sim.state.get_creature(c.id), "defeated")
		await _ticks(2)
	check(repelled, "the audit is repelled")
	# 13. Rescue.
	check(await _until(func() -> bool: return _at("rescue") or _at("takeover"), 200), "then the rescue (%s)" % _step_id())
	await _ticks(2)
	if _at("rescue"):
		var down := _mine(func(c: Creature) -> bool: return c.state == Defs.CState.DOWN)
		check(down != null, "somebody is out cold")
		if down:
			_cmd({"c": Simulation.Cmd.PICKUP, "id": down.id})
			await _ticks(2)
			_cmd({"c": Simulation.Cmd.DROP, "p": o.call(4, 3)})
			await _ticks(2)
	check(_at("takeover"), "carrying them to the Lair completes step 13 (%s)" % _step_id())
	# 14. The takeover (spell unlocks are checked once a second).
	await _ticks(Defs.TICK_RATE + 2)
	var flag := TutorialHost._flag_spell()
	check(st.arsenal.is_unlocked(f, flag), "the meeting flag is cleared for use")
	check(st.factions[rival].heart_hp <= int(Defs.HEART_HP * TutorialHost.RIVAL_BOSS_HP) + 40, "the rival's Boss is weakened")
	var ground := Tutorial.rival_ground(st, f)
	_cmd({"c": Simulation.Cmd.CAST, "s": flag, "p": ground})
	await _ticks(2)
	check(guide.done.get("flag", false), "a flag on the rival's ground ticks its box")
	var closed: bool = await _until(func() -> bool: return not st.factions[rival].alive, 9000)
	check(closed, "the staff close the rival branch (rival Boss at %d)" % st.factions[rival].heart_hp)
	if not closed:
		session.host.sim.combat.defeat_keeper(rival, f)
		await _ticks(2)
	check(_at("done"), "Orientation complete (%s)" % _step_id())
	await _wait(1.0)
	check(narrator.said.has("tut_done") or narrator._queue.any(func(q: Dictionary) -> bool: return q["key"] == "tut_done"), "Head Office signs off")

	# Victory results, then Main menu: the restart must come back cleanly.
	session.host.auto_tick = true
	await _wait(3.2)
	check(hud.results.visible and paused, "the victory review shows")
	hud.results.quit_to_menu.emit()
	await _wait(1.2)
	check(current_scene.has_node("UI/MainMenu") and not paused, "Main menu from the results screen returns to the menu")

	# The advisor in a normal match (started from the menu), and text-only narrator lines.
	current_scene.get_node("UI/MainMenu").start.emit({"mode": "single", "size": "small", "keepers": 2, "ai": "easy", "seed": 5, "heroes": true})
	await _wait(1.6)
	main = current_scene
	client = session.client
	var adv: Node = main.get_node_or_null("Advisor")
	check(adv != null and main.get_node_or_null("TutorialGuide") == null, "a skirmish gets the advisor, not the tutorial")
	var tips := Advisor.suggest(client.state, client.faction)
	check(tips.size() >= 1 and tips.size() <= Advisor.MAX_ITEMS, "the advisor suggests 1-3 things (%s)" % [tips.map(func(t: Dictionary) -> String: return t["text"])])
	check(tips.any(func(t: Dictionary) -> bool: return String(t["text"]).contains("Treasury")), "no Treasury yet: build one")
	narrator = main.get_node("Narrator")
	subs = main.get_node("UI/Hud/Subtitles")
	narrator._texts["tut_good"] = ["Text only."]
	narrator._takes["tut_good"] = []
	narrator._queue.clear()
	narrator._current = ""
	narrator._idle_at = 0.0
	narrator.say("tut_good")
	await _wait(0.3)
	check(subs.current_text() == "Head Office: Text only.", "a line without a take still shows its subtitle")
	_finish()


func _count(faction: int, fighters := false) -> int:
	var n := 0
	for c: Creature in client.state.creatures.values():
		if c.faction == faction and (Tutorial.is_fighter(c) if fighters else true):
			n += 1
	return n


func _finish() -> void:
	print("TUTORIAL SMOKE: ", "PASSED" if _fails == 0 else "FAILED (%d)" % _fails)
	quit(1 if _fails > 0 else 0)
