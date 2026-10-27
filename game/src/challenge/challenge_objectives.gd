class_name ChallengeObjectives
extends Objectives
## Objectives for a challenge (Challenges): the campaign's, plus a few kinds and trigger actions
## the challenges need. Host-only, like Objectives.
##   objective  paid_up {n}     n of your staff owe nothing (nobody is waiting for wages)
##   action     owe: k          every one of your staff is owed k paydays' wages (a strike brewing)
##   action     mood: m         every one of your staff is in mood m (0-100)
##   action     craft: n        n crafting points for your Workshop
##   action     research: n     n research points (spells clear as usual)


## The replicated status keeps the challenge mark (ChallengeRuntime and loading a save look for it).
func status() -> Dictionary:
	var st := super()
	st["challenge"] = String(lv["mission"].get("id", ""))
	return st


func _value(o: Dictionary) -> int:
	match String(o["kind"]):
		"paid_up":
			var n := 0
			for c: Creature in state.creatures.values():
				if c.faction == f and int(Defs.cprop(c.kind, "wage", 0)) > 0 and c.owed <= 0:
					n += 1
			return n
	return super(o)


func _act(a: Dictionary) -> void:
	super(a)
	var fac := state.factions[f]
	if a.has("owe"):
		for c in _mine():
			sim.ai.add_owed(c, int(Defs.cprop(c.kind, "wage", 0)) * int(a["owe"]))
	if a.has("mood"):
		for c in _mine():
			sim.ai.change_mood(c, float(a["mood"]) - float(sim.ai.brain(c)["mood"]))
	if a.has("craft") or a.has("research"):
		sim.add_stock(f, fac.research + int(a.get("research", 0)), fac.craft + int(a.get("craft", 0)))


## The player's staff (wage earners), oldest first.
func _mine() -> Array[Creature]:
	var out: Array[Creature] = []
	var ids := state.creatures.keys()
	ids.sort()
	for id: int in ids:
		var c: Creature = state.creatures[id]
		if c.faction == f and int(Defs.cprop(c.kind, "wage", 0)) > 0 and Defs.creature_prop(c.kind, "needs"):
			out.append(c)
	return out
