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
	# Rooms part.
	"HR Office": "Cubicles of reflection. Knocked-out rivals sign here, and captured auditors sit their exit interview.",
	"Shredding & Recycling": "Nothing is wasted in Hell. The dead become souls, and now and then a Temp Worker.",
	"Conference Room": "Unhappy staff attend meetings here. Morale goes up. Productivity does not.",
	"Server Room": "Racks of blinking lights make research and crafting. Too many, and IT Support had better be on staff.",
}
## Rooms part: button labels for long room names, and icons named differently from the room.
const ROOM_LABELS := {Defs.Room.RECYCLING: "Recycling", Defs.Room.CONFERENCE: "Conference"}
const ROOM_ICONS := {Defs.Room.RECYCLING: "room_recycling"}

## Spells for the Spells tab, keyed by Defs.Spell (the rules, cost, cooldown and unlock
## threshold are in Defs.SPELL_PROPS; the tab lists every spell there, in order). spell_text()
## builds the plain "what it does" from those numbers; flavour is the joke underneath.
## icon: res://assets/ui/icons/<icon>.png. key: optional hotkey. short: card label if the name is
## long (else long names show their last word).
const SPELL_INFO := {
	Defs.Spell.SUMMON_IMP: {"icon": "spell_summon_imp", "key": KEY_1,
		"flavour": "Another unpaid intern, fresh from the pit."},
	Defs.Spell.OVERTIME: {"icon": "spell_overtime", "short": "Overtime",
		"flavour": "HR has noted its mood."},
	Defs.Spell.REVIEW: {"icon": "spell_review", "short": "Review",
		"flavour": "Upper management drops a bolt of red tape."},
	Defs.Spell.COFFEE: {"icon": "spell_coffee_break",
		"flavour": "Free coffee and donuts. Perks everyone right up."},
	Defs.Spell.MEETING: {"icon": "spell_rally",
		"flavour": "All-hands meeting. Attendance is mandatory, survival is not."},
	Defs.Spell.SICK_DAY: {"icon": "spell_sick_day",
		"flavour": "Doctor's note included."},
	# COMBAT: battle spells.
	Defs.Spell.RETREAT: {"icon": "spell_retreat", "short": "Retreat",
		"flavour": "Not running away. Repositioning for long-term value."},
	Defs.Spell.TEAM_BUILDING: {"icon": "spell_team_building", "short": "Team Building",
		"flavour": "Nothing bonds a team like hitting someone else together."},
	Defs.Spell.MANDATORY_FUN: {"icon": "spell_mandatory_fun", "short": "Mandatory Fun",
		"flavour": "Attendance is compulsory. Enjoyment is monitored."},
}

## Traps and doors for the Traps tab, keyed by Defs.Trap (rules in Defs.TRAP_PROPS; trap_text()
## builds the plain description).
const TRAP_INFO := {
	Defs.Trap.WOOD_DOOR: {"icon": "door_wood",
		"flavour": "Auditors have to knock first. Repeatedly."},
	Defs.Trap.STEEL_DOOR: {"icon": "door_reinforced", "short": "Vault Door",
		"flavour": "Vault-grade. Heaven's battering rams hate it."},
	Defs.Trap.RED_TAPE: {"icon": "trap_red_tape",
		"flavour": "Bureaucracy, weaponised."},
	Defs.Trap.SHREDDER: {"icon": "trap_shredder",
		"flavour": "For sensitive documents and nosy auditors."},
	Defs.Trap.ALARM: {"icon": "trap_alarm",
		"flavour": "In case of audit, ring bell."},
}

const CREATURE_BLURBS := {
	Defs.Creature.IMP: "Unpaid intern. Digs, claims floor, hauls gold, fortifies walls.",
	Defs.Creature.HELLHOUND: "Overworked guard dog. Cheap, loyal, eats a lot.",
	Defs.Creature.SUCCUBUS: "Lifts everyone's mood. Expensive, and a little lazy.",
	Defs.Creature.TROLL: "Strong union man. Strikes the minute payday is late.",
	Defs.Creature.GOBLIN: "Audits the treasury for extra gold. Terrified of conflict.",
	Defs.Creature.ANGEL: "Heavenly auditor. Fast, smug, and here to wake the Boss.",
	Defs.Creature.PALADIN: "HR Compliance enforcer. Slow, armoured, hits like a rubber stamp.",
	Defs.Creature.CHERUB: "First day on the job. Weak, lost, still dangerous in numbers.",
	# STAFF part
	Defs.Creature.VAMPIRE: "Throws Cease & Desist letters that drain life. Bills by the hour. Allergic to holy light.",
	Defs.Creature.MINOTAUR: "Tough as a quarterly target. Staff nearby work faster and hate it. Calls meetings.",
	Defs.Creature.GREMLIN: "Re-arms traps, patches doors, hacks rivals' defences. Zaps when cornered.",
	Defs.Creature.SKELETON: "Recycled temp. No pay, no food, no sleep, no future. Contract ends soon.",
	Defs.Creature.SERAPH: "Heavenly safety inspector. Beams you from afar and condemns your traps.",
	Defs.Creature.ARCHANGEL: "Leads late audits. Heals his team, smites crowds, calls mandatory trainings.",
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
	Defs.Creature.VAMPIRE: "Litigating", Defs.Creature.MINOTAUR: "Holding a meeting",
	Defs.Creature.GREMLIN: "Fixing the servers", Defs.Creature.SKELETON: "Temping",
}


static func rooms() -> Array[int]:
	return Defs.BUILDABLE_ROOMS


static func room_name(room: int) -> String:
	return String(Defs.room_prop(room, "name"))


static func room_icon(room: int) -> Texture2D:
	if ROOM_ICONS.has(room):
		return UiTheme.icon(ROOM_ICONS[room])
	var key := room_name(room).to_lower().replace(" room", "").replace(" ", "_")
	var tex := UiTheme.icon("room_" + key)
	if not tex:
		tex = UiTheme.icon("room_" + room_name(room).to_lower().replace(" ", "_"))
	return tex if tex else UiTheme.icon("room_workshop")


## The short label of a room for buttons ("Recycling" for Shredding & Recycling).
static func room_label(room: int) -> String:
	return ROOM_LABELS.get(room, room_name(room))


static func room_blurb(room: int) -> String:
	return ROOM_BLURBS.get(room_name(room), "A fresh corporate initiative. Build it and see who shows up.")


## Hotkey label for a room ("2"), from the hand's key table.
## The room's build key as the player has bound it ("3", "Shift+2"; "" when unbound).
static func room_hotkey(room: int) -> String:
	var action: StringName = HandController.ROOM_ACTIONS.get(room, &"")
	if action == &"":
		return ""
	var ks := Keybinds.keys(action)
	return Keybinds.key_name(ks[0]) if not ks.is_empty() else ""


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
	var n := spell_name(spell)
	if n.length() > 12:
		n = n.get_slice(" ", n.get_slice_count(" ") - 1)
	return String(SPELL_INFO.get(spell, {}).get("short", n))


static func trap_label(kind: int) -> String:
	return String(TRAP_INFO.get(kind, {}).get("short", trap_name(kind)))


static func spell_icon(spell: int) -> Texture2D:
	return UiTheme.icon(String(SPELL_INFO.get(spell, {}).get("icon", "spell_locked")))


static func trap_name(kind: int) -> String:
	return String(Defs.trap_prop(kind, "name"))


static func trap_icon(kind: int) -> Texture2D:
	return UiTheme.icon(String(TRAP_INFO.get(kind, {}).get("icon", "craft")))


## The rally spell (the one that plants a flag), whatever SIM calls it.
static func rally_spell() -> int:
	for s: int in Defs.SPELL_PROPS:
		if String(Defs.spell_prop(s, "target", "")) == "flag":
			return s
	return -1


static func _secs(ticks: Variant) -> String:
	return "%d s" % roundi(float(ticks) / Defs.TICK_RATE)


static func _pct(k: Variant) -> String:
	return "%d%%" % roundi(float(k) * 100.0)


## What a spell does, in plain words, with its numbers from Defs.SPELL_PROPS.
static func spell_text(spell: int) -> String:
	var p: Dictionary = Defs.SPELL_PROPS.get(spell, {})
	var r := int(p.get("radius", 0))
	var square := "%dx%d" % [2 * r + 1, 2 * r + 1]
	# COMBAT: battle spells.
	if p.has("retreat"):
		return "Your staff in a %s square drop the fight and fall back to the Lair or the Boss, ignoring enemies on the way (up to %s). A Rally Flag inside the square comes down too." % [square, _secs(Defs.RETREAT_TICKS)]
	if p.has("boost"):
		return "Your creatures in a %s square hit %s harder for %s." % [square, _pct(float(p["boost"]) - 1.0), _secs(p.get("boost_ticks", 0))]
	if p.has("daze_ticks"):
		return "Every enemy in a %s square is dazed for %s: they stand there seeing stars while your staff hit them (dazed enemies take flanking damage)." % [square, _secs(p["daze_ticks"])]
	match String(p.get("target", "")):
		"own_floor":
			return "Creates a new imp on your territory. Imps dig, claim floor, haul gold and fortify walls. Every imp you have makes the next one cost more."
		"flag":
			return "Plants a flag anywhere, even inside a rival's branch. All your fighters (not imps or goblins) drop what they are doing, march to it and fight anything within %d tiles. Next to a rival's Boss, the meeting becomes a hostile takeover. Cast it again to call them back to work." % r
		"own_down":
			return "Teleports one of your knocked-out creatures to a free Lair bed and heals it to %s, so nobody can finish it off." % _pct(p.get("heal", 0))
	if p.has("duration"):
		return "One of your creatures walks %s faster and works %s faster for %s. It costs %d mood." % [
			_pct(float(p.get("speed", 1.0)) - 1.0), _pct(float(p.get("work", 1.0)) - 1.0), _secs(p["duration"]), absi(int(p.get("mood", 0)))]
	if p.has("damage"):
		return "Hits every enemy on the target tile for %d damage, and enemies around it (%s) for %d. Your own staff are spared." % [
			int(p["damage"]), square, int(p.get("splash", 0))]
	if p.has("heal"):
		return "Heals your creatures in a %s square by %s of their HP and gives them %d energy." % [square, _pct(p["heal"]), int(p.get("energy", 0))]
	return "A fresh corporate initiative."


## How to aim a spell.
static func spell_how(spell: int) -> String:
	match String(Defs.spell_prop(spell, "target", "")):
		"own_floor":
			return "Click on your own territory."
		"own_creature":
			return "Click on one of your creatures."
		"own_down":
			return "Click on a knocked-out creature of yours."
		"flag":
			return "Click on any open floor, yours or a rival's, to plant the flag. Press the button again to call the meeting off."
		"area":
			if Defs.spell_prop(spell, "retreat", false):
				return "Click on a fight: your staff in the square fall back."  # COMBAT
			return "Click on the floor: everyone of yours in the square gets it."
	return "Click on a floor tile."


## What a trap or door does, in plain words, with its numbers from Defs.TRAP_PROPS.
static func trap_text(kind: int) -> String:
	var p: Dictionary = Defs.TRAP_PROPS.get(kind, {})
	if p.get("door", false):
		return "A door for a 1-tile corridor. Your staff walk through; heroes and rival staff must break it down first (%d HP)." % int(p.get("hp", 0))
	var rearm := " Re-arms after %s." % _secs(p["rearm"]) if p.has("rearm") else ""
	if p.has("slow"):
		return "Tangles every enemy that steps on it: they move at %s speed for %s.%s" % [_pct(p["slow"]), _secs(p.get("slow_ticks", 0)), rearm]
	if p.has("damage"):
		return "Deals %d damage to every enemy that steps on it, and %d to enemies next to it.%s" % [int(p["damage"]), int(p["damage"]) / 2, rearm]
	if p.has("rally_ticks"):
		return "Rings when an enemy steps within %d tiles: your fighters run to it for %s.%s" % [int(p.get("radius", 0)), _secs(p["rally_ticks"]), rearm]
	return "A fresh corporate initiative."


static func spell_cost(spell: int, client: Client) -> int:
	if spell == Defs.Spell.SUMMON_IMP:
		return Defs.summon_imp_cost(client.state.count_creatures(client.faction, Defs.Creature.IMP))
	return int(Defs.spell_prop(spell, "souls", 0))


## Seconds until the spell is ready again (0 when ready).
static func spell_wait(spell: int, client: Client) -> float:
	return maxf(0.0, (client.state.arsenal.ready_at(client.faction, spell) - client.state.tick) * Defs.TICK_DT)


static func activity(c: Creature) -> String:
	if c.faction == Defs.NEUTRAL:
		return neutral_activity(c)
	var verb: String = STATE_TEXT.get(c.state, "Busy")
	if c.state == Defs.CState.WORK:
		verb = WORK_TEXT.get(c.kind, verb)
	if c.state == Defs.CState.WALK and c.carry > 0:
		verb = "Hauling %d gold" % c.carry
	# Rooms part: staff sitting in a Conference Room meeting idle on a seat (target set).
	if c.state == Defs.CState.IDLE and c.target.x >= 0 and not Defs.is_hero(c.kind):
		verb = "In a meeting"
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
		return UiTheme.GOOD
	if mood >= Defs.MOOD_FIGHT:
		return UiTheme.WARN
	return UiTheme.BAD


## Icon for a notice, guessed from its text (notices are plain strings from the host).
static func notice_icon(text: String) -> String:
	var t := text.to_lower()
	var ex := explore_notice_icon(t)
	if ex != "":
		return ex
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


## An order the host turned down (the same texts AudioDirector buzzes at).
static func is_refusal(text: String) -> bool:
	for k in ["Not enough", "can only", "only be", "Rooms go on", "denied", "too much", "hand is full"]:
		if text.contains(k):
			return true
	return false


## Bad news gets a red edge in the log.
static func notice_is_bad(text: String) -> bool:
	var t := text.to_lower()
	for w in ["not ", "quit", "could not", "denied", "too ", "desync", "full", "only", "nobody", "strike", "brawl"]:
		if w in t:
			return true
	return false



# --- Explore: points of interest, neutral creatures, corporate events ------------------------

## Notice icon for exploration and corporate event memos (t lower case), "" if none fits.
static func explore_notice_icon(t: String) -> String:
	if t.begins_with("memo from head office"):
		for e: String in CorpEvents.INFO:
			if CorpEvents.title(e).to_lower() in t:
				return CorpEvents.icon(e)
	for pair: Array in [["mimic", "poi_mimic"], ["lost property", "poi_crate"], ["gem seam", "poi_gem"],
			["soul vent", "poi_vent"], ["abandoned", "poi_ruin"], ["ex-employee", "poi_ruin"],
			["heavenly field office", "poi_outpost"], ["petty cash", "poi_outpost"], ["walk-in", "poi_ruin"],
			["fire drill", "ev_fire_drill"], ["quarter", "ev_quarter_end"], ["team-building", "ev_retreat"],
			["surprise inspection", "ev_inspection"], ["back to work", "clock"]]:
		if String(pair[0]) in t:
			return pair[1]
	return ""


## What a neutral creature (an applicant, an ex-employee, an outpost guard) is up to.
static func neutral_activity(c: Creature) -> String:
	var hero := Defs.is_hero(c.kind)
	if c.state == Defs.CState.SLEEP:
		if hero:
			return "Asleep at the field office"
		return "Asleep at a desk (disgruntled)" if c.mood < Defs.MOOD_FIGHT else "Asleep at a desk (walk-in applicant)"
	if c.state == Defs.CState.FIGHT:
		return "Defending Heaven's petty cash" if hero else "Demanding severance"
	if c.state == Defs.CState.DOWN:
		return "Reconsidering its options"
	return "On patrol" if hero else "Looking for its old boss"
