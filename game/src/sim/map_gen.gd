class_name MapGen
extends RefCounted
## Procedural skirmish map generator. Runs on the host only; clients receive a snapshot.
##
## Keepers start at fair spots (2: opposite corners, 3: a triangle around the centre,
## 4: the corners), each with a starter portal and a gold seam towards the centre and its own
## Pearly Gate (Faction.gate) on the far side from its rivals. Neutral portals sit in the
## centre and, with 3-4 keepers, between neighbouring keepers.

const START_INSET := 11
const HEART_ROOM_RADIUS := 2  ## 5x5 claimed room around the heart
const START_CLEAR_RADIUS := 7
const START_IMPS := 4
const START_GOLD := 3000
const START_SOULS := 200
const STARTER_PORTAL_DISTANCE := 9
## Each keeper gets a Pearly Gate about this far from its heart, away from its rivals.
const GATE_DISTANCE := 17
## Gates and neutral portals keep at least this far from any keeper's start area.
const START_KEEP_OUT := START_CLEAR_RADIUS + 4


static func generate(map_seed: int, size: int, faction_count: int) -> GameState:
	var s := GameState.new()
	s.map_seed = map_seed
	var g := Grid.new(size, size)
	s.grid = g

	var elev_noise := _noise(map_seed, 0.035)
	var rock_noise := _noise(map_seed + 1, 0.08)
	var gold_noise := _noise(map_seed + 2, 0.11)
	var cave_noise := _noise(map_seed + 3, 0.07)

	for y in size:
		for x in size:
			var p := Vector2i(x, y)
			var i := g.idx(p)
			var e := (elev_noise.get_noise_2d(x, y) * 0.5 + 0.5) * (Defs.MAX_ELEVATION + 1)
			g.elev[i] = clampi(int(e), 0, Defs.MAX_ELEVATION)
			var k := Defs.Tile.EARTH
			if x < 2 or y < 2 or x >= size - 2 or y >= size - 2:
				k = Defs.Tile.ROCK
			elif rock_noise.get_noise_2d(x, y) > 0.42:
				k = Defs.Tile.ROCK
			elif gold_noise.get_noise_2d(x, y) > 0.5:
				k = Defs.Tile.GOLD
			elif cave_noise.get_noise_2d(x, y) > 0.55:
				k = Defs.Tile.LAVA if g.elev[i] == 0 else Defs.Tile.FLOOR
			_put(g, p, k)

	var starts := _start_positions(size, faction_count)
	for f in faction_count:
		var fac := Faction.new()
		fac.id = f
		fac.display_name = Defs.FACTION_NAMES[f]
		fac.color = Defs.FACTION_COLORS[f]
		fac.gold = START_GOLD
		fac.souls = START_SOULS
		fac.heart = starts[f]
		s.factions.append(fac)
		_build_start(s, f, starts[f])

	var portal_spots := _place_portals(s, starts)
	_place_gates(s, starts, portal_spots)
	return s


static func _noise(noise_seed: int, freq: float) -> FastNoiseLite:
	var n := FastNoiseLite.new()
	n.seed = noise_seed
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = freq
	n.fractal_octaves = 3
	return n


static func _put(g: Grid, p: Vector2i, k: int, faction: int = Defs.NO_FACTION) -> void:
	var i := g.idx(p)
	g.kind[i] = k
	g.hp[i] = Defs.tile_prop(k, "dig_hp")
	g.owner[i] = faction + 1
	g.marks[i] = 0


static func _start_positions(size: int, count: int) -> Array[Vector2i]:
	var a := START_INSET
	var b := size - 1 - START_INSET
	if count == 3:
		# An equilateral triangle around the centre: every keeper equally far from the others.
		var c := (size - 1) / 2.0
		var r := c - START_INSET
		var out: Array[Vector2i] = []
		for k in 3:
			var ang := -PI / 2.0 + TAU * k / 3.0
			out.append(Vector2i(roundi(c + cos(ang) * r), roundi(c + sin(ang) * r * 0.95 + r * 0.05)))
		return out
	# 1v1 on opposite corners; four keepers get a corner each.
	var corners: Array[Vector2i] = [Vector2i(a, a), Vector2i(b, b), Vector2i(b, a), Vector2i(a, b)]
	return corners.slice(0, count)


static func _build_start(s: GameState, f: int, center: Vector2i) -> void:
	var g := s.grid
	var level := 1
	# Flatten and clear the surroundings so every start is fair.
	for dy in range(-START_CLEAR_RADIUS - 2, START_CLEAR_RADIUS + 3):
		for dx in range(-START_CLEAR_RADIUS - 2, START_CLEAR_RADIUS + 3):
			var p := center + Vector2i(dx, dy)
			if not g.in_bounds(p) or p.x < 2 or p.y < 2 or p.x >= g.width - 2 or p.y >= g.height - 2:
				continue
			var d := maxi(absi(dx), absi(dy))
			var i := g.idx(p)
			if d <= START_CLEAR_RADIUS:
				g.elev[i] = level
				if g.kind[i] != Defs.Tile.GOLD:
					_put(g, p, Defs.Tile.EARTH)
			elif g.kind[i] == Defs.Tile.LAVA:
				_put(g, p, Defs.Tile.EARTH)

	# Heart room.
	for dy in range(-HEART_ROOM_RADIUS, HEART_ROOM_RADIUS + 1):
		for dx in range(-HEART_ROOM_RADIUS, HEART_ROOM_RADIUS + 1):
			_put(g, center + Vector2i(dx, dy), Defs.Tile.FLOOR, f)
			g.room[g.idx(center + Vector2i(dx, dy))] = Defs.Room.HEART
	_put(g, center, Defs.Tile.HEART, f)

	# A starter portal in a small cave, a short dig towards the map center.
	var toward_c := Vector2i(signi(g.width / 2 - center.x), signi(g.height / 2 - center.y))
	var portal := center + toward_c * STARTER_PORTAL_DISTANCE
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			var q := portal + Vector2i(dx, dy)
			g.elev[g.idx(q)] = level
			_put(g, q, Defs.Tile.FLOOR)
	_put(g, portal, Defs.Tile.PORTAL)

	# A guaranteed gold seam, pointing towards the map center.
	var toward := Vector2i(signi(g.width / 2 - center.x), signi(g.height / 2 - center.y))
	var seam := center + toward * 5
	for dy in range(-1, 1):
		for dx in range(-1, 2):
			_put(g, seam + Vector2i(dx, dy), Defs.Tile.GOLD)

	# A small step up next to the heart room so height is visible from the start.
	var ledge := center + Vector2i(-toward.x * 4 if toward.x != 0 else 4, 0)
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			g.elev[g.idx(ledge + Vector2i(dx, dy))] = level + 1

	# Starting imps around the heart.
	var spots := [Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(1, 1)]
	for n in START_IMPS:
		var c := Creature.new()
		c.id = s.next_id
		s.next_id += 1
		c.kind = Defs.Creature.IMP
		c.faction = f
		c.hp = Defs.creature_prop(c.kind, "hp")
		c.tile = center + spots[n % spots.size()]
		c.from_tile = c.tile
		s.creatures[c.id] = c


## Neutral portals: one in the centre and, with 3-4 keepers, one between each pair of
## neighbouring keepers. Returns their positions.
static func _place_portals(s: GameState, starts: Array[Vector2i]) -> Array[Vector2i]:
	var g := s.grid
	var c := Vector2i(g.width / 2, g.height / 2)
	var spots: Array[Vector2i] = [c]
	if starts.size() > 2:
		var ring := starts.duplicate()
		var mid := Vector2(c)
		ring.sort_custom(func(p: Vector2i, q: Vector2i) -> bool:
			return (Vector2(p) - mid).angle() < (Vector2(q) - mid).angle())
		for k in ring.size():
			var m := (Vector2(ring[k]) + Vector2(ring[(k + 1) % ring.size()])) / 2.0
			# Four corners: pull it in from the map edge. A triangle's edges run close to the
			# centre and the starter portals: push it out instead.
			var at := m.lerp(mid, 0.2 if starts.size() == 4 else -0.7)
			spots.append(Vector2i(clampi(roundi(at.x), 5, g.width - 6), clampi(roundi(at.y), 5, g.height - 6)))
	for p in spots:
		var level := g.get_elev(p)
		for dy in range(-2, 3):
			for dx in range(-2, 3):
				var q := p + Vector2i(dx, dy)
				g.elev[g.idx(q)] = level
				_put(g, q, Defs.Tile.FLOOR)
		_put(g, p, Defs.Tile.PORTAL)
	return spots


## Pearly Gates: a small cave of holy ground per keeper where its hero waves arrive. Each sits
## about GATE_DISTANCE from its keeper's heart, as far as possible from the other keepers (so
## the waves are clearly that keeper's), clear of start areas and portals. Candidates are tried
## clockwise from the direction of the map centre, so symmetric starts get symmetric gates.
static func _place_gates(s: GameState, starts: Array[Vector2i], portal_spots: Array[Vector2i]) -> void:
	var g := s.grid
	var mid := Vector2(g.width / 2.0, g.height / 2.0)
	var placed: Array[Vector2i] = []
	for f in starts.size():
		var h := starts[f]
		var base := (mid - Vector2(h)).angle()
		var best := Vector2i(-1, -1)
		var best_score := -INF
		for dist in [GATE_DISTANCE, GATE_DISTANCE - 2, GATE_DISTANCE - 4]:
			for k in 72:
				var ang := base + TAU * k / 72.0
				var p := Vector2i((Vector2(h) + Vector2.from_angle(ang) * dist).round())
				if p.x < 4 or p.y < 4 or p.x >= g.width - 4 or p.y >= g.height - 4:
					continue
				var ok := true
				for o in starts:
					if o != h and CreatureAI.cheb(p, o) <= START_KEEP_OUT + 2:
						ok = false
				if CreatureAI.cheb(p, h) <= START_KEEP_OUT:
					ok = false
				for q in portal_spots + placed:
					if CreatureAI.cheb(p, q) <= 5:
						ok = false
				if not ok:
					continue
				var rival := INF
				for o in starts:
					if o != h:
						rival = minf(rival, (Vector2(p) - Vector2(o)).length())
				var score := rival - (Vector2(p) - Vector2(h)).length()
				if score > best_score + 0.01:
					best_score = score
					best = p
			if best.x >= 0:
				break
		if best.x < 0:
			continue
		placed.append(best)
		s.factions[f].gate = best
		var level := g.get_elev(best)
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				var q := best + Vector2i(dx, dy)
				var i := g.idx(q)
				if g.room[i] != Defs.Room.NONE or g.kind[i] == Defs.Tile.PORTAL:
					continue
				g.elev[i] = level
				_put(g, q, Defs.Tile.FLOOR)
		_put(g, best, Defs.Tile.GATE)


# --- Explore: points of interest -------------------------------------------------------------
# Every keeper gets the same kit, laid out in its own frame (along: towards the map centre,
# across: 90 degrees to that), so 2 and 4 keepers are rotations of each other and 3 nearly so.
# Per map the kit is jittered and its crates' loot shuffled (the same for everyone). With two
# keepers on opposite corners, the two empty corners get a contested Heavenly outpost each.

## [type, along, across, minimum map size, ruin room]
const POI_KIT := [
	["ruin", 15, 7, 0, Defs.Room.LIBRARY],
	["outpost", 21, 8, 64, 0],
	["crate", 9, -8, 0, 0],
	["vent", 11, 8, 0, 0],
	["gem", 6, -13, 0, 0],
	["crate", 14, 13, 0, 0],
	["crate", 19, -11, 64, 0],
	["ruin_hostile", 25, -12, 90, Defs.Room.WORKSHOP],
	["vent", 24, -3, 90, 0],
	["gem", 22, 16, 90, 0],
	["crate", 28, 5, 90, 0],
]
## Pocket radius (Chebyshev) carved around each point of interest.
const POI_RADIUS := {"crate": 1, "vent": 1, "gem": 2, "ruin": 2, "ruin_hostile": 2, "outpost": 2}
## Neutral staff found in abandoned offices, per room type.
const RUIN_STAFF := {
	Defs.Room.LIBRARY: [Defs.Creature.SUCCUBUS, Defs.Creature.GOBLIN],
	Defs.Room.WORKSHOP: [Defs.Creature.TROLL, Defs.Creature.TROLL],
	Defs.Room.TRAINING: [Defs.Creature.HELLHOUND, Defs.Creature.TROLL],
	Defs.Room.BREAK_ROOM: [Defs.Creature.GOBLIN, Defs.Creature.HELLHOUND],
	Defs.Room.LAIR: [Defs.Creature.HELLHOUND, Defs.Creature.SUCCUBUS],
}


static func place_pois(s: GameState) -> void:
	var g := s.grid
	var rng := RandomNumberGenerator.new()
	rng.seed = s.map_seed * 7919 + 17
	var hearts: Array[Vector2i] = []
	for fac in s.factions:
		hearts.append(fac.heart)
	var avoid: Array[Vector2i] = []
	for i in g.kind.size():
		if g.kind[i] == Defs.Tile.PORTAL or g.kind[i] == Defs.Tile.GATE:
			avoid.append(g.pos(i))
	var placed: Array = []  # [Vector2i, radius]
	var loot := [Defs.Loot.GOLD, Defs.Loot.SOULS, Defs.Loot.IMP, Defs.Loot.BLUEPRINT, Defs.Loot.RESEARCH, Defs.Loot.MIMIC]
	for n in loot.size():
		var k := rng.randi_range(n, loot.size() - 1)
		var t: int = loot[n]
		loot[n] = loot[k]
		loot[k] = t
	var crates := 0
	var mid := Vector2((g.width - 1) / 2.0, (g.height - 1) / 2.0)
	for item: Array in POI_KIT:
		if g.width < int(item[3]):
			continue
		var type: String = item[0]
		var r: int = POI_RADIUS[type]
		var spots := _poi_spots(g, hearts, avoid, placed, float(item[1]) + rng.randf_range(-2.0, 2.0),
			float(item[2]) + rng.randf_range(-3.0, 3.0), r, mid)
		if spots.is_empty():
			continue
		var extra: int = item[4]
		if type == "crate":
			extra = loot[crates % loot.size()]
			crates += 1
		for k in spots.size():
			_place_poi(s, type, spots[k], extra, rng, k)
			placed.append([spots[k], r])
	# Two keepers on opposite corners: a contested outpost in each empty corner.
	if hearts.size() == 2 and g.width >= 64:
		for p in [Vector2i(hearts[1].x, hearts[0].y), Vector2i(hearts[0].x, hearts[1].y)]:
			if _poi_ok(g, p, 2, hearts, avoid, placed):
				_place_poi(s, "outpost_big", p, 0, rng, 0)
				placed.append([p, 2])


## Spots for one kit item, one per keeper, as near the nominal (along, across) as fits for all.
static func _poi_spots(g: Grid, hearts: Array[Vector2i], avoid: Array[Vector2i], placed: Array, along: float,
		across: float, r: int, mid: Vector2) -> Array[Vector2i]:
	var offsets: Array[Vector2] = []
	for da in range(-7, 8):
		for dc in range(-10, 11):
			offsets.append(Vector2(da, dc))
	offsets.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.length_squared() < b.length_squared())
	var spots: Array[Vector2i] = []
	for o in offsets:
		spots.clear()
		for h in hearts:
			var dir := (mid - Vector2(h)).normalized()
			var perp := Vector2(-dir.y, dir.x)
			var p := Vector2i((Vector2(h) + dir * (along + o.x) + perp * (across + o.y)).round())
			if not _poi_ok(g, p, r, hearts, avoid, placed):
				spots.clear()
				break
			spots.append(p)
		if not spots.is_empty() and not _spots_clash(spots, r):
			return spots
	spots.clear()
	return spots


static func _poi_ok(g: Grid, p: Vector2i, r: int, hearts: Array[Vector2i], avoid: Array[Vector2i], placed: Array) -> bool:
	if p.x < r + 3 or p.y < r + 3 or p.x > g.width - r - 4 or p.y > g.height - r - 4:
		return false
	for h in hearts:
		if CreatureAI.cheb(p, h) < START_CLEAR_RADIUS + 3 + r:
			return false
	for a in avoid:
		if CreatureAI.cheb(p, a) < r + 4:
			return false
	for pl: Array in placed:
		if CreatureAI.cheb(p, pl[0]) < r + int(pl[1]) + 3:
			return false
	return true


static func _spots_clash(spots: Array[Vector2i], r: int) -> bool:
	for a in spots.size():
		for b in range(a + 1, spots.size()):
			if CreatureAI.cheb(spots[a], spots[b]) < 2 * r + 3:
				return true
	return false


## Carve a pocket of floor (Chebyshev radius r) at one level, opening up any rock or lava around it
## to diggable earth so imps can always get there.
static func _pocket(g: Grid, p: Vector2i, r: int) -> int:
	var level := g.get_elev(p)
	for dy in range(-r - 1, r + 2):
		for dx in range(-r - 1, r + 2):
			var q := p + Vector2i(dx, dy)
			if q.x < 2 or q.y < 2 or q.x >= g.width - 2 or q.y >= g.height - 2:
				continue
			var i := g.idx(q)
			if g.kind[i] == Defs.Tile.PORTAL or g.kind[i] == Defs.Tile.GATE or g.owner[i] != 0:
				continue
			if maxi(absi(dx), absi(dy)) <= r:
				g.elev[i] = level
				_put(g, q, Defs.Tile.FLOOR)
				g.room[i] = Defs.Room.NONE
			elif g.kind[i] == Defs.Tile.ROCK or g.kind[i] == Defs.Tile.LAVA:
				_put(g, q, Defs.Tile.EARTH)
	return level


static func _place_poi(s: GameState, type: String, p: Vector2i, extra: int, rng: RandomNumberGenerator, k: int) -> void:
	var g := s.grid
	match type:
		"crate":
			_pocket(g, p, 1)
			_put(g, p, Defs.Tile.CRATE)
			g.hp[g.idx(p)] = extra
		"vent":
			_pocket(g, p, 1)
			_put(g, p, Defs.Tile.VENT)
		"gem":
			# A seam of gem crystals in a pocket of bedrock, reached through earth.
			_pocket(g, p, 1)
			for dy in range(-2, 3):
				for dx in range(-2, 3):
					var q := p + Vector2i(dx, dy)
					var d := maxi(absi(dx), absi(dy))
					if g.in_bounds(q) and g.owner[g.idx(q)] == 0 and g.kind[g.idx(q)] != Defs.Tile.PORTAL:
						_put(g, q, Defs.Tile.GEM if d == 0 or (d == 1 and (dx == 0 or dy == 0) and (dx + dy) > 0) else Defs.Tile.EARTH)
		"ruin", "ruin_hostile":
			_pocket(g, p, 2)
			var room := extra if extra != 0 else Defs.Room.LIBRARY
			for dy in range(-1, 2):
				for dx in range(-2, 3):
					g.room[g.idx(p + Vector2i(dx, dy))] = room
			# A collapsed corner, so it looks the part.
			var corner := p + Vector2i(2 if k % 2 == 0 else -2, -2)
			if g.in_bounds(corner):
				_put(g, corner, Defs.Tile.EARTH)
			var kinds: Array = RUIN_STAFF.get(room, [Defs.Creature.TROLL, Defs.Creature.GOBLIN])
			var hostile := type == "ruin_hostile"
			for n in kinds.size():
				_neutral(s, kinds[n], p + Vector2i(-1 + 2 * n, 0), 3 if hostile else 1, 5 if hostile else Defs.MOOD_START)
		"outpost", "outpost_big":
			_pocket(g, p, 2)
			_put(g, p, Defs.Tile.OUTPOST)
			var guards := [Defs.Creature.ANGEL, Defs.Creature.CHERUB, Defs.Creature.CHERUB]
			var level := 2
			if type == "outpost_big":
				guards = [Defs.Creature.PALADIN, Defs.Creature.ANGEL, Defs.Creature.ANGEL, Defs.Creature.CHERUB]
				level = 3
			var offs := [Vector2i(-1, 1), Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, -1)]
			for n in guards.size():
				_neutral(s, guards[n], p + offs[n], level, Defs.MOOD_START)


## A sleeping neutral creature (Explore reads its role from its kind and mood).
static func _neutral(s: GameState, kind: int, p: Vector2i, level: int, mood: int) -> void:
	var c := Creature.new()
	c.id = s.next_id
	s.next_id += 1
	c.kind = kind
	c.faction = Defs.NEUTRAL
	c.level = level
	c.hp = Defs.max_hp(kind, level)
	c.mood = mood
	c.tile = p
	c.from_tile = p
	c.state = Defs.CState.SLEEP
	s.creatures[c.id] = c
