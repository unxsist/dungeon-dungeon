class_name GameState
extends RefCounted
## The replicated game state. Host and every client hold one.
##
## Golden rule: replicated state is ONLY mutated through apply(event). The host
## simulation produces events and applies them locally; clients receive the very
## same events and apply them to their mirror. That keeps both in lockstep.

enum Ev {
	TILE,      ## {p, k, o, h, e} full tile update (kind, owner, hp, elevation); clears marks
	TILE_HP,   ## {p, h}
	MARK,      ## {p, m} dig mark bitmask
	SPAWN,     ## {c} creature dict
	DESPAWN,   ## {id}
	MOVE,      ## {id, from, to, t0, t1}
	PLACE,     ## {id, p} teleport (drop from hand)
	STATE,     ## {id, s, tg}
	CARRY,     ## {id, g}
	SLAPPED,   ## {id, u} slapped until tick
	FACTION,   ## {f, gold, souls}
	HAND,      ## {f, hand}
	FX,        ## {fx, ...} cosmetic only, no state change
	ROOM,      ## {p, r, v} room type and room value of a tile
	NEEDS,     ## {id, e, f, m, o} energy, food, mood, owed wages
	HP,        ## {id, hp}
	STOCK,     ## {f, research, craft}
	XP,        ## {id, xp, lv}
	HEART,     ## {f, hp} heart hit points
	DEFEAT,    ## {f, by, at} the faction's heart fell (by: keeper faction or Defs.HEROES): it is out
	WAVE,      ## {n, next} hero waves sent so far and the tick of the next one (-1: waves off)
	TRAP,      ## {p, k, f, s, hp, n, seen, by} a trap or door record (k < 0: removed); see Arsenal
	SPELL_CD,  ## {f, s, u} spell s of faction f can be cast again from tick u
	UNLOCK,    ## {f, u} bitmask of spells the faction has unlocked
	RALLY,     ## {f, p} the faction's rally flag (p.x < 0: none)
	EFFECT,    ## {id, e, u} creature effect e lasts until tick u (0: removed)
	STATS,     ## {f, s} a keeper's match statistics (MatchRules.STAT_KEYS -> int)
	KEEPER,    ## {f, ai} who runs a keeper: KeeperAI difficulty, or -1 for a human
	GAME_OVER, ## {w, at} the match is decided: w is the winning keeper (-1: nobody)
	OWNER,     ## {id, f} a creature changes employer (headhunted by keeper f)
	RECRUIT,   ## {f, n, b} portal status: tick of the next recruit (-1: none) and why not (Faction.recruit_block)
	# Campaign: a mission's objectives, unlocks and result (Objectives); absolute, like the others.
	MISSION,   ## {m} the whole mission status (GameState.mission)
	# --- Explore ---
	REVEAL,    ## {f, i: PackedInt32Array} keeper f explored these tiles (f < 0: fog lifted for everyone)
	CORP,      ## {e, s, u, n} corporate event e ("" none) from tick s until u; the next one is due at n (-1: off)
	REMAINS,   ## {id, k, f, p, u, by} a body bag (id: the dead creature's); k < 0 removes it (see remains)
	# --- DRAMA: office drama and Head Office requests ---
	PROFILE,   ## {id, n, ti, tr, cr} a creature's personnel file: name, job title, traits, career status
	REQUEST,   ## {f, r} keeper f's Head Office request (HeadOffice; r empty: none)
	OFFICE,    ## {d, n} office drama on (traits, career events) and the tick of the next request (-1: off)
	OFFICE_FIRE, ## {i, u} an office fire on tile i since tick u (u < 0: put out)
	# --- COMBAT: rival keeper personas and notoriety (Rivals) ---
	RIVAL,     ## {f, p} keeper f is run by the rival persona p (Rivals.PERSONAS key, "" none)
	NOTORIETY, ## {f, n} keeper f's notoriety (0..Defs.NOTORIETY_MAX)
}

var tick := 0
var map_seed := 0
var grid: Grid
var factions: Array[Faction] = []
## id -> Creature
var creatures: Dictionary = {}
var next_id := 1
## Hero waves: how many arrived so far and when the next one is due.
var wave := 0
var next_wave := Defs.FIRST_WAVE_TICKS
## Traps, doors, spell cooldowns and unlocks, rally flags, creature effects.
var arsenal := Arsenal.new()
## The match result: the winning keeper and the tick it was decided (-1 while running).
var winner := Defs.NO_FACTION
var ended_at := -1
# Campaign: the running mission (Objectives.status()): objectives, unlock "rules", result. Empty
# in skirmish matches.
var mission: Dictionary = {}
# --- Explore: corporate events (CorpEvents). The fog layer lives in grid.explored. ---
## The running (or announced) corporate event (a Defs.CORP_EVENT_PROPS key, "" none), the ticks it
## starts and ends, and the tick the next one is due (-1: corporate events are off).
var corp_event := ""
var corp_start := 0
var corp_until := 0
var corp_next := -1
## Remains of the dead, by the dead creature's id: {k: kind, f: its side, p: tile, u: tick it
## crumbles to dust, by: id of the imp carrying it (-1: lying on p)}. See RoomRules.
var remains: Dictionary = {}
# --- REPLAY: skirmish mutators of this match (Mutators ids, set by MatchConfig before it starts). ---
var mutators: Array = []
## The skirmish map's layout style (MapGen.LAYOUTS; "" for levels).
var layout := ""
# --- DRAMA: office drama (OfficeDrama) and Head Office requests (HeadOffice) ---
## Traits and career events are on (MatchConfig turns them on; bare test states and the tutorial
## play without), and the tick the next Head Office request is due (-1: requests are off).
var drama := false
var ho_next := -1
## Keeper faction -> its current request (see HeadOffice for the fields).
var requests: Dictionary = {}
## Office fires: tile index -> tick it caught fire (an Arsonist's work).
var office_fires: Dictionary = {}


func apply(ev: Dictionary) -> void:
	match ev["t"]:
		Ev.TILE:
			var i := grid.idx(ev["p"])
			# Losing or changing a tile destroys any room on it.
			if grid.kind[i] != ev["k"] or grid.owner[i] != ev["o"] + 1:
				grid.room[i] = Defs.Room.NONE
				grid.room_val[i] = 0
			grid.kind[i] = ev["k"]
			grid.owner[i] = ev["o"] + 1
			grid.hp[i] = ev["h"]
			grid.elev[i] = ev["e"]
			grid.marks[i] = 0
		Ev.TILE_HP:
			grid.hp[grid.idx(ev["p"])] = ev["h"]
		Ev.MARK:
			grid.marks[grid.idx(ev["p"])] = ev["m"]
		Ev.SPAWN:
			var c := Creature.from_dict(ev["c"])
			creatures[c.id] = c
			next_id = maxi(next_id, c.id + 1)
		Ev.DESPAWN:
			creatures.erase(ev["id"])
			arsenal.forget_creature(ev["id"])
		Ev.MOVE:
			var c: Creature = creatures[ev["id"]]
			c.from_tile = ev["from"]
			c.tile = ev["to"]
			c.t0 = ev["t0"]
			c.t1 = ev["t1"]
		Ev.PLACE:
			var c: Creature = creatures[ev["id"]]
			c.tile = ev["p"]
			c.from_tile = ev["p"]
			c.t0 = tick
			c.t1 = tick
		Ev.STATE:
			var c: Creature = creatures[ev["id"]]
			c.state = ev["s"]
			c.target = ev["tg"]
		Ev.CARRY:
			creatures[ev["id"]].carry = ev["g"]
		Ev.SLAPPED:
			creatures[ev["id"]].slapped_until = ev["u"]
		Ev.FACTION:
			var f := factions[ev["f"]]
			f.gold = ev["gold"]
			f.souls = ev["souls"]
		Ev.HAND:
			factions[ev["f"]].hand.assign(ev["hand"])
		Ev.ROOM:
			var i := grid.idx(ev["p"])
			grid.room[i] = ev["r"]
			grid.room_val[i] = ev["v"]
		Ev.NEEDS:
			var c: Creature = creatures[ev["id"]]
			c.energy = ev["e"]
			c.food = ev["f"]
			c.mood = ev["m"]
			c.owed = ev["o"]
		Ev.HP:
			creatures[ev["id"]].hp = ev["hp"]
		Ev.STOCK:
			var fac := factions[ev["f"]]
			fac.research = ev["research"]
			fac.craft = ev["craft"]
		Ev.XP:
			var c: Creature = creatures[ev["id"]]
			c.xp = ev["xp"]
			c.level = ev["lv"]
		Ev.HEART:
			factions[ev["f"]].heart_hp = ev["hp"]
		Ev.DEFEAT:
			var fac := factions[ev["f"]]
			fac.alive = false
			fac.hand.clear()
			fac.defeated_by = ev.get("by", Defs.HEROES)
			fac.defeated_at = ev.get("at", tick)
		Ev.WAVE:
			wave = ev["n"]
			next_wave = ev["next"]
		Ev.TRAP, Ev.SPELL_CD, Ev.UNLOCK, Ev.RALLY, Ev.EFFECT:
			arsenal.apply(ev)
		Ev.STATS:
			factions[ev["f"]].stats = (ev["s"] as Dictionary).duplicate()
		Ev.KEEPER:
			factions[ev["f"]].ai = ev["ai"]
		Ev.GAME_OVER:
			winner = ev["w"]
			ended_at = ev["at"]
		Ev.OWNER:
			var c: Creature = creatures[ev["id"]]
			c.faction = ev["f"]
			arsenal.forget_creature(c.id)
		Ev.RECRUIT:
			var fac := factions[ev["f"]]
			fac.next_recruit_tick = ev["n"]
			fac.recruit_block = ev["b"]
		# Campaign
		Ev.MISSION:
			mission = (ev["m"] as Dictionary).duplicate(true)
		Ev.REVEAL, Ev.CORP:
			_apply_explore(ev)
		Ev.REMAINS:
			if int(ev["k"]) < 0:
				remains.erase(ev["id"])
			else:
				remains[ev["id"]] = {"k": ev["k"], "f": ev["f"], "p": ev["p"], "u": ev["u"], "by": ev["by"]}
		Ev.PROFILE, Ev.REQUEST, Ev.OFFICE, Ev.OFFICE_FIRE:
			_apply_drama(ev)
		# COMBAT
		Ev.RIVAL:
			factions[ev["f"]].persona = ev["p"]
		Ev.NOTORIETY:
			factions[ev["f"]].notoriety = ev["n"]
		Ev.FX:
			pass


# --- DRAMA ---

func _apply_drama(ev: Dictionary) -> void:
	match ev["t"]:
		Ev.PROFILE:
			var c: Creature = creatures.get(ev["id"])
			if c:
				c.pname = ev["n"]
				c.ptitle = ev["ti"]
				c.traits = (ev["tr"] as Array).duplicate()
				c.career = (ev["cr"] as Dictionary).duplicate()
		Ev.REQUEST:
			if (ev["r"] as Dictionary).is_empty():
				requests.erase(ev["f"])
			else:
				requests[ev["f"]] = (ev["r"] as Dictionary).duplicate(true)
		Ev.OFFICE:
			drama = ev["d"]
			ho_next = ev["n"]
		Ev.OFFICE_FIRE:
			if int(ev["u"]) < 0:
				office_fires.erase(ev["i"])
			else:
				office_fires[ev["i"]] = ev["u"]


## The drama part of to_dict(), sorted so the hash doesn't depend on arrival order.
func _drama_dict() -> Array:
	var fs := requests.keys()
	fs.sort()
	var reqs := []
	for f: int in fs:
		reqs.append([f, requests[f]])
	var tiles := office_fires.keys()
	tiles.sort()
	var fires := []
	for i: int in tiles:
		fires.append([i, office_fires[i]])
	return [drama, ho_next, reqs, fires]


func _drama_from(d: Array) -> void:
	if d.is_empty():
		return
	drama = d[0]
	ho_next = d[1]
	for r: Array in d[2]:
		requests[r[0]] = (r[1] as Dictionary).duplicate(true)
	for fr: Array in d[3]:
		office_fires[fr[0]] = fr[1]


# --- Explore ---

func _apply_explore(ev: Dictionary) -> void:
	if ev["t"] == Ev.CORP:
		corp_event = ev["e"]
		corp_start = ev["s"]
		corp_until = ev["u"]
		corp_next = ev["n"]
		return
	var f: int = ev["f"]
	if f < 0:
		grid.explored = PackedByteArray()
		return
	var ex := grid.explored
	if ex.is_empty():
		return
	var bit := 1 << f
	for i: int in ev["i"]:
		ex[i] |= bit
	grid.explored = ex


func get_creature(id: int) -> Creature:
	return creatures.get(id)


func count_creatures(faction: int, kind: int) -> int:
	var n := 0
	for c: Creature in creatures.values():
		if c.faction == faction and c.kind == kind:
			n += 1
	return n


func to_dict() -> Dictionary:
	var ids := creatures.keys()
	ids.sort()
	var cs := []
	for id in ids:
		cs.append(creatures[id].to_dict())
	var fs := []
	for f in factions:
		fs.append(f.to_dict())
	return {
		"tick": tick, "seed": map_seed, "next_id": next_id, "wave": wave, "next_wave": next_wave,
		"winner": winner, "ended_at": ended_at,
		"corp": [corp_event, corp_start, corp_until, corp_next],
		"grid": grid.to_dict(), "factions": fs, "creatures": cs, "arsenal": arsenal.to_dict(),
		"mission": mission,  # Campaign
		"remains": _remains_list(),
		"mutators": mutators.duplicate(), "layout": layout,  # REPLAY
		"drama": _drama_dict(),  # DRAMA
	}


## Remains sorted by id (so the hash doesn't depend on the order they arrived in).
func _remains_list() -> Array:
	var ids := remains.keys()
	ids.sort()
	var out := []
	for id: int in ids:
		var r: Dictionary = remains[id]
		out.append([id, r["k"], r["f"], r["p"], r["u"], r["by"]])
	return out


static func from_dict(d: Dictionary) -> GameState:
	var s := GameState.new()
	s.tick = d["tick"]
	s.map_seed = d["seed"]
	s.next_id = d["next_id"]
	s.wave = d["wave"]
	s.next_wave = d["next_wave"]
	s.winner = d["winner"]
	s.ended_at = d["ended_at"]
	s.grid = Grid.from_dict(d["grid"])
	for fd in d["factions"]:
		s.factions.append(Faction.from_dict(fd))
	for cd in d["creatures"]:
		var c := Creature.from_dict(cd)
		s.creatures[c.id] = c
	s.arsenal = Arsenal.from_dict(d.get("arsenal", {}))
	s.mission = (d.get("mission", {}) as Dictionary).duplicate(true)  # Campaign
	var corp: Array = d.get("corp", ["", 0, 0, -1])
	s.corp_event = corp[0]
	s.corp_start = corp[1]
	s.corp_until = corp[2]
	s.corp_next = corp[3]
	s.mutators = (d.get("mutators", []) as Array).duplicate()  # REPLAY
	s.layout = String(d.get("layout", ""))  # REPLAY
	for r: Array in d.get("remains", []):
		s.remains[r[0]] = {"k": r[1], "f": r[2], "p": r[3], "u": r[4], "by": r[5]}
	s._drama_from(d.get("drama", []))  # DRAMA
	return s


## Hash of the full replicated state, used for desync detection.
func compute_hash() -> int:
	return hash(var_to_bytes(to_dict()))
