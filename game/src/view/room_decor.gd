class_name RoomDecor
extends Node3D
## Furnishes rooms with the 3D props from assets/models (built by art/blender/props.py).
##
## Layout is decided per tile from the room's shape, so rooms look designed, not tiled:
##   outline tiles get the tall pieces, backed onto a dungeon wall where there is one (never
##   onto the south edge, which faces the default camera), facing inwards; inner tiles get
##   free-standing pieces on a checker pattern, which leaves walkways.
## use_spot() tells the creature layer where a creature stands (or lies) to use a tile.

const EDGE_PUSH := 1.15          ## how far edge props sit from the tile centre, towards the wall
const FILL_UPDATE_SEC := 0.4

## Half depth of each prop (front to back), to stand a user right in front of it.
const DEPTH := {
	"vending": 0.5, "coffee_machine": 0.45, "bookshelf": 0.38, "desk": 0.55, "filing_cabinet": 0.4,
	"workbench": 0.63, "crates": 0.5, "anvil": 0.4, "coins_small": 0.8, "coins_large": 1.3, "chest": 0.55,
	"table_round": 0.0, "bed": 0.0, "training_dummy": 0.45, "punching_bag": 0.45,
}

var client: Client
## tile index -> {node, model, pos, rot}
var _tiles: Dictionary = {}
var _dirty: Dictionary = {}
var _fill_timer := 0.0


func setup(c: Client) -> void:
	client = c
	for t in _tiles.values():
		t["node"].queue_free()
	_tiles.clear()
	var g := client.state.grid
	for i in g.room.size():
		if g.room[i] != Defs.Room.NONE:
			_dirty[i] = true


## A room tile changed: its neighbours' layout may change too (edges move).
func refresh_tile(p: Vector2i) -> void:
	var g := client.state.grid
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			var q := p + Vector2i(dx, dy)
			if g.in_bounds(q):
				_dirty[g.idx(q)] = true


func _process(delta: float) -> void:
	if not client or not client.is_ready():
		return
	for i: int in _dirty.keys():
		_layout_tile(i)
	_dirty.clear()
	_fill_timer -= delta
	if _fill_timer <= 0.0:
		_fill_timer = FILL_UPDATE_SEC
		_update_treasuries()
		_update_vending()


## Where a creature using tile p should stand. Returns {pos, lie}.
func use_spot(p: Vector2i) -> Dictionary:
	var g := client.state.grid
	var center := TerrainMesher.tile_center(g, p)
	var t: Dictionary = _tiles.get(g.idx(p), {})
	if t.is_empty():
		return {"pos": center, "lie": false}
	var model: String = t["model"]
	if model == "bed":
		return {"pos": center + Vector3(0, 0.82, 0), "lie": true}
	var rot: float = t["rot"]
	var front := Vector3(sin(rot), 0, cos(rot))
	if model == "table_round":
		# Sit at the stool on the right-hand side.
		return {"pos": t["pos"] + Vector3(1.15, 0, -0.49).rotated(Vector3.UP, rot), "lie": false}
	return {"pos": t["pos"] + front * (float(DEPTH.get(model, 0.5)) + 0.55), "lie": false}


## Room outline directions of tile p, split into [walls, open]: walls border solid
## rock/earth (tall furniture goes there), open edges border walkable floor.
func _edge_dirs(p: Vector2i) -> Array:
	var g := client.state.grid
	var i := g.idx(p)
	var walls: Array[Vector2i] = []
	var open: Array[Vector2i] = []
	for d in Grid.DIRS4:
		var q := p + d
		if not g.in_bounds(q) or Defs.is_solid(g.get_kind(q)):
			walls.append(d)
			continue
		var qi := g.idx(q)
		if g.room[qi] != g.room[i] or g.owner[qi] != g.owner[i]:
			open.append(d)
	return [walls, open]


## Pick the prop for a tile: [model, facing edge (or ZERO), against_wall].
func _choose(p: Vector2i) -> Array:
	var g := client.state.grid
	var i := g.idx(p)
	var room := g.room[i]
	var dirs := _edge_dirs(p)
	var walls: Array[Vector2i] = dirs[0]
	var open: Array[Vector2i] = dirs[1]
	# Tall furniture backs onto real walls first, else onto any outline edge except the south
	# one: from the default camera a south-edge piece would only show its back.
	var wall: Vector2i = walls[0] if not walls.is_empty() else Vector2i.ZERO
	if wall == Vector2i.ZERO:
		for d: Vector2i in open:
			if d != Vector2i(0, 1):
				wall = d
				break
	var any_edge: Vector2i = wall if wall != Vector2i.ZERO else (open[0] if not open.is_empty() else Vector2i.ZERO)
	var even := (p.x + p.y) % 2 == 0
	var h := (p.x * 73 + p.y * 151) % 7
	match room:
		Defs.Room.LAIR:
			return ["bed", any_edge, false]
		Defs.Room.TREASURY:
			return ["coins_small", Vector2i.ZERO, false]  # swapped by fill level in _update_treasuries
		Defs.Room.BREAK_ROOM:
			if wall != Vector2i.ZERO:
				return ["vending" if even else ("coffee_machine" if h < 4 else ""), wall, true]
			return ["table_round" if even else "", Vector2i.ZERO, false]
		Defs.Room.LIBRARY:
			if wall != Vector2i.ZERO:
				return ["bookshelf", wall, true]
			return ["desk" if even else ("filing_cabinet" if h < 3 else ""), Vector2i.ZERO, false]
		Defs.Room.WORKSHOP:
			if wall != Vector2i.ZERO:
				return ["workbench" if even else "crates", wall, true]
			return ["anvil" if even else ("crates" if h < 2 else ""), Vector2i.ZERO, false]
		Defs.Room.TRAINING:
			if wall != Vector2i.ZERO:
				return ["punching_bag" if even else "", wall, true]
			return ["training_dummy" if even else "", Vector2i.ZERO, false]
	return ["", Vector2i.ZERO, false]


func _layout_tile(i: int) -> void:
	var g := client.state.grid
	var p := g.pos(i)
	var choice := _choose(p) if g.room[i] != Defs.Room.HEART else ["", Vector2i.ZERO, false]
	var model: String = choice[0]
	var edge: Vector2i = choice[1]
	var against_wall: bool = choice[2]
	var old: Dictionary = _tiles.get(i, {})
	if model == "":
		if not old.is_empty():
			old["node"].queue_free()
			_tiles.erase(i)
		return
	var center := TerrainMesher.tile_center(g, p)
	var pos := center
	var rot := 0.0
	if model == "bed":
		# Headboard towards the edge: the headboard points along local -X, which rotation_y
		# maps to (-cos, sin); solve for the edge direction.
		if edge != Vector2i.ZERO:
			rot = atan2(float(edge.y), -float(edge.x))
	elif against_wall:
		pos = center + Vector3(edge.x, 0, edge.y) * EDGE_PUSH
		rot = atan2(-float(edge.x), -float(edge.y))  # front (+Z) faces away from the wall
	else:
		# Free-standing pieces face the default camera side (+Z), slightly varied.
		rot = float((p.x * 31 + p.y * 17) % 4) * 0.12 - 0.18
	_place(i, model, pos, rot)


func _place(i: int, model: String, pos: Vector3, rot: float) -> void:
	var old: Dictionary = _tiles.get(i, {})
	if not old.is_empty() and old["model"] == model:
		old["node"].position = pos
		old["node"].rotation.y = rot
		old["pos"] = pos
		old["rot"] = rot
		return
	if not old.is_empty():
		old["node"].queue_free()
	var node := Models.instance(model)
	node.position = pos
	node.rotation.y = rot
	add_child(node)
	_tiles[i] = {"node": node, "model": model, "pos": pos, "rot": rot}


## Gold beyond what the heart holds fills treasury tiles in order; heaps grow with it.
func _update_treasuries() -> void:
	var g := client.state.grid
	for f in client.state.factions:
		var stored := maxi(0, f.gold - Defs.HEART_GOLD_CAPACITY)
		var ids := _tiles.keys()
		ids.sort()
		for i: int in ids:
			if g.room[i] != Defs.Room.TREASURY or g.owner[i] != f.id + 1:
				continue
			var fill := clampf(float(stored) / Defs.TREASURY_TILE_CAPACITY, 0.0, 1.0)
			stored = maxi(0, stored - Defs.TREASURY_TILE_CAPACITY)
			var t: Dictionary = _tiles[i]
			var p := g.pos(i)
			var want := "coins_small"
			if fill > 0.6:
				want = "chest" if (p.x * 7 + p.y * 3) % 9 == 0 else "coins_large"
			if t["model"] != want:
				_place(i, want, t["pos"], t["rot"])
			var node: Node3D = _tiles[i]["node"]
			node.visible = fill > 0.02
			node.scale = Vector3.ONE * lerpf(0.75, 1.0, fill)


func _update_vending() -> void:
	var g := client.state.grid
	for i: int in _tiles:
		var t: Dictionary = _tiles[i]
		if t["model"] != "vending":
			continue
		var p := g.pos(i)
		var stock := g.room_val[i]
		for d in Grid.DIRS4:
			var q := p + d
			if g.in_bounds(q) and g.get_room(q) == Defs.Room.BREAK_ROOM and not _tiles.has(g.idx(q)):
				stock += g.room_val[g.idx(q)]
		var lit := stock > 0
		if t.get("lit", true) != lit:
			t["lit"] = lit
			Models.set_glow(t["node"], "snack_window", 1.6 if lit else 0.0)
