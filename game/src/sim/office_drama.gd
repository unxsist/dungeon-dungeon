class_name OfficeDrama
extends RefCounted
## DRAMA, host-only: the office drama. Every creature gets a personnel file (Creature.pname, ptitle,
## traits, career; replicated with GameState.Ev.PROFILE): a pun name and a job title from DramaNames,
## picked with our own rng so the simulation's random numbers don't shift. With GameState.drama on
## (MatchConfig matches), every hire also gets one or two traits (Defs.TRAIT_PROPS) and a career:
##
##   promotions ......... a level-up raises the rank in the job title (on_level_up, from Combat.gain_xp)
##   Employee of the Month  named Defs.EOTM_DELAY_TICKS after each payday: the best score (seconds at
##                        work or training, levels gained) gets a mood boost, everyone else envy
##   burnout ............ Defs.BURNOUT_SECS of work without sleep (workaholics sooner): a sick day in bed
##   resignation letters  a furious employee hands one in before quitting; a slap, wages paid or a drop
##                        on its work room, Break Room or Lair tears it up (one chance)
##   gossip memos ....... brawls, romances, slacking, missing gold, 3 a.m. emails
##   office fires ....... the Arsonist's: GameState.office_fires; imps put them out (JOB_DOUSE)
##
## Trait effects hook in one place each: work_rate (CreatureAI._work_shift), tire_mult / sleep_mult /
## mood_delta / quit_patience (_tick_needs, _work_sleep), decide (_decide_needs: sick days, workaholics,
## hotheads, union reps), xp_mult (training), wage (payday), hit_damage (Combat.hit), flees (_work_combat),
## on_slapped / on_dropped / on_paid (the hand and payday). Drama memos are paced (Defs.DRAMA_MEMO_GAP_*):
## at most one every 30-45 s per keeper, the best one waiting; resignation letters skip the queue.

## Job types handed to CreatureAI (below RoomRules.JOB_BASE, above CreatureAI.Job).
const JOB_BASE := 60
const JOB_DOUSE := 60  ## imp: put out an office fire

var sim: Simulation
var state: GameState
var ai: CreatureAI
var rng := RandomNumberGenerator.new()
## Names given out so far (name -> true): they repeat only once a pool runs dry.
var used_names: Dictionary = {}
## Creature id -> host-only file: noun (job title noun), work (seconds worked since it last slept),
## score (Employee of the Month), promo (tick of its last promotion), pocket (gold a kleptomaniac took),
## frac (fractional work output), steal (tick of the next theft).
var files: Dictionary = {}
## Per faction: queued drama memos [{p, text, say, at, until}], when the next may go out, and the last
## urgent one (resignation letters).
var _memos: Array = []
var _memo_next: Array[int] = []
var _urgent_at: Array[int] = []
## Office fire tile -> id of the imp putting it out; fire tiles that spread already.
var fire_reserved: Dictionary = {}
var _spread: Dictionary = {}
## Keepers Head Office told what firing does (faction -> true), after their first.
var fire_explained: Dictionary = {}
## Romances reported ("a:b" -> true), so the same couple isn't gossiped about twice.
var _couples: Dictionary = {}
## Per faction, rebuilt every second: tiles of awake Team Players, and of Union Reps on strike.
var _team: Array = []
var _reps: Array = []


func _init(simulation: Simulation) -> void:
	sim = simulation
	state = sim.state
	ai = sim.ai
	rng.seed = hash([state.map_seed, "office drama"])
	for f in state.factions:
		_memos.append([])
		_memo_next.append(0)
		_urgent_at.append(-Defs.DRAMA_URGENT_GAP)
		_team.append([])
		_reps.append([])


static func is_job(type: int) -> bool:
	return type >= JOB_BASE and type < RoomRules.JOB_BASE


# --- Personnel files (names for everyone) --------------------------------------------------

## Simulation.spawn_creature: a file for every newcomer.
func on_spawn(c: Creature) -> void:
	if c.pname == "":
		assign(c)


## Give c a name, a job title and (drama on, staff only) traits.
func assign(c: Creature) -> void:
	var key := DramaNames.pool_key(c.kind)
	var nm := _pick_name(key)
	var nouns: Array = DramaNames.TITLES.get(key, [])
	var noun := String(nouns[rng.randi_range(0, nouns.size() - 1)]) if not nouns.is_empty() else ""
	var title := DramaNames.title(noun, c.level) if noun != "" else Defs.creature_title(c.kind)
	var traits := roll_traits(c.kind) if state.drama else []
	files[c.id] = {"noun": noun, "work": 0.0, "score": 0, "promo": state.tick, "pocket": 0, "frac": 0.0,
		"steal": state.tick + int(Defs.TRAIT_PROPS["kleptomaniac"]["every"]) + c.id % 200}
	set_profile(c, nm, title, traits, {})


func set_profile(c: Creature, nm: String, title: String, traits: Array, career: Dictionary) -> void:
	sim.emit({"t": GameState.Ev.PROFILE, "id": c.id, "n": nm, "ti": title, "tr": traits.duplicate(), "cr": career.duplicate()})


## The career status with one key changed (value null: removed).
func _set_career(c: Creature, key: String, value: Variant) -> void:
	var cr := c.career.duplicate()
	if value == null:
		if not cr.has(key):
			return
		cr.erase(key)
	else:
		cr[key] = value
	set_profile(c, c.pname, c.ptitle, c.traits, cr)


func _pick_name(key: String) -> String:
	var pool: Array = DramaNames.NAMES.get(key, DramaNames.NAMES["IMP"])
	var free: Array = []
	for n: String in pool:
		if not used_names.has(n):
			free.append(n)
	var nm := ""
	if not free.is_empty():
		nm = free[rng.randi_range(0, free.size() - 1)]
	else:
		for attempt in 20:
			nm = "%s %s" % [DramaNames.FIRST[rng.randi_range(0, DramaNames.FIRST.size() - 1)],
				DramaNames.LAST[rng.randi_range(0, DramaNames.LAST.size() - 1)]]
			if not used_names.has(nm):
				break
	used_names[nm] = true
	return nm


## One or two traits a hire of this kind can have.
func roll_traits(kind: int) -> Array:
	if not Defs.creature_prop(kind, "needs") or Defs.is_hero(kind) or Defs.cprop(kind, "temp", false):
		return []
	var pool: Array = []
	for t: String in Defs.TRAIT_PROPS:
		if fits(t, kind):
			pool.append(t)
	var out: Array = []
	if pool.is_empty():
		return out
	out.append(pool[rng.randi_range(0, pool.size() - 1)])
	if rng.randf() < Defs.TRAIT_SECOND:
		var rest: Array = []
		for t: String in pool:
			if t != out[0] and not t in Defs.TRAIT_PROPS[out[0]]["never"] and not out[0] in Defs.TRAIT_PROPS[t]["never"]:
				rest.append(t)
		if not rest.is_empty():
			out.append(rest[rng.randi_range(0, rest.size() - 1)])
	return out


## Can a creature of this kind have trait t?
static func fits(t: String, kind: int) -> bool:
	match String(Defs.TRAIT_PROPS[t]["for"]):
		"work":
			return int(Defs.cprop(kind, "work_room", Defs.Room.NONE)) != Defs.Room.NONE and String(Defs.cprop(kind, "output", "")) != ""
		"craft":
			return String(Defs.cprop(kind, "output", "")) in ["research", "craft"]
		"fighter":
			return Spells.is_fighter(kind)
		"trains":
			return float(Defs.cprop(kind, "trains", 0.0)) > 0.0
		"wage":
			return int(Defs.cprop(kind, "wage", 0)) > 0
	return true


static func has_trait(c: Creature, t: String) -> bool:
	return not c.traits.is_empty() and t in c.traits


static func tnum(t: String, key: String) -> float:
	return float(Defs.TRAIT_PROPS[t][key])


## "Lucy Fur (Succubus)", or "Your Succubus from HR" before the file is written. Starts a sentence.
static func who(c: Creature) -> String:
	if c.pname == "":
		return "Your " + Defs.creature_title(c.kind)
	return "%s (%s)" % [c.pname, Defs.creature_prop(c.kind, "name")]


## The name, or "your Succubus from HR" mid-sentence.
static func short(c: Creature) -> String:
	return c.pname if c.pname != "" else "your " + Defs.creature_title(c.kind)


## Mid-sentence name for someone else's creature: "Lucy Fur" / "a Succubus from HR".
static func someone(c: Creature) -> String:
	return c.pname if c.pname != "" else Defs.with_article(Defs.creature_title(c.kind))


func _file(c: Creature) -> Dictionary:
	var fl: Dictionary = files.get(c.id, {})
	if fl.is_empty():
		fl = {"noun": "", "work": 0.0, "score": 0, "promo": state.tick, "pocket": 0, "frac": 0.0,
			"steal": state.tick + int(Defs.TRAIT_PROPS["kleptomaniac"]["every"])}
		files[c.id] = fl
	return fl


## Simulation.despawn_creature: c leaves (requests count the loss, the file goes).
func on_despawn(c: Creature, reason: String) -> void:
	sim.head_office.on_despawn(c, reason)
	forget(c.id)


func forget(id: int) -> void:
	files.erase(id)
	for i: int in fire_reserved.keys():
		if int(fire_reserved[i]) == id:
			fire_reserved.erase(i)


# --- The tick ----------------------------------------------------------------------------------

func tick() -> void:
	if state.tick % Defs.TICK_RATE != 13:
		return
	var ids := state.creatures.keys()
	ids.sort()
	for id: int in ids:
		var c: Creature = state.creatures[id]
		if c.pname == "":
			assign(c)
	if not state.drama:
		return
	_collect()
	for id: int in ids:
		var c: Creature = state.creatures.get(id)
		if c and c.faction >= 0 and c.faction < state.factions.size() and Defs.creature_prop(c.kind, "needs") \
				and not Defs.cprop(c.kind, "temp", false):
			_tick_staff(c)
	_tick_fires()
	if state.tick > Defs.PAYDAY_TICKS and state.tick % Defs.PAYDAY_TICKS == Defs.EOTM_DELAY_TICKS + 13:
		_employee_of_the_month()
	_flush_memos()


## Team Players awake, Union Reps on strike (per faction).
func _collect() -> void:
	for f in state.factions.size():
		_team[f] = []
		_reps[f] = []
	for c: Creature in state.creatures.values():
		if c.traits.is_empty() or c.faction < 0 or c.faction >= state.factions.size():
			continue
		if "team_player" in c.traits and c.state != Defs.CState.SLEEP and c.state != Defs.CState.DOWN \
				and c.state != Defs.CState.HELD and c.state != Defs.CState.CARRIED:
			_team[c.faction].append(c)
		if "union_rep" in c.traits and c.state == Defs.CState.STRIKE:
			_reps[c.faction].append(c.tile)


func _tick_staff(c: Creature) -> void:
	var fl := _file(c)
	var b := ai.brain(c)
	# Work without sleep burns out (workaholics faster, overtime too); a night's sleep resets it.
	if c.state == Defs.CState.SLEEP:
		fl["work"] = 0.0
	elif c.state == Defs.CState.WORK or c.state == Defs.CState.TRAIN:
		var burn := tnum("workaholic", "burnout") if has_trait(c, "workaholic") else 1.0
		if state.arsenal.has_effect(c.id, "overtime", state.tick):
			burn *= 1.5
		fl["work"] = float(fl["work"]) + burn
		fl["score"] = int(fl["score"]) + 1
		if float(fl["work"]) >= Defs.BURNOUT_SECS and not c.career.has("sick"):
			_burn_out(c, b)
	var sick := int(c.career.get("sick", 0))
	if sick > 0 and state.tick >= sick:
		_set_career(c, "sick", null)
	_letters(c, b)
	if c.traits.is_empty():
		return
	if "gossip" in c.traits:
		_gossip(c)
	if "kleptomaniac" in c.traits and state.tick >= int(fl["steal"]):
		fl["steal"] = state.tick + int(Defs.TRAIT_PROPS["kleptomaniac"]["every"])
		_pocket(c, fl)
	if "insomniac" in c.traits and c.state == Defs.CState.WORK and rng.randf() < 0.004:
		_gossip_memo(c.faction, 1, "%s emailed the whole branch at 3 a.m. again. Subject: 'thoughts??'" % c.pname, c.tile)


## Hand in a resignation letter when rage starts, tear it up when it's over.
func _letters(c: Creature, b: Dictionary) -> void:
	var rage := int(b.get("rage", 0))
	var letter := int(c.career.get("letter", 0))
	if rage > 0 and letter == 0 and not b.get("quit", false):
		var left := int(Defs.QUIT_AFTER_SEC * quit_patience(c)) - rage
		_set_career(c, "letter", state.tick + maxi(1, left) * Defs.TICK_RATE)
		sim.emit({"t": GameState.Ev.FX, "fx": "drama_letter", "id": c.id, "p": c.tile})
		var quote: String = RESIGN_QUOTES[rng.randi_range(0, RESIGN_QUOTES.size() - 1)]
		_urgent(c.faction, "%s handed in a resignation letter: '%s' Slap them, pay them or move them to fix it. You have %d seconds." % [
			who(c), quote, maxi(1, left)], "drama_letter", c.tile)
	elif rage == 0 and letter > 0:
		_set_career(c, "letter", null)


## A slap, wages or a move tore up the letter (rage gone, mood up a bit).
func _withdraw(c: Creature, b: Dictionary, how: String) -> void:
	if int(c.career.get("letter", 0)) == 0 or b.get("quit", false):
		return
	b["rage"] = 0
	b["mood"] = maxf(float(b["mood"]), Defs.LETTER_FIXED_MOOD)
	ai._sync_needs(c, b)
	_set_career(c, "letter", null)
	sim.emit({"t": GameState.Ev.FX, "fx": "drama_letter_torn", "id": c.id, "p": c.tile})
	var said: String = STAY_QUOTES[rng.randi_range(0, STAY_QUOTES.size() - 1)]
	_urgent(c.faction, "%s tore up the resignation letter after %s. '%s'" % [c.pname, how, said], "", c.tile)


func _burn_out(c: Creature, b: Dictionary) -> void:
	_file(c)["work"] = 0.0
	ai.drop_job(c, b)
	b["energy"] = 4.0
	ai._sync_needs(c, b)
	_set_career(c, "sick", state.tick + Defs.SICK_TICKS)
	sim.emit({"t": GameState.Ev.FX, "fx": "drama_burnout", "id": c.id, "p": c.tile})
	var line: String = BURNOUT_QUOTES[rng.randi_range(0, BURNOUT_QUOTES.size() - 1)]
	_queue_memo(c.faction, 6, "%s burned out and called in sick. '%s'" % [who(c), line], "drama_burnout", c.tile)


## Gossips pass their mood on to coworkers close by (good or bad); now and then a juicy memo.
func _gossip(c: Creature) -> void:
	if c.state == Defs.CState.SLEEP or c.state == Defs.CState.DOWN or c.state == Defs.CState.HELD or c.state == Defs.CState.CARRIED:
		return
	var p: Dictionary = Defs.TRAIT_PROPS["gossip"]
	var d := 0.0
	if c.mood >= 60:
		d = float(p["good"])
	elif c.mood <= Defs.MOOD_COMPLAIN:
		d = float(p["bad"])
	if d == 0.0:
		return
	var r := int(p["radius"])
	var heard: Creature = null
	for o: Creature in state.creatures.values():
		if o.id == c.id or o.faction != c.faction or not Defs.creature_prop(o.kind, "needs") or CreatureAI.cheb(o.tile, c.tile) > r \
				or o.state == Defs.CState.SLEEP or o.state == Defs.CState.HELD:
			continue
		ai.change_mood(o, d)
		heard = o
	if heard and rng.randf() < 0.05:
		var lines: Array[String] = GOOD_GOSSIP if d > 0.0 else BAD_GOSSIP
		var line: String = lines[rng.randi_range(0, lines.size() - 1)]
		_gossip_memo(c.faction, 2, line % [c.pname, heard.pname], c.tile)
	# Romance: two happy coworkers in the same room.
	if heard and c.mood >= 75 and heard.mood >= 75 and state.grid.get_room(c.tile) != Defs.Room.NONE and rng.randf() < 0.04:
		var key := "%d:%d" % [mini(c.id, heard.id), maxi(c.id, heard.id)]
		# QA: one rumour per couple, and each employee in one rumour (no serial romantics in the memos).
		if not _couples.has(key) and not _couples.has("c%d" % c.id) and not _couples.has("c%d" % heard.id):
			_couples[key] = true
			_couples["c%d" % c.id] = true
			_couples["c%d" % heard.id] = true
			var room := String(Defs.room_prop(state.grid.get_room(c.tile), "name"))
			_gossip_memo(c.faction, 4, "Rumour has it %s and %s are sharing a filing cabinet in the %s. HR has been informed. HR is thrilled." % [
				heard.pname, c.pname, room], c.tile)


## A kleptomaniac pockets a little of the keeper's gold.
func _pocket(c: Creature, fl: Dictionary) -> void:
	var fac := state.factions[c.faction]
	if c.state == Defs.CState.SLEEP or c.state == Defs.CState.DOWN or c.state == Defs.CState.HELD or fac.gold < 200:
		return
	var p: Dictionary = Defs.TRAIT_PROPS["kleptomaniac"]
	var n := clampi(int(fac.gold * float(p["share"])), int(p["min"]), int(p["max"]))
	sim.set_resources(c.faction, fac.gold - n, fac.souls)
	fl["pocket"] = int(fl["pocket"]) + n
	sim.emit({"t": GameState.Ev.FX, "fx": "drama_pocket", "id": c.id, "p": c.tile, "amount": n})
	if int(fl["pocket"]) >= 3 * int(p["min"]) and rng.randf() < 0.5 \
			and state.tick >= int(fl.get("told", -Defs.KLEPTO_MEMO_TICKS)) + Defs.KLEPTO_MEMO_TICKS:  # QA
		fl["told"] = state.tick
		_gossip_memo(c.faction, 3, "Gold keeps going missing (%d so far). Somebody's pockets are jingling. A slap usually shakes it loose." % int(fl["pocket"]), c.tile)


# --- Employee of the Month ------------------------------------------------------------------------

func _employee_of_the_month() -> void:
	for f in state.factions.size():
		if not state.factions[f].alive:
			continue
		var staff: Array[Creature] = []
		for c: Creature in state.creatures.values():
			if c.faction == f and Defs.creature_prop(c.kind, "needs") and not Defs.cprop(c.kind, "temp", false) \
					and not c.career.has("intern"):
				staff.append(c)
		if staff.size() < 2:
			continue
		staff.sort_custom(func(a: Creature, b: Creature) -> bool:
			var sa := int(_file(a)["score"])
			var sb := int(_file(b)["score"])
			return sa > sb or (sa == sb and a.id < b.id))
		var best := staff[0]
		if int(_file(best)["score"]) >= Defs.EOTM_MIN_SCORE:
			_set_career(best, "eotm", int(best.career.get("eotm", 0)) + 1)
			ai.change_mood(best, Defs.EOTM_MOOD)
			for o in staff:
				if o != best:
					ai.change_mood(o, Defs.EOTM_ENVY * (2.5 if has_trait(o, "overachiever") else 1.0))
			sim.emit({"t": GameState.Ev.FX, "fx": "drama_eotm", "id": best.id, "p": best.tile, "f": f})
			var times := int(best.career.get("eotm", 1))
			var again := "" if times <= 1 else " (%s time running)" % _nth(times)
			_queue_memo(f, 7, "Employee of the Month%s: %s, %s! Everyone else is thrilled for them. Thrilled." % [
				again, best.pname, best.ptitle], "drama_eotm", best.tile)
		for o in staff:
			_file(o)["score"] = 0


static func _nth(n: int) -> String:
	if n % 100 in [11, 12, 13]:
		return "%dth" % n
	return "%d%s" % [n, ["th", "st", "nd", "rd", "th", "th", "th", "th", "th", "th"][n % 10]]


# --- Promotions -----------------------------------------------------------------------------------

## Combat.gain_xp: c reached level lv. The rank in the title goes up with it; posts the level memo.
func on_level_up(c: Creature, lv: int) -> void:
	var at := state.grid.idx(c.tile)
	var fl := _file(c)
	var noun := String(fl["noun"])
	if noun == "" or c.pname == "" or Defs.is_hero(c.kind):
		sim.notice(c.faction, "Your %s reached level %d!" % [Defs.creature_title(c.kind), lv], "", "", at)
		return
	var title := DramaNames.title(noun, lv)
	fl["promo"] = state.tick
	fl["score"] = int(fl["score"]) + Defs.EOTM_LEVEL_SCORE
	set_profile(c, c.pname, title, c.traits, c.career)
	sim.emit({"t": GameState.Ev.FX, "fx": "drama_promoted", "id": c.id, "p": c.tile, "lv": lv})
	var text := "Promotion! %s is now %s (level %d)." % [c.pname, title, lv]
	# QA: a busy branch promotes someone every few seconds; only milestones skip the memo queue.
	if lv >= Defs.PROMOTION_MEMO_LEVEL:
		sim.notice(c.faction, text, "", "", at)
	else:
		_queue_memo(c.faction, 1, text, "", c.tile)


# --- Memos --------------------------------------------------------------------------------------

## A drama memo for keeper f waits its turn (p: priority, the best goes first).
func _queue_memo(f: int, p: int, text: String, say: String, at: Vector2i) -> void:
	if f < 0 or f >= _memos.size() or sim.keepers.has(f):
		return
	var q: Array = _memos[f]
	q.append({"p": p, "text": text, "say": say, "at": state.grid.idx(at) if state.grid.in_bounds(at) else -1,
		"until": state.tick + Defs.DRAMA_MEMO_STALE})
	if q.size() > 8:
		q.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["p"]) > int(b["p"]))
		q.resize(8)


## Gossip, credited to the branch's Gossip if it has one.
func _gossip_memo(f: int, p: int, text: String, at: Vector2i) -> void:
	for c: Creature in state.creatures.values():
		if c.faction == f and has_trait(c, "gossip") and c.pname != "" and not text.contains(c.pname):
			text = "Overheard by %s: %s" % [c.pname, text]
			break
	_queue_memo(f, p, text, "", at)


## Actionable memos (resignation letters) skip the queue, a few seconds apart.
func _urgent(f: int, text: String, say: String, at: Vector2i) -> void:
	if f < 0 or f >= _memos.size() or sim.keepers.has(f):
		return
	if state.tick - _urgent_at[f] < Defs.DRAMA_URGENT_GAP:
		_queue_memo(f, 9, text, say, at)
		return
	_urgent_at[f] = state.tick
	sim.notice(f, text, "", say, state.grid.idx(at), 0)


func _flush_memos() -> void:
	for f in _memos.size():
		var q: Array = _memos[f]
		if q.is_empty():
			continue
		var fresh: Array = []
		for m: Dictionary in q:
			if int(m["until"]) > state.tick:
				fresh.append(m)
		_memos[f] = fresh
		if fresh.is_empty():
			continue
		var top: Dictionary = fresh[0]
		for m: Dictionary in fresh:
			if int(m["p"]) > int(top["p"]):
				top = m
		var urgent := int(top["p"]) >= 9 and state.tick - _urgent_at[f] >= Defs.DRAMA_URGENT_GAP
		if state.tick < _memo_next[f] and not urgent:
			continue
		fresh.erase(top)
		if urgent:
			_urgent_at[f] = state.tick
		else:
			_memo_next[f] = state.tick + rng.randi_range(Defs.DRAMA_MEMO_GAP_MIN, Defs.DRAMA_MEMO_GAP_MAX)
		sim.notice(f, String(top["text"]), "", String(top["say"]), int(top["at"]), 0)


# --- CreatureAI hooks ---------------------------------------------------------------------------

## _work_shift, once a second: the shift's output with the traits applied (fractions carry over).
func work_rate(c: Creature, rate: int) -> int:
	if c.traits.is_empty():
		return rate
	var m := 1.0
	if "workaholic" in c.traits:
		m *= tnum("workaholic", "work")
	if "lazy_genius" in c.traits:
		m *= tnum("lazy_genius", "work")
	if "brown_noser" in c.traits:
		var heart := state.factions[c.faction].heart
		m *= tnum("brown_noser", "near") if CreatureAI.cheb(c.tile, heart) <= int(tnum("brown_noser", "radius")) else tnum("brown_noser", "far")
	if "arsonist" in c.traits and rng.randf() < tnum("arsonist", "chance"):
		ignite(state.grid.idx(c.tile), c)
	var fl := _file(c)
	var acc := float(fl["frac"]) + rate * m
	var out := floori(acc)
	fl["frac"] = acc - out
	if "lazy_genius" in c.traits and rng.randf() < tnum("lazy_genius", "crit"):
		var bonus := maxi(1, rate) * int(tnum("lazy_genius", "crit_mult"))
		out += bonus
		sim.emit({"t": GameState.Ev.FX, "fx": "drama_eureka", "id": c.id, "p": c.tile, "amount": bonus})
		if rng.randf() < 0.35:
			_gossip_memo(c.faction, 3, "%s woke up from a nap with a breakthrough: +%d in one go. Nobody knows how." % [c.pname, bonus], c.tile)
	return out


## _tick_needs: how fast it tires (workaholics at work burn through their energy).
func tire_mult(c: Creature, working: bool) -> float:
	return tnum("workaholic", "tire") if working and has_trait(c, "workaholic") else 1.0


## _work_sleep: how fast sleep restores energy.
func sleep_mult(c: Creature) -> float:
	return tnum("insomniac", "sleep") if has_trait(c, "insomniac") else 1.0


## Training: XP gained.
func xp_mult(c: Creature) -> float:
	return tnum("overachiever", "xp") if has_trait(c, "overachiever") else 1.0


## _tick_needs: the second's mood change with traits and office fires nearby.
func mood_delta(c: Creature, b: Dictionary, delta: float) -> float:
	if not state.office_fires.is_empty():
		for i: int in state.office_fires:
			if state.grid.owner[i] == c.faction + 1 and CreatureAI.cheb(state.grid.pos(i), c.tile) <= Defs.OFFICE_FIRE_RADIUS:
				delta += Defs.OFFICE_FIRE_MOOD
				break
	if c.traits.is_empty():
		return delta
	if "penny_pincher" in c.traits and int(b.get("owed", 0)) > 0:
		delta += Defs.MOOD_RATES["unpaid"] * (tnum("penny_pincher", "unpaid") - 1.0)
	if "overachiever" in c.traits and c.level < Mutators.max_level(state) \
			and state.tick - int(_file(c)["promo"]) > int(Defs.TRAIT_PROPS["overachiever"]["patience"]):
		delta += tnum("overachiever", "sulk")
		if rng.randf() < 0.01:
			_gossip_memo(c.faction, 2, "%s asked about their promotion again. Third time today. Maybe train them?" % c.pname, c.tile)
	if "insomniac" in c.traits and c.state == Defs.CState.SLEEP:
		delta += tnum("insomniac", "bed_mood")
	if "drama_queen" in c.traits:
		delta *= tnum("drama_queen", "swing")
	return delta


## _tick_needs: how many times Defs.QUIT_AFTER_SEC it takes to walk out.
func quit_patience(c: Creature) -> float:
	return tnum("loyal", "patience") if has_trait(c, "loyal") else 1.0


## Payday: the wage it asks.
func wage(c: Creature, amount: int) -> int:
	return int(amount * tnum("penny_pincher", "wage")) if has_trait(c, "penny_pincher") else amount


## _decide_needs, after rallies, raids and meetings: sick days, workaholics skipping breaks, hotheads
## and union reps. True if it gave c something to do.
func decide(c: Creature, b: Dictionary) -> bool:
	if not state.drama:
		return false
	# A sick day: sleep it off in bed, then rest where it lies until the day is over.
	if int(c.career.get("sick", 0)) > state.tick:
		if float(b["energy"]) < 90.0:
			var bed := ai._find_bed(c)
			if not bed.is_empty():
				ai._assign(b, bed)
				return true
		ai._set_state(c, Defs.CState.SLEEP, c.tile)
		b["wait"] = Defs.TICK_RATE / 2
		return true
	var rested := float(b["energy"]) >= Defs.ENERGY_LOW and float(b["food"]) >= Defs.FOOD_LOW
	var owed := int(b.get("owed", 0)) > 0
	# Strikes spread from a union rep: owed coworkers close by down tools with them.
	if owed and rested and (has_trait(c, "union_rep") or _rep_near(c)):
		b.erase("assigned")
		if not has_trait(c, "union_rep") and not Defs.cprop(c.kind, "strikes", false) and rng.randf() < 0.3:
			_gossip_memo(c.faction, 3, "%s joined the picket line. Solidarity, apparently." % c.pname, c.tile)
		ai._assign(b, {"type": CreatureAI.Job.STRIKE, "path": []})
		return true
	if c.traits.is_empty():
		return false
	if "hothead" in c.traits and rested and float(b["mood"]) < tnum("hothead", "brawl_mood") and rng.randf() < tnum("hothead", "brawl_chance"):
		var fight := ai._find_victim(c)
		if not fight.is_empty():
			ai._assign(b, fight)
			b["hits"] = 0
			return true
	if "workaholic" in c.traits and float(b["energy"]) >= tnum("workaholic", "energy") and float(b["food"]) >= tnum("workaholic", "food") \
			and c.hp >= Defs.max_hp(c.kind, c.level) * Defs.HEAL_BELOW and float(b["mood"]) >= Defs.MOOD_FIGHT \
			and not (owed and Defs.cprop(c.kind, "strikes", false)):
		return _work_job(c, b)
	return false


func _rep_near(c: Creature) -> bool:
	var r := int(Defs.TRAIT_PROPS["union_rep"]["radius"])
	for t: Vector2i in _reps[c.faction]:
		if CreatureAI.cheb(t, c.tile) <= r:
			return true
	return false


## A shift in c's work room (the same search as CreatureAI's).
func _work_job(c: Creature, b: Dictionary) -> bool:
	var room: int = Defs.cprop(c.kind, "work_room", Defs.Room.NONE)
	if room == Defs.Room.NONE or sim.rooms_of(c.faction, room) == 0:
		return false
	var g := state.grid
	var f := c.faction
	var spot := ai._find(c, func(_p: Vector2i, i: int) -> bool:
		return g.room[i] == room and g.owner[i] == f + 1 and not ai.work_reserved.has(i))
	if spot.is_empty():
		return false
	ai.work_reserved[g.idx(spot["stand"])] = c.id
	spot["type"] = CreatureAI.Job.WORK
	ai._assign(b, spot)
	return true


## Combat.hit: hotheads hit harder, and so does anyone fighting next to a team player.
func hit_damage(attacker: Creature, dmg: int) -> int:
	if not state.drama or attacker.faction < 0 or attacker.faction >= _team.size():
		return dmg
	var m := 1.0
	if has_trait(attacker, "hothead"):
		m *= tnum("hothead", "damage")
	var r := int(Defs.TRAIT_PROPS["team_player"]["radius"])
	for t: Creature in _team[attacker.faction]:
		if t.id != attacker.id and CreatureAI.cheb(t.tile, attacker.tile) <= r:
			m *= tnum("team_player", "damage")
			break
	return maxi(1, int(dmg * m)) if m != 1.0 else dmg


## Brawls between colleagues: hotheads hit harder there too.
func brawl_damage(c: Creature, dmg: int) -> int:
	return int(dmg * tnum("hothead", "damage")) if has_trait(c, "hothead") else dmg


## _work_combat: a coward runs once hurt.
func flees(c: Creature) -> bool:
	return has_trait(c, "coward") and c.hp < Defs.max_hp(c.kind, c.level) * tnum("coward", "flee")


## The hand slapped c: a kleptomaniac coughs up, a letter gets torn up, the loyal shrug it off.
func on_slapped(c: Creature, b: Dictionary) -> void:
	sim.head_office.on_slap(c)
	if c.traits.is_empty() and c.career.is_empty():
		return
	if has_trait(c, "loyal") and Defs.creature_prop(c.kind, "needs"):
		b["mood"] = clampf(float(b["mood"]) - Defs.MOOD_SLAP * (1.0 - tnum("loyal", "slap")), 0.0, 100.0)
		ai._sync_needs(c, b)
	var fl := _file(c)
	if int(fl["pocket"]) > 0 and c.faction >= 0 and c.faction < state.factions.size():
		var n := int(fl["pocket"])
		fl["pocket"] = 0
		var fac := state.factions[c.faction]
		sim.set_resources(c.faction, fac.gold + n, fac.souls)
		sim.emit({"t": GameState.Ev.FX, "fx": "drama_coughs_up", "id": c.id, "p": c.tile, "amount": n})
		_urgent(c.faction, "You slapped %s and %d gold fell out of their pockets. 'I was keeping it safe!'" % [c.pname, n], "", c.tile)
	if int(c.career.get("letter", 0)) > 0:
		_withdraw(c, b, "a slap")


## The hand dropped c. On its own portal, when the drop asked to fire it (the keeper confirmed;
## b["fire"]): fired (true: it's gone). On its work room, Break Room or Lair: its resignation letter
## is torn up.
func on_dropped(c: Creature, b: Dictionary) -> bool:
	var g := state.grid
	var i := g.idx(c.tile)
	var asked: bool = b.get("fire", false)
	b.erase("fire")
	if asked and can_fire(state, c) and g.kind[i] == Defs.Tile.PORTAL and g.owner[i] == c.faction + 1:
		fire(c)
		return true
	if int(c.career.get("letter", 0)) > 0:
		var room := g.room[i]
		if g.owner[i] == c.faction + 1 and (room == int(Defs.cprop(c.kind, "work_room", Defs.Room.NONE)) \
				or room == Defs.Room.BREAK_ROOM or room == Defs.Room.LAIR):
			_withdraw(c, b, "a change of scenery")
	return false


## Payday paid c what it was owed.
func on_paid(c: Creature) -> void:
	if int(c.career.get("letter", 0)) > 0:
		_withdraw(c, ai.brain(c), "payday")


## Whether c is staff its keeper may fire (drop on its own portal): with office drama on, a living
## employee with needs (no imps, heroes or neutrals). The hand asks before it sends such a drop.
static func can_fire(st: GameState, c: Creature) -> bool:
	return st.drama and c.faction >= 0 and Defs.creature_prop(c.kind, "needs") and not Defs.is_hero(c.kind) and c.hp > 0


## Dropped on the portal: "you're fired". It walks out; coworkers feel it (union reps most).
func fire(c: Creature) -> void:
	var f := c.faction
	if not fire_explained.has(f) and not sim.keepers.has(f):
		# QA: the first time, Head Office spells out what just happened.
		fire_explained[f] = true
		sim.notice(f, "Head Office: dropping staff on your own Portal fires them, for good. Their coworkers take it badly (Union Reps most). HR will always ask you first.",
			"", "", state.grid.idx(c.tile), 0)
	sim.head_office.on_fired(c)
	_set_career(c, "fired", true)
	for o: Creature in state.creatures.values():
		if o.faction == f and o.id != c.id and Defs.creature_prop(o.kind, "needs"):
			ai.change_mood(o, -10.0 if has_trait(o, "union_rep") else -2.0)
	sim.emit({"t": GameState.Ev.FX, "fx": "drama_fired", "id": c.id, "p": c.tile, "f": f})
	sim.despawn_creature(c, "quit")


## Simulation.despawn_creature, reason "quit": the memo for c walking out (true: posted it).
func quit_notice(c: Creature) -> bool:
	if c.pname == "":
		return false
	var at := state.grid.idx(c.tile)
	if c.career.has("intern") or c.career.has("cut"):
		return true  # HeadOffice tells these
	if c.career.get("fired", false):
		var line: String = FIRED_QUOTES[rng.randi_range(0, FIRED_QUOTES.size() - 1)]
		sim.notice(c.faction, "You let %s go. %s" % [who(c), line], "", "drama_fired", at)
		return true
	if c.faction < 0 or c.faction >= state.factions.size() or not state.factions[c.faction].alive:
		return true
	var quote: String = QUIT_QUOTES[rng.randi_range(0, QUIT_QUOTES.size() - 1)]
	sim.notice(c.faction, "%s quit: '%s'" % [who(c), quote], "", "quit", at)
	return true


## CreatureAI._work_fight: a brawl ended with a knock-out.
func brawl(c: Creature, victim: Creature) -> void:
	if not state.drama or c.pname == "" or victim.pname == "":
		sim.notice(c.faction, "Your %s knocked out %s in a brawl!" % [Defs.creature_title(c.kind), Defs.with_article(Defs.creature_title(victim.kind))])
		return
	var room := state.grid.get_room(victim.tile)
	var where := " in the %s" % Defs.room_prop(room, "name") if room != Defs.Room.NONE and room != Defs.Room.HEART else ""
	var line: String = BRAWL_LINES[rng.randi_range(0, BRAWL_LINES.size() - 1)]
	_gossip_memo(c.faction, 5, line % [c.pname, victim.pname, where], victim.tile)


# --- Office fires ---------------------------------------------------------------------------------

func burning(i: int) -> bool:
	return state.office_fires.has(i)


## Set tile i on fire (by: the arsonist, or null when it spread).
func ignite(i: int, by: Creature) -> void:
	var g := state.grid
	var f := g.owner[i] - 1
	var room := g.room[i]
	if f < 0 or room == Defs.Room.NONE or room == Defs.Room.HEART or room == Defs.Room.LAIR or state.office_fires.has(i):
		return
	var n := 0
	for j: int in state.office_fires:
		if g.owner[j] == f + 1:
			n += 1
	if n >= Defs.OFFICE_FIRES_MAX:
		return
	sim.emit({"t": GameState.Ev.OFFICE_FIRE, "i": i, "u": state.tick})
	sim.emit({"t": GameState.Ev.FX, "fx": "server_fire", "p": g.pos(i), "f": f})
	_spread.erase(i)
	# Nobody works, trains, sits or eats on a burning tile.
	for d: Dictionary in [ai.work_reserved, ai.eat_reserved]:
		if d.has(i):
			var o := state.get_creature(int(d[i]))
			if o:
				ai._finish_job(o, ai.brain(o))
		d[i] = -1
	if by:
		var line: String = ARSON_LINES[rng.randi_range(0, ARSON_LINES.size() - 1)]
		_urgent(f, "Fire in the %s! %s" % [Defs.room_prop(room, "name"), line % by.pname], "drama_fire", g.pos(i))
	ai.wake_idle(f)


func _put_out(i: int) -> void:
	sim.emit({"t": GameState.Ev.OFFICE_FIRE, "i": i, "u": -1})
	_spread.erase(i)
	fire_reserved.erase(i)
	for d: Dictionary in [ai.work_reserved, ai.eat_reserved]:
		if int(d.get(i, 0)) == -1:
			d.erase(i)


func _tick_fires() -> void:
	if state.office_fires.is_empty():
		return
	var g := state.grid
	var tiles := state.office_fires.keys()
	tiles.sort()
	for i: int in tiles:
		var room := g.room[i]
		if room == Defs.Room.NONE or room == Defs.Room.HEART:
			_put_out(i)
			continue
		var age := state.tick - int(state.office_fires[i])
		var f := g.owner[i] - 1
		if age >= Defs.OFFICE_FIRE_RUIN_TICKS:
			_put_out(i)
			sim.emit({"t": GameState.Ev.ROOM, "p": g.pos(i), "r": Defs.Room.NONE, "v": 0})
			sim.emit({"t": GameState.Ev.FX, "fx": "meltdown", "p": g.pos(i), "f": f})
			_queue_memo(f, 6, "A tile of your %s burned down. The Arsonist says it was 'like that when they found it'." % \
				Defs.room_prop(room, "name"), "", g.pos(i))
		elif age >= Defs.OFFICE_FIRE_SPREAD_TICKS and not _spread.has(i):
			_spread[i] = true
			for d in Grid.DIRS4:
				var q: Vector2i = g.pos(i) + d
				if g.in_bounds(q) and g.room[g.idx(q)] == room and g.owner[g.idx(q)] == f + 1 and not burning(g.idx(q)):
					ignite(g.idx(q), null)
					break


## Imps: the nearest office fire of their keeper nobody is on yet.
func fire_job(c: Creature) -> Dictionary:
	if state.office_fires.is_empty():
		return {}
	var g := state.grid
	var targets := {}
	for i: int in state.office_fires:
		if g.owner[i] == c.faction + 1 and not fire_reserved.has(i):
			targets[i] = true
	if targets.is_empty():
		return {}
	var job := ai._find(c, func(p: Vector2i, i: int) -> bool:
		if targets.has(i):
			return true
		for d in Grid.DIRS8:
			var q: Vector2i = p + d
			if g.in_bounds(q) and targets.has(g.idx(q)):
				return true
		return false)
	if job.is_empty():
		return {}
	var stand: Vector2i = job["stand"]
	var at := g.idx(stand)
	if not targets.has(at):
		for d in Grid.DIRS8:
			var q: Vector2i = stand + d
			if g.in_bounds(q) and targets.has(g.idx(q)):
				at = g.idx(q)
				break
	job["type"] = JOB_DOUSE
	job["fire"] = g.pos(at)
	fire_reserved[at] = c.id
	return job


func work(c: Creature, b: Dictionary, job: Dictionary) -> void:
	var fp: Vector2i = job.get("fire", CreatureAI.NO_TILE)
	var i := state.grid.idx(fp) if state.grid.in_bounds(fp) else -1
	if i < 0 or not burning(i) or CreatureAI.cheb(c.tile, fp) > 1:
		ai._finish_job(c, b)
		return
	if c.state != Defs.CState.REINFORCE or c.target != fp:
		ai._set_state(c, Defs.CState.REINFORCE, fp)
		b["work"] = 0
		sim.emit({"t": GameState.Ev.FX, "fx": "extinguish", "id": c.id, "p": fp})
	b["work"] += 1
	if b["work"] < Defs.EXTINGUISH_TICKS:
		return
	_put_out(i)
	sim.emit({"t": GameState.Ev.FX, "fx": "extinguished", "id": c.id, "p": fp})
	ai._finish_job(c, b)


func drop(c: Creature, _b: Dictionary, job: Dictionary) -> void:
	if job.has("fire") and state.grid.in_bounds(job["fire"]):
		ai._release(fire_reserved, state.grid.idx(job["fire"]), c.id)


# --- Lines ----------------------------------------------------------------------------------------

const RESIGN_QUOTES: Array[String] = [
	"I'm going to work for Heaven's HR. Don't call me.",
	"I have accepted a position in Purgatory. It's a lateral move, but the coffee is free.",
	"Please consider this my two seconds' notice.",
	"I'm leaving to pursue my passion: literally anything else.",
	"My therapist says this branch is 'a lot'.",
	"Effective immediately-ish, I quit. Unless something changes. Hint.",
	"Thank you for the opportunity to suffer. I'll be suffering elsewhere.",
	"I've been headhunted by a nicer circle of Hell.",
	"I am resigning to spend more time with my torments.",
	"Per my last fourteen complaints: I'm done.",
]
const STAY_QUOTES: Array[String] = ["Fine. I'll stay. For now.", "...Okay. That actually helped.",
	"I'll give it one more fiscal quarter.", "Was that a raise? It felt like a raise.", "Fine. But I'm telling HR."]
const QUIT_QUOTES: Array[String] = [
	"I'm going to work for Heaven's HR. Don't call me.",
	"Good luck finding someone else who'll put up with this.",
	"I'm taking the stapler. It's mine now.",
	"Tell the Boss I said nothing, because I'm not allowed to say what I think.",
	"I left a one-star review on the portal on my way out.",
	"Don't worry, I trained my replacement. There is no replacement.",
	"Off to Limbo. The hours are better.",
	"I've had better management from a lava pit.",
]
const FIRED_QUOTES: Array[String] = ["They took the stapler.", "Security escorted them out. Security was an imp.",
	"Their exit interview was one word long.", "The cardboard box was already waiting.", "Head Office calls it 'rightsizing'."]
const BURNOUT_QUOTES: Array[String] = ["It's not you. It's the job.", "I can hear colours now.",
	"I've answered 400 emails and I don't know who I am.", "Wake me up when it's payday.", "I need a holiday. In Hell."]
const BRAWL_LINES: Array[String] = [
	"%s and %s had words%s. Words and fists. Mostly fists.",
	"%s settled a disagreement with %s%s. The disagreement was about the thermostat.",
	"%s knocked %s out cold%s. Witnesses describe it as 'a frank exchange of views'.",
	"%s and %s took a meeting%s. It went badly for one of them.",
]
const GOOD_GOSSIP: Array[String] = [
	"%s told everyone %s is 'actually really nice'. Morale is up. Suspiciously.",
	"%s and %s spent ten minutes complimenting the snacks. Everyone feels better.",
	"%s keeps saying %s will be Employee of the Month. The mood is catching.",
]
const BAD_GOSSIP: Array[String] = [
	"%s told %s what the Boss 'really thinks of them'. It's spreading.",
	"%s and %s started a group chat called 'Exit Strategy'.",
	"%s convinced %s that the vending machine is rigged. It is, but still.",
]
const ARSON_LINES: Array[String] = [
	"Witnesses say %s was 'just warming their hands'.",
	"%s insists the fire was there when they arrived.",
	"%s calls it 'a controlled burn of the backlog'.",
	"%s says the room 'needed more ambience'.",
]
