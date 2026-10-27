class_name Abilities
extends RefCounted
## Host-only: ranged combat and hero abilities (STAFF part).
##
## Ranged attackers (Defs "range": Legal Counsel's Cease & Desist letters, IT Support's zaps, the
## Inspector's holy beam) shoot the enemy they fight whenever it is within range and in sight
## (line_of_sight: no wall or door between the two tiles). Kiters (Defs "kite") step back from
## a melee attacker standing next to them now and then. Shots fly as Combat projectiles.
##
## Hero abilities (Defs "abilities", tuned in Defs.ABILITY_PROPS) run on per-hero cooldowns kept
## in the hero's brain: the Regional Manager heals the audit team, smites the biggest crowd of
## staff (a marked tile, then a holy blast a moment later) and calls a Mandatory Compliance
## Training that stuns staff around him (creature effect "training"). The Inspector condemns
## enemy traps it walks past ("out of order" until IT Support re-arms them, Traps.condemn).
## Minotaurs (Defs "taunt") draw heroes' attention.

var sim: Simulation
var state: GameState
## Smites waiting to land: [{at, p, by, lv, f}], in order.
var _smites: Array = []


func _init(simulation: Simulation) -> void:
	sim = simulation
	state = sim.state


func tick() -> void:
	while not _smites.is_empty() and int(_smites[0]["at"]) <= state.tick:
		_land_smite(_smites.pop_front())


# --- Line of sight --------------------------------------------------------------------

## No solid tile and no door strictly between a and b (a supercover walk of the grid line,
## so shots never squeeze between two diagonal walls).
static func line_of_sight(g: Grid, a: Vector2i, b: Vector2i, doors: PackedByteArray = PackedByteArray()) -> bool:
	var d := b - a
	var n := maxi(absi(d.x), absi(d.y))
	if n <= 1:
		return true
	var steps := n * 2
	var last := a
	for s in range(1, steps):
		var t := float(s) / steps
		var q := Vector2i(roundi(a.x + d.x * t), roundi(a.y + d.y * t))
		if q == last:
			continue
		if q != a and q != b:
			if not g.in_bounds(q) or Defs.is_solid(g.get_kind(q)) or g.get_kind(q) == Defs.Tile.HEART:
				return false
			if not doors.is_empty() and doors[g.idx(q)] != 0:
				return false
			# A diagonal hop between two walls is blocked too.
			if q.x != last.x and q.y != last.y:
				if Defs.is_solid(g.get_kind(Vector2i(q.x, last.y))) and Defs.is_solid(g.get_kind(Vector2i(last.x, q.y))):
					return false
		last = q
	return true


func can_shoot(c: Creature, foe: Creature) -> bool:
	var r := int(Defs.cprop(c.kind, "range", 0))
	if r <= 1:
		return false
	var d := CreatureAI.cheb(c.tile, foe.tile)
	return d <= r and line_of_sight(state.grid, c.tile, foe.tile, sim.traps.door_at)


# --- Ranged combat ----------------------------------------------------------------------

## CreatureAI._work_combat hook for keeper staff: shoot (or step back) when the foe is in range
## and sight. False when the creature should close in (or give up) the usual way.
func ranged_combat(c: Creature, b: Dictionary, foe: Creature) -> bool:
	if not can_shoot(c, foe):
		return false
	if _kite(c, b, foe, false):
		return true
	_aim(c, b, foe)
	return true


## HeroAI hook: the same for ranged heroes (the Inspector). False when it should move closer.
func hero_ranged(c: Creature, b: Dictionary, foe: Creature) -> bool:
	if not can_shoot(c, foe) or foe.state == Defs.CState.DOWN:
		return false
	if _kite(c, b, foe, true):
		return true
	_aim(c, b, foe)
	return true


func _aim(c: Creature, b: Dictionary, foe: Creature) -> void:
	var every := int(Defs.cprop(c.kind, "attack_ticks", Defs.ATTACK_TICKS))
	if c.state != Defs.CState.FIGHT or c.target != foe.tile:
		if c.state != Defs.CState.FIGHT:
			b["work"] = every / 2
		sim.ai._set_state(c, Defs.CState.FIGHT, foe.tile)
	b["work"] += 1
	if b["work"] >= every:
		b["work"] = 0
		sim.combat.shoot(c, foe)


## Kiters step away from a melee attacker right next to them, at most once every so often (so
## they also get shots off), to a tile from which they can still see it.
func _kite(c: Creature, b: Dictionary, foe: Creature, hero: bool) -> bool:
	if not Defs.cprop(c.kind, "kite", false) or Defs.is_ranged(foe.kind) or CreatureAI.cheb(c.tile, foe.tile) > 1 \
			or int(b.get("kite_at", -1000)) + 3 * Defs.TICK_RATE > state.tick:
		return false
	var g := state.grid
	var best := CreatureAI.NO_TILE
	var best_score := -1
	for d in Grid.DIRS8:
		var q: Vector2i = c.tile + d
		if not g.in_bounds(q):
			continue
		var ok := sim.ai.hero_can_step(c.tile, q) if hero else (g.can_step(c.tile, q) and not sim.traps.blocks(c.faction, g.idx(q)))
		if not ok or _occupied(q, c.id):
			continue
		var dist := CreatureAI.cheb(q, foe.tile)
		if dist < 2 or not line_of_sight(g, q, foe.tile, sim.traps.door_at):
			continue
		# Prefer the keeper's own floor (staff), then straight steps.
		var score := dist * 4 + (2 if not hero and g.owner[g.idx(q)] == c.faction + 1 else 0) + (1 if d.x == 0 or d.y == 0 else 0)
		if score > best_score:
			best_score = score
			best = q
	b["kite_at"] = state.tick
	if best == CreatureAI.NO_TILE:
		return false
	sim.ai.step_to(c, best)
	return true


func _occupied(p: Vector2i, except: int) -> bool:
	for o: Creature in state.creatures.values():
		if o.id != except and o.tile == p and o.state != Defs.CState.HELD:
			return true
	return false


# --- Heroes ------------------------------------------------------------------------------

## Heroes go for a taunting creature (the Middle Manager) within its taunt radius first.
func taunted(c: Creature, foe: Creature) -> Creature:
	var best: Creature = null
	for o: Creature in state.creatures.values():
		var r := int(Defs.cprop(o.kind, "taunt", 0))
		if r <= 0 or o.faction == c.faction or Defs.is_hero(o.kind) or CreatureAI.cheb(o.tile, c.tile) > r \
				or o.state in [Defs.CState.HELD, Defs.CState.DOWN, Defs.CState.CARRIED, Defs.CState.SLEEP]:
			continue
		if not best or o.id < best.id:
			best = o
	return best if best else foe


## A hero with abilities uses one that is ready and worth it. True when it spent its turn.
func use(c: Creature, b: Dictionary) -> bool:
	var list: Array = Defs.cprop(c.kind, "abilities", [])
	if list.is_empty() or int(b.get("ability_at", 0)) > state.tick:
		return false
	b["ability_at"] = state.tick + 5
	for name: String in list:
		if int(b.get("cd_" + name, 0)) > state.tick:
			continue
		var used := false
		match name:
			"heal":
				used = _heal(c)
			"smite":
				used = _smite(c)
			"training":
				used = _training(c)
		if used:
			b["cd_" + name] = state.tick + int(Defs.ABILITY_PROPS[name]["cooldown"])
			b["wait"] = 8
			sim.ai._set_state(c, Defs.CState.FIGHT, c.tile)
			return true
	return false


## Keeper creatures that abilities can affect around p (standing, not in a hand).
func _staff_near(p: Vector2i, r: int) -> Array[Creature]:
	var out: Array[Creature] = []
	var ids := state.creatures.keys()
	ids.sort()
	for id: int in ids:
		var o: Creature = state.creatures[id]
		if Defs.is_hero(o.kind) or o.faction < 0 or o.faction >= state.factions.size() \
				or o.state in [Defs.CState.HELD, Defs.CState.DOWN, Defs.CState.CARRIED] or CreatureAI.cheb(o.tile, p) > r:
			continue
		out.append(o)
	return out


func _heal(c: Creature) -> bool:
	var a: Dictionary = Defs.ABILITY_PROPS["heal"]
	var hurt: Array[Creature] = []
	var ids := state.creatures.keys()
	ids.sort()
	for id: int in ids:
		var o: Creature = state.creatures[id]
		if Defs.is_hero(o.kind) and o.id != c.id and CreatureAI.cheb(o.tile, c.tile) <= int(a["radius"]) and o.hp < Defs.max_hp(o.kind, o.level) * 0.75:
			hurt.append(o)
	if hurt.is_empty():
		return false
	sim.emit({"t": GameState.Ev.FX, "fx": "hero_heal", "id": c.id, "p": c.tile, "r": a["radius"]})
	for o in hurt:
		var mx := Defs.max_hp(o.kind, o.level)
		sim.emit({"t": GameState.Ev.HP, "id": o.id, "hp": mini(mx, o.hp + int(mx * float(a["amount"])))})
		sim.emit({"t": GameState.Ev.FX, "fx": "healed", "id": o.id, "p": o.tile})
	return true


func _smite(c: Creature) -> bool:
	var a: Dictionary = Defs.ABILITY_PROPS["smite"]
	var near := _staff_near(c.tile, int(a["range"]))
	if near.is_empty():
		return false
	var best := CreatureAI.NO_TILE
	var best_n := 0
	for o in near:
		var n := 0
		for o2 in near:
			if CreatureAI.cheb(o.tile, o2.tile) <= int(a["radius"]):
				n += 1
		if n > best_n and line_of_sight(state.grid, c.tile, o.tile, sim.traps.door_at):
			best_n = n
			best = o.tile
	if best == CreatureAI.NO_TILE:
		return false
	_smites.append({"at": state.tick + int(a["delay"]), "p": best, "by": c.id, "lv": c.level, "k": c.kind})
	sim.emit({"t": GameState.Ev.FX, "fx": "smite_mark", "id": c.id, "p": best, "r": a["radius"], "d": a["delay"]})
	return true


func _land_smite(s: Dictionary) -> void:
	var a: Dictionary = Defs.ABILITY_PROPS["smite"]
	var p: Vector2i = s["p"]
	sim.emit({"t": GameState.Ev.FX, "fx": "smite_holy", "id": s["by"], "p": p, "r": a["radius"]})
	var dmg := int(int(a["damage"]) * Defs.level_mult(int(s["lv"]), Defs.LEVEL_ATTACK))
	for o in _staff_near(p, int(a["radius"])):
		sim.combat.harm(o, Combat.holy_damage(o.kind, dmg), Defs.HEROES, "Smite of Regional Management")


func _training(c: Creature) -> bool:
	var a: Dictionary = Defs.ABILITY_PROPS["training"]
	var near := _staff_near(c.tile, int(a["radius"]))
	if near.size() < 2:
		return false
	var until := state.tick + int(a["ticks"])
	sim.emit({"t": GameState.Ev.FX, "fx": "training", "id": c.id, "p": c.tile, "r": a["radius"]})
	var told := {}
	for o in near:
		stun(o, until)
		if not told.has(o.faction):
			told[o.faction] = true
			sim.notice(o.faction, "The Regional Manager called a Mandatory Compliance Training! Your staff are stuck watching slides.",
				"training", "", state.grid.idx(c.tile))
	return true


## Stun a keeper creature until a tick (effect "training"): it drops what it was doing.
func stun(o: Creature, until: int) -> void:
	sim.emit({"t": GameState.Ev.EFFECT, "id": o.id, "e": "training", "u": until})
	var ob := sim.ai.brain(o)
	sim.ai.drop_job(o, ob)
	if not o.is_moving(state.tick):
		sim.ai._set_state(o, Defs.CState.IDLE)


## In a Mandatory Compliance Training, or dazed (COMBAT: "stun", dropped on or Mandatory Fun).
func stunned(c: Creature) -> bool:
	return state.arsenal.has_effect(c.id, "training", state.tick) or state.arsenal.has_effect(c.id, "stun", state.tick)


## The Inspector stops next to an enemy trap that still works and condemns it (Traps.condemn).
func inspect(c: Creature, b: Dictionary) -> bool:
	var r := int(Defs.cprop(c.kind, "inspects", 0))
	if r <= 0:
		return false
	var job: Dictionary = b.get("inspect", {})
	if not job.is_empty():
		var p: Vector2i = job["p"]
		if not sim.traps.condemnable(p) or CreatureAI.cheb(c.tile, p) > r:
			b.erase("inspect")
			return false
		if c.state != Defs.CState.FIGHT or c.target != p:
			sim.ai._set_state(c, Defs.CState.FIGHT, p)
		job["n"] = int(job["n"]) + 1
		if int(job["n"]) >= Defs.CONDEMN_WORK_TICKS:
			b.erase("inspect")
			sim.traps.condemn(p, c)
		return true
	if int(b.get("inspect_at", 0)) > state.tick:
		return false
	b["inspect_at"] = state.tick + 10
	for p: Vector2i in sim.traps.condemnable_near(c.tile, r):
		if line_of_sight(state.grid, c.tile, p):
			b["inspect"] = {"p": p, "n": 0}
			sim.emit({"t": GameState.Ev.FX, "fx": "inspect", "id": c.id, "p": p})
			return true
	return false
