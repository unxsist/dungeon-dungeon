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
	sim.emit({"t": GameState.Ev.FX, "fx": "strike", "id": attacker.id, "victim": victim.id, "p": victim.tile, "dmg": dmg,
		"ranged": ranged})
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
	var area := v.tile / Defs.FIGHT_AREA_TILES
	var at := state.grid.idx(v.tile)
	for pair in [[a.faction, v.faction], [v.faction, a.faction]]:
		var f: int = pair[0]
		var key := "%d:%d,%d" % [f, area.x, area.y]
		if state.tick < int(_fight_notice_at.get(key, -Defs.FIGHT_NOTICE_TICKS)) + Defs.FIGHT_NOTICE_TICKS:
			continue
		_fight_notice_at[key] = state.tick
		sim.notice(f, "Your staff are fighting %s's staff!" % state.factions[pair[1]].display_name, "", "fight", at)


func _knock_down(c: Creature, by: Creature) -> void:
	sim.rules.on_creature_beaten(c, by)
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
