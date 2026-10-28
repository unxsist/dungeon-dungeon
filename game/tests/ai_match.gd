extends SceneTree
## Dev/QA tool: run a headless match between AI keepers and print progress.
##   godot --headless -s res://tests/ai_match.gd -- [--seed=N] [--size=small|medium|large|N]
##       [--keepers=N] [--ai=easy|normal|hard[,easy...]] [--minutes=N] [--no-heroes] [--idle=F]
##       [--no-fog] [--no-events] [--audit=all] [--mirror] [--quiet] [--layout=ID] [--mutators=a,b] [--rival=a,b]
## Maps are made like a skirmish (MatchConfig.generate: points of interest, fog of war and
## corporate events unless --no-fog / --no-events).
## --idle=F leaves faction F without a keeper (a punching bag). Like in a real match, hero waves
## (audits) only target keepers the AI doesn't run (here: the idle one); --audit=all sends them
## at every keeper (a stress test for heroes, the Inspector and the Regional Manager).
## --mirror runs the match through Host + LocalLink + Client and compares state hashes (desyncs).
## The last line is "RESULT key=value ..." (perf, memory, rejected commands, desyncs, stalls) and
## the exit code is 1 when the match desynced, the AI had commands rejected or a tick blew the budget.

## A tick slower than this (ms) counts as over budget (the host runs 20 ticks a second).
const BUDGET_MS := 25.0
## No tile, creature or heart change for this many minutes counts as a stall.
const STALL_MINUTES := 8
## More creatures than this per keeper is a runaway.
const RUNAWAY_PER_KEEPER := 60

var _rejected_shown := 0
var _mirror_events := 0
var _link: LocalLink


func _initialize() -> void:
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else true
	var keepers := int(args.get("keepers", 2))
	var seed := int(args.get("seed", 1))
	var cfg := MatchConfig.defaults()
	cfg["size"] = String(args.get("size", "small"))
	cfg["keepers"] = keepers
	cfg["heroes"] = not args.has("no-heroes")
	cfg["fog"] = not args.has("no-fog")
	cfg["events"] = not args.has("no-events")
	cfg["layout"] = String(args.get("layout", MapGen.CLASSIC))  # REPLAY: --layout=ID
	cfg["mutators"] = Mutators.normalized(Array(String(args.get("mutators", "")).split(",")))  # REPLAY: --mutators=a,b
	var s := MatchConfig.generate(cfg, seed)
	var host: Host = null
	var client: Client = null
	var sim: Simulation
	if args.has("mirror"):
		host = Host.new()
		host.auto_tick = false
		host.setup(s, [] as Array[int])
		sim = host.sim
		client = Client.new()
		_link = LocalLink.new(host, client)
		client.events_applied.connect(func(evs: Array) -> void: _mirror_events += evs.size())
	else:
		sim = Simulation.new(s)
	if args.has("rival"):
		sim.rivals.configure(String(args["rival"]))  # QA: --rival=a,b (Rivals.PERSONAS, one per AI keeper)
	var levels := String(args.get("ai", "normal")).split(",")
	var idle := int(args.get("idle", -1))
	# QA: --shadow=F[:level] plays slot F with a KeeperAI the sim doesn't know about, so audits, rival
	# calls, requests and pressure all treat it as a human (a slow human stand-in; default Easy).
	var shadow: KeeperAI = null
	var shadow_f := -1
	if args.has("shadow"):
		var sp := String(args["shadow"]).split(":")
		shadow_f = int(sp[0])
		shadow = KeeperAI.new(sim, shadow_f, KeeperAI.level_from_name(sp[1] if sp.size() > 1 else "easy"))
	var shadow_low := Defs.HEART_HP
	sim.heroes.targets.clear()
	for f in keepers:
		if f == shadow_f:
			sim.heroes.targets.append(f)
		elif f != idle:
			sim.set_keeper_ai(f, KeeperAI.level_from_name(levels[mini(f, levels.size() - 1)]))
		if f == idle or String(args.get("audit", "")) == "all":
			sim.heroes.targets.append(f)
	var quiet := args.has("quiet")
	var profile := args.has("profile") and host == null
	var us_by := {}
	var first_attack := {}
	var minutes := float(args.get("minutes", 20))
	var t0 := Time.get_ticks_msec()
	var ticks := int(minutes * 60 * Defs.TICK_RATE)
	var mem0 := OS.get_static_memory_usage()
	var objs0 := int(Performance.get_monitor(Performance.OBJECT_COUNT))
	var tick_us: PackedInt32Array = []
	var minute_us := 0
	var worst_us := 0
	var worst_tick := 0
	var over_budget := 0
	var max_creatures := 0
	var max_heroes := 0
	var runaway := false
	var last_change_tick := 0
	var stalls := 0
	var stall_flagged := false
	var prev_sig := ""
	var events_total := 0
	for i in ticks:
		var pending: Array = sim._pending.duplicate()
		var rej_before := 0
		for r in sim.rejected:
			rej_before += r
		var a := Time.get_ticks_usec()
		var evn := 0
		if host:
			host.step_once()
			evn = _mirror_events
			_mirror_events = 0
		elif profile:
			evn = _profiled_step(sim, us_by).size()
			sim.take_notices()
		else:
			evn = sim.step().size()
			sim.take_notices()
		var us := Time.get_ticks_usec() - a
		if shadow:
			shadow.tick()
			shadow_low = mini(shadow_low, s.factions[shadow_f].heart_hp)
		events_total += evn
		tick_us.append(us)
		minute_us += us
		if us > worst_us:
			worst_us = us
			worst_tick = s.tick
		if us > BUDGET_MS * 1000.0 and s.tick > 20:
			over_budget += 1
		var rej_after := 0
		for r in sim.rejected:
			rej_after += r
		if rej_after > rej_before:
			_show_rejected(pending, s.tick)
		for f: int in sim.keepers:
			if sim.keepers[f].attacks > 0 and not first_attack.has(f):
				first_attack[f] = s.tick
				print("  f%d launches its first attack at %d:%02d" % [f, s.tick / 1200, s.tick / 20 % 60])
		if s.tick % (20 * Defs.TICK_RATE) == 0:
			# Stall detection: owned tiles, creature counts and the hearts' HP.
			var sig := ""
			for fac in s.factions:
				sig += "%d/%d|" % [sim.owned_count[fac.id], fac.heart_hp]
			sig += str(s.creatures.size())
			if sig != prev_sig:
				prev_sig = sig
				last_change_tick = s.tick
				stall_flagged = false
			elif not stall_flagged and s.tick - last_change_tick >= STALL_MINUTES * 60 * Defs.TICK_RATE:
				stalls += 1
				stall_flagged = true
				print("  STALL: nothing changed since %d:%02d" % [last_change_tick / 1200, last_change_tick / 20 % 60])
		var heroes := 0
		for c: Creature in s.creatures.values():
			if c.faction == Defs.HEROES:
				heroes += 1
		max_heroes = maxi(max_heroes, heroes)
		max_creatures = maxi(max_creatures, s.creatures.size())
		if not runaway and s.creatures.size() > RUNAWAY_PER_KEEPER * keepers + heroes:
			runaway = true
			print("  RUNAWAY: %d creatures at %d:%02d" % [s.creatures.size(), s.tick / 1200, s.tick / 20 % 60])
		if s.tick % (60 * Defs.TICK_RATE) == 0:
			var mem := OS.get_static_memory_usage()
			print("--- minute %d (wave %d, %d creatures, %d heroes, %.2f ms/tick, mem %.1f MB, corp %s)" % [
				s.tick / (60 * Defs.TICK_RATE), s.wave, s.creatures.size(), heroes,
				minute_us / 1000.0 / (60 * Defs.TICK_RATE), mem / 1048576.0, s.corp_event])
			minute_us = 0
			if profile:
				_print_profile(us_by, 60 * Defs.TICK_RATE)
				_print_creatures(60 * Defs.TICK_RATE)
				us_by.clear()
			if not quiet:
				for f: int in sim.keepers:
					print("  ", sim.keepers[f].summary(), "  heart %d  rejected %d" % [s.factions[f].heart_hp, sim.rejected[f]])
			if client and client.state.compute_hash() != s.compute_hash():
				print("  DESYNC: the mirror differs from the host at tick %d" % s.tick)
		if s.ended_at >= 0:
			print("GAME OVER at %d:%02d, winner %d" % [s.ended_at / 1200, s.ended_at / 20 % 60, s.winner])
			break
	for f: int in sim.keepers:
		print("  ", sim.keepers[f].summary(), "  heart %d  rejected %d" % [s.factions[f].heart_hp, sim.rejected[f]])
	for fac in s.factions:
		print("  f%d alive %s by %d at %d  heart %d  stats %s" % [fac.id, fac.alive, fac.defeated_by, fac.defeated_at, fac.heart_hp, fac.stats])
	var secs := (Time.get_ticks_msec() - t0) / 1000.0
	print("%.1f s for %d ticks" % [secs, s.tick])
	var sorted := tick_us.duplicate()
	sorted.sort()
	var avg := 0.0
	for u in tick_us:
		avg += u
	avg /= maxf(1.0, tick_us.size())
	var p99: int = sorted[int(sorted.size() * 0.99)] if sorted.size() > 0 else 0
	var rejected := 0
	for r in sim.rejected:
		rejected += r
	var desyncs := 0
	if client:
		desyncs = client.desync_count
		if client.state.compute_hash() != s.compute_hash():
			desyncs += 1
	var mem1 := OS.get_static_memory_usage()
	var objs1 := int(Performance.get_monitor(Performance.OBJECT_COUNT))
	print("RESULT seed=%d size=%s keepers=%d ai=%s ended=%s winner=%d minutes=%.1f avg_ms=%.2f p99_ms=%.2f worst_ms=%.1f@%d over_budget=%d rejected=%d desyncs=%d stalls=%d max_creatures=%d max_heroes=%d events=%d mem_mb=%.1f->%.1f objects=%d->%d hash=%d" % [
		seed, cfg["size"], keepers, args.get("ai", "normal"), s.ended_at >= 0, s.winner, s.tick / 1200.0,
		avg / 1000.0, p99 / 1000.0, worst_us / 1000.0, worst_tick, over_budget, rejected, desyncs, stalls,
		max_creatures, max_heroes, events_total, mem0 / 1048576.0, mem1 / 1048576.0, objs0, objs1, s.compute_hash()])
	# QA: who played whom, and when each AI first attacked (minutes; -1 never).
	var who: Array[String] = []
	for fac in s.factions:
		var fa: float = first_attack[fac.id] / 1200.0 if first_attack.has(fac.id) else -1.0
		who.append("%d:%s:%s:%.1f" % [fac.id, fac.persona if fac.persona != "" else "-", "alive" if fac.alive else "out", fa])
	print("KEEPERS layout=%s mutators=%s %s" % [s.layout, ",".join(s.mutators), " ".join(who)])
	if shadow:
		var sf := s.factions[shadow_f]
		print("SHADOW f%d %s at %.1f min, Boss low %d, attacks on it: %s" % [shadow_f, "alive" if sf.alive else "out (by %d)" % sf.defeated_by,
			(sf.defeated_at if not sf.alive else s.tick) / 1200.0, shadow_low, first_attack])
	if host:
		host.free()
		client.free()
	quit(1 if desyncs > 0 or rejected > 0 or over_budget > 0 else 0)


## Print the commands of a step that got rejected (the first few, then just a count).
func _show_rejected(pending: Array, tick: int) -> void:
	_rejected_shown += 1
	if _rejected_shown > 12:
		return
	for pc in pending:
		print("  REJECTED? t%d f%d %s" % [tick, pc[0], pc[1]])


## --profile: Simulation.step() with each part timed (keep in step with Simulation.step).
## Slow ticks (> BUDGET_MS) print which part took the time.
func _profiled_step(sim: Simulation, us_by: Dictionary) -> Array:
	var parts: Array = [
		["commands", func() -> void:
			for pc in sim._pending:
				sim._apply_command(pc[0], pc[1])
			sim._pending.clear()],
		["creature_ai", _profiled_creatures.bind(sim, us_by)], ["heroes", sim.heroes.tick], ["combat", sim.combat.tick],
		["abilities", sim.abilities.tick], ["staff", sim.staff.tick], ["spells", sim.spells.tick],
		["traps", sim.traps.tick], ["economy", sim._tick_economy], ["rooms", sim._tick_rooms],
		["room_rules", sim.room_rules.tick], ["portals", sim._tick_portals], ["payday", sim._tick_payday],
		["intruders", sim._tick_intruders], ["explore", sim.explore.tick], ["corp", sim.corp.tick],
		["rules", sim.rules.tick],
	]
	var slow := []
	for part: Array in parts:
		var a := Time.get_ticks_usec()
		(part[1] as Callable).call()
		var us := Time.get_ticks_usec() - a
		us_by[part[0]] = int(us_by.get(part[0], 0)) + us
		if us > BUDGET_MS * 500.0:
			slow.append("%s %.1f ms" % [part[0], us / 1000.0])
	for f: int in sim.keepers:
		var a := Time.get_ticks_usec()
		sim.keepers[f].tick()
		var us := Time.get_ticks_usec() - a
		us_by["keeper_ai"] = int(us_by.get("keeper_ai", 0)) + us
		if us > BUDGET_MS * 500.0:
			slow.append("keeper f%d %.1f ms" % [f, us / 1000.0])
	if not slow.is_empty():
		print("  SLOW t%d: %s" % [sim.state.tick, ", ".join(slow)])
	sim.state.tick += 1
	var events := sim.out_events
	sim.out_events = []
	return events


func _print_profile(us_by: Dictionary, ticks: int) -> void:
	var keys := us_by.keys()
	keys.sort_custom(func(a: String, b: String) -> bool: return us_by[a] > us_by[b])
	var parts := []
	for k: String in keys.slice(0, 6):
		parts.append("%s %.2f" % [k, us_by[k] / 1000.0 / ticks])
	print("  profile ms/tick: ", ", ".join(parts))


## CreatureAI.tick_all() with each creature timed by kind and the job it ended up with (keep in
## step with CreatureAI.tick_all).
func _profiled_creatures(sim: Simulation, us_by: Dictionary) -> void:
	var ai := sim.ai
	var state := sim.state
	var needs_tick := state.tick % Defs.TICK_RATE == 0
	sim.traps.ensure()
	if needs_tick:
		ai._collect_charmers()
	ai._collect_combatants()
	for id in state.creatures.keys():
		var c: Creature = state.creatures.get(id)
		if not c:
			continue
		var a := Time.get_ticks_usec()
		var b := ai.brain(c)
		var before := String(str(b.get("job", {}).get("type", "-")))
		if c.faction == Defs.NEUTRAL:
			sim.explore.tick_neutral(c)
		elif Defs.is_hero(c.kind):
			sim.heroes.tick_hero(c, b)
		else:
			if needs_tick and Defs.creature_prop(c.kind, "needs"):
				ai._tick_needs(c)
			ai._tick_creature(c)
		var us := Time.get_ticks_usec() - a
		var key := "  %s job %s->%s" % [Defs.creature_title(c.kind), before, str(b.get("job", {}).get("type", "-"))]
		_us_creature[key] = int(_us_creature.get(key, 0)) + us
		if us > BUDGET_MS * 200.0:
			print("  SLOW creature t%d %s %.1f ms (state %d)" % [state.tick, key, us / 1000.0, c.state])


var _us_creature := {}


func _print_creatures(ticks: int) -> void:
	var keys := _us_creature.keys()
	keys.sort_custom(func(a: String, b: String) -> bool: return _us_creature[a] > _us_creature[b])
	for k: String in keys.slice(0, 8):
		print("    %s %.2f ms/tick" % [k, _us_creature[k] / 1000.0 / ticks])
	_us_creature.clear()
