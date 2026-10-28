class_name KeeperAI
extends RefCounted
## Host-only: a rival keeper run by the computer.
##
## It plays by the same rules as a human: it reads the host state and only ever issues
## Simulation commands (queue_command), which the simulation validates like any other. It runs
## at the end of a simulation step, so its commands apply at the start of the next one against
## exactly the state it looked at (sim.rejected counts any that change nothing).
##
## What it does:
##  - Digging: a tunnel to its starter portal, room plots in a ring around the heart, then the
##    nearest gold veins one after the other (a Dijkstra "dig search" that prefers open floor
##    and gold, avoids rock, lava and cliffs). It keeps only a few marks per imp outstanding,
##    so imps also get round to claiming.
##  - Rooms: Treasury, Lair, Break Room, then Training Room, Library and Workshop, built row by
##    row on claimed plot tiles, then grown (Lair with the staff, Treasury when gold piles up).
##    It keeps the next wage bill in reserve.
##  - Imps: summoned whenever it has the souls, up to a target that grows with its territory.
##  - Defence: heroes or enemy creatures in or next to its territory are threats; it picks up
##    healthy fighters from elsewhere and drops them next to the threat, and rescues knocked-out
##    staff (picks them up and drops them by the heart).
##  - War: once it has enough fit, trained fighters it digs a tunnel towards the nearest (Hard:
##    the weakest) enemy keeper; when its claimed territory reaches close to the enemy, it drops
##    a strike force there. Dropped near enemy territory, fighters raid the enemy Heart (Raids).
##  - Now and then it slaps an idle imp or a loafing, happy recruit.
##  - Normal and Hard plant the Rally Flag next to the enemy Boss when a strike goes in (every fit
##    fighter marches, the dropped strike force leads), and take it down again after a while or
##    when the branch is threatened at home. They pick their knocked-out staff off no-man's land
##    (Hard also snatches them back from a rival's HR booth or Lair after a while), mine gem seams
##    once the gold runs out (and from the start in a mining race), and size the Conference Room and
##    HR Office to hire Middle Managers and Legal Counsel.
## COMBAT: a rival persona (Rivals.STRATEGY, set_persona) changes how it plays: the Turtle fortifies
## and attacks late, the Rusher raids early with what it has, the Poacher guards your knocked-out
## staff for its imps and runs a big HR Office, the Schemer casts battle spells and plants its flag
## where you are weakest. Its aggression and raid size follow Rivals.pressure().
## Difficulty (Level) sets the reaction time, how big and how quickly it builds, how many imps
## it keeps, when and how hard it attacks, and how sloppy its planning is.

enum Level { EASY, NORMAL, HARD }
const LEVEL_NAMES: Array[String] = ["easy", "normal", "hard"]
const LEVEL_TITLES: Array[String] = ["Easy", "Normal", "Hard"]

const MIN := 60 * Defs.TICK_RATE

## react: ticks between looks at threats (also the pick-up to drop delay)
## plan: ticks between economy and war decisions; sloppy: chance a planning step is skipped
## imps / max_imps: imps it keeps (one more per IMP_TILES owned tiles); marks: dig marks per imp
## order: rooms it builds, in order, as [room, tiles]
## attack_at: earliest attack; prep: how much earlier it starts tunnelling
## attack_size / attack_level: the strike force it waits for (the level demand lapses after
## patience); regroup: time between attack waves; defend: defenders sent per threat
## rescue: picks up knocked-out staff; slap: ticks between slaps; weakest: targets the weakest keeper
## war_rush: marks the whole war tunnel at once (else it is dug a few marks per imp at a time)
const TUNING := {
	Level.EASY: {
		"react": 70, "plan": 120, "sloppy": 0.3, "imps": 5, "max_imps": 8, "marks": 2,
		"order": [[Defs.Room.TREASURY, 6], [Defs.Room.LAIR, 5], [Defs.Room.BREAK_ROOM, 5], [Defs.Room.LIBRARY, 5],
			[Defs.Room.WORKSHOP, 5], [Defs.Room.TRAINING, 5], [Defs.Room.LAIR, 10], [Defs.Room.TREASURY, 12]],
		"attack_at": 18 * MIN, "prep": 3 * MIN, "attack_size": 4, "attack_level": 3, "patience": 6 * MIN,
		"regroup": 8 * MIN, "defend": 0.6, "rescue": false, "slap": 90 * Defs.TICK_RATE, "weakest": false,
		"war_rush": false,
	},
	Level.NORMAL: {
		"react": 30, "plan": 60, "sloppy": 0.1, "imps": 8, "max_imps": 12, "marks": 3,
		"order": [[Defs.Room.TREASURY, 9], [Defs.Room.LAIR, 10], [Defs.Room.BREAK_ROOM, 8], [Defs.Room.TRAINING, 10],
			[Defs.Room.LIBRARY, 8], [Defs.Room.WORKSHOP, 8], [Defs.Room.LAIR, 16], [Defs.Room.TREASURY, 16],
			[Defs.Room.BREAK_ROOM, 12], [Defs.Room.TRAINING, 16]],
		"attack_at": 13 * MIN, "prep": 3 * MIN, "attack_size": 6, "attack_level": 2, "patience": 4 * MIN,
		"regroup": 5 * MIN, "defend": 1.0, "rescue": true, "slap": 45 * Defs.TICK_RATE, "weakest": false,
		"war_rush": true,
	},
	Level.HARD: {
		"react": 12, "plan": 30, "sloppy": 0.0, "imps": 10, "max_imps": 16, "marks": 3,
		"order": [[Defs.Room.TREASURY, 10], [Defs.Room.LAIR, 10], [Defs.Room.BREAK_ROOM, 10], [Defs.Room.TRAINING, 10],
			[Defs.Room.WORKSHOP, 8], [Defs.Room.LIBRARY, 8], [Defs.Room.LAIR, 20], [Defs.Room.TRAINING, 20],
			[Defs.Room.TREASURY, 20], [Defs.Room.BREAK_ROOM, 16]],
		"attack_at": 7 * MIN, "prep": 3 * MIN, "attack_size": 5, "attack_level": 2, "patience": 3 * MIN,
		"regroup": 150 * Defs.TICK_RATE, "defend": 1.5, "rescue": true, "slap": 25 * Defs.TICK_RATE, "weakest": true,
		"war_rush": true,
	},
}

## Rooms part: the newer rooms each level builds after its usual order, as [room, tiles].
## Server Rooms stay small enough to run cool (Defs.SERVER_COOLED) without IT Support. Hard plays
## to close branches fast and skips the HR Office: two HR Offices turn a war into a long trade of
## poached fighters.
## Content: the Conference Room and HR Office are built big enough to attract a Middle Manager and
## Legal Counsel (Defs "attract"); Hard runs the HR Office too now that it rescues its own captives.
const OFFICE_ORDER := {
	Level.EASY: [[Defs.Room.CONFERENCE, 4]],
	Level.NORMAL: [[Defs.Room.CONFERENCE, 10], [Defs.Room.HR_OFFICE, 10], [Defs.Room.RECYCLING, 4]],
	Level.HARD: [[Defs.Room.CONFERENCE, 10], [Defs.Room.HR_OFFICE, 10], [Defs.Room.RECYCLING, 5], [Defs.Room.SERVER, 5]],
}
## Content: per level, how long a planted Rally Flag stays up (0: Easy never plants one), how many
## gem seam tiles it keeps marked, whether it picks its knocked-out staff off no-man's land, and how
## long they must have lain on enemy ground (being headhunted) before it snatches them back (-1: never),
## and how many worn-out fighters (hurt or tired) at home make a Coffee Break worth it (0: never).
const CONTENT_TUNING := {
	Level.EASY: {"rally": 0, "gems": 1, "fetch": false, "fetch_enemy": -1, "coffee": 0},
	Level.NORMAL: {"rally": 100 * Defs.TICK_RATE, "gems": 2, "fetch": true, "fetch_enemy": -1, "coffee": 4},
	Level.HARD: {"rally": 120 * Defs.TICK_RATE, "gems": 3, "fetch": true, "fetch_enemy": 12 * Defs.TICK_RATE, "coffee": 3},
}

const IMP_TILES := 40
## Content: the Treasury stops growing here, however much gold piles up.
const TREASURY_CAP := 30
## Threats: enemies standing on the keeper's territory, or this close (Chebyshev) to its heart.
## Enemy imps only count near the heart (border squabbles over floor tiles don't).
const HEART_GUARD := 6
const IMP_GUARD := 9
const CLUSTER_RADIUS := 6
## Gold veins this close to an enemy heart are left alone.
const ENEMY_KEEP_OUT := 14
const NO_GOLD_RETRY := 60 * Defs.TICK_RATE
const FAR := 0x3fffffff
## Dig search costs per tile entered.
const COST_OPEN := 1
const COST_EARTH := 3
const COST_GOLD := 2
const COST_OWN_WALL := 6
const COST_ENEMY_WALL := 14

var sim: Simulation
var state: GameState
var f := 0
var level := Level.NORMAL
var tune: Dictionary

## Room plots around the heart: {rows: [[a, b], ...] (inner to outer), room: Defs.Room}
var plots: Array[Dictionary] = []
## Dig projects: {kind: String, tiles: Array[Vector2i]} in priority order.
var projects: Array[Dictionary] = []
## Creature id -> tile to drop it on once it is in the hand.
var drop_plan: Dictionary = {}
## Keeper it is at war with, and the tick of its next attack wave.
var war_target := -1
var next_attack := 0
var attacks := 0
var _next_react := 0
var _next_plan := 0
var _next_slap := 0
var _no_gold_until := 0
var _portal_done := false
var _war_tunnel_at := -FAR
## Content: when the planted Rally Flag comes down again (-1: none planted by us).
var _flag_until := -1
## Content: creature id -> tick it was first seen knocked out on enemy ground.
var _down_since: Dictionary = {}
## Content: the starter portal the first tunnel leads to, until it is claimed.
var _portal_at := Vector2i(-1, -1)
## COMBAT: the rival persona (Rivals.PERSONAS key, "" none), and what our planted flag is for
## ("raid", "poach"); the creature a poach flag guards.
var persona := ""
## QA: spell -> the tick we last queued a cast of it (_can_cast).
var _cast_tick: Dictionary = {}
var _flag_kind := "raid"
var _poach_id := -1


func _init(simulation: Simulation, faction: int, lvl: int) -> void:
	sim = simulation
	state = sim.state
	f = faction
	level = clampi(lvl, Level.EASY, Level.HARD) as Level
	tune = (TUNING[level] as Dictionary).duplicate()
	tune.merge(CONTENT_TUNING[level])
	next_attack = tune["attack_at"]
	_next_react = state.tick + 1 + f * 3
	_next_plan = state.tick + 2 + f * 7
	_next_slap = state.tick + int(tune["slap"])
	_make_plots()


static func level_from_name(n: String) -> int:
	var i := LEVEL_NAMES.find(n.to_lower())
	return i if i >= 0 else Level.NORMAL


func tick() -> void:
	var me := state.factions[f]
	if not me.alive:
		return
	var t := state.tick
	if t >= _next_react:
		_next_react = t + int(tune["react"])
		_react()
	if t >= _next_plan:
		_next_plan = t + int(tune["plan"])
		if sim.rng.randf() >= float(tune["sloppy"]):
			_plan()


func _cmd(cmd: Dictionary) -> void:
	if int(cmd.get("c", -1)) == Simulation.Cmd.CAST and not cmd.get("off", false):
		_cast_tick[int(cmd.get("s", -1))] = state.tick  # QA: see _can_cast
	sim.queue_command(f, cmd)


# --- Reacting: drops, threats, rescues -----------------------------------------------

func _react() -> void:
	var me := state.factions[f]
	if not me.hand.is_empty():
		_drop_all()
		return
	var threats := _threats()
	_keep_flag(threats)
	if threats.is_empty():
		_fetch_captives()
		return
	# Deal with the threat closest to the heart first.
	var heart := me.heart
	threats.sort_custom(func(a: Creature, b: Creature) -> bool:
		var da := CreatureAI.cheb(a.tile, heart)
		var db := CreatureAI.cheb(b.tile, heart)
		return da < db or (da == db and a.id < b.id))
	var lead: Creature = threats[0]
	var power := 0.0
	for c in threats:
		if CreatureAI.cheb(c.tile, lead.tile) <= CLUSTER_RADIUS:
			power += _threat_power(c)
	var near := 0
	var free: Array[Creature] = []
	var downed: Array[Creature] = []
	for c: Creature in state.creatures.values():
		if c.faction != f:
			continue
		var d := CreatureAI.cheb(c.tile, lead.tile)
		if c.state == Defs.CState.DOWN:
			if d <= CLUSTER_RADIUS + 2 and int(Defs.cprop(c.kind, "wage", 0)) > 0:
				downed.append(c)
			continue
		if c.state == Defs.CState.HELD or not Raids.is_fighter(c.kind):
			continue
		if d <= CLUSTER_RADIUS:
			near += 1
		elif c.hp * 10 >= Defs.max_hp(c.kind, c.level) * 6 and c.state != Defs.CState.FIGHT:
			free.append(c)
	var room_in_hand := Defs.HAND_CAPACITY
	if tune["rescue"]:
		var safe := _safe_spot()
		for c in downed:
			if room_in_hand <= 0 or safe.x < 0:
				break
			if CreatureAI.cheb(c.tile, safe) <= 3:
				continue
			_pick(c, safe)
			room_in_hand -= 1
	var want := ceili(power * float(tune["defend"])) - near
	if want <= 0 or free.is_empty():
		return
	var spots := _spots_near(lead.tile, 1, 3)
	if spots.is_empty():
		return
	free.sort_custom(func(a: Creature, b: Creature) -> bool:
		return a.level > b.level or (a.level == b.level and a.id < b.id))
	var n := 0
	for c in free:
		if n >= want or room_in_hand <= 0:
			break
		_pick(c, spots[n % spots.size()])
		n += 1
		room_in_hand -= 1


func _pick(c: Creature, to: Vector2i) -> void:
	drop_plan[c.id] = to
	_cmd({"c": Simulation.Cmd.PICKUP, "id": c.id})


## Drop everything in the hand where it was meant to go (last picked up first).
func _drop_all() -> void:
	var me := state.factions[f]
	var fallback := _safe_spot()
	if not _droppable(fallback):
		var any := _spots_near(me.heart, 1, 12)
		fallback = any[0] if not any.is_empty() else fallback
	for k in range(me.hand.size() - 1, -1, -1):
		var id := me.hand[k]
		var to: Vector2i = drop_plan.get(id, fallback)
		if not _droppable(to):
			to = fallback
		if not _droppable(to):
			return
		_cmd({"c": Simulation.Cmd.DROP, "p": to})
	drop_plan.clear()


func _droppable(p: Vector2i) -> bool:
	var g := state.grid
	return g.in_bounds(p) and g.is_walkable(p) and g.is_owned_by(p, f)


func _threat_power(c: Creature) -> float:
	if Defs.is_hero(c.kind):
		return 2.0 if c.kind == Defs.Creature.PALADIN else (0.5 if c.kind == Defs.Creature.CHERUB else 1.0)
	if Defs.creature_prop(c.kind, "worker"):
		return 0.5
	return 1.0 + 0.15 * (c.level - 1)


## Enemy creatures (heroes or other keepers') in this keeper's territory or near its heart.
func _threats() -> Array[Creature]:
	var out: Array[Creature] = []
	var g := state.grid
	var heart := state.factions[f].heart
	for c: Creature in state.creatures.values():
		if c.faction == f or c.state == Defs.CState.HELD or c.state == Defs.CState.DOWN or c.state == Defs.CState.CARRIED:
			continue
		# Content: sleeping neutrals (walk-in applicants, dozing ex-employees and outpost guards) are
		# no threat, or a claimed ruin would keep the keeper on the defensive for ever.
		if c.faction == Defs.NEUTRAL and (c.state == Defs.CState.SLEEP or not sim.explore.is_combatant(c)):
			continue
		# ...but awake ones that guard a spot close to our territory pick off our staff: deal with them.
		if c.faction == Defs.NEUTRAL and _territory_within(c.tile, 3):
			out.append(c)
			continue
		var d := CreatureAI.cheb(c.tile, heart)
		if CreatureAI.is_coward(c.kind) and not Defs.is_hero(c.kind):
			if d <= IMP_GUARD:
				out.append(c)
		elif d <= HEART_GUARD or g.owner[g.idx(c.tile)] == f + 1:
			out.append(c)
	return out


## Own walkable tiles between rmin and rmax (Chebyshev) of p, nearest to (rmin + rmax) / 2 first.
func _spots_near(p: Vector2i, rmin: int, rmax: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var mid := (rmin + rmax) / 2
	for k in rmax - rmin + 1:
		# mid, mid - 1, mid + 1, ...
		var r := mid + (k + 1) / 2 * (1 if k % 2 == 0 else -1)
		if r < rmin or r > rmax:
			continue
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var q := p + Vector2i(dx, dy)
				if _droppable(q):
					out.append(q)
	return out


## A tile next to the heart to put rescued staff on.
func _safe_spot() -> Vector2i:
	var h := state.factions[f].heart
	for d in [Vector2i(0, 2), Vector2i(2, 0), Vector2i(0, -2), Vector2i(-2, 0), Vector2i(1, 1), Vector2i(-1, -1)]:
		if _droppable(h + d):
			return h + d
	var s := _spots_near(h, 1, 4)
	return s[0] if not s.is_empty() else Vector2i(-1, -1)


# --- Planning: imps, digging, rooms, war, slaps --------------------------------------

func _plan() -> void:
	# Both spend souls, and commands only apply next step: one or the other per plan.
	# (COMBAT: the persona's own moves come first: spells, traps, poaching.)
	if not _persona_plan() and not _summon():
		_coffee()
	_war()
	_dig()
	_build()
	_slap()


func _my_creatures() -> Array[Creature]:
	var out: Array[Creature] = []
	for c: Creature in state.creatures.values():
		if c.faction == f:
			out.append(c)
	return out


## Summon an imp when it wants more and has the souls. True if it did.
func _summon() -> bool:
	var me := state.factions[f]
	var imps := state.count_creatures(f, Defs.Creature.IMP)
	var want := mini(int(tune["imps"]) + sim.owned_count[f] / IMP_TILES, int(tune["max_imps"]))
	# Content: at war, keep the souls for a Rally Flag.
	var keep := int(Defs.spell_prop(Defs.Spell.MEETING, "souls", 0)) if war_target >= 0 and int(_ct("rally")) > 0 else 0
	if imps >= want or me.souls < Defs.summon_imp_cost(imps) + keep:
		return false
	var h := me.heart
	for d in Grid.DIRS8:
		if _droppable(h + d):
			_cmd({"c": Simulation.Cmd.SUMMON_IMP, "p": h + d})
			return true
	return false


func _slap() -> void:
	var every := int(tune["slap"])
	if every <= 0 or state.tick < _next_slap:
		return
	_next_slap = state.tick + every
	var options: Array[Creature] = []
	for c in _my_creatures():
		# QA: not one we are picking up this very tick (the pickup applies first; slapping a
		# creature in the hand is rejected).
		if c.state != Defs.CState.IDLE or state.tick < c.slapped_until or drop_plan.has(c.id):
			continue
		if Defs.creature_prop(c.kind, "worker") or (Defs.creature_prop(c.kind, "needs") and c.mood >= 70):
			options.append(c)
	if not options.is_empty():
		_cmd({"c": Simulation.Cmd.SLAP, "id": options[sim.rng.randi_range(0, options.size() - 1)].id})


## Wages due at the next payday (plus what is owed), kept in reserve.
func _reserve() -> int:
	var n := 150
	for c in _my_creatures():
		n += int(Defs.cprop(c.kind, "wage", 0)) + c.owed
	return n


# --- Digging ------------------------------------------------------------------------

func _dig() -> void:
	var g := state.grid
	# Drop finished projects.
	var keep: Array[Dictionary] = []
	for p in projects:
		for q: Vector2i in p["tiles"]:
			if Defs.is_diggable(g.get_kind(q)):
				keep.append(p)
				break
	projects = keep
	if not _portal_done:
		_portal_done = true
		_add_tunnel("portal", func(i: int) -> bool: return g.kind[i] == Defs.Tile.PORTAL and g.owner[i] == 0, FAR)
		for p in projects:
			if p["kind"] == "portal":
				_portal_at = _portal_end(p["tiles"])
	if not _has_project("plot"):
		for plot in plots:
			var tiles: Array[Vector2i] = []
			for row: Array in plot["rows"]:
				for q in _rect_tiles(row[0], row[1]):
					if Defs.is_diggable(g.get_kind(q)) and g.get_kind(q) != Defs.Tile.GEM:
						tiles.append(q)
			if not tiles.is_empty():
				projects.append({"kind": "plot", "tiles": tiles})
				break
	var me := state.factions[f]
	if not _has_project("gold") and state.tick >= _no_gold_until and me.gold < sim.gold_capacity(f) * 0.9:
		if not _add_gold_project():
			_no_gold_until = state.tick + NO_GOLD_RETRY
	_gems()
	# Keep a few marks per imp outstanding, in project priority order.
	var imps := state.count_creatures(f, Defs.Creature.IMP)
	var budget := maxi(6, imps * int(tune["marks"])) - sim.mark_count[f]
	# Content: imps dig before they claim, so once the portal tunnel is dug no new marks go out
	# until they have claimed their way to the portal (else hiring waits on luck).
	if _portal_at.x >= 0:
		if g.get_owner(_portal_at) >= 0 or g.get_kind(_portal_at) != Defs.Tile.PORTAL:
			_portal_at = Vector2i(-1, -1)
		elif not _has_project("portal"):
			return
	if budget <= 0:
		return
	var order := ["war", "portal", "gold", "plot"] if me.gold < _reserve() + 400 else ["war", "portal", "plot", "gold"]
	# At war the imps dig the tunnel (all of it at once) and claim it before anything else,
	# unless money is short.
	var at_war := _has_project("war")
	if at_war:
		if tune["war_rush"]:
			budget = FAR
		order = ["war", "gold"] if me.gold < _reserve() + 400 else ["war"]
	# A tile can be in two projects (a plot and a tunnel): mark it once.
	var marked := {}
	order.append("gem")
	for kind in order:
		for p in projects:
			if p["kind"] != kind:
				continue
			for q: Vector2i in p["tiles"]:
				if budget <= 0:
					return
				var i := g.idx(q)
				if Defs.is_diggable(g.kind[i]) and (g.marks[i] & (1 << f)) == 0 and not marked.has(i):
					marked[i] = true
					_cmd({"c": Simulation.Cmd.MARK_DIG, "a": q, "b": q, "on": true})
					budget -= 1


func _has_project(kind: String) -> bool:
	for p in projects:
		if p["kind"] == kind:
			return true
	return false


func _add_gold_project() -> bool:
	var g := state.grid
	var enemies: Array[Vector2i] = []
	for o in state.factions:
		if o.id != f and o.alive:
			enemies.append(o.heart)
	var ok := func(i: int) -> bool:
		if g.kind[i] != Defs.Tile.GOLD or (g.marks[i] & (1 << f)) != 0:
			return false
		var p := g.pos(i)
		for e in enemies:
			if CreatureAI.cheb(p, e) < ENEMY_KEEP_OUT:
				return false
		return true
	var path := _dig_search(ok, FAR)
	if path.is_empty():
		return false
	var tiles: Array[Vector2i] = []
	for i in path:
		if Defs.is_diggable(g.kind[i]):
			tiles.append(g.pos(i))
	# The rest of the vein (4-connected), a dozen tiles at most.
	var vein := [path[path.size() - 1]]
	var seen := {path[path.size() - 1]: true}
	var k := 0
	while k < vein.size() and vein.size() < 12:
		var p := g.pos(vein[k])
		k += 1
		for d in Grid.DIRS4:
			var q := p + d
			if g.in_bounds(q) and not seen.has(g.idx(q)) and g.get_kind(q) == Defs.Tile.GOLD:
				seen[g.idx(q)] = true
				vein.append(g.idx(q))
				tiles.append(q)
	projects.append({"kind": "gold", "tiles": tiles})
	return true


## Add a dig project along the cheapest dig path to the nearest tile matching goal.
func _add_tunnel(kind: String, goal: Callable, max_cost: int) -> bool:
	var path := _dig_search(goal, max_cost)
	if path.is_empty():
		return false
	var g := state.grid
	var tiles: Array[Vector2i] = []
	for i in path:
		if Defs.is_diggable(g.kind[i]):
			tiles.append(g.pos(i))
	if tiles.is_empty():
		return false
	projects.append({"kind": kind, "tiles": tiles})
	return true


## Dijkstra (bucket queue) from every walkable tile of the keeper's territory over
## 4-neighbours: open floor is cheap, gold cheaper than earth, reinforced walls expensive;
## rock, lava, hearts and cliffs (more than Defs.MAX_STEP levels) block. Returns the tile
## indices of the cheapest path to the nearest tile where goal(i) holds (source excluded),
## or [] when there is none within max_cost.
func _dig_search(goal: Callable, max_cost: int) -> PackedInt32Array:
	var g := state.grid
	var w := g.width
	var n := w * g.height
	var dist := PackedInt32Array()
	dist.resize(n)
	dist.fill(FAR)
	var parent := PackedInt32Array()
	parent.resize(n)
	parent.fill(-1)
	var cost := PackedInt32Array()
	cost.resize(n)
	var own := f + 1
	for i in n:
		var k := g.kind[i]
		if Defs.is_walkable_kind(k):
			cost[i] = COST_OPEN
		elif k == Defs.Tile.GOLD:
			cost[i] = COST_GOLD
		elif k == Defs.Tile.EARTH:
			var o := g.owner[i]
			cost[i] = COST_EARTH if o == 0 else (COST_OWN_WALL if o == own else COST_ENEMY_WALL)
		elif k == Defs.Tile.GEM:
			# Gem seams never dig through: only ever a destination (_gems).
			cost[i] = COST_GOLD if goal.call(i) else -1
		else:
			cost[i] = -1
	const NB := COST_ENEMY_WALL + 1
	var buckets: Array[PackedInt32Array] = []
	buckets.resize(NB)
	var pending := 0
	for i in n:
		if g.owner[i] == own and Defs.is_walkable_kind(g.kind[i]):
			dist[i] = 0
			buckets[0].append(i)
			pending += 1
	var dxs := PackedInt32Array([0, 1, 0, -1])
	var dys := PackedInt32Array([-1, 0, 1, 0])
	var cur := 0
	var found := -1
	while pending > 0 and cur <= max_cost and found < 0:
		var bi := cur % NB
		var bucket := buckets[bi]
		buckets[bi] = PackedInt32Array()
		pending -= bucket.size()
		for qi in bucket:
			if dist[qi] != cur:
				continue
			if cur > 0 and goal.call(qi):
				found = qi
				break
			var qx := qi % w
			var qy := qi / w
			var qe := int(g.elev[qi])
			for di in 4:
				var px := qx + dxs[di]
				var py := qy + dys[di]
				if px < 0 or py < 0 or px >= w or py >= g.height:
					continue
				var pi := py * w + px
				var c := cost[pi]
				if c < 0 or absi(int(g.elev[pi]) - qe) > Defs.MAX_STEP:
					continue
				var nd := cur + c
				if nd < dist[pi]:
					dist[pi] = nd
					parent[pi] = qi
					buckets[nd % NB].append(pi)
					pending += 1
		cur += 1
	var out := PackedInt32Array()
	var i := found
	while i >= 0 and dist[i] > 0:
		out.append(i)
		i = parent[i]
	out.reverse()
	return out


static func _rect_tiles(a: Vector2i, b: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for y in range(mini(a.y, b.y), maxi(a.y, b.y) + 1):
		for x in range(mini(a.x, b.x), maxi(a.x, b.x) + 1):
			out.append(Vector2i(x, y))
	return out


# --- Rooms --------------------------------------------------------------------------

## Plots in a ring around the 5x5 heart room: four sides (4 deep, 5 wide), then four corners
## (4x4). Each is split in rows from the heart outwards, so rooms grow away from the heart.
func _make_plots() -> void:
	var g := state.grid
	var h := state.factions[f].heart
	var toward := Vector2i(signi(g.width / 2 - h.x), signi(g.height / 2 - h.y))
	var sides: Array[Vector2i] = [Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1)]
	# The side facing the map centre carries the portal tunnel: use it last.
	sides.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		var da := a.x * toward.x + a.y * toward.y
		var db := b.x * toward.x + b.y * toward.y
		return da < db or (da == db and (a.x * 3 + a.y) < (b.x * 3 + b.y)))
	for s in sides:
		var rows := []
		var across := Vector2i(s.y, s.x)
		for depth in range(3, 7):
			rows.append([h + s * depth - across * 2, h + s * depth + across * 2])
		plots.append({"rows": rows, "room": Defs.Room.NONE})
	var corners: Array[Vector2i] = [Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)]
	corners.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		var da := a.x * toward.x + a.y * toward.y
		var db := b.x * toward.x + b.y * toward.y
		return da < db or (da == db and (a.x * 3 + a.y) < (b.x * 3 + b.y)))
	for c in corners:
		var rows := []
		for depth in range(3, 7):
			rows.append([h + Vector2i(c.x * depth, c.y * 3), h + Vector2i(c.x * depth, c.y * 6)])
		plots.append({"rows": rows, "room": Defs.Room.NONE})
	_add_office_plots(sides)
	for p in plots:
		for row: Array in p["rows"]:
			row[0] = _clamp_in(row[0])
			row[1] = _clamp_in(row[1])


func _clamp_in(p: Vector2i) -> Vector2i:
	var g := state.grid
	return Vector2i(clampi(p.x, 2, g.width - 3), clampi(p.y, 2, g.height - 3))


func _buildable(p: Vector2i) -> bool:
	var g := state.grid
	var i := g.idx(p)
	return g.kind[i] == Defs.Tile.FLOOR and g.owner[i] == f + 1 and g.room[i] == Defs.Room.NONE


## A plot row is built in one go once every tile in it is ready: returns the number of tiles
## to build now, or -1 while some are still to be dug or claimed.
func _row_ready(a: Vector2i, b: Vector2i, queued: Dictionary) -> int:
	var g := state.grid
	var n := 0
	for q in _rect_tiles(a, b):
		var i := g.idx(q)
		var k := g.kind[i]
		if (Defs.is_diggable(k) and k != Defs.Tile.GEM) or (k == Defs.Tile.FLOOR and g.owner[i] != f + 1):
			return -1
		if _buildable(q) and not queued.has(q):
			n += 1
	return n


func _build() -> void:
	var me := state.factions[f]
	var budget := me.gold - _reserve()
	# Grow the Treasury before the gold has nowhere to go.
	var full := me.gold >= sim.gold_capacity(f) * 0.85
	var queued := {}
	for entry: Array in tune["order"] + tune.get("office", OFFICE_ORDER[level]):
		var room: int = entry[0]
		var want: int = entry[1]
		# Campaign hook: only the rooms the mission offers.
		if not Objectives.allows(state, "rooms", room):
			continue
		if room == Defs.Room.TREASURY and full:
			# Content: up to a point. A Treasury that grows for ever only attracts goblins, who fill
			# every bed a fighter could have had (and make more gold to grow it with).
			want = maxi(want, mini(sim.rooms_of(f, room) + 6, TREASURY_CAP))
		elif room == Defs.Room.LAIR and want > 10:
			want = maxi(want, mini(_staff_count() + 3, Defs.MAX_RECRUITS))
		elif room == Defs.Room.BREAK_ROOM and want > 10:
			# Content: a seat and a snack for most of the staff, or the fighters go hungry.
			want = maxi(want, mini(_staff_count() * 3 / 4, 30))
		var have := sim.rooms_of(f, room)
		if have >= want:
			continue
		var cost: int = sim.mutators.room_cost(room)
		var waiting_for_gold := false
		var need := want - have
		for plot in _plots_for(room):
			var pending := false
			for row: Array in plot["rows"]:
				var n := _row_ready(row[0], row[1], queued)
				if n < 0:
					pending = true
					break
				if n == 0:
					continue
				if n * cost > budget:
					waiting_for_gold = true
					break
				plot["room"] = room
				for q in _rect_tiles(row[0], row[1]):
					queued[q] = true
				budget -= n * cost
				need -= n
				_cmd({"c": Simulation.Cmd.BUILD_ROOM, "a": row[0], "b": row[1], "r": room})
				if need <= 0:
					break
			# Rooms grow row by row: wait for the next row rather than start another plot.
			if need <= 0 or waiting_for_gold or pending:
				break
		# Rooms come in order: save up for this one before buying the next.
		if waiting_for_gold:
			return


## Plots this room may use: the ones it already has, then free ones.
func _plots_for(room: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for p in plots:
		if p["room"] == room:
			out.append(p)
	for p in plots:
		if p["room"] == Defs.Room.NONE:
			out.append(p)
			break
	return out


func _staff_count() -> int:
	var n := 0
	for c in _my_creatures():
		if int(Defs.cprop(c.kind, "wage", 0)) > 0:
			n += 1
	return n


# --- War ----------------------------------------------------------------------------

## Fighters fit for an attack: healthy, rested, fed and not grumpy.
func _ready_fighters() -> Array[Creature]:
	var out: Array[Creature] = []
	for c in _my_creatures():
		if not Raids.is_fighter(c.kind) or c.state == Defs.CState.HELD or c.state == Defs.CState.DOWN:
			continue
		# The creature rules' own bars (they go to bed below HEAL_BELOW, eat below FOOD_LOW): a fighter
		# between those and anything stricter would never count as fit, nor go and fix it.
		if c.hp < Defs.max_hp(c.kind, c.level) * Defs.HEAL_BELOW or c.energy < Defs.ENERGY_LOW + 5 \
				or c.food < Defs.FOOD_LOW or c.mood < 30:
			continue
		out.append(c)
	out.sort_custom(func(a: Creature, b: Creature) -> bool:
		return a.level > b.level or (a.level == b.level and a.id < b.id))
	return out


func _pick_target() -> int:
	var me := state.factions[f]
	var best := -1
	var best_score := FAR
	for o in state.factions:
		if o.id == f or not o.alive:
			continue
		var score := int((o.heart - me.heart).length())
		if tune["weakest"]:
			var fighters := 0
			for c: Creature in state.creatures.values():
				if c.faction == o.id and Raids.is_fighter(c.kind):
					fighters += 1
			score = fighters * 20 + o.heart_hp / 50 + score / 4
		if score < best_score:
			best_score = score
			best = o.id
	return best


func _war() -> void:
	var t := state.tick
	if t < int(tune["attack_at"]) - int(tune["prep"]):
		return
	var target := _pick_target()
	if target < 0:
		return
	if target != war_target:
		war_target = target
		_war_tunnel_at = -FAR
		projects = projects.filter(func(p: Dictionary) -> bool: return p["kind"] != "war")
	var stage := staging_tile(target)
	# Tunnel towards the enemy until the territory reaches it (retry now and then).
	if stage.x < 0 and not _has_project("war") and t >= _war_tunnel_at + 2 * MIN:
		_war_tunnel_at = t
		var g := state.grid
		var heart := state.factions[target].heart
		_add_tunnel("war", func(i: int) -> bool:
			return (g.owner[i] == target + 1 and Defs.is_walkable_kind(g.kind[i])) \
				or CreatureAI.cheb(g.pos(i), heart) <= 2, FAR)
	if t < next_attack or stage.x < 0 or not state.factions[f].hand.is_empty() or not _threats().is_empty():
		return
	var force := _ready_fighters()
	var size := _attack_size()  # COMBAT: scaled by the pressure on us
	var impatient := t >= int(tune["attack_at"]) + int(tune["patience"])
	# Wait for a full strike force; once patience runs out, half of one will do.
	if force.size() < size and not (impatient and force.size() * 2 >= size):
		# Content: a rival on its knees gets the flag anyway; everyone fit enough marches.
		if impatient and _beaten(target) and state.arsenal.rally_of(f).x < 0:
			_plant_flag(target)
			if _flag_until >= 0:
				attacks += 1
				next_attack = t + _regroup()
		return
	var levels := 0
	for c in force:
		levels += c.level
	if levels < int(tune["attack_level"]) * force.size() and not impatient:
		return
	var spots := _spots_near(stage, 0, 2)
	if spots.is_empty():
		return  # nowhere to put them down (yet): try again next plan
	_plant_flag(target)
	var n := 0
	for c in force:
		if n >= Defs.HAND_CAPACITY:
			break
		_pick(c, spots[n % spots.size()])
		n += 1
	attacks += 1
	next_attack = t + _regroup()


## An own walkable tile within Raids.RAID_RADIUS of the target's territory from which its
## Heart can be reached on foot, or (-1, -1).
func staging_tile(target: int) -> Vector2i:
	var g := state.grid
	var heart := state.factions[target].heart
	var seen := PackedByteArray()
	seen.resize(g.width * g.height)
	var queue: Array[Vector2i] = []
	for d in Grid.DIRS8:
		var q := heart + d
		if g.is_walkable(q):
			seen[g.idx(q)] = 1
			queue.append(q)
	var head := 0
	var near := PackedInt32Array()
	while head < queue.size():
		var p := queue[head]
		head += 1
		if g.is_owned_by(p, f):
			# QA (perf): the ring scan only where the target owns a floor tile in range at all.
			if near.is_empty():
				near = _territory_sat(target)
			if _sat_count(near, p, Raids.RAID_RADIUS - 1) > 0 \
					and sim.raids.enemy_territory_near(p, f, Raids.RAID_RADIUS - 1) == target:
				return p
		for d in Grid.DIRS8:
			var q := p + d
			if g.in_bounds(q) and seen[g.idx(q)] == 0 and g.is_walkable(q) and g.can_step(q, p):
				seen[g.idx(q)] = 1
				queue.append(q)
	return Vector2i(-1, -1)


## QA (perf): summed-area table of keeper o's walkable territory ((w+1) x (h+1), row-major), so
## staging_tile() can tell in O(1) whether any of it lies within r of a tile.
func _territory_sat(o: int) -> PackedInt32Array:
	var g := state.grid
	var w := g.width
	var w1 := w + 1
	var sat := PackedInt32Array()
	sat.resize(w1 * (g.height + 1))
	var own := o + 1
	for y in g.height:
		var row := 0
		for x in w:
			var i := y * w + x
			if g.owner[i] == own and Defs.is_walkable_kind(g.kind[i]):
				row += 1
			sat[(y + 1) * w1 + x + 1] = sat[y * w1 + x + 1] + row
	return sat


## Tiles counted in sat within Chebyshev distance r of p.
func _sat_count(sat: PackedInt32Array, p: Vector2i, r: int) -> int:
	var g := state.grid
	var w1 := g.width + 1
	var x0 := maxi(0, p.x - r)
	var y0 := maxi(0, p.y - r)
	var x1 := mini(g.width, p.x + r + 1)
	var y1 := mini(g.height, p.y + r + 1)
	return sat[y1 * w1 + x1] - sat[y0 * w1 + x1] - sat[y1 * w1 + x0] + sat[y0 * w1 + x0]


## One line for logs and tests.
func summary() -> String:
	var rooms := []
	for r in Defs.BUILDABLE_ROOMS:
		var n := sim.rooms_of(f, r)
		if n > 0:
			rooms.append("%s %d" % [Defs.room_prop(r, "name"), n])
	var war := ""
	if war_target >= 0:
		war = ", war on f%d (tunnel %s, stage %s)" % [war_target, _has_project("war"), staging_tile(war_target)]
	return "%s AI f%d: gold %d, imps %d, staff %d (%d fit), tiles %d, attacks %d, rooms [%s]%s" % [
		LEVEL_TITLES[level], f, state.factions[f].gold, state.count_creatures(f, Defs.Creature.IMP),
		_staff_count(), _ready_fighters().size(), sim.owned_count[f], attacks, ", ".join(rooms), war]


# --- Rooms part ---------------------------------------------------------------------------

## A second ring of plots beyond the four sides (3 rows deep), used last: room for the newer rooms
## (OFFICE_ORDER) once the inner ring is taken. Not on Easy, which builds few rooms.
func _add_office_plots(sides: Array[Vector2i]) -> void:
	if level == Level.EASY:
		return
	var h := state.factions[f].heart
	for s in sides:
		var rows := []
		var across := Vector2i(s.y, s.x)
		var inside := true
		for depth in range(8, 11):
			var row := [h + s * depth - across * 2, h + s * depth + across * 2]
			# Rows the map edge would squash onto each other are no plot at all.
			for q: Vector2i in row:
				inside = inside and q == _clamp_in(q)
			rows.append(row)
		if inside:
			plots.append({"rows": rows, "room": Defs.Room.NONE})


# --- Content: the Rally Flag, rescues off enemy ground, gem seams ---------------------------------

## Plant the Rally Flag next to the target's Boss (on a tile its fighters can walk to): every fit
## fighter marches there and raids him. Normal and Hard only, when the mission offers the flag.
func _plant_flag(target: int) -> void:
	if int(_ct("rally")) <= 0 or not _can_cast(Defs.Spell.MEETING):
		return
	var p := flag_tile(target)
	if p.x < 0:
		return
	_cmd({"c": Simulation.Cmd.CAST, "s": Defs.Spell.MEETING, "p": p})
	_flag_until = state.tick + int(_ct("rally"))
	_flag_kind = "raid"


## Take our flag down when its time is up, the target has fallen, or the branch is under attack
## at home (the fighters are needed there).
func _keep_flag(threats: Array[Creature]) -> void:
	var flag := state.arsenal.rally_of(f)
	if flag.x < 0:
		_flag_until = -1
		return
	if _flag_until < 0:
		return  # somebody else's flag (a human player sharing the keeper): leave it be
	if _flag_kind == "poach":
		_keep_poach_flag(threats)
		return
	var target := sim.spells.rival_boss_near(f, flag)
	var home := false
	for c in threats:
		if not Defs.creature_prop(c.kind, "worker") and CreatureAI.cheb(c.tile, state.factions[f].heart) <= HEART_GUARD + 4:
			home = true
	if state.tick >= _flag_until or target < 0 or home:
		_cmd({"c": Simulation.Cmd.CAST, "s": Defs.Spell.MEETING, "off": true})
		_flag_until = -1


func _can_cast(s: int) -> bool:
	var me := state.factions[f]
	# QA: a spell already cast this tick (its cooldown isn't in the state yet): the Poacher's flag
	# and a war flag in the same plan made the second cast a rejected command.
	if int(_cast_tick.get(s, -1)) == state.tick:
		return false
	return Objectives.allows(state, "spells", s) and state.arsenal.is_unlocked(f, s) \
		and state.tick >= state.arsenal.ready_at(f, s) and me.souls >= int(Defs.spell_prop(s, "souls", 0))


## A walkable tile three to five steps out from the target's Boss that its fighters can walk to from
## our territory, or (-1, -1). Walks out from the Boss like staging_tile.
func flag_tile(target: int) -> Vector2i:
	var g := state.grid
	var heart := state.factions[target].heart
	var dist := {}
	var queue: Array[Vector2i] = []
	for d in Grid.DIRS8:
		var q := heart + d
		if g.is_walkable(q):
			dist[q] = 1
			queue.append(q)
	var best := Vector2i(-1, -1)
	var head := 0
	var reaches_us := false
	while head < queue.size():
		var p := queue[head]
		head += 1
		if g.is_owned_by(p, f):
			reaches_us = true
			break
		if best.x < 0 and int(dist[p]) >= 4 and CreatureAI.cheb(p, heart) >= 3:
			best = p
		# COMBAT: the Schemer looks for the side of the Boss with the fewest defenders.
		elif tune.get("weak_side", false) and int(dist[p]) >= 3 and int(dist[p]) <= 6 and CreatureAI.cheb(p, heart) >= 3 \
				and _defenders_near(target, p) < _defenders_near(target, best):
			best = p
		for d in Grid.DIRS8:
			var q := p + d
			if g.in_bounds(q) and not dist.has(q) and g.is_walkable(q) and g.can_step(q, p):
				dist[q] = int(dist[p]) + 1
				queue.append(q)
	return best if reaches_us else Vector2i(-1, -1)


## Pick our knocked-out staff up: off no-man's land after a raid, and (Hard, once they have lain
## there a while) off enemy ground: out of a rival's HR booth or Lair, or off a rival imp's shoulder.
## _drop_all puts them down at home.
func _fetch_captives() -> void:
	if not _ct("fetch"):
		return
	var me := state.factions[f]
	var room := Defs.HAND_CAPACITY - me.hand.size()
	var safe := _safe_spot()
	if room <= 0 or safe.x < 0:
		return
	var g := state.grid
	var ids := state.creatures.keys()
	ids.sort()
	var n := 0
	var seen := {}
	for id: int in ids:
		var c: Creature = state.creatures[id]
		if c.faction != f or int(Defs.cprop(c.kind, "wage", 0)) <= 0 \
				or not (c.state == Defs.CState.DOWN or c.state == Defs.CState.CARRIED):
			continue
		var o := g.owner[g.idx(c.tile)] - 1
		if o == f:
			continue  # at home: our imps take it to bed
		if o >= 0:
			# Enemy ground: being headhunted. Hard snatches it back once it has noticed.
			seen[id] = true
			if not _down_since.has(id):
				_down_since[id] = state.tick
			var after := int(_ct("fetch_enemy"))
			if after < 0 or state.tick - int(_down_since[id]) < after:
				continue
		_pick(c, safe)
		n += 1
		if n >= mini(room, 3):
			break
	for id: int in _down_since.keys():
		if not seen.has(id):
			_down_since.erase(id)


## Gem seams: once the gold veins run dry (or from the start when the mission is a mining race) keep
## a few gem tiles marked; the imps mine them for ever. Unmarked again when the treasury is full.
func _gems() -> void:
	var g := state.grid
	var me := state.factions[f]
	var full := me.gold >= sim.gold_capacity(f) * 0.95
	var marked: Array[Vector2i] = []
	for p in projects:
		if p["kind"] == "gem":
			for q: Vector2i in p["tiles"]:
				if g.get_kind(q) == Defs.Tile.GEM:
					marked.append(q)
	if full:
		for q in marked:
			if g.is_marked_by(q, f):
				_cmd({"c": Simulation.Cmd.MARK_DIG, "a": q, "b": q, "on": false})
		projects = projects.filter(func(p: Dictionary) -> bool: return p["kind"] != "gem")
		return
	var want := int(_ct("gems"))
	if marked.size() >= want or (_has_project("gold") and not _racing()):
		return
	var path := _dig_search(func(i: int) -> bool:
		return g.kind[i] == Defs.Tile.GEM and (g.marks[i] & (1 << f)) == 0 and not g.pos(i) in marked, 60)
	if path.is_empty():
		return
	var tiles: Array[Vector2i] = []
	for i in path:
		if Defs.is_diggable(g.kind[i]):
			tiles.append(g.pos(i))
	projects.append({"kind": "gem", "tiles": tiles})


## The portal at the end of a portal tunnel (next to its last tile), or (-1, -1).
func _portal_end(tiles: Array) -> Vector2i:
	var g := state.grid
	if tiles.is_empty():
		return Vector2i(-1, -1)
	var last: Vector2i = tiles[tiles.size() - 1]
	for d in Grid.DIRS8:
		var q: Vector2i = last + d
		if g.in_bounds(q) and g.get_kind(q) == Defs.Tile.PORTAL and g.get_owner(q) < 0:
			return q
	for d in range(2, 4):
		for dy in range(-d, d + 1):
			for dx in range(-d, d + 1):
				var q: Vector2i = last + Vector2i(dx, dy)
				if g.in_bounds(q) and g.get_kind(q) == Defs.Tile.PORTAL and g.get_owner(q) < 0:
					return q
	return Vector2i(-1, -1)


## Coffee Break on the biggest cluster of worn-out fighters at home (in the Lair, usually), when the
## souls can be spared (a Rally Flag's worth stays in reserve): they are fit for the next strike sooner.
func _coffee() -> void:
	var need := int(_ct("coffee"))
	var cost := int(Defs.spell_prop(Defs.Spell.COFFEE, "souls", 0))
	if need <= 0 or not _can_cast(Defs.Spell.COFFEE) \
			or state.factions[f].souls < cost + int(Defs.spell_prop(Defs.Spell.MEETING, "souls", 0)):
		return
	var g := state.grid
	var worn: Array[Creature] = []
	for c in _my_creatures():
		if Raids.is_fighter(c.kind) and c.state != Defs.CState.HELD and c.state != Defs.CState.DOWN \
				and c.state != Defs.CState.CARRIED and g.is_owned_by(c.tile, f) \
				and (c.hp < Defs.max_hp(c.kind, c.level) * 0.6 or c.energy < Defs.ENERGY_LOW + 10):
			worn.append(c)
	if worn.size() < need:
		return
	var r: int = Defs.spell_prop(Defs.Spell.COFFEE, "radius", 3)
	var best := Vector2i(-1, -1)
	var best_n := need - 1
	for c in worn:
		if not g.is_walkable(c.tile):
			continue
		var n := 0
		for o in worn:
			if CreatureAI.cheb(o.tile, c.tile) <= r:
				n += 1
		if n > best_n:
			best_n = n
			best = c.tile
	if best.x >= 0:
		_cmd({"c": Simulation.Cmd.CAST, "s": Defs.Spell.COFFEE, "p": best})


## A CONTENT_TUNING value (from tune, which a save from before these keys existed lacks).
func _ct(key: String) -> Variant:
	return tune.get(key, CONTENT_TUNING[level][key])


## Is any of our open territory within r tiles (Chebyshev) of p?
func _territory_within(p: Vector2i, r: int) -> bool:
	var g := state.grid
	for dy in range(-r, r + 1):
		for dx in range(-r, r + 1):
			var q := p + Vector2i(dx, dy)
			if g.in_bounds(q) and g.owner[g.idx(q)] == f + 1 and not Defs.is_solid(g.kind[g.idx(q)]):
				return true
	return false


## Has keeper o been beaten down: at most half our fighters on their feet, or no imps to speak of?
func _beaten(o: int) -> bool:
	var theirs := 0
	var ours := 0
	for c: Creature in state.creatures.values():
		if not Raids.is_fighter(c.kind) or c.state == Defs.CState.DOWN or c.state == Defs.CState.CARRIED:
			continue
		if c.faction == o:
			theirs += 1
		elif c.faction == f:
			ours += 1
	return ours >= 2 and (theirs * 2 <= ours or state.count_creatures(o, Defs.Creature.IMP) <= 1)


## The mission is a race to mine gold (Objectives "race"): gems are worth it from the start.
func _racing() -> bool:
	for o: Dictionary in state.mission.get("obj", []):
		if String(o.get("kind", "")) == "race":
			return true
	return false


# --- COMBAT: rival personas and adaptive pressure ---------------------------------------------

## Play as rival persona p (Rivals.STRATEGY; "" plain): the level's tuning with the persona's
## changes on top. Before the first attack, the attack clock follows the new tuning.
func set_persona(p: String) -> void:
	persona = p
	var base := (TUNING[level] as Dictionary).duplicate()
	base.merge(CONTENT_TUNING[level])
	var mods: Dictionary = Rivals.STRATEGY.get(p, {})
	for k: String in mods:
		var v: Variant = mods[k]
		if k.ends_with("_mul"):
			var key := k.trim_suffix("_mul")
			base[key] = int(float(base[key]) * float(v)) if base[key] is int else float(base[key]) * float(v)
		elif k.ends_with("_add"):
			var key := k.trim_suffix("_add")
			base[key] = base[key] + v
		else:
			base[k] = v
	if p != "":
		base["attack_at"] = maxi(int(base["attack_at"]), int(Rivals.MIN_ATTACK_AT[level]))
		base["attack_size"] = maxi(3, int(base["attack_size"]))
	tune = base
	if attacks == 0:
		next_attack = int(tune["attack_at"])


## Strike force size, scaled by Rivals.pressure (a strong human gets bigger raids, a struggling
## one smaller; never fewer than 2).
func _attack_size() -> int:
	var k := sim.rivals.pressure(f)
	return maxi(2, roundi(int(tune["attack_size"]) * (1.0 + 0.6 * k)))


## Time between attack waves, scaled by Rivals.pressure (shorter against a strong human, longer
## against a struggling one).
func _regroup() -> int:
	var k := sim.rivals.pressure(f)
	return int(int(tune["regroup"]) * (1.0 - (0.5 if k > 0.0 else 0.8) * k))


## The persona's own move this plan (spells, a trap, a poach flag). True if it used the souls.
func _persona_plan() -> bool:
	if tune.get("fortify", false):
		_fortify()
	if tune.get("poach", false) and _poach():
		return true
	if tune.get("spells", false) and _battle_spells():
		return true
	return false


## Keeper target's fighters within 3 tiles of p (Schemer: the flag goes where they are fewest).
func _defenders_near(target: int, p: Vector2i) -> int:
	if p.x < 0:
		return 1 << 20
	var n := 0
	for c: Creature in state.creatures.values():
		if c.faction == target and Raids.is_fighter(c.kind) and c.state != Defs.CState.DOWN \
				and CreatureAI.cheb(c.tile, p) <= 3:
			n += 1
	return n


## Turtle: doors in the corridors around the office and traps behind them, one blueprint per plan
## once a Workshop crafts them (the mission permitting).
func _fortify() -> void:
	if sim.rooms_of(f, Defs.Room.WORKSHOP) == 0:
		return
	var doors := 0
	var traps := 0
	var waiting := 0
	for p: Vector2i in state.arsenal.traps:
		var rec: Dictionary = state.arsenal.traps[p]
		if int(rec["f"]) != f:
			continue
		if Defs.is_door(int(rec["k"])):
			doors += 1
		else:
			traps += 1
		if int(rec["s"]) == Defs.TrapState.BLUEPRINT:
			waiting += 1
	if waiting >= 2:
		return
	var want_doors := 1 + level
	var want_traps := 2 + level * 2
	var g := state.grid
	var heart := state.factions[f].heart
	var best := Vector2i(-1, -1)
	var best_d := FAR
	for dy in range(-14, 15):
		for dx in range(-14, 15):
			var p := heart + Vector2i(dx, dy)
			var d := maxi(absi(dx), absi(dy))
			if d < 5 or not g.in_bounds(p) or Traps.placement_error(state, f, Defs.Trap.WOOD_DOOR, p) != "":
				continue
			if d < best_d:
				best_d = d
				best = p
	if best.x < 0:
		return
	var kind := -1
	if doors < want_doors:
		kind = Defs.Trap.STEEL_DOOR if level == Level.HARD and Objectives.allows(state, "traps", Defs.Trap.STEEL_DOOR) \
			else Defs.Trap.WOOD_DOOR
	elif traps < want_traps:
		kind = Defs.Trap.SHREDDER if traps % 2 == 1 else Defs.Trap.RED_TAPE
		# Traps go one step further out than the door that shields them, where enemies queue up.
		var out := best + (best - heart).sign()
		if Traps.placement_error(state, f, kind, out) == "":
			best = out
	if kind < 0 or not Objectives.allows(state, "traps", kind):
		return
	_cmd({"c": Simulation.Cmd.PLACE_TRAP, "k": kind, "p": best})


## Poacher: a rival's staff knocked out near our territory gets our rally flag planted on it, so
## our fighters guard the spot while our imps carry it off to be onboarded. True if it cast.
func _poach() -> bool:
	if state.arsenal.rally_of(f).x >= 0 or not _can_cast(Defs.Spell.MEETING) or not _threats().is_empty():
		return false
	var g := state.grid
	var ids := state.creatures.keys()
	ids.sort()
	for id: int in ids:
		var c: Creature = state.creatures[id]
		if c.faction == f or c.faction < 0 or c.faction >= state.factions.size() or c.state != Defs.CState.DOWN \
				or int(Defs.cprop(c.kind, "wage", 0)) <= 0 or not g.is_walkable(c.tile) or not _territory_within(c.tile, 10):
			continue
		_cmd({"c": Simulation.Cmd.CAST, "s": Defs.Spell.MEETING, "p": c.tile})
		_flag_until = state.tick + 30 * Defs.TICK_RATE
		_flag_kind = "poach"
		_poach_id = c.id
		return true
	return false


## A poach flag comes down once its catch is carried off (or got up), its time is up, or home needs
## the fighters.
func _keep_poach_flag(threats: Array[Creature]) -> void:
	var c := state.get_creature(_poach_id)
	var done := not c or c.state != Defs.CState.DOWN or c.faction == f
	var home := false
	for t in threats:
		if not Defs.creature_prop(t.kind, "worker") and CreatureAI.cheb(t.tile, state.factions[f].heart) <= HEART_GUARD + 4:
			home = true
	if done or home or state.tick >= _flag_until:
		_cmd({"c": Simulation.Cmd.CAST, "s": Defs.Spell.MEETING, "off": true})
		_flag_until = -1
		_flag_kind = "raid"
		_poach_id = -1


## Schemer: battle spells on fights its staff are in: Team Building on a crowd of its fighters,
## Mandatory Fun on a crowd of enemies, else a Performance Review on the enemy with most company.
## True if it cast one.
func _battle_spells() -> bool:
	var mine: Array[Creature] = []
	var foes: Array[Creature] = []
	for c: Creature in state.creatures.values():
		if c.state != Defs.CState.FIGHT:
			continue
		if c.faction == f:
			mine.append(c)
		elif c.faction != Defs.NEUTRAL:
			foes.append(c)
	if mine.is_empty() or foes.is_empty():
		return false
	var g := state.grid
	var pairs := [[Defs.Spell.TEAM_BUILDING, mine, 3], [Defs.Spell.MANDATORY_FUN, foes, 2], [Defs.Spell.REVIEW, foes, 1]]
	for pr: Array in pairs:
		var s: int = pr[0]
		var who: Array[Creature] = pr[1]
		if not _can_cast(s) or state.factions[f].souls < int(Defs.spell_prop(s, "souls", 0)) + 20:
			continue
		var r := int(Defs.spell_prop(s, "radius", 1))
		var best := Vector2i(-1, -1)
		var best_n := 1 if s == Defs.Spell.REVIEW else 2
		for c in who:
			if not g.is_walkable(c.tile):
				continue
			var n := 0
			for o in who:
				if CreatureAI.cheb(o.tile, c.tile) <= r:
					n += 1
			if n > best_n or (best.x < 0 and n >= best_n):
				best_n = n
				best = c.tile
		if best.x >= 0:
			_cmd({"c": Simulation.Cmd.CAST, "s": s, "p": best})
			return true
	return false
