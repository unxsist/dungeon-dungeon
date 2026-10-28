class_name CommandButton
extends Button
## A tool tile in the console's tray: a paper card (its own paper surface) with the illustrated
## icon large on top (about half the tile), the name and the cost (a coin and the number in the
## display face) under it, and a key-cap badge for its hotkey. (A wide layout, icon on the
## left, is still there for set_wide().) A toggled tile wears the gold frame with its ember glow; an
## unaffordable one shows its cost in red. Spells: a lacquer roller blind with the seconds left
## comes down over the tile while it recharges (cooldown), and a brass padlock marks one still
## locked (show_lock).

## The compact card's size (the tray never makes cards smaller).
const SIZE := Vector2(116, 108)
## The name's size; a long name on a narrow tile shrinks down to NAME_MIN_PX to fit.
const NAME_PX := 17
const NAME_MIN_PX := 13
## Cards at least this wide use the wide layout (the tray keeps tiles narrower: icon on top).
const WIDE_MIN := 9999.0

var icon_rect: TextureRect
var name_label: Label
var cost_label: Label
var cost_icon: TextureRect
## The key cap ("3", "⇧2") in the card's corner.
var badge: PanelContainer
var affordable := true:
	set(v):
		if v != affordable:
			affordable = v
			_restyle()
var locked := false:
	set(v):
		locked = v
		_restyle()
## Remaining cooldown as a fraction of the full time (0 = ready) and its label.
var cooldown := 0.0:
	set(v):
		if absf(v - cooldown) > 0.001:
			cooldown = v
			_shutter.queue_redraw()
var cooldown_text := ""
var wide := false
## The ember glow around a selected tile (drawn behind it).
var _glow: Control
var _glow_t := 0.0
var _glow_on := false
var _shutter: Control
var _lock_icon: TextureRect
var _badge_label: Label
var _cost_row: HBoxContainer
var _text: VBoxContainer
var _box: BoxContainer


func _init(title: String, tex: Texture2D, hotkey: String = "", cost_icon_name: String = "gold") -> void:
	toggle_mode = true
	focus_mode = Control.FOCUS_NONE
	custom_minimum_size = SIZE
	mouse_filter = Control.MOUSE_FILTER_STOP
	theme_type_variation = "ToolCard"
	UiTheme.paper(self)

	icon_rect = TextureRect.new()
	icon_rect.texture = tex
	icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_label = Label.new()
	name_label.text = title
	name_label.theme_type_variation = "Bold"
	name_label.add_theme_font_override("font", UiTheme.font(800))
	name_label.add_theme_font_size_override("font_size", 17)
	name_label.add_theme_constant_override("line_spacing", -2)
	name_label.clip_text = true
	name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_label.set_meta("fit_width", 104.0)  # Settings > Text size grows it only while it fits
	_cost_row = HBoxContainer.new()
	_cost_row.add_theme_constant_override("separation", 4)
	_cost_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cost_icon = TextureRect.new()
	cost_icon.texture = cost_tex(cost_icon_name)
	cost_icon.custom_minimum_size = Vector2(20, 20)
	cost_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	cost_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	cost_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	cost_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cost_row.add_child(cost_icon)
	cost_label = Label.new()
	cost_label.theme_type_variation = "Value"
	cost_label.add_theme_font_size_override("font_size", 19)
	cost_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cost_label.set_meta("fit_width", 72.0)
	_cost_row.add_child(cost_label)
	_text = VBoxContainer.new()
	_text.add_theme_constant_override("separation", -6)
	_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_text.add_child(name_label)
	_text.add_child(_cost_row)
	_layout(false)

	badge = PanelContainer.new()
	badge.theme_type_variation = "Kbd"
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_badge_label = Label.new()
	_badge_label.theme_type_variation = "KbdText"
	_badge_label.add_theme_font_size_override("font_size", 14)
	_badge_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.add_child(_badge_label)
	add_child(badge)
	set_hotkey(hotkey)
	_glow = Control.new()
	_glow.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_glow.show_behind_parent = true
	_glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_glow.draw.connect(_draw_glow)
	add_child(_glow)
	_shutter = Control.new()
	_shutter.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_shutter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shutter.draw.connect(_draw_shutter)
	add_child(_shutter)
	mouse_entered.connect(func() -> void: _pop(1.1))
	mouse_exited.connect(func() -> void: _pop(1.0))
	resized.connect(_place_corners)


## Wide cards put the icon left of the name and cost; compact ones stack them.
func set_wide(on: bool) -> void:
	if on != wide:
		_layout(on)


func _layout(on: bool) -> void:
	wide = on
	if _box:
		for ch in [icon_rect, _text]:
			_box.remove_child(ch)
		_box.queue_free()
	_box = HBoxContainer.new() if on else VBoxContainer.new()
	_box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box.add_theme_constant_override("separation", 8 if on else 1)
	if on:
		_box.offset_left = 10
		_box.offset_right = -6
		_box.offset_top = 6
		_box.offset_bottom = -6
		icon_rect.custom_minimum_size = Vector2(36, 36)
		icon_rect.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_text.alignment = BoxContainer.ALIGNMENT_CENTER
		_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		name_label.add_theme_font_size_override("font_size", 14)
		_cost_row.alignment = BoxContainer.ALIGNMENT_BEGIN
	else:
		_box.offset_left = 6
		_box.offset_right = -6
		_box.offset_top = 9
		_box.offset_bottom = -7
		icon_rect.custom_minimum_size = Vector2(0, 50)
		icon_rect.size_flags_vertical = Control.SIZE_EXPAND_FILL
		_text.alignment = BoxContainer.ALIGNMENT_END
		_text.size_flags_horizontal = Control.SIZE_FILL
		name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name_label.add_theme_font_size_override("font_size", 17)
		_cost_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_box.add_child(icon_rect)
	_box.add_child(_text)
	add_child(_box)
	move_child(_box, 0)
	_place_corners()


## The hotkey badge: "3", or "Shift+2" as "⇧2".
func set_hotkey(hotkey: String) -> void:
	_badge_label.text = hotkey.replace("Shift+", "⇧")
	badge.visible = hotkey != ""
	badge.reset_size()
	_place_corners()


## The key cap sits in the bottom-right corner of wide cards (clear of the name), the top-left of
## compact ones; the padlock in the top-right corner.
func _place_corners() -> void:
	if not badge:
		return
	_fit_name()
	var bs := badge.get_combined_minimum_size()
	badge.size = bs
	badge.position = Vector2(size.x - bs.x - 6, size.y - bs.y - 6) if wide else Vector2(6, 6)
	if _lock_icon:
		_lock_icon.position = Vector2(size.x - 32, 6)


## The name at NAME_PX (times Settings > Text size), smaller while it doesn't fit the tile.
func _fit_name() -> void:
	var f := name_label.get_theme_font("font")
	if not f or size.x <= 0.0:
		return
	var px := roundi(NAME_PX * GameSettings.text_scale)
	var avail := size.x - (60.0 if wide else 12.0)
	while px > NAME_MIN_PX and f.get_string_size(name_label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > avail:
		px -= 1
	name_label.add_theme_font_size_override("font_size", px)


func _pop(k: float) -> void:
	icon_rect.pivot_offset = icon_rect.size * Vector2(0.5, 0.5)
	icon_rect.create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT).tween_property(icon_rect, "scale", Vector2(k, k), 0.14)


## The price's icon: the single coin for gold (the painted kit's), else the resource's KPI icon.
static func cost_tex(icon_name: String) -> Texture2D:
	if icon_name == "gold" and UiTheme.paint_tex("hud_coin"):
		return UiTheme.paint_tex("hud_coin")
	return UiTheme.kpi_icon(icon_name)


func set_cost(text: String, ok: bool = true) -> void:
	if cost_label.text != text:
		cost_label.text = text
		GameSettings.refit_text(cost_label)
	affordable = ok


func show_lock(on: bool) -> void:
	if on and not _lock_icon:
		_lock_icon = TextureRect.new()
		_lock_icon.texture = UiTheme.paint_tex("padlock") if UiTheme.paint_tex("padlock") else UiTheme.icon("spell_locked")
		_lock_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_lock_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		_lock_icon.size = Vector2(26, 26)
		_lock_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_lock_icon)
		_place_corners()
	if _lock_icon:
		_lock_icon.visible = on


## The roller blind: lacquer slats from the top down to the brass bar, as far as the cooldown.
func _draw_shutter() -> void:
	if cooldown <= 0.0:
		return
	var r := Rect2(Vector2(3, 3), Vector2(size.x - 6, maxf(10.0, (size.y - 6) * cooldown)))
	var tex := UiTheme.paint_tex("shutter")
	if tex:
		var sb := UiTheme.paint("shutter", Vector4.ZERO, Color(1, 1, 1, 0.94))
		_shutter.draw_style_box(sb, r)
	else:
		_shutter.draw_rect(r, Color(UiTheme.BG, 0.8))
	if cooldown_text != "":
		var font := UiTheme.font("title")
		var fs := 26
		var w := font.get_string_size(cooldown_text + "s", HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var at := Vector2((size.x - w) * 0.5, size.y * 0.5 + fs * 0.35)
		_shutter.draw_string_outline(font, at, cooldown_text + "s", HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 6, Color("2a1210"))
		_shutter.draw_string(font, at, cooldown_text + "s", HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UiTheme.TEXT)


func _restyle() -> void:
	icon_rect.modulate = Color(0.6, 0.55, 0.55, 0.7) if locked else Color.WHITE
	cost_label.add_theme_color_override("font_color", UiTheme.INK_BAD if not affordable and not locked else UiTheme.INK)
	name_label.modulate = Color(1, 1, 1, 0.55) if locked else Color.WHITE


func _toggled(_on: bool) -> void:
	queue_redraw()
	_glow.queue_redraw()


## Selected: the glow frame laid around the tile, breathing.
func _draw_glow() -> void:
	if not button_pressed:
		return
	var k := 0.75 + 0.25 * sin(_glow_t * 3.0)
	var sb := UiTheme.paint("tile_glow", Vector4.ZERO, Color(1.25, 0.85, 0.5, k))
	_glow.draw_style_box(sb, Rect2(Vector2.ZERO, size).grow(5.0))


func _process(delta: float) -> void:
	# (set_pressed_no_signal doesn't call _toggled: follow the state here.)
	if button_pressed or _glow_on:
		_glow_on = button_pressed
		_glow_t += delta
		_glow.queue_redraw()
