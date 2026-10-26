extends Node
## Autoload "Session": wires Host, Client and transports together.
##
## Single player is a host with one local client over a LocalLink; the other keepers are run
## by KeeperAI. A LAN host is the same plus an ENet server (the AI keeps unfilled slots busy
## until colleagues join); a LAN client has no host at all, only a client connected over ENet.
## The view never knows the difference.
##
## Command line (after `--`): --host, --join=ADDRESS, --port=N, and the match settings
## (MatchConfig): --players=N (keepers, 2-4), --ai=easy|normal|hard, --size=small|medium|large|N,
## --seed=N, --no-heroes. --warmup=SECONDS runs the match (every keeper on AI) before you join.

var host: Host
var client: Client
var enet: EnetLinks
var local_link: LocalLink
## Settings of the running match (MatchConfig, plus "seed_used"), for "Play again".
var config: Dictionary = {}


func create_client() -> Client:
	client = Client.new()
	client.name = "Client"
	add_child(client)
	return client


func start_from_cmdline() -> void:
	var args := parse_args()
	var cfg := MatchConfig.from_args(args)
	if args.has("warmup"):
		cfg["warmup"] = int(float(args["warmup"]) * Defs.TICK_RATE)
	elif String(args.get("scenario", "")) == "rival":
		# The rival's base after a while: everyone plays on AI, then you take over.
		cfg["warmup"] = 9 * 60 * Defs.TICK_RATE
	if args.has("join"):
		join_lan(String(args["join"]), int(args.get("port", EnetLinks.DEFAULT_PORT)))
	elif args.has("host"):
		start_lan_host(cfg, int(args.get("port", EnetLinks.DEFAULT_PORT)))
	else:
		start_singleplayer(cfg)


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


## A match against AI keepers (MatchConfig dictionary; missing keys use the defaults).
func start_singleplayer(cfg: Dictionary = {}) -> void:
	config = MatchConfig.normalized(cfg)
	var map_seed := MatchConfig.pick_seed(config)
	config["seed_used"] = map_seed
	_start_host(MatchConfig.generate(config, map_seed), [0], MatchConfig.ai_level(config))
	_warmup(int(cfg.get("warmup", 0)))
	local_link = LocalLink.new(host, client)


## A LAN match: cfg["keepers"] slots for players; the AI runs the ones nobody has taken.
func start_lan_host(cfg: Dictionary, port: int) -> void:
	config = MatchConfig.normalized(cfg)
	var map_seed := MatchConfig.pick_seed(config)
	config["seed_used"] = map_seed
	var players := int(config["keepers"])
	var slots: Array[int] = []
	for f in players:
		slots.append(f)
	_start_host(MatchConfig.generate(config, map_seed), slots, MatchConfig.ai_level(config))
	_warmup(int(cfg.get("warmup", 0)))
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


func _start_host(state: GameState, slots: Array[int], ai: int) -> void:
	host = Host.new()
	host.name = "Host"
	add_child(host)
	host.setup(state, slots, ai)
	print("Session: hosting seed %d, %dx%d, %d keepers, AI %s, heroes %s" % [state.map_seed, state.grid.width,
		state.grid.height, state.factions.size(), KeeperAI.LEVEL_NAMES[ai] if ai >= 0 else "off", state.next_wave >= 0])


## Run the match for a while before anyone joins (dev screenshots): your keeper plays on AI
## too, and the snapshot you get on joining has it all.
func _warmup(ticks: int) -> void:
	if ticks <= 0:
		return
	host.sim.set_keeper_ai(0, maxi(host.ai_level, KeeperAI.Level.NORMAL))
	var t0 := Time.get_ticks_msec()
	for i in ticks:
		host.step_once()
	print("Session: warmed up %d ticks in %d ms" % [ticks, Time.get_ticks_msec() - t0])


func parse_args() -> Dictionary:
	var out := {}
	for a in OS.get_cmdline_user_args():
		if not a.begins_with("--"):
			continue
		var kv := a.substr(2).split("=", true, 1)
		out[kv[0]] = kv[1] if kv.size() > 1 else true
	return out
