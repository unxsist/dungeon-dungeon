class_name StaffRoles
extends RefCounted
## Host-only work roles of the new employees (STAFF part). CreatureAI calls in through a few
## hooks (decide_first, decide_work, work, release, work_output); jobs are CreatureAI.Job.STAFF
## with a "role":
##
##   Legal Counsel (Vampire) ... works the HR Office: speeds up onboarding of headhunted staff;
##                               with nobody to onboard it sues the richest rival keeper (gold).
##   Middle Manager (Minotaur) . micromanages: staff within his aura work faster (Spells.work_mult)
##                               but lose mood. Working the Conference Room he calls meetings
##                               ("meeting" role): idle colleagues sit in and cheer up.
##   IT Support (Gremlin) ...... "service": re-arms fired or condemned traps and patches doors;
##                               dropped in a rival's territory, "hack": takes out their traps
##                               and doors. Otherwise researches in the Server Room.
##   Temp Worker (Skeleton) .... no wages, food or sleep; "temp": works any producing room; its
##                               contract (creature effect "contract") runs out and it crumbles.
##                               Made by Shredding & Recycling through Simulation.spawn_temp().

## Rooms a temp can fill in at, and what a shift there yields.
const TEMP_ROOMS := {
	Defs.Room.LIBRARY: "research", Defs.Room.WORKSHOP: "craft", Defs.Room.TREASURY: "gold", Defs.Room.SERVER: "research",
}

var sim: Simulation
var state: GameState
## Creature id -> id of the Middle Manager micromanaging it (rebuilt every second).
var micro: Dictionary = {}
## Trap/door tile -> id of the Gremlin servicing or hacking it.
var _it_busy: Dictionary = {}
## Temps whose contract was set (id -> true).
var _temps: Dictionary = {}


func _init(simulation: Simulation) -> void:
	sim = simulation
	state = sim.state


func tick() -> void:
	if state.tick % Defs.TICK_RATE != 0:
		return
	_micromanage()
	_check_contracts()


# --- Hooks ---------------------------------------------------------------------------------

## Spells.work_mult factor: micromanaged staff work faster.
func work_mult(c: Creature) -> float:
	return Defs.MICRO_WORK if micro.has(c.id) else 1.0


## CreatureAI._decide_needs, right after rallies and raids: temps decide everything here.
func decide_first(c: Creature, b: Dictionary) -> bool:
	if not Defs.cprop(c.kind, "temp", false):
		return false
	var g := state.grid
	var f := c.faction
	var ai := sim.ai
	var job := ai._find(c, func(_p: Vector2i, i: int) -> bool:
		return g.owner[i] == f + 1 and TEMP_ROOMS.has(g.room[i]) and not ai.work_reserved.has(i))
	if job.is_empty() or job["path"].size() > 40:
		ai._start_wander(c, b, 5)
		return true
	ai.work_reserved[g.idx(job["stand"])] = c.id
	job["type"] = CreatureAI.Job.STAFF
	job["role"] = "temp"
	ai._assign(b, job)
	return true


## CreatureAI._decide_needs, before the work shift: IT Support's rounds.
func decide_work(c: Creature, b: Dictionary) -> bool:
	if not Defs.cprop(c.kind, "it_support", false) or b["mood"] < Defs.MOOD_FIGHT:
		return false
	var g := state.grid
	var here := g.owner[g.idx(c.tile)] - 1
	if here >= 0 and here != c.faction:
		if _it_job(c, b, sim.traps.hackable(c.faction), "hack"):
			return true
	return _it_job(c, b, sim.traps.service_list(c.faction), "service")


## Job.STAFF, run when the creature reached the end of its path.
func work(c: Creature, b: Dictionary, job: Dictionary) -> void:
	match String(job.get("role", "")):
		"meeting":
			_work_meeting(c, b, job)
		"temp":
			_work_temp(c, b, job)
		"service", "hack":
			_work_it(c, b, job)
		_:
			sim.ai._finish_job(c, b)


## CreatureAI.drop_job: free what the job held.
func release(c: Creature, job: Dictionary) -> void:
	match String(job.get("role", "")):
		"meeting", "temp":
			sim.ai._release(sim.ai.work_reserved, state.grid.idx(job["stand"]), c.id)
		"service", "hack":
			var p: Vector2i = job.get("trap", CreatureAI.NO_TILE)
			if int(_it_busy.get(p, -1)) == c.id:
				_it_busy.erase(p)


## CreatureAI._work_shift, once a second, for the new outputs ("legal", "meeting").
func work_output(c: Creature, b: Dictionary, output: String, rate: int) -> void:
	match output:
		"legal":
			_legal(c, b, rate)
		"meeting":
			if b["work"] % Defs.MEETING_CALL_TICKS == Defs.TICK_RATE:
				call_meeting(c)


# --- Temps -----------------------------------------------------------------------------------

## A Temp Worker clocks in at p for keeper f (Shredding & Recycling calls this through
## Simulation.spawn_temp). Returns its id, or -1 when the keeper has MAX_TEMPS already.
func spawn_temp(f: int, p: Vector2i) -> int:
	if f < 0 or f >= state.factions.size() or not state.factions[f].alive \
			or state.count_creatures(f, Defs.Creature.SKELETON) >= Defs.MAX_TEMPS:
		return -1
	var c := sim.spawn_creature(Defs.Creature.SKELETON, f, p)
	_temps[c.id] = true
	sim.emit({"t": GameState.Ev.EFFECT, "id": c.id, "e": "contract", "u": state.tick + Defs.TEMP_CONTRACT_TICKS})
	sim.emit({"t": GameState.Ev.FX, "fx": "temp_hired", "id": c.id, "p": p, "f": f})
	sim.rules.add(f, "hired")
	sim.notice(f, "A Temp Worker clocked in from Shredding & Recycling. Contract: %d minutes, no pay, no snacks." % \
		(Defs.TEMP_CONTRACT_TICKS / Defs.TICK_RATE / 60), "temp_hired", "", state.grid.idx(p))
	return c.id


func _check_contracts() -> void:
	var ids := state.creatures.keys()
	ids.sort()
	for id: int in ids:
		var c: Creature = state.creatures.get(id)
		if not c or not Defs.cprop(c.kind, "temp", false) or c.state == Defs.CState.HELD:
			continue
		var until := state.arsenal.effect_until(id, "contract")
		if not _temps.has(id) and until == 0:
			# A temp from elsewhere (a test, a scenario): start its contract now.
			_temps[id] = true
			sim.emit({"t": GameState.Ev.EFFECT, "id": id, "e": "contract", "u": state.tick + Defs.TEMP_CONTRACT_TICKS})
		elif until <= state.tick:
			crumble(c, "Contract expired")


## A temp falls apart (contract over, or knocked out: there is nothing left to rescue).
func crumble(c: Creature, why: String) -> void:
	_temps.erase(c.id)
	if c.faction >= 0 and c.faction < state.factions.size():
		sim.notice(c.faction, "%s: a Temp Worker crumbled to dust. HR thanks it for its service." % why, "temp_crumble", "",
			state.grid.idx(c.tile), 30 * Defs.TICK_RATE)
	sim.despawn_creature(c, "crumble")


func _work_temp(c: Creature, b: Dictionary, job: Dictionary) -> void:
	var g := state.grid
	var p: Vector2i = job["stand"]
	var room := g.get_room(p)
	if c.tile != p or not TEMP_ROOMS.has(room) or not g.is_owned_by(p, c.faction):
		sim.ai._finish_job(c, b)
		return
	if c.state != Defs.CState.WORK:
		sim.ai._set_state(c, Defs.CState.WORK, p)
		b["work"] = 0
	b["work"] += 1
	if b["work"] % Defs.TEMP_WORK_TICKS == 0:
		var fac := state.factions[c.faction]
		match String(TEMP_ROOMS[room]):
			"research":
				sim.add_stock(c.faction, fac.research + 1, fac.craft)
			"craft":
				sim.add_stock(c.faction, fac.research, fac.craft + 1)
			"gold":
				sim.deposit_gold(c.faction, 2)
	if b["work"] >= Defs.WORK_SHIFT_TICKS:
		sim.ai._finish_job(c, b)


# --- Middle Manager ------------------------------------------------------------------------

func _micromanage() -> void:
	micro.clear()
	var ids := state.creatures.keys()
	ids.sort()
	for id: int in ids:
		var m: Creature = state.creatures[id]
		var r := int(Defs.cprop(m.kind, "micro", 0))
		if r <= 0 or Defs.is_hero(m.kind) or m.state in [Defs.CState.SLEEP, Defs.CState.HELD, Defs.CState.DOWN, Defs.CState.CARRIED] \
				or sim.abilities.stunned(m):
			continue
		var victims: Array[Creature] = []
		for oid: int in ids:
			var o: Creature = state.creatures[oid]
			if o.id == m.id or o.faction != m.faction or int(Defs.cprop(o.kind, "micro", 0)) > 0 \
					or o.state in [Defs.CState.SLEEP, Defs.CState.HELD, Defs.CState.DOWN, Defs.CState.CARRIED] \
					or CreatureAI.cheb(o.tile, m.tile) > r:
				continue
			micro[o.id] = m.id
			victims.append(o)
			if Defs.creature_prop(o.kind, "needs") and not Defs.cprop(o.kind, "temp", false):
				sim.ai.change_mood(o, Defs.MICRO_MOOD_PER_SEC)
		var sec := state.tick / Defs.TICK_RATE
		if not victims.is_empty() and (sec + m.id) % 6 == 0:
			var v := victims[sec % victims.size()]
			sim.emit({"t": GameState.Ev.FX, "fx": "micromanage", "id": m.id, "v": v.id, "p": v.tile})


## The Middle Manager pulls idle colleagues into a meeting in the Conference Room.
func call_meeting(m: Creature) -> void:
	var g := state.grid
	var f := m.faction
	var ai := sim.ai
	var seated := 0
	var picks: Array[Creature] = []
	for o: Creature in state.creatures.values():
		if o.faction != f or o.id == m.id:
			continue
		var ob: Dictionary = ai.brains.get(o.id, {})
		if ob.is_empty():
			continue
		if String(ob["job"].get("role", "")) == "meeting":
			seated += 1
			continue
		if not Defs.creature_prop(o.kind, "needs") or Defs.cprop(o.kind, "temp", false) or int(Defs.cprop(o.kind, "micro", 0)) > 0 \
				or ob["quit"] or ob["mood"] >= 95.0 or not (o.state == Defs.CState.IDLE or o.state == Defs.CState.WALK) \
				or CreatureAI.cheb(o.tile, m.tile) > 20 or sim.abilities.stunned(o):
			continue
		var jt: int = ob["job"].get("type", -1)
		if jt >= 0 and jt != CreatureAI.Job.WANDER:
			continue
		picks.append(o)
	picks.sort_custom(func(a: Creature, b: Creature) -> bool:
		var da := CreatureAI.cheb(a.tile, m.tile)
		var db := CreatureAI.cheb(b.tile, m.tile)
		return da < db or (da == db and a.id < b.id))
	var called := 0
	for o in picks:
		if seated + called >= Defs.MEETING_SEATS:
			break
		var job := ai._find(o, func(_p: Vector2i, i: int) -> bool:
			return g.room[i] == Defs.Room.CONFERENCE and g.owner[i] == f + 1 and not ai.work_reserved.has(i))
		if job.is_empty() or job["path"].size() > 30:
			continue
		var ob := ai.brain(o)
		ai.drop_job(o, ob)
		ai.work_reserved[g.idx(job["stand"])] = o.id
		job["type"] = CreatureAI.Job.STAFF
		job["role"] = "meeting"
		ai._assign(ob, job)
		ob["wait"] = 0
		called += 1
	if called > 0:
		sim.emit({"t": GameState.Ev.FX, "fx": "meeting_call", "id": m.id, "p": m.tile, "n": called})


func _work_meeting(c: Creature, b: Dictionary, job: Dictionary) -> void:
	var g := state.grid
	var p: Vector2i = job["stand"]
	if c.tile != p or g.get_room(p) != Defs.Room.CONFERENCE or not g.is_owned_by(p, c.faction):
		sim.ai._finish_job(c, b)
		return
	if c.state != Defs.CState.WORK:
		sim.ai._set_state(c, Defs.CState.WORK, p)
		b["work"] = 0
	b["work"] += 1
	b["mood"] = minf(100.0, b["mood"] + Defs.MEETING_MOOD_PER_SEC / Defs.TICK_RATE)
	if b["work"] % Defs.TICK_RATE == 0:
		sim.ai._sync_needs(c, b)
	# Action items: a little research comes out of every meeting.
	if b["work"] % (4 * Defs.TICK_RATE) == 0:
		var fac := state.factions[c.faction]
		sim.add_stock(c.faction, fac.research + 1, fac.craft)
	if b["work"] >= Defs.MEETING_TICKS:
		sim.ai._finish_job(c, b)


# --- Legal Counsel -------------------------------------------------------------------------

## Onboarding speed of keeper f: 1, plus LEGAL_ONBOARD_SPEEDUP for every lawyer at work in its
## HR Office (for room code that runs its own onboarding clock).
func onboard_speed(f: int) -> float:
	var n := 0
	for c: Creature in state.creatures.values():
		if c.faction == f and c.kind == Defs.Creature.VAMPIRE and c.state == Defs.CState.WORK \
				and state.grid.get_room(c.tile) == Defs.Room.HR_OFFICE:
			n += 1
	return 1.0 + Defs.LEGAL_ONBOARD_SPEEDUP * n


func _legal(c: Creature, b: Dictionary, rate: int) -> void:
	var f := c.faction
	var ai := sim.ai
	var onboarding: Array[Creature] = []
	var ids := state.creatures.keys()
	ids.sort()
	for id: int in ids:
		var vb: Dictionary = ai.brains.get(id, {})
		if int(vb.get("onboard_f", -1)) == f:
			onboarding.append(state.creatures[id])
	if not onboarding.is_empty():
		var extra := Defs.TICK_RATE * Defs.LEGAL_ONBOARD_SPEEDUP
		for v in onboarding:
			var vb: Dictionary = ai.brains[v.id]
			vb["wait"] = maxi(1, int(vb["wait"]) - extra)
			vb["down_until"] = int(vb.get("down_until", 0)) - extra
		if b["work"] % (4 * Defs.TICK_RATE) == 0:
			sim.emit({"t": GameState.Ev.FX, "fx": "legal_onboard", "id": c.id, "v": onboarding[0].id, "p": onboarding[0].tile})
		return
	# Nobody to onboard: bill the richest rival keeper.
	var rival := -1
	for fac in state.factions:
		if fac.id != f and fac.alive and fac.gold > 0 and (rival < 0 or fac.gold > state.factions[rival].gold):
			rival = fac.id
	if rival < 0:
		var mine := state.factions[f]
		sim.add_stock(f, mine.research + 1, mine.craft)
		return
	var them := state.factions[rival]
	var got := sim.deposit_gold(f, mini(rate, them.gold))
	if got <= 0:
		return
	sim.set_resources(rival, them.gold - got, them.souls)
	if b["work"] % (5 * Defs.TICK_RATE) == 0:
		sim.emit({"t": GameState.Ev.FX, "fx": "lawsuit", "id": c.id, "p": c.tile, "f": f, "from": rival, "amount": got * 5})
	var at := state.grid.idx(c.tile)
	sim.notice(f, "Your Legal Counsel is suing %s for emotional damages. The settlement trickles in." % them.display_name,
		"lawsuit", "", at, 120 * Defs.TICK_RATE)
	sim.notice(rival, "%s's Legal Counsel is suing you! Gold is being garnished." % state.factions[f].display_name,
		"sued", "", -1, 120 * Defs.TICK_RATE)


# --- IT Support --------------------------------------------------------------------------------

## Head for the nearest free trap or door in tiles (service: stand on it; hack: stand next to it).
func _it_job(c: Creature, b: Dictionary, tiles: Array[Vector2i], role: String) -> bool:
	var g := state.grid
	var targets := {}
	for p in tiles:
		if _it_busy.has(p):
			continue
		if role == "service":
			targets[g.idx(p)] = p
			continue
		for d in Grid.DIRS8:
			var q: Vector2i = p + d
			if g.in_bounds(q) and g.is_walkable(q):
				targets[g.idx(q)] = p
	if targets.is_empty():
		return false
	var job := sim.ai._find(c, func(_q: Vector2i, i: int) -> bool: return targets.has(i))
	if job.is_empty() or job["path"].size() > Defs.IT_RANGE:
		return false
	var p: Vector2i = targets[g.idx(job["stand"])]
	_it_busy[p] = c.id
	job["type"] = CreatureAI.Job.STAFF
	job["role"] = role
	job["trap"] = p
	sim.ai._assign(b, job)
	return true


func _work_it(c: Creature, b: Dictionary, job: Dictionary) -> void:
	var p: Vector2i = job["trap"]
	var role := String(job["role"])
	var rec := state.arsenal.trap_at(p)
	var ok: bool = c.tile == job["stand"] and not rec.is_empty() and int(rec["s"]) == Defs.TrapState.ARMED
	if role == "service":
		ok = ok and int(rec["f"]) == c.faction and sim.traps.needs_service(p)
	else:
		ok = ok and int(rec["f"]) != c.faction
	if not ok:
		sim.ai._finish_job(c, b)
		return
	if c.state != Defs.CState.REINFORCE or c.target != p:
		sim.ai._set_state(c, Defs.CState.REINFORCE, p)
		b["work"] = 0
	b["work"] += 1
	var need := Defs.IT_SERVICE_TICKS if role == "service" else Defs.IT_HACK_TICKS
	if b["work"] % 10 == 0:
		sim.emit({"t": GameState.Ev.FX, "fx": "it_zap", "id": c.id, "p": p})
	if b["work"] * sim.spells.work_mult(c) < need:
		return
	if role == "service":
		sim.traps.service(p, c)
	else:
		sim.traps.hack(p, c)
	sim.ai._finish_job(c, b)
