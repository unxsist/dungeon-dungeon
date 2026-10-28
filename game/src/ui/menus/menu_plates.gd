class_name MenuPlates
extends RefCounted
## The menus' painted buttons: the big lacquer plate with a brass
## icon socket, a display-face title and a caption under it (the main menu's entries, Back to work),
## and the small brass-framed plate with an icon (Load, Settings, Quit, the coffee break's other
## buttons). Hover lights the plate up with its ember glow.

const TITLE_COLOR := Color("fbe7c0")


## A big plate (w x h): the socket with its icon, the title, and a caption label named "Caption".
## The title label is named "Title"; a brass chevron ("Go") shows while it is hovered.
static func plate(text: String, icon_name: String, caption: String, w: float, h := 92.0) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(w, h)
	_styles(b, "menu_plate", "menu_plate_on", Vector4(14, 8, 22, 8))
	var hb := HBoxContainer.new()
	hb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hb.offset_left = 30
	hb.offset_right = -34
	hb.add_theme_constant_override("separation", 20)
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(hb)
	hb.add_child(socket(icon_name, h - 18.0))
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", -3)
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(vb)
	var t := Label.new()
	t.name = "Title"
	t.text = text
	t.add_theme_font_override("font", UiTheme.font("title"))
	t.add_theme_font_size_override("font_size", roundi(h * 0.41))
	t.add_theme_color_override("font_color", TITLE_COLOR)
	t.add_theme_color_override("font_shadow_color", Color("1a0406", 0.7))
	t.add_theme_constant_override("shadow_offset_y", 3)
	t.add_theme_constant_override("shadow_offset_x", 0)
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(t)
	var tag := Label.new()
	tag.name = "Caption"
	tag.text = caption
	tag.add_theme_font_override("font", UiTheme.font(600))
	tag.add_theme_font_size_override("font_size", 19)
	tag.add_theme_color_override("font_color", UiTheme.TEXT_2)
	tag.clip_text = true
	tag.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(tag)
	var go := tilted("chevron", Vector2(26, 26), -90.0)
	go.name = "Go"
	go.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	go.modulate.a = 0.0
	hb.add_child(go)
	b.mouse_entered.connect(func() -> void:
		if not b.disabled:
			go.create_tween().tween_property(go, "modulate:a", 1.0, 0.12))
	b.mouse_exited.connect(func() -> void: go.create_tween().tween_property(go, "modulate:a", 0.0, 0.18))
	return b


## A small brass-framed plate with an icon and its text in the display face.
static func small(text: String, icon_name: String, h := 66.0, font_size := 25) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	_styles(b, "menu_small", "menu_small_hover", Vector4(20, 6, 24, 9))
	b.add_theme_font_override("font", UiTheme.font("title"))
	b.add_theme_font_size_override("font_size", font_size)
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(c, TITLE_COLOR)
	b.add_theme_color_override("font_disabled_color", Color(UiTheme.TEXT_3, 0.55))
	b.add_theme_color_override("icon_disabled_color", Color(1, 1, 1, 0.4))
	b.icon = UiTheme.paint_tex(icon_name)
	b.expand_icon = true
	b.add_theme_constant_override("icon_max_width", roundi(h * 0.5))
	b.add_theme_constant_override("h_separation", 12)
	b.custom_minimum_size = Vector2(0, h)
	return b


## The dark brass-rimmed socket with a gold icon in it.
static func socket(icon_name: String, px: float) -> TextureRect:
	var s := TextureRect.new()
	s.texture = UiTheme.paint_tex("menu_socket")
	s.custom_minimum_size = Vector2(px, px)
	s.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	s.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	s.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ic := TextureRect.new()
	ic.name = "Icon"
	ic.texture = UiTheme.paint_tex(icon_name)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var inset := px * 0.19
	ic.offset_left = inset
	ic.offset_top = inset
	ic.offset_right = -inset
	ic.offset_bottom = -inset
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	s.add_child(ic)
	return s


## Light a plate up as if hovered (the main menu's default entry), or put it back.
static func set_lit(b: Button, on: bool) -> void:
	var pad := Vector4(14, 8, 22, 8)
	b.add_theme_stylebox_override("normal", UiTheme.paint("menu_plate_on" if on else "menu_plate", pad))
	var go := b.find_child("Go", true, false) as Control
	if go and on:
		go.create_tween().tween_property(go, "modulate:a", 1.0, 0.15).set_delay(0.2)  # (after a hover's fade-out)
	elif go:
		go.modulate.a = 0.0


## A kit picture turned by deg (a wax seal set at an angle, the chevron pointing right), in a holder
## so a container laying it out keeps the turn (containers reset their children's rotation).
static func tilted(piece: String, px: Vector2, deg: float) -> Control:
	var holder := Control.new()
	holder.custom_minimum_size = px
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var r := TextureRect.new()
	r.texture = UiTheme.paint_tex(piece)
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.size = px
	r.pivot_offset = px * 0.5
	r.rotation = deg_to_rad(deg)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(r)
	holder.resized.connect(func() -> void: r.position = (holder.size - px) * 0.5)
	return holder


## Normal / hover / pressed / disabled from a plate and its lit version.
static func _styles(b: Button, piece: String, lit: String, pad: Vector4) -> void:
	var down := Vector4(pad.x, pad.y + 2, pad.z, maxf(0, pad.w - 2))
	b.add_theme_stylebox_override("normal", UiTheme.paint(piece, pad))
	b.add_theme_stylebox_override("hover", UiTheme.paint(lit, pad))
	var pressed := lit + "_pressed" if lit == "menu_plate_on" else piece + "_pressed"
	b.add_theme_stylebox_override("pressed", UiTheme.paint(pressed, down))
	b.add_theme_stylebox_override("hover_pressed", UiTheme.paint(pressed, down))
	b.add_theme_stylebox_override("disabled", UiTheme.paint(piece + "_disabled", pad))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
