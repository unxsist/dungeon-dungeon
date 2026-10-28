class_name TutorialCard
extends Control
## The branch manager pops in from the right edge with a painted speech bubble (docs_bubble_r: cream
## paper, its tail on him) when a tutorial step starts ("Step 4 of 15 · A Treasury", pointing),
## gives a thumbs up when one is done, and holds his clipboard at the end. Never takes the mouse.

const ART := "res://assets/ui/tutorial/"
const SHOW_SEC := 4.5
const SLIDE := 0.35
const MASCOT_H := 380.0

var _mascot: TextureRect
var _bubble: PanelContainer
var _title: Label
var _sub: Label
var _poses := {}
var _left := 0.0
var _out := 1.0  # 0 = fully in, 1 = hidden off the edge
var _hold := false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for pose in ["point", "thumbs", "clipboard"]:
		var p := ART + "mascot_%s.png" % pose
		if ResourceLoader.exists(p):
			_poses[pose] = UiTheme.texture(p)
	_mascot = TextureRect.new()
	_mascot.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_mascot.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_mascot.size = Vector2(MASCOT_H * 0.66, MASCOT_H)
	_mascot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_mascot)
	_bubble = PanelContainer.new()
	_bubble.add_theme_stylebox_override("panel", UiTheme.paint("docs_bubble_r", Vector4(30, 18, 40, 50)))
	_bubble.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiTheme.paper(_bubble)
	add_child(_bubble)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", -2)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bubble.add_child(vb)
	_sub = Label.new()
	_sub.theme_type_variation = "Caption"
	_sub.add_theme_font_size_override("font_size", 14)
	_sub.add_theme_color_override("font_color", UiTheme.INK_BAD)
	vb.add_child(_sub)
	_title = Label.new()
	_title.theme_type_variation = "Title"
	_title.add_theme_font_size_override("font_size", 34)
	_title.add_theme_color_override("font_color", UiTheme.INK)
	vb.add_child(_title)
	visible = false


## Pop in. pose: "point", "thumbs" or "clipboard"; hold: stay until hidden.
func show_card(pose: String, title: String, sub: String, hold := false) -> void:
	_mascot.texture = _poses.get(pose, null)
	_title.text = title
	_sub.text = sub.to_upper()
	_hold = hold
	_left = SHOW_SEC
	visible = true
	_bubble.reset_size()


func hide_card() -> void:
	_hold = false
	_left = 0.0


func _process(delta: float) -> void:
	if not visible:
		return
	_left -= delta
	var showing := _hold or _left > 0.0
	_out = move_toward(_out, 0.0 if showing else 1.0, delta / SLIDE)
	if _out >= 1.0 and not showing:
		visible = false
		return
	var e := _out * _out * (3.0 - 2.0 * _out)
	var w := _mascot.size.x
	# Right edge, in the middle band between the staff directory and the creature card.
	var x := size.x - w - 10.0 + e * (w + 40.0)
	var y := size.y * 0.5 - MASCOT_H * 0.55
	_mascot.position = Vector2(x, y)
	# The bubble's tail (bottom right) points at his head.
	_bubble.position = Vector2(x - _bubble.size.x + 70.0, y - 30.0)
	_bubble.modulate.a = 1.0 - e
