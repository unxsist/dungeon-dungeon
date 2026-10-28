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
	GATE,    ## Pearly Gate: walkable holy ground where hero waves arrive; never claimable
	# --- Explore: points of interest (see Explore) ---
	GEM,     ## Gem seam: diggable, never runs out, yields gold slowly (Explore.mine_gem)
	VENT,    ## Soul vent: walkable, claimable floor that trickles souls to its owner
	CRATE,   ## Lost Property crate: blocks the tile; opens for the first keeper next to it (grid.hp = loot)
	OUTPOST, ## Dormant Heavenly field office: its sleeping guards wake when you get close; loot once beaten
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
	Tile.GATE:   {"name": "gate",   "solid": false, "walkable": true,  "claimable": false, "dig_hp": 0},
	# --- Explore: points of interest ---
	Tile.GEM:     {"name": "gem seam", "solid": true,  "walkable": false, "claimable": false, "dig_hp": 9999},
	Tile.VENT:    {"name": "soul vent", "solid": false, "walkable": true,  "claimable": true,  "dig_hp": 0},
	Tile.CRATE:   {"name": "lost property", "solid": false, "walkable": false, "claimable": false, "dig_hp": 0},
	Tile.OUTPOST: {"name": "heavenly outpost", "solid": false, "walkable": false, "claimable": false, "dig_hp": 0},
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
	TRAINING,    ## Staff train here (XP, levels)
	HR_OFFICE,   ## Holding cells where knocked-out rivals are onboarded (headhunted); attracts Legal
	RECYCLING,   ## Shredding & Recycling: bodies become souls (and Skeleton Temps)
	CONFERENCE,  ## Meetings lift morale; attracts the Minotaur Middle Manager
	SERVER,      ## Server Room: boosts research and crafting; attracts IT Gremlins
}

const ROOM_PROPS := {
	Room.NONE:       {"name": "",           "cost": 0,  "color": Color.WHITE},
	Room.HEART:      {"name": "Boss's Office", "cost": 0,  "color": Color.WHITE},
	Room.TREASURY:   {"name": "Treasury",   "cost": 60, "color": Color(1.0, 0.78, 0.2)},
	Room.LAIR:       {"name": "Lair",       "cost": 50, "color": Color(0.62, 0.42, 0.95)},
	Room.BREAK_ROOM: {"name": "Break Room", "cost": 80, "color": Color(0.2, 0.85, 0.72)},
	Room.LIBRARY:    {"name": "Library",    "cost": 120, "color": Color(0.35, 0.55, 1.0)},
	Room.WORKSHOP:   {"name": "Workshop",   "cost": 100, "color": Color(1.0, 0.5, 0.2)},
	Room.TRAINING:   {"name": "Training Room", "cost": 150, "color": Color(0.92, 0.22, 0.32)},
	# The rooms part's rooms (rules in RoomRules; numbers in the block at the end of this file).
	Room.HR_OFFICE:  {"name": "HR Office",  "cost": 130, "color": Color(0.95, 0.45, 0.7)},
	Room.RECYCLING:  {"name": "Shredding & Recycling", "cost": 110, "color": Color(0.55, 0.75, 0.3)},
	Room.CONFERENCE: {"name": "Conference Room", "cost": 140, "color": Color(0.85, 0.65, 0.4)},
	Room.SERVER:     {"name": "Server Room", "cost": 160, "color": Color(0.3, 0.9, 1.0)},
}
const BUILDABLE_ROOMS: Array[int] = [Room.TREASURY, Room.LAIR, Room.BREAK_ROOM, Room.LIBRARY, Room.WORKSHOP, Room.TRAINING,
	Room.HR_OFFICE, Room.RECYCLING, Room.CONFERENCE, Room.SERVER]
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

## Payday: every this many ticks (4 minutes) each recruit is owed its wage.
const PAYDAY_TICKS := 4800
const PAY_RETRY_TICKS := 100
## A work shift in the creature's room, and brawls.
const WORK_SHIFT_TICKS := 240
const FIGHT_HIT_TICKS := 16
const FIGHT_HITS := 3
## Ticks a knocked-out creature lies dazed (brawls).
const KO_TICKS := 200
const SLEEP_HEAL_PER_SEC := 3
## Staff below this fraction of max HP go to bed to heal, and sleep until HEALED_AT.
const HEAL_BELOW := 0.5
const HEALED_AT := 0.9
## Claiming another keeper's floor takes this many times longer than neutral floor.
const ENEMY_CLAIM_FACTOR := 3

enum Creature {
	IMP,
	HELLHOUND,
	SUCCUBUS,
	TROLL,
	GOBLIN,
	ANGEL,    ## Heroes ("Heavenly Compliance Department") from here on
	PALADIN,
	CHERUB,
	# STAFF part: new employees and heroes (appended, so the old ids stay put).
	VAMPIRE,    ## Legal Counsel (employee)
	MINOTAUR,   ## Middle Manager (employee)
	GREMLIN,    ## IT Support (employee)
	SKELETON,   ## Temp Worker (employee, made by Shredding & Recycling)
	SERAPH,     ## The Inspector (hero)
	ARCHANGEL,  ## The Regional Manager (hero boss)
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
		"trains": 0.85,
	},
	Creature.SUCCUBUS: {
		"name": "Succubus", "title": "Succubus from HR",
		"hp": 80, "speed": 2.0, "dig_power": 0, "claim_ticks": 0, "carry_capacity": 0,
		"worker": false, "needs": true,
		"tire_per_sec": 0.5, "hunger_per_sec": 0.5, "sleep_per_sec": 4.0, "snack_food": 40, "eat_ticks": 50,
		"attract": {Room.LAIR: 1, Room.LIBRARY: 1},
		"attack": 8, "wage": 150,
		"work_room": Room.LIBRARY, "output": "research", "rate": 1,
		"lazy": 0.4, "brave": true, "charm": true, "trains": 0.2,
	},
	Creature.TROLL: {
		"name": "Troll", "title": "Union Rep Troll",
		"hp": 200, "speed": 1.5, "dig_power": 0, "claim_ticks": 0, "carry_capacity": 0,
		"worker": false, "needs": true,
		"tire_per_sec": 0.45, "hunger_per_sec": 0.9, "sleep_per_sec": 4.0, "snack_food": 35, "eat_ticks": 50,
		"attract": {Room.LAIR: 1, Room.WORKSHOP: 1},
		"attack": 18, "wage": 80,
		"work_room": Room.WORKSHOP, "output": "craft", "rate": 1,
		"lazy": 0.1, "brave": true, "strikes": true, "trains": 0.5,
	},
	Creature.GOBLIN: {
		"name": "Goblin", "title": "Accountant Goblin",
		"hp": 50, "speed": 2.3, "dig_power": 0, "claim_ticks": 0, "carry_capacity": 0,
		"worker": false, "needs": true,
		"tire_per_sec": 0.6, "hunger_per_sec": 0.6, "sleep_per_sec": 5.0, "snack_food": 50, "eat_ticks": 40,
		"attract": {Room.LAIR: 1, Room.TREASURY: 4},
		"attack": 4, "wage": 60,
		"work_room": Room.TREASURY, "output": "gold", "rate": 3,
		"lazy": 0.15, "brave": false, "coward": true, "trains": 0.1,
	},
	# Heroes: no needs, no wages. They fly over cliffs (holy levitation), dig slowly and
	# drop a soul bounty for whoever defeats them.
	Creature.ANGEL: {
		"name": "Angel", "title": "Auditor Angel",
		"hp": 60, "speed": 3.0, "dig_power": 6, "claim_ticks": 0, "carry_capacity": 0,
		"worker": false, "needs": false, "attract": {}, "wage": 0,
		"attack": 7, "attack_ticks": 16, "hero": true, "bounty": 40, "wave_cost": 2,
	},
	Creature.PALADIN: {
		"name": "Paladin", "title": "Paladin of HR Compliance",
		"hp": 260, "speed": 1.4, "dig_power": 10, "claim_ticks": 0, "carry_capacity": 0,
		"worker": false, "needs": false, "attract": {}, "wage": 0,
		"attack": 15, "attack_ticks": 26, "hero": true, "bounty": 120, "wave_cost": 5,
	},
	Creature.CHERUB: {
		"name": "Cherub", "title": "Cherub Intern",
		"hp": 25, "speed": 2.2, "dig_power": 4, "claim_ticks": 0, "carry_capacity": 0,
		"worker": false, "needs": false, "attract": {}, "wage": 0,
		"attack": 3, "attack_ticks": 20, "hero": true, "bounty": 15, "wave_cost": 1,
	},
	# --- STAFF part: new employees and heroes ---------------------------------------
	# range: ranged attackers shoot anyone within this many tiles (Chebyshev) they can see
	# (Combat.line_of_sight); projectile: the paper projectile the view draws (FX "shot").
	# kite: steps back from melee attackers. drain: share of the damage healed (life steal).
	# holy: its hits are holy (holy_weak creatures take that much more). armor: damage taken factor.
	# taunt: heroes within this many tiles go for it first. micro: micromanagement aura radius.
	# temp: no wages, food or sleep; works any room; its contract (Defs.TEMP_CONTRACT_TICKS) runs out.
	Creature.VAMPIRE: {
		"name": "Vampire", "title": "Legal Counsel",
		"hp": 90, "speed": 2.0, "dig_power": 0, "claim_ticks": 0, "carry_capacity": 0,
		"worker": false, "needs": true,
		"tire_per_sec": 0.4, "hunger_per_sec": 0.45, "sleep_per_sec": 4.0, "snack_food": 40, "eat_ticks": 50,
		"attract": {Room.LAIR: 1, Room.HR_OFFICE: 9},
		"attack": 11, "attack_ticks": 26, "range": 4, "projectile": "letter", "drain": 0.5, "kite": true,
		"wage": 220, "work_room": Room.HR_OFFICE, "output": "legal", "rate": 2,
		"lazy": 0.25, "brave": true, "trains": 0.35, "holy_weak": 1.6,
	},
	Creature.MINOTAUR: {
		"name": "Minotaur", "title": "Middle Manager",
		"hp": 330, "speed": 1.7, "dig_power": 0, "claim_ticks": 0, "carry_capacity": 0,
		"worker": false, "needs": true,
		"tire_per_sec": 0.5, "hunger_per_sec": 1.0, "sleep_per_sec": 4.0, "snack_food": 35, "eat_ticks": 50,
		"attract": {Room.LAIR: 1, Room.CONFERENCE: 9},
		"attack": 13, "attack_ticks": 22, "armor": 0.7, "taunt": 2, "micro": 3,
		"wage": 130, "work_room": Room.CONFERENCE, "output": "meeting", "rate": 1,
		"lazy": 0.0, "brave": true, "trains": 0.5,
	},
	Creature.GREMLIN: {
		"name": "Gremlin", "title": "IT Support",
		"hp": 38, "speed": 3.2, "dig_power": 0, "claim_ticks": 0, "carry_capacity": 0,
		"worker": false, "needs": true,
		"tire_per_sec": 0.7, "hunger_per_sec": 0.6, "sleep_per_sec": 6.0, "snack_food": 35, "eat_ticks": 30,
		"attract": {Room.LAIR: 1, Room.SERVER: 4},
		"attack": 6, "attack_ticks": 14, "range": 3, "projectile": "zap", "kite": true,
		"wage": 70, "work_room": Room.SERVER, "output": "research", "rate": 1,
		"lazy": 0.2, "brave": false, "coward": true, "trains": 0.15, "it_support": true,
	},
	Creature.SKELETON: {
		"name": "Skeleton", "title": "Temp Worker",
		"hp": 45, "speed": 2.1, "dig_power": 0, "claim_ticks": 0, "carry_capacity": 0,
		"worker": false, "needs": true,
		"tire_per_sec": 0.0, "hunger_per_sec": 0.0, "sleep_per_sec": 10.0, "snack_food": 0, "eat_ticks": 1,
		"attract": {}, "attack": 7, "wage": 0, "work_room": Room.NONE,
		"brave": true, "trains": 0.0, "temp": true,
	},
	Creature.SERAPH: {
		"name": "Seraph", "title": "Inspector",
		"hp": 80, "speed": 2.2, "dig_power": 5, "claim_ticks": 0, "carry_capacity": 0,
		"worker": false, "needs": false, "attract": {}, "wage": 0,
		"attack": 9, "attack_ticks": 30, "range": 5, "projectile": "beam", "holy": true, "kite": true,
		"inspects": 2, "hero": true, "bounty": 70, "wave_cost": 4,
	},
	Creature.ARCHANGEL: {
		"name": "Archangel", "title": "Regional Manager",
		"hp": 950, "speed": 1.5, "dig_power": 16, "claim_ticks": 0, "carry_capacity": 0,
		"worker": false, "needs": false, "attract": {}, "wage": 0,
		"attack": 26, "attack_ticks": 26, "holy": true, "armor": 0.8, "boss": true,
		"abilities": ["heal", "smite", "training"], "hero": true, "bounty": 500, "wave_cost": 12,
	},
}

# --- STAFF part: abilities, temps, new heroes in the audits -------------------------

## Hero abilities (HeroAI via Abilities), used on cooldowns (ticks).
##   heal:     heroes within radius regain amount x their max HP
##   smite:    marks the tile of the biggest crowd of staff within range; delay ticks later
##             everyone within radius takes damage (holy)
##   training: "mandatory compliance training": staff within radius are stunned for ticks
const ABILITY_PROPS := {
	"heal": {"cooldown": 12 * TICK_RATE, "radius": 4, "amount": 0.25},
	"smite": {"cooldown": 9 * TICK_RATE, "range": 5, "radius": 1, "damage": 45, "delay": 24},
	"training": {"cooldown": 22 * TICK_RATE, "radius": 3, "ticks": 4 * TICK_RATE},
}
## Inspectors join audits from this wave on; Regional Managers lead every ARCHANGEL_EVERY-th
## audit from ARCHANGEL_FROM_WAVE (on top of the wave's budget).
const SERAPH_FROM_WAVE := 3
const ARCHANGEL_FROM_WAVE := 6
const ARCHANGEL_EVERY := 3
## Temp Workers: a contract this long, at most this many per keeper. They work any room at
## TEMP_WORK_RATE points (or gold) per TEMP_WORK_TICKS.
const TEMP_CONTRACT_TICKS := 3 * 60 * TICK_RATE
const MAX_TEMPS := 8
const TEMP_WORK_TICKS := 2 * TICK_RATE
## Micromanagement (Middle Manager): staff in the aura work this much faster and lose mood.
const MICRO_WORK := 1.25
const MICRO_MOOD_PER_SEC := -0.3
## Meetings: between company meetings (MEETING_EVERY_TICKS, below) a Middle Manager working the
## Conference Room calls a stand-up every MEETING_CALL_TICKS: up to MEETING_SEATS idle colleagues sit
## in for MEETING_TICKS. Attendees gain MEETING_MOOD_PER_SEC (more when chaired, see MEETING_CHAIR_MOOD).
const MEETING_CALL_TICKS := 8 * TICK_RATE
const MEETING_SEATS := 3
const MEETING_TICKS := 10 * TICK_RATE
const MEETING_MOOD_PER_SEC := 1.2
## Legal Counsel in the HR Office: onboarding (headhunting) runs this many extra ticks per
## tick per lawyer; with nobody to onboard they bill a rival keeper "rate" gold per second.
const LEGAL_ONBOARD_SPEEDUP := 1
## IT Support: ticks to service (re-arm a trap / patch a door), door HP patched per service,
## ticks to hack an enemy trap or door, door damage per hack, how far they look (BFS steps).
const IT_SERVICE_TICKS := 30
const IT_DOOR_PATCH := 200
const IT_HACK_TICKS := 50
const IT_DOOR_HACK := 350
const IT_RANGE := 30
## Inspectors condemn enemy traps they walk past: "out of order" for this long.
const CONDEMN_TICKS := 30 * TICK_RATE
const CONDEMN_WORK_TICKS := 30


static func is_ranged(kind: int) -> bool:
	return int(CREATURE_PROPS[kind].get("range", 0)) > 1

## Faction id of the hero side. Heroes own no tiles and have no Faction entry.
const HEROES := 7
## Colour of a side (keeper faction or the heroes) for UI and FX.
const HERO_COLOR := Color(0.95, 0.9, 0.55)


static func side_color(side: int) -> Color:
	if side >= 0 and side < FACTION_COLORS.size():
		return FACTION_COLORS[side]
	return HERO_COLOR

## Combat. Melee reach is one tile (8-neighbourhood); hits land every attack_ticks.
const ATTACK_TICKS := 20
const ENGAGE_RADIUS := 6     ## staff notice enemies this close (tiles, Chebyshev): they fight on sight
const SLEEP_ENGAGE_RADIUS := 1
const FLEE_RADIUS := 3       ## imps and cowards run from enemies this close
const HERO_AGGRO := 3        ## heroes pick fights with creatures this close
const RALLY_RADIUS := 7      ## staff hit by an enemy call colleagues this close for backup
const CHASE_GIVE_UP := 8
## Knocked out in combat: lies down this long; a hit while down kills.
const DOWN_TICKS := 600
const COMBAT_SCAN_TICKS := 5
## Cowards (imps, goblins) defend themselves when hit, and run once below this share of their HP.
const COWARD_FLEE_HP := 0.5
## Keeper staff fighting each other: a "fight" notice at most this often per area (AREA_TILES square).
const FIGHT_NOTICE_TICKS := 60 * TICK_RATE  # QA: was 20 s per 8x8 area
const FIGHT_AREA_TILES := 8
## Enemy keeper staff inside your territory: an "intruders" notice at most this often.
const INTRUDER_NOTICE_TICKS := 30 * TICK_RATE

## Rescues and headhunting. Imps carry knocked-out staff of their own keeper to a free Lair bed
## (they recover there at once and sleep it off), and knocked-out staff of rival keepers to their
## own Lair, where after HEADHUNT_TICKS of onboarding they switch employer. Imps only go for
## knocked-out creatures within RESCUE_RANGE steps.
const RESCUE_RANGE := 40
const HEADHUNT_TICKS := 30 * TICK_RATE
## Capacity notices (lair_full, breakroom_full) at most this often per keeper.
const CAPACITY_NOTICE_TICKS := 45 * TICK_RATE

## Experience and levels (1..MAX_LEVEL). Each level adds these fractions to base stats.
const MAX_LEVEL := 10
const XP_PER_LEVEL := 100    ## XP needed for the next level: XP_PER_LEVEL * level
const LEVEL_HP := 0.12
const LEVEL_ATTACK := 0.12
const TRAIN_XP_PER_SEC := 4
const TRAIN_MAX_LEVEL := 10
const XP_PER_HIT := 3
const XP_PER_KO := 25

## The Heart (player-facing: "the Boss", asleep at his desk): heroes and rival staff damage it,
## it regenerates when left alone, 0 HP = branch closed. A hit wakes the Boss; he nods off again
## after BOSS_SLEEP_TICKS without hits.
const HEART_HP := 2000
const HEART_REGEN_PER_SEC := 4
const HEART_REGEN_DELAY_TICKS := 200
const BOSS_SLEEP_TICKS := 30 * TICK_RATE

## Hero waves (audits) through the Pearly Gate, for human keepers only. Wave n gets a budget of
## WAVE_BUDGET_BASE + WAVE_BUDGET_STEP * n points (cherub 1, angel 2, paladin 5) and heroes of
## level 1 + (n - 1) / 2. The first comes after 10 minutes, then one every 7, with a minute's warning.
const FIRST_WAVE_TICKS := 10 * 60 * TICK_RATE
const WAVE_INTERVAL_TICKS := 7 * 60 * TICK_RATE
const WAVE_WARNING_TICKS := 60 * TICK_RATE
const WAVE_SPAWN_GAP := 12
const WAVE_BUDGET_BASE := 1
const WAVE_BUDGET_STEP := 2
const PALADIN_FROM_WAVE := 2
const MAX_WAVE_HEROES := 14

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
	TRAIN,   ## working out in the Training Room
	DOWN,    ## knocked out in combat; one more hit kills
	CARRIED, ## knocked out and slung over an imp's shoulder (its tile follows the imp)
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
	# QA (perf): a flat table; pathfinding asks this several times per tile searched.
	return walkable_table()[kind] == 1


## QA (perf): TILE_PROPS "walkable" per Tile kind as 0/1 bytes (CreatureAI._expand reads it directly).
static func walkable_table() -> PackedByteArray:
	if _walkable.is_empty():
		for k: int in TILE_PROPS:
			if k >= _walkable.size():
				_walkable.resize(k + 1)
			_walkable[k] = 1 if TILE_PROPS[k]["walkable"] else 0
	return _walkable


static var _walkable := PackedByteArray()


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


static func is_hero(kind: int) -> bool:
	return CREATURE_PROPS[kind].get("hero", false)


static func level_mult(level: int, per_level: float) -> float:
	return 1.0 + per_level * (clampi(level, 1, MAX_LEVEL) - 1)


static func max_hp(kind: int, level: int) -> int:
	return int(CREATURE_PROPS[kind]["hp"] * level_mult(level, LEVEL_HP))


static func attack_damage(kind: int, level: int) -> int:
	return maxi(1, int(CREATURE_PROPS[kind]["attack"] * level_mult(level, LEVEL_ATTACK)))


## XP needed to go from level to level + 1.
static func xp_to_next(level: int) -> int:
	return XP_PER_LEVEL * level


# --- Keeper powers: spells and traps ------------------------------------------------

## Spells cost souls and unlock in this order as the Library's research points (cumulative,
## Faction.research) pass each threshold. Summon Imp is always available.
enum Spell { SUMMON_IMP, OVERTIME, REVIEW, COFFEE, MEETING, SICK_DAY,
	# COMBAT: battle spells (see Spells; numbers in the COMBAT block at the end of this file).
	RETREAT, TEAM_BUILDING, MANDATORY_FUN }

## souls: cost (Summon Imp: summon_imp_cost). cooldown: ticks. research: points to unlock.
## target, what the hand clicks on:
##   own_floor     your own walkable territory
##   own_creature  one of your creatures (not imps' hands: not held)
##   own_down      one of your knocked-out creatures
##   tile          any walkable tile
##   area          any walkable tile; affects your creatures within "radius" (Chebyshev)
##   flag          any walkable tile, rival territory included; cast again to dismiss
const SPELL_PROPS := {
	Spell.SUMMON_IMP: {"name": "Summon Imp", "souls": 0, "cooldown": 0, "research": 0, "target": "own_floor"},
	Spell.OVERTIME: {"name": "Mandatory Overtime", "souls": 40, "cooldown": 10 * TICK_RATE, "research": 15,
		"target": "own_creature", "duration": 30 * TICK_RATE, "speed": 1.5, "work": 1.5, "mood": -12},
	Spell.REVIEW: {"name": "Performance Review", "souls": 60, "cooldown": 6 * TICK_RATE, "research": 45,
		"target": "tile", "damage": 60, "splash": 25, "radius": 1},
	Spell.COFFEE: {"name": "Coffee Break", "souls": 80, "cooldown": 30 * TICK_RATE, "research": 90,
		"target": "area", "radius": 3, "heal": 0.5, "energy": 50},
	## The rally flag. Fighters march there and fight anyone within "radius" + ENGAGE_RADIUS; with a
	## rival's Boss within "raid" tiles of the flag they go on to raid him.
	Spell.MEETING: {"name": "Rally Flag", "souls": 20, "cooldown": 3 * TICK_RATE, "research": 0,
		"target": "flag", "radius": 2, "raid": 10},
	Spell.SICK_DAY: {"name": "Sick Day", "souls": 50, "cooldown": 15 * TICK_RATE, "research": 150,
		"target": "own_down", "heal": 0.6},
	# COMBAT: battle spells. retreat: your fighters in the square fall back to the Lair or the Boss
	# (effect "retreat", at most RETREAT_TICKS). boost: your creatures in the square hit that much harder
	# for boost_ticks (effect "team"). daze_ticks: enemies in the square are dazed (effect "stun").
	Spell.RETREAT: {"name": "Strategic Retreat", "souls": 10, "cooldown": 6 * TICK_RATE, "research": 0,
		"target": "area", "radius": 4, "retreat": true},
	Spell.TEAM_BUILDING: {"name": "Team Building Exercise", "souls": 70, "cooldown": 25 * TICK_RATE, "research": 110,
		"target": "area", "radius": 3, "boost": 1.5, "boost_ticks": 10 * TICK_RATE},
	Spell.MANDATORY_FUN: {"name": "Mandatory Fun", "souls": 90, "cooldown": 30 * TICK_RATE, "research": 200,
		"target": "tile", "radius": 2, "daze_ticks": 4 * TICK_RATE},
}

## Traps and doors: blueprints on claimed floor, crafted in the Workshop with crafting
## points (Faction.craft, made by Trolls) and installed by an imp. craft: points per item.
## Doors (door: true) only go in a 1-wide corridor between walls; your creatures pass,
## enemies (heroes, other keepers) must break them (hp). Traps fire on enemies stepping on
## them, then rearm after "rearm" ticks; they stay hidden from enemies until they first fire.
enum Trap { WOOD_DOOR, STEEL_DOOR, RED_TAPE, SHREDDER, ALARM }
enum TrapState { BLUEPRINT, CRAFTED, CARRIED, ARMED }

const TRAP_PROPS := {
	Trap.WOOD_DOOR: {"name": "Wooden Door", "craft": 30, "door": true, "hp": 300, "model": "door_wood"},
	Trap.STEEL_DOOR: {"name": "Reinforced Door", "craft": 80, "door": true, "hp": 900, "model": "door_reinforced"},
	Trap.RED_TAPE: {"name": "Red Tape", "craft": 25, "rearm": 10 * TICK_RATE, "slow": 0.4,
		"slow_ticks": 6 * TICK_RATE, "model": "trap_red_tape"},
	Trap.SHREDDER: {"name": "Shredder", "craft": 60, "rearm": 3 * TICK_RATE, "damage": 45, "model": "trap_shredder"},
	Trap.ALARM: {"name": "Alarm Bell", "craft": 20, "rearm": 20 * TICK_RATE, "radius": 2,
		"rally_ticks": 20 * TICK_RATE, "model": "trap_alarm"},
}
## Ticks an imp hammers to install a delivered trap or door.
const TRAP_INSTALL_TICKS := 40
## Share of the crafting points refunded when a crafted or installed trap is dismantled.
const TRAP_REFUND := 0.5


static func spell_prop(spell: int, prop: String, default: Variant = null) -> Variant:
	return SPELL_PROPS[spell].get(prop, default)


static func trap_prop(kind: int, prop: String, default: Variant = null) -> Variant:
	return TRAP_PROPS[kind].get(prop, default)


static func is_door(kind: int) -> bool:
	return TRAP_PROPS.has(kind) and TRAP_PROPS[kind].get("door", false)


# --- Explore: fog of war, points of interest, corporate events ------------------------
# (Explore, CorpEvents; MapGen.place_pois places the points of interest.)

## Faction of unaffiliated creatures: walk-in applicants asleep in abandoned branch offices,
## disgruntled ex-employees, and the guards of dormant Heavenly outposts. No Faction entry.
const NEUTRAL := 6
## Tiles (Euclidean radius) a creature sees around itself; walls block the view. CREATURE_PROPS
## may override it per kind with "sight".
const SIGHT_RADIUS := 6
## Sight updates run every this many ticks (creatures are staggered over them).
const SIGHT_TICKS := 5
## Gem seams: gold per pickaxe hit (at level 1; slower than a gold vein, but it never runs out).
const GEM_GOLD_PER_HIT := 14
## Souls per second from each soul vent you own.
const VENT_SOULS_PER_SEC := 1.0
## Neutrals: hostile ex-employees and outpost guards wake when a keeper's creature comes this close
## (Chebyshev), fight intruders within GUARD_RADIUS of their post and never stray beyond GUARD_LEASH.
const NEUTRAL_WAKE_RADIUS := 3
const GUARD_RADIUS := 7
const GUARD_LEASH := 10
## A knocked-out ex-employee lies this long, then signs with the keeper that beat it.
const REHIRE_TICKS := 3 * TICK_RATE

## Lost Property crate contents. grid.hp of a CRATE tile holds one of these (0: pick at random when
## opened). weight: chance among random crates.
enum Loot { NONE, GOLD, SOULS, IMP, BLUEPRINT, RESEARCH, MIMIC, OUTPOST }
const LOOT_PROPS := {
	Loot.GOLD: {"weight": 30, "gold": 450},
	Loot.SOULS: {"weight": 20, "souls": 150},
	Loot.IMP: {"weight": 14},
	Loot.BLUEPRINT: {"weight": 12},
	Loot.RESEARCH: {"weight": 14, "research": 45},
	Loot.MIMIC: {"weight": 10, "damage": 22, "radius": 2, "gold": 60},
	## A beaten outpost's petty cash (not in random crates).
	Loot.OUTPOST: {"weight": 0, "gold": 1200, "souls": 250, "research": 60},
}

## Corporate events: company-wide, every CORP_GAP_MIN..MAX ticks (the first after CORP_FIRST_TICKS),
## announced CORP_WARN_TICKS before they start (see CorpEvents). secs: how long one lasts.
## weight: how often it is picked. heroes: only with hero waves on.
const CORP_FIRST_TICKS := 5 * 60 * TICK_RATE
const CORP_GAP_MIN := 4 * 60 * TICK_RATE
const CORP_GAP_MAX := 6 * 60 * TICK_RATE
const CORP_WARN_TICKS := 10 * TICK_RATE
const CORP_EVENT_PROPS := {
	"fire_drill": {"secs": 40, "weight": 3, "good_mood": 6.0, "bad_mood": -12.0},
	"office_party": {"secs": 60, "weight": 3, "mood_per_sec": 0.6, "party": 0.5},
	"black_friday": {"secs": 45, "weight": 3, "gold": 2.0},
	"casual_friday": {"secs": 60, "weight": 3, "speed": 1.25, "mood_per_sec": 0.15},
	"power_cut": {"secs": 40, "weight": 2, "rooms": [Room.LIBRARY, Room.WORKSHOP]},
	"team_retreat": {"secs": 45, "weight": 2, "xp_per_sec": 8, "max": 4},
	"hellhound_day": {"secs": 60, "weight": 2, "hounds": 2, "mood_per_sec": 0.25},
	"inspection": {"secs": 60, "weight": 2, "heroes": true},
	"quarter_end": {"secs": 45, "weight": 2, "match": 0.5, "bonus": 150},
}



# --- Rooms: HR Office, Shredding & Recycling, Conference Room, Server Room ------------------
# Rules in RoomRules (src/sim/room_rules.gd).

## HR Office ("cubicles of reflection"): every tile is one interview booth (room_val: the id of
## the captive in it, 0 = free). Imps carry knocked-out rival staff (when a Lair bed is free for
## them) and heroes there instead of to the Lair. Booths are locked: rival imps can't fetch their
## colleagues back. Rival staff sign after HR_ONBOARD_TICKS (half the Lair's time) and arrive at
## HR_SIGNING_MOOD. Heroes can't join: they sit an exit
## interview (hr_interview_souls() souls a second for their captor) until HR_INTERVIEW_TICKS run
## out (then they are "processed" and leave remains) or their booth is sold (they walk out).
const HR_ONBOARD_TICKS := 15 * TICK_RATE
const HR_SIGNING_MOOD := 95
const HR_INTERVIEW_TICKS := 90 * TICK_RATE
## A hero beaten by a keeper with a free HR booth goes down instead of vanishing (the bounty is
## still paid). If no imp carries it off within this long, it is gone.
const HERO_DOWN_TICKS := 30 * TICK_RATE

## Remains (GameState.remains): the dead (staff, imps and heroes) leave a body bag for
## REMAINS_TICKS. Imps of a keeper with Shredding & Recycling carry them there: RECYCLE_SOULS souls
## each (heroes RECYCLE_HERO_SOULS), and recycle_temp_chance() of a Temp Worker
## (Simulation.spawn_temp, when the staff rules provide it).
const REMAINS_TICKS := 150 * TICK_RATE
const MAX_REMAINS := 60
const RECYCLE_SOULS := 30
const RECYCLE_HERO_SOULS := 60

## Conference Room: a meeting every MEETING_EVERY_TICKS, lasting CONF_MEETING_TICKS ("meeting in
## progress", the same time in every branch). Staff below MEETING_MOOD attend (one seat per tile)
## instead of working: +MEETING_MOOD_PER_SEC mood, nothing gets done. With a Conference Room,
## planting the Rally Flag counts as a meeting too: every fighter gets RALLY_MEETING_MOOD.
const MEETING_EVERY_TICKS := 75 * TICK_RATE
const CONF_MEETING_TICKS := 25 * TICK_RATE
const MEETING_MOOD := 55
const RALLY_MEETING_MOOD := 8.0
# --- Content: a Middle Manager chairing the meetings (RoomRules.chaired) ---------------------------
## Chaired meetings (and his stand-ups): MEETING_CHAIR_MOOD x the mood, staff up to MEETING_CHAIR_PULL
## happier come along too, and every MEETING_MINUTES_TICKS each attendee's action items add 1 research.
const MEETING_CHAIR_MOOD := 1.5
const MEETING_CHAIR_PULL := 15.0
const MEETING_MINUTES_TICKS := 4 * TICK_RATE

## Server Room: every rack (tile) adds SERVER_OUTPUT research and crafting points per second.
## SERVER_COOLED racks (+ SERVER_COOLED_PER_IT per IT Support on staff) run cool; each one beyond
## adds SERVER_HEAT_PER_TILE heat a second, and at SERVER_HEAT_MAX a rack catches fire (room_val 1).
## Imps put fires out (EXTINGUISH_TICKS); a fire left alone spreads to a neighbouring rack after
## SERVER_SPREAD_TICKS and melts its rack down (the tile loses its room) after SERVER_MELTDOWN_TICKS.
const SERVER_OUTPUT := 0.05
const SERVER_COOLED := 9
const SERVER_COOLED_PER_IT := 12
const SERVER_HEAT_PER_TILE := 0.5
const SERVER_HEAT_MAX := 100.0
const EXTINGUISH_TICKS := 40
const SERVER_SPREAD_TICKS := 15 * TICK_RATE
const SERVER_MELTDOWN_TICKS := 40 * TICK_RATE

## The recruit each new room is known for (the staff rules give the creature its "attract"
## entry). Names, not ids: the creatures come from another part.
const ROOM_RECRUITS := {Room.HR_OFFICE: "VAMPIRE", Room.CONFERENCE: "MINOTAUR", Room.SERVER: "GREMLIN"}


## The creature kind a room is known to attract, or -1 (not in this build).
static func room_recruit(room: int) -> int:
	return int(Creature.get(String(ROOM_RECRUITS.get(room, "")), -1))


## Souls a captive hero's exit interview yields per second.
static func hr_interview_souls(kind: int) -> int:
	return 1 + int(CREATURE_PROPS[kind].get("bounty", 0)) / 40


## Chance that a recycled body comes back as a Temp Worker: bigger plants recycle better.
static func recycle_temp_chance(tiles: int) -> float:
	return minf(0.6, 0.1 + 0.02 * tiles)


# --- DRAMA: office drama (OfficeDrama) and Head Office requests (HeadOffice) ---------------------

## Personality traits: every hire gets one or two (OfficeDrama, when GameState.drama is on). name, icon
## (UiTheme.icon), text (the one-line effect) and brief (shorter, for a card with two); for: who can have it ("any", "work": has a
## work room with an output, "craft": researches or crafts, "fighter": brave staff, "trains": can train,
## "wage": is paid); never: traits it can't be combined with. The other numbers are read where the effect
## hooks in (OfficeDrama: work_rate, mood_delta, decide, hit_damage, ...).
const TRAIT_PROPS := {
	"workaholic": {"name": "Workaholic", "icon": "trait_workaholic", "for": "work", "never": ["lazy_genius", "insomniac"],
		"brief": "+25% work, burns out",
		"text": "Works 25% faster and skips breaks. Burns out.", "work": 1.25, "tire": 1.4, "burnout": 1.8,
		"energy": 8.0, "food": 12.0},
	"gossip": {"name": "Gossip", "icon": "trait_gossip", "for": "any", "never": [],
		"brief": "spreads moods",
		"text": "Coworkers nearby catch their mood. Good or bad.", "radius": 2, "good": 0.5, "bad": -0.6},
	"brown_noser": {"name": "Brown-noser", "icon": "trait_brown_noser", "for": "work", "never": [],
		"brief": "+30% near the Boss",
		"text": "Works 30% faster near the Boss, 20% slower anywhere else.", "near": 1.3, "far": 0.8, "radius": 10},
	"arsonist": {"name": "Arsonist", "icon": "trait_arsonist", "for": "work", "never": [],
		"brief": "starts fires",
		"text": "Now and then sets their room on fire. Imps put it out.", "chance": 0.006},
	"union_rep": {"name": "Union Rep", "icon": "trait_union_rep", "for": "wage", "never": ["loyal"],
		"brief": "strikes spread",
		"text": "Strikes when owed, and owed coworkers nearby join in.", "radius": 4},
	"lazy_genius": {"name": "Lazy Genius", "icon": "trait_lazy_genius", "for": "craft", "never": ["workaholic"],
		"brief": "slow, breakthroughs",
		"text": "Works 40% slower, but now and then has a 6x breakthrough.", "work": 0.6, "crit": 0.06, "crit_mult": 6},
	"kleptomaniac": {"name": "Kleptomaniac", "icon": "trait_kleptomaniac", "for": "any", "never": [],
		"brief": "pockets gold",
		"text": "Pockets your gold now and then. A slap shakes it loose.", "every": 40 * TICK_RATE, "share": 0.02,
		"min": 10, "max": 60},
	"team_player": {"name": "Team Player", "icon": "trait_team_player", "for": "fighter", "never": ["coward"],
		"brief": "allies hit harder",
		"text": "Colleagues fighting near them hit 20% harder.", "radius": 2, "damage": 1.2},
	"coward": {"name": "Coward", "icon": "trait_coward", "for": "fighter", "never": ["team_player", "hothead"],
		"brief": "flees when hurt",
		"text": "Runs from a fight once below 60% health.", "flee": 0.6},
	"hothead": {"name": "Hothead", "icon": "trait_hothead", "for": "fighter", "never": ["coward"],
		"brief": "hits hard, brawls",
		"text": "Hits 30% harder. Picks brawls when merely annoyed.", "damage": 1.3, "brawl_mood": 45, "brawl_chance": 0.12},
	"overachiever": {"name": "Overachiever", "icon": "trait_overachiever", "for": "trains", "never": [],
		"brief": "trains fast, wants promotions",
		"text": "Trains 50% faster. Sulks after 4 minutes without a promotion.", "xp": 1.5, "patience": 4 * 60 * TICK_RATE,
		"sulk": -0.3},
	"penny_pincher": {"name": "Penny Pincher", "icon": "trait_penny_pincher", "for": "wage", "never": [],
		"brief": "half wage",
		"text": "Asks half the wage. Sulks twice as hard when unpaid.", "wage": 0.5, "unpaid": 2.0},
	"drama_queen": {"name": "Drama Queen", "icon": "trait_drama_queen", "for": "any", "never": [],
		"brief": "big mood swings",
		"text": "Every mood swing hits 60% harder. Both ways.", "swing": 1.6},
	"loyal": {"name": "Loyal", "icon": "trait_loyal", "for": "any", "never": ["union_rep"],
		"brief": "slow to quit",
		"text": "Takes three times as long to quit. Shrugs off slaps.", "patience": 3.0, "slap": 0.5},
	"insomniac": {"name": "Insomniac", "icon": "trait_insomniac", "for": "any", "never": ["workaholic"],
		"brief": "half the sleep",
		"text": "Needs half the sleep. Grumbles in bed.", "sleep": 2.0, "bed_mood": -0.2},
}
## Chance that a hire gets a second trait.
const TRAIT_SECOND := 0.45
## Career events. A month is a payday cycle: Employee of the Month is named EOTM_DELAY_TICKS after
## payday (the best score: seconds at work or training, plus EOTM_LEVEL_SCORE per level gained),
## gets EOTM_MOOD and everyone else EOTM_ENVY. BURNOUT_SECS seconds of work without sleep (workaholics
## count Defs.TRAIT_PROPS burnout x) burn a creature out: a sick day of SICK_TICKS in bed.
const EOTM_DELAY_TICKS := 30 * TICK_RATE
const EOTM_MOOD := 15.0
const EOTM_ENVY := -3.0
const EOTM_LEVEL_SCORE := 40
const EOTM_MIN_SCORE := 30
const BURNOUT_SECS := 300
const SICK_TICKS := 40 * TICK_RATE
## A resignation letter: withdrawn when its writer is slapped, paid or dropped on its work room, Break
## Room or Lair: rage gone and mood up to at least LETTER_FIXED_MOOD.
const LETTER_FIXED_MOOD := 32.0
## Drama memos: at most one per DRAMA_MEMO_GAP_MIN..MAX ticks per keeper (letters skip the queue but
## wait DRAMA_URGENT_GAP); a memo nobody had room for goes stale after DRAMA_MEMO_STALE.
const DRAMA_MEMO_GAP_MIN := 30 * TICK_RATE
const DRAMA_MEMO_GAP_MAX := 45 * TICK_RATE
const DRAMA_URGENT_GAP := 8 * TICK_RATE
const DRAMA_MEMO_STALE := 25 * TICK_RATE
## Office fires (the Arsonist): the tile stops working, creatures within OFFICE_FIRE_RADIUS lose
## OFFICE_FIRE_MOOD a second; after OFFICE_FIRE_SPREAD_TICKS it spreads to a neighbouring tile of the
## room, after OFFICE_FIRE_RUIN_TICKS the tile loses its room. At most OFFICE_FIRES_MAX per keeper.
const OFFICE_FIRE_RADIUS := 2
const OFFICE_FIRE_MOOD := -0.4
const OFFICE_FIRE_SPREAD_TICKS := 25 * TICK_RATE
const OFFICE_FIRE_RUIN_TICKS := 50 * TICK_RATE
const OFFICE_FIRES_MAX := 3

## Head Office requests (HeadOffice): every HO_GAP_MIN..MAX ticks (the first after HO_FIRST_TICKS) each
## keeper without one is offered a request; it stands for HO_OFFER_TICKS, then counts as declined. An
## accepted request runs "secs" seconds; success pays the reward, failure costs the penalty. The result
## stays on the card for HO_SHOW_TICKS.
const HO_FIRST_TICKS := 3 * 60 * TICK_RATE
const HO_GAP_MIN := 3 * 60 * TICK_RATE
const HO_GAP_MAX := 5 * 60 * TICK_RATE
const HO_OFFER_TICKS := 30 * TICK_RATE
const HO_SHOW_TICKS := 6 * TICK_RATE
## check: how HeadOffice measures it (see HeadOffice._progress). goal: the number to reach (some are
## worked out when offered). needs: what the keeper must have for it to be offered. ai: computer keepers
## may accept it. reward / penalty: [kind, amount] (HeadOffice.REWARDS / PENALTIES).
const REQUEST_PROPS := {
	"q3_gold": {"title": "Hit %s gold by Q3", "text": "Shareholders want to see a number. This number.",
		"check": "gold", "secs": 180, "needs": "", "ai": true, "reward": ["souls", 150], "penalty": ["pay_cut", 15]},
	"fire_anyone": {"title": "Fire someone. Anyone.",
		"text": "Head Office needs to see decisive leadership. Drop an employee on your portal and confirm to let them go.",
		"check": "fired", "goal": 1, "secs": 120, "needs": "staff3", "ai": false, "reward": ["gold", 600],
		"penalty": ["mood_hit", 10]},
	"nephew": {"title": "Host the Regional Manager's nephew",
		"text": "He's 'between opportunities'. Keep him on staff and in one piece for 3 minutes. Don't let him touch anything.",
		"check": "intern", "goal": 1, "secs": 180, "needs": "bed", "ai": false, "reward": ["audit_delay", 180],
		"penalty": ["surprise_audit", 60]},
	"no_strikes": {"title": "Zero strikes for 4 minutes", "text": "The board has heard the word 'union'. They'd like to stop hearing it.",
		"check": "no_strike", "goal": 1, "secs": 240, "needs": "staff2", "ai": true, "reward": ["gold", 500],
		"penalty": ["restructuring", 1]},
	"beat_rival": {"title": "Win a fight against %s", "text": "Knock out %d of their staff. Make it look like an accident.",
		"check": "ko_rival", "goal": 2, "secs": 240, "needs": "rival", "ai": false, "reward": ["free_hire", 1],
		"penalty": ["mood_hit", 8]},
	"meeting": {"title": "Have %d staff attend a meeting", "text": "Nothing says productivity like a calendar invite. They must all be in the Conference Room at once.",
		"check": "meeting", "goal": 3, "secs": 200, "needs": "conference", "ai": false, "reward": ["research", 60],
		"penalty": ["mood_hit", 8]},
	"build_room": {"title": "Build a %s by Friday", "text": "Head Office saw one in a brochure. %d more tiles of it, please.",
		"check": "room", "goal": 9, "secs": 180, "needs": "", "ai": true, "reward": ["gold", 0], "penalty": ["pay_cut", 10]},
	"audit_clean": {"title": "Survive the audit without losing anyone",
		"text": "The auditors arrive soon. Head Office wants a clean report: nobody killed, poached or walking out.",
		"check": "no_loss", "goal": 1, "secs": 0, "needs": "audit", "ai": false, "reward": ["souls", 300],
		"penalty": ["restructuring", 1]},
	"soul_drive": {"title": "Soul drive: bank %s souls", "text": "Give generously to the quarterly soul drive. Give everything.",
		"check": "souls", "secs": 180, "needs": "", "ai": true, "reward": ["gold", 700], "penalty": ["pay_cut", 10]},
	"expansion": {"title": "Claim %d more tiles", "text": "Growth! Growth is good. Head Office would like more floor, and would like it now.",
		"check": "tiles", "goal": 30, "secs": 180, "needs": "", "ai": true, "reward": ["souls", 120], "penalty": ["pay_cut", 10]},
	"slap_quota": {"title": "Morale is too high", "text": "Engagement scores are suspiciously high. Slap %d employees back down to industry standard.",
		"check": "slaps", "goal": 8, "secs": 120, "needs": "", "ai": false, "reward": ["gold", 400], "penalty": ["mood_hit", 6]},
	"no_slaps": {"title": "HR complaint pending", "text": "Somebody filed a complaint about 'the hand'. No slapping anyone for 3 minutes.",
		"check": "no_slap", "goal": 1, "secs": 180, "needs": "", "ai": true, "reward": ["souls", 150], "penalty": ["pay_cut", 10]},
	"headcount": {"title": "Grow the headcount", "text": "Hire %d new employees. Interns count. Interns always count.",
		"check": "hired", "goal": 2, "secs": 240, "needs": "portal", "ai": true, "reward": ["gold", 500], "penalty": ["mood_hit", 6]},
	"white_paper": {"title": "Publish a white paper", "text": "Bank %d research. Nobody will read it, but it must exist.",
		"check": "research", "goal": 80, "secs": 200, "needs": "research", "ai": true, "reward": ["souls", 150],
		"penalty": ["pay_cut", 10]},
	"engagement": {"title": "Engagement survey", "text": "Average staff mood must be 70 or better when the survey closes. Smile, everyone.",
		"check": "mood", "goal": 70, "secs": 150, "needs": "staff3", "ai": true, "reward": ["gold", 600],
		"penalty": ["mood_hit", 8]},
}


# --- COMBAT: drop tactics, flanking, telegraphs, retreats, targeting, notoriety ------------------
# Rules in Combat, Spells and Rivals (src/sim/rivals.gd); the view's juice in CombatFeel.

## Weight classes (0 light, 1 medium, 2 heavy; default 1): a dropped creature's splash and the view's
## hit-stop, knockback, impact sound and camera kick scale with it. Heavy hitters telegraph their
## blows: an FX "windup" WINDUP_TICKS before the hit lands.
const WEIGHT := {
	Creature.IMP: 0, Creature.GOBLIN: 0, Creature.CHERUB: 0, Creature.GREMLIN: 0, Creature.SKELETON: 0,
	Creature.TROLL: 2, Creature.PALADIN: 2, Creature.MINOTAUR: 2, Creature.ARCHANGEL: 2,
}
const WINDUP_TICKS := 8
## Drop tactics: a fighter dropped within DROP_SPLASH_RADIUS of enemies lands on them ("Surprise
## reorg!"): they take DROP_DAMAGE[weight] and are dazed (effect "stun") for DROP_STUN_TICKS[weight];
## for DROP_FLANK_TICKS its own hits count as flanking.
const DROP_SPLASH_RADIUS := 1
const DROP_DAMAGE := [6, 12, 24]
const DROP_STUN_TICKS := [20, 30, 45]
const DROP_FLANK_TICKS := 4 * TICK_RATE
## Flanking: a hit on an enemy that is busy fighting someone else (or dazed) deals FLANK_MULT damage.
const FLANK_MULT := 1.3
## Targeting: fighters weigh enemies by distance (tiles) + TARGET_HP_WEIGHT x the enemy's HP share,
## minus TARGET_GANG for one already fighting a colleague and TARGET_BOSS for one within
## BOSS_GUARD_RADIUS of their own Boss. They switch only for a target TARGET_SWITCH better.
const TARGET_HP_WEIGHT := 3.0
const TARGET_GANG := 1.5
const TARGET_BOSS := 2.5
const BOSS_GUARD_RADIUS := 5
const TARGET_SWITCH := 1.0
## A hit on the Boss calls the keeper's fighters within BOSS_CALL_RADIUS to defend him.
const BOSS_CALL_RADIUS := 8
## Fleeing creatures show it (effect "flee") this long; a Strategic Retreat lasts at most RETREAT_TICKS.
const FLEE_SHOW_TICKS := 3 * TICK_RATE
const RETREAT_TICKS := 15 * TICK_RATE

## Notoriety (Faction.notoriety, 0..NOTORIETY_MAX): how much attention a keeper draws, refreshed every
## NOTORIETY_TICKS from gold banked, staff, territory, rivals beaten, heroes beaten and minutes played.
const NOTORIETY_TICKS := 5 * TICK_RATE
const NOTORIETY_MAX := 100
const NOTORIETY_RATES := {"gold": 1.0 / 400.0, "staff": 1.5, "tiles": 1.0 / 20.0, "beaten": 15.0, "heroes": 0.5,
	"minute": 0.6}
## Skirmish audits grow with the invaded keeper's notoriety: AUDIT_BUDGET_PER_NOTORIETY extra points per
## point (at most AUDIT_BUDGET_MAX), one point less below AUDIT_EASY_BELOW. Paladins come a wave early
## from AUDIT_PALADIN_EARLY. After the first audit, a quiet branch (no fights for AUDIT_QUIET_TICKS)
## with at least AUDIT_QUIET_FROM notoriety sees the next audit AUDIT_PULL_TICKS sooner every
## AUDIT_PULL_EVERY, down to AUDIT_MIN_GAP of the interval.
const AUDIT_BUDGET_PER_NOTORIETY := 0.06
const AUDIT_BUDGET_MAX := 6
const AUDIT_EASY_BELOW := 15
const AUDIT_PALADIN_EARLY := 50
const AUDIT_QUIET_TICKS := 90 * TICK_RATE
const AUDIT_QUIET_FROM := 30
const AUDIT_PULL_TICKS := 15 * TICK_RATE
const AUDIT_PULL_EVERY := 20 * TICK_RATE
const AUDIT_MIN_GAP := 0.65

# --- QA: integration tuning -----------------------------------------------------------------
## A striking creature's memo goes out once, then at most every STRIKE_REMIND_TICKS (CreatureAI).
const STRIKE_REMIND_TICKS := 60 * TICK_RATE
## Promotions to this level and up go out as memos at once; lower ones wait in the drama memo queue
## (OfficeDrama, lowest priority), so a busy branch isn't a stream of "Promotion!".
const PROMOTION_MEMO_LEVEL := 5
## "Your staff are fighting X's staff!": once per rival keeper per FIGHT_NOTICE_TICKS (Combat), and
## each unhappy employee's complaint memo at most every COMPLAIN_NOTICE_TICKS per keeper.
const COMPLAIN_NOTICE_TICKS := 30 * TICK_RATE
## At most one rival call (Rivals.taunt) per human keeper this often, introductions and a Boss falling
## aside: three rivals each calling at their own rate made a phone-in every minute.
const RIVAL_CALL_GAP := 150 * TICK_RATE
## A kleptomaniac's "gold keeps going missing" gossip at most this often (OfficeDrama._pocket).
const KLEPTO_MEMO_TICKS := 300 * TICK_RATE
## An imp's search that found no reachable dig job isn't repeated by its keeper's other imps for
## this long, unless the dig marks change (CreatureAI._dig_hopeless).
const DIG_RETRY_TICKS := 2 * TICK_RATE


static func weight(kind: int) -> int:
	return int(WEIGHT.get(kind, 1))
