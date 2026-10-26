class_name Arsenal
extends RefCounted
## Replicated state of the keepers' powers: traps and doors on the map, spell cooldowns,
## spells unlocked by research, rally flags and timed effects on creatures. Part of
## GameState and, like the rest of it, only changed through GameState.apply(event).
## The rules live in Spells and Traps (host only).

## Vector2i tile -> {k: Defs.Trap, f: faction, s: Defs.TrapState, hp: door hit points,
## n: blueprint number (crafting order), seen: revealed to enemies, by: carrying imp id or -1}
var traps: Dictionary = {}
## Next blueprint number.
var trap_seq := 0
## faction -> {Defs.Spell: tick the spell can be cast again}
var cooldowns: Dictionary = {}
## faction -> bitmask of unlocked spells (bit = Defs.Spell). Summon Imp is always unlocked.
var unlocked: Dictionary = {}
## faction -> rally flag tile (Defs.Spell.MEETING, "Rally Flag")
var rally: Dictionary = {}
## creature id -> {effect name: until tick}. Effects: "overtime", "slow".
var effects: Dictionary = {}


func apply(ev: Dictionary) -> void:
	match ev["t"]:
		GameState.Ev.TRAP:
			var p: Vector2i = ev["p"]
			if int(ev["k"]) < 0:
				traps.erase(p)
				return
			traps[p] = {"k": ev["k"], "f": ev["f"], "s": ev["s"], "hp": ev["hp"], "n": ev["n"],
				"seen": ev["seen"], "by": ev["by"]}
			trap_seq = maxi(trap_seq, int(ev["n"]) + 1)
		GameState.Ev.SPELL_CD:
			var cd: Dictionary = cooldowns.get(ev["f"], {})
			cd[ev["s"]] = ev["u"]
			cooldowns[ev["f"]] = cd
		GameState.Ev.UNLOCK:
			unlocked[ev["f"]] = ev["u"]
		GameState.Ev.RALLY:
			if ev["p"].x < 0:
				rally.erase(ev["f"])
			else:
				rally[ev["f"]] = ev["p"]
		GameState.Ev.EFFECT:
			var e: Dictionary = effects.get(ev["id"], {})
			if int(ev["u"]) <= 0:
				e.erase(ev["e"])
			else:
				e[ev["e"]] = ev["u"]
			if e.is_empty():
				effects.erase(ev["id"])
			else:
				effects[ev["id"]] = e


func forget_creature(id: int) -> void:
	effects.erase(id)


func trap_at(p: Vector2i) -> Dictionary:
	return traps.get(p, {})


## Spells needing no research (Summon Imp, the rally flag) are always available.
func is_unlocked(f: int, spell: int) -> bool:
	return int(Defs.spell_prop(spell, "research", 0)) <= 0 or (int(unlocked.get(f, 1)) & (1 << spell)) != 0


## Tick from which the faction can cast the spell again.
func ready_at(f: int, spell: int) -> int:
	return int(cooldowns.get(f, {}).get(spell, 0))


func rally_of(f: int) -> Vector2i:
	return rally.get(f, Vector2i(-1, -1))


## Tick until which a creature has the effect (0 = none).
func effect_until(id: int, effect: String) -> int:
	var e: Dictionary = effects.get(id, {})
	return int(e.get(effect, 0)) if not e.is_empty() else 0


func has_effect(id: int, effect: String, tick: int) -> bool:
	return effect_until(id, effect) > tick


## Deterministic, serializable form (sorted, so host and client hash alike).
func to_dict() -> Dictionary:
	var tl := []
	var keys := traps.keys()
	keys.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.y < b.y or (a.y == b.y and a.x < b.x))
	for p: Vector2i in keys:
		tl.append([p, traps[p].duplicate()])
	return {
		"traps": tl, "seq": trap_seq, "cd": _sorted(cooldowns, true), "unlocked": _sorted(unlocked, false),
		"rally": _sorted(rally, false), "effects": _sorted(effects, true),
	}


static func from_dict(d: Dictionary) -> Arsenal:
	var a := Arsenal.new()
	for entry: Array in d.get("traps", []):
		a.traps[entry[0]] = (entry[1] as Dictionary).duplicate()
	a.trap_seq = d.get("seq", 0)
	for entry: Array in d.get("cd", []):
		a.cooldowns[entry[0]] = _unsorted(entry[1])
	for entry: Array in d.get("unlocked", []):
		a.unlocked[entry[0]] = entry[1]
	for entry: Array in d.get("rally", []):
		a.rally[entry[0]] = entry[1]
	for entry: Array in d.get("effects", []):
		a.effects[entry[0]] = _unsorted(entry[1])
	return a


## [[key, value], ...] sorted by key; nested dictionaries (deep) become sorted pairs too.
static func _sorted(d: Dictionary, deep: bool) -> Array:
	var keys := d.keys()
	keys.sort()
	var out := []
	for k in keys:
		out.append([k, _sorted(d[k], false) if deep else d[k]])
	return out


static func _unsorted(pairs: Array) -> Dictionary:
	var out := {}
	for entry: Array in pairs:
		out[entry[0]] = entry[1]
	return out
