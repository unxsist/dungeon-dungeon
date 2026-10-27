class_name MatchRules
extends RefCounted
## Host-only: match statistics and the win/lose rules.
##
## A keeper whose Heart falls is out (Combat.defeat_keeper). When only one keeper is left
## standing it wins and the match is over (Ev.GAME_OVER); heroes are a third party and never
## win or count as a keeper. Statistics are counted here as things happen and replicated
## every few seconds (and at once when a keeper falls) as absolute Ev.STATS values.

## Statistic keys, in display order.
const STAT_KEYS: Array[String] = ["gold", "hired", "imps", "rooms", "heroes", "foes", "lost"]
const SYNC_TICKS := 100

var sim: Simulation
var state: GameState
## Per faction: STAT_KEYS -> int (host copy, replicated with Ev.STATS)
var _stats: Array[Dictionary] = []
var _dirty: Array[bool] = []


func _init(simulation: Simulation) -> void:
	sim = simulation
	state = sim.state
	for f in state.factions:
		var d := {}
		for k in STAT_KEYS:
			d[k] = int(f.stats.get(k, 0))
		_stats.append(d)
		_dirty.append(false)


## Count a statistic for a keeper (ignored for heroes and unknown factions).
func add(f: int, key: String, amount: int = 1) -> void:
	if f < 0 or f >= _stats.size() or amount == 0:
		return
	_stats[f][key] = int(_stats[f][key]) + amount
	_dirty[f] = true


func get_stat(f: int, key: String) -> int:
	return int(_stats[f].get(key, 0)) if f >= 0 and f < _stats.size() else 0


func tick() -> void:
	if state.tick % SYNC_TICKS == 0:
		sync()


## Replicate the statistics that changed.
func sync() -> void:
	for f in _stats.size():
		if _dirty[f]:
			_dirty[f] = false
			sim.emit({"t": GameState.Ev.STATS, "f": f, "s": _stats[f].duplicate()})


## A creature was knocked out or killed by another side: count it for both keepers.
func on_creature_beaten(victim: Creature, by: Creature) -> void:
	if Defs.is_hero(victim.kind) or not by:
		return
	sim.head_office.on_beaten(victim, by)  # DRAMA: "Win a fight against Branch 999"
	if not Defs.is_hero(by.kind) and by.faction != victim.faction:
		add(by.faction, "foes")
	add(victim.faction, "lost")


## A keeper's Heart fell (Combat.defeat_keeper already closed the branch). Decides the match
## when one keeper is left.
func on_keeper_defeated(_f: int) -> void:
	sync()
	if state.ended_at >= 0:
		return
	# Campaign: the mission's objectives decide how it ends (closing the last rival may still fail it).
	if not state.mission.is_empty():
		return
	var alive: Array[int] = []
	for fac in state.factions:
		if fac.alive:
			alive.append(fac.id)
	if alive.size() > 1:
		return
	var w: int = alive[0] if alive.size() == 1 else Defs.NO_FACTION
	sim.emit({"t": GameState.Ev.GAME_OVER, "w": w, "at": state.tick})
	if w >= 0:
		sim.emit({"t": GameState.Ev.FX, "fx": "victory", "p": state.factions[w].heart, "f": w})
		sim.notice(w, "VICTORY! Yours is the last branch standing. Head office is thrilled.", "", "victory")
