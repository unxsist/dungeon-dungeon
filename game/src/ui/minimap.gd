class_name Minimap
extends Control
## Top-down map of the client mirror: terrain, ownership, rooms, creatures and the camera's
## view on the ground, with expanding pings where something happens (AlertLayer). Click or
## drag to move the camera there. Fog of war (Explore): uncharted tiles are hatched dark
## parchment with an inked "?" over each point of interest still out there; charted points of
## interest get their icon; other sides' creatures only show inside your current sight.

const REFRESH_SEC := 0.25
const PING_SEC := 2.4

var client: Client
var hand: HandController
var rig: CameraRig:
	get:
		return hand.rig if hand else null

## paint-float: in a round frame, only this far from the centre takes the mouse (0: the whole square).
var round_radius := 0.0

var _img: Image
var _tex: ImageTexture
var _timer := 0.0
var _dragging := false
var _heart_icon: Texture2D
## Points of interest: [tile, icon name, known] (rebuilt with the map image).
var _pois: Array = []
var _poi_icons: Dictionary = {}
## {tile: Vector2i, color, born (sec)}
var _pings: Array = []
# POLISH: only the tiles events touched are redrawn (a whole big map took ~12 ms, four times a
# second); the whole map again every FULL_SEC, and when the palette changes.
const FULL_SEC := 15.0
var _data := PackedByteArray()
var _dirty: Dictionary = {}  # tile index -> true
var _poi_at: Dictionary = {}  # tile index -> [tile, icon name, known]
var _full_t := 0.0
var _settings_rev := -1


func setup(c: Client, h: HandController) -> void:
	client = c
	hand = h
	client.events_applied.connect(_on_events)


func _on_events(events: Array) -> void:
	if not _img:
		return
	var g := client.state.grid
	for ev: Dictionary in events:
		match int(ev["t"]):
			GameState.Ev.TILE, GameState.Ev.MARK, GameState.Ev.ROOM:
				_dirty[g.idx(ev["p"])] = true
			GameState.Ev.REVEAL:
				if int(ev["f"]) < 0:
					_full_t = 0.0
				elif int(ev["f"]) == client.faction:
					for i: int in ev["i"]:
						_dirty[i] = true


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
	_full_t -= delta
	if not _img or _full_t <= 0.0 or _settings_rev != GameSettings.revision:
		_full_t = FULL_SEC
		_settings_rev = GameSettings.revision
		_rebuild()
	elif _timer <= 0.0 and not _dirty.is_empty():
		_timer = REFRESH_SEC
		_redraw_dirty()
	queue_redraw()


func _tile_color(g: Grid, i: int) -> Color:
	var kind := g.kind[i]
	if not Explore.known(client.state, client.faction, i):
		# Uncharted: dark parchment with diagonal hatching.
		var x := i % g.width
		var y := i / g.width
		return Color("2a1c1b") if (x + y) % 3 == 0 else Color("3a2824")
	match kind:
		Defs.Tile.GEM:
			return Color("e04cc0")
		Defs.Tile.VENT:
			return Color("5ee08a")
		Defs.Tile.CRATE:
			return Color("c79a5a")
		Defs.Tile.OUTPOST:
			return Color("f4ecd0")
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
			return GameSettings.keeper_color(maxi(owner, 0), client.state).lightened(0.3)
		Defs.Tile.EARTH:
			if owner >= 0:  # reinforced wall
				return Color("5b3a2e").lerp(GameSettings.keeper_color(owner, client.state), 0.35)
			return Color("4a2f24") if g.marks[i] == 0 else Color("c9792e")
	if room != Defs.Room.NONE and room != Defs.Room.HEART:
		return Color(Defs.room_prop(room, "color")).darkened(0.05)
	if owner >= 0:
		return Color("a45a4a").lerp(GameSettings.keeper_color(owner, client.state), 0.45).lightened(0.1)
	return Color("8a6d58")


func _rebuild() -> void:
	var g := client.state.grid
	if not _img or _img.get_width() != g.width or _img.get_height() != g.height:
		_img = Image.create(g.width, g.height, false, Image.FORMAT_RGB8)
	_data.resize(g.width * g.height * 3)
	_dirty.clear()
	_poi_at.clear()
	for i in g.width * g.height:
		_note_poi(g, i)
		_paint(g, i)
	_pois = _poi_at.values()
	_upload()


## Repaint the tiles events changed (and the points of interest around them).
func _redraw_dirty() -> void:
	var g := client.state.grid
	for i: int in _dirty:
		_paint(g, i)
		for j: int in [i, i + 1, i + g.width]:  # a seam's or ruin's icon sits on its first tile
			if j < g.width * g.height:
				_note_poi(g, j)
	_dirty.clear()
	_pois = _poi_at.values()
	_upload()


func _paint(g: Grid, i: int) -> void:
	var c := _tile_color(g, i)
	_data[i * 3] = c.r8
	_data[i * 3 + 1] = c.g8
	_data[i * 3 + 2] = c.b8


func _upload() -> void:
	var g := client.state.grid
	_img.set_data(g.width, g.height, false, Image.FORMAT_RGB8, _data)
	if not _tex:
		_tex = ImageTexture.create_from_image(_img)
	else:
		_tex.update(_img)


## Remember a point of interest for the icon layer (one per crate / vent / outpost, and the
## first tile of a gem seam or an abandoned office).
func _note_poi(g: Grid, i: int) -> void:
	_poi_at.erase(i)
	var k := g.kind[i]
	var icon := ""
	match k:
		Defs.Tile.CRATE:
			icon = "poi_crate"
		Defs.Tile.VENT:
			icon = "poi_vent"
		Defs.Tile.OUTPOST:
			icon = "poi_outpost"
		Defs.Tile.GEM:
			var x := i % g.width
			if (x > 0 and g.kind[i - 1] == Defs.Tile.GEM) or (i >= g.width and g.kind[i - g.width] == Defs.Tile.GEM):
				return
			icon = "poi_gem"
		_:
			if not Explore.is_ruin(g, i):
				return
			var x := i % g.width
			if (x > 0 and g.room[i - 1] == g.room[i] and g.owner[i - 1] == 0) \
					or (i >= g.width and g.room[i - g.width] == g.room[i] and g.owner[i - g.width] == 0):
				return
			icon = "poi_ruin"
	_poi_at[i] = [g.pos(i), icon, Explore.known(client.state, client.faction, i)]


func _poi_icon(icon_name: String) -> Texture2D:
	if not _poi_icons.has(icon_name):
		_poi_icons[icon_name] = UiTheme.icon(icon_name)
	return _poi_icons[icon_name]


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
		if f.heart.x >= 0 and _heart_icon and Explore.known(client.state, client.faction, g.idx(f.heart)):
			var c := _tile_to_local(Vector2(f.heart) + Vector2(0.5, 0.5))
			var s := px * 4.2
			draw_circle(c, s * 0.5, Color(GameSettings.keeper_color(f.id, client.state), 0.35))
			draw_texture_rect(_heart_icon, Rect2(c - Vector2(s, s) * 0.5, Vector2(s, s)), false)
	# Points of interest: their icon once charted, an inked "?" while uncharted.
	for poi: Array in _pois:
		var tex := _poi_icon(String(poi[1]) if poi[2] else "poi_unknown")
		if tex:
			var s := px * (3.4 if poi[2] else 3.0)
			var c := _tile_to_local(Vector2(poi[0]) + Vector2(0.5, 0.5))
			draw_texture_rect(tex, Rect2(c - Vector2(s, s) * 0.5, Vector2(s, s)), false, Color(1, 1, 1, 1.0 if poi[2] else 0.8))
	# Creatures
	var sight: FogSight = hand.creatures.fog if hand and hand.creatures else null
	for cr: Creature in client.state.creatures.values():
		if sight and not sight.shows(cr):
			continue
		var p := _tile_to_local(Vector2(cr.tile) + Vector2(0.5, 0.5))
		var mine := cr.faction == client.faction
		var col: Color = Color("fff3dc") if mine else GameSettings.keeper_color(cr.faction, client.state)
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


func _has_point(p: Vector2) -> bool:
	if round_radius <= 0.0:
		return Rect2(Vector2.ZERO, size).has_point(p)
	return p.distance_to(size * 0.5) <= round_radius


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
