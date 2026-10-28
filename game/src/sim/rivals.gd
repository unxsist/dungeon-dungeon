class_name Rivals
extends RefCounted
## Host-only: rival keepers with faces and voices, and the adaptive pressure on strong players.
##
## Personas: every AI keeper (Simulation.set_keeper_ai) is run by a named rival branch manager
## (PERSONAS), replicated as Faction.persona (Ev.RIVAL). The persona changes how its KeeperAI plays
## (tuned()), and the rival phones the human keepers with a taunt (FX "taunt" {f, to, who, e}; the
## client plays the voice line rival_<persona>_<event> through the Narrator and shows a RivalCard)
## when it introduces itself, raids you, loses a fight to you, poaches one of your staff, loses its
## Boss, or beats you. Skirmish picks them at random or from MatchConfig "rival" (configure());
## a campaign mission names its rival with [mission] rival = NAME (or "rival" in a keeper spec;
## "none" keeps that keeper a plain AI).
##
## Notoriety (Faction.notoriety, Ev.NOTORIETY): how much attention a keeper draws (gold banked,
## staff, territory, rivals beaten, heroes beaten, time). Skirmish audits (HeroAI) and the AI
## keepers' aggression (KeeperAI, pressure()) scale with it, bounded both ways.

const PERSONAS := {
	"turtle": {"name": "Barry Cade", "title": "Head of Risk Aversion", "style": "The Turtle",
		"blurb": "Doors, traps and thick walls. He attacks late, and only with a risk assessment.",
		"portrait": "rival_turtle", "color": Color(0.55, 0.62, 0.58)},
	"rusher": {"name": "Dash Brimstone", "title": "VP of Aggressive Growth", "style": "The Rusher",
		"blurb": "Goblins and hellhounds at your door before you have unpacked. Move fast, break bosses.",
		"portrait": "rival_rusher", "color": Color(0.95, 0.45, 0.2)},
	"poacher": {"name": "Lucy Fur", "title": "Head of Talent Acquisition", "style": "The Poacher",
		"blurb": "Knock one of your staff out and she has a contract ready. Runs a big HR Office.",
		"portrait": "rival_poacher", "color": Color(0.85, 0.45, 0.75)},
	"schemer": {"name": "Damien Synergy", "title": "Chief Strategy Officer", "style": "The Schemer",
		"blurb": "Spells, sabotage and rally flags wherever your guard is down.",
		"portrait": "rival_schemer", "color": Color(0.35, 0.6, 0.45)},
}
const ORDER: Array[String] = ["turtle", "rusher", "poacher", "schemer"]
## How each persona plays (KeeperAI.set_persona): keys ending in _mul multiply the level's TUNING
## value, _add add to it, others replace it. "order" / "office" replace the room build orders;
## fortify: doors and traps at its chokepoints; poach: guard knocked-out enemy staff for its imps
## (and picks its own up off no-man's land); spells: battle spells and Performance Reviews on fights; weak_side:
## the rally flag goes where the target has the fewest fighters.
const STRATEGY := {
	"turtle": {"attack_at_mul": 1.5, "attack_size_add": 2, "regroup_mul": 1.6, "defend_mul": 1.5, "fortify": true,
		"order": [[Defs.Room.TREASURY, 8], [Defs.Room.LAIR, 8], [Defs.Room.BREAK_ROOM, 6], [Defs.Room.WORKSHOP, 8],
			[Defs.Room.TRAINING, 8], [Defs.Room.LIBRARY, 6], [Defs.Room.LAIR, 14], [Defs.Room.TREASURY, 14],
			[Defs.Room.WORKSHOP, 12], [Defs.Room.BREAK_ROOM, 10], [Defs.Room.TRAINING, 14]]},
	"rusher": {"attack_at_mul": 0.45, "prep_mul": 0.7, "attack_size_add": -2, "attack_level": 1, "patience_mul": 0.5,
		"regroup_mul": 0.6, "defend_mul": 0.8,
		"order": [[Defs.Room.TREASURY, 5], [Defs.Room.LAIR, 7], [Defs.Room.BREAK_ROOM, 6], [Defs.Room.TRAINING, 5],
			[Defs.Room.LAIR, 12], [Defs.Room.TREASURY, 10], [Defs.Room.BREAK_ROOM, 9], [Defs.Room.LIBRARY, 5],
			[Defs.Room.WORKSHOP, 5], [Defs.Room.TRAINING, 10]]},
	"poacher": {"poach": true, "fetch": true, "rescue": true,
		"office": [[Defs.Room.HR_OFFICE, 10], [Defs.Room.CONFERENCE, 6], [Defs.Room.RECYCLING, 4]]},
	"schemer": {"spells": true, "weak_side": true, "slap_mul": 0.8,
		"order": [[Defs.Room.TREASURY, 8], [Defs.Room.LAIR, 8], [Defs.Room.BREAK_ROOM, 6], [Defs.Room.LIBRARY, 10],
			[Defs.Room.TRAINING, 8], [Defs.Room.WORKSHOP, 6], [Defs.Room.LAIR, 14], [Defs.Room.TREASURY, 14],
			[Defs.Room.LIBRARY, 14], [Defs.Room.BREAK_ROOM, 10]],
		"office": [[Defs.Room.SERVER, 5], [Defs.Room.CONFERENCE, 8], [Defs.Room.HR_OFFICE, 6]]},
}
## The earliest a persona's first attack may come, per KeeperAI.Level (Easy stays gentle).
## (QA: Easy no earlier than 15 minutes, so a slow newcomer has a quarter of an hour to settle in.)
const MIN_ATTACK_AT := [15 * 60 * Defs.TICK_RATE, 6 * 60 * Defs.TICK_RATE, 4 * 60 * Defs.TICK_RATE]
## Taunt events, and how often each may play per rival and keeper (ticks; 0: once a match).
const EVENTS := {"intro": 0, "raid": 120 * Defs.TICK_RATE, "lose_fight": 150 * Defs.TICK_RATE,
	"poach": 60 * Defs.TICK_RATE, "boss_down": 0, "win": 0}
## Taunts that ignore Defs.RIVAL_CALL_GAP (QA).
const BIG_TAUNTS := ["intro", "boss_down", "win"]
## Rivals introduce themselves this long into a match (staggered per keeper).
const INTRO_TICKS := 75 * Defs.TICK_RATE
const INTRO_STAGGER := 45 * Defs.TICK_RATE  # QA: was 25 s
const POACH_SCAN_TICKS := 20
## KeeperAI pressure: (strongest human's notoriety - the AI's own) / PRESSURE_SCALE, clamped to
## [PRESSURE_MIN, PRESSURE_MAX] (Easy: EASY_PRESSURE_MAX).
const PRESSURE_SCALE := 50.0
const PRESSURE_MIN := -0.5
const PRESSURE_MAX := 0.5
const EASY_PRESSURE_MAX := 0.2

var sim: Simulation
var state: GameState
## Personas asked for, in slot order (configure()); empty: random.
var wanted: Array[String] = []
## "f:event:to" -> tick a taunt was last sent.
var _said: Dictionary = {}
## Keeper -> tick the last rival call to it went out (QA: Defs.RIVAL_CALL_GAP).
var _last_call: Dictionary = {}
## Creature id -> employer at the last poach scan.
var _owner: Dictionary = {}
var _intro_done: Dictionary = {}
## Per faction: the last tick its creatures traded blows (quiet branches get audited sooner).
var last_fight: Dictionary = {}
var _quiet_pull_at := 0


func _init(simulation: Simulation) -> void:
	sim = simulation
	state = sim.state


static func persona_prop(p: String, key: String, default: Variant = null) -> Variant:
	return (PERSONAS.get(p, {}) as Dictionary).get(key, default)


static func display(p: String) -> String:
	return String(persona_prop(p, "name", "A rival"))


## MatchConfig "rival": "" / "random" (default), a persona, or a comma list (one per AI keeper).
## Re-picks the personas of keepers the AI already runs (the match has not started).
func configure(pref: String) -> void:
	wanted.clear()
	for n in pref.to_lower().split(",", false):
		var k := n.strip_edges()
		if PERSONAS.has(k):
			wanted.append(k)
	if state.tick > 0:
		return
	# AI-only slots first: the human slots (the invaded ones) are AI only until someone joins.
	var fs := sim.keepers.keys()
	fs.sort_custom(func(a: int, b: int) -> bool:
		var ha := a in sim.heroes.targets
		var hb := b in sim.heroes.targets
		return hb and not ha or (ha == hb and a < b))
	for f: int in fs:
		set_persona(f, "")
	for f: int in fs:
		assign(f)


## Set (or clear, level < 0) the persona of a keeper the AI starts or stops running.
func on_keeper(f: int, level: int) -> void:
	if level < 0:
		set_persona(f, "")
	elif state.factions[f].persona == "":
		assign(f)
	else:
		_apply(f)


## Pick a persona for AI keeper f: the mission's, else the next one asked for, else one nobody has.
func assign(f: int) -> void:
	# (A mission's player slot on the AI is a stand-in for the player, e.g. campaign_balance: no persona.)
	if f == 0 and not state.mission.is_empty():
		set_persona(f, "")
		return
	var p := _mission_rival(f)
	if p == "none":
		set_persona(f, "")  # the level wants a plain rival
		return
	var used := {}
	for fac in state.factions:
		if fac.id != f and fac.persona != "":
			used[fac.persona] = true
	if p == "":
		for w in wanted:
			if not used.has(w):
				p = w
				break
	if p == "":
		var free: Array[String] = []
		for k in ORDER:
			if not used.has(k):
				free.append(k)
		if free.is_empty():
			free = ORDER.duplicate()
		p = free[sim.rng.randi_range(0, free.size() - 1)]
	set_persona(f, p)


## Keeper f is run by persona p from now on ("" none; dev scenarios and tests set it directly).
func set_persona(f: int, p: String) -> void:
	if state.factions[f].persona != p:
		sim.emit({"t": GameState.Ev.RIVAL, "f": f, "p": p})
	_apply(f)


func _apply(f: int) -> void:
	var k: KeeperAI = sim.keepers.get(f)
	if k:
		k.set_persona(state.factions[f].persona)


## A campaign mission's rival for slot f ([mission] rival = NAME is slot 2's; a keeper spec may
## carry its own "rival").
func _mission_rival(f: int) -> String:
	var cid := String(state.mission.get("challenge", ""))
	if cid != "":
		# QA: a challenge's rivals are plain (its numbers are tuned for that) unless it names one.
		var cr := String((Challenges.level(cid)["mission"] as Dictionary).get("rival", "none"))
		return cr if f == 1 and PERSONAS.has(cr) else "none"
	var n := int(state.mission.get("n", 0))
	if n <= 0:
		return ""
	var m: Dictionary = Campaign.level(n)["mission"]
	for spec: Dictionary in m.get("keepers", []):
		var sr := String(spec.get("rival", ""))
		if int(spec.get("slot", 2)) - 1 == f and (PERSONAS.has(sr) or sr == "none"):
			return sr
	var r := String(m.get("rival", ""))
	return r if f == 1 and (PERSONAS.has(r) or r == "none") else ""


# --- Taunts ---------------------------------------------------------------------------------

## Human keepers still in the game.
func humans() -> Array[int]:
	var out: Array[int] = []
	for fac in state.factions:
		if fac.alive and fac.ai < 0:
			out.append(fac.id)
	return out


## Rival f phones keeper to (a human) about event e, unless it did so too recently.
func taunt(f: int, to: int, e: String) -> bool:
	if f < 0 or f >= state.factions.size() or to < 0 or to >= state.factions.size():
		return false
	var p := state.factions[f].persona
	if p == "" or state.factions[to].ai >= 0 or f == to:
		return false
	var key := "%d:%s:%d" % [f, e, to]
	var every := int(EVENTS.get(e, 0))
	if _said.has(key) and (every <= 0 or state.tick < int(_said[key]) + every):
		return false
	# QA: one rival on the phone every Defs.RIVAL_CALL_GAP per keeper, whoever it is; the big ones
	# (BIG_TAUNTS: introductions, a Boss falling) always get through.
	if not e in BIG_TAUNTS and state.tick < int(_last_call.get(to, -Defs.RIVAL_CALL_GAP)) + Defs.RIVAL_CALL_GAP:
		return false
	_last_call[to] = state.tick
	_said[key] = state.tick
	sim.emit({"t": GameState.Ev.FX, "fx": "taunt", "f": f, "to": to, "who": p, "e": e, "at": state.tick})
	return true


## Combat: a creature of keeper v.faction was knocked out or killed by keeper by's.
func on_beaten(v: Creature, by: int) -> void:
	if v.faction >= 0 and v.faction < state.factions.size() and Raids.is_fighter(v.kind):
		taunt(v.faction, by, "lose_fight")


## Combat: keeper f's Boss fell (by: who did it).
func on_keeper_defeated(f: int, by: int) -> void:
	for h in humans():
		taunt(f, h, "boss_down")
	if by >= 0 and by < state.factions.size() and state.factions[f].ai < 0:
		taunt(by, f, "win")


func tick() -> void:
	var t := state.tick
	if t % POACH_SCAN_TICKS == 7:
		_scan_poaching()
	for fac in state.factions:
		if fac.persona != "" and fac.alive and not _intro_done.has(fac.id) \
				and t >= INTRO_TICKS + INTRO_STAGGER * fac.id:
			_intro_done[fac.id] = true
			for h in humans():
				taunt(fac.id, h, "intro")
	if t % Defs.NOTORIETY_TICKS == 13:
		for fac in state.factions:
			var n := notoriety_of(fac.id) if fac.alive else fac.notoriety
			if n != fac.notoriety:
				sim.emit({"t": GameState.Ev.NOTORIETY, "f": fac.id, "n": n})


## Staff that changed employer since the last scan: a rival who signed a human's staff gloats.
func _scan_poaching() -> void:
	var seen := {}
	for c: Creature in state.creatures.values():
		seen[c.id] = true
		var was := int(_owner.get(c.id, c.faction))
		if was != c.faction and was >= 0 and was < state.factions.size() and c.faction >= 0 \
				and c.faction < state.factions.size():
			taunt(c.faction, was, "poach")
		_owner[c.id] = c.faction
	for id: int in _owner.keys():
		if not seen.has(id):
			_owner.erase(id)


# --- Notoriety and pressure -------------------------------------------------------------------

## Keeper f's notoriety right now (Defs.NOTORIETY_RATES), 0..Defs.NOTORIETY_MAX.
func notoriety_of(f: int) -> int:
	var fac := state.factions[f]
	var r := Defs.NOTORIETY_RATES
	var staff := 0
	for c: Creature in state.creatures.values():
		if c.faction == f and int(Defs.cprop(c.kind, "wage", 0)) > 0:
			staff += 1
	var beaten := 0
	for o in state.factions:
		if o.id != f and not o.alive and o.defeated_by == f:
			beaten += 1
	var tiles: int = sim.owned_count[f] if f < sim.owned_count.size() else 0
	var n := fac.gold * float(r["gold"]) + staff * float(r["staff"]) + tiles * float(r["tiles"]) \
		+ beaten * float(r["beaten"]) + int(fac.stats.get("heroes", 0)) * float(r["heroes"]) \
		+ float(state.tick) / (60.0 * Defs.TICK_RATE) * float(r["minute"])
	return clampi(int(n), 0, Defs.NOTORIETY_MAX)


## How hard AI keeper f should push: > 0 when the strongest human outshines it, < 0 when they are
## struggling (breathing room, never zero aggression).
func pressure(f: int) -> float:
	var top := -1
	for h in humans():
		top = maxi(top, state.factions[h].notoriety)
	if top < 0:
		return 0.0
	var k := clampf(float(top - state.factions[f].notoriety) / PRESSURE_SCALE, PRESSURE_MIN, PRESSURE_MAX)
	var kai: KeeperAI = sim.keepers.get(f)
	# Easy stays gentle, and so do the campaign's hand-tuned missions.
	if (kai and kai.level == KeeperAI.Level.EASY) or not state.mission.is_empty():
		k = minf(k, EASY_PRESSURE_MAX)
	return k


## Combat: keeper f's creatures traded blows (audits wait while a branch is busy fighting).
func on_fight(f: int) -> void:
	if f >= 0 and f < state.factions.size():
		last_fight[f] = state.tick


## Extra audit budget for keeper f (HeroAI.wave_kinds, skirmish only): bounded, one less for a
## struggling keeper.
func audit_bonus(f: int) -> int:
	if not state.mission.is_empty() or f < 0 or f >= state.factions.size():
		return 0
	var n := state.factions[f].notoriety
	if n < Defs.AUDIT_EASY_BELOW:
		return -1
	return mini(Defs.AUDIT_BUDGET_MAX, int(n * Defs.AUDIT_BUDGET_PER_NOTORIETY))


## HeroAI: after the first audit, a quiet, notorious branch is audited sooner (skirmish only). The
## next audit moves AUDIT_PULL_TICKS closer every AUDIT_PULL_EVERY, never inside the warning time
## and never to less than AUDIT_MIN_GAP of the interval since the last one.
func pull_audit() -> void:
	var t := state.tick
	if not state.mission.is_empty() or state.next_wave < 0 or state.wave < 1 or t < _quiet_pull_at:
		return
	_quiet_pull_at = t + Defs.AUDIT_PULL_EVERY
	var invaded := sim.heroes.invaded_alive()
	if invaded.is_empty():
		return
	for f in invaded:
		if state.factions[f].notoriety < Defs.AUDIT_QUIET_FROM \
				or t - int(last_fight.get(f, -Defs.AUDIT_QUIET_TICKS)) < Defs.AUDIT_QUIET_TICKS:
			return
	var floor_at := sim.heroes.last_wave_at + int(Defs.WAVE_INTERVAL_TICKS * Defs.AUDIT_MIN_GAP)
	var next := maxi(maxi(floor_at, t + Defs.WAVE_WARNING_TICKS + Defs.TICK_RATE), state.next_wave - Defs.AUDIT_PULL_TICKS)
	if next < state.next_wave:
		sim.emit({"t": GameState.Ev.WAVE, "n": state.wave, "next": next})
