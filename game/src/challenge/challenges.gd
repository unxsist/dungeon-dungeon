class_name Challenges
extends RefCounted
## The Employee Assessment Centre: short hand-made challenges with bronze, silver and gold medals.
##
## Each challenge is a LevelLoader level in res://challenges/ (same format as the campaign's),
## played with the full unlock set like a skirmish. Its [mission] carries the medal rule:
##   medals = {"by": "time" | "boss" | "gold" | "lost", "gold": x, "silver": y}
## A win earns bronze; a result at least as good as "silver" / "gold" earns those ("time" and
## "lost": lower is better, measured in seconds / staff; "boss": the Boss's health in percent at the
## end; "gold": gold in the Treasury at the end). Challenge objectives and actions beyond the
## campaign's live in ChallengeObjectives. The best result per challenge is kept in
## user://challenges.cfg (medal, best value, tries); ChallengeRuntime runs one in a match.

const DIR := "res://challenges/"
const SAVE_PATH := "user://challenges.cfg"
## Where the records are saved (tests point it elsewhere).
static var save_path := SAVE_PATH

## In menu order: id, level file, icon (UiTheme.icon) and the idea it tests.
const LIST: Array[Dictionary] = [
	{"id": "strike_breaker", "file": "01_strike_breaker.level", "icon": "broke", "idea": "Payday"},
	{"id": "skeleton_crew", "file": "02_skeleton_crew.level", "icon": "imp", "idea": "Spells"},
	{"id": "lean_startup", "file": "03_lean_startup.level", "icon": "portal", "idea": "Hiring"},
	{"id": "red_tape", "file": "04_red_tape.level", "icon": "trap_red_tape", "idea": "Traps"},
	{"id": "quarterly_targets", "file": "05_quarterly_targets.level", "icon": "gold", "idea": "Mining"},
	{"id": "the_poacher", "file": "06_the_poacher.level", "icon": "staff", "idea": "Headhunting"},
	{"id": "hostile_takeover", "file": "07_hostile_takeover.level", "icon": "raid", "idea": "Raids"},
]
const MEDALS: Array[String] = ["none", "bronze", "silver", "gold"]
const MEDAL_NAMES: Array[String] = ["No medal", "Bronze", "Silver", "Gold"]

static var _levels: Dictionary = {}


static func count() -> int:
	return LIST.size()


static func ids() -> Array[String]:
	var out: Array[String] = []
	for c: Dictionary in LIST:
		out.append(String(c["id"]))
	return out


static func info(id: String) -> Dictionary:
	for c: Dictionary in LIST:
		if String(c["id"]) == id:
			return c
	return {}


static func index_of(id: String) -> int:
	for i in LIST.size():
		if String(LIST[i]["id"]) == id:
			return i
	return -1


## The challenge after id (wrapping around), for "Next challenge".
static func next_of(id: String) -> String:
	var i := index_of(id)
	return String(LIST[(i + 1) % LIST.size()]["id"]) if i >= 0 else String(LIST[0]["id"])


static func path(id: String) -> String:
	return DIR + String(info(id).get("file", ""))


## The parsed level of a challenge (cached; treat it as read-only).
static func level(id: String) -> Dictionary:
	if not _levels.has(id):
		_levels[id] = LevelLoader.parse_file(path(id))
	return _levels[id]


static func title(id: String) -> String:
	return String(level(id)["mission"].get("title", id.capitalize()))


## The boot dictionary that plays a challenge (MainMenu / ChallengeScreen -> main.gd).
static func boot(id: String) -> Dictionary:
	return {"mode": "challenge", "challenge": id}


## A challenge's level as a fresh GameState, its status (GameState.mission) marked with the
## challenge id. Everything is on offer; audits wait for Objectives to schedule them.
static func state(id: String) -> GameState:
	var lv := level(id).duplicate(true)
	var s := LevelLoader.build(lv)
	for e: String in lv["errors"]:
		push_warning("Challenge %s: %s" % [path(id), e])
	s.next_wave = -1
	s.mission = Objectives.initial_status(lv, 0, {})
	s.mission["challenge"] = id
	# QA: office drama and Head Office requests only when the challenge asks ([mission] drama = true,
	# requests = true); its AI keepers are plain unless it names a rival ([mission] rival = NAME).
	HeadOffice.setup(s, bool(lv["mission"].get("drama", false)), bool(lv["mission"].get("requests", false)))
	return s


## Problems with a challenge level (LevelLoader.validate; levels with no_portal = true may have no portal).
static func validate(id: String) -> Array[String]:
	var lv := level(id)
	var out: Array[String] = []
	var no_portal := bool(lv["mission"].get("no_portal", false))
	for e in LevelLoader.validate(lv, state(id)):
		if not (no_portal and e.ends_with("cannot reach a portal")):
			out.append(e)
	if not lv["mission"].has("medals"):
		out.append("no medals rule")
	if (lv["objectives"]["primary"] as Array).is_empty():
		out.append("no primary objective")
	return out


# --- Medals -------------------------------------------------------------------------------

static func rule(id: String) -> Dictionary:
	var m: Variant = level(id)["mission"].get("medals", {})
	return m if m is Dictionary else {}


static func lower_is_better(by: String) -> bool:
	return by == "time" or by == "lost"


## The medal (0 none .. 3 gold) for a finished challenge: won or not, and the measured value.
static func medal_for(id: String, won: bool, value: int) -> int:
	if not won:
		return 0
	var r := rule(id)
	var by := String(r.get("by", "time"))
	var medal := 1
	for k: Array in [["silver", 2], ["gold", 3]]:
		if not r.has(k[0]):
			continue
		var bar := int(r[k[0]])
		if (value <= bar) if lower_is_better(by) else (value >= bar):
			medal = k[1]
	return medal


## The measured value of a finished challenge, from the client's mirror of the match.
static func measure(id: String, st: GameState, f: int) -> int:
	var by := String(rule(id).get("by", "time"))
	var fac := st.factions[f] if f >= 0 and f < st.factions.size() else null
	match by:
		"boss":
			return 100 * fac.heart_hp / Defs.HEART_HP if fac else 0
		"gold":
			return fac.gold if fac else 0
		"lost":
			return int(st.mission.get("lost", 0))
	var t := int(st.mission.get("time", st.tick))
	return t / Defs.TICK_RATE


## A value as the medal rule reads it: "2:35", "84%", "1,200 gold", "2 staff".
static func value_text(id: String, value: int) -> String:
	match String(rule(id).get("by", "time")):
		"boss":
			return "%d%%" % value
		"gold":
			return "%s gold" % UiTheme.num(value)
		"lost":
			return "%d staff lost" % value
	return "%d:%02d" % [value / 60, value % 60]


## What a medal asks for: "Win", "Win in 2:00 or less", "Win with the Boss at 90% or more".
static func target_text(id: String, medal: int) -> String:
	if medal <= 1:
		return "Win"
	var r := rule(id)
	var key := "gold" if medal == 3 else "silver"
	if not r.has(key):
		return "Win"
	var v := int(r[key])
	match String(r.get("by", "time")):
		"boss":
			return "Win with the Boss at %d%% or more" % v
		"gold":
			return "Win with %s gold or more in the bank" % UiTheme.num(v)
		"lost":
			return "Win losing %d staff or fewer" % v
	return "Win in %d:%02d or less" % [v / 60, v % 60]


# --- Records (user://challenges.cfg) --------------------------------------------------------

## id -> {"medal": 0-3, "best": value (-1: none yet), "tries": n, "wins": n}
static func load_records() -> Dictionary:
	var out := {}
	var cfg := ConfigFile.new()
	if cfg.load(save_path) != OK:
		return out
	for id: String in cfg.get_sections():
		out[id] = {"medal": int(cfg.get_value(id, "medal", 0)), "best": int(cfg.get_value(id, "best", -1)),
			"tries": int(cfg.get_value(id, "tries", 0)), "wins": int(cfg.get_value(id, "wins", 0))}
	return out


static func record_of(records: Dictionary, id: String) -> Dictionary:
	return records.get(id, {"medal": 0, "best": -1, "tries": 0, "wins": 0})


## Count a finished try. Returns {"medal", "value", "prev_medal", "prev_best", "new_medal" (a better
## medal than before), "new_best" (a better value than before)}. save: false for screenshots.
static func record(id: String, won: bool, value: int, save := true) -> Dictionary:
	var records := load_records()
	var r := record_of(records, id)
	var medal := medal_for(id, won, value)
	var by := String(rule(id).get("by", "time"))
	var better := won and (int(r["best"]) < 0 or ((value < int(r["best"])) if lower_is_better(by) else (value > int(r["best"]))))
	var out := {"medal": medal, "value": value, "prev_medal": int(r["medal"]), "prev_best": int(r["best"]),
		"new_medal": medal > int(r["medal"]), "new_best": better}
	r["tries"] = int(r["tries"]) + 1
	if won:
		r["wins"] = int(r["wins"]) + 1
	r["medal"] = maxi(int(r["medal"]), medal)
	if better:
		r["best"] = value
	records[id] = r
	if save:
		save_records(records)
	return out


static func save_records(records: Dictionary) -> void:
	var cfg := ConfigFile.new()
	for id: String in records:
		for k: String in records[id]:
			cfg.set_value(id, k, records[id][k])
	cfg.save(save_path)


## Medals won so far: [bronze or better, silver or better, gold].
static func tally(records: Dictionary) -> Array[int]:
	var out: Array[int] = [0, 0, 0]
	for id in ids():
		var m := int(record_of(records, id)["medal"])
		for k in 3:
			if m >= k + 1:
				out[k] += 1
	return out
