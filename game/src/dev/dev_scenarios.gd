class_name DevScenarios
extends RefCounted
## Host-side setups for playtesting and screenshots (--scenario=NAME).
## Everything goes through sim.emit / commands, so clients stay in sync.


static func apply(scenario: String, sim: Simulation, f: int) -> void:
	# --- Explore: its own scenarios; the older ones play without fog of war.
	if _explore_scenarios(scenario, sim, f):
		return
	# COMBAT: a rival keeper on the phone (taunt=NAME[:EVENT]).
	if scenario.begins_with("taunt"):
		_taunt(sim, f, scenario)
		return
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
		"showrooms":
			_showrooms(sim, f)
		"defenses":
			_defenses(sim, f)
		"spells":
			_defenses(sim, f)
			var h := sim.state.factions[f].heart
			sim.queue_command(f, {"c": Simulation.Cmd.CAST, "s": Defs.Spell.REVIEW, "p": h + Vector2i(1, 2)})
			sim.queue_command(f, {"c": Simulation.Cmd.CAST, "s": Defs.Spell.MEETING, "p": h + Vector2i(-2, 1)})
		"rival":
			pass  # Session fast-forwards the match with every keeper on AI (see Session._warmup).
		"raid":
			_raid(sim, f)
		"rescue":
			_rescue(sim, f)
		"headhunt":
			_headhunt(sim, f)
		"clash":
			_clash(sim, f)
		"rally":
			_rally(sim, f)
		# STAFF part
		"newstaff":
			_newstaff(sim, f)
		"regional":
			_regional(sim, f)
		"staffgallery":
			_staff_gallery(sim, f)
		# Rooms part: HR Office, Shredding & Recycling, Conference Room, Server Room.
		"office":
			_office(sim, f)
		# DRAMA: office drama and Head Office requests.
		"drama":
			_drama(sim, f)
		# COMBAT
		"brawl":
			_brawl(sim, f)
		"brawlspells":
			_brawl(sim, f, true)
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


## Room art review: every room type at 6x6 and 3x3, plus a 10x10 one, carved out of the
## rock (so they have real walls) along corridors, with a full treasury and some staff.
static func _showrooms(sim: Simulation, f: int) -> void:
	var s := sim.state
	var g := s.grid
	var h := s.factions[f].heart
	var level := g.get_elev(h)
	var dir := _toward_centre(g, h)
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
		# Rooms part: HR Office, Shredding & Recycling, Conference Room, Server Room at 6x6, 3x3, 10x10.
		[Defs.Room.HR_OFFICE, Vector2i(32, 4), Vector2i(37, 9)],
		[Defs.Room.RECYCLING, Vector2i(39, 4), Vector2i(44, 9)],
		[Defs.Room.CONFERENCE, Vector2i(32, 11), Vector2i(37, 16)],
		[Defs.Room.SERVER, Vector2i(39, 11), Vector2i(44, 16)],
		[Defs.Room.HR_OFFICE, Vector2i(46, 4), Vector2i(48, 6)],
		[Defs.Room.RECYCLING, Vector2i(50, 4), Vector2i(52, 6)],
		[Defs.Room.CONFERENCE, Vector2i(46, 11), Vector2i(48, 13)],
		[Defs.Room.SERVER, Vector2i(50, 11), Vector2i(52, 13)],
		[Defs.Room.HR_OFFICE, Vector2i(3, 30), Vector2i(12, 39)],
		[Defs.Room.RECYCLING, Vector2i(14, 30), Vector2i(23, 39)],
		[Defs.Room.CONFERENCE, Vector2i(25, 30), Vector2i(34, 39)],
		[Defs.Room.SERVER, Vector2i(36, 30), Vector2i(45, 39)],
	]
	# Corridors run south of each row, so every room has a solid north wall for posters.
	carve.call(Vector2i(2, 3), Vector2i(2, 28))
	carve.call(Vector2i(2, 10), Vector2i(30, 10))
	carve.call(Vector2i(2, 17), Vector2i(30, 17))
	carve.call(Vector2i(2, 28), Vector2i(30, 28))
	# Rooms part: corridors for the newer rooms (east of the others and a row further south).
	carve.call(Vector2i(31, 10), Vector2i(53, 10))
	carve.call(Vector2i(31, 17), Vector2i(53, 17))
	carve.call(Vector2i(45, 3), Vector2i(45, 17))
	carve.call(Vector2i(46, 7), Vector2i(53, 7))
	carve.call(Vector2i(46, 14), Vector2i(53, 14))
	carve.call(Vector2i(2, 29), Vector2i(2, 40))
	carve.call(Vector2i(2, 40), Vector2i(46, 40))
	for r in plan:
		carve.call(r[1], r[2])
		sim.queue_command(f, {"c": Simulation.Cmd.BUILD_ROOM, "a": o.call(r[1].x, r[1].y), "b": o.call(r[2].x, r[2].y), "r": r[0]})
	sim.set_resources(f, 200000, s.factions[f].souls + 300)
	_say_focus("showrooms: new rooms 6x6", o.call(38, 11))
	_say_focus("showrooms: new rooms 3x3", o.call(49, 10))
	_say_focus("showrooms: HR + Recycling 10x10", o.call(13, 36))
	_say_focus("showrooms: Conference + Server 10x10", o.call(35, 36))
	var cast := [
		[Defs.Creature.GOBLIN, Vector2i(5, 6)], [Defs.Creature.SUCCUBUS, Vector2i(26, 6)],
		[Defs.Creature.TROLL, Vector2i(5, 13)], [Defs.Creature.TROLL, Vector2i(18, 22)],
		[Defs.Creature.HELLHOUND, Vector2i(12, 6)], [Defs.Creature.HELLHOUND, Vector2i(19, 6)],
	]
	for entry in cast:
		sim.spawn_creature(entry[0], f, o.call(entry[1].x, entry[1].y))


## A base defended DK style against a hero wave arriving now: a walled, 1-wide claimed corridor
## runs from the heart room to the Pearly Gate with every door and trap installed (from the
## gate: Reinforced Door, Alarm Bell, Shredder, Red Tape, Wooden Door), a crafted Shredder
## waiting in the Workshop for an imp and a Red Tape blueprint. Rooms and seasoned staff sit
## beside the corridor; every spell is researched and there are souls to cast them.
static func _defenses(sim: Simulation, f: int) -> void:
	var s := sim.state
	var g := s.grid
	var h := s.factions[f].heart
	var level := g.get_elev(h)
	var gate := sim.heroes.gate_for(f)
	if gate.x < 0:
		return
	# (a, b): a runs along the corridor towards the gate, b across it (rooms on the far side
	# from the map centre are avoided: b grows towards the centre).
	var toward := Vector2i(signi(g.width / 2 - h.x), signi(g.height / 2 - h.y))
	var along_x := absi(gate.x - h.x) >= absi(gate.y - h.y)
	var sa := signi(gate.x - h.x) if along_x else signi(gate.y - h.y)
	var sb := (toward.y if along_x else toward.x)
	if sb == 0:
		sb = 1
	var o := func(a: int, b: int) -> Vector2i:
		return h + (Vector2i(a * sa, b * sb) if along_x else Vector2i(b * sb, a * sa))
	var reach := maxi(absi(gate.x - h.x), absi(gate.y - h.y))
	var floor_at := func(p: Vector2i) -> void:
		var k := g.get_kind(p)
		if k != Defs.Tile.HEART and g.get_room(p) != Defs.Room.HEART and k != Defs.Tile.GATE:
			sim.emit({"t": GameState.Ev.TILE, "p": p, "k": Defs.Tile.PORTAL if k == Defs.Tile.PORTAL else Defs.Tile.FLOOR,
				"o": f, "h": 0, "e": level})
	for b in range(2, 13):
		for a in range(3, 11):
			floor_at.call(o.call(a, b))
	var corridor: Array[Vector2i] = []
	for a in range(3, reach - 1):
		var p: Vector2i = o.call(a, 0)
		floor_at.call(p)
		corridor.append(p)
		for b in [-1, 1]:
			var w: Vector2i = o.call(a, b)
			if g.get_kind(w) != Defs.Tile.GATE and g.get_kind(w) != Defs.Tile.PORTAL:
				sim.emit({"t": GameState.Ev.TILE, "p": w, "k": Defs.Tile.EARTH, "o": f, "h": Defs.REINFORCED_HP, "e": level})
	# Join the corridor to the gate's cave.
	for a in range(reach - 1, reach):
		sim.emit({"t": GameState.Ev.TILE, "p": o.call(a, 0), "k": Defs.Tile.FLOOR, "o": Defs.NO_FACTION, "h": 0, "e": level})
	sim.set_resources(f, 30000, 2000)
	sim.add_stock(f, 1000, 40)
	var plan := [
		[Defs.Room.TREASURY, Vector2i(3, 2), Vector2i(5, 4)],
		[Defs.Room.LAIR, Vector2i(7, 2), Vector2i(10, 4)],
		[Defs.Room.BREAK_ROOM, Vector2i(3, 6), Vector2i(6, 8)],
		[Defs.Room.LIBRARY, Vector2i(8, 6), Vector2i(10, 8)],
		[Defs.Room.WORKSHOP, Vector2i(3, 10), Vector2i(5, 12)],
		[Defs.Room.TRAINING, Vector2i(7, 10), Vector2i(10, 12)],
	]
	for r in plan:
		sim.queue_command(f, {"c": Simulation.Cmd.BUILD_ROOM, "a": o.call(r[1].x, r[1].y), "b": o.call(r[2].x, r[2].y), "r": r[0]})
	var cast := [
		[Defs.Creature.HELLHOUND, Vector2i(8, 11), 4],
		[Defs.Creature.HELLHOUND, Vector2i(9, 12), 2],
		[Defs.Creature.HELLHOUND, Vector2i(6, 3), 2],
		[Defs.Creature.TROLL, Vector2i(4, 11), 3],
		[Defs.Creature.SUCCUBUS, Vector2i(9, 7), 2],
		[Defs.Creature.GOBLIN, Vector2i(4, 3), 1],
	]
	for entry in cast:
		var c := sim.spawn_creature(entry[0], f, o.call(entry[1].x, entry[1].y), entry[2])
		var br := sim.ai.brain(c)
		br["energy"] = 100.0
		br["food"] = 100.0
		br["mood"] = 90.0
	# Defences, from the base outwards.
	var at := func(a: int) -> Vector2i: return corridor[mini(a - 3, corridor.size() - 1)]
	sim.traps.place(f, Defs.Trap.WOOD_DOOR, at.call(4), Defs.TrapState.ARMED)
	sim.traps.place(f, Defs.Trap.RED_TAPE, at.call(6), Defs.TrapState.ARMED)
	sim.traps.place(f, Defs.Trap.SHREDDER, at.call(8), Defs.TrapState.ARMED)
	sim.traps.place(f, Defs.Trap.ALARM, at.call(10), Defs.TrapState.ARMED)
	sim.traps.place(f, Defs.Trap.STEEL_DOOR, at.call(12), Defs.TrapState.ARMED)
	sim.traps.place(f, Defs.Trap.SHREDDER, at.call(5), Defs.TrapState.CRAFTED)
	sim.traps.place(f, Defs.Trap.RED_TAPE, at.call(14), Defs.TrapState.BLUEPRINT)
	# Every spell researched; a Coffee Break and some Mandatory Overtime were just handed out.
	var all := 0
	for spell: int in Defs.SPELL_PROPS:
		all |= 1 << spell
	sim.emit({"t": GameState.Ev.UNLOCK, "f": f, "u": all})
	sim.queue_command(f, {"c": Simulation.Cmd.CAST, "s": Defs.Spell.COFFEE, "p": o.call(8, 11)})
	for c: Creature in s.creatures.values():
		if c.faction == f and c.kind == Defs.Creature.TROLL:
			sim.queue_command(f, {"c": Simulation.Cmd.CAST, "s": Defs.Spell.OVERTIME, "id": c.id})
	sim.emit({"t": GameState.Ev.WAVE, "n": 3, "next": s.tick})
	sim.heroes.start_wave()


## Diagonal direction from a heart towards the map centre (both components non-zero, so
## layouts work for corner and triangle starts alike).
static func _toward_centre(g: Grid, h: Vector2i) -> Vector2i:
	var d := Vector2i(signi(g.width / 2 - h.x), signi(g.height / 2 - h.y))
	return Vector2i(d.x if d.x != 0 else 1, d.y if d.y != 0 else 1)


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
	sim.notice(f, "%s is raiding your branch! Defend the Boss!" % s.factions[rival].display_name)


## h + (dx, dy) turned towards the map centre (the layout the furnished scenarios use).
static func _off(g: Grid, h: Vector2i, dx: int, dy: int) -> Vector2i:
	var dir := _toward_centre(g, h)
	return h + Vector2i(dx * dir.x, dy * dir.y)


## The furnished base of "invasion" without staff or heroes: every room, gold and souls.
static func _furnish(sim: Simulation, f: int) -> void:
	var s := sim.state
	var g := s.grid
	var h := s.factions[f].heart
	var level := g.get_elev(h)
	var a := _off(g, h, 3, -3)
	var b := _off(g, h, 10, 10)
	for y in range(mini(a.y, b.y), maxi(a.y, b.y) + 1):
		for x in range(mini(a.x, b.x), maxi(a.x, b.x) + 1):
			var p := Vector2i(x, y)
			var i := g.idx(p)
			if g.room[i] == Defs.Room.HEART or g.kind[i] == Defs.Tile.HEART:
				continue
			var k := Defs.Tile.PORTAL if g.kind[i] == Defs.Tile.PORTAL else Defs.Tile.FLOOR
			sim.emit({"t": GameState.Ev.TILE, "p": p, "k": k, "o": f, "h": 0, "e": level})
	sim.set_resources(f, 8000, s.factions[f].souls + 500)
	var plan := [
		[Defs.Room.TREASURY, Vector2i(3, -3), Vector2i(5, -1)],
		[Defs.Room.LAIR, Vector2i(7, -3), Vector2i(10, -1)],
		[Defs.Room.BREAK_ROOM, Vector2i(3, 1), Vector2i(6, 3)],
		[Defs.Room.LIBRARY, Vector2i(8, 1), Vector2i(10, 3)],
		[Defs.Room.WORKSHOP, Vector2i(3, 5), Vector2i(5, 7)],
		[Defs.Room.TRAINING, Vector2i(7, 5), Vector2i(10, 8)],
	]
	# Built right away (not queued), so the rest of the scenario can use the rooms; the events go
	# out with the next tick.
	for r in plan:
		sim._run_command(f, {"c": Simulation.Cmd.BUILD_ROOM, "a": _off(g, h, r[1].x, r[1].y), "b": _off(g, h, r[2].x, r[2].y), "r": r[0]})


## A rested, content creature.
static func _fresh(sim: Simulation, kind: int, f: int, p: Vector2i, level: int = 1) -> Creature:
	var c := sim.spawn_creature(kind, f, p, level)
	var br := sim.ai.brain(c)
	br["energy"] = 100.0
	br["food"] = 100.0
	br["mood"] = 90.0
	return c


static func _say_focus(name: String, p: Vector2i) -> void:
	print("DevScenarios: %s around %d,%d (use --focus=%d,%d)" % [name, p.x, p.y, p.x, p.y])


## A fight at the edge of the furnished base just ended: two of your staff are knocked out on the
## floor and imps are on their way to carry them to the Lair.
static func _rescue(sim: Simulation, f: int) -> void:
	_furnish(sim, f)
	var g := sim.state.grid
	var h := sim.state.factions[f].heart
	var downed := [[Defs.Creature.HELLHOUND, Vector2i(4, 9)], [Defs.Creature.TROLL, Vector2i(6, 10)],
		[Defs.Creature.HELLHOUND, Vector2i(8, 9)]]
	for d in downed:
		var c := _fresh(sim, d[0], f, _off(g, h, d[1].x, d[1].y), 2)
		sim.ai.knock_down(c)
		sim.emit({"t": GameState.Ev.FX, "fx": "down", "id": c.id, "p": c.tile})
	_fresh(sim, Defs.Creature.SUCCUBUS, f, _off(g, h, 9, 2), 2)
	for n in 3:
		sim.spawn_creature(Defs.Creature.IMP, f, _off(g, h, 3 + n, 8))
	_say_focus("rescue", _off(g, h, 6, 8))


## A rival's Succubus lies knocked out next to your Lair; your imps drag it in and headhunt it.
static func _headhunt(sim: Simulation, f: int) -> void:
	_furnish(sim, f)
	var s := sim.state
	var g := s.grid
	var h := s.factions[f].heart
	var rival := (f + 1) % s.factions.size()
	if rival == f:
		return
	var suc := _fresh(sim, Defs.Creature.SUCCUBUS, rival, _off(g, h, 6, -2), 3)
	sim.ai.knock_down(suc)
	sim.emit({"t": GameState.Ev.FX, "fx": "down", "id": suc.id, "p": suc.tile})
	var hound := _fresh(sim, Defs.Creature.HELLHOUND, rival, _off(g, h, 6, 0), 2)
	sim.ai.knock_down(hound)
	_fresh(sim, Defs.Creature.HELLHOUND, f, _off(g, h, 5, 1), 3)
	for n in 2:
		sim.spawn_creature(Defs.Creature.IMP, f, _off(g, h, 4 + n, -1))
	_say_focus("headhunt", _off(g, h, 7, -2))


## A 3-wide level corridor from f's Heart room to the rival's, the near half claimed by f and the
## far half by the rival. Returns the corridor's centre tiles from f's side to the rival's.
static func _corridor_to(sim: Simulation, f: int, rival: int) -> Array[Vector2i]:
	var s := sim.state
	var g := s.grid
	var h0 := s.factions[f].heart
	var h1 := s.factions[rival].heart
	var e0 := g.get_elev(h0)
	var e1 := g.get_elev(h1)
	var line: Array[Vector2i] = []
	var p := h0
	while CreatureAI.cheb(p, h1) > 0:
		p += Vector2i(signi(h1.x - p.x), signi(h1.y - p.y))
		line.append(p)
	for n in line.size():
		var e := e0 + roundi(float(e1 - e0) * n / maxf(1.0, line.size() - 1))
		var c := line[n]
		for side in [Vector2i.ZERO, Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1)]:
			var q: Vector2i = c + side
			if not g.in_bounds(q):
				continue
			var i := g.idx(q)
			var k := g.kind[i]
			if g.room[i] == Defs.Room.HEART or k == Defs.Tile.HEART or k == Defs.Tile.PORTAL or k == Defs.Tile.GATE \
					or g.room[i] != Defs.Room.NONE or q.x < 1 or q.y < 1 or q.x >= g.width - 1 or q.y >= g.height - 1:
				continue
			var o := f if n < line.size() / 2 else rival
			sim.emit({"t": GameState.Ev.TILE, "p": q, "k": Defs.Tile.FLOOR, "o": o, "h": 0, "e": e})
	return line


## Your fighters and a rival's run into each other in an open hall in the middle of the map.
static func _clash(sim: Simulation, f: int) -> void:
	var s := sim.state
	var g := s.grid
	var rival := (f + 1) % s.factions.size()
	if rival == f:
		return
	# Just off the centre, where MapGen puts a neutral portal.
	var mid := Vector2i(g.width / 2, g.height / 2 + 6)
	var level := g.get_elev(mid)
	for y in range(mid.y - 3, mid.y + 4):
		for x in range(mid.x - 6, mid.x + 7):
			var p := Vector2i(x, y)
			var k := g.get_kind(p)
			if k == Defs.Tile.HEART or k == Defs.Tile.PORTAL or k == Defs.Tile.GATE or g.get_room(p) != Defs.Room.NONE:
				continue
			sim.emit({"t": GameState.Ev.TILE, "p": p, "k": Defs.Tile.FLOOR, "o": Defs.NO_FACTION, "h": 0, "e": level})
	var mine := [Defs.Creature.HELLHOUND, Defs.Creature.TROLL, Defs.Creature.HELLHOUND]
	var theirs := [Defs.Creature.HELLHOUND, Defs.Creature.SUCCUBUS, Defs.Creature.TROLL]
	for n in 3:
		_fresh(sim, mine[n], f, mid + Vector2i(-3 - n % 2, n - 1), 3)
		_fresh(sim, theirs[n], rival, mid + Vector2i(2 + n % 2, n - 1), 3)
	_say_focus("clash", mid)


## A rally flag planted deep in a rival's branch, near its Boss, with your fighters walking there.
static func _rally(sim: Simulation, f: int) -> void:
	_furnish(sim, f)
	var s := sim.state
	var rival := (f + 1) % s.factions.size()
	if rival == f:
		return
	var line := _corridor_to(sim, f, rival)
	var flag := line[maxi(0, line.size() - 6)]
	for n in 5:
		var kind: int = [Defs.Creature.HELLHOUND, Defs.Creature.TROLL, Defs.Creature.HELLHOUND, Defs.Creature.SUCCUBUS, Defs.Creature.HELLHOUND][n]
		_fresh(sim, kind, f, line[mini(line.size() - 1, 4 + n)], 3)
	sim.set_resources(f, s.factions[f].gold, s.factions[f].souls + 200)
	sim.queue_command(f, {"c": Simulation.Cmd.CAST, "s": Defs.Spell.MEETING, "p": flag})
	_say_focus("rally (flag)", flag)
	_say_focus("rally (fighters)", line[mini(line.size() - 1, 12)])


# --- STAFF part: new employees and heroes ---------------------------------------------------

## A furnished base with the new rooms (HR Office, Conference Room, Server Room set directly, in
## case they are not buildable yet), traps and a door on the way in, plenty of gold. Returns the
## offset helper's origin direction.
static func _staff_base(sim: Simulation, f: int) -> Vector2i:
	var s := sim.state
	var g := s.grid
	var h := s.factions[f].heart
	var level := g.get_elev(h)
	var dir := _toward_centre(g, h)
	var o := func(dx: int, dy: int) -> Vector2i: return h + Vector2i(dx * dir.x, dy * dir.y)
	var a: Vector2i = o.call(3, -3)
	var b: Vector2i = o.call(11, 11)
	for y in range(mini(a.y, b.y), maxi(a.y, b.y) + 1):
		for x in range(mini(a.x, b.x), maxi(a.x, b.x) + 1):
			var p := Vector2i(x, y)
			var i := g.idx(p)
			if g.room[i] == Defs.Room.HEART or g.kind[i] == Defs.Tile.HEART:
				continue
			var k := Defs.Tile.PORTAL if g.kind[i] == Defs.Tile.PORTAL else Defs.Tile.FLOOR
			sim.emit({"t": GameState.Ev.TILE, "p": p, "k": k, "o": f, "h": 0, "e": level})
	sim.set_resources(f, 8000, s.factions[f].souls + 500)
	var plan := [
		[Defs.Room.TREASURY, Vector2i(3, -3), Vector2i(5, -1)],
		[Defs.Room.LAIR, Vector2i(7, -3), Vector2i(11, -1)],
		[Defs.Room.BREAK_ROOM, Vector2i(3, 1), Vector2i(6, 3)],
		[Defs.Room.LIBRARY, Vector2i(8, 1), Vector2i(11, 3)],
		[Defs.Room.HR_OFFICE, Vector2i(3, 5), Vector2i(5, 7)],
		[Defs.Room.CONFERENCE, Vector2i(7, 5), Vector2i(11, 8)],
		[Defs.Room.SERVER, Vector2i(3, 9), Vector2i(5, 11)],
		[Defs.Room.WORKSHOP, Vector2i(7, 10), Vector2i(11, 11)],
	]
	for r in plan:
		var ra: Vector2i = o.call(r[1].x, r[1].y)
		var rb: Vector2i = o.call(r[2].x, r[2].y)
		if r[0] in Defs.BUILDABLE_ROOMS:
			sim.queue_command(f, {"c": Simulation.Cmd.BUILD_ROOM, "a": ra, "b": rb, "r": r[0]})
			continue
		for y in range(mini(ra.y, rb.y), maxi(ra.y, rb.y) + 1):
			for x in range(mini(ra.x, rb.x), maxi(ra.x, rb.x) + 1):
				sim.emit({"t": GameState.Ev.ROOM, "p": Vector2i(x, y), "r": r[0], "v": 0})
	return dir


static func _staff_cast(sim: Simulation, f: int, dir: Vector2i, cast: Array) -> Array[Creature]:
	var h := sim.state.factions[f].heart
	var out: Array[Creature] = []
	for entry in cast:
		var p: Vector2i = h + Vector2i(entry[1].x * dir.x, entry[1].y * dir.y)
		var c := sim.spawn_creature(entry[0], f, p, entry[2])
		var br := sim.ai.brain(c)
		br["energy"] = 100.0
		br["food"] = 100.0
		br["mood"] = 85.0
		out.append(c)
	return out


## One of each new employee at work in a furnished base: Legal Counsel in the HR Office (suing
## the rival), the Middle Manager calling meetings in the Conference Room, IT Support fixing a
## fired Shredder and a battered door, and two Temp Workers from Recycling.
static func _newstaff(sim: Simulation, f: int) -> void:
	var dir := _staff_base(sim, f)
	var h := sim.state.factions[f].heart
	var o := func(dx: int, dy: int) -> Vector2i: return h + Vector2i(dx * dir.x, dy * dir.y)
	_staff_cast(sim, f, dir, [
		[Defs.Creature.VAMPIRE, Vector2i(4, 6), 2], [Defs.Creature.MINOTAUR, Vector2i(9, 6), 2],
		[Defs.Creature.GREMLIN, Vector2i(4, 10), 1], [Defs.Creature.GREMLIN, Vector2i(5, 10), 1],
		[Defs.Creature.HELLHOUND, Vector2i(9, 4), 1], [Defs.Creature.TROLL, Vector2i(8, 11), 1],
		[Defs.Creature.SUCCUBUS, Vector2i(10, 2), 1], [Defs.Creature.GOBLIN, Vector2i(4, -2), 1],
	])
	sim.spawn_temp(f, o.call(9, 2))
	sim.spawn_temp(f, o.call(6, 2))
	# Defences in need of IT: a fired shredder and a battered door at the edge of the base.
	var trap_at: Vector2i = o.call(6, 9)
	var door_at: Vector2i = o.call(6, 6)
	sim.traps.place(f, Defs.Trap.SHREDDER, trap_at, Defs.TrapState.ARMED)
	sim.traps._rearm[trap_at] = sim.state.tick + Defs.CONDEMN_TICKS
	sim.traps.place(f, Defs.Trap.WOOD_DOOR, door_at, Defs.TrapState.ARMED)
	sim.emit({"t": GameState.Ev.TRAP, "p": door_at, "k": Defs.Trap.WOOD_DOOR, "f": f, "s": Defs.TrapState.ARMED,
		"hp": 90, "n": sim.state.arsenal.trap_seq, "seen": true, "by": -1})
	# A rival with money to sue.
	for fac in sim.state.factions:
		if fac.id != f:
			sim.set_resources(fac.id, maxi(fac.gold, 3000), fac.souls)


## The Regional Manager leads an audit (with an Inspector and two Auditor Angels) into a staffed
## base with the new employees; traps on the way in for the Inspector to condemn.
static func _regional(sim: Simulation, f: int) -> void:
	var dir := _staff_base(sim, f)
	var s := sim.state
	var h := s.factions[f].heart
	var level := s.grid.get_elev(h)
	_staff_cast(sim, f, dir, [
		[Defs.Creature.MINOTAUR, Vector2i(8, 6), 4], [Defs.Creature.VAMPIRE, Vector2i(9, 3), 3],
		[Defs.Creature.VAMPIRE, Vector2i(4, 6), 3], [Defs.Creature.GREMLIN, Vector2i(4, 10), 2],
		[Defs.Creature.HELLHOUND, Vector2i(9, 7), 4], [Defs.Creature.HELLHOUND, Vector2i(10, 7), 3],
		[Defs.Creature.TROLL, Vector2i(8, 11), 3], [Defs.Creature.SKELETON, Vector2i(6, 2), 1],
	])
	var gate := sim.heroes.gate_for(f)
	if gate.x >= 0:
		_tunnel(sim, gate, h, f, level)
	sim.emit({"t": GameState.Ev.WAVE, "n": Defs.ARCHANGEL_FROM_WAVE - 1, "next": s.tick + Defs.WAVE_INTERVAL_TICKS})
	sim.heroes.send_regional_manager(f, 4)


## Art review for the new creatures: a row standing, and a row of poses (asleep, at work, shooting,
## knocked out), frozen in place.
static func _staff_gallery(sim: Simulation, f: int) -> void:
	var s := sim.state
	var g := s.grid
	var h := s.factions[f].heart
	var level := g.get_elev(h)
	for y in range(h.y + 3, h.y + 11):
		for x in range(h.x - 3, h.x + 11):
			sim.emit({"t": GameState.Ev.TILE, "p": Vector2i(x, y), "k": Defs.Tile.FLOOR, "o": f, "h": 0, "e": level})
	var kinds := [Defs.Creature.SKELETON, Defs.Creature.GREMLIN, Defs.Creature.VAMPIRE, Defs.Creature.MINOTAUR,
		Defs.Creature.SERAPH, Defs.Creature.ARCHANGEL]
	for n in kinds.size():
		var fac := Defs.HEROES if Defs.is_hero(kinds[n]) else f
		var c := sim.spawn_creature(kinds[n], fac, h + Vector2i(-2 + n * 2, 5))
		sim.ai.brain(c)["wait"] = 1000000
	var poses := [[Defs.Creature.VAMPIRE, Defs.CState.SLEEP], [Defs.Creature.MINOTAUR, Defs.CState.WORK],
		[Defs.Creature.GREMLIN, Defs.CState.REINFORCE], [Defs.Creature.SKELETON, Defs.CState.DOWN],
		[Defs.Creature.SERAPH, Defs.CState.FIGHT], [Defs.Creature.VAMPIRE, Defs.CState.FIGHT]]
	for n in poses.size():
		var kind: int = poses[n][0]
		var c := sim.spawn_creature(kind, Defs.HEROES if Defs.is_hero(kind) else f, h + Vector2i(-2 + n * 2, 8), 1 + n)
		sim.ai._set_state(c, poses[n][1])
		sim.ai.brain(c)["wait"] = 1000000
	for c: Creature in s.creatures.values():
		if c.kind == Defs.Creature.IMP and c.faction == f:
			sim.ai.brain(c)["wait"] = 1000000


# --- Explore: fog of war, points of interest, corporate events -------------------------------

## explore       a furnished base in fresh fog, with a crate, a soul vent and a gem seam already
##               found next to it and an abandoned office and a Heavenly outpost still uncharted
## explore_all   the same with the fog lifted (prop and effect review)
## corp_event=E  a staffed base, corporate event E (CorpEvents) announced at once (no fog)
## Any other scenario lifts the fog. Returns true when it handled the scenario.
static func _explore_scenarios(scenario: String, sim: Simulation, f: int) -> bool:
	if scenario == "explore" or scenario == "explore_all":
		_explore(sim, f, scenario == "explore_all")
		return true
	lift_fog(sim)
	if scenario.begins_with("corp_event"):
		var e := scenario.trim_prefix("corp_event").trim_prefix("=")
		if not Defs.CORP_EVENT_PROPS.has(e):
			e = "fire_drill"
		_staffed_base(sim, f)
		sim.corp.announce(e, 3 * Defs.TICK_RATE)
		return true
	return false


## No fog of war for anyone (screenshots of older scenarios, the menu's attract mode).
static func lift_fog(sim: Simulation) -> void:
	if Explore.fog_on(sim.state):
		sim.emit({"t": GameState.Ev.REVEAL, "f": -1, "i": PackedInt32Array()})


static func _staffed_base(sim: Simulation, f: int) -> void:
	_rooms(sim, f)
	var h := sim.state.factions[f].heart
	var dir := _toward_centre(sim.state.grid, h)
	var kinds := [Defs.Creature.TROLL, Defs.Creature.SUCCUBUS, Defs.Creature.GOBLIN, Defs.Creature.HELLHOUND, Defs.Creature.TROLL]
	for n in kinds.size():
		var c := sim.spawn_creature(kinds[n], f, h + Vector2i((4 + n) * dir.x, 2 * dir.y), 2)
		sim.emit({"t": GameState.Ev.FX, "fx": "portal_spawn", "id": c.id, "p": c.tile})


static func _explore(sim: Simulation, f: int, reveal: bool) -> void:
	var s := sim.state
	var g := s.grid
	var h := s.factions[f].heart
	var dir := _toward_centre(g, h)
	_rooms(sim, f)
	var o := func(dx: int, dy: int) -> Vector2i: return h + Vector2i(dx * dir.x, dy * dir.y)
	var level := g.get_elev(h)
	var crate: Vector2i = o.call(13, 1)
	_poi_pocket(sim, crate, 1, level)
	sim.emit({"t": GameState.Ev.TILE, "p": crate, "k": Defs.Tile.CRATE, "o": -1, "h": Defs.Loot.IMP, "e": level})
	var vent: Vector2i = o.call(4, 13)
	_poi_pocket(sim, vent, 1, level)
	sim.emit({"t": GameState.Ev.TILE, "p": vent, "k": Defs.Tile.VENT, "o": -1, "h": 0, "e": level})
	var gem: Vector2i = o.call(-4, 6)
	for q: Vector2i in [gem, gem + Vector2i(dir.x, 0), gem + Vector2i(0, dir.y)]:
		sim.emit({"t": GameState.Ev.TILE, "p": q, "k": Defs.Tile.GEM, "o": -1, "h": Defs.tile_prop(Defs.Tile.GEM, "dig_hp"), "e": level})
	var ruin: Vector2i = o.call(14, 10)
	_poi_pocket(sim, ruin, 2, level)
	for dy in range(-1, 2):
		for dx in range(-2, 3):
			sim.emit({"t": GameState.Ev.ROOM, "p": ruin + Vector2i(dx, dy), "r": Defs.Room.LIBRARY, "v": 0})
	for n in 2:
		var c := sim.spawn_creature([Defs.Creature.SUCCUBUS, Defs.Creature.GOBLIN][n], Defs.NEUTRAL, ruin + Vector2i(-1 + 2 * n, 0))
		sim.emit({"t": GameState.Ev.STATE, "id": c.id, "s": Defs.CState.SLEEP, "tg": Vector2i(-1, -1)})
	var post: Vector2i = o.call(5, 20)
	if g.in_bounds(post + Vector2i(3, 3)) and g.in_bounds(post - Vector2i(3, 3)):
		_poi_pocket(sim, post, 2, level)
		sim.emit({"t": GameState.Ev.TILE, "p": post, "k": Defs.Tile.OUTPOST, "o": -1, "h": 0, "e": level})
		for n in 3:
			var c := sim.spawn_creature([Defs.Creature.ANGEL, Defs.Creature.CHERUB, Defs.Creature.CHERUB][n], Defs.NEUTRAL,
				post + [Vector2i(-1, 1), Vector2i(1, 1), Vector2i(1, -1)][n], 2)
			sim.emit({"t": GameState.Ev.STATE, "id": c.id, "s": Defs.CState.SLEEP, "tg": Vector2i(-1, -1)})
	sim.explore.rescan()
	if reveal:
		lift_fog(sim)
	else:
		# Already found: the crate, the vent and the gem seam (the imps dug a peephole).
		var seen := PackedInt32Array()
		for c: Vector2i in [crate, vent, gem]:
			for dy in range(-2, 3):
				for dx in range(-2, 3):
					var q := c + Vector2i(dx, dy)
					if g.in_bounds(q):
						seen.append(g.idx(q))
		sim.emit({"t": GameState.Ev.REVEAL, "f": f, "i": seen})
	# Dig towards the crate so the imps open it soon.
	sim.queue_command(f, {"c": Simulation.Cmd.MARK_DIG, "a": o.call(11, 1), "b": o.call(12, 1), "on": true})
	_say_focus("crate", crate)
	_say_focus("ruin", ruin)
	_say_focus("outpost", post)


## A pocket of unowned floor (Chebyshev radius r) at one level.
static func _poi_pocket(sim: Simulation, p: Vector2i, r: int, level: int) -> void:
	var g := sim.state.grid
	for dy in range(-r, r + 1):
		for dx in range(-r, r + 1):
			var q := p + Vector2i(dx, dy)
			if g.in_bounds(q) and g.owner[g.idx(q)] == 0 and g.get_kind(q) != Defs.Tile.PORTAL:
				sim.emit({"t": GameState.Ev.TILE, "p": q, "k": Defs.Tile.FLOOR, "o": -1, "h": 0, "e": level})



# --- Rooms: HR Office, Shredding & Recycling, Conference Room, Server Room -----------------

## The four newer rooms beside the furnished base (call _furnish first), east of it, walled in
## earth with corridors (x 11 and 21) and a lobby (y 5-10) on claimed floor: HR Office 3x3,
## Shredding & Recycling 5x3, Conference Room 4x4 and a Server Room of server x server tiles
## (4x4 overheats without IT Support). Built at once.
static func _office_rooms(sim: Simulation, f: int, server: int = 4) -> void:
	var s := sim.state
	var g := s.grid
	var h := s.factions[f].heart
	var level := g.get_elev(h)
	var plan := [
		[Defs.Room.HR_OFFICE, Vector2i(12, -3), Vector2i(14, -1)],
		[Defs.Room.RECYCLING, Vector2i(16, -3), Vector2i(20, -1)],
		[Defs.Room.CONFERENCE, Vector2i(12, 1), Vector2i(15, 4)],
		[Defs.Room.SERVER, Vector2i(17, 1), Vector2i(16 + server, server)],
	]
	var open := [[Vector2i(11, -3), Vector2i(11, 4)], [Vector2i(21, -3), Vector2i(21, 4)], [Vector2i(11, 5), Vector2i(21, 10)]]
	for r in plan:
		open.append([r[1], r[2]])
	var is_open := func(q: Vector2i) -> bool:
		for o: Array in open:
			if q.x >= o[0].x and q.x <= o[1].x and q.y >= o[0].y and q.y <= o[1].y:
				return true
		return false
	for y in range(-4, 11):
		for x in range(11, 22):
			var p := _off(g, h, x, y)
			if not g.in_bounds(p) or g.kind[g.idx(p)] == Defs.Tile.HEART or g.kind[g.idx(p)] == Defs.Tile.PORTAL:
				continue
			if is_open.call(Vector2i(x, y)):
				sim.emit({"t": GameState.Ev.TILE, "p": p, "k": Defs.Tile.FLOOR, "o": f, "h": 0, "e": level})
			else:
				sim.emit({"t": GameState.Ev.TILE, "p": p, "k": Defs.Tile.EARTH, "o": Defs.NO_FACTION,
					"h": int(Defs.tile_prop(Defs.Tile.EARTH, "dig_hp")), "e": level})
	sim.set_resources(f, s.factions[f].gold + 12000, s.factions[f].souls)
	for r in plan:
		sim._run_command(f, {"c": Simulation.Cmd.BUILD_ROOM, "a": _off(g, h, r[1].x, r[1].y), "b": _off(g, h, r[2].x, r[2].y), "r": r[0]})


## Every new room at work: a knocked-out auditor and a rival's knocked-out Hellhound for HR, remains
## for the shredder, grumpy staff waiting for the next meeting, and a Server Room about to overheat.
static func _office(sim: Simulation, f: int) -> void:
	_furnish(sim, f)
	_office_rooms(sim, f)
	var s := sim.state
	var g := s.grid
	var h := s.factions[f].heart
	for n in 4:
		sim.spawn_creature(Defs.Creature.IMP, f, _off(g, h, 11, 2 * n - 2))
	var angel := sim.spawn_creature(Defs.Creature.ANGEL, Defs.HEROES, _off(g, h, 13, 6), 2)
	sim.room_rules.knock_out_hero(angel, f)
	var rival := (f + 1) % s.factions.size()
	if rival != f:
		var hound := _fresh(sim, Defs.Creature.HELLHOUND, rival, _off(g, h, 15, 6), 2)
		sim.ai.knock_down(hound)
		sim.emit({"t": GameState.Ev.FX, "fx": "down", "id": hound.id, "p": hound.tile})
	for d in [[Defs.Creature.PALADIN, Vector2i(20, 6), "defeated"], [Defs.Creature.HELLHOUND, Vector2i(18, 7), "death"]]:
		var dead := sim.spawn_creature(d[0], Defs.HEROES if Defs.is_hero(d[0]) else f, _off(g, h, d[1].x, d[1].y), 2)
		sim.despawn_creature(dead, d[2])
	for n in 3:
		var kind: int = [Defs.Creature.TROLL, Defs.Creature.GOBLIN, Defs.Creature.HELLHOUND][n]
		var c := _fresh(sim, kind, f, _off(g, h, 12 + n, 8), 2)
		sim.ai.brain(c)["mood"] = 21.0
	sim.room_rules._heat[f] = Defs.SERVER_HEAT_MAX * 0.5
	sim.room_rules._ignite(g.idx(_off(g, h, 19, 3)), true)
	_say_focus("office", _off(g, h, 16, 1))


# --- DRAMA: office drama and Head Office requests --------------------------------------------------

## Staff with every trait at work in the furnished base, with drama primed: a union rep on strike and
## an owed hellhound next to him, a kleptomaniac with full pockets, a workaholic about to burn out, a
## succubus about to hand in her resignation, last month's Employee of the Month, an office fire in
## the Workshop, and a Head Office request on the table.
static func _drama(sim: Simulation, f: int) -> void:
	var dir := _staff_base(sim, f)
	sim.set_resources(f, 30000, sim.state.factions[f].souls)
	for pc: Array in sim._pending:
		sim._apply_command(pc[0], pc[1])
	sim._pending.clear()
	sim.set_resources(f, 60, sim.state.factions[f].souls)  # broke: the union rep strikes
	var h := sim.state.factions[f].heart
	var o := func(dx: int, dy: int) -> Vector2i: return h + Vector2i(dx * dir.x, dy * dir.y)
	# The first succubus is the one about to resign (--ui-select=2 shows her file).
	var cast := _staff_cast(sim, f, dir, [
		[Defs.Creature.SUCCUBUS, Vector2i(8, 2), 2], [Defs.Creature.TROLL, Vector2i(8, 10), 2],
		[Defs.Creature.GOBLIN, Vector2i(4, -2), 2], [Defs.Creature.VAMPIRE, Vector2i(4, 6), 2],
		[Defs.Creature.MINOTAUR, Vector2i(9, 6), 2], [Defs.Creature.GREMLIN, Vector2i(4, 10), 1],
		[Defs.Creature.HELLHOUND, Vector2i(9, 9), 2], [Defs.Creature.SUCCUBUS, Vector2i(10, 2), 1],
		[Defs.Creature.TROLL, Vector2i(10, 11), 1], [Defs.Creature.HELLHOUND, Vector2i(9, 10), 1],
		[Defs.Creature.SUCCUBUS, Vector2i(9, 3), 3],
	])
	var traits := [["drama_queen"], ["union_rep", "hothead"], ["kleptomaniac", "penny_pincher"],
		["brown_noser", "loyal"], ["team_player"], ["lazy_genius", "insomniac"], ["coward"],
		["workaholic", "overachiever"], ["arsonist"], ["team_player", "loyal"], ["gossip", "drama_queen"]]
	for n in cast.size():
		var c: Creature = cast[n]
		var career := {"eotm": 1} if n == 10 else {}
		sim.drama.set_profile(c, c.pname, c.ptitle, traits[n], career)
	# The union rep and the hound next to him are owed; the kleptomaniac has been busy.
	sim.ai.add_owed(cast[1], 80)
	sim.ai.add_owed(cast[9], 40)
	sim.drama._file(cast[2])["pocket"] = 140
	sim.drama._file(cast[7])["work"] = float(Defs.BURNOUT_SECS - 20)
	# She has had enough (and stands still for half a minute, so you can find her).
	var b := sim.ai.brain(cast[0])
	b["mood"] = 6.0
	b["rage"] = 1
	b["wait"] = 30 * Defs.TICK_RATE
	# The Arsonist was in the Workshop.
	sim.drama.ignite(sim.state.grid.idx(o.call(9, 11)), cast[8])
	sim.head_office.offer_now(f, "q3_gold")
	_say_focus("drama", o.call(7, 5))
	_say_focus("office fire", o.call(9, 11))
	_say_focus("resignation letter", cast[0].tile)


# --- COMBAT: a big readable fight, a rival on the phone -----------------------------------------

## Your furnished base with a hall off it where six of your fighters meet six of a rival's (a
## persona's: the Rusher unless the match picked one), a Troll dropped into their line ("Surprise
## reorg!") and a trio of auditors picking on two of your hounds nearby.
## brawlspells: Team Building on your side at 2.4 s and Mandatory Fun on theirs at 3.2 s, and a
## Strategic Retreat for the two hounds caught by the audit at 4 s.
static func _brawl(sim: Simulation, f: int, spells: bool = false) -> void:
	_furnish(sim, f)
	var s := sim.state
	var g := s.grid
	var rival := (f + 1) % s.factions.size()
	if rival == f:
		return
	sim.rivals.set_persona(rival, "rusher")
	var h := s.factions[f].heart
	var level := g.get_elev(h)
	for y in range(-3, 10):
		for x in range(11, 22):
			var p := _off(g, h, x, y)
			if not g.in_bounds(p) or g.get_kind(p) in [Defs.Tile.HEART, Defs.Tile.PORTAL, Defs.Tile.GATE] or g.get_room(p) != Defs.Room.NONE:
				continue
			sim.emit({"t": GameState.Ev.TILE, "p": p, "k": Defs.Tile.FLOOR, "o": f, "h": 0, "e": level})
	var mine := [[Defs.Creature.TROLL, 4], [Defs.Creature.HELLHOUND, 4], [Defs.Creature.SUCCUBUS, 3],
		[Defs.Creature.HELLHOUND, 3], [Defs.Creature.MINOTAUR, 3], [Defs.Creature.VAMPIRE, 3]]
	var theirs := [[Defs.Creature.HELLHOUND, 4], [Defs.Creature.TROLL, 4], [Defs.Creature.HELLHOUND, 3],
		[Defs.Creature.GOBLIN, 3], [Defs.Creature.SUCCUBUS, 3], [Defs.Creature.HELLHOUND, 3]]
	for n in 6:
		var row := n % 3 - 1
		_fresh(sim, mine[n][0], f, _off(g, h, 14 - n / 3, 2 + row * 2), mine[n][1])
		var c := _fresh(sim, theirs[n][0], rival, _off(g, h, 17 + n / 3, 2 + row * 2), theirs[n][1])
		sim.ai.brain(c)["raid"] = f
	# Two hounds caught by an audit further down the hall.
	for n in 2:
		_fresh(sim, Defs.Creature.HELLHOUND, f, _off(g, h, 13 + n * 2, 8), 2)
	var heroes := [Defs.Creature.PALADIN, Defs.Creature.ANGEL, Defs.Creature.CHERUB]
	for n in 3:
		var hc := sim.spawn_creature(heroes[n], Defs.HEROES, _off(g, h, 13 + n, 9), 3)
		sim.ai.brain(hc)["wait"] = 0
	# A Troll from the Lair, dropped into the rival's line a moment later (screenshots: --shot-delay=1.8).
	var drop := _fresh(sim, Defs.Creature.TROLL, f, _off(g, h, 8, -2), 5)
	sim.queue_command(f, {"c": Simulation.Cmd.PICKUP, "id": drop.id})
	var tree := Engine.get_main_loop() as SceneTree
	if tree:
		tree.create_timer(1.6).timeout.connect(func() -> void:
			# Onto the rival fighter nearest the middle of the hall, wherever the fight has taken it.
			var mid := _off(g, h, 16, 3)
			var at := _off(g, h, 18, 3)
			var best := 1 << 20
			for c: Creature in s.creatures.values():
				var d := (c.tile - mid).length_squared()
				if c.faction == rival and c.state != Defs.CState.DOWN and g.is_owned_by(c.tile, f) and d < best:
					best = d
					at = c.tile
			sim.queue_command(f, {"c": Simulation.Cmd.DROP, "p": at})
			_say_focus("brawl drop", at))
	sim.emit({"t": GameState.Ev.WAVE, "n": s.wave, "next": s.tick + Defs.WAVE_INTERVAL_TICKS})
	_say_focus("brawl", _off(g, h, 16, 4))
	if spells and tree:
		sim.add_stock(f, s.factions[f].research + 500, s.factions[f].craft)
		sim.set_resources(f, s.factions[f].gold, s.factions[f].souls + 1000)
		var centre := func(side: int) -> Vector2i:
			var sum := Vector2.ZERO
			var n := 0
			for c: Creature in s.creatures.values():
				if c.faction == side and c.state == Defs.CState.FIGHT:
					sum += Vector2(c.tile)
					n += 1
			return Vector2i((sum / maxi(1, n)).round()) if n > 0 else _off(g, h, 16, 3)
		tree.create_timer(2.4).timeout.connect(func() -> void:
			sim.queue_command(f, {"c": Simulation.Cmd.CAST, "s": Defs.Spell.TEAM_BUILDING, "p": centre.call(f)}))
		tree.create_timer(3.2).timeout.connect(func() -> void:
			sim.queue_command(f, {"c": Simulation.Cmd.CAST, "s": Defs.Spell.MANDATORY_FUN, "p": centre.call(rival)}))
		tree.create_timer(4.0).timeout.connect(func() -> void:
			sim.queue_command(f, {"c": Simulation.Cmd.CAST, "s": Defs.Spell.RETREAT, "p": _off(g, h, 14, 8)}))


## --scenario=taunt=NAME[:EVENT]: the first rival becomes persona NAME (Rivals.PERSONAS) and phones
## in EVENT (Rivals.EVENTS, default raid: its strike force charges your furnished base too).
static func _taunt(sim: Simulation, f: int, scenario: String) -> void:
	var spec := scenario.trim_prefix("taunt").trim_prefix("=").split(":")
	var p := String(spec[0]) if spec.size() > 0 and Rivals.PERSONAS.has(String(spec[0])) else "rusher"
	var e := String(spec[1]) if spec.size() > 1 and Rivals.EVENTS.has(String(spec[1])) else "raid"
	var rival := (f + 1) % sim.state.factions.size()
	if rival == f:
		return
	if e == "raid":
		_raid(sim, f)
	else:
		_furnish(sim, f)
	sim.rivals.set_persona(rival, p)
	sim.rivals.taunt(rival, f, e)
	_say_focus("taunt", sim.state.factions[f].heart)
