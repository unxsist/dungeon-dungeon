class_name AudioDirector
extends Node3D
## Sound for the whole game: listens to the client mirror (FX events, hand, rooms, notices) and
## plays positional sounds at the event tile, plus music, ambience and UI clicks.
## Music: a calm playlist (SoundBank.MUSIC) that crossfades to the battle loop while fights,
## raids, audits or hits on your Boss involve you (narrator keys, alerts, FX), then back; a
## victory or defeat stinger ends the match. The Boss snores, wakes up grumbling (and his phone
## rings) when hit, and sobs when his branch closes; his office ticks and hums.
## A child of WorldView; it only reads Session.client state, like the rest of the view.
##
## Mixer API for settings screens (static, works without an instance):
##   AudioDirector.set_volume("Music", 0.5)   # linear 0..1 (0 mutes) on Master/Music/SFX/UI/Ambience/Voice
##   AudioDirector.get_volume("SFX") -> float
##   AudioDirector.save_settings() / load_settings()   # user://audio.cfg, loaded on start
## Dev flags: --mute, --record-audio=PATH [--record-secs=N] (records the master mix, then quits).
## Playing sounds from other view code: play_at(id, world_pos) / play_2d(id), ids in SoundBank.

const BUSES := ["Music", "SFX", "UI", "Ambience", "Voice"]
static var SETTINGS_PATH := "user://test_audio.cfg" if GameSettings.under_test() else "user://audio.cfg"
## Default bus levels (linear). The music sits under the game.
const DEFAULT_VOLUME := {"Master": 1.0, "Music": 0.7, "SFX": 1.0, "UI": 0.8, "Ambience": 0.8, "Voice": 1.0}
## Player levels under the bus faders, so a full slider is still a sensible mix.
const MUSIC_DB := -8.0
const DRONE_DB := -13.0

const POOL_3D := 28
const POOL_2D := 8
const LAVA_EMITTERS := 5
## Nearby lava emitters keep at least this many world units apart.
const LAVA_SPACING := 14.0
## Short calm tracks play twice before the next one.
const MUSIC_LOOPS := 2
const MUSIC_FADE := 4.0
const BATTLE_FADE := 1.5
## Battle music holds this long after the last fight, raid or audit that involves you.
const BATTLE_HOLD := 25.0
## Narrator keys (Client.announce) that mean trouble for you: battle music.
const BATTLE_KEYS := ["fight", "intruders", "heart", "raided", "boss_awake", "wave", "killed", "alarm", "down"]
## Alert keys (Client.alert, with a tile) that also sound the 2D "enemy spotted" alarm.
const ALARM_KEYS := ["fight", "intruders"]
## 3D attenuation: full volume within UNIT_SIZE of the listener, silent beyond the max distance.
const UNIT_SIZE := 14.0
const MAX_DISTANCE := 75.0
## The Boss snores every few seconds while he sleeps (and you are near his office).
const SNORE_EVERY := Vector2(4.5, 7.0)
## He dozes off this long after the last hit (BossView.SLEEP_AFTER).
const BOSS_SLEEP_AFTER := 14.0

var bank := SoundBank.new()
var client: Client
var world: WorldView
var listener: AudioListener3D

var _pool3d: Array[AudioStreamPlayer3D] = []
var _pool2d: Array[AudioStreamPlayer] = []
var _last_play := {}  # id -> seconds
var _last_variant := {}  # id -> index
var _delayed: Array = []  # [{"at": seconds, "call": Callable}]
var _now := 0.0
var _bound := false
var _ready_state := false
var _room_cache := PackedByteArray()
var _room_val_cache := PackedInt32Array()
var _hand_size := 0

var _music: Array[AudioStreamPlayer] = []
var _music_cur := 0
var _music_tween: Tween
var _music_streams: Array[AudioStream] = []
var _music_idx := 0
var _music_until := 0.0
## "calm" (the playlist), "battle" or "stinger" (victory / defeat, then calm again).
var music_mode := "calm"
var _battle_stream: AudioStream
var _battle_until := 0.0
var _resume_at := 0.0
var _game_over := false
var _stinger: AudioStreamPlayer
var _ambience: AudioStreamPlayer
var _lava: Array[AudioStreamPlayer3D] = []
var _lava_tiles: Array[Vector3] = []
var _lava_targets: Array = []
var _lava_timer := 0.0
## Rooms part: Defs.Room -> AudioStreamPlayer3D looping at that room's nearest tile.
var _room_loops: Dictionary = {}
var _room_loop_timer := 0.0
var _offices: Array[AudioStreamPlayer3D] = []
var _boss_awake_until: Dictionary = {}  # faction -> seconds
var _snore_timer := 3.0
var _life_timer := 2.0


func _ready() -> void:
	ensure_buses()
	load_settings()
	# Automated captures (--screenshot) and --mute run silent. (Not via Session: this script is
	# compiled before autoloads exist when tests load the view directly.)
	var rec_secs := 20.0
	var rec_path := ""
	for a in OS.get_cmdline_user_args():
		if a == "--mute" or a.begins_with("--screenshot"):
			AudioServer.set_bus_mute(0, true)
		elif a.begins_with("--record-audio="):
			rec_path = a.get_slice("=", 1)
		elif a.begins_with("--record-secs="):
			rec_secs = float(a.get_slice("=", 1))
	if rec_path != "":
		_record(rec_path, rec_secs)
	world = get_parent() as WorldView
	listener = AudioListener3D.new()
	listener.name = "Listener"
	add_child(listener)
	for i in POOL_3D:
		var p := AudioStreamPlayer3D.new()
		p.bus = "SFX"
		p.unit_size = UNIT_SIZE
		p.max_distance = MAX_DISTANCE
		p.panning_strength = 0.7
		p.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED
		add_child(p)
		_pool3d.append(p)
	for i in POOL_2D:
		var p := AudioStreamPlayer.new()
		p.bus = "SFX"
		add_child(p)
		_pool2d.append(p)
	for i in 2:
		var m := AudioStreamPlayer.new()
		m.bus = "Music"
		m.volume_db = -80.0
		add_child(m)
		_music.append(m)
	for path in SoundBank.MUSIC:
		var s := SoundBank.load_loop(path)
		if s:
			_music_streams.append(s)
	_battle_stream = SoundBank.load_loop(SoundBank.MUSIC_BATTLE)
	_stinger = AudioStreamPlayer.new()
	_stinger.bus = "Music"
	add_child(_stinger)
	_ambience = AudioStreamPlayer.new()
	_ambience.bus = "Ambience"
	_ambience.volume_db = DRONE_DB
	_ambience.stream = SoundBank.load_loop(SoundBank.AMB_DUNGEON)
	add_child(_ambience)
	var lava_stream := SoundBank.load_loop(SoundBank.AMB_LAVA)
	for i in LAVA_EMITTERS:
		var p := AudioStreamPlayer3D.new()
		p.bus = "Ambience"
		p.stream = lava_stream
		p.unit_size = 7.0
		p.max_distance = 45.0
		p.volume_db = -8.0
		p.panning_strength = 0.6
		add_child(p)
		_lava.append(p)
	get_tree().node_added.connect(_on_node_added)
	_hook_ui(get_tree().root)


## Dev: record the master mix to a WAV for rec_secs seconds, then quit (--record-audio=PATH).
func _record(path: String, secs: float) -> void:
	var rec := AudioEffectRecord.new()
	AudioServer.add_bus_effect(0, rec)
	rec.set_recording_active(true)
	await get_tree().create_timer(secs).timeout
	var wav := rec.get_recording()
	rec.set_recording_active(false)
	if wav:
		wav.save_to_wav(path)
		print("AudioDirector: recorded %.1f s to %s" % [secs, path])
	get_tree().quit()


# --- Mixer API ------------------------------------------------------------------

## Make sure the buses exist even if default_bus_layout.tres was not loaded.
static func ensure_buses() -> void:
	for b in BUSES:
		if AudioServer.get_bus_index(b) == -1:
			AudioServer.add_bus()
			var i := AudioServer.bus_count - 1
			AudioServer.set_bus_name(i, b)
			AudioServer.set_bus_send(i, "Master")


## Linear volume 0..1 for a bus ("Master", "Music", "SFX", "UI", "Ambience"). 0 mutes it.
static func set_volume(bus: String, linear: float) -> void:
	var i := AudioServer.get_bus_index(bus)
	if i < 0:
		return
	linear = clampf(linear, 0.0, 1.0)
	AudioServer.set_bus_volume_db(i, linear_to_db(maxf(linear, 0.0001)))
	AudioServer.set_bus_mute(i, linear <= 0.0)


static func get_volume(bus: String) -> float:
	var i := AudioServer.get_bus_index(bus)
	if i < 0:
		return 0.0
	if AudioServer.is_bus_mute(i):
		return 0.0
	return clampf(db_to_linear(AudioServer.get_bus_volume_db(i)), 0.0, 1.0)


## The master volume belongs to GameSettings (user://settings.cfg); this file holds the other buses.
static func save_settings() -> void:
	var cfg := ConfigFile.new()
	for b in BUSES:
		cfg.set_value("volume", b, get_volume(b))
	cfg.save(SETTINGS_PATH)


static func load_settings() -> void:
	var cfg := ConfigFile.new()
	var ok := cfg.load(SETTINGS_PATH) == OK
	for b in BUSES:
		set_volume(b, float(cfg.get_value("volume", b, DEFAULT_VOLUME[b])) if ok else DEFAULT_VOLUME[b])


# --- Playing --------------------------------------------------------------------

## Play a sound at a world position. Returns the player, or null if it was throttled
## (cooldown, too many voices of that sound, or out of earshot).
func play_at(id: String, pos: Vector3, vol_db: float = 0.0, pitch: float = 1.0, force: bool = false) -> AudioStreamPlayer3D:
	var d := SoundBank.def(id)
	if d.is_empty():
		return null
	var dist: float = d.get("dist", MAX_DISTANCE)
	if listener and listener.global_position.distance_to(pos) > dist:
		return null
	if not force and not _allow(id, d):
		return null
	var stream := _pick(id)
	if not stream:
		return null
	var p := _free_3d(id, int(d.get("max", 4)))
	if not p:
		return null
	p.stream = stream
	p.bus = String(d.get("bus", "SFX"))
	p.max_distance = dist
	p.volume_db = float(d.get("vol", 0.0)) + vol_db + randf_range(-1.0, 1.0)
	var spread: float = d.get("pitch", 0.0)
	p.pitch_scale = maxf(0.1, pitch * (1.0 + randf_range(-spread, spread)))
	p.global_position = pos
	p.set_meta("sid", id)
	p.set_meta("t0", _now)
	p.play()
	return p


## Play a non-positional sound (UI, the hand, payday fanfares).
func play_2d(id: String, vol_db: float = 0.0, pitch: float = 1.0) -> AudioStreamPlayer:
	var d := SoundBank.def(id)
	if d.is_empty() or not _allow(id, d):
		return null
	var stream := _pick(id)
	if not stream:
		return null
	var p: AudioStreamPlayer = null
	var oldest := INF
	for q in _pool2d:
		if not q.playing:
			p = q
			break
		if float(q.get_meta("t0", 0.0)) < oldest:
			oldest = q.get_meta("t0", 0.0)
			p = q
	p.stop()
	p.stream = stream
	p.bus = String(d.get("bus", "SFX"))
	p.volume_db = float(d.get("vol", 0.0)) + vol_db
	var spread: float = d.get("pitch", 0.0)
	p.pitch_scale = maxf(0.1, pitch * (1.0 + randf_range(-spread, spread)))
	p.set_meta("t0", _now)
	p.play()
	return p


## Run a callable after a delay (sequenced sounds, babble syllables).
func later(sec: float, call: Callable) -> void:
	_delayed.append({"at": _now + sec, "call": call})


## Gibberish speech: one phrase of a creature's voice (babble_<voice>_<mood>).
## mood: "grumble", "happy" or "chat"; n (syllables, 2-7) shortens or stretches it a little.
func babble(kind: int, pos: Vector3, n: int, mood: String = "chat", vol_db: float = 0.0) -> void:
	var voice := _voice(kind)
	if voice == "hound":
		play_at("hound_growl" if mood == "grumble" else "hound_bark", pos, vol_db)
		return
	var id := "babble_%s_%s" % [voice, mood if mood in ["grumble", "happy"] else "chat"]
	play_at(id, pos, vol_db, clampf(1.12 - 0.03 * n, 0.92, 1.08))


func _allow(id: String, d: Dictionary) -> bool:
	var cd: float = d.get("cd", 0.0)
	if _now - float(_last_play.get(id, -100.0)) < cd:
		return false
	_last_play[id] = _now
	return true


func _pick(id: String) -> AudioStream:
	var vs := bank.variants(id)
	if vs.is_empty():
		return null
	var i := randi() % vs.size()
	if vs.size() > 1 and i == int(_last_variant.get(id, -1)):
		i = (i + 1) % vs.size()
	_last_variant[id] = i
	return vs[i]


## A free 3D voice. Steals the oldest voice of the same sound when it has max voices playing,
## otherwise the oldest voice overall.
func _free_3d(id: String, max_same: int) -> AudioStreamPlayer3D:
	var same := 0
	var oldest_same: AudioStreamPlayer3D = null
	var oldest: AudioStreamPlayer3D = null
	var free: AudioStreamPlayer3D = null
	for p in _pool3d:
		if not p.playing:
			if not free:
				free = p
			continue
		var t0: float = p.get_meta("t0", 0.0)
		if p.get_meta("sid", "") == id:
			same += 1
			if not oldest_same or t0 < float(oldest_same.get_meta("t0", 0.0)):
				oldest_same = p
		if not oldest or t0 < float(oldest.get_meta("t0", 0.0)):
			oldest = p
	if same >= max_same:
		if max_same <= 1 or not oldest_same:
			return null
		oldest_same.stop()
		return oldest_same
	if free:
		return free
	oldest.stop()
	return oldest


# --- Wiring ----------------------------------------------------------------------


func _process(delta: float) -> void:
	_now += delta
	if not _bound and world and world.client:
		_bind(world.client)
	if _bound and not _ready_state and client.is_ready():
		_on_snapshot()
	_run_delayed()
	if not _ready_state:
		return
	_update_listener()
	_update_music(delta)
	_lava_timer -= delta
	if _lava_timer <= 0.0:
		_lava_timer = 0.5
		_pick_lava_targets()
	_move_lava(delta)
	_tick_room_loops(delta)
	_snore_timer -= delta
	if _snore_timer <= 0.0:
		_snore_timer = randf_range(SNORE_EVERY.x, SNORE_EVERY.y)
		_boss_snores()
	_life_timer -= delta
	if _life_timer <= 0.0:
		_life_timer = randf_range(1.5, 3.0)
		_ambient_life()


func _bind(c: Client) -> void:
	client = c
	_bound = true
	client.snapshot_loaded.connect(_on_snapshot)
	client.events_applied.connect(_on_events)
	client.notice.connect(_on_notice)
	client.announce.connect(_on_announce)
	client.alert.connect(_on_alert)


func _run_delayed() -> void:
	if _delayed.is_empty():
		return
	var due: Array = []
	var keep: Array = []
	for d in _delayed:
		(due if d["at"] <= _now else keep).append(d)
	_delayed = keep
	for d in due:
		(d["call"] as Callable).call()


func _on_snapshot() -> void:
	_ready_state = true
	var s := client.state
	_room_cache = s.grid.room.duplicate()
	_room_val_cache = s.grid.room_val.duplicate()
	var me := client.my_faction()
	_hand_size = me.hand.size() if me else 0
	_collect_lava()
	_build_offices()
	_update_listener()
	if _ambience.stream and not _ambience.playing:
		_ambience.play()
	if not _music_streams.is_empty() and not _music[0].playing and not _music[1].playing:
		_start_music(0)


func _on_events(events: Array) -> void:
	if not _ready_state:
		return
	for ev in events:
		match ev["t"]:
			GameState.Ev.FX:
				_on_fx(ev)
			GameState.Ev.HAND:
				if ev["f"] == client.faction:
					var n: int = (ev["hand"] as Array).size()
					if n > _hand_size:
						play_2d("hand_pickup")
					_hand_size = n
			GameState.Ev.ROOM:
				_on_room(ev)
			GameState.Ev.MOVE:
				_on_move(ev)
			GameState.Ev.TILE:
				var i := client.state.grid.idx(ev["p"])
				if i < _room_cache.size():
					_room_cache[i] = client.state.grid.room[i]
			GameState.Ev.DEFEAT:
				if ev["f"] == client.faction:
					stinger(false)
			GameState.Ev.GAME_OVER:
				stinger(ev["w"] == client.faction)


func _tile_pos(p: Vector2i, up: float = 1.0) -> Vector3:
	var g := client.state.grid
	if not g.in_bounds(p):
		return Vector3.ZERO
	return TerrainMesher.tile_center(g, p) + Vector3(0, up, 0)


func _creature_pos(id: int, fallback: Vector3) -> Vector3:
	if world and world.creatures:
		var pup := world.creatures.get_puppet(id)
		if pup:
			return pup.global_position + Vector3(0, 1.0, 0)
	return fallback


func _voice(kind: int) -> String:
	return String(SoundBank.VOICE_OF.get(kind, "imp"))


## Global (non-positional) FX: waves, victory, unlocks. [sound, dB, pitch]
const GLOBAL_FX := {
	"wave_warning": ["wave_warning", 0.0, 1.0], "wave": ["wave", 0.0, 1.0],
	"wave_cleared": ["wave_cleared", 0.0, 1.0], "victory": ["victory", 0.0, 1.0],
	"keeper_defeated": ["keeper_defeated", 0.0, 1.0], "spell_unlocked": ["spell_unlocked", 0.0, 1.0],
}
## Positional FX that play one sound (or several layers): [sound, dB, pitch].
const MAPPED_FX := {
	"smite": [["smite", 0.0, 1.0]], "coffee": [["coffee", 0.0, 1.0]], "coffee_sip": [["coffee_sip", 0.0, 1.0]],
	"overtime": [["overtime", 0.0, 1.0]], "meeting": [["meeting", 0.0, 1.0]], "meeting_over": [["meeting_over", 0.0, 1.0]],
	"sick_day": [["sick_day", 0.0, 1.0]], "sick_day_home": [["sick_day_home", 0.0, 1.0]],
	"door_hit": [["door_hit", 0.0, 1.0]], "door_break": [["door_break", 0.0, 1.0]],
	"trap_lost": [["door_break", -4.0, 1.2]], "dismantle": [["dismantle", 0.0, 1.0]],
	"trap_installed": [["trap_installed", 0.0, 1.0]], "crafted": [["crafted", 0.0, 1.0]],
	"blueprint": [["blueprint", 0.0, 1.0]], "trap_pickup": [["trap_pickup", 0.0, 1.0]],
	"bounty": [["bounty", 0.0, 1.0]], "level_up": [["level_up", 0.0, 1.0]], "down": [["ko", -2.0, 0.9]],
	"hero_arrive": [["hero_arrive", 0.0, 1.0]], "death": [["death", 0.0, 1.0]],
	"defeated": [["hero_defeated", 0.0, 1.0]], "hero_leave": [["hero_leave", 0.0, 1.0]],
	"rescue_pickup": [["rescue_pickup", 0.0, 1.0]], "rescue_drop": [["rescue_drop", 0.0, 1.0]],
	"headhunt_start": [["headhunt_start", 0.0, 1.0]], "headhunted": [["headhunted", 0.0, 1.0]],
	"rally": [["rally", 0.0, 1.0]],
	# STAFF part: new employees and heroes
	"drain": [["drain", 0.0, 1.0]], "smite_mark": [["smite_mark", 0.0, 1.0]], "smite_holy": [["smite", 0.0, 0.85]],
	"hero_heal": [["hero_heal", 0.0, 1.0]], "training": [["training", 0.0, 1.0]], "micromanage": [["micromanage", 0.0, 1.0]],
	"meeting_call": [["meeting", -3.0, 1.1]], "reboot": [["reboot", 0.0, 1.0]], "hacked": [["hacked", 0.0, 1.0]],
	"condemned": [["condemned", 0.0, 1.0]], "crumble": [["crumble", 0.0, 1.0]], "lawsuit": [["lawsuit", 0.0, 1.0]],
	"temp_hired": [["summon", -3.0, 0.9]], "regional_arrives": [["hero_arrive", 2.0, 0.75]],
	"it_zap": [["shot_zap", -8.0, 1.3]],
	# Rooms part (RoomRules FX).
	"recycle": [["recycle", 0.0, 1.0]], "server_fire": [["server_fire", 0.0, 1.0]],
	"extinguish": [["extinguish", 0.0, 1.0]], "extinguished": [["extinguish", -6.0, 1.3]],
	"meltdown": [["meltdown", 0.0, 1.0]], "hr_intake": [["hr_stamp", 0.0, 1.0], ["headhunt_start", -4.0, 1.0]],
	"hr_interview": [["hr_stamp", -4.0, 1.1]], "hr_processed": [["hr_stamp", 0.0, 0.85], ["bounty", -3.0, 1.0]],
	"hr_escape": [["hero_leave", -3.0, 1.2]], "body_pickup": [["rescue_pickup", -2.0, 1.0]],
	"remains_gone": [["death", -10.0, 0.8]], "meeting_start": [["meeting", -2.0, 1.0]],
	"meeting_end": [["meeting_over", -2.0, 1.0]], "rally_meeting": [["meeting", -6.0, 1.2]],
}
## The sound a firing trap makes, per Defs.Trap.
const TRAP_FIRE := {
	Defs.Trap.RED_TAPE: "trap_red_tape", Defs.Trap.SHREDDER: "trap_shredder", Defs.Trap.ALARM: "trap_alarm",
}


func _on_fx(ev: Dictionary) -> void:
	var g := client.state.grid
	var fx_name := String(ev["fx"])
	if _combat_fx(fx_name, ev):  # COMBAT
		return
	if GLOBAL_FX.has(fx_name):
		var gl: Array = GLOBAL_FX[fx_name]
		play_2d(gl[0], gl[1], gl[2])
		if fx_name == "keeper_defeated" and int(ev.get("f", -1)) >= 0:
			_on_boss_fx(fx_name, ev, ev.get("p", Vector2i(-1, -1)))
		return
	if fx_name == "wave":
		battle(BATTLE_HOLD + 15.0)
	if fx_name == "raid":
		if client.faction in [int(ev.get("f", -1)), int(ev.get("target", -1))]:
			play_2d("raid")
			battle()
		return
	var p: Vector2i = ev.get("p", Vector2i(-1, -1))
	if not g.in_bounds(p):
		# Rescue and headhunting FX may only name the creature: use its tile.
		var who := client.state.get_creature(ev.get("id", -1))
		if not who:
			return
		p = who.tile
	if fx_name in ["heart_hit", "boss_wake"]:
		_on_boss_fx(fx_name, ev, p)
		return
	if fx_name == "trap_fire":
		play_at(String(TRAP_FIRE.get(int(ev.get("k", -1)), "trap_shredder")), _tile_pos(p))
		return
	# STAFF: a projectile's sound depends on what flies (shot_letter / shot_zap / shot_beam).
	if fx_name == "shot":
		play_at("shot_" + String(ev.get("kind", "letter")), _creature_pos(ev.get("id", -1), _tile_pos(ev.get("from", p))))
		return
	if MAPPED_FX.has(fx_name):
		var at0 := _creature_pos(ev.get("id", -1), _tile_pos(p))
		var layers: Array = MAPPED_FX[fx_name]
		for n in layers.size():
			var l: Array = layers[n]
			if n == 0:
				play_at(l[0], at0, l[1], l[2])
			else:
				later(0.06 * n, play_at.bind(l[0], at0, l[1], l[2], false))
		return
	var at := _tile_pos(p)
	var id: int = ev.get("id", -1)
	var cr := client.state.get_creature(id)
	match String(ev["fx"]):
		"hit":
			if cr and cr.state == Defs.CState.REINFORCE:
				play_at("reinforce_tap", at)
			elif g.get_kind(p) == Defs.Tile.GOLD:
				play_at("dig_gold", at)
			else:
				play_at("dig_earth", at)
		"dug":
			play_at("wall_dug", at)
		"claim":
			play_at("claim", at)
		"reinforce":
			play_at("reinforce_done", at)
		"coins":
			play_at("coins", at)
		"summon":
			play_at("summon", at)
		"portal_spawn":
			play_at("portal_spawn", at)
			if cr:
				var pos := at
				if cr.kind == Defs.Creature.HELLHOUND:
					later(0.9, play_at.bind("hound_bark", pos, 0.0, 1.0, true))
				else:
					later(0.9, babble.bind(cr.kind, pos, 3, "happy"))
		"build":
			play_at("build", at)
		"eat":
			play_at("munch", _creature_pos(id, at))
		"drop":
			play_at("hand_drop", at)
		"slap":
			var pos := _creature_pos(id, at)
			play_at("slap", pos)
			if cr:
				later(0.08, play_at.bind("hurt_" + _voice(cr.kind), pos, 0.0, 1.0, false))
		"complain":
			_complain(cr, String(ev.get("why", "grumpy")), _creature_pos(id, at))
		"paid":
			play_at("coin", _creature_pos(id, at))
		"audit":
			play_at("audit", _creature_pos(id, at))
		"strike":
			var victim := client.state.get_creature(ev.get("victim", -1))
			var pos := _creature_pos(ev.get("victim", -1), at)
			play_at(String(SoundBank.STRIKE_OF.get(cr.kind if cr else -1, "punch")), pos)
			if victim and randf() < 0.3:
				later(0.08, play_at.bind("hurt_" + _voice(victim.kind), pos, -2.0, 1.0, false))
			if victim and (victim.faction == client.faction or g.get_owner(p) == client.faction):
				battle()
		"fight":
			var victim := client.state.get_creature(ev.get("victim", -1))
			var pos := _creature_pos(ev.get("victim", -1), at)
			play_at("punch", pos)
			if victim and randf() < 0.4:
				later(0.1, play_at.bind("hurt_" + _voice(victim.kind), pos, -2.0, 1.0, false))
		"ko":
			play_at("ko", at)
		"quit":
			play_at("quit", at)
			var kind: int = ev.get("kind", -1)
			if kind >= 0:
				babble(kind, at, 4, "grumble", 2.0)


func _complain(cr: Creature, why: String, pos: Vector3) -> void:
	if not cr:
		return
	if why == "strike":
		if cr.kind == Defs.Creature.TROLL:
			play_at("strike_chant", pos)
		else:
			babble(cr.kind, pos, 4, "grumble", 2.0)
		return
	if cr.kind == Defs.Creature.HELLHOUND:
		play_at("hound_growl" if why in ["grumpy", "unpaid"] else "hound_bark", pos)
		return
	babble(cr.kind, pos, randi_range(4, 7), "grumble")


func _on_room(ev: Dictionary) -> void:
	var g := client.state.grid
	var p: Vector2i = ev["p"]
	var i := g.idx(p)
	if i >= _room_cache.size():
		return
	var old_room := _room_cache[i]
	var old_val := _room_val_cache[i]
	var new_room: int = ev["r"]
	var new_val: int = ev["v"]
	_room_cache[i] = new_room
	_room_val_cache[i] = new_val
	if new_room == Defs.Room.NONE and old_room in Defs.BUILDABLE_ROOMS:
		play_at("sell", _tile_pos(p))
	elif new_room == Defs.Room.BREAK_ROOM and old_room == Defs.Room.BREAK_ROOM and new_val < old_val:
		play_at("vending", _tile_pos(p))


func _on_move(ev: Dictionary) -> void:
	var cr := client.state.get_creature(ev.get("id", -1))
	if not cr:
		return
	var pos := _creature_pos(cr.id, _tile_pos(ev["to"])) + Vector3(0, -0.9, 0)
	if cr.kind == Defs.Creature.TROLL or cr.kind == Defs.Creature.MINOTAUR or cr.kind == Defs.Creature.ARCHANGEL:
		play_at("step_heavy", pos)
	elif cr.kind == Defs.Creature.PALADIN:
		play_at("step_armor", pos)
	elif cr.kind == Defs.Creature.HELLHOUND:
		play_at("step", pos, 1.0, 0.8)
	else:
		play_at("step", pos)


func _on_notice(text: String) -> void:
	if not _ready_state:
		return
	if text.contains("Everyone got paid"):
		play_2d("payday")
	elif text.contains("could not be paid"):
		play_2d("payday_unpaid")
	elif _is_refusal(text):
		play_2d("ui_error")
	else:
		play_2d("ui_notify")


## A narrator line was triggered for you: trouble means battle music.
func _on_announce(key: String) -> void:
	if _ready_state and key in BATTLE_KEYS:
		battle()


## Enemy staff spotted fighting yours or inside your territory: a short 2D alarm stinger.
func _on_alert(key: String, _at: int) -> void:
	if _ready_state and key in ALARM_KEYS:
		play_2d("enemy_alarm")
		battle()


## Notices that answer a player command with "no".
static func _is_refusal(text: String) -> bool:
	for k in ["Not enough", "can only", "only be", "Rooms go on", "denied", "too much", "hand is full"]:
		if text.contains(k):
			return true
	return false


# --- Listener ------------------------------------------------------------------------


## The listener hovers above the point the camera looks at, facing like the camera, so what is
## in the middle of the screen is loudest and zooming out pushes everything further away.
func _update_listener() -> void:
	if not world or not world.rig or not world.rig.camera:
		return
	var cam := world.rig.camera
	var origin := cam.global_position
	var fwd := -cam.global_transform.basis.z
	var ground := origin + fwd * 30.0
	if fwd.y < -0.05:
		ground = origin + fwd * ((origin.y - 1.0) / -fwd.y)
	var height := clampf(origin.distance_to(ground) * 0.3, 6.0, 26.0)
	listener.global_transform = Transform3D(cam.global_transform.basis, ground + Vector3(0, height, 0))
	if not listener.is_current():
		listener.make_current()


# --- Music -----------------------------------------------------------------------------


## Crossfade the two music players to `stream`.
func _crossfade(stream: AudioStream, fade: float) -> void:
	if _music_tween:
		_music_tween.kill()
	var outgoing := _music[_music_cur]
	_music_cur = 1 - _music_cur
	var incoming := _music[_music_cur]
	incoming.stop()
	incoming.stream = stream
	incoming.volume_db = -60.0
	incoming.play()
	_music_tween = create_tween().set_parallel(true)
	_music_tween.tween_property(incoming, "volume_db", MUSIC_DB, fade).set_trans(Tween.TRANS_SINE)
	if outgoing.playing:
		_music_tween.tween_property(outgoing, "volume_db", -60.0, fade).set_trans(Tween.TRANS_SINE)
		_music_tween.chain().tween_callback(outgoing.stop)


func _start_music(idx: int) -> void:
	music_mode = "calm"
	_music_idx = idx % _music_streams.size()
	var stream := _music_streams[_music_idx]
	_crossfade(stream, MUSIC_FADE)
	var length := stream.get_length()
	_music_until = _now + length * (MUSIC_LOOPS if length < 90.0 else 1) - MUSIC_FADE


## Something is happening to you (a fight, a raid, an audit, the Boss under attack): switch to
## the battle loop, or keep it going `hold` seconds longer.
func battle(hold: float = BATTLE_HOLD) -> void:
	if _game_over or not _battle_stream:
		return
	_battle_until = maxf(_battle_until, _now + hold)
	if music_mode == "calm":
		music_mode = "battle"
		_crossfade(_battle_stream, BATTLE_FADE)


## The match is over for you: the victory or defeat stinger, then the playlist resumes.
func stinger(won: bool) -> void:
	if _game_over:
		return
	_game_over = true
	var stream := SoundBank.load_loop(SoundBank.MUSIC_VICTORY if won else SoundBank.MUSIC_DEFEAT, false)
	if not stream:
		return
	music_mode = "stinger"
	if _music_tween:
		_music_tween.kill()
	_music_tween = create_tween().set_parallel(true)
	for m in _music:
		if m.playing:
			_music_tween.tween_property(m, "volume_db", -60.0, 0.8)
	_music_tween.chain().tween_callback(func() -> void:
		for m in _music:
			m.stop())
	_stinger.stream = stream
	_stinger.volume_db = MUSIC_DB + 3.0
	_stinger.play()
	_resume_at = _now + stream.get_length() + 3.0


func _update_music(_delta: float) -> void:
	if _music_streams.is_empty():
		return
	match music_mode:
		"calm":
			if _now >= _music_until and _music_until > 0.0:
				_start_music(_music_idx + 1)
		"battle":
			if _now >= _battle_until:
				_start_music(_music_idx + 1)
		"stinger":
			if _now >= _resume_at:
				_start_music(_music_idx + 1)


# --- Ambience: lava and hearts ----------------------------------------------------------


func _collect_lava() -> void:
	_lava_tiles.clear()
	var g := client.state.grid
	for i in g.kind.size():
		if g.kind[i] == Defs.Tile.LAVA:
			_lava_tiles.append(TerrainMesher.tile_center(g, g.pos(i)) + Vector3(0, 0.3, 0))


## The lava emitters follow the lava closest to the listener (a few, spread apart).
func _pick_lava_targets() -> void:
	_lava_targets.clear()
	if _lava_tiles.is_empty():
		return
	var lp := listener.global_position
	var near: Array = []
	for t in _lava_tiles:
		var d := t.distance_squared_to(lp)
		if d < 60.0 * 60.0:
			near.append([d, t])
	near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for e in near:
		var t: Vector3 = e[1]
		var ok := true
		for o: Vector3 in _lava_targets:
			if o.distance_to(t) < LAVA_SPACING:
				ok = false
				break
		if ok:
			_lava_targets.append(t)
			if _lava_targets.size() >= LAVA_EMITTERS:
				break


func _move_lava(delta: float) -> void:
	for i in _lava.size():
		var p := _lava[i]
		if not p.stream:
			continue
		if i < _lava_targets.size():
			var target: Vector3 = _lava_targets[i]
			if not p.playing:
				p.global_position = target
				p.play(randf() * p.stream.get_length())
			else:
				p.global_position = p.global_position.lerp(target, minf(1.0, delta * 2.0))
		elif p.playing:
			p.stop()


## The Boss's corner office hums and ticks at every Heart tile (it replaced the heartbeat).
func _build_offices() -> void:
	for h in _offices:
		h.queue_free()
	_offices.clear()
	var stream := SoundBank.load_loop(SoundBank.AMB_OFFICE)
	if not stream:
		return
	for f in client.state.factions:
		var p := AudioStreamPlayer3D.new()
		p.bus = "Ambience"
		p.stream = stream
		p.unit_size = 8.0
		p.max_distance = 45.0
		p.volume_db = -6.0 if f.id == client.faction else -10.0
		p.panning_strength = 0.6
		add_child(p)
		p.global_position = _tile_pos(f.heart, 2.0)
		p.play(randf() * stream.get_length())
		_offices.append(p)


# --- The Boss ---------------------------------------------------------------------------


func _boss_awake(f: int) -> bool:
	return _now < float(_boss_awake_until.get(f, -100.0))


## The Boss hit (FX heart_hit), woken (boss_wake, from the sim) or fired (keeper_defeated).
func _on_boss_fx(fx_name: String, ev: Dictionary, p: Vector2i) -> void:
	var f: int = ev.get("f", -1)
	var fac := client.state.factions[f] if f >= 0 and f < client.state.factions.size() else null
	var desk := _tile_pos(fac.heart if fac else p, 3.0)
	match fx_name:
		"heart_hit":
			play_at("heart_hit", desk)
			if not _boss_awake(f):
				play_at("boss_wake", desk)
				later(0.5, play_at.bind("phone_ring", desk + Vector3(1.5, -1.0, 0), 0.0, 1.0, false))
			elif randf() < 0.35:
				play_at("boss_hurt", desk)
			_boss_awake_until[f] = _now + BOSS_SLEEP_AFTER
			if f == client.faction:
				battle()
		"boss_wake":
			if not _boss_awake(f):
				play_at("boss_wake", desk)
				later(0.5, play_at.bind("phone_ring", desk + Vector3(1.5, -1.0, 0), 0.0, 1.0, false))
			_boss_awake_until[f] = _now + BOSS_SLEEP_AFTER
		"keeper_defeated":
			later(0.4, play_at.bind("boss_defeated", desk, 0.0, 1.0, false))


## The nearest sleeping Boss snores.
func _boss_snores() -> void:
	var best := INF
	var at := Vector3.ZERO
	for f in client.state.factions:
		if not f.alive or _boss_awake(f.id):
			continue
		var boss: BossView = world.props.boss_of(f.id) if world and world.props else null
		if boss and not boss.is_asleep():
			continue
		var pos := _tile_pos(f.heart, 3.5)
		var d := pos.distance_to(listener.global_position)
		if d < best:
			best = d
			at = pos
	if best < INF:
		play_at("boss_snore", at)


# --- A living office ------------------------------------------------------------------------


## Every few seconds: a snore from someone asleep nearby, or a bit of chatter or a bark.
func _ambient_life() -> void:
	var lp := listener.global_position
	var sleepers: Array = []
	var awake: Array = []
	for c: Creature in client.state.creatures.values():
		if c.state == Defs.CState.HELD:
			continue
		var pos := _creature_pos(c.id, _tile_pos(c.tile))
		if pos.distance_to(lp) > 40.0:
			continue
		if c.state == Defs.CState.SLEEP:
			sleepers.append([c, pos])
		elif c.state in [Defs.CState.IDLE, Defs.CState.WALK, Defs.CState.WORK]:
			awake.append([c, pos])
	if not sleepers.is_empty() and randf() < 0.7:
		var s: Array = sleepers.pick_random()
		play_at("snore", s[1], 0.0, 0.95 if (s[0] as Creature).kind == Defs.Creature.TROLL else 1.05)
	if not awake.is_empty() and randf() < 0.25:
		var a: Array = awake.pick_random()
		var c: Creature = a[0]
		if c.kind == Defs.Creature.HELLHOUND:
			play_at("hound_bark", a[1], -3.0)
		else:
			babble(c.kind, a[1], randi_range(2, 3), "chat", -7.0)


# --- UI clicks ------------------------------------------------------------------------------


func _on_node_added(n: Node) -> void:
	_hook_control(n)


func _hook_ui(n: Node) -> void:
	_hook_control(n)
	for c in n.get_children():
		_hook_ui(c)


func _hook_control(n: Node) -> void:
	if n is BaseButton:
		var b := n as BaseButton
		if not b.pressed.is_connected(_ui_click):
			b.pressed.connect(_ui_click)
			b.mouse_entered.connect(_ui_hover.bind(b))
	elif n is TabBar:
		if not (n as TabBar).tab_changed.is_connected(_ui_tab):
			(n as TabBar).tab_changed.connect(_ui_tab)
	elif n is TabContainer:
		if not (n as TabContainer).tab_changed.is_connected(_ui_tab):
			(n as TabContainer).tab_changed.connect(_ui_tab)


func _ui_click() -> void:
	play_2d("ui_click")


func _ui_hover(b: BaseButton) -> void:
	if is_instance_valid(b) and not b.disabled:
		play_2d("ui_hover")


func _ui_tab(_idx: int) -> void:
	play_2d("ui_tab")


# --- Rooms part: room ambience loops -------------------------------------------------------


## Each of SoundBank.ROOM_LOOPS hovers over the nearest tile of its room within earshot (the
## Conference Room murmurs only while a meeting is on).
func _tick_room_loops(delta: float) -> void:
	_room_loop_timer -= delta
	var g := client.state.grid
	if _room_loop_timer <= 0.0:
		_room_loop_timer = 0.6
		var lp := listener.global_position
		var best := {}
		var best_d := {}
		for i in g.room.size():
			var r := g.room[i]
			if not SoundBank.ROOM_LOOPS.has(r):
				continue
			var pos := TerrainMesher.tile_center(g, g.pos(i)) + Vector3(0, 1.5, 0)
			var d := pos.distance_squared_to(lp)
			if d < 45.0 * 45.0 and d < float(best_d.get(r, INF)):
				best_d[r] = d
				best[r] = pos
		if RoomRules.meeting_on(client.state.tick) == false:
			best.erase(Defs.Room.CONFERENCE)
		for r: int in SoundBank.ROOM_LOOPS:
			var p: AudioStreamPlayer3D = _room_loops.get(r)
			if not best.has(r):
				if p and p.playing:
					p.stop()
				continue
			if not p:
				var spec: Array = SoundBank.ROOM_LOOPS[r]
				p = AudioStreamPlayer3D.new()
				p.bus = "Ambience"
				p.stream = SoundBank.load_loop(spec[0])
				p.volume_db = spec[1]
				p.unit_size = 8.0
				p.max_distance = 45.0
				add_child(p)
				_room_loops[r] = p
			if not p.stream:
				continue
			p.set_meta("target", best[r])
			if not p.playing:
				p.global_position = best[r]
				p.play(randf() * p.stream.get_length())
	for p: AudioStreamPlayer3D in _room_loops.values():
		if p.playing and p.has_meta("target"):
			p.global_position = p.global_position.lerp(p.get_meta("target"), minf(1.0, delta * 2.0))


# --- COMBAT: weightier hits, wind-ups, knock-outs, drops, battle spells, rival calls ------------

## Sounds for COMBAT's FX. Strikes get an impact by the attacker's weight class on top of their
## own sound (the caller carries on with it); the rest are handled here (true).
func _combat_fx(fx_name: String, ev: Dictionary) -> bool:
	var g := client.state.grid
	var p: Vector2i = ev.get("p", Vector2i(-1, -1))
	var id := int(ev.get("id", -1))
	match fx_name:
		"strike":
			var a := client.state.get_creature(id)
			if a and g.in_bounds(p) and not bool(ev.get("ranged", false)):
				var w := Defs.weight(a.kind)
				var pos := _creature_pos(int(ev.get("victim", -1)), _tile_pos(p))
				play_at(SoundBank.COMBAT_HITS[w], pos, 2.0 if bool(ev.get("flank", false)) else 0.0)
				if w < 2 and randf() < 0.35:
					play_at("swing_whoosh", _creature_pos(id, pos))
			return false
		"windup":
			if g.in_bounds(p):
				play_at("windup_heavy", _creature_pos(id, _tile_pos(p)))
			return true
		"down":
			var c := client.state.get_creature(id)
			var near := g.in_bounds(p) and listener != null and listener.global_position.distance_to(_tile_pos(p)) < 40.0
			if (c and c.faction == client.faction) or near:
				later(0.15, play_2d.bind("ko_bell", -4.0, 1.0))
			return false
		"drop_splash":
			if g.in_bounds(p):
				play_at("drop_slam", _tile_pos(p))
				battle()
			return true
		"team_building", "mandatory_fun", "retreat":
			if g.in_bounds(p):
				play_at("spell_" + fx_name, _tile_pos(p))
			return true
		"taunt":
			if int(ev.get("to", -1)) == client.faction:
				play_2d("rival_call")
			return true
	return false
