class_name HellosSpinner
extends TextureRect
## The busy indicator: Head Office's brass pentagram seal, turning (with a little hitch at each
## point, like a clockwork dial). Size it with custom_minimum_size.

## Turns per second.
@export var speed := 0.6
var _t := 0.0


func _ready() -> void:
	texture = UiTheme.paint_tex("mi_spinner")
	if not texture:
		texture = UiTheme.hellos("pentagram")
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if custom_minimum_size == Vector2.ZERO:
		custom_minimum_size = Vector2(32, 32)
	resized.connect(func() -> void: pivot_offset = size * 0.5)


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_t += delta * speed
	# Five steps a turn, each eased: it ticks from point to point.
	var step := floorf(_t * 5.0)
	var f := _t * 5.0 - step
	rotation = (step + f * f * (3.0 - 2.0 * f)) * TAU / 5.0
