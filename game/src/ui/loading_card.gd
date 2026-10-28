class_name LoadingCard
extends UiRoot
## "Head Office is printing your dungeon": a card over the first moments of a match, while the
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


func _build(loading_save: bool) -> void:
	var shade := PanelContainer.new()
	shade.theme_type_variation = "PanelDark"
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UiTheme.paper_panel(28))
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(card)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	card.add_child(vb)
	var title := Label.new()
	title.theme_type_variation = "Title"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.text = "Retrieving your file..." if loading_save else "Opening your branch..."
	vb.add_child(title)
	var sub := Label.new()
	sub.theme_type_variation = "Small"
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.text = "Head Office is reprinting the dungeon. In triplicate." if loading_save \
		else "Head Office is printing your dungeon. Please hold."
	vb.add_child(sub)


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
	if (done or _t > MAX_SEC) and not hold:
		_fading = true
		mouse_filter = Control.MOUSE_FILTER_IGNORE
