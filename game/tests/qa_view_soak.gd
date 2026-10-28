extends SceneTree
## QA: a long match through the real scene (view, HUD, audio), fast-forwarded, watching for leaks:
## node and object counts per game minute should level off with the creature count, not grow.
##   godot --headless -s res://tests/qa_view_soak.gd [-- --minutes=30 --ticks-per-frame=20 --size=large --keepers=4]
## Every keeper plays on AI (yours too); fog, events, audits and points of interest are on.
## No Session / main type hints: a -s script compiles before autoloads exist.

var _fails := 0


func check(cond: bool, what: String) -> void:
	print(("  ok   " if cond else "  FAIL ") + what)
	if not cond:
		_fails += 1


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else true
	var minutes := int(args.get("minutes", 30))
	var per_frame := int(args.get("ticks-per-frame", 20))
	var session: Node = root.get_node("Session")
	session.set_meta("boot", {"mode": "single", "size": String(args.get("size", "small")), "keepers": int(args.get("keepers", 3)),
		"ai": "hard", "seed": 5})
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await create_timer(0.8).timeout
	var host: Host = session.host
	host.auto_tick = false
	host.sim.set_keeper_ai(0, KeeperAI.Level.HARD)
	host.sim.heroes.targets.assign(range(host.sim.state.factions.size()))
	var rows: Array = []
	var frame_us: PackedInt32Array = []
	var t0 := Time.get_ticks_msec()
	var minute_ticks := 60 * Defs.TICK_RATE
	while host.sim.state.tick < minutes * minute_ticks and host.sim.state.ended_at < 0:
		for i in per_frame:
			host.step_once()
		var f0 := Time.get_ticks_usec()
		await process_frame
		frame_us.append(Time.get_ticks_usec() - f0)
		if host.sim.state.tick % minute_ticks < per_frame:
			var row := [host.sim.state.tick / minute_ticks, host.sim.state.creatures.size(),
				int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
				int(Performance.get_monitor(Performance.OBJECT_COUNT)),
				int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)),
				OS.get_static_memory_usage() / 1048576.0]
			rows.append(row)
			print("  minute %d: %d creatures, %d nodes, %d objects, %d orphans, %.1f MB" % row)
	print("  %d ticks in %.1f s" % [host.sim.state.tick, (Time.get_ticks_msec() - t0) / 1000.0])
	# QA: frame times of the view (process + draw), the simulation steps excluded.
	var sorted := frame_us.duplicate()
	sorted.sort()
	if sorted.size() > 0:
		print("  frames: median %.1f ms, p95 %.1f ms, p99 %.1f ms, worst %.1f ms" % [sorted[sorted.size() / 2] / 1000.0,
			sorted[int(sorted.size() * 0.95)] / 1000.0, sorted[int(sorted.size() * 0.99)] / 1000.0, sorted[sorted.size() - 1] / 1000.0])
	if rows.size() >= 6:
		# Nodes per creature at the end versus a third of the way in (creatures come and go).
		var mid: Array = rows[rows.size() / 3]
		var last: Array = rows[rows.size() - 1]
		var per_mid := float(mid[2]) / maxf(1.0, mid[1])
		var per_last := float(last[2]) / maxf(1.0, last[1])
		check(per_last < per_mid * 1.5 + 20.0, "nodes per creature stay level (%.0f -> %.0f)" % [per_mid, per_last])
		check(int(last[4]) < 500, "few orphan nodes (%d)" % last[4])
		check(float(last[5]) < float(mid[5]) * 1.5 + 64.0, "memory levels off (%.0f -> %.0f MB)" % [mid[5], last[5]])
	print("%s" % ("ALL PASSED" if _fails == 0 else "FAILED: %d" % _fails))
	main.get_node("UI/Hud").quit_to_menu.emit()
	await create_timer(1.0).timeout
	quit(1 if _fails > 0 else 0)
