class_name SaveGame
extends RefCounted
## The save file: a whole match, so that loading it carries on exactly where it was saved
## (tests/save_smoke.gd checks the state hash of a loaded match against one that kept running).
##
## {
##   format, version          FORMAT and VERSION (older versions are migrated or refused)
##   meta                     what the load screen shows (describe())
##   state                    GameState.to_dict(), plus "arsenal_raw" (traps in insertion order)
##   sim                      Simulation.save_data(): every host-only field, subsystems and keepers
##   host                     {slots: human factions, ai: KeeperAI level for the rest, faction: yours}
##   config, boot             the MatchConfig and the boot dictionary that started the match
##   extra                    {key: value} from register_extra() providers (campaign, ...)
## }

const FORMAT := "hellinc-save"
## Bump when the layout changes; migrate() upgrades older files.
const VERSION := 1

## key -> [save: Callable() -> Variant, load: Callable(value)]; see register_extra().
static var _extras: Dictionary = {}
## The "extra" dictionary of the save loaded last ({} after a fresh start), for systems that
## start after the load and want their context back.
static var loaded_extra: Dictionary = {}


## Let another system put its own context in save files (any var_to_bytes-safe value) and get it
## back on load. load is called after the match is rebuilt; systems that start later can read
## loaded_extra instead. Pass methods rather than lambdas, and unregister_extra() when the owner
## leaves the tree: a lambda left in this static table crashes the engine at exit.
static func register_extra(key: String, save: Callable, load: Callable = Callable()) -> void:
	_extras[key] = [save, load]


static func unregister_extra(key: String) -> void:
	_extras.erase(key)


## Everything needed to rebuild the match on the host.
static func capture(sim: Simulation, host_info: Dictionary, config: Dictionary, boot: Dictionary = {}) -> Dictionary:
	var st := sim.state.to_dict()
	st["arsenal_raw"] = SaveCodec.dump(sim.state.arsenal)
	var extra := {}
	for k: String in _extras:
		var cb: Callable = _extras[k][0]
		if cb.is_valid():
			extra[k] = cb.call()
	return {
		"format": FORMAT, "version": VERSION,
		"meta": describe(sim.state, int(host_info.get("faction", 0)), config, boot),
		"state": st, "sim": sim.save_data(), "host": host_info.duplicate(),
		"config": config.duplicate(), "boot": boot.duplicate(), "extra": extra,
	}


## "" when data is a save we can load, else why not (shown to the player).
static func check(data: Dictionary) -> String:
	if String(data.get("format", "")) != FORMAT:
		return "This isn't one of our files."
	if int(data.get("version", 0)) > VERSION:
		return "Filed under a newer policy: update the game to open it."
	if int(data.get("version", 0)) < 1 or not data.has("state") or not data.has("sim"):
		return "The file is damaged. Legal is looking into it."
	return ""


## Upgrade an older save to the current layout (nothing to do yet: version 1 is the first).
static func migrate(data: Dictionary) -> Dictionary:
	return data


## The replicated state of a save.
static func build_state(data: Dictionary) -> GameState:
	var sd: Dictionary = data["state"]
	var st := GameState.from_dict(sd)
	if sd.has("arsenal_raw"):
		SaveCodec.restore(st.arsenal, sd["arsenal_raw"], st)
	return st


## A simulation that carries on from a save (tests; the game goes through Session.load_game,
## which wires a Host around it the same way).
static func restore_sim(data: Dictionary) -> Simulation:
	var sim := Simulation.new(build_state(data))
	sim.load_data(data["sim"])
	return sim


## Hand the extra context back to the systems that registered for it.
static func apply_extras(data: Dictionary) -> void:
	loaded_extra = (data.get("extra", {}) as Dictionary).duplicate(true)
	for k: String in loaded_extra:
		if _extras.has(k):
			var cb: Callable = _extras[k][1]
			if cb.is_valid():
				cb.call(loaded_extra[k])


## Metadata for the load screen: branch, time in office, gold, staff, the site and the date.
static func describe(st: GameState, faction: int, config: Dictionary, boot: Dictionary = {}) -> Dictionary:
	var me: Faction = st.factions[faction] if faction >= 0 and faction < st.factions.size() else null
	var staff := 0
	var imps := 0
	for c: Creature in st.creatures.values():
		if c.faction != faction:
			continue
		if Defs.creature_prop(c.kind, "worker"):
			imps += 1
		else:
			staff += 1
	var site := "%s site" % MatchConfig.SIZE_TITLES.get(config.get("size", "medium"), "Custom")
	var mode := String(boot.get("mode", "single"))
	var title := String(boot.get("title", ""))
	if title == "":
		title = me.display_name if me else "Branch"
	return {
		"title": title, "mode": mode, "tick": st.tick, "saved": Time.get_unix_time_from_system(),
		"gold": me.gold if me else 0, "souls": me.souls if me else 0, "staff": staff, "imps": imps,
		"keepers": st.factions.size(), "wave": st.wave, "seed": int(config.get("seed_used", st.map_seed)),
		"map": "%s, %d keepers, seed %d" % [site, st.factions.size(), int(config.get("seed_used", st.map_seed))],
		"version": VERSION,
	}


## "1:23:45" / "12:05" of game time.
static func time_text(tick: int) -> String:
	var s := tick / Defs.TICK_RATE
	if s >= 3600:
		return "%d:%02d:%02d" % [s / 3600, (s / 60) % 60, s % 60]
	return "%d:%02d" % [s / 60, s % 60]


## Set a fresh Host up from a save (Session.load_game and the tests): the same setup a new
## match gets, then every host-only field restored on top.
static func restore_host(host: Host, data: Dictionary) -> void:
	var hi: Dictionary = data.get("host", {})
	var slots: Array[int] = []
	slots.assign(hi.get("slots", [0]))
	var st := build_state(data)
	var ai_levels: Array[int] = []
	var personas: Array[String] = []  # COMBAT
	for fac in st.factions:
		ai_levels.append(fac.ai)
		personas.append(fac.persona)
	host.setup(st, slots, int(hi.get("ai", -1)))
	host.sim.load_data(data["sim"])
	# QA: setup() puts every keeper on the host's AI level, but a mission's keepers have their own
	# (or none yet): the replicated Faction.ai goes back to what the save said.
	for f in ai_levels.size():
		if st.factions[f].ai != ai_levels[f]:
			host.sim.emit({"t": GameState.Ev.KEEPER, "f": f, "ai": ai_levels[f]})
		# COMBAT: so do the rival personas (setup() hands every AI keeper one).
		if st.factions[f].persona != personas[f]:
			host.sim.emit({"t": GameState.Ev.RIVAL, "f": f, "p": personas[f]})
