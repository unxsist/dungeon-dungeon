class_name Combat
extends RefCounted
## Host-only combat rules: melee hits, knock-downs, deaths, soul bounties, experience,
## the Heart's hit points and a keeper's defeat.
##
## HP 0 means: a hero is defeated (vanishes, drops a soul bounty for the killer's keeper),
## an imp dies, staff are knocked down (Defs.CState.DOWN) and die only when hit again
## while down. Brawls between colleagues stay in CreatureAI and never kill.

var sim: Simulation
var state: GameState
## Per faction: tick of the last hit on its heart (regeneration waits a little).
var _heart_hit_at: Array[int] = []


func _init(simulation: Simulation) -> void:
	sim = simulation
	state = sim.state
	for f in state.factions:
		_heart_hit_at.append(-100000)


func tick() -> void:
	if state.tick % Defs.TICK_RATE != 0:
		return
	for fac in state.factions:
		if fac.alive and fac.heart_hp < Defs.HEART_HP \
				and state.tick - _heart_hit_at[fac.id] >= Defs.HEART_REGEN_DELAY_TICKS:
			sim.emit({"t": GameState.Ev.HEART, "f": fac.id, "hp": mini(Defs.HEART_HP, fac.heart_hp + Defs.HEART_REGEN_PER_SEC)})


## One melee hit.
func hit(attacker: Creature, victim: Creature) -> void:
	var dmg := Defs.attack_damage(attacker.kind, attacker.level)
	sim.emit({"t": GameState.Ev.FX, "fx": "strike", "id": attacker.id, "victim": victim.id, "p": victim.tile, "dmg": dmg})
	if victim.state == Defs.CState.DOWN:
		_kill(victim, attacker)
		gain_xp(attacker, Defs.XP_PER_KO)
		return
	var hp := victim.hp - dmg
	gain_xp(attacker, Defs.XP_PER_HIT)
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


func _knock_down(c: Creature, by: Creature) -> void:
	sim.ai.knock_down(c)
	sim.emit({"t": GameState.Ev.FX, "fx": "down", "id": c.id, "p": c.tile})
	sim.notice(c.faction, "Your %s was knocked out by %s! Get it out of there before they finish the job." % [
		Defs.creature_title(c.kind), Defs.with_article(Defs.creature_title(by.kind))], "down")


func _kill(c: Creature, by: Creature) -> void:
	sim.notice(c.faction, "Your %s was killed by %s." % [Defs.creature_title(c.kind), Defs.with_article(Defs.creature_title(by.kind))])
	sim.despawn_creature(c, "death")


## A hero at 0 HP: the keeper f whose creature, spell or trap (by_name) beat it gets the bounty.
func _defeat_hero(h: Creature, f: int, by_name: String) -> void:
	if f >= 0 and f < state.factions.size() and state.factions[f].alive:
		var bounty := int(int(Defs.cprop(h.kind, "bounty", 0)) * Defs.level_mult(h.level, 0.25))
		var fac := state.factions[f]
		sim.set_resources(f, fac.gold, fac.souls + bounty)
		sim.emit({"t": GameState.Ev.FX, "fx": "bounty", "p": h.tile, "f": f, "amount": bounty})
		sim.notice(f, "Your %s defeated %s! +%d souls bounty." % [by_name,
			Defs.with_article(Defs.creature_title(h.kind)), bounty], "bounty")
	sim.despawn_creature(h, "defeated")
	sim.heroes.on_hero_gone()


## Damage from keeper f's spell or trap (cause: its name), with no creature behind it. Same
## outcomes as a melee hit: heroes are defeated (bounty for f), imps die, staff are knocked
## down, and anyone already down is finished off.
func harm(victim: Creature, dmg: int, f: int, cause: String) -> void:
	if not state.creatures.has(victim.id) or victim.state == Defs.CState.HELD or dmg <= 0:
		return
	sim.emit({"t": GameState.Ev.FX, "fx": "strike", "id": -1, "victim": victim.id, "p": victim.tile, "dmg": dmg})
	if victim.state == Defs.CState.DOWN:
		sim.notice(victim.faction, "Your %s was finished off by %s." % [Defs.creature_title(victim.kind), Defs.with_article(cause)])
		sim.despawn_creature(victim, "death")
		return
	var hp := victim.hp - dmg
	if hp > 0:
		sim.emit({"t": GameState.Ev.HP, "id": victim.id, "hp": hp})
		return
	if Defs.is_hero(victim.kind):
		_defeat_hero(victim, f, cause)
	elif Defs.creature_prop(victim.kind, "worker"):
		sim.notice(victim.faction, "Your %s was killed by %s." % [Defs.creature_title(victim.kind), Defs.with_article(cause)])
		sim.despawn_creature(victim, "death")
	else:
		sim.ai.knock_down(victim)
		sim.emit({"t": GameState.Ev.FX, "fx": "down", "id": victim.id, "p": victim.tile})
		sim.notice(victim.faction, "Your %s was knocked out by %s!" % [Defs.creature_title(victim.kind), Defs.with_article(cause)], "down")


## Experience: levels raise max HP (the creature heals the difference), attack and speed.
func gain_xp(c: Creature, amount: int) -> void:
	if Defs.is_hero(c.kind) or c.level >= Defs.MAX_LEVEL or amount <= 0 or not state.creatures.has(c.id):
		return
	var xp := c.xp + amount
	var lv := c.level
	while lv < Defs.MAX_LEVEL and xp >= Defs.xp_to_next(lv):
		xp -= Defs.xp_to_next(lv)
		lv += 1
	if lv >= Defs.MAX_LEVEL:
		xp = 0
	var old := c.level
	sim.emit({"t": GameState.Ev.XP, "id": c.id, "xp": xp, "lv": lv})
	if lv == old:
		return
	if c.hp > 0:
		sim.emit({"t": GameState.Ev.HP, "id": c.id, "hp": c.hp + Defs.max_hp(c.kind, lv) - Defs.max_hp(c.kind, old)})
	sim.emit({"t": GameState.Ev.FX, "fx": "level_up", "id": c.id, "p": c.tile, "lv": lv})
	sim.notice(c.faction, "Your %s reached level %d!" % [Defs.creature_title(c.kind), lv])


## A hero hits a keeper's Heart.
func hit_heart(hero: Creature, f: int) -> void:
	var fac := state.factions[f]
	if not fac.alive:
		return
	var dmg := Defs.attack_damage(hero.kind, hero.level)
	var hp := maxi(0, fac.heart_hp - dmg)
	_heart_hit_at[f] = state.tick
	sim.emit({"t": GameState.Ev.HEART, "f": f, "hp": hp})
	sim.emit({"t": GameState.Ev.FX, "fx": "heart_hit", "id": hero.id, "p": fac.heart, "f": f, "dmg": dmg})
	sim.notice(f, "Your Heart is under attack! (%d%%)" % (100 * hp / Defs.HEART_HP), "heart")
	if hp <= 0:
		defeat_keeper(f)


## The Heart fell: the branch closes. Staff and imps walk out, the keeper is out of the game.
func defeat_keeper(f: int) -> void:
	var fac := state.factions[f]
	var ids := state.creatures.keys()
	ids.sort()
	for id in ids:
		var c: Creature = state.creatures[id]
		if c.faction == f:
			sim.despawn_creature(c, "quit" if int(Defs.cprop(c.kind, "wage", 0)) > 0 else "death")
	sim.emit({"t": GameState.Ev.DEFEAT, "f": f})
	sim.emit({"t": GameState.Ev.FX, "fx": "keeper_defeated", "p": fac.heart, "f": f})
	# TODO(ui): show a proper defeat / victory screen from these notices and FX.
	sim.notice(f, "DEFEAT! The Heavenly Compliance Department has shut down %s." % fac.display_name)
	var alive: Array[int] = []
	for o in state.factions:
		if o.alive:
			alive.append(o.id)
			sim.notice(o.id, "%s has been shut down by Heavenly Compliance." % fac.display_name)
	var contenders := sim.heroes.targets.filter(func(t: int) -> bool: return state.factions[t].alive)
	if sim.heroes.targets.size() > 1 and contenders.size() == 1:
		var w: int = contenders[0]
		sim.emit({"t": GameState.Ev.FX, "fx": "victory", "p": state.factions[w].heart, "f": w})
		sim.notice(w, "VICTORY! Yours is the last branch standing.")
