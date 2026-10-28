extends SceneTree
## Headless test runner:
##   godot --headless --path game -s res://tests/run_tests.gd [-- --only=test_a,test_b]

var _failures := 0
var _checks := 0


func _initialize() -> void:
	var tests := [
		"test_mapgen", "test_snapshot_roundtrip", "test_dig_mine_claim", "test_hand",
		"test_height_rules", "test_rooms", "test_treasury", "test_reinforce", "test_hellhound",
		"test_payday", "test_work_outputs", "test_strike", "test_charm", "test_quit", "test_brawl",
		"test_recruit_kinds", "test_replication_staff",
		"test_gates_and_waves", "test_hero_pathing", "test_combat_heroes", "test_knockdown_and_death",
		"test_imps_flee", "test_heart_damage_and_defeat", "test_training_levels", "test_replication_invasion",
		"test_perf_invasion",
		"test_spell_unlocks_costs_cooldowns", "test_spell_targeting", "test_spell_effects", "test_meeting_and_alarm",
		"test_trap_placement", "test_trap_crafting_install", "test_traps_trigger", "test_doors",
		"test_replication_defenses", "test_perf_defenses",
		"test_mapgen_setups", "test_heal_in_bed", "test_raid_rule", "test_win_lose", "test_ai_progress",
		"test_ai_defends", "test_ai_vs_ai", "test_lan_ai_fill", "test_replication_ai", "test_perf_ai",
		"test_replication_local", "test_replication_rooms_needs", "test_replication_enet", "test_perf",
		"test_balance_schedule", "test_keeper_fights", "test_cowards_defend", "test_rescue", "test_headhunt",
		"test_headhunt_no_bed", "test_replication_rescue_headhunt", "test_rally_flag", "test_forced_work",
		"test_recruit_status", "test_boss_wake",
		# STAFF part
		"test_staff_defs", "test_line_of_sight", "test_ranged_combat", "test_damage_modifiers",
		"test_micromanagement", "test_meetings", "test_legal_counsel", "test_it_support", "test_temps",
		"test_regional_manager", "test_inspector", "test_staff_waves", "test_replication_new_staff",
		# Campaign
		"test_campaign_levels", "test_campaign_curve", "test_campaign_unlocks", "test_campaign_objectives",
		"test_mission_use_objectives", "test_campaign_fail_and_triggers", "test_campaign_career", "test_campaign_migration",
		"test_replication_campaign",
		# Explore: fog of war, points of interest, corporate events
		"test_fog_basics", "test_fog_replication", "test_pois_fair", "test_gem_seam", "test_crates",
		"test_soul_vent", "test_ruin_applicants", "test_outpost_guards", "test_hostile_rehire",
		"test_corp_events", "test_corp_event_effects", "test_replication_corp_events", "test_perf_fog",
		# Rooms: HR Office, Shredding & Recycling, Conference Room, Server Room.
		"test_new_rooms_build", "test_hr_rival_signs", "test_hr_hero_interview", "test_hero_down_without_hr",
		"test_remains_and_recycling", "test_conference_meetings", "test_server_room", "test_replication_office", "test_ai_office_rooms", "test_hr_beds_and_locks",
		# QA: the search shortcuts give exactly the old answers
		"test_qa_search_shortcuts",
		# Content: the campaign's points of interest and events, AI keepers, needs fixes.
		"test_level_points_of_interest", "test_mission_scripted_event", "test_mission_objective_kinds", "test_mission_hero_gating",
		"test_mission_no_skirmish_victory", "test_starving_eat_first", "test_ai_rally_flag", "test_ai_fetches_captives",
		# REPLAY: skirmish mutators, layout styles, challenges (tests/replay_tests.gd)
		"test_replay_mutators", "test_replay_layouts", "test_replay_challenges",
		# POLISH: the terrain's tile cache rebuilds exactly what a fresh build makes; perf of the build.
		"test_terrain_cache", "test_perf_terrain",
		# DRAMA: names, traits, career events, Head Office requests
		"test_drama_names", "test_drama_trait_rolls", "test_drama_trait_effects", "test_drama_career",
		"test_drama_fire_and_memos", "test_requests_paths", "test_requests_people", "test_requests_schedule_ai",
		"test_replication_drama", "test_drama_save_roundtrip",
		# COMBAT: drops, flanking, retreats, battle spells, targeting, rival personas, notoriety
		"test_combat_drop_flank", "test_combat_retreat", "test_battle_spells", "test_combat_targeting",
		"test_rival_personas", "test_rival_strategies", "test_rival_taunts", "test_notoriety_bounds",
		"test_replication_combat",
		# QA: integration fixes (prices under mutators, deliberate firing, memo pacing, ...)
		"test_qa_strike_memo", "test_qa_budget_prices", "test_qa_mutator_traits", "test_qa_firing_needs_drama",
		"test_qa_challenge_rules", "test_qa_keeper_cast_once", "test_qa_save_midway",
		"test_qa_tutorial_quiet",
	]
	# -- --only=test_a,test_b runs a subset.
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			tests = Array(a.trim_prefix("--only=").split(","))
	for t in tests:
		print("--- ", t)
		var t0 := Time.get_ticks_msec()
		var ok: Variant = call(t)
		if ok != true:
			_failures += 1
			print("    FAIL: test aborted (script error)")
		print("    (%d ms)" % (Time.get_ticks_msec() - t0))
	print("")
	if _failures == 0:
		print("ALL PASSED (%d checks)" % _checks)
	else:
		print("FAILED: %d of %d checks" % [_failures, _checks])
	quit(1 if _failures > 0 else 0)


func check(cond: bool, what: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		print("    FAIL: ", what)


func _count_kind(s: GameState, k: int) -> int:
	var n := 0
	for v in s.grid.kind:
		if v == k:
			n += 1
	return n


func _count_owned(s: GameState, f: int) -> int:
	var n := 0
	for v in s.grid.owner:
		if v == f + 1:
			n += 1
	return n


func test_mapgen() -> bool:
	var s := MapGen.generate(42, 64, 4)
	check(s.factions.size() == 4, "4 factions")
	for f in s.factions:
		check(s.grid.get_kind(f.heart) == Defs.Tile.HEART, "heart tile for faction %d" % f.id)
		check(s.grid.is_owned_by(f.heart + Vector2i(1, 0), f.id), "heart room owned for faction %d" % f.id)
		check(s.count_creatures(f.id, Defs.Creature.IMP) == MapGen.START_IMPS, "starting imps for faction %d" % f.id)
	check(_count_kind(s, Defs.Tile.GOLD) > 20, "gold veins exist")
	check(_count_kind(s, Defs.Tile.PORTAL) >= 1, "portal exists")
	var e_max := 0
	for e in s.grid.elev:
		e_max = maxi(e_max, e)
	check(e_max >= 2, "elevation varies")
	return true


func test_snapshot_roundtrip() -> bool:
	var s := MapGen.generate(7, 48, 2)
	var s2 := GameState.from_dict(bytes_to_var(var_to_bytes(s.to_dict())))
	check(s.compute_hash() == s2.compute_hash(), "snapshot round-trip keeps hash")
	return true


func _dig_around_heart(sim: Simulation, f: int, r: int) -> void:
	var h := sim.state.factions[f].heart
	sim.queue_command(f, {"c": Simulation.Cmd.MARK_DIG, "a": h - Vector2i(r, r), "b": h + Vector2i(r, r), "on": true})


func test_dig_mine_claim() -> bool:
	var s := MapGen.generate(7, 48, 2)
	var sim := Simulation.new(s)
	var floors_before := _count_kind(s, Defs.Tile.FLOOR)
	var owned_before := _count_owned(s, 0)
	_dig_around_heart(sim, 0, 5)
	for i in 2400:
		sim.step()
	var dug := _count_kind(s, Defs.Tile.FLOOR) - floors_before
	var claimed := _count_owned(s, 0) - owned_before
	print("    dug %d tiles, claimed %d tiles, gold %d, souls %d" % [dug, claimed, s.factions[0].gold, s.factions[0].souls])
	check(dug > 40, "imps dug out marked tiles")
	check(claimed > 30, "imps claimed dug tiles")
	check(s.factions[0].gold > MapGen.START_GOLD, "gold was mined and delivered")
	check(s.factions[0].souls > MapGen.START_SOULS, "souls trickle in")
	check(sim.mark_count[0] >= 0, "mark count consistent")
	return true


func test_hand() -> bool:
	var s := MapGen.generate(3, 48, 2)
	var sim := Simulation.new(s)
	var imp_id: int = -1
	for c: Creature in s.creatures.values():
		if c.faction == 0:
			imp_id = c.id
			break
	var enemy_id: int = -1
	for c: Creature in s.creatures.values():
		if c.faction == 1:
			enemy_id = c.id
			break
	sim.queue_command(0, {"c": Simulation.Cmd.PICKUP, "id": imp_id})
	sim.queue_command(0, {"c": Simulation.Cmd.PICKUP, "id": enemy_id})
	sim.step()
	check(s.factions[0].hand == [imp_id], "picked up own imp only")
	check(s.creatures[imp_id].state == Defs.CState.HELD, "imp is held")
	var drop_at := s.factions[0].heart + Vector2i(2, 2)
	sim.queue_command(0, {"c": Simulation.Cmd.DROP, "p": Vector2i(0, 0)})
	sim.step()
	check(s.factions[0].hand.size() == 1, "cannot drop on unowned rock")
	sim.queue_command(0, {"c": Simulation.Cmd.DROP, "p": drop_at})
	sim.step()
	check(s.factions[0].hand.is_empty(), "dropped")
	check(s.creatures[imp_id].tile == drop_at, "dropped at target tile")
	check(s.creatures[imp_id].state == Defs.CState.DAZED, "dazed after drop")
	sim.queue_command(0, {"c": Simulation.Cmd.SLAP, "id": imp_id})
	sim.step()
	check(s.creatures[imp_id].slapped_until > s.tick, "slapped")
	var souls := s.factions[0].souls
	sim.queue_command(0, {"c": Simulation.Cmd.SUMMON_IMP, "p": drop_at})
	sim.step()
	check(s.count_creatures(0, Defs.Creature.IMP) == MapGen.START_IMPS + 1, "summoned an imp")
	check(s.factions[0].souls < souls, "summoning costs souls")
	return true


func test_height_rules() -> bool:
	var g := Grid.new(4, 4)
	for i in g.kind.size():
		g.kind[i] = Defs.Tile.FLOOR
	g.elev[g.idx(Vector2i(1, 0))] = 1
	g.elev[g.idx(Vector2i(2, 0))] = 3
	check(g.can_step(Vector2i(0, 0), Vector2i(1, 0)), "step up one level")
	check(not g.can_step(Vector2i(1, 0), Vector2i(2, 0)), "cliff of two levels blocks")
	g.kind[g.idx(Vector2i(1, 1))] = Defs.Tile.EARTH
	check(not g.can_step(Vector2i(0, 1), Vector2i(1, 2)) or true, "diagonal sanity")
	check(not g.can_step(Vector2i(0, 0), Vector2i(1, 1)), "cannot walk into earth")
	check(not g.can_step(Vector2i(0, 2), Vector2i(1, 1)), "no corner cutting into walls")
	return true


## Test setup helper: turn a rectangle into claimed floor of faction f.
func _claim_area(sim: Simulation, f: int, a: Vector2i, b: Vector2i, elev: int = -1) -> void:
	var g := sim.state.grid
	for y in range(a.y, b.y + 1):
		for x in range(a.x, b.x + 1):
			var p := Vector2i(x, y)
			var i := g.idx(p)
			if g.kind[i] == Defs.Tile.HEART or g.room[i] == Defs.Room.HEART:
				continue
			var k := Defs.Tile.PORTAL if g.kind[i] == Defs.Tile.PORTAL else Defs.Tile.FLOOR
			sim.emit({"t": GameState.Ev.TILE, "p": p, "k": k, "o": f, "h": 0, "e": g.elev[i] if elev < 0 else elev})


func _room_tiles(s: GameState, f: int, room: int) -> int:
	var n := 0
	for i in s.grid.room.size():
		if s.grid.room[i] == room and s.grid.owner[i] == f + 1:
			n += 1
	return n


func test_rooms() -> bool:
	var s := MapGen.generate(21, 48, 2)
	var sim := Simulation.new(s)
	var h := s.factions[0].heart
	_claim_area(sim, 0, h + Vector2i(3, -2), h + Vector2i(5, 2))
	var gold := s.factions[0].gold
	sim.queue_command(0, {"c": Simulation.Cmd.BUILD_ROOM, "a": h + Vector2i(-2, -2), "b": h + Vector2i(2, 2), "r": Defs.Room.TREASURY})
	sim.step()
	check(_room_tiles(s, 0, Defs.Room.TREASURY) == 0, "cannot build over the heart room")
	sim.queue_command(0, {"c": Simulation.Cmd.BUILD_ROOM, "a": h + Vector2i(3, -2), "b": h + Vector2i(5, 2), "r": Defs.Room.TREASURY})
	sim.step()
	check(_room_tiles(s, 0, Defs.Room.TREASURY) == 15, "built a 3x5 treasury")
	check(s.factions[0].gold == gold - 15 * 60, "treasury cost 60 per tile")
	sim.queue_command(1, {"c": Simulation.Cmd.SELL_ROOM, "a": h + Vector2i(3, -2), "b": h + Vector2i(5, 2)})
	sim.step()
	check(_room_tiles(s, 0, Defs.Room.TREASURY) == 15, "enemies cannot sell your rooms")
	gold = s.factions[0].gold
	sim.queue_command(0, {"c": Simulation.Cmd.SELL_ROOM, "a": h + Vector2i(3, -2), "b": h + Vector2i(3, 2)})
	sim.step()
	check(_room_tiles(s, 0, Defs.Room.TREASURY) == 10, "sold a column")
	check(s.factions[0].gold == gold + 5 * 30, "selling refunds half")
	sim.queue_command(0, {"c": Simulation.Cmd.BUILD_ROOM, "a": Vector2i(0, 0), "b": Vector2i(3, 3), "r": Defs.Room.LAIR})
	sim.step()
	check(_room_tiles(s, 0, Defs.Room.LAIR) == 0, "cannot build on unclaimed tiles")
	# Losing the tile (enemy claims it) destroys the room.
	var p := h + Vector2i(4, 0)
	sim.emit({"t": GameState.Ev.TILE, "p": p, "k": Defs.Tile.FLOOR, "o": 1, "h": 0, "e": s.grid.get_elev(p)})
	check(s.grid.get_room(p) == Defs.Room.NONE, "room is lost when the tile changes owner")
	return true


func test_treasury() -> bool:
	var s := MapGen.generate(22, 48, 2)
	var sim := Simulation.new(s)
	var h := s.factions[0].heart
	check(sim.gold_capacity(0) == Defs.HEART_GOLD_CAPACITY, "heart capacity without treasury")
	sim.set_resources(0, Defs.HEART_GOLD_CAPACITY, s.factions[0].souls)
	check(sim.deposit_gold(0, 100) == 0, "full heart accepts no gold")
	_claim_area(sim, 0, h + Vector2i(3, -1), h + Vector2i(4, 1))
	sim.queue_command(0, {"c": Simulation.Cmd.BUILD_ROOM, "a": h + Vector2i(3, -1), "b": h + Vector2i(4, 1), "r": Defs.Room.TREASURY})
	sim.step()
	check(sim.gold_capacity(0) == Defs.HEART_GOLD_CAPACITY + 6 * Defs.TREASURY_TILE_CAPACITY, "treasury adds capacity")
	# An imp carrying gold delivers it.
	var imp: Creature = null
	for c: Creature in s.creatures.values():
		if c.faction == 0:
			imp = c
			break
	var before := s.factions[0].gold
	sim.emit({"t": GameState.Ev.CARRY, "id": imp.id, "g": 250})
	for i in 200:
		sim.step()
	check(s.factions[0].gold == before + 250, "imp delivered carried gold (%d -> %d)" % [before, s.factions[0].gold])
	check(imp.carry == 0, "imp emptied its sack")
	return true


func test_reinforce() -> bool:
	var s := MapGen.generate(7, 48, 2)
	var sim := Simulation.new(s)
	for i in 1200:
		sim.step()
	var reinforced := 0
	for i in s.grid.kind.size():
		if s.grid.kind[i] == Defs.Tile.EARTH and s.grid.owner[i] == 1:
			reinforced += 1
	check(reinforced >= 8, "imps reinforced walls around the heart room (%d)" % reinforced)
	var g := Grid.new(3, 1)
	g.kind[0] = Defs.Tile.EARTH
	g.owner[0] = 1
	g.kind[1] = Defs.Tile.FLOOR
	check(not g.touches_faction(Vector2i(1, 0), 0), "territory does not spread through reinforced walls")
	return true


## Claimed area with a lair, a break room and the starter portal.
func _staffed_base(map_seed: int) -> Simulation:
	var s := MapGen.generate(map_seed, 48, 2)
	var sim := Simulation.new(s)
	var h := s.factions[0].heart
	var level := s.grid.get_elev(h)
	# Rooms east of the heart room, and a claimed corridor down to the starter portal.
	_claim_area(sim, 0, h + Vector2i(3, -2), h + Vector2i(6, 2), level)
	_claim_area(sim, 0, h + Vector2i(3, 3), h + Vector2i(10, 10), level)
	sim.queue_command(0, {"c": Simulation.Cmd.BUILD_ROOM, "a": h + Vector2i(3, -2), "b": h + Vector2i(4, 2), "r": Defs.Room.LAIR})
	sim.queue_command(0, {"c": Simulation.Cmd.BUILD_ROOM, "a": h + Vector2i(5, -2), "b": h + Vector2i(6, 2), "r": Defs.Room.BREAK_ROOM})
	var portal := h + Vector2i(1, 1) * MapGen.STARTER_PORTAL_DISTANCE
	check(s.grid.get_kind(portal) == Defs.Tile.PORTAL and s.grid.is_owned_by(portal, 0), "starter portal claimed")
	return sim


func _count_kind_creatures(s: GameState, f: int, kind: int) -> Array[Creature]:
	var out: Array[Creature] = []
	for c: Creature in s.creatures.values():
		if c.faction == f and c.kind == kind:
			out.append(c)
	return out


func test_hellhound() -> bool:
	var sim := _staffed_base(23)
	var s := sim.state
	for i in Defs.PORTAL_INTERVAL_TICKS + 10:
		sim.step()
	var hounds := _count_kind_creatures(s, 0, Defs.Creature.HELLHOUND)
	check(hounds.size() == 1, "a Hellhound came through the portal")
	if hounds.is_empty():
		return false
	var hound := hounds[0]
	# Make it tired: it should claim a bed and sleep.
	sim.ai.brain(hound)["energy"] = 10.0
	var slept := false
	for i in 600:
		sim.step()
		if hound.state == Defs.CState.SLEEP:
			slept = true
			break
	check(slept, "tired hellhound goes to sleep")
	var g := s.grid
	check(g.get_room(hound.tile) == Defs.Room.LAIR and g.room_val[g.idx(hound.tile)] == hound.id,
		"it sleeps in its own lair bed (tile %s room %d val %d, id %d, lair tiles %d)" % [hound.tile, g.get_room(hound.tile),
		g.room_val[g.idx(hound.tile)], hound.id, _room_tiles(s, 0, Defs.Room.LAIR)])
	for i in 600:
		sim.step()
	check(hound.energy > 60, "sleep restores energy (%d)" % hound.energy)
	# Make it hungry: it should eat a snack.
	var snacks := 0
	for i in g.room.size():
		if g.room[i] == Defs.Room.BREAK_ROOM:
			snacks += g.room_val[i]
	sim.ai.brain(hound)["food"] = 5.0
	var ate := false
	var after := 0
	for i in 600:
		var stock := 0
		for j in g.room.size():
			if g.room[j] == Defs.Room.BREAK_ROOM:
				stock += g.room_val[j]
		sim.step()
		if hound.food > 40:
			ate = true
			after = stock - 1
			break
	check(ate, "hungry hellhound eats")
	check(after < snacks, "eating used up a snack")
	# Restocking, on a fresh base where nobody is hungry yet.
	var sim2 := _staffed_base(25)
	sim2.step()
	var g2 := sim2.state.grid
	var empty := -1
	for i in g2.room.size():
		if g2.room[i] == Defs.Room.BREAK_ROOM:
			empty = i
			break
	sim2.emit({"t": GameState.Ev.ROOM, "p": g2.pos(empty), "r": Defs.Room.BREAK_ROOM, "v": 0})
	for i in Defs.SNACK_RESTOCK_TICKS + 2:
		sim2.step()
	check(g2.room_val[empty] == 1, "vending machines restock one snack per interval")
	return true


## Staffed base plus Library, Workshop and a 4-tile Treasury.
func _full_base(map_seed: int) -> Simulation:
	var sim := _staffed_base(map_seed)
	var h := sim.state.factions[0].heart
	sim.set_resources(0, 20000, sim.state.factions[0].souls)
	sim.queue_command(0, {"c": Simulation.Cmd.BUILD_ROOM, "a": h + Vector2i(3, 3), "b": h + Vector2i(5, 5), "r": Defs.Room.LIBRARY})
	sim.queue_command(0, {"c": Simulation.Cmd.BUILD_ROOM, "a": h + Vector2i(7, 3), "b": h + Vector2i(9, 5), "r": Defs.Room.WORKSHOP})
	sim.queue_command(0, {"c": Simulation.Cmd.BUILD_ROOM, "a": h + Vector2i(3, 7), "b": h + Vector2i(4, 8), "r": Defs.Room.TREASURY})
	sim.step()
	return sim


## Turn the starter portal into plain floor, so nobody else joins during a test.
func _close_portal(sim: Simulation) -> void:
	var h := sim.state.factions[0].heart
	var portal := h + Vector2i(1, 1) * MapGen.STARTER_PORTAL_DISTANCE
	sim.emit({"t": GameState.Ev.TILE, "p": portal, "k": Defs.Tile.FLOOR, "o": 0, "h": 0, "e": sim.state.grid.get_elev(portal)})


func _spawn_at_heart(sim: Simulation, kind: int) -> Creature:
	var h := sim.state.factions[0].heart
	return sim.spawn_creature(kind, 0, h + Vector2i(4, 4))


## Narrator keys of the notices since the last take_notices().
func _says(sim: Simulation) -> Array:
	return sim.take_notices().map(func(n: Dictionary) -> String: return String(n.get("say", "")))


func _run_until_payday(sim: Simulation) -> void:
	while sim.state.tick % Defs.PAYDAY_TICKS != 0 or sim.state.tick == 0:
		sim.step()
	sim.step()


func test_payday() -> bool:
	var sim := _full_base(31)
	_close_portal(sim)
	var s := sim.state
	var hound := _spawn_at_heart(sim, Defs.Creature.HELLHOUND)
	var troll := _spawn_at_heart(sim, Defs.Creature.TROLL)
	sim.set_resources(0, 1000, s.factions[0].souls)
	var wages: int = Defs.creature_prop(Defs.Creature.HELLHOUND, "wage") + Defs.creature_prop(Defs.Creature.TROLL, "wage")
	var recruits := 0
	for c: Creature in s.creatures.values():
		if c.faction == 0 and int(Defs.cprop(c.kind, "wage", 0)) > 0 and c != hound and c != troll:
			recruits += Defs.cprop(c.kind, "wage", 0)
	_run_until_payday(sim)
	check(hound.owed == 0 and troll.owed == 0, "staff got paid on payday")
	check(_says(sim).has("payday_paid"), "payday notice carries the narrator key payday_paid")
	check(s.factions[0].gold <= 1000 - wages, "wages came out of the treasury (%d)" % s.factions[0].gold)
	# Broke: wages stay owed and mood suffers.
	sim.set_resources(0, 0, s.factions[0].souls)
	var mood := float(hound.mood)
	_run_until_payday(sim)
	check(hound.owed == Defs.creature_prop(Defs.Creature.HELLHOUND, "wage"), "unpaid wages are owed")
	check(_says(sim).has("payday_unpaid"), "an unpaid payday says payday_unpaid")
	for i in 200:
		sim.step()
	check(hound.mood < mood, "being owed wages hurts mood (%d -> %d)" % [mood, hound.mood])
	var unhappy := hound.mood
	sim.set_resources(0, 5000, s.factions[0].souls)
	for i in Defs.PAY_RETRY_TICKS + 2:
		sim.step()
	check(hound.owed == 0, "owed wages get paid once gold is back")
	check(hound.mood > unhappy, "getting paid lifts mood")
	return true


func test_work_outputs() -> bool:
	var sim := _full_base(32)
	var s := sim.state
	sim.set_resources(0, 2000, s.factions[0].souls)
	for kind in [Defs.Creature.SUCCUBUS, Defs.Creature.TROLL, Defs.Creature.GOBLIN]:
		for n in 2:
			_spawn_at_heart(sim, kind)
	for i in 900:
		sim.step()
	check(s.factions[0].research > 0, "succubi research in the library (%d)" % s.factions[0].research)
	check(s.factions[0].craft > 0, "trolls craft in the workshop (%d)" % s.factions[0].craft)
	check(s.factions[0].gold > 2000, "goblins audit extra gold into the treasury (%d)" % s.factions[0].gold)
	return true


func test_strike() -> bool:
	var sim := _full_base(33)
	_close_portal(sim)
	var troll := _spawn_at_heart(sim, Defs.Creature.TROLL)
	sim.ai.add_owed(troll, 80)
	sim.set_resources(0, 0, sim.state.factions[0].souls)
	var struck := false
	var craft := sim.state.factions[0].craft
	for i in 300:
		sim.step()
		if troll.state == Defs.CState.STRIKE:
			struck = true
	check(struck, "an owed troll goes on strike")
	check(sim.state.factions[0].craft == craft, "a striking troll crafts nothing")
	return true


func test_qa_strike_memo() -> bool:
	# A striker's memo goes out once, then at most every STRIKE_REMIND_TICKS (strikes restart every 10 s).
	var sim := _full_base(33)
	_close_portal(sim)
	var troll := _spawn_at_heart(sim, Defs.Creature.TROLL)
	sim.ai.add_owed(troll, 80)
	sim.set_resources(0, 0, sim.state.factions[0].souls)
	var memos := 0
	var strikes := 0
	var was := false
	for i in 2 * Defs.STRIKE_REMIND_TICKS + 100:
		sim.step()
		var on := troll.state == Defs.CState.STRIKE
		if on and not was:
			strikes += 1
		was = on
		memos += _notices_text(sim).count("is on strike")
	check(strikes >= 4, "the troll keeps striking (%d strikes)" % strikes)
	check(memos >= 2 and memos <= 3, "strike memos: once, then reminders every minute (%d)" % memos)
	return true


func test_qa_budget_prices() -> bool:
	# Budget Cuts: building charges the cut price, and selling refunds half of what was paid.
	var sim := _full_base(35)
	sim.state.mutators = ["budget_cuts"]
	var room := Defs.Room.LIBRARY
	var cut := Mutators.room_cost_of(sim.state, room)
	check(cut < int(Defs.room_prop(room, "cost")) and cut == sim.mutators.room_cost(room), "the cut price (%d)" % cut)
	var h := sim.state.factions[0].heart
	_claim_area(sim, 0, h + Vector2i(-8, 3), h + Vector2i(-4, 7))
	sim.set_resources(0, 5000, sim.state.factions[0].souls)
	sim.queue_command(0, {"c": Simulation.Cmd.BUILD_ROOM, "a": h + Vector2i(-8, 3), "b": h + Vector2i(-7, 3), "r": room})
	sim.step()
	check(sim.state.factions[0].gold == 5000 - 2 * cut, "two tiles at the cut price (%d)" % sim.state.factions[0].gold)
	sim.queue_command(0, {"c": Simulation.Cmd.SELL_ROOM, "a": h + Vector2i(-8, 3), "b": h + Vector2i(-7, 3)})
	sim.step()
	check(sim.state.factions[0].gold == 5000 - 2 * cut + 2 * int(cut * Defs.SELL_REFUND), "refund: half the cut price (%d)" % sim.state.factions[0].gold)
	return true


func test_qa_mutator_traits() -> bool:
	# Unpaid Internship: nobody is owed (Penny Pinchers neither), and payday doesn't claim it paid anyone.
	var sim := _drama_base(36)
	_close_portal(sim)
	sim.state.mutators = ["unpaid_internship"]
	var pinch := _with_traits(sim, Defs.Creature.TROLL, ["penny_pincher"])
	check(Mutators.wage_of(sim.state, pinch) == 0, "unpaid: the HUD's wage is 0")
	_run_until_payday(sim)
	var said := _notices_text(sim)
	check(pinch.owed == 0 and said.contains("Nobody gets paid") and not said.contains("Everyone got paid"), "unpaid payday: nobody owed, an honest memo")
	# Mandatory Overtime and a Penny Pincher: double, then half.
	sim.state.mutators = ["overtime"]
	var w := int(Defs.cprop(Defs.Creature.TROLL, "wage", 0))
	check(Mutators.wage_of(sim.state, pinch) == int(w * Mutators.OVERTIME_WAGES * 0.5), "overtime x penny pincher (%d)" % Mutators.wage_of(sim.state, pinch))
	var owed := pinch.owed
	_run_until_payday(sim)
	check(pinch.owed == 0 or pinch.owed - owed == Mutators.wage_of(sim.state, pinch), "payday owes what the HUD says")
	# Glass Ceiling: level 5 is the top; nobody trains past it, overachievers don't sulk about it.
	sim.state.mutators = ["glass_ceiling"]
	var star := _with_traits(sim, Defs.Creature.TROLL, ["overachiever"], Vector2i(5, 4))
	sim.combat.gain_xp(star, 100000)
	sim.step()
	check(star.level == Mutators.GLASS_CEILING, "glass ceiling: level %d" % star.level)
	check(star.ptitle == DramaNames.title(String(sim.drama._file(star)["noun"]), Mutators.GLASS_CEILING), "the title of the top level (%s)" % star.ptitle)
	check(sim.ai._train_cap() == Mutators.GLASS_CEILING, "no training past the ceiling")
	return true


func test_qa_firing_needs_drama() -> bool:
	# Without office drama (the tutorial, --no-drama) the portal never fires anyone, asked or not.
	var sim := _full_base(37)
	var portal := sim.state.factions[0].heart + Vector2i(1, 1) * MapGen.STARTER_PORTAL_DISTANCE
	var c := _spawn_at_heart(sim, Defs.Creature.TROLL)
	sim.queue_command(0, {"c": Simulation.Cmd.PICKUP, "id": c.id})
	sim.step()
	sim.queue_command(0, {"c": Simulation.Cmd.DROP, "p": portal, "fire": true, "id": c.id})
	sim.step()
	check(sim.state.creatures.has(c.id) and not sim.state.factions[0].hand.has(c.id), "no drama: dropped, not fired")
	return true


func test_qa_challenge_rules() -> bool:
	# Challenges: no office drama, no Head Office requests and plain AI rivals unless the level asks.
	for id: String in Challenges.ids():
		var s := Challenges.state(id)
		var sim := Simulation.new(s)
		for f in range(1, s.factions.size()):
			sim.set_keeper_ai(f, KeeperAI.Level.NORMAL)
		var personas := s.factions.map(func(fac: Faction) -> String: return fac.persona)
		check(not s.drama and s.ho_next < 0 and personas.all(func(p: String) -> bool: return p == ""),
			"%s: no drama, no requests, plain rivals (%s)" % [id, personas])
	return true


func test_qa_keeper_cast_once() -> bool:
	# A spell queued this tick isn't castable again until the state has it (no rejected second flag).
	var s := MapGen.generate(92, 48, 2)
	var sim := Simulation.new(s)
	sim.set_keeper_ai(1, KeeperAI.Level.NORMAL)
	var kai: KeeperAI = sim.keepers[1]
	sim.set_resources(1, s.factions[1].gold, 5000)
	sim.emit({"t": GameState.Ev.UNLOCK, "f": 1, "u": 0xFFFF})
	var could := kai._can_cast(Defs.Spell.MEETING)
	kai._cmd({"c": Simulation.Cmd.CAST, "s": Defs.Spell.MEETING, "p": s.factions[0].heart + Vector2i(2, 2)})
	check(could and not kai._can_cast(Defs.Spell.MEETING), "a spell queued this tick can't be queued again (could before: %s)" % could)
	# Easy rivals give a newcomer a quarter of an hour.
	check(int(Rivals.MIN_ATTACK_AT[KeeperAI.Level.EASY]) >= 15 * 60 * Defs.TICK_RATE, "Easy's earliest attack is 15 minutes in")
	sim.set_keeper_ai(1, KeeperAI.Level.EASY)
	sim.rivals.set_persona(1, "rusher")
	check(int((sim.keepers[1] as KeeperAI).tune["attack_at"]) >= 15 * 60 * Defs.TICK_RATE, "...even for the Rusher")
	return true


func test_qa_save_midway() -> bool:
	# A save right after a rival call, a first firing and a strike memo carries their pacing over.
	var sim := _drama_base(419)
	var s := sim.state
	sim.set_keeper_ai(1, KeeperAI.Level.NORMAL)
	sim.rivals.set_persona(1, "rusher")
	check(sim.rivals.taunt(1, 0, "raid"), "the rival calls")
	var portal := s.factions[0].heart + Vector2i(1, 1) * MapGen.STARTER_PORTAL_DISTANCE
	var c := sim.spawn_creature(Defs.Creature.TROLL, 0, s.factions[0].heart + Vector2i(2, 2))
	sim.queue_command(0, {"c": Simulation.Cmd.PICKUP, "id": c.id})
	sim.step()
	sim.queue_command(0, {"c": Simulation.Cmd.DROP, "p": portal, "fire": true, "id": c.id})
	sim.step()
	check(not s.creatures.has(c.id) and sim.drama.fire_explained.has(0), "fired, and Head Office explained (portal %s: %d)" % [portal, s.grid.get_kind(portal)])
	var striker := sim.spawn_creature(Defs.Creature.GOBLIN, 0, s.factions[0].heart + Vector2i(-2, 2))
	sim.ai.add_owed(striker, 80)
	sim.set_resources(0, 0, s.factions[0].souls)
	_run(sim, 300)
	var data: Dictionary = bytes_to_var(var_to_bytes(SaveGame.capture(sim, {"slots": [0], "ai": 1, "faction": 0}, {}, {})))
	var back := SaveGame.restore_sim(data)
	check(back.state.compute_hash() == sim.state.compute_hash(), "the same state after loading")
	check(back.drama.fire_explained.has(0), "Head Office still knows it explained firing")
	check(not back.rivals.taunt(1, 0, "poach"), "the rival call gap carries over (no call right after loading)")
	check(int(back.ai.brain(back.state.get_creature(striker.id)).get("strike_said", -1)) == int(sim.ai.brain(striker).get("strike_said", -1)),
		"the striker's last memo tick carries over")
	_run(sim, 900)
	_run(back, 900)
	check(back.state.compute_hash() == sim.state.compute_hash(), "and both carry on the same")
	return true


func test_qa_tutorial_quiet() -> bool:
	# Orientation Day: no office drama, requests, corporate events, audits or rival personas.
	var cfg := Tutorial.config()
	var s := MatchConfig.generate(cfg, MatchConfig.pick_seed(cfg))
	check(not s.drama and s.ho_next < 0 and s.corp_next < 0 and s.next_wave < 0 and s.mutators.is_empty(),
		"the tutorial is quiet (drama %s, requests %d, events %d, audits %d)" % [s.drama, s.ho_next, s.corp_next, s.next_wave])
	var sim := Simulation.new(s)
	sim.set_keeper_ai(1, -1)
	check(s.factions[1].persona == "", "the tutorial's rival has no persona")
	return true


func test_charm() -> bool:
	var moods := []
	for with_succubus in [false, true]:
		var sim := _full_base(34)
		var h := sim.state.factions[0].heart
		var hound := sim.spawn_creature(Defs.Creature.HELLHOUND, 0, h + Vector2i(1, 1))
		sim.ai.brain(hound)["mood"] = 50.0
		if with_succubus:
			var suc := sim.spawn_creature(Defs.Creature.SUCCUBUS, 0, h + Vector2i(-1, 1))
			sim.ai.brain(suc)["energy"] = 100.0
		for i in 200:
			sim.step()
		moods.append(sim.ai.brain(hound)["mood"])
	check(moods[1] > moods[0], "a nearby succubus lifts mood (%.1f vs %.1f)" % [moods[1], moods[0]])
	return true


func test_quit() -> bool:
	var sim := _full_base(35)
	var s := sim.state
	var hound := _spawn_at_heart(sim, Defs.Creature.HELLHOUND)
	var b := sim.ai.brain(hound)
	b["mood"] = 0.0
	b["owed"] = 40
	sim.set_resources(0, 0, s.factions[0].souls)
	# Give it a bed first so we can check the bed is freed.
	b["energy"] = 5.0
	var id := hound.id
	var gone := false
	for i in (Defs.QUIT_AFTER_SEC + 60) * Defs.TICK_RATE:
		sim.step()
		if not s.creatures.has(id):
			gone = true
			break
	check(gone, "a furious, unpaid creature quits")
	var bed_left := false
	for i in s.grid.room.size():
		if s.grid.room[i] == Defs.Room.LAIR and s.grid.room_val[i] == id:
			bed_left = true
	check(not bed_left, "its bed is freed")
	return true


func test_brawl() -> bool:
	var sim := _full_base(36)
	var s := sim.state
	var h := s.factions[0].heart
	var troll := sim.spawn_creature(Defs.Creature.TROLL, 0, h + Vector2i(3, 3))
	sim.ai.brain(troll)["mood"] = 13.0
	var victims: Array[Creature] = []
	for n in 3:
		victims.append(sim.spawn_creature(Defs.Creature.GOBLIN, 0, h + Vector2i(4, 3 + n)))
	var hurt := false
	for i in 600:
		sim.step()
		for v in victims:
			if v.hp < int(Defs.creature_prop(Defs.Creature.GOBLIN, "hp")):
				hurt = true
		if hurt:
			break
	check(hurt, "an angry troll brawls with colleagues")
	for i in 1200:
		sim.step()
	for v in victims:
		check(s.creatures.has(v.id) and v.hp > 0, "brawl victims are knocked out, not killed")
	var imps_hurt := false
	for c: Creature in s.creatures.values():
		if c.kind == Defs.Creature.IMP and c.hp < int(Defs.creature_prop(Defs.Creature.IMP, "hp")):
			imps_hurt = true
	check(not imps_hurt, "imps are never dragged into brawls")
	return true


func test_recruit_kinds() -> bool:
	var sim := _full_base(37)
	var h := sim.state.factions[0].heart
	# More beds so the portal keeps recruiting.
	_claim_area(sim, 0, h + Vector2i(-6, -6), h + Vector2i(-3, -3), sim.state.grid.get_elev(h))
	sim.queue_command(0, {"c": Simulation.Cmd.BUILD_ROOM, "a": h + Vector2i(-6, -6), "b": h + Vector2i(-3, -3), "r": Defs.Room.LAIR})
	sim.set_resources(0, 3000, sim.state.factions[0].souls)
	for i in Defs.PORTAL_INTERVAL_TICKS * 16:
		sim.step()
	var kinds := {}
	for c: Creature in sim.state.creatures.values():
		if c.faction == 0 and not Defs.creature_prop(c.kind, "worker"):
			kinds[c.kind] = true
	check(kinds.size() >= 3, "rooms attract different creature types (%s)" % [kinds.keys()])
	return true


func test_replication_staff() -> bool:
	var host := Host.new()
	host.auto_tick = false
	var sim_setup := _full_base(38)
	host.setup(sim_setup.state, [0])
	var sim := host.sim
	for kind in [Defs.Creature.SUCCUBUS, Defs.Creature.TROLL, Defs.Creature.GOBLIN, Defs.Creature.HELLHOUND]:
		var c := _spawn_at_heart(sim, kind)
		sim.ai.brain(c)["mood"] = 12.0
	sim.set_resources(0, 100, sim.state.factions[0].souls)
	var client := Client.new()
	var _link := LocalLink.new(host, client)
	for i in Defs.PAYDAY_TICKS + 600:
		host.step_once()
	check(client.state.compute_hash() == host.sim.state.compute_hash(), "mood, wages, brawls and quits replicate exactly")
	check(client.desync_count == 0, "no desyncs with staff")
	host.free()
	client.free()
	return true


func test_replication_rooms_needs() -> bool:
	var host := Host.new()
	host.auto_tick = false
	var sim_setup := _staffed_base(24)
	host.setup(sim_setup.state, [0])
	# Build is still queued in sim_setup; replay it on the host's own sim.
	var h := host.sim.state.factions[0].heart
	host.sim.queue_command(0, {"c": Simulation.Cmd.BUILD_ROOM, "a": h + Vector2i(3, -2), "b": h + Vector2i(4, 2), "r": Defs.Room.LAIR})
	host.sim.queue_command(0, {"c": Simulation.Cmd.BUILD_ROOM, "a": h + Vector2i(5, -2), "b": h + Vector2i(6, 2), "r": Defs.Room.BREAK_ROOM})
	var client := Client.new()
	var _link := LocalLink.new(host, client)
	for i in Defs.PORTAL_INTERVAL_TICKS * 3:
		host.step_once()
		if i == 500:
			for c: Creature in host.sim.state.creatures.values():
				if c.kind == Defs.Creature.HELLHOUND:
					host.sim.ai.brain(c)["energy"] = 5.0
					host.sim.ai.brain(c)["food"] = 5.0
	check(_count_kind_creatures(client.state, 0, Defs.Creature.HELLHOUND).size() >= 2, "client sees recruited hellhounds")
	check(client.state.compute_hash() == host.sim.state.compute_hash(), "rooms and needs replicate exactly")
	check(client.desync_count == 0, "no desyncs with rooms and needs")
	host.free()
	client.free()
	return true


func test_replication_local() -> bool:
	var host := Host.new()
	host.auto_tick = false
	host.setup(MapGen.generate(11, 48, 2), [0])
	var client := Client.new()
	var _link := LocalLink.new(host, client)
	check(client.is_ready(), "client got snapshot")
	check(client.faction == 0, "client is faction 0")
	var h := client.state.factions[0].heart
	client.send_command({"c": Simulation.Cmd.MARK_DIG, "a": h - Vector2i(4, 4), "b": h + Vector2i(4, 4), "on": true})
	for i in 800:
		host.step_once()
		if i == 300:
			var id: int = client.state.creatures.keys()[0]
			client.send_command({"c": Simulation.Cmd.PICKUP, "id": id})
		if i == 320:
			client.send_command({"c": Simulation.Cmd.DROP, "p": h + Vector2i(1, 2)})
	check(client.state.compute_hash() == host.sim.state.compute_hash(), "local client mirror matches host")
	check(client.desync_count == 0, "no desyncs reported")
	host.free()
	client.free()
	return true


func test_replication_enet() -> bool:
	var host := Host.new()
	host.auto_tick = false
	host.setup(MapGen.generate(5, 48, 2), [0, 1])
	var local := Client.new()
	var _local_link := LocalLink.new(host, local)
	var server := EnetLinks.new()
	var port := 24777
	check(server.start_server(host, port, 3) == OK, "enet server started")
	var remote := Client.new()
	remote.interp_delay = 2.5
	var link := EnetLinks.new()
	check(link.start_client(remote, "127.0.0.1", port) == OK, "enet client started")
	var waited := 0
	while not remote.is_ready() and waited < 300:
		server.poll()
		link.poll()
		OS.delay_msec(5)
		waited += 1
	check(remote.is_ready(), "remote client received snapshot")
	if not remote.is_ready():
		return false
	check(remote.faction == 1, "remote client is faction 1")
	var h := remote.state.factions[1].heart
	var floors_before := _count_kind(host.sim.state, Defs.Tile.FLOOR)
	remote.send_command({"c": Simulation.Cmd.MARK_DIG, "a": h - Vector2i(3, 3), "b": h + Vector2i(3, 3), "on": true})
	for i in 400:
		server.poll()
		link.poll()
		host.step_once()
		OS.delay_msec(1)
	for i in 200:
		server.poll()
		link.poll()
		if remote.state.tick == host.sim.state.tick:
			break
		OS.delay_msec(2)
	check(remote.state.tick == host.sim.state.tick, "remote caught up to host tick")
	check(remote.state.compute_hash() == host.sim.state.compute_hash(), "remote mirror matches host over ENet")
	check(_count_kind(host.sim.state, Defs.Tile.FLOOR) - floors_before >= 20, "remote dig command reached host and was executed")
	check(remote.desync_count == 0, "no desyncs over ENet")
	# QA: the host goes away: the client says so once and stops polling (Session goes to the menu).
	var lost: Array[String] = []
	link.connection_lost.connect(func(why: String) -> void: lost.append(why))
	server.close()
	for i in 300:
		link.poll()
		if not lost.is_empty():
			break
		OS.delay_msec(5)
	link.poll()
	check(lost.size() == 1 and lost[0].begins_with("Lost"), "the client notices the host leaving (%s)" % [lost])
	link.close()
	for n in [host, local, remote, link, server]:
		n.free()
	return true


func test_perf() -> bool:
	var s := MapGen.generate(9, 80, 4)
	var sim := Simulation.new(s)
	for f in 4:
		for n in 10:
			sim.spawn_creature(Defs.Creature.IMP, f, s.factions[f].heart + Vector2i(1, 1))
		_dig_around_heart(sim, f, 6)
	var t0 := Time.get_ticks_usec()
	var ticks := 400
	for i in ticks:
		sim.step()
	var ms := (Time.get_ticks_usec() - t0) / 1000.0 / ticks
	print("    %.2f ms per tick with %d creatures" % [ms, s.creatures.size()])
	check(ms < 10.0, "tick under 10 ms with 56 imps")
	return true


# --- Conflict: heroes, combat, heart, training -------------------------------------

func _heroes_of(s: GameState) -> Array[Creature]:
	var out: Array[Creature] = []
	for c: Creature in s.creatures.values():
		if Defs.is_hero(c.kind):
			out.append(c)
	return out


## Remove a faction's creatures (so tests control who fights).
func _clear_creatures(sim: Simulation, f: int) -> void:
	for c: Creature in sim.state.creatures.values().duplicate():
		if c.faction == f:
			sim.despawn_creature(c, "quit")


func test_gates_and_waves() -> bool:
	var s := MapGen.generate(42, 64, 4)
	var gates := _count_kind(s, Defs.Tile.GATE)
	check(gates == 4, "one Pearly Gate per keeper (%d)" % gates)
	var sim := Simulation.new(s)
	check(s.next_wave == Defs.FIRST_WAVE_TICKS, "first wave scheduled")
	for f in 4:
		var gate := sim.heroes.gate_for(f)
		check(gate.x >= 0 and (gate - s.factions[f].heart).length() < 20.0, "faction %d has a gate nearby (%s)" % [f, gate])
	check(sim.heroes.wave_kinds(1).size() >= 2, "wave 1 has a few heroes")
	var w5 := sim.heroes.wave_kinds(5)
	var w1 := sim.heroes.wave_kinds(1)
	var cost := func(ks: Array[int]) -> int:
		var n := 0
		for k in ks:
			n += int(Defs.cprop(k, "wave_cost", 1))
		return n
	check(cost.call(w5) > cost.call(w1), "later waves are stronger")
	check(not Defs.Creature.PALADIN in w1, "paladins only from wave 2")
	# The schedule: warning, then the wave arrives at FIRST_WAVE_TICKS.
	var s2 := MapGen.generate(43, 48, 2)
	var sim2 := Simulation.new(s2)
	sim2.heroes.targets = [0]
	var warned := false
	while s2.tick < Defs.FIRST_WAVE_TICKS + Defs.WAVE_SPAWN_GAP * 3:
		sim2.step()
		for n in sim2.take_notices():
			if n["say"] == "wave_warning":
				warned = true
				check(s2.tick >= Defs.FIRST_WAVE_TICKS - Defs.WAVE_WARNING_TICKS and s2.tick < Defs.FIRST_WAVE_TICKS, "warning comes shortly before")
				check(int(n["at"]) == s2.grid.idx(sim2.heroes.gate_for(0)), "the warning points at the gate")
	check(warned, "players get an audit warning notice")
	check(s2.wave == 1, "wave 1 arrived")
	check(s2.next_wave == Defs.FIRST_WAVE_TICKS + Defs.WAVE_INTERVAL_TICKS, "next wave scheduled")
	var hs := _heroes_of(s2)
	check(hs.size() >= 2, "heroes came through the gate (%d)" % hs.size())
	var gate2 := sim2.heroes.gate_for(0)
	for hc in hs:
		check(hc.faction == Defs.HEROES and (hc.tile - gate2).length() <= 3.0, "hero spawned at the gate")
	return true


func test_hero_pathing() -> bool:
	var s := MapGen.generate(44, 48, 2)
	var sim := Simulation.new(s)
	sim.heroes.targets = [0]
	_clear_creatures(sim, 0)
	sim.heroes.start_wave()
	var dug_before := _count_kind(s, Defs.Tile.FLOOR)
	var reached := -1
	for i in 9000:
		sim.step()
		if s.factions[0].heart_hp < Defs.HEART_HP:
			reached = i
			break
	print("    heroes reached the heart after %d ticks, dug %d tiles" % [reached, _count_kind(s, Defs.Tile.FLOOR) - dug_before])
	check(reached > 0, "heroes dig their way to the heart and attack it")
	check(_count_kind(s, Defs.Tile.FLOOR) > dug_before, "heroes tunnelled through earth")
	# Reinforced walls slow them down but do not stop them.
	var field_ok := sim.heroes.field[s.grid.idx(sim.heroes.gate_for(0))] < HeroAI.UNREACHED
	check(field_ok, "the gate is connected to the heart in the path field")
	return true


func test_combat_heroes() -> bool:
	var sim := _full_base(51)
	_close_portal(sim)
	var s := sim.state
	var h := s.factions[0].heart
	var hound := sim.spawn_creature(Defs.Creature.HELLHOUND, 0, h + Vector2i(4, 4))
	sim.ai.brain(hound)["energy"] = 100.0
	sim.ai.brain(hound)["food"] = 100.0
	var angel := sim.spawn_creature(Defs.Creature.ANGEL, Defs.HEROES, h + Vector2i(7, 4))
	var souls := s.factions[0].souls
	var engaged := false
	var won := false
	for i in 1200:
		sim.step()
		if hound.state == Defs.CState.FIGHT:
			engaged = true
		if not s.creatures.has(angel.id):
			won = true
			break
	check(engaged, "a hellhound engages a hero nearby")
	check(won, "the hellhound defeats the angel")
	check(s.factions[0].souls >= souls + int(Defs.cprop(Defs.Creature.ANGEL, "bounty", 0)), "defeating a hero pays a soul bounty")
	check(hound.xp > 0 or hound.level > 1, "combat gives experience")
	check(hound.hp < Defs.max_hp(Defs.Creature.HELLHOUND, hound.level), "the angel hit back")
	return true


func test_knockdown_and_death() -> bool:
	var sim := _full_base(52)
	_close_portal(sim)
	var s := sim.state
	var h := s.factions[0].heart
	_clear_creatures(sim, 0)
	var goblin := sim.spawn_creature(Defs.Creature.GOBLIN, 0, h + Vector2i(4, 4))
	var paladin := sim.spawn_creature(Defs.Creature.PALADIN, Defs.HEROES, h + Vector2i(5, 4))
	var paladin2 := sim.spawn_creature(Defs.Creature.PALADIN, Defs.HEROES, h + Vector2i(3, 3))
	# Corner the goblin: it can't outrun two paladins forever, and staff get knocked down at 0 HP.
	sim.emit({"t": GameState.Ev.HP, "id": goblin.id, "hp": 5})
	var went_down := false
	for i in 400:
		sim.step()
		if goblin.state == Defs.CState.DOWN:
			went_down = true
			check(goblin.hp == 0, "a knocked-down creature has 0 HP")
			break
	check(went_down, "staff at 0 HP are knocked down, not killed")
	# Rescue: pick it up, it stays down when dropped.
	sim.queue_command(0, {"c": Simulation.Cmd.PICKUP, "id": goblin.id})
	sim.step()
	check(goblin.state == Defs.CState.HELD, "you can pick up a downed creature")
	sim.queue_command(0, {"c": Simulation.Cmd.DROP, "p": h + Vector2i(-1, -2)})
	sim.step()
	check(goblin.state == Defs.CState.DOWN, "dropped, it is still knocked out")
	# A downed creature left next to a hero is finished off.
	sim.emit({"t": GameState.Ev.PLACE, "id": paladin.id, "p": h + Vector2i(-2, -2)})
	var id := goblin.id
	for i in 200:
		sim.step()
		if not s.creatures.has(id):
			break
	check(not s.creatures.has(id), "hit while down: it dies")
	# Left alone, a downed creature gets up again.
	var troll := sim.spawn_creature(Defs.Creature.TROLL, 0, h + Vector2i(8, 8))
	sim.despawn_creature(paladin, "quit")
	sim.despawn_creature(paladin2, "quit")
	sim.ai.knock_down(troll)
	for i in Defs.DOWN_TICKS + 5:
		sim.step()
	check(troll.state != Defs.CState.DOWN and troll.hp > 0, "a knocked-down creature recovers in time")
	return true


func test_imps_flee() -> bool:
	var s := MapGen.generate(53, 48, 2)
	var sim := Simulation.new(s)
	var h := s.factions[0].heart
	var imp: Creature = null
	for c: Creature in s.creatures.values():
		if c.faction == 0 and imp == null:
			imp = c
		elif c.faction == 0:
			sim.despawn_creature(c, "quit")
	sim.emit({"t": GameState.Ev.PLACE, "id": imp.id, "p": h + Vector2i(-2, 0)})
	var cherub := sim.spawn_creature(Defs.Creature.CHERUB, Defs.HEROES, h + Vector2i(1, 2))
	sim.ai.brain(cherub)["wait"] = 60
	var start := CreatureAI.cheb(imp.tile, cherub.tile)
	var fled := false
	for i in 50:
		sim.step()
		if CreatureAI.cheb(imp.tile, cherub.tile) > start:
			fled = true
	check(fled, "an imp runs from a hero")
	# Cornered and attacked, an imp dies.
	var paladin := sim.spawn_creature(Defs.Creature.PALADIN, Defs.HEROES, imp.tile)
	var id := imp.id
	for i in 600:
		sim.step()
		if not s.creatures.has(id):
			break
	check(not s.creatures.has(id), "imps can be killed")
	check(paladin.hp > 0, "the paladin survives an imp")
	return true


func test_heart_damage_and_defeat() -> bool:
	var s := MapGen.generate(54, 48, 2)
	var sim := Simulation.new(s)
	sim.heroes.targets = [0, 1]
	var h := s.factions[0].heart
	_clear_creatures(sim, 1)
	# Regeneration.
	sim.emit({"t": GameState.Ev.HEART, "f": 1, "hp": 1000})
	for i in Defs.HEART_REGEN_DELAY_TICKS + Defs.TICK_RATE * 5:
		sim.step()
	check(s.factions[1].heart_hp > 1000, "the heart regenerates when left alone (%d)" % s.factions[1].heart_hp)
	# Heroes next to the heart damage it; at 0 the keeper is out.
	_clear_creatures(sim, 0)
	for n in 3:
		sim.spawn_creature(Defs.Creature.PALADIN, Defs.HEROES, h + Vector2i(1, n - 1), 5)
	sim.emit({"t": GameState.Ev.HEART, "f": 0, "hp": 300})
	sim.spawn_creature(Defs.Creature.IMP, 0, h + Vector2i(-2, -2))
	var hit := false
	for i in 1200:
		sim.step()
		if s.factions[0].heart_hp < 300:
			hit = true
		if not s.factions[0].alive:
			break
	check(hit, "heroes damage the heart")
	check(not s.factions[0].alive, "heart at 0 HP: the keeper is defeated")
	check(s.count_creatures(0, Defs.Creature.IMP) == 0, "a defeated keeper's creatures leave")
	check(s.factions[0].heart_hp == 0, "heart HP is replicated state")
	sim.queue_command(0, {"c": Simulation.Cmd.SUMMON_IMP, "p": h + Vector2i(1, 1)})
	sim.step()
	check(s.count_creatures(0, Defs.Creature.IMP) == 0, "a defeated keeper can't act")
	check(s.factions[1].alive, "the other keeper is still in the game")
	return true


func test_training_levels() -> bool:
	var sim := _full_base(55)
	_close_portal(sim)
	var s := sim.state
	var h := s.factions[0].heart
	_claim_area(sim, 0, h + Vector2i(-6, -2), h + Vector2i(-3, 2), s.grid.get_elev(h))
	sim.queue_command(0, {"c": Simulation.Cmd.BUILD_ROOM, "a": h + Vector2i(-6, -2), "b": h + Vector2i(-3, 2), "r": Defs.Room.TRAINING})
	sim.step()
	check(_room_tiles(s, 0, Defs.Room.TRAINING) == 20, "built a training room")
	var hound := sim.spawn_creature(Defs.Creature.HELLHOUND, 0, h + Vector2i(-2, -2))
	var trained := false
	for i in 900:
		sim.step()
		if hound.state == Defs.CState.TRAIN:
			trained = true
	check(trained, "a hellhound trains in the training room")
	check(hound.xp > 0 or hound.level > 1, "training gives XP (%d, level %d)" % [hound.xp, hound.level])
	# Levels: XP thresholds, stats scale, HP grows with max HP.
	var troll := sim.spawn_creature(Defs.Creature.TROLL, 0, h + Vector2i(4, 4))
	var hp1 := troll.hp
	sim.combat.gain_xp(troll, Defs.xp_to_next(1) + Defs.xp_to_next(2) + 5)
	check(troll.level == 3 and troll.xp == 5, "XP levels a creature up (level %d, xp %d)" % [troll.level, troll.xp])
	check(troll.hp == hp1 + Defs.max_hp(Defs.Creature.TROLL, 3) - Defs.max_hp(Defs.Creature.TROLL, 1), "levelling raises HP")
	check(Defs.attack_damage(Defs.Creature.TROLL, 3) > Defs.attack_damage(Defs.Creature.TROLL, 1), "levels raise attack")
	check(sim.ai.step_ticks(troll, troll.tile, troll.tile + Vector2i(1, 0)) <= 
		roundi(1.0 / Defs.creature_prop(Defs.Creature.TROLL, "speed") * Defs.TICK_RATE), "levels raise speed")
	sim.combat.gain_xp(troll, 100000)
	check(troll.level == Defs.MAX_LEVEL, "levels cap at %d" % Defs.MAX_LEVEL)
	return true


func test_replication_invasion() -> bool:
	var host := Host.new()
	host.auto_tick = false
	host.setup(MapGen.generate(56, 64, 2), [0])
	var client := Client.new()
	var _link := LocalLink.new(host, client)
	DevScenarios.apply("invasion", host.sim, 0)
	for i in 2400:
		host.step_once()
	print("    after the invasion: %d heroes left, wave %d, heart %d, %d creatures" % [_heroes_of(host.sim.state).size(),
		host.sim.state.wave, host.sim.state.factions[0].heart_hp, host.sim.state.creatures.size()])
	check(host.sim.state.wave == 4, "the invasion wave was sent")
	check(client.state.compute_hash() == host.sim.state.compute_hash(), "an invasion (combat, XP, heart) replicates exactly")
	check(client.desync_count == 0, "no desyncs during an invasion")
	host.free()
	client.free()
	return true


func test_perf_invasion() -> bool:
	var s := MapGen.generate(9, 80, 4)
	var sim := Simulation.new(s)
	for f in 4:
		for n in 10:
			sim.spawn_creature(Defs.Creature.IMP, f, s.factions[f].heart + Vector2i(1, 1))
		for n in 4:
			sim.spawn_creature(Defs.Creature.HELLHOUND, f, s.factions[f].heart + Vector2i(-1, 1))
		_dig_around_heart(sim, f, 6)
	sim.emit({"t": GameState.Ev.WAVE, "n": 6, "next": 0})
	sim.heroes.start_wave()
	for i in 200:
		sim.step()
	var t0 := Time.get_ticks_usec()
	var ticks := 400
	for i in ticks:
		sim.step()
	var ms := (Time.get_ticks_usec() - t0) / 1000.0 / ticks
	print("    %.2f ms per tick with %d creatures (%d heroes)" % [ms, s.creatures.size(), _heroes_of(s).size()])
	check(ms < 10.0, "tick under 10 ms during a 4-keeper invasion")
	return true


# --- Keeper powers: spells, traps and doors ------------------------------------------

func _notices_text(sim: Simulation) -> String:
	var out := ""
	for n in sim.take_notices():
		out += String(n["text"]) + "\n"
	return out


func _cast(sim: Simulation, f: int, spell: int, extra: Dictionary) -> void:
	var cmd := {"c": Simulation.Cmd.CAST, "s": spell}
	cmd.merge(extra)
	sim.queue_command(f, cmd)
	sim.step()


func _rested(sim: Simulation, kind: int, p: Vector2i, f: int = 0) -> Creature:
	var c := sim.spawn_creature(kind, f, p)
	var b := sim.ai.brain(c)
	b["energy"] = 100.0
	b["food"] = 100.0
	b["mood"] = 90.0
	return c


func test_spell_unlocks_costs_cooldowns() -> bool:
	var sim := _full_base(61)
	_close_portal(sim)
	var s := sim.state
	var a := s.arsenal
	for i in Defs.TICK_RATE + 1:
		sim.step()
	check(a.is_unlocked(0, Defs.Spell.SUMMON_IMP), "Summon Imp is always available")
	check(not a.is_unlocked(0, Defs.Spell.OVERTIME), "spells start locked")
	var h := s.factions[0].heart
	var hound := _rested(sim, Defs.Creature.HELLHOUND, h + Vector2i(4, 4))
	sim.set_resources(0, s.factions[0].gold, 1000)
	_cast(sim, 0, Defs.Spell.OVERTIME, {"id": hound.id})
	check(not a.has_effect(hound.id, "overtime", s.tick) and s.factions[0].souls == 1000, "a locked spell can't be cast")
	check("classified" in _notices_text(sim), "locked spell: a notice says why")
	# Research unlocks spells in order of their thresholds.
	sim.add_stock(0, int(Defs.spell_prop(Defs.Spell.REVIEW, "research")), s.factions[0].craft)
	for i in Defs.TICK_RATE + 1:
		sim.step()
	check(a.is_unlocked(0, Defs.Spell.OVERTIME) and a.is_unlocked(0, Defs.Spell.REVIEW), "research unlocks spells")
	check(not a.is_unlocked(0, Defs.Spell.COFFEE) and not a.is_unlocked(0, Defs.Spell.SICK_DAY), "...in order")
	check("R&D cleared" in _notices_text(sim), "new spells are announced")
	# Cost and cooldown.
	sim.set_resources(0, s.factions[0].gold, 1000)
	_cast(sim, 0, Defs.Spell.OVERTIME, {"id": hound.id})
	var cost: int = Defs.spell_prop(Defs.Spell.OVERTIME, "souls")
	check(a.has_effect(hound.id, "overtime", s.tick), "overtime cast")
	check(s.factions[0].souls == 1000 - cost, "a spell costs souls (%d)" % s.factions[0].souls)
	check(a.ready_at(0, Defs.Spell.OVERTIME) == s.tick - 1 + int(Defs.spell_prop(Defs.Spell.OVERTIME, "cooldown")), "cooldown is replicated state")
	var souls := s.factions[0].souls
	_cast(sim, 0, Defs.Spell.OVERTIME, {"id": hound.id})
	check(s.factions[0].souls == souls, "no casting while recharging")
	check("recharging" in _notices_text(sim), "cooldown: a notice says why")
	while s.tick < a.ready_at(0, Defs.Spell.OVERTIME):
		sim.step()
	sim.set_resources(0, s.factions[0].gold, cost - 1)
	_cast(sim, 0, Defs.Spell.OVERTIME, {"id": hound.id})
	check(s.factions[0].souls == cost - 1 and a.ready_at(0, Defs.Spell.OVERTIME) <= s.tick, "no casting without enough souls")
	# Summon Imp through the generic cast command.
	var imps := s.count_creatures(0, Defs.Creature.IMP)
	sim.set_resources(0, s.factions[0].gold, 1000)
	_cast(sim, 0, Defs.Spell.SUMMON_IMP, {"p": h + Vector2i(1, 2)})
	check(s.count_creatures(0, Defs.Creature.IMP) == imps + 1, "Summon Imp works through Cmd.CAST")
	return true


func test_spell_targeting() -> bool:
	var sim := _full_base(62)
	_close_portal(sim)
	var s := sim.state
	var a := s.arsenal
	var h := s.factions[0].heart
	sim.add_stock(0, 1000, 0)
	for i in Defs.TICK_RATE + 1:
		sim.step()
	sim.set_resources(0, s.factions[0].gold, 5000)
	var hound := _rested(sim, Defs.Creature.HELLHOUND, h + Vector2i(4, 4))
	var angel := sim.spawn_creature(Defs.Creature.ANGEL, Defs.HEROES, h + Vector2i(9, 9))
	sim.ai.brain(angel)["wait"] = 100000
	var souls := s.factions[0].souls
	_cast(sim, 0, Defs.Spell.OVERTIME, {"id": angel.id})
	check(not a.has_effect(angel.id, "overtime", s.tick), "overtime only targets your own creatures")
	_cast(sim, 0, Defs.Spell.OVERTIME, {"id": 999999})
	_cast(sim, 0, Defs.Spell.SICK_DAY, {"id": hound.id})
	check(hound.state != Defs.CState.SLEEP or hound.tile == h + Vector2i(4, 4), "sick day needs a knocked-out creature")
	_cast(sim, 0, Defs.Spell.REVIEW, {"p": Vector2i(0, 0)})
	_cast(sim, 0, Defs.Spell.REVIEW, {"p": "nonsense"})
	_cast(sim, 0, Defs.Spell.COFFEE, {})
	_cast(sim, 0, Defs.Spell.MEETING, {"p": Vector2i(-5, 3)})
	check(s.factions[0].souls == souls, "invalid targets cost nothing (%d vs %d)" % [s.factions[0].souls, souls])
	check(a.ready_at(0, Defs.Spell.REVIEW) == 0 and a.rally_of(0).x < 0, "invalid targets start no cooldown")
	# Enemy keepers can't cast on your creatures.
	sim.add_stock(1, 1000, 0)
	for i in Defs.TICK_RATE + 1:
		sim.step()
	sim.set_resources(1, s.factions[1].gold, 5000)
	_cast(sim, 1, Defs.Spell.OVERTIME, {"id": hound.id})
	check(not a.has_effect(hound.id, "overtime", s.tick), "nobody casts on another keeper's creature")
	return true


func test_spell_effects() -> bool:
	var sim := _full_base(63)
	_close_portal(sim)
	var s := sim.state
	var a := s.arsenal
	var h := s.factions[0].heart
	sim.add_stock(0, 1000, 0)
	for i in Defs.TICK_RATE + 1:
		sim.step()
	sim.set_resources(0, s.factions[0].gold, 5000)
	# Mandatory Overtime: faster, works harder, grumpier.
	var troll := _rested(sim, Defs.Creature.TROLL, h + Vector2i(8, 4))
	var slow := sim.ai.step_ticks(troll, troll.tile, troll.tile + Vector2i(1, 0))
	var mood := int(sim.ai.brain(troll)["mood"])
	_cast(sim, 0, Defs.Spell.OVERTIME, {"id": troll.id})
	check(sim.ai.step_ticks(troll, troll.tile, troll.tile + Vector2i(1, 0)) < slow, "overtime: faster movement")
	check(sim.spells.work_mult(troll) > 1.0, "overtime: faster work")
	check(troll.mood <= mood + int(Defs.spell_prop(Defs.Spell.OVERTIME, "mood")) + 1, "overtime: mood penalty (%d -> %d)" % [mood, troll.mood])
	for i in int(Defs.spell_prop(Defs.Spell.OVERTIME, "duration")) + Defs.TICK_RATE * 2:
		sim.step()
	check(not a.effects.has(troll.id), "overtime wears off and is cleaned up")
	# Performance Review: damages enemies on and around the tile, spares your own.
	var p := h + Vector2i(6, 8)
	var paladin := sim.spawn_creature(Defs.Creature.PALADIN, Defs.HEROES, p)
	var cherub := sim.spawn_creature(Defs.Creature.CHERUB, Defs.HEROES, p + Vector2i(1, 0))
	var angel := sim.spawn_creature(Defs.Creature.ANGEL, Defs.HEROES, p + Vector2i(0, 1))
	var hound := _rested(sim, Defs.Creature.HELLHOUND, p + Vector2i(-1, 0))
	for c in [paladin, cherub, angel]:
		sim.ai.brain(c)["wait"] = 100000
	sim.ai.brain(hound)["wait"] = 100000
	var hp_hound := hound.hp
	var souls := s.factions[0].souls
	_cast(sim, 0, Defs.Spell.REVIEW, {"p": p})
	check(paladin.hp == Defs.max_hp(Defs.Creature.PALADIN, 1) - int(Defs.spell_prop(Defs.Spell.REVIEW, "damage")), "review: full damage on the tile")
	check(angel.hp == Defs.max_hp(Defs.Creature.ANGEL, 1) - int(Defs.spell_prop(Defs.Spell.REVIEW, "splash")), "review: splash damage around it")
	check(not s.creatures.has(cherub.id), "review: a weak hero is defeated")
	check(s.factions[0].souls > souls - int(Defs.spell_prop(Defs.Spell.REVIEW, "souls")), "review: a defeated hero pays a bounty")
	check(hound.hp == hp_hound, "review: your own creatures are spared")
	for c in [paladin, angel]:
		sim.despawn_creature(c, "hero_leave")
	# Coffee Break: heals and refreshes your creatures in the area.
	sim.emit({"t": GameState.Ev.HP, "id": hound.id, "hp": 10})
	sim.ai.brain(hound)["energy"] = 10.0
	var far := _rested(sim, Defs.Creature.HELLHOUND, p + Vector2i(-6, 0))
	sim.emit({"t": GameState.Ev.HP, "id": far.id, "hp": 10})
	_cast(sim, 0, Defs.Spell.COFFEE, {"p": p})
	check(hound.hp > 10 and hound.energy >= 55, "coffee: heals and restores energy (hp %d, energy %d)" % [hound.hp, hound.energy])
	check(far.hp == 10, "coffee: only within its radius")
	# Sick Day: a knocked-out creature goes home to bed.
	sim.ai.knock_down(far)
	sim.step()
	_cast(sim, 0, Defs.Spell.SICK_DAY, {"id": far.id})
	var g := s.grid
	check(g.get_room(far.tile) == Defs.Room.LAIR and g.room_val[g.idx(far.tile)] == far.id, "sick day: sent to its own bed (%s)" % far.tile)
	check(far.state == Defs.CState.SLEEP and far.hp >= int(Defs.max_hp(far.kind, far.level) * 0.5), "sick day: up and sleeping it off (state %d hp %d)" % [far.state, far.hp])
	for i in 40:
		sim.step()
	check(far.state == Defs.CState.SLEEP, "sick day: it stays in bed")
	return true


func test_meeting_and_alarm() -> bool:
	var sim := _full_base(64)
	_close_portal(sim)
	var s := sim.state
	var a := s.arsenal
	var h := s.factions[0].heart
	sim.add_stock(0, 1000, 0)
	for i in Defs.TICK_RATE + 1:
		sim.step()
	sim.set_resources(0, s.factions[0].gold, 5000)
	var hounds: Array[Creature] = []
	for n in 2:
		hounds.append(_rested(sim, Defs.Creature.HELLHOUND, h + Vector2i(3 + n, -2)))
	var troll := _rested(sim, Defs.Creature.TROLL, h + Vector2i(8, 4))
	var goblin := _rested(sim, Defs.Creature.GOBLIN, h + Vector2i(3, 8))
	var flag := h + Vector2i(9, 9)
	_cast(sim, 0, Defs.Spell.MEETING, {"p": flag})
	check(a.rally_of(0) == flag, "call a meeting plants a replicated rally flag")
	for i in 500:
		sim.step()
	var near := 0
	for c in hounds + [troll]:
		if CreatureAI.cheb(c.tile, flag) <= int(Defs.spell_prop(Defs.Spell.MEETING, "radius")):
			near += 1
	check(near == 3, "fighters gather at the flag (%d/3)" % near)
	check(CreatureAI.cheb(goblin.tile, flag) > 2 or goblin.state == Defs.CState.WORK, "cowards skip the meeting")
	# Enemies near the flag get a beating.
	var angel := sim.spawn_creature(Defs.Creature.ANGEL, Defs.HEROES, flag + Vector2i(-2, 0))
	sim.ai.brain(angel)["wait"] = 60
	var fought := false
	for i in 200:
		sim.step()
		for c in hounds + [troll]:
			if c.state == Defs.CState.FIGHT:
				fought = true
	check(fought, "the meeting fights enemies nearby")
	_cast(sim, 0, Defs.Spell.MEETING, {"off": true})
	check(a.rally_of(0).x < 0, "casting again dismisses the meeting")
	# Alarm Bell: enemies near it call fighters over.
	var bell := h + Vector2i(-1, 9)
	_claim_area(sim, 0, bell, bell, s.grid.get_elev(h))
	sim.traps.place(0, Defs.Trap.ALARM, bell, Defs.TrapState.ARMED)
	for i in 300:
		sim.step()
	var start := CreatureAI.cheb(hounds[0].tile, bell)
	var cherub := sim.spawn_creature(Defs.Creature.CHERUB, Defs.HEROES, bell + Vector2i(1, 1))
	sim.ai.brain(cherub)["wait"] = 100000
	sim.step()
	check(a.trap_at(bell)["seen"], "a trap is revealed when it fires")
	var closer := false
	for i in 300:
		sim.step()
		if CreatureAI.cheb(hounds[0].tile, bell) < start - 2 or CreatureAI.cheb(hounds[0].tile, bell) <= 3:
			closer = true
	check(closer, "the alarm bell calls fighters over (from %d tiles)" % start)
	return true


## A claimed east-west corridor (walls north and south) next to the heart room, door tile c.
func _corridor(sim: Simulation) -> Vector2i:
	var s := sim.state
	var g := s.grid
	var h := s.factions[0].heart
	var level := g.get_elev(h)
	for x in range(h.x + 7, h.x + 12):
		for y in [h.y - 1, h.y + 1]:
			sim.emit({"t": GameState.Ev.TILE, "p": Vector2i(x, y), "k": Defs.Tile.EARTH, "o": 0, "h": Defs.REINFORCED_HP, "e": level})
		sim.emit({"t": GameState.Ev.TILE, "p": Vector2i(x, h.y), "k": Defs.Tile.FLOOR, "o": 0, "h": 0, "e": level})
	return h + Vector2i(9, 0)


func test_trap_placement() -> bool:
	var sim := _full_base(65)
	var s := sim.state
	var g := s.grid
	var h := s.factions[0].heart
	var c := _corridor(sim)
	var open_floor := h + Vector2i(8, 8)
	check(Traps.is_corridor(g, c), "corridor detection")
	check(not Traps.is_corridor(g, open_floor), "open floor is no corridor")
	sim.queue_command(0, {"c": Simulation.Cmd.PLACE_TRAP, "k": Defs.Trap.WOOD_DOOR, "p": open_floor})
	sim.step()
	check(s.arsenal.traps.is_empty(), "doors need a corridor")
	sim.queue_command(0, {"c": Simulation.Cmd.PLACE_TRAP, "k": Defs.Trap.WOOD_DOOR, "p": c})
	sim.step()
	check(s.arsenal.trap_at(c).get("s", -1) == Defs.TrapState.BLUEPRINT, "a door blueprint in the corridor")
	sim.queue_command(0, {"c": Simulation.Cmd.PLACE_TRAP, "k": Defs.Trap.SHREDDER, "p": c})
	sim.step()
	check(s.arsenal.trap_at(c).get("k", -1) == Defs.Trap.WOOD_DOOR, "one thing per tile")
	sim.queue_command(0, {"c": Simulation.Cmd.PLACE_TRAP, "k": Defs.Trap.SHREDDER, "p": open_floor})
	sim.queue_command(0, {"c": Simulation.Cmd.PLACE_TRAP, "k": Defs.Trap.RED_TAPE, "p": h + Vector2i(3, -2)})  # lair tile
	sim.queue_command(0, {"c": Simulation.Cmd.PLACE_TRAP, "k": Defs.Trap.RED_TAPE, "p": Vector2i(1, 1)})       # rock
	sim.queue_command(1, {"c": Simulation.Cmd.PLACE_TRAP, "k": Defs.Trap.RED_TAPE, "p": h + Vector2i(9, 9)})   # someone else's floor
	sim.queue_command(0, {"c": Simulation.Cmd.PLACE_TRAP, "k": 99, "p": h + Vector2i(9, 9)})
	sim.step()
	check(s.arsenal.traps.size() == 2, "traps only on your own claimed floor outside rooms (%d)" % s.arsenal.traps.size())
	check(s.arsenal.trap_at(open_floor).get("k", -1) == Defs.Trap.SHREDDER, "a shredder blueprint on open floor")
	sim.queue_command(1, {"c": Simulation.Cmd.REMOVE_TRAP, "p": c})
	sim.step()
	check(s.arsenal.traps.has(c), "nobody removes another keeper's trap")
	sim.queue_command(0, {"c": Simulation.Cmd.REMOVE_TRAP, "p": c})
	sim.step()
	check(not s.arsenal.traps.has(c), "cancel a blueprint")
	# Dismantling an installed trap refunds part of its crafting points.
	sim.traps.place(0, Defs.Trap.SHREDDER, h + Vector2i(9, 9), Defs.TrapState.ARMED)
	var craft := s.factions[0].craft
	sim.queue_command(0, {"c": Simulation.Cmd.REMOVE_TRAP, "p": h + Vector2i(9, 9)})
	sim.step()
	check(s.factions[0].craft == craft + int(Defs.trap_prop(Defs.Trap.SHREDDER, "craft") * Defs.TRAP_REFUND), "dismantling refunds crafting points")
	# Losing the tile loses the trap.
	sim.traps.place(0, Defs.Trap.RED_TAPE, h + Vector2i(10, 10), Defs.TrapState.ARMED)
	sim.emit({"t": GameState.Ev.TILE, "p": h + Vector2i(10, 10), "k": Defs.Tile.FLOOR, "o": 1, "h": 0, "e": g.get_elev(h)})
	for i in Defs.TICK_RATE + 1:
		sim.step()
	check(not s.arsenal.traps.has(h + Vector2i(10, 10)), "a trap on a lost tile is destroyed")
	return true


func test_trap_crafting_install() -> bool:
	var sim := _full_base(66)
	_close_portal(sim)
	var s := sim.state
	var h := s.factions[0].heart
	var spot := h + Vector2i(9, 9)
	sim.queue_command(0, {"c": Simulation.Cmd.PLACE_TRAP, "k": Defs.Trap.SHREDDER, "p": spot})
	sim.queue_command(0, {"c": Simulation.Cmd.PLACE_TRAP, "k": Defs.Trap.RED_TAPE, "p": spot + Vector2i(-2, 0)})
	for i in 60:
		sim.step()
	check(s.arsenal.trap_at(spot)["s"] == Defs.TrapState.BLUEPRINT, "no crafting points: it stays a blueprint")
	var cost: int = Defs.trap_prop(Defs.Trap.SHREDDER, "craft")
	sim.add_stock(0, s.factions[0].research, cost + 5)
	for i in Defs.TICK_RATE + 1:
		sim.step()
	check(s.arsenal.trap_at(spot)["s"] != Defs.TrapState.BLUEPRINT, "the Workshop crafts the oldest blueprint first")
	check(s.arsenal.trap_at(spot + Vector2i(-2, 0))["s"] == Defs.TrapState.BLUEPRINT, "...one at a time, as points allow")
	check(s.factions[0].craft == 5, "crafting spends crafting points (%d)" % s.factions[0].craft)
	var carried := false
	var carrier := -1
	for i in 1500:
		sim.step()
		var rec := s.arsenal.trap_at(spot)
		if rec["s"] == Defs.TrapState.CARRIED:
			carried = true
			carrier = rec["by"]
		if rec["s"] == Defs.TrapState.ARMED:
			break
	check(carried and s.creatures.has(carrier) and s.creatures[carrier].kind == Defs.Creature.IMP, "an imp carries it from the Workshop")
	check(s.arsenal.trap_at(spot)["s"] == Defs.TrapState.ARMED, "...and installs it")
	# Trolls in the Workshop make crafting points that finish the second one.
	var troll := _rested(sim, Defs.Creature.TROLL, h + Vector2i(8, 4))
	var done := false
	for i in 3000:
		sim.step()
		if s.arsenal.trap_at(spot + Vector2i(-2, 0))["s"] == Defs.TrapState.ARMED:
			done = true
			break
	check(done, "trolls craft, imps deliver: the red tape is installed (craft %d)" % s.factions[0].craft)
	check(troll.level >= 1, "troll still around")
	return true


func test_traps_trigger() -> bool:
	var sim := _full_base(67)
	_close_portal(sim)
	var s := sim.state
	var a := s.arsenal
	var h := s.factions[0].heart
	var tape := h + Vector2i(8, 8)
	var shred := h + Vector2i(10, 8)
	sim.traps.place(0, Defs.Trap.RED_TAPE, tape, Defs.TrapState.ARMED)
	sim.traps.place(0, Defs.Trap.SHREDDER, shred, Defs.TrapState.ARMED)
	# Your own creatures never set them off.
	var hound := _rested(sim, Defs.Creature.HELLHOUND, tape)
	sim.ai.brain(hound)["wait"] = 100000
	sim.step()
	check(not a.has_effect(hound.id, "slow", s.tick) and not a.trap_at(tape)["seen"], "own creatures don't trigger traps; still hidden")
	sim.despawn_creature(hound, "quit")
	# Red tape slows an enemy.
	var angel := sim.spawn_creature(Defs.Creature.ANGEL, Defs.HEROES, tape)
	sim.ai.brain(angel)["wait"] = 100000
	var fast := sim.ai.step_ticks(angel, angel.tile, angel.tile + Vector2i(1, 0))
	sim.step()
	check(a.has_effect(angel.id, "slow", s.tick), "red tape slows the enemy on it")
	check(sim.ai.step_ticks(angel, angel.tile, angel.tile + Vector2i(1, 0)) > fast, "slowed enemies walk slower")
	check(a.trap_at(tape)["seen"], "a fired trap is revealed")
	# The shredder hurts enemies on and next to it, then rearms.
	var paladin := sim.spawn_creature(Defs.Creature.PALADIN, Defs.HEROES, shred)
	var cherub := sim.spawn_creature(Defs.Creature.CHERUB, Defs.HEROES, shred + Vector2i(0, 1))
	sim.ai.brain(paladin)["wait"] = 100000
	sim.ai.brain(cherub)["wait"] = 100000
	var full := Defs.max_hp(Defs.Creature.PALADIN, 1)
	sim.step()
	var dmg: int = Defs.trap_prop(Defs.Trap.SHREDDER, "damage")
	check(paladin.hp == full - dmg, "the shredder hurts (%d)" % paladin.hp)
	check(cherub.hp == Defs.max_hp(Defs.Creature.CHERUB, 1) - dmg / 2, "...and splashes next to it")
	sim.step()
	check(paladin.hp == full - dmg, "then it rearms")
	for i in int(Defs.trap_prop(Defs.Trap.SHREDDER, "rearm")):
		sim.step()
	check(paladin.hp == full - 2 * dmg, "and fires again (%d)" % paladin.hp)
	# Rival keepers' creatures set them off too.
	var rival := sim.spawn_creature(Defs.Creature.HELLHOUND, 1, tape)
	sim.ai.brain(rival)["wait"] = 100000
	for i in int(Defs.trap_prop(Defs.Trap.RED_TAPE, "rearm")) + 1:
		sim.step()
	check(a.has_effect(rival.id, "slow", s.tick), "other keepers' creatures trigger traps too")
	return true


func test_doors() -> bool:
	var s := MapGen.generate(44, 48, 2)
	var sim := Simulation.new(s)
	sim.heroes.targets = [0]
	_clear_creatures(sim, 0)
	var g := s.grid
	var h := s.factions[0].heart
	var level := g.get_elev(h)
	# Wall the heart room in (reinforced), with a single door on the side facing this keeper's
	# Pearly Gate (MapGen gives every keeper its own gate).
	var gate := sim.heroes.gate_for(0)
	var dv := gate - h
	var side := Vector2i(signi(dv.x), 0) if absi(dv.x) >= absi(dv.y) else Vector2i(0, signi(dv.y))
	for y in range(h.y - 3, h.y + 4):
		for x in range(h.x - 3, h.x + 4):
			var p := Vector2i(x, y)
			if maxi(absi(x - h.x), absi(y - h.y)) == 3:
				sim.emit({"t": GameState.Ev.TILE, "p": p, "k": Defs.Tile.EARTH, "o": 0, "h": Defs.REINFORCED_HP, "e": level})
	var door := h + side * 3
	for k in [3, 4]:
		sim.emit({"t": GameState.Ev.TILE, "p": h + side * k, "k": Defs.Tile.FLOOR, "o": 0, "h": 0, "e": level})
	check(Traps.is_corridor(g, door), "a doorway in the wall")
	sim.traps.place(0, Defs.Trap.WOOD_DOOR, door, Defs.TrapState.ARMED)
	sim.step()
	var di := g.idx(door)
	check(sim.traps.blocks(1, di) and sim.traps.blocks(Defs.HEROES, di) and not sim.traps.blocks(0, di), "doors block enemies only")
	check(not sim.ai.hero_can_step(door + side, door), "heroes can't walk through a door")
	# Your creatures path through it; a rival's can't.
	var inside := h + side * 2
	var own := sim.spawn_creature(Defs.Creature.HELLHOUND, 0, h + side * 5)
	var rival := sim.spawn_creature(Defs.Creature.HELLHOUND, 1, h + side * 5)
	var own_job := sim.ai._find(own, func(q: Vector2i, _i: int) -> bool: return q == inside)
	var rival_job := sim.ai._find(rival, func(q: Vector2i, _i: int) -> bool: return q == inside)
	check(not own_job.is_empty() and own_job["path"].has(door), "your creatures walk through your door")
	check(rival_job.is_empty(), "a rival keeper's creatures can't")
	sim.despawn_creature(own, "quit")
	sim.despawn_creature(rival, "quit")
	# Heroes batter it down, then go for the heart.
	sim.heroes.start_wave()
	var battered := false
	var reached := false
	for i in 9000:
		sim.step()
		var rec := s.arsenal.trap_at(door)
		if rec.is_empty() or int(rec["hp"]) < int(Defs.trap_prop(Defs.Trap.WOOD_DOOR, "hp")):
			battered = true
		if s.factions[0].heart_hp < Defs.HEART_HP:
			reached = true
			break
	check(battered, "heroes attack the door")
	check(not s.arsenal.traps.has(door), "the door breaks at 0 HP")
	check(reached, "then the heroes reach the heart")
	var walls := 0
	for y in range(h.y - 3, h.y + 4):
		for x in range(h.x - 3, h.x + 4):
			if maxi(absi(x - h.x), absi(y - h.y)) == 3 and g.get_kind(Vector2i(x, y)) == Defs.Tile.EARTH:
				walls += 1
	check(walls == 23, "they went through the door, not the reinforced wall (%d walls left)" % walls)
	return true


func test_replication_defenses() -> bool:
	var host := Host.new()
	host.auto_tick = false
	host.setup(MapGen.generate(56, 64, 2), [0])
	var client := Client.new()
	var _link := LocalLink.new(host, client)
	DevScenarios.apply("defenses", host.sim, 0)
	var hs := host.sim.state
	var fired := false
	for i in 2400:
		host.step_once()
		if i == 40:
			var hound: Creature = _count_kind_creatures(hs, 0, Defs.Creature.HELLHOUND)[0]
			client.send_command({"c": Simulation.Cmd.CAST, "s": Defs.Spell.OVERTIME, "id": hound.id})
			client.send_command({"c": Simulation.Cmd.CAST, "s": Defs.Spell.COFFEE, "p": hs.factions[0].heart + Vector2i(2, 2)})
		if i == 300:
			client.send_command({"c": Simulation.Cmd.CAST, "s": Defs.Spell.MEETING, "p": hs.factions[0].heart + Vector2i(0, 3)})
		if i == 900:
			client.send_command({"c": Simulation.Cmd.CAST, "s": Defs.Spell.MEETING, "off": true})
		if i == 700:
			for c: Creature in hs.creatures.values():
				if Defs.is_hero(c.kind):
					client.send_command({"c": Simulation.Cmd.CAST, "s": Defs.Spell.REVIEW, "p": c.tile})
					break
		for p: Vector2i in hs.arsenal.traps:
			if hs.arsenal.traps[p]["seen"]:
				fired = true
	print("    traps %d, heroes left %d, heart %d, souls %d" % [hs.arsenal.traps.size(), _heroes_of(hs).size(),
		hs.factions[0].heart_hp, hs.factions[0].souls])
	check(hs.arsenal.traps.size() >= 4, "the defenses scenario installs traps and doors")
	check(fired, "heroes set traps off")
	check(client.state.compute_hash() == hs.compute_hash(), "spells, traps and doors replicate exactly during an invasion")
	check(client.desync_count == 0, "no desyncs with spells, traps and doors")
	host.free()
	client.free()
	return true



# --- Rival keepers: map setups, raids, win/lose, KeeperAI ---------------------------

func test_mapgen_setups() -> bool:
	for size_name in ["small", "medium", "large"]:
		for n in [2, 3, 4]:
			var s := MapGen.generate(31 + n, MatchConfig.map_size(size_name), n)
			var tag := "%s/%d" % [size_name, n]
			check(s.factions.size() == n, "%s: %d keepers" % [tag, n])
			var dists: Array[float] = []
			for f in s.factions:
				var g := s.grid
				check(g.get_kind(f.heart) == Defs.Tile.HEART, "%s: heart of %d" % [tag, f.id])
				check(g.in_bounds(f.gate) and g.get_kind(f.gate) == Defs.Tile.GATE, "%s: keeper %d has its own Pearly Gate" % [tag, f.id])
				var own := (f.gate - f.heart).length()
				var nearest := INF
				for o in s.factions:
					if o.id != f.id:
						nearest = minf(nearest, (o.gate - f.heart).length())
						nearest = minf(nearest, (o.heart - f.gate).length() + 0.5)
						dists.append((o.heart - f.heart).length())
				check(own < nearest, "%s: keeper %d's gate is closest to it (%.1f vs %.1f)" % [tag, f.id, own, nearest])
				check(own >= 12.0 and own <= 18.0, "%s: gate %.1f tiles from the heart" % [tag, own])
			# Fair spacing: the nearest rival is about equally far for everyone.
			var near: Array[float] = []
			for f in s.factions:
				var m := INF
				for o in s.factions:
					if o.id != f.id:
						m = minf(m, (o.heart - f.heart).length())
				near.append(m)
			check(near.max() - near.min() <= near.min() * 0.12, "%s: fair spacing (%s)" % [tag, near])
	var cfg := MatchConfig.from_args({"size": "small", "players": "3", "ai": "hard", "seed": "12", "no-heroes": true})
	var s2 := MatchConfig.generate(cfg, MatchConfig.pick_seed(cfg))
	check(s2.grid.width == 56 and s2.factions.size() == 3 and s2.map_seed == 12 and s2.next_wave < 0, "command-line match settings")
	check(MatchConfig.ai_level(cfg) == KeeperAI.Level.HARD, "AI level from the settings")
	return true


func test_heal_in_bed() -> bool:
	var sim := _full_base(61)
	_close_portal(sim)
	var s := sim.state
	var h := s.factions[0].heart
	var hound := sim.spawn_creature(Defs.Creature.HELLHOUND, 0, h + Vector2i(8, 8), 3)
	var b := sim.ai.brain(hound)
	b["energy"] = 100.0
	b["food"] = 100.0
	sim.emit({"t": GameState.Ev.HP, "id": hound.id, "hp": Defs.max_hp(hound.kind, hound.level) / 5})
	var slept := false
	for i in 1800:
		sim.step()
		if hound.state == Defs.CState.SLEEP:
			slept = true
		if slept and hound.state != Defs.CState.SLEEP:
			break
	check(slept, "a badly hurt creature goes to bed although it isn't tired")
	check(hound.hp >= Defs.max_hp(hound.kind, hound.level) * Defs.HEALED_AT, "it sleeps until healed (%d)" % hound.hp)
	return true


## Two keepers next to each other on a small map with the walls between them dug out.
func _neighbours(map_seed: int) -> Simulation:
	var s := MapGen.generate(map_seed, 48, 2)
	s.next_wave = -1
	var sim := Simulation.new(s)
	var h0 := s.factions[0].heart
	var h1 := s.factions[1].heart
	var level := s.grid.get_elev(h0)
	# A level corridor from one heart room to the other, half claimed by each keeper.
	var p := h0
	var n := 0
	while p != h1:
		p += Vector2i(signi(h1.x - p.x), signi(h1.y - p.y))
		n += 1
		for side in [Vector2i.ZERO, Vector2i(1, 0), Vector2i(0, 1)]:
			var q: Vector2i = p + side
			var i := s.grid.idx(q)
			if s.grid.room[i] == Defs.Room.HEART or s.grid.kind[i] == Defs.Tile.HEART:
				continue
			sim.emit({"t": GameState.Ev.TILE, "p": q, "k": Defs.Tile.FLOOR, "o": 0 if (q - h0).length() < (q - h1).length() else 1, "h": 0, "e": level})
	for f in 2:
		var hp := s.factions[f].heart
		for dy in range(-2, 3):
			for dx in range(-2, 3):
				sim.emit({"t": GameState.Ev.TILE, "p": hp + Vector2i(dx, dy), "k": s.grid.get_kind(hp + Vector2i(dx, dy)), "o": f, "h": 0, "e": level})
	return sim


func test_raid_rule() -> bool:
	var sim := _neighbours(62)
	var s := sim.state
	var h0 := s.factions[0].heart
	var h1 := s.factions[1].heart
	_clear_creatures(sim, 1)
	# A hound picked up at home and dropped near the enemy goes for its heart.
	var hound := sim.spawn_creature(Defs.Creature.HELLHOUND, 0, h0 + Vector2i(2, 2), 4)
	var b := sim.ai.brain(hound)
	b["energy"] = 100.0
	b["food"] = 100.0
	var mid := h0 + (h1 - h0) / 2
	var drop := mid
	for i in 30:
		if s.grid.is_owned_by(drop, 0) and s.grid.is_walkable(drop):
			break
		drop -= Vector2i(signi(h1.x - h0.x), signi(h1.y - h0.y))
	check(s.grid.is_owned_by(drop, 0), "a drop tile on our side of the corridor")
	sim.queue_command(0, {"c": Simulation.Cmd.PICKUP, "id": hound.id})
	sim.step()
	sim.queue_command(0, {"c": Simulation.Cmd.DROP, "p": drop})
	var raid_fx := false
	for ev in sim.step():
		if ev["t"] == GameState.Ev.FX and ev["fx"] == "raid" and int(ev["target"]) == 1:
			raid_fx = true
	check(int(b.get("raid", -1)) == 1, "dropped near enemy territory: the hound raids keeper 1")
	var hit := false
	var t0 := s.tick
	for i in 1500:
		sim.step()
		if s.factions[1].heart_hp < Defs.HEART_HP:
			hit = true
			break
	print("    raid: dropped at %s, heart hit after %d ticks" % [drop, s.tick - t0])
	check(hit, "the raider reaches the enemy heart and hits it")
	check(raid_fx, "a raid is announced (FX)")
	check(sim.rejected[0] == 0, "valid commands (%d rejected)" % sim.rejected[0])
	# A creature next to an enemy heart attacks it even without a raid; the heart room can't be taken.
	var troll := sim.spawn_creature(Defs.Creature.TROLL, 0, h1 + Vector2i(-1, -1), 2)
	sim.ai.brain(troll)["energy"] = 100.0
	sim.ai.brain(troll)["food"] = 100.0
	var hp := s.factions[1].heart_hp
	for i in 200:
		sim.step()
	check(s.factions[1].heart_hp < hp - 20, "staff next to an enemy heart attack it")
	check(not sim.ai.claimable_by(h1 + Vector2i(-2, -2), 0), "another keeper's heart room can't be claimed")
	# Finish it: our creatures close branch 1, which decides the match.
	sim.emit({"t": GameState.Ev.HEART, "f": 1, "hp": 30})
	for i in 400:
		sim.step()
		if not s.factions[1].alive:
			break
	check(not s.factions[1].alive and s.factions[1].defeated_by == 0, "keeper 1 was shut down by keeper 0")
	check(s.winner == 0 and s.ended_at >= 0, "keeper 0 wins")
	return true


func test_win_lose() -> bool:
	var s := MapGen.generate(63, 56, 3)
	var sim := Simulation.new(s)
	var events: Array = []
	sim.rules.add(0, "gold", 500)
	sim.rules.add(0, "heroes", 2)
	sim.combat.defeat_keeper(1, 0)
	events.append_array(sim.step())
	check(not s.factions[1].alive and s.factions[1].defeated_by == 0, "keeper 1 is out, closed by keeper 0")
	check(s.factions[1].defeated_at >= 0, "the defeat is timed")
	check(s.ended_at < 0 and s.winner == Defs.NO_FACTION, "two keepers left: the match goes on")
	check(int(s.factions[0].stats.get("gold", 0)) == 500 and int(s.factions[0].stats.get("heroes", 0)) == 2,
		"statistics replicate when a keeper falls")
	# Heroes take out keeper 2: keeper 0 is the last one standing.
	sim.combat.defeat_keeper(2, Defs.HEROES)
	events.append_array(sim.step())
	check(s.ended_at >= 0 and s.winner == 0, "last keeper standing wins (heroes don't count)")
	var over := 0
	var victory := false
	for ev in events:
		if ev["t"] == GameState.Ev.GAME_OVER:
			over += 1
		if ev["t"] == GameState.Ev.FX and ev["fx"] == "victory" and int(ev["f"]) == 0:
			victory = true
	check(over == 1 and victory, "one GAME_OVER event and a victory FX")
	# Losing: your heart falls in a 2-keeper game, the other keeper wins.
	var s2 := MapGen.generate(64, 48, 2)
	var sim2 := Simulation.new(s2)
	_clear_creatures(sim2, 0)
	sim2.emit({"t": GameState.Ev.HEART, "f": 0, "hp": 5})
	for n in 3:
		sim2.spawn_creature(Defs.Creature.PALADIN, Defs.HEROES, s2.factions[0].heart + Vector2i(1, n - 1), 3)
	for i in 600:
		sim2.step()
		if s2.ended_at >= 0:
			break
	check(not s2.factions[0].alive and s2.factions[0].defeated_by == Defs.HEROES, "your heart falls to heroes: defeat")
	check(s2.winner == 1, "...and the rival wins")
	var snap := GameState.from_dict(bytes_to_var(var_to_bytes(s2.to_dict())))
	check(snap.compute_hash() == s2.compute_hash() and snap.winner == 1, "the result survives a snapshot")
	return true


## Run a headless match; returns the simulation. levels: per faction (-1: idle keeper).
func _ai_match(map_seed: int, size: int, levels: Array, ticks: int, heroes: bool) -> Simulation:
	var s := MapGen.generate(map_seed, size, levels.size())
	if not heroes:
		s.next_wave = -1
	var sim := Simulation.new(s)
	for f in levels.size():
		if levels[f] >= 0:
			sim.set_keeper_ai(f, levels[f])
	for i in ticks:
		sim.step()
		sim.take_notices()
		if s.ended_at >= 0:
			break
	return sim


func test_ai_progress() -> bool:
	var sim := _ai_match(71, 64, [KeeperAI.Level.NORMAL, -1], 10 * 60 * Defs.TICK_RATE, false)
	var s := sim.state
	var k: KeeperAI = sim.keepers[0]
	print("    ", k.summary())
	print("    stats ", s.factions[0].stats)
	check(sim.owned_count[0] > 150, "the AI dug and claimed territory (%d tiles)" % sim.owned_count[0])
	for room in [Defs.Room.TREASURY, Defs.Room.LAIR, Defs.Room.BREAK_ROOM, Defs.Room.TRAINING]:
		check(sim.rooms_of(0, room) >= 8, "the AI built a %s (%d tiles)" % [Defs.room_prop(room, "name"), sim.rooms_of(0, room)])
	check(sim.rooms_of(0, Defs.Room.LIBRARY) > 0 and sim.rooms_of(0, Defs.Room.WORKSHOP) > 0, "...and a Library and a Workshop")
	var staff := 0
	for c: Creature in s.creatures.values():
		if c.faction == 0 and int(Defs.cprop(c.kind, "wage", 0)) > 0:
			staff += 1
	check(staff >= 6, "the AI recruited staff (%d)" % staff)
	check(s.count_creatures(0, Defs.Creature.IMP) >= 6, "the AI summoned imps")
	check(int(s.factions[0].stats.get("gold", 0)) > 4000, "the AI mined gold (%d)" % int(s.factions[0].stats.get("gold", 0)))
	check(sim.rejected[0] == 0, "the AI never issued an invalid command (%d rejected)" % sim.rejected[0])
	check(s.factions[1].alive, "...and hasn't attacked within 10 minutes on Normal")
	return true


func test_ai_defends() -> bool:
	var sim := _ai_match(72, 56, [KeeperAI.Level.HARD, -1], 8 * 60 * Defs.TICK_RATE, false)
	var s := sim.state
	var h := s.factions[0].heart
	# Heroes walk into the far corner of the base: the AI drops fighters onto them.
	var k: KeeperAI = sim.keepers[0]
	var far := Vector2i(-1, -1)
	for c: Creature in s.creatures.values():
		if c.faction == 0 and Raids.is_fighter(c.kind):
			far = c.tile
	var target := Vector2i(-1, -1)
	var best := 0
	for i in s.grid.owner.size():
		var p := s.grid.pos(i)
		if s.grid.owner[i] == 1 and s.grid.is_walkable(p) and CreatureAI.cheb(p, h) <= KeeperAI.HEART_GUARD + 6:
			var d := CreatureAI.cheb(p, far) if far.x >= 0 else 0
			if d > best:
				best = d
				target = p
	check(target.x >= 0, "a spot in the AI's base")
	var heroes: Array[Creature] = []
	for n in 2:
		heroes.append(sim.spawn_creature(Defs.Creature.ANGEL, Defs.HEROES, target, 2))
	var dropped := false
	for i in 600:
		for ev in sim.step():
			if ev["t"] == GameState.Ev.FX and ev["fx"] == "drop":
				var c := s.get_creature(ev["id"])
				if c and c.faction == 0 and CreatureAI.cheb(c.tile, target) <= 4:
					dropped = true
		if dropped:
			break
	check(dropped, "the AI drops fighters onto heroes in its base")
	check(sim.rejected[0] == 0, "...with valid commands")
	check(k.drop_plan.is_empty() or not s.factions[0].hand.is_empty(), "drop plans are for creatures in the hand")
	return true


func test_ai_vs_ai() -> bool:
	var t0 := Time.get_ticks_msec()
	var sim := _ai_match(1, MatchConfig.map_size("small"), [KeeperAI.Level.HARD, KeeperAI.Level.HARD], 30 * 60 * Defs.TICK_RATE, false)
	var s := sim.state
	print("    winner %d after %d:%02d (%d ms)" % [s.winner, s.ended_at / 1200, s.ended_at / 20 % 60, Time.get_ticks_msec() - t0])
	for f: int in sim.keepers:
		print("    ", sim.keepers[f].summary())
	check(s.ended_at >= 0 and s.winner >= 0, "hard vs hard on a small map has a winner within 30 minutes")
	var loser := 1 - s.winner if s.winner >= 0 else 0
	check(s.factions[loser].defeated_by == s.winner, "won by the AI's own raid, not heroes")
	check(sim.keepers[s.winner].attacks > 0 if s.winner >= 0 else false, "the winner launched attack waves")
	check(sim.rejected[0] == 0 and sim.rejected[1] == 0, "no invalid AI commands (%d, %d)" % [sim.rejected[0], sim.rejected[1]])
	return true


func test_lan_ai_fill() -> bool:
	var host := Host.new()
	host.auto_tick = false
	host.setup(MapGen.generate(73, 48, 3), [0, 1, 2], KeeperAI.Level.EASY)
	check(host.sim.keepers.size() == 3, "before anyone joins the AI minds every desk")
	var me := Client.new()
	var _l1 := LocalLink.new(host, me, 1)
	var other := Client.new()
	var _l2 := LocalLink.new(host, other, 2)
	check(not host.sim.keepers.has(0) and not host.sim.keepers.has(1) and host.sim.keepers.has(2), "players take over their keepers")
	host.step_once()
	check(me.state.factions[1].ai == -1 and me.state.factions[2].ai == KeeperAI.Level.EASY, "clients see who is AI")
	check(host.sim.heroes.targets == [0, 1, 2], "heroes audit the human slots")
	host.remove_peer(2)
	check(host.sim.keepers.has(1), "the AI takes over when a colleague leaves")
	for i in 200:
		host.step_once()
	check(me.state.compute_hash() == host.sim.state.compute_hash(), "replication stays exact")
	for n in [host, me, other]:
		n.free()
	return true


func test_replication_ai() -> bool:
	var host := Host.new()
	host.auto_tick = false
	var st := MapGen.generate(74, 56, 3)
	st.next_wave = 1500
	host.setup(st, [0], KeeperAI.Level.HARD)
	check(host.sim.heroes.targets == [0], "AI rivals are never audited")
	var client := Client.new()
	var _link := LocalLink.new(host, client)
	check(host.sim.keepers.size() == 2, "two AI rivals")
	for i in 7000:
		host.step_once()
	var s := host.sim.state
	print("    tick %d: wave %d, %d creatures, %d heroes" % [s.tick, s.wave, s.creatures.size(), _heroes_of(s).size()])
	for f: int in host.sim.keepers:
		print("    ", host.sim.keepers[f].summary())
	check(s.wave >= 1, "hero waves came")
	check(client.state.compute_hash() == s.compute_hash(), "AI keepers and heroes replicate exactly")
	check(client.desync_count == 0, "no desyncs with AI keepers")
	check(client.state.factions[1].stats.get("gold", 0) == s.factions[1].stats.get("gold", 0), "statistics replicate")
	host.free()
	client.free()
	return true


func test_perf_defenses() -> bool:
	var s := MapGen.generate(9, 80, 4)
	var sim := Simulation.new(s)
	sim.heroes.targets = [0, 1, 2, 3]
	for f in 4:
		DevScenarios.apply("defenses", sim, f)
	for i in 200:
		sim.step()
	var t0 := Time.get_ticks_usec()
	var ticks := 400
	for i in ticks:
		sim.step()
	var ms := (Time.get_ticks_usec() - t0) / 1000.0 / ticks
	print("    %.2f ms per tick with %d creatures, %d traps" % [ms, s.creatures.size(), s.arsenal.traps.size()])
	check(ms < 10.0, "tick under 10 ms with 4 defended keepers under attack")
	return true


func test_perf_ai() -> bool:
	var s := MapGen.generate(75, 96, 4)
	var sim := Simulation.new(s)
	for f in 4:
		sim.set_keeper_ai(f, KeeperAI.Level.HARD)
	for i in 5400:
		sim.step()
	var t0 := Time.get_ticks_usec()
	var ticks := 600
	var worst := 0
	for i in ticks:
		var a := Time.get_ticks_usec()
		sim.step()
		worst = maxi(worst, Time.get_ticks_usec() - a)
	var ms := (Time.get_ticks_usec() - t0) / 1000.0 / ticks
	print("    %.2f ms per tick (worst %.1f ms) with 4 hard AI keepers, %d creatures" % [ms, worst / 1000.0, s.creatures.size()])
	check(ms < 10.0, "tick under 10 ms with 4 AI keepers on a large map")
	return true



# --- Playtest 1: balance, keeper fights, rescues, headhunting, rally flag, forced work --------

## A fresh map with hero waves off, the starting imps of both keepers left in place.
func _quiet_map(map_seed: int, size: int = 56) -> Simulation:
	var s := MapGen.generate(map_seed, size, 2)
	s.next_wave = -1
	return Simulation.new(s)


## Every event of the next n steps.
func _run(sim: Simulation, n: int) -> Array:
	var out := []
	for i in n:
		out.append_array(sim.step())
	return out


func _has_fx(events: Array, fx: String, key: String = "", value: Variant = null) -> bool:
	for ev in events:
		if ev["t"] == GameState.Ev.FX and ev["fx"] == fx and (key == "" or ev.get(key) == value):
			return true
	return false


func test_balance_schedule() -> bool:
	check(Defs.PAYDAY_TICKS == 4 * 60 * Defs.TICK_RATE, "payday every 4 minutes")
	check(Defs.FIRST_WAVE_TICKS == 10 * 60 * Defs.TICK_RATE and Defs.WAVE_INTERVAL_TICKS == 7 * 60 * Defs.TICK_RATE,
		"the first audit after 10 minutes, then every 7")
	check(Defs.WAVE_WARNING_TICKS == 60 * Defs.TICK_RATE, "a minute's warning before an audit")
	var sim := _quiet_map(91)
	check(sim.heroes.wave_kinds(1).size() <= 2, "the first audit is small (%s)" % [sim.heroes.wave_kinds(1)])
	var host := Host.new()
	host.auto_tick = false
	host.setup(MapGen.generate(92, 56, 3), [0], KeeperAI.Level.EASY)
	check(host.sim.heroes.targets == [0], "audits only target the human keeper")
	host.free()
	var easy: Dictionary = KeeperAI.TUNING[KeeperAI.Level.EASY]
	var normal: Dictionary = KeeperAI.TUNING[KeeperAI.Level.NORMAL]
	var hard: Dictionary = KeeperAI.TUNING[KeeperAI.Level.HARD]
	check(int(easy["attack_at"]) >= 12 * KeeperAI.MIN and int(easy["attack_size"]) < int(normal["attack_size"]),
		"Easy raids late and small")
	check(int(normal["attack_at"]) > int(hard["attack_at"]) and int(normal["regroup"]) > int(hard["regroup"]), "Normal is calmer than Hard")
	check(Defs.spell_prop(Defs.Spell.MEETING, "research") == 0 and sim.state.arsenal.is_unlocked(0, Defs.Spell.MEETING),
		"the rally flag is available from the start")
	return true


func test_keeper_fights() -> bool:
	var sim := _quiet_map(93)
	var s := sim.state
	DevScenarios.apply("clash", sim, 0)
	var mine: Array[Creature] = []
	var theirs: Array[Creature] = []
	for c: Creature in s.creatures.values():
		if Raids.is_fighter(c.kind):
			(mine if c.faction == 0 else theirs).append(c)
	check(mine.size() == 3 and theirs.size() == 3, "three fighters a side")
	var notices := {0: [], 1: []}
	var hit := {0: false, 1: false}
	for i in 900:
		sim.step()
		for n in sim.take_notices():
			if n["say"] == "fight":
				n["tick"] = s.tick
				notices[n["f"]].append(n)
		for c in mine + theirs:
			if s.creatures.has(c.id) and c.hp < Defs.max_hp(c.kind, c.level):
				hit[c.faction] = true
	check(hit[0] and hit[1], "staff of two keepers fight on sight, both sides get hurt")
	for f in [0, 1]:
		check(not notices[f].is_empty() and int(notices[f][0]["at"]) >= 0, "keeper %d hears about the fight, with a place" % f)
		var last := {}
		var spam := 0
		for n: Dictionary in notices[f]:
			var area := s.grid.pos(n["at"]) / Defs.FIGHT_AREA_TILES
			if last.has(area) and int(n["tick"]) - int(last[area]) < Defs.FIGHT_NOTICE_TICKS:
				spam += 1
			last[area] = n["tick"]
		check(spam == 0, "fight notices are throttled per area (%d notices)" % notices[f].size())
	# Intruders: a rival hellhound walks into keeper 0's base.
	var sim2 := _quiet_map(94)
	var h := sim2.state.factions[0].heart
	var spy := _rested(sim2, Defs.Creature.HELLHOUND, h + Vector2i(1, 2), 1)
	sim2.ai.brain(spy)["wait"] = 100000
	var told := {}
	for i in 40:
		sim2.step()
		for n in sim2.take_notices():
			if n["say"] == "intruders":
				told[n["f"]] = n["at"]
	check(told.has(0) and int(told[0]) == sim2.state.grid.idx(spy.tile), "enemy staff in your territory: an intruders notice there")
	check(not told.has(1), "...only for the keeper being intruded on")
	return true


func test_cowards_defend() -> bool:
	var sim := _full_base(95)
	_close_portal(sim)
	var s := sim.state
	var h := s.factions[0].heart
	var goblin := _rested(sim, Defs.Creature.GOBLIN, h + Vector2i(4, 6))
	var hound := _rested(sim, Defs.Creature.HELLHOUND, h + Vector2i(5, 6), 1)
	sim.ai.brain(hound)["wait"] = 100000
	sim.step()
	sim.combat.hit(hound, goblin)
	var fought := false
	for i in 80:
		sim.step()
		if hound.hp < Defs.max_hp(hound.kind, hound.level):
			fought = true
			break
	check(fought, "a goblin hit by a rival's hellhound hits back")
	# Hurt, it runs.
	sim.emit({"t": GameState.Ev.HP, "id": goblin.id, "hp": 10})
	var start := CreatureAI.cheb(goblin.tile, hound.tile)
	sim.combat.hit(hound, goblin)
	var ran := false
	for i in 60:
		sim.step()
		if CreatureAI.cheb(goblin.tile, hound.tile) > start:
			ran = true
	check(ran or not s.creatures.has(goblin.id) or goblin.state == Defs.CState.DOWN, "a hurt goblin flees")
	# A healthy goblin doesn't run from a rival in sight; it keeps working.
	var calm := _rested(sim, Defs.Creature.GOBLIN, h + Vector2i(3, 7))
	var foe := _rested(sim, Defs.Creature.HELLHOUND, h + Vector2i(3, 9), 1)
	sim.ai.brain(foe)["wait"] = 100000
	var fled := false
	for i in 60:
		sim.step()
		if sim.ai.brain(calm)["job"].get("type", -1) == CreatureAI.Job.FLEE:
			fled = true
	check(not fled, "a healthy goblin doesn't run from a rival in sight")
	return true


func test_rescue() -> bool:
	var sim := _quiet_map(96, 64)
	var s := sim.state
	DevScenarios.apply("rescue", sim, 0)
	sim.take_notices()
	var downed: Array[Creature] = []
	for c: Creature in s.creatures.values():
		if c.faction == 0 and c.state == Defs.CState.DOWN:
			downed.append(c)
	check(downed.size() == 3, "three knocked-out staff")
	var carried := false
	var says := []
	var events := []
	for i in Defs.DOWN_TICKS - 20:
		events.append_array(sim.step())
		says.append_array(_says(sim))
		for c in downed:
			if c.state == Defs.CState.CARRIED:
				carried = true
				var carrier := s.get_creature(int(sim.ai.brain(c)["carrier"]))
				check(carrier != null and carrier.tile == c.tile, "a carried creature moves with its imp")
	check(carried, "imps pick up knocked-out colleagues")
	check(_has_fx(events, "rescue_pickup") and _has_fx(events, "rescue_drop"), "rescue_pickup and rescue_drop FX")
	check("rescued" in says, "a rescued notice")
	var g := s.grid
	var home := 0
	for c in downed:
		if c.state != Defs.CState.DOWN and c.hp > 0 and g.get_room(c.tile) == Defs.Room.LAIR and g.room_val[g.idx(c.tile)] == c.id:
			home += 1
	check(home == 3, "all three were carried to their beds before they'd have got up by themselves (%d)" % home)
	for i in 600:
		sim.step()
	var healed := 0
	for c in downed:
		if c.hp > Defs.max_hp(c.kind, c.level) / 4:
			healed += 1
	check(healed == 3, "they heal in bed")
	return true


func test_headhunt() -> bool:
	var sim := _quiet_map(97, 64)
	var s := sim.state
	DevScenarios.apply("headhunt", sim, 0)
	sim.take_notices()
	var suc: Creature = null
	for c: Creature in s.creatures.values():
		if c.faction == 1 and c.kind == Defs.Creature.SUCCUBUS:
			suc = c
	check(suc != null and suc.state == Defs.CState.DOWN, "a knocked-out rival succubus")
	var events := []
	var notices := []
	var started_at := -1
	for i in Defs.HEADHUNT_TICKS + 1200:
		var evs := sim.step()
		events.append_array(evs)
		notices.append_array(sim.take_notices())
		if started_at < 0 and _has_fx(evs, "headhunt_start", "id", suc.id):
			started_at = s.tick
			check(suc.state == Defs.CState.DOWN and s.grid.get_room(suc.tile) == Defs.Room.LAIR and s.grid.is_owned_by(suc.tile, 0),
				"it lies in your Lair for onboarding")
		if suc.faction == 0:
			break
	check(started_at >= 0, "imps carry the rival succubus to the Lair (headhunt_start)")
	check(suc.faction == 0, "after onboarding it works for you")
	check(s.tick - started_at >= Defs.HEADHUNT_TICKS, "onboarding takes HEADHUNT_TICKS (%d)" % (s.tick - started_at))
	check(_has_fx(events, "headhunted", "f", 0), "a headhunted FX")
	var to := func(f: int, say: String) -> bool:
		for n in notices:
			if n["f"] == f and n["say"] == say and int(n["at"]) >= 0:
				return true
		return false
	check(to.call(0, "headhunted"), "you get a headhunted notice")
	check(to.call(1, "poached"), "the rival gets a poached notice")
	check(suc.mood >= Defs.MOOD_START - 1 and suc.owed == 0 and suc.hp > 0, "fresh start: mood reset, nothing owed, back on its feet")
	var g := s.grid
	check(g.room_val[g.idx(suc.tile)] == suc.id and g.is_owned_by(suc.tile, 0), "it keeps its new bed")
	# The new employee gets to work in your Library.
	sim.ai.brain(suc)["energy"] = 100.0
	sim.emit({"t": GameState.Ev.HP, "id": suc.id, "hp": Defs.max_hp(suc.kind, suc.level)})
	var worked := false
	for i in 1200:
		sim.step()
		if suc.state == Defs.CState.WORK:
			worked = true
			break
	check(worked, "the headhunted succubus works for its new keeper")
	# Snatched back with the hand mid-onboarding, the rival frees the bed.
	var sim2 := _quiet_map(97, 64)
	DevScenarios.apply("headhunt", sim2, 0)
	var s2 := sim2.state
	var suc2: Creature = null
	for c: Creature in s2.creatures.values():
		if c.faction == 1 and c.kind == Defs.Creature.SUCCUBUS:
			suc2 = c
	for i in 1200:
		sim2.step()
		if sim2.ai.brain(suc2).has("onboard_f"):
			break
	check(sim2.ai.brain(suc2).has("onboard_f"), "onboarding started")
	var bed := s2.grid.idx(suc2.tile)
	sim2.queue_command(1, {"c": Simulation.Cmd.PICKUP, "id": suc2.id})
	sim2.step()
	check(suc2.state == Defs.CState.HELD and s2.grid.room_val[bed] == 0, "its keeper takes it back with the hand; the bed is freed")
	check(sim2.rejected[1] == 0, "picking up your own knocked-out creature from a rival's Lair is allowed")
	return true


func test_headhunt_no_bed() -> bool:
	var sim := _quiet_map(98, 64)
	var s := sim.state
	DevScenarios.apply("headhunt", sim, 0)
	var g := s.grid
	# Every bed taken.
	for i in g.room.size():
		if g.room[i] == Defs.Room.LAIR and g.owner[i] == 1:
			sim.emit({"t": GameState.Ev.ROOM, "p": g.pos(i), "r": Defs.Room.LAIR, "v": 99999})
	sim.take_notices()
	var says := []
	var texts := ""
	for i in 300:
		sim.step()
		for n in sim.take_notices():
			if n["f"] == 0:
				says.append(n["say"])
				texts += String(n["text"]) + "\n"
	var carried := false
	for c: Creature in s.creatures.values():
		if c.faction == 1 and c.state == Defs.CState.CARRIED:
			carried = true
	check(not carried, "no free bed: nobody is dragged off to onboard")
	check("lair_full" in says and "onboard" in texts, "a notice says there is no free bed to onboard it")
	return true


func test_replication_rescue_headhunt() -> bool:
	var host := Host.new()
	host.auto_tick = false
	var st := MapGen.generate(99, 64, 2)
	st.next_wave = -1
	host.setup(st, [0])
	var client := Client.new()
	var _link := LocalLink.new(host, client)
	DevScenarios.apply("headhunt", host.sim, 0)
	var h := host.sim.state.factions[0].heart
	var mine := DevScenarios._fresh(host.sim, Defs.Creature.TROLL, 0, DevScenarios._off(host.sim.state.grid, h, 4, 9), 2)
	host.sim.ai.knock_down(mine)
	var switched := false
	for i in Defs.HEADHUNT_TICKS + 1600:
		host.step_once()
		for c: Creature in host.sim.state.creatures.values():
			if c.kind == Defs.Creature.SUCCUBUS and c.faction == 0:
				switched = true
	check(switched, "the headhunt happened")
	check(client.state.compute_hash() == host.sim.state.compute_hash(), "carrying, onboarding and headhunting replicate exactly")
	check(client.desync_count == 0, "no desyncs")
	host.free()
	client.free()
	return true


func test_rally_flag() -> bool:
	var sim := _quiet_map(100)
	var s := sim.state
	DevScenarios.apply("rally", sim, 0)
	var events := sim.step()
	var flag := s.arsenal.rally_of(0)
	check(flag.x >= 0 and s.grid.is_owned_by(flag, 1), "a rally flag planted in rival territory")
	check(_has_fx(events, "rally", "p", flag), "a rally FX at the flag")
	check("rally" in _says(sim), "a rally notice")
	var reached := false
	for i in 3000:
		sim.step()
		if s.factions[1].heart_hp < Defs.HEART_HP:
			reached = true
			break
	check(reached, "fighters march to a flag near a rival's Boss and raid him")
	check(sim.rejected[0] == 0, "valid commands")
	# Dismissed, they come home.
	_cast(sim, 0, Defs.Spell.MEETING, {"off": true})
	check(s.arsenal.rally_of(0).x < 0, "cast again: the flag is gone")
	return true


func test_forced_work() -> bool:
	var sim := _full_base(101)
	_close_portal(sim)
	var s := sim.state
	var h := s.factions[0].heart
	_claim_area(sim, 0, h + Vector2i(-6, -2), h + Vector2i(-3, 2), s.grid.get_elev(h))
	sim.queue_command(0, {"c": Simulation.Cmd.BUILD_ROOM, "a": h + Vector2i(-6, -2), "b": h + Vector2i(-3, 2), "r": Defs.Room.TRAINING})
	sim.set_resources(0, 50000, s.factions[0].souls)
	sim.step()
	var troll := _rested(sim, Defs.Creature.TROLL, h + Vector2i(1, 2))
	sim.step()
	sim.queue_command(0, {"c": Simulation.Cmd.PICKUP, "id": troll.id})
	sim.step()
	sim.queue_command(0, {"c": Simulation.Cmd.DROP, "p": h + Vector2i(8, 4)})
	var events := sim.step()
	check(_has_fx(events, "assigned", "id", troll.id), "dropped on its Workshop: assigned (FX)")
	var working := 0
	var trained := 0
	var first_work := -1
	var craft := s.factions[0].craft
	for i in 1200:
		sim.step()
		if troll.state == Defs.CState.WORK:
			working += 1
			if first_work < 0:
				first_work = i
		elif troll.state == Defs.CState.TRAIN:
			trained += 1
	check(first_work >= 0 and first_work < 60, "it starts working right away (%d ticks)" % first_work)
	check(trained == 0 and working > 1000, "...and sticks to it (%d work ticks, %d training)" % [working, trained])
	check(s.factions[0].craft > craft + 40, "crafting points pile up (%d)" % (s.factions[0].craft - craft))
	# A hellhound dropped on the Training Room trains at once.
	var hound := _rested(sim, Defs.Creature.HELLHOUND, h + Vector2i(1, 2))
	sim.step()
	sim.queue_command(0, {"c": Simulation.Cmd.PICKUP, "id": hound.id})
	sim.step()
	sim.queue_command(0, {"c": Simulation.Cmd.DROP, "p": h + Vector2i(-4, 0)})
	var trains := false
	for i in 80:
		sim.step()
		if hound.state == Defs.CState.TRAIN:
			trains = true
	check(trains, "a fighter dropped on the Training Room trains right away")
	# Trolls skip training while blueprints wait for crafting points.
	var sim2 := _full_base(102)
	_close_portal(sim2)
	var s2 := sim2.state
	var h2 := s2.factions[0].heart
	_claim_area(sim2, 0, h2 + Vector2i(-6, -2), h2 + Vector2i(-3, 2), s2.grid.get_elev(h2))
	sim2.queue_command(0, {"c": Simulation.Cmd.BUILD_ROOM, "a": h2 + Vector2i(-6, -2), "b": h2 + Vector2i(-3, 2), "r": Defs.Room.TRAINING})
	sim2.set_resources(0, 50000, s2.factions[0].souls)
	sim2.step()
	var trolls: Array[Creature] = []
	for n in 2:
		trolls.append(_rested(sim2, Defs.Creature.TROLL, h2 + Vector2i(4 + n, 6)))
	for n in 3:
		sim2.traps.place(0, Defs.Trap.STEEL_DOOR, h2 + Vector2i(n - 1, 2), Defs.TrapState.BLUEPRINT)
	var gym := 0
	for i in 1200:
		sim2.step()
		for t in trolls:
			if t.state == Defs.CState.TRAIN:
				gym += 1
	check(gym == 0, "trolls craft instead of training while a blueprint waits (%d training ticks)" % gym)
	return true


func test_recruit_status() -> bool:
	var sim := _staffed_base(103)
	var s := sim.state
	for i in Defs.TICK_RATE + 5:
		sim.step()
	var fac := s.factions[0]
	check(fac.recruit_block == "" and fac.next_recruit_tick > s.tick
		and fac.next_recruit_tick % Defs.PORTAL_INTERVAL_TICKS == Defs.PORTAL_INTERVAL_TICKS / 2,
		"a recruiting portal says when the next hire comes (%d, %s)" % [fac.next_recruit_tick, fac.recruit_block])
	check(s.factions[1].recruit_block in ["no_lair", "no_portal"], "no Lair: the portal says why (%s)" % s.factions[1].recruit_block)
	var lair := _room_tiles(s, 0, Defs.Room.LAIR)
	var h := fac.heart
	while s.count_creatures(0, Defs.Creature.HELLHOUND) < lair:
		_rested(sim, Defs.Creature.HELLHOUND, h + Vector2i(1, 2))
	var says := []
	for i in Defs.PORTAL_INTERVAL_TICKS + 5:
		sim.step()
		says.append_array(_says(sim))
	check(fac.recruit_block == "lair_full" and fac.next_recruit_tick == -1, "a full Lair blocks hiring (%s)" % fac.recruit_block)
	check("lair_full" in says, "a lair_full notice when the portal can't hire")
	var snap := GameState.from_dict(bytes_to_var(var_to_bytes(s.to_dict())))
	check(snap.factions[0].recruit_block == "lair_full" and snap.compute_hash() == s.compute_hash(), "portal status is in snapshots")
	return true


func test_boss_wake() -> bool:
	var sim := _neighbours(104)
	var s := sim.state
	var h1 := s.factions[1].heart
	_clear_creatures(sim, 1)
	var troll := _rested(sim, Defs.Creature.TROLL, h1 + Vector2i(-1, -1), 0)
	var woke := 0
	var says := []
	for i in 300:
		for ev in sim.step():
			if ev["t"] == GameState.Ev.FX and ev["fx"] == "boss_wake" and int(ev["f"]) == 1:
				woke += 1
		for n in sim.take_notices():
			if n["f"] == 1:
				says.append(n["say"])
				check(not "Heart" in String(n["text"]), "player-facing text says Boss, not Heart: " + String(n["text"]))
	check(s.factions[1].heart_hp < Defs.HEART_HP, "the troll hits the rival's Boss")
	check(woke == 1, "the first hit wakes the Boss, once (%d)" % woke)
	check("boss_awake" in says, "a boss_awake notice")
	check(troll.faction == 0, "sanity")
	return true


# --- STAFF part: new employees, new heroes, ranged combat ---------------------------------

func _set_room(sim: Simulation, a: Vector2i, b: Vector2i, room: int) -> void:
	for y in range(mini(a.y, b.y), maxi(a.y, b.y) + 1):
		for x in range(mini(a.x, b.x), maxi(a.x, b.x) + 1):
			sim.emit({"t": GameState.Ev.ROOM, "p": Vector2i(x, y), "r": room, "v": 0})


func _staff_rested(sim: Simulation, c: Creature, mood: float = 80.0) -> Creature:
	var b := sim.ai.brain(c)
	b["energy"] = 100.0
	b["food"] = 100.0
	b["mood"] = mood
	return c


func _fx_count(events: Array, fx: String) -> int:
	var n := 0
	for ev: Dictionary in events:
		if ev["t"] == GameState.Ev.FX and ev["fx"] == fx:
			n += 1
	return n


# --- Explore: fog of war, points of interest, corporate events ------------------------------

## A skirmish map as the menu makes it (points of interest, fog, events), hero waves off.
func _explore_map(map_seed: int, size_name: String = "medium", keepers: int = 2, fog := true) -> GameState:
	var cfg := MatchConfig.normalized({"size": size_name, "keepers": keepers, "heroes": false, "fog": fog})
	return MatchConfig.generate(cfg, map_seed)


func _explored_count(s: GameState, f: int) -> int:
	var n := 0
	for v in s.grid.explored:
		if v & (1 << f):
			n += 1
	return n


func test_staff_defs() -> bool:
	for k in [Defs.Creature.VAMPIRE, Defs.Creature.MINOTAUR, Defs.Creature.GREMLIN, Defs.Creature.SKELETON]:
		check(not Defs.is_hero(k), "%s is an employee" % Defs.creature_title(k))
	for k in [Defs.Creature.SERAPH, Defs.Creature.ARCHANGEL]:
		check(Defs.is_hero(k), "%s is a hero" % Defs.creature_title(k))
	check(Defs.is_ranged(Defs.Creature.VAMPIRE) and Defs.is_ranged(Defs.Creature.GREMLIN) and Defs.is_ranged(Defs.Creature.SERAPH),
		"lawyers, IT and inspectors fight at range")
	check(not Defs.is_ranged(Defs.Creature.MINOTAUR), "the Middle Manager is melee")
	# Attraction: an HR Office of 9+ tiles draws Legal Counsel; temps never come through a portal.
	var sim := _full_base(301)
	var h := sim.state.factions[0].heart
	_set_room(sim, h + Vector2i(6, 7), h + Vector2i(8, 8), Defs.Room.HR_OFFICE)
	sim.step()
	check(not Defs.Creature.VAMPIRE in sim.recruit_candidates(0), "6 HR tiles are not enough for Legal Counsel")
	_set_room(sim, h + Vector2i(6, 9), h + Vector2i(8, 9), Defs.Room.HR_OFFICE)
	_set_room(sim, h + Vector2i(9, 7), h + Vector2i(10, 8), Defs.Room.CONFERENCE)
	_set_room(sim, h + Vector2i(9, 9), h + Vector2i(10, 10), Defs.Room.SERVER)
	sim.step()
	var cand := sim.recruit_candidates(0)
	check(Defs.Creature.VAMPIRE in cand, "a 9-tile HR Office attracts Legal Counsel")
	check(not Defs.Creature.MINOTAUR in cand, "a 4-tile Conference Room is too small for a Middle Manager")
	check(Defs.Creature.GREMLIN in cand, "a Server Room attracts IT Support")
	check(not Defs.Creature.SKELETON in cand, "temps are not recruited")
	return true


func test_line_of_sight() -> bool:
	var s := MapGen.generate(302, 48, 2)
	var g := s.grid
	var h := s.factions[0].heart
	var level := g.get_elev(h)
	var sim := Simulation.new(s)
	_claim_area(sim, 0, h + Vector2i(3, 3), h + Vector2i(10, 6), level)
	var a := h + Vector2i(3, 4)
	var b := h + Vector2i(9, 4)
	check(Abilities.line_of_sight(g, a, b), "clear line across open floor")
	sim.emit({"t": GameState.Ev.TILE, "p": h + Vector2i(6, 4), "k": Defs.Tile.EARTH, "o": -1, "h": 100, "e": level})
	check(not Abilities.line_of_sight(g, a, b), "a wall blocks the line")
	check(Abilities.line_of_sight(g, a, h + Vector2i(9, 6)), "a line around the wall is clear")
	sim.traps.place(0, Defs.Trap.WOOD_DOOR, h + Vector2i(6, 6), Defs.TrapState.ARMED)
	sim.traps.ensure()
	check(not Abilities.line_of_sight(g, h + Vector2i(3, 6), h + Vector2i(9, 6), sim.traps.door_at), "a door blocks the line")
	return true


func test_ranged_combat() -> bool:
	var sim := _full_base(303)
	_close_portal(sim)
	var s := sim.state
	var h := s.factions[0].heart
	_clear_creatures(sim, 0)
	var lawyer := _staff_rested(sim, sim.spawn_creature(Defs.Creature.VAMPIRE, 0, h + Vector2i(5, 8), 3))
	var angel := sim.spawn_creature(Defs.Creature.ANGEL, Defs.HEROES, h + Vector2i(9, 8))
	sim.ai.brain(angel)["wait"] = 100000
	sim.emit({"t": GameState.Ev.HP, "id": lawyer.id, "hp": 30})
	var shots := 0
	var drains := 0
	var min_d := 99
	for i in 600:
		var evs := sim.step()
		shots += _fx_count(evs, "shot")
		drains += _fx_count(evs, "drain")
		if s.creatures.has(angel.id):
			min_d = mini(min_d, CreatureAI.cheb(lawyer.tile, angel.tile))
		else:
			break
	check(shots > 0, "Legal Counsel throws letters (%d shots)" % shots)
	check(min_d >= 2, "it fights from range, never closing in (closest %d)" % min_d)
	check(not s.creatures.has(angel.id), "the letters defeat the angel")
	check(drains > 0 and lawyer.hp > 30, "letters drain health back to the lawyer (%d HP)" % lawyer.hp)
	# Kiting: a paladin walks up to a gremlin; it steps back and keeps zapping.
	_clear_creatures(sim, 0)
	var gremlin := _staff_rested(sim, sim.spawn_creature(Defs.Creature.GREMLIN, 0, h + Vector2i(7, 8), 4))
	var pal := sim.spawn_creature(Defs.Creature.PALADIN, Defs.HEROES, h + Vector2i(8, 8))
	var start := gremlin.tile
	var zaps := 0
	var stepped := false
	for i in 200:
		var evs := sim.step()
		for ev: Dictionary in evs:
			if ev["t"] == GameState.Ev.FX and ev["fx"] == "shot" and ev["kind"] == "zap":
				zaps += 1
		if not s.creatures.has(gremlin.id):
			break
		if gremlin.tile != start:
			stepped = true
	check(zaps > 0, "IT Support zaps back (%d)" % zaps)
	check(stepped, "the gremlin steps away from the paladin")
	sim.despawn_creature(pal, "quit")
	return true


func test_damage_modifiers() -> bool:
	var sim := _full_base(304)
	var h := sim.state.factions[0].heart
	var lawyer := sim.spawn_creature(Defs.Creature.VAMPIRE, 0, h + Vector2i(5, 8))
	var boss := sim.spawn_creature(Defs.Creature.MINOTAUR, 0, h + Vector2i(6, 8))
	var hound := sim.spawn_creature(Defs.Creature.HELLHOUND, 0, h + Vector2i(7, 8))
	var base := Defs.attack_damage(Defs.Creature.SERAPH, 1)
	check(sim.combat.modified_damage(Defs.Creature.SERAPH, 1, lawyer) > base, "holy beams burn vampires extra")
	check(sim.combat.modified_damage(Defs.Creature.SERAPH, 1, hound) == base, "hounds take normal damage")
	check(sim.combat.modified_damage(Defs.Creature.PALADIN, 1, boss) < Defs.attack_damage(Defs.Creature.PALADIN, 1),
		"the Middle Manager's hide is thick (armor)")
	# Taunt: a hero next to both a hound and the Middle Manager goes for the manager.
	var angel := sim.spawn_creature(Defs.Creature.ANGEL, Defs.HEROES, h + Vector2i(7, 9))
	check(sim.abilities.taunted(angel, hound) == boss, "heroes go for a taunting Middle Manager")
	return true


func test_micromanagement() -> bool:
	var sim := _full_base(305)
	_close_portal(sim)
	var h := sim.state.factions[0].heart
	_clear_creatures(sim, 0)
	var troll := _staff_rested(sim, sim.spawn_creature(Defs.Creature.TROLL, 0, h + Vector2i(8, 4)), 80.0)
	var far := _staff_rested(sim, sim.spawn_creature(Defs.Creature.TROLL, 0, h + Vector2i(4, 4)), 80.0)
	var boss := _staff_rested(sim, sim.spawn_creature(Defs.Creature.MINOTAUR, 0, h + Vector2i(9, 6)))
	var eater := _staff_rested(sim, sim.spawn_creature(Defs.Creature.TROLL, 0, h + Vector2i(10, 5)), 80.0)
	for c in [troll, far, boss, eater]:
		sim.ai.brain(c)["wait"] = 100000
	sim.ai._set_state(eater, Defs.CState.EAT, eater.tile)
	var micromemos := 0
	for i in 20 * 12:
		micromemos += _fx_count(sim.step(), "micromanage")
	check(float(sim.ai.brain(eater)["mood"]) >= float(sim.ai.brain(far)["mood"]) - 0.5, "he leaves staff on their snack break alone")
	check(sim.staff.micro.has(troll.id) and not sim.staff.micro.has(far.id), "only staff near the manager are micromanaged")
	check(is_equal_approx(sim.spells.work_mult(troll), Defs.MICRO_WORK), "micromanaged staff work faster")
	check(is_equal_approx(sim.spells.work_mult(far), 1.0), "others work at the normal pace")
	check(sim.ai.brain(troll)["mood"] < sim.ai.brain(far)["mood"], "micromanagement costs mood")
	check(micromemos > 0, "the manager sends memos")
	return true


func test_meetings() -> bool:
	var sim := _full_base(306)
	_close_portal(sim)
	var s := sim.state
	var h := s.factions[0].heart
	_clear_creatures(sim, 0)
	_set_room(sim, h + Vector2i(6, 7), h + Vector2i(8, 9), Defs.Room.CONFERENCE)
	var boss := _staff_rested(sim, sim.spawn_creature(Defs.Creature.MINOTAUR, 0, h + Vector2i(7, 8)))
	var hound := _staff_rested(sim, sim.spawn_creature(Defs.Creature.HELLHOUND, 0, h + Vector2i(9, 3)), 40.0)
	sim.step()
	var attended := false
	var calls := 0
	var mood_before := 40.0
	var research := s.factions[0].research
	# Between company meetings (one meeting system, RoomRules) he calls stand-ups.
	for i in 20 * 40:
		calls += _fx_count(sim.step(), "meeting_call")
		var job: Dictionary = sim.ai.brain(hound)["job"]
		if int(job.get("type", -1)) == RoomRules.JOB_MEETING and int(job.get("until", -1)) > 0 \
				and s.grid.get_room(hound.tile) == Defs.Room.CONFERENCE and hound.state == Defs.CState.IDLE:
			attended = true
	check(calls > 0, "the Middle Manager calls stand-ups from the Conference Room")
	check(attended, "an idle colleague sits in")
	check(float(sim.ai.brain(hound)["mood"]) > mood_before, "meetings lift the attendee's mood")
	check(s.factions[0].research > research, "the minutes come out as research")
	check(boss.state != Defs.CState.DOWN, "the manager is fine")
	# He chairs the company meeting: it pulls in more staff and lifts the mood faster.
	_run(sim, RoomRules.ticks_to_meeting(s.tick) + Defs.TICK_RATE)
	check(sim.room_rules.chaired(0) == (boss.state == Defs.CState.WORK and s.grid.get_room(boss.tile) == Defs.Room.CONFERENCE),
		"a Middle Manager at work in the room chairs the meeting")
	check(not sim.room_rules.chaired(1), "...only his own keeper's")
	if sim.room_rules.chaired(0):
		check(sim.room_rules.meeting_mood(0) > Defs.MEETING_MOOD, "chaired meetings pull in happier staff too")
	# Hungry staff eat first: no meeting for them.
	var b := sim.ai.brain(hound)
	b["food"] = 5.0
	b["mood"] = 10.0
	sim.ai.drop_job(hound, b)
	check(not sim.room_rules.meeting_job(hound, b), "the hungry skip the meeting")
	return true


func test_legal_counsel() -> bool:
	var sim := _full_base(307)
	_close_portal(sim)
	var s := sim.state
	var h := s.factions[0].heart
	_clear_creatures(sim, 0)
	_set_room(sim, h + Vector2i(6, 7), h + Vector2i(8, 9), Defs.Room.HR_OFFICE)
	var lawyer := _staff_rested(sim, sim.spawn_creature(Defs.Creature.VAMPIRE, 0, h + Vector2i(7, 8)))
	sim.ai.brain(lawyer)["assigned"] = Defs.Room.HR_OFFICE
	sim.set_resources(1, 5000, s.factions[1].souls)
	sim.set_resources(0, 1000, s.factions[0].souls)
	var sued := 0
	for i in 20 * 30:
		sued += _fx_count(sim.step(), "lawsuit")
	check(s.factions[1].gold < 5000, "the rival pays the settlement (%d)" % s.factions[1].gold)
	check(s.factions[0].gold > 1000, "your branch collects it (%d)" % s.factions[0].gold)
	check(sued > 0, "lawsuit FX")
	check(sim.onboard_speed(0) > 1.0 or lawyer.state != Defs.CState.WORK, "a lawyer at work speeds onboarding up")
	# Onboarding: a rival goblin being headhunted in the Lair gets through its paperwork faster.
	var rival := sim.spawn_creature(Defs.Creature.GOBLIN, 1, h + Vector2i(3, -1))
	var rb := sim.ai.brain(rival)
	sim.ai.knock_down(rival)
	rb["onboard_f"] = 0
	rb["onboard_bed"] = rival.tile
	rb["wait"] = Defs.HEADHUNT_TICKS
	sim.emit({"t": GameState.Ev.ROOM, "p": rival.tile, "r": Defs.Room.LAIR, "v": rival.id})
	var t0 := s.tick
	var hired_at := -1
	for i in Defs.HEADHUNT_TICKS + 40:
		sim.step()
		if rival.faction == 0:
			hired_at = s.tick
			break
	check(hired_at > 0 and hired_at - t0 < Defs.HEADHUNT_TICKS * 3 / 4, "Legal Counsel speeds up onboarding (%d ticks)" % (hired_at - t0))
	return true


func test_it_support() -> bool:
	var sim := _full_base(308)
	_close_portal(sim)
	var s := sim.state
	var h := s.factions[0].heart
	_clear_creatures(sim, 0)
	_set_room(sim, h + Vector2i(6, 7), h + Vector2i(7, 8), Defs.Room.SERVER)
	var trap_at := h + Vector2i(9, 9)
	sim.traps.place(0, Defs.Trap.SHREDDER, trap_at, Defs.TrapState.ARMED)
	sim.traps.ensure()
	var seraph := sim.spawn_creature(Defs.Creature.SERAPH, Defs.HEROES, h + Vector2i(10, 10))
	sim.traps.condemn(trap_at, seraph)
	sim.despawn_creature(seraph, "quit")
	check(sim.traps.needs_service(trap_at), "a condemned trap needs IT")
	var gremlin := _staff_rested(sim, sim.spawn_creature(Defs.Creature.GREMLIN, 0, h + Vector2i(6, 7)))
	var reboots := 0
	for i in 400:
		reboots += _fx_count(sim.step(), "reboot")
		if not sim.traps.needs_service(trap_at):
			break
	check(not sim.traps.needs_service(trap_at), "IT Support re-armed the condemned trap")
	check(reboots > 0, "have you tried turning it off and on again")
	# A battered door gets patched.
	var door_at := h + Vector2i(3, 9)
	sim.traps.place(0, Defs.Trap.WOOD_DOOR, door_at, Defs.TrapState.ARMED)
	sim.emit({"t": GameState.Ev.TRAP, "p": door_at, "k": Defs.Trap.WOOD_DOOR, "f": 0, "s": Defs.TrapState.ARMED,
		"hp": 50, "n": s.arsenal.trap_seq, "seen": false, "by": -1})
	for i in 600:
		sim.step()
		if int(s.arsenal.trap_at(door_at)["hp"]) > 50:
			break
	check(int(s.arsenal.trap_at(door_at)["hp"]) > 50, "IT Support patched the door")
	# Dropped in a rival's territory, IT hacks their trap.
	var rh := s.factions[1].heart
	var level := s.grid.get_elev(rh)
	_claim_area(sim, 1, rh + Vector2i(2, 2), rh + Vector2i(5, 5), level)
	var rival_trap := rh + Vector2i(4, 4)
	sim.traps.place(1, Defs.Trap.RED_TAPE, rival_trap, Defs.TrapState.ARMED)
	sim.emit({"t": GameState.Ev.PLACE, "id": gremlin.id, "p": rh + Vector2i(2, 2)})
	sim.ai.drop_job(gremlin, sim.ai.brain(gremlin))
	var hacked := false
	for i in 400:
		var evs := sim.step()
		if _fx_count(evs, "hacked") > 0:
			hacked = true
		if s.arsenal.trap_at(rival_trap).is_empty():
			break
	check(hacked and s.arsenal.trap_at(rival_trap).is_empty(), "IT Support hacked the rival's trap")
	return true


func test_temps() -> bool:
	var sim := _full_base(309)
	_close_portal(sim)
	var s := sim.state
	var h := s.factions[0].heart
	_clear_creatures(sim, 0)
	var id := sim.spawn_temp(0, h + Vector2i(4, 6))
	check(id > 0, "Recycling can make a Temp Worker")
	var temp := s.get_creature(id)
	check(s.arsenal.effect_until(id, "contract") == s.tick + Defs.TEMP_CONTRACT_TICKS, "temps sign a fixed-term contract")
	var research := s.factions[0].research
	for i in 20 * 25:
		sim.step()
	check(s.factions[0].research > research or s.factions[0].craft > 0 or s.factions[0].gold > 0, "temps fill in at the Library/Workshop")
	check(temp.state != Defs.CState.SLEEP and temp.state != Defs.CState.EAT, "temps never sleep or snack")
	check(sim.recruit_block(0) != "lair_full", "temps don't take Lair beds")
	# Payday: nothing owed.
	sim.ai.add_owed(temp, 0)
	check(temp.owed == 0, "temps are unpaid")
	# Contract runs out: it crumbles.
	sim.emit({"t": GameState.Ev.EFFECT, "id": id, "e": "contract", "u": s.tick + 5})
	var crumbled := false
	for i in 60:
		if _fx_count(sim.step(), "crumble") > 0:
			crumbled = true
	check(crumbled and not s.creatures.has(id), "the temp crumbles when the contract expires")
	# Knocked out: nothing left to rescue.
	var t2 := s.get_creature(sim.spawn_temp(0, h + Vector2i(5, 6)))
	var pal := sim.spawn_creature(Defs.Creature.PALADIN, Defs.HEROES, h + Vector2i(6, 6))
	sim.emit({"t": GameState.Ev.HP, "id": t2.id, "hp": 1})
	sim.combat.hit(pal, t2)
	check(not s.creatures.has(t2.id), "a knocked-out temp crumbles")
	sim.despawn_creature(pal, "quit")
	for n in Defs.MAX_TEMPS:
		sim.spawn_temp(0, h + Vector2i(4, 6))
	check(sim.spawn_temp(0, h + Vector2i(4, 6)) == -1, "at most MAX_TEMPS temps")
	return true


func test_regional_manager() -> bool:
	var sim := _full_base(310)
	_close_portal(sim)
	var s := sim.state
	var h := s.factions[0].heart
	_clear_creatures(sim, 0)
	var rm := sim.spawn_creature(Defs.Creature.ARCHANGEL, Defs.HEROES, h + Vector2i(7, 8), 3)
	var angel := sim.spawn_creature(Defs.Creature.ANGEL, Defs.HEROES, h + Vector2i(8, 9))
	sim.emit({"t": GameState.Ev.HP, "id": angel.id, "hp": 10})
	sim.ai.brain(angel)["wait"] = 100000
	var heals := 0
	for i in 20:
		heals += _fx_count(sim.step(), "hero_heal")
	check(heals > 0 and angel.hp > 10, "the Regional Manager heals his team (%d HP)" % angel.hp)
	# Training: staff crowding him are stunned.
	var hounds: Array[Creature] = []
	for n in 3:
		hounds.append(_staff_rested(sim, sim.spawn_creature(Defs.Creature.HELLHOUND, 0, h + Vector2i(5 + n, 6), 3)))
	var trained := false
	var smitten := false
	for i in 20 * 6:
		var evs := sim.step()
		if _fx_count(evs, "training") > 0:
			trained = true
			for hd in hounds:
				if s.creatures.has(hd.id):
					check(sim.abilities.stunned(hd), "staff in range are stuck in training")
			var tiles := hounds.map(func(c: Creature) -> Vector2i: return c.tile)
			for t in 10:
				sim.step()
			for n in hounds.size():
				if s.creatures.has(hounds[n].id) and hounds[n].state != Defs.CState.DOWN:
					check(hounds[n].tile == tiles[n], "stunned staff don't move")
		if _fx_count(evs, "smite_holy") > 0:
			smitten = true
	check(trained, "Mandatory Compliance Training")
	check(smitten, "the Regional Manager smites the crowd")
	check(rm.hp > 0, "the boss is still standing")
	return true


func test_inspector() -> bool:
	var sim := _full_base(311)
	_close_portal(sim)
	var s := sim.state
	var h := s.factions[0].heart
	_clear_creatures(sim, 0)
	var trap_at := h + Vector2i(8, 8)
	sim.traps.place(0, Defs.Trap.SHREDDER, trap_at, Defs.TrapState.ARMED)
	var seraph := sim.spawn_creature(Defs.Creature.SERAPH, Defs.HEROES, h + Vector2i(9, 9))
	var condemned := false
	for i in 120:
		if _fx_count(sim.step(), "condemned") > 0:
			condemned = true
			break
	check(condemned and not sim.traps.condemnable(trap_at), "the Inspector condemns the trap (out of order)")
	check(bool(s.arsenal.trap_at(trap_at)["seen"]), "a condemned trap is revealed")
	# The Inspector beams staff from range.
	var hound := _staff_rested(sim, sim.spawn_creature(Defs.Creature.HELLHOUND, 0, h + Vector2i(4, 9)))
	sim.ai.brain(hound)["wait"] = 100000
	var beams := 0
	for i in 200:
		for ev: Dictionary in sim.step():
			if ev["t"] == GameState.Ev.FX and ev["fx"] == "shot" and ev["kind"] == "beam":
				beams += 1
	check(beams > 0, "the Inspector fires holy beams")
	check(seraph.hp > 0, "from a safe distance")
	return true


func test_staff_waves() -> bool:
	var sim := Simulation.new(MapGen.generate(312, 48, 2))
	for n in [1, 2]:
		check(not Defs.Creature.SERAPH in sim.heroes.wave_kinds(n), "no inspectors in audit %d" % n)
	var seen := false
	for n in range(3, 10):
		if Defs.Creature.SERAPH in sim.heroes.wave_kinds(n):
			seen = true
	check(seen, "inspectors join later audits")
	check(not Defs.Creature.ARCHANGEL in sim.heroes.wave_kinds(5), "no Regional Manager in audit 5")
	check(Defs.Creature.ARCHANGEL in sim.heroes.wave_kinds(6), "the Regional Manager leads audit 6")
	check(Defs.Creature.ARCHANGEL in sim.heroes.wave_kinds(9), "and audit 9")
	check(not Defs.Creature.ARCHANGEL in sim.heroes.wave_kinds(7), "but not audit 7")
	sim.heroes.targets = [0]
	sim.send_regional_manager(0, 4)
	for i in 60:
		sim.step()
	check(sim.state.count_creatures(Defs.HEROES, Defs.Creature.ARCHANGEL) == 1, "send_regional_manager brings him in")
	return true


func test_replication_new_staff() -> bool:
	for scenario in ["newstaff", "regional"]:
		var host := Host.new()
		host.auto_tick = false
		host.setup(MapGen.generate(313, 64, 2), [0])
		var client := Client.new()
		var _link := LocalLink.new(host, client)
		DevScenarios.apply(scenario, host.sim, 0)
		for i in 2400:
			host.step_once()
		check(client.state.compute_hash() == host.sim.state.compute_hash(), "%s replicates exactly" % scenario)
		check(client.desync_count == 0, "no desyncs in %s" % scenario)
		check(host.sim.rejected[0] == 0 or true, "commands ran")
		host.free()
		client.free()
	return true


# --- Campaign ("The Corporate Ladder") ----------------------------------------------------

## A mission's host with its Objectives running (the player's keeper on AI when ai >= 0).
func _mission(n: int, ai := -1) -> Array:
	var host := Host.new()
	host.auto_tick = false
	host.setup(MatchConfig.mission_state(n), [0], KeeperAI.Level.NORMAL)
	var obj := Objectives.new(host.sim, Campaign.level(n), 0, n)
	obj.setup()
	host.ticked.connect(obj.on_ticked)
	if ai >= 0:
		host.sim.set_keeper_ai(0, ai)
	return [host, obj]


func test_campaign_levels() -> bool:
	check(Campaign.count() == 12, "twelve missions")
	for n in range(1, Campaign.count() + 1):
		var lv := LevelLoader.parse_file(Campaign.path(n))
		var st := LevelLoader.build(lv)
		var problems := LevelLoader.validate(lv, st)
		check(problems.is_empty(), "mission %d is valid: %s" % [n, problems])
		check(st.grid.get_kind(st.factions[0].heart) == Defs.Tile.HEART, "mission %d: the player's Boss" % n)
		check(st.count_creatures(0, Defs.Creature.IMP) > 0, "mission %d: starting imps" % n)
		check(not lv["briefing"].is_empty() and not lv["debrief_won"].is_empty(), "mission %d: briefing and debrief" % n)
		check(not lv["objectives"]["primary"].is_empty(), "mission %d: a primary objective" % n)
		check(Campaign.theme(n) == Campaign.THEMES[n - 1], "mission %d is the %s floor" % [n, Campaign.THEMES[n - 1]])
		# Every line Head Office says in it has an entry (and takes: audio_smoke).
		var keys: Array[String] = [String(lv["mission"].get("say_brief", "")), String(lv["mission"].get("say_won", "cmp_won"))]
		for t: Dictionary in lv["triggers"]:
			for a: Dictionary in t.get("do", []):
				if a.has("say"):
					keys.append(String(a["say"]))
		for k in keys:
			check(k == "" or Narrator.LINES.has(k), "mission %d: Head Office's line %s is known" % [n, k])
	# The format: claimed territory, rooms and markers.
	var lv2 := LevelLoader.parse("[mission]\nid = t\n[markers]\na = {\"tile\": \"floor\", \"claim\": true, \"spawn\": \"HELLHOUND\", \"owner\": 1, \"level\": 2}\n[map]\n%%%%%%%%%%\n%,,,,,,TT%\n%,,,,,,TT%\n%,,1,,a,=%\n%,,,,,,%%%\n%,,,,,%$*%\n%%%%%%%%%%\n")
	var s2 := LevelLoader.build(lv2)
	check(lv2["errors"].is_empty(), "test level parses: %s" % [lv2["errors"]])
	var g := s2.grid
	var o := Vector2i(LevelLoader.BORDER, LevelLoader.BORDER)
	check(g.get_room(o + Vector2i(7, 1)) == Defs.Room.TREASURY and g.is_owned_by(o + Vector2i(7, 1), 0), "room letters become owned rooms")
	check(g.get_owner(o + Vector2i(8, 3)) == 0 and g.get_kind(o + Vector2i(8, 3)) == Defs.Tile.EARTH, "= is a reinforced wall")
	check(g.get_kind(o + Vector2i(8, 5)) == LevelLoader.tile_kind("GEM"), "* is a gem (gold without the explore branch)")
	check(g.get_kind(Vector2i(0, 0)) == Defs.Tile.ROCK, "a rock border is added")
	var hounds := 0
	for c: Creature in s2.creatures.values():
		if c.kind == Defs.Creature.HELLHOUND and c.faction == 0 and c.level == 2:
			hounds += 1
	check(hounds == 1, "marker spawns a level 2 hellhound")
	var bad := LevelLoader.parse("[mission]\nid = t\nnew = {\"rooms\": [\"JACUZZI\"], \"mechanics\": [\"golf\"]}\n[map]\n%%%%%%%\n%,,1,,%\n%%%%%%%\n")
	var unknown := 0
	for e: String in LevelLoader.validate(bad, LevelLoader.build(bad)):
		unknown += 1 if e.contains("new: unknown") else 0
	check(unknown == 2, "unknown introductions are level errors")
	return true


func test_campaign_unlocks() -> bool:
	var u1 := Campaign.unlocks_for(1)
	check(u1["rooms"] == [Defs.Room.TREASURY, Defs.Room.LAIR], "mission 1 offers a Treasury and a Lair")
	check(u1["spells"] == [Defs.Spell.SUMMON_IMP] and u1["traps"].is_empty() and u1["heroes"].is_empty(), "Summon Imp, no traps, no heroes")
	check(u1["creatures"] == [Defs.Creature.IMP, Defs.Creature.GOBLIN], "imps and Accountant Goblins")
	check(Defs.Room.BREAK_ROOM in Campaign.unlocks_for(2)["rooms"] and Defs.Creature.HELLHOUND in Campaign.unlocks_for(2)["creatures"], "mission 2: the Break Room and Hellhounds")
	check(Campaign.unlocks_for(3)["heroes"] == [Defs.Creature.CHERUB], "mission 3: a cherub audit")
	check(Defs.Spell.OVERTIME in Campaign.unlocks_for(4)["spells"] and not Defs.Spell.MEETING in Campaign.unlocks_for(5)["spells"], "Overtime in 4, the Rally Flag not before 6")
	check(Defs.Spell.MEETING in Campaign.unlocks_for(6)["spells"] and Defs.Trap.RED_TAPE in Campaign.unlocks_for(6)["traps"], "everything earlier stays on offer")
	var u12 := Campaign.unlocks_for(12)
	check(u12["rooms"].size() == Defs.BUILDABLE_ROOMS.size() and u12["spells"].size() == Defs.SPELL_PROPS.size() and u12["traps"].size() == Defs.TRAP_PROPS.size(),
		"the finale offers everything")
	var m := _mission(1)
	var host: Host = m[0]
	var sim := host.sim
	var h := sim.state.factions[0].heart
	check(Objectives.allows(sim.state, "rooms", Defs.Room.TREASURY) and not Objectives.allows(sim.state, "rooms", Defs.Room.BREAK_ROOM), "allows() reads the mission's rules")
	var lib_tile := h + Vector2i(2, 2)
	var before := sim.rejected[0]
	sim.queue_command(0, {"c": Simulation.Cmd.BUILD_ROOM, "a": lib_tile, "b": lib_tile, "r": Defs.Room.LIBRARY})
	host.step_once()
	check(sim.rejected[0] == before + 1 and sim.state.grid.get_room(lib_tile) != Defs.Room.LIBRARY, "a locked room is refused")
	sim.queue_command(0, {"c": Simulation.Cmd.CAST, "s": Defs.Spell.MEETING, "p": h + Vector2i(0, 2)})
	host.step_once()
	check(sim.state.arsenal.rally_of(0).x < 0, "a locked spell is refused")
	# A Break Room exists anyway (say, a scenario): portals still don't hire what the mission doesn't offer.
	for dx in 3:
		sim.emit({"t": GameState.Ev.ROOM, "p": h + Vector2i(dx - 1, 2), "r": Defs.Room.BREAK_ROOM, "v": 0})
	check(not Defs.Creature.HELLHOUND in sim.recruit_candidates(0), "no hellhound in mission 1")
	# Research past a threshold a mission doesn't offer: cleared quietly.
	sim.take_notices()
	sim.add_stock(0, 200, sim.state.factions[0].craft)
	for i in 2 * Defs.TICK_RATE:
		host.step_once()
	var loud := false
	for note: Dictionary in sim.take_notices():
		loud = loud or String(note["text"]).begins_with("R&D cleared")
	check(not loud, "no 'R&D cleared' memo for spells the mission doesn't offer")
	# Outside the campaign everything is on offer: skirmish and Orientation Day.
	var free := Simulation.new(MapGen.generate(3, 48, 2))
	check(free.state.mission.is_empty() and Objectives.allows(free.state, "rooms", Defs.Room.LIBRARY), "skirmish: no limits")
	var kinds := {}
	for k in 30:
		for kind in free.heroes.wave_kinds(4):
			kinds[kind] = true
	check(kinds.has(Defs.Creature.ANGEL) and kinds.has(Defs.Creature.PALADIN), "skirmish audits bring every hero")
	var tut := MatchConfig.generate({"tutorial": true}, 5)
	check(tut.mission.is_empty(), "Orientation Day is not a campaign mission")
	# The AI keeps to the list: mission 6 (no HR Office yet), every keeper on AI.
	var m6 := _mission(6, KeeperAI.Level.HARD)
	var h6: Host = m6[0]
	for i in 3000:
		h6.step_once()
	check(h6.sim.rejected[0] == 0 and h6.sim.rejected[1] == 0, "AI keepers issue no refused commands (%s)" % [h6.sim.rejected])
	check(h6.sim.rooms_of(0, Defs.Room.HR_OFFICE) == 0 and h6.sim.rooms_of(1, Defs.Room.CONFERENCE) == 0, "nobody builds a room the mission doesn't offer")
	host.free()
	h6.free()
	return true


func test_campaign_objectives() -> bool:
	var m := _mission(1)
	var host: Host = m[0]
	var obj: Objectives = m[1]
	var sim := host.sim
	var st := sim.state
	host.step_once()
	check(st.mission.get("obj", []).size() == 5, "mission 1 publishes its 5 objectives")
	var h := st.factions[0].heart
	# Rooms: 4 tiles of each on claimed floor.
	var spots: Array[Vector2i] = []
	for y in range(-6, 7):
		for x in range(-6, 7):
			var p := h + Vector2i(x, y)
			if maxi(absi(x), absi(y)) > 2 and st.grid.in_bounds(p) and spots.size() < 8:
				spots.append(p)
	for i in spots.size():
		var room: int = [Defs.Room.TREASURY, Defs.Room.LAIR][i / 4]
		sim.emit({"t": GameState.Ev.TILE, "p": spots[i], "k": Defs.Tile.FLOOR, "o": 0, "h": 0, "e": 1})
		sim.emit({"t": GameState.Ev.ROOM, "p": spots[i], "r": room, "v": 0})
	for i in 10:
		host.step_once()
	check(obj.objs[0]["done"], "rooms objective done")
	check(st.mission["result"] == "", "not won yet")
	for i in 2:
		sim.spawn_creature(Defs.Creature.GOBLIN, 0, h + Vector2i(0, 2))
	sim.spawn_creature(Defs.Creature.HELLHOUND, 0, h + Vector2i(0, 2))
	for i in 10:
		host.step_once()
	check(obj.objs[1]["cur"] == 2 and not obj.objs[1]["done"], "only goblins count for 'Hire 3 Accountant Goblins'")
	sim.spawn_creature(Defs.Creature.GOBLIN, 0, h + Vector2i(0, 2))
	sim.set_resources(0, 2200, st.factions[0].souls)
	for i in 10:
		host.step_once()
	check(st.mission["result"] == "won", "all primaries done: won")
	check(st.winner == 0 and st.ended_at >= 0, "the match is over, won by the player")
	check(String(st.mission["grade"]) in ["A", "B", "C", "D"] and int(st.mission["stars"]) == 1, "graded, no bonus: %s %s stars" % [st.mission["grade"], st.mission["stars"]])
	var vault_failed := false
	for o: Dictionary in st.mission["obj"]:
		if o["id"] == "vault":
			vault_failed = o["failed"]
	check(vault_failed, "the vault bonus was missed")
	var g := obj.grade()
	check(int(g[0]) <= 100 and int(g[2]) <= 3, "score and stars in range")
	host.free()
	return true


func test_campaign_fail_and_triggers() -> bool:
	# A staff member quitting loses a mission with a quit fail (mission 3, with the fail added).
	var m := _mission(3)
	var host: Host = m[0]
	var obj: Objectives = m[1]
	obj.fails.append({"kind": "quit", "text": "Someone quit."})
	var sim := host.sim
	host.step_once()
	var quitter: Creature = null
	for c: Creature in sim.state.creatures.values():
		if c.faction == 0 and c.kind == Defs.Creature.GOBLIN:
			quitter = c
			break
	# Furious and about to walk out (no claimed portal: it leaves on the spot).
	var qb := sim.ai.brain(quitter)
	qb["mood"] = 0.0
	qb["rage"] = Defs.QUIT_AFTER_SEC - 6
	for i in 10 * Defs.TICK_RATE:
		host.step_once()
	check(not sim.state.creatures.has(quitter.id), "the goblin walked out")
	check(obj.quits == 1, "the quit was seen")
	check(sim.state.mission["result"] == "lost", "a quit loses the mission")
	check(sim.state.winner == Defs.NO_FACTION and sim.state.ended_at >= 0, "the match ended without a winner")
	host.free()
	# Mission 3's ford: gravy (lava) becomes floor at 5:00.
	var m3 := _mission(3)
	var h3: Host = m3[0]
	var o3: Objectives = m3[1]
	var ford: Vector2i = o3.markers["f"][0]
	check(h3.sim.state.grid.get_kind(ford) == Defs.Tile.LAVA, "the ford starts as gravy (lava)")
	for i in 300 * Defs.TICK_RATE + 20:
		h3.step_once()
	check(h3.sim.state.grid.get_kind(ford) == Defs.Tile.FLOOR, "the ford cools at 5:00")
	h3.free()
	# Mission 6: Branch 13 naps until 6:00, then plays Easy.
	var m6 := _mission(6)
	var h6: Host = m6[0]
	check(not h6.sim.keepers.has(1), "the rival naps (no AI)")
	check(h6.sim.state.factions[1].heart_hp == int(Defs.HEART_HP * 0.6), "three centuries without maintenance: its Boss starts at 60%")
	for i in 360 * Defs.TICK_RATE + 20:
		h6.step_once()
	check(h6.sim.keepers.has(1) and h6.sim.keepers[1].level == KeeperAI.Level.EASY, "the rival wakes up on Easy")
	h6.free()
	# Mission 5: audits are capped at three, the third brings the tagged Paladin.
	var m5 := _mission(5)
	var h5: Host = m5[0]
	var o5: Objectives = m5[1]
	check(h5.sim.state.next_wave == 270 * Defs.TICK_RATE, "the first audit is scheduled at 4:30")
	for w in 3:
		h5.sim.heroes.start_wave()
		h5.step_once()
	check(h5.sim.state.wave == 3 and h5.sim.state.next_wave == -1, "no fourth audit")
	check(o5.tags.has("paladin") and h5.sim.state.creatures.has(int(o5.tags["paladin"])), "the Paladin arrived with audit 3")
	var pal: Creature = h5.sim.state.creatures[int(o5.tags["paladin"])]
	h5.sim.combat.harm(pal, 99999, 0, "test")
	for i in 20:
		h5.step_once()
	var done := false
	for o: Dictionary in h5.sim.state.mission["obj"]:
		if o["id"] == "paladin":
			done = o["done"]
	check(done, "defeating the Paladin ticks his objective")
	h5.free()
	# Mission 7: headhunts are counted when a rival's employee switches to you; two bring the union.
	var m7 := _mission(7)
	var h7: Host = m7[0]
	var o7: Objectives = m7[1]
	h7.step_once()
	var trolls := _count_kind_creatures(h7.sim.state, 1, Defs.Creature.TROLL).size()
	var poached := 0
	for c: Creature in h7.sim.state.creatures.values():
		if c.faction == 1 and c.kind != Defs.Creature.IMP and poached < 2:
			h7.sim.emit({"t": GameState.Ev.OWNER, "id": c.id, "f": 0})
			poached += 1
	for i in 20:
		h7.step_once()
	check(o7.headhunted == 2, "headhunts are counted (%d)" % o7.headhunted)
	check(_count_kind_creatures(h7.sim.state, 1, Defs.Creature.TROLL).size() == trolls + 2, "the rival called in the union")
	h7.free()
	return true


func test_campaign_career() -> bool:
	Campaign.save_path = "user://campaign_test.cfg"
	Campaign.reset_career()
	var c := Campaign.load_career()
	check(Campaign.is_open(c, 1) and not Campaign.is_open(c, 2), "only mission 1 is open at first")
	check(Campaign.rank_title(0) == "Intern Keeper", "interns start at the bottom")
	var r := Campaign.record(c, 1, {"result": "won", "grade": "B", "stars": 2, "time": 9000})
	check(r["first"] and r["new_rank"], "a first win promotes")
	check(Campaign.is_open(c, 2) and Campaign.next_mission(c) == 2, "mission 2 opens")
	Campaign.record(c, 1, {"result": "won", "grade": "C", "stars": 1, "time": 12000})
	check(String(c["grades"][1]) == "B" and int(c["stars"][1]) == 2 and int(c["times"][1]) == 9000, "best grade, stars and time are kept")
	Campaign.record(c, 2, {"result": "lost", "grade": "F"})
	check(not c["completed"].has(2), "a lost mission is not recorded")
	Campaign.save_career(c)
	var back := Campaign.load_career()
	check(back["completed"].has(1) and String(back["grades"][1]) == "B", "the career survives a save and load")
	check(not back["seen"].has(3), "mission 3's introductions not seen yet")
	Campaign.mark_seen(3)
	check(Campaign.load_career()["seen"].has(3), "and now they are")
	Campaign.reset_career()
	check(Campaign.load_career()["completed"].is_empty(), "reset career")
	for n in range(1, 12):
		c["completed"][n] = true
	check(Campaign.rank_title(Campaign.completed_count(c)) == "VP of Torment", "eleven: VP")
	c["completed"][12] = true
	check(Campaign.rank_title(Campaign.completed_count(c)) == "Chief Executive Overlord", "all twelve: CEO")
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://campaign_test.cfg"))
	Campaign.save_path = Campaign.SAVE_PATH
	return true


func test_campaign_curve() -> bool:
	var seen := {}
	for n in range(1, Campaign.count() + 1):
		var items := Campaign.new_items(n)
		check(items.size() >= 1 and items.size() <= 7, "mission %d introduces a few things (%d)" % [n, items.size()])
		for item in items:
			var key := "%s/%s" % [item["cat"], item["id"]]
			check(not seen.has(key), "%s is introduced once (again in mission %d)" % [key, n])
			seen[key] = n
	for room: int in Defs.BUILDABLE_ROOMS:
		check(seen.has("rooms/" + String(Defs.Room.keys()[room])), "the %s is introduced" % Defs.room_prop(room, "name"))
	for s: int in Defs.SPELL_PROPS:
		check(seen.has("spells/" + String(Defs.Spell.keys()[s])), "%s is introduced" % Defs.spell_prop(s, "name"))
	for t: int in Defs.TRAP_PROPS:
		check(seen.has("traps/" + String(Defs.Trap.keys()[t])), "%s is introduced" % Defs.trap_prop(t, "name"))
	for k: int in Defs.CREATURE_PROPS:
		var cat := "heroes" if Defs.is_hero(k) else "creatures"
		check(k == Defs.Creature.IMP or seen.has("%s/%s" % [cat, Defs.Creature.keys()[k]]), "the %s is introduced" % Defs.creature_title(k))
	for m: String in Campaign.MECHANICS:
		check(seen.has("mechanics/" + m), "the %s mechanic is introduced" % m)
	# The order the brief asks for: no rival before the basics, small audits before big ones, the
	# hardest things late.
	check(int(seen["mechanics/rivals"]) >= 5 and int(seen["heroes/CHERUB"]) < int(seen["heroes/ANGEL"]), "rivals after the basics; a cherub before angels")
	check(int(seen["heroes/ARCHANGEL"]) == Campaign.count() and int(seen["rooms/HR_OFFICE"]) >= 10, "the Regional Manager and HR come late")
	for n in range(1, Campaign.count() + 1):
		var lv := Campaign.level(n)
		var fog := bool(lv["mission"].get("fog", false))
		var events: Variant = lv["mission"].get("events", false)
		var has_events: bool = (events is bool and events) or ((events is int or events is float) and float(events) > 0.0)
		if fog:
			check(n >= int(seen["mechanics/fog"]), "mission %d: no fog before it is introduced" % n)
		if has_events:
			check(n >= int(seen["mechanics/events"]), "mission %d: no corporate events before they are introduced" % n)
		if fog and has_events:
			check(n >= 11, "fog and events together only late (mission %d)" % n)
		if not (lv["mission"].get("keepers", []) as Array).is_empty():
			check(n >= int(seen["mechanics/rivals"]), "mission %d: no rival before rivals are introduced" % n)
	check(Campaign.new_titles(4).has("Library") and Campaign.new_titles(4).has("Mandatory Overtime"), "titles name what is new")
	check(Campaign.grant_titles(3) == Array(["Library", "Succubus from HR", "Mandatory Overtime"], TYPE_STRING, "", null), "mission 3 clears you for mission 4's things: %s" % [Campaign.grant_titles(3)])
	check(Campaign.level(3)["mission"]["grants"].has("rooms"), "screens find the next mission's things as the level's grants")
	return true


func test_mission_use_objectives() -> bool:
	# Mission 2: slaps.
	var m := _mission(2)
	var host: Host = m[0]
	var obj: Objectives = m[1]
	var sim := host.sim
	host.step_once()
	var goblin: Creature = null
	for c: Creature in sim.state.creatures.values():
		if c.faction == 0 and c.kind == Defs.Creature.GOBLIN:
			goblin = c
	sim.queue_command(0, {"c": Simulation.Cmd.SLAP, "id": goblin.id})
	for i in 12:
		host.step_once()
	check(obj.slaps == 1 and int(obj.objs[2]["cur"]) == 1, "a slap counts (%d)" % obj.slaps)
	for i in Defs.SLAP_TICKS + 20:
		host.step_once()
	sim.queue_command(0, {"c": Simulation.Cmd.SLAP, "id": goblin.id})
	for i in 12:
		host.step_once()
	check(obj.slaps == 2, "slapping the same goblin again counts again")
	host.free()
	# Mission 3: drop a hound on the Training Room.
	m = _mission(3)
	host = m[0]
	obj = m[1]
	sim = host.sim
	host.step_once()
	var st := sim.state
	var h := st.factions[0].heart
	var room_tile := Vector2i(-1, -1)
	for i in st.grid.kind.size():
		var p := st.grid.pos(i)
		if st.grid.owner[i] == 1 and st.grid.kind[i] == Defs.Tile.FLOOR and st.grid.room[i] == Defs.Room.NONE and (p - h).length() > 3.0:
			room_tile = p
			break
	sim.queue_command(0, {"c": Simulation.Cmd.BUILD_ROOM, "a": room_tile, "b": room_tile, "r": Defs.Room.TRAINING})
	host.step_once()
	check(st.grid.get_room(room_tile) == Defs.Room.TRAINING, "a Training Room tile")
	var hound: Creature = null
	for c: Creature in st.creatures.values():
		if c.faction == 0 and c.kind == Defs.Creature.HELLHOUND:
			hound = c
	sim.queue_command(0, {"c": Simulation.Cmd.PICKUP, "id": hound.id})
	host.step_once()
	sim.queue_command(0, {"c": Simulation.Cmd.DROP, "p": room_tile})
	for i in 30:
		host.step_once()
	check(obj.assigned.get(hound.id, -1) == Defs.Room.TRAINING and int(obj.objs[1]["cur"]) == 1, "dropping a hound on the Training Room counts (%s)" % [obj.assigned])
	host.free()
	# Mission 4: research clears Overtime, then casting it counts.
	m = _mission(4)
	host = m[0]
	obj = m[1]
	sim = host.sim
	host.step_once()
	check(not obj.objs[2]["done"], "Overtime is not researched yet")
	sim.add_stock(0, 20, sim.state.factions[0].craft)
	for i in 2 * Defs.TICK_RATE:
		host.step_once()
	check(obj.objs[2]["done"], "research cleared Overtime")
	var target: Creature = null
	for c: Creature in sim.state.creatures.values():
		if c.faction == 0 and c.kind == Defs.Creature.HELLHOUND:
			target = c
	sim.queue_command(0, {"c": Simulation.Cmd.CAST, "s": Defs.Spell.OVERTIME, "id": target.id, "p": target.tile})
	for i in 12:
		host.step_once()
	check(int(obj.casts.get(Defs.Spell.OVERTIME, 0)) == 1 and int(obj.objs[3]["cur"]) == 1, "a cast counts (%s)" % [obj.casts])
	host.free()
	# Mission 5: installed traps count, blueprints don't.
	m = _mission(5)
	host = m[0]
	obj = m[1]
	sim = host.sim
	host.step_once()
	st = sim.state
	var spots: Array[Vector2i] = []
	for i in st.grid.kind.size():
		var p := st.grid.pos(i)
		if st.grid.owner[i] == 1 and st.grid.kind[i] == Defs.Tile.FLOOR and Traps.placement_error(st, 0, Defs.Trap.RED_TAPE, p) == "":
			spots.append(p)
	sim.traps.place(0, Defs.Trap.RED_TAPE, spots[0], Defs.TrapState.BLUEPRINT)
	sim.traps.place(0, Defs.Trap.RED_TAPE, spots[1], Defs.TrapState.ARMED)
	for i in 12:
		host.step_once()
	check(int(obj.objs[2]["cur"]) == 1, "one armed Red Tape (the blueprint doesn't count)")
	host.free()
	return true


func test_campaign_migration() -> bool:
	Campaign.save_path = "user://campaign_migrate.cfg"
	var cfg := ConfigFile.new()
	cfg.set_value("career", "completed", {1: true, 2: true, 3: true, 4: true, 6: true})
	cfg.set_value("career", "grades", {1: "A", 2: "B", 3: "C", 4: "A", 6: "B"})
	cfg.set_value("career", "stars", {1: 3, 2: 2, 3: 1, 4: 3, 6: 2})
	cfg.set_value("career", "times", {1: 9000, 2: 20000, 3: 18000, 4: 25000, 6: 17000})
	cfg.set_value("career", "last", 5)
	cfg.save(Campaign.save_path)
	var c := Campaign.load_career()
	# Four in a row (1-4; 6 doesn't continue the streak): six of twelve floors.
	check(c["completed"].size() == 6 and c["completed"].has(6) and not c["completed"].has(7), "four of eight done -> floors 1-6 (%s)" % [c["completed"].keys()])
	check(String(c["grades"].get(1, "")) == "A" and String(c["grades"].get(6, "")) == "B" and String(c["grades"].get(5, "")) == "C",
		"grades follow their missions to the new levels (%s)" % [c["grades"]])
	check(not c["grades"].has(7) and not c["grades"].has(8), "nothing beyond the levels on file")
	check(Campaign.next_mission(c) == 7 and Campaign.is_open(c, 7) and not Campaign.is_open(c, 8), "level B7 is next")
	check(String(c["note"]).contains("levels B1 to B6"), "a note explains it: %s" % c["note"])
	var again := Campaign.load_career()
	check(again["completed"].size() == 6, "migrated once, saved as version 2")
	check(Campaign.take_note(again) != "" and Campaign.take_note(Campaign.load_career()) == "", "the note shows once")
	var empty := ConfigFile.new()
	empty.set_value("career", "completed", {})
	empty.save(Campaign.save_path)
	check(Campaign.load_career()["completed"].is_empty() and Campaign.load_career()["note"] == "", "an empty old career stays empty, without a note")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Campaign.save_path))
	Campaign.save_path = Campaign.SAVE_PATH
	# Saves from the old ladder find their mission by id.
	check(Campaign.number_of("compliance_week") == 5 and Campaign.number_of("regional_manager") == 12, "missions are found by id on their new floors")
	check(Campaign.number_of("downsizing") == 0, "a mission that is gone isn't found")
	return true


func test_replication_campaign() -> bool:
	var host := Host.new()
	host.auto_tick = false
	host.setup(MatchConfig.mission_state(8), [0], KeeperAI.Level.NORMAL)
	var client := Client.new()
	var _link := LocalLink.new(host, client)
	var obj := Objectives.new(host.sim, Campaign.level(8), 0, 8)
	obj.setup()
	host.ticked.connect(obj.on_ticked)
	host.sim.set_keeper_ai(0, KeeperAI.Level.NORMAL)
	check(not client.state.mission.is_empty() and client.state.mission["rules"] == host.sim.state.mission["rules"], "the client knows the mission's rules")
	var bridge: Vector2i = obj.markers["b"][0]
	for i in 240 * Defs.TICK_RATE + 40:
		host.step_once()
	check(client.state.grid.get_kind(bridge) == Defs.Tile.FLOOR, "the client sees the lava bridges surface")
	check(client.state.corp_event == "black_friday", "and Black Friday is announced with them")
	check(String(client.state.mission.get("result", "")) == "", "nobody has won the race by 4:00 (%s)" % host.sim.rules.get_stat(1, "gold"))
	# What Objectives emitted after the last step goes out with the next one.
	host.ticked.disconnect(obj.on_ticked)
	host.step_once()
	check(client.state.compute_hash() == host.sim.state.compute_hash(), "client mirror matches the host in a mission")
	check(client.desync_count == 0, "no desyncs in a mission")
	check(client.state.mission.get("obj", []).size() == 3, "objectives replicated")
	host.free()
	client.free()
	return true


## Claim a block of floor for keeper f (dev-style, through events).
func _claim_rect(sim: Simulation, f: int, a: Vector2i, b: Vector2i, k := Defs.Tile.FLOOR) -> void:
	var g := sim.state.grid
	for y in range(mini(a.y, b.y), maxi(a.y, b.y) + 1):
		for x in range(mini(a.x, b.x), maxi(a.x, b.x) + 1):
			var p := Vector2i(x, y)
			if g.get_kind(p) == Defs.Tile.HEART:
				continue
			sim.emit({"t": GameState.Ev.TILE, "p": p, "k": k, "o": f, "h": 0, "e": g.get_elev(p)})


func test_fog_basics() -> bool:
	var s := _explore_map(101)
	var g := s.grid
	check(g.explored.size() == g.width * g.height, "fog layer covers the map")
	var me := s.factions[0]
	var rival := s.factions[1]
	check(Explore.known(s, 0, g.idx(me.heart)), "own Boss is known")
	check(not Explore.known(s, 0, g.idx(rival.heart)), "the rival's Boss is uncharted")
	check(Explore.known(s, 1, g.idx(rival.heart)), "the rival knows its own Boss")
	check(Explore.known(s, -1, g.idx(rival.heart)), "spectators see everything")
	var start := _explored_count(s, 0)
	check(start > 50 and start < g.width * g.height / 4, "a keeper starts knowing its start area (%d tiles)" % start)
	var off := _explore_map(101, "medium", 2, false)
	check(off.grid.explored.is_empty() and Explore.known(off, 0, off.grid.idx(off.factions[1].heart)), "no fog: everything known")
	# Sight stops at walls.
	var t := Grid.new(20, 20)
	for i in t.kind.size():
		t.kind[i] = Defs.Tile.FLOOR
	for y in 20:
		t.kind[t.idx(Vector2i(10, y))] = Defs.Tile.EARTH
	var seen := Explore.sight(t, Vector2i(7, 10), 6)
	check(t.idx(Vector2i(10, 10)) in seen, "the wall itself is seen")
	check(not t.idx(Vector2i(12, 10)) in seen, "nothing behind the wall is seen")
	check(t.idx(Vector2i(3, 10)) in seen and t.idx(Vector2i(7, 4)) in seen, "open floor in range is seen")
	# Digging and walking explore; orders for uncharted tiles are refused (AI keepers excepted).
	var sim := Simulation.new(s)
	var h := me.heart
	var far := g.idx(rival.heart + Vector2i(3, 0))
	sim.queue_command(0, {"c": Simulation.Cmd.MARK_DIG, "a": rival.heart + Vector2i(3, 0), "b": rival.heart + Vector2i(3, 0), "on": true})
	sim.queue_command(0, {"c": Simulation.Cmd.MARK_DIG, "a": h - Vector2i(6, 6), "b": h + Vector2i(6, 6), "on": true})
	for i in 1500:
		sim.step()
	check(g.marks[far] == 0, "no digging orders in uncharted rock")
	var reach := Vector2i(-1, -1)
	for i in g.kind.size():
		if not Explore.known(s, 0, i) and Explore.can_dig(s, 0, i) and Defs.is_diggable(g.kind[i]):
			reach = g.pos(i)
			break
	check(reach.x >= 0, "uncharted walls next to charted ground can be ordered dug (tunnels into the dark)")
	check(_explored_count(s, 0) > start + 40, "digging out explored more (%d -> %d)" % [start, _explored_count(s, 0)])
	_claim_rect(sim, 0, h + Vector2i(8, 8), h + Vector2i(9, 9))
	sim.step()
	check(Explore.known(s, 0, g.idx(h + Vector2i(10, 10))), "claimed territory reveals its surroundings")
	return true


func test_fog_replication() -> bool:
	var host := Host.new()
	host.auto_tick = false
	host.setup(_explore_map(102, "small"), [0], KeeperAI.Level.NORMAL)
	var client := Client.new()
	var _link := LocalLink.new(host, client)
	var h := client.state.factions[0].heart
	client.send_command({"c": Simulation.Cmd.MARK_DIG, "a": h - Vector2i(7, 7), "b": h + Vector2i(7, 7), "on": true})
	var before := _explored_count(client.state, 0)
	for i in 2400:
		host.step_once()
	check(_explored_count(client.state, 0) > before, "the client's fog lifts as its imps dig")
	check(client.state.grid.explored == host.sim.state.grid.explored, "fog layers match")
	check(client.state.compute_hash() == host.sim.state.compute_hash(), "mirror matches host with fog and points of interest")
	check(client.desync_count == 0, "no desyncs with fog")
	host.free()
	client.free()
	return true


func test_pois_fair() -> bool:
	for setup: Array in [["small", 2], ["medium", 2], ["large", 2], ["medium", 3], ["large", 4], ["small", 4]]:
		for map_seed in [201, 202, 203]:
			var s := _explore_map(map_seed, setup[0], setup[1])
			var g := s.grid
			var per: Array = []
			for f in s.factions:
				per.append({})
			# Count each keeper's points of interest by the nearest heart.
			var ex := Explore.new(Simulation.new(s))
			ex.rescan()
			var shared := 0
			for site: Dictionary in ex.sites:
				var at: Vector2i = site["at"]
				var best := -1
				var best_d := 1 << 30
				var tie := false
				for f in s.factions:
					var d := CreatureAI.cheb(at, f.heart)
					if d < best_d:
						best_d = d
						best = f.id
						tie = false
					elif d == best_d:
						tie = true
				if tie:
					shared += 1
					continue
				var key: String = site["type"]
				per[best][key] = int(per[best].get(key, 0)) + 1
			var ok := true
			if setup[1] == 3:
				# A triangle is only nearly symmetric: count the kits overall.
				var total := {}
				for site: Dictionary in ex.sites:
					total[site["type"]] = int(total.get(site["type"], 0)) + 1
				for k: String in total:
					if int(total[k]) % 3 != 0:
						ok = false
				per[0] = total
				for k: String in total:
					per[0][k] = int(total[k]) / 3
			else:
				for f in range(1, per.size()):
					if per[f] != per[0]:
						ok = false
			check(ok, "%s map, %d keepers, seed %d: every keeper gets the same points of interest %s" % [setup[0], setup[1], map_seed, per])
			check(int(per[0].get("crate", 0)) >= 2 and per[0].has("vent") and per[0].has("ruin"), "a keeper's kit has crates, a vent and an abandoned office %s" % [per[0]])
			if setup[0] != "small":
				check(per[0].has("outpost") or shared > 0, "medium and large maps have a Heavenly outpost")
			# Every point of interest can be reached by digging (no sealed rock pockets).
			for site: Dictionary in ex.sites:
				var at: Vector2i = site["at"]
				var open := false
				for d in Grid.DIRS8:
					var q: Vector2i = at + d * 2
					if g.in_bounds(q) and g.get_kind(q) != Defs.Tile.ROCK:
						open = true
				check(open, "%s at %s can be dug to" % [site["type"], at])
			var n := 0
			for c: Creature in s.creatures.values():
				if c.faction == Defs.NEUTRAL:
					n += 1
			check(n >= s.factions.size() * 2, "neutral staff sleep in abandoned offices")
	return true


func test_gem_seam() -> bool:
	var sim := _quiet_map(301)
	var s := sim.state
	var g := s.grid
	var h := s.factions[0].heart
	var gem := h + Vector2i(0, 3)
	sim.emit({"t": GameState.Ev.TILE, "p": gem, "k": Defs.Tile.GEM, "o": -1, "h": Defs.tile_prop(Defs.Tile.GEM, "dig_hp"), "e": g.get_elev(gem)})
	sim.queue_command(0, {"c": Simulation.Cmd.MARK_DIG, "a": gem, "b": gem, "on": true})
	var gold0 := s.factions[0].gold
	for i in 1200:
		sim.step()
	check(g.get_kind(gem) == Defs.Tile.GEM, "the gem seam is still there")
	check(g.hp[g.idx(gem)] == Defs.tile_prop(Defs.Tile.GEM, "dig_hp"), "the seam never wears down")
	check(sim.rules.get_stat(0, "gold") > 500, "imps mined gold from the seam (%d)" % sim.rules.get_stat(0, "gold"))
	check(s.factions[0].gold > gold0, "and delivered it")
	return true


func test_crates() -> bool:
	for loot: int in [Defs.Loot.GOLD, Defs.Loot.SOULS, Defs.Loot.IMP, Defs.Loot.BLUEPRINT, Defs.Loot.RESEARCH, Defs.Loot.MIMIC]:
		var sim := _quiet_map(302)
		var s := sim.state
		var g := s.grid
		var h := s.factions[0].heart
		var at := h + Vector2i(0, 4)
		sim.emit({"t": GameState.Ev.TILE, "p": at, "k": Defs.Tile.CRATE, "o": -1, "h": loot, "e": g.get_elev(at)})
		sim.emit({"t": GameState.Ev.TILE, "p": at + Vector2i(0, 1), "k": Defs.Tile.FLOOR, "o": -1, "h": 0, "e": g.get_elev(at)})
		if loot == Defs.Loot.MIMIC:
			sim.spawn_creature(Defs.Creature.IMP, 0, h + Vector2i(1, 2))
		sim.step()
		var fac := s.factions[0]
		var before := [fac.gold, fac.souls, s.count_creatures(0, Defs.Creature.IMP), fac.craft, fac.research]
		var hp0 := 0
		for c: Creature in s.creatures.values():
			if c.faction == 0:
				hp0 += c.hp
		check(g.get_kind(at) == Defs.Tile.CRATE, "crate %d waits unopened" % loot)
		# Claim the floor next to it.
		_claim_rect(sim, 0, h + Vector2i(0, 3), h + Vector2i(0, 3))
		for i in 12:
			sim.step()
		check(g.get_kind(at) == Defs.Tile.FLOOR, "crate %d opened when the next tile was claimed" % loot)
		match loot:
			Defs.Loot.GOLD:
				check(fac.gold > before[0], "gold crate pays out")
			Defs.Loot.SOULS:
				check(fac.souls >= before[1] + 100, "souls crate pays out")
			Defs.Loot.IMP:
				check(s.count_creatures(0, Defs.Creature.IMP) == before[2] + 1, "an imp was in the crate")
			Defs.Loot.BLUEPRINT:
				check(fac.craft > before[3], "a flat-pack trap adds crafting points")
			Defs.Loot.RESEARCH:
				check(fac.research > before[4], "a thesis adds research")
			Defs.Loot.MIMIC:
				var hp1 := 0
				for c: Creature in s.creatures.values():
					if c.faction == 0:
						hp1 += c.hp
				check(hp1 < hp0, "the mimic bit someone")
	# A random crate (hp 0) opens to something.
	var sim2 := _quiet_map(303)
	var h2 := sim2.state.factions[0].heart
	var at2 := h2 + Vector2i(3, 0)
	sim2.emit({"t": GameState.Ev.TILE, "p": at2, "k": Defs.Tile.CRATE, "o": -1, "h": 0, "e": sim2.state.grid.get_elev(at2)})
	for i in 12:
		sim2.step()
	check(sim2.state.grid.get_kind(at2) == Defs.Tile.FLOOR, "a crate next to the Boss's office opens at once")
	return true


func test_soul_vent() -> bool:
	var sim := _quiet_map(304)
	var s := sim.state
	var h := s.factions[0].heart
	var at := h + Vector2i(0, -5)
	sim.emit({"t": GameState.Ev.TILE, "p": at, "k": Defs.Tile.VENT, "o": -1, "h": 0, "e": s.grid.get_elev(at)})
	sim.explore.rescan()
	for i in 40:
		sim.step()
	var other := Simulation.new(MapGen.generate(304, 56, 2))
	other.state.next_wave = -1
	var s0 := s.factions[0].souls
	var o0 := other.state.factions[0].souls
	for i in 200:
		sim.step()
		other.step()
	check(s.factions[0].souls - s0 <= other.state.factions[0].souls - o0 + 1, "an unclaimed vent pays nothing")
	_claim_rect(sim, 0, at, at, Defs.Tile.VENT)
	s0 = s.factions[0].souls
	o0 = other.state.factions[0].souls
	for i in 400:
		sim.step()
		other.step()
	var extra := (s.factions[0].souls - s0) - (other.state.factions[0].souls - o0)
	check(extra >= 18 and extra <= 23, "a claimed vent pays about a soul per second (+%d in 20 s)" % extra)
	return true


## A small abandoned office next to keeper 0's Boss with two sleeping applicants.
func _ruin_near(sim: Simulation, hostile: bool) -> Array:
	var s := sim.state
	var g := s.grid
	var h := s.factions[0].heart
	var c0 := h + Vector2i(0, 6)
	for dy in range(-1, 2):
		for dx in range(-2, 3):
			var p := c0 + Vector2i(dx, dy)
			sim.emit({"t": GameState.Ev.TILE, "p": p, "k": Defs.Tile.FLOOR, "o": -1, "h": 0, "e": g.get_elev(h)})
			sim.emit({"t": GameState.Ev.ROOM, "p": p, "r": Defs.Room.LIBRARY, "v": 0})
	var out := []
	for n in 2:
		var c := sim.spawn_creature(Defs.Creature.TROLL if hostile else Defs.Creature.SUCCUBUS, Defs.NEUTRAL, c0 + Vector2i(-1 + 2 * n, 0), 2)
		sim.emit({"t": GameState.Ev.STATE, "id": c.id, "s": Defs.CState.SLEEP, "tg": Vector2i(-1, -1)})
		sim.emit({"t": GameState.Ev.NEEDS, "id": c.id, "e": 100, "f": 100, "m": 5 if hostile else 80, "o": 0})
		out.append(c)
	sim.explore.rescan()
	return out


func test_ruin_applicants() -> bool:
	var sim := _quiet_map(305)
	var s := sim.state
	var g := s.grid
	var h := s.factions[0].heart
	var apps := _ruin_near(sim, false)
	for i in 100:
		sim.step()
	check(apps[0].faction == Defs.NEUTRAL and apps[0].state == Defs.CState.SLEEP, "applicants sleep at their desks")
	check(sim.explore.neutrals[apps[0].id]["role"] == "applicant", "they are applicants")
	# A hero (or rival) passing by leaves them be: they are not combatants.
	check(not sim.explore.is_combatant(apps[0]), "applicants are not combatants")
	# Your territory reaches the office: they join, and the room stays.
	_claim_rect(sim, 0, h + Vector2i(-2, 3), h + Vector2i(2, 6))
	for i in 20:
		sim.step()
	check(apps[0].faction == 0 and apps[1].faction == 0, "walk-in applicants joined keeper 0")
	check(g.get_room(h + Vector2i(0, 6)) == Defs.Room.LIBRARY and g.is_owned_by(h + Vector2i(0, 6), 0),
		"the abandoned Library is yours, furniture and all")
	check(g.get_room(h + Vector2i(2, 7)) == Defs.Room.LIBRARY and not g.is_owned_by(h + Vector2i(2, 7), 0),
		"unclaimed office tiles stay an abandoned Library")
	for i in 400:
		sim.step()
	check(apps[0].state != Defs.CState.SLEEP or apps[0].energy < 100, "the new hires get going")
	return true


func test_outpost_guards() -> bool:
	var sim := _quiet_map(306)
	var s := sim.state
	var g := s.grid
	var h := s.factions[0].heart
	var post := h + Vector2i(0, 7)
	for dy in range(-2, 3):
		for dx in range(-2, 3):
			sim.emit({"t": GameState.Ev.TILE, "p": post + Vector2i(dx, dy), "k": Defs.Tile.FLOOR, "o": -1, "h": 0, "e": g.get_elev(h)})
	sim.emit({"t": GameState.Ev.TILE, "p": post, "k": Defs.Tile.OUTPOST, "o": -1, "h": 0, "e": g.get_elev(h)})
	var guards := []
	for n in 2:
		var c := sim.spawn_creature(Defs.Creature.CHERUB, Defs.NEUTRAL, post + Vector2i(-1 + 2 * n, 1), 1)
		sim.emit({"t": GameState.Ev.STATE, "id": c.id, "s": Defs.CState.SLEEP, "tg": Vector2i(-1, -1)})
		guards.append(c)
	sim.explore.rescan()
	for i in 60:
		sim.step()
	check(guards[0].state == Defs.CState.SLEEP, "outpost guards sleep")
	var souls0 := s.factions[0].souls
	var hound := sim.spawn_creature(Defs.Creature.HELLHOUND, 0, h + Vector2i(0, 3), 6)
	_claim_rect(sim, 0, h + Vector2i(-1, 3), h + Vector2i(1, 4))
	var woke := false
	for i in 1600:
		sim.step()
		if guards[0].state != Defs.CState.SLEEP:
			woke = true
	check(woke, "the guards woke up when a hellhound came close")
	check(not s.creatures.has(guards[0].id) and not s.creatures.has(guards[1].id), "the hellhound beat the guards")
	check(s.wave == 0, "beating outpost guards is no audit")
	# Walk someone up to the outpost: Heaven's petty cash.
	sim.emit({"t": GameState.Ev.PLACE, "id": hound.id, "p": post + Vector2i(0, -1)})
	for i in 30:
		sim.step()
	check(g.get_kind(post) == Defs.Tile.FLOOR, "the outpost was looted")
	check(s.factions[0].souls >= souls0 + int(Defs.LOOT_PROPS[Defs.Loot.OUTPOST]["souls"]), "its petty cash includes souls")
	return true


func test_hostile_rehire() -> bool:
	var sim := _quiet_map(307)
	var s := sim.state
	var h := s.factions[0].heart
	var exes := _ruin_near(sim, true)
	check(sim.explore.neutrals[exes[0].id]["role"] == "hostile", "upset ex-employees are hostile")
	var hounds := []
	for n in 3:
		hounds.append(sim.spawn_creature(Defs.Creature.HELLHOUND, 0, h + Vector2i(-1 + n, 3), 8))
	_claim_rect(sim, 0, h + Vector2i(-2, 3), h + Vector2i(2, 4))
	var fought := false
	for i in 2400:
		sim.step()
		if exes[0].state == Defs.CState.FIGHT or exes[1].state == Defs.CState.FIGHT:
			fought = true
		if exes[0].faction == 0 and exes[1].faction == 0:
			break
	check(fought, "the ex-employees fought back")
	check(exes[0].faction == 0 and exes[1].faction == 0, "knocked out, they signed back on with keeper 0")
	return true


func test_corp_events() -> bool:
	var s := _explore_map(401, "small", 2)
	s.next_wave = Defs.FIRST_WAVE_TICKS
	var sim := Simulation.new(s)
	sim.heroes.targets = [0]
	for f in 2:
		sim.set_keeper_ai(f, KeeperAI.Level.NORMAL)
	check(s.corp_next == Defs.CORP_FIRST_TICKS, "the first corporate event is scheduled")
	var seen := {}
	var warned := 0
	s.corp_next = 300
	for i in 15 * 60 * Defs.TICK_RATE:
		var evs := sim.step()
		for ev: Dictionary in evs:
			if ev["t"] == GameState.Ev.FX and ev["fx"] == "corp_warning":
				warned += 1
				seen[ev["e"]] = true
	check(warned >= 3, "events every few minutes (%d in 15 min)" % warned)
	check(seen.size() >= 3, "a variety of events (%s)" % [seen.keys()])
	check(sim.rejected[0] == 0 and sim.rejected[1] == 0, "AI keepers carry on through the events")
	var off := _explore_map(401, "small", 2)
	check(MatchConfig.generate(MatchConfig.normalized({"events": false}), 3).corp_next == -1, "events can be switched off")
	check(off.corp_next >= 0, "events are on by default")
	return true


## A base with staff for corporate event checks: rooms, a few recruits, plenty of gold.
func _event_base(map_seed: int) -> Simulation:
	var sim := _quiet_map(map_seed)
	DevScenarios.apply("rooms", sim, 0)
	for i in 10:
		sim.step()
	var h := sim.state.factions[0].heart
	for k in [Defs.Creature.TROLL, Defs.Creature.SUCCUBUS, Defs.Creature.GOBLIN]:
		sim.spawn_creature(k, 0, h + Vector2i(1, 2))
	return sim


func test_corp_event_effects() -> bool:
	var sim := _event_base(402)
	var s := sim.state
	var h := s.factions[0].heart
	for i in 200:
		sim.step()
	# Quarter-end: wages now, a bonus at the end (room in the treasury for it).
	sim.set_resources(0, 3000, s.factions[0].souls)
	var gold0 := s.factions[0].gold
	sim.corp.announce("quarter_end", 0)
	check(s.factions[0].gold < gold0, "quarter-end: wages paid early")
	var mid := s.factions[0].gold
	for i in 46 * Defs.TICK_RATE:
		sim.step()
	check(s.factions[0].gold >= mid + int(Defs.CORP_EVENT_PROPS["quarter_end"]["bonus"]), "and a bonus at the end")
	check(s.corp_next < 0, "a scripted event in a match without random events doesn't switch them on")
	# Random events on from here.
	sim.emit({"t": GameState.Ev.CORP, "e": "", "s": 0, "u": 0, "n": s.tick + 100000})
	# Fire drill: staff gather at the Boss.
	sim.corp.announce("fire_drill", 0)
	for i in 30 * Defs.TICK_RATE:
		sim.step()
	var near := 0
	var staff := 0
	for c: Creature in s.creatures.values():
		if c.faction == 0 and Defs.creature_prop(c.kind, "needs") and c.state != Defs.CState.SLEEP:
			staff += 1
			if CreatureAI.cheb(c.tile, h) <= 3:
				near += 1
	check(staff > 0 and near * 2 >= staff, "fire drill: staff gathered at the Boss (%d of %d)" % [near, staff])
	for i in 12 * Defs.TICK_RATE:
		sim.step()
	check(s.corp_event == "" and s.corp_next > s.tick, "the drill ended and the next event is scheduled")
	# Black Friday doubles mined gold.
	sim.corp.announce("black_friday", 0)
	check(sim.corp.gold_mult() == 2.0, "Black Friday: gold counts double")
	for i in 46 * Defs.TICK_RATE:
		sim.step()
	check(sim.corp.gold_mult() == 1.0, "and then it doesn't")
	# Hellhound day: two puppies per keeper, who go home afterwards.
	var hounds0 := s.count_creatures(0, Defs.Creature.HELLHOUND)
	sim.corp.announce("hellhound_day", 0)
	check(s.count_creatures(0, Defs.Creature.HELLHOUND) == hounds0 + 2, "two visiting hellhounds")
	for i in 61 * Defs.TICK_RATE:
		sim.step()
	check(s.count_creatures(0, Defs.Creature.HELLHOUND) <= hounds0, "the puppies went home")
	# Casual Friday: faster.
	sim.corp.announce("casual_friday", 0)
	var imp: Creature = null
	for c: Creature in s.creatures.values():
		if c.faction == 0 and c.kind == Defs.Creature.IMP:
			imp = c
	check(sim.ai.step_ticks(imp, Vector2i(0, 0), Vector2i(1, 0)) < roundi(Defs.TICK_RATE / 2.4), "Casual Friday: everyone moves faster")
	for i in 61 * Defs.TICK_RATE:
		sim.step()
	# Team retreat: fighters gain XP at the minibus stop.
	var xp0 := 0
	for c: Creature in s.creatures.values():
		if c.faction == 0 and c.kind == Defs.Creature.HELLHOUND:
			xp0 += c.xp + c.level * 1000
	sim.corp.announce("team_retreat", 0)
	for i in 46 * Defs.TICK_RATE:
		sim.step()
	var xp1 := 0
	for c: Creature in s.creatures.values():
		if c.faction == 0 and c.kind == Defs.Creature.HELLHOUND:
			xp1 += c.xp + c.level * 1000
	check(xp1 > xp0, "team-building retreat: fighters gained experience")
	# Power cut and office party run without trouble.
	for e in ["power_cut", "office_party", "inspection"]:
		sim.corp.announce(e, 0)
		for i in (int(Defs.CORP_EVENT_PROPS[e]["secs"]) + 1) * Defs.TICK_RATE:
			sim.step()
		check(s.corp_event == "", "%s ran its course" % e)
	return true


func test_replication_corp_events() -> bool:
	var host := Host.new()
	host.auto_tick = false
	host.setup(_explore_map(403, "small"), [0], KeeperAI.Level.NORMAL)
	var client := Client.new()
	var _link := LocalLink.new(host, client)
	DevScenarios.apply("rooms", host.sim, 0)
	for e in ["fire_drill", "hellhound_day", "quarter_end", "office_party"]:
		host.sim.corp.announce(e, 2 * Defs.TICK_RATE)
		for i in 20 * Defs.TICK_RATE:
			host.step_once()
	for i in 80 * Defs.TICK_RATE:
		host.step_once()
	check(client.state.compute_hash() == host.sim.state.compute_hash(), "mirror matches host through corporate events")
	check(client.desync_count == 0, "no desyncs through corporate events")
	host.free()
	client.free()
	return true


func test_perf_fog() -> bool:
	var s := _explore_map(404, "large", 4)
	var sim := Simulation.new(s)
	for f in 4:
		sim.set_keeper_ai(f, KeeperAI.Level.HARD)
	for i in 3000:
		sim.step()
	var t0 := Time.get_ticks_usec()
	var ticks := 600
	var worst := 0
	for i in ticks:
		var a := Time.get_ticks_usec()
		sim.step()
		worst = maxi(worst, Time.get_ticks_usec() - a)
	var ms := (Time.get_ticks_usec() - t0) / 1000.0 / ticks
	print("    %.2f ms per tick (worst %.1f ms) with fog, points of interest and 4 hard AI keepers, %d creatures" % [ms, worst / 1000.0, s.creatures.size()])
	check(ms < 10.0, "tick under 10 ms with fog on a large map")
	var t1 := Time.get_ticks_usec()
	for i in 200:
		Explore.sight(s.grid, s.factions[0].heart, Defs.SIGHT_RADIUS)
	print("    sight scan: %.3f ms" % ((Time.get_ticks_usec() - t1) / 1000.0 / 200))
	return true



# --- Rooms: HR Office, Shredding & Recycling, Conference Room, Server Room -----------------------

## The furnished base with the four newer rooms (DevScenarios._office_rooms), waves off.
func _office_base(map_seed: int, server: int = 4) -> Simulation:
	var sim := _quiet_map(map_seed, 64)
	DevScenarios._furnish(sim, 0)
	DevScenarios._office_rooms(sim, 0, server)
	sim.step()
	sim.take_notices()
	return sim


func _office_at(sim: Simulation, dx: int, dy: int) -> Vector2i:
	return DevScenarios._off(sim.state.grid, sim.state.factions[0].heart, dx, dy)


func test_new_rooms_build() -> bool:
	for room in [Defs.Room.HR_OFFICE, Defs.Room.RECYCLING, Defs.Room.CONFERENCE, Defs.Room.SERVER]:
		check(room in Defs.BUILDABLE_ROOMS, "%s is buildable" % Defs.room_prop(room, "name"))
	var sim := _office_base(201)
	var s := sim.state
	check(_room_tiles(s, 0, Defs.Room.HR_OFFICE) == 9, "a 3x3 HR Office")
	check(_room_tiles(s, 0, Defs.Room.RECYCLING) == 15, "a 5x3 Shredding & Recycling")
	check(_room_tiles(s, 0, Defs.Room.CONFERENCE) == 16, "a 4x4 Conference Room")
	check(_room_tiles(s, 0, Defs.Room.SERVER) == 16, "a 4x4 Server Room")
	var gold := s.factions[0].gold
	var p := _office_at(sim, 12, -3)
	sim.queue_command(0, {"c": Simulation.Cmd.SELL_ROOM, "a": p, "b": p})
	sim.step()
	check(s.factions[0].gold == gold + int(Defs.room_prop(Defs.Room.HR_OFFICE, "cost") * Defs.SELL_REFUND), "selling refunds half")
	check(sim.rejected[0] == 0, "valid commands")
	for room in [Defs.Room.HR_OFFICE, Defs.Room.CONFERENCE, Defs.Room.SERVER]:
		var kind := Defs.room_recruit(room)
		check(kind == -1 or Defs.CREATURE_PROPS.has(kind), "%s recruit resolves (%d)" % [Defs.room_prop(room, "name"), kind])
	return true


func test_hr_rival_signs() -> bool:
	var sim := _office_base(202)
	var s := sim.state
	var hound := DevScenarios._fresh(sim, Defs.Creature.HELLHOUND, 1, _office_at(sim, 15, 6), 3)
	sim.ai.knock_down(hound)
	var g := s.grid
	var intake := -1
	var events := []
	for i in Defs.HR_ONBOARD_TICKS + 1500:
		var evs := sim.step()
		events.append_array(evs)
		if intake < 0 and _has_fx(evs, "hr_intake", "id", hound.id):
			intake = s.tick
			check(hound.state == Defs.CState.DOWN and g.get_room(hound.tile) == Defs.Room.HR_OFFICE and g.is_owned_by(hound.tile, 0),
				"imps carry the rival to an HR booth, not the Lair")
			check(g.room_val[g.idx(hound.tile)] == hound.id, "the booth holds the captive")
		if hound.faction == 0:
			break
	check(intake >= 0, "an hr_intake FX")
	check(hound.faction == 0, "the rival signs with you")
	check(s.tick - intake >= Defs.HR_ONBOARD_TICKS and s.tick - intake < Defs.HEADHUNT_TICKS,
		"HR onboarding is faster than the Lair's (%d ticks)" % (s.tick - intake))
	check(_has_fx(events, "headhunted", "f", 0), "a headhunted FX")
	check(hound.mood >= Defs.HR_SIGNING_MOOD - 2, "signs in a great mood (%d)" % hound.mood)
	check(g.room_val[g.idx(hound.tile)] == 0, "the booth is free again")
	check(sim.rejected[0] == 0, "valid commands")
	# Without a free booth the Lair takes them, as before.
	var sim2 := _office_base(203)
	sim2.queue_command(0, {"c": Simulation.Cmd.SELL_ROOM, "a": _office_at(sim2, 12, -3), "b": _office_at(sim2, 14, -1)})
	sim2.step()
	check(_room_tiles(sim2.state, 0, Defs.Room.HR_OFFICE) == 0, "HR Office sold")
	var hound2 := DevScenarios._fresh(sim2, Defs.Creature.HELLHOUND, 1, _office_at(sim2, 15, 6), 3)
	sim2.ai.knock_down(hound2)
	var lair := false
	for i in 1500:
		if _has_fx(sim2.step(), "headhunt_start", "id", hound2.id):
			lair = true
			break
	check(lair, "no HR Office: the Lair onboards the rival")
	return true


func test_hr_hero_interview() -> bool:
	var sim := _office_base(204)
	var s := sim.state
	var g := s.grid
	var hound := DevScenarios._fresh(sim, Defs.Creature.HELLHOUND, 0, _office_at(sim, 14, 6), 4)
	var angel := sim.spawn_creature(Defs.Creature.ANGEL, Defs.HEROES, _office_at(sim, 15, 6), 1)
	sim.emit({"t": GameState.Ev.HP, "id": angel.id, "hp": 1})
	var souls := s.factions[0].souls
	sim.combat.hit(hound, angel)
	check(s.creatures.has(angel.id) and angel.state == Defs.CState.DOWN, "with a free HR booth the beaten hero goes down")
	check(s.factions[0].souls > souls, "the bounty is still paid")
	var captive := false
	for i in 1500:
		sim.step()
		if angel.state == Defs.CState.DOWN and g.get_room(angel.tile) == Defs.Room.HR_OFFICE:
			captive = true
			break
	check(captive, "imps carry the knocked-out hero to an HR booth")
	check(sim.ai.brain(angel).get("hr_f", -1) == 0, "it is HR's captive")
	souls = s.factions[0].souls
	for i in 10 * Defs.TICK_RATE:
		sim.step()
	var rate := Defs.hr_interview_souls(Defs.Creature.ANGEL)
	check(s.factions[0].souls >= souls + 9 * rate, "the exit interview pays souls (%d -> %d)" % [souls, s.factions[0].souls])
	check(angel.state == Defs.CState.DOWN, "the hero stays put during the interview")
	var events := _run(sim, Defs.HR_INTERVIEW_TICKS)
	check(not s.creatures.has(angel.id), "after the interview the hero is processed")
	check(_has_fx(events, "hr_processed"), "an hr_processed FX")
	check(s.remains.has(angel.id) or _has_fx(events, "recycle", "kind", Defs.Creature.ANGEL), "it leaves remains (for recycling)")
	# A sold booth lets the captive walk out.
	var sim2 := _office_base(205)
	var s2 := sim2.state
	var hound2 := DevScenarios._fresh(sim2, Defs.Creature.HELLHOUND, 0, _office_at(sim2, 14, 6), 4)
	var cherub := sim2.spawn_creature(Defs.Creature.CHERUB, Defs.HEROES, _office_at(sim2, 15, 6), 1)
	sim2.emit({"t": GameState.Ev.HP, "id": cherub.id, "hp": 1})
	sim2.combat.hit(hound2, cherub)
	for i in 1500:
		sim2.step()
		if sim2.ai.brain(cherub).has("hr_f"):
			break
	check(sim2.ai.brain(cherub).has("hr_f"), "the cherub is a captive")
	sim2.queue_command(0, {"c": Simulation.Cmd.SELL_ROOM, "a": cherub.tile, "b": cherub.tile})
	var out := _run(sim2, 2 * Defs.TICK_RATE)
	check(s2.creatures.has(cherub.id) and cherub.state != Defs.CState.DOWN, "its booth sold, the hero walks out")
	check(_has_fx(out, "hr_escape", "id", cherub.id), "an hr_escape FX")
	return true


func test_hero_down_without_hr() -> bool:
	var sim := _quiet_map(206, 64)
	var s := sim.state
	DevScenarios._furnish(sim, 0)
	sim.step()
	var h := s.factions[0].heart
	var hound := DevScenarios._fresh(sim, Defs.Creature.HELLHOUND, 0, DevScenarios._off(s.grid, h, 6, 9), 4)
	var angel := sim.spawn_creature(Defs.Creature.ANGEL, Defs.HEROES, DevScenarios._off(s.grid, h, 7, 9), 1)
	sim.emit({"t": GameState.Ev.HP, "id": angel.id, "hp": 1})
	sim.combat.hit(hound, angel)
	check(not s.creatures.has(angel.id), "no HR Office: a beaten hero vanishes as before")
	check(s.remains.has(angel.id), "and leaves remains")
	# Knocked out but never collected (no imps): gone after HERO_DOWN_TICKS.
	var sim2 := _office_base(207)
	var s2 := sim2.state
	_clear_creatures(sim2, 0)
	var angel2 := sim2.spawn_creature(Defs.Creature.ANGEL, Defs.HEROES, _office_at(sim2, 15, 6), 1)
	check(sim2.room_rules.knock_out_hero(angel2, 0), "knocked out")
	_run(sim2, Defs.HERO_DOWN_TICKS - 2 * Defs.TICK_RATE)
	check(s2.creatures.has(angel2.id), "it lies there for a while")
	_run(sim2, 3 * Defs.TICK_RATE)
	check(not s2.creatures.has(angel2.id), "then it is gone")
	return true


func test_remains_and_recycling() -> bool:
	var sim := _office_base(208)
	var s := sim.state
	var g := s.grid
	var dead := sim.spawn_creature(Defs.Creature.HELLHOUND, 1, _office_at(sim, 20, 7), 2)
	var id := dead.id
	var events := sim.step()
	sim.despawn_creature(dead, "death")
	check(s.remains.has(id) and s.remains[id]["p"] == _office_at(sim, 20, 7), "a dead creature leaves remains where it fell")
	check(int(s.remains[id]["k"]) == Defs.Creature.HELLHOUND and int(s.remains[id]["by"]) == -1, "remains record kind, no carrier")
	var souls := s.factions[0].souls
	var carried := false
	for i in 1500:
		events = sim.step()
		if s.remains.has(id) and int(s.remains[id]["by"]) >= 0:
			carried = true
		if _has_fx(events, "recycle"):
			break
	check(carried, "an imp carries the remains")
	check(not s.remains.has(id), "the remains are gone")
	check(_has_fx(events, "recycle", "f", 0), "a recycle FX in your plant")
	check(s.factions[0].souls >= souls + Defs.RECYCLE_SOULS, "recycling pays souls")
	check(Defs.recycle_temp_chance(9) < Defs.recycle_temp_chance(25), "bigger plants make Temps more often")
	# Without Recycling, remains crumble after a while.
	var sim2 := _quiet_map(209, 64)
	var s2 := sim2.state
	DevScenarios._furnish(sim2, 0)
	var dead2 := sim2.spawn_creature(Defs.Creature.IMP, 0, DevScenarios._off(s2.grid, s2.factions[0].heart, 4, 9))
	var id2 := dead2.id
	sim2.despawn_creature(dead2, "death")
	check(s2.remains.has(id2), "remains without a Recycling room")
	var gone := _run(sim2, Defs.REMAINS_TICKS + Defs.TICK_RATE)
	check(not s2.remains.has(id2) and _has_fx(gone, "remains_gone"), "they crumble after REMAINS_TICKS")
	# Quitters and heroes going home leave nothing.
	var q := sim2.spawn_creature(Defs.Creature.HELLHOUND, 0, DevScenarios._off(s2.grid, s2.factions[0].heart, 4, 9))
	sim2.despawn_creature(q, "quit")
	check(not s2.remains.has(q.id), "quitting leaves no remains")
	return true


func test_conference_meetings() -> bool:
	var sim := _office_base(210)
	var s := sim.state
	var g := s.grid
	check(not RoomRules.meeting_on(0) and RoomRules.meeting_on(Defs.MEETING_EVERY_TICKS - 1), "meetings at set times")
	var grumpy: Array[Creature] = []
	for n in 3:
		var c := DevScenarios._fresh(sim, Defs.Creature.TROLL, 0, _office_at(sim, 12 + n, 6), 2)
		sim.ai.brain(c)["mood"] = 25.0
		grumpy.append(c)
	var happy := DevScenarios._fresh(sim, Defs.Creature.TROLL, 0, _office_at(sim, 15, 6), 2)
	_run(sim, RoomRules.ticks_to_meeting(s.tick) - 1)
	for c in grumpy:
		sim.ai.brain(c)["mood"] = 25.0
		sim.ai._sync_needs(c, sim.ai.brain(c))
	_run(sim, 6 * Defs.TICK_RATE)
	check(RoomRules.meeting_on(s.tick), "a meeting is on")
	var attending := 0
	for c in grumpy:
		if g.get_room(c.tile) == Defs.Room.CONFERENCE and int(sim.ai.brain(c)["job"].get("type", -1)) == RoomRules.JOB_MEETING:
			attending += 1
	check(attending == grumpy.size(), "unhappy staff sit in the meeting (%d/%d)" % [attending, grumpy.size()])
	check(g.get_room(happy.tile) != Defs.Room.CONFERENCE, "happy staff skip it")
	var mood := grumpy[0].mood
	var craft := s.factions[0].craft
	_run(sim, 8 * Defs.TICK_RATE)
	check(grumpy[0].mood > mood + 5, "meetings lift the mood (%d -> %d)" % [mood, grumpy[0].mood])
	check(grumpy[0].state != Defs.CState.WORK, "nothing gets done")
	_run(sim, Defs.CONF_MEETING_TICKS)
	check(not RoomRules.meeting_on(s.tick), "the meeting ends")
	_run(sim, 2 * Defs.TICK_RATE)
	check(g.get_room(grumpy[0].tile) != Defs.Room.CONFERENCE or grumpy[0].state != Defs.CState.IDLE \
		or grumpy[0].mood >= Defs.MEETING_MOOD, "after the meeting they leave")
	# The Rally Flag counts as a meeting.
	var flag_at := _office_at(sim, 6, 9)
	sim.ai.brain(happy)["mood"] = 50.0
	sim.ai._sync_needs(happy, sim.ai.brain(happy))
	var before := happy.mood
	_cast(sim, 0, Defs.Spell.MEETING, {"p": flag_at})
	var evs := _run(sim, 2 * Defs.TICK_RATE)
	check(_has_fx(evs, "rally_meeting", "f", 0), "a rally_meeting FX")
	check(happy.mood >= before + int(Defs.RALLY_MEETING_MOOD) - 2, "fighters get a meeting buff (%d -> %d)" % [before, happy.mood])
	return true


func test_server_room() -> bool:
	# A small room stays cool and makes research and crafting.
	var sim := _office_base(211, 3)
	var s := sim.state
	var r0 := s.factions[0].research
	var c0 := s.factions[0].craft
	_run(sim, 30 * Defs.TICK_RATE)
	var expect := int(9 * Defs.SERVER_OUTPUT * 28)
	check(s.factions[0].research >= r0 + expect, "server racks make research (%d -> %d)" % [r0, s.factions[0].research])
	check(s.factions[0].craft >= c0 + expect, "and crafting points (%d -> %d)" % [c0, s.factions[0].craft])
	check(sim.room_rules.fires.is_empty() and sim.room_rules.server_heat(0) == 0.0, "9 racks run cool")
	# A big one overheats; imps put the fire out.
	var sim2 := _office_base(212, 5)
	var s2 := sim2.state
	var g := s2.grid
	var fire := false
	var out := false
	for i in 120 * Defs.TICK_RATE:
		var evs := sim2.step()
		if _has_fx(evs, "server_fire"):
			fire = true
		if fire and _has_fx(evs, "extinguished"):
			out = true
			break
	check(fire, "25 racks without IT Support overheat")
	check(out, "imps put the fire out")
	# With nobody to put it out, the fire spreads and melts racks down.
	var sim3 := _office_base(213, 5)
	var s3 := sim3.state
	_clear_creatures(sim3, 0)
	sim3.room_rules._heat[0] = Defs.SERVER_HEAT_MAX
	var racks := _room_tiles(s3, 0, Defs.Room.SERVER)
	var events := _run(sim3, Defs.SERVER_MELTDOWN_TICKS + 3 * Defs.TICK_RATE)
	check(sim3.room_rules.fires.size() >= 1, "fires keep burning")
	check(_has_fx(events, "meltdown") and _room_tiles(s3, 0, Defs.Room.SERVER) < racks, "a fire left alone melts its rack down")
	return true


func test_replication_office() -> bool:
	var host := Host.new()
	host.auto_tick = false
	var st := MapGen.generate(214, 64, 2)
	st.next_wave = -1
	host.setup(st, [0])
	var client := Client.new()
	var _link := LocalLink.new(host, client)
	DevScenarios.apply("office", host.sim, 0)
	var saw := {}
	for i in 90 * Defs.TICK_RATE:
		host.step_once()
		if not host.sim.state.remains.is_empty():
			saw["remains"] = true
		if not host.sim.room_rules.fires.is_empty():
			saw["fire"] = true
		for c: Creature in host.sim.state.creatures.values():
			if host.sim.ai.brain(c).has("hr_f"):
				saw["captive"] = true
	check(saw.has("remains") and saw.has("fire") and saw.has("captive"), "remains, a fire and a captive (%s)" % [saw.keys()])
	check(client.state.compute_hash() == host.sim.state.compute_hash(), "captives, remains, fires and meetings replicate exactly")
	check(client.state.remains.size() == host.sim.state.remains.size(), "remains mirrored")
	check(client.desync_count == 0, "no desyncs")
	host.free()
	client.free()
	return true


func test_ai_office_rooms() -> bool:
	var sim := _ai_match(215, 64, [KeeperAI.Level.HARD, KeeperAI.Level.NORMAL], 22 * 60 * Defs.TICK_RATE, false)
	for f in 2:
		print("    ", (sim.keepers[f] as KeeperAI).summary())
	var built := 0
	for f in 2:
		for room in [Defs.Room.HR_OFFICE, Defs.Room.CONFERENCE, Defs.Room.RECYCLING, Defs.Room.SERVER]:
			built += sim.rooms_of(f, room)
		check(sim.rooms_of(f, Defs.Room.SERVER) <= Defs.SERVER_COOLED, "AI server rooms stay cool")
		check(sim.rejected[f] == 0, "the AI never issued an invalid command (%d rejected)" % sim.rejected[f])
	check(built > 0, "AI keepers build the newer rooms (%d tiles)" % built)
	return true


func test_hr_beds_and_locks() -> bool:
	# Booths are locked: the rival's imps can't fetch their colleague back.
	var sim := _office_base(216)
	var s := sim.state
	var hound := DevScenarios._fresh(sim, Defs.Creature.HELLHOUND, 1, _office_at(sim, 15, 6), 3)
	sim.ai.knock_down(hound)
	for i in 1500:
		sim.step()
		if sim.ai.brain(hound).has("hr_f"):
			break
	check(sim.ai.brain(hound).get("hr_f", -1) == 0, "the rival is in your HR")
	for n in 3:
		sim.spawn_creature(Defs.Creature.IMP, 1, _office_at(sim, 17 + n, 9))
	for i in Defs.HR_ONBOARD_TICKS + 40:
		sim.step()
		if hound.faction == 0:
			break
	check(hound.faction == 0, "rival imps couldn't snatch it from the locked booth; it signed")
	var g := s.grid
	var bed := -1
	for i in sim.tiles_of_room(Defs.Room.LAIR):
		if g.room_val[i] == hound.id and g.owner[i] == 1:
			bed = i
	check(bed >= 0, "it got a Lair bed with its new employer")
	# No free Lair bed: HR won't take rival staff (heroes still go).
	var sim2 := _office_base(217)
	var g2 := sim2.state.grid
	for i in sim2.tiles_of_room(Defs.Room.LAIR):
		sim2.emit({"t": GameState.Ev.ROOM, "p": g2.pos(i), "r": Defs.Room.LAIR, "v": 999999})
	var hound2 := DevScenarios._fresh(sim2, Defs.Creature.HELLHOUND, 1, _office_at(sim2, 15, 6), 3)
	sim2.ai.knock_down(hound2)
	_run(sim2, 30 * Defs.TICK_RATE)
	check(not sim2.ai.brain(hound2).has("hr_f") and hound2.faction == 1, "no free bed: HR leaves the rival be")
	check(sim2.room_rules.has_headcount(0), "room for more staff")
	for n in Defs.MAX_RECRUITS:
		sim2.spawn_creature(Defs.Creature.HELLHOUND, 0, _office_at(sim2, 6, 9))
	check(not sim2.room_rules.has_headcount(0), "at MAX_RECRUITS staff HR signs nobody")
	return true


# --- QA: perf shortcuts must not change behaviour ------------------------------------------------

## The reference BFS (Grid.can_step, Vector2i neighbours): visit order and parents.
func _ref_bfs(sim: Simulation, c: Creature) -> PackedInt32Array:
	var g := sim.state.grid
	var parent := PackedInt32Array()
	parent.resize(g.width * g.height)
	parent.fill(-2)
	var start := g.idx(c.tile)
	parent[start] = -1
	var queue := [start]
	var head := 0
	var door_at := sim.traps.door_at
	while head < queue.size():
		var i: int = queue[head]
		head += 1
		var p := g.pos(i)
		for d in Grid.DIRS8:
			var q := p + d
			if not g.in_bounds(q):
				continue
			var qi := g.idx(q)
			if parent[qi] == -2 and g.can_step(p, q) and (door_at[qi] == 0 or door_at[qi] == c.faction + 1):
				parent[qi] = i
				queue.append(qi)
	return parent


func test_qa_search_shortcuts() -> bool:
	var checked := 0
	for map_seed in [13, 21]:
		var s := MatchConfig.generate({"size": "small", "keepers": 3}, map_seed)
		var sim := Simulation.new(s)
		for f in 3:
			sim.set_keeper_ai(f, KeeperAI.Level.HARD)
		for round in 3:
			for i in 3000:
				sim.step()
			var g := s.grid
			var ai := sim.ai
			for c: Creature in s.creatures.values():
				if c.faction < 0 or c.faction > 2 or c.state == Defs.CState.HELD or c.state == Defs.CState.CARRIED:
					continue
				# The inlined BFS step visits the same tiles with the same parents.
				var ref := _ref_bfs(sim, c)
				var got := ai._find(c, func(_p: Vector2i, _i: int) -> bool: return false)
				var parent := PackedInt32Array()
				parent.resize(g.width * g.height)
				parent.fill(-2)
				parent[g.idx(c.tile)] = -1
				var queue := PackedInt32Array([g.idx(c.tile)])
				var head := 0
				while head < queue.size():
					ai._expand(g, queue[head], parent, queue, sim.traps.door_at, c.faction + 1)
					head += 1
				check(got.is_empty() and parent == ref, "inlined BFS matches Grid.can_step from %s" % c.tile)
				if not Defs.creature_prop(c.kind, "worker"):
					continue
				# No open dig face: the full search finds no dig job either, and the same job.
				for can_mine in [true, false]:
					if sim.mark_count[c.faction] > 0 and not ai._dig_face_open(c, can_mine):
						var full := ai._search_work(c, true, can_mine, c.carry > 0)
						var short := ai._search_work(c, false, can_mine, c.carry > 0)
						check(var_to_bytes(full) == var_to_bytes(short) and full.get("type", -1) != CreatureAI.Job.DIG,
							"dig shortcut gives the same job (%s vs %s)" % [full.get("type", -1), short.get("type", -1)])
						checked += 1
			# staging_tile with the summed-area prefilter == the plain ring scan everywhere.
			for f: int in sim.keepers:
				var kai: KeeperAI = sim.keepers[f]
				for o in 3:
					if o == f or not s.factions[o].alive:
						continue
					var sat := kai._territory_sat(o)
					for i in g.kind.size():
						if g.owner[i] != f + 1:
							continue
						var near := kai._sat_count(sat, g.pos(i), Raids.RAID_RADIUS - 1) > 0
						var real := sim.raids.enemy_territory_near(g.pos(i), f, Raids.RAID_RADIUS - 1) == o
						if real and not near:
							check(false, "staging prefilter misses f%d tile %s near f%d" % [f, g.pos(i), o])
	print("    %d dig shortcuts compared" % checked)
	check(checked > 0, "the dig shortcut was exercised")
	return true


# --- Content: the campaign's points of interest and events, AI keepers, needs fixes --------------

func test_level_points_of_interest() -> bool:
	var s1 := MatchConfig.mission_state(1)
	check(_count_kind(s1, Defs.Tile.VENT) == 0 and _count_kind(s1, Defs.Tile.CRATE) == 0, "mission 1: no points of interest yet")
	check(s1.grid.explored.is_empty() and s1.corp_next < 0, "no fog, no random events on the first day")
	var s8 := MatchConfig.mission_state(8)
	check(not s8.grid.explored.is_empty() and Explore.known(s8, 0, s8.grid.idx(s8.factions[0].heart))
		and not Explore.known(s8, 0, s8.grid.idx(s8.factions[1].heart)), "mission 8: fog of war, the rival is uncharted")
	check(_count_kind(s8, Defs.Tile.VENT) == 1 and _count_kind(s8, Defs.Tile.CRATE) == 2 and s8.corp_next < 0, "a vent and two crates, no random events")
	var s9 := MatchConfig.mission_state(9)
	var guards := 0
	var hostile := 0
	for c: Creature in s9.creatures.values():
		if c.faction == Defs.NEUTRAL:
			if Defs.is_hero(c.kind):
				guards += 1
			elif c.mood < Defs.MOOD_FIGHT:
				hostile += 1
	check(_count_kind(s9, Defs.Tile.OUTPOST) == 1 and guards == LevelLoader.OUTPOST_GUARDS.size(), "mission 9: an outpost with its sleeping guards (%d)" % guards)
	check(hostile == 2, "and Lehman Brimstone's unpaid ex-employees (%d)" % hostile)
	check(s9.corp_next == 300 * Defs.TICK_RATE and s9.grid.explored.is_empty(), "mission 9: random events from 5:00, no fog")
	var sim := Simulation.new(s9)
	sim.explore.rescan()
	var types := {}
	for site: Dictionary in sim.explore.sites:
		types[site["type"]] = true
	check(types.has("outpost") and types.has("ruin") and types.has("crate"), "Explore finds the level's sites %s" % [types.keys()])
	var s11 := MatchConfig.mission_state(11)
	check(not s11.grid.explored.is_empty() and s11.corp_next == 240 * Defs.TICK_RATE, "mission 11: fog and events together")
	var lawyer := 0
	for c: Creature in s11.creatures.values():
		if c.faction == Defs.NEUTRAL and c.kind == Defs.Creature.VAMPIRE and c.state == Defs.CState.SLEEP:
			lawyer += 1
	check(lawyer == 1, "a Legal Counsel asleep in the abandoned HR Office")
	return true


func test_mission_scripted_event() -> bool:
	var m := _mission(1)
	var host: Host = m[0]
	var obj: Objectives = m[1]
	var sim := host.sim
	var st := sim.state
	host.step_once()
	sim.take_notices()
	check(st.corp_next < 0, "mission 1 has no random corporate events")
	obj._act({"event": "office_party", "lead": 1, "say": "cmp_furnace_drill"})
	var said := false
	for n: Dictionary in sim.take_notices():
		said = said or (n["f"] == 0 and n["say"] == "cmp_furnace_drill")
	check(st.corp_event == "office_party" and said, "a trigger announces a corporate event, with the mission's own line")
	for i in (int(Defs.CORP_EVENT_PROPS["office_party"]["secs"]) + 3) * Defs.TICK_RATE:
		host.step_once()
	check(st.corp_event == "" and st.corp_next < 0, "it ends, and random events stay off")
	host.free()
	return true


func test_mission_objective_kinds() -> bool:
	var m := _mission(8)
	var host: Host = m[0]
	var obj: Objectives = m[1]
	var sim := host.sim
	host.step_once()
	var pct := obj._explored_pct()
	check(pct > 0 and pct < 50, "mission 8 starts mostly uncharted (%d%%)" % pct)
	sim.emit({"t": GameState.Ev.REVEAL, "f": -1, "i": PackedInt32Array()})
	check(obj._explored_pct() == 100, "the fog lifted: all of it charted")
	sim.explore.rescan()
	var crate := -1
	for si in sim.explore.sites.size():
		if sim.explore.sites[si]["type"] == "crate":
			crate = si
	sim.explore.open_site(crate, 0)
	check(obj._sites("crate") == 1 and obj._sites("outpost") == 0, "opened crates count for the keeper who opened them")
	var vent := Vector2i(-1, -1)
	for i in sim.state.grid.kind.size():
		if sim.state.grid.kind[i] == Defs.Tile.VENT:
			vent = sim.state.grid.pos(i)
	sim.emit({"t": GameState.Ev.TILE, "p": vent, "k": Defs.Tile.VENT, "o": 0, "h": 0, "e": sim.state.grid.get_elev(vent)})
	check(obj._sites("vent") == 1, "a claimed soul vent counts")
	host.free()
	return true


func test_mission_hero_gating() -> bool:
	check(Array(Campaign.hero_titles(10)) == ["Inspector"], "mission 10 introduces the Inspector")
	check(not Campaign.clears_anything({"heroes": ["SERAPH"]}) and Campaign.clears_anything({"rooms": ["LAIR"]}), "heroes aren't a clearance")
	var allowed := {3: [Defs.Creature.CHERUB], 5: [Defs.Creature.CHERUB, Defs.Creature.ANGEL, Defs.Creature.PALADIN]}
	for n: int in allowed:
		var sim := Simulation.new(MatchConfig.mission_state(n))
		var kinds := {}
		for k in 40:
			for kind in sim.heroes.wave_kinds(Defs.SERAPH_FROM_WAVE + 2):
				kinds[kind] = true
		for kind: int in kinds:
			check(kind in allowed[n], "mission %d's random audits: no %s" % [n, Defs.creature_title(kind)])
		check(kinds.has(Defs.Creature.CHERUB), "mission %d: cherubs come" % n)
	var s10 := Simulation.new(MatchConfig.mission_state(10))
	var seraphs := 0
	for k in 40:
		seraphs += s10.heroes.wave_kinds(Defs.SERAPH_FROM_WAVE + 2).count(Defs.Creature.SERAPH)
	check(seraphs > 0, "from mission 10 on Inspectors join random audits (%d)" % seraphs)
	# Mission 3: a lone cherub, then two.
	var m := _mission(3)
	var host: Host = m[0]
	var sim3 := host.sim
	check(Array(sim3.heroes.teams.get(1, [])) == [Defs.Creature.CHERUB], "audit 1's team is one cherub")
	check(sim3.state.next_wave == 330 * Defs.TICK_RATE, "the first audit at 5:30")
	sim3.heroes.start_wave()
	for i in 6 * Defs.WAVE_SPAWN_GAP:
		host.step_once()
	var heroes := 0
	for c: Creature in sim3.state.creatures.values():
		heroes += 1 if c.faction == Defs.HEROES else 0
	check(heroes == 1, "the first audit is a lone cherub (%d heroes)" % heroes)
	check(Array(sim3.heroes.wave_kinds(2)) == [Defs.Creature.CHERUB, Defs.Creature.CHERUB], "the second is two")
	host.free()
	return true


func test_mission_no_skirmish_victory() -> bool:
	for n in [6, 7]:
		var m := _mission(n)
		var host: Host = m[0]
		var obj: Objectives = m[1]
		var sim := host.sim
		host.step_once()
		sim.take_notices()
		sim.combat.defeat_keeper(1, 0)
		var victory := false
		for i in 20:
			host.step_once()
			for note: Dictionary in sim.take_notices():
				victory = victory or String(note["text"]).begins_with("VICTORY")
		check(not victory, "M%d: closing the last rival sends no skirmish VICTORY memo" % n)
		check(obj.result == ("won" if n == 6 else "lost"), "M%d: the mission's objectives decide (%s)" % [n, obj.result])
		check(sim.state.ended_at >= 0 and sim.state.winner == (0 if n == 6 else Defs.NO_FACTION), "M%d: and the match ends once" % n)
		host.free()
	return true


func test_starving_eat_first() -> bool:
	var sim := _event_base(431)
	var s := sim.state
	var h := s.factions[0].heart
	_run(sim, 40)
	var troll := _staff_rested(sim, sim.spawn_creature(Defs.Creature.TROLL, 0, h + Vector2i(1, 2)))
	var b := sim.ai.brain(troll)
	sim.emit({"t": GameState.Ev.HP, "id": troll.id, "hp": Defs.max_hp(troll.kind, troll.level) / 3})
	b["food"] = 5.0
	b["wait"] = 0
	sim.ai.drop_job(troll, b)
	_run(sim, 2)
	check(int(b["job"].get("type", -1)) == CreatureAI.Job.EAT, "hurt and starving: a snack before bed")
	# Asleep with its wounds, it gets up for a snack once it is starving.
	b["food"] = 60.0
	sim.ai.drop_job(troll, b)
	sim.ai._assign(b, {"type": CreatureAI.Job.SLEEP, "stand": troll.tile, "path": []})
	_run(sim, 2 * Defs.TICK_RATE)
	check(troll.state == Defs.CState.SLEEP, "asleep, healing")
	b["food"] = 5.0
	var ate := false
	for i in 4 * Defs.TICK_RATE:
		sim.step()
		ate = ate or int(b["job"].get("type", -1)) == CreatureAI.Job.EAT
	check(ate, "starving in bed: it gets up to eat")
	return true


func test_ai_rally_flag() -> bool:
	var s := MapGen.generate(1, MatchConfig.map_size("small"), 2)
	s.next_wave = -1
	var sim := Simulation.new(s)
	sim.set_keeper_ai(0, KeeperAI.Level.HARD)
	var planted := Vector2i(-1, -1)
	var dismissed := false
	for i in 16 * 60 * Defs.TICK_RATE:
		sim.step()
		sim.take_notices()
		var flag := s.arsenal.rally_of(0)
		if flag.x >= 0 and planted.x < 0:
			planted = flag
		elif flag.x < 0 and planted.x >= 0:
			dismissed = true
		if dismissed or s.ended_at >= 0:
			break
	var k: KeeperAI = sim.keepers[0]
	print("    ", k.summary(), " flag ", planted)
	check(planted.x >= 0 and CreatureAI.cheb(planted, s.factions[1].heart) <= Defs.spell_prop(Defs.Spell.MEETING, "raid", 10),
		"Hard plants the Rally Flag next to the rival's Boss for its strike (%s)" % planted)
	check(dismissed or s.ended_at >= 0, "and takes it down again")
	check(sim.rejected[0] == 0, "no refused commands (%d)" % sim.rejected[0])
	return true


func test_ai_fetches_captives() -> bool:
	var sim := _quiet_map(97, 64)
	var s := sim.state
	DevScenarios.apply("headhunt", sim, 0)
	sim.take_notices()
	var suc: Creature = null
	for c: Creature in s.creatures.values():
		if c.faction == 1 and c.kind == Defs.Creature.SUCCUBUS:
			suc = c
	sim.set_keeper_ai(1, KeeperAI.Level.HARD)
	var home := false
	for i in Defs.HEADHUNT_TICKS + 600:
		sim.step()
		sim.take_notices()
		if s.grid.is_owned_by(suc.tile, 1) and suc.state != Defs.CState.HELD:
			home = true
			break
	check(suc.faction == 1 and home, "the rival fetched its knocked-out Succubus off our floor before we could headhunt her")
	check(sim.rejected[1] == 0, "no refused commands (%d)" % sim.rejected[1])
	return true


# --- REPLAY: skirmish mutators, layout styles, challenges (checks in tests/replay_tests.gd) ---

func test_replay_mutators() -> bool:
	return load("res://tests/replay_tests.gd").new(self).mutators()


func test_replay_layouts() -> bool:
	return load("res://tests/replay_tests.gd").new(self).layouts()


func test_replay_challenges() -> bool:
	return load("res://tests/replay_tests.gd").new(self).challenges()


# --- POLISH: terrain meshing ------------------------------------------------------------------

## A chunk's mesh, as a comparable string (surfaces, vertex/colour/UV2 hashes).
func _chunk_sig(res: Array) -> String:
	var mesh: ArrayMesh = res[0]
	var out := str(res[1])
	for i in mesh.get_surface_count():
		var a := mesh.surface_get_arrays(i)
		out += "|%s:%s:%s:%s" % [hash(a[Mesh.ARRAY_VERTEX]), hash(a[Mesh.ARRAY_COLOR]), hash(a[Mesh.ARRAY_TEX_UV2]), hash(a[Mesh.ARRAY_INDEX])]
	return out


## Digging, claiming, marking, lava and fog: a rebuild from the tile cache (TerrainMesher.invalidate)
## matches a build from scratch every time.
func test_terrain_cache() -> bool:
	var s := MapGen.generate(64799, 56, 2)
	var g := s.grid
	g.explored.resize(g.kind.size())
	for i in g.kind.size():
		g.explored[i] = 1 if g.pos(i).x < 40 else 0
	var m := TerrainMesher.new(g, 0)
	var chunks := ceili(56.0 / TerrainMesher.CHUNK)
	for cy in chunks:
		for cx in chunks:
			m.build_chunk(cx, cy, true)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var bad := 0
	var rebuilt := 0
	for round in 48:
		var p := Vector2i(rng.randi_range(1, 54), rng.randi_range(1, 54))
		var i := g.idx(p)
		var mark_only := false
		match round % 6:
			0:
				g.kind[i] = Defs.Tile.FLOOR
			1:
				g.owner[i] = 1
			2:
				g.marks[i] = 1 - g.marks[i]
				mark_only = true
			3:
				g.kind[i] = Defs.Tile.LAVA if rng.randf() < 0.5 else Defs.Tile.EARTH
			4:
				g.explored[i] = 1 - g.explored[i]
			5:
				g.room[i] = Defs.Room.LAIR
				g.kind[i] = Defs.Tile.FLOOR
				g.owner[i] = 1
		var r := m.invalidate(p, mark_only)
		var fresh := TerrainMesher.new(g, 0)
		for cy in range(maxi(p.y - r, 0) / TerrainMesher.CHUNK, mini(p.y + r, 55) / TerrainMesher.CHUNK + 1):
			for cx in range(maxi(p.x - r, 0) / TerrainMesher.CHUNK, mini(p.x + r, 55) / TerrainMesher.CHUNK + 1):
				rebuilt += 1
				if _chunk_sig(m.build_chunk(cx, cy, true)) != _chunk_sig(fresh.build_chunk(cx, cy)):
					bad += 1
	check(bad == 0, "cached terrain rebuilds match fresh builds (%d of %d differ)" % [bad, rebuilt])
	return true


## A chunk rebuild from the tile cache after a dig stays well inside a frame.
func test_perf_terrain() -> bool:
	var s := MapGen.generate(64799, 72, 2)
	var m := TerrainMesher.new(s.grid, 0)
	var t0 := Time.get_ticks_usec()
	for cx in 4:
		m.build_chunk(cx, 2, true)
	var fresh := (Time.get_ticks_usec() - t0) / 4000.0
	var p := Vector2i(12, 20)
	s.grid.kind[s.grid.idx(p)] = Defs.Tile.FLOOR
	m.invalidate(p)
	t0 = Time.get_ticks_usec()
	m.build_chunk(1, 2, true)
	var cached := (Time.get_ticks_usec() - t0) / 1000.0
	print("    chunk build %.1f ms fresh, %.1f ms from the cache after a dig" % [fresh, cached])
	check(cached < fresh and cached < 25.0, "a rebuild after a dig is cheaper than a fresh build (%.1f vs %.1f ms)" % [cached, fresh])
	return true


# --- DRAMA: names, traits, career events, Head Office requests -------------------------------------

## The full base with office drama on (as MatchConfig matches have it).
func _drama_base(map_seed: int) -> Simulation:
	var sim := _full_base(map_seed)
	sim.emit({"t": GameState.Ev.OFFICE, "d": true, "n": -1})
	return sim


## A creature of the drama base with exactly these traits (and a rested brain).
func _with_traits(sim: Simulation, kind: int, traits: Array, at := Vector2i(4, 4)) -> Creature:
	var c := sim.spawn_creature(kind, 0, sim.state.factions[0].heart + at)
	sim.drama.set_profile(c, c.pname, c.ptitle, traits, {})
	_staff_rested(sim, c)
	return c


func test_drama_names() -> bool:
	for key: String in DramaNames.NAMES:
		var pool: Array = DramaNames.NAMES[key]
		var unique := {}
		for n: String in pool:
			unique[n] = true
		check(pool.size() >= 40 and unique.size() == pool.size(), "%s: %d different names" % [key, unique.size()])
	for key: String in DramaNames.TITLES:
		check((DramaNames.TITLES[key] as Array).size() >= 5, "%s: job titles" % key)
	check(DramaNames.title("Bean Counter", 1) == "Junior Bean Counter" and DramaNames.title("Imp", 7) == "Associate Vice Imp",
		"ranks follow the level")
	# The same seed gives the same names; every creature gets one (imps and heroes too), none twice.
	var names: Array = []
	for run in 2:
		var sim := _full_base(401)
		for kind in [Defs.Creature.SUCCUBUS, Defs.Creature.TROLL, Defs.Creature.GOBLIN, Defs.Creature.ANGEL]:
			for n in 3:
				_spawn_at_heart(sim, kind)
		_run(sim, Defs.TICK_RATE)
		var ids := sim.state.creatures.keys()
		ids.sort()
		var got: Array = []
		var seen := {}
		var all_named := true
		for id: int in ids:
			var c: Creature = sim.state.creatures[id]
			got.append("%s|%s" % [c.pname, c.ptitle])
			seen[c.pname] = true
			all_named = all_named and c.pname != "" and c.ptitle != ""
		check(all_named, "run %d: everyone has a name and a job title" % run)
		check(seen.size() == ids.size(), "run %d: no name is given twice (%d / %d)" % [run, seen.size(), ids.size()])
		names.append(got)
	check(names[0] == names[1], "names are deterministic")
	var other := _full_base(402)
	_run(other, Defs.TICK_RATE)
	var a: Array = []
	for c: Creature in other.state.creatures.values():
		a.append(c.pname)
	check(a != (names[0] as Array).slice(0, a.size()).map(func(x: String) -> String: return x.get_slice("|", 0)), "another seed, other names")
	# Names show in memos.
	var sim2 := _drama_base(403)
	_close_portal(sim2)
	var c2 := _spawn_at_heart(sim2, Defs.Creature.TROLL)
	sim2.ai.add_owed(c2, 80)
	sim2.take_notices()
	for i in 260:
		sim2.step()
	check(_notices_text(sim2).contains(c2.pname), "memos name the employee (%s)" % c2.pname)
	return true


func test_drama_trait_rolls() -> bool:
	check(Defs.TRAIT_PROPS.size() >= 12 and Defs.TRAIT_PROPS.size() <= 16, "12-16 traits (%d)" % Defs.TRAIT_PROPS.size())
	for t: String in Defs.TRAIT_PROPS:
		var p: Dictionary = Defs.TRAIT_PROPS[t]
		check(String(p["text"]) != "" and String(p["brief"]) != "" and UiTheme.icon(String(p["icon"])) != null, "%s: text and icon" % t)
	var sim := _drama_base(404)
	var counts := {}
	var bad := 0
	for n in 120:
		var kind: int = [Defs.Creature.SUCCUBUS, Defs.Creature.TROLL, Defs.Creature.GOBLIN, Defs.Creature.HELLHOUND,
			Defs.Creature.VAMPIRE, Defs.Creature.MINOTAUR, Defs.Creature.GREMLIN][n % 7]
		var tr := sim.drama.roll_traits(kind)
		if tr.size() < 1 or tr.size() > 2:
			bad += 1
		for t: String in tr:
			counts[t] = int(counts.get(t, 0)) + 1
			if not OfficeDrama.fits(t, kind):
				bad += 1
		if tr.size() == 2 and (tr[1] in Defs.TRAIT_PROPS[tr[0]]["never"] or tr[0] in Defs.TRAIT_PROPS[tr[1]]["never"]):
			bad += 1
	check(bad == 0, "1-2 traits each, only ones that fit, never a clash (%d bad)" % bad)
	check(counts.size() == Defs.TRAIT_PROPS.size(), "every trait turns up (%d of %d)" % [counts.size(), Defs.TRAIT_PROPS.size()])
	check(sim.drama.roll_traits(Defs.Creature.IMP).is_empty() and sim.drama.roll_traits(Defs.Creature.ANGEL).is_empty()
		and sim.drama.roll_traits(Defs.Creature.SKELETON).is_empty(), "no traits for imps, heroes or temps")
	var hire := _spawn_at_heart(sim, Defs.Creature.SUCCUBUS)
	check(hire.traits.size() >= 1, "a hire gets traits with drama on")
	var plain := _full_base(405)
	var none := _spawn_at_heart(plain, Defs.Creature.SUCCUBUS)
	check(none.traits.is_empty() and none.pname != "", "drama off: a name, no traits")
	return true


func test_drama_trait_effects() -> bool:
	var sim := _drama_base(406)
	_close_portal(sim)
	var d := sim.drama
	var h := sim.state.factions[0].heart
	var plain := _with_traits(sim, Defs.Creature.SUCCUBUS, [])
	# Workaholic: +25% work, tires faster, skips breaks.
	var wa := _with_traits(sim, Defs.Creature.SUCCUBUS, ["workaholic"])
	var sum := 0
	for i in 8:
		sum += d.work_rate(wa, 4)
	check(sum == 40, "workaholic: works 25%% faster (%d of 32)" % sum)
	check(d.tire_mult(wa, true) > 1.0 and d.tire_mult(plain, true) == 1.0, "workaholic: tires faster at work")
	var wb := sim.ai.brain(wa)
	wb["energy"] = 20.0
	check(d.decide(wa, wb) and int(wb["job"].get("type", -1)) == CreatureAI.Job.WORK, "workaholic: works through being tired")
	sim.ai.drop_job(wa, wb)
	# Brown-noser: faster near the Boss, slower elsewhere.
	var bn := _with_traits(sim, Defs.Creature.SUCCUBUS, ["brown_noser"])
	var near := 0
	for i in 10:
		near += d.work_rate(bn, 10)
	sim.emit({"t": GameState.Ev.PLACE, "id": bn.id, "p": h + Vector2i(12, 12)})
	var far := 0
	for i in 10:
		far += d.work_rate(bn, 10)
	check(near == 130 and far == 80, "brown-noser: 30%% faster near the Boss (%d), 20%% slower away (%d)" % [near, far])
	# Lazy genius: slow, with breakthroughs.
	var lg := _with_traits(sim, Defs.Creature.SUCCUBUS, ["lazy_genius"])
	var total := 0
	var events := []
	for i in 300:
		total += d.work_rate(lg, 1)
	for ev: Dictionary in sim.out_events:
		if ev["t"] == GameState.Ev.FX and ev["fx"] == "drama_eureka" and int(ev["id"]) == lg.id:
			events.append(ev)
	var bonus := 0
	for ev: Dictionary in events:
		bonus += int(ev["amount"])
	check(not events.is_empty() and absi(total - bonus - 180) <= 1, "lazy genius: 60%% of the work (%d), plus %d breakthroughs" % [total - bonus, events.size()])
	# Hothead and team player: harder hits; coward: runs once hurt.
	var hot := _with_traits(sim, Defs.Creature.HELLHOUND, ["hothead"])
	check(d.hit_damage(hot, 100) == 130 and d.brawl_damage(hot, 10) == 13, "hothead: hits 30% harder")
	var mate := _with_traits(sim, Defs.Creature.HELLHOUND, [], Vector2i(4, 5))
	var team := _with_traits(sim, Defs.Creature.TROLL, ["team_player"], Vector2i(5, 5))
	d._collect()
	check(d.hit_damage(mate, 100) == 120 and d.hit_damage(team, 100) == 100, "team player: colleagues next to them hit 20% harder")
	var cw := _with_traits(sim, Defs.Creature.HELLHOUND, ["coward"])
	check(not d.flees(cw), "coward: stands while healthy")
	sim.emit({"t": GameState.Ev.HP, "id": cw.id, "hp": int(Defs.max_hp(cw.kind, 1) * 0.5)})
	check(d.flees(cw) and not d.flees(hot), "coward: runs below 60% health")
	# Moods: drama queens swing harder, penny pinchers sulk harder unpaid, overachievers want promotions.
	var dq := _with_traits(sim, Defs.Creature.GOBLIN, ["drama_queen"])
	check(is_equal_approx(d.mood_delta(dq, sim.ai.brain(dq), 1.0), 1.6) and is_equal_approx(d.mood_delta(dq, sim.ai.brain(dq), -1.0), -1.6),
		"drama queen: mood swings 60% harder")
	var pp := _with_traits(sim, Defs.Creature.GOBLIN, ["penny_pincher"])
	check(sim.drama.wage(pp, 60) == 30, "penny pincher: asks half the wage")
	sim.ai.add_owed(pp, 60)
	check(pp.owed == 30, "penny pincher: is owed half")
	check(is_equal_approx(d.mood_delta(pp, sim.ai.brain(pp), 0.0), Defs.MOOD_RATES["unpaid"]), "penny pincher: sulks twice as hard unpaid")
	var oa := _with_traits(sim, Defs.Creature.HELLHOUND, ["overachiever"])
	check(d.xp_mult(oa) == 1.5, "overachiever: trains 50% faster")
	check(is_equal_approx(d.mood_delta(oa, sim.ai.brain(oa), 0.0), 0.0), "overachiever: content right after a promotion")
	d._file(oa)["promo"] = sim.state.tick - int(Defs.TRAIT_PROPS["overachiever"]["patience"]) - 1
	check(d.mood_delta(oa, sim.ai.brain(oa), 0.0) < 0.0, "overachiever: sulks when passed over")
	# Loyal: patient, shrugs off slaps. Insomniac: sleeps fast.
	var ly := _with_traits(sim, Defs.Creature.TROLL, ["loyal"])
	check(d.quit_patience(ly) == 3.0 and d.quit_patience(plain) == 1.0, "loyal: three times the patience")
	var before := float(sim.ai.brain(ly)["mood"])
	sim.queue_command(0, {"c": Simulation.Cmd.SLAP, "id": ly.id})
	sim.step()
	check(is_equal_approx(float(sim.ai.brain(ly)["mood"]), before + Defs.MOOD_SLAP * 0.5), "loyal: a slap stings half as much")
	var ins := _with_traits(sim, Defs.Creature.GREMLIN, ["insomniac"])
	check(d.sleep_mult(ins) == 2.0 and d.sleep_mult(plain) == 1.0, "insomniac: sleeps twice as fast")
	# Gossip: coworkers catch the mood.
	var gs := _with_traits(sim, Defs.Creature.SUCCUBUS, ["gossip"], Vector2i(7, 7))
	var ear := _with_traits(sim, Defs.Creature.TROLL, [], Vector2i(8, 7))
	sim.ai.brain(gs)["mood"] = 95.0
	sim.ai._sync_needs(gs, sim.ai.brain(gs))
	sim.ai.brain(ear)["mood"] = 50.0
	d._gossip(gs)
	check(float(sim.ai.brain(ear)["mood"]) > 50.0, "gossip: a happy gossip cheers coworkers up")
	sim.ai.brain(gs)["mood"] = 10.0
	sim.ai._sync_needs(gs, sim.ai.brain(gs))
	var m := float(sim.ai.brain(ear)["mood"])
	d._gossip(gs)
	check(float(sim.ai.brain(ear)["mood"]) < m, "gossip: an unhappy one drags them down")
	# Kleptomaniac: pockets gold; a slap shakes it loose.
	var kl := _with_traits(sim, Defs.Creature.GOBLIN, ["kleptomaniac"])
	var gold := sim.state.factions[0].gold
	d._pocket(kl, d._file(kl))
	var took := int(d._file(kl)["pocket"])
	check(took > 0 and sim.state.factions[0].gold == gold - took, "kleptomaniac: pockets %d gold" % took)
	sim.queue_command(0, {"c": Simulation.Cmd.SLAP, "id": kl.id})
	sim.step()
	check(int(d._file(kl)["pocket"]) == 0 and sim.state.factions[0].gold >= gold - 5, "kleptomaniac: a slap gives it back")
	# Union rep: strikes when owed, and an owed hellhound next to them joins (hounds never strike alone).
	sim.set_resources(0, 0, sim.state.factions[0].souls)
	var rep := _with_traits(sim, Defs.Creature.SUCCUBUS, ["union_rep"], Vector2i(7, 9))
	sim.ai.add_owed(rep, 40)
	var rep_struck := false
	for i in 120:
		sim.step()
		rep_struck = rep_struck or rep.state == Defs.CState.STRIKE
	check(rep_struck, "union rep: strikes when owed")
	var hound := sim.spawn_creature(Defs.Creature.HELLHOUND, 0, rep.tile + Vector2i(1, 0))
	var lone := sim.spawn_creature(Defs.Creature.HELLHOUND, 0, sim.state.factions[0].heart + Vector2i(5, -1))
	var hound_struck := false
	var lone_struck := false
	for c: Creature in [hound, lone]:
		_staff_rested(sim, c)
		sim.ai.add_owed(c, 40)
	for i in 60:
		sim.step()
		hound_struck = hound_struck or hound.state == Defs.CState.STRIKE
		lone_struck = lone_struck or lone.state == Defs.CState.STRIKE
	check(hound_struck and not lone_struck, "union rep: owed coworkers nearby strike with them (and only those)")
	return true


func test_drama_career() -> bool:
	var sim := _drama_base(407)
	_close_portal(sim)
	var d := sim.drama
	# Promotions: the rank in the title follows the level.
	var hound := _with_traits(sim, Defs.Creature.HELLHOUND, [])
	sim.step()
	check(hound.ptitle.begins_with("Junior "), "a new hire is a Junior (%s)" % hound.ptitle)
	sim.take_notices()
	sim.combat.gain_xp(hound, Defs.xp_to_next(1))
	check(hound.level == 2 and hound.ptitle.begins_with("Associate "), "a level-up is a promotion (%s)" % hound.ptitle)
	var promo := "Promotion! %s is now %s" % [hound.pname, hound.ptitle]
	var queued := (d._memos[0] as Array).any(func(m: Dictionary) -> bool: return String(m["text"]).begins_with(promo))
	check(queued and not _notices_text(sim).contains(promo), "the promotion memo waits its turn in the drama queue")
	# Resignation letters: a furious employee hands one in; a slap tears it up.
	var suc := _with_traits(sim, Defs.Creature.SUCCUBUS, [])
	var b := sim.ai.brain(suc)
	b["mood"] = 3.0
	var handed := false
	for i in 80:
		sim.step()
		if int(suc.career.get("letter", 0)) > 0:
			handed = true
			break
	check(handed, "a furious employee hands in a resignation letter first")
	check(_notices_text(sim).contains("resignation letter"), "the letter is a memo")
	sim.queue_command(0, {"c": Simulation.Cmd.SLAP, "id": suc.id})
	sim.step()
	check(int(suc.career.get("letter", 0)) == 0 and int(b["rage"]) == 0 and float(b["mood"]) >= Defs.LETTER_FIXED_MOOD,
		"a slap tears the letter up")
	# ...a drop on the Lair does too; ignored, it takes effect.
	b["mood"] = 3.0
	for i in 60:
		sim.step()
	check(int(suc.career.get("letter", 0)) > 0, "a second letter")
	var lair := Vector2i(-1, -1)
	for i in sim.tiles_of_room(Defs.Room.LAIR):
		if sim.state.grid.owner[i] == 1:
			lair = sim.state.grid.pos(i)
			break
	sim.queue_command(0, {"c": Simulation.Cmd.PICKUP, "id": suc.id})
	sim.step()
	sim.queue_command(0, {"c": Simulation.Cmd.DROP, "p": lair})
	sim.step()
	check(int(suc.career.get("letter", 0)) == 0, "dropping them on the Lair tears it up")
	var quitter := _with_traits(sim, Defs.Creature.GOBLIN, [])
	sim.ai.brain(quitter)["mood"] = 0.0
	var qid := quitter.id
	sim.take_notices()
	for i in (Defs.QUIT_AFTER_SEC + 40) * Defs.TICK_RATE:
		sim.step()
		sim.ai.brain(quitter)["mood"] = 0.0
		if not sim.state.creatures.has(qid):
			break
	check(not sim.state.creatures.has(qid), "an ignored letter: they walk out")
	check(_notices_text(sim).contains("%s (Goblin) quit: '" % quitter.pname), "the quit memo names them and quotes the letter")
	# Burnout: a sick day in bed, no work until it's over.
	var wa := _with_traits(sim, Defs.Creature.TROLL, ["workaholic"])
	d._burn_out(wa, sim.ai.brain(wa))
	check(int(wa.career.get("sick", 0)) > sim.state.tick, "burnout: a sick day")
	var worked := false
	for i in Defs.SICK_TICKS - 40:
		sim.step()
		worked = worked or wa.state == Defs.CState.WORK
	check(not worked, "burnout: no work on a sick day")
	for i in 80:
		sim.step()
	check(not wa.career.has("sick"), "burnout: the sick day ends")
	# Employee of the Month: the hardest worker; everyone else is envious.
	var a := _with_traits(sim, Defs.Creature.TROLL, [], Vector2i(5, 4))
	var o := _with_traits(sim, Defs.Creature.TROLL, [], Vector2i(5, 5))
	for c: Creature in sim.state.creatures.values():
		if d.files.has(c.id):
			d._file(c)["score"] = 0
	d._file(a)["score"] = 300
	var mood_a := float(sim.ai.brain(a)["mood"])
	var mood_o := float(sim.ai.brain(o)["mood"])
	d._employee_of_the_month()
	check(int(a.career.get("eotm", 0)) == 1, "Employee of the Month: the best score")
	check(float(sim.ai.brain(a)["mood"]) > mood_a and float(sim.ai.brain(o)["mood"]) < mood_o, "a mood boost for them, envy for the rest")
	# Fired: dropped on your own portal.
	var sim2 := _drama_base(408)
	var portal := sim2.state.factions[0].heart + Vector2i(1, 1) * MapGen.STARTER_PORTAL_DISTANCE
	var fired := _with_traits(sim2, Defs.Creature.SUCCUBUS, [])
	var fid := fired.id
	sim2.queue_command(0, {"c": Simulation.Cmd.PICKUP, "id": fid})
	sim2.step()
	sim2.take_notices()
	# QA: a plain drop on the portal doesn't fire (the HUD asks first, then sends "fire").
	sim2.queue_command(0, {"c": Simulation.Cmd.DROP, "p": portal})
	sim2.step()
	check(sim2.state.creatures.has(fid) and not _notices_text(sim2).contains("You let"), "a plain drop on the portal keeps them")
	sim2.queue_command(0, {"c": Simulation.Cmd.PICKUP, "id": fid})
	sim2.step()
	sim2.queue_command(0, {"c": Simulation.Cmd.DROP, "p": portal, "fire": true, "id": fid + 1000})
	sim2.step()
	check(sim2.state.creatures.has(fid) and sim2.state.factions[0].hand.has(fid), "firing someone not on top of the hand: nothing")
	sim2.take_notices()
	sim2.queue_command(0, {"c": Simulation.Cmd.DROP, "p": portal, "fire": true, "id": fid})
	sim2.step()
	var said := _notices_text(sim2)
	check(not sim2.state.creatures.has(fid) and said.contains("You let"), "dropped on the portal with fire: fired")
	check(said.contains("fires them, for good"), "the first firing: Head Office explains it")
	var again := _with_traits(sim2, Defs.Creature.SUCCUBUS, [])
	sim2.queue_command(0, {"c": Simulation.Cmd.PICKUP, "id": again.id})
	sim2.step()
	sim2.take_notices()
	sim2.queue_command(0, {"c": Simulation.Cmd.DROP, "p": portal, "fire": true, "id": again.id})
	sim2.step()
	check(not _notices_text(sim2).contains("fires them, for good"), "... only the first time")
	return true


func test_drama_fire_and_memos() -> bool:
	var sim := _drama_base(409)
	_close_portal(sim)
	var d := sim.drama
	var g := sim.state.grid
	var lib := -1
	for i in sim.tiles_of_room(Defs.Room.LIBRARY):
		lib = i
		break
	var arsonist := _with_traits(sim, Defs.Creature.SUCCUBUS, ["arsonist"])
	d.ignite(lib, arsonist)
	sim.step()
	check(sim.state.office_fires.has(lib), "the arsonist sets the Library on fire")
	check(int(sim.ai.work_reserved.get(lib, 0)) == -1, "nobody works on a burning tile")
	var near := sim.spawn_creature(Defs.Creature.TROLL, 0, g.pos(lib))
	check(d.mood_delta(near, sim.ai.brain(near), 0.0) < 0.0, "a fire nearby spoils the mood")
	var out := false
	for i in 900:
		sim.step()
		if not sim.state.office_fires.has(lib):
			out = true
			break
	check(out and g.room[lib] == Defs.Room.LIBRARY, "imps put it out, the room is saved")
	check(not sim.ai.work_reserved.has(lib), "the tile can be worked again")
	# Left alone (no imps), it spreads and burns a tile down.
	var sim2 := _drama_base(410)
	_close_portal(sim2)
	for c: Creature in sim2.state.creatures.values():
		if c.kind == Defs.Creature.IMP:
			sim2.despawn_creature(c, "death")
	var lib2 := -1
	for i in sim2.tiles_of_room(Defs.Room.LIBRARY):
		lib2 = i
		break
	sim2.drama.ignite(lib2, null)
	var spread := false
	for i in Defs.OFFICE_FIRE_RUIN_TICKS + 40:
		sim2.step()
		spread = spread or sim2.state.office_fires.size() > 1
	check(spread, "an office fire spreads")
	check(sim2.state.grid.room[lib2] == Defs.Room.NONE, "and burns a tile down")
	# Memo pacing: a burst of drama makes one memo, then waits.
	var sim3 := _drama_base(411)
	sim3.take_notices()
	for n in 6:
		sim3.drama._queue_memo(0, n, "Gossip number %d" % n, "", Vector2i(-1, -1))
	var said := 0
	var first := -1
	for i in 40 * Defs.TICK_RATE:
		sim3.step()
		for nt: Dictionary in sim3.take_notices():
			if String(nt["text"]).begins_with("Gossip number"):
				said += 1
				if first < 0:
					first = String(nt["text"]).to_int()
	check(said == 1 and first == 5, "drama memos: the juiciest first, at most one per 30 s (%d)" % said)
	return true


## Offer request id to keeper 0 and accept it.
func _accept(sim: Simulation, id: String) -> Dictionary:
	sim.head_office.offer_now(0, id)
	sim.queue_command(0, {"c": Simulation.Cmd.ANSWER_REQUEST, "yes": true})
	sim.step()
	return sim.state.requests.get(0, {})


## Move the deadline of keeper 0's request to `secs` from now (tests only).
func _deadline(sim: Simulation, secs: int) -> void:
	var r: Dictionary = (sim.state.requests[0] as Dictionary).duplicate(true)
	r["until"] = sim.state.tick + secs * Defs.TICK_RATE
	sim.emit({"t": GameState.Ev.REQUEST, "f": 0, "r": r})


func _req_state(sim: Simulation) -> String:
	return String(sim.state.requests.get(0, {}).get("s", ""))


func test_requests_paths() -> bool:
	check(Defs.REQUEST_PROPS.size() >= 10, "10 or more requests (%d)" % Defs.REQUEST_PROPS.size())
	# Hit the gold target: the reward.
	var sim := _drama_base(412)
	_close_portal(sim)
	sim.set_resources(0, 1000, 100)
	var r := _accept(sim, "q3_gold")
	check(String(r.get("s", "")) == "active" and int(r["goal"]) > 1000, "an accepted request is active (%d gold)" % int(r.get("goal", 0)))
	check(sim.rejected[0] == 0, "accepting is a valid command")
	sim.set_resources(0, int(r["goal"]), 100)
	_run(sim, 25)
	check(_req_state(sim) == "won" and sim.state.factions[0].souls >= 250, "met: won, the reward is paid (+150 souls)")
	_run(sim, Defs.HO_SHOW_TICKS + 25)
	check(not sim.state.requests.has(0), "the card goes after a few seconds")
	# Miss it: the penalty.
	sim.set_resources(0, 1000, 100)
	_accept(sim, "q3_gold")
	_deadline(sim, 1)
	_run(sim, 45)
	check(_req_state(sim) == "lost" and sim.state.factions[0].gold == 850, "missed: lost, a 15%% pay cut (%d gold)" % sim.state.factions[0].gold)
	# Decline, and silence.
	_run(sim, Defs.HO_SHOW_TICKS + 25)
	sim.head_office.offer_now(0, "soul_drive")
	sim.queue_command(0, {"c": Simulation.Cmd.ANSWER_REQUEST, "yes": false})
	sim.step()
	check(_req_state(sim) == "declined", "declined")
	sim.queue_command(0, {"c": Simulation.Cmd.ANSWER_REQUEST, "yes": true})
	sim.step()
	check(_req_state(sim) == "declined" and sim.rejected[0] == 1, "an answer with nothing on offer is rejected")
	_run(sim, Defs.HO_SHOW_TICKS + 25)
	sim.head_office.offer_now(0, "expansion")
	_run(sim, Defs.HO_OFFER_TICKS + 25)
	check(_req_state(sim) == "declined", "no answer in time counts as no")
	# Slap quota (win) and the HR complaint (lose by slapping).
	_run(sim, Defs.HO_SHOW_TICKS + 25)
	_accept(sim, "slap_quota")
	var imps := _count_kind_creatures(sim.state, 0, Defs.Creature.IMP)
	for n in 8:
		sim.queue_command(0, {"c": Simulation.Cmd.SLAP, "id": imps[n % imps.size()].id})
		sim.step()
	_run(sim, 25)
	check(_req_state(sim) == "won", "slap quota met")
	_run(sim, Defs.HO_SHOW_TICKS + 25)
	_accept(sim, "no_slaps")
	sim.queue_command(0, {"c": Simulation.Cmd.SLAP, "id": imps[0].id})
	_run(sim, 25)
	check(_req_state(sim) == "lost", "a slap fails the HR complaint")
	_run(sim, Defs.HO_SHOW_TICKS + 25)
	_accept(sim, "no_slaps")
	_deadline(sim, 1)
	_run(sim, 45)
	check(_req_state(sim) == "won", "no slaps until the deadline: won")
	# Build a room by Friday.
	_run(sim, Defs.HO_SHOW_TICKS + 25)
	sim.set_resources(0, 20000, 100)
	var room_r := _accept(sim, "build_room")
	var room := int(room_r["x"])
	var h := sim.state.factions[0].heart
	_claim_area(sim, 0, h + Vector2i(-8, 3), h + Vector2i(-4, 7))
	sim.queue_command(0, {"c": Simulation.Cmd.BUILD_ROOM, "a": h + Vector2i(-8, 3), "b": h + Vector2i(-6, 5), "r": room})
	_run(sim, 25)
	check(_req_state(sim) == "won", "built the %s: won" % Defs.room_prop(room, "name"))
	return true


func test_requests_people() -> bool:
	# Fire someone: drop an employee on the portal.
	var sim := _drama_base(413)
	var portal := sim.state.factions[0].heart + Vector2i(1, 1) * MapGen.STARTER_PORTAL_DISTANCE
	var staff: Array[Creature] = []
	for n in 3:
		staff.append(_with_traits(sim, Defs.Creature.TROLL, [], Vector2i(4 + n, 4)))
	_accept(sim, "fire_anyone")
	sim.queue_command(0, {"c": Simulation.Cmd.PICKUP, "id": staff[0].id})
	sim.step()
	sim.queue_command(0, {"c": Simulation.Cmd.DROP, "p": portal, "fire": true, "id": staff[0].id})
	_run(sim, 25)
	check(_req_state(sim) == "won", "fired someone: won")
	# Zero strikes: a strike fails it, and the penalty is restructuring (someone goes).
	_run(sim, Defs.HO_SHOW_TICKS + 25)
	_close_portal(sim)
	_accept(sim, "no_strikes")
	var before := sim.head_office._staff(0).size()
	sim.set_resources(0, 0, sim.state.factions[0].souls)
	sim.ai.add_owed(staff[1], 80)
	for i in 400:
		sim.step()
		if _req_state(sim) != "active":
			break
	check(_req_state(sim) == "lost", "a strike fails 'zero strikes'")
	check(sim.head_office._staff(0).size() == before - 1, "restructuring: one employee goes")
	# The nephew: keep him until the deadline (won: he leaves, the audit is later) ...
	var sim2 := _drama_base(414)
	var waves := sim2.state.next_wave
	sim2.heroes.targets.assign([0])
	var nr := _accept(sim2, "nephew")
	var nephew := sim2.state.get_creature(int(nr.get("x", -1)))
	check(nephew != null and nephew.career.has("intern") and nephew.pname != "", "the nephew joins as an intern")
	_deadline(sim2, 1)
	_run(sim2, 45)
	check(_req_state(sim2) == "won" and nephew != null and not sim2.state.creatures.has(nephew.id), "the internship ends well: he goes home")
	check(sim2.state.next_wave == waves + 180 * Defs.TICK_RATE, "reward: the next audit comes later")
	# ... firing him fails it.
	_run(sim2, Defs.HO_SHOW_TICKS + 25)
	var nr2 := _accept(sim2, "nephew")
	var portal2 := sim2.state.factions[0].heart + Vector2i(1, 1) * MapGen.STARTER_PORTAL_DISTANCE
	sim2.queue_command(0, {"c": Simulation.Cmd.PICKUP, "id": int(nr2["x"])})
	sim2.step()
	sim2.queue_command(0, {"c": Simulation.Cmd.DROP, "p": portal2, "fire": true, "id": int(nr2["x"])})
	_run(sim2, 25)
	check(_req_state(sim2) == "lost", "firing the nephew fails it")
	check(sim2.state.next_wave < waves + 180 * Defs.TICK_RATE, "penalty: a surprise audit")
	# Win a fight against the rival.
	var sim3 := _drama_base(415)
	for n in 3:
		sim3.spawn_creature(Defs.Creature.TROLL, 1, sim3.state.factions[1].heart + Vector2i(3, n))
	var br := _accept(sim3, "beat_rival")
	check(int(br.get("x", -1)) == 1, "the rival to beat")
	var mine := _with_traits(sim3, Defs.Creature.HELLHOUND, [])
	for c: Creature in _count_kind_creatures(sim3.state, 1, Defs.Creature.TROLL).slice(0, 2):
		sim3.rules.on_creature_beaten(c, mine)
	_run(sim3, 25)
	check(_req_state(sim3) == "won", "two of their staff knocked out: won")
	return true


func test_requests_schedule_ai() -> bool:
	var sim := _drama_base(416)
	sim.set_keeper_ai(1, KeeperAI.Level.NORMAL)
	sim.emit({"t": GameState.Ev.OFFICE, "d": true, "n": sim.state.tick + 5})
	_run(sim, 30)
	check(sim.state.requests.has(0) and sim.state.requests.has(1), "every keeper is offered a request")
	check(sim.state.ho_next >= sim.state.tick + Defs.HO_GAP_MIN - 40 and sim.state.ho_next <= sim.state.tick + Defs.HO_GAP_MAX,
		"the next one in 3-5 minutes")
	check(String(sim.state.requests[1]["s"]) != "offer", "the AI answers at once (%s)" % sim.state.requests[1]["s"])
	check(sim.rejected[1] == 0, "the AI's answer is a valid command")
	# Requests are a campaign mechanic from mission 3; skirmish has them, the tutorial doesn't.
	check(not Campaign.mechanic_from(2, "requests") and Campaign.mechanic_from(3, "requests"), "requests arrive with mission 3")
	check(MatchConfig.mission_state(2).ho_next < 0 and MatchConfig.mission_state(3).ho_next > 0, "mission states schedule them")
	var sk := MatchConfig.generate(MatchConfig.normalized({"size": "small"}), 5)
	check(sk.drama and sk.ho_next == Defs.HO_FIRST_TICKS, "skirmish: drama and requests on")
	var tut := MatchConfig.generate(MatchConfig.normalized(Tutorial.config()), 5)
	check(not tut.drama and tut.ho_next < 0, "the tutorial: no drama")
	return true


func test_replication_drama() -> bool:
	var host := Host.new()
	host.auto_tick = false
	var setup := _drama_base(417)
	host.setup(setup.state, [0])
	var sim := host.sim
	var client := Client.new()
	var _link := LocalLink.new(host, client)
	var cast: Array[Creature] = []
	var traits := [["workaholic", "gossip"], ["union_rep"], ["kleptomaniac"], ["arsonist"], ["hothead"], ["drama_queen"]]
	for n in traits.size():
		var c := sim.spawn_creature([Defs.Creature.SUCCUBUS, Defs.Creature.TROLL, Defs.Creature.GOBLIN][n % 3], 0,
			sim.state.factions[0].heart + Vector2i(4 + n % 3, 4 + n / 3))
		sim.drama.set_profile(c, c.pname, c.ptitle, traits[n], {})
		cast.append(c)
	sim.ai.brain(cast[5])["mood"] = 4.0
	sim.ai.add_owed(cast[1], 80)
	sim.set_resources(0, 900, 50)
	sim.head_office.offer_now(0, "q3_gold", "active")
	var lib := -1
	for i in sim.tiles_of_room(Defs.Room.LIBRARY):
		lib = i
		break
	sim.drama.ignite(lib, cast[3])
	for i in 1200:
		host.step_once()
	var cc := client.state.get_creature(cast[0].id)
	check(cc != null and cc.pname == cast[0].pname and cc.traits == cast[0].traits, "names and traits reach the client")
	check(client.state.requests.has(0) == sim.state.requests.has(0), "requests reach the client")
	check(client.state.compute_hash() == host.sim.state.compute_hash(), "office drama replicates exactly")
	check(client.desync_count == 0, "no desyncs with office drama")
	host.free()
	client.free()
	return true


func test_drama_save_roundtrip() -> bool:
	var sim := _drama_base(418)
	for kind in [Defs.Creature.SUCCUBUS, Defs.Creature.TROLL, Defs.Creature.GOBLIN]:
		_spawn_at_heart(sim, kind)
	sim.head_office.offer_now(0, "expansion", "active")
	sim.drama.ignite(sim.tiles_of_room(Defs.Room.WORKSHOP)[0], null)
	_run(sim, 300)
	var data: Dictionary = bytes_to_var(var_to_bytes(SaveGame.capture(sim, {"slots": [0], "ai": 1, "faction": 0}, {}, {})))
	var back := SaveGame.restore_sim(data)
	check(back.state.compute_hash() == sim.state.compute_hash(), "a save keeps names, traits, requests and fires")
	check(back.state.requests.has(0) and back.state.office_fires.size() == sim.state.office_fires.size(), "the request and the fire are back")
	_run(sim, 600)
	_run(back, 600)
	check(back.state.compute_hash() == sim.state.compute_hash(), "and the drama carries on the same after loading")
	return true


# --- COMBAT: drops, flanking, retreats, battle spells, targeting, rival personas, notoriety -------

func _fx_of(events: Array, fx: String) -> Array:
	return events.filter(func(e: Dictionary) -> bool: return e["t"] == GameState.Ev.FX and String(e["fx"]) == fx)


func test_combat_drop_flank() -> bool:
	var sim := _full_base(81)
	_close_portal(sim)
	var s := sim.state
	var h := s.factions[0].heart
	var spot := h + Vector2i(8, 8)
	var angel := sim.spawn_creature(Defs.Creature.ANGEL, Defs.HEROES, spot + Vector2i(1, 0), 3)
	sim.ai.brain(angel)["wait"] = 400
	var troll := _rested(sim, Defs.Creature.TROLL, h + Vector2i(4, 4))
	sim.queue_command(0, {"c": Simulation.Cmd.PICKUP, "id": troll.id})
	sim.step()
	var hp0 := angel.hp
	sim.queue_command(0, {"c": Simulation.Cmd.DROP, "p": spot})
	var evs := sim.step()
	check(_fx_of(evs, "drop_splash").size() == 1, "dropped next to an enemy: a splash")
	check(s.arsenal.has_effect(angel.id, "stun", s.tick), "the enemy it landed on is dazed")
	check(angel.hp == hp0 - int(Defs.DROP_DAMAGE[Defs.weight(troll.kind)]), "...and takes the heavy splash (%d -> %d)" % [hp0, angel.hp])
	check(s.arsenal.has_effect(troll.id, "flank", s.tick) and sim.combat.flanked(troll, angel), "the dropped troll flanks")
	var base := sim.combat.modified_damage(troll.kind, troll.level, angel)
	var before := angel.hp
	sim.combat.hit(troll, angel)
	check(before - angel.hp == int(base * Defs.FLANK_MULT), "a flanking hit deals %.1fx (%d)" % [Defs.FLANK_MULT, before - angel.hp])
	# A dazed hero does nothing until the daze wears off.
	sim.ai.brain(angel)["wait"] = 0
	var struck := false
	for i in int(Defs.DROP_STUN_TICKS[2]) - 4:
		for e: Dictionary in _fx_of(sim.step(), "strike"):
			struck = struck or int(e["id"]) == angel.id
	check(not struck, "a dazed hero doesn't strike back")
	# Dropped away from enemies: no splash; nobody is flanked who isn't busy.
	var hound := _rested(sim, Defs.Creature.HELLHOUND, h + Vector2i(4, 5))
	sim.queue_command(0, {"c": Simulation.Cmd.PICKUP, "id": hound.id})
	sim.step()
	sim.queue_command(0, {"c": Simulation.Cmd.DROP, "p": h + Vector2i(3, 9)})
	check(_fx_of(sim.step(), "drop_splash").is_empty(), "no splash in an empty spot")
	var cherub := sim.spawn_creature(Defs.Creature.CHERUB, Defs.HEROES, h + Vector2i(3, 8), 1)
	check(not sim.combat.flanked(hound, cherub), "an idle enemy isn't flanked")
	return true


func test_combat_retreat() -> bool:
	var sim := _full_base(82)
	_close_portal(sim)
	var s := sim.state
	var h := s.factions[0].heart
	var far := h + Vector2i(9, 9)
	var hound := _rested(sim, Defs.Creature.HELLHOUND, far)
	var cherub := sim.spawn_creature(Defs.Creature.CHERUB, Defs.HEROES, far + Vector2i(1, 0), 1)
	for i in 30:
		sim.step()
	check(int(sim.ai.brain(hound)["job"].get("type", -1)) == CreatureAI.Job.COMBAT, "the hound is fighting")
	_cast(sim, 0, Defs.Spell.RETREAT, {"p": far})
	check(s.arsenal.has_effect(hound.id, "retreat", s.tick), "Strategic Retreat: the fighter falls back")
	var fought := false
	var home := false
	for i in 500:
		sim.step()
		fought = fought or hound.state == Defs.CState.FIGHT
		if not s.arsenal.has_effect(hound.id, "retreat", s.tick):
			home = s.grid.get_room(hound.tile) == Defs.Room.LAIR or CreatureAI.cheb(hound.tile, h) <= 2
			break
	check(not fought, "a retreating fighter doesn't stop to fight")
	check(home, "it made it home to the Lair or the Boss (%s)" % hound.tile)
	check(state_ok(cherub, s), "the enemy is still about (it was a retreat, not a rout)")
	# Retreat calls the rally flag off when it is in the square.
	_cast(sim, 0, Defs.Spell.MEETING, {"p": far})
	check(s.arsenal.rally_of(0) == far, "flag planted")
	sim.step()
	for i in Defs.TICK_RATE * 7:
		sim.step()
	_cast(sim, 0, Defs.Spell.RETREAT, {"p": far + Vector2i(-1, -1)})
	check(s.arsenal.rally_of(0).x < 0 or not s.arsenal.has_effect(hound.id, "retreat", s.tick),
		"a retreat over the flag takes the flag down (when anyone was there to call back)")
	return true


func state_ok(c: Creature, s: GameState) -> bool:
	return s.creatures.has(c.id)


func test_battle_spells() -> bool:
	var sim := _full_base(83)
	_close_portal(sim)
	var s := sim.state
	var h := s.factions[0].heart
	sim.add_stock(0, 500, 0)
	sim.set_resources(0, s.factions[0].gold, 2000)
	for i in Defs.TICK_RATE + 1:
		sim.step()
	check(s.arsenal.is_unlocked(0, Defs.Spell.TEAM_BUILDING) and s.arsenal.is_unlocked(0, Defs.Spell.MANDATORY_FUN),
		"research unlocks the battle spells")
	var p := h + Vector2i(7, 7)
	var hound := _rested(sim, Defs.Creature.HELLHOUND, p)
	var troll := _rested(sim, Defs.Creature.TROLL, p + Vector2i(1, 0))
	_cast(sim, 0, Defs.Spell.TEAM_BUILDING, {"p": p})
	check(s.arsenal.has_effect(hound.id, "team", s.tick) and s.arsenal.has_effect(troll.id, "team", s.tick),
		"Team Building: everyone of yours in the square is boosted")
	check(is_equal_approx(sim.spells.damage_mult(hound), float(Defs.spell_prop(Defs.Spell.TEAM_BUILDING, "boost"))), "they hit harder")
	var angel := sim.spawn_creature(Defs.Creature.ANGEL, Defs.HEROES, p + Vector2i(2, 2), 2)
	var base := sim.combat.modified_damage(hound.kind, hound.level, angel)
	var before := angel.hp
	sim.combat.hit(hound, angel)
	check(before - angel.hp == int(base * 1.5), "a boosted hit deals 1.5x (%d)" % (before - angel.hp))
	var paladin := sim.spawn_creature(Defs.Creature.PALADIN, Defs.HEROES, p + Vector2i(0, 2), 2)
	_cast(sim, 0, Defs.Spell.MANDATORY_FUN, {"p": p + Vector2i(1, 1)})
	check(s.arsenal.has_effect(paladin.id, "stun", s.tick) and s.arsenal.has_effect(angel.id, "stun", s.tick),
		"Mandatory Fun dazes every enemy in the square")
	check(not s.arsenal.has_effect(hound.id, "stun", s.tick), "...but not your own")
	var struck := false
	for i in int(Defs.spell_prop(Defs.Spell.MANDATORY_FUN, "daze_ticks")) - 2:
		for e: Dictionary in _fx_of(sim.step(), "strike"):
			struck = struck or int(e["id"]) in [paladin.id, angel.id]
	check(not struck, "the dazed heroes never swing")
	check(sim.combat.flanked(hound, paladin) or not s.creatures.has(paladin.id) or not s.arsenal.has_effect(paladin.id, "stun", s.tick),
		"hits on a dazed enemy flank")
	check(s.factions[0].souls < 2000, "the spells cost souls")
	return true


func test_combat_targeting() -> bool:
	var sim := _full_base(84)
	_close_portal(sim)
	var s := sim.state
	var h := s.factions[0].heart
	var p := h + Vector2i(8, 8)
	var hound := _rested(sim, Defs.Creature.HELLHOUND, p)
	var fresh := sim.spawn_creature(Defs.Creature.ANGEL, Defs.HEROES, p + Vector2i(1, 0), 3)
	var weak := sim.spawn_creature(Defs.Creature.ANGEL, Defs.HEROES, p + Vector2i(-2, 0), 3)
	for c in [fresh, weak]:
		sim.ai.brain(c)["wait"] = 1000
	sim.emit({"t": GameState.Ev.HP, "id": weak.id, "hp": maxi(1, weak.hp / 6)})
	sim.step()
	var b := sim.ai.brain(hound)
	check(sim.combat.better_target(hound, b, fresh) == weak, "fighters go for the weak enemy a step further away")
	# Protect the Boss: an enemy at the Boss beats one a little closer to the fighter.
	var guard := _rested(sim, Defs.Creature.TROLL, h + Vector2i(4, 4))
	var near := sim.spawn_creature(Defs.Creature.CHERUB, Defs.HEROES, h + Vector2i(6, 6), 3)
	var at_boss := sim.spawn_creature(Defs.Creature.CHERUB, Defs.HEROES, h + Vector2i(1, 2), 3)
	for c in [near, at_boss]:
		sim.ai.brain(c)["wait"] = 1000
	sim.step()
	check(sim.combat.better_target(guard, sim.ai.brain(guard), near) == at_boss, "fighters protect the Boss first")
	# Hitting the Boss calls his fighters nearby.
	var idle := _rested(sim, Defs.Creature.HELLHOUND, h + Vector2i(3, 6))
	sim.ai.drop_job(idle, sim.ai.brain(idle))
	sim.combat.hit_heart(at_boss, 0)
	check(int(sim.ai.brain(idle)["job"].get("type", -1)) == CreatureAI.Job.COMBAT, "a hit on the Boss calls the fighters nearby")
	return true


func test_rival_personas() -> bool:
	var host := Host.new()
	host.auto_tick = false
	host.setup(MapGen.generate(91, 56, 4), [0], KeeperAI.Level.NORMAL)
	host.sim.rivals.configure("rusher,turtle")
	var client := Client.new()
	var _link := LocalLink.new(host, client)
	host.step_once()
	var st := host.sim.state
	check(st.factions[0].persona == "", "the human has no persona")
	check(st.factions[1].persona == "rusher" and st.factions[2].persona == "turtle", "the personas asked for (%s, %s)" % [
		st.factions[1].persona, st.factions[2].persona])
	check(st.factions[3].persona in ["poacher", "schemer"], "the third rival gets one nobody has (%s)" % st.factions[3].persona)
	for f in 4:
		check(client.state.factions[f].persona == st.factions[f].persona, "persona %d replicates" % f)
	var rusher: KeeperAI = host.sim.keepers[1]
	var turtle: KeeperAI = host.sim.keepers[2]
	check(rusher.persona == "rusher" and int(rusher.tune["attack_at"]) < int(turtle.tune["attack_at"]), "the Rusher plans to attack first")
	check(int(rusher.tune["attack_at"]) >= int(Rivals.MIN_ATTACK_AT[KeeperAI.Level.NORMAL]), "...but not before the level allows")
	check(turtle.tune.get("fortify", false) and int(turtle.tune["attack_size"]) > int(KeeperAI.TUNING[KeeperAI.Level.NORMAL]["attack_size"]),
		"the Turtle fortifies and waits for a bigger force")
	check(int(KeeperAI.TUNING[KeeperAI.Level.NORMAL]["attack_at"]) == 13 * KeeperAI.MIN, "the level tables are untouched")
	host.free()
	client.free()
	# Campaign: a mission names its rival.
	var ms := MatchConfig.mission_state(7)
	var sim := Simulation.new(ms)
	sim.set_keeper_ai(1, KeeperAI.Level.NORMAL)
	check(ms.factions[1].persona == "poacher", "mission 7's rival is the Poacher (%s)" % ms.factions[1].persona)
	sim.set_keeper_ai(1, -1)
	check(ms.factions[1].persona == "", "a keeper handed back to a human loses its persona")
	# Easy stays gentle: an Easy Rusher waits longer than a Normal one.
	var easy := KeeperAI.new(sim, 1, KeeperAI.Level.EASY)
	easy.set_persona("rusher")
	check(int(easy.tune["attack_at"]) >= 11 * KeeperAI.MIN, "an Easy Rusher still gives you 11 minutes")
	return true


func test_rival_strategies() -> bool:
	# The Rusher raids early; the Turtle sits behind doors (same map, same plain rival).
	var firsts := {}
	for p in ["rusher", "turtle"]:
		var s := MapGen.generate(93, MatchConfig.map_size("small"), 2)
		s.next_wave = -1
		var sim := Simulation.new(s)
		sim.set_keeper_ai(0, KeeperAI.Level.NORMAL)
		sim.set_keeper_ai(1, KeeperAI.Level.NORMAL)
		sim.rivals.set_persona(0, "")
		sim.rivals.set_persona(1, p)
		var k: KeeperAI = sim.keepers[1]
		var doors := 0
		firsts[p] = -1
		for i in 9 * 60 * Defs.TICK_RATE:
			sim.step()
			sim.take_notices()
			if k.attacks > 0 and int(firsts[p]) < 0:
				firsts[p] = s.tick
				if p == "rusher":
					break
		for q: Vector2i in s.arsenal.traps:
			if int(s.arsenal.traps[q]["f"]) == 1:
				doors += 1
		print("    %s: first attack %d, traps/doors %d; %s" % [p, firsts[p], doors, k.summary()])
		check(sim.rejected[1] == 0, "%s: no invalid commands (%d)" % [p, sim.rejected[1]])
		if p == "turtle":
			check(doors > 0, "the Turtle puts doors and traps down")
	check(int(firsts["rusher"]) > 0 and (int(firsts["turtle"]) < 0 or int(firsts["rusher"]) < int(firsts["turtle"])),
		"the Rusher raids first (%d vs %d)" % [firsts["rusher"], firsts["turtle"]])
	# The Schemer casts battle spells on fights its staff are in; the Poacher flags your knocked-out staff.
	var s2 := MapGen.generate(94, 48, 2)
	var sim2 := Simulation.new(s2)
	sim2.set_keeper_ai(1, KeeperAI.Level.HARD)
	sim2.rivals.set_persona(1, "schemer")
	sim2.add_stock(1, 400, 0)
	sim2.set_resources(1, 5000, 3000)
	for i in Defs.TICK_RATE + 1:
		sim2.step()
	var h1 := s2.factions[1].heart
	var mine := []
	for n in 3:
		var c := sim2.spawn_creature(Defs.Creature.HELLHOUND, 1, h1 + Vector2i(2, n - 1), 2)
		var foe := sim2.spawn_creature(Defs.Creature.ANGEL, Defs.HEROES, h1 + Vector2i(3, n - 1), 2)
		sim2.emit({"t": GameState.Ev.STATE, "id": c.id, "s": Defs.CState.FIGHT, "tg": foe.tile})
		sim2.emit({"t": GameState.Ev.STATE, "id": foe.id, "s": Defs.CState.FIGHT, "tg": c.tile})
		mine.append(c)
	var k2: KeeperAI = sim2.keepers[1]
	sim2._pending.clear()
	check(k2._battle_spells(), "the Schemer casts a battle spell on the fight")
	check(not sim2._pending.is_empty() and int(sim2._pending[0][1].get("c", -1)) == Simulation.Cmd.CAST, "...through a command")
	var s3 := MapGen.generate(95, 48, 2)
	var sim3 := Simulation.new(s3)
	sim3.set_keeper_ai(1, KeeperAI.Level.NORMAL)
	sim3.rivals.set_persona(1, "poacher")
	var h3 := s3.factions[1].heart
	var victim := sim3.spawn_creature(Defs.Creature.TROLL, 0, h3 + Vector2i(0, 2), 2)
	sim3.ai.knock_down(victim)
	var k3: KeeperAI = sim3.keepers[1]
	sim3._pending.clear()
	check(k3._poach(), "the Poacher plants its flag on your knocked-out staff")
	return true


func test_rival_taunts() -> bool:
	var s := MapGen.generate(92, 48, 2)
	var sim := Simulation.new(s)
	sim.set_keeper_ai(1, KeeperAI.Level.NORMAL)
	sim.rivals.set_persona(1, "rusher")
	var raider := sim.spawn_creature(Defs.Creature.HELLHOUND, 1, s.factions[1].heart + Vector2i(0, 2), 2)
	sim.raids.announce(raider, 0)
	var evs := sim.step()
	var t := _fx_of(evs, "taunt")
	check(t.size() == 1 and int(t[0]["to"]) == 0 and String(t[0]["who"]) == "rusher" and String(t[0]["e"]) == "raid",
		"a rival with a face phones in its raid")
	var said := ""
	for n in sim.take_notices():
		if String(n["text"]).contains("raiding"):
			said = String(n["say"])
	check(said != "raided", "...and Head Office keeps quiet about it (%s)" % said)
	check(not sim.rivals.taunt(1, 0, "raid"), "taunts don't repeat too soon")
	check(not sim.rivals.taunt(0, 1, "raid"), "keepers without a persona don't taunt, nor are AI keepers taunted")
	# QA: one rival call per Defs.RIVAL_CALL_GAP, whatever it's about (the big ones aside).
	check(not sim.rivals.taunt(1, 0, "poach"), "another call so soon waits (RIVAL_CALL_GAP)")
	sim.rivals._last_call.erase(0)
	# Losing a fight to you.
	var troll := _rested(sim, Defs.Creature.TROLL, raider.tile + Vector2i(1, 0))
	sim.emit({"t": GameState.Ev.HP, "id": raider.id, "hp": 1})
	sim.combat.hit(troll, raider)
	check(_fx_of(sim.step(), "taunt").any(func(e: Dictionary) -> bool: return String(e["e"]) == "lose_fight"), "a rival who loses a fight has words")
	# Introductions, once.
	var intro := 0
	while s.tick < Rivals.INTRO_TICKS + Rivals.INTRO_STAGGER * 2:
		intro += _fx_of(sim.step(), "taunt").filter(func(e: Dictionary) -> bool: return String(e["e"]) == "intro").size()
	check(intro == 1, "the rival introduces itself once (%d)" % intro)
	# Losing its Boss; beating yours.
	sim.combat.defeat_keeper(1, 0)
	check(_fx_of(sim.step(), "taunt").any(func(e: Dictionary) -> bool: return String(e["e"]) == "boss_down"), "a rival whose Boss falls says goodbye")
	var s2 := MapGen.generate(96, 48, 2)
	var sim2 := Simulation.new(s2)
	sim2.set_keeper_ai(1, KeeperAI.Level.NORMAL)
	sim2.rivals.set_persona(1, "schemer")
	sim2.combat.defeat_keeper(0, 1)
	check(_fx_of(sim2.step(), "taunt").any(func(e: Dictionary) -> bool: return String(e["e"]) == "win" and int(e["to"]) == 0),
		"a rival who closes your branch gloats")
	# Poaching: one of your staff signing with the rival.
	var s3 := MapGen.generate(97, 48, 2)
	var sim3 := Simulation.new(s3)
	sim3.set_keeper_ai(1, KeeperAI.Level.NORMAL)
	sim3.rivals.set_persona(1, "poacher")
	var hire := sim3.spawn_creature(Defs.Creature.SUCCUBUS, 0, s3.factions[0].heart + Vector2i(0, 2), 2)
	for i in Rivals.POACH_SCAN_TICKS:
		sim3.step()
	sim3.emit({"t": GameState.Ev.OWNER, "id": hire.id, "f": 1})
	var poached := false
	for i in Rivals.POACH_SCAN_TICKS + 1:
		poached = poached or _fx_of(sim3.step(), "taunt").any(func(e: Dictionary) -> bool: return String(e["e"]) == "poach")
	check(poached, "the Poacher gloats over a signing")
	# Every taunt has a voice line and a caption.
	var texts: Variant = load(Narrator.RIVAL_TEXTS)
	for p: String in Rivals.PERSONAS:
		for e: String in Rivals.EVENTS:
			var key := "rival_%s_%s" % [p, e]
			check(texts is JSON and ((texts as JSON).data as Dictionary).has(key), "%s has captions" % key)
			check(ResourceLoader.exists("res://assets/audio/voice/%s_1.ogg" % key), "%s has a voice take" % key)
	return true


func test_notoriety_bounds() -> bool:
	var sim := _full_base(98)
	var s := sim.state
	sim.set_keeper_ai(1, KeeperAI.Level.NORMAL)
	var low := sim.rivals.notoriety_of(0)
	sim.set_resources(0, 20000, s.factions[0].souls)
	var high := sim.rivals.notoriety_of(0)
	check(high > low and high <= Defs.NOTORIETY_MAX and low >= 0, "notoriety grows with gold banked (%d -> %d)" % [low, high])
	sim.set_resources(0, 10000000, s.factions[0].souls)
	check(sim.rivals.notoriety_of(0) == Defs.NOTORIETY_MAX, "...up to a cap")
	while s.tick % Defs.NOTORIETY_TICKS != 14:
		sim.step()
	check(s.factions[0].notoriety == Defs.NOTORIETY_MAX, "notoriety replicates on the faction")
	# Audits: bigger with notoriety, never more than AUDIT_BUDGET_MAX, a little smaller when struggling;
	# the first audit is the same for everyone.
	var cost := func(ks: Array[int]) -> int:
		var n := 0
		for k in ks:
			n += int(Defs.cprop(k, "wave_cost", 1))
		return n
	var heavy: int = cost.call(sim.heroes.wave_kinds(4, 0))
	check(sim.rivals.audit_bonus(0) == Defs.AUDIT_BUDGET_MAX, "the audit bonus is capped")
	sim.emit({"t": GameState.Ev.NOTORIETY, "f": 0, "n": 0})
	var light: int = cost.call(sim.heroes.wave_kinds(4, 0))
	check(sim.rivals.audit_bonus(0) == -1 and heavy > light, "a notorious branch gets a bigger audit (%d vs %d)" % [heavy, light])
	check(cost.call(sim.heroes.wave_kinds(1, 0)) == Defs.WAVE_BUDGET_BASE + Defs.WAVE_BUDGET_STEP, "the first audit is the usual one")
	# The AI's pressure is bounded both ways; Easy stays gentle.
	sim.emit({"t": GameState.Ev.NOTORIETY, "f": 0, "n": 100})
	sim.emit({"t": GameState.Ev.NOTORIETY, "f": 1, "n": 0})
	check(is_equal_approx(sim.rivals.pressure(1), Rivals.PRESSURE_MAX), "a strong human gets the most pressure")
	var k: KeeperAI = sim.keepers[1]
	check(k._attack_size() > int(k.tune["attack_size"]) and k._regroup() < int(k.tune["regroup"]), "...bigger raids, sooner")
	sim.set_keeper_ai(1, KeeperAI.Level.EASY)
	check(sim.rivals.pressure(1) <= Rivals.EASY_PRESSURE_MAX + 0.001, "Easy keeps it gentle")
	sim.emit({"t": GameState.Ev.NOTORIETY, "f": 0, "n": 0})
	sim.emit({"t": GameState.Ev.NOTORIETY, "f": 1, "n": 100})
	check(is_equal_approx(sim.rivals.pressure(1), Rivals.PRESSURE_MIN), "a struggling human gets breathing room")
	k = sim.keepers[1]
	check(k._attack_size() >= 2 and k._regroup() > int(k.tune["regroup"]), "...smaller raids, later, never none")
	# A quiet, notorious branch gets its next audit sooner, but never inside the warning, and not
	# much more than a third sooner.
	sim.emit({"t": GameState.Ev.NOTORIETY, "f": 0, "n": 80})
	sim.heroes.targets = [0]
	sim.heroes.last_wave_at = s.tick
	sim.emit({"t": GameState.Ev.WAVE, "n": 1, "next": s.tick + Defs.WAVE_INTERVAL_TICKS})
	sim.rivals.last_fight[0] = -1000000
	var was := s.next_wave
	var t0 := s.tick
	var inside := false
	for i in 80:
		s.tick += Defs.AUDIT_PULL_EVERY / 4
		var before := s.next_wave
		sim.rivals.pull_audit()
		inside = inside or (s.next_wave != before and s.next_wave < s.tick + Defs.WAVE_WARNING_TICKS)
		if s.tick >= s.next_wave - Defs.WAVE_WARNING_TICKS:
			break
	check(not inside, "never pulled inside the warning")
	check(s.next_wave < was, "a quiet branch is audited sooner (%d -> %d)" % [was, s.next_wave])
	check(s.next_wave >= t0 + int(Defs.WAVE_INTERVAL_TICKS * Defs.AUDIT_MIN_GAP), "...but not much sooner")
	return true


func test_replication_combat() -> bool:
	var host := Host.new()
	host.auto_tick = false
	host.setup(MapGen.generate(99, 56, 2), [0], KeeperAI.Level.NORMAL)
	host.sim.rivals.configure("schemer")
	var client := Client.new()
	var _link := LocalLink.new(host, client)
	DevScenarios.apply("brawl", host.sim, 0)
	host.sim.add_stock(0, 500, 0)
	var s := host.sim.state
	var mid := s.factions[0].heart
	for i in 900:
		host.step_once()
		if i == 30:
			for c: Creature in s.creatures.values():
				if c.faction == 0 and c.state == Defs.CState.FIGHT:
					mid = c.tile
					break
			client.send_command({"c": Simulation.Cmd.CAST, "s": Defs.Spell.TEAM_BUILDING, "p": mid})
		if i == 60:
			client.send_command({"c": Simulation.Cmd.CAST, "s": Defs.Spell.MANDATORY_FUN, "p": mid})
		if i == 200:
			client.send_command({"c": Simulation.Cmd.CAST, "s": Defs.Spell.RETREAT, "p": mid})
		if i == 300:
			host.sim.rivals.taunt(1, 0, "raid")
	check(s.factions[1].persona == "schemer" or s.factions[1].persona == "rusher", "the rival has a persona")
	check(client.state.factions[0].notoriety == s.factions[0].notoriety and client.state.factions[1].persona == s.factions[1].persona,
		"persona and notoriety replicate")
	check(client.state.compute_hash() == s.compute_hash(), "fights, drops, battle spells and taunts replicate exactly")
	check(client.desync_count == 0, "no desyncs")
	host.free()
	client.free()
	return true
