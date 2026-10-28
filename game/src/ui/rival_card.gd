class_name RivalCard
extends Control
## COMBAT: a rival branch manager on the line. When a rival keeper's taunt plays (Narrator speaks a
## rival_* key, see Rivals and Narrator's COMBAT block), an "incoming call" card slides in at the top
## right: the rival's portrait, name, title and branch, and what they say (the caption for the
## voice line). It stays while they talk and a moment after, then hangs up. Built from UiTheme
## variations only (HELLOS restyles it). Mounted by Hud.setup (mount()).

const WIDTH := 470.0
const TOP := 128.0
const RIGHT := 22.0
const LINGER := 2.4
const SLIDE := 0.22

var client: Client
var _panel: PanelContainer
var _portrait: TextureRect
var _caption: Label
var _name: Label
var _title: Label
var _text: Label
var _until := -1.0
var _now := 0.0
var _shown := false
var _narrator: Narrator
## The last line shown: [persona, text] (tests and dev).
var last: Array = []


static func mount(h: Control) -> RivalCard:
	var r := RivalCard.new()
	r.name = "RivalCard"
	r.client = h.get("client")
	h.add_child(r)
	var alerts: Node = h.get("alerts")
	if alerts:
		h.move_child(r, alerts.get_index())
	return r


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_panel = PanelContainer.new()
	_panel.theme_type_variation = "PanelDark"
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.custom_minimum_size.x = WIDTH
	_panel.visible = false
	add_child(_panel)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 14)
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(hb)
	_portrait = TextureRect.new()
	_portrait.custom_minimum_size = Vector2(108, 108)
	_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_portrait.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(_portrait)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 1)
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(vb)
	_caption = Label.new()
	_caption.theme_type_variation = "Caption"
	_caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(_caption)
	_name = Label.new()
	_name.theme_type_variation = "TitleLight"
	_name.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(_name)
	_title = Label.new()
	_title.theme_type_variation = "Caption"
	_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(_title)
	_text = Label.new()
	_text.theme_type_variation = "Value"
	_text.add_theme_font_size_override("font_size", 21)
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.custom_minimum_size.x = WIDTH - 150.0
	_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(_text)


func _connect_narrator() -> void:
	if _narrator or not is_inside_tree():
		return
	_narrator = get_tree().get_first_node_in_group("narrator") as Narrator
	if _narrator:
		_narrator.spoke.connect(_on_spoke)
		_narrator.finished.connect(func() -> void:
			if _shown:
				_until = minf(_until, _now + LINGER))


func _on_spoke(key: String, text: String, secs: float) -> void:
	var p := Narrator.speaker(key)
	if p == "":
		return
	show_call(p, text, secs)


## Show persona p on the line saying text, for about secs (plus a moment to finish reading).
func show_call(p: String, text: String, secs: float) -> void:
	last = [p, text]
	_portrait.texture = UiTheme.texture("res://assets/ui/portraits/%s.png" % String(Rivals.persona_prop(p, "portrait", "")))
	var branch := ""
	if client:
		for fac in client.state.factions:
			if fac.persona == p:
				branch = fac.display_name
	_caption.text = "INCOMING CALL" + (" - %s" % branch.to_upper() if branch != "" else "")
	_name.text = Rivals.display(p)
	_title.text = "%s  ·  %s" % [String(Rivals.persona_prop(p, "title", "")), String(Rivals.persona_prop(p, "style", ""))]
	_text.text = "“%s”" % text
	_until = _now + maxf(secs, 2.0) + LINGER
	_panel.reset_size()
	if not _shown:
		_shown = true
		_panel.visible = true
		_panel.modulate.a = 0.0
		_place(1.0)
		var tw := create_tween().set_parallel()
		tw.tween_property(_panel, "modulate:a", 1.0, SLIDE)
		tw.tween_method(_place, 1.0, 0.0, SLIDE).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## Slid out by k (0: in place, 1: off the right edge).
func _place(k: float) -> void:
	_panel.position = Vector2(size.x - _panel.size.x - RIGHT + k * (_panel.size.x + RIGHT + 20.0), TOP)


func _process(delta: float) -> void:
	_now += minf(delta, 0.1)
	_connect_narrator()
	if not _shown:
		return
	if _now >= _until:
		_shown = false
		var tw := create_tween().set_parallel()
		tw.tween_property(_panel, "modulate:a", 0.0, SLIDE)
		tw.tween_method(_place, 0.0, 1.0, SLIDE).set_ease(Tween.EASE_IN)
		tw.chain().tween_callback(func() -> void:
			if not _shown:
				_panel.visible = false)
		return
	if _panel.modulate.a >= 0.99:
		_place(0.0)  # stays put at the right edge when the window or the text changes
