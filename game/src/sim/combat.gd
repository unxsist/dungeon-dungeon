class_name Combat
extends RefCounted
## Host-only combat rules: melee hits, knock-downs, deaths, soul bounties, experience,
## the Heart's hit points (player-facing: the Boss) and a keeper's defeat. Keeper-vs-keeper
## fights raise "fight" notices for both sides.
##
## HP 0 means: a hero is defeated (vanishes, drops a soul bounty for the killer's keeper),
## an imp dies, staff are knocked down (Defs.CState.DOWN) and die only when hit again
## while down. Brawls between colleagues stay in CreatureAI and never kill.

var sim: Simulation
var state: GameState
## Per faction: tick of the last hit on its heart (regeneration waits a little).
var _heart_hit_at: Array[int] = []
## Per faction: the side that hit its heart last (a keeper faction or Defs.HEROES).
var _heart_hit_by: Array[int] = []
## "f:area" -> tick of the last "fight" notice for keeper f in that area (keeper vs keeper fights).
var _fight_notice_at: Dictionary = {}
## Projectiles in flight (STAFF: ranged combat): [{at, a, v, f, k, lv}], in landing order.
var _shots: Array = []


func _init(simulation: Simulation) -> void:
	sim = simulation
	state = sim.state
	for f in state.factions:
		_heart_hit_at.append(-100000)
		_heart_hit_by.append(Defs.HEROES)


func tick() -> void:
	_land_shots()
	if state.tick % Defs.TICK_RATE != 0:
		return
	for fac in state.factions:
		if fac.alive and fac.heart_hp < Defs.HEART_HP \
				and state.tick - _heart_hit_at[fac.id] >= Defs.HEART_REGEN_DELAY_TICKS:
			sim.emit({"t": GameState.Ev.HEART, "f": fac.id, "hp": mini(Defs.HEART_HP, fac.heart_hp + Defs.HEART_REGEN_PER_SEC)})


## One melee hit (ranged: a projectile landing, see shoot()).
func hit(attacker: Creature, victim: Creature, ranged := false) -> void:
	if victim.state == Defs.CState.HELD or victim.state == Defs.CState.CARRIED:
		return
	var dmg := modified_damage(attacker.kind, attacker.level, victim)
	dmg = sim.drama.hit_damage(attacker, dmg)  # DRAMA: hotheads, team players
	# COMBAT: Team Building hits harder; so does anyone flanking a busy or dazed enemy.
	var flank := flanked(attacker, victim)
	dmg = maxi(1, int(dmg * sim.spells.damage_mult(attacker) * (Defs.FLANK_MULT if flank else 1.0)))
	sim.rivals.on_fight(attacker.faction)
	sim.rivals.on_fight(victim.faction)
	sim.emit({"t": GameState.Ev.FX, "fx": "strike", "id": attacker.id, "victim": victim.id, "p": victim.tile, "dmg": dmg,
		"ranged": ranged, "flank": flank})
	_fight_notice(attacker, victim)
	if victim.state == Defs.CState.DOWN:
		_kill(victim, attacker)
		gain_xp(attacker, Defs.XP_PER_KO)
		return
	var hp := victim.hp - dmg
	gain_xp(attacker, Defs.XP_PER_HIT)
	_drain(attacker, victim, dmg)
	if hp > 0:
		sim.emit({"t": GameState.Ev.HP, "id": victim.id, "hp": hp})
		sim.ai.on_attacked(victim, attacker)
		return
	if Defs.is_hero(victim.kind):
		_defeat_hero(victim, attacker.faction, Defs.creature_title(attacker.kind))
	elif Defs.creature_prop(victim.kind, "worker"):
		_kill(victim, attacker)
	else:
		_knock_down(victim, attacker)
	gain_xp(attacker, Defs.XP_PER_KO)


## Staff of two keepers trading blows: both keepers hear about it, at most once per area every
## Defs.FIGHT_NOTICE_TICKS.
func _fight_notice(a: Creature, v: Creature) -> void:
	var n := state.factions.size()
	if a.faction < 0 or a.faction >= n or v.faction < 0 or v.faction >= n or a.faction == v.faction:
		return
	var at := state.grid.idx(v.tile)
	for pair in [[a.faction, v.faction], [v.faction, a.faction]]:
		var f: int = pair[0]
		var key := "%d:%d" % [f, pair[1]]  # QA: per rival keeper, not per area (a big fight spans many)
		if state.tick < int(_fight_notice_at.get(key, -Defs.FIGHT_NOTICE_TICKS)) + Defs.FIGHT_NOTICE_TICKS:
			continue
		_fight_notice_at[key] = state.tick
		sim.notice(f, "Your staff are fighting %s's staff!" % state.factions[pair[1]].display_name, "", "fight", at)


func _knock_down(c: Creature, by: Creature) -> void:
	sim.rules.on_creature_beaten(c, by)
	sim.rivals.on_beaten(c, by.faction)  # COMBAT: a rival who loses a fight to you has words
	if Defs.cprop(c.kind, "temp", false):
		sim.staff.crumble(c, "Knocked out")
		return
	sim.ai.knock_down(c)
	sim.emit({"t": GameState.Ev.FX, "fx": "down", "id": c.id, "p": c.tile})
	sim.notice(c.faction, "Your %s was knocked out by %s! Get it out of there before they finish the job." % [
		Defs.creature_title(c.kind), Defs.with_article(Defs.creature_title(by.kind))], "down", "", state.grid.idx(c.tile))


func _kill(c: Creature, by: Creature) -> void:
	if c.state != Defs.CState.DOWN:
		sim.rules.on_creature_beaten(c, by)
		sim.rivals.on_beaten(c, by.faction)  # COMBAT
	sim.notice(c.faction, "Your %s was killed by %s." % [Defs.creature_title(c.kind), Defs.with_article(Defs.creature_title(by.kind))],
		"", "killed", state.grid.idx(c.tile))
	sim.despawn_creature(c, "death")


## A hero at 0 HP: the keeper f whose creature, spell or trap (by_name) beat it gets the bounty.
func _defeat_hero(h: Creature, f: int, by_name: String) -> void:
	if f >= 0 and f < state.factions.size() and state.factions[f].alive:
		sim.rules.add(f, "heroes")
		var bounty := int(int(Defs.cprop(h.kind, "bounty", 0)) * Defs.level_mult(h.level, 0.25))
		var fac := state.factions[f]
		sim.set_resources(f, fac.gold, fac.souls + bounty)
		sim.emit({"t": GameState.Ev.FX, "fx": "bounty", "p": h.tile, "f": f, "amount": bounty})
		sim.notice(f, "Your %s defeated %s! +%d souls bounty." % [by_name,
			Defs.with_article(Defs.creature_title(h.kind)), bounty], "bounty", "hero_defeated", state.grid.idx(h.tile))
	# Rooms: with a free HR booth the hero goes down instead, for the imps to carry off (RoomRules).
	if not sim.room_rules.knock_out_hero(h, f):
		sim.despawn_creature(h, "defeated")
	sim.heroes.on_hero_gone()


## Damage from keeper f's spell or trap (cause: its name), with no creature behind it. Same
## outcomes as a melee hit: heroes are defeated (bounty for f), imps die, staff are knocked
## down, and anyone already down is finished off.
func harm(victim: Creature, dmg: int, f: int, cause: String) -> void:
	if not state.creatures.has(victim.id) or victim.state == Defs.CState.HELD or victim.state == Defs.CState.CARRIED or dmg <= 0:
		return
	dmg = maxi(1, int(dmg * float(Defs.cprop(victim.kind, "armor", 1.0))))
	var at := state.grid.idx(victim.tile)
	sim.emit({"t": GameState.Ev.FX, "fx": "strike", "id": -1, "victim": victim.id, "p": victim.tile, "dmg": dmg})
	if victim.state == Defs.CState.DOWN:
		if Defs.is_hero(victim.kind):
			# Rooms: a hero lying knocked out (RoomRules.knock_out_hero) is simply defeated.
			sim.despawn_creature(victim, "defeated")
			sim.heroes.on_hero_gone()
			return
		sim.notice(victim.faction, "Your %s was finished off by %s." % [Defs.creature_title(victim.kind), Defs.with_article(cause)], "", "killed", at)
		sim.despawn_creature(victim, "death")
		return
	var hp := victim.hp - dmg
	if hp > 0:
		sim.emit({"t": GameState.Ev.HP, "id": victim.id, "hp": hp})
		return
	if Defs.is_hero(victim.kind):
		_defeat_hero(victim, f, cause)
	elif Defs.creature_prop(victim.kind, "worker"):
		sim.notice(victim.faction, "Your %s was killed by %s." % [Defs.creature_title(victim.kind), Defs.with_article(cause)], "", "killed", at)
		sim.despawn_creature(victim, "death")
	elif Defs.cprop(victim.kind, "temp", false):
		sim.staff.crumble(victim, "Knocked out")
	else:
		sim.ai.knock_down(victim)
		sim.emit({"t": GameState.Ev.FX, "fx": "down", "id": victim.id, "p": victim.tile})
		sim.notice(victim.faction, "Your %s was knocked out by %s!" % [Defs.creature_title(victim.kind), Defs.with_article(cause)], "down", "", at)


## Experience: levels raise max HP (the creature heals the difference), attack and speed.
func gain_xp(c: Creature, amount: int) -> void:
	if Defs.is_hero(c.kind) or c.level >= Defs.MAX_LEVEL or amount <= 0 or not state.creatures.has(c.id):
		return
	var xp := c.xp + amount
	var lv := c.level
	while lv < Defs.MAX_LEVEL and xp >= Defs.xp_to_next(lv):
		xp -= Defs.xp_to_next(lv)
		lv += 1
	if sim.mutators and lv > sim.mutators.level_cap():  # REPLAY: Glass Ceiling
		lv = maxi(c.level, sim.mutators.level_cap())
		xp = 0
	if lv >= Defs.MAX_LEVEL:
		xp = 0
	var old := c.level
	sim.emit({"t": GameState.Ev.XP, "id": c.id, "xp": xp, "lv": lv})
	if lv == old:
		return
	if c.hp > 0:
		sim.emit({"t": GameState.Ev.HP, "id": c.id, "hp": c.hp + Defs.max_hp(c.kind, lv) - Defs.max_hp(c.kind, old)})
	sim.emit({"t": GameState.Ev.FX, "fx": "level_up", "id": c.id, "p": c.tile, "lv": lv})
	sim.drama.on_level_up(c, lv)  # DRAMA: the level memo, as a promotion


## A hero, or an enemy keeper's creature, hits a keeper's Heart (the Boss). The first hit after a
## quiet spell (Defs.BOSS_SLEEP_TICKS) wakes him up.
func hit_heart(attacker: Creature, f: int) -> void:
	var fac := state.factions[f]
	if not fac.alive or attacker.faction == f:
		return
	var dmg := Defs.attack_damage(attacker.kind, attacker.level)
	var hp := maxi(0, fac.heart_hp - dmg)
	var woke := state.tick - _heart_hit_at[f] >= Defs.BOSS_SLEEP_TICKS
	# COMBAT: the keeper's fighters nearby come running to defend the Boss.
	if woke or state.tick - _heart_hit_at[f] >= Defs.TICK_RATE * 2:
		_defend_boss(f, attacker)
	_heart_hit_at[f] = state.tick
	_heart_hit_by[f] = attacker.faction
	gain_xp(attacker, 1)
	sim.emit({"t": GameState.Ev.HEART, "f": f, "hp": hp})
	sim.emit({"t": GameState.Ev.FX, "fx": "heart_hit", "id": attacker.id, "p": fac.heart, "f": f, "dmg": dmg})
	var at := state.grid.idx(fac.heart)
	if woke:
		sim.emit({"t": GameState.Ev.FX, "fx": "boss_wake", "p": fac.heart, "f": f, "by": attacker.faction})
		sim.notice(f, "The Boss woke up: someone is hitting him! Defend the Boss!", "boss_awake", "boss_awake", at)
		# The usual "under attack" line can wait.
		sim.hold_notice(f, "heart")
		return
	sim.notice(f, "The Boss is under attack! (%d%%)" % (100 * hp / Defs.HEART_HP), "heart", "", at)
	if hp <= 0:
		defeat_keeper(f, _heart_hit_by[f])


## The Heart fell: the branch closes. Staff and imps walk out, the keeper is out of the game.
## by: the keeper whose creatures did it, or Defs.HEROES.
func defeat_keeper(f: int, by: int = Defs.HEROES) -> void:
	var fac := state.factions[f]
	if not fac.alive:
		return
	var ids := state.creatures.keys()
	ids.sort()
	for id in ids:
		var c: Creature = state.creatures[id]
		if c.faction == f:
			sim.despawn_creature(c, "quit" if int(Defs.cprop(c.kind, "wage", 0)) > 0 else "death")
	sim.emit({"t": GameState.Ev.DEFEAT, "f": f, "by": by, "at": state.tick})
	sim.emit({"t": GameState.Ev.FX, "fx": "keeper_defeated", "p": fac.heart, "f": f, "by": by})
	var who := "the Heavenly Compliance Department"
	if by >= 0 and by < state.factions.size():
		who = state.factions[by].display_name
	var at := state.grid.idx(fac.heart)
	sim.notice(f, "DEFEAT! The Boss fell and %s has been shut down by %s." % [fac.display_name, who], "", "defeat", at)
	for o in state.factions:
		if o.alive:
			sim.notice(o.id, "%s's Boss fell: the branch has been shut down by %s." % [fac.display_name, who], "", "keeper_defeated", at)
	sim.rivals.on_keeper_defeated(f, by)  # COMBAT: rivals' last words, or their gloating
	sim.rules.on_keeper_defeated(f)


# --- STAFF part: ranged combat ----------------------------------------------------------
# A ranged attacker's shot flies for a few ticks (FX "shot" with the projectile kind and the
# flight time) and lands as a normal hit if the victim is still there to be hit. Armor reduces
# damage taken, holy hits hurt holy_weak creatures (Legal Counsel) more, and "drain" heals the
# attacker by a share of the damage dealt (FX "drain").

## Fire a projectile at victim.
func shoot(attacker: Creature, victim: Creature) -> void:
	var d := (victim.tile - attacker.tile)
	var flight := clampi(roundi(sqrt(float(d.x * d.x + d.y * d.y)) * 1.6), 2, 12)
	sim.emit({"t": GameState.Ev.FX, "fx": "shot", "id": attacker.id, "victim": victim.id, "p": victim.tile,
		"from": attacker.tile, "kind": String(Defs.cprop(attacker.kind, "projectile", "letter")), "ticks": flight})
	_shots.append({"at": state.tick + flight, "a": attacker.id, "v": victim.id, "f": attacker.faction,
		"k": attacker.kind, "lv": attacker.level})


func _land_shots() -> void:
	while not _shots.is_empty() and int(_shots[0]["at"]) <= state.tick:
		var s: Dictionary = _shots.pop_front()
		var victim := state.get_creature(int(s["v"]))
		if not victim or victim.state == Defs.CState.DOWN or victim.faction == int(s["f"]):
			continue
		var attacker := state.get_creature(int(s["a"]))
		if attacker:
			hit(attacker, victim, true)
		else:
			harm(victim, modified_damage(int(s["k"]), int(s["lv"]), victim), int(s["f"]), Defs.creature_title(int(s["k"])))


## Damage of a hit by a creature of this kind and level on victim (armor, holy weakness).
func modified_damage(kind: int, level: int, victim: Creature) -> int:
	var dmg := float(Defs.attack_damage(kind, level))
	if Defs.cprop(kind, "holy", false):
		dmg = holy_damage(victim.kind, int(dmg))
	dmg *= float(Defs.cprop(victim.kind, "armor", 1.0))
	return maxi(1, int(dmg))


static func holy_damage(kind: int, dmg: int) -> int:
	return int(dmg * float(Defs.cprop(kind, "holy_weak", 1.0)))


func _drain(attacker: Creature, victim: Creature, dmg: int) -> void:
	var share := float(Defs.cprop(attacker.kind, "drain", 0.0))
	if share <= 0.0 or not state.creatures.has(attacker.id) or attacker.hp <= 0:
		return
	var mx := Defs.max_hp(attacker.kind, attacker.level)
	var hp := mini(mx, attacker.hp + maxi(1, int(dmg * share)))
	if hp > attacker.hp:
		sim.emit({"t": GameState.Ev.HP, "id": attacker.id, "hp": hp})
	sim.emit({"t": GameState.Ev.FX, "fx": "drain", "id": attacker.id, "victim": victim.id, "p": attacker.tile})


# --- COMBAT: flanking, drop tactics, telegraphs, fleeing, targeting, defending the Boss ---------

## Flanking: the victim is busy fighting someone else, or dazed, or the attacker was just dropped
## into the fight (effect "flank").
func flanked(attacker: Creature, victim: Creature) -> bool:
	var a := state.arsenal
	if a.has_effect(attacker.id, "flank", state.tick) or sim.abilities.stunned(victim):
		return true
	return victim.state == Defs.CState.FIGHT and victim.target != attacker.tile \
		and CreatureAI.cheb(victim.target, attacker.tile) > 0


## Heavy hitters (Defs.weight 2) wind up before a blow: FX "windup" Defs.WINDUP_TICKS before it lands.
## Call after counting up b["work"] towards every (the hit lands when it reaches every).
func windup(c: Creature, b: Dictionary, every: int, at: Vector2i) -> void:
	if Defs.weight(c.kind) >= 2 and int(b["work"]) == every - Defs.WINDUP_TICKS:
		sim.emit({"t": GameState.Ev.FX, "fx": "windup", "id": c.id, "p": at, "ticks": Defs.WINDUP_TICKS})


## Daze o for ticks (effect "stun"): it drops what it was doing and sees stars. by: the keeper
## (or Defs.HEROES) whose doing it is.
func stun(o: Creature, ticks: int) -> void:
	if not state.creatures.has(o.id) or o.state == Defs.CState.HELD or o.state == Defs.CState.DOWN \
			or o.state == Defs.CState.CARRIED:
		return
	var until := state.tick + ticks
	if state.arsenal.effect_until(o.id, "stun") >= until:
		return
	sim.emit({"t": GameState.Ev.EFFECT, "id": o.id, "e": "stun", "u": until})
	var b := sim.ai.brain(o)
	if Defs.is_hero(o.kind):
		b["foe"] = -1
		b["work"] = 0
	elif o.faction != Defs.NEUTRAL:
		sim.ai.drop_job(o, b)
	if not o.is_moving(state.tick):
		sim.ai._set_state(o, Defs.CState.DAZED)


## Enemies of c's keeper standing within r of p (not held, carried or down; no sleeping neutrals),
## by id.
func enemies_near(f: int, p: Vector2i, r: int) -> Array[Creature]:
	var out: Array[Creature] = []
	for o: Creature in state.creatures.values():
		if o.faction == f or o.state == Defs.CState.HELD or o.state == Defs.CState.DOWN or o.state == Defs.CState.CARRIED \
				or CreatureAI.cheb(o.tile, p) > r:
			continue
		if o.faction == Defs.NEUTRAL and (o.state == Defs.CState.SLEEP or not sim.explore.is_combatant(o)):
			continue
		out.append(o)
	out.sort_custom(func(x: Creature, y: Creature) -> bool: return x.id < y.id)
	return out


## Raids.on_dropped: a fighter dropped right next to enemies lands on them ("Surprise reorg!"): they
## take its weight's splash and are dazed, and its own hits flank for a while. True if it did.
func drop_splash(c: Creature) -> bool:
	var foes := enemies_near(c.faction, c.tile, Defs.DROP_SPLASH_RADIUS)
	if foes.is_empty():
		return false
	var w := Defs.weight(c.kind)
	sim.emit({"t": GameState.Ev.FX, "fx": "drop_splash", "id": c.id, "p": c.tile, "f": c.faction, "n": foes.size(), "w": w})
	sim.emit({"t": GameState.Ev.EFFECT, "id": c.id, "e": "flank", "u": state.tick + Defs.DROP_FLANK_TICKS})
	for o in foes:
		stun(o, int(Defs.DROP_STUN_TICKS[w]))
		harm(o, int(Defs.DROP_DAMAGE[w]), c.faction, "a surprise reorg")
	sim.rivals.on_fight(c.faction)
	return true


## A creature runs for it (fleeing, retreating, a raider heading home): the view shows it (effect
## "flee"). Refreshed only when it is about to lapse, to keep the events down.
func show_flee(c: Creature, ticks: int = Defs.FLEE_SHOW_TICKS) -> void:
	if state.arsenal.effect_until(c.id, "flee") - state.tick < ticks / 2:
		sim.emit({"t": GameState.Ev.EFFECT, "id": c.id, "e": "flee", "u": state.tick + ticks})


## CreatureAI._work_combat: the enemy c should be fighting now, given its current foe cur (may be
## null). Fighters gang up on the weak and protect their Boss (Defs TARGET_*): a nearby enemy scores
## its distance + TARGET_HP_WEIGHT x its HP share, minus TARGET_GANG when it is already fighting
## one of c's colleagues and TARGET_BOSS when it is close to c's Boss. Cowards stick to the
## nearest. Returns cur unless another one scores TARGET_SWITCH better.
func better_target(c: Creature, b: Dictionary, cur: Creature) -> Creature:
	var radius := maxi(Defs.ENGAGE_RADIUS, int(Defs.cprop(c.kind, "range", 0)))
	if CreatureAI.is_coward(c.kind):
		var near := sim.ai.nearest_enemy(c, radius, b)
		return near if near and (not cur or CreatureAI.cheb(c.tile, near.tile) < CreatureAI.cheb(c.tile, cur.tile)) else cur
	var boss := Vector2i(-1, -1)
	if c.faction >= 0 and c.faction < state.factions.size():
		boss = state.factions[c.faction].heart
	var ignore: Dictionary = b.get("ignore", {})
	var best: Creature = null
	var best_s := INF
	var cur_s := INF
	var groups: Dictionary = sim.ai._combatants
	for fk: int in groups:
		if fk == c.faction:
			continue
		for o: Creature in groups[fk]:
			var d := CreatureAI.cheb(c.tile, o.tile)
			if d > radius or o.state == Defs.CState.DOWN or o.state == Defs.CState.HELD or not state.creatures.has(o.id) \
					or int(ignore.get(o.id, -1)) >= state.tick:
				continue
			var sc := target_score(c, o, d, boss)
			if o == cur:
				cur_s = sc
			if sc < best_s:
				best_s = sc
				best = o
	if not best or best == cur or best_s > cur_s - Defs.TARGET_SWITCH:
		return cur
	return best


func target_score(c: Creature, o: Creature, d: int, boss: Vector2i) -> float:
	var sc := float(d) + Defs.TARGET_HP_WEIGHT * clampf(float(o.hp) / float(Defs.max_hp(o.kind, o.level)), 0.0, 1.0)
	if o.state == Defs.CState.FIGHT and o.target != c.tile:
		sc -= Defs.TARGET_GANG
	if boss.x >= 0 and CreatureAI.cheb(o.tile, boss) <= Defs.BOSS_GUARD_RADIUS:
		sc -= Defs.TARGET_BOSS
	return sc


## The Boss is being hit: keeper f's fighters within Defs.BOSS_CALL_RADIUS that aren't already
## fighting (or held, down, asleep, hurt, quitting) go for the attacker.
func _defend_boss(f: int, attacker: Creature) -> void:
	# (Easy AI keepers don't: their Bosses stay beatable.)
	var kai: KeeperAI = sim.keepers.get(f)
	if kai and kai.level == KeeperAI.Level.EASY:
		return
	var heart := state.factions[f].heart
	var ids := state.creatures.keys()
	ids.sort()
	for id: int in ids:
		var o: Creature = state.creatures[id]
		if o.faction != f or not Raids.is_fighter(o.kind) or o.state == Defs.CState.HELD or o.state == Defs.CState.DOWN \
				or o.state == Defs.CState.CARRIED or o.state == Defs.CState.SLEEP or CreatureAI.cheb(o.tile, heart) > Defs.BOSS_CALL_RADIUS \
				or sim.abilities.stunned(o) or state.arsenal.has_effect(o.id, "retreat", state.tick) \
				or o.hp < Defs.max_hp(o.kind, o.level) * Raids.RETREAT_HP:
			continue
		var ob := sim.ai.brain(o)
		var jt: int = ob["job"].get("type", -1)
		if jt == CreatureAI.Job.COMBAT or jt == CreatureAI.Job.FLEE or ob["quit"]:
			continue
		sim.ai.engage(o, ob, attacker)
