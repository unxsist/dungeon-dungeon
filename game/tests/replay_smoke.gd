extends SceneTree
## REPLAY smoke test: layout styles, challenges and their menus.
##   godot --headless -s res://tests/replay_smoke.gd [-- --only=layouts|challenges|ui --ai]
## 1. layouts: every layout makes a valid, fully reachable map for 2-4 keepers and several seeds,
##    and AI keepers get going on each (dig, claim, hire) without being stuck.
## 2. challenges: every challenge level validates and runs to a result, played by a scripted
##    stand-in that knows the idea (and, with --ai, by KeeperAI); prints the time and the medal.
## 3. ui: the Skirmish setup's mutator picker, the challenge list, a challenge's briefing card,
##    checklist and result card, and a skirmish with mutators showing its pills.
## Note: no Hud / MainMenu type hints here (they use the Session autoload).

var _fails := 0


func check(cond: bool, what: String) -> void:
	print(("  ok   " if cond else "  FAIL ") + what)
	if not cond:
		_fails += 1


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var only := ""
	var with_ai := false
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			only = a.trim_prefix("--only=")
		if a == "--ai":
			with_ai = true
	Challenges.save_path = "user://test_smoke_challenges.cfg"
	if only == "" or only == "layouts":
		_layouts()
	if only == "" or only == "challenges":
		_challenges(with_ai)
	if only == "" or only == "ui":
		await _ui()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Challenges.save_path))
	print("")
	print("REPLAY SMOKE: %s" % ("ALL PASSED" if _fails == 0 else "%d FAILED" % _fails))
	quit(1 if _fails > 0 else 0)


# --- 1. Layouts ---------------------------------------------------------------------------

func _layouts() -> void:
	print("--- layouts")
	for layout: String in MapGen.LAYOUTS:
		var worst := 0
		for size in ["small", "medium", "large"]:
			for n in [2, 3, 4]:
				for sd in [3, 41]:
					var t0 := Time.get_ticks_msec()
					var s := MatchConfig.generate(MatchConfig.normalized({"size": size, "keepers": n, "layout": layout}), sd)
					worst = maxi(worst, Time.get_ticks_msec() - t0)
					var errs := MapGen.check(s)
					if not errs.is_empty():
						check(false, "%s %s/%d seed %d: %s" % [layout, size, n, sd, errs])
		check(true, "%s: valid for small/medium/large, 2-4 keepers (slowest %d ms)" % [layout, worst])
		check(worst < 1500, "%s: generates quickly" % layout)
		# AI keepers on it for four minutes: everyone digs, claims and hires.
		var s := MatchConfig.generate(MatchConfig.normalized({"size": "small", "keepers": 2, "layout": layout, "heroes": false}), 5)
		var sim := Simulation.new(s)
		for f in s.factions.size():
			sim.set_keeper_ai(f, KeeperAI.Level.NORMAL)
		var owned0: Array[int] = []
		for f in s.factions.size():
			owned0.append(_owned(s, f))
		for i in 4 * 60 * Defs.TICK_RATE:
			sim.step()
		for f in s.factions.size():
			var staff := 0
			for c: Creature in s.creatures.values():
				if c.faction == f and int(Defs.cprop(c.kind, "wage", 0)) > 0:
					staff += 1
			check(_owned(s, f) > owned0[f] + 40 and staff >= 1 and sim.rejected[f] == 0,
				"%s: AI keeper %d grows (territory +%d, %d staff, %d rejected)" % [layout, f, _owned(s, f) - owned0[f], staff, sim.rejected[f]])


func _owned(s: GameState, f: int) -> int:
	var n := 0
	for v in s.grid.owner:
		if v == f + 1:
			n += 1
	return n


# --- 2. Challenges --------------------------------------------------------------------------

func _challenges(with_ai: bool) -> void:
	print("--- challenges")
	_save_load("strike_breaker", 300, 600)
	_save_load("quarterly_targets", 1200, 1200)
	_save_load("skeleton_crew", 1000, 1200)
	for id in Challenges.ids():
		check(Challenges.validate(id).is_empty(), "%s validates %s" % [id, Challenges.validate(id)])
		var r := play(id, "script")
		var won := String(r["result"]) == "won"
		var medal := Challenges.medal_for(id, won, int(r["value"]))
		check(String(r["result"]) != "", "%s: the stand-in reaches a result: %s in %d:%02d, %s, %s medal" % [id, r["result"],
			int(r["secs"]) / 60, int(r["secs"]) % 60, Challenges.value_text(id, int(r["value"])), Challenges.MEDAL_NAMES[medal]])
		check(won, "%s: the stand-in wins (%s)" % [id, r["why"]])
		if with_ai:
			var a := play(id, "ai")
			check(String(a["result"]) != "", "%s: KeeperAI reaches a result: %s in %d:%02d, %s" % [id, a["result"],
				int(a["secs"]) / 60, int(a["secs"]) % 60, Challenges.value_text(id, int(a["value"]))])


## A challenge saved mid-way and loaded again carries on exactly like the original (the save's
## extras hold its ChallengeObjectives, ChallengeRuntime.SAVE_KEY).
func _save_load(id: String, before: int, after: int) -> void:
	var lv := Challenges.level(id)
	var host := Host.new()
	host.auto_tick = false
	root.add_child(host)
	host.setup(Challenges.state(id), [0] as Array[int], KeeperAI.Level.NORMAL)
	var obj := ChallengeObjectives.new(host.sim, lv, 0, 0)
	obj.setup()
	host.ticked.connect(obj.on_ticked)
	host.sim.set_keeper_ai(0, KeeperAI.Level.NORMAL)
	for i in before:
		host.step_once()
	var data := SaveGame.capture(host.sim, {"slots": [0], "ai": host.ai_level, "faction": 0},
		{"challenge": id, "seed_used": host.sim.state.map_seed}, Challenges.boot(id))
	data["extra"][ChallengeRuntime.SAVE_KEY] = obj.save_data()
	data = bytes_to_var(var_to_bytes(data))
	var fresh := Host.new()
	fresh.auto_tick = false
	root.add_child(fresh)
	SaveGame.restore_host(fresh, data)
	var again := ChallengeObjectives.new(fresh.sim, lv, 0, 0)
	again.load_data(data["extra"][ChallengeRuntime.SAVE_KEY])
	fresh.ticked.connect(again.on_ticked)
	check(String(fresh.sim.state.mission.get("challenge", "")) == id, "%s: the save is still a challenge" % id)
	for i in after:
		host.step_once()
		fresh.step_once()
	check(fresh.sim.state.compute_hash() == host.sim.state.compute_hash() and again.result == obj.result
			and var_to_bytes(again.status()) == var_to_bytes(obj.status()),
		"%s: saved at %d s and loaded, it carries on the same (%s)" % [id, before / Defs.TICK_RATE, obj.result if obj.result != "" else "running"])
	host.queue_free()
	fresh.queue_free()


## Play a challenge headless: mode "script" (the stand-in below) or "ai" (KeeperAI runs the
## player). Returns {result, why, secs, value}.
func play(id: String, mode: String) -> Dictionary:
	var s := Challenges.state(id)
	var sim := Simulation.new(s)
	var obj := ChallengeObjectives.new(sim, Challenges.level(id), 0, 0)
	obj.setup()
	if mode == "ai":
		sim.set_keeper_ai(0, KeeperAI.Level.NORMAL)
	var limit := 12 * 60 * Defs.TICK_RATE
	var plan := {}
	while obj.result == "" and s.tick < limit:
		if mode == "script" and s.tick % 10 == 0:
			_stand_in(id, sim, obj, plan)
		sim.step()
		obj.tick()
	return {"result": obj.result, "why": obj.why, "secs": s.tick / Defs.TICK_RATE,
		"value": Challenges.measure(id, s, 0) if obj.result != "" else 0}


func _cmd(sim: Simulation, cmd: Dictionary) -> void:
	sim.queue_command(0, cmd)


## A player who knows what the challenge is about (and nothing clever beyond that).
func _stand_in(id: String, sim: Simulation, obj: ChallengeObjectives, plan: Dictionary) -> void:
	var s := sim.state
	var g := s.grid
	var me := s.factions[0]
	var h := me.heart
	var t := s.tick
	match id:
		"strike_breaker":
			if t == 0:
				for p: Vector2i in obj.markers.get("v", []):
					_cmd(sim, {"c": Simulation.Cmd.MARK_DIG, "a": h + Vector2i(1, 3), "b": p, "on": true})
		"skeleton_crew", "red_tape":
			if id == "red_tape" and t == 0:
				# Shredders and red tape down the claimed corridor, a door in front of the office.
				var spots: Array = []
				for i in g.kind.size():
					var p := g.pos(i)
					if g.owner[i] == 1 and g.kind[i] == Defs.Tile.FLOOR and g.room[i] == Defs.Room.NONE and p.y <= 12 and p.x >= 15:
						spots.append(p)
				spots.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.x + a.y * 100 < b.x + b.y * 100)
				for k in spots.size():
					var kind := Defs.Trap.SHREDDER if k % 3 != 1 else Defs.Trap.RED_TAPE
					_cmd(sim, {"c": Simulation.Cmd.PLACE_TRAP, "k": kind, "p": spots[k]})
			# Review the biggest bunch of auditors (Skeleton Crew), or claim the vents first.
			if id == "skeleton_crew":
				if t == 0:
					for v: Vector2i in [Vector2i(8, 14), Vector2i(24, 14)]:
						_cmd(sim, {"c": Simulation.Cmd.MARK_DIG, "a": h + Vector2i(-1, -3) if v.x < h.x else h + Vector2i(1, -3), "b": v, "on": true})
				var best := Vector2i(-1, -1)
				var best_n := 0
				for c: Creature in s.creatures.values():
					if c.faction != Defs.HEROES or c.state == Defs.CState.DOWN:
						continue
					var n := 0
					for o: Creature in s.creatures.values():
						if o.faction == Defs.HEROES and CreatureAI.cheb(o.tile, c.tile) <= 1:
							n += 1
					if n > best_n:
						best_n = n
						best = c.tile
				if best.x >= 0 and (best_n >= 2 or CreatureAI.cheb(best, h) <= 6):
					_cmd(sim, {"c": Simulation.Cmd.CAST, "s": Defs.Spell.REVIEW, "p": best})
		"lean_startup":
			if t == 0:
				_cmd(sim, {"c": Simulation.Cmd.BUILD_ROOM, "a": Vector2i(5, 4), "b": Vector2i(10, 6), "r": Defs.Room.LAIR})
				_cmd(sim, {"c": Simulation.Cmd.BUILD_ROOM, "a": Vector2i(11, 4), "b": Vector2i(13, 5), "r": Defs.Room.BREAK_ROOM})
				_cmd(sim, {"c": Simulation.Cmd.BUILD_ROOM, "a": Vector2i(14, 4), "b": Vector2i(15, 5), "r": Defs.Room.TREASURY})
				_cmd(sim, {"c": Simulation.Cmd.BUILD_ROOM, "a": Vector2i(16, 4), "b": Vector2i(17, 5), "r": Defs.Room.LIBRARY})
		"quarterly_targets":
			if t == 0:
				sim.set_keeper_ai(0, KeeperAI.Level.HARD)
		"the_poacher", "hostile_takeover":
			if t == 20:
				var at := Vector2i(-1, -1)
				if id == "hostile_takeover":
					at = s.factions[1].heart + Vector2i(-3, 0)
				else:
					at = obj.markers["a"][0] + Vector2i(1, -1)
				_cmd(sim, {"c": Simulation.Cmd.CAST, "s": Defs.Spell.MEETING, "p": at})
			if id == "hostile_takeover" and t % 100 == 50:
				for c: Creature in s.creatures.values():
					if c.faction == 1 and c.state != Defs.CState.DOWN and CreatureAI.cheb(c.tile, s.factions[1].heart) <= 6:
						_cmd(sim, {"c": Simulation.Cmd.CAST, "s": Defs.Spell.REVIEW, "p": c.tile})
						break


# --- 3. UI ---------------------------------------------------------------------------------

func _wait(sec: float) -> void:
	await create_timer(sec).timeout


func _boot(boot: Dictionary) -> Node:
	var session: Node = root.get_node("Session")
	session.set_meta("boot", boot)
	if current_scene:
		var old := current_scene
		session.call("shutdown")
		old.queue_free()
		await process_frame
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await _wait(0.8)
	return current_scene


func _ui() -> void:
	print("--- ui")
	var main := await _boot({"mode": "menu"})
	var menu: Node = main.find_child("MainMenu", true, false)
	check(menu != null and menu.find_child("Challenges", true, false) != null, "the main menu has a Challenges entry")
	menu.call("open_dialog", "skirmish")
	await _wait(0.3)
	var picker: Node = menu.find_child("MutatorPicker", true, false)
	check(picker != null and (picker as Control).is_visible_in_tree(), "the Skirmish setup shows the mutator picker")
	var cfg: Dictionary = picker.get("cfg")
	(picker.find_child("Mut_gold_rush", true, false) as Button).emit_signal("pressed")
	(picker.find_child("Mut_overtime", true, false) as Button).emit_signal("pressed")
	(picker.find_child("Mut_unpaid_internship", true, false) as Button).emit_signal("pressed")
	(picker.find_child("Layout_islands", true, false) as Button).emit_signal("pressed")
	await _wait(0.2)
	check(cfg["mutators"] == ["gold_rush", "unpaid_internship"] and cfg["layout"] == "islands",
		"toggling chips and a layout edits the settings (clashes switch off): %s %s" % [cfg["mutators"], cfg["layout"]])
	check(menu.get("_cfg") == cfg, "the picker edits the dialog's own settings")
	var prev: TextureRect = picker.find_child("Preview", true, false)
	check(prev.texture != null and prev.texture.get_width() == MatchConfig.map_size(cfg["size"]), "the layout preview shows the map")
	menu.call("open_dialog", "challenges")
	await _wait(0.4)
	var scr: Node = menu.find_child("ChallengeScreen", true, false)
	check(scr != null and (scr as Control).visible, "the challenge list opens")
	check(scr.find_child("strike_breaker", true, false) != null and scr.find_child("hostile_takeover", true, false) != null,
		"every challenge is listed")
	scr.call("select", "red_tape")
	check(String(scr.get("selected")) == "red_tape", "selecting a challenge shows it")
	(scr.find_child("Back", true, false) as Button).emit_signal("pressed")
	await _wait(0.2)
	check(not (scr as Control).visible, "Back closes the list")

	# A challenge: the briefing card pauses, Start the clock runs it, a dev end shows the medal.
	main = await _boot(Challenges.boot("hostile_takeover"))
	await _wait(0.6)
	var rt: Node = main.find_child("ChallengeRuntime", true, false)
	check(rt != null, "a challenge boots its runtime")
	var card: Control = main.find_child("ChallengeCard", true, false)
	check(card != null and card.visible and paused, "the briefing card is up and the match waits")
	(card.find_child("Starttheclock", true, false) as Button).emit_signal("pressed")
	await _wait(0.4)
	check(not paused and not card.visible, "Start the clock")
	var client: Client = root.get_node("Session").client
	var tick0 := client.state.tick
	await _wait(0.6)
	check(client.state.tick > tick0, "the clock runs")
	check(main.find_child("ChallengePanel", true, false) != null, "the checklist is in the HUD")
	var objectives: ChallengeObjectives = rt.get("objectives")
	for o in objectives.objs:
		o["done"] = true
	objectives._finish("won", "")
	await _wait(ChallengeRuntime.RESULT_DELAY + 1.0)
	check(card.visible and card.find_child("Medal", true, false) != null, "the result card shows a medal")
	var rec := Challenges.record_of(Challenges.load_records(), "hostile_takeover")
	check(int(rec["tries"]) == 1 and int(rec["medal"]) >= 1, "the result is recorded (%s)" % rec)

	# A skirmish with mutators: the pills.
	main = await _boot({"mode": "single", "size": "small", "seed": 3, "layout": "lava_maze", "mutators": ["budget_cuts", "glass_ceiling"]})
	await _wait(0.6)
	var pills: Control = main.find_child("MutatorPills", true, false)
	check(pills != null and pills.visible and pills.get_child_count() == 3 and pills.get_child(0).name == "Layout",
		"the top bar shows the layout and the match's mutators")
	check(root.get_node("Session").client.state.mutators == ["budget_cuts", "glass_ceiling"], "the match runs with them")
	root.get_node("Session").call("shutdown")
