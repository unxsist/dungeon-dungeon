extends SceneTree
## Campaign balance harness: plays every mission headless with the player's keeper on the AI (Normal
## and Hard stand in for a human) over a few seeds, and prints a table: result, time, grade, stars,
## why it ended, and how far each objective got (so unreachable ones stand out).
##   godot --headless -s res://tests/campaign_balance.gd -- [--missions=1,6] [--levels=normal,hard]
##         [--seeds=3] [--minutes=N (cap; default the mission's par x 2.5, at most 60)] [--quiet]
##         [--trace=SECS (print the keepers every SECS of game time)] [--watch=SECS (who is near the Boss)]
##         [--no-flag (keepers never plant the Rally Flag)] [--gems=N (the player marks N gem tiles)]
## Exit code 0 always (it reports, it doesn't judge); campaign_smoke and run_tests do the judging.

const ROW := "| M%d %-26s | %-6s | %d | %-4s | %5s | %-5s | %s |"

var trace := 0
## --watch=FROM_SECS: from then on, every 5 s, who is near the player's Boss.
var watch := -1
## --no-flag: keepers never plant the Rally Flag (A/B tests of the AI).
var no_flag := false
## --gems=N: the player's keeper keeps N gem seam tiles marked (a human marks the whole seam).
var gems := 0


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
