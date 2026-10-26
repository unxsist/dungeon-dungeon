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
## Per faction: the side that hit its heart last (a keeper faction or Defs.HEROES).
var _heart_hit_by: Array[int] = []


func _init(simulation: Simulation) -> void:
	sim = simulation
	state = sim.state
	for f in state.factions:
		_heart_hit_at.append(-100000)
		_heart_hit_by.append(Defs.HEROES)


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
	sim.rules.on_creature_beaten(c, by)
	sim.ai.knock_down(c)
	sim.emit({"t": GameState.Ev.FX, "fx": "down", "id": c.id, "p": c.tile})
	sim.notice(c.faction, "Your %s was knocked out by %s! Get it out of there before they finish the job." % [
		Defs.creature_title(c.kind), Defs.with_article(Defs.creature_title(by.kind))], "down")


func _kill(c: Creature, by: Creature) -> void:
	if c.state != Defs.CState.DOWN:
		sim.rules.on_creature_beaten(c, by)
	sim.notice(c.faction, "Your %s was killed by %s." % [Defs.creature_title(c.kind), Defs.with_article(Defs.creature_title(by.kind))], "", "killed")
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
			Defs.with_article(Defs.creature_title(h.kind)), bounty], "bounty", "hero_defeated")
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
		sim.notice(victim.faction, "Your %s was finished off by %s." % [Defs.creature_title(victim.kind), Defs.with_article(cause)], "", "killed")
		sim.despawn_creature(victim, "death")
		return
	var hp := victim.hp - dmg
	if hp > 0:
		sim.emit({"t": GameState.Ev.HP, "id": victim.id, "hp": hp})
		return
	if Defs.is_hero(victim.kind):
		_defeat_hero(victim, f, cause)
	elif Defs.creature_prop(victim.kind, "worker"):
		sim.notice(victim.faction, "Your %s was killed by %s." % [Defs.creature_title(victim.kind), Defs.with_article(cause)], "", "killed")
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


## A hero, or an enemy keeper's creature, hits a keeper's Heart.
func hit_heart(attacker: Creature, f: int) -> void:
	var fac := state.factions[f]
	if not fac.alive or attacker.faction == f:
		return
	var dmg := Defs.attack_damage(attacker.kind, attacker.level)
	var hp := maxi(0, fac.heart_hp - dmg)
	_heart_hit_at[f] = state.tick
	_heart_hit_by[f] = attacker.faction
	gain_xp(attacker, 1)
	sim.emit({"t": GameState.Ev.HEART, "f": f, "hp": hp})
	sim.emit({"t": GameState.Ev.FX, "fx": "heart_hit", "id": attacker.id, "p": fac.heart, "f": f, "dmg": dmg})
	sim.notice(f, "Your Heart is under attack! (%d%%)" % (100 * hp / Defs.HEART_HP), "heart", "", state.grid.idx(fac.heart))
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
	sim.notice(f, "DEFEAT! %s has been shut down by %s." % [fac.display_name, who], "", "defeat")
	for o in state.factions:
		if o.alive:
			sim.notice(o.id, "%s has been shut down by %s." % [fac.display_name, who], "", "keeper_defeated")
	sim.rules.on_keeper_defeated(f)
