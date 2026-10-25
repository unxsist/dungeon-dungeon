class_name LocalLink
extends RefCounted
## In-process link between a Host and a Client (single player, tests).
## Every message is serialized to bytes and back, exactly like a real network
## link, so nothing can accidentally share references across the boundary.

var host: Host
var client: Client
var peer_id := 1


func _init(h: Host, c: Client, id: int = 1) -> void:
	host = h
	client = c
	peer_id = id
	client.connect_transport(_client_to_host)
	host.add_peer(peer_id, _host_to_client)


func _client_to_host(msg: Dictionary) -> void:
	host.on_message(peer_id, bytes_to_var(var_to_bytes(msg)))


func _host_to_client(msg: Dictionary) -> void:
	client.on_message(bytes_to_var(var_to_bytes(msg)))
