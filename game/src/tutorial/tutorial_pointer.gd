class_name TutorialPointer
extends Control
## The tutorial's finger: a pulsing ember frame around a HUD control (the kit's tile_glow) with a
## bobbing painted arrow (docs_pointer: red lacquer, brass rim) pointing at it, or the arrow and a
## brass ring on a spot in the dungeon (a tile, a creature). Off-screen
## world targets get the arrow at the screen edge, turned towards them. A full-rect overlay on
## the HUD that never takes the mouse.

const ART := "res://assets/ui/tutorial/"
const ARROW_SIZE := 92.0
const EDGE := 70.0

var camera: Camera3D
var _arrow: Texture2D
var _ring: Texture2D
var _frame: StyleBoxTexture
var _control: Control
var _world := Vector3.INF
var _label := ""
var _t := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_arrow = UiTheme.paint_tex("docs_pointer")
	if _arrow == null:
		_arrow = _tex("pointer_arrow")
	_ring = UiTheme.paint_tex("ring")
	_frame = UiTheme.paint("tile_glow", Vector4.ZERO)
	z_index = 20


static func _tex(file: String) -> Texture2D:
	var p := ART + file + ".png"
	return UiTheme.texture(p) if ResourceLoader.exists(p) else null


func point_control(c: Control, label := "") -> void:
	_control = c
	_world = Vector3.INF
	_label = label


func point_world(pos: Vector3, label := "") -> void:
	_control = null
	_world = pos
	_label = label


func clear() -> void:
	_control = null
	_world = Vector3.INF
	_label = ""


func is_pointing() -> bool:
	return (_control != null and is_instance_valid(_control)) or _world != Vector3.INF


## Where the pointer is aimed in this control's space (tests and screenshots), or (-1, -1).
func aim() -> Vector2:
	var r := _target_rect()
	return r.get_center() if r.size.x >= 0.0 else Vector2(-1, -1)


func _target_rect() -> Rect2:
	var inv := get_global_transform().affine_inverse()
	if _control != null and is_instance_valid(_control) and _control.is_visible_in_tree():
		var xf := inv * _control.get_global_transform()
		return Rect2(xf.origin, _control.size * xf.get_scale())
	if _world != Vector3.INF and camera and is_instance_valid(camera):
		if camera.is_position_behind(_world):
			return Rect2(Vector2(size.x / 2.0, size.y - EDGE), Vector2.ZERO)
		var s := inv * camera.unproject_position(_world)
		return Rect2(s, Vector2.ZERO)
	return Rect2(0, 0, -1, -1)


func _process(delta: float) -> void:
	_t += delta
	queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and not is_visible_in_tree() or what == NOTIFICATION_EXIT_TREE:
		Subtitles.lift = 0.0


func _draw() -> void:
	Subtitles.lift = 0.0
	var r := _target_rect()
	if r.size.x < 0.0:
		return
	var pulse := 0.5 + 0.5 * sin(_t * 5.0)
	var bob := sin(_t * 4.0) * 10.0
	if _control != null:
		# The ember frame around the control, breathing.
		var grow := 8.0 + pulse * 6.0
		_frame.modulate_color = Color(1.0, 1.0, 1.0, 0.65 + 0.35 * pulse)
		draw_style_box(_frame, r.grow(grow))
		draw_style_box(_frame, r.grow(grow + 2.0))
		# The arrow sits above controls in the lower half of the screen, below the others.
		var above := r.get_center().y > size.y * 0.4
		var tip := Vector2(r.get_center().x, r.position.y - grow - 6.0 if above else r.end.y + grow + 6.0)
		if above:
			# Head Office's subtitles sit over the tray: lift them clear of the arrow.
			Subtitles.lift = maxf(0.0, size.y - (tip.y - ARROW_SIZE - 24.0) - Subtitles.BOTTOM)
		_draw_arrow(tip + Vector2(0, -bob if above else bob), 0.0 if above else PI)
		return
	# A world spot: on screen, a ring and the arrow above it; off screen, the arrow at the edge.
	var p := r.position
	var inner := Rect2(Vector2(EDGE, EDGE), size - Vector2(EDGE, EDGE) * 2.0)
	if inner.has_point(p):
		var ring := 26.0 + pulse * 8.0
		if _ring:
			draw_texture_rect(_ring, Rect2(p - Vector2(ring, ring * 0.6), Vector2(ring, ring * 0.6) * 2.0), false)
			var outer := ring + 10.0 + pulse * 6.0
			draw_texture_rect(_ring, Rect2(p - Vector2(outer, outer * 0.6), Vector2(outer, outer * 0.6) * 2.0), false,
				Color(1, 0.8, 0.5, 0.5 * (1.0 - pulse)))
		else:
			draw_arc(p, ring, 0.0, TAU, 40, Color(UiTheme.LAVA_HI, 0.95), 5.0, true)
		_draw_arrow(p + Vector2(0, -ring - 8.0 - absf(bob)), 0.0)
	else:
		var c := size / 2.0
		var q := Vector2(clampf(p.x, inner.position.x, inner.end.x), clampf(p.y, inner.position.y, inner.end.y))
		var ang := (p - c).angle() - PI / 2.0
		_draw_arrow(q + (p - c).normalized() * bob * 0.6, ang)
	if _label != "":
		var f := UiTheme.font(700)
		var at := p + Vector2(0, 46)
		at = Vector2(clampf(at.x, EDGE, size.x - EDGE), clampf(at.y, EDGE, size.y - EDGE))
		var w := f.get_string_size(_label, HORIZONTAL_ALIGNMENT_CENTER, -1, 22).x
		draw_string_outline(f, at - Vector2(w / 2.0, 0), _label, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, 8, UiTheme.BG)
		draw_string(f, at - Vector2(w / 2.0, 0), _label, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, UiTheme.TEXT)


## The arrow with its tip at `tip`, pointing down when angle is 0.
func _draw_arrow(tip: Vector2, angle: float) -> void:
	draw_set_transform(tip, angle, Vector2.ONE)
	if _arrow:
		var w := ARROW_SIZE * _arrow.get_width() / maxf(1.0, _arrow.get_height())
		draw_texture_rect(_arrow, Rect2(Vector2(-w / 2.0, -ARROW_SIZE), Vector2(w, ARROW_SIZE)), false)
	else:
		draw_colored_polygon(PackedVector2Array([Vector2(0, 0), Vector2(-24, -30), Vector2(24, -30)]), UiTheme.RED)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
