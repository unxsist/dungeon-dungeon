class_name Mutators
extends RefCounted
## Skirmish mutators: rule changes picked in the Skirmish setup (MatchConfig "mutators"), mixable.
## The list of a match lives in GameState.mutators (replicated with the snapshot, saved with the
## state; it never changes during a match). Static helpers answer for the view and the HUD; one
## instance per Simulation (sim.mutators) runs the host-side rules:
##   on the map, before the match (MatchConfig.generate): adjust_config(), shape_map()
##   every tick: tick() (Hostile Takeover's head start, Audit Season's schedule and extra auditors,
##     Casual Friday Forever, Unpaid Internship's sour mood and short fuse)
##   hooks in the rules: gold_mult (CorpEvents.gold_mult), work_mult (Spells.work_mult),
##     room_cost / wage / recruit_filter / allows_command (Simulation), craft_cost (Traps),
##     level_cap (Combat.gain_xp), allows (Objectives.allows: the command panel and KeeperAI)

## id -> {name, icon (assets/ui/icons/<icon>.png), text (what changes), quip, clash: ids it can't mix with}
const LIST := {
	"budget_cuts": {"name": "Budget Cuts", "icon": "mut_budget_cuts",
		"text": "Mined gold is halved. Rooms cost 40% less (nobody updated the price tags).",
		"quip": "Head Office found savings. In your pay packet."},
	"audit_season": {"name": "Audit Season", "icon": "mut_audit_season",
		"text": "Heaven audits every 4 minutes (the first at 5:00) and sends extra auditors each time.",
		"quip": "Q4 is a state of mind."},
	"casual_forever": {"name": "Casual Friday Forever", "icon": "mut_casual_forever",
		"text": "Casual Friday never ends: everyone moves faster and cheers up, but works 20% slower. No other corporate events.",
		"quip": "The dress code has been suspended indefinitely. Please don't."},
	"hostile_takeover": {"name": "Hostile Takeover", "icon": "mut_hostile_takeover",
		"text": "Rival branches open with twice the imps, 2,000 extra gold and a crew of fighters.",
		"quip": "They have synergy. You have a stapler."},
	"gold_rush": {"name": "Gold Rush", "icon": "mut_gold_rush",
		"text": "Gem seams everywhere: big gold veins have gems at their heart, and every branch gets one next door.",
		"quip": "Infinite money glitch, approved by Finance."},
	"paper_walls": {"name": "Paper-Thin Walls", "icon": "mut_paper_walls",
		"text": "Earth is drywall: it digs twice as fast. Fire code bans doors.",
		"quip": "You can hear the branch next door chewing."},
	"unpaid_internship": {"name": "Unpaid Internship", "icon": "mut_unpaid_internship",
		"text": "Nobody is paid, ever. Interns sour when they aren't working, and storm out twice as fast.",
		"quip": "The exposure is the salary.", "clash": ["overtime"]},
	"hellfire_sale": {"name": "Hellfire Sale", "icon": "mut_hellfire_sale",
		"text": "Traps and doors cost half the crafting points.",
		"quip": "Everything must go. Especially the auditors."},
	"glass_ceiling": {"name": "Glass Ceiling", "icon": "mut_glass_ceiling",
		"text": "Staff stop at level 5. Heaven's auditors didn't get the memo.",
		"quip": "Your career path is a cul-de-sac."},
	"pet_day": {"name": "Bring Your Pet to Work", "icon": "mut_pet_day",
		"text": "Only Hellhounds apply, and all they need is a Lair.",
		"quip": "Who's a good employee? Nobody. But they're cute."},
	"overtime": {"name": "Mandatory Overtime", "icon": "mut_overtime",
		"text": "Everyone works 30% faster. Overtime pay doubles every wage.",
		"quip": "Work-life balance: all work, no balance.", "clash": ["unpaid_internship"]},
	"fog_bureaucracy": {"name": "Fog of Bureaucracy", "icon": "mut_fog_bureaucracy",
		"text": "Fog of war, always, on a site one size bigger.",
		"quip": "Nobody knows where anything is. As usual."},
}

const BUDGET_GOLD := 0.5
const BUDGET_ROOMS := 0.6
const AUDIT_FIRST_TICKS := 5 * 60 * Defs.TICK_RATE
const AUDIT_EVERY_TICKS := 4 * 60 * Defs.TICK_RATE
const CASUAL_FROM_TICKS := 20 * Defs.TICK_RATE
const CASUAL_WORK := 0.8
const TAKEOVER_IMPS := 4
const TAKEOVER_GOLD := 2000
const INTERN_MOOD_PER_SEC := -0.4
const OVERTIME_WORK := 1.3
const OVERTIME_WAGES := 2
const GLASS_CEILING := 5
const GOLD_RUSH_EXTRA := 0.12
const FOG_SIZES := {"small": "medium", "medium": "large", "large": 112}

var sim: Simulation
var state: GameState
## Host-only: the start-of-match work is done; the hero waves already given extra auditors.
var _started := false
var _wave_seen := 0


func _init(simulation: Simulation) -> void:
	sim = simulation
	state = sim.state


# --- Data (static: the setup dialog, the HUD and the host) -------------------------------------

## Known mutator ids of a list, without repeats, in LIST order (so saves and hashes agree).
static func normalized(list: Variant) -> Array:
	var out: Array = []
	if not list is Array:
		return out
	for id: String in LIST:
		if id in (list as Array):
			out.append(id)
	return out


static func on(s: GameState, id: String) -> bool:
	return s != null and id in s.mutators


static func title(id: String) -> String:
	return String(LIST.get(id, {}).get("name", id.capitalize()))


static func text(id: String) -> String:
	return String(LIST.get(id, {}).get("text", ""))


static func quip(id: String) -> String:
	return String(LIST.get(id, {}).get("quip", ""))


## Icon name (UiTheme.icon) of a mutator.
static func icon_name(id: String) -> String:
	return String(LIST.get(id, {}).get("icon", "clock"))


## The mutators that can't run alongside id.
static func clashes(id: String) -> Array:
	var out: Array = (LIST.get(id, {}).get("clash", []) as Array).duplicate()
	for other: String in LIST:
		if id in (LIST[other].get("clash", []) as Array) and not other in out:
			out.append(other)
	return out


## Toggle id in a list (dropping what clashes with it). Returns the new list.
static func toggled(list: Array, id: String) -> Array:
	var out := list.duplicate()
	if id in out:
		out.erase(id)
	else:
		for c: String in clashes(id):
			out.erase(c)
		out.append(id)
	return normalized(out)


## "Budget Cuts, Gold Rush" (or "none").
static func names(list: Array) -> String:
	var parts: PackedStringArray = []
	for id: String in normalized(list):
		parts.append(title(id))
	return ", ".join(parts) if not parts.is_empty() else "none"


# --- Before the match: the settings and the map (MatchConfig.generate) --------------------------

## Mutators that change the match settings: Fog of Bureaucracy (fog on, a bigger site), Audit
## Season (audits on).
static func adjust_config(cfg: Dictionary) -> Dictionary:
	var out := cfg.duplicate()
	var list := normalized(cfg.get("mutators", []))
	if "fog_bureaucracy" in list:
		out["fog"] = true
		var sz := str(out.get("size", "medium")).to_lower()
		out["size"] = FOG_SIZES[sz] if FOG_SIZES.has(sz) else mini(MatchConfig.map_size(sz) + 16, 128)
	if "audit_season" in list:
		out["heroes"] = true
	return out


## Mutators that change the map itself, once it is built (before anyone sees it): Gold Rush and
## Paper-Thin Walls. Also stores the list in the state and moves the first audit.
static func shape_map(s: GameState, list: Array) -> void:
	s.mutators = normalized(list)
	var g := s.grid
	if "gold_rush" in s.mutators:
		_gold_rush(s)
	if "paper_walls" in s.mutators:
		var half: int = int(Defs.tile_prop(Defs.Tile.EARTH, "dig_hp")) / 2
		for i in g.kind.size():
			if g.kind[i] == Defs.Tile.EARTH and g.owner[i] == 0:
				g.hp[i] = half
	if "audit_season" in s.mutators and s.next_wave >= 0:
		s.next_wave = mini(s.next_wave, AUDIT_FIRST_TICKS)


## Gems at the heart of every big gold vein (gold on all eight sides), some extra gold in the
## earth, and a gem seam right next to each keeper's own gold (the same for everyone).
static func _gold_rush(s: GameState) -> void:
	var g := s.grid
	var gems: Array[int] = []
	for y in range(3, g.height - 3):
		for x in range(3, g.width - 3):
			var i := g.idx(Vector2i(x, y))
			if g.kind[i] != Defs.Tile.GOLD or g.owner[i] != 0:
				continue
			var inner := true
			for d in Grid.DIRS8:
				if g.kind[g.idx(Vector2i(x, y) + d)] != Defs.Tile.GOLD:
					inner = false
					break
			if inner:
				gems.append(i)
	for i in gems:
		g.kind[i] = Defs.Tile.GEM
		g.hp[i] = Defs.tile_prop(Defs.Tile.GEM, "dig_hp")
	var rng := RandomNumberGenerator.new()
	rng.seed = s.map_seed * 31 + 7
	for i in g.kind.size():
		var p := g.pos(i)
		if g.kind[i] == Defs.Tile.EARTH and g.owner[i] == 0 and rng.randf() < GOLD_RUSH_EXTRA \
				and p.x > 2 and p.y > 2 and p.x < g.width - 3 and p.y < g.height - 3:
			g.kind[i] = Defs.Tile.GOLD
			g.hp[i] = Defs.tile_prop(Defs.Tile.GOLD, "dig_hp")
	# Next to each keeper's guaranteed seam (MapGen._build_start): one gem, the same for all.
	for fac in s.factions:
		var toward := Vector2i(signi(g.width / 2 - fac.heart.x), signi(g.height / 2 - fac.heart.y))
		var p := fac.heart + toward * 7
		if g.in_bounds(p) and g.owner[g.idx(p)] == 0 and Defs.is_solid(g.kind[g.idx(p)]):
			g.kind[g.idx(p)] = Defs.Tile.GEM
			g.hp[g.idx(p)] = Defs.tile_prop(Defs.Tile.GEM, "dig_hp")


# --- The host, every tick ------------------------------------------------------------------

func tick() -> void:
	if state.mutators.is_empty():
		return
	if not _started:
		_started = true
		if on(state, "hostile_takeover"):
			_hostile_takeover()
	if on(state, "audit_season"):
		_audit_season()
	if on(state, "casual_forever"):
		_casual_forever()
	if on(state, "unpaid_internship") and state.tick % Defs.TICK_RATE == 13:
		_interns()


## Rival keepers (run by the computer) get a head start: imps, gold and a few fighters.
func _hostile_takeover() -> void:
	for f: int in sim.keepers:
		var fac := state.factions[f]
		if not fac.alive:
			continue
		var h := fac.heart
		var spots := [Vector2i(-2, 0), Vector2i(2, 0), Vector2i(0, -2), Vector2i(0, 2), Vector2i(-2, -2), Vector2i(2, 2),
			Vector2i(2, -2), Vector2i(-2, 2)]
		for n in TAKEOVER_IMPS:
			sim.spawn_creature(Defs.Creature.IMP, f, h + spots[n])
		var crew := [Defs.Creature.HELLHOUND, Defs.Creature.HELLHOUND, Defs.Creature.TROLL]
		for n in crew.size():
			var c := sim.spawn_creature(crew[n], f, h + spots[TAKEOVER_IMPS + n], 2)
			sim.emit({"t": GameState.Ev.FX, "fx": "portal_spawn", "id": c.id, "p": c.tile})
		sim.set_resources(f, fac.gold + TAKEOVER_GOLD, fac.souls)
	for fac in state.factions:
		if not sim.keepers.has(fac.id) and fac.alive:
			sim.notice(fac.id, "MEMO: Hostile Takeover. Your rivals were bought out by private equity: more imps, more gold, more muscle.",
				"", "", state.grid.idx(fac.heart), 0)


## Audits every AUDIT_EVERY_TICKS; each one brings extra auditors to every invaded keeper.
func _audit_season() -> void:
	if state.next_wave < 0:
		return
	if state.wave > _wave_seen:
		_wave_seen = state.wave
		var next := state.tick + AUDIT_EVERY_TICKS
		if state.next_wave > next:
			sim.emit({"t": GameState.Ev.WAVE, "n": state.wave, "next": next})
		_extra_auditors(state.wave)


func _extra_auditors(n: int) -> void:
	var level := clampi(1 + (n - 1) / 2, 1, Defs.MAX_LEVEL)
	var extra := 1 + n / 2
	for f in sim.heroes.invaded_alive():
		var gate := sim.heroes.gate_for(f)
		if gate.x < 0:
			continue
		for k in extra:
			var kind := Defs.Creature.CHERUB if k % 2 == 0 else Defs.Creature.ANGEL
			if n >= 4 and k == extra - 1:
				kind = Defs.Creature.PALADIN
			if not Objectives.allows(state, "heroes", kind):
				kind = Defs.Creature.CHERUB
			var c := sim.spawn_creature(kind, Defs.HEROES, gate, level)
			sim.ai.brain(c)["wait"] = 6 + (k + 6) * Defs.WAVE_SPAWN_GAP
			sim.emit({"t": GameState.Ev.FX, "fx": "hero_arrive", "id": c.id, "p": gate, "kind": c.kind})


## Casual Friday starts after CASUAL_FROM_TICKS and never ends: keep pushing its end out.
func _casual_forever() -> void:
	if state.tick < CASUAL_FROM_TICKS:
		return
	if state.corp_event != "casual_friday":
		if state.corp_event == "" or state.tick >= state.corp_until:
			sim.corp.announce("casual_friday", Defs.CORP_WARN_TICKS)
		return
	if state.corp_until - state.tick < 30 * Defs.TICK_RATE:
		sim.emit({"t": GameState.Ev.CORP, "e": "casual_friday", "s": state.corp_start,
			"u": state.tick + 120 * Defs.TICK_RATE, "n": -1})


## Unpaid interns: idle ones sour, and a fed-up one's fuse burns twice as fast.
func _interns() -> void:
	var ids := state.creatures.keys()
	ids.sort()
	for id: int in ids:
		var c: Creature = state.creatures[id]
		if c.faction < 0 or c.faction >= state.factions.size() or not Defs.creature_prop(c.kind, "needs") \
				or Defs.is_hero(c.kind) or int(Defs.cprop(c.kind, "wage", 0)) <= 0:
			continue
		var b: Dictionary = sim.ai.brains.get(c.id, {})
		if b.is_empty():
			continue
		if c.state != Defs.CState.WORK and c.state != Defs.CState.TRAIN and c.state != Defs.CState.FIGHT:
			sim.ai.change_mood(c, INTERN_MOOD_PER_SEC)
		if int(b.get("rage", 0)) > 0:
			b["rage"] = int(b["rage"]) + 1


# --- Hooks in the rules ---------------------------------------------------------------------

## Gold from veins and gem seams (CorpEvents.gold_mult).
func gold_mult() -> float:
	return BUDGET_GOLD if on(state, "budget_cuts") else 1.0


## Work speed (Spells.work_mult).
func work_mult() -> float:
	var k := 1.0
	if on(state, "overtime"):
		k *= OVERTIME_WORK
	if on(state, "casual_forever"):
		k *= CASUAL_WORK
	return k


## Gold per tile of a room (Simulation, building).
func room_cost(room: int) -> int:
	var cost := int(Defs.room_prop(room, "cost"))
	return int(cost * BUDGET_ROOMS) if on(state, "budget_cuts") else cost


static func room_cost_of(s: GameState, room: int) -> int:
	var cost := int(Defs.room_prop(room, "cost"))
	return int(cost * BUDGET_ROOMS) if on(s, "budget_cuts") else cost


## Crafting points of a trap or door (Traps).
func craft_cost(kind: int) -> int:
	var cost := int(Defs.trap_prop(kind, "craft"))
	return maxi(1, cost / 2) if on(state, "hellfire_sale") else cost


## A creature kind's wage on payday (Simulation).
func wage(kind: int) -> int:
	var w := int(Defs.cprop(kind, "wage", 0))
	if on(state, "unpaid_internship"):
		return 0
	return w * OVERTIME_WAGES if on(state, "overtime") else w


## QA: creature c's wage on payday as the HUD should show it: the mutators above, then its traits
## (Penny Pincher; CreatureAI.add_owed applies OfficeDrama.wage).
static func wage_of(s: GameState, c: Creature) -> int:
	var w := int(Defs.cprop(c.kind, "wage", 0))
	if on(s, "unpaid_internship"):
		return 0
	if on(s, "overtime"):
		w *= OVERTIME_WAGES
	return int(w * OfficeDrama.tnum("penny_pincher", "wage")) if OfficeDrama.has_trait(c, "penny_pincher") else w


## QA: the highest level staff can reach in a match (Glass Ceiling), for training and the HUD.
static func max_level(s: GameState) -> int:
	return GLASS_CEILING if on(s, "glass_ceiling") else Defs.MAX_LEVEL


## The highest level staff can reach (Combat.gain_xp).
func level_cap() -> int:
	return GLASS_CEILING if on(state, "glass_ceiling") else Defs.MAX_LEVEL


## Who applies through the portals (Simulation.recruit_candidates): Bring Your Pet to Work
## brings Hellhounds, whatever the rooms.
func recruit_filter(candidates: Array[int]) -> Array[int]:
	if not on(state, "pet_day"):
		return candidates
	var out: Array[int] = []
	if Objectives.allows(state, "creatures", Defs.Creature.HELLHOUND):
		out.append(Defs.Creature.HELLHOUND)
	return out


## Is this room / spell / trap / creature on offer (Objectives.allows asks first)?
static func allows(s: GameState, cat: String, id: int) -> bool:
	if s == null or s.mutators.is_empty():
		return true
	if cat == "traps" and on(s, "paper_walls") and Defs.is_door(id):
		return false
	return true


## A command these mutators forbid (Simulation rejects it).
static func allows_command(s: GameState, cmd: Dictionary) -> bool:
	if s == null or s.mutators.is_empty():
		return true
	if int(cmd.get("c", -1)) == Simulation.Cmd.PLACE_TRAP:
		return allows(s, "traps", int(cmd.get("k", -1)))
	return true
