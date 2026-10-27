class_name Subtitles
extends Control
## Captions for Head Office (the Narrator): a dark strip at the bottom centre with the intercom
## portrait, "Head Office:" and the line, shown for every line the narrator speaks (also when the
## Voice bus is muted, or a line has no voice take). Toggle: Subtitles.set_enabled() (saved in
## user://subtitles.cfg).

const PATH := "user://subtitles.cfg"
const ART := "res://assets/ui/tutorial/"
const WIDTH := 980.0
## Lift above the bottom edge (clears the HUD's console and its tab row).
const BOTTOM := 262.0
const FADE := 0.25
## A caption stays at least this long after its line ends, to finish reading.
const LINGER := 1.2

static var enabled := true
static var _loaded := false

var narrator: Narrator
var _panel: PanelContainer
var _portrait: TextureRect
var _text: Label
var _plain := ""
var _until := -1.0
var _now := 0.0
var _talking := false
var _tex_idle: Texture2D
var _tex_talk: Texture2D


static func load_settings() -> void:
	if _loaded:
		return
	_loaded = true
	var cfg := ConfigFile.new()
	if cfg.load(PATH) == OK:
		enabled = bool(cfg.get_value("subtitles", "enabled", true))


static func set_enabled(on: bool) -> void:
	enabled = on
	var cfg := ConfigFile.new()
	cfg.set_value("subtitles", "enabled", on)
	cfg.save(PATH)


func setup(n: Narrator) -> void:
	narrator = n
	narrator.spoke.connect(show_line)
	narrator.finished.connect(func() -> void:
		_talking = false
		_until = minf(_until, _now + LINGER) if _until > 0.0 else _until)


func _ready() -> void:
	load_settings()
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_tex_idle = _art("head_office")
	_tex_talk = _art("head_office_talk")
	_panel = PanelContainer.new()
	_panel.theme_type_variation = "PanelDark"
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_panel.offset_top = -BOTTOM
	_panel.offset_bottom = -BOTTOM
	add_child(_panel)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 14)
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(hb)
	_portrait = TextureRect.new()
	_portrait.texture = _tex_idle
	_portrait.custom_minimum_size = Vector2(64, 64)
	_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_portrait.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_portrait.visible = _tex_idle != null
	hb.add_child(_portrait)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", -2)
	vb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(vb)
	var who := Label.new()
	who.text = "HEAD OFFICE"
	who.add_theme_font_override("font", UiTheme.font(700))
	who.add_theme_font_size_override("font_size", 15)
	who.add_theme_color_override("font_color", UiTheme.GOLD)
	who.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(who)
	_text = Label.new()
	_text.add_theme_font_override("font", UiTheme.font(600))
	_text.add_theme_font_size_override("font_size", 23)
	_text.add_theme_color_override("font_color", UiTheme.CREAM)
	_text.add_theme_color_override("font_outline_color", UiTheme.INK)
	_text.add_theme_constant_override("outline_size", 4)
	_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(_text)
	_panel.modulate.a = 0.0
	_panel.visible = false


static func _art(file: String) -> Texture2D:
	var p := ART + file + ".png"
	return UiTheme.texture(p) if ResourceLoader.exists(p) else null


## Show a caption (also used without a narrator, e.g. tests).
func show_line(_key: String, text: String, seconds: float) -> void:
	if text == "" or not enabled or Narrator.speaker(_key) != "":  # COMBAT: rivals get a RivalCard
		return
	_set_speaker_text(text)
	_talking = true
	_until = _now + seconds + LINGER
	_panel.visible = true
	_layout()


func _set_speaker_text(text: String) -> void:
	_plain = "Head Office: " + text
	_text.text = wrap_text(text, UiTheme.font(600), 23, WIDTH)


## Greedy word wrap at a pixel width (the panel then sizes exactly to its lines).
static func wrap_text(text: String, font: Font, font_size: int, width: float) -> String:
	var lines: Array[String] = []
	var line := ""
	for word in text.split(" ", false):
		var next := word if line == "" else line + " " + word
		if line != "" and font.get_string_size(next, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > width:
			lines.append(line)
			line = word
		else:
			line = next
	if line != "":
		lines.append(line)
	return "\n".join(lines)


func _layout() -> void:
	_panel.reset_size()
	_panel.offset_left = -_panel.size.x / 2.0
	_panel.offset_right = _panel.size.x / 2.0
	_panel.offset_top = -BOTTOM - _panel.size.y
	_panel.offset_bottom = -BOTTOM


func is_showing() -> bool:
	return _panel.visible and _until > _now


func current_text() -> String:
	return _plain if is_showing() else ""


func _process(delta: float) -> void:
	_now += minf(delta, 0.1)
	var show := enabled and _until > _now
	_panel.modulate.a = move_toward(_panel.modulate.a, 1.0 if show else 0.0, delta / FADE)
	_panel.visible = _panel.modulate.a > 0.01
	if _portrait.visible and _tex_talk:
		# The intercom lamp flickers while Head Office talks.
		_portrait.texture = _tex_talk if _talking and fmod(_now, 0.5) < 0.3 else _tex_idle
