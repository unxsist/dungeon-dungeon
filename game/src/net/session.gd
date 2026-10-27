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

signal speed_changed(speed: float)

var host: Host
var client: Client
var enet: EnetLinks
var local_link: LocalLink
## Settings of the running match (MatchConfig, plus "seed_used"), for "Play again".
var config: Dictionary = {}
## Single player game speed: 0 (paused), 1, 2 or 3 (SPEEDS). The host runs that many ticks per
## tick of real time; the 20 Hz simulation itself never changes.
var speed := 1.0
const SPEEDS: Array[float] = [0.0, 1.0, 2.0, 3.0]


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
	speed = 1.0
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
	var state := MatchConfig.generate(config, map_seed)
	GameSettings.faction_colors(state)
	_start_host(state, [0], MatchConfig.ai_level(config))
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
	var state := MatchConfig.generate(config, map_seed)
	GameSettings.faction_colors(state)
	_start_host(state, slots, MatchConfig.ai_level(config))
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
	enet.connection_lost.connect(_on_connection_lost)
	enet.start_client(client, address, port)


## QA: a LAN client whose host is gone goes back to the main menu and says why (it used to sit on
## the last frame).
func _on_connection_lost(why: String) -> void:
	set_meta("menu_notice", why)
	var main := get_tree().current_scene
	if main and main.has_method("_restart"):
		main.call("_restart", {"mode": "menu"})


func _start_host(state: GameState, slots: Array[int], ai: int) -> void:
	SaveGame.loaded_extra = {}
	host = Host.new()
	host.name = "Host"
	add_child(host)
	host.setup(state, slots, ai)
	host.sim.rivals.configure(String(config.get("rival", "")))  # COMBAT: rival personas (MatchConfig "rival")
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


# --- Save, load and game speed (single player) -----------------------------------

## Pause (0) or speed up the single player match. LAN games always run at 1x.
func set_speed(s: float) -> void:
	if enet or not host:
		s = 1.0
	speed = clampf(s, 0.0, SPEEDS[SPEEDS.size() - 1])
	if host:
		host.speed = speed
	if client:
		client.time_scale = speed
	speed_changed.emit(speed)


## One step along SPEEDS (dir -1 / +1); from paused, faster resumes at 1x.
func step_speed(dir: int) -> void:
	var i := SPEEDS.find(speed)
	if i < 0:
		i = 1
	set_speed(SPEEDS[clampi(i + dir, 0, SPEEDS.size() - 1)])


func toggle_pause() -> void:
	set_speed(1.0 if speed <= 0.0 else 0.0)


## A save of the running single player match (SaveGame format); boot is what started it.
func capture_save(boot: Dictionary) -> Dictionary:
	var hi := {"slots": host.sim.heroes.targets.duplicate() if client.faction < 0 else [client.faction],
		"ai": host.ai_level, "faction": client.faction, "speed": speed}
	return SaveGame.capture(host.sim, hi, config, boot)


## Rebuild a saved match: the same host a new match gets, every host-only field restored, then
## the local client joins (its snapshot is the saved state).
func load_game(data: Dictionary) -> void:
	config = (data.get("config", {}) as Dictionary).duplicate()
	host = Host.new()
	host.name = "Host"
	add_child(host)
	SaveGame.restore_host(host, data)
	var st := host.sim.state
	print("Session: loaded %s at tick %d (seed %d, %dx%d, %d keepers)" % [String(data.get("meta", {}).get("title", "a save")),
		st.tick, st.map_seed, st.grid.width, st.grid.height, st.factions.size()])
	SaveGame.apply_extras(data)
	local_link = LocalLink.new(host, client)
