class_name FogSight
extends RefCounted
## What the local keeper sees right now, on the client (fog of war, see Explore): its territory
## (and the tiles next to it) plus what its creatures can see. Refreshed a few times a second.
## Your own creatures always show; everyone else only inside current sight, except sleepers on
## explored ground (neutral staff dozing in an abandoned office stay where you last saw them).

const REFRESH_SEC := 0.25

var client: Client
var _mask := PackedByteArray()
var _t := 0.0


func _init(c: Client) -> void:
	client = c


func active() -> bool:
	return client and client.is_ready() and client.faction >= 0 and Explore.fog_on(client.state)


func update(delta: float) -> void:
	_t -= delta
	if _t > 0.0 or not active():
		return
	_t = REFRESH_SEC
	var s := client.state
	var g := s.grid
	var f := client.faction
	var n := g.width * g.height
	if _mask.size() != n:
		_mask.resize(n)
	_mask.fill(0)
	var mine := f + 1
	var w := g.width
	for i in n:
		if g.owner[i] == mine:
			_mask[i] = 1
			var x := i % w
			if x > 0:
				_mask[i - 1] = 1
			if x < w - 1:
				_mask[i + 1] = 1
			if i >= w:
				_mask[i - w] = 1
			if i + w < n:
				_mask[i + w] = 1
	for c: Creature in s.creatures.values():
		if c.faction != f or c.state == Defs.CState.HELD:
			continue
		for i in Explore.sight(g, c.tile, Explore.sight_radius(c.kind)):
			_mask[i] = 1


## Is tile p in the local keeper's sight right now (always without fog)?
func in_sight(p: Vector2i) -> bool:
	if not active() or _mask.is_empty():
		return true
	var g := client.state.grid
	return g.in_bounds(p) and _mask[g.idx(p)] != 0


## Should creature c be drawn for the local keeper?
func shows(c: Creature) -> bool:
	if c.faction == client.faction or not active():
		return true
	if c.state == Defs.CState.SLEEP and c.faction == Defs.NEUTRAL:
		return Explore.known(client.state, client.faction, client.state.grid.idx(c.tile))
	return in_sight(c.tile) or in_sight(c.from_tile)
