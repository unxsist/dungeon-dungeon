class_name Defs
extends RefCounted
## Shared constants and static definitions for the simulation.
## Everything here must be identical on host and clients.

const TICK_RATE := 20
const TICK_DT := 1.0 / TICK_RATE

## World dimensions (world units). One tile is 4x4, one elevation level is 1 high.
const TILE_SIZE := 4.0
const LEVEL_HEIGHT := 1.0
const WALL_HEIGHT := 3.0
const MAX_ELEVATION := 3
## Creatures can step up/down at most this many levels between adjacent tiles.
const MAX_STEP := 1

const MAX_FACTIONS := 4
const NO_FACTION := -1
const HAND_CAPACITY := 8

enum Tile {
	ROCK,    ## Impenetrable bedrock
	EARTH,   ## Diggable earth
	GOLD,    ## Diggable gold vein, yields gold while dug
	FLOOR,   ## Open, walkable, claimable
	LAVA,    ## Open, not walkable
	PORTAL,  ## Walkable, claimable; attracts creatures once claimed (M1)
	HEART,   ## The faction's heart; blocks movement
}

## solid: rendered as a raised wall block. dig_hp: health when diggable (0 = not diggable).
const TILE_PROPS := {
	Tile.ROCK:   {"name": "rock",   "solid": true,  "walkable": false, "claimable": false, "dig_hp": 0},
	Tile.EARTH:  {"name": "earth",  "solid": true,  "walkable": false, "claimable": false, "dig_hp": 100},
	Tile.GOLD:   {"name": "gold",   "solid": true,  "walkable": false, "claimable": false, "dig_hp": 300},
	Tile.FLOOR:  {"name": "floor",  "solid": false, "walkable": true,  "claimable": true,  "dig_hp": 0},
	Tile.LAVA:   {"name": "lava",   "solid": false, "walkable": false, "claimable": false, "dig_hp": 0},
	Tile.PORTAL: {"name": "portal", "solid": false, "walkable": true,  "claimable": true,  "dig_hp": 0},
	Tile.HEART:  {"name": "heart",  "solid": false, "walkable": false, "claimable": false, "dig_hp": 0},
}

## Gold produced per point of dig damage on a gold vein.
const GOLD_PER_DAMAGE := 2

## Reinforced walls: earth next to your territory that imps fortified.
const REINFORCE_TICKS := 40
const REINFORCED_HP := 250

enum Room {
	NONE,
	HEART,       ## The 5x5 room around the heart; not buildable
	TREASURY,
	LAIR,
	BREAK_ROOM,
	LIBRARY,
	WORKSHOP,
}

const ROOM_PROPS := {
	Room.NONE:       {"name": "",           "cost": 0,  "color": Color.WHITE},
	Room.HEART:      {"name": "Heart",      "cost": 0,  "color": Color.WHITE},
	Room.TREASURY:   {"name": "Treasury",   "cost": 60, "color": Color(1.0, 0.78, 0.2)},
	Room.LAIR:       {"name": "Lair",       "cost": 50, "color": Color(0.62, 0.42, 0.95)},
	Room.BREAK_ROOM: {"name": "Break Room", "cost": 80, "color": Color(0.2, 0.85, 0.72)},
	Room.LIBRARY:    {"name": "Library",    "cost": 120, "color": Color(0.35, 0.55, 1.0)},
	Room.WORKSHOP:   {"name": "Workshop",   "cost": 100, "color": Color(1.0, 0.5, 0.2)},
}
const BUILDABLE_ROOMS: Array[int] = [Room.TREASURY, Room.LAIR, Room.BREAK_ROOM, Room.LIBRARY, Room.WORKSHOP]
const SELL_REFUND := 0.5
const MAX_BUILD_AREA := 400

## Gold storage: the heart holds some, every treasury tile adds more.
const HEART_GOLD_CAPACITY := 4000
const TREASURY_TILE_CAPACITY := 1000

## Break Room vending machines restock one snack per tile every so often.
const SNACKS_PER_TILE := 2
const SNACK_RESTOCK_TICKS := 300

## Portals try to recruit a creature this often.
const PORTAL_INTERVAL_TICKS := 400
const MAX_RECRUITS := 30

## Needs (0..100). Creatures go sleep/eat below these.
const ENERGY_LOW := 25
const FOOD_LOW := 30

## Mood (0..100) and its consequences, DK-harsh.
const MOOD_START := 80
const MOOD_COMPLAIN := 35   ## below: complains now and then
const MOOD_FIGHT := 20      ## below: brave creatures pick fights
const MOOD_QUIT := 10       ## below for QUIT_AFTER_SEC: walks out through the portal
const QUIT_AFTER_SEC := 30
const MOOD_SLAP := -8.0
const MOOD_PAID := 12.0
## Mood change per second for each condition.
const MOOD_RATES := {
	"content": 0.25,     ## fed, rested and paid
	"hungry": -0.7,
	"exhausted": -0.6,
	"no_bed": -0.4,      ## slept on the floor recently
	"unpaid": -1.0,
	"working": 0.35,     ## working in its favourite room
	"no_work": -0.25,    ## its room doesn't exist
	"charmed": 0.5,      ## near a succubus
}
const CHARM_RADIUS := 3

## Payday: every this many ticks each recruit is owed its wage.
const PAYDAY_TICKS := 2400
const PAY_RETRY_TICKS := 100
## A work shift in the creature's room, and brawls.
const WORK_SHIFT_TICKS := 240
const FIGHT_HIT_TICKS := 16
const FIGHT_HITS := 3
## Ticks a knocked-out creature lies dazed.
const KO_TICKS := 200
const SLEEP_HEAL_PER_SEC := 3

enum Creature {
	IMP,
	HELLHOUND,
	SUCCUBUS,
	TROLL,
	GOBLIN,
}

## worker: does imp jobs (dig, claim, carry, reinforce).
## needs: has energy/food needs and uses Lair and Break Room.
## attract: rooms (type -> min tiles) a claimed portal needs before this creature comes.
## work_room / output / rate: where it works and what one second of work yields.
## lazy: chance to skip a shift. brave: picks fights when furious. strikes: refuses work when owed.
## charm: lifts the mood of colleagues nearby.
const CREATURE_PROPS := {
	Creature.IMP: {
		"name": "Imp",
		"hp": 40,
		"speed": 2.4,           ## tiles per second
		"dig_power": 20,        ## damage per hit
		"claim_ticks": 30,      ## ticks to claim one tile
		"carry_capacity": 300,  ## gold
		"worker": true,
		"needs": false,
		"attract": {},
		"attack": 3,
		"wage": 0,
	},
	Creature.HELLHOUND: {
		"name": "Hellhound",
		"hp": 120,
		"speed": 2.1,
		"dig_power": 0,
		"claim_ticks": 0,
		"carry_capacity": 0,
		"worker": false,
		"needs": true,
		"tire_per_sec": 0.55,    ## energy lost per second awake
		"hunger_per_sec": 0.8,   ## food lost per second
		"sleep_per_sec": 5.0,    ## energy regained per second asleep
		"snack_food": 50,
		"eat_ticks": 40,
		"attract": {Room.LAIR: 1, Room.BREAK_ROOM: 1},
		"attack": 12,
		"wage": 40,
		"work_room": Room.NONE,
		"brave": true,
	},
	Creature.SUCCUBUS: {
		"name": "Succubus", "title": "Succubus from HR",
		"hp": 80, "speed": 2.0, "dig_power": 0, "claim_ticks": 0, "carry_capacity": 0,
		"worker": false, "needs": true,
		"tire_per_sec": 0.5, "hunger_per_sec": 0.5, "sleep_per_sec": 4.0, "snack_food": 40, "eat_ticks": 50,
		"attract": {Room.LAIR: 1, Room.LIBRARY: 1},
		"attack": 8, "wage": 150,
		"work_room": Room.LIBRARY, "output": "research", "rate": 1,
		"lazy": 0.4, "brave": true, "charm": true,
	},
	Creature.TROLL: {
		"name": "Troll", "title": "Union Rep Troll",
		"hp": 200, "speed": 1.5, "dig_power": 0, "claim_ticks": 0, "carry_capacity": 0,
		"worker": false, "needs": true,
		"tire_per_sec": 0.45, "hunger_per_sec": 0.9, "sleep_per_sec": 4.0, "snack_food": 35, "eat_ticks": 50,
		"attract": {Room.LAIR: 1, Room.WORKSHOP: 1},
		"attack": 18, "wage": 80,
		"work_room": Room.WORKSHOP, "output": "craft", "rate": 1,
		"lazy": 0.1, "brave": true, "strikes": true,
	},
	Creature.GOBLIN: {
		"name": "Goblin", "title": "Accountant Goblin",
		"hp": 50, "speed": 2.3, "dig_power": 0, "claim_ticks": 0, "carry_capacity": 0,
		"worker": false, "needs": true,
		"tire_per_sec": 0.6, "hunger_per_sec": 0.6, "sleep_per_sec": 5.0, "snack_food": 50, "eat_ticks": 40,
		"attract": {Room.LAIR: 1, Room.TREASURY: 4},
		"attack": 4, "wage": 60,
		"work_room": Room.TREASURY, "output": "gold", "rate": 3,
		"lazy": 0.15, "brave": false,
	},
}

## Replicated creature states (what the creature is visibly doing).
enum CState {
	IDLE,
	WALK,
	DIG,
	CLAIM,
	HELD,
	DAZED,
	SLEEP,
	EAT,
	REINFORCE,
	WORK,
	FIGHT,
	STRIKE,
}

## Ticks between two pickaxe hits.
const HIT_TICKS := 10
## Ticks a creature stays dazed after being dropped.
const DAZED_TICKS := 16
## Ticks a slap lasts, and the speed multiplier while slapped.
const SLAP_TICKS := 200
const SLAP_SPEED := 1.6

## Souls trickle in per owned walkable tile per second.
const SOULS_PER_TILE_PER_SEC := 0.05
const SUMMON_IMP_BASE_COST := 60
const SUMMON_IMP_COST_STEP := 20

const FACTION_COLORS := [
	Color(0.95, 0.25, 0.2),   # Infernal red
	Color(0.25, 0.55, 1.0),   # Brimstone blue
	Color(0.35, 0.85, 0.3),   # Bile green
	Color(0.85, 0.4, 0.95),   # Hex purple
]

const FACTION_NAMES := ["Branch 666", "Branch 13", "Branch 404", "Branch 999"]


static func tile_prop(kind: int, prop: String) -> Variant:
	return TILE_PROPS[kind][prop]


static func is_solid(kind: int) -> bool:
	return TILE_PROPS[kind]["solid"]


static func is_walkable_kind(kind: int) -> bool:
	return TILE_PROPS[kind]["walkable"]


static func is_diggable(kind: int) -> bool:
	return TILE_PROPS[kind]["dig_hp"] > 0


static func creature_prop(kind: int, prop: String) -> Variant:
	return CREATURE_PROPS[kind][prop]


## Optional creature property with a default.
static func cprop(kind: int, prop: String, default: Variant = null) -> Variant:
	return CREATURE_PROPS[kind].get(prop, default)


static func creature_title(kind: int) -> String:
	return CREATURE_PROPS[kind].get("title", CREATURE_PROPS[kind]["name"])


## "a Troll" / "an Imp"
static func with_article(word: String) -> String:
	return ("an " if word.substr(0, 1).to_lower() in ["a", "e", "i", "o", "u"] else "a ") + word


static func room_prop(room: int, prop: String) -> Variant:
	return ROOM_PROPS[room][prop]


static func summon_imp_cost(imp_count: int) -> int:
	return SUMMON_IMP_BASE_COST + SUMMON_IMP_COST_STEP * imp_count
