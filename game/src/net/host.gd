class_name Host
extends Node
## Authoritative host. Owns the Simulation, ticks it at a fixed rate, receives
## commands from peers and broadcasts each tick's events to all of them.
##
## Peers are abstract: anything that registers a send Callable via add_peer().
## LocalLink (single player) and EnetServerLink (LAN) both plug in here.

signal ticked(tick: int)

## Send a state hash every this many ticks so clients can detect desyncs.
const HASH_INTERVAL := 100

var sim: Simulation
## When false the host only ticks when step_once() is called (tests).
var auto_tick := true
var speed := 1.0

## peer_id -> {"send": Callable, "faction": int}
var _peers: Dictionary = {}
var _accum := 0.0
## Factions handed out to peers, in join order.
var _free_factions: Array[int] = []
## KeeperAI difficulty for keepers without a player (-1: they stay idle).
var ai_level := -1


## human_slots: factions players can take. With ai >= 0 (KeeperAI.Level) the computer runs every
## keeper nobody plays, including a LAN slot until someone joins (and again if they leave).
## Heroes (audits) only ever invade the human slots: AI rivals are never audited.
func setup(initial_state: GameState, human_slots: Array[int], ai: int = -1) -> void:
	sim = Simulation.new(initial_state)
	ai_level = ai
	_free_factions = human_slots.duplicate()
	if ai >= 0:
		for f in sim.state.factions.size():
			sim.set_keeper_ai(f, ai)
	sim.heroes.targets = human_slots.duplicate()


func add_peer(peer_id: int, send: Callable) -> int:
	var faction: int = _free_factions.pop_front() if not _free_factions.is_empty() else Defs.NO_FACTION
	_peers[peer_id] = {"send": send, "faction": faction}
	if faction >= 0 and ai_level >= 0:
		sim.set_keeper_ai(faction, -1)
	send.call({"m": "welcome", "faction": faction, "snapshot": sim.state.to_dict()})
	print("Host: peer %d joined as faction %d" % [peer_id, faction])
	return faction


func remove_peer(peer_id: int) -> void:
	var p: Dictionary = _peers.get(peer_id, {})
	if p.is_empty():
		return
	if p["faction"] >= 0:
		_free_factions.push_front(p["faction"])
		if ai_level >= 0 and sim.state.factions[p["faction"]].alive:
			sim.set_keeper_ai(p["faction"], ai_level)
	_peers.erase(peer_id)
	print("Host: peer %d left" % peer_id)


func on_message(peer_id: int, msg: Variant) -> void:
	if typeof(msg) != TYPE_DICTIONARY or not _peers.has(peer_id):
		return
	match msg.get("m", ""):
		"cmd":
			var cmd: Variant = msg.get("c")
			var faction: int = _peers[peer_id]["faction"]
			if typeof(cmd) == TYPE_DICTIONARY and faction >= 0:
				sim.queue_command(faction, cmd)


func _process(delta: float) -> void:
	if not auto_tick or not sim:
		return
	_accum += delta * speed
	var steps := 0
	# Catch up at most 5 ticks a frame (times the game speed, so 3x keeps up at low frame rates).
	var cap := 5 * maxi(1, ceili(speed))
	while _accum >= Defs.TICK_DT and steps < cap:
		_accum -= Defs.TICK_DT
		step_once()
		steps += 1
	if steps == cap:
		_accum = 0.0


func step_once() -> void:
	var events := sim.step()
	var msg := {"m": "tick", "t": sim.state.tick, "ev": events}
	if sim.state.tick % HASH_INTERVAL == 0:
		msg["h"] = sim.state.compute_hash()
	for p in _peers.values():
		p["send"].call(msg)
	for n in sim.take_notices():
		for p in _peers.values():
			if p["faction"] == n["f"]:
				p["send"].call({"m": "notice", "text": n["text"], "say": n.get("say", ""), "at": n.get("at", -1)})
	ticked.emit(sim.state.tick)
