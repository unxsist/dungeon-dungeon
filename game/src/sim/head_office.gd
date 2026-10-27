class_name HeadOffice
extends RefCounted
## DRAMA, host-only: Head Office requests ("the few decisions"). Every Defs.HO_GAP_MIN..MAX ticks
## (from GameState.ho_next; -1: off) each keeper without a request is offered one from
## Defs.REQUEST_PROPS that fits its branch. It accepts or declines (Simulation.Cmd.ANSWER_REQUEST,
## within Defs.HO_OFFER_TICKS); an accepted request is checked every second (_progress): success pays
## the reward, failure costs the penalty. Computer keepers answer at once (accepting the ones marked
## "ai" most of the time) and their requests resolve the same way.
##
## The request replicates as GameState.requests[f] (Ev.REQUEST), a plain dictionary:
##   id, title, text ............ Defs.REQUEST_PROPS key and the texts with their numbers filled in
##   s .......................... "offer", "active", "won", "lost", "declined"
##   until ...................... offer: answer by; active: the deadline; else: the card hides then
##   goal, prog, unit ........... what counts and how far along it is ("prog" of "goal")
##   reward, penalty ............ [kind, amount]; rtext / ptext: how the card words them
##   x .......................... the rival (beat_rival), the room (build_room), the intern's id (nephew)

const REWARD_TEXT := {
	"gold": "+%d gold", "souls": "+%d souls", "research": "+%d research", "free_hire": "A free hire",
	"audit_delay": "Next audit %d s later",
}
const PENALTY_TEXT := {
	"pay_cut": "%d%% pay cut (your gold)", "surprise_audit": "A surprise audit", "mood_hit": "Morale -%d",
	"restructuring": "Restructuring (someone goes)",
}
const NEPHEWS: Array[String] = ["Chad Archangelo", "Tyler Seraphson", "Brayden Halo-Smythe", "Kyle Cloudsworth",
	"Hunter Harpington", "Connor Cherubini"]

var sim: Simulation
var state: GameState
var rng := RandomNumberGenerator.new()
## Per faction: what happened since the request was accepted: slaps, fired, kos (of the rival),
## lost (staff killed, quit or poached), intern_gone.
var _count: Array[Dictionary] = []
## Per faction: the last request offered (not offered twice in a row).
var _last: Array[String] = []


func _init(simulation: Simulation) -> void:
	sim = simulation
	state = sim.state
	rng.seed = hash([state.map_seed, "head office"])
	for f in state.factions:
		_count.append({})
		_last.append("")


## A new match's state (MatchConfig): office drama (traits, career events) and requests on or off.
static func setup(s: GameState, drama: bool, requests: bool) -> void:
	s.drama = drama
	s.ho_next = Defs.HO_FIRST_TICKS if drama and requests else -1


func tick() -> void:
	if state.tick % Defs.TICK_RATE != 7:
		return
	if state.ho_next >= 0 and state.tick >= state.ho_next:
		_set_next(state.tick + rng.randi_range(Defs.HO_GAP_MIN, Defs.HO_GAP_MAX))
		for fac in state.factions:
			if fac.alive and not state.requests.has(fac.id):
				_offer(fac.id)
	var fs := state.requests.keys()
	fs.sort()
	for f: int in fs:
		_tick_request(f, state.requests[f])


func _set_next(n: int) -> void:
	sim.emit({"t": GameState.Ev.OFFICE, "d": state.drama, "n": n})


func _put(f: int, r: Dictionary) -> void:
	sim.emit({"t": GameState.Ev.REQUEST, "f": f, "r": r})


# --- Offers -------------------------------------------------------------------------------------

## Offer keeper f a request that fits its branch (none fits: nothing this round).
func _offer(f: int) -> void:
	var options: Array[Dictionary] = []
	for id: String in Defs.REQUEST_PROPS:
		if id == _last[f]:
			continue
		var r := make(f, id)
		if not r.is_empty():
			options.append(r)
	if options.is_empty():
		return
	var r: Dictionary = options[rng.randi_range(0, options.size() - 1)]
	_last[f] = String(r["id"])
	r["s"] = "offer"
	r["at"] = state.tick
	r["until"] = state.tick + Defs.HO_OFFER_TICKS
	_put(f, r)
	sim.emit({"t": GameState.Ev.FX, "fx": "ho_request", "f": f, "p": state.factions[f].heart})
	if sim.keepers.has(f):
		var kai: KeeperAI = sim.keepers[f]
		var yes: bool = Defs.REQUEST_PROPS[r["id"]]["ai"] and rng.randf() < 0.5 + 0.15 * kai.level
		sim.queue_command(f, {"c": Simulation.Cmd.ANSWER_REQUEST, "yes": yes})
		return
	sim.notice(f, "Head Office request: %s. Accept or decline it on the card (%d s)." % [r["title"], Defs.HO_OFFER_TICKS / Defs.TICK_RATE],
		"", "ho_request")


## The request id for keeper f with its numbers worked out, or {} when it doesn't fit the branch now.
func make(f: int, id: String, force := false) -> Dictionary:
	var p: Dictionary = Defs.REQUEST_PROPS[id]
	var fac := state.factions[f]
	var staff := _staff(f)
	var r := {"id": id, "title": String(p["title"]), "text": String(p["text"]), "goal": int(p.get("goal", 1)), "prog": 0,
		"unit": "", "base": 0, "x": -1, "reward": (p["reward"] as Array).duplicate(), "penalty": (p["penalty"] as Array).duplicate()}
	match ("" if force and String(p["needs"]) != "rival" else String(p["needs"])):
		"staff2":
			if staff.size() < 2:
				return {}
		"staff3":
			if staff.size() < 3:
				return {}
		"bed":
			sim._ensure_rooms()
			if sim.portals[f].is_empty() or sim.rooms_of(f, Defs.Room.LAIR) <= staff.size() or staff.size() >= Defs.MAX_RECRUITS:
				return {}
		"rival":
			var best := -1
			var most := 0
			for o in state.factions:
				if o.id == f or not o.alive:
					continue
				var n := _staff(o.id).size()
				if n > most:
					most = n
					best = o.id
			if best < 0 and force:
				best = (f + 1) % state.factions.size()
			elif best < 0 or most < 2:
				return {}
			r["x"] = best
			r["title"] = String(p["title"]) % state.factions[best].display_name
			r["text"] = String(p["text"]) % int(r["goal"])
		"conference":
			if sim.rooms_of(f, Defs.Room.CONFERENCE) < int(r["goal"]) or staff.size() < int(r["goal"]):
				return {}
		"audit":
			var lead := state.next_wave - state.tick
			if state.next_wave < 0 or not f in sim.heroes.targets or lead < 30 * Defs.TICK_RATE or lead > 150 * Defs.TICK_RATE \
					or staff.size() < 2:
				return {}
		"portal":
			if sim.recruit_block(f) != "":
				return {}
		"research":
			if sim.rooms_of(f, Defs.Room.LIBRARY) + sim.rooms_of(f, Defs.Room.SERVER) == 0 or not _has_output(staff, "research"):
				return {}
	match String(p["check"]):
		"gold":
			var cap := sim.gold_capacity(f) - 100
			var goal := mini(cap, int(ceil((fac.gold + 1500) / 500.0)) * 500)
			if goal - fac.gold < 800 and not force:
				return {}
			goal = maxi(goal, fac.gold + 500)
			r["goal"] = goal
			r["unit"] = "gold"
			r["title"] = String(p["title"]) % _num(goal)
		"souls":
			var goal := int(ceil((fac.souls + 250) / 50.0)) * 50
			r["goal"] = goal
			r["unit"] = "souls"
			r["title"] = String(p["title"]) % _num(goal)
		"tiles":
			r["base"] = sim.owned_count[f]
			r["unit"] = "tiles"
			r["title"] = String(p["title"]) % int(r["goal"])
		"research":
			r["base"] = fac.research
			r["unit"] = "research"
			r["text"] = String(p["text"]) % int(r["goal"])
		"hired":
			r["base"] = sim.rules.get_stat(f, "hired")
			r["unit"] = "hires"
			r["text"] = String(p["text"]) % int(r["goal"])
		"room":
			var room := _room_to_build(f)
			if room < 0 and force:
				room = Defs.Room.LIBRARY
			elif room < 0:
				return {}
			r["x"] = room
			r["base"] = sim.rooms_of(f, room)
			r["unit"] = "tiles"
			r["title"] = String(p["title"]) % Defs.room_prop(room, "name")
			r["text"] = String(p["text"]) % int(r["goal"])
			r["reward"] = ["gold", int(int(Defs.room_prop(room, "cost")) * int(r["goal"]) * 0.6)]
		"slaps":
			r["unit"] = "slaps"
			r["text"] = String(p["text"]) % int(r["goal"])
		"meeting":
			r["unit"] = "in the meeting"
			r["title"] = String(p["title"]) % int(r["goal"])
		"ko_rival":
			r["unit"] = "knocked out"
		"mood":
			r["unit"] = "average mood"
	r["rtext"] = _reward_text(r["reward"])
	r["ptext"] = _penalty_text(r["penalty"])
	return r


## 12,500
static func _num(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if n < 0 else "") + s + out


func _staff(f: int) -> Array[Creature]:
	var out: Array[Creature] = []
	for c: Creature in state.creatures.values():
		if c.faction == f and Defs.creature_prop(c.kind, "needs") and not Defs.cprop(c.kind, "temp", false):
			out.append(c)
	return out


static func _has_output(staff: Array[Creature], output: String) -> bool:
	for c in staff:
		if String(Defs.cprop(c.kind, "output", "")) == output:
			return true
	return false


## A room the keeper may build and has little of (one it lacks first), that it could afford.
func _room_to_build(f: int) -> int:
	var options: Array[int] = []
	var none: Array[int] = []
	var gold := state.factions[f].gold
	for room: int in Defs.BUILDABLE_ROOMS:
		if not Objectives.allows(state, "rooms", room) or int(Defs.room_prop(room, "cost")) * 9 > gold:
			continue
		var n := sim.rooms_of(f, room)
		if n == 0:
			none.append(room)
		elif n < 6:
			options.append(room)
	var pick := none if not none.is_empty() else options
	if pick.is_empty():
		return -1
	return pick[rng.randi_range(0, pick.size() - 1)]


func _reward_text(rw: Array) -> String:
	var t := String(REWARD_TEXT.get(rw[0], "%d"))
	return t % int(rw[1]) if t.contains("%") else t


func _penalty_text(pn: Array) -> String:
	var t := String(PENALTY_TEXT.get(pn[0], "%d"))
	return t % int(pn[1]) if t.contains("%") else t


## Dev and tests: offer keeper f request id right now (then: "" leave it on offer, "active" accept it,
## "won" / "lost" settle it at once).
func offer_now(f: int, id: String, then := "") -> void:
	var r := make(f, id, true)
	if r.is_empty():
		return
	r["s"] = "offer"
	r["at"] = state.tick
	r["until"] = state.tick + Defs.HO_OFFER_TICKS
	_last[f] = id
	_put(f, r)
	if then == "":
		return
	answer(f, {"yes": true})
	if then == "won" or then == "lost":
		var cur: Dictionary = (state.requests[f] as Dictionary).duplicate(true)
		_resolve(f, cur, then == "won")


# --- Answers ------------------------------------------------------------------------------------

## Simulation.Cmd.ANSWER_REQUEST {yes}: keeper f takes (or turns down) its offered request.
func answer(f: int, cmd: Dictionary) -> void:
	var cur: Dictionary = state.requests.get(f, {})
	if cur.is_empty() or String(cur["s"]) != "offer":
		return
	var r := cur.duplicate(true)
	if not bool(cmd.get("yes", false)):
		r["s"] = "declined"
		r["until"] = state.tick + Defs.HO_SHOW_TICKS
		_put(f, r)
		if not sim.keepers.has(f):
			sim.notice(f, "You declined: %s. Head Office has noted your lack of ambition." % r["title"])
		return
	var p: Dictionary = Defs.REQUEST_PROPS[r["id"]]
	r["s"] = "active"
	r["at"] = state.tick
	var secs := int(p["secs"])
	r["until"] = state.tick + secs * Defs.TICK_RATE
	if String(p["check"]) == "no_loss":
		r["until"] = state.next_wave + 150 * Defs.TICK_RATE
	_count[f] = {"slaps": 0, "fired": 0, "kos": 0, "lost": 0, "intern_gone": false}
	if String(p["check"]) == "intern":
		var c := _hire_nephew(f)
		if not c:
			r["s"] = "declined"
			r["until"] = state.tick + Defs.HO_SHOW_TICKS
			_put(f, r)
			return
		r["x"] = c.id
	_put(f, r)
	if not sim.keepers.has(f):
		sim.notice(f, "Request accepted: %s. Head Office is watching." % r["title"])


func _hire_nephew(f: int) -> Creature:
	sim._ensure_rooms()
	if sim.portals[f].is_empty():
		return null
	var at: Vector2i = sim.portals[f][rng.randi_range(0, sim.portals[f].size() - 1)]
	var c := sim.spawn_creature(Defs.Creature.GOBLIN, f, at)
	sim.drama.set_profile(c, NEPHEWS[rng.randi_range(0, NEPHEWS.size() - 1)], "Intern (the Regional Manager's nephew)",
		["drama_queen"], {"intern": true})
	sim.ai.brain(c)["mood"] = 70.0
	sim.emit({"t": GameState.Ev.FX, "fx": "portal_spawn", "id": c.id, "p": at})
	sim.notice(f, "%s, the Regional Manager's nephew, has arrived for his internship. Keep him happy. And alive." % c.pname,
		"", "", state.grid.idx(at))
	return c


# --- Checks -------------------------------------------------------------------------------------

func _tick_request(f: int, cur: Dictionary) -> void:
	var s := String(cur["s"])
	if s == "offer":
		if state.tick >= int(cur["until"]):
			var r := cur.duplicate(true)
			r["s"] = "declined"
			r["until"] = state.tick + Defs.HO_SHOW_TICKS
			_put(f, r)
			if not sim.keepers.has(f):
				sim.notice(f, "Head Office took your silence as a no.")
		return
	if s != "active":
		if state.tick >= int(cur["until"]):
			_put(f, {})
		return
	if not state.factions[f].alive:
		_put(f, {})
		return
	var res := _progress(f, cur)
	var prog := int(res[0])
	var verdict := String(res[1])
	if verdict == "" and state.tick >= int(cur["until"]):
		verdict = String(res[2])
	if verdict == "" and prog == int(cur["prog"]):
		return
	var r := cur.duplicate(true)
	r["prog"] = prog
	if verdict != "":
		_resolve(f, r, verdict == "won")
	else:
		_put(f, r)


## [progress, verdict now ("won", "lost" or ""), verdict at the deadline].
func _progress(f: int, r: Dictionary) -> Array:
	var fac := state.factions[f]
	var goal := int(r["goal"])
	var n: Dictionary = _count[f]
	match String(Defs.REQUEST_PROPS[r["id"]]["check"]):
		"gold":
			return [fac.gold, "won" if fac.gold >= goal else "", "lost"]
		"souls":
			return [fac.souls, "won" if fac.souls >= goal else "", "lost"]
		"tiles":
			var v := sim.owned_count[f] - int(r["base"])
			return [v, "won" if v >= goal else "", "lost"]
		"research":
			var v := fac.research - int(r["base"])
			return [v, "won" if v >= goal else "", "lost"]
		"hired":
			var v := sim.rules.get_stat(f, "hired") - int(r["base"])
			return [v, "won" if v >= goal else "", "lost"]
		"room":
			var v := sim.rooms_of(f, int(r["x"])) - int(r["base"])
			return [v, "won" if v >= goal else "", "lost"]
		"fired":
			var v := int(n.get("fired", 0))
			return [v, "won" if v >= goal else "", "lost"]
		"slaps":
			var v := int(n.get("slaps", 0))
			return [v, "won" if v >= goal else "", "lost"]
		"ko_rival":
			var v := int(n.get("kos", 0))
			return [v, "won" if v >= goal else "", "lost"]
		"meeting":
			var v := _in_meeting(f)
			return [v, "won" if v >= goal else "", "lost"]
		"no_strike":
			for c: Creature in state.creatures.values():
				if c.faction == f and c.state == Defs.CState.STRIKE:
					return [0, "lost", "lost"]
			return [0, "", "won"]
		"no_slap":
			return [0, "lost" if int(n.get("slaps", 0)) > 0 else "", "won"]
		"no_loss":
			return [0, "lost" if int(n.get("lost", 0)) > 0 else "", "won"]
		"intern":
			var c := state.get_creature(int(r["x"]))
			if n.get("intern_gone", false) or not c or c.faction != f:
				return [0, "lost", "lost"]
			return [0, "", "won"]
		"mood":
			var staff := _staff(f)
			var total := 0
			for c in staff:
				total += c.mood
			var avg := total / maxi(1, staff.size())
			return [avg, "", "won" if avg >= goal and not staff.is_empty() else "lost"]
	return [0, "", "lost"]


func _in_meeting(f: int) -> int:
	var n := 0
	for c: Creature in state.creatures.values():
		if c.faction != f or not state.grid.in_bounds(c.tile) or state.grid.get_room(c.tile) != Defs.Room.CONFERENCE:
			continue
		var b: Dictionary = sim.ai.brains.get(c.id, {})
		if not b.is_empty() and int(b["job"].get("type", -1)) == RoomRules.JOB_MEETING and not c.is_moving(state.tick):
			n += 1
	return n


func _resolve(f: int, r: Dictionary, won: bool) -> void:
	r["s"] = "won" if won else "lost"
	r["until"] = state.tick + Defs.HO_SHOW_TICKS
	var what := ""
	if won:
		what = _pay(f, r["reward"])
	else:
		what = _punish(f, r["penalty"])
	r["result"] = what
	_put(f, r)
	if String(Defs.REQUEST_PROPS[r["id"]]["check"]) == "intern":
		_intern_leaves(f, r, won)
	sim.emit({"t": GameState.Ev.FX, "fx": "ho_won" if won else "ho_failed", "f": f, "p": state.factions[f].heart})
	if won:
		sim.notice(f, "Request met: %s. Head Office is pleased. %s." % [r["title"], what], "", "ho_won")
	else:
		sim.notice(f, "Request failed: %s. %s." % [r["title"], what], "", "ho_failed")


func _intern_leaves(f: int, r: Dictionary, won: bool) -> void:
	var c := state.get_creature(int(r["x"]))
	if not c or c.faction != f:
		return
	if won:
		sim.notice(f, "%s's internship is over. He'll give you a glowing review. He'll also tell his uncle about the lava." % c.pname)
	sim.despawn_creature(c, "quit")


## Pay a reward; returns how the memo words it.
func _pay(f: int, rw: Array) -> String:
	var fac := state.factions[f]
	var n := int(rw[1])
	match String(rw[0]):
		"gold":
			sim.set_resources(f, fac.gold + n, fac.souls)
			return "+%d gold" % n
		"souls":
			sim.set_resources(f, fac.gold, fac.souls + n)
			return "+%d souls" % n
		"research":
			sim.add_stock(f, fac.research + n, fac.craft)
			return "+%d research" % n
		"audit_delay":
			if state.next_wave > state.tick and f in sim.heroes.targets:
				sim.emit({"t": GameState.Ev.WAVE, "n": state.wave, "next": state.next_wave + n * Defs.TICK_RATE})
				return "The next audit is %d seconds later" % n
			return _pay(f, ["souls", 150])
		"free_hire":
			sim._ensure_rooms()
			var kinds := sim.recruit_candidates(f)
			if kinds.is_empty() or sim.portals[f].is_empty():
				return _pay(f, ["gold", 500])
			var at: Vector2i = sim.portals[f][rng.randi_range(0, sim.portals[f].size() - 1)]
			var c := sim.spawn_creature(kinds[rng.randi_range(0, kinds.size() - 1)], f, at, 2)
			sim.rules.add(f, "hired")
			sim.emit({"t": GameState.Ev.FX, "fx": "portal_spawn", "id": c.id, "p": at})
			return "%s joins your branch, on Head Office's dime" % OfficeDrama.someone(c)
	return ""


## Apply a penalty; returns how the memo words it.
func _punish(f: int, pn: Array) -> String:
	var fac := state.factions[f]
	var n := int(pn[1])
	match String(pn[0]):
		"pay_cut":
			var cut := mini(fac.gold, maxi(100, fac.gold * n / 100))
			sim.set_resources(f, fac.gold - cut, fac.souls)
			return "Head Office docked %d gold" % cut
		"mood_hit":
			for c in _staff(f):
				sim.ai.change_mood(c, -n)
			return "The staff heard about it. Morale -%d" % n
		"surprise_audit":
			if state.next_wave > state.tick and f in sim.heroes.targets:
				var at := state.tick + maxi(n * Defs.TICK_RATE, Defs.WAVE_WARNING_TICKS + Defs.TICK_RATE)
				if at < state.next_wave:
					sim.emit({"t": GameState.Ev.WAVE, "n": state.wave, "next": at})
				return "Heaven was tipped off: an audit is on its way"
			return _punish(f, ["pay_cut", 15])
		"restructuring":
			var staff := _staff(f)
			var pick: Creature = null
			for c in staff:
				if c.career.has("intern"):
					continue
				if not pick or c.level < pick.level or (c.level == pick.level and c.id > pick.id):
					pick = c
			if not pick:
				return _punish(f, ["pay_cut", 15])
			sim.drama.set_profile(pick, pick.pname, pick.ptitle, pick.traits, {"cut": true})
			var who := OfficeDrama.who(pick)
			sim.emit({"t": GameState.Ev.FX, "fx": "drama_fired", "id": pick.id, "p": pick.tile, "f": f})
			sim.despawn_creature(pick, "quit")
			return "Restructuring: Head Office let %s go. Synergies" % who
	return ""


# --- Hooks ----------------------------------------------------------------------------------

func on_slap(c: Creature) -> void:
	if c.faction >= 0 and c.faction < _count.size() and _active(c.faction):
		_count[c.faction]["slaps"] = int(_count[c.faction].get("slaps", 0)) + 1


func on_fired(c: Creature) -> void:
	if c.faction >= 0 and c.faction < _count.size() and _active(c.faction):
		_count[c.faction]["fired"] = int(_count[c.faction].get("fired", 0)) + 1


## A creature left (Simulation.despawn_creature): staff that died or quit count as lost.
func on_despawn(c: Creature, reason: String) -> void:
	var f := c.faction
	if f < 0 or f >= _count.size() or not _active(f):
		return
	var r: Dictionary = state.requests[f]
	if int(r.get("x", -1)) == c.id and String(r["id"]) == "nephew":
		_count[f]["intern_gone"] = true
	if (reason == "quit" or reason == "death") and Defs.creature_prop(c.kind, "needs") and not c.career.get("fired", false) \
			and not c.career.has("cut"):
		_count[f]["lost"] = int(_count[f].get("lost", 0)) + 1


## Ev.OWNER (before it applies): a poached creature is lost to its old keeper.
func on_owner(ev: Dictionary) -> void:
	var c := state.get_creature(int(ev["id"]))
	if c:
		on_despawn(c, "quit")


## MatchRules.on_creature_beaten: knock-outs of the rival a "beat_rival" request names.
func on_beaten(victim: Creature, by: Creature) -> void:
	var f := by.faction
	if f < 0 or f >= _count.size() or not _active(f):
		return
	var r: Dictionary = state.requests[f]
	if String(r["id"]) == "beat_rival" and int(r["x"]) == victim.faction:
		_count[f]["kos"] = int(_count[f].get("kos", 0)) + 1


func _active(f: int) -> bool:
	return state.requests.has(f) and String(state.requests[f]["s"]) == "active"
