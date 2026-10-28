extends SceneTree
## Input regression test: real mouse events through the window (the GUI, the stretch transform
## and Input's event buffering included), not the hand's test shortcuts.
##   godot --headless -s res://tests/input_smoke.gd
## Checks that a drag over N tiles marks N tiles (also when the button comes up before the next
## frame is drawn), that a quick click lands where the pointer is, that clicks right next to the
## console still reach the world (and clicks on it don't), that a room drag builds, and that no
## frame takes too long while dragging and while the marks come in.

## Headless frames have no rendering: what is left is the scripts. The dev box shares its CPU
## with other jobs, so this is generous; the frames it guards against took 80-100 ms.
const MAX_FRAME_MS := 50.0

var _fails := 0
var _frames: Array[float] = []
var _last_us := 0
var _measuring := false


func check(cond: bool, what: String) -> void:
	print(("  ok   " if cond else "  FAIL ") + what)
	if not cond:
		_fails += 1


func _initialize() -> void:
	process_frame.connect(_on_frame)
	_run.call_deferred()


func _on_frame() -> void:
	var now := Time.get_ticks_usec()
	if _measuring and _last_us > 0:
		_frames.append((now - _last_us) / 1000.0)
	_last_us = now


func _wait(sec: float) -> void:
	await create_timer(sec).timeout


func _frame() -> void:
	await process_frame


## Window position of a point in the viewport's (stretched) canvas.
func _win(canvas: Vector2) -> Vector2:
	return root.get_final_transform() * canvas


func _move(canvas: Vector2) -> void:
	var ev := InputEventMouseMotion.new()
	ev.position = _win(canvas)
	ev.global_position = ev.position
	ev.button_mask = MOUSE_BUTTON_MASK_LEFT if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) else 0
	Input.parse_input_event(ev)


func _button(canvas: Vector2, pressed: bool, button := MOUSE_BUTTON_LEFT) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = button
	ev.pressed = pressed
	ev.position = _win(canvas)
	ev.global_position = ev.position
	ev.button_mask = (MOUSE_BUTTON_MASK_LEFT if button == MOUSE_BUTTON_LEFT else MOUSE_BUTTON_MASK_RIGHT) if pressed else 0
	Input.parse_input_event(ev)


func _key(code: Key) -> void:
	for down in [true, false]:
		var ev := InputEventKey.new()
		ev.physical_keycode = code
		ev.keycode = code
		ev.pressed = down
		Input.parse_input_event(ev)


## Screen (canvas) position of tile p: its top for walls.
func _screen(cam: Camera3D, g: Grid, p: Vector2i) -> Vector2:
	var at := TerrainMesher.tile_center(g, p)
	if Defs.is_solid(g.get_kind(p)):
		at.y = TerrainMesher.base_y(g, p)
	return cam.unproject_position(at)


## A row of n unmarked diggable tiles near `from`, every one on screen.
func _earth_run(g: Grid, cam: Camera3D, from: Vector2i, n: int, avoid: Rect2) -> Vector2i:
	var vis := Rect2(Vector2(80, 120), Vector2(1920 - 160, 1080 - 120 - 380))
	for r in range(3, 16):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var p := from + Vector2i(dx, dy)
				var ok := true
				for k in n:
					var q := p + Vector2i(k, 0)
					if not g.in_bounds(q) or not Defs.is_diggable(g.get_kind(q)) or g.marks[g.idx(q)] != 0 \
							or not vis.has_point(_screen(cam, g, q)) or avoid.has_point(Vector2(q)):
						ok = false
						break
				if ok:
					return p
	return Vector2i(-1, -1)


## A block of `size` tiles near `from` (not the Boss's) whose every tile shows on screen, clear of
## the tiles in `avoid` (each with a margin of 5 tiles along x).
func _block_on_screen(g: Grid, cam: Camera3D, from: Vector2i, size: Vector2i, avoid: Array) -> Vector2i:
	var vis := Rect2(Vector2(80, 140), Vector2(1920 - 160, 1080 - 140 - 380))
	for r in range(2, 14):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var p := from + Vector2i(dx, dy)
				var ok := true
				for y in size.y:
					for x in size.x:
						var q := p + Vector2i(x, y)
						if not g.in_bounds(q) or g.get_kind(q) == Defs.Tile.HEART or g.get_room(q) != Defs.Room.NONE \
								or not vis.has_point(cam.unproject_position(TerrainMesher.tile_center(g, q))):
							ok = false
						for t: Vector2i in avoid:
							if absi(t.y - q.y) <= 1 and absi(t.x - q.x) <= 5:
								ok = false
				if ok:
					return p
	return Vector2i(-1, -1)


func _marked(g: Grid, f: int, a: Vector2i, n: int) -> int:
	var m := 0
	for k in n:
		if g.is_marked_by(a + Vector2i(k, 0), f):
			m += 1
	return m


func _run() -> void:
	root.size = Vector2i(1600, 900)
	var session: Node = root.get_node("Session")
	session.set_meta("boot", {"mode": "single", "seed": 7, "size": "medium", "keepers": 2, "heroes": false,
		"ai": "easy", "fog": false, "events": false})
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await _wait(1.0)
	var client: Client = session.client
	var sim: Simulation = session.host.sim
	var world: WorldView = main.get_node("World")
	var hand := world.hand
	var cam := world.rig.camera
	var hud: Node = main.find_child("Hud", true, false)
	var g := client.state.grid
	var f := client.faction
	var me := client.my_faction()
	check(hand.pointer_override.x < 0, "the hand follows the real pointer")
	# Far enough out to see a few rows of rock around the Boss.
	world.rig.focus(TerrainMesher.tile_center(g, me.heart), true)
	world.rig.set_view(0.0, 55.0, 46.0)
	await _wait(0.5)
	# The machine's own noise first: a second of frames doing nothing in particular.
	_measuring = true
	await _wait(1.0)
	var idle_worst := 0.0
	for ms in _frames:
		idle_worst = maxf(idle_worst, ms)
	_frames.clear()

	# 1. A slow drag over a row of rock marks every tile in it.
	var n := 5
	var a := _earth_run(g, cam, me.heart, n, Rect2())
	check(a.x >= 0, "found a row of %d rock tiles on screen" % n)
	_move(_screen(cam, g, a))
	await _frame()
	await _frame()
	_button(_screen(cam, g, a), true)
	await _frame()
	for k in range(1, n):
		var at := _screen(cam, g, a + Vector2i(k, 0))
		_move(at)
		await _frame()
	_button(_screen(cam, g, a + Vector2i(n - 1, 0)), false)
	await _wait(0.3)
	check(_marked(g, f, a, n) == n, "a drag over %d tiles marks %d (%d)" % [n, n, _marked(g, f, a, n)])

	# 2. A fast drag: the pointer moves and the button comes up before the next frame. The drag
	# ends on the tile under the release, not the one the last frame saw.
	var b := _earth_run(g, cam, me.heart, n, Rect2(Vector2(a), Vector2(n, 1)))
	_move(_screen(cam, g, b))
	await _frame()
	await _frame()
	_button(_screen(cam, g, b), true)
	await _frame()
	var end := _screen(cam, g, b + Vector2i(n - 1, 0))
	_move(end)
	_button(end, false)
	await _wait(0.3)
	check(_marked(g, f, b, n) == n, "a fast drag released before the next frame marks all %d (%d)" % [n, _marked(g, f, b, n)])

	# 3. A quick click: move and click within one frame, on a tile the pointer was not over.
	var c := _earth_run(g, cam, me.heart + Vector2i(0, 3), 1, Rect2(Vector2(a), Vector2(n, 1)).merge(Rect2(Vector2(b), Vector2(n, 1))))
	var far := _earth_run(g, cam, me.heart + Vector2i(-6, -3), 1, Rect2(Vector2(c), Vector2.ONE))
	_move(_screen(cam, g, far))
	await _frame()
	await _frame()
	_move(_screen(cam, g, c))
	_button(_screen(cam, g, c), true)
	_button(_screen(cam, g, c), false)
	await _wait(0.3)
	check(g.is_marked_by(c, f) and not g.is_marked_by(far, f), "a quick click marks the tile under the click, not the last hovered one")

	# 4. Between the floating clusters and right next to the tray: the world, not the HUD. On the
	# tray: nothing in the world.
	var console: Control = hud.commands.get_child(1)  # the tray's frame (paint-float)
	var tray_r := console.get_global_rect()
	var top := tray_r.position.y
	var map_r := (hud.get("_map_frame") as Control).get_global_rect()
	# (The tray's tab plates stand on it in the middle: aim beside them, or between the clusters.)
	var beside := Vector2(-1, -1)
	for at: Vector2 in [Vector2((map_r.end.x + tray_r.position.x) * 0.5, tray_r.get_center().y), Vector2(1500.0, top - 10),
			Vector2(1400.0, top - 10), Vector2(400.0, top - 10), Vector2(300.0, top - 10)]:
		_move(at)
		await _frame()
		await _frame()
		if root.gui_get_hovered_control() == null:
			beside = at
			break
	check(beside.x >= 0, "a spot between the clusters without HUD on it")
	var hit := HandController.raycast_tile(g, cam.project_ray_origin(beside), cam.project_ray_normal(beside))
	var edge: Vector2i = hit.get("tile", Vector2i(-1, -1))
	check(g.in_bounds(edge), "a tile shows between the clusters")
	if g.in_bounds(edge):
		sim.emit({"t": GameState.Ev.TILE, "p": edge, "k": Defs.Tile.EARTH, "o": -1, "h": 0, "e": g.get_elev(edge)})
		await _wait(0.3)
		# Now that a wall stands there, the spot may look onto its top or the one in front.
		hit = HandController.raycast_tile(g, cam.project_ray_origin(beside), cam.project_ray_normal(beside))
		edge = hit.get("tile", edge)
		if not Defs.is_diggable(g.get_kind(edge)):
			sim.emit({"t": GameState.Ev.TILE, "p": edge, "k": Defs.Tile.EARTH, "o": -1, "h": 0, "e": g.get_elev(edge)})
			await _wait(0.3)
		_move(beside)
		await _frame()
		await _frame()
		check(root.gui_get_hovered_control() == null, "no HUD control under the pointer between the clusters")
		_button(beside, true)
		_button(beside, false)
		await _wait(0.3)
		check(g.is_marked_by(edge, f), "a click between the clusters marks the rock there (%s)" % edge)
	var marks_before := 0
	for i in g.marks.size():
		if g.marks[i] & (1 << f):
			marks_before += 1
	# (On the tray's own lacquer, not on one of its buttons.)
	var r := console.get_global_rect()
	var on_console := Vector2(-1, -1)
	for at: Vector2 in [Vector2(r.position.x + 5, r.get_center().y), Vector2(r.end.x - 5, r.get_center().y),
			Vector2(r.get_center().x, r.end.y - 4), Vector2(r.get_center().x, r.position.y + 4)]:
		_move(at)
		await _frame()
		await _frame()
		if root.gui_get_hovered_control() == console:
			on_console = at
			break
	check(on_console.x >= 0, "a spot on the tray's lacquer")
	_button(on_console, true)
	_button(on_console, false)
	await _wait(0.3)
	var marks_after := 0
	for i in g.marks.size():
		if g.marks[i] & (1 << f):
			marks_after += 1
	check(marks_after == marks_before and not hand.dragging(), "a click on the tray reaches nothing in the world")

	# 5. Build mode: a drag over claimed floor builds the room, ending where the button came up.
	var la := _block_on_screen(g, cam, me.heart, Vector2i(3, 2), [a, b, c, edge])
	var lb := la + Vector2i(2, 1)
	check(la.x >= 0, "a 3x2 spot for a Lair on screen")
	for y in range(la.y, lb.y + 1):
		for x in range(la.x, lb.x + 1):
			var p := Vector2i(x, y)
			sim.emit({"t": GameState.Ev.TILE, "p": p, "k": Defs.Tile.FLOOR, "o": f, "h": 0, "e": g.get_elev(me.heart)})
	await _wait(0.3)
	_key(KEY_3)
	await _frame()
	check(hand.mode == HandController.Mode.BUILD and hand.build_room == Defs.Room.LAIR, "3 picks the Lair")
	_move(_screen(cam, g, la))
	await _frame()
	await _frame()
	_button(_screen(cam, g, la), true)
	await _frame()
	_move(_screen(cam, g, lb))
	_button(_screen(cam, g, lb), false)
	await _wait(0.4)
	var lair := 0
	for y in range(la.y, lb.y + 1):
		for x in range(la.x, lb.x + 1):
			if g.get_room(Vector2i(x, y)) == Defs.Room.LAIR:
				lair += 1
	check(lair == 6, "a build drag builds a 3x2 Lair (%d/6)" % lair)
	_button(_screen(cam, g, la), true, MOUSE_BUTTON_RIGHT)
	_button(_screen(cam, g, la), false, MOUSE_BUTTON_RIGHT)
	await _frame()
	check(hand.mode == HandController.Mode.HAND, "right-click puts the tool away")

	# 6. A big dig drag, and the frames while its marks come in.
	_frames.clear()
	var big_a := me.heart + Vector2i(-9, -9)
	var big_b := me.heart + Vector2i(9, 9)
	client.send_command({"c": Simulation.Cmd.MARK_DIG, "a": big_a, "b": big_b, "on": true})
	await _wait(1.5)
	_measuring = false
	var worst := 0.0
	var over := 0
	var limit := MAX_FRAME_MS + idle_worst
	for ms in _frames:
		worst = maxf(worst, ms)
		if ms > limit:
			over += 1
	check(over <= 1, "frames while dragging and re-marking stay under %d ms + the idle worst %.0f ms (worst %.1f ms, %d over, %d frames)" % [
		int(MAX_FRAME_MS), idle_worst, worst, over, _frames.size()])
	print("INPUT SMOKE: ", "PASSED" if _fails == 0 else "FAILED (%d)" % _fails)
	quit(1 if _fails > 0 else 0)
