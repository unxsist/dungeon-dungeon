class_name CorpEvents
extends RefCounted
## Host-only: company-wide corporate events (Defs.CORP_EVENT_PROPS), for every keeper at once.
##
## One every CORP_GAP_MIN..MAX ticks (the first after CORP_FIRST_TICKS) when state.corp_next >= 0.
## Each is announced CORP_WARN_TICKS ahead (Ev.CORP with a start in the future, a narrator line
## "corp_<id>") so you can get ready, runs for its "secs" and then reports how it went.
##   fire_drill     staff walk to the Boss's office and wait; at the end, those who made it cheer
##                  up and the ones who didn't (awake, not fighting) get written up (mood)
##   office_party   mood rises; half the time staff hang out in the Break Room instead of working,
##                  where the snacks are free and endless
##   black_friday   gold from veins and gem seams counts double
##   casual_friday  everyone moves faster and is a little happier
##   power_cut      nobody can work in the Library or the Workshop
##   team_retreat   up to 4 fighters per keeper go to the minibus stop (a portal) and level up there
##   hellhound_day  two visiting hellhound puppies per keeper; staff are happier; they go home after
##   inspection     a single angel inspector at each audited keeper's Pearly Gate
##   quarter_end    wages are due now, but Head Office matches half the gold mined during the push
## Creature behaviour hooks into CreatureAI._decide_needs (decide), step_ticks (speed_mult) and
## mining (gold_mult).

## Per event: [title, memo (the announcement notice, after the title), banner subtitle, icon].
const INFO := {
	"fire_drill": ["Fire Drill", "in 10 seconds. All staff to the Boss's office. Imps are contractors: they keep digging.",
		"All staff to the Boss's office. Stragglers get written up", "ev_fire_drill"],
	"office_party": ["Office Party", "in 10 seconds. Attendance is mandatory, fun is mandatory, snacks are free.",
		"Mood up, work down. The Break Room is the place to be", "ev_office_party"],
	"black_friday": ["Black Friday", "in 10 seconds. Every nugget of gold mined counts double. Dig like you mean it.",
		"Mined gold counts double!", "ev_black_friday"],
	"casual_friday": ["Casual Friday", "in 10 seconds. The dress code is suspended. Please don't.",
		"No ties: everyone moves faster and feels better", "ev_casual_friday"],
	"power_cut": ["Power Cut", "in 10 seconds. Somebody plugged in a third kettle: the Library and the Workshop will go dark.",
		"No work in the Library or the Workshop", "ev_power_cut"],
	"team_retreat": ["Team-Building Retreat", "in 10 seconds. Some of your fighters will be away doing trust falls at the minibus stop.",
		"Fighters train at your portal: XP up, defence down", "ev_retreat"],
	"hellhound_day": ["Bring Your Hellhound to Work Day", "in 10 seconds. Two visiting puppies per branch. Keep them away from the shredder.",
		"Puppies! Staff are happier while they visit", "ev_hellhound_day"],
	"inspection": ["Surprise Inspection", "in 10 seconds. Heaven is sending a single inspector. It is never just one inspector. (It is, this time.)",
		"One angel inspector at your Pearly Gate", "ev_inspection"],
	"quarter_end": ["Quarter-End Push", "in 10 seconds. Wages are due early, but Head Office matches half of the gold you mine during the push.",
		"Wages due now. Head Office matches half the gold you mine", "ev_quarter_end"],
}

var sim: Simulation
var state: GameState
## Host-only bookkeeping of the running event.
var _hounds: Array[int] = []
var _retreat: Dictionary = {}  # creature id -> spot (Vector2i)
var _qe_gold: Array[int] = []
var _last := ""
var _before_last := ""  # the one before: no event comes back within two
var _started := false
## Campaign: random events were on when this event was announced (a scripted event in a mission
## without random events must not switch them on when it ends).
var _resume := true


func _init(simulation: Simulation) -> void:
	sim = simulation
	state = sim.state


static func title(e: String) -> String:
	return String(INFO[e][0]) if INFO.has(e) else e.capitalize()


static func memo(e: String) -> String:
	return String(INFO[e][1]) if INFO.has(e) else ""


static func subtitle(e: String) -> String:
	return String(INFO[e][2]) if INFO.has(e) else ""


static func icon(e: String) -> String:
	return String(INFO[e][3]) if INFO.has(e) else "clock"


## Is event e running right now (announced events don't count until they start)?
static func running(s: GameState, e: String = "") -> bool:
	return s.corp_event != "" and s.tick >= s.corp_start and s.tick < s.corp_until and (e == "" or s.corp_event == e)


func tick() -> void:
	var t := state.tick
	if state.corp_event != "":
		if not _started and t > state.corp_start + 1:
			_started = true  # resumed mid-event (a loaded game): its start already happened
		elif not _started and t >= state.corp_start:
			_started = true
			_begin(state.corp_event)
		elif _started and t >= state.corp_until:
			_end(state.corp_event)
		elif _started and t % Defs.TICK_RATE == 0:
			_each_second(state.corp_event)
		return
	if state.corp_next >= 0 and t >= state.corp_next - Defs.CORP_WARN_TICKS:
		announce(_pick(), Defs.CORP_WARN_TICKS)


## Announce event e, starting in `lead` ticks (dev scenarios and tests use lead 0). say: the
## narrator line to use instead of "corp_<e>" (campaign missions have their own).
func announce(e: String, lead: int = Defs.CORP_WARN_TICKS, say: String = "") -> void:
	if e == "" or not Defs.CORP_EVENT_PROPS.has(e):
		return
	if state.corp_event != "" and _started:
		_end(state.corp_event)
	if state.corp_event == "":
		_resume = state.corp_next >= 0
	var start := state.tick + lead
	var secs: int = Defs.CORP_EVENT_PROPS[e]["secs"]
	_started = false
	_before_last = _last
	_last = e
	sim.emit({"t": GameState.Ev.CORP, "e": e, "s": start, "u": start + secs * Defs.TICK_RATE, "n": -1})
	sim.emit({"t": GameState.Ev.FX, "fx": "corp_warning", "e": e, "s": start})
	for f in _alive():
		sim.notice(f, "MEMO from Head Office: %s %s" % [title(e), memo(e)], "", say if say != "" else "corp_" + e)
	if lead <= 0:
		_started = true
		_begin(e)


## A random event, weighted, never one of the last two, only ones that make sense now.
func _pick() -> String:
	var options: Array[String] = []
	var total := 0
	for e: String in Defs.CORP_EVENT_PROPS:
		var p: Dictionary = Defs.CORP_EVENT_PROPS[e]
		if e == _last or e == _before_last or (p.get("heroes", false) and (state.next_wave < 0 or sim.heroes.invaded_alive().is_empty())):
			continue
		options.append(e)
		total += int(p["weight"])
	var r := sim.rng.randi_range(0, maxi(0, total - 1))
	for e in options:
		r -= int(Defs.CORP_EVENT_PROPS[e]["weight"])
		if r < 0:
			return e
	return options[0] if not options.is_empty() else "office_party"


func _alive() -> Array[int]:
	var out: Array[int] = []
	for fac in state.factions:
		if fac.alive:
			out.append(fac.id)
	return out


func _prop(e: String, key: String, default: Variant = null) -> Variant:
	return Defs.CORP_EVENT_PROPS[e].get(key, default)


## Keeper staff (not imps, not heroes, not neutrals) that can take part right now.
func _staff(f: int = -1) -> Array[Creature]:
	var out: Array[Creature] = []
	var ids := state.creatures.keys()
	ids.sort()
	for id: int in ids:
		var c: Creature = state.creatures[id]
		if c.faction < 0 or c.faction >= state.factions.size() or (f >= 0 and c.faction != f) \
				or not Defs.creature_prop(c.kind, "needs") or Defs.is_hero(c.kind):
			continue
		out.append(c)
	return out


static func _busy(c: Creature) -> bool:
	return c.state == Defs.CState.HELD or c.state == Defs.CState.DOWN or c.state == Defs.CState.CARRIED


func _in_combat(c: Creature) -> bool:
	var jt: int = sim.ai.brain(c)["job"].get("type", -1)
	return jt == CreatureAI.Job.COMBAT or jt == CreatureAI.Job.FLEE


# --- Start, every second, end ---------------------------------------------------------------

func _begin(e: String) -> void:
	sim.emit({"t": GameState.Ev.FX, "fx": "corp_start", "e": e})
	var ai := sim.ai
	match e:
		"fire_drill", "office_party":
			# Everyone drops what they are doing (sleepers sleep through it).
			for c in _staff():
				if not _busy(c) and c.state != Defs.CState.SLEEP and not _in_combat(c):
					var b := ai.brain(c)
					ai.drop_job(c, b)
					b.erase("assigned")
					b["wait"] = c.id % 6
		"power_cut":
			var rooms: Array = _prop(e, "rooms", [])
			for c in _staff():
				var b := ai.brain(c)
				if b["job"].get("type", -1) == CreatureAI.Job.WORK and state.grid.get_room(c.tile) in rooms:
					ai._finish_job(c, b)
					b.erase("assigned")
					sim.emit({"t": GameState.Ev.FX, "fx": "complain", "id": c.id, "p": c.tile, "why": "power_cut"})
		"team_retreat":
			_retreat.clear()
			for f in _alive():
				var spot := _minibus_stop(f)
				if spot.x < 0:
					continue
				var n := 0
				for c in _staff(f):
					if n >= int(_prop(e, "max", 4)) or _busy(c) or c.state == Defs.CState.SLEEP or _in_combat(c) \
							or not sim.spells.is_fighter(c.kind):
						continue
					_retreat[c.id] = spot
					var b := ai.brain(c)
					ai.drop_job(c, b)
					b.erase("assigned")
					b["wait"] = 0
					n += 1
				if n > 0:
					sim.notice(f, "%d of your fighters left for the team-building retreat. Back in %d seconds, hopefully bonded." % [
						n, int(_prop(e, "secs"))], "", "", state.grid.idx(spot))
		"hellhound_day":
			_hounds.clear()
			for f in _alive():
				for n in int(_prop(e, "hounds", 2)):
					var p := _free_spot_near(state.factions[f].heart, 2 + n)
					if p.x < 0:
						continue
					var hound := sim.spawn_creature(Defs.Creature.HELLHOUND, f, p)
					_hounds.append(hound.id)
					var hb := ai.brain(hound)
					hb["owed"] = 0
					sim.emit({"t": GameState.Ev.FX, "fx": "portal_spawn", "id": hound.id, "p": p})
		"inspection":
			if state.next_wave >= 0:
				var level := clampi(1 + state.wave / 2, 1, Defs.MAX_LEVEL)
				for f in sim.heroes.invaded_alive():
					var gate := sim.heroes.gate_for(f)
					if gate.x < 0:
						continue
					var h := sim.spawn_creature(Defs.Creature.ANGEL, Defs.HEROES, gate, level)
					ai.brain(h)["wait"] = 6
					sim.emit({"t": GameState.Ev.FX, "fx": "hero_arrive", "id": h.id, "p": gate, "kind": h.kind})
					sim.notice(f, "Surprise inspection! An angel inspector came through your Pearly Gate. Make it a short visit.",
						"", "", state.grid.idx(gate))
				sim.heroes.field_dirty = true
		"quarter_end":
			_qe_gold.clear()
			for c: Creature in state.creatures.values():
				var wage: int = Defs.cprop(c.kind, "wage", 0)
				if wage > 0 and c.faction >= 0 and c.faction < state.factions.size():
					ai.add_owed(c, wage)
			for f in state.factions.size():
				_qe_gold.append(sim.rules.get_stat(f, "gold"))
				if state.factions[f].alive:
					var unpaid := sim._pay_staff(f)
					if unpaid > 0:
						sim.notice(f, "Quarter-end: wages paid early, but %d staff could not be paid!" % unpaid, "", "payday_unpaid")


func _each_second(e: String) -> void:
	var ai := sim.ai
	match e:
		"office_party", "casual_friday", "hellhound_day":
			var m: float = _prop(e, "mood_per_sec", 0.0)
			for c in _staff():
				if c.state != Defs.CState.SLEEP and not _busy(c):
					ai.change_mood(c, m)
			if e == "office_party" and state.tick % (3 * Defs.TICK_RATE) == 0:
				# Free snacks: the vending machines are on the house.
				var g := state.grid
				for i in sim.tiles_of_room(Defs.Room.BREAK_ROOM):
					if g.room_val[i] < Defs.SNACKS_PER_TILE:
						sim.emit({"t": GameState.Ev.ROOM, "p": g.pos(i), "r": Defs.Room.BREAK_ROOM, "v": Defs.SNACKS_PER_TILE})
		"team_retreat":
			for id: int in _retreat.keys():
				var c := state.get_creature(id)
				if not c or _busy(c):
					continue
				if CreatureAI.cheb(c.tile, _retreat[id]) <= 2:
					sim.combat.gain_xp(c, int(_prop(e, "xp_per_sec", 8)))


func _end(e: String) -> void:
	var ai := sim.ai
	var summary := {}
	match e:
		"fire_drill":
			for f in _alive():
				var ok := 0
				var bad := 0
				var heart := state.factions[f].heart
				for c in _staff(f):
					if _busy(c) or c.state == Defs.CState.SLEEP or _in_combat(c):
						continue
					if CreatureAI.cheb(c.tile, heart) <= 3:
						ok += 1
						ai.change_mood(c, float(_prop(e, "good_mood", 6.0)))
					else:
						bad += 1
						ai.change_mood(c, float(_prop(e, "bad_mood", -12.0)))
						sim.emit({"t": GameState.Ev.FX, "fx": "complain", "id": c.id, "p": c.tile, "why": "written_up"})
				if ok + bad > 0:
					summary[f] = "Fire drill over: %d of %d staff made it to the assembly point.%s" % [ok, ok + bad,
						" The rest were written up (mood down)." if bad > 0 else " Exemplary. Nobody burned."]
		"hellhound_day":
			for id in _hounds:
				var c := state.get_creature(id)
				if c and c.state != Defs.CState.HELD:
					sim.despawn_creature(c, "home")
			_hounds.clear()
		"team_retreat":
			_retreat.clear()
		"quarter_end":
			for f in _alive():
				var mined := sim.rules.get_stat(f, "gold") - (_qe_gold[f] if f < _qe_gold.size() else 0)
				var bonus := int(mined * float(_prop(e, "match", 0.5))) + int(_prop(e, "bonus", 150))
				var got := sim.deposit_gold(f, bonus)
				if got > 0:
					sim.emit({"t": GameState.Ev.FX, "fx": "coins", "id": -1, "p": state.factions[f].heart, "amount": got})
				summary[f] = "Quarter closed! Head Office matched your push: +%d gold bonus." % got
	_started = false
	var gap := sim.rng.randi_range(Defs.CORP_GAP_MIN, Defs.CORP_GAP_MAX)
	sim.emit({"t": GameState.Ev.CORP, "e": "", "s": 0, "u": 0, "n": state.tick + gap if _resume else -1})
	sim.emit({"t": GameState.Ev.FX, "fx": "corp_end", "e": e})
	for f in _alive():
		sim.notice(f, String(summary.get(f, "%s is over. Back to work." % title(e))), "", "")


# --- Creature hooks ------------------------------------------------------------------------

## CreatureAI._decide_needs: an event decides what staff do next. True if it gave c a job.
func decide(c: Creature, b: Dictionary) -> bool:
	if state.corp_event == "" or not _started or c.faction < 0 or c.faction >= state.factions.size():
		return false
	var ai := sim.ai
	var g := state.grid
	var f := c.faction
	match state.corp_event:
		"fire_drill":
			var heart := state.factions[f].heart
			if CreatureAI.cheb(c.tile, heart) <= 3:
				ai._set_state(c, Defs.CState.IDLE)
				b["wait"] = 20 + c.id % 9
				return true
			# Spread out over the office: each picks its own spot on the assembly grid.
			var job := ai._find(c, func(q: Vector2i, i: int) -> bool:
				return g.room[i] == Defs.Room.HEART and g.owner[i] == f + 1 and posmod(q.x * 3 + q.y * 5 + c.id, 4) == 0)
			if job.is_empty():
				job = ai._find(c, func(_q: Vector2i, i: int) -> bool:
					return g.room[i] == Defs.Room.HEART and g.owner[i] == f + 1)
			if job.is_empty() or job["path"].is_empty():
				return false
			job["type"] = CreatureAI.Job.RALLY
			ai._assign(b, job)
			return true
		"office_party":
			if sim.rooms_of(f, Defs.Room.BREAK_ROOM) == 0 or sim.rng.randf() >= float(_prop("office_party", "party", 0.5)):
				return false
			if g.get_room(c.tile) == Defs.Room.BREAK_ROOM and g.is_owned_by(c.tile, f):
				ai._set_state(c, Defs.CState.IDLE)
				b["wait"] = 30 + c.id % 20
				return true
			var job := ai._find(c, func(_q: Vector2i, i: int) -> bool:
				return g.room[i] == Defs.Room.BREAK_ROOM and g.owner[i] == f + 1)
			if job.is_empty():
				return false
			job["type"] = CreatureAI.Job.WANDER
			ai._assign(b, job)
			return true
		"power_cut":
			var room: int = Defs.cprop(c.kind, "work_room", Defs.Room.NONE)
			if not room in _prop("power_cut", "rooms", []) or b["energy"] < Defs.ENERGY_LOW or b["food"] < Defs.FOOD_LOW:
				return false
			b.erase("assigned")
			# Nothing to do in the dark: they mill about (wandering) instead of working.
			ai._start_wander(c, b, 4)
			return true
		"team_retreat":
			if not _retreat.has(c.id):
				return false
			var spot: Vector2i = _retreat[c.id]
			if CreatureAI.cheb(c.tile, spot) <= 2:
				ai._set_state(c, Defs.CState.TRAIN, spot)
				b["wait"] = 20
				return true
			var job := ai._find(c, func(q: Vector2i, _i: int) -> bool: return CreatureAI.cheb(q, spot) <= 1)
			if job.is_empty():
				_retreat.erase(c.id)
				return false
			job["type"] = CreatureAI.Job.RALLY
			ai._assign(b, job)
			return true
	return false


## Movement speed multiplier (Casual Friday).
func speed_mult(c: Creature) -> float:
	if state.corp_event == "casual_friday" and _started and c.faction >= 0 and c.faction < state.factions.size():
		return float(_prop("casual_friday", "speed", 1.25))
	return 1.0


## Gold multiplier for mining (Black Friday).
func gold_mult() -> float:
	var k := sim.mutators.gold_mult() if sim.mutators else 1.0  # REPLAY: Budget Cuts
	if state.corp_event == "black_friday" and _started:
		return float(_prop("black_friday", "gold", 2.0)) * k
	return k


# --- Helpers --------------------------------------------------------------------------------

## Where the team-building minibus picks fighters up: the keeper's portal nearest its Boss
## (or the Boss's office).
func _minibus_stop(f: int) -> Vector2i:
	var g := state.grid
	var heart := state.factions[f].heart
	var best := Vector2i(-1, -1)
	var best_d := 1 << 30
	for i in g.kind.size():
		if g.kind[i] == Defs.Tile.PORTAL and g.owner[i] == f + 1:
			var d := CreatureAI.cheb(g.pos(i), heart)
			if d < best_d:
				best_d = d
				best = g.pos(i)
	if best.x < 0:
		best = _free_spot_near(heart, 2)
	return best


## A walkable own tile around p at ring distance r (or closer).
func _free_spot_near(p: Vector2i, r: int) -> Vector2i:
	var g := state.grid
	for rr in range(r, 0, -1):
		for dy in range(-rr, rr + 1):
			for dx in range(-rr, rr + 1):
				if maxi(absi(dx), absi(dy)) != rr:
					continue
				var q := p + Vector2i(dx, dy)
				if g.is_walkable(q) and g.get_kind(q) != Defs.Tile.HEART:
					return q
	return Vector2i(-1, -1)
