class_name Simulation
extends RefCounted
## Authoritative game simulation. Runs on the host only.
##
## Input: commands queued per faction. Output: a list of events per tick.
## All replicated state changes go through _emit(), which applies the event to
## the host state and records it for broadcasting.

enum Cmd {
	MARK_DIG,    ## {a: Vector2i, b: Vector2i, on: bool}
	SUMMON_IMP,  ## {p: Vector2i}
	PICKUP,      ## {id: int}
	DROP,        ## {p: Vector2i}
	SLAP,        ## {id: int}
	CHEAT,       ## {gold: int, souls: int} (debug builds only)
}

enum Job { DIG, CLAIM, DELIVER, WANDER }

const MAX_MARK_AREA := 900
const NO_TILE := Vector2i(-1, -1)

var state: GameState
## Events produced during the current tick.
var out_events: Array = []
## Messages for specific factions this tick: [{f, text}]
var notices: Array = []
var allow_cheats := true

## Host-only AI data per creature id: {job, path, pi, wait, work}
var brains: Dictionary = {}
## wall tile index -> {face_dir_index: creature id}
var dig_slots: Dictionary = {}
## floor tile index -> creature id
var claim_reserved: Dictionary = {}
## Number of tiles marked for digging, per faction
var mark_count: Array[int] = []
var soul_accum: Array[float] = []
var owned_count: Array[int] = []

var _pending: Array = []
var _rng := RandomNumberGenerator.new()


func _init(initial_state: GameState) -> void:
	state = initial_state
	_rng.seed = state.map_seed
	for f in state.factions:
		mark_count.append(0)
		soul_accum.append(0.0)
		owned_count.append(0)
	var g := state.grid
	for i in g.marks.size():
		var m := g.marks[i]
		for f in state.factions.size():
			if m & (1 << f):
				mark_count[f] += 1
	_count_owned()


func queue_command(faction: int, cmd: Dictionary) -> void:
	_pending.append([faction, cmd])


## Advance one tick. Returns the events produced.
func step() -> Array:
	out_events = []
	notices = []
	for pc in _pending:
		_apply_command(pc[0], pc[1])
	_pending.clear()
	for id in state.creatures.keys():
		var c: Creature = state.creatures.get(id)
		if c:
			_tick_creature(c)
	_tick_economy()
	state.tick += 1
	return out_events


func spawn_creature(kind: int, faction: int, p: Vector2i) -> Creature:
	var c := Creature.new()
	c.id = state.next_id
	c.kind = kind
	c.faction = faction
	c.hp = Defs.creature_prop(kind, "hp")
	c.tile = p
	c.from_tile = p
	c.t0 = state.tick
	c.t1 = state.tick
	_emit({"t": GameState.Ev.SPAWN, "c": c.to_dict()})
	return state.creatures[c.id]


func _emit(ev: Dictionary) -> void:
	state.apply(ev)
	out_events.append(ev)


func _notice(faction: int, text: String) -> void:
	notices.append({"f": faction, "text": text})


# --- Commands -----------------------------------------------------------------

func _apply_command(f: int, cmd: Dictionary) -> void:
	if f < 0 or f >= state.factions.size() or not state.factions[f].alive:
		return
	match cmd.get("c", -1):
		Cmd.MARK_DIG:
			_cmd_mark_dig(f, cmd)
		Cmd.SUMMON_IMP:
			_cmd_summon_imp(f, cmd)
		Cmd.PICKUP:
			_cmd_pickup(f, cmd)
		Cmd.DROP:
			_cmd_drop(f, cmd)
		Cmd.SLAP:
			_cmd_slap(f, cmd)
		Cmd.CHEAT:
			if allow_cheats:
				var fac := state.factions[f]
				_set_resources(f, fac.gold + int(cmd.get("gold", 0)), fac.souls + int(cmd.get("souls", 0)))


func _cmd_mark_dig(f: int, cmd: Dictionary) -> void:
	var a: Variant = cmd.get("a")
	var b: Variant = cmd.get("b")
	if typeof(a) != TYPE_VECTOR2I or typeof(b) != TYPE_VECTOR2I:
		return
	var on := bool(cmd.get("on", true))
	var g := state.grid
	var lo := Vector2i(clampi(mini(a.x, b.x), 0, g.width - 1), clampi(mini(a.y, b.y), 0, g.height - 1))
	var hi := Vector2i(clampi(maxi(a.x, b.x), 0, g.width - 1), clampi(maxi(a.y, b.y), 0, g.height - 1))
	if (hi.x - lo.x + 1) * (hi.y - lo.y + 1) > MAX_MARK_AREA:
		_notice(f, "That's too much digging for one memo.")
		return
	var bit := 1 << f
	var changed := false
	for y in range(lo.y, hi.y + 1):
		for x in range(lo.x, hi.x + 1):
			var p := Vector2i(x, y)
			var i := g.idx(p)
			if not Defs.is_diggable(g.kind[i]):
				continue
			var m := g.marks[i]
			var nm := (m | bit) if on else (m & ~bit)
			if nm == m:
				continue
			mark_count[f] += 1 if on else -1
			_emit({"t": GameState.Ev.MARK, "p": p, "m": nm})
			changed = true
	if changed and on:
		_wake_idle(f)


func _cmd_summon_imp(f: int, cmd: Dictionary) -> void:
	var p: Variant = cmd.get("p")
	if typeof(p) != TYPE_VECTOR2I or not state.grid.in_bounds(p):
		return
	if not state.grid.is_walkable(p) or not state.grid.is_owned_by(p, f):
		_notice(f, "Imps can only be summoned on your own territory.")
		return
	var fac := state.factions[f]
	var cost := Defs.summon_imp_cost(state.count_creatures(f, Defs.Creature.IMP))
	if fac.souls < cost:
		_notice(f, "Not enough souls. Summoning an imp costs %d." % cost)
		return
	_set_resources(f, fac.gold, fac.souls - cost)
	var c := spawn_creature(Defs.Creature.IMP, f, p)
	_emit({"t": GameState.Ev.FX, "fx": "summon", "id": c.id, "p": p})


func _cmd_pickup(f: int, cmd: Dictionary) -> void:
	var c := state.get_creature(int(cmd.get("id", -1)))
	if not c or c.faction != f or c.state == Defs.CState.HELD:
		return
	var fac := state.factions[f]
	if fac.hand.size() >= Defs.HAND_CAPACITY:
		_notice(f, "Your hand is full.")
		return
	_drop_job(c, _brain(c))
	_set_state(c, Defs.CState.HELD)
	var hand := fac.hand.duplicate()
	hand.append(c.id)
	_emit({"t": GameState.Ev.HAND, "f": f, "hand": hand})


func _cmd_drop(f: int, cmd: Dictionary) -> void:
	var p: Variant = cmd.get("p")
	var fac := state.factions[f]
	if fac.hand.is_empty() or typeof(p) != TYPE_VECTOR2I or not state.grid.in_bounds(p):
		return
	if not state.grid.is_walkable(p) or not state.grid.is_owned_by(p, f):
		_notice(f, "You can only drop creatures on your own territory.")
		return
	var hand := fac.hand.duplicate()
	var id: int = hand.pop_back()
	_emit({"t": GameState.Ev.HAND, "f": f, "hand": hand})
	var c := state.get_creature(id)
	if not c:
		return
	_emit({"t": GameState.Ev.PLACE, "id": id, "p": p})
	_set_state(c, Defs.CState.DAZED)
	_brain(c)["wait"] = Defs.DAZED_TICKS
	_emit({"t": GameState.Ev.FX, "fx": "drop", "id": id, "p": p})


func _cmd_slap(f: int, cmd: Dictionary) -> void:
	var c := state.get_creature(int(cmd.get("id", -1)))
	if not c or c.faction != f or c.state == Defs.CState.HELD:
		return
	_emit({"t": GameState.Ev.SLAPPED, "id": c.id, "u": state.tick + Defs.SLAP_TICKS})
	_emit({"t": GameState.Ev.FX, "fx": "slap", "id": c.id, "p": c.tile})
	var b := _brain(c)
	if not b["job"].is_empty() and b["job"]["type"] == Job.WANDER:
		_drop_job(c, b)
		b["wait"] = 0


## Make idle and wandering creatures of a faction look for work right away.
func _wake_idle(f: int) -> void:
	for c: Creature in state.creatures.values():
		if c.faction != f or c.state == Defs.CState.HELD or c.state == Defs.CState.DAZED:
			continue
		var b := _brain(c)
		if b["job"].is_empty() or b["job"]["type"] == Job.WANDER:
			_drop_job(c, b)
			b["wait"] = 0


# --- Creature AI --------------------------------------------------------------

func _brain(c: Creature) -> Dictionary:
	var b: Dictionary = brains.get(c.id, {})
	if b.is_empty():
		b = {"job": {}, "path": [], "pi": 0, "wait": c.id % 5, "work": 0}
		brains[c.id] = b
	return b


func _tick_creature(c: Creature) -> void:
	if c.state == Defs.CState.HELD or c.is_moving(state.tick):
		return
	var b := _brain(c)
	if b["wait"] > 0:
		b["wait"] -= 1
		return
	if c.state == Defs.CState.DAZED:
		_set_state(c, Defs.CState.IDLE)

	var path: Array = b["path"]
	if b["pi"] < path.size():
		var nxt: Vector2i = path[b["pi"]]
		if not state.grid.can_step(c.tile, nxt):
			_drop_job(c, b)
			b["wait"] = 4
			return
		if c.state != Defs.CState.WALK:
			_set_state(c, Defs.CState.WALK)
		var dur := _step_ticks(c, c.tile, nxt)
		_emit({"t": GameState.Ev.MOVE, "id": c.id, "from": c.tile, "to": nxt,
			"t0": state.tick, "t1": state.tick + dur})
		b["pi"] += 1
		return

	var job: Dictionary = b["job"]
	if job.is_empty():
		_decide(c, b)
		return
	match job["type"]:
		Job.DIG:
			_work_dig(c, b, job)
		Job.CLAIM:
			_work_claim(c, b, job)
		Job.DELIVER:
			_work_deliver(c, b)
		Job.WANDER:
			_drop_job(c, b)
			_set_state(c, Defs.CState.IDLE)
			b["wait"] = _rng.randi_range(10, 40)


func _decide(c: Creature, b: Dictionary) -> void:
	var cap: int = Defs.creature_prop(c.kind, "carry_capacity")
	var want_dig := c.carry < cap and mark_count[c.faction] > 0
	var job := _search(c, want_dig, true, c.carry > 0)
	if job.is_empty():
		_start_wander(c, b)
		return
	match job["type"]:
		Job.DIG:
			var wi := state.grid.idx(job["wall"])
			var slots: Dictionary = dig_slots.get(wi, {})
			slots[job["face"]] = c.id
			dig_slots[wi] = slots
		Job.CLAIM:
			claim_reserved[state.grid.idx(job["stand"])] = c.id
	b["job"] = job
	b["path"] = job["path"]
	b["pi"] = 0
	b["work"] = 0


## Breadth-first search over walkable tiles for the nearest job.
## Priority: dig > deliver gold > claim.
func _search(c: Creature, want_dig: bool, want_claim: bool, want_deliver: bool) -> Dictionary:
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
	var deliver_at := -1
	var claim_at := -1

	while head < queue.size():
		var i := queue[head]
		head += 1
		var p := g.pos(i)
		if want_dig:
			for di in 4:
				var w := p + Grid.DIRS4[di]
				if not g.in_bounds(w):
					continue
				var wi := g.idx(w)
				if (g.marks[wi] & (1 << f)) == 0 or not Defs.is_diggable(g.kind[wi]):
					continue
				var face := (di + 2) % 4
				var slots: Dictionary = dig_slots.get(wi, {})
				if slots.has(face):
					continue
				return {"type": Job.DIG, "stand": p, "wall": w, "face": face, "path": _path_to(parent, i)}
		if want_deliver and deliver_at < 0 and heart.x >= 0 and p != heart \
				and absi(p.x - heart.x) <= 1 and absi(p.y - heart.y) <= 1:
			deliver_at = i
		if want_claim and claim_at < 0 and not claim_reserved.has(i) and _claimable_by(p, f):
			claim_at = i
		if not want_dig and (deliver_at >= 0 or not want_deliver) and (claim_at >= 0 or not want_claim):
			break
		for d in Grid.DIRS8:
			var q := p + d
			if not g.in_bounds(q):
				continue
			var qi := g.idx(q)
			if parent[qi] == -2 and g.can_step(p, q):
				parent[qi] = i
				queue.append(qi)

	if deliver_at >= 0:
		return {"type": Job.DELIVER, "stand": g.pos(deliver_at), "path": _path_to(parent, deliver_at)}
	if claim_at >= 0:
		return {"type": Job.CLAIM, "stand": g.pos(claim_at), "path": _path_to(parent, claim_at)}
	return {}


func _path_to(parent: PackedInt32Array, i: int) -> Array:
	var out := []
	while parent[i] >= 0:
		out.append(state.grid.pos(i))
		i = parent[i]
	out.reverse()
	return out


func _claimable_by(p: Vector2i, f: int) -> bool:
	var g := state.grid
	var i := g.idx(p)
	return Defs.tile_prop(g.kind[i], "claimable") and g.owner[i] != f + 1 and g.touches_faction(p, f)


func _start_wander(c: Creature, b: Dictionary) -> void:
	# Pick a random owned tile a few steps away.
	var g := state.grid
	var options := []
	var seen := {g.idx(c.tile): -1}
	var frontier := [c.tile]
	for depth in 4:
		var next := []
		for p: Vector2i in frontier:
			for d in Grid.DIRS8:
				var q: Vector2i = p + d
				if not g.in_bounds(q) or seen.has(g.idx(q)) or not g.can_step(p, q):
					continue
				seen[g.idx(q)] = g.idx(p)
				next.append(q)
				if g.is_owned_by(q, c.faction):
					options.append(q)
		frontier = next
	b["wait"] = 8 + c.id % 5
	if options.is_empty():
		return
	var goal: Vector2i = options[_rng.randi_range(0, options.size() - 1)]
	var path := []
	var gi := g.idx(goal)
	while seen[gi] >= 0:
		path.append(g.pos(gi))
		gi = seen[gi]
	path.reverse()
	b["job"] = {"type": Job.WANDER}
	b["path"] = path
	b["pi"] = 0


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

	var cap: int = Defs.creature_prop(c.kind, "carry_capacity")
	if k == Defs.Tile.GOLD and c.carry >= cap:
		_finish_job(c, b)
		return
	var power: int = Defs.creature_prop(c.kind, "dig_power")
	var dmg := mini(int(power * (1.0 + 0.1 * (c.level - 1))), g.hp[wi])
	var hp := g.hp[wi] - dmg
	_emit({"t": GameState.Ev.FX, "fx": "hit", "id": c.id, "p": w})
	if k == Defs.Tile.GOLD:
		var gain := mini(dmg * Defs.GOLD_PER_DAMAGE, cap - c.carry)
		_emit({"t": GameState.Ev.CARRY, "id": c.id, "g": c.carry + gain})
	if hp > 0:
		_emit({"t": GameState.Ev.TILE_HP, "p": w, "h": hp})
		return
	# Dug out.
	var m := g.marks[wi]
	for f in state.factions.size():
		if m & (1 << f):
			mark_count[f] -= 1
	dig_slots.erase(wi)
	_emit({"t": GameState.Ev.TILE, "p": w, "k": Defs.Tile.FLOOR, "o": Defs.NO_FACTION, "h": 0, "e": g.elev[wi]})
	_emit({"t": GameState.Ev.FX, "fx": "dug", "p": w})
	_finish_job(c, b)


func _work_claim(c: Creature, b: Dictionary, job: Dictionary) -> void:
	var p: Vector2i = job["stand"]
	if c.tile != p or not _claimable_by(p, c.faction):
		_finish_job(c, b)
		return
	if c.state != Defs.CState.CLAIM:
		_set_state(c, Defs.CState.CLAIM, p)
		b["work"] = 0
	b["work"] += 1
	if b["work"] < int(Defs.creature_prop(c.kind, "claim_ticks")):
		return
	var g := state.grid
	var i := g.idx(p)
	_emit({"t": GameState.Ev.TILE, "p": p, "k": g.kind[i], "o": c.faction, "h": g.hp[i], "e": g.elev[i]})
	_emit({"t": GameState.Ev.FX, "fx": "claim", "p": p, "f": c.faction})
	_finish_job(c, b)


func _work_deliver(c: Creature, b: Dictionary) -> void:
	if c.carry > 0:
		var fac := state.factions[c.faction]
		_set_resources(c.faction, fac.gold + c.carry, fac.souls)
		_emit({"t": GameState.Ev.FX, "fx": "coins", "id": c.id, "p": fac.heart, "amount": c.carry})
		_emit({"t": GameState.Ev.CARRY, "id": c.id, "g": 0})
	_finish_job(c, b)


func _finish_job(c: Creature, b: Dictionary) -> void:
	_drop_job(c, b)
	if c.state == Defs.CState.DIG or c.state == Defs.CState.CLAIM or c.state == Defs.CState.WALK:
		_set_state(c, Defs.CState.IDLE)


## Release all reservations held by a creature's job.
func _drop_job(c: Creature, b: Dictionary) -> void:
	var job: Dictionary = b["job"]
	if not job.is_empty():
		match job["type"]:
			Job.DIG:
				var wi := state.grid.idx(job["wall"])
				var slots: Dictionary = dig_slots.get(wi, {})
				if slots.get(job["face"], -1) == c.id:
					slots.erase(job["face"])
			Job.CLAIM:
				var ci := state.grid.idx(job["stand"])
				if claim_reserved.get(ci, -1) == c.id:
					claim_reserved.erase(ci)
	b["job"] = {}
	b["path"] = []
	b["pi"] = 0
	b["work"] = 0


func _set_state(c: Creature, s: int, target: Vector2i = NO_TILE) -> void:
	if c.state != s or c.target != target:
		_emit({"t": GameState.Ev.STATE, "id": c.id, "s": s, "tg": target})


func _step_ticks(c: Creature, a: Vector2i, b: Vector2i) -> int:
	var dist := 1.0 if (a.x == b.x or a.y == b.y) else 1.4142
	if state.grid.get_elev(b) > state.grid.get_elev(a):
		dist *= 1.5
	var speed: float = Defs.creature_prop(c.kind, "speed") * (1.0 + 0.05 * (c.level - 1))
	if state.tick < c.slapped_until:
		speed *= Defs.SLAP_SPEED
	return maxi(1, roundi(dist / speed * Defs.TICK_RATE))


# --- Economy ------------------------------------------------------------------

func _tick_economy() -> void:
	if state.tick % Defs.TICK_RATE != 0:
		return
	_count_owned()
	for f in state.factions.size():
		var fac := state.factions[f]
		if not fac.alive:
			continue
		soul_accum[f] += owned_count[f] * Defs.SOULS_PER_TILE_PER_SEC
		var whole := floori(soul_accum[f])
		if whole > 0:
			soul_accum[f] -= whole
			_set_resources(f, fac.gold, fac.souls + whole)


func _count_owned() -> void:
	for f in owned_count.size():
		owned_count[f] = 0
	var g := state.grid
	for i in g.owner.size():
		var o := g.owner[i]
		if o > 0 and Defs.is_walkable_kind(g.kind[i]):
			owned_count[o - 1] += 1


func _set_resources(f: int, gold: int, souls: int) -> void:
	_emit({"t": GameState.Ev.FACTION, "f": f, "gold": gold, "souls": souls})
