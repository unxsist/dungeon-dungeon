class_name MapGen
extends RefCounted
## Procedural skirmish map generator. Runs on the host only; clients receive a snapshot.

const START_INSET := 11
const HEART_ROOM_RADIUS := 2  ## 5x5 claimed room around the heart
const START_CLEAR_RADIUS := 7
const START_IMPS := 4
const START_GOLD := 3000
const START_SOULS := 200
const STARTER_PORTAL_DISTANCE := 9
## Each keeper gets a Pearly Gate this far from its heart, along a map edge.
const GATE_DISTANCE := 17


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

	_place_portals(s, starts)
	_place_gates(s, starts)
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
	# 1v1 on opposite corners, then fill the remaining corners.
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
	var ledge := center + Vector2i(-toward.x * 4, 0)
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


static func _place_portals(s: GameState, starts: Array[Vector2i]) -> void:
	var g := s.grid
	var c := Vector2i(g.width / 2, g.height / 2)
	var spots: Array[Vector2i] = [c]
	if starts.size() > 2:
		spots.append(Vector2i(c.x, START_INSET))
		spots.append(Vector2i(c.x, g.height - 1 - START_INSET))
	for p in spots:
		var level := g.get_elev(p)
		for dy in range(-2, 3):
			for dx in range(-2, 3):
				var q := p + Vector2i(dx, dy)
				g.elev[g.idx(q)] = level
				_put(g, q, Defs.Tile.FLOOR)
		_put(g, p, Defs.Tile.PORTAL)


## Pearly Gates: a small cave of holy ground per keeper where hero waves arrive. Factions
## 0 and 1 get theirs along the top/bottom edge, 2 and 3 along the left/right edge.
static func _place_gates(s: GameState, starts: Array[Vector2i]) -> void:
	var g := s.grid
	for f in starts.size():
		var h := starts[f]
		var toward := Vector2i(signi(g.width / 2 - h.x), signi(g.height / 2 - h.y))
		var p := h + (Vector2i(toward.x, 0) if f < 2 else Vector2i(0, toward.y)) * GATE_DISTANCE
		var level := g.get_elev(p)
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				var q := p + Vector2i(dx, dy)
				var i := g.idx(q)
				if g.room[i] != Defs.Room.NONE or g.kind[i] == Defs.Tile.PORTAL:
					continue
				g.elev[i] = level
				_put(g, q, Defs.Tile.FLOOR)
		_put(g, p, Defs.Tile.GATE)
