extends Node
## Autoload "Session": wires Host, Client and transports together.
##
## Single player is a host with one local client over a LocalLink. A LAN host is
## the same plus an ENet server; a LAN client has no host at all, only a client
## connected over ENet. The view never knows the difference.
##
## Command line (after `--`): --host, --join=ADDRESS, --seed=N, --size=N, --players=N

var host: Host
var client: Client
var enet: EnetLinks
var local_link: LocalLink


func create_client() -> Client:
	client = Client.new()
	client.name = "Client"
	add_child(client)
	return client


func start_from_cmdline() -> void:
	var args := parse_args()
	var map_seed := int(args.get("seed", randi() % 100000))
	var size := int(args.get("size", 72))
	if args.has("join"):
		join_lan(String(args["join"]), int(args.get("port", EnetLinks.DEFAULT_PORT)))
	elif args.has("host"):
		start_lan_host(map_seed, size, int(args.get("players", 2)), int(args.get("port", EnetLinks.DEFAULT_PORT)))
	else:
		start_singleplayer(map_seed, size)


## Tear down the running session (host, client, LAN link), e.g. to go back to the menu.
func shutdown() -> void:
	if enet:
		enet.close()
		enet.queue_free()
		enet = null
	if host:
		host.queue_free()
		host = null
	if client:
		client.queue_free()
		client = null
	local_link = null


func start_singleplayer(map_seed: int, size: int = 72) -> void:
	# Faction 1 is a rival keeper that does nothing yet (AI arrives in M3).
	_start_host(MapGen.generate(map_seed, size, 2), [0])
	local_link = LocalLink.new(host, client)


func start_lan_host(map_seed: int, size: int, players: int, port: int) -> void:
	var slots: Array[int] = []
	for f in players:
		slots.append(f)
	_start_host(MapGen.generate(map_seed, size, players), slots)
	local_link = LocalLink.new(host, client)
	enet = EnetLinks.new()
	enet.name = "Enet"
	add_child(enet)
	enet.start_server(host, port, players - 1)


func join_lan(address: String, port: int) -> void:
	client.interp_delay = 2.5
	enet = EnetLinks.new()
	enet.name = "Enet"
	add_child(enet)
	enet.start_client(client, address, port)


func _start_host(state: GameState, slots: Array[int]) -> void:
	host = Host.new()
	host.name = "Host"
	add_child(host)
	host.setup(state, slots)
	print("Session: hosting seed %d, %dx%d, %d factions" % [state.map_seed, state.grid.width, state.grid.height, state.factions.size()])


func parse_args() -> Dictionary:
	var out := {}
	for a in OS.get_cmdline_user_args():
		if not a.begins_with("--"):
			continue
		var kv := a.substr(2).split("=", true, 1)
		out[kv[0]] = kv[1] if kv.size() > 1 else true
	return out
