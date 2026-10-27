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
	for id in SoundBank.STRIKE_OF.values():
		if SoundBank.def(id).is_empty():
			unknown.append(id)
	for v in SoundBank.VOICE_OF.values():
		if SoundBank.def("hurt_" + v).is_empty() or (v != "hound" and SoundBank.def("babble_%s_chat" % v).is_empty()):
			unknown.append(v)
	check(unknown.is_empty(), "every FX mapping and creature voice has a SoundBank entry %s" % [unknown])
	var unmapped: Array = ["rescue_pickup", "rescue_drop", "headhunt_start", "headhunted", "rally", "death", "defeated",
		"hero_leave"].filter(func(f: String) -> bool: return not AudioDirector.MAPPED_FX.has(f))
	check(unmapped.is_empty(), "rescue, headhunting, rally and despawn FX have sounds %s" % [unmapped])
	check(SoundBank.STRIKE_OF.size() == SoundBank.VOICE_OF.size(), "every creature kind has a combat hit sound")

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
	_diet_checks()
	for path in SoundBank.MUSIC + [SoundBank.MUSIC_BATTLE, SoundBank.AMB_DUNGEON, SoundBank.AMB_LAVA, SoundBank.AMB_OFFICE]:
		var s := SoundBank.load_loop(path)
		check(s != null and (s as AudioStreamOggVorbis).loop, "%s loads and loops" % path.get_file())
	check(SoundBank.MUSIC.size() >= 4, "the calm playlist has %d tracks" % SoundBank.MUSIC.size())
	for path in [SoundBank.MUSIC_VICTORY, SoundBank.MUSIC_DEFEAT]:
		var s := SoundBank.load_loop(path, false)
		check(s != null and s.get_length() > 3.0, "%s stinger loads" % path.get_file())

	check(audio._music[0].playing or audio._music[1].playing, "music is playing")
	check(audio._ambience.playing, "dungeon ambience is playing")
	check(audio._offices.size() == client.state.factions.size(), "one office ambience emitter per Boss")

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

	# Combat hits, despawns, rescues, headhunting and rallies. Rescue FX may only name the creature.
	var foe_kind := Defs.Creature.PALADIN
	for f in ["strike", "death", "defeated", "hero_leave", "headhunt_start", "headhunted", "rally"]:
		audio._on_fx({"t": GameState.Ev.FX, "fx": f, "id": imp_id, "victim": imp_id, "p": p, "kind": foe_kind,
			"f": client.faction})
	for f in ["rescue_pickup", "rescue_drop"]:
		audio._on_fx({"t": GameState.Ev.FX, "fx": f, "id": imp_id, "v": imp_id})
	await _wait(0.2)
	var silent_fx: Array = ["strike_claw", "death", "hero_defeated", "hero_leave", "headhunt_start", "headhunted", "rally",
		"rescue_pickup", "rescue_drop"].filter(func(id: String) -> bool: return not audio._last_play.has(id))
	check(silent_fx.is_empty(), "new FX play their sounds %s" % [silent_fx])

	# The Boss: snores while asleep, wakes up grumbling (phone rings) when hit, sobs when fired.
	world.rig.focus(TerrainMesher.tile_center(client.state.grid, me.heart), true)
	await _wait(0.3)
	audio._boss_snores()
	check(audio._last_play.has("boss_snore"), "a sleeping Boss snores")
	var hit := {"t": GameState.Ev.FX, "fx": "heart_hit", "id": imp_id, "p": me.heart, "f": client.faction, "dmg": 5}
	audio._on_fx(hit)
	world.props._on_events([hit])
	await _wait(0.7)
	check(audio._last_play.has("boss_wake") and audio._last_play.has("phone_ring"), "a hit wakes the Boss and the phone rings")
	check(world.props.boss_of(client.faction) != null and not world.props.boss_of(client.faction).is_asleep(),
		"the Boss puppet is awake after a hit")
	var t_snore: float = audio._last_play.get("boss_snore", -1.0)
	audio._boss_snores()
	check(float(audio._last_play.get("boss_snore", -1.0)) == t_snore, "an awake Boss does not snore")
	audio._on_fx({"t": GameState.Ev.FX, "fx": "keeper_defeated", "p": me.heart, "f": client.faction, "by": -1})
	await _wait(0.6)
	check(audio._last_play.has("boss_defeated"), "a closed branch's Boss sobs")

	# Music: trouble crossfades to the battle loop, quiet brings the playlist back, the end plays a stinger.
	audio._battle_until = 0.0
	audio._start_music(0)
	check(audio.music_mode == "calm", "the calm playlist plays")
	client.alert.emit("intruders", client.state.grid.idx(p))
	await _wait(0.1)
	check(audio._last_play.has("enemy_alarm"), "intruders sound the enemy-spotted alarm")
	check(audio.music_mode == "battle" and audio._music[audio._music_cur].stream == audio._battle_stream,
		"a fight switches to the battle music")
	audio._battle_until = audio._now - 1.0
	await _wait(0.1)
	check(audio.music_mode == "calm" and audio._music[audio._music_cur].stream != audio._battle_stream,
		"the playlist returns when it is quiet")
	audio.stinger(true)
	check(audio.music_mode == "stinger" and audio._stinger.playing, "the victory stinger plays")
	audio._resume_at = audio._now
	await _wait(0.1)
	check(audio.music_mode == "calm", "the playlist resumes after the stinger")
	audio.battle()
	check(audio.music_mode == "calm", "no battle music once the match is over")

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


## POLISH: the narrator diet. A Narrator of its own, driven by hand (time is its _now).
func _diet_checks() -> void:
	var n := Narrator.new()
	root.add_child(n)
	var was := Narrator.chatter
	Narrator.chatter = Narrator.Chatter.JOKES
	var step := func(secs: float) -> void:
		# Let time pass in whole seconds; lines end when their (or a fake) length is up.
		for i in int(secs):
			n._now += 1.0
			if n.is_speaking() and n._now - n._play_from > 4.0:
				n._player.stop()
				n._end_line()
			n._process(0.0)
	check(Narrator.tier_of("lair_full") == Narrator.Tier.ROUTINE and Narrator.tier_of("heart") == Narrator.Tier.BIG
		and Narrator.tier_of("payday_paid") == Narrator.Tier.FLAVOUR and Narrator.tier_of("cmp_anything") == Narrator.Tier.BIG,
		"narrator tiers: routine, big, flavour; campaign lines are big")
	var big_unknown := Narrator.LINES.keys().filter(func(k: String) -> bool:
		return Narrator.tier_of(k) == Narrator.Tier.BIG and int(Narrator.LINES[k][1]) < 2 and not k.begins_with("cmp_") and not k.begins_with("tut_") and k != "welcome" and k != "game_loaded")
	check(big_unknown.is_empty(), "no low-priority key is a big moment by accident %s" % [big_unknown])
	n._now = 1000.0
	n.say("lair_full")
	n.say("joined")
	check(n._queue.is_empty(), "routine lines never speak (lair full, new hire)")
	n.say("payday_paid")
	step.call(1)
	check(n.said.has("payday_paid"), "the first payday gets its joke")
	step.call(8)
	n.say("strike")
	step.call(3)
	check(not n.said.has("strike"), "no joke within %d s of another line" % int(Narrator.QUIET_AFTER))
	step.call(60)
	n.say("strike")
	step.call(2)
	check(n.said.has("strike"), "a first-time joke 40+ s after the last one lands")
	n.say("headhunted")
	step.call(30)
	check(not n.said.has("headhunted"), "at most one joke in a while (%s)" % [n.said])
	n.say("heart")
	step.call(1)
	check(n.said.has("heart"), "big moments always speak")
	step.call(130)
	var takes := maxi(n.takes("payday_paid").size(), n.texts("payday_paid").size())
	for i in takes + 1:
		n._last_said.erase("payday_paid")
		n._flavour_at = -INF
		n.say("payday_paid")
		step.call(30)
	check(n.said.count("payday_paid") == takes, "each take of a joke is heard once a match (%d of %d)" % [n.said.count("payday_paid"), takes])
	Narrator.chatter = Narrator.Chatter.ESSENTIALS
	step.call(200)
	n.say("rescued")
	step.call(5)
	check(not n.said.has("rescued"), "Essentials only: no jokes")
	Narrator.chatter = Narrator.Chatter.ALL
	n.say("lair_full")
	step.call(2)
	check(n.said.has("lair_full"), "All of it: the routine lines are back")
	Narrator.chatter = was
	n.queue_free()
