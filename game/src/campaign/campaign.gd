class_name Campaign
extends RefCounted
## "The Corporate Ladder": the career campaign. Static data and the saved career.
##
## Twelve missions (level files in res://campaign/), played in order, one basement level of
## Hell, Inc.'s HQ each (`theme`): in Hell, promotion means going down. Every mission introduces one to three new things in its [mission] `new` key
## (rooms, creatures, spells, traps, the heroes Heaven sends, and mechanics: see MECHANICS), so
## what a mission offers is BASE plus everything introduced up to and including it. The briefing
## names what is new ("New this posting"), the HUD badges the new buttons (MissionIntro), and the
## debrief shows what the next posting brings. Kinds no mission mentions (added by later branches)
## are on offer from mission LATE_FROM on. The career (missions done, best grades, stars, which
## missions' introductions were seen) lives in user://campaign.cfg; the rank comes from the
## missions completed. Careers from the eight-mission ladder are carried over (migrate()).

const SAVE_PATH := "user://campaign.cfg"
## Where the career is saved (tests point it elsewhere).
static var save_path := SAVE_PATH
const LEVEL_DIR := "res://campaign/"
## Career file version: 1 = the eight-mission ladder (no version key), 2 = twelve levels.
const CAREER_VERSION := 2

## Mission files, in order: the HQ level's theme (one of THEMES, the career map dresses a level
## per theme), the vignette (assets/ui/campaign/<art>.jpg).
const MISSIONS: Array[Dictionary] = [
	{"file": "01_first_day.level", "theme": "limbo", "art": "m1"},
	{"file": "02_rise_and_grind.level", "theme": "sloth", "art": "m9"},
	{"file": "03_health_inspection.level", "theme": "gluttony", "art": "m5"},
	{"file": "04_office_romance.level", "theme": "lust", "art": "m10"},
	{"file": "05_compliance_week.level", "theme": "heresy", "art": "m3"},
	{"file": "06_hostile_work_environment.level", "theme": "envy", "art": "m2"},
	{"file": "07_the_headhunter.level", "theme": "wrath", "art": "m4"},
	{"file": "08_the_lava_quarter.level", "theme": "lava", "art": "m6"},
	{"file": "09_mergers_and_acquisitions.level", "theme": "greed", "art": "m7"},
	{"file": "10_employee_of_the_month.level", "theme": "pride", "art": "m11"},
	{"file": "11_creative_accounting.level", "theme": "fraud", "art": "m12"},
	{"file": "12_regional_manager.level", "theme": "furnace", "art": "m8"},
]
## The HQ levels, B1 down to B12 (the shared contract with the career map, TowerView).
const THEMES: Array[String] = ["limbo", "sloth", "gluttony", "lust", "heresy", "envy", "wrath", "lava",
	"greed", "pride", "fraud", "furnace"]

## On offer before any mission introduces anything: imps and summoning them. Categories: rooms
## (Defs.Room), spells (Defs.Spell), traps (Defs.Trap), creatures (Defs.Creature, what portals
## may recruit).
const BASE := {
	"rooms": [],
	"spells": ["SUMMON_IMP"],
	"traps": [],
	"creatures": ["IMP"],
}
const CATEGORIES: Array[String] = ["rooms", "spells", "traps", "creatures"]
## Heroes Heaven's random audits may bring before any mission introduces one (GameState.mission
## rules "heroes"; HeroAI asks Objectives.allows). A mission's `new.heroes` adds them from that
## mission on.
const HERO_BASE: Array[String] = []
const LATE_FROM := 10

## Mechanics a mission can introduce (`new.mechanics`): display name, icon (UiTheme.icon) and
## the line the briefing shows under it.
const MECHANICS := {
	"dig": {"name": "Digging for gold", "icon": "dig", "blurb": "Mark rock and gold; imps dig, claim and haul."},
	"portal": {"name": "The portal", "icon": "portal", "blurb": "Claim it, and staff apply for the rooms you have."},
	"payday": {"name": "Payday", "icon": "gold", "blurb": "Every 4 minutes. Unpaid staff sulk, then strike."},
	"slap": {"name": "Slapping", "icon": "hand", "blurb": "Right-click a slacker: faster for a while, a little sadder."},
	"assign": {"name": "Assigning staff", "icon": "grab_fighters", "blurb": "Pick staff up and drop them on a room to put them to work there."},
	"audits": {"name": "Audits", "icon": "audit", "blurb": "Heaven's auditors come through the Pearly Gate for your Boss."},
	"research": {"name": "Research", "icon": "research", "blurb": "Succubi study in the Library; research clears spells."},
	"crafting": {"name": "Crafting", "icon": "craft", "blurb": "Trolls build traps and doors in the Workshop; imps install them."},
	"rivals": {"name": "Rival branches", "icon": "raid", "blurb": "Another keeper. Plant the Rally Flag near their Boss to close them."},
	"headhunting": {"name": "Headhunting", "icon": "staff", "blurb": "Knocked-out rivals carried to a free bed join you."},
	"fog": {"name": "Fog of war", "icon": "poi_unknown", "blurb": "Uncharted rock: dig and scout to see what is there."},
	"poi": {"name": "Points of interest", "icon": "poi_gem", "blurb": "Gem seams never run out, vents pay souls, crates hold surprises."},
	"events": {"name": "Corporate events", "icon": "ev_office_party", "blurb": "Head Office's whims: parties, drills, crashes."},
	"ruins": {"name": "Abandoned offices", "icon": "poi_ruin", "blurb": "Claim a dead branch's rooms, and wake its old staff."},
	"heat": {"name": "Server heat", "icon": "warning", "blurb": "Racks run hot. IT Support keeps them cool; imps put fires out."},
	# DRAMA: Head Office requests (HeadOffice).
	"requests": {"name": "Head Office requests", "icon": "drama_request", "blurb": "Now and then Head Office asks for something. Accept: a reward if you deliver, a penalty if not."},
}

## Rank by missions completed: [missions, title, badge].
const RANKS: Array = [
	[0, "Intern Keeper", "rank_1"],
	[1, "Assistant to the Branch Manager", "rank_2"],
	[3, "Branch Manager", "rank_3"],
	[6, "Regional Director", "rank_4"],
	[9, "VP of Torment", "rank_5"],
	[12, "Chief Executive Overlord", "rank_6"],
]
const GRADES: Array[String] = ["A", "B", "C", "D", "F"]
## The eight-mission ladder's missions on the twelve levels (old number -> new number).
const OLD_TO_NEW := {1: 1, 2: 6, 3: 5, 4: 7, 5: 3, 6: 8, 7: 9, 8: 12}

static var _levels: Dictionary = {}


static func count() -> int:
	return MISSIONS.size()


static func path(n: int) -> String:
	return LEVEL_DIR + String(MISSIONS[n - 1]["file"])


static func theme(n: int) -> String:
	return String(MISSIONS[n - 1].get("theme", "")) if n >= 1 and n <= count() else ""


## The parsed level of mission n (1-based), cached. Its mission's "grants" (what completing it
## clears you for: the next mission's `new`) is filled in here for screens that show rewards.
static func level(n: int) -> Dictionary:
	if not _levels.has(n):
		var lv := LevelLoader.parse_file(path(n))
		_levels[n] = lv
		lv["mission"]["grants"] = grants_of(n)
	return _levels[n]


## The mission whose level has this id ("compliance_week"), or 0. Saves made before the ladder was
## restructured carry the old number; the id finds the mission's new level.
static func number_of(id: String) -> int:
	for n in range(1, count() + 1):
		if String(level(n)["mission"].get("id", "")) == id:
			return n
	return 0


static func title(n: int) -> String:
	return String(level(n)["mission"].get("title", "Mission %d" % n))


## What mission n introduces, by category (names as in the level file): rooms, spells, traps,
## creatures, heroes and (with mechanics) mechanics.
static func introduced(n: int, mechanics := true) -> Dictionary:
	var out := {}
	if n < 1 or n > count():
		return out
	var new: Dictionary = level(n)["mission"].get("new", {})
	var cats: Array[String] = CATEGORIES.duplicate()
	cats.append("heroes")
	if mechanics:
		cats.append("mechanics")
	for cat in cats:
		var names: Array = new.get(cat, [])
		if not names.is_empty():
			out[cat] = names.duplicate()
	return out


## What completing mission n clears you for (the next mission's rooms, spells, traps, creatures
## and heroes).
static func grants_of(n: int) -> Dictionary:
	return introduced(n + 1, false) if n < count() else {}


## Names (as written in the level files) of what mission n offers, per category.
static func offered_names(n: int) -> Dictionary:
	var out := {}
	for cat in CATEGORIES:
		out[cat] = (BASE[cat] as Array).duplicate()
	for i in range(1, mini(n, count()) + 1):
		var new := introduced(i, false)
		for cat in CATEGORIES:
			for name: String in new.get(cat, []):
				if not name in out[cat]:
					(out[cat] as Array).append(name)
	return out


## Defs ids of what mission n offers: {rooms: [Defs.Room], spells, traps, creatures, heroes}.
## Unknown names are skipped; kinds no mission mentions come in from LATE_FROM.
static func unlocks_for(n: int) -> Dictionary:
	var names := offered_names(n)
	var mentioned := offered_names(count())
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
				if cat == "creatures" and Defs.is_hero(int(enum_dict[name])):
					continue
				if not name in mentioned[cat] and not int(enum_dict[name]) in ids:
					ids.append(int(enum_dict[name]))
		ids.sort()
		out[cat] = ids
	out["heroes"] = heroes_for(n)
	return out


## Defs.Creature ids of the heroes mission n's audits may bring (introduced up to mission n).
static func heroes_for(n: int) -> Array:
	var names: Array = HERO_BASE.duplicate()
	for i in range(1, mini(n, count()) + 1):
		for name: String in introduced(i, false).get("heroes", []):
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


## Heroes Heaven first sends in mission n (display names: "Inspector").
static func hero_titles(n: int) -> Array[String]:
	var out: Array[String] = []
	for name: String in introduced(n, false).get("heroes", []):
		var id := LevelLoader.creature_id(name)
		if id >= 0:
			out.append(Defs.creature_title(id))
	return out


## What completing mission n clears you for, as display names ("Training Room", "Rally Flag", ...).
static func grant_titles(n: int) -> Array[String]:
	var out: Array[String] = []
	for item: Dictionary in new_items(n + 1):
		if item["cat"] in CATEGORIES:
			out.append(String(item["name"]))
	return out


## Everything mission n introduces, in the order the briefing shows it: [{cat, id (the level
## file's name), name (display), icon (Texture2D or null), blurb}]. cat is a CATEGORIES entry,
## "heroes" or "mechanics".
static func new_items(n: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var new := introduced(n)
	for cat: String in ["mechanics", "rooms", "creatures", "spells", "traps", "heroes"]:
		for name: String in new.get(cat, []):
			var item := {"cat": cat, "id": name, "name": display_name(cat, name), "icon": null, "blurb": ""}
			if cat == "mechanics":
				var m: Dictionary = MECHANICS.get(name, {})
				item["icon"] = UiTheme.icon(String(m.get("icon", ""))) if m.has("icon") else null
				item["blurb"] = String(m.get("blurb", ""))
			else:
				item["icon"] = CampaignArt.grant_icon("creatures" if cat == "heroes" else cat, name)
			if item["name"] != "":
				out.append(item)
	return out


## Display names of what mission n introduces ("Library", "Succubus from HR", "Research").
static func new_titles(n: int) -> Array[String]:
	var out: Array[String] = []
	for item in new_items(n):
		out.append(String(item["name"]))
	return out


## Display name of a level-file name in a category ("" when this build doesn't know it).
static func display_name(cat: String, name: String) -> String:
	if cat == "mechanics":
		return String(MECHANICS.get(name, {}).get("name", ""))
	var id := int(_enum("creatures" if cat == "heroes" else cat).get(name, -1))
	if id < 0:
		return ""
	match cat:
		"rooms":
			return String(Defs.room_prop(id, "name"))
		"spells":
			return String(Defs.spell_prop(id, "name"))
		"traps":
			return String(Defs.trap_prop(id, "name"))
	return Defs.creature_title(id)


## DRAMA: is a mechanic introduced by mission n or one before it?
static func mechanic_from(n: int, mechanic: String) -> bool:
	for i in range(1, mini(n, count()) + 1):
		if mechanic in introduced(i).get("mechanics", []):
			return true
	return false


## Defs id of a level-file name (-1 when unknown or a mechanic).
static func id_of(cat: String, name: String) -> int:
	if cat == "mechanics":
		return -1
	return int(_enum("creatures" if cat == "heroes" else cat).get(name, -1))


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

const _KEYS: Array[String] = ["completed", "grades", "stars", "times", "seen"]


## {completed: {n: true}, grades: {n: "A"}, stars: {n: 3}, times: {n: ticks}, seen: {n: true}
## (mission n's introductions were shown), last: n, note: "" (a one-off message, see migrate)}
static func load_career() -> Dictionary:
	var cfg := ConfigFile.new()
	var c := _empty()
	if cfg.load(save_path) != OK:
		return c
	for k: String in _KEYS:
		var d: Variant = cfg.get_value("career", k, {})
		if d is Dictionary:
			for key: Variant in d:
				c[k][int(key)] = d[key]
	c["last"] = int(cfg.get_value("career", "last", 1))
	c["note"] = String(cfg.get_value("career", "note", ""))
	if int(cfg.get_value("career", "version", 1)) < CAREER_VERSION:
		migrate(c)
		save_career(c)
	return c


static func _empty() -> Dictionary:
	return {"completed": {}, "grades": {}, "stars": {}, "times": {}, "seen": {}, "last": 1, "note": ""}


static func save_career(c: Dictionary) -> void:
	var cfg := ConfigFile.new()
	for k: String in _KEYS:
		cfg.set_value("career", k, c.get(k, {}))
	cfg.set_value("career", "last", c.get("last", 1))
	cfg.set_value("career", "rank", rank_title(completed_count(c)))
	cfg.set_value("career", "version", CAREER_VERSION)
	if String(c.get("note", "")) != "":
		cfg.set_value("career", "note", c["note"])
	cfg.save(save_path)


## An eight-mission career on the twelve levels: K missions done in a row on the old ladder count as
## the same share of the new one (levels 1 to K * 12 / 8), and the old missions keep their grades,
## stars and times on their new levels (OLD_TO_NEW) when those are among them. A one-off note says so.
static func migrate(c: Dictionary) -> void:
	var old: Dictionary = c.duplicate(true)
	var done: Dictionary = old["completed"]
	var fresh := _empty()
	var k := 0
	while done.has(k + 1):
		k += 1
	var top := mini(count(), k * count() / 8)
	for n in range(1, top + 1):
		fresh["completed"][n] = true
		fresh["seen"][n] = true
	for m: int in OLD_TO_NEW:
		var n := int(OLD_TO_NEW[m])
		if n > top or not done.has(m):
			continue
		for key: String in ["grades", "stars", "times"]:
			if (old[key] as Dictionary).has(m):
				fresh[key][n] = old[key][m]
	for key: String in _KEYS:
		c[key] = fresh[key]
	c["last"] = mini(top + 1, count())
	if done.is_empty():
		c["note"] = ""
	elif top > 0:
		c["note"] = ("Head Office has restructured the Corporate Ladder: it now goes down twelve levels, one new thing at a time. " +
			"Your record was transferred: levels B1 to B%d are on file, and your next posting is level B%d.") % [top, mini(top + 1, count())]
	else:
		c["note"] = "Head Office has restructured the Corporate Ladder: it now goes down twelve levels, one new thing at a time. Your record starts on level B1."


## The career's one-off message (after a migration), cleared once read.
static func take_note(c: Dictionary) -> String:
	var note := String(c.get("note", ""))
	if note != "":
		c["note"] = ""
		var cfg := ConfigFile.new()
		if cfg.load(save_path) == OK:
			cfg.set_value("career", "note", null)
			cfg.save(save_path)
	return note


static func reset_career() -> void:
	save_career(_empty())


## Mission n's introductions have been shown (badges and pointers only the first time).
static func mark_seen(n: int) -> void:
	var c := load_career()
	if not (c["seen"] as Dictionary).has(n):
		c["seen"][n] = true
		save_career(c)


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
