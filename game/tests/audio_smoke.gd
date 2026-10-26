extends SceneTree
## Audio smoke test: boots the main scene, checks every sound in the bank loads, drives each FX
## type through the AudioDirector and checks the mixer API.
##   godot --headless --path game -s res://tests/audio_smoke.gd

var _fails := 0


func check(cond: bool, what: String) -> void:
	print(("  ok   " if cond else "  FAIL ") + what)
	if not cond:
		_fails += 1


func _initialize() -> void:
	_run.call_deferred()


func _wait(sec: float) -> void:
	await create_timer(sec).timeout


func _run() -> void:
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await _wait(0.6)
	var client: Client = root.get_node("Session").client
	var world: WorldView = main.get_node("World")
	var audio: AudioDirector = null
	for c in world.get_children():
		if c is AudioDirector:
			audio = c
	check(audio != null, "WorldView has an AudioDirector")
	if not audio:
		quit(1)
		return

	for b in AudioDirector.BUSES:
		check(AudioServer.get_bus_index(b) >= 0, "bus %s exists" % b)
	var missing: Array = []
	for id in SoundBank.sounds:
		if audio.bank.variants(id).is_empty():
			missing.append(id)
	check(missing.is_empty(), "every SoundBank id has sound files %s" % [missing])
	var unknown: Array = []
	for layers: Array in AudioDirector.MAPPED_FX.values():
		for l: Array in layers:
			if SoundBank.def(l[0]).is_empty():
				unknown.append(l[0])
	for id in AudioDirector.GLOBAL_FX.values().map(func(g: Array) -> String: return g[0]) + AudioDirector.TRAP_FIRE.values():
		if SoundBank.def(id).is_empty():
			unknown.append(id)
	for v in SoundBank.VOICE_OF.values():
		if SoundBank.def("hurt_" + v).is_empty() or (v != "hound" and SoundBank.def("babble_%s_chat" % v).is_empty()):
			unknown.append(v)
	check(unknown.is_empty(), "every FX mapping and creature voice has a SoundBank entry %s" % [unknown])

	# The narrator: every line key has takes, and a notice's say key gets spoken.
	var narrator: Narrator = main.get_node_or_null("Narrator")
	check(narrator != null, "the match has a Narrator")
	var silent: Array = Narrator.LINES.keys().filter(func(k: String) -> bool: return narrator.takes(k).is_empty())
	check(silent.is_empty(), "every narrator key has voice takes %s" % [silent])
	check(AudioServer.get_bus_index("Voice") >= 0, "Voice bus exists")
	client.announce.emit("heart")
	client.announce.emit("joined")
	await _wait(0.3)
	check(narrator.is_speaking() and narrator.said.has("heart"), "an urgent notice is spoken first (%s)" % [narrator.said])
	client.announce.emit("heart")
	await _wait(0.1)
	check(narrator.said.count("heart") == 1, "a key does not repeat within its cooldown")
	for path in SoundBank.MUSIC + [SoundBank.AMB_DUNGEON, SoundBank.AMB_LAVA, SoundBank.AMB_HEART]:
		var s := SoundBank.load_loop(path)
		check(s != null and (s as AudioStreamOggVorbis).loop, "%s loads and loops" % path.get_file())

	check(audio._music[0].playing or audio._music[1].playing, "music is playing")
	check(audio._ambience.playing, "dungeon ambience is playing")
	check(audio._hearts.size() == client.state.factions.size(), "one heartbeat emitter per heart")

	# Every FX type the sim emits, at the player's heart.
	var me := client.my_faction()
	var imp_id := -1
	for c: Creature in client.state.creatures.values():
		if c.faction == client.faction:
			imp_id = c.id
			break
	var p := me.heart + Vector2i(3, 0)
	var fx := ["hit", "dug", "claim", "reinforce", "coins", "summon", "portal_spawn", "build", "eat", "drop",
		"slap", "complain", "paid", "audit", "fight", "ko", "quit"]
	var before := audio._last_play.size()
	for f in fx:
		audio._on_fx({"t": GameState.Ev.FX, "fx": f, "id": imp_id, "victim": imp_id, "p": p, "why": "unpaid",
			"kind": Defs.Creature.TROLL, "r": Defs.Room.LAIR, "f": client.faction, "amount": 10})
	await _wait(1.2)
	check(audio._last_play.size() >= before + 12, "FX events played sounds (%d ids)" % audio._last_play.size())
	var busy := 0
	for v in audio._pool3d:
		if v.playing:
			busy += 1
	check(busy > 0, "3D voices are playing (%d)" % busy)

	# A burst of 60 digging hits in one frame stays within the voice limits (cooldown bypassed).
	var at := TerrainMesher.tile_center(client.state.grid, p)
	var played := 0
	for i in 60:
		if audio.play_at("dig_earth", at, 0.0, 1.0, true):
			played += 1
	check(played > 0, "dig_earth plays (%d of 60 accepted)" % played)
	var digs := 0
	for v in audio._pool3d:
		if v.playing and v.get_meta("sid", "") == "dig_earth":
			digs += 1
	check(digs <= int(SoundBank.def("dig_earth")["max"]), "dig_earth capped at its max voices (%d)" % digs)

	for n in ["Not enough gold. A Lair tile costs 50.", "Payday! Everyone got paid. Morale is up.",
			"Payday! 2 staff could not be paid. Mine more gold!", "A Troll has joined your branch!"]:
		audio._on_notice(n)
	check(AudioDirector._is_refusal("Your hand is full.") and not AudioDirector._is_refusal("Payday! Everyone got paid."),
		"refusal notices are told apart")

	AudioDirector.set_volume("Music", 0.25)
	check(absf(AudioDirector.get_volume("Music") - 0.25) < 0.01, "set_volume / get_volume round-trip")
	AudioDirector.set_volume("SFX", 0.0)
	check(AudioDirector.get_volume("SFX") == 0.0, "volume 0 mutes the bus")
	AudioDirector.set_volume("SFX", 1.0)
	AudioDirector.set_volume("Music", AudioDirector.DEFAULT_VOLUME["Music"])

	await _wait(0.5)
	print("AUDIO SMOKE: ", "PASSED" if _fails == 0 else "FAILED (%d)" % _fails)
	quit(1 if _fails > 0 else 0)
