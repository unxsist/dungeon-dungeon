class_name Explore
extends RefCounted
## Host-only: fog of war, points of interest and unaffiliated (neutral) creatures.
##
## Fog of war: grid.explored holds one bit per keeper (empty: no fog). Tiles are explored by the
## keeper's territory (a claimed tile and its neighbours) and by its creatures' sight: rays out to
## Defs.SIGHT_RADIUS that stop at the first solid tile (Explore.sight). Explored tiles stay
## explored (Ev.REVEAL); what is in sight right now is the view's business (FogSight). AI keepers
## ignore the fog (they cheat, for now).
##
## Points of interest (MapGen.place_pois, or tile kinds in a level):
##   gem seams (Tile.GEM)      imps mine them forever, slowly (mine_gem)
##   soul vents (Tile.VENT)    souls per second for whoever owns the tile
##   Lost Property (CRATE)     opens for the first keeper with a creature or territory next to it;
##                             grid.hp holds its Defs.Loot (0: random)
##   abandoned offices         unowned room tiles: a free room once claimed, and neutral staff
##   Heavenly outposts         OUTPOST tile with sleeping hero guards; loot like a crate once beaten
## Neutral creatures (faction Defs.NEUTRAL) have a role: "applicant" (asleep; joins the first keeper
## whose territory reaches it), "hostile" (a disgruntled ex-employee, mood below MOOD_FIGHT: fights
## intruders, and signs with whoever knocks it out) or "guard" (a hero kind at an outpost).
## CreatureAI hands neutral creatures to tick_neutral() instead of running them itself.

const NO_TILE := Vector2i(-1, -1)
## Digging orders reach this many tiles past charted ground (can_dig).
const DIG_REACH := 3
## Discovery notices per site type: [text, narrator key].
const FOUND := {
	"gem": ["A gem seam! It never runs out: mark it for digging and your imps will mine it forever. Slowly.", "found_gem"],
	"vent": ["A soul vent. Claim the floor around it and it pays out souls forever. Hell's pension scheme.", "found_vent"],
	"crate": ["Lost Property! Claim the floor next to the crate to see what's inside.", "found_crate"],
	"ruin": ["An abandoned branch office. Its staff are still asleep at their desks: reach it with your territory and they'll apply.", "found_ruin"],
	"ruin_hostile": ["An abandoned branch office. Its former staff were never paid their severance, and they look upset.", "found_ruin_hostile"],
	"outpost": ["A dormant Heavenly field office. Its auditors are asleep. Wake them, beat them, and Heaven's petty cash is yours.", "found_outpost"],
}

var sim: Simulation
var state: GameState
## Points of interest: [{type, at: Vector2i, tiles: PackedInt32Array, done: bool, hostile: bool}]
var sites: Array = []
## Neutral creature id -> {role, post: Vector2i, site: int, awake: bool, wait: int, down_at: int, idle: int}
var neutrals: Dictionary = {}
## Per keeper: site index -> true once the keeper has discovered it.
var _found: Array[Dictionary] = []
## Tile index -> site index.
var _site_of: Dictionary = {}
## Creature id -> tile index of its last sight update.
var _last_tile: Dictionary = {}
## Per keeper: tile index -> true, explored this tick (sent as one Ev.REVEAL).
var _pending: Array[Dictionary] = []
## Tiles that opened up (dug out, crate opened) since the last tick: creatures nearby look again.
var _opened: Array[int] = []
## Abandoned office tiles not taken over yet: tile index -> Defs.Room (restored when claimed).
var _ruins: Dictionary = {}
var _restore: Array[int] = []
var _soul_accum: Array[float] = []
## Per keeper: site index -> true once it heard that it owns that vent.
var _vent_told: Array[Dictionary] = []
var _scanned := false

static var _rays: Dictionary = {}
static var _opaque := PackedByteArray()


func _init(simulation: Simulation) -> void:
	sim = simulation
	state = sim.state
	for f in state.factions:
		_found.append({})
		_pending.append({})
		_soul_accum.append(0.0)
		_vent_told.append({})


# --- Queries (static: the view and the HUD use them on the client mirror) -----------------

## Has keeper f explored tile index i? Always true without fog and for spectators (f < 0).
static func known(s: GameState, f: int, i: int) -> bool:
	var ex := s.grid.explored
	return ex.is_empty() or f < 0 or f >= Defs.MAX_FACTIONS or (ex[i] & (1 << f)) != 0


## May keeper f order digging at tile index i? Within DIG_REACH tiles of charted ground (so tunnels
## can be dragged into the dark, but nobody marks a rival's base from across the map).
static func can_dig(s: GameState, f: int, i: int) -> bool:
	if known(s, f, i):
		return true
	var g := s.grid
	var p := g.pos(i)
	for dy in range(-DIG_REACH, DIG_REACH + 1):
		for dx in range(-DIG_REACH, DIG_REACH + 1):
			var q := p + Vector2i(dx, dy)
			if g.in_bounds(q) and known(s, f, g.idx(q)):
				return true
	return false


static func fog_on(s: GameState) -> bool:
	return not s.grid.explored.is_empty()


## Point-of-interest kinds (gem seam, vent, crate, outpost).
static func is_poi_kind(kind: int) -> bool:
	return kind == Defs.Tile.GEM or kind == Defs.Tile.VENT or kind == Defs.Tile.CRATE or kind == Defs.Tile.OUTPOST


## An abandoned branch office tile: a room nobody owns.
static func is_ruin(g: Grid, i: int) -> bool:
	return g.owner[i] == 0 and g.room[i] != Defs.Room.NONE and g.room[i] != Defs.Room.HEART


## Tiles a creature at `from` sees: rays out to radius r that stop at (and include) the first solid
## tile, plus the 8 neighbours. May contain duplicates.
static func sight(g: Grid, from: Vector2i, r: int) -> PackedInt32Array:
	if _opaque.is_empty():
		_opaque.resize(Defs.TILE_PROPS.size())
		for k: int in Defs.TILE_PROPS:
			_opaque[k] = 1 if Defs.is_solid(k) else 0
	var out := PackedInt32Array()
	var w := g.width
	var h := g.height
	for d in Grid.DIRS8:
		var q := from + d
		if q.x >= 0 and q.y >= 0 and q.x < w and q.y < h:
			out.append(q.y * w + q.x)
	if from.x >= 0 and from.y >= 0 and from.x < w and from.y < h:
		out.append(from.y * w + from.x)
	var kind := g.kind
	for ray: PackedInt32Array in rays(r):
		var k := 0
		while k < ray.size():
			var x := from.x + ray[k]
			var y := from.y + ray[k + 1]
			if x < 0 or y < 0 or x >= w or y >= h:
				break
			var i := y * w + x
			out.append(i)
			if _opaque[kind[i]] != 0:
				break
			k += 2
	return out


## Bresenham rays from the origin to every tile on the rim of a disc of radius r, as (dx, dy) pairs.
static func rays(r: int) -> Array:
	if _rays.has(r):
		return _rays[r]
	var out := []
	var lim := r * r + r
	for ey in range(-r, r + 1):
		for ex in range(-r, r + 1):
			if ex * ex + ey * ey > lim:
				continue
			var rim := false
			for d in Grid.DIRS4:
				var nx := ex + d.x
				var ny := ey + d.y
				if nx * nx + ny * ny > lim:
					rim = true
			if not rim:
				continue
			var ray := PackedInt32Array()
			var x := 0
			var y := 0
			var dx := absi(ex)
			var dy := -absi(ey)
			var sx := 1 if ex > 0 else -1
			var sy := 1 if ey > 0 else -1
			var err := dx + dy
			while x != ex or y != ey:
				var e2 := 2 * err
				if e2 >= dy:
					err += dy
					x += sx
				if e2 <= dx:
					err += dx
					y += sy
				ray.append(x)
				ray.append(y)
			out.append(ray)
	_rays[r] = out
	return out


static func sight_radius(kind: int) -> int:
	return int(Defs.cprop(kind, "sight", Defs.SIGHT_RADIUS))


## Tooltip / card text for a point of interest at p as keeper f sees it: {title, text, icon},
## or {} when there is nothing to say. Unexplored tiles are "Uncharted".
static func describe(s: GameState, f: int, p: Vector2i) -> Dictionary:
	var g := s.grid
	if not g.in_bounds(p):
		return {}
	var i := g.idx(p)
	if not known(s, f, i):
		return {"title": "Uncharted", "icon": "poi_unknown",
			"text": "Nobody has surveyed this part of the dungeon yet. Dig towards it, or send someone to look."}
	match g.kind[i]:
		Defs.Tile.GEM:
			return {"title": "Gem Seam", "icon": "poi_gem",
				"text": "Never runs out. Imps mine %d gold per hit here (a gold vein gives more, but runs dry)." % Defs.GEM_GOLD_PER_HIT}
		Defs.Tile.VENT:
			var o := g.owner[i] - 1
			var who := "Unclaimed: claim it" if o < 0 else ("Yours" if o == f else "%s's" % s.factions[o].display_name)
			return {"title": "Soul Vent", "icon": "poi_vent",
				"text": "%s. Pays its owner %.0f soul per second, forever." % [who, Defs.VENT_SOULS_PER_SEC]}
		Defs.Tile.CRATE:
			return {"title": "Lost Property", "icon": "poi_crate",
				"text": "Unclaimed for centuries. Claim a tile next to it (or walk someone up to it) to open it. Probably not a mimic."}
		Defs.Tile.OUTPOST:
			var guards := 0
			for c: Creature in s.creatures.values():
				if c.faction == Defs.NEUTRAL and Defs.is_hero(c.kind) and CreatureAI.cheb(c.tile, p) <= Defs.GUARD_LEASH:
					guards += 1
			if guards > 0:
				return {"title": "Heavenly Field Office", "icon": "poi_outpost",
					"text": "Dormant. %d auditor%s asleep on the job. Beat them and Heaven's petty cash is yours." % [guards, "" if guards == 1 else "s"]}
			return {"title": "Heavenly Field Office", "icon": "poi_outpost",
				"text": "Unguarded! Walk up to it to take Heaven's petty cash."}
	if is_ruin(g, i):
		return {"title": "Abandoned %s" % Defs.room_prop(g.room[i], "name"), "icon": "poi_ruin",
			"text": "A closed-down branch office. Claim it and the room is yours, furniture included."}
	return {}


# --- Host: setup ------------------------------------------------------------------------

## Fog of war for a fresh map: each keeper starts knowing its own territory, what its imps can see
## and its starter portal's cave. Writes the snapshot directly (no events: before the match starts).
static func init_fog(s: GameState) -> void:
	var g := s.grid
	var ex := PackedByteArray()
	ex.resize(g.width * g.height)
	for f in s.factions.size():
		var bit := 1 << f
		for i in g.owner.size():
			if g.owner[i] == f + 1:
				var p := g.pos(i)
				for dy in range(-1, 2):
					for dx in range(-1, 2):
						var q := p + Vector2i(dx, dy)
						if g.in_bounds(q):
							ex[g.idx(q)] |= bit
		for c: Creature in s.creatures.values():
			if c.faction == f:
				for i in sight(g, c.tile, sight_radius(c.kind)):
					ex[i] |= bit
		# Head Office sent the floor plan of the starter portal's cave.
		var h := s.factions[f].heart
		var best := -1
		var best_d := 1 << 30
		for i in g.kind.size():
			if g.kind[i] == Defs.Tile.PORTAL:
				var d := CreatureAI.cheb(g.pos(i), h)
				if d < best_d:
					best_d = d
					best = i
		if best >= 0 and best_d <= MapGen.STARTER_PORTAL_DISTANCE + 2:
			var p := g.pos(best)
			for dy in range(-2, 3):
				for dx in range(-2, 3):
					var q := p + Vector2i(dx, dy)
					if g.in_bounds(q):
						ex[g.idx(q)] |= bit
	g.explored = ex


## Find the points of interest and neutral creatures in the grid (again: after a scenario or a
## level changed the map).
func rescan() -> void:
	_scanned = true
	sites.clear()
	_site_of.clear()
	_ruins.clear()
	var g := state.grid
	var seen := {}
	for i in g.kind.size():
		var k := g.kind[i]
		if seen.has(i):
			continue
		if k == Defs.Tile.VENT or k == Defs.Tile.CRATE or k == Defs.Tile.OUTPOST:
			var type: String = {Defs.Tile.VENT: "vent", Defs.Tile.CRATE: "crate", Defs.Tile.OUTPOST: "outpost"}[k]
			_add_site(type, PackedInt32Array([i]))
		elif k == Defs.Tile.GEM:
			_add_site("gem", _flood(i, seen, func(j: int) -> bool: return g.kind[j] == Defs.Tile.GEM))
		elif is_ruin(g, i):
			var room := g.room[i]
			var comp := _flood(i, seen, func(j: int) -> bool: return g.room[j] == room and g.owner[j] == 0)
			for j in comp:
				_ruins[j] = room
			_add_site("ruin", comp)
	neutrals.clear()
	for c: Creature in state.creatures.values():
		if c.faction == Defs.NEUTRAL:
			_adopt(c)
	for f in state.factions.size():
		_found[f].clear()
		if not fog_on(state):
			continue
		for si in sites.size():
			for j: int in sites[si]["tiles"]:
				if known(state, f, j):
					_found[f][si] = true
					break


func _add_site(type: String, tiles: PackedInt32Array) -> void:
	var g := state.grid
	var sum := Vector2.ZERO
	for i in tiles:
		sum += Vector2(g.pos(i))
	var c := Vector2i((sum / tiles.size()).round())
	var si := sites.size()
	sites.append({"type": type, "at": c, "tiles": tiles, "done": false, "hostile": false})
	for i in tiles:
		_site_of[i] = si


func _flood(start: int, seen: Dictionary, same: Callable) -> PackedInt32Array:
	var g := state.grid
	var out := PackedInt32Array()
	var stack := [start]
	seen[start] = true
	while not stack.is_empty():
		var i: int = stack.pop_back()
		out.append(i)
		var p := g.pos(i)
		for d in Grid.DIRS8:
			var q := p + d
			if g.in_bounds(q):
				var j := g.idx(q)
				if not seen.has(j) and same.call(j):
					seen[j] = true
					stack.append(j)
	return out


## Track a neutral creature: its role from its kind and mood, its post where it stands now.
func _adopt(c: Creature) -> void:
	var role := "applicant"
	if Defs.is_hero(c.kind):
		role = "guard"
	elif c.mood < Defs.MOOD_FIGHT:
		role = "hostile"
	var site := -1
	var best := Defs.GUARD_LEASH + 1
	for si in sites.size():
		var s: Dictionary = sites[si]
		if (s["type"] == "outpost") == (role == "guard") and (s["type"] == "ruin" or s["type"] == "outpost"):
			var d := CreatureAI.cheb(s["at"], c.tile)
			if d < best:
				best = d
				site = si
	if site >= 0 and role == "hostile":
		sites[site]["hostile"] = true
	neutrals[c.id] = {"role": role, "post": c.tile, "site": site, "awake": c.state != Defs.CState.SLEEP,
		"wait": 0, "down_at": -1, "idle": 0}


# --- Host: every tick ---------------------------------------------------------------------

func tick() -> void:
	if not _scanned:
		rescan()
	if fog_on(state):
		_tick_sight()
	if not _restore.is_empty():
		_restore_ruins()
	if state.tick % 10 == 3:
		_tick_sites()
	if state.tick % Defs.TICK_RATE == 7:
		_tick_vents()
	if state.tick % 600 == 0:
		for id: int in _last_tile.keys():
			if not state.creatures.has(id):
				_last_tile.erase(id)


## Simulation.emit calls this for every Ev.TILE before applying it.
func on_tile(i: int, ev: Dictionary) -> void:
	var g := state.grid
	var o: int = ev["o"]
	var k: int = ev["k"]
	if Defs.is_solid(g.kind[i]) != Defs.is_solid(k) or g.kind[i] == Defs.Tile.CRATE:
		_opened.append(i)
	if o >= 0 and o < _pending.size() and not g.explored.is_empty():
		var p := g.pos(i)
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				var q := p + Vector2i(dx, dy)
				if g.in_bounds(q):
					_queue(o, g.idx(q))
	if _ruins.has(i):
		if k == Defs.Tile.FLOOR and o >= 0:
			_restore.append(i)
		elif k != Defs.Tile.FLOOR:
			_ruins.erase(i)


func _queue(f: int, i: int) -> void:
	if (state.grid.explored[i] & (1 << f)) == 0:
		_pending[f][i] = true


func _tick_sight() -> void:
	var g := state.grid
	var n := state.factions.size()
	if not _opened.is_empty():
		for c: Creature in state.creatures.values():
			if c.faction < 0 or c.faction >= n:
				continue
			for i in _opened:
				if CreatureAI.cheb(c.tile, g.pos(i)) <= sight_radius(c.kind) + 1:
					_last_tile.erase(c.id)
					break
		_opened.clear()
	var phase := state.tick % Defs.SIGHT_TICKS
	for c: Creature in state.creatures.values():
		if c.faction < 0 or c.faction >= n or c.id % Defs.SIGHT_TICKS != phase or c.state == Defs.CState.HELD \
				or not state.factions[c.faction].alive:
			continue
		var i := g.idx(c.tile)
		if int(_last_tile.get(c.id, -1)) == i:
			continue
		_last_tile[c.id] = i
		var bit := 1 << c.faction
		var pend: Dictionary = _pending[c.faction]
		for j in sight(g, c.tile, sight_radius(c.kind)):
			if (g.explored[j] & bit) == 0:
				pend[j] = true
	_flush()


## Send this tick's explored tiles, one Ev.REVEAL per keeper, and announce what they found.
func _flush() -> void:
	for f in _pending.size():
		var pend: Dictionary = _pending[f]
		if pend.is_empty():
			continue
		var tiles := PackedInt32Array(pend.keys())
		_pending[f] = {}
		sim.emit({"t": GameState.Ev.REVEAL, "f": f, "i": tiles})
		for i in tiles:
			var si: int = _site_of.get(i, -1)
			if si >= 0 and not _found[f].has(si):
				_found[f][si] = true
				_discover(f, si)


func _discover(f: int, si: int) -> void:
	var s: Dictionary = sites[si]
	if s["done"] or not state.factions[f].alive:
		return
	var type: String = s["type"]
	var key := type
	if type == "ruin" and s["hostile"]:
		key = "ruin_hostile"
	var at: Vector2i = s["at"]
	sim.emit({"t": GameState.Ev.FX, "fx": "poi_found", "p": at, "f": f, "poi": key})
	var line: Array = FOUND[key]
	sim.notice(f, line[0], "found_" + key, line[1], state.grid.idx(at), 10 * Defs.TICK_RATE)


# --- Abandoned offices: the room survives being claimed -------------------------------------

func _restore_ruins() -> void:
	var g := state.grid
	for i in _restore:
		var room: int = _ruins.get(i, Defs.Room.NONE)
		_ruins.erase(i)
		if room == Defs.Room.NONE or g.kind[i] != Defs.Tile.FLOOR or g.owner[i] == 0 or g.room[i] != Defs.Room.NONE:
			continue
		var v := Defs.SNACKS_PER_TILE if room == Defs.Room.BREAK_ROOM else 0
		sim.emit({"t": GameState.Ev.ROOM, "p": g.pos(i), "r": room, "v": v})
		var si: int = _site_of.get(i, -1)
		if si >= 0 and not sites[si]["done"]:
			sites[si]["done"] = true
			var f := g.owner[i] - 1
			sites[si]["by"] = f
			sim.emit({"t": GameState.Ev.FX, "fx": "ruin_claimed", "p": g.pos(i), "f": f, "r": room})
			sim.notice(f, "You took over an abandoned %s, furniture and all. Head Office calls it \"synergy\"." % \
				Defs.room_prop(room, "name"), "", "ruin_claimed", i)
	_restore.clear()


# --- Crates, outposts, applicants and waking guards (every 10 ticks) ------------------------

func _tick_sites() -> void:
	var g := state.grid
	var n := state.factions.size()
	# Who stands where: keeper creatures that can open crates or wake sleepers.
	var at := {}
	var keepers_c: Array[Creature] = []
	for c: Creature in state.creatures.values():
		if c.faction < 0 or c.faction >= n or c.state == Defs.CState.HELD or c.state == Defs.CState.CARRIED \
				or c.state == Defs.CState.DOWN or not state.factions[c.faction].alive:
			continue
		at[g.idx(c.tile)] = c.faction
		keepers_c.append(c)
	for si in sites.size():
		var s: Dictionary = sites[si]
		if s["done"] or (s["type"] != "crate" and s["type"] != "outpost"):
			continue
		var p: Vector2i = s["at"]
		var i := g.idx(p)
		if g.kind[i] != Defs.Tile.CRATE and g.kind[i] != Defs.Tile.OUTPOST:
			s["done"] = true
			continue
		if s["type"] == "outpost" and _guards_left(si) > 0:
			continue
		var who := _next_to(p, at)
		if who >= 0:
			open_site(si, who)
	var ids := neutrals.keys()
	ids.sort()
	for id: int in ids:
		var c := state.get_creature(id)
		if not c or c.faction != Defs.NEUTRAL:
			neutrals.erase(id)
			continue
		var nd: Dictionary = neutrals[id]
		if nd["role"] == "applicant":
			var f := _territory_near(c.tile, 1)
			if f >= 0:
				_hire(c, f, "walk_in")
		elif not nd["awake"]:
			var near := c.hp < Defs.max_hp(c.kind, c.level) or _territory_near(c.tile, 2) >= 0
			if not near:
				for k: Creature in keepers_c:
					if CreatureAI.cheb(k.tile, c.tile) <= Defs.NEUTRAL_WAKE_RADIUS:
						near = true
						break
			if near:
				_wake(nd["site"], c)


## A keeper next to tile p (one of its creatures on the 8 tiles around, or its floor on the 4 sides).
func _next_to(p: Vector2i, at: Dictionary) -> int:
	var g := state.grid
	for di in 8:
		var q := p + Grid.DIRS8[di]
		if not g.in_bounds(q):
			continue
		var qi := g.idx(q)
		if at.has(qi):
			return at[qi]
		if di < 4 and g.owner[qi] > 0 and not Defs.is_solid(g.kind[qi]) and state.factions[g.owner[qi] - 1].alive:
			return g.owner[qi] - 1
	return -1


## A keeper whose (open) territory is within r tiles of p, or -1.
func _territory_near(p: Vector2i, r: int) -> int:
	var g := state.grid
	for dy in range(-r, r + 1):
		for dx in range(-r, r + 1):
			var q := p + Vector2i(dx, dy)
			if not g.in_bounds(q):
				continue
			var qi := g.idx(q)
			var o := g.owner[qi] - 1
			if o >= 0 and o < state.factions.size() and not Defs.is_solid(g.kind[qi]) and state.factions[o].alive:
				return o
	return -1


func _guards_left(si: int) -> int:
	var n := 0
	for id: int in neutrals:
		var nd: Dictionary = neutrals[id]
		if nd["site"] == si and nd["role"] == "guard" and state.creatures.has(id):
			n += 1
	return n


## Open a crate (or a beaten outpost's petty cash) for keeper f.
func open_site(si: int, f: int) -> void:
	var s: Dictionary = sites[si]
	s["done"] = true
	s["by"] = f  # Campaign: who opened it (Objectives counts them)
	var g := state.grid
	var p: Vector2i = s["at"]
	var i := g.idx(p)
	var loot: int = Defs.Loot.OUTPOST if s["type"] == "outpost" else g.hp[i]
	if not Defs.LOOT_PROPS.has(loot) or loot == Defs.Loot.NONE:
		loot = _random_loot()
	sim.emit({"t": GameState.Ev.TILE, "p": p, "k": Defs.Tile.FLOOR, "o": Defs.NO_FACTION, "h": 0, "e": g.elev[i]})
	_found[f][si] = true
	var lp: Dictionary = Defs.LOOT_PROPS[loot]
	var fac := state.factions[f]
	var text := ""
	var say := "crate_" + String(Defs.Loot.keys()[loot]).to_lower()
	match loot:
		Defs.Loot.GOLD:
			var got := sim.deposit_gold(f, int(lp["gold"]))
			text = "Lost Property: a briefcase of %d gold! Nobody will miss it." % got
			if got < int(lp["gold"]):
				text += " (The treasury was full: the rest went to charity.)"
		Defs.Loot.SOULS:
			sim.set_resources(f, fac.gold, fac.souls + int(lp["souls"]))
			text = "Lost Property: a jar of %d souls, labelled \"DO NOT OPEN\". You opened it." % int(lp["souls"])
		Defs.Loot.IMP:
			var c := sim.spawn_creature(Defs.Creature.IMP, f, p)
			sim.rules.add(f, "imps")
			sim.emit({"t": GameState.Ev.FX, "fx": "summon", "id": c.id, "p": p})
			text = "Lost Property: an imp! It says it has been waiting for its lift since 1666. It works for you now."
		Defs.Loot.BLUEPRINT:
			var kinds := [Defs.Trap.SHREDDER, Defs.Trap.STEEL_DOOR, Defs.Trap.ALARM, Defs.Trap.RED_TAPE]
			var trap: int = kinds[sim.rng.randi_range(0, kinds.size() - 1)]
			var pts: int = Defs.trap_prop(trap, "craft", 40)
			sim.add_stock(f, fac.research, fac.craft + pts)
			text = "Lost Property: a flat-pack %s (some assembly required): +%d crafting points." % [Defs.trap_prop(trap, "name"), pts]
		Defs.Loot.RESEARCH:
			sim.add_stock(f, fac.research + int(lp["research"]), fac.craft)
			text = "Lost Property: somebody's thesis on soul economics. +%d research." % int(lp["research"])
		Defs.Loot.MIMIC:
			for c: Creature in state.creatures.values().duplicate():
				if c.faction == f and CreatureAI.cheb(c.tile, p) <= int(lp["radius"]) and c.state != Defs.CState.HELD:
					sim.combat.harm(c, int(lp["damage"]), Defs.NEUTRAL, "mimic filing cabinet")
			sim.deposit_gold(f, int(lp["gold"]))
			text = "It was a mimic filing cabinet! It bit everyone nearby, then spat out %d gold and some staples." % int(lp["gold"])
		Defs.Loot.OUTPOST:
			sim.deposit_gold(f, int(lp["gold"]))
			fac = state.factions[f]
			sim.set_resources(f, fac.gold, fac.souls + int(lp["souls"]))
			sim.add_stock(f, fac.research + int(lp["research"]), fac.craft)
			text = "Heaven's petty cash: %d gold, %d souls and %d research in confiscated paperwork." % [
				int(lp["gold"]), int(lp["souls"]), int(lp["research"])]
			say = "outpost_looted"
	sim.emit({"t": GameState.Ev.FX, "fx": "crate_open", "p": p, "f": f, "loot": loot})
	sim.notice(f, text, "", say, i)


func _random_loot() -> int:
	var total := 0
	for k: int in Defs.LOOT_PROPS:
		total += int(Defs.LOOT_PROPS[k]["weight"])
	var r := sim.rng.randi_range(0, total - 1)
	for k: int in Defs.LOOT_PROPS:
		r -= int(Defs.LOOT_PROPS[k]["weight"])
		if r < 0:
			return k
	return Defs.Loot.GOLD


# --- Soul vents ---------------------------------------------------------------------------

func _tick_vents() -> void:
	var g := state.grid
	for si in sites.size():
		var s: Dictionary = sites[si]
		if s["type"] != "vent":
			continue
		var i: int = s["tiles"][0]
		var o := g.owner[i] - 1
		if g.kind[i] != Defs.Tile.VENT or o < 0 or o >= state.factions.size() or not state.factions[o].alive:
			continue
		_soul_accum[o] += Defs.VENT_SOULS_PER_SEC
		if not _vent_told[o].has(si):
			_vent_told[o][si] = true
			sim.emit({"t": GameState.Ev.FX, "fx": "vent_claimed", "p": g.pos(i), "f": o})
			sim.notice(o, "You claimed a soul vent: +%.0f soul per second. Pension contributions, collected." % Defs.VENT_SOULS_PER_SEC,
				"", "vent_claimed", i)
	for f in _soul_accum.size():
		var whole := floori(_soul_accum[f])
		if whole > 0:
			_soul_accum[f] -= whole
			var fac := state.factions[f]
			sim.set_resources(f, fac.gold, fac.souls + whole)


## Souls per second keeper f gets from its vents (for the HUD).
static func vent_income(s: GameState, f: int) -> float:
	var n := 0
	var g := s.grid
	for i in g.kind.size():
		if g.kind[i] == Defs.Tile.VENT and g.owner[i] == f + 1:
			n += 1
	return n * Defs.VENT_SOULS_PER_SEC


# --- Gem seams ----------------------------------------------------------------------------

## One pickaxe hit on a gem seam (CreatureAI._work_dig): gold without ever wearing the seam down.
func mine_gem(c: Creature, b: Dictionary, w: Vector2i) -> void:
	var ai := sim.ai
	var cap: int = Defs.creature_prop(c.kind, "carry_capacity")
	if c.carry >= cap:
		ai._finish_job(c, b)
		return
	var gain := int(Defs.GEM_GOLD_PER_HIT * (1.0 + 0.1 * (c.level - 1)) * sim.spells.work_mult(c) * sim.corp.gold_mult())
	gain = mini(maxi(1, gain), cap - c.carry)
	sim.emit({"t": GameState.Ev.FX, "fx": "hit", "id": c.id, "p": w})
	sim.rules.add(c.faction, "gold", gain)
	sim.emit({"t": GameState.Ev.CARRY, "id": c.id, "g": c.carry + gain})
	if c.carry >= cap:
		ai._finish_job(c, b)


# --- Neutral creatures ------------------------------------------------------------------------

## May keeper staff and heroes fight this neutral creature? Sleeping applicants are no threat.
func is_combatant(c: Creature) -> bool:
	var nd: Dictionary = neutrals.get(c.id, {})
	return not nd.is_empty() and nd["role"] != "applicant"


## CreatureAI runs this instead of its own logic for creatures of faction Defs.NEUTRAL.
func tick_neutral(c: Creature) -> void:
	if not _scanned:
		rescan()
	var nd: Dictionary = neutrals.get(c.id, {})
	if nd.is_empty():
		_adopt(c)
		nd = neutrals[c.id]
	if nd["role"] == "applicant" or not nd["awake"] or c.is_moving(state.tick):
		return
	if c.state == Defs.CState.DOWN:
		if nd["down_at"] < 0:
			nd["down_at"] = state.tick
		elif state.tick - int(nd["down_at"]) >= Defs.REHIRE_TICKS:
			_rehire(c, nd)
		return
	nd["down_at"] = -1
	if nd["wait"] > 0:
		nd["wait"] -= 1
		return
	var ai := sim.ai
	var post: Vector2i = nd["post"]
	var foe := _guard_foe(c, post)
	if foe:
		nd["idle"] = 0
		if CreatureAI.cheb(c.tile, foe.tile) <= 1:
			var every: int = Defs.cprop(c.kind, "attack_ticks", Defs.ATTACK_TICKS)
			if c.state != Defs.CState.FIGHT or c.target != foe.tile:
				if c.state != Defs.CState.FIGHT:
					nd["swing"] = every / 2
				ai._set_state(c, Defs.CState.FIGHT, foe.tile)
			nd["swing"] = int(nd.get("swing", 0)) + 1
			if nd["swing"] >= every:
				nd["swing"] = 0
				sim.combat.hit(c, foe)
			return
		var nxt := ai.chase_step(c.tile, foe.tile, Defs.is_hero(c.kind), Defs.NEUTRAL)
		if nxt != CreatureAI.NO_TILE and CreatureAI.cheb(nxt, post) <= Defs.GUARD_LEASH:
			ai.step_to(c, nxt)
			return
	# Nobody to fight: back to the post, and nod off again after a while.
	if c.tile != post:
		var nxt := ai.chase_step(c.tile, post, Defs.is_hero(c.kind), Defs.NEUTRAL)
		if CreatureAI.cheb(c.tile, post) > 1 and nxt != CreatureAI.NO_TILE:
			ai.step_to(c, nxt)
			return
		if CreatureAI.cheb(c.tile, post) <= 1 and state.grid.is_walkable(post) and _free(post, c.id):
			ai.step_to(c, post)
			return
	nd["idle"] = int(nd["idle"]) + 10
	nd["wait"] = 10
	ai._set_state(c, Defs.CState.IDLE)
	if nd["idle"] >= 20 * Defs.TICK_RATE and c.hp >= Defs.max_hp(c.kind, c.level):
		nd["awake"] = false
		nd["idle"] = 0
		ai._set_state(c, Defs.CState.SLEEP)


func _free(p: Vector2i, id: int) -> bool:
	for o: Creature in state.creatures.values():
		if o.id != id and o.tile == p:
			return false
	return true


## The nearest keeper creature (heroes too, for ex-employees) close to the post that this guard
## should go for, or null.
func _guard_foe(c: Creature, post: Vector2i) -> Creature:
	var hero := Defs.is_hero(c.kind)
	var best: Creature = null
	var best_d := Defs.GUARD_RADIUS + 3
	for o: Creature in state.creatures.values():
		if o.faction == Defs.NEUTRAL or (hero and Defs.is_hero(o.kind)) or o.state == Defs.CState.HELD \
				or o.state == Defs.CState.DOWN or o.state == Defs.CState.CARRIED:
			continue
		if CreatureAI.cheb(o.tile, post) > Defs.GUARD_RADIUS:
			continue
		var d := CreatureAI.cheb(o.tile, c.tile)
		if d < best_d:
			best_d = d
			best = o
	return best


## Wake every sleeper of a site (or just c when it has none).
func _wake(si: int, c: Creature) -> void:
	var woke: Array[Creature] = []
	for id: int in neutrals:
		var nd: Dictionary = neutrals[id]
		var o := state.get_creature(id)
		if not o or nd["awake"] or nd["role"] == "applicant" or (id != c.id and (si < 0 or nd["site"] != si)):
			continue
		nd["awake"] = true
		nd["idle"] = 0
		nd["wait"] = 6 + id % 4
		sim.ai._set_state(o, Defs.CState.IDLE)
		woke.append(o)
	if woke.is_empty():
		return
	var g := state.grid
	var guard := Defs.is_hero(c.kind)
	sim.emit({"t": GameState.Ev.FX, "fx": "outpost_wake" if guard else "ruin_wake", "p": c.tile, "n": woke.size()})
	for f in state.factions.size():
		if _territory_near(c.tile, Defs.GUARD_RADIUS + 4) == f or _creature_near(f, c.tile, Defs.GUARD_RADIUS + 2):
			if guard:
				sim.notice(f, "You woke a Heavenly field office! Its auditors are not pleased to be disturbed.", "outpost_awake",
					"outpost_awake", g.idx(c.tile))
			else:
				sim.notice(f, "The ex-employees are awake, and they want their severance! Knock them out and they'll sign back on.",
					"ruin_awake", "ruin_awake", g.idx(c.tile))


func _creature_near(f: int, p: Vector2i, r: int) -> bool:
	for c: Creature in state.creatures.values():
		if c.faction == f and CreatureAI.cheb(c.tile, p) <= r:
			return true
	return false


## An applicant joins keeper f (fx: "walk_in"), or a beaten ex-employee signs back on ("rehired").
func _hire(c: Creature, f: int, fx: String) -> void:
	var ai := sim.ai
	neutrals.erase(c.id)
	sim.emit({"t": GameState.Ev.OWNER, "id": c.id, "f": f})
	var b := ai.brain(c)
	ai.drop_job(c, b)
	b["mood"] = float(Defs.MOOD_START) if fx == "walk_in" else 45.0
	b["owed"] = 0
	b["rage"] = 0
	b["quit"] = false
	b["energy"] = maxf(b["energy"], 60.0)
	b["food"] = maxf(b["food"], 60.0)
	b["wait"] = 10
	b["down_until"] = 0
	ai._sync_needs(c, b)
	if c.hp <= 0:
		sim.emit({"t": GameState.Ev.HP, "id": c.id, "hp": maxi(1, Defs.max_hp(c.kind, c.level) / 4)})
	ai._set_state(c, Defs.CState.IDLE)
	sim.rules.add(f, "hired")
	sim.emit({"t": GameState.Ev.FX, "fx": fx, "id": c.id, "p": c.tile, "f": f})
	var who := Defs.with_article(Defs.creature_title(c.kind))
	who = who.substr(0, 1).to_upper() + who.substr(1)
	if fx == "walk_in":
		sim.notice(f, "Walk-in applicant! %s from the abandoned office asked for a job. Hired: no interview needed." % who,
			"", "walk_in", state.grid.idx(c.tile))
	else:
		sim.notice(f, "After a frank exchange of views, %s agreed to come back. On probation." % who.to_lower(),
			"", "rehired", state.grid.idx(c.tile))


## A knocked-out ex-employee signs with the keeper whose staff are standing over it (or gets up).
func _rehire(c: Creature, nd: Dictionary) -> void:
	var best := -1
	var best_d := 5
	for o: Creature in state.creatures.values():
		if o.faction >= 0 and o.faction < state.factions.size() and state.factions[o.faction].alive \
				and o.state != Defs.CState.HELD and CreatureAI.cheb(o.tile, c.tile) < best_d:
			best_d = CreatureAI.cheb(o.tile, c.tile)
			best = o.faction
	if best >= 0:
		_hire(c, best, "rehired")
		return
	nd["down_at"] = -1
	sim.emit({"t": GameState.Ev.HP, "id": c.id, "hp": maxi(1, Defs.max_hp(c.kind, c.level) / 4)})
	sim.ai._set_state(c, Defs.CState.IDLE)
