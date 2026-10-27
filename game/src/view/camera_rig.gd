class_name CameraRig
extends Node3D
## Keeper camera: pan (WASD / arrows / middle drag / screen edge), zoom (wheel),
## rotate (Q/E), tilt (Ctrl + wheel). The pivot rides over terrain height.
## shake() jolts the camera for big hits (Settings > Accessibility "Reduce screen shake" stops it).

@export var pan_speed := 34.0
@export var zoom_min := 14.0
@export var zoom_max := 80.0
@export var pitch_min := 35.0
@export var pitch_max := 75.0
@export var rotate_speed := 1.8
@export var edge_pan_margin := 6
@export var edge_pan := true
## Wheel up zooms out instead of in (Settings > Gameplay).
var invert_zoom := false

var grid: Grid
var camera: Camera3D

var _yaw := 0.0
var _pitch := 55.0
var _dist := 28.0
var _target := Vector3.ZERO
var _target_dist := 28.0
var _ground_y := 0.0
var _dragging := false
## Edge panning only while the mouse is really inside the window.
var _mouse_in_window := false
## Screen shake: trauma 0..1 decays over time; the jolt grows with its square.
var _trauma := 0.0
var _shake_t := 0.0

const SHAKE_DECAY := 1.8
## Shakes fade out with distance from the camera's focus (world units).
const SHAKE_RANGE := 36.0


func _ready() -> void:
	camera = Camera3D.new()
	camera.fov = 42.0
	camera.far = 600.0
	add_child(camera)
	get_window().mouse_entered.connect(func() -> void: _mouse_in_window = true)
	get_window().mouse_exited.connect(func() -> void: _mouse_in_window = false)
	_apply()


func setup(g: Grid) -> void:
	grid = g


func focus(world: Vector3, instant: bool = false) -> void:
	_target = Vector3(world.x, 0, world.z)
	if instant:
		position = _target
		_ground_y = world.y
		_apply()


func set_view(yaw_deg: float, pitch_deg: float, dist: float) -> void:
	_yaw = deg_to_rad(yaw_deg)
	_pitch = clampf(pitch_deg, pitch_min, pitch_max)
	_target_dist = clampf(dist, zoom_min, zoom_max)
	_dist = _target_dist
	_apply()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_MIDDLE:
			_dragging = mb.pressed
		elif mb.pressed and (mb.button_index == MOUSE_BUTTON_WHEEL_UP or mb.button_index == MOUSE_BUTTON_WHEEL_DOWN):
			var dir := -1.0 if mb.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0
			if invert_zoom:
				dir = -dir
			if mb.ctrl_pressed:
				_pitch = clampf(_pitch - dir * 3.0, pitch_min, pitch_max)
			else:
				_target_dist = clampf(_target_dist * (1.0 + dir * 0.12), zoom_min, zoom_max)
	elif event is InputEventMouseMotion and _dragging:
		var mm := event as InputEventMouseMotion
		var k := _dist * 0.0025
		_target += _flat_basis() * Vector3(-mm.relative.x * k, 0, -mm.relative.y * k)


func _process(delta: float) -> void:
	var move := Vector2.ZERO
	if Keybinds.held(KEY_W) or Keybinds.held(KEY_UP):
		move.y -= 1
	if Keybinds.held(KEY_S) or Keybinds.held(KEY_DOWN):
		move.y += 1
	if Keybinds.held(KEY_A) or Keybinds.held(KEY_LEFT):
		move.x -= 1
	if Keybinds.held(KEY_D) or Keybinds.held(KEY_RIGHT):
		move.x += 1
	if edge_pan and _mouse_in_window and DisplayServer.window_is_focused():
		var vp := get_viewport()
		var m := vp.get_mouse_position()
		var r := vp.get_visible_rect()
		if r.has_point(m):
			if m.x < edge_pan_margin: move.x -= 1
			if m.x > r.size.x - edge_pan_margin: move.x += 1
			if m.y < edge_pan_margin: move.y -= 1
			if m.y > r.size.y - edge_pan_margin: move.y += 1
	if move != Vector2.ZERO:
		var k := pan_speed * (_dist / 38.0) * delta
		_target += _flat_basis() * Vector3(move.x * k, 0, move.y * k)
	if Keybinds.held(KEY_Q):
		_yaw += rotate_speed * delta
	if Keybinds.held(KEY_E):
		_yaw -= rotate_speed * delta

	if grid:
		var w := grid.width * Defs.TILE_SIZE
		var h := grid.height * Defs.TILE_SIZE
		_target.x = clampf(_target.x, 0.0, w)
		_target.z = clampf(_target.z, 0.0, h)
		var t := Vector2i(int(_target.x / Defs.TILE_SIZE), int(_target.z / Defs.TILE_SIZE))
		if grid.in_bounds(t):
			_ground_y = lerpf(_ground_y, TerrainMesher.stand_y(grid, t), delta * 3.0)

	position = position.lerp(Vector3(_target.x, 0, _target.z), clampf(delta * 12.0, 0.0, 1.0))
	_dist = lerpf(_dist, _target_dist, clampf(delta * 10.0, 0.0, 1.0))
	if GameSettings.reduce_shake:
		_trauma = 0.0
	_trauma = maxf(0.0, _trauma - delta * SHAKE_DECAY)
	_shake_t += delta
	_apply()


## Jolt the camera (amount 0..1). With a world position, the shake fades with distance from
## what the camera looks at, so a fight across the map does not rattle the screen.
func shake(amount: float, at: Vector3 = Vector3.INF) -> void:
	if GameSettings.reduce_shake:
		return
	var k := 1.0
	if at != Vector3.INF:
		k = clampf(1.0 - Vector2(at.x - position.x, at.z - position.z).length() / SHAKE_RANGE, 0.0, 1.0)
	_trauma = minf(1.0, _trauma + amount * k)


func shaking() -> bool:
	return _trauma > 0.0


func _flat_basis() -> Basis:
	return Basis(Vector3.UP, _yaw)


func _apply() -> void:
	if not camera:
		return
	position.y = _ground_y
	rotation = Vector3(0, _yaw, 0)
	var p := deg_to_rad(_pitch)
	camera.position = Vector3(0, sin(p) * _dist, cos(p) * _dist)
	camera.rotation = Vector3(-p, 0, 0)
	if _trauma > 0.0:
		var s := _trauma * _trauma
		var t := _shake_t * 31.0
		camera.position += Vector3(sin(t * 1.13), sin(t * 0.91 + 1.7), 0.0) * s * 0.012 * _dist
		camera.rotation.z = sin(t * 0.77 + 0.4) * s * 0.025
