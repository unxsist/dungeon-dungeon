class_name RoomProps
extends Node3D
## Paper cut-out furniture standing on room tiles: treasury gold piles (sized by
## how much gold is stored), lair cots, break room vending machines (dimmed when
## sold out).

const PROPS := {
	Defs.Room.TREASURY: {"tex": "res://assets/props/coins.svg", "width": 3.0},
	Defs.Room.LAIR: {"tex": "res://assets/props/cot.svg", "width": 3.4},
	Defs.Room.BREAK_ROOM: {"tex": "res://assets/props/vending.svg", "width": 2.1},
	Defs.Room.LIBRARY: {"tex": "res://assets/props/bookshelf.svg", "width": 2.2},
	Defs.Room.WORKSHOP: {"tex": "res://assets/props/workbench.svg", "width": 3.2},
}
const FILL_UPDATE_SEC := 0.4

var client: Client
## tile index -> Sprite3D
var _sprites: Dictionary = {}
var _fill_timer := 0.0


func setup(c: Client) -> void:
	client = c
	for s in _sprites.values():
		s.queue_free()
	_sprites.clear()
	var g := client.state.grid
	for i in g.room.size():
		_refresh(i)


func refresh_tile(p: Vector2i) -> void:
	var g := client.state.grid
	# A machine also reflects the stock of its right/lower neighbour.
	for d in [Vector2i.ZERO, Vector2i(-1, 0), Vector2i(0, -1)]:
		var q: Vector2i = p + d
		if g.in_bounds(q):
			_refresh(g.idx(q))


func _refresh(i: int) -> void:
	var g := client.state.grid
	var room := g.room[i]
	var p := g.pos(i)
	var want := PROPS.has(room)
	# Break Rooms get a machine on every other tile so they don't look like a wall of steel.
	if (room == Defs.Room.BREAK_ROOM or room == Defs.Room.LIBRARY or room == Defs.Room.WORKSHOP) and (p.x + p.y) % 2 != 0:
		want = false
	var s: Sprite3D = _sprites.get(i)
	if s and (not want or s.get_meta("room") != room):
		s.queue_free()
		_sprites.erase(i)
		s = null
	if not want:
		return
	if not s:
		s = _make(room, p)
		_sprites[i] = s
	if room == Defs.Room.BREAK_ROOM:
		var stocked := _break_room_stock(p) > 0
		s.modulate = Color.WHITE if stocked else Color(0.45, 0.45, 0.5)


## Stock of a machine includes its empty neighbour tile, which shares the machine.
func _break_room_stock(p: Vector2i) -> int:
	var g := client.state.grid
	var n := g.room_val[g.idx(p)]
	for d in [Vector2i(1, 0), Vector2i(0, 1)]:
		var q: Vector2i = p + d
		if g.in_bounds(q) and g.get_room(q) == Defs.Room.BREAK_ROOM:
			n += g.room_val[g.idx(q)]
	return n


func _make(room: int, p: Vector2i) -> Sprite3D:
	var spec: Dictionary = PROPS[room]
	var tex := PaperPuppet.texture(spec["tex"])
	var s := Sprite3D.new()
	s.texture = tex
	s.pixel_size = spec["width"] / tex.get_width()
	s.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	s.material_override = PaperPuppet.paper_material(tex)
	s.offset = Vector2(0, tex.get_height() * 0.5)
	s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var g := client.state.grid
	# Small deterministic offset so rows of props don't look stamped.
	var h := float((p.x * 92821 + p.y * 68917) & 0xff) / 255.0
	s.position = TerrainMesher.tile_center(g, p) + Vector3((h - 0.5) * 0.8, 0.02, (0.5 - h) * 0.6 - 0.4)
	s.set_meta("room", room)
	add_child(s)
	return s


func _process(delta: float) -> void:
	if not client or not client.is_ready():
		return
	_fill_timer -= delta
	if _fill_timer > 0.0:
		return
	_fill_timer = FILL_UPDATE_SEC
	_update_treasury_fill()


## Gold beyond what the heart holds is spread over treasury tiles, filling them in order.
func _update_treasury_fill() -> void:
	var g := client.state.grid
	for f in client.state.factions:
		var stored := maxi(0, f.gold - Defs.HEART_GOLD_CAPACITY)
		for i: int in _sprites:
			var s: Sprite3D = _sprites[i]
			if s.get_meta("room") != Defs.Room.TREASURY or g.owner[i] != f.id + 1:
				continue
			var fill := clampf(float(stored) / Defs.TREASURY_TILE_CAPACITY, 0.0, 1.0)
			stored = maxi(0, stored - Defs.TREASURY_TILE_CAPACITY)
			s.visible = fill > 0.02
			s.scale = Vector3.ONE * lerpf(0.35, 1.0, fill)
