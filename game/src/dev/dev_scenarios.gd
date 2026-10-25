class_name DevScenarios
extends RefCounted
## Host-side setups for playtesting and screenshots (--scenario=NAME).
## Everything goes through sim.emit / commands, so clients stay in sync.


static func apply(scenario: String, sim: Simulation, f: int) -> void:
	match scenario:
		"rooms":
			_rooms(sim, f)
		_:
			push_warning("Unknown scenario: " + scenario)


## A furnished base: treasury, lair, break room, a claimed corridor to the starter
## portal, plenty of gold and a few hellhounds (one tired, one hungry).
static func _rooms(sim: Simulation, f: int) -> void:
	var s := sim.state
	var g := s.grid
	var h := s.factions[f].heart
	var level := g.get_elev(h)
	var dir := Vector2i(signi(g.width / 2 - h.x), signi(g.height / 2 - h.y))
	var a := h + Vector2i(3 * dir.x, -3 * dir.y)
	var b := h + Vector2i(10 * dir.x, 10 * dir.y)
	for y in range(mini(a.y, b.y), maxi(a.y, b.y) + 1):
		for x in range(mini(a.x, b.x), maxi(a.x, b.x) + 1):
			var p := Vector2i(x, y)
			var i := g.idx(p)
			if g.room[i] == Defs.Room.HEART or g.kind[i] == Defs.Tile.HEART:
				continue
			var k := Defs.Tile.PORTAL if g.kind[i] == Defs.Tile.PORTAL else Defs.Tile.FLOOR
			sim.emit({"t": GameState.Ev.TILE, "p": p, "k": k, "o": f, "h": 0, "e": level})
	sim.set_resources(f, 20000, s.factions[f].souls + 300)
	var o := func(dx: int, dy: int) -> Vector2i: return h + Vector2i(dx * dir.x, dy * dir.y)
	sim.queue_command(f, {"c": Simulation.Cmd.BUILD_ROOM, "a": o.call(3, -3), "b": o.call(5, -1), "r": Defs.Room.TREASURY})
	sim.queue_command(f, {"c": Simulation.Cmd.BUILD_ROOM, "a": o.call(7, -3), "b": o.call(9, -1), "r": Defs.Room.LAIR})
	sim.queue_command(f, {"c": Simulation.Cmd.BUILD_ROOM, "a": o.call(3, 1), "b": o.call(6, 3), "r": Defs.Room.BREAK_ROOM})
	for n in 3:
		var hound := sim.spawn_creature(Defs.Creature.HELLHOUND, f, o.call(7 + n, 1))
		if n == 0:
			sim.ai.brain(hound)["energy"] = 8.0
		elif n == 1:
			sim.ai.brain(hound)["food"] = 8.0
