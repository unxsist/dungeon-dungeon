class_name Faction
extends RefCounted
## Replicated faction (player / AI keeper) state.

var id := 0
var display_name := ""
var color := Color.WHITE
var gold := 0
var souls := 0
## Work output banked for later milestones (spells, traps).
var research := 0
var craft := 0
## Center tile of the faction's heart.
var heart := Vector2i(-1, -1)
var heart_hp := Defs.HEART_HP
## Creature ids held in the keeper's hand, last picked up is last.
var hand: Array[int] = []
var alive := true
## Pearly Gate where this keeper's hero waves arrive ((-1, -1): the nearest gate).
var gate := Vector2i(-1, -1)
## KeeperAI difficulty (KeeperAI.Level) when an AI runs this keeper, -1 for a human.
var ai := -1
## Match statistics (MatchRules.STAT_KEYS -> int), refreshed every few seconds.
var stats: Dictionary = {}
## Who closed this branch (a keeper faction or Defs.HEROES) and when; -1 while alive.
var defeated_by := -1
var defeated_at := -1
## Portal: tick the next recruit is due (-1: not recruiting), and why not when blocked:
## "" (recruiting), "no_portal", "no_lair", "lair_full", "max_staff", "no_rooms" (no room mix
## attracts anyone yet).
var next_recruit_tick := -1
var recruit_block := ""
# --- COMBAT ---
## The rival persona running this keeper (Rivals.PERSONAS key; "" for humans and plain AIs).
var persona := ""
## How much attention the keeper draws (0..Defs.NOTORIETY_MAX, Rivals): audits and rivals scale with it.
var notoriety := 0


func to_dict() -> Dictionary:
	return {
		"id": id, "name": display_name, "color": color, "gold": gold, "souls": souls, "research": research, "craft": craft,
		"heart": heart, "heart_hp": heart_hp, "hand": hand.duplicate(), "alive": alive,
		"gate": gate, "ai": ai, "stats": stats.duplicate(), "defeated_by": defeated_by, "defeated_at": defeated_at,
		"next_recruit": next_recruit_tick, "recruit_block": recruit_block,
		"persona": persona, "notoriety": notoriety,  # COMBAT
	}


static func from_dict(d: Dictionary) -> Faction:
	var f := Faction.new()
	f.id = d["id"]
	f.display_name = d["name"]
	f.color = d["color"]
	f.gold = d["gold"]
	f.souls = d["souls"]
	f.research = d["research"]
	f.craft = d["craft"]
	f.heart = d["heart"]
	f.heart_hp = d["heart_hp"]
	f.hand.assign(d["hand"])
	f.alive = d["alive"]
	f.gate = d["gate"]
	f.ai = d["ai"]
	f.stats = (d["stats"] as Dictionary).duplicate()
	f.defeated_by = d["defeated_by"]
	f.defeated_at = d["defeated_at"]
	f.next_recruit_tick = d.get("next_recruit", -1)
	f.recruit_block = d.get("recruit_block", "")
	f.persona = d.get("persona", "")  # COMBAT
	f.notoriety = d.get("notoriety", 0)
	return f
