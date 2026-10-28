class_name Simulation
extends RefCounted
## Authoritative game simulation. Runs on the host only.
##
## Input: commands queued per faction. Output: a list of events per tick.
## All replicated state changes go through emit(), which applies the event to
## the host state and records it for broadcasting. Creature behaviour lives in
## CreatureAI, heroes and their waves in HeroAI, hits and XP in Combat, raids on enemy hearts
## in Raids, statistics and the win/lose rules in MatchRules, and AI keepers (KeeperAI, which
## only issue commands like a human would) in `keepers`; this class owns commands, economy,
## rooms and portals. Spells and Traps hold the keepers' powers.

enum Cmd {
	MARK_DIG,    ## {a: Vector2i, b: Vector2i, on: bool}
	SUMMON_IMP,  ## {p: Vector2i}
	PICKUP,      ## {id: int}
	DROP,        ## {p: Vector2i}
	SLAP,        ## {id: int}
	CHEAT,       ## {gold: int, souls: int} (debug builds only)
	BUILD_ROOM,  ## {a: Vector2i, b: Vector2i, r: Defs.Room}
	SELL_ROOM,   ## {a: Vector2i, b: Vector2i}
	CAST,        ## {s: Defs.Spell, p: Vector2i, id: int, off: bool} (see Spells.cast)
	PLACE_TRAP,  ## {k: Defs.Trap, p: Vector2i} a blueprint (see Traps)
	REMOVE_TRAP, ## {p: Vector2i} cancel a blueprint or dismantle a trap
	ANSWER_REQUEST, ## {yes: bool} DRAMA: accept or decline the Head Office request on offer (HeadOffice)
}

const MAX_MARK_AREA := 900
const NOTICE_COOLDOWN := 200

var state: GameState
## Events produced during the current tick.
var out_events: Array = []
## Messages for specific factions this tick: [{f, text}]
var notices: Array = []
var allow_cheats := true
var ai: CreatureAI
var heroes: HeroAI
var combat: Combat
var spells: Spells
var traps: Traps
var raids: Raids
var rules: MatchRules
## STAFF part: ranged combat and hero abilities; the new employees' work roles.
var abilities: Abilities
var staff: StaffRoles
# --- Explore: fog of war and points of interest; corporate events ---
var explore: Explore
var corp: CorpEvents
## HR Office, Shredding & Recycling, Conference Room and Server Room (remains, captives, meetings, fires).
var room_rules: RoomRules
## REPLAY: skirmish mutators (rule changes picked in the setup; GameState.mutators).
var mutators: Mutators
## DRAMA: names, traits and career events (OfficeDrama); Head Office requests (HeadOffice).
var drama: OfficeDrama
var head_office: HeadOffice
## COMBAT: rival keeper personas (taunts, KeeperAI strategies), notoriety and adaptive pressure.
var rivals: Rivals
## faction -> KeeperAI for keepers run by the computer.
var keepers: Dictionary = {}
## Per faction: commands that changed nothing (invalid, unaffordable or no-ops).
var rejected: Array[int] = []

## Number of tiles marked for digging, per faction
var mark_count: Array[int] = []
var soul_accum: Array[float] = []
var owned_count: Array[int] = []
## Per faction: {Defs.Room: tile count}. Rebuilt lazily when rooms or tiles change.
var room_count: Array[Dictionary] = []
## Defs.Room -> PackedInt32Array of tile indices (all factions)
var room_tiles: Dictionary = {}
## Per faction: owned portal tiles
var portals: Array = []

var rng := RandomNumberGenerator.new()
var _pending: Array = []
var _rooms_dirty := true
var _notice_at: Dictionary = {}


func _init(initial_state: GameState) -> void:
	state = initial_state
	rng.seed = state.map_seed
	for f in state.factions:
		mark_count.append(0)
		soul_accum.append(0.0)
		owned_count.append(0)
		rejected.append(0)
	var g := state.grid
	for i in g.marks.size():
		var m := g.marks[i]
		for f in state.factions.size():
			if m & (1 << f):
				mark_count[f] += 1
	ai = CreatureAI.new(self)
	heroes = HeroAI.new(self)
	combat = Combat.new(self)
	spells = Spells.new(self)
	traps = Traps.new(self)
	raids = Raids.new(self)
	rules = MatchRules.new(self)
	abilities = Abilities.new(self)
	staff = StaffRoles.new(self)
	explore = Explore.new(self)
	corp = CorpEvents.new(self)
	room_rules = RoomRules.new(self)
	mutators = Mutators.new(self)  # REPLAY
	drama = OfficeDrama.new(self)  # DRAMA
	head_office = HeadOffice.new(self)
	rivals = Rivals.new(self)  # COMBAT
	_count_owned()


func queue_command(faction: int, cmd: Dictionary) -> void:
	_pending.append([faction, cmd])


## Advance one tick. Returns the events produced (including any emitted since
## the previous step, e.g. by dev scenarios), so nothing escapes replication.
func step() -> Array:
	for pc in _pending:
		_apply_command(pc[0], pc[1])
	_pending.clear()
	ai.tick_all()
	heroes.tick()
	combat.tick()
	abilities.tick()
	staff.tick()
	spells.tick()
	traps.tick()
	_tick_economy()
	_tick_rooms()
	room_rules.tick()
	_tick_portals()
	_tick_payday()
	_tick_intruders()
	explore.tick()
	corp.tick()
	mutators.tick()  # REPLAY
	drama.tick()  # DRAMA
	head_office.tick()
	rules.tick()
	rivals.tick()  # COMBAT
	# AI keepers decide last: their commands apply at the start of the next step, against
	# exactly the state they looked at.
	for f: int in keepers:
		keepers[f].tick()
	state.tick += 1
	var events := out_events
	out_events = []
	return events


## Notices produced by the last step(); cleared when read by the host.
func take_notices() -> Array:
	var n := notices
	notices = []
	return n


func emit(ev: Dictionary) -> void:
	var t: int = ev["t"]
	if t == GameState.Ev.ROOM or t == GameState.Ev.TILE:
		var i := state.grid.idx(ev["p"])
		if t == GameState.Ev.TILE:
			_rooms_dirty = true
			# The heroes' path field only cares about walls opening up or getting reinforced.
			var k: int = ev["k"]
			if heroes and (state.grid.kind[i] != k or (k == Defs.Tile.EARTH and state.grid.owner[i] != ev["o"] + 1)):
				heroes.field_dirty = true
			if explore:
				explore.on_tile(i, ev)
		elif state.grid.room[i] != ev["r"]:
			_rooms_dirty = true
	elif t == GameState.Ev.TRAP and traps:
		traps.dirty = true
	elif t == GameState.Ev.OWNER and head_office:
		head_office.on_owner(ev)  # DRAMA: a poached employee is a loss for its old keeper
	state.apply(ev)
	out_events.append(ev)


## key throttles repeats (per faction, cooldown ticks). say picks the narrator's line (Narrator.LINES;
## defaults to key). at is the tile index it happened at (-1: nowhere in particular); the HUD pings
## it on the minimap and jumps the camera there when the notice is clicked.
func notice(faction: int, text: String, key: String = "", say: String = "", at: int = -1,
		cooldown: int = NOTICE_COOLDOWN) -> void:
	if key != "":
		var k := "%d:%s" % [faction, key]
		if state.tick < int(_notice_at.get(k, -cooldown)) + cooldown:
			return
		_notice_at[k] = state.tick
	notices.append({"f": faction, "text": text, "say": say if say != "" else key, "at": at})


## Whether notice key would go out now (its cooldown is over).
func notice_ready(faction: int, key: String, cooldown: int = NOTICE_COOLDOWN) -> bool:
	return state.tick >= int(_notice_at.get("%d:%s" % [faction, key], -cooldown)) + cooldown


## Start the cooldown of a notice key as if it had just been shown.
func hold_notice(faction: int, key: String) -> void:
	_notice_at["%d:%s" % [faction, key]] = state.tick


func spawn_creature(kind: int, faction: int, p: Vector2i, level: int = 1) -> Creature:
	var c := Creature.new()
	c.id = state.next_id
	c.kind = kind
	c.faction = faction
	c.level = clampi(level, 1, Defs.MAX_LEVEL)
	c.hp = Defs.max_hp(kind, c.level)
	c.tile = p
	c.from_tile = p
	c.t0 = state.tick
	c.t1 = state.tick
	emit({"t": GameState.Ev.SPAWN, "c": c.to_dict()})
	if drama:
		drama.on_spawn(state.creatures[c.id])  # DRAMA: a name and title (and traits) for everyone
	return state.creatures[c.id]


func set_resources(f: int, gold: int, souls: int) -> void:
	emit({"t": GameState.Ev.FACTION, "f": f, "gold": gold, "souls": souls})


func add_stock(f: int, research: int, craft: int) -> void:
	emit({"t": GameState.Ev.STOCK, "f": f, "research": research, "craft": craft})


## Let the computer run a keeper (level: KeeperAI.Level), or hand it back to a human (-1).
func set_keeper_ai(f: int, level: int) -> void:
	if level < 0:
		keepers.erase(f)
	else:
		keepers[f] = KeeperAI.new(self, f, level)
	if state.factions[f].ai != level:
		emit({"t": GameState.Ev.KEEPER, "f": f, "ai": level})
	if rivals:
		rivals.on_keeper(f, level)  # COMBAT: an AI keeper gets a rival persona


## Remove a creature: frees its bed, takes it out of hands, plays an exit effect.
## reason (also the FX name): "quit" (walked out), "death" (killed), "defeated" (a hero beaten),
## "hero_leave" (a hero going home).
func despawn_creature(c: Creature, reason: String) -> void:
	var g := state.grid
	for i in tiles_of_room(Defs.Room.LAIR):
		if g.room_val[i] == c.id:
			emit({"t": GameState.Ev.ROOM, "p": g.pos(i), "r": Defs.Room.LAIR, "v": 0})
	for fac in state.factions:
		if c.id in fac.hand:
			var hand := fac.hand.duplicate()
			hand.erase(c.id)
			emit({"t": GameState.Ev.HAND, "f": fac.id, "hand": hand})
	# DRAMA: OfficeDrama.quit_notice words it (names, resignation quotes, firings).
	if reason == "quit" and c.faction >= 0 and c.faction < state.factions.size() and not drama.quit_notice(c):
		notice(c.faction, "Your %s quit and walked out!" % Defs.creature_title(c.kind), "", "quit", g.idx(c.tile))
	emit({"t": GameState.Ev.FX, "fx": reason, "p": c.tile, "kind": c.kind})
	if room_rules:
		room_rules.on_despawn(c, reason)
	drama.on_despawn(c, reason)  # DRAMA
	ai.forget(c)
	emit({"t": GameState.Ev.DESPAWN, "id": c.id})


## Ticks until the next payday.
static func ticks_to_payday(tick: int) -> int:
	return Defs.PAYDAY_TICKS - tick % Defs.PAYDAY_TICKS


# --- Rooms & gold storage ------------------------------------------------------

func rooms_of(f: int, room: int) -> int:
	_ensure_rooms()
	return int(room_count[f].get(room, 0))


func tiles_of_room(room: int) -> PackedInt32Array:
	_ensure_rooms()
	return room_tiles.get(room, PackedInt32Array())


func gold_capacity(f: int) -> int:
	return Defs.HEART_GOLD_CAPACITY + Defs.TREASURY_TILE_CAPACITY * rooms_of(f, Defs.Room.TREASURY)


## Store gold for a faction, up to its capacity. Returns the amount accepted.
func deposit_gold(f: int, amount: int) -> int:
	var fac := state.factions[f]
	var accepted := clampi(gold_capacity(f) - fac.gold, 0, amount)
	if accepted > 0:
		set_resources(f, fac.gold + accepted, fac.souls)
	return accepted


func _ensure_rooms() -> void:
	if not _rooms_dirty:
		return
	_rooms_dirty = false
	room_count.clear()
	portals.clear()
	for f in state.factions.size():
		room_count.append({})
		portals.append([])
	var lists := {}
	var g := state.grid
	for i in g.room.size():
		var r := g.room[i]
		var o := g.owner[i] - 1
		if r != Defs.Room.NONE:
			if not lists.has(r):
				lists[r] = PackedInt32Array()
			lists[r].append(i)
			if o >= 0:
				room_count[o][r] = int(room_count[o].get(r, 0)) + 1
		if g.kind[i] == Defs.Tile.PORTAL and o >= 0:
			portals[o].append(g.pos(i))
	room_tiles = lists


func _tick_rooms() -> void:
	# Vending machines restock, staggered per tile.
	var g := state.grid
	for i in tiles_of_room(Defs.Room.BREAK_ROOM):
		if (state.tick + i * 37) % Defs.SNACK_RESTOCK_TICKS == 0 and g.room_val[i] < Defs.SNACKS_PER_TILE:
			emit({"t": GameState.Ev.ROOM, "p": g.pos(i), "r": Defs.Room.BREAK_ROOM, "v": g.room_val[i] + 1})


## Creature kinds the faction's rooms attract through a portal.
func recruit_candidates(f: int) -> Array[int]:
	var candidates: Array[int] = []
	for kind: int in Defs.CREATURE_PROPS:
		var attract: Dictionary = Defs.creature_prop(kind, "attract")
		if attract.is_empty() or Defs.is_hero(kind):
			continue
		# Campaign hook: a mission may not offer this creature yet.
		if not Objectives.allows(state, "creatures", kind):
			continue
		var ok := true
		for room: int in attract:
			if rooms_of(f, room) < int(attract[room]):
				ok = false
		if ok:
			candidates.append(kind)
	return mutators.recruit_filter(candidates)  # REPLAY: Bring Your Pet to Work


## Why the faction's portals can't recruit right now (Faction.recruit_block), "" when they can.
## Every recruit needs a Lair bed: staff (headhunted ones too) count against the Lair's tiles.
func recruit_block(f: int) -> String:
	_ensure_rooms()
	if portals[f].is_empty():
		return "no_portal"
	var lair := rooms_of(f, Defs.Room.LAIR)
	if lair == 0:
		return "no_lair"
	var recruits := 0
	for c: Creature in state.creatures.values():
		if c.faction == f and not Defs.creature_prop(c.kind, "worker") and not Defs.cprop(c.kind, "temp", false):
			recruits += 1
	if recruits >= Defs.MAX_RECRUITS:
		return "max_staff"
	if recruits >= lair:
		return "lair_full"
	if recruit_candidates(f).is_empty():
		return "no_rooms"
	return ""


## Replicate each keeper's portal status (Faction.next_recruit_tick, recruit_block) once a second,
## and recruit every PORTAL_INTERVAL_TICKS.
func _tick_portals() -> void:
	var recruit_now := state.tick % Defs.PORTAL_INTERVAL_TICKS == Defs.PORTAL_INTERVAL_TICKS / 2
	if not recruit_now and state.tick % Defs.TICK_RATE != 3:
		return
	_ensure_rooms()
	for f in state.factions.size():
		var fac := state.factions[f]
		var why := recruit_block(f) if fac.alive else "closed"
		if recruit_now and why == "":
			_recruit(f)
			why = recruit_block(f)
		elif recruit_now:
			match why:
				"no_lair":
					notice(f, "Your portal hums, but nobody joins a branch without a Lair.", "no_lair")
				"lair_full":
					var lair := tiles_of_room(Defs.Room.LAIR)
					var at := -1
					for i in lair:
						if state.grid.owner[i] == f + 1:
							at = i
							break
					notice(f, "Your portal hums, but the Lair is full. Every hire needs a bed: build more Lair!",
						"lair_full", "lair_full", at, Defs.CAPACITY_NOTICE_TICKS)
				"no_rooms":
					notice(f, "Your portal hums. Build a Lair and a Break Room to attract staff.", "no_rooms")
		var next := -1
		if why == "":
			var half := Defs.PORTAL_INTERVAL_TICKS / 2
			next = state.tick + 1 + posmod(half - state.tick - 1, Defs.PORTAL_INTERVAL_TICKS)
		if why == "closed":
			why = ""
		if next != fac.next_recruit_tick or why != fac.recruit_block:
			emit({"t": GameState.Ev.RECRUIT, "f": f, "n": next, "b": why})


func _recruit(f: int) -> void:
	var candidates := recruit_candidates(f)
	var kind := candidates[rng.randi_range(0, candidates.size() - 1)]
	var at: Vector2i = portals[f][rng.randi_range(0, portals[f].size() - 1)]
	var c := spawn_creature(kind, f, at)
	rules.add(f, "hired")
	emit({"t": GameState.Ev.FX, "fx": "portal_spawn", "id": c.id, "p": at})
	var who := Defs.with_article(Defs.creature_title(kind))
	if c.pname != "":
		who = "%s, %s," % [c.pname, Defs.with_article(Defs.creature_title(kind))]  # DRAMA: the new hire's name
	notice(f, "%s has joined your branch!" % (who.substr(0, 1).to_upper() + who.substr(1)), "", "joined", state.grid.idx(at))


func _tick_payday() -> void:
	var t := state.tick
	if t > 0 and t % Defs.PAYDAY_TICKS == 0:
		var due := {}
		for c: Creature in state.creatures.values():
			var wage: int = mutators.wage(c.kind)  # REPLAY: Unpaid Internship, Mandatory Overtime
			if wage > 0:
				ai.add_owed(c, wage)
				due[c.faction] = true
		for f in state.factions.size():
			var unpaid := _pay_staff(f)
			if not due.has(f) and Mutators.on(state, "unpaid_internship"):
				# QA: nobody was due anything; "everyone got paid, morale is up" would be a lie.
				if _has_staff(f):
					notice(f, "Payday! Nobody gets paid (Unpaid Internship). The exposure is the salary.")
			elif unpaid > 0:
				notice(f, "Payday! %d staff could not be paid. Mine more gold!" % unpaid, "", "payday_unpaid")
			elif _has_staff(f):
				notice(f, "Payday! Everyone got paid. Morale is up.", "", "payday_paid")
	elif t % Defs.PAY_RETRY_TICKS == 0:
		for f in state.factions.size():
			_pay_staff(f)


## Pay what is owed, oldest staff first. Returns how many are still unpaid.
func _pay_staff(f: int) -> int:
	var fac := state.factions[f]
	var gold := fac.gold
	var unpaid := 0
	var ids := state.creatures.keys()
	ids.sort()
	for id in ids:
		var c: Creature = state.creatures[id]
		if c.faction != f or c.owed <= 0:
			continue
		if gold >= c.owed:
			gold -= c.owed
			emit({"t": GameState.Ev.FX, "fx": "paid", "id": c.id, "p": c.tile, "amount": c.owed})
			ai.on_paid(c)
		else:
			unpaid += 1
	if gold != fac.gold:
		set_resources(f, gold, fac.souls)
	return unpaid


## Rival keepers' staff (not imps) inside a keeper's territory: an "intruders" notice for it.
func _tick_intruders() -> void:
	if state.tick % Defs.TICK_RATE != 11:
		return
	var g := state.grid
	var ids := state.creatures.keys()
	ids.sort()
	for id: int in ids:
		var c: Creature = state.creatures[id]
		if c.faction < 0 or c.faction >= state.factions.size() or Defs.creature_prop(c.kind, "worker") \
				or c.state == Defs.CState.HELD or c.state == Defs.CState.DOWN or c.state == Defs.CState.CARRIED:
			continue
		var i := g.idx(c.tile)
		var o := g.owner[i] - 1
		if o < 0 or o == c.faction or not state.factions[o].alive or Defs.is_solid(g.kind[i]):
			continue
		notice(o, "Intruders! %s staff are inside your branch." % state.factions[c.faction].display_name,
			"intruders", "intruders", i, Defs.INTRUDER_NOTICE_TICKS)


func _has_staff(f: int) -> bool:
	for c: Creature in state.creatures.values():
		if c.faction == f and int(Defs.cprop(c.kind, "wage", 0)) > 0:
			return true
	return false


# --- Commands -----------------------------------------------------------------

func _apply_command(f: int, cmd: Dictionary) -> void:
	if f < 0 or f >= state.factions.size() or not state.factions[f].alive:
		return
	var before := out_events.size()
	_run_command(f, cmd)
	if out_events.size() == before:
		rejected[f] += 1


func _run_command(f: int, cmd: Dictionary) -> void:
	# Campaign hook: a mission only offers some rooms, spells and traps.
	if not Objectives.allows_command(state, cmd):
		notice(f, "Head Office hasn't approved that for this branch yet.", "", "no_unlock")
		return
	if not Mutators.allows_command(state, cmd):  # REPLAY: mutators (Paper-Thin Walls: no doors)
		notice(f, "Fire code: no doors in an office with paper-thin walls.", "", "no_unlock")
		return
	match cmd.get("c", -1):
		Cmd.MARK_DIG:
			_cmd_mark_dig(f, cmd)
		Cmd.SUMMON_IMP:
			_cmd_summon_imp(f, cmd)
		Cmd.PICKUP:
			_cmd_pickup(f, cmd)
		Cmd.DROP:
			_cmd_drop(f, cmd)
		Cmd.SLAP:
			_cmd_slap(f, cmd)
		Cmd.BUILD_ROOM:
			_cmd_build_room(f, cmd)
		Cmd.SELL_ROOM:
			_cmd_sell_room(f, cmd)
		Cmd.CAST:
			spells.cast(f, cmd)
		Cmd.PLACE_TRAP:
			traps.place_cmd(f, cmd)
		Cmd.REMOVE_TRAP:
			traps.remove_cmd(f, cmd)
		Cmd.ANSWER_REQUEST:
			head_office.answer(f, cmd)  # DRAMA
		Cmd.CHEAT:
			if allow_cheats:
				var fac := state.factions[f]
				set_resources(f, fac.gold + int(cmd.get("gold", 0)), fac.souls + int(cmd.get("souls", 0)))


## Validated, clamped rectangle from a command, or [] when invalid.
func _rect(cmd: Dictionary, max_area: int) -> Array:
	var a: Variant = cmd.get("a")
	var b: Variant = cmd.get("b")
	if typeof(a) != TYPE_VECTOR2I or typeof(b) != TYPE_VECTOR2I:
		return []
	var g := state.grid
	var lo := Vector2i(clampi(mini(a.x, b.x), 0, g.width - 1), clampi(mini(a.y, b.y), 0, g.height - 1))
	var hi := Vector2i(clampi(maxi(a.x, b.x), 0, g.width - 1), clampi(maxi(a.y, b.y), 0, g.height - 1))
	if (hi.x - lo.x + 1) * (hi.y - lo.y + 1) > max_area:
		return []
	return [lo, hi]


func _cmd_mark_dig(f: int, cmd: Dictionary) -> void:
	var r := _rect(cmd, MAX_MARK_AREA)
	if r.is_empty():
		notice(f, "That's too much digging for one memo.")
		return
	var on := bool(cmd.get("on", true))
	var g := state.grid
	var bit := 1 << f
	var changed := false
	for y in range(r[0].y, r[1].y + 1):
		for x in range(r[0].x, r[1].x + 1):
			var p := Vector2i(x, y)
			var i := g.idx(p)
			if not Defs.is_diggable(g.kind[i]):
				continue
			# --- Explore: no digging orders deep in uncharted rock (AI keepers ignore the fog).
			if on and not keepers.has(f) and not Explore.can_dig(state, f, i):
				continue
			var m := g.marks[i]
			var nm := (m | bit) if on else (m & ~bit)
			if nm == m:
				continue
			mark_count[f] += 1 if on else -1
			emit({"t": GameState.Ev.MARK, "p": p, "m": nm})
			changed = true
	if changed and on:
		ai.wake_idle(f)


func _cmd_build_room(f: int, cmd: Dictionary) -> void:
	var room := int(cmd.get("r", -1))
	if not room in Defs.BUILDABLE_ROOMS:
		return
	var r := _rect(cmd, Defs.MAX_BUILD_AREA)
	if r.is_empty():
		notice(f, "Planning permission denied: area too large.")
		return
	var g := state.grid
	var fac := state.factions[f]
	var cost: int = mutators.room_cost(room)  # REPLAY: Budget Cuts
	var gold := fac.gold
	var built := 0
	var broke := false
	for y in range(r[0].y, r[1].y + 1):
		for x in range(r[0].x, r[1].x + 1):
			var p := Vector2i(x, y)
			var i := g.idx(p)
			if g.kind[i] != Defs.Tile.FLOOR or g.owner[i] != f + 1 or g.room[i] != Defs.Room.NONE:
				continue
			if gold < cost:
				broke = true
				continue
			gold -= cost
			built += 1
			var v := Defs.SNACKS_PER_TILE if room == Defs.Room.BREAK_ROOM else 0
			emit({"t": GameState.Ev.ROOM, "p": p, "r": room, "v": v})
	if built > 0:
		rules.add(f, "rooms", built)
		set_resources(f, gold, fac.souls)
		emit({"t": GameState.Ev.FX, "fx": "build", "p": (r[0] + r[1]) / 2, "r": room})
	if broke:
		notice(f, "Not enough gold. A %s tile costs %d." % [Defs.room_prop(room, "name"), cost], "", "no_gold")
	elif built == 0:
		notice(f, "Rooms go on your own claimed, empty floor.")


func _cmd_sell_room(f: int, cmd: Dictionary) -> void:
	var r := _rect(cmd, Defs.MAX_BUILD_AREA)
	if r.is_empty():
		return
	var g := state.grid
	var refund := 0
	for y in range(r[0].y, r[1].y + 1):
		for x in range(r[0].x, r[1].x + 1):
			var p := Vector2i(x, y)
			var i := g.idx(p)
			var room := g.room[i]
			if g.owner[i] != f + 1 or not room in Defs.BUILDABLE_ROOMS:
				continue
			refund += int(mutators.room_cost(room) * Defs.SELL_REFUND)  # QA: what it cost (Budget Cuts)
			emit({"t": GameState.Ev.ROOM, "p": p, "r": Defs.Room.NONE, "v": 0})
	if refund > 0:
		var fac := state.factions[f]
		set_resources(f, fac.gold + refund, fac.souls)


func _cmd_summon_imp(f: int, cmd: Dictionary) -> void:
	var p: Variant = cmd.get("p")
	if typeof(p) != TYPE_VECTOR2I or not state.grid.in_bounds(p):
		return
	if not state.grid.is_walkable(p) or not state.grid.is_owned_by(p, f):
		notice(f, "Imps can only be summoned on your own territory.")
		return
	var fac := state.factions[f]
	var cost := Defs.summon_imp_cost(state.count_creatures(f, Defs.Creature.IMP))
	if fac.souls < cost:
		notice(f, "Not enough souls. Summoning an imp costs %d." % cost, "", "no_souls")
		return
	set_resources(f, fac.gold, fac.souls - cost)
	var c := spawn_creature(Defs.Creature.IMP, f, p)
	rules.add(f, "imps")
	emit({"t": GameState.Ev.FX, "fx": "summon", "id": c.id, "p": p})


func _cmd_pickup(f: int, cmd: Dictionary) -> void:
	var c := state.get_creature(int(cmd.get("id", -1)))
	# Your own creatures, also when knocked out or carried off by an imp (yours or a rival's).
	if not c or c.faction != f or c.state == Defs.CState.HELD:
		return
	var fac := state.factions[f]
	if fac.hand.size() >= Defs.HAND_CAPACITY:
		notice(f, "Your hand is full.", "", "hand_full")
		return
	ai.on_picked_up(c)
	var hand := fac.hand.duplicate()
	hand.append(c.id)
	emit({"t": GameState.Ev.HAND, "f": f, "hand": hand})


func _cmd_drop(f: int, cmd: Dictionary) -> void:
	var p: Variant = cmd.get("p")
	var fac := state.factions[f]
	if fac.hand.is_empty() or typeof(p) != TYPE_VECTOR2I or not state.grid.in_bounds(p):
		return
	if not state.grid.is_walkable(p) or not state.grid.is_owned_by(p, f):
		notice(f, "You can only drop creatures on your own territory.")
		return
	var hand := fac.hand.duplicate()
	# QA: firing (a drop on your own portal) is asked for explicitly, for the creature on top.
	var fire := bool(cmd.get("fire", false))
	if fire and int(cmd.get("id", -1)) != int(hand.back()):
		return
	var id: int = hand.pop_back()
	emit({"t": GameState.Ev.HAND, "f": f, "hand": hand})
	var c := state.get_creature(id)
	if not c:
		return
	emit({"t": GameState.Ev.PLACE, "id": id, "p": p})
	if fire:
		ai.brain(c)["fire"] = true
	ai.on_dropped(c)
	emit({"t": GameState.Ev.FX, "fx": "drop", "id": id, "p": p})


func _cmd_slap(f: int, cmd: Dictionary) -> void:
	var c := state.get_creature(int(cmd.get("id", -1)))
	if not c or c.faction != f or c.state == Defs.CState.HELD:
		return
	emit({"t": GameState.Ev.SLAPPED, "id": c.id, "u": state.tick + Defs.SLAP_TICKS})
	emit({"t": GameState.Ev.FX, "fx": "slap", "id": c.id, "p": c.tile})
	ai.on_slapped(c)


# --- Economy ------------------------------------------------------------------

func _tick_economy() -> void:
	if state.tick % Defs.TICK_RATE != 0:
		return
	_count_owned()
	for f in state.factions.size():
		var fac := state.factions[f]
		if not fac.alive:
			continue
		soul_accum[f] += owned_count[f] * Defs.SOULS_PER_TILE_PER_SEC
		var whole := floori(soul_accum[f])
		if whole > 0:
			soul_accum[f] -= whole
			set_resources(f, fac.gold, fac.souls + whole)


func _count_owned() -> void:
	for f in owned_count.size():
		owned_count[f] = 0
	var g := state.grid
	for i in g.owner.size():
		var o := g.owner[i]
		if o > 0 and Defs.is_walkable_kind(g.kind[i]):
			owned_count[o - 1] += 1


# --- STAFF part: hooks for other systems ----------------------------------------------

## Shredding & Recycling turns a body into a Temp Worker for keeper f at p (call it through
## has_method("spawn_temp")). Returns the new creature id, or -1 (keeper out, or MAX_TEMPS reached).
func spawn_temp(f: int, p: Vector2i) -> int:
	return staff.spawn_temp(f, p)


## How fast keeper f onboards headhunted staff (1.0, more with Legal Counsel at work in the HR
## Office). For room code with its own onboarding clock (has_method("onboard_speed")).
func onboard_speed(f: int) -> float:
	return staff.onboard_speed(f)


## Send the Regional Manager (and his entourage) at keeper f now: the campaign finale and dev
## scenarios (has_method("send_regional_manager")).
func send_regional_manager(f: int, level: int = 5) -> void:
	heroes.send_regional_manager(f, level)


# --- Save/load ---------------------------------------------------------------
# Host-only state for save games (SaveGame). Generic: every script variable of the simulation
# and of each subsystem (CreatureAI, HeroAI, Combat, Spells, Traps, Raids, MatchRules and any
# added later) is saved through SaveCodec, so new fields are picked up without changes here.
# A subsystem with its own save_data()/load_data() uses those instead.

const SAVE_SKIP := ["state", "keepers", "out_events"]


func save_data() -> Dictionary:
	var systems := {}
	for p: Dictionary in get_script().get_script_property_list():
		var v: Variant = get(p["name"])
		if v is RefCounted and not v is GameState and not v is RandomNumberGenerator and (v as Object).get_script():
			systems[p["name"]] = v.save_data() if (v as Object).has_method("save_data") else SaveCodec.dump(v)
	var ks := []
	for f: int in keepers:
		ks.append([f, keepers[f].level, SaveCodec.dump(keepers[f])])
	return {"sim": SaveCodec.dump(self, SAVE_SKIP), "systems": systems, "keepers": ks}


## Restore into a simulation freshly built on the saved GameState. Keepers first (building one
## lays out its plots), then the subsystems, then our own fields (the rng last of all).
func load_data(d: Dictionary) -> void:
	keepers.clear()
	for k: Array in d.get("keepers", []):
		var kai := KeeperAI.new(self, int(k[0]), int(k[1]))
		SaveCodec.restore(kai, k[2], state)
		keepers[int(k[0])] = kai
	var systems: Dictionary = d.get("systems", {})
	for n: String in systems:
		var v: Variant = get(n)
		if not v is Object:
			continue
		if (v as Object).has_method("load_data"):
			v.load_data(systems[n])
		else:
			SaveCodec.restore(v, systems[n], state)
	SaveCodec.restore(self, d.get("sim", {}), state, SAVE_SKIP)
