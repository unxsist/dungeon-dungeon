class_name Tutorial
extends RefCounted
## Orientation Day: the guided first match. This file is the script of it: the match settings,
## the steps (each with a narrator line, a checklist of goals and what the pointer shows), and
## the goal checks, which read the replicated state (a client mirror) plus a few facts the guide
## latched from events (camera moved, a creature slapped, ...). A goal, once true, stays done, so
## a step the player finished early is skipped when its turn comes.
##
## TutorialGuide (UI side) runs the steps; TutorialHost (host side, single player) sets the map
## up and lends a hand (research grants, the audit, a knock-out, a tunnel to the rival).

## The fixed map: a small 1v1 against an idle rival with a ready-made base.
const SEED := 4711
const SIZE := 48
## Gold the imps must bring in during "haul".
const HAUL_GOLD := 200
## Fighters near the Boss (Chebyshev tiles) for "guard".
const GUARD_RADIUS := 6

## id, the narrator line (Narrator.LINES), title, goals [[id, text, hint]]. Goal ids are checked
## in check(); "ack" steps offer a "Got it" button.
const STEPS: Array[Dictionary] = [
	{"id": "camera", "say": "tut_welcome", "title": "Look around", "goals": [
		["camera", "Look around your branch", "W A S D or middle-drag to move · wheel to zoom · Q E to turn"]]},
	{"id": "dig", "say": "tut_dig", "title": "Strike gold", "goals": [
		["mark_gold", "Mark the gold seam for digging", "Hold the left mouse button and drag over the gold"]]},
	{"id": "haul", "say": "tut_haul", "title": "Imps at work", "goals": [
		["gold_in", "Imps bring in %d gold" % HAUL_GOLD, "They dig it out and carry it to the Boss's office"]]},
	{"id": "treasury", "say": "tut_treasury", "title": "A Treasury", "goals": [
		["treasury", "Build a Treasury", "Rooms tab · Treasury · drag on your claimed floor"]]},
	{"id": "rooms", "say": "tut_rooms", "title": "Staff facilities", "goals": [
		["lair", "Build a Lair", "One bed per recruit. Need floor? Mark more earth to dig"],
		["break_room", "Build a Break Room", "Vending machines keep the staff fed"]]},
	{"id": "portal", "say": "tut_portal", "title": "Recruitment", "goals": [
		["portal", "Claim the portal", "Mark a tunnel to it; your imps claim it"],
		["recruit", "Hire your first recruit", "Applicants arrive through your portal"]]},
	{"id": "payday", "say": "tut_payday", "title": "Payday", "ack": true, "goals": [
		["payday", "Check the payday clock", "Hover it in the top bar. Keep enough gold for wages"]]},
	{"id": "library", "say": "tut_library", "title": "Research", "goals": [
		["library", "Build a Library", "Staff research spells there"]]},
	{"id": "spell", "say": "tut_spell", "title": "Your first spell", "goals": [
		["cast", "Cast Mandatory Overtime on a recruit", "Spells tab · Mandatory Overtime · click one of your staff"]]},
	{"id": "hand", "say": "tut_hand", "title": "Hands-on management", "goals": [
		["pick", "Pick up a creature", "Left-click it"],
		["drop", "Drop it on your floor", "Right-click where it should work"],
		["slap", "Slap a creature", "Right-click it: it hurries, and resents it"]]},
	{"id": "workshop", "say": "tut_workshop", "title": "Security", "goals": [
		["workshop", "Build a Workshop", "Trolls craft traps and doors there"],
		["trap", "Order a trap or a door", "Traps tab · pick one · click your floor"],
		["armed", "An imp installs it", "Imps fetch it from the Workshop"]]},
	{"id": "audit", "say": "tut_audit", "title": "The audit", "goals": [
		["guard", "Get two fighters near the Boss", "Pick them up and drop them by his office"],
		["repel", "Repel the auditors", "They come through the Pearly Gate"]]},
	{"id": "rescue", "say": "tut_rescue", "title": "Man down", "goals": [
		["rescue", "Get the knocked-out employee back up", "Imps carry KO'd staff to a Lair bed, or carry it there yourself"]]},
	{"id": "takeover", "say": "tut_takeover", "title": "Hostile takeover", "goals": [
		["flag", "Plant the Rally Flag on the rival's ground", "Spells tab · Rally Flag · click their floor"],
		["close", "Close the rival branch", "Fighters at the flag raid the rival's Boss"]]},
	{"id": "done", "say": "tut_done", "title": "Orientation complete", "goals": [
		["finish", "Orientation complete!", "Carry on, or head back to the main menu"]]},
]


## Match settings (MatchConfig keys) of Orientation Day.
static func config() -> Dictionary:
	# DRAMA: no traits or requests. QA: no corporate events either (a fire drill mid-lesson, and its
	# announcement would cut a briefing short).
	return {"size": SIZE, "keepers": 2, "ai": "easy", "seed": SEED, "heroes": false, "drama": false, "events": false}


static func step_index(id: String) -> int:
	for i in STEPS.size():
		if STEPS[i]["id"] == id:
			return i
	return -1


static func goal_ids(i: int) -> Array[String]:
	var out: Array[String] = []
	for g: Array in STEPS[i]["goals"]:
		out.append(g[0])
	return out


# --- Places on the map -----------------------------------------------------------------

static func toward_centre(g: Grid, p: Vector2i) -> Vector2i:
	return Vector2i(signi(g.width / 2 - p.x), signi(g.height / 2 - p.y))


## Centre of the keeper's guaranteed gold seam (MapGen._build_start).
static func seam(st: GameState, f: int) -> Vector2i:
	var h := st.factions[f].heart
	return h + toward_centre(st.grid, h) * 5


## The keeper's starter portal.
static func portal(st: GameState, f: int) -> Vector2i:
	var h := st.factions[f].heart
	return h + toward_centre(st.grid, h) * MapGen.STARTER_PORTAL_DISTANCE


## The other keeper (Orientation Day is a 1v1).
static func rival(st: GameState, f: int) -> int:
	for fac in st.factions:
		if fac.id != f:
			return fac.id
	return -1


## Where the flag goes: the edge of the rival Boss's office on the side facing you (or the
## nearest floor of theirs beyond it).
static func rival_ground(st: GameState, f: int) -> Vector2i:
	var r := rival(st, f)
	if r < 0:
		return Vector2i(-1, -1)
	var h := st.factions[r].heart
	var dir := toward_centre(st.grid, h)
	for d in [2, 3, 4, 5, 6]:
		var p: Vector2i = h + dir * d
		if st.grid.in_bounds(p) and st.grid.is_owned_by(p, r) and st.grid.is_walkable(p):
			return p
	return h + dir * 3


static func room_tiles(st: GameState, f: int, room: int) -> int:
	var g := st.grid
	var n := 0
	for i in g.room.size():
		if g.room[i] == room and g.owner[i] == f + 1:
			n += 1
	return n


static func is_recruit(c: Creature) -> bool:
	return Defs.creature_prop(c.kind, "needs") and not Defs.is_hero(c.kind)


static func is_fighter(c: Creature) -> bool:
	return is_recruit(c) and not Defs.cprop(c.kind, "coward", false)


# --- Goal checks ---------------------------------------------------------------------

## Is the goal met in this state? facts: what the guide latched from events and the view
## ("camera", "pick", "drop", "slap", "cast", "payday", "rescued", "flag", "start_gold").
static func check(goal: String, st: GameState, f: int, facts: Dictionary) -> bool:
	var me := st.factions[f]
	var g := st.grid
	match goal:
		"camera", "pick", "drop", "slap", "payday", "rescued":
			return bool(facts.get(goal, false))
		"rescue":
			return bool(facts.get("rescued", false))
		"mark_gold":
			var s := seam(st, f)
			for dy in range(-1, 1):
				for dx in range(-1, 2):
					var p := s + Vector2i(dx, dy)
					if g.in_bounds(p) and (g.is_marked_by(p, f) or g.get_kind(p) != Defs.Tile.GOLD):
						return true
			for i in g.kind.size():
				if g.kind[i] == Defs.Tile.GOLD and g.marks[i] & (1 << f):
					return true
			return false
		"gold_in":
			return int(me.stats.get("gold", 0)) >= HAUL_GOLD or me.gold >= int(facts.get("start_gold", me.gold + 1)) + HAUL_GOLD
		"treasury":
			return room_tiles(st, f, Defs.Room.TREASURY) > 0
		"lair":
			return room_tiles(st, f, Defs.Room.LAIR) > 0
		"break_room":
			return room_tiles(st, f, Defs.Room.BREAK_ROOM) > 0
		"library":
			return room_tiles(st, f, Defs.Room.LIBRARY) > 0
		"workshop":
			return room_tiles(st, f, Defs.Room.WORKSHOP) > 0
		"portal":
			for i in g.kind.size():
				if g.kind[i] == Defs.Tile.PORTAL and g.owner[i] == f + 1:
					return true
			return false
		"recruit":
			for c: Creature in st.creatures.values():
				if c.faction == f and is_recruit(c):
					return true
			return false
		"cast":
			if bool(facts.get("cast", false)):
				return true
			for s: int in st.arsenal.cooldowns.get(f, {}):
				if s != Defs.Spell.SUMMON_IMP:
					return true
			return false
		"trap", "armed":
			for p: Vector2i in st.arsenal.traps:
				var rec: Dictionary = st.arsenal.traps[p]
				if int(rec["f"]) == f and (goal == "trap" or int(rec["s"]) == Defs.TrapState.ARMED):
					return true
			return false
		"guard":
			var near := 0
			for c: Creature in st.creatures.values():
				if c.faction == f and is_fighter(c) and maxi(absi(c.tile.x - me.heart.x), absi(c.tile.y - me.heart.y)) <= GUARD_RADIUS:
					near += 1
			return near >= 2
		"repel":
			if st.wave < 1:
				return false
			for c: Creature in st.creatures.values():
				if c.faction == Defs.HEROES:
					return false
			return true
		"flag":
			if bool(facts.get("flag", false)):
				return true
			var p := st.arsenal.rally_of(f)
			return g.in_bounds(p) and g.get_owner(p) >= 0 and g.get_owner(p) != f
		"close":
			var r := rival(st, f)
			return r >= 0 and not st.factions[r].alive
	return false
