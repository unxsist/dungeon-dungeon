class_name AudioDirector
extends Node3D
## Sound for the whole game: listens to the client mirror (FX events, hand, rooms, notices) and
## plays positional sounds at the event tile, plus music, ambience and UI clicks.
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
const MUSIC_LOOPS := 2
const MUSIC_FADE := 4.0
## 3D attenuation: full volume within UNIT_SIZE of the listener, silent beyond the max distance.
const UNIT_SIZE := 14.0
const MAX_DISTANCE := 75.0
## The heart model's pulse (props.gd): pow(max(sin(t * 2.6), 0), 8). Its loop holds two beats
## with the "lub" at 0.02 s, which should land just before the visual peak at t = PI / 2 / 2.6.
const HEART_PERIOD := TAU / 2.6
const HEART_PHASE := PI / 2.0 / 2.6 - 0.07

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
var _music_streams: Array[AudioStream] = []
var _music_idx := 0
var _music_until := 0.0
var _ambience: AudioStreamPlayer
var _lava: Array[AudioStreamPlayer3D] = []
var _lava_tiles: Array[Vector3] = []
var _lava_targets: Array = []
var _lava_timer := 0.0
var _hearts: Array[AudioStreamPlayer3D] = []
var _heart_sync_timer := 0.0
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


static func save_settings() -> void:
	var cfg := ConfigFile.new()
	for b in ["Master"] + BUSES:
		cfg.set_value("volume", b, get_volume(b))
	cfg.save(SETTINGS_PATH)


static func load_settings() -> void:
	var cfg := ConfigFile.new()
	var ok := cfg.load(SETTINGS_PATH) == OK
	for b in ["Master"] + BUSES:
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
	_heart_sync_timer -= delta
	if _heart_sync_timer <= 0.0:
		_heart_sync_timer = 4.0
		_sync_hearts()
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
	_build_hearts()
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
	"heart_hit": [["heart_hit", 0.0, 1.0]], "hero_arrive": [["hero_arrive", 0.0, 1.0]],
}
## The sound a firing trap makes, per Defs.Trap.
const TRAP_FIRE := {
	Defs.Trap.RED_TAPE: "trap_red_tape", Defs.Trap.SHREDDER: "trap_shredder", Defs.Trap.ALARM: "trap_alarm",
}


func _on_fx(ev: Dictionary) -> void:
	var g := client.state.grid
	var fx_name := String(ev["fx"])
	if GLOBAL_FX.has(fx_name):
		var gl: Array = GLOBAL_FX[fx_name]
		play_2d(gl[0], gl[1], gl[2])
		return
	if fx_name == "raid":
		if client.faction in [int(ev.get("f", -1)), int(ev.get("target", -1))]:
			play_2d("raid")
		return
	var p: Vector2i = ev.get("p", Vector2i(-1, -1))
	if not g.in_bounds(p):
		return
	if fx_name == "trap_fire":
		play_at(String(TRAP_FIRE.get(int(ev.get("k", -1)), "trap_shredder")), _tile_pos(p))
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
	if cr.kind == Defs.Creature.TROLL:
		play_at("step_heavy", pos)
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


func _start_music(idx: int) -> void:
	_music_idx = idx % _music_streams.size()
	var stream := _music_streams[_music_idx]
	var incoming := _music[0] if not _music[0].playing else _music[1]
	var outgoing := _music[1] if incoming == _music[0] else _music[0]
	incoming.stream = stream
	incoming.volume_db = -60.0
	incoming.play()
	var tw := create_tween().set_parallel(true)
	tw.tween_property(incoming, "volume_db", MUSIC_DB, MUSIC_FADE).set_trans(Tween.TRANS_SINE)
	if outgoing.playing:
		tw.tween_property(outgoing, "volume_db", -60.0, MUSIC_FADE).set_trans(Tween.TRANS_SINE)
		tw.chain().tween_callback(outgoing.stop)
	_music_until = _now + stream.get_length() * MUSIC_LOOPS


func _update_music(_delta: float) -> void:
	if _music_streams.size() > 1 and _now >= _music_until and _music_until > 0.0:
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


func _build_hearts() -> void:
	for h in _hearts:
		h.queue_free()
	_hearts.clear()
	var stream := SoundBank.load_loop(SoundBank.AMB_HEART)
	if not stream:
		return
	for f in client.state.factions:
		var p := AudioStreamPlayer3D.new()
		p.bus = "Ambience"
		p.stream = stream
		p.unit_size = 9.0
		p.max_distance = 55.0
		p.volume_db = -7.0 if f.id == client.faction else -11.0
		p.panning_strength = 0.6
		add_child(p)
		p.global_position = _tile_pos(f.heart, 2.0)
		_hearts.append(p)
	_sync_hearts()


## Keep the heartbeat on the heart model's visual pulse (re-seeks if it drifted).
func _sync_hearts() -> void:
	if _hearts.is_empty():
		return
	var t: Variant = world.props.get("_t") if world and world.props else null
	var vt: float = float(t) if t != null else _now
	var loop_len := _hearts[0].stream.get_length()
	var want := fposmod(vt - HEART_PHASE + 0.02, loop_len)
	for h in _hearts:
		if not h.playing:
			h.play(want)
			continue
		var at := h.get_playback_position()
		var drift := absf(at - want)
		if minf(drift, loop_len - drift) > 0.06:
			h.seek(want)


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
