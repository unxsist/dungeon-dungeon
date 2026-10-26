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


func to_dict() -> Dictionary:
	return {
		"id": id, "name": display_name, "color": color, "gold": gold, "souls": souls, "research": research, "craft": craft,
		"heart": heart, "heart_hp": heart_hp, "hand": hand.duplicate(), "alive": alive,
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
	return f
