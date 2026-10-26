class_name MatchConfig
extends RefCounted
## Settings of a new match, as a plain dictionary (it travels in Session's boot meta):
##   {"size": "small"|"medium"|"large" (or a tile count), "keepers": 2-4, "ai": "easy"|"normal"|"hard",
##    "seed": int (-1: random), "heroes": bool}
## Built by the New Game / Host LAN dialogs or from command-line flags (--size, --players,
## --ai, --seed, --no-heroes).

const SIZES := {"small": 56, "medium": 72, "large": 96}
const SIZE_TITLES := {"small": "Small", "medium": "Medium", "large": "Large"}


static func defaults() -> Dictionary:
	return {"size": "medium", "keepers": 2, "ai": "normal", "seed": -1, "heroes": true}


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
	return s
