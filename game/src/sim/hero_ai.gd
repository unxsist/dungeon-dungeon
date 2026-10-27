class_name HeroAI
extends RefCounted
## Host-only: the Heavenly Compliance Department.
##
## Waves of heroes arrive through the Pearly Gate nearest to each invaded keeper (first
## wave after Defs.FIRST_WAVE_TICKS, then every WAVE_INTERVAL_TICKS, stronger each time).
## Heroes follow one shared path field towards the invaded hearts: a Dijkstra map over
## walkable tiles where walls cost extra (they dig through earth, gold and, slowly,
## reinforced walls), so they always arrive. On the way they fight any creature within
## Defs.HERO_AGGRO, finish off knocked-down staff next to them, and at the end they
## attack the Heart. Keepers' doors (Traps.door_at) count like walls in the field: heroes
## batter them down with their weapons (Traps.hit_door).

const UNREACHED := 0x3fffffff
const STEP := 10
const DIAG := 14
## Extra field cost of digging through a wall (roughly its hit points / hero dig speed).
const DIG_COST_EARTH := 90
const DIG_COST_GOLD := 200
const DIG_COST_REINFORCED := 260
const BUCKETS := STEP + DIG_COST_REINFORCED + 1
const FIELD_REFRESH_TICKS := 20
## How far (in path cost) the field reaches beyond the farthest hero or gate.
const FIELD_MARGIN := 400
## Heroes with no heart left to audit go home after this long.
const LEAVE_AFTER_TICKS := 200

var sim: Simulation
var state: GameState
var ai: CreatureAI
## Factions the heroes invade. Defaults to every faction; the host limits it to players.
var targets: Array[int] = []
## Path cost from each tile to the nearest invaded heart (UNREACHED where impossible).
var field := PackedInt32Array()
var field_dirty := true
var _field_tick := -100000
## Heroes waiting to come through a gate: [{kind, level, gate, at}], sorted by "at".
var _queue: Array = []
var _warned := false
var _wave_open := false
## Campaign: scripted audit teams, wave number -> Array of Defs.Creature (Objectives sets them from
## a mission's audits "teams"); a wave with a team brings exactly that team.
var teams: Dictionary = {}
## COMBAT: tick the last audit arrived (Rivals pulls quiet branches' next audit closer).
var last_wave_at := 0


func _init(simulation: Simulation) -> void:
	sim = simulation
	state = sim.state
	ai = sim.ai
	for f in state.factions:
		targets.append(f.id)


func invaded_alive() -> Array[int]:
	var out: Array[int] = []
	for f in targets:
		if f < state.factions.size() and state.factions[f].alive:
			out.append(f)
	return out


func tick() -> void:
	var t := state.tick
	var victims := invaded_alive()
	if state.next_wave < 0:
		victims = []  # hero waves are off for this match
	if not _warned and t >= state.next_wave - Defs.WAVE_WARNING_TICKS and not victims.is_empty():
		_warned = true
		for f in victims:
			var gate := gate_for(f)
			if gate.x >= 0:
				sim.emit({"t": GameState.Ev.FX, "fx": "wave_warning", "p": gate, "f": f, "n": state.wave + 1})
				sim.notice(f, "AUDIT INCOMING! The Heavenly Compliance Department arrives at your Pearly Gate in %d seconds. Get your fighters ready to defend the Boss." % \
					[(state.next_wave - t) / Defs.TICK_RATE], "", "wave_warning", state.grid.idx(gate))
	if state.next_wave >= 0 and t >= state.next_wave:
		start_wave()
	sim.rivals.pull_audit()  # COMBAT: quiet, notorious branches are audited sooner
	while not _queue.is_empty() and int(_queue[0]["at"]) <= t:
		var q: Dictionary = _queue.pop_front()
		var h := sim.spawn_creature(q["kind"], Defs.HEROES, q["gate"], q["level"])
		ai.brain(h)["wait"] = 6
		sim.emit({"t": GameState.Ev.FX, "fx": "hero_arrive", "id": h.id, "p": q["gate"], "kind": h.kind})


## Send the next wave now (also used by dev scenarios and tests).
func start_wave() -> void:
	var n := state.wave + 1
	sim.emit({"t": GameState.Ev.WAVE, "n": n, "next": state.tick + Defs.WAVE_INTERVAL_TICKS})
	_warned = false
	last_wave_at = state.tick
	var level := clampi(1 + (n - 1) / 2, 1, Defs.MAX_LEVEL)
	for f in invaded_alive():
		var gate := gate_for(f)
		if gate.x < 0:
			continue
		var kinds := wave_kinds(n, f)
		var at := state.tick
		for k in kinds:
			_queue.append({"kind": k, "level": level, "gate": gate, "at": at})
			at += Defs.WAVE_SPAWN_GAP
		sim.emit({"t": GameState.Ev.FX, "fx": "wave", "p": gate, "f": f, "n": n})
		sim.notice(f, "Audit %d: %d heroes from the Heavenly Compliance Department came through the Pearly Gate!" % [n, kinds.size()], "", "wave", state.grid.idx(gate))
		if Defs.Creature.ARCHANGEL in kinds:
			_regional_notice(f, gate)
		_wave_open = true
	_queue.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["at"]) < int(b["at"]))
	field_dirty = true


## Hero kinds of wave n: a points budget spent on cherubs (1), angels (2) and paladins (5). In
## skirmish the budget grows with the invaded keeper f's notoriety (Rivals.audit_bonus).
func wave_kinds(n: int, f: int = -1) -> Array[int]:
	# (The first audit is always the same introduction.)
	var budget := maxi(1, Defs.WAVE_BUDGET_BASE + Defs.WAVE_BUDGET_STEP * n + (sim.rivals.audit_bonus(f) if n >= 2 else 0))
	var paladin_from := Defs.PALADIN_FROM_WAVE
	if n >= 2 and f >= 0 and f < state.factions.size() and state.factions[f].notoriety >= Defs.AUDIT_PALADIN_EARLY \
			and state.mission.is_empty():
		paladin_from -= 1
	var out: Array[int] = []
	var paladin_cost: int = Defs.cprop(Defs.Creature.PALADIN, "wave_cost", 5)
	var angel_cost: int = Defs.cprop(Defs.Creature.ANGEL, "wave_cost", 2)
	var seraph_cost: int = Defs.cprop(Defs.Creature.SERAPH, "wave_cost", 4)
	# Campaign: a scripted team, exactly as the mission wrote it.
	if teams.has(n):
		out.assign(teams[n])
		return out
	# Late audits are led by the Regional Manager himself (on top of the budget).
	# Campaign hook: a mission's audits only bring the heroes Heaven has escalated to (Campaign.heroes_for).
	var seraphs := Objectives.allows(state, "heroes", Defs.Creature.SERAPH)
	var angels := Objectives.allows(state, "heroes", Defs.Creature.ANGEL)
	var paladins := Objectives.allows(state, "heroes", Defs.Creature.PALADIN)
	if is_regional_wave(n) and Objectives.allows(state, "heroes", Defs.Creature.ARCHANGEL):
		out.append(Defs.Creature.ARCHANGEL)
	# Every wave is led by one angel auditor (a cherub, before Heaven sends angels).
	out.append(Defs.Creature.ANGEL if angels else Defs.Creature.CHERUB)
	budget -= angel_cost if angels else 1
	while budget > 0 and out.size() < Defs.MAX_WAVE_HEROES:
		var r := sim.rng.randf()
		if n >= paladin_from and paladins and budget >= paladin_cost and r < 0.3:
			out.append(Defs.Creature.PALADIN)
			budget -= paladin_cost
		elif n >= Defs.SERAPH_FROM_WAVE and seraphs and budget >= seraph_cost and r < 0.45:
			out.append(Defs.Creature.SERAPH)
			budget -= seraph_cost
		elif angels and budget >= angel_cost and r < 0.7:
			out.append(Defs.Creature.ANGEL)
			budget -= angel_cost
		else:
			out.append(Defs.Creature.CHERUB)
			budget -= 1
	return out


## The faction's own Pearly Gate (MapGen assigns one per keeper), else the one closest to its
## heart, or (-1, -1).
func gate_for(f: int) -> Vector2i:
	var g := state.grid
	var own := state.factions[f].gate
	if g.in_bounds(own) and g.get_kind(own) == Defs.Tile.GATE:
		return own
	var h := state.factions[f].heart
	var best := Vector2i(-1, -1)
	var best_d := 1 << 30
	for i in g.kind.size():
		if g.kind[i] == Defs.Tile.GATE:
			var p := g.pos(i)
			var d := (p - h).length_squared()
			if d < best_d:
				best_d = d
				best = p
	return best


## A hero left the field (defeated or gone home): announce when the wave is beaten.
func on_hero_gone() -> void:
	if not _wave_open or not _queue.is_empty():
		return
	for c: Creature in state.creatures.values():
		# Knocked-out and captive heroes (RoomRules) and outpost guards (Defs.NEUTRAL) don't count.
		if Defs.is_hero(c.kind) and c.faction == Defs.HEROES and c.state != Defs.CState.DOWN and c.state != Defs.CState.CARRIED:
			return
	_wave_open = false
	for f in invaded_alive():
		sim.emit({"t": GameState.Ev.FX, "fx": "wave_cleared", "p": state.factions[f].heart, "f": f, "n": state.wave})
		sim.notice(f, "Audit %d repelled! Heaven's auditors will file a strongly worded report." % state.wave, "", "wave_cleared", state.grid.idx(state.factions[f].heart))


# --- Hero behaviour -------------------------------------------------------------

func tick_hero(c: Creature, b: Dictionary) -> void:
	# Knocked out (or carried off to an HR booth, see RoomRules): out of the audit.
	if c.is_moving(state.tick) or c.state == Defs.CState.DOWN or c.state == Defs.CState.CARRIED:
		return
	# COMBAT: dazed (dropped on, Mandatory Fun) or stuck in a training.
	if sim.abilities.stunned(c):
		return
	if b["wait"] > 0:
		b["wait"] -= 1
		return
	# STAFF: abilities on cooldowns (the Regional Manager), the Inspector's trap inspections.
	if sim.abilities.use(c, b):
		return
	var foe := _pick_foe(c, b)
	if foe and sim.abilities.hero_ranged(c, b, foe):
		return
	if foe:
		if CreatureAI.cheb(c.tile, foe.tile) <= 1:
			if _swing(c, b, foe.tile):
				sim.combat.hit(c, foe)
			return
		var nxt := ai.chase_step(c.tile, foe.tile, true)
		if nxt != CreatureAI.NO_TILE:
			ai.step_to(c, nxt)
			return
		var ignore: Dictionary = b.get("ignore", {})
		ignore[foe.id] = state.tick + 100
		b["ignore"] = ignore
		b["foe"] = -1
	if sim.abilities.inspect(c, b):
		return
	var hf := _heart_next_to(c.tile)
	if hf >= 0:
		if _swing(c, b, state.factions[hf].heart):
			sim.combat.hit_heart(c, hf)
		return
	sim.traps.ensure()
	if field.is_empty() or (field_dirty and state.tick - _field_tick >= FIELD_REFRESH_TICKS):
		rebuild_field()
	var nxt := _field_step(c.tile)
	if nxt == CreatureAI.NO_TILE:
		if field[state.grid.idx(c.tile)] >= UNREACHED:
			field_dirty = true
		_idle(c, b)
		return
	b["idle"] = 0
	var door := sim.traps.door_at[state.grid.idx(nxt)] != 0
	if state.grid.is_walkable(nxt) and not door:
		ai.step_to(c, nxt)
	elif door:
		if _swing(c, b, nxt):
			sim.traps.hit_door(nxt, Defs.attack_damage(c.kind, c.level), c)
	else:
		_dig(c, b, nxt)


## Face a target and count down to the next hit. True when the hit lands.
func _swing(c: Creature, b: Dictionary, at: Vector2i) -> bool:
	var every: int = Defs.cprop(c.kind, "attack_ticks", Defs.ATTACK_TICKS)
	if c.state != Defs.CState.FIGHT or c.target != at:
		if c.state != Defs.CState.FIGHT:
			b["work"] = every / 2
		ai._set_state(c, Defs.CState.FIGHT, at)
	b["work"] += 1
	sim.combat.windup(c, b, every, at)  # COMBAT: heavy hitters telegraph
	if b["work"] < every:
		return false
	b["work"] = 0
	return true


## Standing enemies within aggro range first; otherwise finish off a downed one in reach.
func _pick_foe(c: Creature, b: Dictionary) -> Creature:
	var cur := state.get_creature(int(b.get("foe", -1)))
	if cur and cur.state != Defs.CState.HELD and cur.state != Defs.CState.CARRIED and (state.tick + c.id) % Defs.COMBAT_SCAN_TICKS != 0 \
			and CreatureAI.cheb(c.tile, cur.tile) <= Defs.CHASE_GIVE_UP:
		if cur.state != Defs.CState.DOWN or CreatureAI.cheb(c.tile, cur.tile) <= 1:
			return cur
	var foe := ai.nearest_enemy(c, maxi(Defs.HERO_AGGRO, int(Defs.cprop(c.kind, "range", 0))), b)
	# STAFF: the Middle Manager draws their fire.
	foe = sim.abilities.taunted(c, foe)
	if not foe:
		for o: Creature in state.creatures.values():
			if o.state == Defs.CState.DOWN and not Defs.is_hero(o.kind) and CreatureAI.cheb(c.tile, o.tile) <= 1:
				foe = o
				break
	b["foe"] = foe.id if foe else -1
	return foe


func _heart_next_to(p: Vector2i) -> int:
	for f in targets:
		var fac := state.factions[f]
		if fac.alive and CreatureAI.cheb(p, fac.heart) <= 1:
			return f
	return -1


func _idle(c: Creature, b: Dictionary) -> void:
	ai._set_state(c, Defs.CState.IDLE)
	b["wait"] = 10
	if invaded_alive().is_empty():
		b["idle"] = int(b.get("idle", 0)) + 11
		if b["idle"] >= LEAVE_AFTER_TICKS:
			sim.despawn_creature(c, "hero_leave")
			on_hero_gone()


func _dig(c: Creature, b: Dictionary, w: Vector2i) -> void:
	var g := state.grid
	var wi := g.idx(w)
	if c.state != Defs.CState.DIG or c.target != w:
		ai._set_state(c, Defs.CState.DIG, w)
		b["work"] = 0
	b["work"] += 1
	if b["work"] < Defs.HIT_TICKS:
		return
	b["work"] = 0
	var power := int(int(Defs.creature_prop(c.kind, "dig_power")) * Defs.level_mult(c.level, 0.1))
	var hp := g.hp[wi] - maxi(1, power)
	sim.emit({"t": GameState.Ev.FX, "fx": "hit", "id": c.id, "p": w})
	if hp > 0:
		sim.emit({"t": GameState.Ev.TILE_HP, "p": w, "h": hp})
	else:
		ai.dig_out(w)


# --- Path field -----------------------------------------------------------------

static func _dig_cost(kind: int, owner: int) -> int:
	if kind == Defs.Tile.GOLD:
		return DIG_COST_GOLD
	return DIG_COST_REINFORCED if owner > 0 else DIG_COST_EARTH


## Dijkstra (bucket queue) outwards from the tiles around every invaded heart. Stops a
## little beyond the farthest hero and gate; heroes that end up off the field ask for a
## rebuild (field_dirty).
func rebuild_field() -> void:
	field_dirty = false
	_field_tick = state.tick
	var g := state.grid
	var w := g.width
	var hgt := g.height
	var n := w * hgt
	field.resize(n)
	field.fill(UNREACHED)
	# Per tile kind: 1 walkable, 2 diggable, 0 blocked; plus the dig cost.
	var lut := PackedByteArray()
	var dig_cost := PackedInt32Array()
	lut.resize(Defs.TILE_PROPS.size())
	dig_cost.resize(Defs.TILE_PROPS.size())
	for k: int in Defs.TILE_PROPS:
		lut[k] = 1 if Defs.is_walkable_kind(k) else (2 if Defs.is_diggable(k) else 0)
		dig_cost[k] = _dig_cost(k, 0)
	var need := {}
	for c: Creature in state.creatures.values():
		if Defs.is_hero(c.kind) and c.faction == Defs.HEROES:
			need[g.idx(c.tile)] = true
	for f in invaded_alive():
		var gate := gate_for(f)
		if gate.x >= 0:
			need[g.idx(gate)] = true
	for q: Dictionary in _queue:
		need[g.idx(q["gate"])] = true
	var buckets: Array[PackedInt32Array] = []
	buckets.resize(BUCKETS)
	var pending := 0
	for f in invaded_alive():
		var h := state.factions[f].heart
		for d in Grid.DIRS8:
			var q := h + d
			if g.is_walkable(q) and field[g.idx(q)] != 0:
				field[g.idx(q)] = 0
				buckets[0].append(g.idx(q))
				pending += 1
	var kind := g.kind
	var owner := g.owner
	# Per tile: lut class, with keepers' doors turned into "dig through" tiles.
	var cls := PackedByteArray()
	cls.resize(n)
	for i in n:
		cls[i] = lut[kind[i]]
	var door_extra := {}
	var doors := sim.traps.door_at
	for p: Vector2i in state.arsenal.traps:
		var di := g.idx(p)
		if doors[di] != 0:
			cls[di] = 2
			door_extra[di] = mini(DIG_COST_REINFORCED, sim.traps.door_cost(p))
	var dxs := PackedInt32Array([0, 1, 0, -1, 1, 1, -1, -1])
	var dys := PackedInt32Array([-1, 0, 1, 0, -1, 1, 1, -1])
	var settled := 0
	var stop_at := UNREACHED
	var cur := 0
	while pending > 0 and cur <= stop_at:
		var bi := cur % BUCKETS
		var bucket := buckets[bi]
		buckets[bi] = PackedInt32Array()
		pending -= bucket.size()
		for qi in bucket:
			if field[qi] != cur:
				continue
			if need.has(qi):
				settled += 1
				if settled == need.size():
					stop_at = cur + FIELD_MARGIN
			var qx := qi % w
			var qy := qi / w
			var qk := kind[qi]
			var q_walk := cls[qi] == 1
			var enter := STEP
			if door_extra.has(qi):
				enter = STEP + int(door_extra[qi])
			elif not q_walk:
				enter = STEP + (DIG_COST_REINFORCED if qk == Defs.Tile.EARTH and owner[qi] > 0 else dig_cost[qk])
			for di in (8 if q_walk else 4):
				var px := qx + dxs[di]
				var py := qy + dys[di]
				if px < 0 or py < 0 or px >= w or py >= hgt:
					continue
				var pi := py * w + px
				var pl := cls[pi]
				if pl == 0:
					continue
				var cost := enter
				if di >= 4:
					# Diagonals only between open tiles, without cutting corners.
					if pl != 1 or cls[py * w + qx] != 1 or cls[qy * w + px] != 1:
						continue
					cost = DIAG
				var nd := cur + cost
				if nd < field[pi]:
					field[pi] = nd
					buckets[nd % BUCKETS].append(pi)
					pending += 1
		cur += 1


## The best next tile towards a heart (walk or dig), or NO_TILE when there is no way.
func _field_step(from: Vector2i) -> Vector2i:
	var g := state.grid
	var here := field[g.idx(from)]
	var best := CreatureAI.NO_TILE
	var best_total := here
	for di in 8:
		var q: Vector2i = from + Grid.DIRS8[di]
		if not g.in_bounds(q):
			continue
		var qi := g.idx(q)
		var fq := field[qi]
		if fq >= UNREACHED or fq >= here:
			continue
		var cost := 0
		if sim.traps.door_at[qi] != 0:
			if di >= 4:
				continue
			cost = STEP + mini(DIG_COST_REINFORCED, sim.traps.door_cost(q))
		elif Defs.is_walkable_kind(g.kind[qi]):
			if not ai.hero_can_step(from, q):
				continue
			cost = DIAG if di >= 4 else STEP
		elif Defs.is_diggable(g.kind[qi]) and di < 4:
			cost = STEP + _dig_cost(g.kind[qi], g.owner[qi])
		else:
			continue
		if best == CreatureAI.NO_TILE or fq + cost < best_total:
			best_total = fq + cost
			best = q
	return best


# --- STAFF part: the Regional Manager ---------------------------------------------------

## Does audit n bring the Regional Manager (Defs.ARCHANGEL_FROM_WAVE, then every ARCHANGEL_EVERY)?
static func is_regional_wave(n: int) -> bool:
	return n >= Defs.ARCHANGEL_FROM_WAVE and (n - Defs.ARCHANGEL_FROM_WAVE) % Defs.ARCHANGEL_EVERY == 0


## Send the Regional Manager with an Inspector and two Auditor Angels at keeper f's gate now
## (campaign finale, --scenario=regional), outside the audit schedule.
func send_regional_manager(f: int, level: int = 5) -> void:
	var gate := gate_for(f)
	if gate.x < 0:
		return
	var at := state.tick
	for k: int in [Defs.Creature.ARCHANGEL, Defs.Creature.SERAPH, Defs.Creature.ANGEL, Defs.Creature.ANGEL]:
		_queue.append({"kind": k, "level": level, "gate": gate, "at": at})
		at += Defs.WAVE_SPAWN_GAP
	_queue.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["at"]) < int(b["at"]))
	_wave_open = true
	field_dirty = true
	sim.emit({"t": GameState.Ev.FX, "fx": "wave", "p": gate, "f": f, "n": state.wave})
	_regional_notice(f, gate)


func _regional_notice(f: int, gate: Vector2i) -> void:
	sim.emit({"t": GameState.Ev.FX, "fx": "regional_arrives", "p": gate, "f": f})
	sim.notice(f, "The REGIONAL MANAGER is leading this audit in person! He heals his team, smites crowds and calls Mandatory Compliance Trainings.",
		"", "regional", state.grid.idx(gate))
