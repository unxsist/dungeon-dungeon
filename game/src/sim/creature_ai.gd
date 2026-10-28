class_name CreatureAI
extends RefCounted
## Host-only creature behaviour.
##
## Workers (imps): carry knocked-out creatures to the Lair > dig marked walls > deliver gold >
## claim floor > reinforce walls > wander.
## Creatures with needs: quit when furious for too long > sleep when tired > eat when
## hungry > brawl when angry > strike when owed wages > train > work a shift in their room > wander.
## Dropped by the hand on its work room (or a fighter on the Training Room), a creature is
## "assigned": it works there without slacking until it needs sleep, food or pay.
## Everyone checks for enemies nearby first: staff engage them, imps flee, and cowards (goblins)
## flee once hurt; everyone hit fights back unless it is a hurt coward that can get away.
## Heroes run on HeroAI; hits and XP go through Combat.
##
## Rescues (Job.RESCUE): an imp walks to a knocked-out creature (Defs.CState.DOWN) and carries it
## (CState.CARRIED, its tile follows the imp) to a Lair bed. Its own keeper's staff recover there;
## a rival keeper's staff lie down for an onboarding period (Defs.HEADHUNT_TICKS) and are then
## headhunted: they switch employer (GameState.Ev.OWNER).
## Keeper powers hook in via Spells (rallies, overtime) and Traps (imps install traps;
## nobody walks through another keeper's door: Traps.door_at).
## Raids on enemy hearts (Job.RAID, Job.HEART) are decided in Raids.
##
## Brains hold host-only data per creature id: job, path, exact needs and mood, owed
## wages, rage (seconds spent furious) and complaint cooldowns.

enum Job { DIG, CLAIM, DELIVER, REINFORCE, WANDER, SLEEP, EAT, WORK, FIGHT, STRIKE, QUIT, COMBAT, FLEE, TRAIN, RALLY, INSTALL, RAID, HEART, RESCUE, STAFF }
## Job.STAFF: the new employees' roles ("meeting", "temp", "service", "hack"), run by StaffRoles.

const NO_TILE := Vector2i(-1, -1)

var sim: Simulation
var state: GameState
var brains: Dictionary = {}
## wall tile index -> {face_dir_index: creature id}
var dig_slots: Dictionary = {}
## QA (perf): _area_key -> [retry tick, mark count] after a dig search came up empty, and -> retry
## tick after a search found nothing to claim (or nothing at all).
var no_dig: Dictionary = {}
var no_claim: Dictionary = {}
const SEARCH_AREA := 16
## tile index -> creature id (claim stand tiles, reinforce walls, break room tiles)
var claim_reserved: Dictionary = {}
var reinforce_reserved: Dictionary = {}
var eat_reserved: Dictionary = {}
var work_reserved: Dictionary = {}
## Knocked-out creature id -> id of the imp fetching or carrying it.
var rescue_reserved: Dictionary = {}
## Knocked-out creature id -> tick until which no imp should try to fetch it (unreachable).
var _rescue_skip: Dictionary = {}
## Per faction: tiles of awake charming creatures (succubi), rebuilt every second.
var _charmers: Array = []
## faction -> creatures that can fight or be fought this tick (not held, not down).
var _combatants: Dictionary = {}
## Knocked-out keeper staff this tick (imps carry them off).
var _downed: Array[Creature] = []


func _init(simulation: Simulation) -> void:
	sim = simulation
	state = sim.state


func tick_all() -> void:
	var needs_tick := state.tick % Defs.TICK_RATE == 0
	sim.traps.ensure()
	if needs_tick:
		_collect_charmers()
	_collect_combatants()
	for id in state.creatures.keys():
		var c: Creature = state.creatures.get(id)
		if not c:
			continue
		# --- Explore: unaffiliated creatures (applicants, ex-employees, outpost guards) ---
		if c.faction == Defs.NEUTRAL:
			sim.explore.tick_neutral(c)
			continue
		if Defs.is_hero(c.kind):
			sim.heroes.tick_hero(c, brain(c))
			continue
		if needs_tick and Defs.creature_prop(c.kind, "needs"):
			_tick_needs(c)
		_tick_creature(c)


func brain(c: Creature) -> Dictionary:
	var b: Dictionary = brains.get(c.id, {})
	if b.is_empty():
		b = {"job": {}, "path": [], "pi": 0, "wait": c.id % 5, "work": 0,
			"energy": float(c.energy), "food": float(c.food), "mood": float(c.mood), "owed": c.owed,
			"rage": 0, "no_bed": 0, "complain_cd": 5 + c.id % 7, "quit": false, "hits": 0}
		brains[c.id] = b
	return b


# --- Hooks from commands --------------------------------------------------------

func on_picked_up(c: Creature) -> void:
	var b := brain(c)
	# Snatched from an imp's shoulder, or out of a rival's Lair mid-onboarding.
	_release_carrier(c)
	_cancel_onboarding(c, b)
	drop_job(c, b)
	_set_state(c, Defs.CState.HELD)


func on_dropped(c: Creature) -> void:
	var b := brain(c)
	b.erase("assigned")
	if c.hp > 0 and sim.drama.on_dropped(c, b):
		return  # DRAMA: dropped on its own portal: fired
	if c.hp <= 0:
		# Still knocked out: back on the floor for the rest of its count.
		_set_state(c, Defs.CState.DOWN)
		b["wait"] = maxi(Defs.DAZED_TICKS, int(b.get("down_until", 0)) - state.tick)
		return
	_set_state(c, Defs.CState.DAZED)
	b["wait"] = Defs.DAZED_TICKS
	_assign_room(c, b)
	sim.raids.on_dropped(c, b)


## Dropped on its own work room (a fighter: on the Training Room), a creature gets to work there
## right away and sticks to it until it needs sleep, food or pay.
func _assign_room(c: Creature, b: Dictionary) -> void:
	if not Defs.creature_prop(c.kind, "needs") or Defs.is_hero(c.kind):
		return
	var g := state.grid
	var room := g.get_room(c.tile)
	if room == Defs.Room.NONE or not g.is_owned_by(c.tile, c.faction):
		return
	var work_room: int = Defs.cprop(c.kind, "work_room", Defs.Room.NONE)
	var trains: float = Defs.cprop(c.kind, "trains", 0.0)
	if room == work_room or (room == Defs.Room.TRAINING and trains > 0.0 and c.level < _train_cap()):
		b["assigned"] = room
		b["wait"] = 2
		sim.emit({"t": GameState.Ev.FX, "fx": "assigned", "id": c.id, "p": c.tile, "r": room})


func on_slapped(c: Creature) -> void:
	var b := brain(c)
	if Defs.creature_prop(c.kind, "needs"):
		b["mood"] = clampf(b["mood"] + Defs.MOOD_SLAP, 0.0, 100.0)
		_sync_needs(c, b)
	sim.drama.on_slapped(c, b)  # DRAMA: pockets emptied, letters torn up, requests counting slaps
	var job: Dictionary = b["job"]
	# A slap wakes sleepers and interrupts idling.
	if not job.is_empty() and (job["type"] == Job.WANDER or job["type"] == Job.SLEEP):
		drop_job(c, b)
		_set_state(c, Defs.CState.IDLE)
		b["wait"] = 0


## Make idle and wandering workers of a faction look for work right away.
func wake_idle(f: int) -> void:
	for c: Creature in state.creatures.values():
		if c.faction != f or c.state == Defs.CState.HELD or c.state == Defs.CState.DAZED or c.state == Defs.CState.DOWN \
				or c.state == Defs.CState.CARRIED:
			continue
		if not Defs.creature_prop(c.kind, "worker"):
			continue
		var b := brain(c)
		if b["job"].is_empty() or b["job"]["type"] == Job.WANDER:
			drop_job(c, b)
			# QA (perf): spread over 4 ticks, so a dozen idle imps don't each search the whole map
			# for work in the same tick (70+ ms spikes). Only ever shortens a wait: keepers call
			# this often, and resetting it every time kept some imps waiting forever.
			b["wait"] = mini(int(b.get("wait", 0)), c.id % 4)


# --- Core loop ----------------------------------------------------------------

func _tick_creature(c: Creature) -> void:
	if c.state == Defs.CState.HELD or c.state == Defs.CState.CARRIED or c.is_moving(state.tick):
		return
	# STAFF: stuck in a Mandatory Compliance Training (the Regional Manager).
	if sim.abilities.stunned(c):
		return
	var b := brain(c)
	if b["wait"] > 0:
		b["wait"] -= 1
		return
	if c.state == Defs.CState.DAZED:
		_set_state(c, Defs.CState.IDLE)
	elif c.state == Defs.CState.DOWN:
		if b.has("onboard_f"):
			_finish_onboarding(c, b)
			return
		# Rooms: a captive in an HR booth signs with its captor (RoomRules).
		if b.has("hr_f") and sim.room_rules.finish_captive(c, b):
			return
		_get_up(c, b)

	var jt: int = b["job"].get("type", -1)
	# Imps with a colleague over the shoulder keep going.
	# (COMBAT: a Strategic Retreat ignores enemies until it is home.)
	if jt != Job.COMBAT and jt != Job.FLEE and not b["quit"] and not b.has("carry_id") \
			and (jt < 0 or (state.tick + c.id) % Defs.COMBAT_SCAN_TICKS == 0) \
			and not state.arsenal.has_effect(c.id, "retreat", state.tick) and _react_to_threats(c, b):
		return

	var path: Array = b["path"]
	if b["pi"] < path.size():
		var nxt: Vector2i = path[b["pi"]]
		if not state.grid.can_step(c.tile, nxt) or sim.traps.blocks(c.faction, state.grid.idx(nxt)):
			drop_job(c, b)
			b["wait"] = 4
			return
		if c.state != Defs.CState.WALK:
			_set_state(c, Defs.CState.WALK)
		var dur := step_ticks(c, c.tile, nxt)
		var from := c.tile
		sim.emit({"t": GameState.Ev.MOVE, "id": c.id, "from": from, "to": nxt,
			"t0": state.tick, "t1": state.tick + dur})
		if b.has("carry_id") and state.creatures.has(b["carry_id"]):
			sim.emit({"t": GameState.Ev.MOVE, "id": b["carry_id"], "from": from, "to": nxt,
				"t0": state.tick, "t1": state.tick + dur})
		b["pi"] += 1
		return

	var job: Dictionary = b["job"]
	if job.is_empty():
		if Defs.creature_prop(c.kind, "worker"):
			_decide_worker(c, b)
		else:
			_decide_needs(c, b)
		return
	if OfficeDrama.is_job(job["type"]):  # DRAMA: imps putting out office fires
		sim.drama.work(c, b, job)
		return
	# Rooms: captures, hauling remains, fires and meetings are RoomRules jobs.
	if RoomRules.is_job(job["type"]):
		sim.room_rules.work(c, b, job)
		return
	match job["type"]:
		Job.DIG:
			_work_dig(c, b, job)
		Job.CLAIM:
			_work_claim(c, b, job)
		Job.DELIVER:
			_work_deliver(c, b)
		Job.REINFORCE:
			_work_reinforce(c, b, job)
		Job.SLEEP:
			_work_sleep(c, b, job)
		Job.EAT:
			_work_eat(c, b, job)
		Job.WORK:
			_work_shift(c, b, job)
		Job.FIGHT:
			_work_fight(c, b, job)
		Job.STRIKE:
			_work_strike(c, b)
		Job.QUIT:
			sim.despawn_creature(c, "quit")
		Job.COMBAT:
			_work_combat(c, b, job)
		Job.FLEE:
			drop_job(c, b)
			_set_state(c, Defs.CState.IDLE)
			b["wait"] = 4
		Job.TRAIN:
			_work_train(c, b, job)
		Job.RAID:
			_finish_job(c, b)
		Job.HEART:
			sim.raids.work_heart(c, b, job)
		Job.WANDER:
			drop_job(c, b)
			_set_state(c, Defs.CState.IDLE)
			b["wait"] = sim.rng.randi_range(10, 40)
		Job.RALLY:
			_finish_job(c, b)
			b["wait"] = 4
		Job.INSTALL:
			sim.traps.work_install(c, b, job)
		Job.RESCUE:
			_work_rescue(c, b, job)
		Job.STAFF:
			sim.staff.work(c, b, job)


func _assign(b: Dictionary, job: Dictionary) -> void:
	b["job"] = job
	b["path"] = job.get("path", [])
	b["pi"] = 0
	b["work"] = 0


# --- Workers ------------------------------------------------------------------

func _decide_worker(c: Creature, b: Dictionary) -> void:
	var rescue := _find_rescue(c)
	if not rescue.is_empty():
		rescue_reserved[rescue["victim"]] = c.id
		_assign(b, rescue)
		return
	# Rooms: burning server racks, then captives for the HR Office (RoomRules).
	var urgent := sim.room_rules.urgent_job(c)
	if urgent.is_empty():
		urgent = sim.drama.fire_job(c)  # DRAMA: office fires (the Arsonist)
	if not urgent.is_empty():
		_assign(b, urgent)
		return
	var cap: int = Defs.creature_prop(c.kind, "carry_capacity")
	var f := c.faction
	var want_dig := sim.mark_count[f] > 0 and not _dig_hopeless(c, c.carry < cap) and _dig_face_open(c, c.carry < cap)
	var room_for_gold := state.factions[f].gold < sim.gold_capacity(f)
	if c.carry > 0 and not room_for_gold:
		sim.notice(f, "Your treasury is full! Build more Treasury tiles.", "treasury_full")
	var want_claim := state.tick >= int(no_claim.get(_area_key(c, 0), -1))
	var want_deliver := c.carry > 0 and room_for_gold
	# QA (perf): nothing at all within reach a moment ago (no dig, delivery, claim or reinforce job):
	# skip the search; the imp wanders and asks again later.
	var nothing := not want_dig and not want_deliver and not want_claim and state.tick < int(no_claim.get(_area_key(c, 1), -1))
	var job := {} if nothing else _search_work(c, want_dig, c.carry < cap, want_deliver, want_claim)
	var found := int(job.get("type", -1))
	if not nothing and not want_dig and not want_deliver and not want_claim and found == -1:
		no_claim[_area_key(c, 1)] = state.tick + Defs.DIG_RETRY_TICKS
	if want_claim and (found == Job.REINFORCE or found == -1):
		# QA (perf): no claimable floor within reach (a big open map, all claimed): the search went
		# over every reachable tile for one. The keeper's other imps nearby skip that part a moment.
		no_claim[_area_key(c, 0)] = state.tick + Defs.DIG_RETRY_TICKS
	if want_dig and job.get("type", -1) != Job.DIG:
		# QA (perf): the marked walls with a free face are out of reach (across lava, deep in an open
		# map): the search covered everything it could. Don't repeat it for every idle imp nearby.
		no_dig[_area_key(c, 3 if c.carry < cap else 2)] = [state.tick + Defs.DIG_RETRY_TICKS, sim.mark_count[f]]
	# Delivering crafted traps and doors comes after digging and hauling gold.
	if job.is_empty() or (job["type"] != Job.DIG and job["type"] != Job.DELIVER):
		var delivery := sim.traps.find_job(c)
		if not delivery.is_empty():
			job = delivery
	# Rooms: remains for Shredding & Recycling come before claiming and reinforcing (RoomRules).
	if job.is_empty() or job["type"] == Job.CLAIM or job["type"] == Job.REINFORCE:
		var haul := sim.room_rules.haul_job(c)
		if not haul.is_empty():
			job = haul
	if job.is_empty():
		_start_wander(c, b, 4)
		return
	match job["type"]:
		Job.DIG:
			var wi := state.grid.idx(job["wall"])
			var slots: Dictionary = dig_slots.get(wi, {})
			slots[job["face"]] = c.id
			dig_slots[wi] = slots
		Job.CLAIM:
			claim_reserved[state.grid.idx(job["stand"])] = c.id
		Job.REINFORCE:
			reinforce_reserved[state.grid.idx(job["wall"])] = c.id
	_assign(b, job)


## QA (perf): the last full dig search (can_mine or not) by one of c's keeper's imps near c found
## no dig job: skip the dig part for DIG_RETRY_TICKS, unless the keeper's marks changed since.
func _dig_hopeless(c: Creature, can_mine: bool) -> bool:
	var e: Array = no_dig.get(_area_key(c, 3 if can_mine else 2), [])
	return not e.is_empty() and state.tick < int(e[0]) and sim.mark_count[c.faction] == int(e[1])


## QA (perf): the key of what c's keeper's imps in c's SEARCH_AREA block learned (slot 0: nothing to
## claim, 1: nothing at all, 2/3: no dig job, without/with room to mine). Per block, not per keeper, so
## an imp shut in somewhere doesn't stop the others.
func _area_key(c: Creature, slot: int) -> int:
	return ((c.faction * 64 + c.tile.x / SEARCH_AREA) * 64 + c.tile.y / SEARCH_AREA) * 4 + slot


## Breadth-first search over walkable tiles for the nearest worker job.
## Priority: dig > deliver gold > claim > reinforce. Full imps skip gold veins.
func _search_work(c: Creature, want_dig: bool, can_mine: bool, want_deliver: bool, want_claim := true) -> Dictionary:
	var g := state.grid
	var f := c.faction
	var n := g.width * g.height
	var parent := PackedInt32Array()
	parent.resize(n)
	parent.fill(-2)
	var start := g.idx(c.tile)
	parent[start] = -1
	var queue := PackedInt32Array([start])
	var head := 0
	var heart := state.factions[f].heart
	var door_at := sim.traps.door_at
	var deliver_at := -1
	var claim_at := -1
	var reinforce_at := -1
	var reinforce_wall := NO_TILE

	while head < queue.size():
		var i := queue[head]
		head += 1
		var p := g.pos(i)
		var own_tile := g.owner[i] == f + 1
		for di in 4:
			var w := p + Grid.DIRS4[di]
			if not g.in_bounds(w):
				continue
			var wi := g.idx(w)
			var wk := g.kind[wi]
			if want_dig and (g.marks[wi] & (1 << f)) != 0 and Defs.is_diggable(wk) \
					and (can_mine or (wk != Defs.Tile.GOLD and wk != Defs.Tile.GEM)):
				var face := (di + 2) % 4
				var slots: Dictionary = dig_slots.get(wi, {})
				if not slots.has(face):
					return {"type": Job.DIG, "stand": p, "wall": w, "face": face, "path": _path_to(parent, i)}
			if reinforce_at < 0 and own_tile and wk == Defs.Tile.EARTH and g.owner[wi] == 0 \
					and (g.marks[wi] & (1 << f)) == 0 and not reinforce_reserved.has(wi):
				reinforce_at = i
				reinforce_wall = w
		if want_deliver and deliver_at < 0 and _is_drop_off(p, f, heart):
			deliver_at = i
		if want_claim and claim_at < 0 and not claim_reserved.has(i) and claimable_by(p, f):
			claim_at = i
		if not want_dig and (deliver_at >= 0 or not want_deliver) and (claim_at >= 0 or not want_claim and reinforce_at >= 0):
			break
		_expand(g, i, parent, queue, door_at, f + 1)

	if deliver_at >= 0:
		return {"type": Job.DELIVER, "stand": g.pos(deliver_at), "path": _path_to(parent, deliver_at)}
	if claim_at >= 0:
		return {"type": Job.CLAIM, "stand": g.pos(claim_at), "path": _path_to(parent, claim_at)}
	if reinforce_at >= 0:
		return {"type": Job.REINFORCE, "stand": g.pos(reinforce_at), "wall": reinforce_wall,
			"path": _path_to(parent, reinforce_at)}
	return {}


# --- QA (perf): skip the dig search when no marked wall has a free face to dig from -------------

## Could _search_work find a dig job at all: a wall marked by c's keeper (gold and gems only if c
## can mine) with a free dig face whose stand tile is walkable? When there is none, the search
## would cover the whole map for nothing (marks deep in rock, every face taken); without want_dig
## it returns the very same job, sooner.
func _dig_face_open(c: Creature, can_mine: bool) -> bool:
	var g := state.grid
	var f := c.faction
	var bit := 1 << f
	for v in 256:
		if (v & bit) == 0:
			continue
		var wi := g.marks.find(v)
		while wi >= 0:
			var wk := g.kind[wi]
			if Defs.is_diggable(wk) and (can_mine or (wk != Defs.Tile.GOLD and wk != Defs.Tile.GEM)):
				var w := g.pos(wi)
				var slots: Dictionary = dig_slots.get(wi, {})
				for di in 4:
					var stand := w - Grid.DIRS4[di]
					if g.in_bounds(stand) and not slots.has((di + 2) % 4) and (stand == c.tile or g.is_walkable(stand)):
						return true
			wi = g.marks.find(v, wi + 1)
		if v >= (1 << state.factions.size()) - 1:
			break
	return false


## Gold can be dropped next to the heart or on any own treasury tile.
func _is_drop_off(p: Vector2i, f: int, heart: Vector2i) -> bool:
	var g := state.grid
	var i := g.idx(p)
	if g.room[i] == Defs.Room.TREASURY and g.owner[i] == f + 1:
		return true
	return heart.x >= 0 and p != heart and absi(p.x - heart.x) <= 1 and absi(p.y - heart.y) <= 1


## A tile the faction's imps may claim: claimable floor next to its territory. Another keeper's
## heart room can't be taken.
func claimable_by(p: Vector2i, f: int) -> bool:
	var g := state.grid
	var i := g.idx(p)
	return Defs.tile_prop(g.kind[i], "claimable") and g.owner[i] != f + 1 and g.touches_faction(p, f) \
		and (g.room[i] != Defs.Room.HEART or g.owner[i] == 0)


func _work_dig(c: Creature, b: Dictionary, job: Dictionary) -> void:
	var g := state.grid
	var w: Vector2i = job["wall"]
	var wi := g.idx(w)
	var k := g.kind[wi]
	if not Defs.is_diggable(k) or not g.is_marked_by(w, c.faction):
		_finish_job(c, b)
		return
	if c.state != Defs.CState.DIG or c.target != w:
		_set_state(c, Defs.CState.DIG, w)
		b["work"] = Defs.HIT_TICKS / 2
	b["work"] += 1
	if b["work"] < Defs.HIT_TICKS:
		return
	b["work"] = 0
	# --- Explore: gem seams never wear down.
	if k == Defs.Tile.GEM:
		sim.explore.mine_gem(c, b, w)
		return

	var cap: int = Defs.creature_prop(c.kind, "carry_capacity")
	if k == Defs.Tile.GOLD and c.carry >= cap:
		_finish_job(c, b)
		return
	var power: int = Defs.creature_prop(c.kind, "dig_power")
	var dmg := mini(int(power * (1.0 + 0.1 * (c.level - 1)) * sim.spells.work_mult(c)), g.hp[wi])
	var hp := g.hp[wi] - dmg
	sim.emit({"t": GameState.Ev.FX, "fx": "hit", "id": c.id, "p": w})
	if k == Defs.Tile.GOLD:
		var gain := mini(int(dmg * Defs.GOLD_PER_DAMAGE * sim.corp.gold_mult()), cap - c.carry)
		sim.rules.add(c.faction, "gold", gain)
		sim.emit({"t": GameState.Ev.CARRY, "id": c.id, "g": c.carry + gain})
	if hp > 0:
		sim.emit({"t": GameState.Ev.TILE_HP, "p": w, "h": hp})
		return
	dig_out(w)
	_finish_job(c, b)


## A wall is dug out (by an imp, or a hero tunnelling in): it becomes unowned floor.
func dig_out(w: Vector2i) -> void:
	var g := state.grid
	var wi := g.idx(w)
	var m := g.marks[wi]
	for f in state.factions.size():
		if m & (1 << f):
			sim.mark_count[f] -= 1
	dig_slots.erase(wi)
	reinforce_reserved.erase(wi)
	sim.emit({"t": GameState.Ev.TILE, "p": w, "k": Defs.Tile.FLOOR, "o": Defs.NO_FACTION, "h": 0, "e": g.elev[wi]})
	sim.emit({"t": GameState.Ev.FX, "fx": "dug", "p": w})


func _work_claim(c: Creature, b: Dictionary, job: Dictionary) -> void:
	var p: Vector2i = job["stand"]
	if c.tile != p or not claimable_by(p, c.faction):
		_finish_job(c, b)
		return
	if c.state != Defs.CState.CLAIM:
		_set_state(c, Defs.CState.CLAIM, p)
		b["work"] = 0
	b["work"] += 1
	var g := state.grid
	var i := g.idx(p)
	# Taking over another keeper's floor takes longer.
	var slow := Defs.ENEMY_CLAIM_FACTOR if g.owner[i] != 0 else 1
	if b["work"] * sim.spells.work_mult(c) < int(Defs.creature_prop(c.kind, "claim_ticks")) * slow:
		return
	sim.emit({"t": GameState.Ev.TILE, "p": p, "k": g.kind[i], "o": c.faction, "h": g.hp[i], "e": g.elev[i]})
	sim.emit({"t": GameState.Ev.FX, "fx": "claim", "p": p, "f": c.faction})
	_finish_job(c, b)


func _work_reinforce(c: Creature, b: Dictionary, job: Dictionary) -> void:
	var g := state.grid
	var w: Vector2i = job["wall"]
	var wi := g.idx(w)
	if g.kind[wi] != Defs.Tile.EARTH or g.owner[wi] != 0 or g.is_marked_by(w, c.faction) \
			or not g.is_owned_by(c.tile, c.faction):
		_finish_job(c, b)
		return
	if c.state != Defs.CState.REINFORCE:
		_set_state(c, Defs.CState.REINFORCE, w)
		b["work"] = 0
	b["work"] += 1
	if b["work"] % Defs.HIT_TICKS == 0:
		sim.emit({"t": GameState.Ev.FX, "fx": "hit", "id": c.id, "p": w})
	if b["work"] * sim.spells.work_mult(c) < Defs.REINFORCE_TICKS:
		return
	sim.emit({"t": GameState.Ev.TILE, "p": w, "k": Defs.Tile.EARTH, "o": c.faction,
		"h": Defs.REINFORCED_HP, "e": g.elev[wi]})
	sim.emit({"t": GameState.Ev.FX, "fx": "reinforce", "p": w, "f": c.faction})
	_finish_job(c, b)


func _work_deliver(c: Creature, b: Dictionary) -> void:
	if c.carry > 0:
		var accepted := sim.deposit_gold(c.faction, c.carry)
		if accepted > 0:
			sim.emit({"t": GameState.Ev.FX, "fx": "coins", "id": c.id, "p": c.tile, "amount": accepted})
			sim.emit({"t": GameState.Ev.CARRY, "id": c.id, "g": c.carry - accepted})
	_finish_job(c, b)


# --- Creatures with needs -----------------------------------------------------

## Add wages owed (payday).
func add_owed(c: Creature, amount: int) -> void:
	amount = sim.drama.wage(c, amount)  # DRAMA: penny pinchers
	var b := brain(c)
	b["owed"] += amount
	_sync_needs(c, b)


func on_paid(c: Creature) -> void:
	var b := brain(c)
	b["owed"] = 0
	b["mood"] = minf(100.0, b["mood"] + Defs.MOOD_PAID)
	_sync_needs(c, b)
	sim.drama.on_paid(c)  # DRAMA: wages paid tear up a resignation letter


func forget(c: Creature) -> void:
	var b := brain(c)
	if c.state == Defs.CState.CARRIED:
		var carrier: Dictionary = brains.get(int(b.get("carrier", -1)), {})
		if not carrier.is_empty() and int(carrier.get("carry_id", -1)) == c.id:
			carrier.erase("carry_id")
	drop_job(c, b)
	rescue_reserved.erase(c.id)
	_rescue_skip.erase(c.id)
	brains.erase(c.id)


func _collect_charmers() -> void:
	_charmers.clear()
	for f in state.factions.size():
		_charmers.append([])
	for c: Creature in state.creatures.values():
		if Defs.cprop(c.kind, "charm", false) and c.state != Defs.CState.SLEEP and c.state != Defs.CState.HELD \
				and c.state != Defs.CState.DOWN and c.state != Defs.CState.CARRIED:
			_charmers[c.faction].append(c.tile)


func _tick_needs(c: Creature) -> void:
	var b := brain(c)
	var working := c.state == Defs.CState.WORK \
		or (c.state == Defs.CState.TRAIN and float(Defs.cprop(c.kind, "trains", 0.0)) >= 0.5)
	var sleeping := c.state == Defs.CState.SLEEP
	if not sleeping:
		var tire: float = Defs.creature_prop(c.kind, "tire_per_sec") * (1.5 if working else 1.0)
		tire *= sim.drama.tire_mult(c, working)  # DRAMA: workaholics
		b["energy"] = maxf(0.0, b["energy"] - tire)
	b["food"] = maxf(0.0, b["food"] - Defs.creature_prop(c.kind, "hunger_per_sec"))
	if b["no_bed"] > 0:
		b["no_bed"] -= 1

	# Mood drifts with how the creature is treated.
	var r: Dictionary = Defs.MOOD_RATES
	var delta := 0.0
	var gripe := ""
	if b["owed"] > 0:
		delta += r["unpaid"]
		gripe = "unpaid"
	if b["food"] < Defs.FOOD_LOW:
		delta += r["hungry"]
		if gripe == "":
			gripe = "hungry"
	if b["energy"] < 10.0:
		delta += r["exhausted"]
		if gripe == "":
			gripe = "tired"
	if b["no_bed"] > 0:
		delta += r["no_bed"]
		if gripe == "":
			gripe = "no_bed"
	var room: int = Defs.cprop(c.kind, "work_room", Defs.Room.NONE)
	if room != Defs.Room.NONE and sim.rooms_of(c.faction, room) == 0:
		delta += r["no_work"]
		if gripe == "":
			gripe = "no_work"
	if working:
		delta += r["working"]
	if gripe == "":
		delta += r["content"]
	if not Defs.cprop(c.kind, "charm", false):
		for t: Vector2i in _charmers[c.faction]:
			if absi(t.x - c.tile.x) <= Defs.CHARM_RADIUS and absi(t.y - c.tile.y) <= Defs.CHARM_RADIUS:
				delta += r["charmed"]
				break
	delta = sim.drama.mood_delta(c, b, delta)  # DRAMA: traits, office fires
	b["mood"] = clampf(b["mood"] + delta, 0.0, 100.0)

	# Complaints, rage, quitting.
	b["complain_cd"] -= 1
	if b["mood"] < Defs.MOOD_COMPLAIN and b["complain_cd"] <= 0 and c.state != Defs.CState.HELD:
		b["complain_cd"] = 12 + sim.rng.randi_range(0, 8)
		var why := gripe if gripe != "" else "grumpy"
		sim.emit({"t": GameState.Ev.FX, "fx": "complain", "id": c.id, "p": c.tile, "why": why})
		sim.notice(c.faction, "%s is unhappy (%s)." % [OfficeDrama.who(c), _gripe_text(why)], "complain", "", state.grid.idx(c.tile),
			Defs.COMPLAIN_NOTICE_TICKS)  # QA
	if b["mood"] < Defs.MOOD_QUIT:
		b["rage"] += 1
	else:
		b["rage"] = maxi(0, b["rage"] - 2)
	if b["rage"] >= Defs.QUIT_AFTER_SEC * sim.drama.quit_patience(c) and not b["quit"]:  # DRAMA: the loyal hang on
		b["quit"] = true
		if c.state != Defs.CState.HELD:
			drop_job(c, b)
			b["wait"] = 0

	var max_hp := Defs.max_hp(c.kind, c.level)
	if sleeping and c.hp < max_hp:
		var hp := mini(max_hp, c.hp + Defs.SLEEP_HEAL_PER_SEC)
		sim.emit({"t": GameState.Ev.HP, "id": c.id, "hp": hp})
	_sync_needs(c, b)


static func _gripe_text(why: String) -> String:
	match why:
		"unpaid": return "wages unpaid"
		"hungry": return "hungry"
		"tired": return "exhausted"
		"no_bed": return "no bed"
		"no_work": return "nowhere to work"
	return "grumpy"


func _sync_needs(c: Creature, b: Dictionary) -> void:
	var e := clampi(roundi(b["energy"]), 0, 100)
	var fo := clampi(roundi(b["food"]), 0, 100)
	var m := clampi(roundi(b["mood"]), 0, 100)
	var o: int = b["owed"]
	if e != c.energy or fo != c.food or m != c.mood or o != c.owed:
		sim.emit({"t": GameState.Ev.NEEDS, "id": c.id, "e": e, "f": fo, "m": m, "o": o})


func _decide_needs(c: Creature, b: Dictionary) -> void:
	var f := c.faction
	if b["quit"]:
		var exit := _find(c, func(p: Vector2i, i: int) -> bool:
			return state.grid.kind[i] == Defs.Tile.PORTAL and state.grid.owner[i] == f + 1)
		if exit.is_empty():
			sim.despawn_creature(c, "quit")
			return
		exit["type"] = Job.QUIT
		_assign(b, exit)
		return
	# COMBAT: a Strategic Retreat takes the fighter home before anything else.
	if sim.spells.retreat_job(c, b):
		return
	# --- Corporate events (fire drills, parties, power cuts, retreats) come first.
	if sim.corp.decide(c, b):
		return
	var assigned := int(b.get("assigned", -1))
	if assigned < 0 and sim.spells.rally_job(c, b):
		return
	if sim.raids.decide(c, b):
		return
	# STAFF: temps skip sleep and food entirely.
	if sim.staff.decide_first(c, b):
		return
	# Rooms: unhappy staff sit in on a meeting in the Conference Room (RoomRules).
	if assigned < 0 and sim.room_rules.meeting_job(c, b):
		return
	if sim.drama.decide(c, b):
		return  # DRAMA: sick days, workaholics skipping breaks, hotheads, union reps
	var hurt := c.hp < Defs.max_hp(c.kind, c.level) * Defs.HEAL_BELOW
	# Content: the starving eat before they sleep off their wounds (else they starve in bed and quit).
	if b["food"] < Defs.FOOD_LOW / 2 and b["energy"] >= Defs.ENERGY_LOW and _snack_job(c, b):
		b.erase("assigned")
		return
	if b["energy"] < Defs.ENERGY_LOW or hurt:
		b.erase("assigned")
		var bed := _find_bed(c)
		if bed.is_empty():
			# No bed: curl up wherever, and resent it.
			if sim.rooms_of(f, Defs.Room.LAIR) == 0:
				sim.notice(f, "Your staff have nowhere to sleep. Build a Lair!", "no_bed")
			else:
				sim.notice(f, "The Lair is full: your %s has no bed and sleeps on the floor. Build more Lair!" % \
					Defs.creature_title(c.kind), "lair_full", "lair_full", _a_room_tile(f, Defs.Room.LAIR), Defs.CAPACITY_NOTICE_TICKS)
			b["no_bed"] = 60
			_assign(b, {"type": Job.SLEEP, "stand": c.tile, "path": []})
		else:
			_assign(b, bed)
		return
	if b["food"] < Defs.FOOD_LOW:
		b.erase("assigned")
		var snack := _find(c, func(p: Vector2i, i: int) -> bool:
			var g := state.grid
			return g.room[i] == Defs.Room.BREAK_ROOM and g.owner[i] == f + 1 \
				and g.room_val[i] > 0 and not eat_reserved.has(i))
		if not snack.is_empty():
			eat_reserved[state.grid.idx(snack["stand"])] = c.id
			snack["type"] = Job.EAT
			_assign(b, snack)
			return
		if sim.rooms_of(f, Defs.Room.BREAK_ROOM) == 0:
			sim.notice(f, "Your staff are hungry. Build or expand a Break Room!", "no_food")
		else:
			sim.notice(f, "The Break Room is out of snacks or every seat is taken. Expand it!",
				"breakroom_full", "breakroom_full", _a_room_tile(f, Defs.Room.BREAK_ROOM), Defs.CAPACITY_NOTICE_TICKS)
	if b["mood"] < Defs.MOOD_FIGHT and Defs.cprop(c.kind, "brave", false) and sim.rng.randf() < 0.35:
		var fight := _find_victim(c)
		if not fight.is_empty():
			_assign(b, fight)
			b["hits"] = 0
			return
	if b["owed"] > 0:
		b.erase("assigned")
		assigned = -1
		if Defs.cprop(c.kind, "strikes", false):
			_assign(b, {"type": Job.STRIKE, "path": []})
			return
	# STAFF: IT Support's rounds (re-arm traps, patch doors, hack a rival's).
	if sim.staff.decide_work(c, b):
		return
	var room: int = Defs.cprop(c.kind, "work_room", Defs.Room.NONE)
	# Crafters skip training while blueprints wait for crafting points.
	var needed: bool = Defs.cprop(c.kind, "output", "") == "craft" and sim.traps.wants_craft(f)
	var trains: float = Defs.cprop(c.kind, "trains", 0.0)
	if assigned == Defs.Room.TRAINING:
		trains = 1.0
	elif assigned >= 0 or needed:
		trains = 0.0
	if trains > 0.0 and c.level < _train_cap() and b["mood"] >= Defs.MOOD_FIGHT \
			and sim.rooms_of(f, Defs.Room.TRAINING) > 0 and sim.rng.randf() < trains:
		var gym := _find(c, func(p: Vector2i, i: int) -> bool:
			var g := state.grid
			return g.room[i] == Defs.Room.TRAINING and g.owner[i] == f + 1 and not work_reserved.has(i))
		if not gym.is_empty():
			work_reserved[state.grid.idx(gym["stand"])] = c.id
			gym["type"] = Job.TRAIN
			_assign(b, gym)
			return
		b.erase("assigned")
	# Furious staff refuse to work: they sulk (or brawl, above). Assigned or needed staff don't slack.
	if room != Defs.Room.NONE and b["mood"] >= Defs.MOOD_FIGHT \
			and (assigned == room or needed or sim.rng.randf() >= float(Defs.cprop(c.kind, "lazy", 0.0))):
		var spot := _find(c, func(p: Vector2i, i: int) -> bool:
			var g := state.grid
			return g.room[i] == room and g.owner[i] == f + 1 and not work_reserved.has(i))
		if not spot.is_empty():
			work_reserved[state.grid.idx(spot["stand"])] = c.id
			spot["type"] = Job.WORK
			_assign(b, spot)
			return
	b.erase("assigned")
	_start_wander(c, b, 8 if room == Defs.Room.NONE else 5)


## Content: send c to a free snack in its Break Room. True if it found one.
func _snack_job(c: Creature, b: Dictionary) -> bool:
	var f := c.faction
	var g := state.grid
	var snack := _find(c, func(_p: Vector2i, i: int) -> bool:
		return g.room[i] == Defs.Room.BREAK_ROOM and g.owner[i] == f + 1 and g.room_val[i] > 0 and not eat_reserved.has(i))
	if snack.is_empty():
		return false
	eat_reserved[g.idx(snack["stand"])] = c.id
	snack["type"] = Job.EAT
	_assign(b, snack)
	return true


## Content: does keeper f's Break Room have a snack left?
func _snack_left(f: int) -> bool:
	var g := state.grid
	for i in sim.tiles_of_room(Defs.Room.BREAK_ROOM):
		if g.owner[i] == f + 1 and g.room_val[i] > 0:
			return true
	return false


## Some tile of the faction's room (for notices), or -1.
func _a_room_tile(f: int, room: int) -> int:
	for i in sim.tiles_of_room(room):
		if state.grid.owner[i] == f + 1:
			return i
	return -1


## Knocked out: lies dazed for a while, wakes up hurt and sulking. Brawls never kill.
func _knock_out(c: Creature) -> void:
	var b := brain(c)
	drop_job(c, b)
	sim.emit({"t": GameState.Ev.HP, "id": c.id, "hp": maxi(1, Defs.max_hp(c.kind, c.level) / 4)})
	sim.emit({"t": GameState.Ev.FX, "fx": "ko", "id": c.id, "p": c.tile})
	_set_state(c, Defs.CState.DAZED)
	b["wait"] = Defs.KO_TICKS
	if Defs.creature_prop(c.kind, "needs"):
		b["mood"] = maxf(0.0, b["mood"] - 10.0)
		_sync_needs(c, b)


## Path to the creature's own bed, or claim the nearest free one. {} when there is none.
func _find_bed(c: Creature) -> Dictionary:
	var g := state.grid
	var own := -1
	for i in sim.tiles_of_room(Defs.Room.LAIR):
		if g.room_val[i] == c.id and g.owner[i] == c.faction + 1:
			own = i
			break
	var job := _find(c, func(p: Vector2i, i: int) -> bool:
		if own >= 0:
			return i == own
		return g.room[i] == Defs.Room.LAIR and g.owner[i] == c.faction + 1 and g.room_val[i] == 0)
	if job.is_empty():
		return {}
	var stand: Vector2i = job["stand"]
	if own < 0:
		sim.emit({"t": GameState.Ev.ROOM, "p": stand, "r": Defs.Room.LAIR, "v": c.id})
	job["type"] = Job.SLEEP
	return job


## The nearest colleague (other staff, never imps) to take it out on.
func _find_victim(c: Creature) -> Dictionary:
	var g := state.grid
	var at := {}
	for o: Creature in state.creatures.values():
		if o.id != c.id and o.faction == c.faction and o.state != Defs.CState.HELD and o.state != Defs.CState.CARRIED \
				and o.state != Defs.CState.DAZED and o.state != Defs.CState.DOWN and not Defs.creature_prop(o.kind, "worker"):
			at[g.idx(o.tile)] = o.id
	if at.is_empty():
		return {}
	var job := _find(c, func(p: Vector2i, i: int) -> bool: return at.has(i))
	if job.is_empty() or job["path"].size() > 12:
		return {}
	job["type"] = Job.FIGHT
	job["target"] = at[g.idx(job["stand"])]
	# Stop one tile short of the victim.
	if job["path"].size() > 0:
		job["path"].pop_back()
	return job


func _work_sleep(c: Creature, b: Dictionary, job: Dictionary) -> void:
	if c.state != Defs.CState.SLEEP:
		_set_state(c, Defs.CState.SLEEP, job["stand"])
	b["energy"] = minf(100.0, b["energy"] + Defs.creature_prop(c.kind, "sleep_per_sec") / Defs.TICK_RATE * sim.drama.sleep_mult(c))  # DRAMA: insomniacs
	# Content: rested but starving: get up for a snack (once a second, when the Break Room has one).
	if (state.tick + c.id) % Defs.TICK_RATE == 0 and b["food"] < Defs.FOOD_LOW / 2 and b["energy"] >= Defs.ENERGY_LOW * 2 \
			and _snack_left(c.faction):
		_sync_needs(c, b)
		_finish_job(c, b)
		return
	# Sleep until rested, and (in a bed) until the wounds have healed.
	if b["energy"] >= 100.0 and c.hp >= Defs.max_hp(c.kind, c.level) * Defs.HEALED_AT:
		_sync_needs(c, b)
		_finish_job(c, b)


func _work_eat(c: Creature, b: Dictionary, job: Dictionary) -> void:
	var g := state.grid
	var p: Vector2i = job["stand"]
	var i := g.idx(p)
	if c.tile != p or g.room[i] != Defs.Room.BREAK_ROOM or g.room_val[i] <= 0:
		_finish_job(c, b)
		return
	if c.state != Defs.CState.EAT:
		_set_state(c, Defs.CState.EAT, p)
		b["work"] = 0
	b["work"] += 1
	if b["work"] < int(Defs.creature_prop(c.kind, "eat_ticks")):
		return
	sim.emit({"t": GameState.Ev.ROOM, "p": p, "r": Defs.Room.BREAK_ROOM, "v": g.room_val[i] - 1})
	sim.emit({"t": GameState.Ev.FX, "fx": "eat", "id": c.id, "p": p})
	b["food"] = minf(100.0, b["food"] + Defs.creature_prop(c.kind, "snack_food"))
	_sync_needs(c, b)
	_finish_job(c, b)


func _work_shift(c: Creature, b: Dictionary, job: Dictionary) -> void:
	var g := state.grid
	var p: Vector2i = job["stand"]
	var room: int = Defs.cprop(c.kind, "work_room", Defs.Room.NONE)
	if c.tile != p or g.get_room(p) != room or not g.is_owned_by(p, c.faction):
		_finish_job(c, b)
		return
	if c.state != Defs.CState.WORK:
		_set_state(c, Defs.CState.WORK, p)
		b["work"] = 0
	b["work"] += 1
	if b["work"] % Defs.TICK_RATE == 0:
		var rate := roundi(int(Defs.cprop(c.kind, "rate", 1)) * sim.spells.work_mult(c))
		rate = sim.drama.work_rate(c, rate)  # DRAMA: workaholics, brown-nosers, lazy geniuses, arsonists
		var fac := state.factions[c.faction]
		match Defs.cprop(c.kind, "output", ""):
			"research":
				sim.add_stock(c.faction, fac.research + rate, fac.craft)
			"craft":
				sim.add_stock(c.faction, fac.research, fac.craft + rate)
			"gold":
				if sim.deposit_gold(c.faction, rate) > 0 and b["work"] % (Defs.TICK_RATE * 4) == 0:
					sim.emit({"t": GameState.Ev.FX, "fx": "audit", "id": c.id, "p": p})
			"legal", "meeting":
				sim.staff.work_output(c, b, Defs.cprop(c.kind, "output", ""), rate)
	if b["work"] >= Defs.WORK_SHIFT_TICKS:
		_finish_job(c, b)


func _work_strike(c: Creature, b: Dictionary) -> void:
	if c.state != Defs.CState.STRIKE:
		_set_state(c, Defs.CState.STRIKE, c.tile)
		b["work"] = 0
		sim.emit({"t": GameState.Ev.FX, "fx": "complain", "id": c.id, "p": c.tile, "why": "strike"})
		# QA: the memo once per striker, then a reminder at most every STRIKE_REMIND_TICKS (a strike
		# restarts every 10 s while wages are owed); the "strike" key still spaces strikers out.
		if state.tick - int(b.get("strike_said", -Defs.STRIKE_REMIND_TICKS)) >= Defs.STRIKE_REMIND_TICKS \
				and sim.notice_ready(c.faction, "strike"):
			b["strike_said"] = state.tick
			sim.notice(c.faction, "%s is on strike until wages are paid!" % OfficeDrama.who(c), "strike", "", state.grid.idx(c.tile))
	b["work"] += 1
	if b["work"] >= 200 or b["owed"] == 0:
		_finish_job(c, b)


func _work_fight(c: Creature, b: Dictionary, job: Dictionary) -> void:
	var victim := state.get_creature(job["target"])
	if not victim or victim.state == Defs.CState.HELD or victim.state == Defs.CState.DOWN \
			or maxi(absi(victim.tile.x - c.tile.x), absi(victim.tile.y - c.tile.y)) > 1:
		_finish_job(c, b)
		return
	if c.state != Defs.CState.FIGHT:
		_set_state(c, Defs.CState.FIGHT, victim.tile)
		b["work"] = 0
	b["work"] += 1
	if b["work"] % Defs.FIGHT_HIT_TICKS != 0:
		return
	var hp := victim.hp - sim.drama.brawl_damage(c, int(Defs.creature_prop(c.kind, "attack")))  # DRAMA: hotheads
	sim.emit({"t": GameState.Ev.FX, "fx": "fight", "id": c.id, "victim": victim.id, "p": victim.tile})
	if Defs.creature_prop(victim.kind, "needs"):
		var vb := brain(victim)
		vb["mood"] = maxf(0.0, vb["mood"] - 4.0)
		_sync_needs(victim, vb)
	if hp <= 0:
		sim.drama.brawl(c, victim)  # DRAMA: the brawl as office gossip
		_knock_out(victim)
		_finish_job(c, b)
		return
	sim.emit({"t": GameState.Ev.HP, "id": victim.id, "hp": hp})
	b["hits"] += 1
	if b["hits"] >= Defs.FIGHT_HITS:
		# Letting off steam helps a little.
		b["mood"] = minf(100.0, b["mood"] + 5.0)
		_finish_job(c, b)


# --- Combat -------------------------------------------------------------------

static func cheb(a: Vector2i, b: Vector2i) -> int:
	return maxi(absi(a.x - b.x), absi(a.y - b.y))


static func is_coward(kind: int) -> bool:
	return Defs.creature_prop(kind, "worker") or Defs.cprop(kind, "coward", false)


func _collect_combatants() -> void:
	_combatants.clear()
	_downed.clear()
	for c: Creature in state.creatures.values():
		if c.state == Defs.CState.DOWN and not Defs.is_hero(c.kind):
			_downed.append(c)
		if c.state == Defs.CState.HELD or c.state == Defs.CState.DOWN or c.state == Defs.CState.CARRIED:
			continue
		# --- Explore: sleeping walk-in applicants are nobody's enemy.
		if c.faction == Defs.NEUTRAL and not sim.explore.is_combatant(c):
			continue
		# Content: nor are dozing ex-employees and outpost guards until something wakes them.
		if c.faction == Defs.NEUTRAL and c.state == Defs.CState.SLEEP:
			continue
		if not _combatants.has(c.faction):
			_combatants[c.faction] = []
		_combatants[c.faction].append(c)


## Nearest creature of another side within radius (Chebyshev), skipping ignored ones.
## dangerous_only: skip imps and cowards (what imps and cowards are afraid of).
func nearest_enemy(c: Creature, radius: int, b: Dictionary = {}, dangerous_only := false) -> Creature:
	if _combatants.size() < 2:
		return null
	var ignore: Dictionary = b.get("ignore", {})
	var best: Creature = null
	var best_d := radius + 1
	for f: int in _combatants:
		if f == c.faction:
			continue
		for o: Creature in _combatants[f]:
			var d := cheb(c.tile, o.tile)
			if d < best_d and int(ignore.get(o.id, -1)) < state.tick and o.state != Defs.CState.DOWN \
					and o.state != Defs.CState.HELD and state.creatures.has(o.id) \
					and not (dangerous_only and is_coward(o.kind)) \
					and not (Defs.is_hero(c.kind) and Defs.is_hero(o.kind)):
				best_d = d
				best = o
	return best


## Engage (staff) or run from (imps, hurt cowards) enemies close by. True if it started a job.
## Healthy cowards (goblins) keep working; they only defend themselves when hit (on_attacked).
func _react_to_threats(c: Creature, b: Dictionary) -> bool:
	var coward := is_coward(c.kind)
	if coward and not Defs.creature_prop(c.kind, "worker") and not _hurt_coward(c):
		return false
	var radius := Defs.FLEE_RADIUS if coward else Defs.ENGAGE_RADIUS
	if c.state == Defs.CState.SLEEP:
		radius = Defs.SLEEP_ENGAGE_RADIUS
	# Cowards fear only fighters; raiders don't chase imps, they want the Heart.
	var foe := nearest_enemy(c, radius, b, coward or b.has("raid"))
	if not foe:
		return false
	if coward:
		return _start_flee(c, b, foe)
	# Content: a foe it can't get at (sealed in, across a cliff) and can't shoot is ignored for a while
	# before it drops what it is doing, or it would give up every meal and shift to stare at it.
	if cheb(c.tile, foe.tile) > maxi(1, int(Defs.cprop(c.kind, "range", 0))) \
			and chase_step(c.tile, foe.tile, false, c.faction) == NO_TILE:
		var ignore: Dictionary = b.get("ignore", {})
		ignore[foe.id] = state.tick + 200
		b["ignore"] = ignore
		return false
	engage(c, b, foe)
	return true


func _hurt_coward(c: Creature) -> bool:
	return c.hp < Defs.max_hp(c.kind, c.level) * Defs.COWARD_FLEE_HP


func engage(c: Creature, b: Dictionary, foe: Creature) -> void:
	drop_job(c, b)
	_assign(b, {"type": Job.COMBAT, "target": foe.id, "path": []})
	b["wait"] = 0


## Hit by someone: everyone hits back; imps and goblins below half health run instead (and still
## fight back when cornered).
func on_attacked(c: Creature, attacker: Creature) -> void:
	if c.state == Defs.CState.HELD or c.state == Defs.CState.DOWN or c.state == Defs.CState.CARRIED or Defs.is_hero(c.kind):
		return
	_rally(c, attacker)
	var b := brain(c)
	var jt: int = b["job"].get("type", -1)
	if jt == Job.COMBAT or jt == Job.FLEE:
		return
	if is_coward(c.kind) and _hurt_coward(c):
		if not _start_flee(c, b, attacker):
			engage(c, b, attacker)
		return
	engage(c, b, attacker)


## Call for backup: brave colleagues nearby (awake, not busy fighting) join in.
func _rally(c: Creature, attacker: Creature) -> void:
	for o: Creature in _combatants.get(c.faction, []):
		if o.id == c.id or is_coward(o.kind) or not state.creatures.has(o.id) \
				or o.state == Defs.CState.SLEEP or o.state == Defs.CState.HELD or o.state == Defs.CState.DOWN \
				or cheb(o.tile, c.tile) > Defs.RALLY_RADIUS:
			continue
		var ob := brain(o)
		var jt: int = ob["job"].get("type", -1)
		if jt == Job.COMBAT or jt == Job.FLEE or ob["quit"] or ob["wait"] > Defs.DAZED_TICKS:
			continue
		engage(o, ob, attacker)


## Run to the reachable tile (within a few steps) farthest from the threat. When there
## is nowhere better to go and the threat is in reach, fight back instead (unless not cornered_fight).
func _start_flee(c: Creature, b: Dictionary, foe: Creature, cornered_fight := true) -> bool:
	var g := state.grid
	var here := cheb(c.tile, foe.tile)
	var seen := {g.idx(c.tile): -1}
	var frontier: Array[Vector2i] = [c.tile]
	var best := -1
	var best_score := float(here)
	for depth in 6:
		var next: Array[Vector2i] = []
		for p in frontier:
			for d in Grid.DIRS8:
				var q := p + d
				if not g.in_bounds(q) or seen.has(g.idx(q)) or not g.can_step(p, q) or sim.traps.blocks(c.faction, g.idx(q)):
					continue
				var qi := g.idx(q)
				seen[qi] = g.idx(p)
				next.append(q)
				var score := float(cheb(q, foe.tile)) + (0.5 if g.owner[qi] == c.faction + 1 else 0.0)
				if score > best_score + 0.01:
					best_score = score
					best = qi
		frontier = next
	if best < 0:
		if here <= 1 and cornered_fight:
			engage(c, b, foe)
			return true
		return false
	var path := []
	var i := best
	while seen[i] >= 0:
		path.append(g.pos(i))
		i = seen[i]
	path.reverse()
	drop_job(c, b)
	_assign(b, {"type": Job.FLEE, "path": path})
	b["wait"] = 0
	sim.combat.show_flee(c)  # COMBAT: running for it shows
	if c.state != Defs.CState.WALK:
		_set_state(c, Defs.CState.WALK)
	return true


func _work_combat(c: Creature, b: Dictionary, job: Dictionary) -> void:
	var foe := state.get_creature(job["target"])
	if (state.tick + c.id) % Defs.COMBAT_SCAN_TICKS == 0:
		# COMBAT: switch to a better enemy: a closer one, a weak one, one at our Boss (Combat.better_target).
		var near := sim.combat.better_target(c, b, foe)
		if near and near != foe:
			foe = near
			job["target"] = near.id
	if not foe or foe.faction == c.faction or foe.state == Defs.CState.HELD or foe.state == Defs.CState.DOWN \
			or foe.state == Defs.CState.CARRIED or cheb(c.tile, foe.tile) > Defs.CHASE_GIVE_UP:
		_finish_job(c, b)
		return
	# A coward that got hurt in the fight makes a run for it.
	if is_coward(c.kind) and _hurt_coward(c) and _start_flee(c, b, foe, false):
		return
	if sim.drama.flees(c) and _start_flee(c, b, foe, false):
		return  # DRAMA: the Coward trait
	# STAFF: ranged staff shoot from where they stand (and step back from melee).
	if sim.abilities.ranged_combat(c, b, foe):
		return
	# Cowards only defend themselves: they don't chase.
	if is_coward(c.kind) and cheb(c.tile, foe.tile) > 1:
		_finish_job(c, b)
		return
	if cheb(c.tile, foe.tile) <= 1:
		if c.state != Defs.CState.FIGHT or c.target != foe.tile:
			if c.state != Defs.CState.FIGHT:
				b["work"] = int(Defs.cprop(c.kind, "attack_ticks", Defs.ATTACK_TICKS)) / 2
			_set_state(c, Defs.CState.FIGHT, foe.tile)
		b["work"] += 1
		sim.combat.windup(c, b, int(Defs.cprop(c.kind, "attack_ticks", Defs.ATTACK_TICKS)), foe.tile)  # COMBAT: telegraph
		if b["work"] >= int(Defs.cprop(c.kind, "attack_ticks", Defs.ATTACK_TICKS)):
			b["work"] = 0
			sim.combat.hit(c, foe)
		return
	var nxt := chase_step(c.tile, foe.tile, false, c.faction)
	if nxt == NO_TILE:
		# Can't get there (behind a wall, across a cliff): ignore it for a while.
		var ignore: Dictionary = b.get("ignore", {})
		ignore[foe.id] = state.tick + 200
		b["ignore"] = ignore
		_finish_job(c, b)
		return
	step_to(c, nxt)


## First step of a short path to any tile next to goal, or NO_TILE. Heroes ignore cliffs;
## nobody passes another keeper's door (f: the chaser's faction).
func chase_step(from: Vector2i, goal: Vector2i, hero: bool, f: int = Defs.HEROES) -> Vector2i:
	var g := state.grid
	var seen := {g.idx(from): -1}
	var frontier: Array[Vector2i] = [from]
	for depth in Defs.CHASE_GIVE_UP + 1:
		var next: Array[Vector2i] = []
		for p in frontier:
			for d in Grid.DIRS8:
				var q := p + d
				if not g.in_bounds(q) or seen.has(g.idx(q)):
					continue
				if not (hero_can_step(p, q) if hero else (g.can_step(p, q) and not sim.traps.blocks(f, g.idx(q)))):
					continue
				var qi := g.idx(q)
				seen[qi] = g.idx(p)
				if cheb(q, goal) <= 1:
					var i := qi
					while seen[i] != g.idx(from):
						i = seen[i]
					return g.pos(i)
				next.append(q)
		frontier = next
	return NO_TILE


## Heroes float over height differences, but still can't walk through walls or cut corners,
## nor through doors (they batter those down, see HeroAI).
func hero_can_step(a: Vector2i, b: Vector2i) -> bool:
	var g := state.grid
	if not g.is_walkable(b) or sim.traps.door_at[g.idx(b)] != 0:
		return false
	if a.x != b.x and a.y != b.y:
		return g.is_walkable(Vector2i(b.x, a.y)) and g.is_walkable(Vector2i(a.x, b.y))
	return true


func step_to(c: Creature, nxt: Vector2i) -> void:
	if c.state != Defs.CState.WALK:
		_set_state(c, Defs.CState.WALK)
	sim.emit({"t": GameState.Ev.MOVE, "id": c.id, "from": c.tile, "to": nxt,
		"t0": state.tick, "t1": state.tick + step_ticks(c, c.tile, nxt)})


## Knocked out in combat: lies down. A hit while down kills; otherwise it gets up later.
func knock_down(c: Creature) -> void:
	var b := brain(c)
	drop_job(c, b)
	sim.emit({"t": GameState.Ev.HP, "id": c.id, "hp": 0})
	_set_state(c, Defs.CState.DOWN)
	b["wait"] = Defs.DOWN_TICKS
	b["down_until"] = state.tick + Defs.DOWN_TICKS
	if Defs.creature_prop(c.kind, "needs"):
		b["mood"] = maxf(0.0, b["mood"] - 10.0)
		_sync_needs(c, b)


func _get_up(c: Creature, b: Dictionary) -> void:
	sim.emit({"t": GameState.Ev.HP, "id": c.id, "hp": maxi(c.hp, maxi(1, Defs.max_hp(c.kind, c.level) / 4))})
	_set_state(c, Defs.CState.IDLE)
	b["down_until"] = 0


## QA: nobody trains past what they can reach (Glass Ceiling stops staff at level 5).
func _train_cap() -> int:
	return mini(Defs.TRAIN_MAX_LEVEL, Mutators.max_level(state))


func _work_train(c: Creature, b: Dictionary, job: Dictionary) -> void:
	var g := state.grid
	var p: Vector2i = job["stand"]
	if c.tile != p or g.get_room(p) != Defs.Room.TRAINING or not g.is_owned_by(p, c.faction) \
			or c.level >= _train_cap():
		_finish_job(c, b)
		return
	if c.state != Defs.CState.TRAIN:
		_set_state(c, Defs.CState.TRAIN, p)
		b["work"] = 0
	b["work"] += 1
	if b["work"] % Defs.TICK_RATE == 0:
		sim.combat.gain_xp(c, roundi(Defs.TRAIN_XP_PER_SEC * sim.spells.work_mult(c) * sim.drama.xp_mult(c)))  # DRAMA: overachievers
	if b["work"] >= Defs.WORK_SHIFT_TICKS:
		_finish_job(c, b)


# --- Keeper powers (Spells hooks) --------------------------------------------------

## Shift a creature's mood (e.g. Mandatory Overtime).
func change_mood(c: Creature, delta: float) -> void:
	if not Defs.creature_prop(c.kind, "needs"):
		return
	var b := brain(c)
	b["mood"] = clampf(b["mood"] + delta, 0.0, 100.0)
	_sync_needs(c, b)


## Coffee Break: restore energy (needs only).
func refresh(c: Creature, energy: float) -> void:
	if not Defs.creature_prop(c.kind, "needs"):
		return
	var b := brain(c)
	b["energy"] = minf(100.0, b["energy"] + energy)
	_sync_needs(c, b)


## Sick Day: the creature was just put on its bed tile; it gets up and sleeps it off there.
func send_to_bed(c: Creature, bed: Vector2i) -> void:
	var b := brain(c)
	drop_job(c, b)
	b["down_until"] = 0
	b["wait"] = 0
	if Defs.creature_prop(c.kind, "needs"):
		b["energy"] = minf(b["energy"], 60.0)
	_assign(b, {"type": Job.SLEEP, "stand": bed, "path": []})
	_set_state(c, Defs.CState.SLEEP, bed)


# --- Rescues and headhunting ------------------------------------------------------

## A Lair bed (tile index) of keeper f for creature id: the one it already has there, else a
## free one (nearest to near), or -1.
func bed_for(f: int, id: int, near: Vector2i) -> int:
	var g := state.grid
	var best := -1
	var best_d := 1 << 30
	for i in sim.tiles_of_room(Defs.Room.LAIR):
		if g.owner[i] != f + 1:
			continue
		if g.room_val[i] == id:
			return i
		if g.room_val[i] == 0:
			var d := cheb(g.pos(i), near)
			if d < best_d:
				best_d = d
				best = i
	return best


## Free the Lair beds of keeper f (every keeper: f < 0) that are kept for creature id.
func release_bed(id: int, f: int = -1) -> void:
	var g := state.grid
	for i in sim.tiles_of_room(Defs.Room.LAIR):
		if g.room_val[i] == id and (f < 0 or g.owner[i] == f + 1):
			sim.emit({"t": GameState.Ev.ROOM, "p": g.pos(i), "r": Defs.Room.LAIR, "v": 0})


## Who an imp of keeper f may carry off: its own keeper's knocked-out staff, or a rival keeper's
## (to headhunt). Never heroes, never one already being onboarded in f's Lair.
func _rescuable(v: Creature, f: int) -> bool:
	if v.state != Defs.CState.DOWN or Defs.is_hero(v.kind) or not Defs.creature_prop(v.kind, "needs") \
			or v.faction < 0 or v.faction >= state.factions.size():
		return false
	# Rooms: with a free HR booth, rivals go to the HR Office instead (RoomRules), and nobody
	# re-fetches its own HR captive.
	var hr_f := int(brain(v).get("hr_f", -1))
	if (v.faction != f and (sim.room_rules.prefers_hr(f) or hr_f == f)) or (hr_f >= 0 and hr_f != f):
		return false
	return int(brain(v).get("onboard_f", -1)) != f


## Job.RESCUE for an idle imp: the nearest knocked-out creature it may carry off, when there is a
## bed to take it to. {} when there is nothing to do.
func _find_rescue(c: Creature) -> Dictionary:
	if _downed.is_empty():
		return {}
	var f := c.faction
	var g := state.grid
	var targets := {}
	for v in _downed:
		if rescue_reserved.has(v.id) or int(_rescue_skip.get(v.id, -1)) > state.tick \
				or cheb(v.tile, c.tile) > Defs.RESCUE_RANGE or not state.creatures.has(v.id) or not _rescuable(v, f):
			continue
		var own := v.faction == f
		# Lying in its own bed already: it gets up there.
		if own and g.get_room(v.tile) == Defs.Room.LAIR and g.room_val[g.idx(v.tile)] == v.id:
			continue
		if bed_for(f, v.id, v.tile) < 0:
			var what := Defs.creature_title(v.kind)
			if own:
				sim.notice(f, "No free bed in the Lair for your knocked-out %s. Build more Lair!" % what,
					"lair_full", "lair_full", _a_room_tile(f, Defs.Room.LAIR), Defs.CAPACITY_NOTICE_TICKS)
			else:
				sim.notice(f, "No free bed in the Lair to onboard the %s. Build more Lair to headhunt it!" % what,
					"lair_full", "lair_full", g.idx(v.tile), Defs.CAPACITY_NOTICE_TICKS)
			continue
		targets[g.idx(v.tile)] = v.id
	if targets.is_empty():
		return {}
	var job := _find(c, func(_p: Vector2i, i: int) -> bool: return targets.has(i))
	if job.is_empty() or job["path"].size() > Defs.RESCUE_RANGE:
		for id: int in targets.values():
			_rescue_skip[id] = state.tick + 200
		return {}
	job["type"] = Job.RESCUE
	job["victim"] = targets[g.idx(job["stand"])]
	job["stage"] = "fetch"
	return job


## One step of Job.RESCUE, run when the imp reached the end of its current leg.
func _work_rescue(c: Creature, b: Dictionary, job: Dictionary) -> void:
	var g := state.grid
	var v := state.get_creature(int(job["victim"]))
	if job["stage"] == "fetch":
		if not v or not _rescuable(v, c.faction) or cheb(v.tile, c.tile) > 1:
			_finish_job(c, b)
			return
		var bed := bed_for(c.faction, v.id, c.tile)
		if bed < 0:
			_finish_job(c, b)
			return
		var leg := _find(c, func(_p: Vector2i, i: int) -> bool: return i == bed)
		if leg.is_empty():
			_rescue_skip[v.id] = state.tick + 200
			_finish_job(c, b)
			return
		# Snatched out of a rival's Lair: that keeper loses its claim on it.
		var vb := brain(v)
		_cancel_onboarding(v, vb)
		release_bed(v.id)
		sim.emit({"t": GameState.Ev.ROOM, "p": g.pos(bed), "r": Defs.Room.LAIR, "v": v.id})
		drop_job(v, vb)
		vb["carrier"] = c.id
		b["carry_id"] = v.id
		sim.emit({"t": GameState.Ev.PLACE, "id": v.id, "p": c.tile})
		_set_state(v, Defs.CState.CARRIED)
		sim.emit({"t": GameState.Ev.FX, "fx": "rescue_pickup", "id": c.id, "v": v.id, "p": c.tile, "f": c.faction})
		job["stage"] = "carry"
		job["bed"] = g.pos(bed)
		b["path"] = leg["path"]
		b["pi"] = 0
		_set_state(c, Defs.CState.WALK)
		return
	# "carry": arrived at the bed (or stopped short).
	var bed_p: Vector2i = job["bed"]
	if not v or int(b.get("carry_id", -1)) != v.id or c.tile != bed_p or g.get_room(bed_p) != Defs.Room.LAIR \
			or not g.is_owned_by(bed_p, c.faction):
		_finish_job(c, b)
		return
	b.erase("carry_id")
	var vb := brain(v)
	vb.erase("carrier")
	sim.emit({"t": GameState.Ev.PLACE, "id": v.id, "p": bed_p})
	sim.emit({"t": GameState.Ev.FX, "fx": "rescue_drop", "id": c.id, "v": v.id, "p": bed_p, "f": c.faction})
	var at := g.idx(bed_p)
	if v.faction == c.faction:
		# Home: it comes round at once and sleeps it off in bed.
		sim.emit({"t": GameState.Ev.HP, "id": v.id, "hp": maxi(1, Defs.max_hp(v.kind, v.level) / 4)})
		send_to_bed(v, bed_p)
		vb["down_until"] = 0
		sim.notice(c.faction, "An imp carried your knocked-out %s to the Lair to recover." % Defs.creature_title(v.kind),
			"rescued", "rescued", at)
	else:
		_set_state(v, Defs.CState.DOWN)
		vb["onboard_f"] = c.faction
		vb["onboard_bed"] = bed_p
		vb["wait"] = Defs.HEADHUNT_TICKS
		vb["down_until"] = state.tick + Defs.HEADHUNT_TICKS
		var who := state.factions[v.faction].display_name
		sim.emit({"t": GameState.Ev.FX, "fx": "headhunt_start", "id": v.id, "p": bed_p, "f": c.faction, "from": v.faction})
		sim.notice(c.faction, "Your imps dragged %s's knocked-out %s into the Lair. Onboarding takes %d seconds..." % [
			who, Defs.creature_title(v.kind), Defs.HEADHUNT_TICKS / Defs.TICK_RATE], "", "", at)
		sim.notice(v.faction, "%s dragged your knocked-out %s into their Lair to headhunt it! Get it back!" % [
			state.factions[c.faction].display_name, Defs.creature_title(v.kind)], "", "", at)
	rescue_reserved.erase(v.id)
	_finish_job(c, b)


## The imp carrying c (if any) puts it down where it stands.
func _release_carrier(c: Creature) -> void:
	if c.state != Defs.CState.CARRIED:
		return
	var carrier := state.get_creature(int(brain(c).get("carrier", -1)))
	if carrier:
		var cb := brain(carrier)
		if int(cb.get("carry_id", -1)) == c.id:
			drop_job(carrier, cb)
			if carrier.state == Defs.CState.WALK and not carrier.is_moving(state.tick):
				_set_state(carrier, Defs.CState.IDLE)
	brain(c).erase("carrier")


## Put down the creature an imp was carrying (the job was interrupted): it lies there, still out.
func _put_down(imp: Creature, b: Dictionary) -> void:
	var v := state.get_creature(int(b.get("carry_id", -1)))
	b.erase("carry_id")
	if not v or v.state != Defs.CState.CARRIED:
		return
	var vb := brain(v)
	vb.erase("carrier")
	sim.emit({"t": GameState.Ev.PLACE, "id": v.id, "p": imp.tile})
	_set_state(v, Defs.CState.DOWN)
	vb["wait"] = maxi(Defs.DAZED_TICKS, int(vb.get("down_until", 0)) - state.tick)
	sim.emit({"t": GameState.Ev.FX, "fx": "rescue_drop", "id": imp.id, "v": v.id, "p": imp.tile, "f": imp.faction})


## Taken out of a rival's Lair before onboarding finished.
func _cancel_onboarding(c: Creature, b: Dictionary) -> void:
	if not b.has("onboard_f"):
		return
	var f: int = b["onboard_f"]
	b.erase("onboard_f")
	b.erase("onboard_bed")
	release_bed(c.id, f)


## Onboarding over: still lying in that keeper's Lair bed, the creature is headhunted.
func _finish_onboarding(c: Creature, b: Dictionary) -> void:
	var f: int = b["onboard_f"]
	var bed: Vector2i = b["onboard_bed"]
	var g := state.grid
	if c.tile == bed and g.get_room(bed) == Defs.Room.LAIR and g.is_owned_by(bed, f) and state.factions[f].alive \
			and c.faction != f:
		b.erase("onboard_f")
		b.erase("onboard_bed")
		headhunt(c, f, bed)
		return
	_cancel_onboarding(c, b)
	_get_up(c, b)


## c switches employer to keeper f and wakes up in its new bed: fresh mood, no wages owed.
func headhunt(c: Creature, f: int, bed: Vector2i) -> void:
	var old := c.faction
	var b := brain(c)
	drop_job(c, b)
	for key in ["raid", "ignore", "assigned", "onboard_f", "onboard_bed", "carrier"]:
		b.erase(key)
	sim.emit({"t": GameState.Ev.OWNER, "id": c.id, "f": f})
	release_bed(c.id, old)
	sim.emit({"t": GameState.Ev.ROOM, "p": bed, "r": Defs.Room.LAIR, "v": c.id})
	b["mood"] = float(Defs.MOOD_START)
	b["owed"] = 0
	b["rage"] = 0
	b["quit"] = false
	b["no_bed"] = 0
	sim.emit({"t": GameState.Ev.HP, "id": c.id, "hp": maxi(c.hp, maxi(1, Defs.max_hp(c.kind, c.level) / 4))})
	send_to_bed(c, bed)
	b["down_until"] = 0
	_sync_needs(c, b)
	sim.rules.add(f, "hired")
	sim.emit({"t": GameState.Ev.FX, "fx": "headhunted", "id": c.id, "p": bed, "f": f, "from": old})
	var at := state.grid.idx(bed)
	var title := Defs.creature_title(c.kind)
	sim.notice(f, "Headhunted! %s from %s signed with your branch." % [_cap(Defs.with_article(title)),
		state.factions[old].display_name], "", "headhunted", at)
	sim.notice(old, "%s poached your %s!" % [state.factions[f].display_name, title], "", "poached", at)


static func _cap(s: String) -> String:
	return s.substr(0, 1).to_upper() + s.substr(1)


# --- Shared helpers -----------------------------------------------------------

## BFS to the nearest walkable tile satisfying pred(p, i). Returns {stand, path} or {}.
## max_range > 0: only tiles within that Chebyshev distance of c (QA perf: the same answer for
## any target whose path is at most max_range steps, without searching the rest of the map).
func _find(c: Creature, pred: Callable, max_range := 0) -> Dictionary:
	var g := state.grid
	var parent := PackedInt32Array()
	parent.resize(g.width * g.height)
	parent.fill(-2)
	var start := g.idx(c.tile)
	parent[start] = -1
	var queue := PackedInt32Array([start])
	var head := 0
	var door_at := sim.traps.door_at
	var f1 := c.faction + 1
	while head < queue.size():
		var i := queue[head]
		head += 1
		var p := g.pos(i)
		if pred.call(p, i):
			return {"stand": p, "path": _path_to(parent, i)}
		if max_range > 0 and maxi(absi(p.x - c.tile.x), absi(p.y - c.tile.y)) >= max_range:
			continue
		_expand(g, i, parent, queue, door_at, f1)
	return {}


# --- QA (perf): the BFS step of _find and _search_work, Grid.can_step inlined ------------------

const _DX8 := [0, 1, 0, -1, 1, 1, -1, -1]
const _DY8 := [-1, 0, 1, 0, -1, 1, 1, -1]


## Queue the unvisited 8-neighbours of tile i a creature of keeper f1 - 1 can step to, in
## Grid.DIRS8 order: walkable, at most Defs.MAX_STEP up or down, no cutting corners past blocked
## or steep tiles (exactly Grid.can_step), and no other keeper's doors. Packed arrays are shared
## with the caller (they are only written through, never reassigned).
func _expand(g: Grid, i: int, parent: PackedInt32Array, queue: PackedInt32Array, door_at: PackedByteArray, f1: int) -> void:
	var w := g.width
	var h := g.height
	var kind := g.kind
	var elev := g.elev
	var walk := Defs.walkable_table()
	var px := i % w
	var py := i / w
	var pe := int(elev[i])
	for k in 8:
		var dx: int = _DX8[k]
		var dy: int = _DY8[k]
		var qx := px + dx
		var qy := py + dy
		if qx < 0 or qy < 0 or qx >= w or qy >= h:
			continue
		var qi := qy * w + qx
		if parent[qi] != -2 or walk[kind[qi]] == 0 or absi(pe - int(elev[qi])) > Defs.MAX_STEP:
			continue
		if dx != 0 and dy != 0:
			var c1 := py * w + qx
			var c2 := qy * w + px
			if walk[kind[c1]] == 0 or walk[kind[c2]] == 0 or absi(pe - int(elev[c1])) > Defs.MAX_STEP \
					or absi(pe - int(elev[c2])) > Defs.MAX_STEP:
				continue
		if door_at[qi] != 0 and door_at[qi] != f1:
			continue
		parent[qi] = i
		queue.append(qi)


func _path_to(parent: PackedInt32Array, i: int) -> Array:
	var out := []
	while parent[i] >= 0:
		out.append(state.grid.pos(i))
		i = parent[i]
	out.reverse()
	return out


func _start_wander(c: Creature, b: Dictionary, radius: int) -> void:
	# Pick a random owned tile a few steps away.
	var g := state.grid
	var options := []
	var seen := {g.idx(c.tile): -1}
	var frontier := [c.tile]
	for depth in radius:
		var next := []
		for p: Vector2i in frontier:
			for d in Grid.DIRS8:
				var q: Vector2i = p + d
				if not g.in_bounds(q) or seen.has(g.idx(q)) or not g.can_step(p, q) or sim.traps.blocks(c.faction, g.idx(q)):
					continue
				seen[g.idx(q)] = g.idx(p)
				next.append(q)
				if g.is_owned_by(q, c.faction):
					options.append(q)
		frontier = next
	b["wait"] = 8 + c.id % 5
	if options.is_empty():
		return
	var goal: Vector2i = options[sim.rng.randi_range(0, options.size() - 1)]
	var path := []
	var gi := g.idx(goal)
	while seen[gi] >= 0:
		path.append(g.pos(gi))
		gi = seen[gi]
	path.reverse()
	_assign(b, {"type": Job.WANDER, "path": path})


func _finish_job(c: Creature, b: Dictionary) -> void:
	drop_job(c, b)
	match c.state:
		Defs.CState.DIG, Defs.CState.CLAIM, Defs.CState.WALK, Defs.CState.REINFORCE, \
				Defs.CState.SLEEP, Defs.CState.EAT, Defs.CState.WORK, Defs.CState.FIGHT, Defs.CState.STRIKE, \
				Defs.CState.TRAIN:
			_set_state(c, Defs.CState.IDLE)


## Release all reservations held by a creature's job.
func drop_job(c: Creature, b: Dictionary) -> void:
	var job: Dictionary = b["job"]
	if not job.is_empty():
		var g := state.grid
		match job["type"]:
			Job.DIG:
				var wi := g.idx(job["wall"])
				var slots: Dictionary = dig_slots.get(wi, {})
				if slots.get(job["face"], -1) == c.id:
					slots.erase(job["face"])
			Job.CLAIM:
				_release(claim_reserved, g.idx(job["stand"]), c.id)
			Job.REINFORCE:
				_release(reinforce_reserved, g.idx(job["wall"]), c.id)
			Job.EAT:
				_release(eat_reserved, g.idx(job["stand"]), c.id)
			Job.WORK, Job.TRAIN:
				_release(work_reserved, g.idx(job["stand"]), c.id)
			Job.INSTALL:
				sim.traps.release(c, job)
			Job.RESCUE:
				_put_down(c, b)
				_release(rescue_reserved, int(job["victim"]), c.id)
			Job.STAFF:
				sim.staff.release(c, job)
			_ when OfficeDrama.is_job(job["type"]):
				sim.drama.drop(c, b, job)  # DRAMA
			_ when RoomRules.is_job(job["type"]):
				sim.room_rules.drop(c, b, job)
	b["job"] = {}
	b["path"] = []
	b["pi"] = 0
	b["work"] = 0


func _release(d: Dictionary, key: int, id: int) -> void:
	if d.get(key, -1) == id:
		d.erase(key)


func _set_state(c: Creature, s: int, target: Vector2i = NO_TILE) -> void:
	if c.state != s or c.target != target:
		sim.emit({"t": GameState.Ev.STATE, "id": c.id, "s": s, "tg": target})


func step_ticks(c: Creature, a: Vector2i, b: Vector2i) -> int:
	var dist := 1.0 if (a.x == b.x or a.y == b.y) else 1.4142
	if state.grid.get_elev(b) > state.grid.get_elev(a):
		dist *= 1.5
	var speed: float = Defs.creature_prop(c.kind, "speed") * (1.0 + 0.05 * (c.level - 1))
	if state.tick < c.slapped_until:
		speed *= Defs.SLAP_SPEED
	speed *= sim.spells.speed_mult(c)
	speed *= sim.corp.speed_mult(c)  # --- Corporate events (Casual Friday)
	return maxi(1, roundi(dist / speed * Defs.TICK_RATE))


# --- Save/load ---------------------------------------------------------------
# Brains, reservations and the rest go through SaveCodec (Creature references as ids); the
# per-tick combat lists are rebuilt at the start of every tick.

func save_data() -> Dictionary:
	return SaveCodec.dump(self, ["_combatants", "_downed"])


func load_data(d: Dictionary) -> void:
	SaveCodec.restore(self, d, state)
