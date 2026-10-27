extends SceneTree
## QA: save and load in every mode. A save taken mid-match is loaded into a fresh host, both run
## on and their state hashes (and host-only state) must stay equal, with nothing lost:
##  - skirmish scenarios with the new systems busy: HR captives, remains, server fires, meetings
##    (office), the new employees and temps (newstaff), the Regional Manager mid-fight (regional),
##    fog and points of interest (explore), every corporate event mid-event;
##  - campaign missions mid-objective (Objectives' progress travels in the save's extras, the
##    way CampaignRuntime saves and restores it);
##  - fog, points of interest, corporate events and objectives are compared field by field.
##  - the real thing: a mission booted through main.tscn, saved by the SaveDirector and loaded back.
##   godot --headless -s res://tests/qa_save.gd [-- --only=skirmish|campaign|ui --quick]
## No Session / main type hints: a -s script compiles before autoloads exist.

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
	if only == "" or "skirmish" in only:
		_skirmish()
	if only == "" or "campaign" in only:
		_campaign()
	if only == "" or "ui" in only:
		await _mission_ui()
	print("")
	print("%s: %d checks, %d failed (%d s)" % ["ALL PASSED" if _fails == 0 else "FAILED", _checks, _fails,
		(Time.get_ticks_msec() - t0) / 1000])
	quit(1 if _fails > 0 else 0)


func _new_host(state: GameState, slots: Array[int], ai: int) -> Host:
	var host := Host.new()
	host.auto_tick = false
	host.setup(state, slots, ai)
	root.add_child(host)
	return host


## A save like Session.capture_save makes it, through bytes like the file. obj: the mission's
## Objectives (CampaignRuntime puts them in the extras).
func _save_of(host: Host, slots: Array[int], obj: Objectives = null) -> Dictionary:
	var data := SaveGame.capture(host.sim, {"slots": slots, "ai": host.ai_level, "faction": slots[0] if not slots.is_empty() else 0},
		{"size": "small", "seed_used": host.sim.state.map_seed}, {"mode": "single"})
	if obj:
		data["extra"][CampaignRuntime.SAVE_KEY] = obj.save_data()
	return bytes_to_var(var_to_bytes(data))


## What a player would miss after loading: fog, points of interest, corporate events, remains,
## the mission status.
func _lost(a: GameState, b: GameState) -> String:
	if a.grid.explored != b.grid.explored:
		return "fog"
	if a.grid.kind != b.grid.kind or a.grid.hp != b.grid.hp:
		return "tiles / points of interest"
	if [a.corp_event, a.corp_start, a.corp_until, a.corp_next] != [b.corp_event, b.corp_start, b.corp_until, b.corp_next]:
		return "corporate event"
	if var_to_bytes(a._remains_list()) != var_to_bytes(b._remains_list()):
		return "remains"
	if var_to_bytes(a.mission) != var_to_bytes(b.mission):
		return "mission status"
	return ""


## Print which parts of two replicated states differ.
func _explain(a: GameState, b: GameState) -> void:
	var da := a.to_dict()
	var db := b.to_dict()
	for k: String in da:
		if var_to_bytes(da[k]) == var_to_bytes(db[k]):
			continue
		print("    state differs in ", k)
		if da[k] is Array and db[k] is Array:
			for i in mini(da[k].size(), db[k].size()):
				if var_to_bytes(da[k][i]) != var_to_bytes(db[k][i]):
					var x: Variant = da[k][i]
					var y: Variant = db[k][i]
					if x is Dictionary:
						for kk: Variant in x:
							if var_to_bytes(x[kk]) != var_to_bytes((y as Dictionary).get(kk)):
								print("      [%d].%s: %s vs %s" % [i, kk, str(x[kk]).left(200), str((y as Dictionary).get(kk)).left(200)])
					else:
						print("      [%d]: %s vs %s" % [i, str(x).left(200), str(y).left(200)])
					break


## Run `run` ticks, save, load into a fresh host, then run both `after` ticks and compare.
func _compare(name: String, host: Host, slots: Array[int], run: int, after: int, obj: Objectives = null, lv: Dictionary = {}) -> void:
	for i in run:
		host.step_once()
	var data := _save_of(host, slots, obj)
	check(SaveGame.check(data) == "", "%s: the save is valid" % name)
	var copy := Host.new()
	copy.auto_tick = false
	root.add_child(copy)
	SaveGame.restore_host(copy, data)
	var obj2: Objectives = null
	if obj:
		obj2 = Objectives.new(copy.sim, lv, obj.f, obj.number)
		obj2.load_data(data["extra"][CampaignRuntime.SAVE_KEY])
		copy.ticked.connect(obj2.on_ticked)
	var lost := _lost(host.sim.state, copy.sim.state)
	var same := copy.sim.state.compute_hash() == host.sim.state.compute_hash()
	check(lost == "" and same,
		"%s: the loaded state matches at tick %d%s" % [name, host.sim.state.tick, "" if lost == "" else " (lost: %s)" % lost])
	if not same:
		_explain(host.sim.state, copy.sim.state)
	var differ := -1
	for i in after:
		host.step_once()
		copy.step_once()
		if (i % 50 == 49 or i == after - 1) and copy.sim.state.compute_hash() != host.sim.state.compute_hash():
			differ = host.sim.state.tick
			print("    lost after loading: ", _lost(host.sim.state, copy.sim.state))
			break
	check(differ < 0, "%s: %d ticks after loading, the hashes still match%s" % [name, after,
		"" if differ < 0 else " (they part at tick %d)" % differ])
	if differ < 0:
		var a := var_to_bytes(_save_of(host, slots, obj)["sim"])
		var b := var_to_bytes(_save_of(copy, slots, obj2)["sim"])
		check(a == b, "%s: host-only state matches after %d ticks" % [name, after])
		if obj:
			check(var_to_bytes(obj.save_data()) == var_to_bytes(obj2.save_data()), "%s: the objectives' progress matches" % name)
	copy.queue_free()


# --- Skirmish ---------------------------------------------------------------------

func _skirmish() -> void:
	print("--- skirmish")
	var one: Array[int] = [0]
	var after := 900 if _quick else 2400
	# A plain skirmish with fog, events and points of interest, rivals on AI.
	var h := _new_host(MatchConfig.generate({"size": "small", "keepers": 3}, 4242), one, KeeperAI.Level.HARD)
	_compare("skirmish with fog and events", h, one, 3000, after)
	h.queue_free()
	for sc: String in ["office", "newstaff", "regional", "explore", "staff", "headhunt"]:
		var host := _new_host(MatchConfig.generate({"size": "small", "keepers": 2}, 77), one, KeeperAI.Level.NORMAL)
		DevScenarios.apply(sc, host.sim, 0)
		# Save in the thick of it: captives signing, fires burning, the Regional Manager fighting.
		_compare("scenario %s" % sc, host, one, 600, after)
		host.queue_free()
	var events: Array = Defs.CORP_EVENT_PROPS.keys()
	if _quick:
		events = ["fire_drill", "power_cut", "inspection"]
	for e: String in events:
		var host := _new_host(MatchConfig.generate({"size": "small", "keepers": 2}, 78), one, KeeperAI.Level.NORMAL)
		DevScenarios.apply("corp_event=" + e, host.sim, 0)
		# Announced 3 s ahead: save well inside the event.
		_compare("corporate event %s" % e, host, one, 20 * Defs.TICK_RATE, 600 if _quick else 1400)
		host.queue_free()


# --- Campaign -----------------------------------------------------------------------

## A mission the way CampaignRuntime runs one, with the player's keeper on AI so things happen.
func _mission_host(n: int) -> Array:
	var one: Array[int] = [0]
	var host := _new_host(MatchConfig.mission_state(n), one, KeeperAI.Level.NORMAL)
	var lv := Campaign.level(n)
	var obj := Objectives.new(host.sim, lv, 0, n)
	obj.setup()
	host.ticked.connect(obj.on_ticked)
	host.sim.set_keeper_ai(0, KeeperAI.Level.NORMAL)
	return [host, obj, lv]


func _campaign() -> void:
	print("--- campaign")
	var one: Array[int] = [0]
	# When to save: after a payday (2), after the first audit (3, 4, 5, 10, 12), mid-headhunt (7, 11),
	# mid-race (8), mid-merger (9).
	var at := {1: 3000, 2: 5000, 3: 7000, 4: 6400, 5: 6400, 6: 4000, 7: 5000, 8: 5000, 9: 5000, 10: 6400, 11: 5000, 12: 6400}
	for n: int in at:
		if _quick and not n in [2, 5]:
			continue
		var m := _mission_host(n)
		var host: Host = m[0]
		var obj: Objectives = m[1]
		_compare("mission %d" % n, host, one, at[n], 900 if _quick else 2400, obj, m[2])
		host.queue_free()
	# The test has teeth: a loaded mission that starts its Objectives over (setup()) drifts apart.
	var m3 := _mission_host(5)
	var h3: Host = m3[0]
	var o3: Objectives = m3[1]
	for i in 6400:
		h3.step_once()
	check(h3.sim.state.wave >= 1, "mission 5: the first audit came (wave %d)" % h3.sim.state.wave)
	var data := _save_of(h3, one, o3)
	var fresh := Host.new()
	fresh.auto_tick = false
	root.add_child(fresh)
	SaveGame.restore_host(fresh, data)
	var o_fresh := Objectives.new(fresh.sim, m3[2], 0, 5)
	o_fresh.setup()
	check(fresh.sim.state.wave != h3.sim.state.wave or o_fresh.audits_done != o3.audits_done,
		"starting the objectives over loses the audits (so the test can tell)")
	fresh.queue_free()
	h3.queue_free()


# --- A mission through the real scene: save, load, carry on ------------------------------------

func _wait(sec: float) -> void:
	await create_timer(sec).timeout


func _next_scene(old: Node) -> Node:
	for i in 80:
		await _wait(0.1)
		if current_scene != old and is_instance_valid(current_scene) and current_scene.is_inside_tree():
			await _wait(0.5)
			return current_scene
	return current_scene


func _mission_ui() -> void:
	print("--- mission save in the game")
	SaveSlots.wipe()
	var session: Node = root.get_node("Session")
	session.set_meta("boot", Campaign.boot(5))
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await _wait(0.8)
	var host: Host = session.host
	var rt: Node = main.get_node_or_null("CampaignRuntime")
	check(rt != null and rt.objectives != null, "mission 5 runs with its objectives")
	if rt == null:
		return
	# Play past the first audit (the AI plays our keeper), then save into drawer 4.
	host.sim.set_keeper_ai(0, KeeperAI.Level.NORMAL)
	paused = false
	for i in 6400:
		host.step_once()
	host.sim.set_keeper_ai(0, -1)
	var wave: int = host.sim.state.wave
	var done: int = rt.objectives.audits_done
	var fired := 0
	for tr: Dictionary in rt.objectives.triggers:
		fired += 1 if tr["fired"] else 0
	check(wave >= 1, "the first audit came (wave %d, %d survived, %d triggers fired)" % [wave, done, fired])
	var saves: Node = main.get_node("SaveDirector")
	var err: int = await saves.save_to("4")
	check(err == OK, "a mission can be saved (%s)" % saves.why_not())
	var tick: int = host.sim.state.tick
	saves.load_requested.emit("4")
	main = await _next_scene(main)
	host = session.host
	rt = main.get_node_or_null("CampaignRuntime")
	check(rt != null and rt.objectives != null and host != null, "the loaded mission runs its objectives again")
	if rt == null or host == null:
		return
	var fired2 := 0
	for tr: Dictionary in rt.objectives.triggers:
		fired2 += 1 if tr["fired"] else 0
	check(host.sim.state.wave == wave and rt.objectives.audits_done == done and fired2 == fired,
		"audits and triggers carry on (wave %d/%d, survived %d/%d, triggers %d/%d)" % [host.sim.state.wave, wave,
		rt.objectives.audits_done, done, fired2, fired])
	check(host.sim.state.tick >= tick and host.sim.state.next_wave > tick, "the next audit is still ahead (%d > %d)" % [host.sim.state.next_wave, tick])
	check(rt.briefing == null or not rt.briefing.visible, "no mission briefing on load")
	var key := CampaignRuntime.SAVE_KEY
	check(SaveSlots.read("4").get("extra", {}).has(key), "the save carries the mission's progress")
	main.get_node("UI/Hud").quit_to_menu.emit()
	await _next_scene(main)
	SaveSlots.wipe()
