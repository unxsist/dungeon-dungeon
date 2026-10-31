class_name HandController
extends Node3D
## The keeper's hand: turns mouse/keyboard input into commands.
##
##   LMB on own creature ........ pick up (up to 8)
##   LMB / drag on earth or gold  mark for digging (drag again to unmark); a drag may start on
##                                floor too, then it marks the walls inside (or unmarks them
##                                when they are all marked already)
##   RMB with full hand ......... drop the last picked creature
##   RMB on own creature ........ slap
##   1 / button ................. Summon Imp spell, then LMB on own territory
##   2 - 6 ...................... build Treasury / Lair / Break Room / Library / Workshop
##   8 .......................... build Training Room
##   Shift+2 - Shift+5 .......... build HR Office / Shredding & Recycling / Conference Room /
##                                Server Room (the office floor, upstairs from 2 - 5)
##   7 .......................... sell rooms: drag over them
##   spell buttons .............. SPELL mode: LMB on a creature or a tile (area spells show
##                                their radius), per Defs.SPELL_PROPS "target"
##   trap buttons ............... TRAP mode: LMB places a blueprint (ghost preview);
##                                DISMANTLE: LMB on your trap
##   Esc / RMB .................. back to the hand

signal mode_changed(mode: int, room: int)
## A left click (no drag) on a tile with nothing to dig, in hand mode (the HUD shows room info).
signal tile_clicked(tile: Vector2i)
## A drop on your own portal would fire creature id (OfficeDrama.can_fire): the HUD asks first and
## sends the drop with "fire" itself. Without a listener it is a plain drop (nobody is fired).
signal fire_asked(id: int, tile: Vector2i)

enum Mode { HAND, SUMMON, BUILD, SELL, SPELL, TRAP, DISMANTLE }

const ROOM_KEYS := {
	KEY_2: Defs.Room.TREASURY, KEY_3: Defs.Room.LAIR, KEY_4: Defs.Room.BREAK_ROOM,
	KEY_5: Defs.Room.LIBRARY, KEY_6: Defs.Room.WORKSHOP, KEY_8: Defs.Room.TRAINING,
	# The office rooms: Shift + the classic room keys (Keybinds.code_of).
	KEY_2 | KEY_MASK_SHIFT: Defs.Room.HR_OFFICE, KEY_3 | KEY_MASK_SHIFT: Defs.Room.RECYCLING,
	KEY_4 | KEY_MASK_SHIFT: Defs.Room.CONFERENCE, KEY_5 | KEY_MASK_SHIFT: Defs.Room.SERVER,
}
## The Keybinds action of each room's key (Settings > Controls).
const ROOM_ACTIONS := {
	Defs.Room.TREASURY: &"build_treasury", Defs.Room.LAIR: &"build_lair", Defs.Room.BREAK_ROOM: &"build_break_room",
	Defs.Room.LIBRARY: &"build_library", Defs.Room.WORKSHOP: &"build_workshop", Defs.Room.TRAINING: &"build_training",
	Defs.Room.HR_OFFICE: &"build_hr_office", Defs.Room.RECYCLING: &"build_recycling",
	Defs.Room.CONFERENCE: &"build_conference", Defs.Room.SERVER: &"build_server",
}
const SELL_KEY := KEY_7

## Cursor art (128 px squares made by art/tools/ui_assets.py) and its hotspot in those pixels.
## main.gd also uses "point" for the menus.
const CURSORS := {
	"point": ["res://assets/cursors/cursor_point.png", Vector2(5, 6)],
	"open": ["res://assets/cursors/cursor_open.png", Vector2(64, 64)],
	"grab": ["res://assets/cursors/cursor_grab.png", Vector2(64, 64)],
	"slap": ["res://assets/cursors/cursor_slap.png", Vector2(64, 64)],
	"dig": ["res://assets/cursors/cursor_dig.png", Vector2(5, 7)],
	"build": ["res://assets/cursors/cursor_build.png", Vector2(6, 6)],
	"sell": ["res://assets/cursors/cursor_sell.png", Vector2(5, 8)],
	"spell": ["res://assets/cursors/cursor_spell.png", Vector2(64, 64)],
	"trap": ["res://assets/cursors/cursor_trap.png", Vector2(8, 23)],
	"no": ["res://assets/cursors/cursor_no.png", Vector2(64, 64)],
}
const CURSOR_WIDTH := 56.0
## Screen radius (px at the default zoom) for clicking a creature; tighter over a diggable wall
## so imps working at the rock face don't swallow dig clicks.
const PICK_RADIUS := 34.0
const PICK_RADIUS_WALL := 20.0
## _drag_on for a dig drag that began on floor.
const DRAG_AUTO := 2

var client: Client
var rig: CameraRig
var creatures: CreatureLayer
var mode := Mode.HAND
## Room type being built in BUILD mode
var build_room := Defs.Room.NONE
## Spell being aimed in SPELL mode, trap kind being placed in TRAP mode (else -1)
var spell := -1
var trap_kind := -1
## Shows the trap placement ghost (set by WorldView).
var traps_view: TrapsView

var hover_tile := Vector2i(-1, -1)
var hover_point := Vector3.ZERO
var hover_creature := -1
## Tests can drive the pointer directly (screen position); negative = use the mouse.
var pointer_override := Vector2(-1, -1)

var _drag_start := Vector2i(-1, -1)
## Last tile the drag was over in the world: the drag ends there when the button comes up over
## the HUD or off the map.
var _drag_end := Vector2i(-1, -1)
## Dig drags: true marks, false unmarks; DRAG_AUTO (a drag that began on floor) decides on
## release from what is inside.
var _drag_on := 1
var _slap_time := 0.0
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
	get_tree().process_frame.connect(_on_frame)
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


## arg: the room (BUILD), spell (SPELL) or trap kind (TRAP).
func set_mode(m: Mode, arg: int = Defs.Room.NONE) -> void:
	# Pressing the same tool again goes back to the hand.
	if m == mode and m != Mode.HAND and (not _has_arg(m) or arg == mode_arg()):
		m = Mode.HAND
		arg = Defs.Room.NONE
	mode = m
	build_room = arg if m == Mode.BUILD else Defs.Room.NONE
	spell = arg if m == Mode.SPELL else -1
	trap_kind = arg if m == Mode.TRAP else -1
	cancel_drag()
	mode_changed.emit(mode, mode_arg())


static func _has_arg(m: Mode) -> bool:
	return m == Mode.BUILD or m == Mode.SPELL or m == Mode.TRAP


## The current tool's room / spell / trap kind (Room.NONE for tools without one).
func mode_arg() -> int:
	match mode:
		Mode.SPELL:
			return spell
		Mode.TRAP:
			return trap_kind
	return build_room


## What the aimed spell clicks on (Defs.SPELL_PROPS "target"), "" outside SPELL mode.
func spell_target() -> String:
	return String(Defs.spell_prop(spell, "target", "")) if mode == Mode.SPELL and spell >= 0 else ""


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


func cancel_drag() -> void:
	_drag_start = Vector2i(-1, -1)
	_drag_end = Vector2i(-1, -1)


func dragging() -> bool:
	return _drag_start.x >= 0


func _process(delta: float) -> void:
	if not client or not client.is_ready() or not rig.camera:
		return
	_slap_time = maxf(0.0, _slap_time - delta)
	var g := client.state.grid
	# The button came up where we never heard of it (outside the window, or the window lost
	# focus mid-drag): finish the drag on the last tile instead of leaving it stuck to the mouse.
	if dragging() and pointer_override.x < 0 and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		if get_window().has_focus():
			_finish_drag(g)
		else:
			cancel_drag()
	var hit := _update_hover(pointer_override if pointer_override.x >= 0 else get_viewport().get_mouse_position())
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
		elif mode == Mode.SPELL:
			col = Color(0.85, 0.35, 1.0) if _can_cast_at(hover_tile) else Color(0.6, 0.6, 0.6, 0.6)
		elif mode == Mode.TRAP:
			col = GameSettings.keeper_color(client.faction, client.state) if _can_trap(hover_tile) else Color(0.6, 0.6, 0.6, 0.6)
		elif mode == Mode.DISMANTLE:
			col = Color(1.0, 0.3, 0.25) if _can_dismantle(hover_tile) else Color(0.6, 0.6, 0.6, 0.6)
		elif not _can_dig(hover_tile):
			col = Color(0.6, 0.6, 0.6, 0.6)  # too deep in the fog to order anything
		(_marker.material_override as ShaderMaterial).set_shader_parameter("color", col)

	# Drag rectangle (it stays on the last tile while the pointer is over the HUD)
	_rect.visible = dragging() and g.in_bounds(_drag_end)
	if _rect.visible:
		var lo := Vector2i(mini(_drag_start.x, _drag_end.x), mini(_drag_start.y, _drag_end.y))
		var hi := Vector2i(maxi(_drag_start.x, _drag_end.x), maxi(_drag_start.y, _drag_end.y))
		var size := hi - lo + Vector2i.ONE
		var top := 0.0
		for y in range(lo.y, hi.y + 1):
			for x in range(lo.x, hi.x + 1):
				top = maxf(top, TerrainMesher.base_y(g, Vector2i(x, y)))
		_rect.position = Vector3((lo.x + size.x * 0.5) * Defs.TILE_SIZE, top + 0.35, (lo.y + size.y * 0.5) * Defs.TILE_SIZE)
		_rect.scale = Vector3(size.x, 1, size.y)
		var mat := _rect.material_override as ShaderMaterial
		mat.set_shader_parameter("size_tiles", Vector2(size))
		var col := Color(0.75, 0.75, 0.8) if _drag_on == 0 else Color(1.0, 0.55, 0.15)
		if size.x * size.y > Simulation.MAX_MARK_AREA and mode == Mode.HAND:
			col = Color(0.55, 0.5, 0.5)
		if mode == Mode.BUILD:
			col = Defs.room_prop(build_room, "color")
		elif mode == Mode.SELL:
			col = Color(1.0, 0.3, 0.25)
		mat.set_shader_parameter("color", col)
		_update_cost_label(lo, hi, _rect.position)
	_cost_label.visible = _rect.visible and (mode == Mode.BUILD or mode == Mode.SELL or _cost_label.text != "")
	# Area spells: show the radius around the cursor.
	var radius := int(Defs.spell_prop(spell, "radius", 0)) if spell_target() in ["area", "tile"] else 0
	if radius > 0 and not dragging() and g.in_bounds(hover_tile):
		var size := Vector2i.ONE * (2 * radius + 1)
		var lo := hover_tile - Vector2i.ONE * radius
		_rect.visible = true
		_rect.position = Vector3((lo.x + size.x * 0.5) * Defs.TILE_SIZE, TerrainMesher.base_y(g, hover_tile) + 0.35, (lo.y + size.y * 0.5) * Defs.TILE_SIZE)
		_rect.scale = Vector3(size.x, 1, size.y)
		var mat := _rect.material_override as ShaderMaterial
		mat.set_shader_parameter("size_tiles", Vector2(size))
		mat.set_shader_parameter("color", Color(1.0, 0.25, 0.2) if spell == Defs.Spell.REVIEW else Color(0.45, 1.0, 0.7))
	if traps_view:
		traps_view.show_cursor(trap_kind if mode == Mode.TRAP and hover_creature < 0 else -1, hover_tile, _can_trap(hover_tile))

	_update_cursor()


## What the pointer at screen position `mouse` is over: hover_tile, hover_point and
## hover_creature (and the drag's end tile). Returns the raycast hit ({} off the map or over
## the HUD). Runs every frame, and again for each button press or release at the event's own
## position: a quick click or the end of a fast drag lands where the pointer really was, not
## where it was when the last frame was drawn.
func _update_hover(mouse: Vector2) -> Dictionary:
	var g := client.state.grid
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
	if dragging() and g.in_bounds(hover_tile):
		_drag_end = hover_tile
	var aims_creature := spell_target() in ["own_creature", "own_down"]
	var radius: float = PICK_RADIUS
	if mode == Mode.HAND and g.in_bounds(hover_tile) and Defs.is_diggable(g.get_kind(hover_tile)):
		radius = PICK_RADIUS_WALL
	hover_creature = -1
	if (mode == Mode.HAND or aims_creature) and not over_ui and not dragging():
		hover_creature = creatures.pick(cam, mouse, client.faction, radius)
	return hit


func _update_cost_label(lo: Vector2i, hi: Vector2i, at: Vector3) -> void:
	_cost_label.position = at + Vector3(0, 2.0, 0)
	if mode != Mode.BUILD and mode != Mode.SELL:
		# Dig drags only get a label when they are too big to send.
		var area := (hi.x - lo.x + 1) * (hi.y - lo.y + 1)
		_cost_label.text = "too big: %d of %d tiles" % [area, Simulation.MAX_MARK_AREA] if area > Simulation.MAX_MARK_AREA else ""
		_cost_label.modulate = Color(1.0, 0.45, 0.4)
		return
	var n := 0
	var gold := 0
	var g := client.state.grid
	for y in range(lo.y, hi.y + 1):
		for x in range(lo.x, hi.x + 1):
			var p := Vector2i(x, y)
			if mode == Mode.BUILD and _can_build(p):
				n += 1
				gold += Mutators.room_cost_of(client.state, build_room)
			elif mode == Mode.SELL and _can_sell(p):
				n += 1
				gold += int(Mutators.room_cost_of(client.state, g.get_room(p)) * Defs.SELL_REFUND)
	var me := client.my_faction()
	if mode == Mode.BUILD:
		_cost_label.text = "%d tiles  -%d gold" % [n, gold]
		_cost_label.modulate = Color(1.0, 0.95, 0.85) if me and me.gold >= gold else Color(1.0, 0.45, 0.4)
	else:
		_cost_label.text = "sell %d tiles  +%d gold" % [n, gold]
		_cost_label.modulate = Color(1.0, 0.85, 0.5)


## The cursor for what a click would do here.
func cursor_name() -> String:
	var g := client.state.grid
	var me := client.my_faction()
	var on_map := g.in_bounds(hover_tile)
	match mode:
		Mode.BUILD:
			return "build" if not on_map or dragging() or _can_build(hover_tile) else "no"
		Mode.SELL:
			return "sell"
		Mode.SUMMON:
			return "spell" if not on_map or _can_place(hover_tile) else "no"
		Mode.SPELL:
			if spell_target() in ["own_creature", "own_down"]:
				return "spell" if hover_creature >= 0 and _can_cast_at(hover_tile) else "no"
			return "spell" if not on_map or _can_cast_at(hover_tile) else "no"
		Mode.TRAP:
			return "trap" if not on_map or _can_trap(hover_tile) else "no"
		Mode.DISMANTLE:
			return "sell" if not on_map or _can_dismantle(hover_tile) else "no"
	if _slap_time > 0.0:
		return "slap"
	if me and not me.hand.is_empty():
		return "grab"
	if hover_creature >= 0:
		return "open"
	if dragging() or (on_map and Defs.is_diggable(g.get_kind(hover_tile))):
		return "dig" if dragging() or _can_dig(hover_tile) else "no"
	return "point"


func _update_cursor() -> void:
	_set_cursor(cursor_name())


## While the game is paused (briefing, pause menu, results) this node doesn't process, so the tool cursor
## it last set would stay over the paused screen: show the plain pointer instead.
func _on_frame() -> void:
	if get_tree().paused:
		_set_cursor("point")


func _set_cursor(want: String) -> void:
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
	event = Keybinds.translate(event)  # rebound keys (Settings > Controls) arrive as their defaults
	if event is InputEventKey and event.pressed and not event.echo:
		var code := Keybinds.code_of(event as InputEventKey)
		if ROOM_KEYS.has(code):
			set_mode(Mode.BUILD, ROOM_KEYS[code])
			return
		match event.physical_keycode:
			KEY_1:
				set_mode(Mode.SUMMON)
			KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_8:
				set_mode(Mode.BUILD, ROOM_KEYS[event.physical_keycode])
			SELL_KEY:
				set_mode(Mode.SELL)
			KEY_ESCAPE:
				set_mode(Mode.HAND)
				cancel_drag()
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
	if (mb.button_index == MOUSE_BUTTON_LEFT or mb.button_index == MOUSE_BUTTON_RIGHT) and rig and rig.camera:
		_update_hover(pointer_override if pointer_override.x >= 0 else mb.position)
	if mb.button_index == MOUSE_BUTTON_LEFT:
		if mb.pressed:
			# A press always starts over: a drag whose release we never saw is dropped.
			cancel_drag()
			_on_left_press(g)
		elif dragging():
			_finish_drag(g)
		get_viewport().set_input_as_handled()
	elif mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
		_on_right_press(g)
		get_viewport().set_input_as_handled()


## Send the drag's command, ending on the tile under the pointer or the last one it was over.
func _finish_drag(g: Grid) -> void:
	var a := _drag_start
	var b := hover_tile if g.in_bounds(hover_tile) else _drag_end
	cancel_drag()
	if not g.in_bounds(b):
		return
	match mode:
		Mode.BUILD:
			client.send_command({"c": Simulation.Cmd.BUILD_ROOM, "a": a, "b": b, "r": build_room})
		Mode.SELL:
			client.send_command({"c": Simulation.Cmd.SELL_ROOM, "a": a, "b": b})
		Mode.HAND:
			var on := _drag_on
			if on == DRAG_AUTO:
				on = _auto_mark(g, a, b)
			if on < 0 and a == b:
				tile_clicked.emit(a)
			if on >= 0:
				client.send_command({"c": Simulation.Cmd.MARK_DIG, "a": a, "b": b, "on": on == 1})


## For drags that began on floor: 1 to mark when some diggable tile inside is still unmarked,
## 0 to unmark when they all are, -1 when there is nothing to dig.
func _auto_mark(g: Grid, a: Vector2i, b: Vector2i) -> int:
	var any := false
	for y in range(mini(a.y, b.y), maxi(a.y, b.y) + 1):
		for x in range(mini(a.x, b.x), maxi(a.x, b.x) + 1):
			var p := Vector2i(x, y)
			if Defs.is_diggable(g.get_kind(p)) and _can_dig(p):
				if not g.is_marked_by(p, client.faction):
					return 1
				any = true
	return 0 if any else -1


func _on_left_press(g: Grid) -> void:
	match mode:
		Mode.SPELL:
			if spell_target() in ["own_creature", "own_down"]:
				if hover_creature >= 0:
					client.send_command({"c": Simulation.Cmd.CAST, "s": spell, "id": hover_creature})
			elif g.in_bounds(hover_tile) and _known(hover_tile):
				client.send_command({"c": Simulation.Cmd.CAST, "s": spell, "p": hover_tile})
			return
		Mode.TRAP:
			if g.in_bounds(hover_tile) and _known(hover_tile):
				client.send_command({"c": Simulation.Cmd.PLACE_TRAP, "k": trap_kind, "p": hover_tile})
			return
		Mode.DISMANTLE:
			if g.in_bounds(hover_tile) and _known(hover_tile):
				client.send_command({"c": Simulation.Cmd.REMOVE_TRAP, "p": hover_tile})
			return
	if mode == Mode.SUMMON:
		if g.in_bounds(hover_tile) and _known(hover_tile):
			client.send_command({"c": Simulation.Cmd.SUMMON_IMP, "p": hover_tile})
		return
	if mode == Mode.BUILD or mode == Mode.SELL:
		if g.in_bounds(hover_tile) and _known(hover_tile):
			_drag_start = hover_tile
			_drag_end = hover_tile
		return
	if hover_creature >= 0:
		client.send_command({"c": Simulation.Cmd.PICKUP, "id": hover_creature})
		return
	if g.in_bounds(hover_tile):
		# Deep in the fog: nothing to mark here (Explore.can_dig, which the host enforces too).
		if not _can_dig(hover_tile):
			return
		_drag_start = hover_tile
		_drag_end = hover_tile
		if Defs.is_diggable(g.get_kind(hover_tile)):
			_drag_on = 0 if g.is_marked_by(hover_tile, client.faction) else 1
		else:
			_drag_on = DRAG_AUTO


func _on_right_press(g: Grid) -> void:
	if mode != Mode.HAND:
		set_mode(Mode.HAND)
		return
	if dragging():
		cancel_drag()
		return
	var me := client.my_faction()
	if me and not me.hand.is_empty():
		if g.in_bounds(hover_tile):
			var fire_id := fire_target(hover_tile)
			if fire_id >= 0 and fire_asked.get_connections().size() > 0:
				fire_asked.emit(fire_id, hover_tile)  # QA: firing is never an accident
			else:
				client.send_command({"c": Simulation.Cmd.DROP, "p": hover_tile})
		return
	if hover_creature >= 0:
		client.send_command({"c": Simulation.Cmd.SLAP, "id": hover_creature})
		_slap_time = 0.3


## The creature on top of the hand if dropping it on p would fire it (p is your own portal), else -1.
func fire_target(p: Vector2i) -> int:
	var me := client.my_faction()
	var g := client.state.grid
	if not me or me.hand.is_empty() or not g.in_bounds(p) or g.get_kind(p) != Defs.Tile.PORTAL or not g.is_owned_by(p, client.faction):
		return -1
	var c := client.state.get_creature(int(me.hand.back()))
	return c.id if c and OfficeDrama.can_fire(client.state, c) else -1


## Fog of war: has the local keeper charted tile p (always true without fog)?
func _known(p: Vector2i) -> bool:
	var g := client.state.grid
	return g.in_bounds(p) and Explore.known(client.state, client.faction, g.idx(p))


## May the local keeper mark tile p for digging (charted, or within Explore.DIG_REACH of it)?
func _can_dig(p: Vector2i) -> bool:
	var g := client.state.grid
	return g.in_bounds(p) and Explore.can_dig(client.state, client.faction, g.idx(p))


func _can_build(p: Vector2i) -> bool:
	var g := client.state.grid
	return g.in_bounds(p) and _known(p) and g.get_kind(p) == Defs.Tile.FLOOR and g.is_owned_by(p, client.faction) \
		and g.get_room(p) == Defs.Room.NONE


func _can_sell(p: Vector2i) -> bool:
	var g := client.state.grid
	return g.in_bounds(p) and _known(p) and g.is_owned_by(p, client.faction) and g.get_room(p) in Defs.BUILDABLE_ROOMS


func _can_cast_at(p: Vector2i) -> bool:
	var g := client.state.grid
	match spell_target():
		"own_creature", "own_down":
			var c := client.state.get_creature(hover_creature)
			return c != null and (c.state == Defs.CState.DOWN) == (spell_target() == "own_down")
	return g.in_bounds(p) and _known(p) and g.is_walkable(p)


func _can_trap(p: Vector2i) -> bool:
	return mode == Mode.TRAP and _known(p) and Traps.placement_error(client.state, client.faction, trap_kind, p) == ""


func _can_dismantle(p: Vector2i) -> bool:
	return _known(p) and int(client.state.arsenal.trap_at(p).get("f", -1)) == client.faction


func _can_place(p: Vector2i) -> bool:
	var g := client.state.grid
	return g.in_bounds(p) and _known(p) and g.is_walkable(p) and g.is_owned_by(p, client.faction)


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
