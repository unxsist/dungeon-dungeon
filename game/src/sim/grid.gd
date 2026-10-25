class_name Grid
extends RefCounted
## Tile grid with elevation. Stored as packed layers so snapshots are compact.

const DIRS4: Array[Vector2i] = [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]
const DIRS8: Array[Vector2i] = [
	Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0),
	Vector2i(1, -1), Vector2i(1, 1), Vector2i(-1, 1), Vector2i(-1, -1),
]

var width := 0
var height := 0
var kind := PackedByteArray()
var elev := PackedByteArray()
## 0 = unowned, otherwise faction id + 1
var owner := PackedByteArray()
var hp := PackedInt32Array()
## Bitmask of factions that marked the tile for digging
var marks := PackedByteArray()


func _init(w: int = 0, h: int = 0) -> void:
	width = w
	height = h
	var n := w * h
	kind.resize(n)
	elev.resize(n)
	owner.resize(n)
	hp.resize(n)
	marks.resize(n)


func idx(p: Vector2i) -> int:
	return p.y * width + p.x


func pos(i: int) -> Vector2i:
	return Vector2i(i % width, i / width)


func in_bounds(p: Vector2i) -> bool:
	return p.x >= 0 and p.y >= 0 and p.x < width and p.y < height


func get_kind(p: Vector2i) -> int:
	return kind[idx(p)]


func get_elev(p: Vector2i) -> int:
	return elev[idx(p)]


## Returns the owning faction id, or Defs.NO_FACTION.
func get_owner(p: Vector2i) -> int:
	return owner[idx(p)] - 1


func is_owned_by(p: Vector2i, faction: int) -> bool:
	return owner[idx(p)] == faction + 1


func is_marked_by(p: Vector2i, faction: int) -> bool:
	return (marks[idx(p)] & (1 << faction)) != 0


func is_walkable(p: Vector2i) -> bool:
	return in_bounds(p) and Defs.is_walkable_kind(kind[idx(p)])


## Can a creature step from a to the adjacent (8-neighbour) tile b?
## Diagonal steps may not cut corners past blocked tiles.
func can_step(a: Vector2i, b: Vector2i) -> bool:
	if not is_walkable(b):
		return false
	if absi(int(elev[idx(a)]) - int(elev[idx(b)])) > Defs.MAX_STEP:
		return false
	var d := b - a
	if d.x != 0 and d.y != 0:
		var c1 := Vector2i(b.x, a.y)
		var c2 := Vector2i(a.x, b.y)
		if not is_walkable(c1) or not is_walkable(c2):
			return false
		var ea := int(elev[idx(a)])
		if absi(ea - int(elev[idx(c1)])) > Defs.MAX_STEP or absi(ea - int(elev[idx(c2)])) > Defs.MAX_STEP:
			return false
	return true


## Is any 4-neighbour of p owned by the faction?
func touches_faction(p: Vector2i, faction: int) -> bool:
	for d in DIRS4:
		var q := p + d
		if in_bounds(q) and owner[idx(q)] == faction + 1:
			return true
	return false


func to_dict() -> Dictionary:
	return {
		"w": width, "h": height,
		"kind": kind, "elev": elev, "owner": owner, "hp": hp, "marks": marks,
	}


static func from_dict(d: Dictionary) -> Grid:
	var g := Grid.new()
	g.width = d["w"]
	g.height = d["h"]
	g.kind = d["kind"]
	g.elev = d["elev"]
	g.owner = d["owner"]
	g.hp = d["hp"]
	g.marks = d["marks"]
	return g
