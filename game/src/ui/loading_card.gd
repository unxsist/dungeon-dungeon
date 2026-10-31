class_name LoadingCard
extends UiRoot
## "Head Office is printing your dungeon": a letterhead card (the Imp at the printing press) over the
## first moments of a match, while the
## view builds what it needs at once and streams in the rest (terrain chunks, puppets). main.gd
## shows it for a frame or two before the session starts, so the wait is not a frozen screen,
## and it fades once the world has filled in (watch()).

const MAX_SEC := 6.0
const FADE_SEC := 0.35

var _world: WorldView
var _t := 0.0
var _fading := false
## Dev (--loading-card): stays up, for screenshots.
var hold := false


## Put a card over `ui` and let it be drawn (two frames) before the caller does the heavy work.
static func show_over(ui: Node, world: WorldView, loading_save: bool, keep := false) -> void:
	var card := make(loading_save)
	card.hold = keep
	ui.add_child(card)
	card.watch(world)
	await card.get_tree().process_frame
	await card.get_tree().process_frame


static func make(loading_save: bool) -> LoadingCard:
	var card := LoadingCard.new()
	card.name = "LoadingCard"
	card._build(loading_save)
	return card


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP  # nothing underneath is clickable yet (UiRoot ignores)
	# A paused screen (the mission briefing) can open while the card is up: keep running so the card can
	# get out of its way (paused, it would never fade and its STOP would swallow the briefing's clicks).
	process_mode = Node.PROCESS_MODE_ALWAYS


func _build(loading_save: bool) -> void:
	var shade := ColorRect.new()
	shade.color = Color(UiTheme.BG, 0.94)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UiTheme.paint("card_raised", Vector4(44, 36, 52, 36)))
	UiTheme.paper(card)
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(card)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 30)
	card.add_child(hb)
	var art := TextureRect.new()
	art.texture = UiTheme.paint_tex("menu_press")
	art.custom_minimum_size = Vector2(300, 300)
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(art)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	hb.add_child(vb)
	var form := Label.new()
	form.theme_type_variation = "Caption"
	form.text = "HELL, INC.  ·  PRINT ROOM"
	form.add_theme_font_size_override("font_size", 14)
	form.add_theme_color_override("font_color", UiTheme.INK_BAD)
	vb.add_child(form)
	var title := Label.new()
	title.theme_type_variation = "Title"
	title.add_theme_font_size_override("font_size", 50)
	title.text = "Retrieving your file..." if loading_save else "Opening your branch..."
	vb.add_child(title)
	var sub := Label.new()
	sub.theme_type_variation = "Body"
	sub.add_theme_font_size_override("font_size", 20)
	sub.add_theme_color_override("font_color", UiTheme.INK_2)
	sub.text = "Head Office is reprinting the dungeon. In triplicate." if loading_save \
		else "Head Office is printing your dungeon. Please hold."
	vb.add_child(sub)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 12)
	vb.add_child(gap)
	var busy := HBoxContainer.new()
	busy.add_theme_constant_override("separation", 12)
	vb.add_child(busy)
	var spin := HellosSpinner.new()
	spin.custom_minimum_size = Vector2(44, 44)
	busy.add_child(spin)
	var please := Label.new()
	please.theme_type_variation = "Heading"
	please.add_theme_font_size_override("font_size", 22)
	please.add_theme_color_override("font_color", UiTheme.INK_3)
	please.text = "Collating..."
	please.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	busy.add_child(please)


## Fade out once this world has its terrain and staff in place.
func watch(world: WorldView) -> void:
	_world = world


func _process(delta: float) -> void:
	_t += delta
	if _fading:
		modulate.a = maxf(0.0, modulate.a - delta / FADE_SEC)
		if modulate.a <= 0.0:
			queue_free()
		return
	var done := _world != null and _world.terrain.grid != null and _world.terrain.pending_fill() == 0 \
		and _world.creatures.pending() == 0
	if (done or _t > MAX_SEC or get_tree().paused) and not hold:
		_fading = true
		mouse_filter = Control.MOUSE_FILTER_IGNORE
