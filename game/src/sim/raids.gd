class_name Raids
extends RefCounted
## Host-only: keeper staff attacking enemy keepers (the rules are the same for humans and AIs).
##
## A fighter (staff that isn't a coward) dropped within RAID_RADIUS tiles of an enemy keeper's
## territory goes on a raid: it marches to that keeper's Heart, fighting whoever it meets on
## the way (CreatureAI's threat scan comes first), and hits the Heart once it stands next to
## it with no enemy creature nearby, the same rule heroes follow. Any fighter that finds
## itself next to an enemy Heart attacks it. Raiders give up and head home when they get
## tired, hungry, hurt or fed up.

const RAID_RADIUS := 10
## A raid announcement (FX "raid") at most this often per attacker / target pair.
const ANNOUNCE_TICKS := 600
## Raiders below this fraction of their max HP go home.
const RETREAT_HP := 0.35

var sim: Simulation
var state: GameState
var ai: CreatureAI
var _announced: Dictionary = {}


func _init(simulation: Simulation) -> void:
	sim = simulation
	state = sim.state
	ai = sim.ai


static func is_fighter(kind: int) -> bool:
	return Defs.creature_prop(kind, "needs") and not Defs.is_hero(kind) and not CreatureAI.is_coward(kind)


## Dropped by its keeper: close to enemy territory, a fighter goes on a raid.
func on_dropped(c: Creature, b: Dictionary) -> void:
	b.erase("raid")
	if not is_fighter(c.kind) or c.hp <= 0:
		return
	# COMBAT: dropped onto enemies, it lands on them and gets stuck in at once.
	if sim.combat.drop_splash(c):
		b["wait"] = 4
	var target := enemy_territory_near(c.tile, c.faction, RAID_RADIUS)
	if target < 0:
		return
	b["raid"] = target
	announce(c, target)


## Tell the target (FX "raid" and a notice) that c's keeper is raiding it, once in a while.
func announce(c: Creature, target: int) -> void:
	var key := "%d:%d" % [c.faction, target]
	if state.tick >= int(_announced.get(key, -ANNOUNCE_TICKS)) + ANNOUNCE_TICKS:
		_announced[key] = state.tick
		sim.emit({"t": GameState.Ev.FX, "fx": "raid", "p": c.tile, "f": c.faction, "target": target})
		# COMBAT: a rival with a face phones in its raid itself (Rivals); Head Office keeps quiet then.
		var say := "-" if sim.rivals.taunt(c.faction, target, "raid") else ""
		sim.notice(target, "%s is raiding your branch! Defend the Boss!" % state.factions[c.faction].display_name, "raided", say, state.grid.idx(c.tile))


## The alive enemy keeper owning the nearest walkable tile within r (Chebyshev) of p, or -1.
func enemy_territory_near(p: Vector2i, f: int, r: int) -> int:
	var g := state.grid
	for d in r + 1:
		for dy in range(-d, d + 1):
			for dx in range(-d, d + 1):
				if maxi(absi(dx), absi(dy)) != d:
					continue
				var q := p + Vector2i(dx, dy)
				if not g.in_bounds(q):
					continue
				var i := g.idx(q)
				var o := g.owner[i] - 1
				if o >= 0 and o != f and Defs.is_walkable_kind(g.kind[i]) and state.factions[o].alive:
					return o
	return -1


## The alive enemy keeper whose Heart is next to p, or -1.
func enemy_heart_next_to(p: Vector2i, f: int) -> int:
	for fac in state.factions:
		if fac.id != f and fac.alive and CreatureAI.cheb(p, fac.heart) <= 1:
			return fac.id
	return -1


## A fighter with nothing urgent to do: hit an enemy Heart next to it, or carry on raiding.
## True when it took a job.
func decide(c: Creature, b: Dictionary) -> bool:
	if not is_fighter(c.kind):
		return false
	var target := int(b.get("raid", -1))
	# Raiders are keen: they only turn back when properly worn out.
	var fit: bool = b["energy"] >= Defs.ENERGY_LOW / 2 and b["food"] >= Defs.FOOD_LOW / 2 \
		and b["mood"] >= Defs.MOOD_FIGHT and c.hp >= Defs.max_hp(c.kind, c.level) * RETREAT_HP
	if not fit:
		if target >= 0:
			b.erase("raid")
			# COMBAT: a beaten raider limps home, and it shows.
			var going := _go_home(c, b)
			if going:
				sim.combat.show_flee(c)
			return going
		return false
	var hf := enemy_heart_next_to(c.tile, c.faction)
	if hf >= 0:
		ai._assign(b, {"type": CreatureAI.Job.HEART, "target": hf, "path": []})
		return true
	if target < 0:
		return false
	if target >= state.factions.size() or not state.factions[target].alive:
		b.erase("raid")
		return _go_home(c, b)
	var heart := state.factions[target].heart
	var job := ai._find(c, func(p: Vector2i, _i: int) -> bool: return CreatureAI.cheb(p, heart) == 1)
	if job.is_empty():
		b.erase("raid")
		return _go_home(c, b)
	job["type"] = CreatureAI.Job.RAID
	ai._assign(b, job)
	return true


## Walk back to the nearest tile of its own territory.
func _go_home(c: Creature, b: Dictionary) -> bool:
	var g := state.grid
	var f := c.faction
	if g.is_owned_by(c.tile, f):
		return false
	var job := ai._find(c, func(_p: Vector2i, i: int) -> bool: return g.owner[i] == f + 1)
	if job.is_empty():
		return false
	job["type"] = CreatureAI.Job.WANDER
	ai._assign(b, job)
	return true


## Job.HEART: swing at the Heart until it falls, the creature moves away or needs a break.
func work_heart(c: Creature, b: Dictionary, job: Dictionary) -> void:
	var f: int = job["target"]
	var fac := state.factions[f]
	if not fac.alive or CreatureAI.cheb(c.tile, fac.heart) > 1 \
			or b["energy"] < Defs.ENERGY_LOW or b["food"] < Defs.FOOD_LOW:
		ai._finish_job(c, b)
		return
	var every: int = Defs.cprop(c.kind, "attack_ticks", Defs.ATTACK_TICKS)
	if c.state != Defs.CState.FIGHT or c.target != fac.heart:
		ai._set_state(c, Defs.CState.FIGHT, fac.heart)
		b["work"] = every / 2
	b["work"] += 1
	sim.combat.windup(c, b, every, fac.heart)  # COMBAT: telegraph
	if b["work"] >= every:
		b["work"] = 0
		sim.combat.hit_heart(c, f)
