class_name UiCatalog
extends RefCounted
## What the HUD offers and how it describes it. Rooms come straight from Defs, so a new
## room in Defs.BUILDABLE_ROOMS / Defs.ROOM_PROPS shows up in the Rooms tab on its own
## (icon: res://assets/ui/icons/room_<name>.png, hotkey: HandController.ROOM_KEYS).
## Spells and traps come from Defs.SPELL_PROPS / Defs.TRAP_PROPS; SPELL_INFO and TRAP_INFO below
## add icons and flavour text.

## Flavour per room name. Missing entries fall back to a generic line.
const ROOM_BLURBS := {
	"Treasury": "Vault space for your gold. Every tile stores 1,000 more. Accountant Goblins audit it.",
	"Lair": "Company-issued nap cots. Staff sleep here, and nobody joins a branch without one.",
	"Break Room": "Vending machines stocked with sinner-flavoured snacks. Hungry staff are grumpy staff.",
	"Library": "Quiet floor for paperwork. The Succubus from HR does research here.",
	"Workshop": "Workbenches and anvils. The Union Rep Troll crafts here, when he isn't on strike.",
	"Training": "Punch the dummy, earn experience. Staff level up here on company time.",
	"Training Room": "Punch the dummy, earn experience. Staff level up here on company time.",
}

## Spell flavour for the Spells tab, keyed by Defs.Spell (the rules, cost, cooldown and unlock
## threshold are in Defs.SPELL_PROPS; the tab lists every spell there, in order).
## icon: res://assets/ui/icons/<icon>.png. key: optional hotkey. short: card label if the name is long.
const SPELL_INFO := {
	Defs.Spell.SUMMON_IMP: {"icon": "spell_summon_imp", "key": KEY_1,
		"blurb": "Conjure another unpaid intern on your territory. Each imp costs more than the last.",
		"hint": "Then click on your own territory."},
	Defs.Spell.OVERTIME: {"icon": "spell_overtime", "short": "Overtime",
		"blurb": "Thirty seconds of mandatory overtime: one of your creatures moves and works 50% faster. HR has noted its mood.",
		"hint": "Then click on one of your creatures."},
	Defs.Spell.REVIEW: {"icon": "spell_review", "short": "Review",
		"blurb": "Upper management drops a bolt of red tape. Enemies on the tile fail their review; those next to it get a warning.",
		"hint": "Then click on a tile. Your own staff are spared."},
	Defs.Spell.COFFEE: {"icon": "spell_coffee_break",
		"blurb": "Free coffee and donuts. Heals your creatures in the area and perks them right up.",
		"hint": "Then click: everyone of yours in the square gets a cup."},
	Defs.Spell.MEETING: {"icon": "spell_meeting", "short": "Meeting",
		"blurb": "Plant a rally flag. All fighting staff drop everything and attend; enemies nearby get minuted.",
		"hint": "Click to plant the flag. Press the button again to adjourn."},
	Defs.Spell.SICK_DAY: {"icon": "spell_sick_day",
		"blurb": "Sends a knocked-out creature home to its bed to recover. Doctor's note included.",
		"hint": "Then click on a knocked-out creature of yours."},
}

## Trap and door flavour for the Traps tab, keyed by Defs.Trap (rules in Defs.TRAP_PROPS).
const TRAP_INFO := {
	Defs.Trap.WOOD_DOOR: {"icon": "door_wood",
		"blurb": "Your staff walk right through; auditors have to knock it down first."},
	Defs.Trap.STEEL_DOOR: {"icon": "door_reinforced", "short": "Vault Door",
		"blurb": "Vault-grade. Takes three times the beating of a wooden door."},
	Defs.Trap.RED_TAPE: {"icon": "trap_red_tape",
		"blurb": "Bureaucracy, weaponised. Wraps up intruders and slows them to a crawl."},
	Defs.Trap.SHREDDER: {"icon": "trap_shredder",
		"blurb": "For sensitive documents and nosy auditors. Hurts everyone on it, and next to it."},
	Defs.Trap.ALARM: {"icon": "trap_alarm",
		"blurb": "In case of audit, ring bell. Your fighting staff come running."},
}

const CREATURE_BLURBS := {
	Defs.Creature.IMP: "Unpaid intern. Digs, claims floor, hauls gold, fortifies walls.",
	Defs.Creature.HELLHOUND: "Overworked guard dog. Cheap, loyal, eats a lot.",
	Defs.Creature.SUCCUBUS: "Lifts everyone's mood. Expensive, and a little lazy.",
	Defs.Creature.TROLL: "Strong union man. Strikes the minute payday is late.",
	Defs.Creature.GOBLIN: "Audits the treasury for extra gold. Terrified of conflict.",
	Defs.Creature.ANGEL: "Heavenly auditor. Fast, smug, and here to inspect your Heart.",
	Defs.Creature.PALADIN: "HR Compliance enforcer. Slow, armoured, hits like a rubber stamp.",
	Defs.Creature.CHERUB: "First day on the job. Weak, lost, still dangerous in numbers.",
}

const STATE_TEXT := {
	Defs.CState.IDLE: "Loitering", Defs.CState.WALK: "Walking", Defs.CState.DIG: "Digging",
	Defs.CState.CLAIM: "Claiming floor", Defs.CState.HELD: "In your hand", Defs.CState.DAZED: "Dazed",
	Defs.CState.SLEEP: "Sleeping", Defs.CState.EAT: "Snacking", Defs.CState.REINFORCE: "Reinforcing walls",
	Defs.CState.WORK: "Working", Defs.CState.FIGHT: "Fighting!", Defs.CState.STRIKE: "On strike!",
	Defs.CState.TRAIN: "Training", Defs.CState.DOWN: "Knocked out!",
}
const WORK_TEXT := {
	Defs.Creature.SUCCUBUS: "Doing HR paperwork", Defs.Creature.TROLL: "Crafting",
	Defs.Creature.GOBLIN: "Auditing the treasury",
}


static func rooms() -> Array[int]:
	return Defs.BUILDABLE_ROOMS


static func room_name(room: int) -> String:
	return String(Defs.room_prop(room, "name"))


static func room_icon(room: int) -> Texture2D:
	var key := room_name(room).to_lower().replace(" room", "").replace(" ", "_")
	var tex := UiTheme.icon("room_" + key)
	if not tex:
		tex = UiTheme.icon("room_" + room_name(room).to_lower().replace(" ", "_"))
	return tex if tex else UiTheme.icon("room_workshop")


static func room_blurb(room: int) -> String:
	return ROOM_BLURBS.get(room_name(room), "A fresh corporate initiative. Build it and see who shows up.")


## Hotkey label for a room ("2"), from the hand's key table.
static func room_hotkey(room: int) -> String:
	for key: int in HandController.ROOM_KEYS:
		if HandController.ROOM_KEYS[key] == room:
			return OS.get_keycode_string(key)
	return ""


## Creature kinds a room helps attract, and kinds that work in it.
static func room_attracts(room: int) -> Array[int]:
	var out: Array[int] = []
	for kind: int in Defs.CREATURE_PROPS:
		if (Defs.CREATURE_PROPS[kind].get("attract", {}) as Dictionary).has(room):
			out.append(kind)
	return out


static func room_workers(room: int) -> Array[int]:
	var out: Array[int] = []
	for kind: int in Defs.CREATURE_PROPS:
		if Defs.CREATURE_PROPS[kind].get("work_room", Defs.Room.NONE) == room and room != Defs.Room.NONE:
			out.append(kind)
	return out


static func spells() -> Array:
	return Defs.SPELL_PROPS.keys()


static func traps() -> Array:
	return Defs.TRAP_PROPS.keys()


static func spell_name(spell: int) -> String:
	return String(Defs.spell_prop(spell, "name"))


static func spell_label(spell: int) -> String:
	return String(SPELL_INFO.get(spell, {}).get("short", spell_name(spell)))


static func trap_label(kind: int) -> String:
	return String(TRAP_INFO.get(kind, {}).get("short", trap_name(kind)))


static func spell_icon(spell: int) -> Texture2D:
	return UiTheme.icon(String(SPELL_INFO.get(spell, {}).get("icon", "spell_locked")))


static func trap_name(kind: int) -> String:
	return String(Defs.trap_prop(kind, "name"))


static func trap_icon(kind: int) -> Texture2D:
	return UiTheme.icon(String(TRAP_INFO.get(kind, {}).get("icon", "craft")))


static func spell_cost(spell: int, client: Client) -> int:
	if spell == Defs.Spell.SUMMON_IMP:
		return Defs.summon_imp_cost(client.state.count_creatures(client.faction, Defs.Creature.IMP))
	return int(Defs.spell_prop(spell, "souls", 0))


## Seconds until the spell is ready again (0 when ready).
static func spell_wait(spell: int, client: Client) -> float:
	return maxf(0.0, (client.state.arsenal.ready_at(client.faction, spell) - client.state.tick) * Defs.TICK_DT)


static func activity(c: Creature) -> String:
	var verb: String = STATE_TEXT.get(c.state, "Busy")
	if c.state == Defs.CState.WORK:
		verb = WORK_TEXT.get(c.kind, verb)
	if c.state == Defs.CState.WALK and c.carry > 0:
		verb = "Hauling %d gold" % c.carry
	return verb


static func mood_word(mood: float) -> String:
	if mood >= 70:
		return "Happy"
	if mood >= Defs.MOOD_COMPLAIN:
		return "Content"
	if mood >= Defs.MOOD_FIGHT:
		return "Grumpy"
	if mood >= Defs.MOOD_QUIT:
		return "Furious"
	return "Quitting!"


static func mood_color(mood: float) -> Color:
	if mood >= Defs.MOOD_COMPLAIN:
		return Color("4fae3f")
	if mood >= Defs.MOOD_FIGHT:
		return Color("f0a020")
	return Color("d8342a")


## Icon for a notice, guessed from its text (notices are plain strings from the host).
static func notice_icon(text: String) -> String:
	var t := text.to_lower()
	if "quit" in t or "walked out" in t:
		return "exit"
	if "joined" in t:
		return "staff"
	if "payday" in t:
		return "clock"
	if "soul" in t:
		return "soul"
	if "gold" in t:
		return "gold"
	if "hand" in t:
		return "hand"
	if "imp" in t:
		return "imp"
	if "dig" in t:
		return "dig"
	return "warning"


## Bad news gets a red edge in the log.
static func notice_is_bad(text: String) -> bool:
	var t := text.to_lower()
	for w in ["not ", "quit", "could not", "denied", "too ", "desync", "full", "only", "nobody", "strike", "brawl"]:
		if w in t:
			return true
	return false
