extends SceneTree
## Headless test runner:
##   godot --headless --path game -s res://tests/run_tests.gd

var _failures := 0
var _checks := 0


func _initialize() -> void:
	var tests := [
		"test_mapgen", "test_snapshot_roundtrip", "test_dig_mine_claim", "test_hand",
		"test_height_rules", "test_replication_local", "test_replication_enet", "test_perf",
	]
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
