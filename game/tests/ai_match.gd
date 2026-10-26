extends SceneTree
## Dev tool: run a headless match between AI keepers and print progress.
##   godot --headless -s res://tests/ai_match.gd -- [--seed=N] [--size=small|medium|large|N]
##       [--keepers=N] [--ai=easy|normal|hard[,easy...]] [--minutes=N] [--no-heroes] [--idle=F]
## --idle=F leaves faction F without a keeper (a punching bag). Like in a real match, hero waves
## (audits) only target keepers the AI doesn't run (here: the idle one).


func _initialize() -> void:
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else true
	var keepers := int(args.get("keepers", 2))
	var size := MatchConfig.map_size(String(args.get("size", "small")))
	var s := MapGen.generate(int(args.get("seed", 1)), size, keepers)
	if args.has("no-heroes"):
		s.next_wave = -1
	var sim := Simulation.new(s)
	var levels := String(args.get("ai", "normal")).split(",")
	var idle := int(args.get("idle", -1))
	sim.heroes.targets.clear()
	for f in keepers:
		if f != idle:
			sim.set_keeper_ai(f, KeeperAI.level_from_name(levels[mini(f, levels.size() - 1)]))
		else:
			sim.heroes.targets.append(f)
	var first_attack := {}
	var minutes := float(args.get("minutes", 20))
	var t0 := Time.get_ticks_msec()
	var ticks := int(minutes * 60 * Defs.TICK_RATE)
	for i in ticks:
		sim.step()
		sim.take_notices()
		for f: int in sim.keepers:
			if sim.keepers[f].attacks > 0 and not first_attack.has(f):
				first_attack[f] = s.tick
				print("  f%d launches its first attack at %d:%02d" % [f, s.tick / 1200, s.tick / 20 % 60])
		if s.tick % (60 * Defs.TICK_RATE) == 0:
			print("--- minute %d (wave %d)" % [s.tick / (60 * Defs.TICK_RATE), s.wave])
			for f: int in sim.keepers:
				print("  ", sim.keepers[f].summary(), "  heart %d  rejected %d" % [s.factions[f].heart_hp, sim.rejected[f]])
		if s.ended_at >= 0:
			print("GAME OVER at %d:%02d, winner %d" % [s.ended_at / 1200, s.ended_at / 20 % 60, s.winner])
			break
	for fac in s.factions:
		print("  f%d alive %s by %d at %d  stats %s" % [fac.id, fac.alive, fac.defeated_by, fac.defeated_at, fac.stats])
	print("%.1f s for %d ticks" % [(Time.get_ticks_msec() - t0) / 1000.0, s.tick])
	quit()
