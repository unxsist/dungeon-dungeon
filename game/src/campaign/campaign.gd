class_name Campaign
extends RefCounted
## "The Corporate Ladder": the career campaign. Static data and the saved career.
##
## Eight missions (level files in res://campaign/), played in order; each one completed opens
## the next and hands out its grants (rooms, spells, traps, creatures), so what a mission offers
## is BASE plus the grants of every mission before it. Things no mission mentions (kinds added by
## later branches) are on offer from mission LATE_FROM on. The career (missions done, best grades,
## stars) lives in user://campaign.cfg; the rank comes from the missions completed.

const SAVE_PATH := "user://campaign.cfg"
## Where the career is saved (tests point it elsewhere).
static var save_path := SAVE_PATH
const LEVEL_DIR := "res://campaign/"

## Mission files, in order, with where their pin sits on the map (fractions of the map image).
const MISSIONS: Array[Dictionary] = [
	{"file": "01_first_day.level", "pin": Vector2(0.189, 0.765)},
	{"file": "02_hostile_work_environment.level", "pin": Vector2(0.505, 0.768)},
	{"file": "03_compliance_week.level", "pin": Vector2(0.828, 0.79)},
	{"file": "04_the_headhunter.level", "pin": Vector2(0.826, 0.488)},
	{"file": "05_downsizing.level", "pin": Vector2(0.502, 0.478)},
	{"file": "06_the_lava_quarter.level", "pin": Vector2(0.196, 0.458)},
	{"file": "07_mergers_and_acquisitions.level", "pin": Vector2(0.215, 0.172)},
	{"file": "08_regional_manager.level", "pin": Vector2(0.795, 0.185)},
]
## Head Office's tower on the map (where the career ends).
const HQ_PIN := Vector2(0.501, 0.19)

## On offer in the first mission. Categories: rooms (Defs.Room), spells (Defs.Spell), traps
## (Defs.Trap), creatures (Defs.Creature, what portals may recruit).
const BASE := {
	"rooms": ["TREASURY", "LAIR", "BREAK_ROOM"],
	"spells": ["SUMMON_IMP"],
	"traps": [],
	"creatures": ["IMP", "HELLHOUND", "GOBLIN"],
}
const CATEGORIES: Array[String] = ["rooms", "spells", "traps", "creatures"]
## Heroes Heaven's random audits may bring (GameState.mission rules "heroes"; HeroAI asks
## Objectives.allows). A mission's grants "heroes" escalates the audits from the next mission on:
## the hero it introduced as a boss joins the regular audit teams.
const HERO_BASE: Array[String] = ["ANGEL", "PALADIN", "CHERUB"]
const LATE_FROM := 7

## Rank by missions completed: [missions, title, badge].
const RANKS: Array = [
	[0, "Intern Keeper", "rank_1"],
	[1, "Assistant to the Branch Manager", "rank_2"],
	[3, "Branch Manager", "rank_3"],
	[5, "Regional Director", "rank_4"],
	[7, "VP of Torment", "rank_5"],
	[8, "Chief Executive Overlord", "rank_6"],
]
const GRADES: Array[String] = ["A", "B", "C", "D", "F"]

static var _levels: Dictionary = {}


static func count() -> int:
	return MISSIONS.size()


static func path(n: int) -> String:
	return LEVEL_DIR + String(MISSIONS[n - 1]["file"])


## The parsed level of mission n (1-based), cached.
static func level(n: int) -> Dictionary:
	if not _levels.has(n):
		_levels[n] = LevelLoader.parse_file(path(n))
	return _levels[n]


static func title(n: int) -> String:
	return String(level(n)["mission"].get("title", "Mission %d" % n))


## Names (as written in the level files) of what mission n offers, per category.
static func offered_names(n: int) -> Dictionary:
	var out := {}
	for cat in CATEGORIES:
		out[cat] = (BASE[cat] as Array).duplicate()
	for i in range(1, n):
		var grants: Dictionary = level(i)["mission"].get("grants", {})
		for cat in CATEGORIES:
			for name: String in grants.get(cat, []):
				if not name in out[cat]:
					(out[cat] as Array).append(name)
	return out


## Defs ids of what mission n offers: {rooms: [Defs.Room], spells, traps, creatures}. Unknown
## names are skipped; kinds no mission mentions come in from LATE_FROM.
static func unlocks_for(n: int) -> Dictionary:
	var names := offered_names(n)
	var mentioned := offered_names(count() + 1)
	var out := {}
	for cat in CATEGORIES:
		var enum_dict: Dictionary = _enum(cat)
		var ids: Array = []
		for name: String in names[cat]:
			var id := int(enum_dict.get(name, -1))
			if id >= 0 and not id in ids:
				ids.append(id)
		if n >= LATE_FROM:
			for name: String in enum_dict:
				if name in ["NONE", "HEART"]:
					continue
				if not name in mentioned[cat] and not int(enum_dict[name]) in ids:
					ids.append(int(enum_dict[name]))
		ids.sort()
		out[cat] = ids
	out["heroes"] = heroes_for(n)
	return out


## Defs.Creature ids of the heroes mission n's random audits may bring.
static func heroes_for(n: int) -> Array:
	var names: Array = HERO_BASE.duplicate()
	for i in range(1, n):
		for name: String in level(i)["mission"].get("grants", {}).get("heroes", []):
			if not name in names:
				names.append(name)
	var ids: Array = []
	for name: String in names:
		var id := LevelLoader.creature_id(name)
		if id >= 0:
			ids.append(id)
	ids.sort()
	return ids


## Does a grants dictionary clear anything (rooms, spells, traps, creatures; heroes don't count)?
static func clears_anything(grants: Dictionary) -> bool:
	for cat in CATEGORIES:
		if not (grants.get(cat, []) as Array).is_empty():
			return true
	return false


## Heroes that join Heaven's audits after mission n (display names: "Inspector").
static func hero_titles(n: int) -> Array[String]:
	var out: Array[String] = []
	for name: String in level(n)["mission"].get("grants", {}).get("heroes", []):
		var id := LevelLoader.creature_id(name)
		if id >= 0:
			out.append(Defs.creature_title(id))
	return out


## What completing mission n hands out, as display names ("Training Room", "Rally Flag", ...).
static func grant_titles(n: int) -> Array[String]:
	var out: Array[String] = []
	var grants: Dictionary = level(n)["mission"].get("grants", {})
	for cat in CATEGORIES:
		for name: String in grants.get(cat, []):
			var id := int(_enum(cat).get(name, -1))
			if id < 0:
				continue
			match cat:
				"rooms":
					out.append(String(Defs.room_prop(id, "name")))
				"spells":
					out.append(String(Defs.spell_prop(id, "name")))
				"traps":
					out.append(String(Defs.trap_prop(id, "name")))
				"creatures":
					out.append(Defs.creature_title(id))
	return out


static func _enum(cat: String) -> Dictionary:
	match cat:
		"rooms":
			return Defs.Room
		"spells":
			return Defs.Spell
		"traps":
			return Defs.Trap
	return Defs.Creature


## Match settings (MatchConfig keys) that boot mission n.
static func boot(n: int) -> Dictionary:
	return {"mode": "single", "mission": n, "heroes": true}


# --- Ranks and grades ---------------------------------------------------------

static func rank_index(completed: int) -> int:
	var r := 0
	for i in RANKS.size():
		if completed >= int(RANKS[i][0]):
			r = i
	return r


static func rank_title(completed: int) -> String:
	return String(RANKS[rank_index(completed)][1])


static func grade_rank(g: String) -> int:
	var i := GRADES.find(g)
	return i if i >= 0 else GRADES.size()


# --- The saved career -----------------------------------------------------------

## {completed: {n: true}, grades: {n: "A"}, stars: {n: 3}, times: {n: ticks}, last: n}
static func load_career() -> Dictionary:
	var cfg := ConfigFile.new()
	var c := {"completed": {}, "grades": {}, "stars": {}, "times": {}, "last": 1}
	if cfg.load(save_path) != OK:
		return c
	for k: String in ["completed", "grades", "stars", "times"]:
		var d: Variant = cfg.get_value("career", k, {})
		if d is Dictionary:
			for key: Variant in d:
				c[k][int(key)] = d[key]
	c["last"] = int(cfg.get_value("career", "last", 1))
	return c


static func save_career(c: Dictionary) -> void:
	var cfg := ConfigFile.new()
	for k: String in ["completed", "grades", "stars", "times"]:
		cfg.set_value("career", k, c[k])
	cfg.set_value("career", "last", c.get("last", 1))
	cfg.set_value("career", "rank", rank_title(completed_count(c)))
	cfg.save(save_path)


static func reset_career() -> void:
	save_career({"completed": {}, "grades": {}, "stars": {}, "times": {}, "last": 1})


static func completed_count(c: Dictionary) -> int:
	return (c["completed"] as Dictionary).size()


static func total_stars(c: Dictionary) -> int:
	var n := 0
	for k: int in c["stars"]:
		n += int(c["stars"][k])
	return n


## Mission n can be played: the first one, or the one after a completed mission.
static func is_open(c: Dictionary, n: int) -> bool:
	return n == 1 or (c["completed"] as Dictionary).has(n - 1) or (c["completed"] as Dictionary).has(n)


## The first mission not completed yet (count() + 1 when the career is done).
static func next_mission(c: Dictionary) -> int:
	for n in range(1, count() + 1):
		if not (c["completed"] as Dictionary).has(n):
			return n
	return count() + 1


## Record a mission result (status: GameState.mission). Keeps the best grade, stars and time.
## Returns {new_rank: bool, first: bool (first completion)}.
static func record(c: Dictionary, n: int, status: Dictionary) -> Dictionary:
	var out := {"new_rank": false, "first": false}
	if String(status.get("result", "")) != "won":
		return out
	var before := rank_index(completed_count(c))
	out["first"] = not (c["completed"] as Dictionary).has(n)
	c["completed"][n] = true
	var g := String(status.get("grade", "D"))
	if not c["grades"].has(n) or grade_rank(g) < grade_rank(String(c["grades"][n])):
		c["grades"][n] = g
	c["stars"][n] = maxi(int(c["stars"].get(n, 0)), int(status.get("stars", 1)))
	var t := int(status.get("time", 0))
	if not c["times"].has(n) or t < int(c["times"][n]):
		c["times"][n] = t
	c["last"] = mini(n + 1, count())
	out["new_rank"] = rank_index(completed_count(c)) > before
	return out
