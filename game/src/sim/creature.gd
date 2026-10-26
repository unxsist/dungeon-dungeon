class_name Creature
extends RefCounted
## Replicated creature state. Host-only AI data lives in Simulation.brains.

var id := 0
var kind := Defs.Creature.IMP
var faction := 0
## Logical tile. While walking this is already the destination of the current step.
var tile := Vector2i.ZERO
## Step interpolation: moving from from_tile to tile between ticks t0 and t1.
var from_tile := Vector2i.ZERO
var t0 := 0
var t1 := 0
var state := Defs.CState.IDLE
## Tile the creature is working on (wall being dug, tile being claimed).
var target := Vector2i(-1, -1)
var level := 1
## Experience towards the next level (Defs.xp_to_next)
var xp := 0
var hp := 1
var carry := 0
var slapped_until := 0
## Needs, 0..100 (only creatures with "needs")
var energy := 100
var food := 100
var mood := Defs.MOOD_START
## Wages owed (unpaid payday)
var owed := 0


func is_moving(tick: int) -> bool:
	return tick < t1


func to_dict() -> Dictionary:
	return {
		"id": id, "kind": kind, "faction": faction,
		"tile": tile, "from": from_tile, "t0": t0, "t1": t1,
		"state": state, "target": target, "level": level, "xp": xp, "hp": hp,
		"carry": carry, "slapped": slapped_until, "energy": energy, "food": food,
		"mood": mood, "owed": owed,
	}


static func from_dict(d: Dictionary) -> Creature:
	var c := Creature.new()
	c.id = d["id"]
	c.kind = d["kind"]
	c.faction = d["faction"]
	c.tile = d["tile"]
	c.from_tile = d["from"]
	c.t0 = d["t0"]
	c.t1 = d["t1"]
	c.state = d["state"]
	c.target = d["target"]
	c.level = d["level"]
	c.xp = d["xp"]
	c.hp = d["hp"]
	c.carry = d["carry"]
	c.slapped_until = d["slapped"]
	c.energy = d["energy"]
	c.food = d["food"]
	c.mood = d["mood"]
	c.owed = d["owed"]
	return c
