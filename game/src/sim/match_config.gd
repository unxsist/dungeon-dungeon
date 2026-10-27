class_name MatchConfig
extends RefCounted
## Settings of a new match, as a plain dictionary (it travels in Session's boot meta):
##   {"size": "small"|"medium"|"large" (or a tile count), "keepers": 2-4, "ai": "easy"|"normal"|"hard",
##    "seed": int (-1: random), "heroes": bool, "fog": bool (fog of war), "events": bool (corporate events)}
## Built by the New Game / Host LAN dialogs or from command-line flags (--size, --players,
## --ai, --seed, --no-heroes, --no-fog, --no-events). Skirmish maps get points of interest (MapGen.place_pois).

const SIZES := {"small": 56, "medium": 72, "large": 96}
const SIZE_TITLES := {"small": "Small", "medium": "Medium", "large": "Large"}


static func defaults() -> Dictionary:
	return {"size": "medium", "keepers": 2, "ai": "normal", "seed": -1, "heroes": true, "fog": true, "events": true}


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
	if args.has("no-fog"):
		cfg["fog"] = false
	if args.has("no-events"):
		cfg["events"] = false
	return cfg


## Merge known keys of d over the defaults.
static func normalized(d: Dictionary) -> Dictionary:
	var cfg := defaults()
	for k in cfg:
		if d.has(k):
			cfg[k] = d[k]
	cfg["keepers"] = clampi(int(cfg["keepers"]), 1, Defs.MAX_FACTIONS)
	return cfg


## The seed to use: the configured one, or a random one.
static func pick_seed(cfg: Dictionary) -> int:
	var s := int(cfg.get("seed", -1))
	return s if s >= 0 else randi() % 100000


## AI difficulty (KeeperAI.Level) of the configuration.
static func ai_level(cfg: Dictionary) -> int:
	return KeeperAI.level_from_name(String(cfg.get("ai", "normal")))


## Generate the map for a configuration and seed.
static func generate(cfg: Dictionary, map_seed: int) -> GameState:
	var s := MapGen.generate(map_seed, map_size(cfg.get("size", "medium")), int(cfg.get("keepers", 2)))
	if not bool(cfg.get("heroes", true)):
		s.next_wave = -1
	# --- Explore: points of interest, fog of war, corporate events.
	MapGen.place_pois(s)
	if bool(cfg.get("fog", true)):
		Explore.init_fog(s)
	if bool(cfg.get("events", true)):
		s.corp_next = Defs.CORP_FIRST_TICKS
	return s
