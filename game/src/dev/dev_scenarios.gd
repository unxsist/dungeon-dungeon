class_name DevScenarios
extends RefCounted
## Host-side setups for playtesting and screenshots (--scenario=NAME).
## Everything goes through sim.emit / commands, so clients stay in sync.


static func apply(scenario: String, sim: Simulation, f: int) -> void:
	match scenario:
		"rooms":
			_rooms(sim, f)
		"staff":
			_staff(sim, f)
		"gallery":
			_gallery(sim, f)
		"showrooms":
			_showrooms(sim, f)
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


## Every room and one of each recruit. The budget covers the rooms exactly, so payday
## leaves everyone unpaid: expect strikes, grumbling and, eventually, brawls and quitting.
static func _staff(sim: Simulation, f: int) -> void:
	var s := sim.state
	var g := s.grid
	var h := s.factions[f].heart
	var level := g.get_elev(h)
	var dir := Vector2i(signi(g.width / 2 - h.x), signi(g.height / 2 - h.y))
	var o := func(dx: int, dy: int) -> Vector2i: return h + Vector2i(dx * dir.x, dy * dir.y)
	var a: Vector2i = o.call(3, -3)
	var b: Vector2i = o.call(10, 10)
	for y in range(mini(a.y, b.y), maxi(a.y, b.y) + 1):
		for x in range(mini(a.x, b.x), maxi(a.x, b.x) + 1):
			var p := Vector2i(x, y)
			var i := g.idx(p)
			if g.room[i] == Defs.Room.HEART or g.kind[i] == Defs.Tile.HEART:
				continue
			var k := Defs.Tile.PORTAL if g.kind[i] == Defs.Tile.PORTAL else Defs.Tile.FLOOR
			sim.emit({"t": GameState.Ev.TILE, "p": p, "k": k, "o": f, "h": 0, "e": level})
	var plan := [
		[Defs.Room.TREASURY, Vector2i(3, -3), Vector2i(5, -1)],
		[Defs.Room.LAIR, Vector2i(7, -3), Vector2i(9, -1)],
		[Defs.Room.BREAK_ROOM, Vector2i(3, 1), Vector2i(6, 3)],
		[Defs.Room.LIBRARY, Vector2i(8, 1), Vector2i(10, 3)],
		[Defs.Room.WORKSHOP, Vector2i(3, 5), Vector2i(5, 7)],
	]
	var budget := 0
	for r in plan:
		var size: Vector2i = (r[2] - r[1]).abs() + Vector2i.ONE
		budget += size.x * size.y * int(Defs.room_prop(r[0], "cost"))
		sim.queue_command(f, {"c": Simulation.Cmd.BUILD_ROOM, "a": o.call(r[1].x, r[1].y), "b": o.call(r[2].x, r[2].y), "r": r[0]})
	sim.set_resources(f, budget, s.factions[f].souls + 300)
	var cast := [
		[Defs.Creature.SUCCUBUS, Vector2i(9, 2), 60.0, 0],
		[Defs.Creature.TROLL, Vector2i(4, 6), 30.0, 80],
		[Defs.Creature.GOBLIN, Vector2i(4, -2), 24.0, 60],
		[Defs.Creature.HELLHOUND, Vector2i(7, 5), 40.0, 0],
		[Defs.Creature.HELLHOUND, Vector2i(8, 6), 70.0, 0],
	]
	for entry in cast:
		var c := sim.spawn_creature(entry[0], f, o.call(entry[1].x, entry[1].y))
		var br := sim.ai.brain(c)
		br["mood"] = entry[2]
		if entry[3] > 0:
			sim.ai.add_owed(c, entry[3])


## Art review: one of each creature in a row on open floor, frozen in place.
static func _gallery(sim: Simulation, f: int) -> void:
	var s := sim.state
	var g := s.grid
	var h := s.factions[f].heart
	var level := g.get_elev(h)
	for y in range(h.y + 3, h.y + 7):
		for x in range(h.x - 3, h.x + 9):
			var p := Vector2i(x, y)
			sim.emit({"t": GameState.Ev.TILE, "p": p, "k": Defs.Tile.FLOOR, "o": f, "h": 0, "e": level})
	var kinds := [Defs.Creature.IMP, Defs.Creature.GOBLIN, Defs.Creature.SUCCUBUS, Defs.Creature.TROLL, Defs.Creature.HELLHOUND]
	for n in kinds.size():
		var c := sim.spawn_creature(kinds[n], f, h + Vector2i(-2 + n * 2, 5))
		sim.ai.brain(c)["wait"] = 1000000
	for c: Creature in s.creatures.values():
		if c.kind == Defs.Creature.IMP and c.faction == f:
			sim.ai.brain(c)["wait"] = 1000000


## Room art review: every room type at 6x6 and 3x3, plus a 10x10 one, carved out of the
## rock (so they have real walls) along corridors, with a full treasury and some staff.
static func _showrooms(sim: Simulation, f: int) -> void:
	var s := sim.state
	var g := s.grid
	var h := s.factions[f].heart
	var level := g.get_elev(h)
	var dir := Vector2i(signi(g.width / 2 - h.x), signi(g.height / 2 - h.y))
	var o := func(dx: int, dy: int) -> Vector2i: return h + Vector2i(dx * dir.x, dy * dir.y)
	var carve := func(a: Vector2i, b: Vector2i) -> void:
		for y in range(a.y, b.y + 1):
			for x in range(a.x, b.x + 1):
				var p: Vector2i = o.call(x, y)
				if not g.in_bounds(p) or g.room[g.idx(p)] == Defs.Room.HEART or g.kind[g.idx(p)] == Defs.Tile.HEART:
					continue
				var k := Defs.Tile.PORTAL if g.kind[g.idx(p)] == Defs.Tile.PORTAL else Defs.Tile.FLOOR
				sim.emit({"t": GameState.Ev.TILE, "p": p, "k": k, "o": f, "h": 0, "e": level})
	var training: int = Defs.Room.get("TRAINING", -1)
	var plan := [
		[Defs.Room.TREASURY, Vector2i(3, 4), Vector2i(8, 9)],
		[Defs.Room.LAIR, Vector2i(10, 4), Vector2i(15, 9)],
		[Defs.Room.BREAK_ROOM, Vector2i(17, 4), Vector2i(22, 9)],
		[Defs.Room.LIBRARY, Vector2i(24, 4), Vector2i(29, 9)],
		[Defs.Room.WORKSHOP, Vector2i(3, 11), Vector2i(8, 16)],
		[training if training >= 0 else Defs.Room.BREAK_ROOM, Vector2i(10, 11), Vector2i(15, 16)],
		[Defs.Room.TREASURY, Vector2i(17, 11), Vector2i(19, 13)],
		[Defs.Room.LAIR, Vector2i(21, 11), Vector2i(23, 13)],
		[Defs.Room.BREAK_ROOM, Vector2i(25, 11), Vector2i(27, 13)],
		[Defs.Room.LIBRARY, Vector2i(17, 14), Vector2i(19, 16)],
		[Defs.Room.WORKSHOP, Vector2i(21, 14), Vector2i(23, 16)],
		[training if training >= 0 else Defs.Room.LAIR, Vector2i(25, 14), Vector2i(27, 16)],
		[Defs.Room.LAIR, Vector2i(3, 18), Vector2i(12, 27)],
		[Defs.Room.WORKSHOP, Vector2i(14, 18), Vector2i(23, 27)],
	]
	# Corridors run south of each row, so every room has a solid north wall for posters.
	carve.call(Vector2i(2, 3), Vector2i(2, 28))
	carve.call(Vector2i(2, 10), Vector2i(30, 10))
	carve.call(Vector2i(2, 17), Vector2i(30, 17))
	carve.call(Vector2i(2, 28), Vector2i(30, 28))
	for r in plan:
		carve.call(r[1], r[2])
		sim.queue_command(f, {"c": Simulation.Cmd.BUILD_ROOM, "a": o.call(r[1].x, r[1].y), "b": o.call(r[2].x, r[2].y), "r": r[0]})
	sim.set_resources(f, 200000, s.factions[f].souls + 300)
	var cast := [
		[Defs.Creature.GOBLIN, Vector2i(5, 6)], [Defs.Creature.SUCCUBUS, Vector2i(26, 6)],
		[Defs.Creature.TROLL, Vector2i(5, 13)], [Defs.Creature.TROLL, Vector2i(18, 22)],
		[Defs.Creature.HELLHOUND, Vector2i(12, 6)], [Defs.Creature.HELLHOUND, Vector2i(19, 6)],
	]
	for entry in cast:
		sim.spawn_creature(entry[0], f, o.call(entry[1].x, entry[1].y))
