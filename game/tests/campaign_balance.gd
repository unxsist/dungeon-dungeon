extends SceneTree
## Campaign balance harness: plays every mission headless with the player's keeper on the AI (Normal
## and Hard stand in for a human) over a few seeds, and prints a table: result, time, grade, stars,
## why it ended, and how far each objective got (so unreachable ones stand out).
##   godot --headless -s res://tests/campaign_balance.gd -- [--missions=1,6] [--levels=normal,hard]
##         [--seeds=3] [--minutes=N (cap; default the mission's par x 2.5, at most 60)] [--quiet]
##         [--trace=SECS (print the keepers every SECS of game time)] [--watch=SECS (who is near the Boss)]
##         [--no-flag (keepers never plant the Rally Flag)] [--gems=N (the player marks N gem tiles; 12)]
##         [--no-habits (the stand-in never does what only the objectives ask for)]
## The AI stand-in also has a human's habits (habits()): when an open objective asks for it, it slaps,
## drops staff on a room, casts the spell, orders the trap, builds the rooms a wanted hire needs, grows
## a full Lair, and plants the Rally Flag by a rival's Boss it must close once it has an army.
## Exit code 0 always (it reports, it doesn't judge); campaign_smoke and run_tests do the judging.

const ROW := "| M%d %-26s | %-6s | %d | %-4s | %5s | %-5s | %s |"

var trace := 0
## --watch=FROM_SECS: from then on, every 5 s, who is near the player's Boss.
var watch := -1
## --no-flag: keepers never plant the Rally Flag (A/B tests of the AI).
var no_flag := false
## --gems=N: the player's keeper keeps N gem seam tiles marked (a human marks the whole seam).
var gems := 12
var habits_on := true


func _initialize() -> void:
	var missions: Array[int] = []
	var levels: Array[String] = ["normal", "hard"]
	var seeds := 3
	var cap_min := -1
	var quiet := false
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--watch="):
			watch = int(a.trim_prefix("--watch="))
		if a.begins_with("--gems="):
			gems = int(a.trim_prefix("--gems="))
		if a == "--no-flag":
			no_flag = true
		if a == "--no-habits":
			habits_on = false
		if a.begins_with("--trace="):
			trace = int(a.trim_prefix("--trace="))
		if a.begins_with("--missions="):
			for s in a.trim_prefix("--missions=").split(","):
				missions.append(int(s))
		elif a.begins_with("--levels="):
			levels.assign(a.trim_prefix("--levels=").split(","))
		elif a.begins_with("--seeds="):
			seeds = int(a.trim_prefix("--seeds="))
		elif a.begins_with("--minutes="):
			cap_min = int(a.trim_prefix("--minutes="))
		elif a == "--quiet":
			quiet = true
	if missions.is_empty():
		for n in range(1, Campaign.count() + 1):
			missions.append(n)
	print("| Mission                        | AI     | s | won  |  time | grade | objectives (best progress) / why |")
	print("|---|---|---|---|---|---|---|")
	var wins := {}
	var runs := {}
	for n in missions:
		for lvl in levels:
			for k in seeds:
				var r := play(n, lvl, k, cap_min, quiet)
				var key := "%d/%s" % [n, lvl]
				runs[key] = int(runs.get(key, 0)) + 1
				if r["result"] == "won":
					wins[key] = int(wins.get(key, 0)) + 1
				print(ROW % [n, Campaign.title(n).left(26), lvl, k, r["result"] if r["result"] != "" else "-",
					_clock(r["secs"]), "%s%s" % [r["grade"], "*".repeat(int(r["stars"]))], r["notes"]])
	print("")
	for key: String in runs:
		print("  M%s: won %d of %d" % [key, int(wins.get(key, 0)), int(runs[key])])
	quit(0)


static func _clock(secs: int) -> String:
	return "%d:%02d" % [secs / 60, secs % 60]


## Play mission n with the player on AI level lvl; k varies the seed of the simulation's dice.
func play(n: int, lvl: String, k: int, cap_min: int, quiet: bool) -> Dictionary:
	var s := MatchConfig.mission_state(n)
	var lv := Campaign.level(n)
	s.map_seed = int(lv["mission"].get("seed", 1)) + 7919 * k
	var sim := Simulation.new(s)
	# Like Host.setup with a human in slot 0: the AI minds the empty desks, Objectives sets them.
	for f in s.factions.size():
		sim.set_keeper_ai(f, KeeperAI.level_from_name(lvl))
	var obj := Objectives.new(sim, lv, 0, n)
	obj.setup()
	sim.set_keeper_ai(0, KeeperAI.level_from_name(lvl))
	if gems > 0:
		sim.keepers[0].tune["gems"] = gems
	if no_flag:
		for f: int in sim.keepers:
			sim.keepers[f].tune["rally"] = 0
	var par := int(lv["mission"].get("par", 900))
	var cap := (cap_min * 60 if cap_min > 0 else mini(60 * 60, int(par * 2.5))) * Defs.TICK_RATE
	var best := {}
	var t0 := Time.get_ticks_msec()
	for i in cap:
		sim.step()
		sim.take_notices()
		obj.tick()
		if habits_on and i % (3 * Defs.TICK_RATE) == 7:
			habits(sim, obj)
		if watch >= 0 and i >= watch * Defs.TICK_RATE and i % (5 * Defs.TICK_RATE) == 0:
			var near: Array[String] = []
			var mine := {}
			for c: Creature in s.creatures.values():
				if c.faction != 0 and CreatureAI.cheb(c.tile, s.factions[0].heart) <= 4:
					near.append("f%d %s %s" % [c.faction, Defs.Creature.keys()[c.kind], Defs.CState.keys()[c.state]])
				if c.faction == 0 and Raids.is_fighter(c.kind):
					var key := "%s d%d" % [Defs.CState.keys()[c.state], mini(CreatureAI.cheb(c.tile, s.factions[0].heart) / 5 * 5, 30)]
					mine[key] = int(mine.get(key, 0)) + 1
			near.append("| mine " + str(mine) + " flag " + str(s.arsenal.rally_of(0)))
			print("  %s  Boss %d  near: %s" % [_clock(i / Defs.TICK_RATE), s.factions[0].heart_hp, ", ".join(near)])
		if trace > 0 and i % (trace * Defs.TICK_RATE) == 0:
			print("  %s  Boss %s" % [_clock(i / Defs.TICK_RATE), [s.factions.map(func(fc: Faction) -> int: return fc.heart_hp)]])
			for f: int in sim.keepers:
				print("    ", sim.keepers[f].summary())
			var kinds := {}
			var unfit := {"hp": 0, "energy": 0, "food": 0, "mood": 0}
			var states := {}
			for c: Creature in s.creatures.values():
				if c.faction != 0 or c.kind == Defs.Creature.IMP:
					continue
				kinds[Defs.Creature.keys()[c.kind]] = int(kinds.get(Defs.Creature.keys()[c.kind], 0)) + 1
				if Raids.is_fighter(c.kind):
					states[Defs.CState.keys()[c.state]] = int(states.get(Defs.CState.keys()[c.state], 0)) + 1
					if c.hp < Defs.max_hp(c.kind, c.level) * Defs.HEAL_BELOW: unfit["hp"] += 1
					if c.energy < Defs.ENERGY_LOW + 5: unfit["energy"] += 1
					if c.food < Defs.FOOD_LOW: unfit["food"] += 1
					if c.mood < 30: unfit["mood"] += 1
			print("      f0 ", kinds, " fighters ", states, " unfit ", unfit)
		if i % 200 == 0:
			for o in obj.objs:
				best[o["id"]] = maxi(int(best.get(o["id"], 0)), int(o["cur"]))
		if obj.result != "":
			break
	for o in obj.objs:
		best[o["id"]] = maxi(int(best.get(o["id"], 0)), int(o["cur"]))
	var g := obj.grade()
	var notes: Array[String] = []
	for o in obj.objs:
		var mark := "ok" if o["done"] else ("X" if o["failed"] else "..")
		notes.append("%s%s %s %d/%d" % ["+" if o["bonus"] else "", o["id"], mark, int(best[o["id"]]), int(o["goal"])])
	for fac in s.factions:
		if fac.id != 0:
			notes.append("%s %s, mined %d" % [fac.display_name, "up" if fac.alive else "closed", sim.rules.get_stat(fac.id, "gold")])
	var line := ", ".join(notes)
	if obj.why != "":
		line += " -- " + obj.why
	if not quiet:
		for f: int in sim.keepers:
			print("    ", sim.keepers[f].summary())
		print("    (%d ms, rejected %s)" % [Time.get_ticks_msec() - t0, sim.rejected])
	return {"result": obj.result, "secs": s.tick / Defs.TICK_RATE, "grade": g[1] if obj.result == "won" else "-",
		"stars": g[2] if obj.result == "won" else 0, "notes": line}


# --- A human's habits -------------------------------------------------------------

## What a player does for an open objective that the keeper AI never does by itself.
static func habits(sim: Simulation, obj: Objectives) -> void:
	var s := sim.state
	var me := s.factions[0]
	if not me.alive or not me.hand.is_empty():
		return
	for o in obj.objs:
		if o["done"] or o["failed"]:
			continue
		var spec: Dictionary = o["spec"]
		match String(o["kind"]):
			"slaps":
				var c := _staff_member(s, func(x: Creature) -> bool: return x.slapped_until < s.tick)
				if c:
					sim.queue_command(0, {"c": Simulation.Cmd.SLAP, "id": c.id})
			"assign":
				var room := LevelLoader.room_id(String(spec.get("room", "")))
				var at := _room_tile(sim, room)
				var c := _staff_member(s, func(x: Creature) -> bool: return not obj.assigned.has(x.id) and x.state != Defs.CState.SLEEP)
				if c and at.x >= 0:
					sim.queue_command(0, {"c": Simulation.Cmd.PICKUP, "id": c.id})
					sim.queue_command(0, {"c": Simulation.Cmd.DROP, "p": at})
			"cast":
				_cast(sim, LevelLoader.spell_id(String(spec.get("spell", ""))))
			"traps":
				var k := LevelLoader.trap_id(String(spec.get("trap", "RED_TAPE")))
				var pending := 0
				for p: Vector2i in s.arsenal.traps:
					if int(s.arsenal.traps[p]["f"]) == 0 and int(s.arsenal.traps[p]["k"]) == k:
						pending += 1
				if pending < int(o["goal"]) and Objectives.allows(s, "traps", k):
					var spot := _trap_spot(sim, k)
					if spot.x >= 0:
						sim.queue_command(0, {"c": Simulation.Cmd.PLACE_TRAP, "k": k, "p": spot})
			"close":
				# Once there is an army, plant the flag by the rival's Boss (unless it already flies by a living one).
				var slot := int(spec.get("slot", 2)) - 1
				var foe := s.factions[slot] if slot > 0 and slot < s.factions.size() else null
				var head_first := false
				for other in obj.objs:
					head_first = head_first or (String(other["kind"]) == "headhunt" and not other["done"] and not other["bonus"])
				if sim.recruit_block(0) == "lair_full":
					_build(sim, Defs.Room.LAIR)
				var flag := s.arsenal.rally_of(0)
				var placed := false
				for other in s.factions:
					placed = placed or (other.id != 0 and other.alive and flag.x >= 0 and CreatureAI.cheb(flag, other.heart) <= 10)
				if foe and foe.alive and not head_first and not placed and _fighters(s) >= 7 \
						and Objectives.allows(s, "spells", Defs.Spell.MEETING) and s.tick >= s.arsenal.ready_at(0, Defs.Spell.MEETING):
					for d in [Vector2i(0, 2), Vector2i(0, -2), Vector2i(2, 0), Vector2i(-2, 0), Vector2i(1, 1)]:
						if s.grid.is_walkable(foe.heart + d):
							sim.queue_command(0, {"c": Simulation.Cmd.CAST, "s": Defs.Spell.MEETING, "p": foe.heart + d})
							break
			"room":
				var room := LevelLoader.room_id(String(spec.get("room", "")))
				if sim.rooms_of(0, room) < int(o["goal"]):
					_build(sim, room)
			"staff":
				if spec.has("of"):
					var kind := LevelLoader.creature_id(String(spec["of"]))
					var attract: Dictionary = Defs.creature_prop(kind, "attract")
					if sim.recruit_block(0) == "lair_full":
						_build(sim, Defs.Room.LAIR)
						continue
					for room: int in attract:
						if sim.rooms_of(0, room) < int(attract[room]) + (1 if room == Defs.Room.LAIR else 0):
							_build(sim, room)
							break


static func _staff_member(s: GameState, ok: Callable) -> Creature:
	var options: Array[Creature] = []
	for c: Creature in s.creatures.values():
		if c.faction == 0 and c.kind != Defs.Creature.IMP and Defs.creature_prop(c.kind, "needs") \
				and c.state != Defs.CState.HELD and c.state != Defs.CState.DOWN and c.state != Defs.CState.CARRIED and ok.call(c):
			options.append(c)
	return options[(s.tick / 60) % options.size()] if not options.is_empty() else null


static func _fighters(s: GameState) -> int:
	var n := 0
	for c: Creature in s.creatures.values():
		if c.faction == 0 and Raids.is_fighter(c.kind) and c.state != Defs.CState.DOWN:
			n += 1
	return n


static func _room_tile(sim: Simulation, room: int) -> Vector2i:
	var g := sim.state.grid
	for i in g.room.size():
		if g.room[i] == room and g.owner[i] == 1:
			return g.pos(i)
	return Vector2i(-1, -1)


## Build one more tile of a room: next to the room if it has one, else near the Boss.
static func _build(sim: Simulation, room: int) -> void:
	var s := sim.state
	if not Objectives.allows(s, "rooms", room) or s.factions[0].gold < int(Defs.room_prop(room, "cost")) + 300:
		return
	var g := s.grid
	var near := _room_tile(sim, room)
	if near.x < 0:
		near = s.factions[0].heart
	var best := Vector2i(-1, -1)
	var best_d := 1 << 30
	for i in g.kind.size():
		if g.kind[i] != Defs.Tile.FLOOR or g.owner[i] != 1 or g.room[i] != Defs.Room.NONE:
			continue
		var p := g.pos(i)
		var d := (p - near).length_squared()
		if d < best_d:
			best_d = d
			best = p
	if best.x >= 0:
		sim.queue_command(0, {"c": Simulation.Cmd.BUILD_ROOM, "a": best, "b": best, "r": room})


static func _cast(sim: Simulation, spell: int) -> void:
	var s := sim.state
	if spell < 0 or not Objectives.allows(s, "spells", spell) or not s.arsenal.is_unlocked(0, spell) \
			or s.tick < s.arsenal.ready_at(0, spell) or s.factions[0].souls < int(Defs.spell_prop(spell, "souls", 0)) + 20:
		return
	var target: Creature = null
	match String(Defs.spell_prop(spell, "target", "")):
		"own_creature", "area":
			target = _staff_member(s, func(_x: Creature) -> bool: return true)
		"own_down":
			for c: Creature in s.creatures.values():
				if c.faction == 0 and c.state == Defs.CState.DOWN:
					target = c
		"tile":
			for c: Creature in s.creatures.values():
				if c.faction != 0 and c.faction != Defs.NEUTRAL and c.state != Defs.CState.CARRIED \
						and CreatureAI.cheb(c.tile, s.factions[0].heart) < 30:
					target = c
					break
	if target:
		sim.queue_command(0, {"c": Simulation.Cmd.CAST, "s": spell, "p": target.tile, "id": target.id})


## A tile of our floor a trap (or door) can go on, nearest the Boss's way in (the gate, else a rival).
static func _trap_spot(sim: Simulation, kind: int) -> Vector2i:
	var s := sim.state
	var g := s.grid
	var toward := sim.heroes.gate_for(0)
	if toward.x < 0 and s.factions.size() > 1:
		toward = s.factions[1].heart
	var best := Vector2i(-1, -1)
	var best_d := 1 << 30
	for i in g.kind.size():
		if g.owner[i] != 1 or g.kind[i] != Defs.Tile.FLOOR:
			continue
		var p := g.pos(i)
		if Traps.placement_error(s, 0, kind, p) != "":
			continue
		var d := (p - toward).length_squared() if toward.x >= 0 else 0
		if d < best_d:
			best_d = d
			best = p
	return best
