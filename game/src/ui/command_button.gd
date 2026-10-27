class_name CommandButton
extends Button
## Illustrated tool tile for the console's icon grid: icon, name, cost and a hotkey badge.
## A selected (toggled) button gets a glowing red and gold rim; an unaffordable one dims.
## Spells: a dark shutter with the seconds left covers the card while it recharges
## (cooldown), and a padlock marks one still locked (show_lock).

## Tile size in the console grid (two rows fit the console).
const SIZE := Vector2(102, 82)

var icon_rect: TextureRect
var name_label: Label
var cost_label: Label
var cost_icon: TextureRect
var badge: Label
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
var _shutter: Control
var _lock_icon: TextureRect


func _init(title: String, tex: Texture2D, hotkey: String = "", cost_icon_name: String = "gold") -> void:
	toggle_mode = true
	focus_mode = Control.FOCUS_NONE
	custom_minimum_size = SIZE
	mouse_filter = Control.MOUSE_FILTER_STOP

	var vb := VBoxContainer.new()
	vb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vb.offset_top = 4
	vb.offset_bottom = -8
	vb.add_theme_constant_override("separation", 0)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(vb)
	icon_rect = TextureRect.new()
	icon_rect.texture = tex
	icon_rect.custom_minimum_size = Vector2(0, 38)
	icon_rect.size_flags_vertical = Control.SIZE_EXPAND_FILL
	icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(icon_rect)
	name_label = Label.new()
	name_label.text = title
	name_label.theme_type_variation = "Bold"
	name_label.add_theme_font_size_override("font_size", 14)
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.clip_text = true
	name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_label.set_meta("fit_width", 94.0)  # Settings > Text size grows it only while it fits
	vb.add_child(name_label)
	var cost_row := HBoxContainer.new()
	cost_row.alignment = BoxContainer.ALIGNMENT_CENTER
	cost_row.add_theme_constant_override("separation", 3)
	cost_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(cost_row)
	cost_icon = TextureRect.new()
	cost_icon.texture = UiTheme.icon(cost_icon_name)
	cost_icon.custom_minimum_size = Vector2(17, 17)
	cost_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	cost_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	cost_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cost_row.add_child(cost_icon)
	cost_label = Label.new()
	cost_label.theme_type_variation = "Small"
	cost_label.add_theme_font_size_override("font_size", 13)
	cost_label.add_theme_font_override("font", UiTheme.font(600))
	cost_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cost_label.set_meta("fit_width", 72.0)
	cost_row.add_child(cost_label)

	badge = Label.new()
	badge.add_theme_font_override("font", UiTheme.font("title"))
	badge.add_theme_font_size_override("font_size", 14)
	badge.add_theme_color_override("font_color", UiTheme.CREAM)
	badge.position = Vector2(6, 4)
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.draw.connect(_draw_shift)
	add_child(badge)
	set_hotkey(hotkey)
	_shutter = Control.new()
	_shutter.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_shutter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shutter.draw.connect(_draw_shutter)
	add_child(_shutter)
	# Paper pop on hover.
	mouse_entered.connect(func() -> void: _pop(1.15, -0.06))
	mouse_exited.connect(func() -> void: _pop(1.0, 0.0))


## The hotkey badge: "3", or "Shift+2" drawn as a little shift arrow and the 2 (the fonts have
## no arrow glyphs).
func set_hotkey(hotkey: String) -> void:
	var shift := hotkey.begins_with("Shift+")
	badge.text = hotkey.trim_prefix("Shift+")
	badge.visible = hotkey != ""
	badge.set_meta("shift", shift)
	badge.add_theme_stylebox_override("normal", UiTheme.flat(UiTheme.INK, UiTheme.CREAM, 2, 8, Vector4(21 if shift else 7, 0, 7, 1)))
	badge.reset_size()
	badge.queue_redraw()


func _draw_shift() -> void:
	if not badge.get_meta("shift", false):
		return
	var c := Vector2(12, badge.size.y * 0.5 + 0.5)
	var pts := PackedVector2Array([c + Vector2(0, -7), c + Vector2(6.5, 0), c + Vector2(3, 0), c + Vector2(3, 6),
		c + Vector2(-3, 6), c + Vector2(-3, 0), c + Vector2(-6.5, 0)])
	badge.draw_colored_polygon(pts, UiTheme.CREAM)


func _pop(k: float, tilt: float) -> void:
	icon_rect.pivot_offset = icon_rect.size * Vector2(0.5, 0.8)
	var tw := icon_rect.create_tween().set_parallel().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(icon_rect, "scale", Vector2(k, k), 0.16)
	tw.tween_property(icon_rect, "rotation", tilt, 0.16)


func set_cost(text: String, ok: bool = true) -> void:
	if cost_label.text != text:
		cost_label.text = text
		GameSettings.refit_text(cost_label)
	affordable = ok


func show_lock(on: bool) -> void:
	if on and not _lock_icon:
		_lock_icon = TextureRect.new()
		_lock_icon.texture = UiTheme.icon("spell_locked")
		_lock_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_lock_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		_lock_icon.size = Vector2(28, 28)
		_lock_icon.position = Vector2(SIZE.x - 32, 3)
		_lock_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_lock_icon)
	if _lock_icon:
		_lock_icon.visible = on


func _draw_shutter() -> void:
	if cooldown <= 0.0:
		return
	var r := Rect2(Vector2(5, 4), Vector2(size.x - 10, (size.y - 12) * cooldown))
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.16, 0.05, 0.1, 0.62)
	sb.set_corner_radius_all(12)
	_shutter.draw_style_box(sb, r)
	_shutter.draw_line(Vector2(10, r.end.y), Vector2(size.x - 10, r.end.y), Color(UiTheme.GOLD, 0.9), 3.0)
	if cooldown_text != "":
		var font := UiTheme.font("title")
		var fs := 28
		var w := font.get_string_size(cooldown_text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var at := Vector2((size.x - w) * 0.5, size.y * 0.55)
		_shutter.draw_string_outline(font, at, cooldown_text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 8, UiTheme.INK)
		_shutter.draw_string(font, at, cooldown_text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UiTheme.CREAM)


func _restyle() -> void:
	var dim := locked or not affordable
	icon_rect.modulate = Color(0.55, 0.5, 0.5, 0.9) if locked else Color.WHITE
	cost_label.add_theme_color_override("font_color", UiTheme.BAD if not affordable and not locked else UiTheme.INK.lightened(0.2))
	name_label.modulate = Color(1, 1, 1, 0.6) if dim and locked else Color.WHITE


func _draw() -> void:
	if button_pressed:
		# Selected tool: a red rim with a soft gold glow around the card.
		var r := Rect2(Vector2(1, 0), size - Vector2(2, 5))
		var glow := StyleBoxFlat.new()
		glow.bg_color = Color(0, 0, 0, 0)
		glow.border_color = UiTheme.RED
		glow.set_border_width_all(4)
		glow.set_corner_radius_all(16)
		glow.shadow_color = Color(UiTheme.GOLD, 0.75)
		glow.shadow_size = 8
		draw_style_box(glow, r)


func _toggled(_on: bool) -> void:
	queue_redraw()
