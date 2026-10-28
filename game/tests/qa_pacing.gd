extends SceneTree
## QA: how often Head Office and the rivals talk in a real match. Plays main.tscn with your slot
## driven by a KeeperAI the sim doesn't know about (so audits, rival calls, drama memos and Head
## Office requests all treat it as the human; it accepts most requests), fast-forwarded, with the
## Narrator's clock following game time (Narrator.dry_run: no audio, lines last their take length).
## Logs every narrator line, rival call, memo, request and corporate event, then the pacing:
##   godot --headless -s res://tests/qa_pacing.gd [-- --minutes=25 --seed=5 --keepers=3 --ai=normal
##       --size=medium --log=/tmp/pacing.txt --check]
## Targets: about 2-4 spoken lines a minute, never two starting within GAP_MIN s (urgent alarms
## excepted), a rival call at most every RIVAL_GAP s unless something big happens (--check fails
## the run when they are missed).
## No Session / main type hints: a -s script compiles before autoloads exist.

const TICKS_PER_FRAME := 2
const GAP_MIN := 8.0
const RIVAL_GAP := 120.0
## Lines that may interrupt the pacing (an alarm can't wait).
const URGENT := ["heart", "boss_awake", "raided", "intruders", "wave", "defeat", "victory", "keeper_defeated",
	"outpost_awake"]

var _fails := 0
var _lines: Array = []  # [secs, key, length]
var _memos: Array = []  # [secs, text]
var _requests: Array = []  # [secs, id, state]
var _corp: Array = []  # [secs, event]
var _log: Array[String] = []
var _sim: Simulation
var _client: Client
var _rng := RandomNumberGenerator.new()


func check(cond: bool, what: String) -> void:
	print(("  ok   " if cond else "  FAIL ") + what)
	if not cond:
		_fails += 1


func _initialize() -> void:
	_run.call_deferred()


func _secs() -> float:
	return _sim.state.tick / float(Defs.TICK_RATE)


func _note(line: String) -> void:
	var t := _secs()
	_log.append("%02d:%04.1f  %s" % [int(t / 60.0), fmod(t, 60.0), line])


func _run() -> void:
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else true
	var minutes := float(args.get("minutes", 25))
	var map_seed := int(args.get("seed", 5))
	_rng.seed = map_seed
	var session: Node = root.get_node("Session")
	var boot := {"mode": "single", "size": String(args.get("size", "medium")), "keepers": int(args.get("keepers", 3)),
		"ai": String(args.get("ai", "normal")), "seed": map_seed}
	if args.has("mutators"):
		boot["mutators"] = Array(String(args["mutators"]).split(","))
	session.set_meta("boot", boot)
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await create_timer(0.8).timeout
	var host: Host = session.host
	host.auto_tick = false
	_sim = host.sim
	_client = session.client
	var me := _client.faction
	var shadow := KeeperAI.new(_sim, me, KeeperAI.Level.NORMAL)
	var narrator: Narrator = main.get("_narrator")
	narrator.dry_run = true
	narrator.process_mode = Node.PROCESS_MODE_DISABLED
	narrator.spoke.connect(func(key: String, text: String, secs: float) -> void:
		_lines.append([_secs(), key, secs])
		_note("SAY   %-28s %s" % [key, text.left(90)]))
	_client.notice.connect(func(text: String) -> void:
		_memos.append([_secs(), text])
		_note("memo  %s" % text.left(110)))
	_client.events_applied.connect(_on_events)
	print("  pacing: %s, %d min, keeper %d (shadow AI)" % [boot, minutes, me])
	var end_tick := int(minutes * 60.0 * Defs.TICK_RATE)
	var t0 := Time.get_ticks_msec()
	while _sim.state.tick < end_tick and _sim.state.ended_at < 0 and _sim.state.factions[me].alive:
		for i in TICKS_PER_FRAME:
			host.step_once()
			shadow.tick()
		await process_frame
		narrator._process(TICKS_PER_FRAME * Defs.TICK_DT)
	print("  %d ticks in %.1f s" % [_sim.state.tick, (Time.get_ticks_msec() - t0) / 1000.0])
	_report(_secs() / 60.0, args)
	if args.has("log"):
		var f := FileAccess.open(String(args["log"]), FileAccess.WRITE)
		if f:
			f.store_string("\n".join(_log) + "\n")
	print("%s" % ("ALL PASSED" if _fails == 0 else "FAILED: %d" % _fails))
	main.get_node("UI/Hud").quit_to_menu.emit()
	await create_timer(1.0).timeout
	quit(1 if _fails > 0 and args.has("check") else 0)


func _on_events(events: Array) -> void:
	for ev: Dictionary in events:
		match int(ev["t"]):
			GameState.Ev.REQUEST:
				if int(ev.get("f", -1)) != _client.faction:
					continue
				var r: Dictionary = ev.get("r", {})
				if r.is_empty():
					continue
				var st := String(r.get("s", ""))
				_requests.append([_secs(), String(r.get("id", "")), st])
				_note("req   %s %s" % [r.get("id", ""), st])
				if st == "offer" and _rng.randf() < 0.7:
					_sim.queue_command(_client.faction, {"c": Simulation.Cmd.ANSWER_REQUEST, "yes": true})
			GameState.Ev.CORP:
				if String(ev.get("e", "")) != "" and int(ev.get("s", 0)) >= _sim.state.tick - 2:
					_corp.append([_secs(), String(ev["e"])])
					_note("corp  %s" % ev["e"])
			GameState.Ev.FX:
				if String(ev.get("fx", "")) == "taunt" and int(ev.get("to", -1)) == _client.faction:
					_note("call  %s %s" % [ev.get("who", ""), ev.get("e", "")])


func _report(mins: float, args: Dictionary) -> void:
	var n := _lines.size()
	var rivals: Array = []
	var close := 0
	var close_urgent := 0
	var min_gap := INF
	var per_min := {}
	for i in n:
		var l: Array = _lines[i]
		per_min[int(l[0] / 60.0)] = int(per_min.get(int(l[0] / 60.0), 0)) + 1
		if String(l[1]).begins_with("rival_"):
			rivals.append(l[0])
		if i == 0:
			continue
		var gap: float = float(l[0]) - float(_lines[i - 1][0])
		if gap < GAP_MIN:
			if String(l[1]) in URGENT:
				close_urgent += 1
			else:
				close += 1
				_log.append("  !! %s %.1f s after %s" % [l[1], gap, _lines[i - 1][1]])
		min_gap = minf(min_gap, gap)
	var rival_close := 0
	for i in range(1, rivals.size()):
		if float(rivals[i]) - float(rivals[i - 1]) < RIVAL_GAP:
			rival_close += 1
	var busiest := 0
	for m: int in per_min:
		busiest = maxi(busiest, int(per_min[m]))
	var keys := {}
	for l: Array in _lines:
		keys[l[1]] = int(keys.get(l[1], 0)) + 1
	print("  lines by key: %s" % [keys])
	print("PACING minutes=%.1f lines=%d per_min=%.2f busiest_min=%d close=%d close_urgent=%d min_gap=%.1f rivals=%d rival_close=%d memos=%d memos_per_min=%.2f requests=%d corp=%d" % [
		mins, n, n / maxf(mins, 0.1), busiest, close, close_urgent, min_gap if n > 1 else 0.0, rivals.size(), rival_close,
		_memos.size(), _memos.size() / maxf(mins, 0.1), _requests.filter(func(r: Array) -> bool: return r[2] == "offer").size(),
		_corp.size()])
	if args.has("check"):
		check(n / maxf(mins, 0.1) <= 4.5, "at most about 4 lines a minute")
		check(close == 0, "no two lines within %d s (urgent alarms aside)" % int(GAP_MIN))
		check(rival_close <= 1, "rival calls at most every %d s" % int(RIVAL_GAP))
