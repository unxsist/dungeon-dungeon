class_name Minimap
extends Control
## Top-down map of the client mirror: terrain, ownership, rooms, creatures and the camera's
## view on the ground, with expanding pings where something happens (AlertLayer). Click or
## drag to move the camera there.

const REFRESH_SEC := 0.25
const PING_SEC := 2.4

var client: Client
var hand: HandController
var rig: CameraRig:
	get:
		return hand.rig if hand else null

var _img: Image
var _tex: ImageTexture
var _timer := 0.0
var _dragging := false
var _heart_icon: Texture2D
## {tile: Vector2i, color, born (sec)}
var _pings: Array = []


func setup(c: Client, h: HandController) -> void:
	client = c
	hand = h


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	clip_contents = true
	_heart_icon = UiTheme.icon("boss")


## An expanding ring at a tile for a couple of seconds.
func ping(tile: Vector2i, color: Color) -> void:
	_pings.append({"tile": tile, "color": color, "born": Time.get_ticks_msec() / 1000.0})
	if _pings.size() > 12:
		_pings.pop_front()


func _process(delta: float) -> void:
	if not client or not client.is_ready():
		return
	_timer -= delta
	if _timer <= 0.0 or not _img:
		_timer = REFRESH_SEC
		_rebuild()
	queue_redraw()


func _tile_color(g: Grid, i: int) -> Color:
	var kind := g.kind[i]
	var owner := g.owner[i] - 1
	var room := g.room[i]
	match kind:
		Defs.Tile.ROCK:
			return Color("170b0a")
		Defs.Tile.GOLD:
			return Color("d9a531")
		Defs.Tile.LAVA:
			return Color("ff6a1a")
		Defs.Tile.PORTAL:
			return Color("b45ae6")
		Defs.Tile.HEART:
			return Defs.FACTION_COLORS[maxi(owner, 0)].lightened(0.3)
		Defs.Tile.EARTH:
			if owner >= 0:  # reinforced wall
				return Color("5b3a2e").lerp(Defs.FACTION_COLORS[owner], 0.35)
			return Color("4a2f24") if g.marks[i] == 0 else Color("c9792e")
	if room != Defs.Room.NONE and room != Defs.Room.HEART:
		return Color(Defs.room_prop(room, "color")).darkened(0.05)
	if owner >= 0:
		return Color("a45a4a").lerp(Defs.FACTION_COLORS[owner], 0.45).lightened(0.1)
	return Color("8a6d58")


func _rebuild() -> void:
	var g := client.state.grid
	if not _img or _img.get_width() != g.width or _img.get_height() != g.height:
		_img = Image.create(g.width, g.height, false, Image.FORMAT_RGB8)
	var data := PackedByteArray()
	data.resize(g.width * g.height * 3)
	for i in g.width * g.height:
		var c := _tile_color(g, i)
		data[i * 3] = c.r8
		data[i * 3 + 1] = c.g8
		data[i * 3 + 2] = c.b8
	_img.set_data(g.width, g.height, false, Image.FORMAT_RGB8, data)
	if not _tex:
		_tex = ImageTexture.create_from_image(_img)
	else:
		_tex.update(_img)


func _tile_to_local(p: Vector2) -> Vector2:
	var g := client.state.grid
	return p / Vector2(g.width, g.height) * size


func _draw() -> void:
	if not _tex:
		return
	draw_texture_rect(_tex, Rect2(Vector2.ZERO, size), false)
	var g := client.state.grid
	var px := size.x / g.width
	# The Bosses' desks
	for f: Faction in client.state.factions:
		if f.heart.x >= 0 and _heart_icon:
			var c := _tile_to_local(Vector2(f.heart) + Vector2(0.5, 0.5))
			var s := px * 4.2
			draw_circle(c, s * 0.5, Color(Defs.FACTION_COLORS[f.id], 0.35))
			draw_texture_rect(_heart_icon, Rect2(c - Vector2(s, s) * 0.5, Vector2(s, s)), false)
	# Creatures
	for cr: Creature in client.state.creatures.values():
		var p := _tile_to_local(Vector2(cr.tile) + Vector2(0.5, 0.5))
		var mine := cr.faction == client.faction
		var col: Color = Color("fff3dc") if mine else Defs.side_color(cr.faction)
		if mine and Defs.creature_prop(cr.kind, "worker"):
			col = Color("ff5a40")
		var r := px * (0.62 if Defs.creature_prop(cr.kind, "worker") else 0.85)
		draw_circle(p, r + 1.2, UiTheme.INK)
		draw_circle(p, r, col)
	_draw_view()
	var now := Time.get_ticks_msec() / 1000.0
	for pg: Dictionary in _pings.duplicate():
		var t := (now - float(pg["born"])) / PING_SEC
		if t >= 1.0:
			_pings.erase(pg)
			continue
		var c := _tile_to_local(Vector2(pg["tile"]) + Vector2(0.5, 0.5))
		var col: Color = pg["color"]
		for k in 2:
			var tt := fmod(t * 2.0 + k * 0.5, 1.0)
			draw_arc(c, 4.0 + 26.0 * tt, 0.0, TAU, 28, Color(col, (1.0 - tt) * (1.0 - t * 0.5)), 3.0, true)
		draw_circle(c, 4.0, UiTheme.INK)
		draw_circle(c, 2.8, col)


## Outline of the ground area the camera sees.
func _draw_view() -> void:
	if not rig or not rig.camera:
		return
	var cam := rig.camera
	var vp := cam.get_viewport()
	var vs := vp.get_visible_rect().size
	var ground := rig.global_position.y
	var pts := PackedVector2Array()
	for corner in [Vector2(0, 0), Vector2(vs.x, 0), Vector2(vs.x, vs.y), Vector2(0, vs.y)]:
		var o := cam.project_ray_origin(corner)
		var d := cam.project_ray_normal(corner)
		var t := 160.0
		if d.y < -0.02:
			t = minf((ground - o.y) / d.y, 160.0)
		var w := o + d * t
		pts.append(_tile_to_local(Vector2(w.x, w.z) / Defs.TILE_SIZE))
	pts.append(pts[0])
	draw_polyline(pts, UiTheme.INK, 4.0, true)
	draw_polyline(pts, Color("fff3dc"), 2.0, true)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_dragging = event.pressed
		if event.pressed:
			_jump(event.position)
		accept_event()
	elif event is InputEventMouseMotion and _dragging:
		_jump(event.position)
		accept_event()


func _jump(local: Vector2) -> void:
	if not client or not client.is_ready() or not rig:
		return
	var g := client.state.grid
	var t := local / size * Vector2(g.width, g.height)
	rig.focus(Vector3(t.x * Defs.TILE_SIZE, 0, t.y * Defs.TILE_SIZE))
