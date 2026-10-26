class_name Narrator
extends Node
## Head Office: the narrator who reads out what matters ("Your Heart is under attack!").
##
## Lines are ElevenLabs voice takes in res://assets/audio/voice/<key>_<n>.ogg (generated). Keys come from Client.announce (the `say` key of a sim notice)
## plus "welcome" when a match starts. One line at a time on the Voice bus, which ducks Music and
## Ambience. Each key has a cooldown; a queued line goes stale after a few seconds, and urgent
## keys jump the queue.

const VOICE_DIR := "res://assets/audio/voice/"
## key: [cooldown seconds, priority (higher speaks first, 3+ cuts in)]
const LINES := {
	"welcome": [999.0, 1],
	"defeat": [999.0, 4], "victory": [999.0, 4], "keeper_defeated": [20.0, 3],
	"heart": [25.0, 3], "raided": [30.0, 3], "wave": [20.0, 3], "wave_warning": [20.0, 2],
	"wave_cleared": [20.0, 2], "payday_paid": [20.0, 1], "payday_unpaid": [20.0, 2],
	"strike": [60.0, 2], "quit": [45.0, 2], "killed": [30.0, 2], "down": [30.0, 2],
	"spell_unlocked": [10.0, 1], "crafted": [90.0, 0], "alarm": [30.0, 2], "trap_broken": [40.0, 1],
	"meeting": [30.0, 1], "hero_defeated": [60.0, 0], "joined": [75.0, 0], "complain": [120.0, 0],
	"no_gold": [12.0, 1], "no_souls": [12.0, 1], "no_bed": [90.0, 1], "no_food": [90.0, 1],
	"no_lair": [120.0, 1], "no_rooms": [120.0, 1], "treasury_full": [90.0, 1], "hand_full": [15.0, 0],
	"cooldown": [15.0, 0],
}
const STALE := 6.0  # seconds a queued line may wait
const GAP := 0.6  # silence between two lines

var client: Client
var _player: AudioStreamPlayer
var _takes := {}  # key -> Array[AudioStream]
var _last_take := {}
var _last_said := {}  # key -> time
var _queue: Array = []  # [{key, at, prio}]
var _current := ""
var _now := 0.0
var _idle_at := 0.0
var said: Array[String] = []  # every key spoken (tests)


func setup(c: Client) -> void:
	client = c
	client.announce.connect(say)
	if client.is_ready():
		_welcome()
	else:
		client.snapshot_loaded.connect(_welcome, CONNECT_ONE_SHOT)


func _ready() -> void:
	_player = AudioStreamPlayer.new()
	_player.bus = "Voice"
	add_child(_player)
	_player.finished.connect(func() -> void:
		_current = ""
		_idle_at = _now + GAP)


func _welcome() -> void:
	if client.state.tick < Defs.TICK_RATE * 10:
		say("welcome")


## Queue a line (ignored if the key has no takes or is cooling down).
func say(key: String) -> void:
	if not LINES.has(key) or takes(key).is_empty():
		return
	var spec: Array = LINES[key]
	if _now - float(_last_said.get(key, -INF)) < float(spec[0]):
		return
	for q in _queue:
		if q["key"] == key:
			return
	var prio := int(spec[1])
	_queue.append({"key": key, "at": _now, "prio": prio})
	_queue.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a["prio"] > b["prio"] or (a["prio"] == b["prio"] and a["at"] < b["at"]))
	# Urgent news cuts a chatty line short.
	if _player.playing and prio >= 3 and int(LINES.get(_current, [0, 0])[1]) < 3:
		_player.stop()
		_current = ""
		_idle_at = _now + 0.2


func takes(key: String) -> Array:
	if _takes.has(key):
		return _takes[key]
	var out: Array = []
	var n := 1
	while ResourceLoader.exists("%s%s_%d.ogg" % [VOICE_DIR, key, n]):
		out.append(load("%s%s_%d.ogg" % [VOICE_DIR, key, n]))
		n += 1
	_takes[key] = out
	return out


func is_speaking() -> bool:
	return _player.playing


func _process(delta: float) -> void:
	_now += delta
	if _player.playing or _now < _idle_at or _queue.is_empty():
		return
	var q: Dictionary = _queue.pop_front()
	while _now - float(q["at"]) > STALE and int(q["prio"]) < 3:
		if _queue.is_empty():
			return
		q = _queue.pop_front()
	_speak(q["key"])


func _speak(key: String) -> void:
	var ts := takes(key)
	var i := randi() % ts.size()
	if ts.size() > 1 and i == int(_last_take.get(key, -1)):
		i = (i + 1) % ts.size()
	_last_take[key] = i
	_last_said[key] = _now
	_current = key
	said.append(key)
	print("Narrator: ", key)
	_player.stream = ts[i]
	_player.play()
