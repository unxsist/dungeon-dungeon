class_name MapGen
extends RefCounted
## Procedural skirmish map generator. Runs on the host only; clients receive a snapshot.
##
## Keepers start at fair spots (2: opposite corners, 3: a triangle around the centre,
## 4: the corners), each with a starter portal and a gold seam towards the centre and its own
## Pearly Gate (Faction.gate) on the far side from its rivals. Neutral portals sit in the
## centre and, with 3-4 keepers, between neighbouring keepers.
##
## Layout styles (MatchConfig "layout"; see LAYOUTS): Classic is plain noise. The others are drawn
## symmetric: every tile samples its noise at the matching spot in keeper 0's wedge of the map
## (_fold), and their features (rivers, islands, causeways, maze walls) follow from that, so each
## keeper's surroundings are a mirror image of the others'. link_up() then opens up anything the
## layout cut off (bridges over lava, tunnels through rock) for every keeper alike, and check()
## proves the result: every Boss, gate, portal and point of interest reachable by digging.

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


static func generate(map_seed: int, size: int, faction_count: int, layout: String = CLASSIC) -> GameState:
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
	# A layout style reshapes the ground (Classic keeps the noise above).
	if layout != CLASSIC and LAYOUTS.has(layout):
		_shape(s, layout, starts)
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
	# Set pieces (appended, so the kit above lands where it always did):
	["breakroom", 17, -3, 0, Defs.Room.BREAK_ROOM],
	["ruined_outpost", 23, 12, 64, 0],
	["den", 27, -6, 72, 0],
	["gem_cave", 29, 1, 90, 0],
]
## Pocket radius (Chebyshev) carved around each point of interest.
const POI_RADIUS := {"crate": 1, "vent": 1, "gem": 2, "ruin": 2, "ruin_hostile": 2, "outpost": 2,
	"breakroom": 2, "ruined_outpost": 2, "den": 3, "gem_cave": 2}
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
		if type == "crate" or type == "breakroom":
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
		"breakroom", "ruined_outpost", "den", "gem_cave":
			_place_set_piece(s, type, p, extra, k)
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


## Set pieces (one per keeper, like the rest of the kit).
static func _place_set_piece(s: GameState, type: String, p: Vector2i, extra: int, k: int) -> void:
	var g := s.grid
	match type:
		"breakroom":
			# An abandoned Break Room: a free room once claimed, a crate of loot left behind and
			# one employee who never got the memo that the branch closed.
			_pocket(g, p, 2)
			var crate := p + Vector2i(2 if k % 2 == 0 else -2, 1)
			_put(g, crate, Defs.Tile.CRATE)
			g.hp[g.idx(crate)] = extra
			for dy in range(-1, 2):
				for dx in range(-2, 3):
					var q := p + Vector2i(dx, dy)
					if g.get_kind(q) == Defs.Tile.FLOOR:
						g.room[g.idx(q)] = Defs.Room.BREAK_ROOM
			_neutral(s, Defs.Creature.GOBLIN, p + Vector2i(-1 if k % 2 == 0 else 1, -1), 2, Defs.MOOD_START)
		"ruined_outpost":
			# A Heavenly field office that has seen better days: rubble, one guard on a long shift.
			_pocket(g, p, 2)
			_put(g, p, Defs.Tile.OUTPOST)
			for o in [Vector2i(-2, -2), Vector2i(2, -2), Vector2i(-2, 2), Vector2i(0, -2)]:
				_put(g, p + o, Defs.Tile.ROCK)
			_neutral(s, Defs.Creature.CHERUB, p + Vector2i(1, 1), 2, Defs.MOOD_START)
			_neutral(s, Defs.Creature.ANGEL, p + Vector2i(-1, 1), 1, Defs.MOOD_START)
		"den":
			# A den of feral ex-employees on a pile of gold. They sign with whoever beats them.
			_pocket(g, p, 2)
			for dy in range(-3, 4):
				for dx in range(-3, 4):
					var q := p + Vector2i(dx, dy)
					if maxi(absi(dx), absi(dy)) == 3 and posmod(dx + dy, 2) == 0 and g.in_bounds(q) \
							and g.get_kind(q) == Defs.Tile.EARTH and g.owner[g.idx(q)] == 0:
						_put(g, q, Defs.Tile.GOLD)
			_neutral(s, Defs.Creature.HELLHOUND, p + Vector2i(-1, 0), 3, 5)
			_neutral(s, Defs.Creature.HELLHOUND, p + Vector2i(1, 0), 3, 5)
			if g.width >= 90:
				_neutral(s, Defs.Creature.TROLL, p + Vector2i(0, 1), 3, 5)
		"gem_cave":
			# Gems at the back of a cave, and a troll asleep in front of them who doesn't share.
			_pocket(g, p, 2)
			for dx in range(-1, 2):
				_put(g, p + Vector2i(dx, -2), Defs.Tile.GEM)
			_neutral(s, Defs.Creature.TROLL, p, 4, 5)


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


# --- Layout styles -----------------------------------------------------------------------------

const CLASSIC := "classic"
## Layout styles in setup order. "random" (MatchConfig) picks one from the seed.
const LAYOUTS := {
	"classic": {"name": "Classic", "text": "Rolling earth, gold veins and the odd lava pool. The original franchise."},
	"lava_maze": {"name": "Lava Maze", "text": "Rivers of lava wind through the rock. Bridges are the only way across: guard them."},
	"open_plan": {"name": "Open Plan", "text": "Huge open caverns and hardly any walls. Nowhere to hide, nowhere to nap."},
	"islands": {"name": "Islands", "text": "Every branch on its own rock in a sea of lava, linked by narrow causeways."},
	"labyrinth": {"name": "Labyrinth", "text": "A cubicle farm the size of a county: tight corridors and walls everywhere to dig through."},
}


static func layout_title(layout: String) -> String:
	return "Random" if layout == "random" else String(LAYOUTS.get(layout, LAYOUTS[CLASSIC])["name"])


## The layout to build: the one asked for, or one picked from the seed for "random".
static func pick_layout(layout: String, map_seed: int) -> String:
	if LAYOUTS.has(layout):
		return layout
	if layout == "random":
		var ids := LAYOUTS.keys()
		return String(ids[posmod(map_seed * 7 + 3, ids.size())])
	return CLASSIC


## Point p folded into keeper 0's half-wedge: the wedge of the map around keeper 0 (one of n
## around the centre c, starting at angle base) mirrored at its middle. Sampling noise there gives
## every keeper the same surroundings, mirrored (no seams: neighbouring wedges are mirror images).
static func _fold(p: Vector2, c: Vector2, base: float, n: int) -> Vector2:
	var v := p - c
	var r := v.length()
	if r < 0.001:
		return p
	var w := TAU / maxi(1, n)
	var a := fposmod(v.angle() - base + w / 2.0, w)
	if a > w / 2.0:
		a = w - a
	return c + Vector2.from_angle(base - w / 2.0 + a) * r


static func _shape(s: GameState, layout: String, starts: Array[Vector2i]) -> void:
	var g := s.grid
	var size := g.width
	var c := Vector2((size - 1) / 2.0, (size - 1) / 2.0)
	var n := starts.size()
	var base := (Vector2(starts[0]) - c).angle()
	var map_seed := s.map_seed
	var elev_noise := _noise(map_seed, 0.035)
	var rock_noise := _noise(map_seed + 1, 0.08)
	var gold_noise := _noise(map_seed + 2, 0.11)
	var feature := _noise(map_seed + 11, 0.042)
	feature.fractal_octaves = 2
	var extra := _noise(map_seed + 12, 0.07)
	var islands: Array = _island_centres(g, starts) if layout == "islands" else []
	var off := posmod(2 * (size - 1), 3)
	for y in size:
		for x in size:
			var p := Vector2i(x, y)
			if x < 2 or y < 2 or x >= size - 2 or y >= size - 2:
				continue
			var q := _fold(Vector2(x, y), c, base, n)
			var e := clampi(int((elev_noise.get_noise_2dv(q) * 0.5 + 0.5) * (Defs.MAX_ELEVATION + 1)), 0, Defs.MAX_ELEVATION)
			var rock := rock_noise.get_noise_2dv(q)
			var gold := gold_noise.get_noise_2dv(q)
			var k := Defs.Tile.EARTH
			match layout:
				"lava_maze":
					# Rivers along the zero lines of a noise field, in valleys; bedrock and gold between.
					var v := feature.get_noise_2dv(q)
					var r := absf(v)
					# The zero line itself, unbroken: a tile whose neighbour lies across it is river too.
					var across := false
					if v > 0.0:
						for d in Grid.DIRS4:
							across = across or feature.get_noise_2dv(_fold(Vector2(p + d), c, base, n)) < 0.0
					if r < 0.05 or across:
						k = Defs.Tile.LAVA
						e = 0
					else:
						e = clampi(mini(e, 1 + int((r - 0.05) / 0.07)), 1, Defs.MAX_ELEVATION)
						if rock > 0.5:
							k = Defs.Tile.ROCK
						elif gold > 0.46:
							k = Defs.Tile.GOLD
				"open_plan":
					# Big caverns of open floor with lava pools in the dips and the odd bedrock pillar.
					var v := feature.get_noise_2dv(q)
					if v > 0.05:
						k = Defs.Tile.FLOOR
						if e == 0 and v > 0.3:
							k = Defs.Tile.LAVA
						else:
							e = maxi(e, 1)
							if _hash(Vector2i(q.round()), map_seed) % 41 == 0:
								k = Defs.Tile.ROCK
					elif rock > 0.56:
						k = Defs.Tile.ROCK
					elif gold > 0.42:
						k = Defs.Tile.GOLD
					if k != Defs.Tile.LAVA:
						e = maxi(e, 1)
				"islands":
					var d := INF
					for isl: Array in islands:
						d = minf(d, (Vector2(p) - Vector2(isl[0])).length() / float(isl[1]))
					d += extra.get_noise_2dv(q) * 0.3
					if d < 1.0:
						e = maxi(e, 1)
						if rock > 0.58:
							k = Defs.Tile.ROCK
						elif gold > 0.4:
							k = Defs.Tile.GOLD
					elif feature.get_noise_2dv(q) > 0.42:
						# An islet: a crust of rock with gold in it.
						e = 1
						k = Defs.Tile.GOLD if gold > 0.2 else Defs.Tile.EARTH
					else:
						e = 0
						k = Defs.Tile.ROCK if rock > 0.2 else Defs.Tile.LAVA
				"labyrinth":
					# A cubicle farm: 2x2 cells, walls one tile thick, some posts of bedrock.
					var lx := posmod(x - off, 3)
					var ly := posmod(y - off, 3)
					e = maxi(e, 1)
					if lx == 0 and ly == 0:
						k = Defs.Tile.ROCK if _hash(Vector2i(q.round()), map_seed + 5) % 100 < 40 else Defs.Tile.EARTH
					elif lx == 0 or ly == 0:
						var mid := Vector2(x, y - ly + 1.5) if lx == 0 else Vector2(x - lx + 1.5, y)
						var h := _hash(Vector2i((_fold(mid, c, base, n) * 2.0).round()), map_seed)
						k = Defs.Tile.FLOOR if h % 100 < 46 else (Defs.Tile.GOLD if h % 100 >= 93 else Defs.Tile.EARTH)
					else:
						k = Defs.Tile.FLOOR
			g.elev[g.idx(p)] = e
			_put(g, p, k)
	if layout == "islands":
		_causeways(s, starts, islands)


static func _hash(p: Vector2i, salt: int) -> int:
	var h := (p.x * 73856093) ^ (p.y * 19349663) ^ (salt * 83492791)
	h = (h ^ (h >> 13)) * 1274126177
	return absi(h ^ (h >> 16))


## Islands: each keeper's rock, the centre and the spots between neighbours (where MapGen puts
## the neutral portals; with two keepers, the empty corners). [Vector2i, radius]
static func _island_centres(g: Grid, starts: Array[Vector2i]) -> Array:
	var size := g.width
	var mid := Vector2((size - 1) / 2.0, (size - 1) / 2.0)
	var out: Array = []
	for st in starts:
		out.append([st, START_CLEAR_RADIUS + 5])
	out.append([Vector2i(mid.round()), int(size * 0.1) + 3])
	for p in _between(g, starts):
		out.append([p, 6 + size / 40])
	return out


## Spots between neighbouring keepers (the empty corners for two).
static func _between(g: Grid, starts: Array[Vector2i]) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if starts.size() == 2:
		out.append(Vector2i(starts[1].x, starts[0].y))
		out.append(Vector2i(starts[0].x, starts[1].y))
		return out
	if starts.size() < 2:
		return out
	var mid := Vector2((g.width - 1) / 2.0, (g.height - 1) / 2.0)
	var ring := starts.duplicate()
	ring.sort_custom(func(p: Vector2i, q: Vector2i) -> bool:
		return (Vector2(p) - mid).angle() < (Vector2(q) - mid).angle())
	for k in ring.size():
		var m := (Vector2(ring[k]) + Vector2(ring[(k + 1) % ring.size()])) / 2.0
		var at := m.lerp(mid, 0.2 if starts.size() == 4 else -0.7)
		out.append(Vector2i(clampi(roundi(at.x), 5, g.width - 6), clampi(roundi(at.y), 5, g.height - 6)))
	return out


## Islands: narrow causeways of earth (to dig along) between rocky shoulders, from every keeper's
## island to the centre and to the islands next to it.
static func _causeways(s: GameState, starts: Array[Vector2i], islands: Array) -> void:
	var g := s.grid
	var mid := Vector2i(Vector2((g.width - 1) / 2.0, (g.height - 1) / 2.0).round())
	var between := _between(g, starts)
	for st in starts:
		var ends: Array[Vector2i] = [mid]
		var near := between.duplicate()
		near.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return (a - st).length_squared() < (b - st).length_squared())
		for k in mini(2, near.size()):
			ends.append(near[k])
		for e in ends:
			_causeway(g, st, e)


static func _causeway(g: Grid, a: Vector2i, b: Vector2i) -> void:
	var steps := int((Vector2(b) - Vector2(a)).length() * 3.0)
	var line := {}
	for k in steps + 1:
		var p := Vector2(a).lerp(Vector2(b), float(k) / maxf(1.0, steps))
		for dy in range(-2, 3):
			for dx in range(-2, 3):
				var t := Vector2i(p.round()) + Vector2i(dx, dy)
				if t.x < 2 or t.y < 2 or t.x >= g.width - 2 or t.y >= g.height - 2:
					continue
				var d := (Vector2(t) - p).length()
				var i := g.idx(t)
				var cur := int(line.get(i, 9))
				line[i] = mini(cur, 0 if d <= 0.75 else (1 if d <= 2.0 else 9))
	for i: int in line:
		var kind := g.kind[i]
		if int(line[i]) == 0 and (kind == Defs.Tile.LAVA or kind == Defs.Tile.ROCK):
			g.elev[i] = 1
			_put(g, g.pos(i), Defs.Tile.EARTH)
		elif int(line[i]) == 1 and kind == Defs.Tile.LAVA:
			g.elev[i] = 1
			_put(g, g.pos(i), Defs.Tile.ROCK)


# --- Making sure everything is reachable (all layouts but Classic) ---------------------------

## Tiles that must be reachable from every Boss: the other Bosses, every Pearly Gate and portal,
## and the points of interest (a crate or outpost counts when a tile next to it is reachable).
static func _targets(s: GameState) -> Array[int]:
	var g := s.grid
	var out: Array[int] = []
	for i in g.kind.size():
		var k := g.kind[i]
		if k == Defs.Tile.HEART or k == Defs.Tile.GATE or k == Defs.Tile.PORTAL or k == Defs.Tile.VENT \
				or k == Defs.Tile.CRATE or k == Defs.Tile.OUTPOST or k == Defs.Tile.GEM:
			out.append(i)
	for c: Creature in s.creatures.values():
		if c.faction == Defs.NEUTRAL:
			out.append(g.idx(c.tile))
	return out


## Reachable by walking and digging from keeper 0's Boss (LevelLoader._dig_reach), plus the
## targets that sit next to a reachable tile (crates, outposts and gems are dug at or opened from
## next door; hearts are destinations).
static func _reached(s: GameState, i: int, reach: PackedByteArray) -> bool:
	if reach[i] == 1:
		return true
	var g := s.grid
	var p := g.pos(i)
	for d in Grid.DIRS4:
		var q := p + d
		if g.in_bounds(q) and reach[g.idx(q)] == 1 and Defs.is_walkable_kind(g.kind[g.idx(q)]):
			return true
	return false


## Open a way to anything cut off: tunnels of earth through bedrock and floor bridges over lava,
## smoothing steps of more than one level, along the cheapest route from what keeper 0 reaches.
## Every opening is copied to the matching spot around every other keeper (rotations about the
## centre) so no one gets a shortcut the others lack.
static func link_up(s: GameState) -> void:
	if s.factions.is_empty():
		return
	var g := s.grid
	for attempt in 4:
		var reach := LevelLoader._dig_reach(g, s.factions[0].heart)
		var cut: Array[int] = []
		for i in _targets(s):
			if not _reached(s, i, reach):
				cut.append(i)
		if cut.is_empty():
			return
		var opened := _open_paths(s, reach, cut)
		for i in opened.keys():
			for j in _images(g, g.pos(i), s.factions.size()):
				_open_tile(g, j, int(opened[i]))


## Dial's algorithm from every reached tile: steps onto open ground cost 1, onto bedrock, lava or
## a step of more than one level cost 6. Returns tile index -> the elevation to give it.
static func _open_paths(s: GameState, reach: PackedByteArray, cut: Array[int]) -> Dictionary:
	var g := s.grid
	var n := g.width * g.height
	var dist := PackedInt32Array()
	dist.resize(n)
	dist.fill(1 << 30)
	var from := PackedInt32Array()
	from.resize(n)
	from.fill(-1)
	var buckets: Array = []
	buckets.resize(8)
	for b in 8:
		buckets[b] = []
	for i in n:
		if reach[i] == 1 and g.kind[i] != Defs.Tile.HEART:
			dist[i] = 0
			buckets[0].append(i)
	var d := 0
	var left := 0
	for b in buckets:
		left += (b as Array).size()
	while left > 0:
		var bucket: Array = buckets[d % 8]
		while not bucket.is_empty():
			var i: int = bucket.pop_back()
			left -= 1
			if dist[i] != d:
				continue
			var p := g.pos(i)
			for dir in Grid.DIRS4:
				var q := p + dir
				if q.x < 2 or q.y < 2 or q.x >= g.width - 2 or q.y >= g.height - 2:
					continue
				var j := g.idx(q)
				var kj := g.kind[j]
				if kj == Defs.Tile.HEART or kj == Defs.Tile.CRATE or kj == Defs.Tile.OUTPOST or kj == Defs.Tile.GEM:
					continue
				var open := Defs.is_walkable_kind(kj) or Defs.is_diggable(kj)
				var cost := 1 if open and absi(int(g.elev[i]) - int(g.elev[j])) <= Defs.MAX_STEP else 6
				if d + cost < dist[j]:
					dist[j] = d + cost
					from[j] = i
					buckets[(d + cost) % 8].append(j)
					left += 1
		d += 1
	var out := {}
	for t in cut:
		# Start next to the target when it can't be entered itself.
		var start := t
		var kt := g.kind[t]
		if kt == Defs.Tile.HEART or kt == Defs.Tile.CRATE or kt == Defs.Tile.OUTPOST or kt == Defs.Tile.GEM:
			var best := -1
			for dir in Grid.DIRS4:
				var q := g.pos(t) + dir
				if g.in_bounds(q) and (best < 0 or dist[g.idx(q)] < dist[best]):
					best = g.idx(q)
			start = best
		var path: Array[int] = []
		var i := start
		while i >= 0 and dist[i] > 0:
			path.append(i)
			i = from[i]
		if i < 0:
			continue
		# Walk it from the reached end, keeping every step within one level.
		var level := int(g.elev[i])
		path.reverse()
		for j in path:
			var e := int(out.get(j, g.elev[j]))
			if g.kind[j] == Defs.Tile.LAVA or g.kind[j] == Defs.Tile.ROCK:
				e = maxi(e, 1)
			e = clampi(e, level - Defs.MAX_STEP, level + Defs.MAX_STEP)
			if g.kind[j] == Defs.Tile.LAVA or g.kind[j] == Defs.Tile.ROCK or e != int(g.elev[j]):
				out[j] = e
			level = e
	return out


## The tile and its counterparts around the other keepers (rotations about the map centre).
static func _images(g: Grid, p: Vector2i, n: int) -> Array[int]:
	var out: Array[int] = [g.idx(p)]
	var c := Vector2((g.width - 1) / 2.0, (g.height - 1) / 2.0)
	for k in range(1, maxi(1, n)):
		var q := Vector2i((c + (Vector2(p) - c).rotated(TAU * k / n)).round())
		if q.x >= 2 and q.y >= 2 and q.x < g.width - 2 and q.y < g.height - 2:
			out.append(g.idx(q))
	return out


## Open one tile: bedrock becomes earth, lava a floor bridge; elevation to e. Never touches the
## landmarks (hearts, portals, gates, points of interest) or anyone's territory.
static func _open_tile(g: Grid, i: int, e: int) -> void:
	var k := g.kind[i]
	if g.owner[i] != 0 or g.room[i] != Defs.Room.NONE:
		return
	if k == Defs.Tile.ROCK:
		g.elev[i] = e
		_put(g, g.pos(i), Defs.Tile.EARTH)
	elif k == Defs.Tile.LAVA:
		g.elev[i] = e
		_put(g, g.pos(i), Defs.Tile.FLOOR)
	elif k == Defs.Tile.EARTH or k == Defs.Tile.GOLD or k == Defs.Tile.FLOOR:
		g.elev[i] = e


## Problems with a generated map: for every keeper, every other Boss, every Pearly Gate, portal
## and point of interest must be reachable by walking and digging (heroes dig too).
static func check(s: GameState) -> Array[String]:
	var out: Array[String] = []
	var g := s.grid
	var targets := _targets(s)
	for fac in s.factions:
		var reach := LevelLoader._dig_reach(g, fac.heart)
		var missing := 0
		var first := Vector2i(-1, -1)
		for i in targets:
			if not _reached(s, i, reach):
				missing += 1
				if first.x < 0:
					first = g.pos(i)
		if missing > 0:
			out.append("%s cannot reach %d landmarks (first at %d,%d: %s)" % [fac.display_name, missing, first.x, first.y,
				Defs.tile_prop(g.get_kind(first), "name")])
		if g.get_kind(fac.gate) != Defs.Tile.GATE:
			out.append("%s has no Pearly Gate" % fac.display_name)
	return out
