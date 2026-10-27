class_name EnetLinks
extends Node
## LAN transport over ENet. Stand-in until the Steam transport (M2); it plugs into
## Host/Client exactly the way the Steam one will.
##
## Uses the MultiplayerPeer packet API directly (no RPCs), one reliable ordered channel.

const DEFAULT_PORT := 24666
## QA: how long a peer may go without acknowledging before it is dropped (ms; ENet's defaults
## are 5 to 30 s). Building the world from a big mid-match snapshot kept a client's main
## thread busy for 20-30 s on the (virgl, loaded) dev machine; with the defaults the host dropped it.
const TIMEOUT_MIN_MS := 60000
const TIMEOUT_MAX_MS := 120000

## The client lost (or never reached) the host; why, for the player.
signal connection_lost(why: String)

var _peer: ENetMultiplayerPeer
var _host: Host
var _client: Client
var _is_server := false
var _was_connected := false


## Start listening for clients on behalf of a Host.
func start_server(host: Host, port: int = DEFAULT_PORT, max_clients: int = 3) -> Error:
	_host = host
	_is_server = true
	_peer = ENetMultiplayerPeer.new()
	var err := _peer.create_server(port, max_clients)
	if err != OK:
		return err
	_peer.peer_connected.connect(_on_peer_connected)
	_peer.peer_disconnected.connect(_on_peer_disconnected)
	print("EnetLinks: listening on port %d" % port)
	return OK


## Connect a Client to a remote host.
func start_client(client: Client, address: String, port: int = DEFAULT_PORT) -> Error:
	_client = client
	_peer = ENetMultiplayerPeer.new()
	var err := _peer.create_client(address, port)
	if err != OK:
		return err
	_client.connect_transport(_send_to_server)
	_peer.get_peer(1).set_timeout(0, TIMEOUT_MIN_MS, TIMEOUT_MAX_MS)
	print("EnetLinks: connecting to %s:%d" % [address, port])
	return OK


func _process(_delta: float) -> void:
	poll()


func poll() -> void:
	if not _peer:
		return
	_peer.poll()
	if not _is_server:
		# QA: notice a dropped connection once (polling a closed peer errors every frame).
		var status := _peer.get_connection_status()
		if status == MultiplayerPeer.CONNECTION_CONNECTED:
			_was_connected = true
		elif status == MultiplayerPeer.CONNECTION_DISCONNECTED:
			_peer = null
			var why := "Lost the connection to the host." if _was_connected else "Couldn't reach the host."
			push_warning("EnetLinks: " + why)
			connection_lost.emit(why)
			return
	var t0 := Time.get_ticks_msec()
	while _peer and _peer.get_available_packet_count() > 0:
		var from := _peer.get_packet_peer()
		var msg: Variant = bytes_to_var(_peer.get_packet())
		if _is_server:
			_host.on_message(from, msg)
		else:
			_client.on_message(msg)
		# QA: a slow client working through a backlog of ticks keeps acknowledging them (without
		# this, minutes of catching up looked like a dead peer to the host).
		if _peer and Time.get_ticks_msec() - t0 > 100:
			_peer.poll()
			t0 = Time.get_ticks_msec()


func close() -> void:
	if _peer:
		_peer.close()
		_peer = null


func _on_peer_connected(id: int) -> void:
	_peer.get_peer(id).set_timeout(0, TIMEOUT_MIN_MS, TIMEOUT_MAX_MS)
	_host.add_peer(id, func(msg: Dictionary) -> void: _send_to(id, msg))


func _on_peer_disconnected(id: int) -> void:
	_host.remove_peer(id)


func _send_to(id: int, msg: Dictionary) -> void:
	if not _peer:
		return
	_peer.set_target_peer(id)
	_peer.transfer_mode = MultiplayerPeer.TRANSFER_MODE_RELIABLE
	_peer.put_packet(var_to_bytes(msg))


func _send_to_server(msg: Dictionary) -> void:
	_send_to(MultiplayerPeer.TARGET_PEER_SERVER, msg)
