class_name UiCatalog
extends RefCounted
## What the HUD offers and how it describes it. Rooms come straight from Defs, so a new
## room in Defs.BUILDABLE_ROOMS / Defs.ROOM_PROPS shows up in the Rooms tab on its own
## (icon: res://assets/ui/icons/room_<name>.png, hotkey: HandController.ROOM_KEYS).
## Spells are listed in SPELLS below; add an entry (and a Hand mode) for each new one.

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

## Spells shown in the Spells tab. "mode" is the HandController mode the button enters.
const SPELLS := [
	{
		"id": "summon_imp", "name": "Summon Imp", "icon": "spell_summon_imp", "mode": HandController.Mode.SUMMON, "key": KEY_1,
		"blurb": "Conjure another unpaid intern on your territory. Each imp costs more than the last.",
	},
]
## Locked spell slots shown after the real ones, so the tab reads as a growing spellbook.
const LOCKED_SPELLS := [
	{"name": "Overtime", "icon": "spell_overtime", "blurb": "Mandatory overtime: speeds up a creature. Classified: needs research."},
	{"name": "Smite", "icon": "spell_smite", "blurb": "A lightning bolt from upper management. Classified: needs research."},
	{"name": "Sick Day", "icon": "spell_heal", "blurb": "Patches up the wounded. Classified: needs research."},
]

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


static func spell_cost(spell: Dictionary, client: Client) -> int:
	match spell["id"]:
		"summon_imp":
			return Defs.summon_imp_cost(client.state.count_creatures(client.faction, Defs.Creature.IMP))
	return int(spell.get("souls", 0))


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
