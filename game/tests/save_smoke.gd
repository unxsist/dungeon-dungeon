extends SceneTree
## Save/load tests: determinism (save at tick T, keep running K ticks, load the save into a fresh
## host, run K ticks, compare state hashes), the slot files, and the menus that use them.
##   godot --headless -s res://tests/save_smoke.gd [-- --only=determinism|files|ui --quick]
## No Hud / MainMenu / SaveDirector / PauseMenu type hints: they use the Session autoload, and a -s
## script compiles before autoloads exist.

var _fails := 0
var _checks := 0
var _quick := false


func check(cond: bool, what: String) -> void:
	_checks += 1
	print(("  ok   " if cond else "  FAIL ") + what)
	if not cond:
		_fails += 1


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var only := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			only = a.trim_prefix("--only=")
		elif a == "--quick":
			_quick = true
	var t0 := Time.get_ticks_msec()
	if only == "" or "determinism" in only:
		_determinism()
	if only == "" or "files" in only:
		_files()
	if only == "" or "ui" in only:
		await _ui()
	print("")
	print("%s: %d checks, %d failed (%d s)" % ["ALL PASSED" if _fails == 0 else "FAILED", _checks, _fails,
		(Time.get_ticks_msec() - t0) / 1000])
	quit(1 if _fails > 0 else 0)


# --- Determinism ---------------------------------------------------------------

## A host like Session builds one: every keeper but the human slots on AI.
func _new_host(state: GameState, slots: Array[int], ai: int) -> Host:
	var host := Host.new()
	host.auto_tick = false
	host.setup(state, slots, ai)
	root.add_child(host)
	return host


func _save_of(host: Host, slots: Array[int]) -> Dictionary:
	var data := SaveGame.capture(host.sim, {"slots": slots, "ai": host.ai_level, "faction": slots[0] if not slots.is_empty() else 0},
		{"size": "small", "seed_used": host.sim.state.map_seed}, {"mode": "single"})
	# Through bytes, like the file.
	return bytes_to_var(var_to_bytes(data))


## Run `run` ticks, save, then compare the original and a restored host for `after` ticks.
## Returns the tick where they first differ (-1: never).
func _compare(name: String, host: Host, slots: Array[int], run: int, after: int) -> int:
	for i in run:
		host.step_once()
	var data := _save_of(host, slots)
	check(SaveGame.check(data) == "", "%s: the save is valid" % name)
	var copy := Host.new()
	copy.auto_tick = false
	root.add_child(copy)
	SaveGame.restore_host(copy, data)
	check(copy.sim.state.compute_hash() == host.sim.state.compute_hash(), "%s: the loaded state matches at tick %d" % [name, host.sim.state.tick])
	var differ := -1
	for i in after:
		host.step_once()
		copy.step_once()
		if (i % 50 == 49 or i == after - 1) and copy.sim.state.compute_hash() != host.sim.state.compute_hash():
			differ = host.sim.state.tick
			_explain(host.sim, copy.sim)
			break
	check(differ < 0, "%s: %d ticks after loading, the hashes still match%s" % [name, after,
		"" if differ < 0 else " (they part at tick %d)" % differ])
	# The host-only state matches too (catches state that only shows up later).
	if differ < 0:
		var a := var_to_bytes(_save_of(host, slots)["sim"])
		var b := var_to_bytes(_save_of(copy, slots)["sim"])
		check(a == b, "%s: host-only state matches after %d ticks" % [name, after])
		if a != b:
			_explain_sim(_save_of(host, slots)["sim"], _save_of(copy, slots)["sim"], "")
	copy.queue_free()
	return differ


## Print where two states differ (creatures first).
func _explain(a: Simulation, b: Simulation) -> void:
	var da := a.state.to_dict()
	var db := b.state.to_dict()
	for k: String in da:
		if var_to_bytes(da[k]) != var_to_bytes(db[k]):
			print("    state differs in ", k)
	for id: int in a.state.creatures:
		var ca: Creature = a.state.creatures[id]
		var cb: Creature = b.state.creatures.get(id)
		if not cb or var_to_bytes(ca.to_dict()) != var_to_bytes(cb.to_dict()):
			print("    creature %d (%s): %s vs %s" % [id, Defs.creature_title(ca.kind), ca.to_dict(), cb.to_dict() if cb else "gone"])
			break
	_explain_sim(a.save_data(), b.save_data(), "")


func _explain_sim(a: Variant, b: Variant, path: String, depth: int = 0) -> void:
	if var_to_bytes(a) == var_to_bytes(b) or depth > 6:
		return
	if a is Dictionary and b is Dictionary:
		var shown := 0
		for k: Variant in a:
			if not (b as Dictionary).has(k):
				print("    %s/%s only in the original" % [path, k])
			elif var_to_bytes(a[k]) != var_to_bytes(b[k]):
				_explain_sim(a[k], b[k], "%s/%s" % [path, k], depth + 1)
				shown += 1
			if shown >= 3:
				return
		if (a as Dictionary).keys() != (b as Dictionary).keys():
			print("    %s: keys differ in order or content" % path)
		return
	print("    %s: %s vs %s" % [path, str(a).left(300), str(b).left(300)])


func _determinism() -> void:
	print("--- determinism")
	var k := 1500 if _quick else 4000
	# Every keeper on AI with heroes: digging, building, recruiting, audits and raids.
	var slots: Array[int] = []
	var h := _new_host(MatchConfig.generate({"size": "small", "keepers": 3}, 1234), slots, KeeperAI.Level.HARD)
	h.sim.heroes.targets.assign([0, 1, 2])
	_compare("AI match (early)", h, slots, 1200, k)
	_compare("AI match (mid)", h, slots, 4000 if _quick else 9000, k)
	# The test has teeth: the replicated state alone (what a joining client gets) drifts apart.
	var data := _save_of(h, slots)
	var bare := Host.new()
	bare.auto_tick = false
	root.add_child(bare)
	bare.setup(SaveGame.build_state(data), slots, h.ai_level)
	bare.sim.heroes.targets.assign([0, 1, 2])
	var drift := false
	for i in 600:
		h.step_once()
		bare.step_once()
		if i % 50 == 49 and bare.sim.state.compute_hash() != h.sim.state.compute_hash():
			drift = true
			break
	check(drift, "without the host-only state the match drifts apart (so the test can tell)")
	bare.queue_free()
	h.queue_free()
	# A human slot that does nothing, AI rivals; then the dev scenarios with every system busy.
	var one: Array[int] = [0]
	for sc: String in ["invasion", "defenses", "spells", "raid", "rescue", "headhunt", "clash", "rally", "staff"]:
		if _quick and not sc in ["invasion", "defenses", "headhunt"]:
			continue
		var host := _new_host(MatchConfig.generate({"size": "small", "keepers": 2}, 77), one, KeeperAI.Level.NORMAL)
		DevScenarios.apply(sc, host.sim, 0)
		_compare("scenario %s" % sc, host, one, 300, 1200 if _quick else 2400)
		host.queue_free()


# --- Files ----------------------------------------------------------------------

func _files() -> void:
	print("--- files")
	SaveSlots.wipe()
	var one: Array[int] = [0]
	var host := _new_host(MatchConfig.generate({"size": "small", "keepers": 2}, 99), one, KeeperAI.Level.EASY)
	for i in 400:
		host.step_once()
	var img := Image.create(64, 36, false, Image.FORMAT_RGB8)
	img.fill(Color.DARK_RED)
	var data := SaveGame.capture(host.sim, {"slots": one, "ai": host.ai_level, "faction": 0}, {"size": "small", "seed_used": 99}, {"mode": "single"})
	check(SaveSlots.write("2", data, img) == OK, "writes slot 2")
	check(SaveSlots.write("quick", data, null) == OK, "writes the quick slot without a thumbnail")
	var back := SaveSlots.read("2")
	check(SaveGame.check(back) == "", "reads slot 2 back")
	check(var_to_bytes(back["state"]) == var_to_bytes(data["state"]), "the state survives the file")
	var list := SaveSlots.list()
	check(list.size() == 2, "two saves listed (%d)" % list.size())
	check(SaveSlots.thumbnail("2") != null, "slot 2 has a thumbnail")
	check(SaveSlots.thumbnail("quick") == null, "the quick save has none")
	var meta: Dictionary = list[0]
	check(meta.has("title") and meta.has("tick") and meta.has("gold") and meta.has("staff") and meta.has("map"),
		"metadata has branch, time, gold, staff and map (%s)" % meta)
	check(int(meta["tick"]) == host.sim.state.tick, "metadata time in office")
	# Corrupt and future files are refused politely.
	var f := FileAccess.open(SaveSlots.path("3"), FileAccess.WRITE)
	f.store_string("not a save")
	f.close()
	check(SaveSlots.read("3").is_empty(), "a damaged file reads as empty")
	var future := data.duplicate()
	future["version"] = SaveGame.VERSION + 1
	check(SaveGame.check(future) != "", "a newer version is refused")
	SaveSlots.delete("3")
	SaveSlots.delete("2")
	check(SaveSlots.list().size() == 1, "deleting a slot removes it")
	check(SaveSlots.latest() == "quick", "Continue picks the newest save")
	# Extras: other systems put their context in the file.
	SaveGame.register_extra("test_ctx", func() -> Variant: return {"mission": 3}, func(v: Variant) -> void: _extra_back = v)
	var with_extra := SaveGame.capture(host.sim, {"slots": one, "ai": host.ai_level, "faction": 0}, {}, {})
	SaveGame.apply_extras(bytes_to_var(var_to_bytes(with_extra)))
	check(_extra_back is Dictionary and int(_extra_back.get("mission", 0)) == 3, "extra context comes back on load")
	check(int(SaveGame.loaded_extra.get("test_ctx", {}).get("mission", 0)) == 3, "and stays readable for late starters")
	SaveGame.unregister_extra("test_ctx")
	host.queue_free()
	SaveSlots.wipe()


var _extra_back: Variant = null


# --- UI -------------------------------------------------------------------------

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


## Wait for the scene main.gd restarts into.
func _next_scene(old: Node) -> Node:
	for i in 60:
		await _wait(0.1)
		if current_scene != old and is_instance_valid(current_scene) and current_scene.is_inside_tree():
			await _wait(0.5)
			return current_scene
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


func _ui() -> void:
	print("--- ui")
	SaveSlots.wipe()
	Keybinds.reset()
	var session: Node = root.get_node("Session")
	var main := await _boot({"mode": "single", "size": "small", "keepers": 2, "seed": 5, "heroes": false, "ai": "easy"})
	var hud: Node = main.get_node("UI/Hud")
	var saves: Node = main.get_node("SaveDirector")
	check(saves != null and saves.can_save(), "a single player match can be saved (%s)" % (saves.why_not() if saves else "no director"))
	var host: Host = session.host
	for i in 300:
		host.step_once()
	await _wait(0.2)

	# Game speed: paused, the host stops ticking; 3x runs three times as many ticks.
	session.set_speed(0.0)
	var t0: int = host.sim.state.tick
	await _wait(0.4)
	check(host.sim.state.tick == t0 and host.speed == 0.0, "paused: no ticks (%d -> %d)" % [t0, host.sim.state.tick])
	session.set_speed(3.0)
	t0 = host.sim.state.tick
	await _wait(0.5)
	var fast: int = host.sim.state.tick - t0
	check(fast >= 22, "3x runs about 30 ticks in half a second (%d)" % fast)
	_key(KEY_P)
	await process_frame
	check(session.speed == 0.0, "P pauses")
	_key(KEY_P)
	await process_frame
	check(session.speed == 1.0, "P again resumes at 1x")
	_key(KEY_EQUAL)
	await process_frame
	check(session.speed == 2.0, "= speeds up")
	_key(KEY_MINUS)
	await process_frame
	check(session.speed == 1.0, "- slows down")
	check(hud.get_node("GameSpeed").visible, "the speed widget shows in single player")

	# Save into drawer 3, quick save with F5.
	session.set_speed(0.0)
	var err: int = await saves.save_to("3")
	check(err == OK and not SaveSlots.meta("3").is_empty(), "saves into drawer 3")
	var saved_tick: int = host.sim.state.tick
	var saved_hash: int = host.sim.state.compute_hash()
	var meta := SaveSlots.meta("3")
	check(int(meta.get("tick", -1)) == saved_tick and String(meta.get("title", "")) == client_name(session),
		"the drawer knows the branch and the time (%s)" % meta)
	_key(KEY_F5)
	await _wait(0.3)
	check(not SaveSlots.meta(SaveSlots.QUICK).is_empty(), "F5 quick saves")

	# The autosave: every N minutes of play into its own drawer.
	var mins := GameSettings.autosave_minutes
	GameSettings.autosave_minutes = 1
	saves._schedule_auto()
	for i in 60 * Defs.TICK_RATE + 5:
		host.step_once()
	for i in 3:
		await process_frame
	check(not SaveSlots.meta(SaveSlots.AUTO).is_empty() and bool(SaveSlots.meta(SaveSlots.AUTO).get("auto", false)),
		"a minute of play later, the autosave drawer is filled")
	GameSettings.autosave_minutes = mins
	saves._schedule_auto()
	saved_tick = host.sim.state.tick
	err = await saves.save_to("3")
	saved_hash = host.sim.state.compute_hash()

	# The coffee break: Save and Load open the filing cabinet.
	hud.open_pause()
	await process_frame
	var pm: Node = hud.pause_menu
	check(pm.visible and not pm._save_btn.disabled and not pm._load_btn.disabled, "the coffee break offers Save and Load")
	pm._open_files(0)
	await process_frame
	check(pm._files.visible and pm._files._list.get_child_count() == SaveSlots.all_slots().size(), "Save lists every drawer")
	var auto_card: Button = pm._files._list.get_node("Slot_auto")
	check(auto_card.disabled, "the autosave drawer is read-only")
	pm._back()
	pm._open_files(1)
	await process_frame
	check(pm._files._list.get_child_count() == 3, "Load lists the filled drawers (%d)" % pm._files._list.get_child_count())
	pm.close()

	# Load drawer 3 back: the scene restarts into the saved match.
	for i in 200:
		host.step_once()
	check(host.sim.state.compute_hash() != saved_hash, "the match moved on since the save")
	saves.load_requested.emit("3")
	main = await _next_scene(main)
	check(main.has_node("UI/Hud") and main._loaded, "loading restarts into the match")
	host = session.host
	check(host != null and host.sim.state.tick >= saved_tick and host.sim.state.tick < saved_tick + 60,
		"the loaded match starts at the saved time (%d vs %d)" % [host.sim.state.tick if host else -1, saved_tick])
	var client: Client = session.client
	check(client.is_ready() and client.state.factions.size() == 2 and client.my_faction() != null, "you are back at your desk")

	# Quick load (F9) and the main menu's Continue.
	_key(KEY_F9)
	main = await _next_scene(main)
	check(main.has_node("UI/Hud") and main._loaded, "F9 quick loads")
	main.get_node("UI/Hud").quit_to_menu.emit()
	main = await _next_scene(main)
	var menu: Node = main.get_node("UI/MainMenu")
	var cont: Button = menu._menu.get_node("Continue")
	check(cont.visible, "Continue shows when there is a save")
	check(String(cont.get_node("Caption").text).begins_with("Drawer 3"), "Continue picks the newest save (%s)" % cont.get_node("Caption").text)
	cont.pressed.emit()
	main = await _next_scene(main)
	check(main.has_node("UI/Hud") and main._loaded, "Continue loads it")

	# Settings and keys, from the main menu.
	main.get_node("UI/Hud").quit_to_menu.emit()
	main = await _next_scene(main)
	menu = main.get_node("UI/MainMenu")
	menu.open_dialog("settings:3")
	await process_frame
	var sp: Node = menu._settings
	check(sp.visible and sp.tab == 3, "settings open on the Controls tab")
	var btn: Button = sp._key_buttons[[&"build_lair", 0]]
	btn.pressed.emit()
	_key(KEY_L)
	await process_frame
	check(Keybinds.keys(&"build_lair")[0] == KEY_L, "a key can be rebound (Lair on L)")
	var ev := InputEventKey.new()
	ev.physical_keycode = KEY_L
	ev.pressed = true
	check((Keybinds.translate(ev) as InputEventKey).physical_keycode == KEY_3, "L reaches the hand as the Lair's old key")
	ev.physical_keycode = KEY_3
	check((Keybinds.translate(ev) as InputEventKey).physical_keycode == KEY_NONE, "3 no longer builds a Lair")
	(sp._key_buttons[[&"build_library", 0]] as Button).pressed.emit()
	_key(KEY_L)
	await process_frame
	check(Keybinds.all_conflicts().has(KEY_L) and sp._conflict_head.visible, "a key on two actions is flagged")
	Keybinds.reset()
	check(Keybinds.keys(&"build_lair")[0] == KEY_3 and Keybinds.all_conflicts().is_empty(), "reset to defaults")
	for i in sp.TABS.size():
		sp.show_tab(i)
		await process_frame
		check(sp._pages[i].visible, "settings tab %s shows" % sp.TABS[i][0])
	var rev := GameSettings.revision
	GameSettings.set_quality("low")
	GameSettings.save_settings()
	await process_frame
	await process_frame
	check(GameSettings.revision > rev and not GameSettings.shadows, "a quality preset sets its details")
	GameSettings.set_quality("high")
	GameSettings.save_settings()
	# Particle density applies to effects as they appear; reduced flashes dim FX lights.
	GameSettings.particles = 0.5
	var sparks := CPUParticles3D.new()
	sparks.amount = 20
	root.add_child(sparks)
	await process_frame
	await process_frame
	check(sparks.amount == 10, "particle density halves new effects (%d)" % sparks.amount)
	sparks.queue_free()
	GameSettings.set_quality("high")
	sp.closed.emit()
	menu.open_dialog("credits")
	await _wait(0.3)
	check(menu._credits.visible and menu._credits._column.get_child_count() > 10, "the Employee Directory rolls")
	menu._credits.closed.emit()
	check(not menu._credits.visible and menu._menu.visible, "and closes back to the menu")
	menu.open_dialog("multiplayer")
	await process_frame
	check(menu._multi_dialog.visible and menu._multi_dialog.find_child("Steam", true, false).disabled, "Multiplayer: LAN now, Steam coming soon")
	SaveSlots.wipe()


func client_name(session: Node) -> String:
	return (session.client as Client).my_faction().display_name
