class_name MatchConfig
extends RefCounted
## Settings of a new match, as a plain dictionary (it travels in Session's boot meta):
##   {"size": "small"|"medium"|"large" (or a tile count), "keepers": 2-4, "ai": "easy"|"normal"|"hard",
##    "seed": int (-1: random), "heroes": bool, "fog": bool (fog of war), "events": bool (corporate events)}
## Built by the New Game / Host LAN dialogs or from command-line flags (--size, --players,
## --ai, --seed, --no-heroes, --no-fog, --no-events). Skirmish maps get points of interest (MapGen.place_pois).
## Campaign: {"mission": n} (1-based, Campaign.MISSIONS; --mission=N) plays that hand-made level
## (LevelLoader) instead of a generated map; its keepers, AI levels and audits come from the level.
## Replayability: "layout": a MapGen.LAYOUTS id or "random" (--layout=ID), "mutators": Mutators ids
## (--mutators=a,b), and {"challenge": id} (--challenge=ID) plays a challenge level (Challenges).

const SIZES := {"small": 56, "medium": 72, "large": 96}
const SIZE_TITLES := {"small": "Small", "medium": "Medium", "large": "Large"}


static func defaults() -> Dictionary:
	# COMBAT: "rival": "" (random) or rival personas for the AI keepers (Rivals.PERSONAS, comma list).
	return {"size": "medium", "keepers": 2, "ai": "normal", "seed": -1, "heroes": true, "fog": true, "events": true,
		"layout": MapGen.CLASSIC, "mutators": [], "rival": ""}


## Map edge in tiles for a size name or number.
static func map_size(v: Variant) -> int:
	var s := str(v).to_lower()
	if SIZES.has(s):
		return SIZES[s]
	return clampi(int(s), 40, 128) if s.is_valid_int() else SIZES["medium"]


static func from_args(args: Dictionary) -> Dictionary:
	var cfg := defaults()
	if args.has("size"):
		cfg["size"] = String(args["size"])
	if args.has("players"):
		cfg["keepers"] = clampi(int(args["players"]), 1, Defs.MAX_FACTIONS)
	if args.has("ai"):
		cfg["ai"] = String(args["ai"])
	if args.has("seed"):
		cfg["seed"] = int(args["seed"])
	if args.has("no-heroes"):
		cfg["heroes"] = false
	if args.has("mission"):
		cfg["mission"] = int(args["mission"])
	if args.has("no-fog"):
		cfg["fog"] = false
	if args.has("no-events"):
		cfg["events"] = false
	if args.has("layout"):
		cfg["layout"] = String(args["layout"])
	if args.has("mutators"):
		cfg["mutators"] = Mutators.normalized(Array(String(args["mutators"]).split(",")))
	if args.has("challenge"):
		cfg["challenge"] = String(args["challenge"])
	if args.has("no-drama") or args.has("no-requests"):
		cfg["drama" if args.has("no-drama") else "requests"] = false  # DRAMA
	if args.has("rival"):
		cfg["rival"] = String(args["rival"])  # COMBAT
	return cfg


## Merge known keys of d over the defaults.
static func normalized(d: Dictionary) -> Dictionary:
	var cfg := defaults()
	for k in cfg:
		if d.has(k):
			cfg[k] = d[k]
	cfg["keepers"] = clampi(int(cfg["keepers"]), 1, Defs.MAX_FACTIONS)
	if int(d.get("mission", 0)) > 0:
		cfg["mission"] = int(d["mission"])
	cfg["mutators"] = Mutators.normalized(cfg["mutators"])
	if String(d.get("challenge", "")) != "":
		cfg["challenge"] = String(d["challenge"])
	for k in ["drama", "requests"]:  # DRAMA: office drama and Head Office requests (on unless false)
		if d.has(k):
			cfg[k] = bool(d[k])
	return cfg


## The seed to use: the configured one, or a random one.
static func pick_seed(cfg: Dictionary) -> int:
	var s := int(cfg.get("seed", -1))
	return s if s >= 0 else randi() % 100000


## AI difficulty (KeeperAI.Level) of the configuration.
static func ai_level(cfg: Dictionary) -> int:
	return KeeperAI.level_from_name(String(cfg.get("ai", "normal")))


## Generate the map for a configuration and seed.
static func generate(cfg_in: Dictionary, map_seed: int) -> GameState:
	if String(cfg_in.get("challenge", "")) != "":
		return Challenges.state(String(cfg_in["challenge"]))
	if int(cfg_in.get("mission", 0)) > 0:
		return mission_state(int(cfg_in["mission"]))
	# Mutators may change the settings themselves (a bigger site, fog, audits on).
	var cfg := Mutators.adjust_config(cfg_in)
	var layout := MapGen.pick_layout(String(cfg.get("layout", MapGen.CLASSIC)), map_seed)
	var s := MapGen.generate(map_seed, map_size(cfg.get("size", "medium")), int(cfg.get("keepers", 2)), layout)
	s.layout = layout
	if not bool(cfg.get("heroes", true)):
		s.next_wave = -1
	# --- Explore: points of interest, fog of war, corporate events.
	MapGen.place_pois(s)
	if layout != MapGen.CLASSIC:
		MapGen.link_up(s)
	Mutators.shape_map(s, cfg.get("mutators", []))
	if bool(cfg.get("fog", true)):
		Explore.init_fog(s)
	if bool(cfg.get("events", true)):
		s.corp_next = Defs.CORP_FIRST_TICKS
	HeadOffice.setup(s, bool(cfg.get("drama", true)), bool(cfg.get("requests", true)))  # DRAMA
	return s


## The layout a configuration builds with this seed ("random" resolved).
static func layout_of(cfg: Dictionary, map_seed: int) -> String:
	return MapGen.pick_layout(String(cfg.get("layout", MapGen.CLASSIC)), map_seed)


## A campaign mission's level (Campaign.MISSIONS, 1-based) as a fresh GameState, with its
## unlocks in GameState.mission. Waves stay off until Objectives schedules the mission's audits.
static func mission_state(n: int) -> GameState:
	var n_ok := clampi(n, 1, Campaign.count())
	var lv := Campaign.level(n_ok).duplicate(true)
	var s := LevelLoader.build(lv)
	for e: String in lv["errors"]:
		push_warning("Level %s: %s" % [Campaign.path(n_ok), e])
	s.next_wave = -1
	s.mission = Objectives.initial_status(lv, n_ok, Campaign.unlocks_for(n_ok))
	HeadOffice.setup(s, true, Campaign.mechanic_from(n_ok, "requests"))  # DRAMA
	return s
