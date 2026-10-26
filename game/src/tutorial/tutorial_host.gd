class_name TutorialHost
extends RefCounted
## Host side of Orientation Day (single player): sets the map up and lends a hand when a step
## needs the world to cooperate. Like DevScenarios it only changes state through sim.emit and
## commands, so the client mirror (and the guide reading it) stays in sync.
##
## Setup: the rival keeper is idle (no KeeperAI) with a small ready-made base and two guard
## hounds, hero waves are off. Step hooks (enter(id)): research grants for the spells, staff from
## the temp agency when you have none, a small audit through a freshly dug tunnel, a knock-out to
## rescue, and for the takeover a tunnel to the rival, the meeting flag, a weakened rival Boss and,
## if staff at the flag just stand around, a nudge that sends them at the rival's Boss.

## Seconds from the audit step starting to the auditors arriving (the warning comes 15 s before).
const AUDIT_DELAY := 45
## A scripted knock-out stays down this long (seconds) before getting up by itself.
const RESCUE_DOWN := 45
## The rival's Boss starts the takeover at this share of his hit points.
const RIVAL_BOSS_HP := 0.35
## Staff standing at a flag on the rival's ground this long (seconds) without the rival's Boss
## taking damage are sent at him.
const RAID_NUDGE := 8

var sim: Simulation
var state: GameState
var f := 0
var rival := 1
var step := ""
## The audit: tick the auditors are due (-1: not scheduled), and whether it went out.
var _audit_at := -1
var _gather_since := -1
var _rival_hp := 0


func _init(simulation: Simulation, faction: int) -> void:
	sim = simulation
	state = sim.state
	f = faction
	rival = Tutorial.rival(state, f)


## The match opens: an idle rival with a base, no hero waves.
func setup() -> void:
	if rival < 0:
		return
	sim.set_keeper_ai(rival, -1)
	if state.next_wave >= 0:
		sim.emit({"t": GameState.Ev.WAVE, "n": state.wave, "next": -1})
	sim.heroes.targets.clear()
	sim.heroes.targets.append(f)
	_rival_base()


## A small furnished base for the rival, facing you, with two guard hounds and a goblin.
func _rival_base() -> void:
	var g := state.grid
	var h := state.factions[rival].heart
	var dir := Tutorial.toward_centre(g, h)
	var o := func(dx: int, dy: int) -> Vector2i: return h + Vector2i(dx * dir.x, dy * dir.y)
	_claim_block(rival, o.call(3, -2), o.call(8, 8))
	_claim_block(rival, o.call(-2, 3), o.call(2, 8))
	for r in [[Defs.Room.TREASURY, Vector2i(3, -2), Vector2i(5, 0)], [Defs.Room.LAIR, Vector2i(6, -2), Vector2i(8, 1)],
			[Defs.Room.BREAK_ROOM, Vector2i(-2, 4), Vector2i(1, 6)]]:
		_build(rival, r[0], o.call(r[1].x, r[1].y), o.call(r[2].x, r[2].y))
	for entry in [[Defs.Creature.HELLHOUND, Vector2i(4, 4)], [Defs.Creature.HELLHOUND, Vector2i(5, 5)], [Defs.Creature.GOBLIN, Vector2i(4, -1)]]:
		var c := sim.spawn_creature(entry[0], rival, o.call(entry[1].x, entry[1].y))
		var b := sim.ai.brain(c)
		b["energy"] = 100.0
		b["food"] = 100.0


## Claimed floor over a rectangle (keeps hearts, portals and rooms).
func _claim_block(owner: int, a: Vector2i, b: Vector2i) -> void:
	var g := state.grid
	var level := g.get_elev(state.factions[owner].heart)
	for y in range(mini(a.y, b.y), maxi(a.y, b.y) + 1):
		for x in range(mini(a.x, b.x), maxi(a.x, b.x) + 1):
			var p := Vector2i(x, y)
			if not g.in_bounds(p) or p.x < 2 or p.y < 2 or p.x >= g.width - 2 or p.y >= g.height - 2:
				continue
			var k := g.get_kind(p)
			if k == Defs.Tile.HEART or g.get_room(p) != Defs.Room.NONE or k == Defs.Tile.GATE:
				continue
			sim.emit({"t": GameState.Ev.TILE, "p": p, "k": Defs.Tile.PORTAL if k == Defs.Tile.PORTAL else Defs.Tile.FLOOR,
				"o": owner, "h": 0, "e": level})


## A room built for free (rooms on claimed empty floor only, like Cmd.BUILD_ROOM).
func _build(owner: int, room: int, a: Vector2i, b: Vector2i) -> void:
	var g := state.grid
	for y in range(mini(a.y, b.y), maxi(a.y, b.y) + 1):
		for x in range(mini(a.x, b.x), maxi(a.x, b.x) + 1):
			var p := Vector2i(x, y)
			if g.in_bounds(p) and g.get_kind(p) == Defs.Tile.FLOOR and g.is_owned_by(p, owner) and g.get_room(p) == Defs.Room.NONE:
				sim.emit({"t": GameState.Ev.ROOM, "p": p, "r": room, "v": Defs.SNACKS_PER_TILE if room == Defs.Room.BREAK_ROOM else 0})


## A step starts. skipped: the player had already done it (no help needed then).
func enter(id: String, skipped := false) -> void:
	step = id
	if skipped:
		return
	match id:
		"spell":
			ensure_staff(1)
			_unlock(Defs.Spell.OVERTIME)
			_souls(int(Defs.spell_prop(Defs.Spell.OVERTIME, "souls")) + 20)
		"hand":
			ensure_staff(1)
		"workshop":
			ensure_staff(1)
		"audit":
			ensure_staff(2)
			_schedule_audit()
		"rescue":
			_knock_out()
		"takeover":
			ensure_staff(3)
			_takeover()


## The fast way to a step (dev flag --tutorial-step=N): a base with what the earlier steps built.
func fast_forward(to: int) -> void:
	var g := state.grid
	var h := state.factions[f].heart
	var dir := Tutorial.toward_centre(g, h)
	var o := func(dx: int, dy: int) -> Vector2i: return h + Vector2i(dx * dir.x, dy * dir.y)
	if to > Tutorial.step_index("dig"):
		# The seam dug out, the way to the portal open, room for everything.
		_claim_block(f, o.call(3, -2), o.call(10, 10))
		_claim_block(f, o.call(-2, 3), o.call(2, 8))
		var fac := state.factions[f]
		sim.set_resources(f, fac.gold + Tutorial.HAUL_GOLD, fac.souls + 200)
	var plan := [["treasury", Defs.Room.TREASURY, Vector2i(3, -2), Vector2i(5, 0)],
		["rooms", Defs.Room.LAIR, Vector2i(3, 2), Vector2i(5, 4)],
		["rooms", Defs.Room.BREAK_ROOM, Vector2i(6, -2), Vector2i(8, 0)],
		["library", Defs.Room.LIBRARY, Vector2i(-2, 3), Vector2i(1, 5)],
		["workshop", Defs.Room.WORKSHOP, Vector2i(6, 2), Vector2i(7, 4)]]
	for r in plan:
		if to > Tutorial.step_index(r[0]):
			_build(f, r[1], o.call(r[2].x, r[2].y), o.call(r[3].x, r[3].y))
	if to > Tutorial.step_index("portal"):
		ensure_staff(1)
	if to > Tutorial.step_index("spell"):
		_unlock(Defs.Spell.OVERTIME)
	if to > Tutorial.step_index("workshop"):
		sim.traps.place(f, Defs.Trap.RED_TAPE, o.call(4, 6), Defs.TrapState.ARMED)
	if to > Tutorial.step_index("audit"):
		ensure_staff(2)
		sim.emit({"t": GameState.Ev.WAVE, "n": 1, "next": -1})


func on_ticked(_tick: int) -> void:
	tick()


## Every tick: one audit only, crafting points for blueprints, the takeover nudge.
func tick() -> void:
	if _audit_at >= 0 and state.wave >= 1 and state.next_wave >= 0:
		# One audit only: HeroAI scheduled the next one.
		sim.emit({"t": GameState.Ev.WAVE, "n": state.wave, "next": -1})
	if Tutorial.step_index(step) >= Tutorial.step_index("workshop") and state.tick % Defs.TICK_RATE == 0:
		_fund_traps()
	if step == "takeover":
		_nudge_raid()


## The temp agency: hellhounds at the portal (or by the Boss) until you have n fighters.
func ensure_staff(n: int) -> void:
	var have := 0
	for c: Creature in state.creatures.values():
		if c.faction == f and Tutorial.is_fighter(c):
			have += 1
	if have >= n:
		return
	var at := Tutorial.portal(state, f)
	if not state.grid.is_owned_by(at, f):
		at = state.factions[f].heart + Vector2i(0, 2)
	for i in n - have:
		var c := sim.spawn_creature(Defs.Creature.HELLHOUND, f, at)
		var b := sim.ai.brain(c)
		b["energy"] = 100.0
		b["food"] = 100.0
		sim.emit({"t": GameState.Ev.FX, "fx": "portal_spawn", "id": c.id, "p": at})
	sim.notice(f, "The temp agency sent %s." % ("a hellhound" if n - have == 1 else "%d hellhounds" % (n - have)), "", "joined")


func _unlock(spell: int) -> void:
	var need := int(Defs.spell_prop(spell, "research", 0))
	var fac := state.factions[f]
	if fac.research < need:
		sim.add_stock(f, need, fac.craft)
		sim.notice(f, "Head Office approved a research grant: %s is cleared for use." % Defs.spell_prop(spell, "name"))


func _souls(n: int) -> void:
	var fac := state.factions[f]
	if fac.souls < n:
		sim.set_resources(f, fac.gold, n)


## Crafting points for a blueprint nobody can craft yet (no troll), so it gets built.
func _fund_traps() -> void:
	var fac := state.factions[f]
	if sim.rooms_of(f, Defs.Room.WORKSHOP) == 0:
		return
	for p: Vector2i in state.arsenal.traps:
		var rec: Dictionary = state.arsenal.traps[p]
		if int(rec["f"]) == f and int(rec["s"]) == Defs.TrapState.BLUEPRINT:
			var cost := int(Defs.trap_prop(int(rec["k"]), "craft"))
			if fac.craft < cost:
				sim.add_stock(f, fac.research, cost)
			return


## The audit: a tunnel from the Pearly Gate, then one small wave after a warning.
func _schedule_audit() -> void:
	var gate := sim.heroes.gate_for(f)
	if gate.x >= 0:
		_tunnel(gate, state.factions[f].heart)
	_audit_at = state.tick + AUDIT_DELAY * Defs.TICK_RATE
	sim.emit({"t": GameState.Ev.WAVE, "n": state.wave, "next": _audit_at})


## Knock one of your staff out (if nobody is down already): something to rescue.
func _knock_out() -> void:
	var pick: Creature = null
	for c: Creature in state.creatures.values():
		if c.faction != f or not Tutorial.is_recruit(c):
			continue
		if c.state == Defs.CState.DOWN:
			return
		# Someone out on the floor (not already in bed).
		var in_lair := state.grid.get_room(c.tile) == Defs.Room.LAIR
		if c.state != Defs.CState.HELD and (pick == null or (not in_lair and state.grid.get_room(pick.tile) == Defs.Room.LAIR)):
			pick = c
	if pick == null:
		ensure_staff(1)
		for c: Creature in state.creatures.values():
			if c.faction == f and Tutorial.is_recruit(c):
				pick = c
	if pick == null:
		return
	sim.ai.knock_down(pick)
	var b := sim.ai.brain(pick)
	b["wait"] = RESCUE_DOWN * Defs.TICK_RATE
	b["down_until"] = state.tick + RESCUE_DOWN * Defs.TICK_RATE
	sim.emit({"t": GameState.Ev.FX, "fx": "down", "id": pick.id, "p": pick.tile})
	sim.notice(f, "Your %s slipped on a stack of memos and is out cold!" % Defs.creature_title(pick.kind), "", "down",
		state.grid.idx(pick.tile))


## The takeover: a way through to the rival, the meeting flag cleared, a weakened rival Boss.
func _takeover() -> void:
	if rival < 0:
		return
	var rf := state.factions[rival]
	_unlock(_flag_spell())
	_souls(int(Defs.spell_prop(_flag_spell(), "souls", 50)) + 50)
	_tunnel(Tutorial.rival_ground(state, f), state.factions[f].heart)
	_rival_hp = int(Defs.HEART_HP * RIVAL_BOSS_HP)
	if rf.heart_hp > _rival_hp:
		sim.emit({"t": GameState.Ev.HEART, "f": rival, "hp": _rival_hp})


## The spell that plants a rally flag (target "flag"): Call a Meeting, or its successor.
static func _flag_spell() -> int:
	for s: int in Defs.SPELL_PROPS:
		if String(Defs.spell_prop(s, "target", "")) == "flag":
			return s
	return Defs.Spell.MEETING


## Staff at your flag on the rival's ground with nothing happening to the rival's Boss: send
## them at him (as if dropped there for a raid) and take the flag down so they go.
func _nudge_raid() -> void:
	if rival < 0 or not state.factions[rival].alive:
		return
	var flag := state.arsenal.rally_of(f)
	var g := state.grid
	if not g.in_bounds(flag) or g.get_owner(flag) != rival:
		_gather_since = -1
		return
	var rf := state.factions[rival]
	if rf.heart_hp < _rival_hp:
		_rival_hp = rf.heart_hp
		_gather_since = state.tick
		return
	var at_flag: Array[Creature] = []
	for c: Creature in state.creatures.values():
		if c.faction == f and Tutorial.is_fighter(c) and c.state != Defs.CState.DOWN and c.state != Defs.CState.HELD \
				and maxi(absi(c.tile.x - flag.x), absi(c.tile.y - flag.y)) <= 2:
			at_flag.append(c)
	if at_flag.is_empty():
		_gather_since = -1
		return
	if _gather_since < 0:
		_gather_since = state.tick
		return
	if state.tick - _gather_since < RAID_NUDGE * Defs.TICK_RATE:
		return
	_gather_since = state.tick
	sim.spells._dismiss_meeting(f)
	for c in at_flag:
		var b := sim.ai.brain(c)
		b["raid"] = rival
		sim.ai.drop_job(c, b)
	sim.emit({"t": GameState.Ev.FX, "fx": "raid", "p": flag, "f": f, "target": rival})
	sim.notice(f, "Meeting over: your staff are charging %s's Boss!" % rf.display_name, "", "", g.idx(flag))


## Unclaimed floor from a tile towards p until it reaches your territory (keeps owned tiles,
## rooms, portals and gates as they are).
func _tunnel(from: Vector2i, to: Vector2i) -> void:
	var g := state.grid
	var level := g.get_elev(state.factions[f].heart)
	var p := from
	var guard := 0
	while p != to and guard < 200:
		guard += 1
		var step_v := Vector2i(signi(to.x - p.x), signi(to.y - p.y))
		if absi(to.x - p.x) > absi(to.y - p.y):
			step_v.y = 0
		elif absi(to.y - p.y) > absi(to.x - p.x):
			step_v.x = 0
		p += step_v
		if g.is_owned_by(p, f) and not Defs.is_solid(g.get_kind(p)):
			break
		for side in [Vector2i.ZERO, Vector2i(step_v.y, step_v.x)]:
			var q: Vector2i = p + side
			if not g.in_bounds(q) or q.x < 2 or q.y < 2 or q.x >= g.width - 2 or q.y >= g.height - 2:
				continue
			var k := g.get_kind(q)
			if k == Defs.Tile.GATE or k == Defs.Tile.PORTAL or k == Defs.Tile.HEART or g.get_room(q) != Defs.Room.NONE \
					or g.get_owner(q) >= 0:
				continue
			if Defs.is_solid(k) or k == Defs.Tile.LAVA or g.get_elev(q) != level:
				sim.emit({"t": GameState.Ev.TILE, "p": q, "k": Defs.Tile.FLOOR, "o": Defs.NO_FACTION, "h": 0, "e": level})
