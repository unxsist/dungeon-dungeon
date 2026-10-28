class_name RoomRules
extends RefCounted
## Host-only rules of the HR Office, Shredding & Recycling, the Conference Room and the Server
## Room (numbers in Defs). Hooked into Simulation (tick, despawns), CreatureAI (imp jobs,
## meetings, captives) and Combat (heroes going down instead of vanishing).
##
## HR Office: imps carry knocked-out rival staff (when there is a Lair bed for them) and heroes to a
## free interview booth (an HR tile; room_val holds the captive's id). Booths are locked: the
## rival's imps can't fetch their colleague back (its keeper's hand can). Rival staff lie there for
## Defs.HR_ONBOARD_TICKS and then sign (switch employer, GameState.Ev.OWNER); heroes give souls every second (the "exit interview")
## until Defs.HR_INTERVIEW_TICKS run out and they are processed, or their booth is sold and they
## walk out. Captives keep their brain keys hr_f / hr_cell / hr_until.
## Shredding & Recycling: the dead leave remains (GameState.remains, a body bag on the floor);
## imps of a keeper with the room carry them there for souls and a chance of a Temp Worker.
## Conference Room: the one meeting system. Company meetings at set times (meeting_on): unhappy staff
## attend instead of working. A Middle Manager at work in the room chairs them (more mood, a wider
## pull, research from the minutes) and calls short stand-ups in between (call_standup).
## Server Room: research and crafting per rack, heat when too big for the IT Support on staff,
## fires that imps put out, spreading fires and meltdowns.

## Job types handed to CreatureAI (beyond its own Job enum; it passes them back to work()/drop()).
const JOB_BASE := 100
const JOB_CAPTURE := 100     ## imp: carry a knocked-out rival or hero to an HR booth
const JOB_HAUL := 101        ## imp: carry remains to Shredding & Recycling
const JOB_EXTINGUISH := 102  ## imp: put out a burning server rack
const JOB_MEETING := 103     ## staff: sit in a meeting in the Conference Room

var sim: Simulation
var state: GameState
var ai: CreatureAI
## Hero id -> tick it was knocked down (only heroes beaten by a keeper with an HR Office).
var hero_down: Dictionary = {}
## Remains id -> id of the imp fetching or carrying it.
var haul_reserved: Dictionary = {}
## Burning rack (tile index) -> id of the imp putting it out.
var fire_reserved: Dictionary = {}
## Burning rack (tile index) -> [tick it caught fire, spread already]
var fires: Dictionary = {}
## Remains id -> tick until which no imp should try to fetch it (unreachable).
var _haul_skip: Dictionary = {}
## Knocked-out creature id -> tick until which no imp should try to take it to HR (unreachable).
var _capture_skip: Dictionary = {}
## Per faction: server heat (0..Defs.SERVER_HEAT_MAX) and fractional output.
var _heat: Array[float] = []
var _output: Array[float] = []
## Per faction: the rally flag seen last second (a new one counts as a meeting).
var _rally_seen: Array[Vector2i] = []
## Per faction: a Middle Manager chairs its meetings (refreshed every second), and the research the
## minutes of the current company meeting produced.
var _chaired: Array[bool] = []
var _minutes: Array[int] = []


func _init(simulation: Simulation) -> void:
	sim = simulation
	state = sim.state
	ai = sim.ai
	for f in state.factions:
		_heat.append(0.0)
		_output.append(0.0)
		_rally_seen.append(state.arsenal.rally_of(f.id))
		_chaired.append(false)
		_minutes.append(0)


static func is_job(type: int) -> bool:
	return type >= JOB_BASE


## A meeting is under way in every Conference Room (the last CONF_MEETING_TICKS of each cycle).
static func meeting_on(tick: int) -> bool:
	return posmod(tick, Defs.MEETING_EVERY_TICKS) >= Defs.MEETING_EVERY_TICKS - Defs.CONF_MEETING_TICKS


## Ticks until the next meeting starts (0 while one is on).
static func ticks_to_meeting(tick: int) -> int:
	if meeting_on(tick):
		return 0
	return Defs.MEETING_EVERY_TICKS - Defs.CONF_MEETING_TICKS - posmod(tick, Defs.MEETING_EVERY_TICKS)


## How many racks keeper f's IT Support can keep cool.
static func server_cooled(st: GameState, f: int) -> int:
	var it := Defs.room_recruit(Defs.Room.SERVER)
	var n := 0
	if it >= 0:
		for c: Creature in st.creatures.values():
			if c.faction == f and c.kind == it:
				n += 1
	return Defs.SERVER_COOLED + Defs.SERVER_COOLED_PER_IT * n


func tick() -> void:
	var t := state.tick
	if t % Defs.TICK_RATE == 0 or posmod(t, Defs.MEETING_EVERY_TICKS) == Defs.MEETING_EVERY_TICKS - Defs.CONF_MEETING_TICKS:
		_find_chairs()
	if posmod(t, Defs.MEETING_EVERY_TICKS) == Defs.MEETING_EVERY_TICKS - Defs.CONF_MEETING_TICKS:
		_call_meetings("meeting_start")
	elif posmod(t, Defs.MEETING_EVERY_TICKS) == 0 and t > 0:
		_call_meetings("meeting_end")
	if t % Defs.TICK_RATE != 7:
		return
	_tick_captives()
	_tick_downed_heroes()
	_tick_remains()
	_tick_servers()
	_tick_rally_meetings()


# --- HR Office -----------------------------------------------------------------------

## Keeper f's imps take rival staff to the HR Office rather than the Lair while it has a free booth.
func prefers_hr(f: int) -> bool:
	return free_cell(f, Vector2i.ZERO) >= 0


## A free HR booth of keeper f (tile index) nearest to near, or -1.
func free_cell(f: int, near: Vector2i) -> int:
	var g := state.grid
	var best := -1
	var best_d := 1 << 30
	for i in sim.tiles_of_room(Defs.Room.HR_OFFICE):
		if g.owner[i] != f + 1 or g.room_val[i] != 0:
			continue
		var d := CreatureAI.cheb(g.pos(i), near)
		if d < best_d:
			best_d = d
			best = i
	return best


## The booth (tile index) kept for creature id anywhere, or -1.
func cell_of(id: int) -> int:
	var g := state.grid
	for i in sim.tiles_of_room(Defs.Room.HR_OFFICE):
		if g.room_val[i] == id:
			return i
	return -1


func _release_cells(id: int) -> void:
	var g := state.grid
	for i in sim.tiles_of_room(Defs.Room.HR_OFFICE):
		if g.room_val[i] == id:
			sim.emit({"t": GameState.Ev.ROOM, "p": g.pos(i), "r": Defs.Room.HR_OFFICE, "v": 0})


## Combat: a hero at 0 HP beaten by keeper f. With a free HR booth it goes down (an imp may carry
## it off) instead of vanishing. True if it did.
func knock_out_hero(h: Creature, f: int) -> bool:
	if f < 0 or f >= state.factions.size() or not state.factions[f].alive or free_cell(f, h.tile) < 0:
		return false
	if not state.grid.is_walkable(h.tile):
		return false
	var b := ai.brain(h)
	ai.drop_job(h, b)
	b.erase("foe")
	sim.emit({"t": GameState.Ev.HP, "id": h.id, "hp": 0})
	ai._set_state(h, Defs.CState.DOWN)
	sim.emit({"t": GameState.Ev.FX, "fx": "down", "id": h.id, "p": h.tile})
	hero_down[h.id] = state.tick
	return true


## Someone an imp of keeper f may take to its HR Office: a knocked-out hero, or a rival's
## knocked-out staff (not already in one of f's booths or f's Lair).
func _capturable(v: Creature, f: int) -> bool:
	if v.state != Defs.CState.DOWN or not state.creatures.has(v.id):
		return false
	var b := ai.brain(v)
	if Defs.is_hero(v.kind):
		return not b.has("hr_f")
	if not Defs.creature_prop(v.kind, "needs") or v.faction == f or v.faction < 0 or v.faction >= state.factions.size():
		return false
	return int(b.get("hr_f", -1)) != f and int(b.get("onboard_f", -1)) != f and has_headcount(f) \
		and ai.bed_for(f, v.id, v.tile) >= 0


## Keeper f may sign another employee: below Defs.MAX_RECRUITS staff, like the portal.
func has_headcount(f: int) -> bool:
	var n := 0
	for c: Creature in state.creatures.values():
		if c.faction == f and not Defs.creature_prop(c.kind, "worker"):
			n += 1
	return n < Defs.MAX_RECRUITS


func _find_capture(c: Creature) -> Dictionary:
	var f := c.faction
	if not prefers_hr(f):
		return {}
	var g := state.grid
	var targets := {}
	for v: Creature in state.creatures.values():
		if v.state != Defs.CState.DOWN or ai.rescue_reserved.has(v.id) or int(_capture_skip.get(v.id, -1)) > state.tick \
				or CreatureAI.cheb(v.tile, c.tile) > Defs.RESCUE_RANGE or not _capturable(v, f):
			continue
		targets[g.idx(v.tile)] = v.id
	if targets.is_empty():
		return {}
	var job := ai._find(c, func(_p: Vector2i, i: int) -> bool: return targets.has(i))
	if job.is_empty() or job["path"].size() > Defs.RESCUE_RANGE:
		for id: int in targets.values():
			_capture_skip[id] = state.tick + 200
		return {}
	job["type"] = JOB_CAPTURE
	job["victim"] = targets[g.idx(job["stand"])]
	job["stage"] = "fetch"
	ai.rescue_reserved[job["victim"]] = c.id
	return job


func _work_capture(c: Creature, b: Dictionary, job: Dictionary) -> void:
	var g := state.grid
	var v := state.get_creature(int(job["victim"]))
	if job["stage"] == "fetch":
		if not v or not _capturable(v, c.faction) or CreatureAI.cheb(v.tile, c.tile) > 1:
			ai._finish_job(c, b)
			return
		var cell := free_cell(c.faction, c.tile)
		if cell < 0:
			ai._finish_job(c, b)
			return
		var leg := ai._find(c, func(_p: Vector2i, i: int) -> bool: return i == cell)
		if leg.is_empty():
			_capture_skip[v.id] = state.tick + 200
			ai._finish_job(c, b)
			return
		var vb := ai.brain(v)
		# Taken out of a rival's Lair or HR Office: that keeper loses its claim on it.
		ai._cancel_onboarding(v, vb)
		ai.release_bed(v.id)
		_release_cells(v.id)
		for key in ["hr_f", "hr_cell", "hr_until"]:
			vb.erase(key)
		sim.emit({"t": GameState.Ev.ROOM, "p": g.pos(cell), "r": Defs.Room.HR_OFFICE, "v": v.id})
		ai.drop_job(v, vb)
		vb["carrier"] = c.id
		b["carry_id"] = v.id
		sim.emit({"t": GameState.Ev.PLACE, "id": v.id, "p": c.tile})
		ai._set_state(v, Defs.CState.CARRIED)
		sim.emit({"t": GameState.Ev.FX, "fx": "rescue_pickup", "id": c.id, "v": v.id, "p": c.tile, "f": c.faction})
		job["stage"] = "carry"
		job["cell"] = g.pos(cell)
		b["path"] = leg["path"]
		b["pi"] = 0
		ai._set_state(c, Defs.CState.WALK)
		return
	# "carry": at the booth (or stopped short).
	var cell_p: Vector2i = job["cell"]
	if not v or int(b.get("carry_id", -1)) != v.id or c.tile != cell_p or g.get_room(cell_p) != Defs.Room.HR_OFFICE \
			or not g.is_owned_by(cell_p, c.faction):
		ai._finish_job(c, b)
		return
	b.erase("carry_id")
	var vb := ai.brain(v)
	vb.erase("carrier")
	sim.emit({"t": GameState.Ev.PLACE, "id": v.id, "p": cell_p})
	ai._set_state(v, Defs.CState.DOWN)
	ai.rescue_reserved.erase(v.id)
	var f := c.faction
	var hero := Defs.is_hero(v.kind)
	var lasts := Defs.HR_INTERVIEW_TICKS if hero else Defs.HR_ONBOARD_TICKS
	vb["hr_f"] = f
	vb["hr_cell"] = cell_p
	vb["hr_until"] = state.tick + lasts
	vb["wait"] = lasts
	vb["down_until"] = state.tick + lasts
	hero_down.erase(v.id)
	sim.emit({"t": GameState.Ev.FX, "fx": "rescue_drop", "id": c.id, "v": v.id, "p": cell_p, "f": f})
	sim.emit({"t": GameState.Ev.FX, "fx": "hr_intake", "id": v.id, "p": cell_p, "f": f, "from": v.faction, "hero": hero})
	var at := g.idx(cell_p)
	var title := Defs.creature_title(v.kind)
	if hero:
		sim.notice(f, "Your imps filed %s into the HR Office. Its exit interview pays %d souls a second." % [
			Defs.with_article(title), Defs.hr_interview_souls(v.kind)], "hr_hero", "hr_hero", at, 15 * Defs.TICK_RATE)
	else:
		var who := state.factions[v.faction].display_name
		sim.notice(f, "Your imps brought %s's knocked-out %s to HR. It signs in %d seconds..." % [
			who, title, Defs.HR_ONBOARD_TICKS / Defs.TICK_RATE], "", "", at)
		sim.notice(v.faction, "%s's HR is onboarding your knocked-out %s! Get it back!" % [
			state.factions[f].display_name, title], "", "", at)
	ai._finish_job(c, b)


func _drop_capture(c: Creature, b: Dictionary, job: Dictionary) -> void:
	ai._put_down(c, b)
	ai._release(ai.rescue_reserved, int(job["victim"]), c.id)


## CreatureAI: a captive's count is up (DOWN, wait over). True if it signed with its captor;
## false: it just gets up (the caller does that).
func finish_captive(c: Creature, b: Dictionary) -> bool:
	var f: int = b["hr_f"]
	var cell: Vector2i = b["hr_cell"]
	for key in ["hr_f", "hr_cell", "hr_until"]:
		b.erase(key)
	var g := state.grid
	if Defs.is_hero(c.kind) or c.tile != cell or g.get_room(cell) != Defs.Room.HR_OFFICE or not g.is_owned_by(cell, f) \
			or not state.factions[f].alive or c.faction == f or not has_headcount(f):
		_release_cells(c.id)
		return false
	_sign(c, f, cell)
	return true


## A rival's employee signs with keeper f at its HR booth: new employer, in a great mood, owed
## nothing, a Lair bed of its own to recover in.
func _sign(c: Creature, f: int, cell: Vector2i) -> void:
	var old := c.faction
	var b := ai.brain(c)
	ai.drop_job(c, b)
	for key in ["raid", "ignore", "assigned", "onboard_f", "onboard_bed", "carrier"]:
		b.erase(key)
	sim.emit({"t": GameState.Ev.OWNER, "id": c.id, "f": f})
	ai.release_bed(c.id, old)
	_release_cells(c.id)
	var bed := ai.bed_for(f, c.id, cell)
	if bed >= 0:
		sim.emit({"t": GameState.Ev.ROOM, "p": state.grid.pos(bed), "r": Defs.Room.LAIR, "v": c.id})
	b["mood"] = float(Defs.HR_SIGNING_MOOD)
	b["owed"] = 0
	b["rage"] = 0
	b["quit"] = false
	b["no_bed"] = 0
	b["down_until"] = 0
	b["wait"] = Defs.DAZED_TICKS
	# Still hurt: it goes to its new bed to recover first (CreatureAI sends the wounded to bed).
	sim.emit({"t": GameState.Ev.HP, "id": c.id, "hp": maxi(c.hp, maxi(1, Defs.max_hp(c.kind, c.level) / 4))})
	ai._set_state(c, Defs.CState.DAZED)
	ai._sync_needs(c, b)
	sim.rules.add(f, "hired")
	sim.emit({"t": GameState.Ev.FX, "fx": "headhunted", "id": c.id, "p": cell, "f": f, "from": old})
	var at := state.grid.idx(cell)
	var title := Defs.creature_title(c.kind)
	sim.notice(f, "HR signed %s from %s. Welcome aboard!" % [CreatureAI._cap(Defs.with_article(title)),
		state.factions[old].display_name], "", "headhunted", at)
	sim.notice(old, "%s's HR poached your %s!" % [state.factions[f].display_name, title], "", "poached", at)


## Every second: booths whose captive is gone are freed; captive heroes pay for their exit interview,
## are processed when it ends, and walk out when their booth is sold.
func _tick_captives() -> void:
	var g := state.grid
	for i in sim.tiles_of_room(Defs.Room.HR_OFFICE):
		var id := g.room_val[i]
		if id == 0:
			continue
		var v := state.get_creature(id)
		var f := g.owner[i] - 1
		var ok := false
		if v and v.state == Defs.CState.CARRIED:
			var imp := state.get_creature(int(ai.brain(v).get("carrier", -1)))
			ok = imp != null and imp.faction == f
		elif v and v.state == Defs.CState.DOWN:
			ok = int(ai.brain(v).get("hr_f", -1)) == f and g.idx(v.tile) == i
		if not ok:
			sim.emit({"t": GameState.Ev.ROOM, "p": g.pos(i), "r": Defs.Room.HR_OFFICE, "v": 0})
	var souls: Dictionary = {}
	var ids := state.creatures.keys()
	ids.sort()
	for id: int in ids:
		var v: Creature = state.creatures.get(id)
		var b: Dictionary = ai.brains.get(id, {})
		if not v or not b.has("hr_f"):
			continue
		var f: int = b["hr_f"]
		var cell: Vector2i = b["hr_cell"]
		if v.state != Defs.CState.DOWN or v.tile != cell:
			# Picked up by its keeper (or dropped elsewhere): no longer a captive.
			for key in ["hr_f", "hr_cell", "hr_until"]:
				b.erase(key)
			continue
		if not Defs.is_hero(v.kind):
			continue
		if g.get_room(cell) != Defs.Room.HR_OFFICE or not g.is_owned_by(cell, f) or not state.factions[f].alive:
			_walk_out(v, b)
			continue
		souls[f] = int(souls.get(f, 0)) + Defs.hr_interview_souls(v.kind)
		if (state.tick / Defs.TICK_RATE + id) % 6 == 0:
			sim.emit({"t": GameState.Ev.FX, "fx": "hr_interview", "id": id, "p": cell, "f": f})
		if state.tick >= int(b["hr_until"]):
			for key in ["hr_f", "hr_cell", "hr_until"]:
				b.erase(key)
			_release_cells(v.id)
			sim.emit({"t": GameState.Ev.FX, "fx": "hr_processed", "id": id, "p": cell, "f": f})
			sim.notice(f, "%s finished its exit interview. HR has processed it (the remains can be recycled)." % \
				CreatureAI._cap(Defs.with_article(Defs.creature_title(v.kind))), "hr_processed", "hr_processed",
				g.idx(cell), 20 * Defs.TICK_RATE)
			sim.despawn_creature(v, "defeated")
			sim.heroes.on_hero_gone()
	for f: int in souls:
		var fac := state.factions[f]
		sim.set_resources(f, fac.gold, fac.souls + int(souls[f]))


## A captive hero whose booth is gone gets up and goes back to auditing.
func _walk_out(v: Creature, b: Dictionary) -> void:
	var f := int(b.get("hr_f", -1))
	for key in ["hr_f", "hr_cell", "hr_until"]:
		b.erase(key)
	_release_cells(v.id)
	sim.emit({"t": GameState.Ev.HP, "id": v.id, "hp": maxi(1, Defs.max_hp(v.kind, v.level) / 4)})
	ai._set_state(v, Defs.CState.IDLE)
	b["wait"] = Defs.DAZED_TICKS
	sim.emit({"t": GameState.Ev.FX, "fx": "hr_escape", "id": v.id, "p": v.tile})
	if f >= 0 and f < state.factions.size():
		sim.notice(f, "A captive %s walked out of HR: its booth is gone!" % Defs.creature_title(v.kind), "hr_escape",
			"", state.grid.idx(v.tile))


## Knocked-down heroes nobody carried off are gone after Defs.HERO_DOWN_TICKS.
func _tick_downed_heroes() -> void:
	var ids := hero_down.keys()
	ids.sort()
	for id: int in ids:
		var v := state.get_creature(id)
		if not v or v.state != Defs.CState.DOWN or ai.brain(v).has("hr_f"):
			if not v or v.state != Defs.CState.CARRIED:
				hero_down.erase(id)
			continue
		if state.tick - int(hero_down[id]) >= Defs.HERO_DOWN_TICKS:
			hero_down.erase(id)
			sim.despawn_creature(v, "defeated")
			sim.heroes.on_hero_gone()


# --- Remains and Shredding & Recycling ------------------------------------------------

## Simulation.despawn_creature: the dead leave remains.
func on_despawn(c: Creature, reason: String) -> void:
	hero_down.erase(c.id)
	_capture_skip.erase(c.id)
	if reason != "death" and reason != "defeated":
		return
	var g := state.grid
	if c.state == Defs.CState.HELD or not g.in_bounds(c.tile) or not g.is_walkable(c.tile):
		return
	if state.remains.size() >= Defs.MAX_REMAINS:
		var oldest := -1
		for id: int in state.remains:
			# Ties (two deaths on one tick) go to the lower id: a loaded save rebuilds remains in id
			# order, not in the order they arrived, and must pick the same bag.
			var u := int(state.remains[id]["u"])
			if int(state.remains[id]["by"]) < 0 and (oldest < 0 or u < int(state.remains[oldest]["u"])
					or (u == int(state.remains[oldest]["u"]) and id < oldest)):
				oldest = id
		if oldest < 0:
			return
		_remove_remains(oldest, "remains_gone")
	sim.emit({"t": GameState.Ev.REMAINS, "id": c.id, "k": c.kind, "f": c.faction, "p": c.tile,
		"u": state.tick + Defs.REMAINS_TICKS, "by": -1})


func _remove_remains(id: int, fx: String) -> void:
	var r: Dictionary = state.remains[id]
	sim.emit({"t": GameState.Ev.REMAINS, "id": id, "k": -1, "f": -1, "p": r["p"], "u": 0, "by": -1})
	haul_reserved.erase(id)
	_haul_skip.erase(id)
	if fx != "":
		sim.emit({"t": GameState.Ev.FX, "fx": fx, "p": r["p"], "kind": r["k"]})


## Remains lying around too long crumble away; a carrier that vanished drops them.
func _tick_remains() -> void:
	var ids := state.remains.keys()
	ids.sort()
	for id: int in ids:
		var r: Dictionary = state.remains[id]
		var by := int(r["by"])
		if by >= 0:
			var imp := state.get_creature(by)
			if not imp or int(ai.brain(imp).get("haul_id", -1)) != id:
				var at: Vector2i = imp.tile if imp else r["p"]
				sim.emit({"t": GameState.Ev.REMAINS, "id": id, "k": r["k"], "f": r["f"], "p": at, "u": r["u"], "by": -1})
			continue
		if int(r["u"]) <= state.tick:
			_remove_remains(id, "remains_gone")


func _find_haul(c: Creature) -> Dictionary:
	var f := c.faction
	if state.remains.is_empty() or sim.rooms_of(f, Defs.Room.RECYCLING) == 0:
		return {}
	var g := state.grid
	var targets := {}
	for id: int in state.remains:
		var r: Dictionary = state.remains[id]
		if int(r["by"]) >= 0 or haul_reserved.has(id) or int(_haul_skip.get(id, -1)) > state.tick \
				or CreatureAI.cheb(r["p"], c.tile) > Defs.RESCUE_RANGE:
			continue
		var i := g.idx(r["p"])
		if not targets.has(i) or id < int(targets[i]):
			targets[i] = id
	if targets.is_empty():
		return {}
	var job := ai._find(c, func(_p: Vector2i, i: int) -> bool: return targets.has(i), Defs.RESCUE_RANGE)  # QA (perf): no further than it may haul
	if job.is_empty() or job["path"].size() > Defs.RESCUE_RANGE:
		for id: int in targets.values():
			_haul_skip[id] = state.tick + 200
		return {}
	job["type"] = JOB_HAUL
	job["rid"] = targets[g.idx(job["stand"])]
	job["stage"] = "fetch"
	haul_reserved[job["rid"]] = c.id
	return job


## The Recycling tile (index) of keeper f nearest to p, the 2x2 shredder's first if it has one.
func _recycling_tile(f: int, near: Vector2i) -> int:
	var g := state.grid
	var best := -1
	var best_d := 1 << 30
	for i in sim.tiles_of_room(Defs.Room.RECYCLING):
		if g.owner[i] != f + 1:
			continue
		var d := CreatureAI.cheb(g.pos(i), near)
		if d < best_d:
			best_d = d
			best = i
	return best


func _work_haul(c: Creature, b: Dictionary, job: Dictionary) -> void:
	var g := state.grid
	var id: int = job["rid"]
	var r: Dictionary = state.remains.get(id, {})
	if job["stage"] == "fetch":
		if r.is_empty() or int(r["by"]) >= 0 or r["p"] != c.tile:
			ai._finish_job(c, b)
			return
		var dest := _recycling_tile(c.faction, c.tile)
		var leg := {} if dest < 0 else ai._find(c, func(_p: Vector2i, i: int) -> bool: return i == dest)
		if leg.is_empty():
			_haul_skip[id] = state.tick + 200
			ai._finish_job(c, b)
			return
		b["haul_id"] = id
		sim.emit({"t": GameState.Ev.REMAINS, "id": id, "k": r["k"], "f": r["f"], "p": c.tile, "u": r["u"], "by": c.id})
		sim.emit({"t": GameState.Ev.FX, "fx": "body_pickup", "id": c.id, "p": c.tile, "kind": r["k"]})
		job["stage"] = "carry"
		job["dest"] = g.pos(dest)
		b["path"] = leg["path"]
		b["pi"] = 0
		ai._set_state(c, Defs.CState.WALK)
		return
	# "carry": at the Recycling tile (or stopped short).
	var dest_p: Vector2i = job["dest"]
	if r.is_empty() or int(r["by"]) != c.id or c.tile != dest_p or g.get_room(dest_p) != Defs.Room.RECYCLING \
			or not g.is_owned_by(dest_p, c.faction):
		ai._finish_job(c, b)
		return
	b.erase("haul_id")
	_recycle(c.faction, id, dest_p, c)
	ai._finish_job(c, b)


## Feed remains to the shredder: souls, and a chance of a Temp Worker.
func _recycle(f: int, id: int, p: Vector2i, imp: Creature) -> void:
	var r: Dictionary = state.remains[id]
	var kind: int = r["k"]
	_remove_remains(id, "")
	var hero := Defs.is_hero(kind)
	var souls := Defs.RECYCLE_HERO_SOULS if hero else Defs.RECYCLE_SOULS
	var fac := state.factions[f]
	sim.set_resources(f, fac.gold, fac.souls + souls)
	sim.emit({"t": GameState.Ev.FX, "fx": "recycle", "id": imp.id if imp else -1, "p": p, "f": f, "kind": kind, "amount": souls})
	var at := state.grid.idx(p)
	var what := "an auditor" if hero else Defs.with_article(Defs.creature_title(kind))
	sim.notice(f, "Recycled %s: +%d souls." % [what, souls], "recycled", "", at, 10 * Defs.TICK_RATE)
	if sim.has_method("spawn_temp") and sim.rng.randf() < Defs.recycle_temp_chance(sim.rooms_of(f, Defs.Room.RECYCLING)):
		sim.call("spawn_temp", f, p)
		sim.notice(f, "Something climbed out of the recycling bin and asked for a contract. A Temp Worker joined!",
			"temp_hired", "temp_hired", at, 20 * Defs.TICK_RATE)


func _drop_haul(c: Creature, b: Dictionary, job: Dictionary) -> void:
	var id := int(b.get("haul_id", -1))
	b.erase("haul_id")
	if id >= 0 and state.remains.has(id) and int(state.remains[id]["by"]) == c.id:
		var r: Dictionary = state.remains[id]
		sim.emit({"t": GameState.Ev.REMAINS, "id": id, "k": r["k"], "f": r["f"], "p": c.tile, "u": r["u"], "by": -1})
	if int(haul_reserved.get(job["rid"], -1)) == c.id:
		haul_reserved.erase(job["rid"])


# --- Server Room -------------------------------------------------------------------------

func _tick_servers() -> void:
	var g := state.grid
	var tiles := sim.tiles_of_room(Defs.Room.SERVER)
	# Fires spread, then melt their rack down.
	var burning := fires.keys()
	burning.sort()
	for i: int in burning:
		if g.room[i] != Defs.Room.SERVER or g.room_val[i] != 1:
			fires.erase(i)
			fire_reserved.erase(i)
			continue
		var f: int = g.owner[i] - 1
		var age := state.tick - int(fires[i][0])
		if age >= Defs.SERVER_MELTDOWN_TICKS:
			fires.erase(i)
			fire_reserved.erase(i)
			sim.emit({"t": GameState.Ev.ROOM, "p": g.pos(i), "r": Defs.Room.NONE, "v": 0})
			sim.emit({"t": GameState.Ev.FX, "fx": "meltdown", "p": g.pos(i), "f": f})
			sim.notice(f, "Meltdown! A server rack burned down. Hire IT Support or keep the Server Room smaller.",
				"server_meltdown", "server_meltdown", i, 20 * Defs.TICK_RATE)
		elif age >= Defs.SERVER_SPREAD_TICKS and not fires[i][1]:
			fires[i][1] = true
			for d in Grid.DIRS4:
				var q := g.pos(i) + d
				if g.in_bounds(q) and g.room[g.idx(q)] == Defs.Room.SERVER and g.owner[g.idx(q)] == f + 1 \
						and g.room_val[g.idx(q)] == 0:
					_ignite(g.idx(q), false)
					break
	if tiles.is_empty():
		return
	var racks: Array[int] = []
	var cool: Array[int] = []
	var by_f: Array = []
	for f in state.factions.size():
		racks.append(0)
		cool.append(0)
		by_f.append([])
	for i in tiles:
		var f := g.owner[i] - 1
		if f < 0 or f >= racks.size():
			continue
		if g.room_val[i] == 0:
			cool[f] += 1
			by_f[f].append(i)
		racks[f] += 1
	for f in state.factions.size():
		var fac := state.factions[f]
		if racks[f] == 0 or not fac.alive:
			_heat[f] = 0.0
			continue
		_output[f] += cool[f] * Defs.SERVER_OUTPUT
		var whole := floori(_output[f])
		if whole > 0:
			_output[f] -= whole
			sim.add_stock(f, fac.research + whole, fac.craft + whole)
		var over := racks[f] - server_cooled(state, f)
		if over <= 0:
			_heat[f] = maxf(0.0, _heat[f] - 5.0)
			continue
		_heat[f] += over * Defs.SERVER_HEAT_PER_TILE
		if _heat[f] >= Defs.SERVER_HEAT_MAX and not by_f[f].is_empty():
			_heat[f] = 0.0
			_ignite(by_f[f][sim.rng.randi_range(0, by_f[f].size() - 1)], true)


## Heat in keeper f's Server Room (0..1), for tests and the AI.
func server_heat(f: int) -> float:
	return _heat[f] / Defs.SERVER_HEAT_MAX


func _ignite(i: int, announce: bool) -> void:
	var g := state.grid
	var f := g.owner[i] - 1
	fires[i] = [state.tick, false]
	sim.emit({"t": GameState.Ev.ROOM, "p": g.pos(i), "r": Defs.Room.SERVER, "v": 1})
	sim.emit({"t": GameState.Ev.FX, "fx": "server_fire", "p": g.pos(i), "f": f})
	if announce:
		sim.notice(f, "The Server Room overheated and a rack caught fire! Imps are on it. (Too many racks for your IT Support.)",
			"server_fire", "server_fire", i, 15 * Defs.TICK_RATE)
	ai.wake_idle(f)


func _find_fire(c: Creature) -> Dictionary:
	if fires.is_empty():
		return {}
	var g := state.grid
	var f := c.faction
	var targets := {}
	for i: int in fires:
		if g.owner[i] == f + 1 and not fire_reserved.has(i):
			targets[i] = true
	if targets.is_empty():
		return {}
	var job := ai._find(c, func(p: Vector2i, _i: int) -> bool:
		for d in Grid.DIRS8:
			var q := p + d
			if g.in_bounds(q) and targets.has(g.idx(q)):
				return true
		return targets.has(g.idx(p)))
	if job.is_empty():
		return {}
	var at := -1
	var stand: Vector2i = job["stand"]
	if targets.has(g.idx(stand)):
		at = g.idx(stand)
	else:
		for d in Grid.DIRS8:
			var q := stand + d
			if g.in_bounds(q) and targets.has(g.idx(q)):
				at = g.idx(q)
				break
	job["type"] = JOB_EXTINGUISH
	job["fire"] = g.pos(at)
	fire_reserved[at] = c.id
	return job


func _work_extinguish(c: Creature, b: Dictionary, job: Dictionary) -> void:
	var g := state.grid
	var fp: Vector2i = job["fire"]
	var i := g.idx(fp)
	if g.room[i] != Defs.Room.SERVER or g.room_val[i] != 1 or CreatureAI.cheb(c.tile, fp) > 1:
		ai._finish_job(c, b)
		return
	if c.state != Defs.CState.REINFORCE or c.target != fp:
		ai._set_state(c, Defs.CState.REINFORCE, fp)
		b["work"] = 0
		sim.emit({"t": GameState.Ev.FX, "fx": "extinguish", "id": c.id, "p": fp})
	b["work"] += 1
	if b["work"] < Defs.EXTINGUISH_TICKS:
		return
	fires.erase(i)
	fire_reserved.erase(i)
	sim.emit({"t": GameState.Ev.ROOM, "p": fp, "r": Defs.Room.SERVER, "v": 0})
	sim.emit({"t": GameState.Ev.FX, "fx": "extinguished", "id": c.id, "p": fp})
	ai._finish_job(c, b)


# --- Conference Room -----------------------------------------------------------------------

## Does a Middle Manager chair keeper f's meetings (one at work in its Conference Room)?
func chaired(f: int) -> bool:
	return f >= 0 and f < _chaired.size() and _chaired[f]


## Staff below this mood go to keeper f's company meetings.
func meeting_mood(f: int) -> float:
	return Defs.MEETING_MOOD + (Defs.MEETING_CHAIR_PULL if chaired(f) else 0.0)


func _find_chairs() -> void:
	for f in _chaired.size():
		_chaired[f] = false
	var g := state.grid
	for c: Creature in state.creatures.values():
		if c.faction >= 0 and c.faction < _chaired.size() and String(Defs.cprop(c.kind, "output", "")) == "meeting" \
				and c.state == Defs.CState.WORK and g.get_room(c.tile) == Defs.Room.CONFERENCE and g.is_owned_by(c.tile, c.faction):
			_chaired[c.faction] = true


## A meeting starts or ends: a bell (or chairs scraping) in every keeper's Conference Room.
func _call_meetings(fx: String) -> void:
	var g := state.grid
	var done := {}
	for i in sim.tiles_of_room(Defs.Room.CONFERENCE):
		var f := g.owner[i] - 1
		if f < 0 or done.has(f) or not state.factions[f].alive:
			continue
		done[f] = true
		sim.emit({"t": GameState.Ev.FX, "fx": fx, "p": g.pos(i), "f": f})
		if fx == "meeting_end" and _minutes[f] > 0:
			sim.notice(f, "Meeting minutes: your Middle Manager turned the meeting into %d research worth of action items." % _minutes[f],
				"meeting_minutes", "", i, 3 * Defs.MEETING_EVERY_TICKS)
		_minutes[f] = 0
	if fx != "meeting_start":
		return
	# The bell: unhappy staff drop what they're doing (work, training, loafing) and attend.
	for c: Creature in state.creatures.values():
		if not done.has(c.faction) or not Defs.creature_prop(c.kind, "needs") or Defs.is_hero(c.kind):
			continue
		var b := ai.brain(c)
		var jt := int(b["job"].get("type", -1))
		if float(b["mood"]) < meeting_mood(c.faction) and not b.has("assigned") and _fit_for_meeting(c, b) \
				and (jt == CreatureAI.Job.WORK or jt == CreatureAI.Job.TRAIN or jt == CreatureAI.Job.WANDER):
			ai.drop_job(c, b)
			if not c.is_moving(state.tick):
				ai._set_state(c, Defs.CState.IDLE)
			b["wait"] = 0


## Needs come first: the tired, the hungry and the hurt skip meetings (and the chair himself).
func _fit_for_meeting(c: Creature, b: Dictionary) -> bool:
	return not b["quit"] and float(b["energy"]) >= Defs.ENERGY_LOW and float(b["food"]) >= Defs.FOOD_LOW \
		and c.hp >= Defs.max_hp(c.kind, c.level) * Defs.HEAL_BELOW and String(Defs.cprop(c.kind, "output", "")) != "meeting" \
		and not Defs.cprop(c.kind, "temp", false)


## CreatureAI._decide_needs: unhappy staff go to the meeting while one is on. True if it started.
func meeting_job(c: Creature, b: Dictionary) -> bool:
	if not meeting_on(state.tick) or float(b["mood"]) >= meeting_mood(c.faction) or not _fit_for_meeting(c, b) \
			or sim.rooms_of(c.faction, Defs.Room.CONFERENCE) == 0 or Defs.is_hero(c.kind):
		return false
	return _seat(c, b, -1)


## A Middle Manager at work in the Conference Room calls a stand-up between company meetings: up to
## MEETING_SEATS idle colleagues (not tired, hungry or hurt) sit in for MEETING_TICKS. Returns how
## many he called.
func call_standup(m: Creature) -> int:
	if meeting_on(state.tick) or m.faction < 0 or m.faction >= state.factions.size():
		return 0
	var f := m.faction
	var seated := 0
	var picks: Array[Creature] = []
	for o: Creature in state.creatures.values():
		if o.faction != f or o.id == m.id:
			continue
		var ob: Dictionary = ai.brains.get(o.id, {})
		if ob.is_empty():
			continue
		if int(ob["job"].get("type", -1)) == JOB_MEETING:
			seated += 1
			continue
		if not Defs.creature_prop(o.kind, "needs") or Defs.is_hero(o.kind) or not _fit_for_meeting(o, ob) \
				or float(ob["mood"]) >= 95.0 or ob.has("assigned") or not (o.state == Defs.CState.IDLE or o.state == Defs.CState.WALK) \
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
		var ob := ai.brain(o)
		ai.drop_job(o, ob)
		if _seat(o, ob, state.tick + Defs.MEETING_TICKS):
			ob["wait"] = 0
			called += 1
	if called > 0:
		sim.emit({"t": GameState.Ev.FX, "fx": "meeting_call", "id": m.id, "p": m.tile, "n": called})
	return called


## Send c to a free seat in its keeper's Conference Room (round the table first, then along the
## walls) for a meeting: until < 0 for the company meeting, else the end of a stand-up.
func _seat(c: Creature, b: Dictionary, until: int) -> bool:
	var f := c.faction
	var g := state.grid
	var free := func(i: int) -> bool:
		return g.room[i] == Defs.Room.CONFERENCE and g.owner[i] == f + 1 and not ai.work_reserved.has(i)
	# QA (perf): the free seats are listed up front (cheap lookups in the searches below), and a
	# full room costs no whole-map search at all.
	var seats := {}
	var inner := {}
	for i in sim.tiles_of_room(Defs.Room.CONFERENCE):
		if not free.call(i):
			continue
		seats[i] = true
		var p := g.pos(i)
		var ok := true
		for d in Grid.DIRS4:
			var q := p + d
			if not g.in_bounds(q) or g.room[g.idx(q)] != Defs.Room.CONFERENCE:
				ok = false
				break
		if ok:
			inner[i] = true
	if seats.is_empty():
		return false
	# Seats round the table (inner tiles) first, then along the walls.
	var seat := {}
	if not inner.is_empty():
		seat = ai._find(c, func(_p: Vector2i, i: int) -> bool: return inner.has(i))
	if seat.is_empty():
		seat = ai._find(c, func(_p: Vector2i, i: int) -> bool: return seats.has(i))
	if seat.is_empty() or seat["path"].size() > 40:
		return false
	ai.work_reserved[state.grid.idx(seat["stand"])] = c.id
	seat["type"] = JOB_MEETING
	seat["until"] = until
	ai._assign(b, seat)
	return true


func _work_meeting(c: Creature, b: Dictionary, job: Dictionary) -> void:
	var g := state.grid
	var p: Vector2i = job["stand"]
	var until := int(job.get("until", -1))
	var on := meeting_on(state.tick) if until < 0 else state.tick < until
	if c.tile != p or g.get_room(p) != Defs.Room.CONFERENCE or not g.is_owned_by(p, c.faction) or not on:
		ai._finish_job(c, b)
		if c.state == Defs.CState.IDLE:
			b["wait"] = 4
		return
	if c.state != Defs.CState.IDLE or c.target != p:
		ai._set_state(c, Defs.CState.IDLE, p)
		b["work"] = 0
	b["work"] += 1
	# Stand-ups are always chaired (the Middle Manager called them).
	var chair := until >= 0 or chaired(c.faction)
	if b["work"] % Defs.TICK_RATE == 0:
		ai.change_mood(c, Defs.MEETING_MOOD_PER_SEC * (Defs.MEETING_CHAIR_MOOD if chair else 1.0))
		if (b["work"] / Defs.TICK_RATE + c.id) % 7 == 0:
			sim.emit({"t": GameState.Ev.FX, "fx": "meeting_talk", "id": c.id, "p": p})
	# The minutes: a chaired meeting's action items come out as research.
	if chair and b["work"] % Defs.MEETING_MINUTES_TICKS == 0:
		var fac := state.factions[c.faction]
		sim.add_stock(c.faction, fac.research + 1, fac.craft)
		if until < 0:
			_minutes[c.faction] += 1


## The Rally Flag counts as a meeting: a new flag lifts the mood of every fighter of a keeper with
## a Conference Room.
func _tick_rally_meetings() -> void:
	for fac in state.factions:
		var flag := state.arsenal.rally_of(fac.id)
		if flag == _rally_seen[fac.id]:
			continue
		_rally_seen[fac.id] = flag
		if flag.x < 0 or not fac.alive or sim.rooms_of(fac.id, Defs.Room.CONFERENCE) == 0:
			continue
		var n := 0
		for c: Creature in state.creatures.values():
			if c.faction == fac.id and Spells.is_fighter(c.kind) and c.state != Defs.CState.DOWN \
					and c.state != Defs.CState.CARRIED:
				ai.change_mood(c, Defs.RALLY_MEETING_MOOD)
				n += 1
		if n > 0:
			sim.emit({"t": GameState.Ev.FX, "fx": "rally_meeting", "p": flag, "f": fac.id, "n": n})
			sim.notice(fac.id, "The rally counts as a meeting: +%d morale for %d fighters." % [int(Defs.RALLY_MEETING_MOOD), n],
				"rally_meeting", "", state.grid.idx(flag), 10 * Defs.TICK_RATE)


# --- CreatureAI hooks ------------------------------------------------------------------------

## Urgent imp work (before digging): burning racks, then captives for the HR Office.
func urgent_job(c: Creature) -> Dictionary:
	var job := _find_fire(c)
	if job.is_empty():
		job = _find_capture(c)
	return job


## Imp work after digging and hauling gold: remains for Shredding & Recycling.
func haul_job(c: Creature) -> Dictionary:
	return _find_haul(c)


func work(c: Creature, b: Dictionary, job: Dictionary) -> void:
	match int(job["type"]):
		JOB_CAPTURE:
			_work_capture(c, b, job)
		JOB_HAUL:
			_work_haul(c, b, job)
		JOB_EXTINGUISH:
			_work_extinguish(c, b, job)
		JOB_MEETING:
			_work_meeting(c, b, job)
		_:
			ai._finish_job(c, b)


## Release what a job of ours holds (CreatureAI.drop_job).
func drop(c: Creature, b: Dictionary, job: Dictionary) -> void:
	var g := state.grid
	match int(job["type"]):
		JOB_CAPTURE:
			_drop_capture(c, b, job)
		JOB_HAUL:
			_drop_haul(c, b, job)
		JOB_EXTINGUISH:
			if job.has("fire"):
				ai._release(fire_reserved, g.idx(job["fire"]), c.id)
		JOB_MEETING:
			ai._release(ai.work_reserved, g.idx(job["stand"]), c.id)
