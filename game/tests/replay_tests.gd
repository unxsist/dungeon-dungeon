extends RefCounted
## REPLAY part checks for tests/run_tests.gd (which calls mutators(), layouts() and
## challenges() through its test_replay_* entries): every mutator's rule, the layout styles and
## the challenge rules. `t` is the runner (check(), _full_base(), _close_portal()).

var t: Object


func _init(runner: Object) -> void:
	t = runner


func check(cond: bool, what: String) -> void:
	t.check(cond, what)


## A small skirmish state with these mutators, as MatchConfig builds it.
func _state(list: Array, extra := {}) -> GameState:
	var cfg := MatchConfig.normalized({"size": "small", "keepers": 2, "fog": false, "events": false, "mutators": list})
	cfg.merge(extra, true)
	return MatchConfig.generate(cfg, 77)


## A staffed base (run_tests' _full_base) with the mutators switched on.
func _base(list: Array) -> Simulation:
	var sim: Simulation = t._full_base(61)
	sim.state.mutators = Mutators.normalized(list)
	return sim


## A claimed floor tile of keeper f with no room on it (for a trap blueprint).
func _free_floor(s: GameState, f: int) -> Vector2i:
	var g := s.grid
	var h := s.factions[f].heart
	var best := Vector2i(-1, -1)
	for i in g.kind.size():
		var p := g.pos(i)
		if g.kind[i] == Defs.Tile.FLOOR and g.owner[i] == f + 1 and g.room[i] == Defs.Room.NONE \
				and (best.x < 0 or (p - h).length_squared() < (best - h).length_squared()):
			best = p
	return best


func mutators() -> bool:
	check(Mutators.LIST.size() >= 10 and Mutators.LIST.size() <= 12, "10-12 mutators (%d)" % Mutators.LIST.size())
	for id: String in Mutators.LIST:
		check(ResourceLoader.exists("res://assets/ui/icons/%s.png" % Mutators.icon_name(id)), "%s has an icon" % id)
		check(Mutators.text(id) != "" and Mutators.quip(id) != "", "%s has its text" % id)
	check(Mutators.normalized(["overtime", "nope", "budget_cuts", "overtime"]) == ["budget_cuts", "overtime"], "lists are normalized")
	check(Mutators.toggled(["overtime"], "unpaid_internship") == ["unpaid_internship"], "clashing mutators switch each other off")

	# Budget Cuts: half the gold from mining, rooms cost 40% less.
	var sim := _base(["budget_cuts"])
	check(is_equal_approx(sim.corp.gold_mult(), 0.5), "Budget Cuts: mined gold halved")
	var s := sim.state
	var h := s.factions[0].heart
	var gold := s.factions[0].gold
	sim.queue_command(0, {"c": Simulation.Cmd.BUILD_ROOM, "a": h + Vector2i(7, 7), "b": h + Vector2i(8, 8), "r": Defs.Room.LAIR})
	sim.step()
	var built := 0
	for p in [h + Vector2i(7, 7), h + Vector2i(8, 7), h + Vector2i(7, 8), h + Vector2i(8, 8)]:
		if s.grid.get_room(p) == Defs.Room.LAIR:
			built += 1
	check(built > 0 and gold - s.factions[0].gold == built * int(Defs.room_prop(Defs.Room.LAIR, "cost") * 0.6),
		"Budget Cuts: rooms cost 60%% (%d tiles for %d)" % [built, gold - s.factions[0].gold])

	# Audit Season: the first audit at 5:00, then every 4 minutes, with extra auditors.
	s = _state(["audit_season"], {"heroes": false})
	check(s.next_wave == Mutators.AUDIT_FIRST_TICKS, "Audit Season: audits on, the first at 5:00")
	sim = Simulation.new(s)
	sim.heroes.start_wave()
	var planned := sim.heroes.wave_kinds(1).size()
	sim.step()
	var heroes := 0
	for c: Creature in s.creatures.values():
		if c.faction == Defs.HEROES:
			heroes += 1
	check(s.next_wave == s.tick - 1 + Mutators.AUDIT_EVERY_TICKS, "Audit Season: the next audit in 4 minutes")
	# One normal hero has come through each gate so far; the extra auditors all arrive at once.
	check(heroes >= s.factions.size() * 2, "Audit Season: extra auditors at every gate (%d, a normal wave plans %d each)" % [heroes, planned])

	# Casual Friday Forever: it starts, and it doesn't stop.
	sim = Simulation.new(_state(["casual_forever"]))
	s = sim.state
	for i in Mutators.CASUAL_FROM_TICKS + Defs.CORP_WARN_TICKS + 5:
		sim.step()
	check(CorpEvents.running(s, "casual_friday"), "Casual Friday Forever: Casual Friday starts")
	for i in 200 * Defs.TICK_RATE:
		sim.step()
	check(CorpEvents.running(s, "casual_friday") and s.corp_next < 0, "Casual Friday Forever: still running after 200 s, no other events")
	check(is_equal_approx(sim.mutators.work_mult(), Mutators.CASUAL_WORK), "Casual Friday Forever: work 20% slower")

	# Hostile Takeover: computer rivals get imps, gold and a crew.
	s = _state(["hostile_takeover"])
	sim = Simulation.new(s)
	sim.set_keeper_ai(1, KeeperAI.Level.NORMAL)
	var rival_gold := s.factions[1].gold
	sim.step()
	check(s.count_creatures(1, Defs.Creature.IMP) == MapGen.START_IMPS + Mutators.TAKEOVER_IMPS, "Hostile Takeover: the rival has twice the imps")
	check(s.count_creatures(1, Defs.Creature.HELLHOUND) == 2 and s.count_creatures(1, Defs.Creature.TROLL) == 1, "Hostile Takeover: a fighter crew")
	check(s.factions[1].gold == rival_gold + Mutators.TAKEOVER_GOLD, "Hostile Takeover: extra gold")
	check(s.count_creatures(0, Defs.Creature.IMP) == MapGen.START_IMPS, "Hostile Takeover: the player gets nothing extra")

	# Gold Rush: gems in the ground, more gold.
	var plain := _state([])
	var rush := _state(["gold_rush"])
	var count := func(st: GameState, k: int) -> int:
		var n := 0
		for v in st.grid.kind:
			if v == k:
				n += 1
		return n
	check(int(count.call(rush, Defs.Tile.GEM)) >= int(count.call(plain, Defs.Tile.GEM)) + rush.factions.size(), "Gold Rush: gem seams everywhere")
	check(int(count.call(rush, Defs.Tile.GOLD)) > int(count.call(plain, Defs.Tile.GOLD)), "Gold Rush: more gold")

	# Paper-Thin Walls: earth digs twice as fast, no doors.
	s = _state(["paper_walls"])
	var earth := -1
	for i in s.grid.kind.size():
		if s.grid.kind[i] == Defs.Tile.EARTH and s.grid.owner[i] == 0:
			earth = s.grid.hp[i]
			break
	check(earth == int(Defs.tile_prop(Defs.Tile.EARTH, "dig_hp")) / 2, "Paper-Thin Walls: earth has half the hit points")
	check(not Objectives.allows(s, "traps", Defs.Trap.WOOD_DOOR) and Objectives.allows(s, "traps", Defs.Trap.SHREDDER),
		"Paper-Thin Walls: doors are off the menu, traps aren't")
	sim = _base(["paper_walls"])
	var door_at := sim.state.factions[0].heart + Vector2i(4, 4)
	sim.queue_command(0, {"c": Simulation.Cmd.PLACE_TRAP, "k": Defs.Trap.WOOD_DOOR, "p": door_at})
	sim.step()
	check(sim.state.arsenal.trap_at(door_at).is_empty(), "Paper-Thin Walls: a door blueprint is refused")

	# Unpaid Internship: no wages; idle staff sour.
	sim = _base(["unpaid_internship"])
	t._close_portal(sim)
	s = sim.state
	var hound := sim.spawn_creature(Defs.Creature.HELLHOUND, 0, s.factions[0].heart + Vector2i(4, 4))
	check(sim.mutators.wage(Defs.Creature.HELLHOUND) == 0, "Unpaid Internship: no wages")
	while s.tick % Defs.PAYDAY_TICKS != 0:
		sim.step()
	sim.step()
	check(hound.owed == 0, "Unpaid Internship: payday owes nobody anything")
	sim = _base(["unpaid_internship"])
	t._close_portal(sim)
	var intern := sim.spawn_creature(Defs.Creature.GOBLIN, 0, sim.state.factions[0].heart + Vector2i(4, 4))
	var b := sim.ai.brain(intern)
	b["mood"] = 50.0
	b["rage"] = 1
	sim.mutators._interns()
	check(float(b["mood"]) < 50.0 or intern.state == Defs.CState.WORK, "Unpaid Internship: idle interns sour")
	check(int(b["rage"]) == 2, "Unpaid Internship: a fed-up intern's fuse burns twice as fast")

	# Hellfire Sale: traps cost half.
	sim = _base(["hellfire_sale"])
	check(sim.mutators.craft_cost(Defs.Trap.SHREDDER) == int(Defs.trap_prop(Defs.Trap.SHREDDER, "craft")) / 2, "Hellfire Sale: half the crafting points")
	s = sim.state
	var trap_at := _free_floor(s, 0)
	sim.add_stock(0, s.factions[0].research, sim.mutators.craft_cost(Defs.Trap.SHREDDER))
	sim.queue_command(0, {"c": Simulation.Cmd.PLACE_TRAP, "k": Defs.Trap.SHREDDER, "p": trap_at})
	for i in 40:
		sim.step()
	var rec := s.arsenal.trap_at(trap_at)
	check(not rec.is_empty() and int(rec["s"]) != Defs.TrapState.BLUEPRINT, "Hellfire Sale: crafted for half the points")

	# Glass Ceiling: staff stop at level 5; heroes don't.
	sim = _base(["glass_ceiling"])
	var troll := sim.spawn_creature(Defs.Creature.TROLL, 0, sim.state.factions[0].heart + Vector2i(4, 4))
	sim.combat.gain_xp(troll, 100000)
	check(troll.level == Mutators.GLASS_CEILING, "Glass Ceiling: level 5 at most (%d)" % troll.level)
	sim.combat.gain_xp(troll, 100000)
	check(troll.level == Mutators.GLASS_CEILING, "Glass Ceiling: and it stays there")
	check(sim.mutators.level_cap() == 5 and Mutators.new(Simulation.new(_state([]))).level_cap() == Defs.MAX_LEVEL, "Glass Ceiling: only with the mutator")

	# Bring Your Pet to Work: hellhounds only, with just a Lair.
	sim = _base(["pet_day"])
	var cands := sim.recruit_candidates(0)
	check(cands == [Defs.Creature.HELLHOUND], "Bring Your Pet to Work: only Hellhounds apply (%s)" % [cands])

	# Mandatory Overtime: 30% faster work, double wages.
	sim = _base(["overtime"])
	check(is_equal_approx(sim.mutators.work_mult(), 1.3), "Mandatory Overtime: works 30% faster")
	var probe := sim.spawn_creature(Defs.Creature.IMP, 0, sim.state.factions[0].heart + Vector2i(1, 1))
	check(is_equal_approx(sim.spells.work_mult(probe), 1.3), "Mandatory Overtime: in the work speed")
	check(sim.mutators.wage(Defs.Creature.TROLL) == 2 * int(Defs.cprop(Defs.Creature.TROLL, "wage", 0)), "Mandatory Overtime: double wages")

	# Fog of Bureaucracy: fog on, a bigger site.
	var cfg := Mutators.adjust_config({"size": "medium", "fog": false, "mutators": ["fog_bureaucracy"]})
	check(cfg["size"] == "large" and cfg["fog"] == true, "Fog of Bureaucracy: a bigger site with fog")
	s = _state(["fog_bureaucracy"])
	check(s.grid.width == MatchConfig.SIZES["medium"] and not s.grid.explored.is_empty(), "Fog of Bureaucracy: the map grows and the fog is on")

	# Replication and saves: the list travels with the snapshot.
	s = _state(["gold_rush", "overtime"])
	var copy := GameState.from_dict(bytes_to_var(var_to_bytes(s.to_dict())))
	check(copy.mutators == ["gold_rush", "overtime"] and copy.compute_hash() == s.compute_hash(), "mutators survive a snapshot")
	var host := Host.new()
	host.auto_tick = false
	host.setup(_state(["casual_forever", "hostile_takeover", "audit_season"]), [0], KeeperAI.Level.NORMAL)
	var client := Client.new()
	var _link := LocalLink.new(host, client)
	for i in 900:
		host.step_once()
	check(client.state.mutators == host.sim.state.mutators and client.state.compute_hash() == host.sim.state.compute_hash(),
		"mutators: the client mirror matches the host")
	host.free()
	client.free()
	return true


func layouts() -> bool:
	for layout: String in MapGen.LAYOUTS:
		for n in [2, 3, 4]:
			var s := MatchConfig.generate(MatchConfig.normalized({"size": "small", "keepers": n, "layout": layout, "fog": false}), 11 + n)
			var errs := MapGen.check(s)
			check(errs.is_empty(), "%s / %d keepers: everything reachable %s" % [layout, n, errs])
			check(s.factions.size() == n, "%s / %d keepers: keepers" % [layout, n])
	var a := MatchConfig.generate(MatchConfig.normalized({"size": "small", "layout": "islands", "fog": false}), 5)
	var b := MatchConfig.generate(MatchConfig.normalized({"size": "small", "layout": "islands", "fog": false}), 5)
	var c := MatchConfig.generate(MatchConfig.normalized({"size": "small", "layout": "labyrinth", "fog": false}), 5)
	check(a.compute_hash() == b.compute_hash(), "same seed + layout = same map")
	check(a.layout == "islands" and GameState.from_dict(a.to_dict()).layout == "islands", "the state knows its layout")
	check(a.grid.kind != c.grid.kind, "layouts differ")
	var classic := MatchConfig.generate(MatchConfig.normalized({"size": "small", "fog": false}), 5)
	var old := MapGen.generate(5, MatchConfig.map_size("small"), 2)
	MapGen.place_pois(old)
	check(classic.grid.kind == old.grid.kind, "Classic is the map generator as it was")
	check(MapGen.pick_layout("random", 5) == MapGen.pick_layout("random", 5) and MapGen.LAYOUTS.has(MapGen.pick_layout("random", 9)),
		"Random picks a layout from the seed")
	# Lava Maze has lava rivers; Islands are mostly lava; the Labyrinth is mostly corridors.
	var share := func(st: GameState, k: int) -> float:
		var n := 0
		for v in st.grid.kind:
			if v == k:
				n += 1
		return float(n) / st.grid.kind.size()
	var lava := MatchConfig.generate(MatchConfig.normalized({"size": "medium", "layout": "lava_maze", "fog": false}), 3)
	var isl := MatchConfig.generate(MatchConfig.normalized({"size": "medium", "layout": "islands", "fog": false}), 3)
	var lab := MatchConfig.generate(MatchConfig.normalized({"size": "medium", "layout": "labyrinth", "fog": false}), 3)
	var open := MatchConfig.generate(MatchConfig.normalized({"size": "medium", "layout": "open_plan", "fog": false}), 3)
	check(float(share.call(lava, Defs.Tile.LAVA)) > 0.08, "Lava Maze: lava rivers (%.2f)" % share.call(lava, Defs.Tile.LAVA))
	check(float(share.call(isl, Defs.Tile.LAVA)) > 0.2, "Islands: a sea of lava (%.2f)" % share.call(isl, Defs.Tile.LAVA))
	check(float(share.call(lab, Defs.Tile.FLOOR)) > 0.3, "Labyrinth: corridors (%.2f)" % share.call(lab, Defs.Tile.FLOOR))
	check(float(share.call(open, Defs.Tile.FLOOR)) > float(share.call(classic, Defs.Tile.FLOOR)) * 2.0, "Open Plan: open caverns")
	# Set pieces: an abandoned Break Room for every keeper.
	var rooms := 0
	for i in classic.grid.room.size():
		if classic.grid.room[i] == Defs.Room.BREAK_ROOM and classic.grid.owner[i] == 0:
			rooms += 1
	check(rooms >= 2 * 9, "set pieces: an abandoned Break Room per keeper (%d tiles)" % rooms)
	return true


func challenges() -> bool:
	check(Challenges.count() >= 6 and Challenges.count() <= 8, "6-8 challenges")
	for id in Challenges.ids():
		var errs := Challenges.validate(id)
		check(errs.is_empty(), "challenge %s is valid %s" % [id, errs])
		var s := Challenges.state(id)
		check(String(s.mission.get("challenge", "")) == id and (s.mission.get("rules", {}) as Dictionary).is_empty(),
			"challenge %s: marked, everything on offer" % id)
	# Medals.
	check(Challenges.medal_for("strike_breaker", false, 1) == 0, "no medal for a loss")
	check(Challenges.medal_for("strike_breaker", true, 9999) == 1, "bronze for a slow win")
	check(Challenges.medal_for("strike_breaker", true, int(Challenges.rule("strike_breaker")["gold"])) == 3, "gold on the gold time")
	check(Challenges.medal_for("skeleton_crew", true, 100) == 3 and Challenges.medal_for("skeleton_crew", true, 61) == 2,
		"higher is better for the Boss's health")
	Challenges.save_path = "user://test_challenges.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Challenges.save_path))
	var r1 := Challenges.record("strike_breaker", true, 120)
	var r2 := Challenges.record("strike_breaker", true, 40)
	var r3 := Challenges.record("strike_breaker", false, 0)
	var rec := Challenges.record_of(Challenges.load_records(), "strike_breaker")
	check(int(r1["medal"]) == 1 and bool(r2["new_medal"]) and bool(r2["new_best"]) and not bool(r3["new_best"]), "records: new medals and bests")
	check(int(rec["medal"]) == 3 and int(rec["best"]) == 40 and int(rec["tries"]) == 3 and int(rec["wins"]) == 2, "records are saved")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Challenges.save_path))
	Challenges.save_path = Challenges.SAVE_PATH

	# Strike Breaker's own objective and actions: staff owed wages until gold comes in.
	var s := Challenges.state("strike_breaker")
	var sim := Simulation.new(s)
	var obj := ChallengeObjectives.new(sim, Challenges.level("strike_breaker"), 0, 0)
	obj.setup()
	var owed := 0
	for c: Creature in s.creatures.values():
		if c.faction == 0 and c.owed > 0:
			owed += 1
	check(owed == 5, "Strike Breaker: five staff are owed wages (%d)" % owed)
	for i in 30:
		sim.step()
		obj.tick()
	check(obj.result == "", "Strike Breaker: still on")
	sim.set_resources(0, 5000, s.factions[0].souls)
	for i in Defs.PAY_RETRY_TICKS + 20:
		sim.step()
		obj.tick()
	check(obj.result == "won", "Strike Breaker: paying everyone wins (%s)" % obj.result)
	# Red Tape's craft action.
	s = Challenges.state("red_tape")
	sim = Simulation.new(s)
	obj = ChallengeObjectives.new(sim, Challenges.level("red_tape"), 0, 0)
	obj.setup()
	check(s.factions[0].craft >= 200, "Red Tape: the Workshop starts with crafting points")
	return true
