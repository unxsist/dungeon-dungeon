class_name Narrator
extends Node
## Head Office: the narrator who reads out what matters ("The Boss is under attack!").
##
## Lines are ElevenLabs voice takes in res://assets/audio/voice/<key>_<n>.ogg (generated), with their texts in voice/lines.json for the subtitles. Keys come
## from Client.announce (the `say` key of a sim notice), the tutorial (tut_*) and "welcome" when a
## match starts. One line at a time on the Voice bus, which ducks Music and Ambience. Each key has
## a cooldown; a queued line goes stale after a few seconds (unless it keeps), and urgent keys
## jump the queue. Every spoken line fires `spoke` (Subtitles shows it), also when the Voice bus is
## muted or a key has a text but no takes, so the player always sees what Head Office said.

## A line starts (text: what is said, seconds: how long it lasts).
signal spoke(key: String, text: String, seconds: float)
## The current line ended (or was cut short).
signal finished

const VOICE_DIR := "res://assets/audio/voice/"
const TEXTS := "res://assets/audio/voice/lines.json"
## key: [cooldown seconds, priority (higher speaks first, 3+ cuts in), keeps (never goes stale)]
const LINES := {
	"welcome": [999.0, 1, true],
	"defeat": [999.0, 4], "victory": [999.0, 4], "keeper_defeated": [20.0, 3],
	# (POLISH: the alarms that repeat in a long fight say so at most about once a minute.)
	"heart": [50.0, 3], "boss_awake": [60.0, 3], "raided": [60.0, 3], "intruders": [75.0, 3],
	"wave": [20.0, 3], "wave_warning": [20.0, 2], "wave_cleared": [20.0, 2], "fight": [45.0, 2],
	"payday_paid": [20.0, 1], "payday_unpaid": [20.0, 2],
	"strike": [60.0, 2], "quit": [45.0, 2], "killed": [30.0, 2], "down": [30.0, 2],
	"rescued": [45.0, 1], "headhunted": [30.0, 2], "poached": [30.0, 2], "rally": [20.0, 1],
	"spell_unlocked": [10.0, 1], "crafted": [90.0, 0], "alarm": [30.0, 2], "trap_broken": [40.0, 1],
	"meeting": [30.0, 1], "hero_defeated": [60.0, 0], "joined": [75.0, 0], "complain": [120.0, 0],
	"no_gold": [12.0, 1], "no_souls": [12.0, 1], "no_bed": [90.0, 1], "no_food": [90.0, 1],
	"no_lair": [120.0, 1], "no_rooms": [120.0, 1], "lair_full": [90.0, 1], "breakroom_full": [90.0, 1],
	"treasury_full": [90.0, 1], "hand_full": [15.0, 0], "cooldown": [15.0, 0],
	# Orientation Day (Tutorial): every step's briefing, in order, plus a pat on the back.
	"tut_welcome": [0.0, 2, true], "tut_dig": [0.0, 2, true], "tut_haul": [0.0, 2, true],
	"tut_treasury": [0.0, 2, true], "tut_rooms": [0.0, 2, true], "tut_portal": [0.0, 2, true],
	"tut_payday": [0.0, 2, true], "tut_library": [0.0, 2, true], "tut_spell": [0.0, 2, true],
	"tut_hand": [0.0, 2, true], "tut_workshop": [0.0, 2, true], "tut_audit": [0.0, 2, true],
	"tut_rescue": [0.0, 2, true], "tut_takeover": [0.0, 2, true], "tut_done": [0.0, 4, true],
	"tut_good": [4.0, 2],
	# STAFF part: new employees and heroes.
	"regional": [30.0, 3], "training": [40.0, 2], "condemned": [60.0, 1], "sued": [90.0, 2],
	"lawsuit": [120.0, 0], "temp_crumble": [90.0, 0],
	# Campaign ("The Corporate Ladder", src/campaign/): briefings, debriefs and mid-mission lines,
	# keyed by the mission's HQ floor (Campaign.MISSIONS theme); cmp_new_* introduce what a mission brings.
	"cmp_limbo_won": [0.0, 4, true], "cmp_limbo_vault": [0.0, 2, true], "cmp_gluttony_gravy": [0.0, 2, true],
	"cmp_gluttony_inspector": [0.0, 3, true], "cmp_heresy_won": [0.0, 4, true], "cmp_envy_awake": [0.0, 3, true],
	"cmp_envy_half": [0.0, 2, true], "cmp_wrath_first": [0.0, 2, true], "cmp_lava_brief": [0.0, 2, true],
	"cmp_lava_won": [0.0, 4, true], "cmp_lava_lost": [0.0, 4, true], "cmp_lava_bridges": [0.0, 2, true],
	"cmp_lava_eruption": [0.0, 3, true], "cmp_greed_brief": [0.0, 2, true], "cmp_greed_won": [0.0, 4, true],
	"cmp_greed_crash": [0.0, 3, true],
	# HEAT part: mission 12, The Burn Rate (the furnace level; was cmp_frozen_*).
	"cmp_furnace_brief": [0.0, 2, true], "cmp_furnace_won": [0.0, 4, true], "cmp_furnace_arrives": [0.0, 3, true],
	"cmp_furnace_gone": [0.0, 3, true], "cmp_furnace_drill": [0.0, 3, true],
	"cmp_new_inspector": [0.0, 3, true], "cmp_limbo_brief": [0.0, 2, true], "cmp_sloth_brief": [0.0, 2, true],
	"cmp_sloth_won": [0.0, 4, true], "cmp_sloth_lottery": [0.0, 2, true], "cmp_gluttony_brief": [0.0, 2, true],
	"cmp_gluttony_won": [0.0, 4, true], "cmp_gluttony_two": [0.0, 2, true], "cmp_lust_brief": [0.0, 2, true],
	"cmp_lust_won": [0.0, 4, true], "cmp_lust_letters": [0.0, 2, true], "cmp_heresy_brief": [0.0, 2, true],
	"cmp_envy_brief": [0.0, 2, true], "cmp_envy_won": [0.0, 4, true], "cmp_wrath_brief": [0.0, 2, true],
	"cmp_wrath_won": [0.0, 4, true], "cmp_wrath_union": [0.0, 3, true], "cmp_pride_brief": [0.0, 2, true],
	"cmp_pride_won": [0.0, 4, true], "cmp_pride_last": [0.0, 2, true], "cmp_fraud_brief": [0.0, 2, true],
	"cmp_fraud_won": [0.0, 4, true], "cmp_fraud_first": [0.0, 2, true], "cmp_new_dig": [0.0, 2, true],
	"cmp_new_treasury": [0.0, 2, true], "cmp_new_portal": [0.0, 2, true], "cmp_new_summon": [0.0, 2, true],
	"cmp_new_slap": [0.0, 2, true], "cmp_new_breakroom": [0.0, 2, true], "cmp_new_payday": [0.0, 2, true],
	"cmp_new_training": [0.0, 2, true], "cmp_new_audit": [0.0, 2, true], "cmp_new_library": [0.0, 2, true],
	"cmp_new_research": [0.0, 2, true], "cmp_new_overtime": [0.0, 2, true], "cmp_new_workshop": [0.0, 2, true],
	"cmp_new_traps": [0.0, 2, true], "cmp_new_angel": [0.0, 2, true], "cmp_new_paladin": [0.0, 2, true],
	"cmp_new_rival": [0.0, 2, true], "cmp_new_rally": [0.0, 2, true], "cmp_new_review": [0.0, 2, true],
	"cmp_new_headhunt": [0.0, 2, true], "cmp_new_sickday": [0.0, 2, true], "cmp_new_fog": [0.0, 2, true],
	"cmp_new_poi": [0.0, 2, true], "cmp_new_recycling": [0.0, 2, true], "cmp_new_ruins": [0.0, 2, true],
	"cmp_new_coffee": [0.0, 2, true], "cmp_new_conference": [0.0, 2, true], "cmp_new_doors": [0.0, 2, true],
	"cmp_new_hr": [0.0, 2, true], "cmp_new_server": [0.0, 2, true], "cmp_new_regional": [0.0, 3, true],
	"cmp_won": [0.0, 4, true], "cmp_lost": [0.0, 4, true], "cmp_promoted": [0.0, 4, true],
	"no_unlock": [15.0, 0],
	# Save and load (MENUS): a manual save, and the line instead of the welcome after loading.
	"game_saved": [30.0, 1], "game_loaded": [999.0, 1, true],
	# --- Explore: discoveries, crates, neutrals and corporate events (Explore, CorpEvents) ---
	"found_gem": [20.0, 2], "found_vent": [20.0, 2], "found_crate": [20.0, 1], "found_ruin": [20.0, 2],
	"found_ruin_hostile": [20.0, 2], "found_outpost": [20.0, 2],
	"crate_gold": [5.0, 2], "crate_souls": [5.0, 2], "crate_imp": [5.0, 2], "crate_blueprint": [5.0, 2],
	"crate_research": [5.0, 2], "crate_mimic": [5.0, 3], "outpost_looted": [10.0, 2],
	"vent_claimed": [30.0, 1], "ruin_claimed": [30.0, 1], "walk_in": [30.0, 2], "rehired": [30.0, 2],
	"outpost_awake": [30.0, 3], "ruin_awake": [30.0, 2],
	"corp_fire_drill": [10.0, 3, true], "corp_office_party": [10.0, 3, true], "corp_black_friday": [10.0, 3, true],
	"corp_casual_friday": [10.0, 3, true], "corp_power_cut": [10.0, 3, true], "corp_team_retreat": [10.0, 3, true],
	"corp_hellhound_day": [10.0, 3, true], "corp_inspection": [10.0, 3, true], "corp_quarter_end": [10.0, 3, true],
	# Rooms part.
	"hr_hero": [60.0, 1], "hr_processed": [60.0, 1], "temp_hired": [45.0, 1],
	"server_fire": [45.0, 2], "server_meltdown": [45.0, 2],
	# REPLAY: challenges (the start and the medal).
	"chl_intro": [999.0, 1, true], "chl_gold": [0.0, 4, true], "chl_silver": [0.0, 4, true], "chl_bronze": [0.0, 4, true],
	"chl_failed": [0.0, 4, true],
	# DRAMA: Head Office requests are big moments (offered, met, failed); office drama is flavour.
	"ho_request": [30.0, 3, true], "ho_won": [20.0, 3], "ho_failed": [20.0, 3],
	"drama_letter": [120.0, 1], "drama_eotm": [200.0, 0], "drama_burnout": [240.0, 0], "drama_fire": [120.0, 1],
	"drama_fired": [90.0, 0],
}
# --- POLISH: the narrator diet ------------------------------------------------------------------
## Head Office speaks at big moments and keeps the jokes rare enough to land. Every key has a
## tier: BIG lines always speak (by priority); FLAVOUR lines (the jokes on notable but harmless
## events) are rationed; ROUTINE lines never speak, their memo says it all. Keys not listed in
## TIERS: tut_*, cmp_* and rival_* and priority 3+ are BIG, the rest FLAVOUR.
enum Tier { BIG, FLAVOUR, ROUTINE }
const TIERS := {
	"welcome": Tier.BIG, "game_loaded": Tier.BIG, "defeat": Tier.BIG, "victory": Tier.BIG,
	"keeper_defeated": Tier.BIG, "heart": Tier.BIG, "boss_awake": Tier.BIG, "raided": Tier.BIG,
	"intruders": Tier.BIG, "wave": Tier.BIG, "wave_warning": Tier.BIG, "wave_cleared": Tier.BIG,
	"regional": Tier.BIG, "outpost_awake": Tier.BIG,
	# Corporate events: announcements with a countdown ("in ten seconds"), they can't wait.
	"corp_fire_drill": Tier.BIG, "corp_office_party": Tier.BIG, "corp_black_friday": Tier.BIG,
	"corp_casual_friday": Tier.BIG, "corp_power_cut": Tier.BIG, "corp_team_retreat": Tier.BIG,
	"corp_hellhound_day": Tier.BIG, "corp_inspection": Tier.BIG, "corp_quarter_end": Tier.BIG,
	"payday_paid": Tier.FLAVOUR, "payday_unpaid": Tier.FLAVOUR, "strike": Tier.FLAVOUR, "quit": Tier.FLAVOUR,
	"killed": Tier.FLAVOUR, "down": Tier.FLAVOUR, "fight": Tier.FLAVOUR, "rescued": Tier.FLAVOUR,
	"headhunted": Tier.FLAVOUR, "poached": Tier.FLAVOUR, "hero_defeated": Tier.FLAVOUR, "trap_broken": Tier.FLAVOUR,
	"training": Tier.FLAVOUR, "condemned": Tier.FLAVOUR, "sued": Tier.FLAVOUR, "lawsuit": Tier.FLAVOUR,
	"temp_crumble": Tier.FLAVOUR, "game_saved": Tier.FLAVOUR, "found_gem": Tier.FLAVOUR, "found_vent": Tier.FLAVOUR,
	"found_crate": Tier.FLAVOUR, "found_ruin": Tier.FLAVOUR, "found_ruin_hostile": Tier.FLAVOUR,
	"found_outpost": Tier.FLAVOUR, "crate_gold": Tier.FLAVOUR, "crate_souls": Tier.FLAVOUR, "crate_imp": Tier.FLAVOUR,
	"crate_blueprint": Tier.FLAVOUR, "crate_research": Tier.FLAVOUR, "crate_mimic": Tier.FLAVOUR,
	"outpost_looted": Tier.FLAVOUR, "ruin_claimed": Tier.FLAVOUR, "walk_in": Tier.FLAVOUR, "rehired": Tier.FLAVOUR,
	"ruin_awake": Tier.FLAVOUR, "hr_hero": Tier.FLAVOUR, "hr_processed": Tier.FLAVOUR, "temp_hired": Tier.FLAVOUR,
	"server_fire": Tier.FLAVOUR, "server_meltdown": Tier.FLAVOUR,
	"no_gold": Tier.ROUTINE, "no_souls": Tier.ROUTINE, "no_bed": Tier.ROUTINE, "no_food": Tier.ROUTINE,
	"no_lair": Tier.ROUTINE, "no_rooms": Tier.ROUTINE, "lair_full": Tier.ROUTINE, "breakroom_full": Tier.ROUTINE,
	"treasury_full": Tier.ROUTINE, "hand_full": Tier.ROUTINE, "cooldown": Tier.ROUTINE, "no_unlock": Tier.ROUTINE,
	"joined": Tier.ROUTINE, "complain": Tier.ROUTINE, "spell_unlocked": Tier.ROUTINE, "crafted": Tier.ROUTINE,
	"alarm": Tier.ROUTINE, "meeting": Tier.ROUTINE, "rally": Tier.ROUTINE, "vent_claimed": Tier.ROUTINE,
}
## A flavour line waits this long after the last one (a joke heard for the first time this
## match only FIRST_EVERY), never comes within QUIET_AFTER seconds of the end of any other line,
## and may wait FLAVOUR_WAIT seconds in the queue for its turn when it is a first.
const FLAVOUR_EVERY := 100.0
const FIRST_EVERY := 40.0
const QUIET_AFTER := 20.0
const FLAVOUR_WAIT := 25.0
## Settings > Audio "Head Office chatter": every line (the old chatty narrator), big moments
## and jokes (default), or essentials only (BIG lines). Saved in user://narrator.cfg.
enum Chatter { ALL, JOKES, ESSENTIALS }
const CHATTER_TITLES := [[Chatter.ALL, "All of it"], [Chatter.JOKES, "Big moments + jokes"],
	[Chatter.ESSENTIALS, "Essentials only"]]
static var chatter := Chatter.JOKES
static var CHATTER_PATH := "user://test_narrator.cfg" if GameSettings.under_test() else "user://narrator.cfg"
static var _chatter_loaded := false

const STALE := 6.0  # seconds a queued line may wait
const GAP := 0.6  # silence between two lines
## QA: two lines never start within SPACING seconds of each other, unless the second is urgent
## (URGENT: alarms, the outcome) or a tutorial briefing; a rival call that can't get through
## within RIVAL_STALE seconds is dropped (it would come too late to make sense).
const SPACING := 8.0
const URGENT := ["heart", "boss_awake", "raided", "intruders", "wave", "defeat", "victory", "keeper_defeated",
	"outpost_awake"]
const RIVAL_STALE := 10.0
## Frame times are clamped to this, so a loading hitch (the first frame of a match can take
## seconds) does not age the queue and drop the welcome as stale.
const MAX_DELTA := 0.1
## The welcome waits this long after the match is on screen.
const WELCOME_DELAY := 1.5
## A take that "plays" this much longer than its length is stuck: stop it.
const STUCK_MARGIN := 2.0

var client: Client
## Line spoken when a match starts ("": none, e.g. the tutorial has its own).
var welcome_key := "welcome"
var _player: AudioStreamPlayer
var _takes := {}  # key -> Array[AudioStream]
var _texts := {}  # key -> Array[String]
var _last_take := {}
var _last_said := {}  # key -> time
var _queue: Array = []  # [{key, at, prio}]
var _current := ""
var _now := 0.0
var _idle_at := 0.0
## A line shown as subtitles only (no take, or the voice is silent) ends at this time.
var _silent_until := -1.0
var _play_until := 0.0
var _play_from := 0.0
var _welcome_at := -1.0
var said: Array[String] = []  # every key spoken (tests)
## QA (pacing tests): play no audio, but let each line last as long as its take would.
var dry_run := false
## When the last line ended and the last flavour line started (POLISH: the diet).
var _ended_at := -INF
var _flavour_at := -INF
var _started_at := -INF


func setup(c: Client) -> void:
	client = c
	client.announce.connect(say)
	client.events_applied.connect(_on_rival_events)  # COMBAT: rival keepers phone in
	if client.is_ready():
		_welcome()
	else:
		client.snapshot_loaded.connect(_welcome, CONNECT_ONE_SHOT)


func _ready() -> void:
	load_chatter()
	# Keep talking under the pause menu and the results screen.
	process_mode = Node.PROCESS_MODE_ALWAYS
	_player = AudioStreamPlayer.new()
	_player.bus = "Voice" if AudioServer.get_bus_index("Voice") >= 0 else "Master"
	add_child(_player)
	_player.finished.connect(_end_line)
	var f: Variant = load(TEXTS) if ResourceLoader.exists(TEXTS) else null
	if f is JSON and (f as JSON).data is Dictionary:
		_texts = (f as JSON).data
	_load_rivals()  # COMBAT
	var bus := AudioServer.get_bus_index(_player.bus)
	print("Narrator: %d lines with text, bus %s at %.1f dB%s, master %.1f dB%s" % [_texts.size(), _player.bus,
		AudioServer.get_bus_volume_db(bus), " (muted)" if AudioServer.is_bus_mute(bus) else "",
		AudioServer.get_bus_volume_db(0), " (muted)" if AudioServer.is_bus_mute(0) else ""])


func _welcome() -> void:
	if welcome_key != "" and client.state.tick < Defs.TICK_RATE * 10:
		_welcome_at = _now + WELCOME_DELAY


## The tier of a key (see TIERS).
static func tier_of(key: String) -> Tier:
	if TIERS.has(key):
		return TIERS[key] as Tier
	if key.begins_with("tut_") or key.begins_with("cmp_") or key.begins_with("rival_"):
		return Tier.BIG
	var spec: Array = LINES.get(key, [])
	return Tier.BIG if spec.size() > 1 and int(spec[1]) >= 3 else Tier.FLAVOUR


static func load_chatter() -> void:
	if _chatter_loaded:
		return
	_chatter_loaded = true
	var cfg := ConfigFile.new()
	if cfg.load(CHATTER_PATH) == OK:
		chatter = clampi(int(cfg.get_value("narrator", "chatter", chatter)), Chatter.ALL, Chatter.ESSENTIALS) as Chatter


static func get_chatter() -> Chatter:
	load_chatter()
	return chatter


static func set_chatter(c: Chatter) -> void:
	chatter = c
	_chatter_loaded = true
	var cfg := ConfigFile.new()
	cfg.set_value("narrator", "chatter", int(c))
	cfg.save(CHATTER_PATH)


## Would this key speak at all with the current chatter setting? (Flavour lines speak each of
## their takes once a match.)
func may_speak(key: String) -> bool:
	if chatter == Chatter.ALL:
		return true
	match tier_of(key):
		Tier.ROUTINE:
			return false
		Tier.FLAVOUR:
			return chatter == Chatter.JOKES and said.count(key) < maxi(takes(key).size(), texts(key).size())
	return true


## Queue a line (ignored if the key has neither takes nor text, is cooling down, or does not
## speak with the current chatter setting).
func say(key: String) -> void:
	if key.begins_with(RIVAL_PREFIX):
		_say_rival(key)  # COMBAT: another speaker
		return
	if not LINES.has(key) or (takes(key).is_empty() and texts(key).is_empty()):
		return
	if not may_speak(key):
		return
	var spec: Array = LINES[key]
	if _now - float(_last_said.get(key, -INF)) < float(spec[0]):
		return
	if _current == key:
		return
	for q in _queue:
		if q["key"] == key:
			return
	var prio := int(spec[1])
	# (Big lines go before any flavour line, whatever their priorities.)
	var big := chatter == Chatter.ALL or tier_of(key) == Tier.BIG
	_queue.append({"key": key, "at": _now, "prio": prio + (0 if big else -10)})
	_queue.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a["prio"] > b["prio"] or (a["prio"] == b["prio"] and a["at"] < b["at"]))
	# Urgent news cuts a chatty line short.
	if is_speaking() and prio >= 3 and int(LINES.get(_current, [0, 0])[1]) < 3:
		_player.stop()
		_end_line()
		_idle_at = _now + 0.2


## Forget queued lines (e.g. the tutorial moved on).
func clear_queue(prefix := "") -> void:
	_queue = _queue.filter(func(q: Dictionary) -> bool: return prefix != "" and not String(q["key"]).begins_with(prefix))


func takes(key: String) -> Array:
	if _takes.has(key):
		return _takes[key]
	var out: Array = []
	var n := 1
	while ResourceLoader.exists("%s%s_%d.ogg" % [VOICE_DIR, key, n]):
		out.append(load("%s%s_%d.ogg" % [VOICE_DIR, key, n]))
		n += 1
	_takes[key] = out
	return out


## The subtitle texts of a key's takes (lines.json).
func texts(key: String) -> Array:
	return _texts.get(key, [])


## The text of take i of a key ("" if unknown).
func text_of(key: String, i: int = 0) -> String:
	var t := texts(key)
	return String(t[i]) if i >= 0 and i < t.size() else ""


func is_speaking() -> bool:
	return _current != ""


func current_key() -> String:
	return _current


func _process(delta: float) -> void:
	_now += minf(delta, MAX_DELTA)
	if _welcome_at >= 0.0 and _now >= _welcome_at:
		_welcome_at = -1.0
		say(welcome_key)
	if _current != "":
		var silent_done := _silent_until >= 0.0 and _now >= _silent_until
		var stuck := _player.playing and _now > _play_until
		var lost := _silent_until < 0.0 and not _player.playing and _now > _play_from + 0.5
		if silent_done or stuck or lost:
			if stuck:
				push_warning("Narrator: %s did not finish, stopping it" % _current)
			_player.stop()
			_end_line()
		return
	if _now < _idle_at or _queue.is_empty():
		return
	# The first line in the queue that may speak now; stale ones go. A flavour line not allowed
	# yet stays while it may wait (a first-time joke a while, others STALE seconds).
	var i := 0
	while i < _queue.size():
		var q: Dictionary = _queue[i]
		var key := String(q["key"])
		var waited := _now - float(q["at"])
		var flavour := chatter != Chatter.ALL and tier_of(key) == Tier.FLAVOUR
		var first := flavour and not said.has(key)
		if waited > (FLAVOUR_WAIT if first else STALE) and int(q["prio"]) < 3 and not _keeps(key) \
				or key.begins_with(RIVAL_PREFIX) and waited > RIVAL_STALE:
			_queue.remove_at(i)
			continue
		if flavour and not _flavour_due(first):
			i += 1
			continue
		if not _spaced(key):
			i += 1
			continue
		_queue.remove_at(i)
		if flavour:
			_flavour_at = _now
		_speak(key)
		return


## May this line start now, SPACING after the last one began? (Urgent ones and the tutorial may.)
func _spaced(key: String) -> bool:
	return _now - _started_at >= SPACING or key in URGENT or key.begins_with("tut_")


## May a flavour line start now? (POLISH: the diet, see FLAVOUR_EVERY.)
func _flavour_due(first: bool) -> bool:
	return _now - _ended_at >= QUIET_AFTER and _now - _flavour_at >= (FIRST_EVERY if first else FLAVOUR_EVERY)


func _keeps(key: String) -> bool:
	var spec: Array = LINES.get(key, [])
	return spec.size() > 2 and bool(spec[2])


func _end_line() -> void:
	if _current == "":
		return
	_current = ""
	_silent_until = -1.0
	_idle_at = _now + GAP
	_ended_at = _now
	finished.emit()


func _speak(key: String) -> void:
	var ts := takes(key)
	var n := maxi(ts.size(), texts(key).size())
	var i := randi() % n
	if n > 1 and i == int(_last_take.get(key, -1)):
		i = (i + 1) % n
	_last_take[key] = i
	_last_said[key] = _now
	_started_at = _now
	_current = key
	said.append(key)
	var text := text_of(key, i)
	var secs := 0.0
	if i < ts.size() and dry_run:
		secs = (ts[i] as AudioStream).get_length()
		_silent_until = _now + secs
	elif i < ts.size():
		var stream: AudioStream = ts[i]
		secs = stream.get_length()
		_player.stream = stream
		_player.play()
		_silent_until = -1.0
		_play_from = _now
		_play_until = _now + secs + STUCK_MARGIN
		print("Narrator: ", key)
	else:
		# No take for this text: subtitles only, for as long as it would take to read.
		secs = clampf(text.length() * 0.06, 1.5, 8.0)
		_silent_until = _now + secs
		print("Narrator (text only): ", key)
	spoke.emit(key, text, maxf(secs, 1.5))


# --- COMBAT: rival keepers, a second kind of speaker ----------------------------------------------
# Rival branch managers (Rivals) taunt the player over the phone: FX "taunt" {f, to, who, e} for the
# local keeper queues rival_<who>_<event> (takes and texts from the generated set:
# voice/rival_<persona>_<event>_<n>.ogg and voice/rival_lines.json). They share the one voice
# channel and its queue with Head Office, as big moments (RIVAL_PRIORITY never goes stale); the
# host already throttles them. Subtitles leave them to the RivalCard (speaker()).

const RIVAL_PREFIX := "rival_"
const RIVAL_TEXTS := "res://assets/audio/voice/rival_lines.json"
const RIVAL_PRIORITY := 3


func _load_rivals() -> void:
	add_to_group("narrator")
	var f: Variant = load(RIVAL_TEXTS) if ResourceLoader.exists(RIVAL_TEXTS) else null
	if f is JSON and (f as JSON).data is Dictionary:
		_texts.merge((f as JSON).data)


## The rival persona speaking a key (Rivals.PERSONAS), "" for Head Office.
static func speaker(key: String) -> String:
	if not key.begins_with(RIVAL_PREFIX):
		return ""
	var rest := key.trim_prefix(RIVAL_PREFIX)
	for p: String in Rivals.PERSONAS:
		if rest.begins_with(p + "_"):
			return p
	return ""


func _on_rival_events(events: Array) -> void:
	for ev: Dictionary in events:
		if ev["t"] == GameState.Ev.FX and String(ev["fx"]) == "taunt" and int(ev.get("to", -1)) == client.faction:
			say("%s%s_%s" % [RIVAL_PREFIX, String(ev.get("who", "")), String(ev.get("e", ""))])


func _say_rival(key: String) -> void:
	if takes(key).is_empty() and texts(key).is_empty():
		return
	if _current == key:
		return
	for q in _queue:
		if q["key"] == key:
			return
	_queue.append({"key": key, "at": _now, "prio": RIVAL_PRIORITY})
	_queue.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a["prio"] > b["prio"] or (a["prio"] == b["prio"] and a["at"] < b["at"]))
