class_name OverlayDemo
extends Node
## --overlay-demo (dev, single player host): lines up your staff, a rival keeper's staff and
## heroes next to the Boss's room, frozen in poses, and replays the creature-overlay FX on a loop
## (hits, a rescue carry, a headhunt with its NEW HIRE contract and HIRED! stamp, a rally) so
## screenshots show tags, faction dress and effects without waiting for a real fight.
## Host-side setup like DevScenarios: everything goes through sim.emit, so clients stay in sync.

const FAKE_CARRIED := 99

var _sim: Simulation
var _f := 0
var _rival := 1
var _pairs: Array = []      # [attacker id, victim id]
var _carry := Vector2i(-1, -1)  # imp id, carried id
var _hire := -1
var _rally := Vector2i(-1, -1)
var _t := 0.0
var _next_hit := 0.0
var _next_hire := 2.5
var _next_rally := 1.0
## Shown from behind (back view art, near limbs swapped): my troll and the rival goblin.
var _backs: Array = []


static func start(parent: Node, sim: Simulation, f: int) -> void:
	var d := OverlayDemo.new()
	d.name = "OverlayDemo"
	d._sim = sim
	d._f = f
	parent.add_child(d)
	d._setup()


func _setup() -> void:
	var s := _sim.state
	var g := s.grid
	_rival = 1 if s.factions.size() > 1 and _f != 1 else 0
	var h := s.factions[_f].heart
	var level := g.get_elev(h)
	for y in range(h.y + 3, h.y + 11):
		for x in range(h.x - 3, h.x + 11):
			_sim.emit({"t": GameState.Ev.TILE, "p": Vector2i(x, y), "k": Defs.Tile.FLOOR, "o": _f, "h": 0, "e": level})
	var C := Defs.Creature
	var S := Defs.CState
	# kind, faction, dx, dy, level, hp fraction, state
	var cast := [
		[C.GOBLIN, _f, 0, 4, 2, 1.0, S.IDLE], [C.TROLL, _f, 1, 4, 4, 0.55, S.IDLE],
		[C.SUCCUBUS, _f, 2, 4, 3, 0.8, S.FIGHT], [C.SUCCUBUS, _rival, 3, 4, 2, 0.6, S.FIGHT],
		[C.IMP, _f, 4, 4, 1, 0.4, S.IDLE], [C.IMP, _f, 5, 4, 1, 1.0, S.IDLE],
		[C.GOBLIN, _rival, 0, 5, 1, 1.0, S.IDLE], [C.TROLL, _rival, 1, 5, 3, 1.0, S.IDLE],
		[C.HELLHOUND, _rival, 2, 5, 4, 0.3, S.FIGHT], [C.ANGEL, Defs.HEROES, 3, 5, 3, 0.7, S.FIGHT],
		[C.IMP, _rival, 4, 5, 1, 1.0, S.IDLE], [C.HELLHOUND, _f, 5, 5, 5, 1.0, S.IDLE],
		[C.GOBLIN, _f, 0, 6, 2, 0.0, S.DOWN], [C.HELLHOUND, _rival, 1, 6, 2, 0.0, S.DOWN],
		[C.IMP, _f, 2, 6, 1, 1.0, S.WALK], [C.TROLL, _f, 2, 6, 3, 0.1, FAKE_CARRIED],
		[C.SUCCUBUS, _rival, 4, 6, 2, 0.0, S.SLEEP],
	]
	var ids := []
	for e in cast:
		var c := _sim.spawn_creature(e[0], e[1], h + Vector2i(e[2], e[3]), e[4])
		ids.append(c.id)
		_sim.emit({"t": GameState.Ev.HP, "id": c.id, "hp": int(round(c.hp * float(e[5])))})
		_sim.emit({"t": GameState.Ev.STATE, "id": c.id, "s": e[6], "tg": c.tile + Vector2i(1, 0)})
		_freeze(c)
	for c: Creature in s.creatures.values():
		_freeze(c)
	_pairs = [[ids[2], ids[3]], [ids[3], ids[2]], [ids[8], ids[9]], [ids[9], ids[8]]]
	_carry = Vector2i(ids[14], ids[15])
	_hire = ids[16]
	_backs = [ids[1], ids[6]]
	_rally = h + Vector2i(5, 7)
	_sim.emit({"t": GameState.Ev.RALLY, "f": _f, "p": _rally})
	# The view only knows the SIM's CARRIED state once it exists; until then fake one.
	if Defs.CState.get("CARRIED", -1) < 0:
		PaperPuppet.CARRIED = FAKE_CARRIED
	else:
		_sim.emit({"t": GameState.Ev.STATE, "id": ids[15], "s": Defs.CState.get("CARRIED"), "tg": Vector2i(-1, -1)})
	_fx({"fx": "rescue_pickup", "id": _carry.x, "v": _carry.y, "p": h + Vector2i(2, 6)})
	_fx({"fx": "headhunt_start", "id": _hire, "p": h + Vector2i(4, 6)})


func _freeze(c: Creature) -> void:
	_sim.ai.brain(c)["wait"] = 1000000


func _fx(ev: Dictionary) -> void:
	ev["t"] = GameState.Ev.FX
	_sim.emit(ev)


func _process(delta: float) -> void:
	_t += delta
	var view := get_parent() as WorldView
	for id: int in _backs:
		var p := view.creatures.get_puppet(id) if view else null
		if p:
			p.set_back_view(true)
	if _t >= _next_hit:
		_next_hit = _t + 0.45
		var pair: Array = _pairs[randi() % _pairs.size()]
		var v := _sim.state.get_creature(pair[1])
		if v:
			_fx({"fx": "strike", "id": pair[0], "victim": pair[1], "p": v.tile, "dmg": 3 + randi() % 6})
	if _t >= _next_hire:
		_next_hire = _t + 4.0
		var c := _sim.state.get_creature(_hire)
		if c:
			_fx({"fx": "headhunted", "id": _hire, "f": _f, "p": c.tile})
			_fx({"fx": "headhunt_start", "id": _hire, "p": c.tile})
	if _t >= _next_rally:
		_next_rally = _t + 3.0
		_fx({"fx": "rally", "f": _f, "p": _rally})

