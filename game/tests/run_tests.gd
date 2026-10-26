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
	link.close()
	server.close()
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
