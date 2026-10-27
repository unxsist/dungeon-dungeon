class_name LevelLoader
extends RefCounted
## Hand-made campaign levels (game/campaign/*.level): parsing and building a GameState from one,
## the way MapGen builds a skirmish map. Runs on the host; clients get the snapshot.
##
## A level file has sections. "; " lines are comments (outside [map] and [elev]).
##   [mission]     key = value lines. Values starting with { [ " or a digit are JSON; repeated
##                 keys (keeper = ...) collect into an array. fog = true: fog of war; events = true
##                 (or the seconds until the first one): random corporate events (scripted ones are
##                 trigger actions, see Objectives). new = {"rooms": ["LIBRARY"], "creatures": [...],
##                 "spells", "traps", "heroes", "mechanics": ["research"]}: what this mission introduces
##                 (on offer from here on; see Campaign). audits = {...}: Heaven's schedule (Objectives).
##   [objectives]  primary = {...}, bonus = {...}, fail = {...} (see Objectives)
##   [triggers]    on = {"when": {...}, "do": [...]} (see Objectives)
##   [markers]     a = {"tile": "earth", "spawn": "HELLHOUND", "owner": 1, "claim": true, ...}: what a
##                 marker letter is (its tile kind, creatures spawned there at the start, claimed or not).
##                 Points of interest: "room": "HR_OFFICE" makes its tiles an abandoned office (unowned
##                 room, a free room once claimed); "owner": "neutral" spawns sleeping unaffiliated
##                 creatures (walk-in applicants; "hostile": true for unpaid ex-employees; hero kinds
##                 guard an outpost); "tile": "crate" + "loot": "GOLD" (Defs.Loot) fills a crate.
##   [briefing], [debrief_won], [debrief_lost]   free text (blank lines split paragraphs; the lines of
##                 a paragraph stay separate, for memo headers like TO: / FROM: / RE:)
##   [map]         the ASCII tiles, one row per line (LEGEND); a 2-tile rock border is added around it
##   [elev]        optional: one digit (0-3) per tile, same size as the map; default 1 (lava 0)
##
## Hearts are digits: 1 is the player's Boss, 2-4 rival keepers (Faction id = digit - 1). The 5x5
## office around a heart is made automatically. Claimed floor, room letters, claimed portals and
## reinforced walls belong to the keeper whose office they connect to (flood fill over claimed
## tiles). Each Pearly Gate (G) is the gate of the nearest keeper. Points of interest: ^ a soul vent,
## & a Lost Property crate (random loot), @ a Heavenly outpost with its sleeping guards, * a gem seam. Tile kinds, rooms and creatures
## from other branches are looked up by name and fall back gracefully (a gem is gold where
## Defs.Tile has no GEM).

const BORDER := 2
## char -> [tile name, fallback tile name]
const LEGEND := {
	"#": ["ROCK", "ROCK"], "%": ["EARTH", "EARTH"], "$": ["GOLD", "GOLD"], "*": ["GEM", "GOLD"],
	".": ["FLOOR", "FLOOR"], ",": ["FLOOR", "FLOOR"], "~": ["LAVA", "LAVA"], "P": ["PORTAL", "PORTAL"],
	"G": ["GATE", "GATE"], "=": ["EARTH", "EARTH"], "o": ["PORTAL", "PORTAL"],
	"^": ["VENT", "FLOOR"], "&": ["CRATE", "EARTH"], "@": ["OUTPOST", "FLOOR"],
}
## The guards an outpost (@) comes with (sleeping, neutral) and their level.
const OUTPOST_GUARDS: Array[String] = ["ANGEL", "CHERUB", "CHERUB"]
const OUTPOST_LEVEL := 2
## Room letters (claimed floor with a room on it). Rooms Defs doesn't know become plain claimed floor.
const ROOM_CHARS := {
	"T": "TREASURY", "L": "LAIR", "B": "BREAK_ROOM", "R": "LIBRARY", "W": "WORKSHOP", "X": "TRAINING",
	"H": "HR_OFFICE", "C": "CONFERENCE", "S": "SERVER", "Y": "RECYCLING",
}
## Chars that are claimed territory (spread from a heart): claimed floor, rooms, "o" (a claimed portal).
const CLAIMED := ",o"
const DEFAULT_START := {"gold": 1500, "souls": 150, "imps": 4}


## Parse a level file into a dictionary: {mission: {...}, objectives: {primary, bonus, fail}, triggers,
## markers, briefing, debrief_won, debrief_lost (Array of paragraphs), map, elev (Array[String]),
## path, errors (Array[String])}.
static func parse_file(path: String) -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		var empty := parse("")
		empty["errors"].append("cannot open %s" % path)
		empty["path"] = path
		return empty
	var lv := parse(f.get_as_text())
	lv["path"] = path
	return lv


static func parse(text: String) -> Dictionary:
	var lv := {"mission": {}, "objectives": {"primary": [], "bonus": [], "fail": []}, "triggers": [],
		"markers": {}, "briefing": [], "debrief_won": [], "debrief_lost": [], "map": [], "elev": [], "errors": []}
	var section := ""
	var para := ""
	for raw in text.split("\n"):
		var line := raw.strip_edges(false, true)
		if line.begins_with("[") and line.ends_with("]") and not line.contains(" ") and line.length() > 2:
			if para != "":
				(lv[section] as Array).append(para)
				para = ""
			section = line.substr(1, line.length() - 2)
			if not lv.has(section):
				lv["errors"].append("unknown section [%s]" % section)
				section = ""
			continue
		if section == "map" or section == "elev":
			if line != "":
				(lv[section] as Array).append(line)
			continue
		if line.strip_edges().begins_with(";"):
			continue
		if section in ["briefing", "debrief_won", "debrief_lost"]:
			if line.strip_edges() == "":
				if para != "":
					(lv[section] as Array).append(para)
				para = ""
			else:
				para = (para + "\n" + line.strip_edges()) if para != "" else line.strip_edges()
			continue
		if line.strip_edges() == "" or section == "":
			continue
		var kv := line.split("=", true, 1)
		if kv.size() < 2:
			lv["errors"].append("[%s] expected key = value: %s" % [section, line])
			continue
		var key := kv[0].strip_edges()
		var value: Variant = _value(kv[1].strip_edges())
		if value == null:
			lv["errors"].append("[%s] bad value for %s: %s" % [section, key, kv[1]])
			continue
		match section:
			"mission":
				var m: Dictionary = lv["mission"]
				if key == "keeper":
					if not m.has("keepers"):
						m["keepers"] = []
					(m["keepers"] as Array).append(value)
				else:
					m[key] = value
			"objectives":
				if not key in ["primary", "bonus", "fail"]:
					lv["errors"].append("[objectives] unknown key %s" % key)
					continue
				(lv["objectives"][key] as Array).append(value)
			"triggers":
				(lv["triggers"] as Array).append(value)
			"markers":
				lv["markers"][key] = value
	if para != "" and section != "":
		(lv[section] as Array).append(para)
	return lv


static func _value(s: String) -> Variant:
	if s == "":
		return ""
	var c := s.substr(0, 1)
	if c in ["{", "[", "\""] or c.is_valid_int() or c == "-" or s == "true" or s == "false":
		var j := JSON.new()
		if j.parse(s) != OK:
			return null
		return j.data
	return s


# --- Names of things from Defs (resolved at runtime: parallel branches add kinds) -----

static func tile_kind(name: String, fallback := "GOLD") -> int:
	var k: int = Defs.Tile.get(name.to_upper(), -1)
	return k if k >= 0 else int(Defs.Tile.get(fallback.to_upper(), Defs.Tile.GOLD))


static func room_id(name: String) -> int:
	return int(Defs.Room.get(name.to_upper(), -1))


static func creature_id(name: String) -> int:
	return int(Defs.Creature.get(name.to_upper(), -1))


static func spell_id(name: String) -> int:
	return int(Defs.Spell.get(name.to_upper(), -1))


static func trap_id(name: String) -> int:
	return int(Defs.Trap.get(name.to_upper(), -1))


## A creature by name, or its stand-in when this build doesn't have it (e.g. a Seraph from the
## staff branch: a paladin a few levels up). Returns [kind, extra levels].
static func creature_or_fallback(name: String, fallback: String = "") -> Array:
	var k := creature_id(name)
	if k >= 0:
		return [k, 0]
	var fb := creature_id(fallback) if fallback != "" else -1
	if fb >= 0:
		return [fb, 2]
	return [-1, 0]


# --- Building the state -------------------------------------------------------

## The map rows padded to a rectangle (with earth) and framed by a BORDER of rock.
static func padded_rows(lv: Dictionary) -> Array[String]:
	var rows: Array[String] = []
	var w := 0
	for r: String in lv["map"]:
		w = maxi(w, r.length())
	var edge := "#".repeat(w + BORDER * 2)
	for i in BORDER:
		rows.append(edge)
	for r: String in lv["map"]:
		rows.append("#".repeat(BORDER) + r.rpad(w, "%") + "#".repeat(BORDER))
	for i in BORDER:
		rows.append(edge)
	return rows


## Tiles (padded map coordinates) of each marker letter: letter -> Array[Vector2i].
static func marker_tiles(lv: Dictionary) -> Dictionary:
	var out := {}
	var rows := padded_rows(lv)
	for y in rows.size():
		for x in rows[y].length():
			var ch := rows[y][x]
			if _is_marker(ch):
				if not out.has(ch):
					out[ch] = []
				(out[ch] as Array).append(Vector2i(x, y))
	return out


static func _is_marker(ch: String) -> bool:
	return ch >= "a" and ch <= "z" and ch != "o"


## Build the GameState of a parsed level (lv from parse_file). Errors are appended to lv["errors"].
static func build(lv: Dictionary) -> GameState:
	var rows := padded_rows(lv)
	var h := rows.size()
	var w := rows[0].length() if h > 0 else 0
	var m: Dictionary = lv["mission"]
	var s := GameState.new()
	s.map_seed = int(m.get("seed", 1))
	var g := Grid.new(w, h)
	s.grid = g
	var errors: Array = lv["errors"]
	var markers: Dictionary = lv["markers"]
	var elev_rows: Array = lv["elev"]
	if not elev_rows.is_empty() and elev_rows.size() != h - BORDER * 2:
		errors.append("[elev] has %d rows, the map %d" % [elev_rows.size(), h - BORDER * 2])

	# Tiles. Hearts and claimed territory are sorted out after.
	var hearts := {}  # faction -> Vector2i
	var gates: Array[Vector2i] = []
	for y in h:
		for x in w:
			var p := Vector2i(x, y)
			var ch := rows[y][x]
			var k := Defs.Tile.EARTH
			if LEGEND.has(ch):
				k = tile_kind(LEGEND[ch][0], LEGEND[ch][1])
			elif ROOM_CHARS.has(ch):
				k = Defs.Tile.FLOOR
			elif ch >= "1" and ch <= "4":
				hearts[int(ch) - 1] = p
				k = Defs.Tile.FLOOR
			elif _is_marker(ch):
				var spec: Dictionary = markers.get(ch, {})
				k = tile_kind(String(spec.get("tile", "floor")), String(spec.get("fallback", "gold")))
			else:
				errors.append("unknown map char '%s' at %d,%d" % [ch, x - BORDER, y - BORDER])
			if k == Defs.Tile.GATE:
				gates.append(p)
			var e := 1
			if not elev_rows.is_empty() and x >= BORDER and y >= BORDER and y - BORDER < elev_rows.size():
				var er: String = elev_rows[y - BORDER]
				if x - BORDER < er.length() and er[x - BORDER].is_valid_int():
					e = clampi(int(er[x - BORDER]), 0, Defs.MAX_ELEVATION)
			elif k == Defs.Tile.LAVA:
				e = 0
			g.elev[g.idx(p)] = e
			_put(g, p, k)

	# Keepers: one per heart digit, 1 = the player.
	var n := hearts.size()
	for f in n:
		if not hearts.has(f):
			errors.append("heart %d is missing (hearts must be numbered 1..%d)" % [f + 1, n])
			return s
	if n == 0:
		errors.append("no heart: put a 1 where the player's Boss sits")
		return s
	var specs := {}
	for kspec: Dictionary in m.get("keepers", []):
		specs[int(kspec.get("slot", 2)) - 1] = kspec
	var start: Dictionary = DEFAULT_START.duplicate()
	start.merge(m.get("start", {}), true)
	for f in n:
		var spec: Dictionary = start if f == 0 else DEFAULT_START.duplicate()
		if f > 0:
			spec.merge(specs.get(f, {}), true)
		var fac := Faction.new()
		fac.id = f
		fac.display_name = String(spec.get("name", Defs.FACTION_NAMES[f]))
		fac.color = Defs.FACTION_COLORS[f]
		fac.gold = int(spec.get("gold", DEFAULT_START["gold"]))
		fac.souls = int(spec.get("souls", DEFAULT_START["souls"]))
		fac.research = int(spec.get("research", 0))
		fac.heart = hearts[f]
		fac.heart_hp = int(Defs.HEART_HP * float(spec.get("boss", 1.0)))
		s.factions.append(fac)
		_office(s, f, hearts[f])

	# Territory: flood from each office over claimed chars, rooms and markers with "claim": true.
	var claim_chars := CLAIMED
	for ch: String in markers:
		if bool((markers[ch] as Dictionary).get("claim", false)):
			claim_chars += ch
	for f in n:
		_claim_from(s, rows, f, claim_chars)
	for y in h:
		for x in w:
			var ch := rows[y][x]
			var p := Vector2i(x, y)
			if (claim_chars.contains(ch) or ROOM_CHARS.has(ch)) and g.get_owner(p) < 0:
				errors.append("claimed tile '%s' at %d,%d is not connected to any Boss's office" % [ch, x - BORDER, y - BORDER])
	# Reinforced walls: earth owned by the keeper next door.
	for y in h:
		for x in w:
			if rows[y][x] != "=":
				continue
			var p := Vector2i(x, y)
			for d in Grid.DIRS4:
				var q := p + d
				if g.in_bounds(q) and g.get_owner(q) >= 0 and not Defs.is_solid(g.get_kind(q)):
					var i := g.idx(p)
					g.owner[i] = g.owner[g.idx(q)]
					g.hp[i] = Defs.REINFORCED_HP
					break

	# Gates belong to the nearest keeper.
	for gp in gates:
		var best := 0
		for f in n:
			if (gp - hearts[f]).length_squared() < (gp - hearts[best]).length_squared():
				best = f
		if s.factions[best].gate.x < 0 or (gp - hearts[best]).length_squared() < (s.factions[best].gate - hearts[best]).length_squared():
			s.factions[best].gate = gp

	# Imps around each Boss, then the creatures the markers ask for.
	var spots := [Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(1, 1), Vector2i(0, -2), Vector2i(0, 2)]
	for f in n:
		var count := int((start if f == 0 else specs.get(f, {})).get("imps", DEFAULT_START["imps"]))
		for i in count:
			_creature(s, Defs.Creature.IMP, f, hearts[f] + spots[i % spots.size()], 1)
	var tiles := marker_tiles(lv)
	_points_of_interest(s, lv, rows, tiles)
	for ch: String in markers:
		var spec: Dictionary = markers[ch]
		if not spec.has("spawn") or spec.has("later") or str(spec.get("owner", "")) == "neutral":
			continue
		var kl := creature_or_fallback(String(spec["spawn"]), String(spec.get("fallback", "")))
		if kl[0] < 0:
			continue
		var at: Array = tiles.get(ch, [])
		if at.is_empty():
			errors.append("marker %s has no tile on the map" % ch)
			continue
		var count := int(spec.get("count", at.size()))
		var owner := int(spec.get("owner", 1)) - 1
		if owner < 0 or owner >= n:
			errors.append("marker %s: owner %d has no heart" % [ch, owner + 1])
			continue
		for i in count:
			_creature(s, kl[0], owner, at[i % at.size()], int(spec.get("level", 1)) + int(kl[1]))
	# Fog of war and corporate events, when the mission asks for them.
	if bool(m.get("fog", false)):
		Explore.init_fog(s)
	var ev: Variant = m.get("events", false)
	if (ev is bool and ev) or ((ev is int or ev is float) and float(ev) > 0.0):
		s.corp_next = Defs.CORP_FIRST_TICKS if ev is bool else int(float(ev) * Defs.TICK_RATE)
	return s


## Points of interest from the map and the markers: abandoned offices (unowned room tiles), crate
## loot, outpost guards and neutral creatures (asleep: Explore gives them their role).
static func _points_of_interest(s: GameState, lv: Dictionary, rows: Array[String], tiles: Dictionary) -> void:
	var g := s.grid
	var markers: Dictionary = lv["markers"]
	var errors: Array = lv["errors"]
	for ch: String in markers:
		var spec: Dictionary = markers[ch]
		var at: Array = tiles.get(ch, [])
		if spec.has("room"):
			var r := room_id(String(spec["room"]))
			if r <= 0:
				errors.append("marker %s: unknown room %s" % [ch, spec["room"]])
			else:
				for p: Vector2i in at:
					var i := g.idx(p)
					if g.kind[i] == Defs.Tile.FLOOR and g.owner[i] == 0:
						g.room[i] = r
		if spec.has("loot"):
			var loot := int(Defs.Loot.get(String(spec["loot"]).to_upper(), Defs.Loot.NONE))
			for p: Vector2i in at:
				if g.get_kind(p) == Defs.Tile.CRATE:
					g.hp[g.idx(p)] = loot
		if str(spec.get("owner", "")) == "neutral" and spec.has("spawn"):
			var kl := creature_or_fallback(String(spec["spawn"]), String(spec.get("fallback", "")))
			if kl[0] < 0 or at.is_empty():
				continue
			var mood := 5 if bool(spec.get("hostile", false)) else Defs.MOOD_START
			for k in int(spec.get("count", at.size())):
				MapGen._neutral(s, kl[0], at[k % at.size()], int(spec.get("level", 1)) + int(kl[1]), mood)
	# Outposts: sleeping guards on the free tiles around (unless markers already posted some).
	var guarded := {}
	for c: Creature in s.creatures.values():
		if c.faction == Defs.NEUTRAL and Defs.is_hero(c.kind):
			guarded[c.tile] = true
	for y in rows.size():
		for x in rows[y].length():
			if rows[y][x] != "@":
				continue
			var p := Vector2i(x, y)
			var posted := false
			for q: Vector2i in guarded:
				posted = posted or CreatureAI.cheb(q, p) <= 2
			if posted:
				continue
			var spots: Array[Vector2i] = []
			for d in [Vector2i(-1, 1), Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, -1), Vector2i(0, 1), Vector2i(1, 0)]:
				if g.is_walkable(p + d):
					spots.append(p + d)
			for k in mini(OUTPOST_GUARDS.size(), spots.size()):
				MapGen._neutral(s, creature_id(OUTPOST_GUARDS[k]), spots[k], OUTPOST_LEVEL, Defs.MOOD_START)


static func _put(g: Grid, p: Vector2i, k: int, faction: int = Defs.NO_FACTION) -> void:
	var i := g.idx(p)
	g.kind[i] = k
	g.hp[i] = Defs.tile_prop(k, "dig_hp")
	g.owner[i] = faction + 1
	g.marks[i] = 0


## The Boss's 5x5 office, claimed, at the level of the heart tile.
static func _office(s: GameState, f: int, center: Vector2i) -> void:
	var g := s.grid
	var level := g.get_elev(center)
	for dy in range(-MapGen.HEART_ROOM_RADIUS, MapGen.HEART_ROOM_RADIUS + 1):
		for dx in range(-MapGen.HEART_ROOM_RADIUS, MapGen.HEART_ROOM_RADIUS + 1):
			var q := center + Vector2i(dx, dy)
			if not g.in_bounds(q):
				continue
			g.elev[g.idx(q)] = level
			_put(g, q, Defs.Tile.FLOOR, f)
			g.room[g.idx(q)] = Defs.Room.HEART
	_put(g, center, Defs.Tile.HEART, f)


## Claim the tiles marked as territory (claimed floor, rooms, claimed portals) that connect to
## keeper f's office.
static func _claim_from(s: GameState, rows: Array[String], f: int, claim_chars: String) -> void:
	var g := s.grid
	var c := s.factions[f].heart
	var queue: Array[Vector2i] = []
	for dy in range(-MapGen.HEART_ROOM_RADIUS, MapGen.HEART_ROOM_RADIUS + 1):
		for dx in range(-MapGen.HEART_ROOM_RADIUS, MapGen.HEART_ROOM_RADIUS + 1):
			queue.append(c + Vector2i(dx, dy))
	var head := 0
	while head < queue.size():
		var p := queue[head]
		head += 1
		for d in Grid.DIRS4:
			var q := p + d
			if not g.in_bounds(q) or g.get_owner(q) >= 0:
				continue
			var ch := rows[q.y][q.x]
			if not (claim_chars.contains(ch) or ROOM_CHARS.has(ch)):
				continue
			var i := g.idx(q)
			g.owner[i] = f + 1
			if ROOM_CHARS.has(ch):
				var r := room_id(ROOM_CHARS[ch])
				if r > 0:
					g.room[i] = r
					g.room_val[i] = Defs.SNACKS_PER_TILE if r == Defs.Room.BREAK_ROOM else 0
			queue.append(q)


static func _creature(s: GameState, kind: int, f: int, p: Vector2i, level: int) -> void:
	var c := Creature.new()
	c.id = s.next_id
	s.next_id += 1
	c.kind = kind
	c.faction = f
	c.level = clampi(level, 1, Defs.MAX_LEVEL)
	c.hp = Defs.max_hp(kind, c.level)
	c.tile = p
	c.from_tile = p
	s.creatures[c.id] = c


# --- Checks (campaign_smoke, and a warning in the log when a level loads) -------------

## Problems that make a level unplayable: unreachable gold or portals, rivals or auditors that
## can't reach the player's Boss. Walks through floor and diggable walls (what imps can open up;
## heroes dig too), never through rock or lava, and only over steps of one level.
static func validate(lv: Dictionary, s: GameState) -> Array[String]:
	var out: Array[String] = []
	for e: String in lv.get("errors", []):
		out.append(e)
	if s.factions.is_empty():
		return out
	var g := s.grid
	for fac in s.factions:
		var reach := _dig_reach(g, fac.heart)
		var gold := false
		var portal := false
		for i in g.kind.size():
			if reach[i] == 0:
				continue
			var k := g.kind[i]
			if k == Defs.Tile.GOLD or k == tile_kind("GEM"):
				gold = true
			elif k == Defs.Tile.PORTAL:
				portal = true
		if not gold:
			out.append("%s cannot reach any gold" % fac.display_name)
		if not portal:
			out.append("%s cannot reach a portal" % fac.display_name)
		if fac.id > 0 and reach[g.idx(s.factions[0].heart)] == 0:
			out.append("%s cannot reach the player's Boss" % fac.display_name)
	var new: Variant = lv["mission"].get("new", {})
	if new is Dictionary:
		for cat: String in new:
			for name: Variant in new[cat]:
				var known := false
				match cat:
					"rooms":
						known = room_id(String(name)) > 0
					"spells":
						known = spell_id(String(name)) >= 0
					"traps":
						known = trap_id(String(name)) >= 0
					"creatures", "heroes":
						known = creature_id(String(name)) >= 0
					"mechanics":
						known = Campaign.MECHANICS.has(String(name))
				if not known:
					out.append("[mission] new: unknown %s %s" % [cat, name])
	var audits: Variant = lv["mission"].get("audits", null)
	if audits is Dictionary and int((audits as Dictionary).get("count", 1)) > 0:
		var gate := s.factions[0].gate
		if gate.x < 0:
			out.append("audits are on, but the player has no Pearly Gate (G)")
		elif _dig_reach(g, gate)[g.idx(s.factions[0].heart)] == 0:
			out.append("auditors cannot reach the player's Boss from the gate")
	return out


## 1 for every tile reachable from p by walking and digging (the heart tile counts when next to it).
static func _dig_reach(g: Grid, from: Vector2i) -> PackedByteArray:
	var seen := PackedByteArray()
	seen.resize(g.width * g.height)
	var queue: Array[Vector2i] = [from]
	seen[g.idx(from)] = 1
	var head := 0
	while head < queue.size():
		var p := queue[head]
		head += 1
		var k := g.get_kind(p)
		# Hearts are destinations only.
		if k == Defs.Tile.HEART and p != from:
			continue
		for d in Grid.DIRS4:
			var q := p + d
			if not g.in_bounds(q) or seen[g.idx(q)] == 1:
				continue
			var kq := g.get_kind(q)
			var open := Defs.is_walkable_kind(kq) or Defs.is_diggable(kq) or kq == Defs.Tile.HEART
			if not open or absi(g.get_elev(p) - g.get_elev(q)) > Defs.MAX_STEP:
				continue
			seen[g.idx(q)] = 1
			queue.append(q)
	return seen
