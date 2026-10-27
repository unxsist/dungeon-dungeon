class_name Client
extends Node
## Client side of a game session. Holds a mirror of the replicated state that is
## only changed by events from the host. The view layer reads from here and sends
## player intent through send_command().

signal snapshot_loaded
## Fired after a tick's events were applied to the mirror.
signal events_applied(events: Array)
signal notice(text: String)
## The narrator line for a notice (Narrator.LINES key), right after its notice.
signal announce(key: String)
## A notice that happened somewhere (tile index `at`), right after its notice. key: the notice's
## narrator key ("" if none).
signal alert(key: String, at: int)
signal desync(tick: int)

var state: GameState
var faction := Defs.NO_FACTION
## Render this many ticks behind the latest received tick, to absorb network jitter.
var interp_delay := 1.0
var desync_count := 0
## Game speed (single player: Session.set_speed), so interpolation keeps pace with the ticks.
var time_scale := 1.0

## Transport hook: Callable(msg: Dictionary)
var _send: Callable
var _last_msg_time := 0.0


func connect_transport(send: Callable) -> void:
	_send = send


func send_command(cmd: Dictionary) -> void:
	if _send.is_valid():
		_send.call({"m": "cmd", "c": cmd})


func is_ready() -> bool:
	return state != null


func my_faction() -> Faction:
	if not state or faction < 0:
		return null
	return state.factions[faction]


## Continuous tick time used for interpolation.
func render_tick() -> float:
	if not state:
		return 0.0
	var since := (Time.get_ticks_msec() / 1000.0 - _last_msg_time) / Defs.TICK_DT * time_scale
	return state.tick + minf(since, 1.5) - interp_delay


func on_message(msg: Variant) -> void:
	if typeof(msg) != TYPE_DICTIONARY:
		return
	match msg.get("m", ""):
		"welcome":
			faction = msg["faction"]
			state = GameState.from_dict(msg["snapshot"])
			_last_msg_time = Time.get_ticks_msec() / 1000.0
			snapshot_loaded.emit()
		"tick":
			if not state:
				return
			var events: Array = msg["ev"]
			for ev in events:
				state.apply(ev)
			state.tick = msg["t"]
			_last_msg_time = Time.get_ticks_msec() / 1000.0
			if msg.has("h") and msg["h"] != state.compute_hash():
				desync_count += 1
				push_error("DESYNC at tick %d" % state.tick)
				desync.emit(state.tick)
			events_applied.emit(events)
		"notice":
			notice.emit(msg["text"])
			if String(msg.get("say", "")) != "":
				announce.emit(String(msg["say"]))
			if int(msg.get("at", -1)) >= 0:
				alert.emit(String(msg.get("say", "")), int(msg["at"]))
