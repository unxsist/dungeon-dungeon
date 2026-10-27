extends SceneTree
## The Corporate Ladder end to end:
##  1. every level loads and is valid (reachable gold and portal, rivals and auditors can reach the
##     player's Boss), and runs for two minutes with every keeper on AI: no refused commands, the
##     mission status replicates, nothing breaks;
##  2. the career map (the HQ tower): a floor per mission with its state, theme, tape or plaque, the
##     mission card, picking floors, the elevator ride, starting, resetting the career;
##  3. a mission booted like the menu does: the briefing pauses the match, the checklist fills,
##     locked rooms are hidden, a win shows the Performance Review, records the career, and
##     "Next posting" returns to the map with the next mission picked.
##   godot --headless --path game -s res://tests/campaign_smoke.gd
## The career goes to user://campaign_smoke.cfg, never the player's own.

const RUN_TICKS := 2 * 60 * Defs.TICK_RATE

var _fails := 0
var _checks := 0
var session: Node


func check(cond: bool, what: String) -> void:
	_checks += 1
	print(("  ok   " if cond else "  FAIL ") + what)
	if not cond:
		_fails += 1


func _initialize() -> void:
	_run.call_deferred()


func _wait(sec: float) -> void:
	await create_timer(sec).timeout


func _run() -> void:
	session = root.get_node("Session")
	Campaign.save_path = "user://campaign_smoke.cfg"
	Campaign.reset_career()
	_levels()
	await _screen()
	await _mission_flow()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Campaign.save_path))
	print("")
	print(("CAMPAIGN SMOKE PASSED (%d checks)" % _checks) if _fails == 0 else ("CAMPAIGN SMOKE FAILED: %d of %d" % [_fails, _checks]))
	quit(1 if _fails > 0 else 0)


# --- 1. Levels ------------------------------------------------------------------

func _levels() -> void:
	print("--- levels")
	for n in range(1, Campaign.count() + 1):
		var lv := LevelLoader.parse_file(Campaign.path(n))
		var st := LevelLoader.build(lv)
		var problems := LevelLoader.validate(lv, st)
		check(problems.is_empty(), "M%d %s is valid %s" % [n, Campaign.title(n), problems if not problems.is_empty() else ""])
		var host := Host.new()
		host.auto_tick = false
		root.add_child(host)
		host.setup(MatchConfig.mission_state(n), [0], KeeperAI.Level.NORMAL)
		var obj := Objectives.new(host.sim, Campaign.level(n), 0, n)
		obj.setup()
		host.ticked.connect(obj.on_ticked)
		host.sim.set_keeper_ai(0, KeeperAI.Level.NORMAL)
		var t0 := Time.get_ticks_msec()
		for i in RUN_TICKS:
			host.step_once()
		var ms := Time.get_ticks_msec() - t0
		var s := host.sim.state
		var refused := 0
		for r in host.sim.rejected:
			refused += r
		check(refused == 0, "M%d: AI keepers had no commands refused (%s)" % [n, host.sim.rejected])
		check((s.mission.get("obj", []) as Array).size() == obj.objs.size() and obj.objs.size() > 0, "M%d: %d objectives published" % [n, obj.objs.size()])
		check(String(s.mission.get("result", "")) == "" and s.factions[0].alive, "M%d: still running after two minutes" % n)
		var built := 0
		for r in Defs.BUILDABLE_ROOMS:
			if not Objectives.allows(s, "rooms", r) and host.sim.rooms_of(0, r) > 0:
				built += 1
		check(built == 0, "M%d: nothing locked was built" % n)
		print("       M%d: %d ticks in %d ms (%.2f ms/tick), %d creatures" % [n, RUN_TICKS, ms, float(ms) / RUN_TICKS, s.creatures.size()])
		host.queue_free()


# --- 2. The campaign map: the HQ tower ------------------------------------------------

func _screen() -> void:
	print("--- campaign tower")
	var ui := UiRoot.new()
	root.add_child(ui)
	var screen := CampaignScreen.new()
	screen.career = CampaignRuntime._fake_career(2)
	ui.add_child(screen)
	await _wait(0.3)
	var tower := screen.tower
	check(tower != null and tower._floors.size() == Campaign.count() + 1, "a floor per mission, plus the Executive Suite")
	check(screen.selected == 3, "the next mission (3) is picked")
	check(tower.state_of(1) == "done" and tower.state_of(3) == "open" and tower.state_of(4) == "locked"
		and tower.state_of(tower.top_floor()) == "locked", "floor states: done, open, locked; the suite waits for the end")
	var f1: Node = tower._floors[1]["node"]
	var f3: Node = tower._floors[3]["node"]
	var f4: Node = tower._floors[4]["node"]
	check(f4.find_child("Tape", true, false) != null and f3.find_child("Tape", true, false) == null,
		"locked floors are under renovation, open ones aren't")
	check((tower._floors[4]["lights"] as Array).is_empty() and not (tower._floors[3]["lights"] as Array).is_empty(),
		"locked floors are dark, open ones lit")
	check(_has_label(f1, "A") and not _has_label(f3, "A"), "a completed floor's plaque shows its grade")
	var themes_ok := true
	for t: String in TowerView.THEMES + ["office"]:
		if not Models.exists("tower_floor_" + t):
			themes_ok = false
			print("       missing tower_floor_%s" % t)
	for n in range(1, Campaign.count() + 1):
		if not (TowerView.theme_of(n) in TowerView.THEMES or TowerView.theme_of(n) == "office"):
			themes_ok = false
	check(themes_ok, "every theme has a floor model, every mission a theme")
	check(TowerView.theme_of(3) == "gluttony" and TowerView.theme_of(1) == "limbo", "themes follow the mission (key, region or order)")
	check(screen._card.visible and _has_text(screen._card, Campaign.title(3)), "the card shows the picked mission")
	screen.hover(5)
	check(_has_text(screen._card, "Locked"), "hovering a locked floor says so")
	screen.hover(0)
	var at := tower.camera.unproject_position(Vector3(0.0, TowerView.floor_y(3) + 2.5, 0.0))
	check(tower.floor_at(at) == 3, "the mouse picks the floor it points at")
	var got: Array = []
	screen.start_mission.connect(func(b: Dictionary) -> void: got.append(b))
	screen._start(5)
	check(got.is_empty(), "a locked mission doesn't start")
	screen._start(3)
	check(got.size() == 1 and int(got[0].get("mission", 0)) == 3 and String(got[0].get("mode", "")) == "single", "Start mission boots mission 3")
	# The elevator: wait out the opening glide, then ride down to floor 1.
	await _wait(CampaignScreen.GLIDE + 0.5)
	screen.select(1)
	await _wait(0.5)
	check(tower.riding and tower.target_floor == 1, "picking a floor sends the car")
	await _wait_ride(screen)
	check(screen.car_floor == 1 and not tower.riding, "the elevator rode down to floor 1")
	check(screen._ind_num.text == "1", "the floor indicator says 1")
	screen._step(1)
	check(screen.selected == 2, "up a floor")
	await _wait_ride(screen)
	screen._step(1)
	screen._step(1)
	check(screen.selected == 3, "...but not into a locked floor")
	await _wait_ride(screen)
	check(screen.car_floor == 3, "the car stopped at floor 3")
	# Reset: the button wants a second click.
	Campaign.save_career(CampaignRuntime._fake_career(4))
	screen.career = Campaign.load_career()
	screen._on_reset()
	check(Campaign.completed_count(Campaign.load_career()) == 4, "one click only arms the reset")
	screen._on_reset()
	await _wait(0.1)
	check(Campaign.completed_count(Campaign.load_career()) == 0 and screen.selected == 1 and tower.state_of(2) == "locked",
		"the second click shreds the career (and locks the floors again)")
	ui.queue_free()
	await _wait(0.2)
	# Back from the last mission: the car rides up to the Executive Suite and its lights come on.
	var ui2 := UiRoot.new()
	root.add_child(ui2)
	var fin := CampaignScreen.new()
	fin.career = CampaignRuntime._fake_career(Campaign.count())
	fin.focus_mission = Campaign.count()
	ui2.add_child(fin)
	await _wait(CampaignScreen.GLIDE + 1.2)
	await _wait_ride(fin)
	check(fin.car_floor == fin.tower.top_floor() and fin.tower.veiled == 0 and _has_text(fin._card, "Executive Suite"),
		"a finished career rides up to the Executive Suite")
	ui2.queue_free()
	await _wait(0.2)


func _wait_ride(screen: CampaignScreen, limit := 5.0) -> void:
	var t := 0.0
	await _wait(0.1)
	while (screen.tower.riding or screen.tower._gate_open < 0.99) and t < limit:
		await _wait(0.1)
		t += 0.1


static func _has_label(n: Node, text: String) -> bool:
	for l: Label3D in n.find_children("*", "Label3D", true, false):
		if l.text == text:
			return true
	return false


static func _has_text(n: Node, text: String) -> bool:
	if n is Label and (n as Label).text.contains(text):
		return true
	if n is Button and (n as Button).text.contains(text):
		return true
	for c in n.get_children():
		if _has_text(c, text):
			return true
	return false


# --- 3. A mission, booted like the menu does ------------------------------------------

func _mission_flow() -> void:
	print("--- mission flow")
	Campaign.reset_career()
	session.set_meta("boot", Campaign.boot(1))
	var m: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(m)
	current_scene = m
	await _wait(1.0)
	var rt: Node = m.get_node_or_null("CampaignRuntime")
	check(rt != null and rt.objectives != null, "the mission runtime and its objectives are up")
	if rt == null:
		return
	check(rt.briefing != null and rt.briefing.visible and paused, "the briefing memo is open and the match paused")
	check(rt.narrator != null and String(rt.narrator.get("welcome_key")) == "cmp_limbo_brief", "Head Office reads the briefing")
	var strip: Node = rt.briefing.find_child("NewStrip", true, false)
	check(strip != null and _has_text(strip, "Treasury") and _has_text(strip, "Accountant Goblin"), "the memo names what is new this posting")
	check(rt.panel != null and rt.panel.get_parent() == rt.hud.get("objectives_slot"), "the checklist sits in the HUD's objectives slot")
	rt.briefing.close()
	check(not paused, "Get to work unpauses")
	await _wait(0.3)
	check(rt.intro != null and rt.intro.items.size() >= 3, "the new rooms and spell are introduced in the HUD (%d)" % (rt.intro.items.size() if rt.intro else 0))
	var badged := 0
	for item: Dictionary in rt.intro.items:
		badged += 1 if is_instance_valid(item["badge"]) else 0
	check(badged >= 2 and rt.intro.pointer.is_pointing(), "NEW badges on the buttons and a pointer at the first (%d badged)" % badged)
	check(Campaign.load_career()["seen"].has(1), "the career remembers the introductions were shown")
	for i in 40:
		session.host.step_once()
	await _wait(0.3)
	check((session.client.state.mission.get("obj", []) as Array).size() == 5, "the client sees the 5 objectives")
	# Reopened mid-mission, the memo asks before abandoning the branch.
	rt.show_briefing()
	await _wait(0.2)
	var back: Button = rt.briefing.find_child("BackToMap", true, false)
	var bar: Control = rt.briefing.find_child("AbandonBar", true, false)
	check(back != null and back.text == "Abandon mission" and bar != null and not bar.visible, "mid-mission the memo offers to abandon, not just leave")
	if back and bar:
		back.pressed.emit()
		await _wait(0.2)
		check(bar.visible and current_scene == m, "...and asks first")
		for b: Button in bar.find_children("*", "Button", true, false):
			if b.text == "Keep working":
				b.pressed.emit()
		check(not bar.visible, "Keep working closes the question")
	rt.briefing.close()
	var panel: CommandPanel = null
	for c in rt.hud.find_children("*", "CommandPanel", true, false):
		panel = c
	check(panel != null and not panel._room_btns[Defs.Room.LIBRARY].visible and not panel._room_btns[Defs.Room.BREAK_ROOM].visible
		and panel._room_btns[Defs.Room.TREASURY].visible, "the Break Room and Library are hidden in mission 1, the Treasury isn't")
	# Say something mid-mission: the FX reaches the narrator.
	session.host.sim.emit({"t": GameState.Ev.FX, "fx": "mission_say", "key": "cmp_limbo_vault", "f": 0, "p": Vector2i(1, 1)})
	session.host.step_once()
	await _wait(0.3)
	var said: Array = rt.narrator.get("said")
	check("cmp_limbo_vault" in said or String(rt.narrator.call("current_key")) == "cmp_limbo_vault" or rt.narrator.get("_queue").size() > 0,
		"mission lines go to Head Office")
	# Win it: rooms, staff and the quota.
	var sim: Simulation = session.host.sim
	var h := sim.state.factions[0].heart
	var spots: Array[Vector2i] = []
	for y in range(-6, 7):
		for x in range(-6, 7):
			if maxi(absi(x), absi(y)) > 2 and spots.size() < 8:
				spots.append(h + Vector2i(x, y))
	for i in spots.size():
		sim.emit({"t": GameState.Ev.TILE, "p": spots[i], "k": Defs.Tile.FLOOR, "o": 0, "h": 0, "e": 1})
		sim.emit({"t": GameState.Ev.ROOM, "p": spots[i], "r": [Defs.Room.TREASURY, Defs.Room.LAIR][i / 4], "v": 0})
	for i in 3:
		sim.spawn_creature(Defs.Creature.GOBLIN, 0, h + Vector2i(0, 2))
	sim.set_resources(0, 2400, sim.state.factions[0].souls)
	for i in 30:
		session.host.step_once()
	await _wait(0.3)
	check(String(session.client.state.mission.get("result", "")) == "won", "the mission is won")
	await _wait(CampaignRuntime.DEBRIEF_DELAY + 0.8)
	check(rt.debrief != null and rt.debrief.visible and paused, "the Performance Review shows (and pauses)")
	check(rt.hud.get("results") == null or not (rt.hud.get("results") as Control).visible, "the skirmish results screen stays away")
	var career := Campaign.load_career()
	check(career["completed"].has(1) and Campaign.is_open(career, 2), "the career recorded mission 1 and opened mission 2")
	check(_has_text(rt.debrief, "PROMOTED"), "the first win is a promotion")
	var next: Node = rt.debrief.find_child("NewStrip", true, false)
	check(next != null and _has_text(next, "Break Room") and _has_text(next, Campaign.title(2)), "the review shows what the next posting brings")
	check(rt.intro.pointer == null or not rt.intro.pointer.is_pointing(), "no pointer over the review")
	rt.debrief.continue_pressed.emit()
	await _wait(1.2)
	var again: Node = current_scene
	var rt2: Node = again.get_node_or_null("CampaignRuntime") if again else null
	check(rt2 != null and rt2.screen != null and not paused, "Next posting returns to the campaign map")
	if rt2 and rt2.screen:
		check(rt2.screen.selected == 2, "with mission 2 picked")
		await _wait(CampaignScreen.GLIDE + 0.5)
		await _wait_ride(rt2.screen)
		check(rt2.screen.car_floor == 2, "and the elevator rode up from floor 1")
		var t2: TowerView = rt2.screen.tower
		await _wait(1.0)
		check(t2.veiled == 0 and not t2._floors[2].has("tape") and float(t2._floors[2]["glow"]) > 0.99
			and (t2._floors[1]["plaque"] as Node3D).scale.is_equal_approx(Vector3.ONE),
			"floor 1 got its plaque, and floor 2's renovation came down")
