class_name HandController
extends Node3D
## The keeper's hand: turns mouse/keyboard input into commands.
##
##   LMB on own creature ........ pick up (up to 8)
##   LMB / drag on earth or gold  mark for digging (drag again to unmark)
##   RMB with full hand ......... drop the last picked creature
##   RMB on own creature ........ slap
##   1 / button ................. Summon Imp spell, then LMB on own territory
##   2 - 6 ...................... build Treasury / Lair / Break Room / Library / Workshop
##   7 .......................... sell rooms: drag over them
##   Esc / RMB .................. back to the hand

signal mode_changed(mode: int, room: int)

enum Mode { HAND, SUMMON, BUILD, SELL }

const ROOM_KEYS := {
	KEY_2: Defs.Room.TREASURY, KEY_3: Defs.Room.LAIR, KEY_4: Defs.Room.BREAK_ROOM,
	KEY_5: Defs.Room.LIBRARY, KEY_6: Defs.Room.WORKSHOP, KEY_8: Defs.Room.TRAINING,
}
const SELL_KEY := KEY_7

const CURSORS := {
	"point": ["res://assets/cursors/cursor.png", Vector2(22, 52)],
	"dig": ["res://assets/cursors/digging_cursor.png", Vector2(276, 30)],
	"grab": ["res://assets/cursors/pickup_cursor.png", Vector2(60, 120)],
}
const CURSOR_WIDTH := 64.0

var client: Client
var rig: CameraRig
var creatures: CreatureLayer
var mode := Mode.HAND
## Room type being built in BUILD mode
var build_room := Defs.Room.NONE

var hover_tile := Vector2i(-1, -1)
var hover_point := Vector3.ZERO
var hover_creature := -1
## Tests can drive the pointer directly (screen position); negative = use the mouse.
var pointer_override := Vector2(-1, -1)

var _drag_start := Vector2i(-1, -1)
var _drag_on := true
var _marker: MeshInstance3D
var _rect: MeshInstance3D
var _light: OmniLight3D
var _cost_label: Label3D
var _cursor_cache: Dictionary = {}
var _cursor := ""


func setup(c: Client, camera_rig: CameraRig, creature_layer: CreatureLayer) -> void:
	client = c
	rig = camera_rig
	creatures = creature_layer


func _ready() -> void:
	_marker = _make_marker(Color(1.0, 0.95, 0.8, 0.9))
	_rect = _make_marker(Color(1.0, 0.55, 0.15, 1.0))
	_rect.visible = false
	_light = OmniLight3D.new()
	_light.light_color = Color(1.0, 0.65, 0.4)
	_light.light_energy = 1.6
	_light.omni_range = 16.0
	add_child(_light)
	_cost_label = Label3D.new()
	_cost_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_cost_label.no_depth_test = true
	_cost_label.font_size = 56
	_cost_label.outline_size = 14
	_cost_label.pixel_size = 0.008
	_cost_label.outline_modulate = Color(0.15, 0.05, 0.05)
	_cost_label.visible = false
	add_child(_cost_label)


func set_mode(m: Mode, room: int = Defs.Room.NONE) -> void:
	# Pressing the same tool again goes back to the hand.
	if m == mode and room == build_room and m != Mode.HAND:
		m = Mode.HAND
		room = Defs.Room.NONE
	mode = m
	build_room = room if m == Mode.BUILD else Defs.Room.NONE
	_drag_start = Vector2i(-1, -1)
	mode_changed.emit(mode, build_room)


func _make_marker(col: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.orientation = PlaneMesh.FACE_Y
	q.size = Vector2(Defs.TILE_SIZE, Defs.TILE_SIZE)
	mi.mesh = q
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/tile_marker.gdshader")
	mat.set_shader_parameter("color", col)
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


func _process(_delta: float) -> void:
	if not client or not client.is_ready() or not rig.camera:
		return
	var g := client.state.grid
	var mouse := pointer_override if pointer_override.x >= 0 else get_viewport().get_mouse_position()
	var cam := rig.camera
	var me := client.my_faction()
	# Floor tools look through walls to the floor under the cursor.
	var floor_tool := mode != Mode.HAND or (me != null and not me.hand.is_empty())
	var hit := raycast_tile(g, cam.project_ray_origin(mouse), cam.project_ray_normal(mouse), floor_tool)
	# The pointer is over a HUD panel: no hover in the world underneath.
	var over_ui := pointer_override.x < 0 and get_viewport().gui_get_hovered_control() != null
	if over_ui:
		hit = {}
	hover_tile = hit.get("tile", Vector2i(-1, -1))
	hover_point = hit.get("point", hover_point)
	hover_creature = creatures.pick(cam, mouse, client.faction) if mode == Mode.HAND and not over_ui else -1
	creatures.set_hovered(hover_creature)
	creatures.hand_world = hover_point
	creatures.hand_visible = hit.has("tile")

	_light.visible = hit.has("tile")
	_light.position = hover_point + Vector3(0, 4.0, 0)

	# Hover marker
	_marker.visible = g.in_bounds(hover_tile) and hover_creature < 0
	if _marker.visible:
		_marker.position = TerrainMesher.tile_center(g, hover_tile)
		_marker.position.y = TerrainMesher.base_y(g, hover_tile) + 0.12
		var col := Color(1.0, 0.95, 0.8, 0.9)
		if mode == Mode.SUMMON:
			col = Color(0.85, 0.35, 1.0) if _can_place(hover_tile) else Color(0.6, 0.6, 0.6, 0.6)
		elif mode == Mode.BUILD:
			col = Defs.room_prop(build_room, "color") if _can_build(hover_tile) else Color(0.6, 0.6, 0.6, 0.6)
		elif mode == Mode.SELL:
			col = Color(1.0, 0.3, 0.25) if _can_sell(hover_tile) else Color(0.6, 0.6, 0.6, 0.6)
		(_marker.material_override as ShaderMaterial).set_shader_parameter("color", col)

	# Drag rectangle
	_rect.visible = _drag_start.x >= 0 and g.in_bounds(hover_tile)
	if _rect.visible:
		var lo := Vector2i(mini(_drag_start.x, hover_tile.x), mini(_drag_start.y, hover_tile.y))
		var hi := Vector2i(maxi(_drag_start.x, hover_tile.x), maxi(_drag_start.y, hover_tile.y))
		var size := hi - lo + Vector2i.ONE
		var top := 0.0
		for y in range(lo.y, hi.y + 1):
			for x in range(lo.x, hi.x + 1):
				top = maxf(top, TerrainMesher.base_y(g, Vector2i(x, y)))
		_rect.position = Vector3((lo.x + size.x * 0.5) * Defs.TILE_SIZE, top + 0.35, (lo.y + size.y * 0.5) * Defs.TILE_SIZE)
		_rect.scale = Vector3(size.x, 1, size.y)
		var mat := _rect.material_override as ShaderMaterial
		mat.set_shader_parameter("size_tiles", Vector2(size))
		var col := Color(1.0, 0.55, 0.15) if _drag_on else Color(0.75, 0.75, 0.8)
		if mode == Mode.BUILD:
			col = Defs.room_prop(build_room, "color")
		elif mode == Mode.SELL:
			col = Color(1.0, 0.3, 0.25)
		mat.set_shader_parameter("color", col)
		_update_cost_label(lo, hi, _rect.position)
	_cost_label.visible = _rect.visible and (mode == Mode.BUILD or mode == Mode.SELL)

	_update_cursor()


func _update_cost_label(lo: Vector2i, hi: Vector2i, at: Vector3) -> void:
	if mode != Mode.BUILD and mode != Mode.SELL:
		return
	var n := 0
	var gold := 0
	var g := client.state.grid
	for y in range(lo.y, hi.y + 1):
		for x in range(lo.x, hi.x + 1):
			var p := Vector2i(x, y)
			if mode == Mode.BUILD and _can_build(p):
				n += 1
				gold += Defs.room_prop(build_room, "cost")
			elif mode == Mode.SELL and _can_sell(p):
				n += 1
				gold += int(Defs.room_prop(g.get_room(p), "cost") * Defs.SELL_REFUND)
	var me := client.my_faction()
	if mode == Mode.BUILD:
		_cost_label.text = "%d tiles  -%d gold" % [n, gold]
		_cost_label.modulate = Color(1.0, 0.95, 0.85) if me and me.gold >= gold else Color(1.0, 0.45, 0.4)
	else:
		_cost_label.text = "sell %d tiles  +%d gold" % [n, gold]
		_cost_label.modulate = Color(1.0, 0.85, 0.5)
	_cost_label.position = at + Vector3(0, 2.0, 0)


func _update_cursor() -> void:
	var want := "point"
	var g := client.state.grid
	var me := client.my_faction()
	if hover_creature >= 0 or (me and not me.hand.is_empty()):
		want = "grab"
	elif mode == Mode.HAND and g.in_bounds(hover_tile) and Defs.is_diggable(g.get_kind(hover_tile)):
		want = "dig"
	if want == _cursor:
		return
	_cursor = want
	if not _cursor_cache.has(want):
		var img: Image = (load(CURSORS[want][0]) as Texture2D).get_image()
		var k := CURSOR_WIDTH / img.get_width()
		img.resize(int(img.get_width() * k), int(img.get_height() * k), Image.INTERPOLATE_LANCZOS)
		_cursor_cache[want] = [ImageTexture.create_from_image(img), CURSORS[want][1] * k]
	Input.set_custom_mouse_cursor(_cursor_cache[want][0], Input.CURSOR_ARROW, _cursor_cache[want][1])


func _unhandled_input(event: InputEvent) -> void:
	if not client or not client.is_ready():
		return
	if event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_1:
				set_mode(Mode.SUMMON)
			KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_8:
				set_mode(Mode.BUILD, ROOM_KEYS[event.physical_keycode])
			SELL_KEY:
				set_mode(Mode.SELL)
			KEY_ESCAPE:
				set_mode(Mode.HAND)
				_drag_start = Vector2i(-1, -1)
			KEY_SPACE:
				var me := client.my_faction()
				if me:
					rig.focus(TerrainMesher.tile_center(client.state.grid, me.heart))
			KEY_F8:
				client.send_command({"c": Simulation.Cmd.CHEAT, "gold": 5000, "souls": 500})
		return
	if not event is InputEventMouseButton:
		return
	var mb := event as InputEventMouseButton
	var g := client.state.grid
	if mb.button_index == MOUSE_BUTTON_LEFT:
		if mb.pressed:
			_on_left_press(g)
		elif _drag_start.x >= 0:
			if g.in_bounds(hover_tile):
				match mode:
					Mode.BUILD:
						client.send_command({"c": Simulation.Cmd.BUILD_ROOM, "a": _drag_start, "b": hover_tile, "r": build_room})
					Mode.SELL:
						client.send_command({"c": Simulation.Cmd.SELL_ROOM, "a": _drag_start, "b": hover_tile})
					_:
						client.send_command({"c": Simulation.Cmd.MARK_DIG, "a": _drag_start, "b": hover_tile, "on": _drag_on})
			_drag_start = Vector2i(-1, -1)
		get_viewport().set_input_as_handled()
	elif mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
		_on_right_press(g)
		get_viewport().set_input_as_handled()


func _on_left_press(g: Grid) -> void:
	if mode == Mode.SUMMON:
		if g.in_bounds(hover_tile):
			client.send_command({"c": Simulation.Cmd.SUMMON_IMP, "p": hover_tile})
		return
	if mode == Mode.BUILD or mode == Mode.SELL:
		if g.in_bounds(hover_tile):
			_drag_start = hover_tile
		return
	if hover_creature >= 0:
		client.send_command({"c": Simulation.Cmd.PICKUP, "id": hover_creature})
		return
	if g.in_bounds(hover_tile) and Defs.is_diggable(g.get_kind(hover_tile)):
		_drag_start = hover_tile
		_drag_on = not g.is_marked_by(hover_tile, client.faction)


func _on_right_press(g: Grid) -> void:
	if mode != Mode.HAND:
		set_mode(Mode.HAND)
		return
	if _drag_start.x >= 0:
		_drag_start = Vector2i(-1, -1)
		return
	var me := client.my_faction()
	if me and not me.hand.is_empty():
		if g.in_bounds(hover_tile):
			client.send_command({"c": Simulation.Cmd.DROP, "p": hover_tile})
		return
	if hover_creature >= 0:
		client.send_command({"c": Simulation.Cmd.SLAP, "id": hover_creature})


func _can_build(p: Vector2i) -> bool:
	var g := client.state.grid
	return g.in_bounds(p) and g.get_kind(p) == Defs.Tile.FLOOR and g.is_owned_by(p, client.faction) \
		and g.get_room(p) == Defs.Room.NONE


func _can_sell(p: Vector2i) -> bool:
	var g := client.state.grid
	return g.in_bounds(p) and g.is_owned_by(p, client.faction) and g.get_room(p) in Defs.BUILDABLE_ROOMS


func _can_place(p: Vector2i) -> bool:
	var g := client.state.grid
	return g.in_bounds(p) and g.is_walkable(p) and g.is_owned_by(p, client.faction)


static func _surface(g: Grid, t: Vector2i, through_walls: bool) -> float:
	if through_walls and Defs.is_solid(g.get_kind(t)):
		return TerrainMesher.stand_y(g, t)
	return TerrainMesher.base_y(g, t)


## March a ray over the heightfield. Returns {tile, point} or {} when nothing is hit.
## With through_walls, walls count as their floor height (x-ray for floor tools).
static func raycast_tile(g: Grid, origin: Vector3, dir: Vector3, through_walls: bool = false) -> Dictionary:
	if dir.y >= -0.0001:
		return {}
	var top := Defs.MAX_ELEVATION * Defs.LEVEL_HEIGHT + Defs.WALL_HEIGHT + 0.5
	var t := maxf(0.0, (top - origin.y) / dir.y)
	var step := 0.2
	var prev := t
	for i in 4000:
		var p := origin + dir * t
		if p.y < -3.0:
			break
		var tile := Vector2i(floori(p.x / Defs.TILE_SIZE), floori(p.z / Defs.TILE_SIZE))
		if g.in_bounds(tile) and p.y <= _surface(g, tile, through_walls):
			# Refine between the previous and current sample.
			var a := prev
			var b := t
			for j in 6:
				var m := (a + b) * 0.5
				var q := origin + dir * m
				var qt := Vector2i(floori(q.x / Defs.TILE_SIZE), floori(q.z / Defs.TILE_SIZE))
				if g.in_bounds(qt) and q.y <= _surface(g, qt, through_walls):
					b = m
				else:
					a = m
			var hp := origin + dir * b
			var ht := Vector2i(floori(hp.x / Defs.TILE_SIZE), floori(hp.z / Defs.TILE_SIZE))
			if not g.in_bounds(ht):
				ht = tile
			return {"tile": ht, "point": hp}
		prev = t
		t += step
	return {}
