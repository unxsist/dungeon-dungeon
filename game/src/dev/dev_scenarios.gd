class_name DevScenarios
extends RefCounted
## Host-side setups for playtesting and screenshots (--scenario=NAME).
## Everything goes through sim.emit / commands, so clients stay in sync.


## Diagonal direction from a heart towards the map centre (both components non-zero, so
## layouts work for corner and triangle starts alike).
static func _toward_centre(g: Grid, h: Vector2i) -> Vector2i:
	var d := Vector2i(signi(g.width / 2 - h.x), signi(g.height / 2 - h.y))
	return Vector2i(d.x if d.x != 0 else 1, d.y if d.y != 0 else 1)


static func apply(scenario: String, sim: Simulation, f: int) -> void:
	match scenario:
		"rooms":
			_rooms(sim, f)
		"staff":
			_staff(sim, f)
		"gallery":
			_gallery(sim, f)
		"invasion":
			_invasion(sim, f, true)
		"siege":
			_invasion(sim, f, false)
		"heroes":
			_hero_gallery(sim, f)
		"rival":
			pass  # Session fast-forwards the match with every keeper on AI (see Session._warmup).
		"raid":
			_raid(sim, f)
		_:
			push_warning("Unknown scenario: " + scenario)


## A furnished base: treasury, lair, break room, a claimed corridor to the starter
## portal, plenty of gold and a few hellhounds (one tired, one hungry).
static func _rooms(sim: Simulation, f: int) -> void:
	var s := sim.state
	var g := s.grid
	var h := s.factions[f].heart
	var level := g.get_elev(h)
	var dir := _toward_centre(g, h)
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
	var dir := _toward_centre(g, h)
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


## A furnished, well-paid base with a Training Room and seasoned staff; a tunnel from the
## Pearly Gate and a hero wave (wave 4: angels, cherubs and paladins) on its way now.
## siege (staffed = false): the same base without staff, and heroes already at the Heart.
static func _invasion(sim: Simulation, f: int, staffed: bool) -> void:
	var s := sim.state
	var g := s.grid
	var h := s.factions[f].heart
	var level := g.get_elev(h)
	var dir := _toward_centre(g, h)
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
	sim.set_resources(f, 30000, s.factions[f].souls + 300)
	var plan := [
		[Defs.Room.TREASURY, Vector2i(3, -3), Vector2i(5, -1)],
		[Defs.Room.LAIR, Vector2i(7, -3), Vector2i(10, -1)],
		[Defs.Room.BREAK_ROOM, Vector2i(3, 1), Vector2i(6, 3)],
		[Defs.Room.LIBRARY, Vector2i(8, 1), Vector2i(10, 3)],
		[Defs.Room.WORKSHOP, Vector2i(3, 5), Vector2i(5, 7)],
		[Defs.Room.TRAINING, Vector2i(7, 5), Vector2i(10, 8)],
	]
	for r in plan:
		sim.queue_command(f, {"c": Simulation.Cmd.BUILD_ROOM, "a": o.call(r[1].x, r[1].y), "b": o.call(r[2].x, r[2].y), "r": r[0]})
	var cast := [
		[Defs.Creature.HELLHOUND, Vector2i(8, 6), 4],
		[Defs.Creature.HELLHOUND, Vector2i(9, 7), 2],
		[Defs.Creature.HELLHOUND, Vector2i(6, -2), 1],
		[Defs.Creature.TROLL, Vector2i(4, 6), 3],
		[Defs.Creature.SUCCUBUS, Vector2i(9, 2), 2],
		[Defs.Creature.GOBLIN, Vector2i(4, -2), 1],
	]
	if not staffed:
		cast = []
		for c: Creature in s.creatures.values().duplicate():
			if c.faction == f:
				sim.despawn_creature(c, "quit")
		for n in 3:
			var kind: int = [Defs.Creature.PALADIN, Defs.Creature.ANGEL, Defs.Creature.CHERUB][n]
			sim.spawn_creature(kind, Defs.HEROES, h + Vector2i(n - 1, 2), 3)
		sim.emit({"t": GameState.Ev.HEART, "f": f, "hp": Defs.HEART_HP * 2 / 5})
	for entry in cast:
		var c := sim.spawn_creature(entry[0], f, o.call(entry[1].x, entry[1].y), entry[2])
		var br := sim.ai.brain(c)
		br["energy"] = 100.0
		br["food"] = 100.0
		br["mood"] = 90.0
	# Open a tunnel from the gate to the base, then send the wave.
	var gate := sim.heroes.gate_for(f)
	if gate.x >= 0:
		_tunnel(sim, gate, h, f, level)
	sim.emit({"t": GameState.Ev.WAVE, "n": 3, "next": s.tick})
	sim.heroes.start_wave()


## Unclaimed floor from the gate towards p until it meets the faction's territory.
static func _tunnel(sim: Simulation, from: Vector2i, to: Vector2i, f: int, level: int) -> void:
	var g := sim.state.grid
	var p := from
	while p != to:
		var step := Vector2i(signi(to.x - p.x), signi(to.y - p.y))
		if absi(to.x - p.x) > absi(to.y - p.y):
			step.y = 0
		elif absi(to.y - p.y) > absi(to.x - p.x):
			step.x = 0
		p += step
		if g.is_owned_by(p, f) and not Defs.is_solid(g.get_kind(p)):
			break
		for side in [Vector2i.ZERO, Vector2i(step.y, step.x)]:
			var q: Vector2i = p + side
			var k := g.get_kind(q)
			if k == Defs.Tile.GATE or k == Defs.Tile.PORTAL or g.get_room(q) != Defs.Room.NONE or g.is_owned_by(q, f):
				continue
			sim.emit({"t": GameState.Ev.TILE, "p": q, "k": Defs.Tile.FLOOR, "o": Defs.NO_FACTION, "h": 0, "e": level})
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			var q := from + Vector2i(dx, dy)
			if g.get_kind(q) != Defs.Tile.GATE:
				sim.emit({"t": GameState.Ev.TILE, "p": q, "k": Defs.Tile.FLOOR, "o": Defs.NO_FACTION, "h": 0, "e": level})
			else:
				sim.emit({"t": GameState.Ev.TILE, "p": q, "k": Defs.Tile.GATE, "o": Defs.NO_FACTION, "h": 0, "e": level})


## Art review for the heroes: one of each next to a few staff, frozen in place.
static func _hero_gallery(sim: Simulation, f: int) -> void:
	var s := sim.state
	var g := s.grid
	var h := s.factions[f].heart
	var level := g.get_elev(h)
	for y in range(h.y + 3, h.y + 11):
		for x in range(h.x - 3, h.x + 11):
			var p := Vector2i(x, y)
			sim.emit({"t": GameState.Ev.TILE, "p": p, "k": Defs.Tile.FLOOR, "o": f, "h": 0, "e": level})
	var kinds := [Defs.Creature.CHERUB, Defs.Creature.ANGEL, Defs.Creature.PALADIN, Defs.Creature.IMP,
		Defs.Creature.TROLL, Defs.Creature.HELLHOUND]
	for n in kinds.size():
		var fac := Defs.HEROES if Defs.is_hero(kinds[n]) else f
		var c := sim.spawn_creature(kinds[n], fac, h + Vector2i(-2 + n * 2, 5))
		sim.ai.brain(c)["wait"] = 1000000
	# Second row: poses. A knocked-down goblin and hellhound, a troll and a hound training.
	var poses := [[Defs.Creature.GOBLIN, Defs.CState.DOWN], [Defs.Creature.HELLHOUND, Defs.CState.DOWN],
		[Defs.Creature.TROLL, Defs.CState.TRAIN], [Defs.Creature.HELLHOUND, Defs.CState.TRAIN], [Defs.Creature.ANGEL, Defs.CState.FIGHT]]
	for n in poses.size():
		var kind: int = poses[n][0]
		var c := sim.spawn_creature(kind, Defs.HEROES if Defs.is_hero(kind) else f, h + Vector2i(-2 + n * 2, 7), 1 + n)
		sim.ai._set_state(c, poses[n][1])
		if poses[n][1] == Defs.CState.DOWN:
			sim.emit({"t": GameState.Ev.HP, "id": c.id, "hp": 0})
		sim.ai.brain(c)["wait"] = 1000000
	for c: Creature in s.creatures.values():
		if c.kind == Defs.Creature.IMP and c.faction == f:
			sim.ai.brain(c)["wait"] = 1000000


## A rival keeper's strike force charging your furnished, staffed base: the rival's imps have
## claimed a tunnel up to your branch and its fighters were just dropped at the end of it.
static func _raid(sim: Simulation, f: int) -> void:
	_invasion(sim, f, true)
	var s := sim.state
	var g := s.grid
	var rival := (f + 1) % s.factions.size()
	if rival == f:
		return
	# No heroes this time: cancel the wave and push the next one back.
	sim.heroes._queue.clear()
	sim.take_notices()
	for c: Creature in s.creatures.values().duplicate():
		if Defs.is_hero(c.kind):
			sim.despawn_creature(c, "hero_leave")
	sim.emit({"t": GameState.Ev.WAVE, "n": s.wave, "next": s.tick + Defs.WAVE_INTERVAL_TICKS})
	var h := s.factions[f].heart
	var level := g.get_elev(h)
	var dir := _toward_centre(g, h)
	# A tunnel from the edge of the base towards the rival, the far end claimed by the rival.
	var p := h + Vector2i(11 * dir.x, 2 * dir.y)
	var tunnel: Array[Vector2i] = []
	for n in 12:
		for side in [Vector2i(0, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var q: Vector2i = p + Vector2i(n * dir.x, 0) + side
			if g.in_bounds(q) and g.get_kind(q) != Defs.Tile.PORTAL and g.get_room(q) == Defs.Room.NONE:
				var owner := rival if n >= 4 else Defs.NO_FACTION
				sim.emit({"t": GameState.Ev.TILE, "p": q, "k": Defs.Tile.FLOOR, "o": owner, "h": 0, "e": level})
				tunnel.append(q)
	var cast := [[Defs.Creature.TROLL, 4], [Defs.Creature.HELLHOUND, 4], [Defs.Creature.HELLHOUND, 3],
		[Defs.Creature.SUCCUBUS, 3], [Defs.Creature.HELLHOUND, 3], [Defs.Creature.TROLL, 3]]
	var at := p + Vector2i(6 * dir.x, 0)
	for n in cast.size():
		var spot := at + Vector2i((n % 3) * dir.x, n / 3 - 1)
		var c := sim.spawn_creature(cast[n][0], rival, spot, cast[n][1])
		var br := sim.ai.brain(c)
		br["energy"] = 100.0
		br["food"] = 100.0
		br["mood"] = 90.0
		br["raid"] = f
		sim.emit({"t": GameState.Ev.FX, "fx": "drop", "id": c.id, "p": spot})
	sim.emit({"t": GameState.Ev.FX, "fx": "raid", "p": at, "f": rival, "target": f})
	sim.notice(f, "%s is raiding your branch! Defend the Heart!" % s.factions[rival].display_name)
