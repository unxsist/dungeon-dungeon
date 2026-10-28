class_name Traps
extends RefCounted
## Host-only rules for traps and doors (DK style).
##
## 1. Blueprint: the keeper places one on their own claimed, empty floor (Cmd.PLACE_TRAP);
##    doors only in a 1-wide corridor between two walls.
## 2. Crafting: once the faction has enough crafting points (Faction.craft, made by Trolls in
##    the Workshop) the oldest blueprint is crafted (points are spent).
## 3. Installation: an imp fetches the item from a Workshop tile, carries it to the blueprint
##    and hammers it in (CreatureAI.Job.INSTALL, steps in work_install()).
## 4. Armed traps fire on enemies (heroes, other keepers' creatures) stepping on them and rearm
##    after a while: Red Tape slows, the Shredder hurts everyone on and around it, the Alarm
##    Bell (enemies within its radius) calls your fighters over (Spells.sound_alarm). A trap
##    is hidden from enemies (a view flag, "seen") until it first fires.
## 5. Armed doors let their keeper's creatures through and block everyone else: door_at is the
##    path layer CreatureAI and HeroAI check. Heroes batter doors down (hit_door); a door at
##    0 HP is destroyed.
## Records are replicated in GameState.arsenal.traps; this class only keeps host-side helpers.

## Per tile index: faction + 1 of the armed door there, 0 for none.
var door_at := PackedByteArray()
var dirty := true

var sim: Simulation
var state: GameState
## Tile -> tick from which the trap can fire again.
var _rearm: Dictionary = {}
## Tile -> id of the imp fetching or carrying that item.
var _installer: Dictionary = {}
## Tile -> tick until which no imp should try to deliver there (unreachable).
var _blocked: Dictionary = {}


func _init(simulation: Simulation) -> void:
	sim = simulation
	state = sim.state
	door_at.resize(state.grid.width * state.grid.height)


## Rebuild door_at after trap records changed (Simulation.emit sets dirty on TRAP events).
func ensure() -> void:
	if not dirty:
		return
	dirty = false
	door_at.fill(0)
	var g := state.grid
	for p: Vector2i in state.arsenal.traps:
		var rec: Dictionary = state.arsenal.traps[p]
		if int(rec["s"]) == Defs.TrapState.ARMED and Defs.is_door(rec["k"]):
			door_at[g.idx(p)] = int(rec["f"]) + 1
	if sim.heroes:
		sim.heroes.field_dirty = true


## Is tile index i closed to faction f by someone else's door?
func blocks(f: int, i: int) -> bool:
	var d := door_at[i]
	return d != 0 and d != f + 1


func tick() -> void:
	ensure()
	if state.arsenal.traps.is_empty():
		return
	_trigger()
	if state.tick % Defs.TICK_RATE == 7:
		_validate()
		_craft()


# --- Placement ------------------------------------------------------------------------

## Why faction f can't put a trap of this kind on p ("" when it can). Pure: the hand
## uses it on the client mirror to colour the cursor.
static func placement_error(s: GameState, f: int, kind: int, p: Vector2i) -> String:
	var g := s.grid
	if not Defs.TRAP_PROPS.has(kind) or not g.in_bounds(p):
		return "Not there."
	var i := g.idx(p)
	if g.kind[i] != Defs.Tile.FLOOR or g.owner[i] != f + 1:
		return "Traps and doors go on your own claimed floor."
	if g.room[i] != Defs.Room.NONE:
		return "Keep traps out of rooms: staff work there."
	if s.arsenal.traps.has(p):
		return "There is already something there."
	if Defs.is_door(kind) and not is_corridor(g, p):
		return "Doors go in a 1-tile-wide corridor, between two walls."
	return ""


## Walls on two opposite sides and open floor on the other two.
static func is_corridor(g: Grid, p: Vector2i) -> bool:
	var solid := func(q: Vector2i) -> bool: return not g.in_bounds(q) or Defs.is_solid(g.get_kind(q))
	var we: bool = solid.call(p + Vector2i(-1, 0)) and solid.call(p + Vector2i(1, 0))
	var ns: bool = solid.call(p + Vector2i(0, -1)) and solid.call(p + Vector2i(0, 1))
	return we != ns


## Cmd.PLACE_TRAP {k: Defs.Trap, p: Vector2i}
func place_cmd(f: int, cmd: Dictionary) -> void:
	var kind := int(cmd.get("k", -1))
	var p: Variant = cmd.get("p")
	if typeof(p) != TYPE_VECTOR2I:
		return
	var why := placement_error(state, f, kind, p)
	if why != "":
		sim.notice(f, why)
		return
	place(f, kind, p, Defs.TrapState.BLUEPRINT)
	sim.emit({"t": GameState.Ev.FX, "fx": "blueprint", "p": p, "f": f, "k": kind})


## Put a record down (also used by dev scenarios and tests to install traps directly).
func place(f: int, kind: int, p: Vector2i, s: int) -> void:
	_put(p, {"k": kind, "f": f, "s": s, "hp": int(Defs.trap_prop(kind, "hp", 0)),
		"n": state.arsenal.trap_seq, "seen": false, "by": -1})


## Cmd.REMOVE_TRAP {p}: cancel a blueprint, or dismantle a crafted or installed trap for part of
## its crafting points back.
func remove_cmd(f: int, cmd: Dictionary) -> void:
	var p: Variant = cmd.get("p")
	if typeof(p) != TYPE_VECTOR2I:
		return
	var rec := state.arsenal.trap_at(p)
	if rec.is_empty() or int(rec["f"]) != f:
		return
	if int(rec["s"]) != Defs.TrapState.BLUEPRINT:
		var fac := state.factions[f]
		var refund := int((sim.mutators.craft_cost(rec["k"]) if sim.mutators else int(Defs.trap_prop(rec["k"], "craft"))) * Defs.TRAP_REFUND)  # REPLAY
		sim.add_stock(f, fac.research, fac.craft + refund)
	_remove(p, "dismantle")


func _put(p: Vector2i, rec: Dictionary) -> void:
	sim.emit({"t": GameState.Ev.TRAP, "p": p, "k": rec["k"], "f": rec["f"], "s": rec["s"], "hp": rec["hp"],
		"n": rec["n"], "seen": rec["seen"], "by": rec["by"]})


func _update(p: Vector2i, changes: Dictionary) -> void:
	var rec := state.arsenal.trap_at(p).duplicate()
	rec.merge(changes, true)
	_put(p, rec)


func _remove(p: Vector2i, fx: String) -> void:
	var rec := state.arsenal.trap_at(p)
	if rec.is_empty():
		return
	sim.emit({"t": GameState.Ev.TRAP, "p": p, "k": -1, "f": rec["f"], "s": 0, "hp": 0, "n": rec["n"], "seen": false, "by": -1})
	sim.emit({"t": GameState.Ev.FX, "fx": fx, "p": p, "f": rec["f"], "k": rec["k"]})
	_rearm.erase(p)
	_installer.erase(p)
	_blocked.erase(p)


## Records whose tile changed hands, stopped being floor, or whose keeper is out are gone.
func _validate() -> void:
	var g := state.grid
	for p: Vector2i in _sorted_tiles():
		var rec: Dictionary = state.arsenal.traps[p]
		var f: int = rec["f"]
		var i := g.idx(p)
		if g.kind[i] != Defs.Tile.FLOOR or g.owner[i] != f + 1 or not state.factions[f].alive:
			_remove(p, "trap_lost")


func _sorted_tiles() -> Array:
	var keys := state.arsenal.traps.keys()
	keys.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.y < b.y or (a.y == b.y and a.x < b.x))
	return keys


# --- Crafting and installation --------------------------------------------------------------

## The Workshop crafts the oldest blueprint of each faction once there are enough points.
func _craft() -> void:
	for fac in state.factions:
		if not fac.alive or sim.rooms_of(fac.id, Defs.Room.WORKSHOP) == 0:
			continue
		var best := Vector2i(-1, -1)
		var best_n := 1 << 30
		for p: Vector2i in state.arsenal.traps:
			var rec: Dictionary = state.arsenal.traps[p]
			if int(rec["f"]) == fac.id and int(rec["s"]) == Defs.TrapState.BLUEPRINT and int(rec["n"]) < best_n:
				best_n = rec["n"]
				best = p
		if best.x < 0:
			continue
		var kind: int = state.arsenal.traps[best]["k"]
		var cost: int = sim.mutators.craft_cost(kind) if sim.mutators else Defs.trap_prop(kind, "craft")  # REPLAY: Hellfire Sale
		if fac.craft < cost:
			continue
		sim.add_stock(fac.id, fac.research, fac.craft - cost)
		_update(best, {"s": Defs.TrapState.CRAFTED})
		var shop := _a_workshop_tile(fac.id)
		sim.emit({"t": GameState.Ev.FX, "fx": "crafted", "p": shop if shop.x >= 0 else best, "f": fac.id, "k": kind})
		sim.notice(fac.id, "The Workshop finished a %s. An imp will install it." % Defs.trap_prop(kind, "name"), "", "crafted")
		sim.ai.wake_idle(fac.id)


## Does faction f have blueprints waiting for crafting points? (Trolls then skip training.)
func wants_craft(f: int) -> bool:
	for p: Vector2i in state.arsenal.traps:
		var rec: Dictionary = state.arsenal.traps[p]
		if int(rec["f"]) == f and int(rec["s"]) == Defs.TrapState.BLUEPRINT:
			return true
	return false


func _a_workshop_tile(f: int) -> Vector2i:
	var g := state.grid
	for i in sim.tiles_of_room(Defs.Room.WORKSHOP):
		if g.owner[i] == f + 1:
			return g.pos(i)
	return Vector2i(-1, -1)


## Does faction f have a crafted item nobody is delivering yet?
func has_delivery(f: int) -> bool:
	for p: Vector2i in state.arsenal.traps:
		var rec: Dictionary = state.arsenal.traps[p]
		if int(rec["f"]) == f and int(rec["s"]) == Defs.TrapState.CRAFTED and not _installer.has(p) \
				and int(_blocked.get(p, -1)) < state.tick:
			return true
	return false


## CreatureAI hook for idle workers: fetch the oldest crafted item from the nearest Workshop
## tile. Returns a CreatureAI job ({} when there is nothing to deliver or no way to).
func find_job(c: Creature) -> Dictionary:
	var f := c.faction
	if not has_delivery(f):
		return {}
	var best := Vector2i(-1, -1)
	var best_n := 1 << 30
	for p: Vector2i in state.arsenal.traps:
		var rec: Dictionary = state.arsenal.traps[p]
		if int(rec["f"]) == f and int(rec["s"]) == Defs.TrapState.CRAFTED and not _installer.has(p) \
				and int(_blocked.get(p, -1)) < state.tick and int(rec["n"]) < best_n:
			best_n = rec["n"]
			best = p
	var g := state.grid
	var job := sim.ai._find(c, func(_q: Vector2i, i: int) -> bool:
		return g.room[i] == Defs.Room.WORKSHOP and g.owner[i] == f + 1)
	if job.is_empty():
		_blocked[best] = state.tick + 200
		return {}
	job["type"] = CreatureAI.Job.INSTALL
	job["trap"] = best
	job["stage"] = "fetch"
	_installer[best] = c.id
	return job


## One tick of an imp's INSTALL job. Path following is done by CreatureAI; this runs when the
## imp arrived at the end of its current leg.
func work_install(c: Creature, b: Dictionary, job: Dictionary) -> void:
	var ai := sim.ai
	var p: Vector2i = job["trap"]
	var rec := state.arsenal.trap_at(p)
	if rec.is_empty() or int(rec["f"]) != c.faction or int(_installer.get(p, -1)) != c.id:
		ai._finish_job(c, b)
		return
	match job["stage"]:
		"fetch":
			_update(p, {"s": Defs.TrapState.CARRIED, "by": c.id})
			sim.emit({"t": GameState.Ev.FX, "fx": "trap_pickup", "id": c.id, "p": c.tile, "k": rec["k"]})
			var leg := ai._find(c, func(q: Vector2i, _i: int) -> bool: return q == p)
			if leg.is_empty():
				_blocked[p] = state.tick + 200
				ai._finish_job(c, b)
				return
			job["stage"] = "carry"
			b["path"] = leg["path"]
			b["pi"] = 0
		"carry":
			if c.tile != p:
				ai._finish_job(c, b)
				return
			job["stage"] = "install"
			ai._set_state(c, Defs.CState.REINFORCE, p)
			b["work"] = 0
		"install":
			b["work"] += 1
			if b["work"] % Defs.HIT_TICKS == 0:
				sim.emit({"t": GameState.Ev.FX, "fx": "hit", "id": c.id, "p": p})
			if b["work"] * sim.spells.work_mult(c) < Defs.TRAP_INSTALL_TICKS:
				return
			_update(p, {"s": Defs.TrapState.ARMED, "by": -1})
			_installer.erase(p)
			sim.emit({"t": GameState.Ev.FX, "fx": "trap_installed", "p": p, "f": c.faction, "k": rec["k"]})
			ai._finish_job(c, b)


## CreatureAI.drop_job hook: an interrupted delivery goes back to the Workshop.
func release(c: Creature, job: Dictionary) -> void:
	var p: Vector2i = job.get("trap", Vector2i(-1, -1))
	if int(_installer.get(p, -1)) != c.id:
		return
	_installer.erase(p)
	var rec := state.arsenal.trap_at(p)
	if not rec.is_empty() and int(rec["s"]) == Defs.TrapState.CARRIED and int(rec["by"]) == c.id:
		_update(p, {"s": Defs.TrapState.CRAFTED, "by": -1})


# --- Triggers and doors ------------------------------------------------------------------

func _trigger() -> void:
	var a := state.arsenal
	var alarms: Array[Vector2i] = []
	for c: Creature in state.creatures.values():
		if c.state == Defs.CState.HELD or c.state == Defs.CState.DOWN or c.state == Defs.CState.CARRIED \
				or not state.creatures.has(c.id):
			continue
		var rec: Dictionary = a.traps.get(c.tile, {})
		if rec.is_empty() or int(rec["s"]) != Defs.TrapState.ARMED or int(rec["f"]) == c.faction \
				or Defs.is_door(rec["k"]) or int(_rearm.get(c.tile, 0)) > state.tick:
			continue
		match int(rec["k"]):
			Defs.Trap.RED_TAPE:
				_fire(c.tile, rec)
				_tangle(c.tile, rec)
			Defs.Trap.SHREDDER:
				_fire(c.tile, rec)
				_shred(c.tile, rec)
	# Alarm bells listen around them.
	for p: Vector2i in a.traps:
		var rec: Dictionary = a.traps[p]
		if int(rec["k"]) == Defs.Trap.ALARM and int(rec["s"]) == Defs.TrapState.ARMED and int(_rearm.get(p, 0)) <= state.tick:
			alarms.append(p)
	for p in alarms:
		var rec: Dictionary = a.traps[p]
		var r: int = Defs.trap_prop(Defs.Trap.ALARM, "radius")
		for c: Creature in state.creatures.values():
			if c.faction != int(rec["f"]) and c.state != Defs.CState.HELD and c.state != Defs.CState.DOWN \
					and c.state != Defs.CState.CARRIED and CreatureAI.cheb(c.tile, p) <= r:
				_fire(p, rec)
				sim.spells.sound_alarm(rec["f"], p, int(Defs.trap_prop(Defs.Trap.ALARM, "rally_ticks")))
				sim.notice(rec["f"], "The Alarm Bell is ringing! Fighters are on their way.", "alarm", "", state.grid.idx(p))
				break


## Fire a trap: rearm timer, reveal it, play its animation.
func _fire(p: Vector2i, rec: Dictionary) -> void:
	_rearm[p] = state.tick + int(Defs.trap_prop(rec["k"], "rearm", 0))
	if not rec["seen"]:
		_update(p, {"seen": true})
	sim.emit({"t": GameState.Ev.FX, "fx": "trap_fire", "p": p, "f": rec["f"], "k": rec["k"]})


## Red tape wraps up every enemy on the tile.
func _tangle(p: Vector2i, rec: Dictionary) -> void:
	var until := state.tick + int(Defs.trap_prop(Defs.Trap.RED_TAPE, "slow_ticks"))
	var ids := state.creatures.keys()
	ids.sort()
	for id: int in ids:
		var c: Creature = state.creatures[id]
		if c.tile == p and c.faction != int(rec["f"]) and c.state != Defs.CState.HELD:
			sim.emit({"t": GameState.Ev.EFFECT, "id": c.id, "e": "slow", "u": until})


func _shred(p: Vector2i, rec: Dictionary) -> void:
	var f: int = rec["f"]
	var dmg: int = Defs.trap_prop(Defs.Trap.SHREDDER, "damage")
	var victims: Array[Creature] = []
	for c: Creature in state.creatures.values():
		if c.faction != f and c.state != Defs.CState.HELD and CreatureAI.cheb(c.tile, p) <= 1:
			victims.append(c)
	victims.sort_custom(func(x: Creature, y: Creature) -> bool: return x.id < y.id)
	for c in victims:
		sim.combat.harm(c, dmg if c.tile == p else dmg / 2, f, "Shredder")


## Path cost for heroes to batter through the door on tile p (HeroAI path field).
func door_cost(p: Vector2i) -> int:
	return int(state.arsenal.trap_at(p).get("hp", 0)) / 4


## An attacker hits a door. At 0 HP the door is destroyed.
func hit_door(p: Vector2i, dmg: int, by: Creature) -> void:
	var rec := state.arsenal.trap_at(p)
	if rec.is_empty() or not Defs.is_door(rec["k"]):
		return
	var hp := int(rec["hp"]) - dmg
	sim.emit({"t": GameState.Ev.FX, "fx": "door_hit", "id": by.id if by else -1, "p": p, "dmg": dmg})
	if hp > 0:
		_update(p, {"hp": hp})
		return
	var f: int = rec["f"]
	sim.notice(f, "Your %s was broken down%s!" % [Defs.trap_prop(rec["k"], "name"),
		(" by " + Defs.with_article(Defs.creature_title(by.kind))) if by else ""], "", "trap_broken", state.grid.idx(p))
	_remove(p, "door_break")


# --- STAFF part: IT Support and the Inspector ------------------------------------------
# IT Support (Gremlins) re-arm fired or condemned traps and patch damaged doors of their own
# keeper (service), and hack other keepers' traps and doors (hack). Inspectors (heroes) condemn
# armed traps: "out of order" for Defs.CONDEMN_TICKS, or until IT Support re-arms them.

## Does this armed trap or door of faction f want IT Support (still rearming, or a damaged door)?
func needs_service(p: Vector2i) -> bool:
	var rec := state.arsenal.trap_at(p)
	if rec.is_empty() or int(rec["s"]) != Defs.TrapState.ARMED:
		return false
	if Defs.is_door(rec["k"]):
		return int(rec["hp"]) < int(Defs.trap_prop(rec["k"], "hp", 0))
	return int(_rearm.get(p, 0)) > state.tick + Defs.IT_SERVICE_TICKS


## Tiles of faction f's armed traps and doors that need service, in a stable order.
func service_list(f: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for p: Vector2i in _sorted_tiles():
		if int(state.arsenal.traps[p]["f"]) == f and needs_service(p):
			out.append(p)
	return out


## "Have you tried turning it off and on again?": the trap is armed again right away, or the door
## gets patched up.
func service(p: Vector2i, by: Creature) -> void:
	var rec := state.arsenal.trap_at(p)
	if rec.is_empty():
		return
	if Defs.is_door(rec["k"]):
		var mx := int(Defs.trap_prop(rec["k"], "hp", 0))
		_update(p, {"hp": mini(mx, int(rec["hp"]) + Defs.IT_DOOR_PATCH)})
	else:
		_rearm.erase(p)
	sim.emit({"t": GameState.Ev.FX, "fx": "reboot", "id": by.id, "p": p, "f": rec["f"], "k": rec["k"]})


## Armed traps and doors of keepers other than f (tile list, stable order).
func hackable(f: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for p: Vector2i in _sorted_tiles():
		var rec: Dictionary = state.arsenal.traps[p]
		if int(rec["f"]) != f and int(rec["s"]) == Defs.TrapState.ARMED:
			out.append(p)
	return out


## A Gremlin of another keeper hacks the trap (it is gone) or the door (heavy damage).
func hack(p: Vector2i, by: Creature) -> void:
	var rec := state.arsenal.trap_at(p)
	if rec.is_empty() or int(rec["f"]) == by.faction:
		return
	var f: int = rec["f"]
	var name: String = Defs.trap_prop(rec["k"], "name")
	sim.emit({"t": GameState.Ev.FX, "fx": "hacked", "id": by.id, "p": p, "f": by.faction, "k": rec["k"]})
	if Defs.is_door(rec["k"]):
		hit_door(p, Defs.IT_DOOR_HACK, by)
	else:
		sim.notice(f, "IT Support from %s hacked your %s!" % [_keeper_name(by.faction), name], "", "trap_broken", state.grid.idx(p))
		_remove(p, "trap_lost")
	if by.faction >= 0 and by.faction < state.factions.size():
		sim.notice(by.faction, "Your IT Support hacked %s's %s." % [_keeper_name(f), name], "hacked", "", state.grid.idx(p))


func _keeper_name(f: int) -> String:
	return state.factions[f].display_name if f >= 0 and f < state.factions.size() else "Heaven"


## An armed, working trap (not a door) an Inspector may condemn.
func condemnable(p: Vector2i) -> bool:
	var rec := state.arsenal.trap_at(p)
	return not rec.is_empty() and int(rec["s"]) == Defs.TrapState.ARMED and not Defs.is_door(rec["k"]) \
		and int(_rearm.get(p, 0)) <= state.tick


func condemnable_near(at: Vector2i, r: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for p: Vector2i in _sorted_tiles():
		if CreatureAI.cheb(p, at) <= r and condemnable(p):
			out.append(p)
	return out


## "OUT OF ORDER": the trap is revealed and won't fire for Defs.CONDEMN_TICKS.
func condemn(p: Vector2i, by: Creature) -> void:
	var rec := state.arsenal.trap_at(p)
	if rec.is_empty():
		return
	_rearm[p] = state.tick + Defs.CONDEMN_TICKS
	if not rec["seen"]:
		_update(p, {"seen": true})
	sim.emit({"t": GameState.Ev.FX, "fx": "condemned", "id": by.id if by else -1, "p": p, "f": rec["f"], "k": rec["k"]})
	sim.notice(rec["f"], "An Inspector condemned your %s: OUT OF ORDER. IT Support can fix it." % Defs.trap_prop(rec["k"], "name"),
		"condemned", "", state.grid.idx(p))
