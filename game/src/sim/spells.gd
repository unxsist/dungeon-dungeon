class_name Spells
extends RefCounted
## Host-only spell rules (Simulation.Cmd.CAST). Spells cost souls, have a cooldown and unlock
## as the Library's research (Faction.research, cumulative) passes Defs.SPELL_PROPS thresholds.
##
##   Summon Imp ......... another intern on your territory (Simulation._cmd_summon_imp)
##   Mandatory Overtime . your creature moves and works faster for a while; mood takes a hit
##   Performance Review . a strike of red tape: damages enemies on and around a tile
##   Coffee Break ....... heals and refreshes your creatures in an area
##   Rally Flag ......... (Spell.MEETING, from the start) a flag on any open tile, rival territory
##                        included: your fighters march there and fight enemies nearby; with a
##                        rival's Boss close to the flag they raid him (Raids). Cast again to dismiss.
##   Sick Day ........... sends a knocked-out creature home to its bed to recover
##   Strategic Retreat .. (COMBAT) your fighters in the square drop the fight and fall back to the
##                        Lair or the Boss (effect "retreat"); a rally flag inside it comes down
##   Team Building ...... (COMBAT) your creatures in the square hit harder for a while (effect "team")
##   Mandatory Fun ...... (COMBAT) enemies in the square are dazed (effect "stun", Combat.stun)
##
## Rallies (the meeting flag, or an Alarm Bell trap ringing) steer fighters through
## rally_job(), hooked into CreatureAI._decide_needs. Replicated state (cooldowns, unlocks,
## the flag, effects) lives in GameState.arsenal.

var sim: Simulation
var state: GameState
## faction -> {p: Vector2i, until: tick} an Alarm Bell calling staff (host only)
var _alarms: Dictionary = {}


func _init(simulation: Simulation) -> void:
	sim = simulation
	state = sim.state


func tick() -> void:
	if state.tick % Defs.TICK_RATE != 0:
		return
	_update_unlocks()
	_expire_effects()
	for f: int in _alarms.keys():
		if int(_alarms[f]["until"]) <= state.tick:
			_alarms.erase(f)


## Spells whose research threshold the faction has passed. New ones are announced.
func _update_unlocks() -> void:
	var a := state.arsenal
	for fac in state.factions:
		if not fac.alive:
			continue
		var mask := 0
		for s: int in Defs.SPELL_PROPS:
			if fac.research >= int(Defs.spell_prop(s, "research", 0)):
				mask |= 1 << s
		var old := int(a.unlocked.get(fac.id, -1))
		if mask == old:
			continue
		sim.emit({"t": GameState.Ev.UNLOCK, "f": fac.id, "u": mask})
		if old < 0:
			continue
		for s: int in Defs.SPELL_PROPS:
			# (Campaign: spells the mission doesn't offer clear quietly.)
			if mask & (1 << s) and not old & (1 << s) and Objectives.allows(state, "spells", s):
				sim.emit({"t": GameState.Ev.FX, "fx": "spell_unlocked", "p": fac.heart, "f": fac.id, "s": s})
				sim.notice(fac.id, "R&D cleared a new spell for use: %s!" % Defs.spell_prop(s, "name"), "", "spell_unlocked")


func _expire_effects() -> void:
	var ids := state.arsenal.effects.keys()
	ids.sort()
	for id: int in ids:
		var e: Dictionary = state.arsenal.effects[id]
		for name: String in e.keys():
			if int(e[name]) <= state.tick:
				sim.emit({"t": GameState.Ev.EFFECT, "id": id, "e": name, "u": 0})


# --- Hooks for creature behaviour -------------------------------------------------

## Movement speed factor from effects: overtime speeds up, red tape slows down.
func speed_mult(c: Creature) -> float:
	var e: Dictionary = state.arsenal.effects.get(c.id, {})
	if e.is_empty():
		return 1.0
	var k := 1.0
	if int(e.get("overtime", 0)) > state.tick:
		k *= float(Defs.spell_prop(Defs.Spell.OVERTIME, "speed"))
	if int(e.get("slow", 0)) > state.tick:
		k *= float(Defs.trap_prop(Defs.Trap.RED_TAPE, "slow"))
	return k


## Work speed factor (digging, claiming, shifts, training): overtime.
func work_mult(c: Creature) -> float:
	# STAFF: micromanaged staff (Middle Manager nearby) work faster.
	var micro := sim.staff.work_mult(c) if sim.staff else 1.0
	micro *= sim.mutators.work_mult() if sim.mutators else 1.0  # REPLAY: Mandatory Overtime, Casual Friday Forever
	if state.arsenal.has_effect(c.id, "overtime", state.tick):
		return float(Defs.spell_prop(Defs.Spell.OVERTIME, "work")) * micro
	return micro


## Where a faction's fighters gather: the meeting flag, else a ringing alarm bell.
func rally_point(f: int) -> Vector2i:
	var flag := state.arsenal.rally_of(f)
	if flag.x >= 0:
		return flag
	if _alarms.has(f):
		return _alarms[f]["p"]
	return CreatureAI.NO_TILE


## Brave staff (not imps, not cowards) answer rallies.
static func is_fighter(kind: int) -> bool:
	return Defs.creature_prop(kind, "needs") and not CreatureAI.is_coward(kind) and not Defs.is_hero(kind)


## The alive rival keeper whose Boss (heart) is within the flag's raid range of p, or -1.
func rival_boss_near(f: int, p: Vector2i) -> int:
	var r: int = Defs.spell_prop(Defs.Spell.MEETING, "raid", 10)
	var best := -1
	var best_d := r + 1
	for fac in state.factions:
		if fac.id != f and fac.alive:
			var d := CreatureAI.cheb(p, fac.heart)
			if d < best_d:
				best_d = d
				best = fac.id
	return best


## CreatureAI._decide_needs hook: send a fighter to its faction's rally point, or keep it
## standing by there. True when it took care of the creature. Worn-out fighters (tired, hungry,
## hurt) see to their needs first. At a flag near a rival's Boss they go on to raid him.
func rally_job(c: Creature, b: Dictionary) -> bool:
	if not is_fighter(c.kind):
		return false
	var p := rally_point(c.faction)
	if p.x < 0:
		return false
	if b["energy"] < Defs.ENERGY_LOW or b["food"] < Defs.FOOD_LOW \
			or c.hp < Defs.max_hp(c.kind, c.level) * Raids.RETREAT_HP:
		return false
	var ai := sim.ai
	var radius: int = Defs.spell_prop(Defs.Spell.MEETING, "radius", 2)
	var boss := rival_boss_near(c.faction, p) if p == state.arsenal.rally_of(c.faction) else -1
	if boss >= 0 and int(b.get("raid", -1)) == boss:
		return false  # Raids.decide marches it on to the Boss
	if CreatureAI.cheb(c.tile, p) <= radius:
		if boss >= 0:
			b["raid"] = boss
			sim.raids.announce(c, boss)
			return false
		# At the meeting: stand by (threat scans still make it fight anyone close).
		ai._set_state(c, Defs.CState.IDLE)
		b["wait"] = 10 + c.id % 7
		return true
	var job := ai._find(c, func(q: Vector2i, _i: int) -> bool: return CreatureAI.cheb(q, p) <= 1)
	if job.is_empty() or job["path"].is_empty():
		# Can't get there: carry on as usual for a while.
		return false
	job["type"] = CreatureAI.Job.RALLY
	ai._assign(b, job)
	return true


## Interrupt a faction's fighters so they answer a rally now.
func _call_fighters(f: int) -> void:
	var ai := sim.ai
	for c: Creature in state.creatures.values():
		if c.faction != f or not is_fighter(c.kind) or c.state == Defs.CState.HELD or c.state == Defs.CState.DOWN \
				or c.state == Defs.CState.CARRIED:
			continue
		var b := ai.brain(c)
		var jt: int = b["job"].get("type", -1)
		b.erase("assigned")
		if jt == CreatureAI.Job.COMBAT or jt == CreatureAI.Job.FLEE or b["quit"]:
			continue
		ai._finish_job(c, b)
		if c.state == Defs.CState.DAZED:
			continue
		b["wait"] = c.id % 4


## An Alarm Bell rang (Traps): staff gather there for a while.
func sound_alarm(f: int, p: Vector2i, ticks: int) -> void:
	_alarms[f] = {"p": p, "until": state.tick + ticks}
	_call_fighters(f)


# --- Casting -------------------------------------------------------------------------

## Cmd.CAST {s: Defs.Spell, p: Vector2i (tile spells), id: int (creature spells), off: bool}
func cast(f: int, cmd: Dictionary) -> void:
	var s := int(cmd.get("s", -1))
	if not Defs.SPELL_PROPS.has(s):
		return
	if s == Defs.Spell.SUMMON_IMP:
		sim._cmd_summon_imp(f, cmd)
		return
	var a := state.arsenal
	var name: String = Defs.spell_prop(s, "name")
	if not a.is_unlocked(f, s):
		sim.notice(f, "%s is still classified. R&D needs %d research points." % [name, int(Defs.spell_prop(s, "research"))])
		return
	if s == Defs.Spell.MEETING and bool(cmd.get("off", false)):
		_dismiss_meeting(f)
		return
	if state.tick < a.ready_at(f, s):
		sim.notice(f, "%s is still recharging." % name, "cooldown")
		return
	var fac := state.factions[f]
	var cost: int = Defs.spell_prop(s, "souls", 0)
	if fac.souls < cost:
		sim.notice(f, "Not enough souls. %s costs %d." % [name, cost], "", "no_souls")
		return
	var ok := false
	match s:
		Defs.Spell.OVERTIME:
			ok = _overtime(f, cmd)
		Defs.Spell.REVIEW:
			ok = _review(f, cmd)
		Defs.Spell.COFFEE:
			ok = _coffee(f, cmd)
		Defs.Spell.MEETING:
			ok = _meeting(f, cmd)
		Defs.Spell.SICK_DAY:
			ok = _sick_day(f, cmd)
		Defs.Spell.RETREAT:
			ok = _retreat(f, cmd)
		Defs.Spell.TEAM_BUILDING:
			ok = _team_building(f, cmd)
		Defs.Spell.MANDATORY_FUN:
			ok = _mandatory_fun(f, cmd)
	if not ok:
		return
	fac = state.factions[f]
	sim.set_resources(f, fac.gold, fac.souls - cost)
	sim.emit({"t": GameState.Ev.SPELL_CD, "f": f, "s": s, "u": state.tick + int(Defs.spell_prop(s, "cooldown", 0))})


func _target_tile(f: int, cmd: Dictionary) -> Vector2i:
	var p: Variant = cmd.get("p")
	if typeof(p) != TYPE_VECTOR2I or not state.grid.in_bounds(p) or not state.grid.is_walkable(p):
		sim.notice(f, "That spell needs open floor as a target.")
		return CreatureAI.NO_TILE
	return p


## Your own creature from cmd.id, or null (with a notice).
func _target_creature(f: int, cmd: Dictionary, down: bool) -> Creature:
	var c := state.get_creature(int(cmd.get("id", -1)))
	if not c or c.faction != f or c.state == Defs.CState.HELD:
		sim.notice(f, "Target one of your own creatures.")
		return null
	if down and c.state != Defs.CState.DOWN:
		sim.notice(f, "Sick Day is for knocked-out staff only. No faking it.")
		return null
	if not down and c.state == Defs.CState.DOWN:
		sim.notice(f, "That one is out cold. Try a Sick Day.")
		return null
	return c


func _overtime(f: int, cmd: Dictionary) -> bool:
	var c := _target_creature(f, cmd, false)
	if not c:
		return false
	var until := state.tick + int(Defs.spell_prop(Defs.Spell.OVERTIME, "duration"))
	sim.emit({"t": GameState.Ev.EFFECT, "id": c.id, "e": "overtime", "u": until})
	sim.ai.change_mood(c, float(Defs.spell_prop(Defs.Spell.OVERTIME, "mood", 0)))
	sim.emit({"t": GameState.Ev.FX, "fx": "overtime", "id": c.id, "p": c.tile, "f": f})
	return true


func _review(f: int, cmd: Dictionary) -> bool:
	var p := _target_tile(f, cmd)
	if p.x < 0:
		return false
	sim.emit({"t": GameState.Ev.FX, "fx": "smite", "p": p, "f": f})
	var dmg: int = Defs.spell_prop(Defs.Spell.REVIEW, "damage")
	var splash: int = Defs.spell_prop(Defs.Spell.REVIEW, "splash")
	var r: int = Defs.spell_prop(Defs.Spell.REVIEW, "radius")
	var hit: Array[Creature] = []
	for c: Creature in state.creatures.values():
		if c.faction != f and c.state != Defs.CState.HELD and CreatureAI.cheb(c.tile, p) <= r:
			hit.append(c)
	hit.sort_custom(func(x: Creature, y: Creature) -> bool: return x.id < y.id)
	for c in hit:
		sim.combat.harm(c, dmg if c.tile == p else splash, f, "Performance Review")
	return true


func _coffee(f: int, cmd: Dictionary) -> bool:
	var p := _target_tile(f, cmd)
	if p.x < 0:
		return false
	var r: int = Defs.spell_prop(Defs.Spell.COFFEE, "radius")
	var heal: float = Defs.spell_prop(Defs.Spell.COFFEE, "heal")
	var energy: float = Defs.spell_prop(Defs.Spell.COFFEE, "energy")
	sim.emit({"t": GameState.Ev.FX, "fx": "coffee", "p": p, "f": f, "r": r})
	var ids := state.creatures.keys()
	ids.sort()
	for id: int in ids:
		var c: Creature = state.creatures[id]
		if c.faction != f or c.state == Defs.CState.HELD or c.state == Defs.CState.DOWN or CreatureAI.cheb(c.tile, p) > r:
			continue
		var max_hp := Defs.max_hp(c.kind, c.level)
		if c.hp < max_hp:
			sim.emit({"t": GameState.Ev.HP, "id": c.id, "hp": mini(max_hp, c.hp + int(max_hp * heal))})
		sim.ai.refresh(c, energy)
		sim.emit({"t": GameState.Ev.FX, "fx": "coffee_sip", "id": c.id, "p": c.tile})
	return true


func _meeting(f: int, cmd: Dictionary) -> bool:
	var p := _target_tile(f, cmd)
	if p.x < 0:
		return false
	sim.emit({"t": GameState.Ev.RALLY, "f": f, "p": p})
	sim.emit({"t": GameState.Ev.FX, "fx": "rally", "p": p, "f": f})
	var boss := rival_boss_near(f, p)
	if boss >= 0:
		sim.notice(f, "Hostile takeover! Your fighters gather at the flag, then go for %s's Boss." % state.factions[boss].display_name,
			"", "rally", state.grid.idx(p))
	else:
		sim.notice(f, "All-hands meeting at the flag! Your fighters gather there and fight anyone nearby.", "", "rally", state.grid.idx(p))
	# Fighters already raiding elsewhere answer the new flag.
	for c: Creature in state.creatures.values():
		if c.faction == f:
			sim.ai.brain(c).erase("raid")
	_call_fighters(f)
	return true


func _dismiss_meeting(f: int) -> void:
	var flag := state.arsenal.rally_of(f)
	if flag.x < 0:
		return
	sim.emit({"t": GameState.Ev.RALLY, "f": f, "p": CreatureAI.NO_TILE})
	sim.emit({"t": GameState.Ev.FX, "fx": "meeting_over", "p": flag, "f": f})
	sim.notice(f, "Meeting adjourned. Back to work, everyone.", "", "", state.grid.idx(flag))


func _sick_day(f: int, cmd: Dictionary) -> bool:
	var c := _target_creature(f, cmd, true)
	if not c:
		return false
	var ai := sim.ai
	var home := _bed_for(c)
	if home.x < 0:
		sim.notice(f, "No free Lair bed to send it home to. Build a bigger Lair!")
		return false
	var from := c.tile
	sim.emit({"t": GameState.Ev.FX, "fx": "sick_day", "id": c.id, "p": from, "f": f})
	sim.emit({"t": GameState.Ev.PLACE, "id": c.id, "p": home})
	var max_hp := Defs.max_hp(c.kind, c.level)
	sim.emit({"t": GameState.Ev.HP, "id": c.id, "hp": maxi(c.hp, int(max_hp * float(Defs.spell_prop(Defs.Spell.SICK_DAY, "heal"))))})
	ai.send_to_bed(c, home)
	sim.emit({"t": GameState.Ev.FX, "fx": "sick_day_home", "id": c.id, "p": home, "f": f})
	return true


## The creature's own Lair bed, else the nearest free one (claimed for it now). No path
## needed: a Sick Day teleports.
func _bed_for(c: Creature) -> Vector2i:
	var g := state.grid
	var best := -1
	var best_d := 1 << 30
	for i in sim.tiles_of_room(Defs.Room.LAIR):
		if g.owner[i] != c.faction + 1:
			continue
		if g.room_val[i] == c.id:
			return g.pos(i)
		if g.room_val[i] == 0:
			var d := (g.pos(i) - c.tile).length_squared()
			if d < best_d:
				best_d = d
				best = i
	if best < 0:
		return CreatureAI.NO_TILE
	sim.emit({"t": GameState.Ev.ROOM, "p": g.pos(best), "r": Defs.Room.LAIR, "v": c.id})
	return g.pos(best)


# --- COMBAT: battle spells --------------------------------------------------------------------

## Damage factor of c's hits: Team Building (effect "team").
func damage_mult(c: Creature) -> float:
	if state.arsenal.has_effect(c.id, "team", state.tick):
		return float(Defs.spell_prop(Defs.Spell.TEAM_BUILDING, "boost", 1.5))
	return 1.0


## Your creatures in the spell's square, by id (not held, carried or down).
func _own_in_square(f: int, p: Vector2i, r: int, fighters_only: bool) -> Array[Creature]:
	var out: Array[Creature] = []
	for c: Creature in state.creatures.values():
		if c.faction != f or c.state == Defs.CState.HELD or c.state == Defs.CState.DOWN or c.state == Defs.CState.CARRIED \
				or CreatureAI.cheb(c.tile, p) > r or (fighters_only and Defs.creature_prop(c.kind, "worker")):
			continue
		out.append(c)
	out.sort_custom(func(x: Creature, y: Creature) -> bool: return x.id < y.id)
	return out


## Strategic Retreat: everyone of yours in the square but imps drops the fight and heads home.
func _retreat(f: int, cmd: Dictionary) -> bool:
	var p := _target_tile(f, cmd)
	if p.x < 0:
		return false
	var r: int = Defs.spell_prop(Defs.Spell.RETREAT, "radius", 4)
	var who := _own_in_square(f, p, r, true)
	if who.is_empty():
		sim.notice(f, "Nobody of yours there to call back.")
		return false
	sim.emit({"t": GameState.Ev.FX, "fx": "retreat", "p": p, "f": f, "r": r, "n": who.size()})
	var flag := state.arsenal.rally_of(f)
	if flag.x >= 0 and CreatureAI.cheb(flag, p) <= r:
		_dismiss_meeting(f)
	var until := state.tick + Defs.RETREAT_TICKS
	for c in who:
		sim.emit({"t": GameState.Ev.EFFECT, "id": c.id, "e": "retreat", "u": until})
		var b := sim.ai.brain(c)
		b.erase("raid")
		b.erase("assigned")
		sim.ai.drop_job(c, b)
		if c.state != Defs.CState.DAZED and not sim.abilities.stunned(c):
			b["wait"] = c.id % 3
	sim.notice(f, "Strategic retreat! %d of your staff fall back to the office." % who.size(), "", "retreat", state.grid.idx(p))
	return true


## CreatureAI._decide_needs hook: a retreating creature walks to its Lair bed (or the Boss); once
## home, or when the retreat runs out, it is back to normal. True while it took care of c.
func retreat_job(c: Creature, b: Dictionary) -> bool:
	if not state.arsenal.has_effect(c.id, "retreat", state.tick):
		return false
	var g := state.grid
	var f := c.faction
	var heart := state.factions[f].heart if f >= 0 and f < state.factions.size() else CreatureAI.NO_TILE
	var home := func(q: Vector2i, i: int) -> bool:
		return g.owner[i] == f + 1 and (g.room[i] == Defs.Room.LAIR or (heart.x >= 0 and CreatureAI.cheb(q, heart) <= 2))
	if home.call(c.tile, g.idx(c.tile)):
		sim.emit({"t": GameState.Ev.EFFECT, "id": c.id, "e": "retreat", "u": 0})
		sim.emit({"t": GameState.Ev.EFFECT, "id": c.id, "e": "flee", "u": 0})
		return false
	var job := sim.ai._find(c, home)
	if job.is_empty() or (job["path"] as Array).is_empty():
		sim.emit({"t": GameState.Ev.EFFECT, "id": c.id, "e": "retreat", "u": 0})
		return false
	job["type"] = CreatureAI.Job.FLEE
	sim.ai._assign(b, job)
	sim.combat.show_flee(c, state.arsenal.effect_until(c.id, "retreat") - state.tick)
	return true


## Team Building Exercise: your creatures in the square hit harder for a while.
func _team_building(f: int, cmd: Dictionary) -> bool:
	var p := _target_tile(f, cmd)
	if p.x < 0:
		return false
	var r: int = Defs.spell_prop(Defs.Spell.TEAM_BUILDING, "radius", 3)
	var who := _own_in_square(f, p, r, false)
	if who.is_empty():
		sim.notice(f, "Team building needs a team. Nobody of yours is there.")
		return false
	var until := state.tick + int(Defs.spell_prop(Defs.Spell.TEAM_BUILDING, "boost_ticks", 200))
	sim.emit({"t": GameState.Ev.FX, "fx": "team_building", "p": p, "f": f, "r": r})
	for c in who:
		sim.emit({"t": GameState.Ev.EFFECT, "id": c.id, "e": "team", "u": until})
	return true


## Mandatory Fun: every enemy in the square is dazed.
func _mandatory_fun(f: int, cmd: Dictionary) -> bool:
	var p := _target_tile(f, cmd)
	if p.x < 0:
		return false
	var r: int = Defs.spell_prop(Defs.Spell.MANDATORY_FUN, "radius", 2)
	sim.emit({"t": GameState.Ev.FX, "fx": "mandatory_fun", "p": p, "f": f, "r": r})
	var ticks: int = Defs.spell_prop(Defs.Spell.MANDATORY_FUN, "daze_ticks", 80)
	for o in sim.combat.enemies_near(f, p, r):
		sim.combat.stun(o, ticks)
	return true
