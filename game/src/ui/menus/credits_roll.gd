class_name CreditsRoll
extends Control
## Credits as the "Employee Directory": ID cards for everyone who works here (and the people
## who made it), rolling up the screen. The wheel scrolls, a click or Esc closes it.

signal closed

const SPEED := 70.0
const CARD_W := 640.0
## [name, title, department, note, photo]
const STAFF := [
	["unxsist", "Director of Operations", "Executive Floor",
		"Signs off on everything. Has opinions about imps.", "res://assets/ui/tutorial/mascot_clipboard.png"],
	["Claude", "Contractor", "External Services",
		"Billed by the token. Never takes a coffee break. Wrote most of this. Suspiciously cheerful.", "res://assets/ui/tutorial/advisor.png"],
	["The Boss", "Chief Executive Demon", "Corner Office",
		"Asleep at his desk since the Bronze Age. Do not wake him.", "res://assets/puppets/boss/head.png"],
	["Head Office", "Voice of Management", "Upstairs",
		"Always listening. Always disappointed. Speaks in memos.", "res://assets/ui/tutorial/head_office.png"],
	["Imp", "Unpaid Intern", "Excavation & Logistics",
		"Digs, hauls, claims and reinforces. Paid in experience.", "res://assets/ui/portraits/imp.png"],
	["Hellhound", "Head of Security", "Facilities",
		"Good boy. Bites auditors. Sheds brimstone on the carpet.", "res://assets/ui/portraits/hellhound.png"],
	["Succubus", "HR Business Partner", "Human Resources",
		"Keeps morale \"fine\". Charming. Terrifying. Both.", "res://assets/ui/portraits/succubus.png"],
	["Troll", "Senior Craftsperson", "Workshop",
		"Builds traps and doors. Lifts with his back. Twice.", "res://assets/ui/portraits/troll.png"],
	["Goblin", "Junior Accountant", "Finance & Research",
		"Counts the gold, reads the books, flees at the first sign of trouble.", "res://assets/ui/portraits/goblin.png"],
	["Angel", "External Auditor", "Heavenly Compliance Dept.",
		"Here to check your paperwork. And your soul.", "res://assets/ui/portraits/angel.png"],
	["Paladin", "Compliance Officer", "Heavenly Compliance Dept.",
		"Enforces the rules with a very large sword.", "res://assets/ui/portraits/paladin.png"],
	["Cherub", "Work Experience Placement", "Heavenly Compliance Dept.",
		"Mostly here for the snacks.", "res://assets/ui/portraits/cherub.png"],
]
const TOOLS := [
	["Engine", "Godot Engine 4"],
	["Paper art", "GPT image"],
	["Voices, sound and music", "ElevenLabs"],
	["Furniture and landmarks", "Blender, built by script"],
	["Type", "Fredoka and Lilita One"],
]

var _scroll: Control
var _column: VBoxContainer
var _offset := 0.0
var _boost := 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0.07, 0.02, 0.02, 0.72)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	# The branch manager shows his badge while the directory rolls.
	var mascot := TextureRect.new()
	mascot.texture = UiTheme.texture("res://assets/ui/menu/mascot_badge.png")
	mascot.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	mascot.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	mascot.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	mascot.offset_left = -560
	mascot.offset_top = -720
	mascot.offset_right = -60
	mascot.offset_bottom = -20
	mascot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(mascot)
	_scroll = Control.new()
	_scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_scroll.clip_contents = true
	_scroll.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_scroll)
	_column = VBoxContainer.new()
	_column.add_theme_constant_override("separation", 26)
	_column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_scroll.add_child(_column)

	var ribbon := PanelContainer.new()
	ribbon.theme_type_variation = "Ribbon"
	ribbon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	ribbon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_column.add_child(ribbon)
	var title := Label.new()
	title.theme_type_variation = "TitleLight"
	title.text = "Employee Directory"
	title.add_theme_font_size_override("font_size", 46)
	ribbon.add_child(title)
	_line("Hell, Inc. · Branch Operations · Internal use only", "Caption", 20)
	for s: Array in STAFF:
		_column.add_child(_card(s))
	_line("Suppliers", "TitleLight", 34)
	for t: Array in TOOLS:
		_line("%s: %s" % [t[0], t[1]], "Bold", 22, UiTheme.CREAM)
	_line("No souls were harmed in the making of this game.\nSeveral were mildly inconvenienced.", "TitleLight", 28)
	_line("Click or press Esc to get back to work.", "Caption", 18)
	var end := Control.new()
	end.custom_minimum_size = Vector2(0, 300)
	_column.add_child(end)


func _line(text: String, variation: String, size: int, color := Color(-1, 0, 0)) -> void:
	var l := Label.new()
	l.theme_type_variation = variation
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	if color.r >= 0.0:
		l.add_theme_color_override("font_color", color)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_column.add_child(l)


## An ID card: the photo, the name, the job title, the department and a line about them. Laid
## out on the card art (id_card.png, 900 x 690: red header 170-320, photo box, three form lines).
func _card(s: Array) -> Control:
	var k := CARD_W / 900.0
	var card := TextureRect.new()
	card.texture = UiTheme.texture("res://assets/ui/menu/id_card.png")
	card.custom_minimum_size = Vector2(900, 690) * k
	card.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	card.stretch_mode = TextureRect.STRETCH_SCALE
	card.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.rotation = deg_to_rad(randf_range(-1.5, 1.5))
	card.pivot_offset = card.custom_minimum_size * 0.5
	var photo := TextureRect.new()
	photo.texture = UiTheme.texture(s[4])
	photo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	photo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	photo.position = Vector2(66, 362) * k
	photo.size = Vector2(262, 268) * k
	photo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(photo)
	_text(card, String(s[2]).to_upper(), "Bold", 17, Vector2(565, 222) * k, Vector2(320, 70) * k, UiTheme.CREAM)
	_text(card, s[0], "Title", 32, Vector2(372, 344) * k, Vector2(480, 64) * k)
	_text(card, s[1], "Bold", 21, Vector2(372, 444) * k, Vector2(480, 50) * k, UiTheme.DEEP_RED)
	_text(card, s[3], "Body", 16, Vector2(372, 506) * k, Vector2(480, 130) * k)
	return card


func _text(parent: Control, text: String, variation: String, font_size: int, at: Vector2, sz: Vector2, color := Color(-1, 0, 0)) -> Label:
	var l := Label.new()
	l.theme_type_variation = variation
	l.text = text
	l.add_theme_font_size_override("font_size", font_size)
	if color.r >= 0.0:
		l.add_theme_color_override("font_color", color)
	if variation == "Body":
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size = Vector2(sz.x, 0)
	l.position = at
	l.size = sz
	l.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM if variation != "Body" else VERTICAL_ALIGNMENT_TOP
	l.clip_text = variation != "Body"
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l


func open() -> void:
	visible = true
	_offset = 0.0
	_boost = 0.0
	_place()


func _place() -> void:
	_column.size.x = size.x
	_column.position = Vector2(0, size.y * 0.75 - _offset)


func _process(delta: float) -> void:
	if not visible:
		return
	_offset += (SPEED + _boost) * delta
	_boost = move_toward(_boost, 0.0, delta * 900.0)
	if _offset > _column.size.y + size.y * 0.1:
		_offset = -size.y * 0.25
	_place()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		match (event as InputEventMouseButton).button_index:
			MOUSE_BUTTON_WHEEL_DOWN:
				_boost = 1600.0
			MOUSE_BUTTON_WHEEL_UP:
				_offset = maxf(-size.y * 0.25, _offset - 120.0)
			_:
				closed.emit()


func _unhandled_input(event: InputEvent) -> void:
	if visible and event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_ESCAPE:
		closed.emit()
		get_viewport().set_input_as_handled()
