class_name Objectives
extends RefCounted
## Host-only: runs a campaign mission (a level from LevelLoader) on top of the simulation:
## objectives, fail conditions, scripted triggers, the audit schedule, the end of the mission and
## its grade. Like TutorialHost it only changes state through sim.emit, notices and keeper
## settings, and it ticks after each simulation step (Host.ticked, or by hand in tests).
## Everything the player sees is replicated as one absolute Ev.MISSION status (GameState.mission).
##
## Objectives (primary = needed to win, bonus = stars and grade), {"kind": ..., "text": "...", "hint"}:
##   close {n, slot}        close n rival branches (slot: that one)
##   audits {n}             survive n audits
##   gold {n}               have n gold at once         mined {n}      mine n gold in total
##   headhunt {n, of}       headhunt n rival employees (of: only that creature kind)   staff {n, level}  n staff (of level >= level)
##   room {room, n}         n tiles of a room             rooms {rooms: [...], n}  each with n tiles
##   imps {n}               n imps                        area {marker}   reach a marked area
##   boss_hp {pct, until}   keep the Boss above pct% (until secs: then it is done)
##   survive {secs}         hold out that long            paydays {n}     n paydays go by
##   hero_boss {tag}        defeat the tagged hero        race {n, stat}  mine n before any rival
##   time {secs}            (bonus) win within secs       lost {n}        (bonus) lose at most n staff
##   no_quit                (bonus) nobody quits          paid            (bonus) every payday paid in full
##   sites {site, n}        points of interest taken: "crate"/"outpost" opened, "ruin" claimed, "vent" owned
##   explored {pct}         chart pct% of the map (fog of war)    walk_ins {n}   neutral staff who joined you
## Using what a mission introduces (Campaign `new`):
##   slaps {n}              slap n times                  assign {n, room}  drop n staff on their work room (that one)
##   unlocked {spell}       research clears the spell     cast {spell, n}   cast it n times
##   traps {n, trap}        n traps/doors installed at once (of that kind)
##   staff {n, level, of}   n staff (of level >= level; of: only that creature kind)
## Fail conditions: the Boss falls (always), quit (a staff member quits), time {secs}, and any
## primary objective that fails (boss_hp, race).
##
## Triggers, {"when": {...}, "do": [...], "once": true}; every key of "when" must hold:
##   start, time: secs, area: marker, done: objective id, gone: tag, gold: n, headhunted: n,
##   boss: slot + below: pct, wave: n, closed: slot, staff: n, room: name, paydays: n,
##   hired: creature kind (one works for you), unlocked: spell, cast: spell, slaps: n, traps: n
## Actions: say: narrator key | memo: text (+ at: marker) | spawn: KIND (owner: slot or "heroes",
##   at: marker|"gate"|"portal", level, count, tag, fallback) | tiles: marker (kind, owner) |
##   audit: true | ai: slot (level: easy|normal|hard|off) | gold: slot|"all" (add, mult) | win | lose: why |
##   event: corporate event id (CorpEvents; lead: secs of warning, default 10; say: a narrator key
##   instead of the event's own line)
## Audits: {"first": secs, "every": secs, "count": n, "extra": {"3": [spawn specs]}, "teams": {"1": ["CHERUB"]}}:
## a wave with a team brings exactly those heroes (HeroAI.teams) instead of a random one.

const EVAL_TICKS := 10
## After an audit starts, its heroes trickle in for up to this long.
const WAVE_TRICKLE := Defs.WAVE_SPAWN_GAP * Defs.MAX_WAVE_HEROES + 20

var sim: Simulation
var state: GameState
var f := 0
var lv: Dictionary
var number := 0
var objs: Array[Dictionary] = []
var fails: Array[Dictionary] = []
var triggers: Array[Dictionary] = []
var markers: Dictionary = {}
## tag -> creature id of tagged spawns (bosses, reinforcements)
var tags: Dictionary = {}
var headhunted := 0
## Neutral creatures (walk-in applicants, rehired ex-employees) who joined the player.
var walk_ins := 0
## Defs.Creature -> how many of that kind were headhunted
var headhunted_kinds: Dictionary = {}
var quits := 0
var audits_done := 0
var paydays := 0
var unpaid_paydays := 0
var boss_low := 100
## Using the new things: slaps given, staff dropped on their work room (id -> room), casts per
## Defs.Spell, the most traps/doors installed at once per Defs.Trap (-1: all kinds).
var slaps := 0
var assigned: Dictionary = {}
var casts: Dictionary = {}
var traps_best: Dictionary = {}
var result := ""
var why := ""
var _owners: Dictionary = {}
var _quitting: Dictionary = {}
var _wave_seen := 0
var _wave_at := -1
var _status_sig := ""
var _audits: Dictionary = {}
## creature id -> the slapped_until last seen; Defs.Spell -> the cooldown tick last seen
var _slap_seen: Dictionary = {}
## Some objective counts drops on rooms (_watch_drops runs every tick only then).
var _wants_drops := false
var _cd_seen: Dictionary = {}


func _init(simulation: Simulation, level: Dictionary, faction: int = 0, mission_number: int = 0) -> void:
	sim = simulation
	state = sim.state
	lv = level
	f = faction
	number = mission_number
	markers = LevelLoader.marker_tiles(lv)
	var o: Dictionary = lv["objectives"]
	var i := 0
	for spec: Dictionary in o["primary"]:
		objs.append(_objective(spec, false, i))
		i += 1
	for spec: Dictionary in o["bonus"]:
		objs.append(_objective(spec, true, i))
		i += 1
	for spec: Dictionary in o["fail"]:
		fails.append(spec)
	for ob in objs:
		_wants_drops = _wants_drops or String(ob["kind"]) == "assign"
	for t: Dictionary in lv["triggers"]:
		triggers.append({"when": t.get("when", {}), "do": t.get("do", []), "once": bool(t.get("once", true)), "fired": false})
	var a: Variant = lv["mission"].get("audits", null)
	_audits = a if a is Dictionary else {}


func _objective(spec: Dictionary, bonus: bool, i: int) -> Dictionary:
	var kind := String(spec.get("kind", ""))
	return {"id": String(spec.get("id", "%s_%d" % [kind, i])), "kind": kind, "spec": spec, "bonus": bonus,
		"text": String(spec.get("text", kind)), "hint": String(spec.get("hint", "")),
		"cur": 0, "goal": _goal(kind, spec), "done": false, "failed": false}


static func _goal(kind: String, spec: Dictionary) -> int:
	match kind:
		"survive", "time":
			return int(spec.get("secs", 0))
		"boss_hp":
			return int(spec.get("pct", 50))
		"rooms":
			return (spec.get("rooms", []) as Array).size()
		"hero_boss", "area", "no_quit", "paid", "unlocked":
			return 1
		"explored":
			return int(spec.get("pct", 50))
		"lost":
			return int(spec.get("n", 0))
	return int(spec.get("n", 1))


## The mission begins: keepers' AI levels, the audit schedule, the start triggers, the first status.
func setup() -> void:
	var m: Dictionary = lv["mission"]
	for kspec: Dictionary in m.get("keepers", []):
		var slot := int(kspec.get("slot", 2)) - 1
		if slot > 0 and slot < state.factions.size():
			sim.set_keeper_ai(slot, _ai_level(String(kspec.get("ai", "normal"))))
	sim.heroes.targets.clear()
	sim.heroes.targets.append(f)
	sim.heroes.teams.clear()
	var teams: Dictionary = _audits.get("teams", {})
	for wave: String in teams:
		var kinds: Array[int] = []
		for spec: Variant in teams[wave]:
			var kl := LevelLoader.creature_or_fallback(String(spec), "ANGEL")
			if kl[0] >= 0:
				kinds.append(kl[0])
		sim.heroes.teams[int(wave)] = kinds
	if int(_audits.get("count", 0)) > 0:
		sim.emit({"t": GameState.Ev.WAVE, "n": 0, "next": state.tick + int(float(_audits.get("first", 600)) * Defs.TICK_RATE)})
	else:
		sim.emit({"t": GameState.Ev.WAVE, "n": 0, "next": -1})
	for c: Creature in state.creatures.values():
		if Defs.creature_prop(c.kind, "needs"):
			_owners[c.id] = c.faction
	_run_triggers()
	_publish()


## QA: saving a mission mid-way. Every host-only field (objective progress, fired triggers, audit
## and payday counters, tags) goes in the save's extras; a loaded mission restores them with
## load_data() instead of running setup() again (which would restart the audits, replay the start
## triggers and forget the progress). lv and markers come from the level in _init.
const SAVE_SKIP := ["lv", "markers"]


func save_data() -> Dictionary:
	return SaveCodec.dump(self, SAVE_SKIP)


func load_data(d: Dictionary) -> void:
	SaveCodec.restore(self, d, state, SAVE_SKIP)


static func _ai_level(name: String) -> int:
	if name == "off" or name == "idle" or name == "":
		return -1
	return KeeperAI.level_from_name(name)


func on_ticked(_tick: int) -> void:
	tick()


func tick() -> void:
	if result != "":
		return
	_watch_waves()
	_watch_paydays()
	_watch_drops()
	if state.tick % EVAL_TICKS != 0:
		return
	_watch_staff()
	_watch_hands()
	_evaluate()
	_run_triggers()
	_decide()
	_publish()


func secs() -> int:
	return state.tick / Defs.TICK_RATE


# --- Watching the match ---------------------------------------------------------

## Audits: cap the count, space them out, add the scripted extras, count the ones survived.
func _watch_waves() -> void:
	if state.wave > _wave_seen:
		_wave_seen = state.wave
		_wave_at = state.tick
		var count := int(_audits.get("count", 0))
		var next := -1
		if count > 0 and state.wave < count:
			next = state.tick + int(float(_audits.get("every", 420)) * Defs.TICK_RATE)
		if state.next_wave != next:
			sim.emit({"t": GameState.Ev.WAVE, "n": state.wave, "next": next})
		var extra: Dictionary = _audits.get("extra", {})
		for spec: Dictionary in extra.get(str(state.wave), []):
			var s := spec.duplicate()
			s["owner"] = "heroes"
			if not s.has("at"):
				s["at"] = "gate"
			_spawn(s)
	if _wave_at >= 0 and audits_done < _wave_seen and state.tick > _wave_at + WAVE_TRICKLE and not _heroes_out():
		audits_done = _wave_seen


func _heroes_out() -> bool:
	for c: Creature in state.creatures.values():
		if c.faction == Defs.HEROES:
			return true
	return false


## Paydays: count them, and whether everyone got paid (the payday ran in the step just done).
func _watch_paydays() -> void:
	var t := state.tick - 1
	if t <= 0 or t % Defs.PAYDAY_TICKS != 0:
		return
	paydays += 1
	for c: Creature in state.creatures.values():
		if c.faction == f and c.owed > 0:
			unpaid_paydays += 1
			return


## Headhunts (a rival's employee now works for you) and resignations.
func _watch_staff() -> void:
	var brains: Dictionary = sim.ai.brains
	for c: Creature in state.creatures.values():
		if not Defs.creature_prop(c.kind, "needs") or Defs.is_hero(c.kind):
			continue
		var was := int(_owners.get(c.id, c.faction))
		if was != c.faction and c.faction == f and was == Defs.NEUTRAL:
			walk_ins += 1
		elif was != c.faction and c.faction == f and was >= 0 and was < state.factions.size():
			headhunted += 1
			headhunted_kinds[c.kind] = int(headhunted_kinds.get(c.kind, 0)) + 1
		_owners[c.id] = c.faction
		if c.faction == f:
			# About to walk out: a staff member with no portal of its own is gone in the very step
			# it decides to quit, so watch the rage that leads up to it too.
			var b: Dictionary = brains.get(c.id, {})
			if bool(b.get("quit", false)) or int(b.get("rage", 0)) >= Defs.QUIT_AFTER_SEC - 2:
				_quitting[c.id] = true
			else:
				_quitting.erase(c.id)
	for id: int in _quitting.keys():
		if not state.creatures.has(id):
			_quitting.erase(id)
			if state.factions[f].alive:
				quits += 1
	for id: int in _owners.keys():
		if not state.creatures.has(id):
			_owners.erase(id)
	var me := state.factions[f]
	boss_low = mini(boss_low, 100 * me.heart_hp / Defs.HEART_HP)


## Staff dropped on their work room: the brain's "assigned" flag is set on the drop and may be gone
## a couple of ticks later (a hungry creature goes to eat), so look every tick.
func _watch_drops() -> void:
	if not _wants_drops:
		return
	var brains: Dictionary = sim.ai.brains
	for c: Creature in state.creatures.values():
		if c.faction == f:
			var room := int((brains.get(c.id, {}) as Dictionary).get("assigned", -1))
			if room > 0:
				assigned[c.id] = room


## Using what the mission introduced: slaps, staff dropped on their work room, spells cast, traps
## installed. Read from the state (and the creatures' brains) every evaluation.
func _watch_hands() -> void:
	var brains: Dictionary = sim.ai.brains
	for c: Creature in state.creatures.values():
		if c.faction != f:
			continue
		if c.slapped_until > int(_slap_seen.get(c.id, 0)):
			_slap_seen[c.id] = c.slapped_until
			slaps += 1
	var cds: Dictionary = state.arsenal.cooldowns.get(f, {})
	for s: int in cds:
		if int(cds[s]) != int(_cd_seen.get(s, -1)):
			_cd_seen[s] = int(cds[s])
			casts[s] = int(casts.get(s, 0)) + 1
	var now := {-1: 0}
	for p: Vector2i in state.arsenal.traps:
		var t: Dictionary = state.arsenal.traps[p]
		if int(t["f"]) == f and int(t["s"]) == Defs.TrapState.ARMED:
			now[-1] += 1
			now[int(t["k"])] = int(now.get(int(t["k"]), 0)) + 1
	for k: int in now:
		traps_best[k] = maxi(int(traps_best.get(k, 0)), int(now[k]))
	for id: int in _slap_seen.keys():
		if not state.creatures.has(id):
			_slap_seen.erase(id)


func _staff(min_level: int = 1, kind: int = -1) -> int:
	var n := 0
	for c: Creature in state.creatures.values():
		if c.faction == f and int(Defs.cprop(c.kind, "wage", 0)) > 0 and not Defs.is_hero(c.kind) and c.level >= min_level \
				and (kind < 0 or c.kind == kind):
			n += 1
	return n


## Staff of a kind, temps (no wage) included.
func _of_kind(kind: int) -> int:
	var n := 0
	for c: Creature in state.creatures.values():
		if c.faction == f and c.kind == kind:
			n += 1
	return n


func _closed(slot: int = -1) -> int:
	var n := 0
	for fac in state.factions:
		if fac.id != f and not fac.alive and (slot < 0 or fac.id == slot):
			n += 1
	return n


func _in_area(marker: String) -> bool:
	var g := state.grid
	var tiles: Array = markers.get(marker, [])
	for p: Vector2i in tiles:
		if g.get_owner(p) == f and not Defs.is_solid(g.get_kind(p)):
			return true
	for c: Creature in state.creatures.values():
		if c.faction == f and c.tile in tiles:
			return true
	return false


func _stat(faction: int, key: String) -> int:
	if key == "gold":
		return sim.rules.get_stat(faction, "gold")
	return sim.rules.get_stat(faction, key)


## Current value of an objective.
func _value(o: Dictionary) -> int:
	var spec: Dictionary = o["spec"]
	var me := state.factions[f]
	match String(o["kind"]):
		"close":
			return _closed(int(spec.get("slot", 0)) - 1)
		"audits":
			return audits_done
		"gold":
			return me.gold
		"mined":
			return _stat(f, "gold")
		"headhunt":
			if spec.has("of"):
				return int(headhunted_kinds.get(LevelLoader.creature_id(String(spec["of"])), 0))
			return headhunted
		"staff":
			if spec.has("of"):
				var kind := LevelLoader.creature_id(String(spec["of"]))
				if int(spec.get("level", 1)) <= 1:
					return _of_kind(kind)
				return _staff(int(spec.get("level", 1)), kind)
			return _staff(int(spec.get("level", 1)))
		"room":
			return sim.rooms_of(f, LevelLoader.room_id(String(spec.get("room", ""))))
		"rooms":
			var n := 0
			for name: String in spec.get("rooms", []):
				if sim.rooms_of(f, LevelLoader.room_id(name)) >= int(spec.get("n", 1)):
					n += 1
			return n
		"imps":
			return state.count_creatures(f, Defs.Creature.IMP)
		"area":
			return 1 if _in_area(String(spec.get("marker", ""))) else 0
		"boss_hp":
			return 100 * me.heart_hp / Defs.HEART_HP
		"survive", "time":
			return secs()
		"paydays":
			return paydays
		"hero_boss":
			var tag := String(spec.get("tag", "boss"))
			return 1 if tags.has(tag) and not state.creatures.has(int(tags[tag])) else 0
		"race":
			return _stat(f, String(spec.get("stat", "gold")))
		"lost":
			return _stat(f, "lost")
		"no_quit":
			return quits
		"paid":
			return unpaid_paydays
		"sites":
			return _sites(String(spec.get("site", "crate")))
		"explored":
			return _explored_pct()
		"walk_ins":
			return walk_ins
		"slaps":
			return slaps
		"assign":
			var room := LevelLoader.room_id(String(spec.get("room", ""))) if spec.has("room") else -1
			var n := 0
			for id: int in assigned:
				if room < 0 or int(assigned[id]) == room:
					n += 1
			return n
		"unlocked":
			var s := LevelLoader.spell_id(String(spec.get("spell", "")))
			return 1 if s >= 0 and state.arsenal.is_unlocked(f, s) else 0
		"cast":
			return int(casts.get(LevelLoader.spell_id(String(spec.get("spell", ""))), 0))
		"traps":
			var k := LevelLoader.trap_id(String(spec["trap"])) if spec.has("trap") else -1
			return int(traps_best.get(k, 0))
	return 0


## Points of interest of a type that the player took: crates and outposts opened, abandoned offices
## claimed, soul vents owned right now.
func _sites(type: String) -> int:
	var n := 0
	if type == "vent":
		var g := state.grid
		for i in g.kind.size():
			if g.kind[i] == Defs.Tile.VENT and g.owner[i] == f + 1:
				n += 1
		return n
	for site: Dictionary in sim.explore.sites:
		if String(site["type"]) == type and int(site.get("by", -1)) == f:
			n += 1
	return n


## Share of the map the player has charted (100 without fog), in percent.
func _explored_pct() -> int:
	var ex := state.grid.explored
	if ex.is_empty():
		return 100
	var bit := 1 << f
	var n := 0
	var open := 0
	var g := state.grid
	for i in ex.size():
		# Count what can be charted: not the solid bedrock border.
		if g.kind[i] == Defs.Tile.ROCK:
			continue
		open += 1
		if (ex[i] & bit) != 0:
			n += 1
	return 100 * n / maxi(1, open)


func _evaluate() -> void:
	for o in objs:
		if o["done"] or o["failed"]:
			continue
		var spec: Dictionary = o["spec"]
		var v := _value(o)
		o["cur"] = v
		match String(o["kind"]):
			"boss_hp":
				if boss_low < int(o["goal"]):
					o["failed"] = true
				elif spec.has("until") and secs() >= int(spec["until"]):
					o["done"] = true
			"time":
				if secs() > int(o["goal"]):
					o["failed"] = true
			"lost":
				if v > int(o["goal"]):
					o["failed"] = true
			"no_quit", "paid":
				if v > 0:
					o["failed"] = true
			"race":
				if v >= int(o["goal"]):
					o["done"] = true
				else:
					for fac in state.factions:
						if fac.id != f and _stat(fac.id, String(spec.get("stat", "gold"))) >= int(o["goal"]):
							o["failed"] = true
							o["rival"] = fac.display_name
			"headhunt":
				if v >= int(o["goal"]):
					o["done"] = true
				elif _rivals_alive() == 0:
					# Nobody left to poach from.
					o["failed"] = true
			_:
				if v >= int(o["goal"]):
					o["done"] = true


func _rivals_alive() -> int:
	var n := 0
	for fac in state.factions:
		if fac.id != f and fac.alive:
			n += 1
	return n


## Win when every primary objective is done; lose when the Boss falls, a fail condition holds or
## a primary objective fails.
func _decide() -> void:
	var me := state.factions[f]
	if not me.alive:
		_finish("lost", "The Boss fell. Your branch has been closed.")
		return
	for spec in fails:
		match String(spec.get("kind", "")):
			"quit":
				if quits > 0:
					_finish("lost", String(spec.get("text", "An employee quit. Downsizing was supposed to be voluntary for YOU, not them.")))
					return
			"time":
				if secs() >= int(spec.get("secs", 0)):
					_finish("lost", String(spec.get("text", "Time's up. Head Office stopped waiting.")))
					return
	var all_done := true
	for o in objs:
		if o["bonus"]:
			continue
		if o["failed"]:
			var text := String(o["spec"].get("fail_text", "Objective failed: %s." % o["text"]))
			if o.has("rival"):
				text = text.replace("{rival}", String(o["rival"]))
			_finish("lost", text)
			return
		if not o["done"]:
			all_done = false
	if all_done and not objs.is_empty():
		_finish("won", "")


## The mission is over: settle the bonus objectives, grade it, tell everyone.
func _finish(res: String, reason: String) -> void:
	if result != "":
		return
	result = res
	why = reason
	if res == "won":
		for o in objs:
			if not o["bonus"] or o["done"] or o["failed"]:
				continue
			match String(o["kind"]):
				"boss_hp", "time", "lost", "no_quit", "paid":
					o["done"] = true
				_:
					o["failed"] = true
	_publish()
	var m: Dictionary = lv["mission"]
	if res == "won":
		sim.emit({"t": GameState.Ev.GAME_OVER, "w": f, "at": state.tick})
		sim.emit({"t": GameState.Ev.FX, "fx": "victory", "p": state.factions[f].heart, "f": f})
		_say(String(m.get("say_won", "cmp_won")))
	else:
		if state.ended_at < 0:
			sim.emit({"t": GameState.Ev.GAME_OVER, "w": Defs.NO_FACTION, "at": state.tick})
		_say(String(m.get("say_lost", "cmp_lost")))


## Grade from time against par, staff lost and bonus objectives missed: [score, letter, stars].
func grade() -> Array:
	if result != "won":
		return [0, "F", 0]
	var score := 100
	var par := int(lv["mission"].get("par", 900))
	score -= mini(30, maxi(0, secs() - par) / 30)
	score -= mini(24, 4 * _stat(f, "lost"))
	var stars := 1
	for o in objs:
		if o["bonus"]:
			if o["done"]:
				stars += 1
			else:
				score -= 15
	var letter := "A" if score >= 90 else ("B" if score >= 77 else ("C" if score >= 64 else "D"))
	return [score, letter, mini(stars, 3)]


# --- Triggers -------------------------------------------------------------------

func _run_triggers() -> void:
	for t in triggers:
		if t["fired"] and t["once"]:
			continue
		if not _holds(t["when"]):
			continue
		t["fired"] = true
		for action: Dictionary in t["do"]:
			_act(action)


func _holds(when: Dictionary) -> bool:
	for key: String in when:
		var v: Variant = when[key]
		match key:
			"start":
				pass
			"time":
				if secs() < int(v):
					return false
			"area":
				if not _in_area(String(v)):
					return false
			"done":
				var hit := false
				for o in objs:
					if o["id"] == String(v) and o["done"]:
						hit = true
				if not hit:
					return false
			"gone":
				if not tags.has(String(v)) or state.creatures.has(int(tags[String(v)])):
					return false
			"gold":
				if state.factions[f].gold < int(v):
					return false
			"headhunted":
				if headhunted < int(v):
					return false
			"boss":
				var slot := int(v) - 1
				if slot < 0 or slot >= state.factions.size():
					return false
				var fac := state.factions[slot]
				if not fac.alive or 100 * fac.heart_hp / Defs.HEART_HP >= int(when.get("below", 50)):
					return false
			"below":
				pass
			"wave":
				if state.wave < int(v):
					return false
			"closed":
				if _closed(int(v) - 1) < 1:
					return false
			"staff":
				if _staff() < int(v):
					return false
			"room":
				if sim.rooms_of(f, LevelLoader.room_id(String(v))) <= 0:
					return false
			"paydays":
				if paydays < int(v):
					return false
			"hired":
				if _of_kind(LevelLoader.creature_id(String(v))) <= 0:
					return false
			"unlocked":
				var s := LevelLoader.spell_id(String(v))
				if s < 0 or not state.arsenal.is_unlocked(f, s):
					return false
			"cast":
				if int(casts.get(LevelLoader.spell_id(String(v)), 0)) <= 0:
					return false
			"slaps":
				if slaps < int(v):
					return false
			"traps":
				if int(traps_best.get(-1, 0)) < int(v):
					return false
			_:
				return false
	return true


func _act(a: Dictionary) -> void:
	if a.has("say"):
		_say(String(a["say"]))
	if a.has("memo"):
		var at := -1
		var tiles: Array = markers.get(String(a.get("at", "")), [])
		if not tiles.is_empty():
			at = state.grid.idx(tiles[0])
		sim.notice(f, String(a["memo"]), "", "", at, 0)
	if a.has("spawn"):
		_spawn(a)
	if a.has("tiles"):
		_retile(a)
	if a.has("audit"):
		sim.heroes.start_wave()
	if a.has("ai"):
		var slot := int(a["ai"]) - 1
		if slot > 0 and slot < state.factions.size() and state.factions[slot].alive:
			sim.set_keeper_ai(slot, _ai_level(String(a.get("level", "normal"))))
	if a.has("gold"):
		var who: Variant = a["gold"]
		for fac in state.factions:
			if not fac.alive or (str(who) != "all" and fac.id != int(who) - 1):
				continue
			var gold := int(fac.gold * float(a.get("mult", 1.0))) + int(a.get("add", 0))
			sim.set_resources(fac.id, maxi(0, gold), fac.souls)
	if a.has("event"):
		sim.corp.announce(String(a["event"]), int(float(a.get("lead", Defs.CORP_WARN_TICKS / Defs.TICK_RATE)) * Defs.TICK_RATE),
			String(a.get("say", "")))
	if a.has("win"):
		_finish("won", "")
	if a.has("lose"):
		_finish("lost", String(a["lose"]))


## Head Office says a line: the client's narrator picks it up from this FX.
func _say(key: String) -> void:
	if key != "":
		sim.emit({"t": GameState.Ev.FX, "fx": "mission_say", "key": key, "f": f, "p": state.factions[f].heart})


## Spawn creatures: {spawn: KIND, owner: slot | "heroes", at: marker | "gate" | "portal",
## level, count, tag, fallback}.
func _spawn(a: Dictionary) -> void:
	var kl := LevelLoader.creature_or_fallback(String(a["spawn"]), String(a.get("fallback", "")))
	if kl[0] < 0:
		return
	var heroes := str(a.get("owner", "1")) == "heroes" or Defs.is_hero(kl[0])
	var owner := Defs.HEROES if heroes else int(a.get("owner", 1)) - 1
	if not heroes and (owner < 0 or owner >= state.factions.size() or not state.factions[owner].alive):
		return
	var spots: Array = []
	var at := String(a.get("at", "gate" if heroes else "portal"))
	if markers.has(at):
		spots = markers[at]
	elif at == "gate":
		var gate := sim.heroes.gate_for(f)
		if gate.x >= 0:
			spots = [gate]
	elif at == "portal":
		_ensure_rooms()
		var ps: Array = sim.portals[owner] if owner >= 0 and owner < sim.portals.size() else []
		spots = ps if not ps.is_empty() else [state.factions[maxi(owner, 0)].heart + Vector2i(0, 2)]
	if spots.is_empty():
		return
	var level := int(a.get("level", 1)) + int(kl[1])
	for i in int(a.get("count", 1)):
		var p: Vector2i = spots[i % spots.size()]
		var c := sim.spawn_creature(kl[0], owner, p, level)
		if heroes:
			sim.ai.brain(c)["wait"] = 6 + i * Defs.WAVE_SPAWN_GAP
			sim.emit({"t": GameState.Ev.FX, "fx": "hero_arrive", "id": c.id, "p": p, "kind": c.kind})
		else:
			_owners[c.id] = owner
			sim.emit({"t": GameState.Ev.FX, "fx": "portal_spawn", "id": c.id, "p": p})
		if a.has("tag") and i == 0:
			tags[String(a["tag"])] = c.id


func _ensure_rooms() -> void:
	sim.rooms_of(f, Defs.Room.LAIR)


## Change the tiles of a marker: {tiles: marker, kind: "floor"|"lava"|..., owner: slot (0: none)}.
## Tiles with someone standing on them only become something walkable.
func _retile(a: Dictionary) -> void:
	var g := state.grid
	var k := LevelLoader.tile_kind(String(a.get("kind", "floor")), String(a.get("fallback", "gold")))
	var owner := int(a.get("owner", 0)) - 1
	var busy := {}
	for c: Creature in state.creatures.values():
		busy[c.tile] = true
	for p: Vector2i in markers.get(String(a["tiles"]), []):
		if busy.has(p) and not Defs.is_walkable_kind(k):
			continue
		var e := 0 if k == Defs.Tile.LAVA else maxi(1, g.get_elev(p))
		sim.emit({"t": GameState.Ev.TILE, "p": p, "k": k, "o": owner if Defs.is_walkable_kind(k) else Defs.NO_FACTION,
			"h": Defs.tile_prop(k, "dig_hp"), "e": e})


# --- The replicated status ------------------------------------------------------

## GameState.mission: what the HUD and the debrief show.
func status() -> Dictionary:
	var m: Dictionary = lv["mission"]
	var list: Array = []
	for o in objs:
		list.append({"id": o["id"], "text": o["text"], "hint": o["hint"], "bonus": o["bonus"], "kind": o["kind"],
			"cur": o["cur"], "goal": o["goal"], "done": o["done"], "failed": o["failed"]})
	var g := grade()
	return {"n": number, "id": String(m.get("id", "")), "title": String(m.get("title", "")),
		"region": String(m.get("region", "")), "obj": list, "result": result, "why": why,
		"score": g[0], "grade": g[1], "stars": g[2], "time": state.tick if result == "" else state.ended_at,
		"lost": _stat(f, "lost"), "headhunted": headhunted, "audits": audits_done,
		"rules": state.mission.get("rules", {}), "par": int(m.get("par", 900))}


func _publish() -> void:
	var st := status()
	# The clock only matters for "time"/"survive" rows: leave it out of the change check.
	var sig := var_to_str([st["obj"], st["result"], st["headhunted"], st["audits"], st["lost"]])
	if sig == _status_sig:
		return
	_status_sig = sig
	if result != "":
		st["time"] = state.tick
	sim.emit({"t": GameState.Ev.MISSION, "m": st})


# --- Unlocks (also used by the simulation, KeeperAI and the command panel) -----------

## Is this room / spell / trap / creature on offer in the running mission? Always true outside
## the campaign. cat: "rooms", "spells", "traps", "creatures".
static func allows(st: GameState, cat: String, id: int) -> bool:
	if not Mutators.allows(st, cat, id):  # REPLAY: skirmish mutators take things off the menu too
		return false
	if st == null or st.mission.is_empty():
		return true
	var rules: Dictionary = st.mission.get("rules", {})
	if not rules.has(cat):
		return true
	return id in (rules[cat] as Array)


## A command for something the mission doesn't offer (Simulation rejects it).
static func allows_command(st: GameState, cmd: Dictionary) -> bool:
	if st == null or st.mission.is_empty():
		return true
	match cmd.get("c", -1):
		Simulation.Cmd.BUILD_ROOM:
			return allows(st, "rooms", int(cmd.get("r", -1)))
		Simulation.Cmd.CAST:
			return bool(cmd.get("off", false)) or allows(st, "spells", int(cmd.get("s", -1)))
		Simulation.Cmd.PLACE_TRAP:
			return allows(st, "traps", int(cmd.get("k", -1)))
	return true


## The objectives of a level as status rows, before the mission has run.
static func preview(level: Dictionary) -> Array:
	var out: Array = []
	for bonus in [false, true]:
		for spec: Dictionary in level["objectives"]["bonus" if bonus else "primary"]:
			var kind := String(spec.get("kind", ""))
			out.append({"id": String(spec.get("id", kind)), "text": String(spec.get("text", kind)), "hint": String(spec.get("hint", "")),
				"bonus": bonus, "kind": kind, "cur": 0, "goal": _goal(kind, spec), "done": false, "failed": false})
	return out


## The first status of a mission (set on the GameState before anyone joins): its unlocks.
static func initial_status(level: Dictionary, n: int, rules: Dictionary) -> Dictionary:
	var m: Dictionary = level["mission"]
	return {"n": n, "id": String(m.get("id", "")), "title": String(m.get("title", "")),
		"region": String(m.get("region", "")), "obj": [], "result": "", "why": "", "score": 0, "grade": "",
		"stars": 0, "time": 0, "lost": 0, "headhunted": 0, "audits": 0, "rules": rules, "par": int(m.get("par", 900))}
