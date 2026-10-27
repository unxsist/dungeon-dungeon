class_name UiTheme
extends RefCounted
## The game's look, built in code: cream paper panels with a dark ink outline, oxblood
## leather, red and gold accents, Fredoka for text and Lilita One for titles and numbers.
## Every UI root sets `theme = UiTheme.get_theme()`; widgets pick variations by name
## (theme_type_variation = "PanelDark", "Ribbon", "Chip", "Title", "Value", ...).
##
## Art lives in res://assets/ui/: icons/<name>.png (256 px stickers), frames/*.png
## (9-patch sources at 2x), portraits/<creature>.png. See art/tools/ui_assets.py.

const INK := Color("2a1414")
const PAPER := Color("f6ebd3")
const PAPER_DARK := Color("e6d3ad")
const TAN := Color("c9a777")
const CREAM := Color("fff3dc")
const RED := Color("d8342a")
const DEEP_RED := Color("8e1c1c")
const OXBLOOD := Color("4a1514")
const GOLD := Color("f2b320")
const GOOD := Color("3f9a3a")
const BAD := Color("c62a1f")
const SOUL := Color("62c8ea")
const MUTED := Color("7a5a4a")

const FONT_BODY := "res://assets/fonts/Fredoka.ttf"
const FONT_TITLE := "res://assets/fonts/LilitaOne-Regular.ttf"

static var _theme: Theme
static var _fonts: Dictionary = {}
static var _textures: Dictionary = {}


static func get_theme() -> Theme:
	if not _theme:
		_theme = _build()
	return _theme


## Fredoka at a weight (300-700), or "title" for Lilita One.
static func font(weight: Variant = 500) -> Font:
	var key := str(weight)
	if _fonts.has(key):
		return _fonts[key]
	var f: Font
	if weight is String and weight == "title":
		f = load(FONT_TITLE)
	else:
		var v := FontVariation.new()
		v.base_font = load(FONT_BODY)
		v.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): int(weight)}
		f = v
	_fonts[key] = f
	return f


## A UI sticker icon by name (res://assets/ui/icons/<name>.png), or null.
static func icon(icon_name: String) -> Texture2D:
	return _tex("res://assets/ui/icons/%s.png" % icon_name)


## Round badge portrait for a creature kind.
static func portrait(kind: int) -> Texture2D:
	var key: String = Defs.Creature.keys()[kind].to_lower()
	return _tex("res://assets/ui/portraits/%s.png" % key)


static func texture(path: String) -> Texture2D:
	return _tex(path)


static func _tex(path: String) -> Texture2D:
	if _textures.has(path):
		return _textures[path]
	var t: Texture2D = load(path) if ResourceLoader.exists(path) else null
	_textures[path] = t
	return t


## A 9-patch frame from res://assets/ui/frames. The sources are drawn at 2x, so the texture
## reports half its pixel size and margins are in UI units: crisp at 1x and 2x.
static func frame(frame_name: String, margins: Vector4, content: Vector4, tint := Color.WHITE) -> StyleBoxTexture:
	var sb := StyleBoxTexture.new()
	var key := "frame:" + frame_name
	if not _textures.has(key):
		var img: Image = (load("res://assets/ui/frames/%s.png" % frame_name) as Texture2D).get_image()
		var it := ImageTexture.create_from_image(img)
		it.set_size_override(img.get_size() / 2)
		_textures[key] = it
	sb.texture = _textures[key]
	sb.texture_margin_left = margins.x
	sb.texture_margin_top = margins.y
	sb.texture_margin_right = margins.z
	sb.texture_margin_bottom = margins.w
	sb.content_margin_left = content.x
	sb.content_margin_top = content.y
	sb.content_margin_right = content.z
	sb.content_margin_bottom = content.w
	sb.modulate_color = tint
	return sb


static func paper_panel(pad := 18.0) -> StyleBoxTexture:
	return frame("panel", Vector4(30, 30, 30, 30), Vector4(pad, pad, pad, pad))


static func dark_panel(pad := 16.0) -> StyleBoxTexture:
	return frame("panel_dark", Vector4(30, 30, 30, 30), Vector4(pad, pad, pad, pad))


## The HUD's bottom console: oxblood leather with brass corner caps (frames/console.png).
static func console_panel() -> StyleBoxTexture:
	return frame("console", Vector4(26, 26, 26, 26), Vector4(16, 14, 16, 12))


## The HUD's slim top bar (frames/topbar.png).
static func topbar_panel() -> StyleBoxTexture:
	return frame("topbar", Vector4(30, 20, 30, 20), Vector4(22, 4, 16, 4))


## A brass-rimmed well sunk into the leather (the site plan's frame; frames/slot.png).
static func well_panel(pad := 16.0) -> StyleBoxTexture:
	return frame("slot", Vector4(36, 36, 36, 36), Vector4(pad, pad, pad, pad))


## A small brass name plate (frames/plate.png).
static func plate_panel() -> StyleBoxTexture:
	return frame("plate", Vector4(22, 10, 22, 10), Vector4(26, 1, 26, 3))


static func flat(bg: Color, border: Color = INK, width := 3, radius := 10, pad := Vector4(10, 6, 10, 6)) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(width)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = pad.x
	sb.content_margin_top = pad.y
	sb.content_margin_right = pad.z
	sb.content_margin_bottom = pad.w
	sb.anti_aliasing_size = 0.8
	return sb


## Format 12345 as "12,345".
static func num(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if n < 0 else "") + s + out


## Rasterize a small SVG (checkbox marks, slider knob) at 2x with a half-size override.
static func svg_icon(svg: String) -> Texture2D:
	if _textures.has(svg):
		return _textures[svg]
	var img := Image.new()
	img.load_svg_from_string(svg, 2.0)
	var it := ImageTexture.create_from_image(img)
	it.set_size_override(img.get_size() / 2)
	_textures[svg] = it
	return it


static func _build() -> Theme:
	var t := Theme.new()
	t.default_font = font(500)
	t.default_font_size = 20

	# Labels
	t.set_color("font_color", "Label", INK)
	t.set_color("font_outline_color", "Label", INK)
	_variation(t, "Title", "Label")
	t.set_font("font", "Title", font("title"))
	t.set_font_size("font_size", "Title", 30)
	t.set_color("font_color", "Title", INK)
	_variation(t, "TitleLight", "Label")
	t.set_font("font", "TitleLight", font("title"))
	t.set_font_size("font_size", "TitleLight", 30)
	t.set_color("font_color", "TitleLight", CREAM)
	t.set_color("font_outline_color", "TitleLight", INK)
	t.set_constant("outline_size", "TitleLight", 8)
	_variation(t, "Value", "Label")
	t.set_font("font", "Value", font("title"))
	t.set_font_size("font_size", "Value", 28)
	t.set_color("font_color", "Value", CREAM)
	t.set_color("font_outline_color", "Value", INK)
	t.set_constant("outline_size", "Value", 6)
	_variation(t, "Caption", "Label")
	t.set_font("font", "Caption", font(600))
	t.set_font_size("font_size", "Caption", 13)
	t.set_color("font_color", "Caption", GOLD.lerp(CREAM, 0.35))
	_variation(t, "Small", "Label")
	t.set_font("font", "Small", font(500))
	t.set_font_size("font_size", "Small", 16)
	t.set_color("font_color", "Small", INK.lightened(0.25))
	_variation(t, "Body", "Label")
	t.set_font("font", "Body", font(500))
	t.set_font_size("font_size", "Body", 18)
	t.set_color("font_color", "Body", INK)
	_variation(t, "Bold", "Label")
	t.set_font("font", "Bold", font(650))
	t.set_font_size("font_size", "Bold", 19)
	t.set_color("font_color", "Bold", INK)

	# Panels
	t.set_stylebox("panel", "PanelContainer", paper_panel())
	t.set_stylebox("panel", "Panel", paper_panel())
	_variation(t, "PanelDark", "PanelContainer")
	t.set_stylebox("panel", "PanelDark", dark_panel())
	_variation(t, "Ribbon", "PanelContainer")
	t.set_stylebox("panel", "Ribbon", frame("ribbon", Vector4(70, 20, 70, 26), Vector4(78, 8, 78, 14)))
	_variation(t, "Chip", "PanelContainer")
	t.set_stylebox("panel", "Chip", flat(PAPER_DARK, INK.lerp(TAN, 0.5), 2, 10, Vector4(10, 4, 10, 4)))
	_variation(t, "Well", "PanelContainer")
	var well := flat(Color(0.16, 0.05, 0.05, 0.55), Color(0, 0, 0, 0), 0, 12, Vector4(10, 8, 10, 8))
	t.set_stylebox("panel", "Well", well)
	_variation(t, "Tooltip", "PanelContainer")
	t.set_stylebox("panel", "Tooltip", frame("panel", Vector4(30, 30, 30, 30), Vector4(18, 14, 18, 16)))

	# Buttons: chunky cardboard with a lip; pressed sinks into it.
	var normal := frame("button", Vector4(24, 20, 24, 26), Vector4(18, 10, 18, 16))
	var hover := frame("button", Vector4(24, 20, 24, 26), Vector4(18, 10, 18, 16), Color(1.0, 0.94, 0.84))
	var pressed := frame("button", Vector4(24, 20, 24, 26), Vector4(18, 13, 18, 13), Color(1.0, 0.8, 0.55))
	var disabled := frame("button", Vector4(24, 20, 24, 26), Vector4(18, 10, 18, 16), Color(0.75, 0.7, 0.66, 0.85))
	t.set_stylebox("normal", "Button", normal)
	t.set_stylebox("hover", "Button", hover)
	t.set_stylebox("pressed", "Button", pressed)
	t.set_stylebox("hover_pressed", "Button", pressed)
	t.set_stylebox("disabled", "Button", disabled)
	t.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	t.set_font("font", "Button", font(600))
	t.set_font_size("font_size", "Button", 20)
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		t.set_color(c, "Button", INK)
	t.set_color("font_disabled_color", "Button", INK.lerp(PAPER, 0.5))
	t.set_color("icon_normal_color", "Button", Color.WHITE)
	t.set_constant("h_separation", "Button", 10)
	_variation(t, "BigButton", "Button")
	t.set_font("font", "BigButton", font("title"))
	t.set_font_size("font_size", "BigButton", 30)
	# Flat buttons for list rows and close crosses.
	_variation(t, "RowButton", "Button")
	var row_hover := flat(Color(1, 0.96, 0.86, 0.9), GOLD, 2, 10, Vector4(6, 4, 6, 4))
	var row_on := flat(Color(1, 0.88, 0.62), RED, 3, 10, Vector4(6, 4, 6, 4))
	t.set_stylebox("normal", "RowButton", flat(Color(1, 1, 1, 0), Color(0, 0, 0, 0), 0, 10, Vector4(6, 4, 6, 4)))
	t.set_stylebox("hover", "RowButton", row_hover)
	t.set_stylebox("pressed", "RowButton", row_on)
	t.set_stylebox("hover_pressed", "RowButton", row_on)
	# Tabs: cream when active (they merge into the panel below), oxblood when not.
	_variation(t, "TabButton", "Button")
	var tab_on := flat(PAPER, INK, 3, 12, Vector4(16, 6, 18, 8))
	tab_on.corner_radius_bottom_left = 0
	tab_on.corner_radius_bottom_right = 0
	tab_on.border_width_bottom = 0
	tab_on.expand_margin_bottom = 6
	var tab_off := tab_on.duplicate() as StyleBoxFlat
	tab_off.bg_color = OXBLOOD
	tab_off.border_color = INK
	tab_off.expand_margin_bottom = 0
	tab_off.content_margin_top = 4
	var tab_hover := tab_off.duplicate() as StyleBoxFlat
	tab_hover.bg_color = DEEP_RED
	t.set_stylebox("normal", "TabButton", tab_off)
	t.set_stylebox("hover", "TabButton", tab_hover)
	t.set_stylebox("pressed", "TabButton", tab_on)
	t.set_stylebox("hover_pressed", "TabButton", tab_on)
	t.set_font("font", "TabButton", font("title"))
	t.set_font_size("font_size", "TabButton", 22)
	t.set_color("font_color", "TabButton", PAPER_DARK)
	t.set_color("font_hover_color", "TabButton", CREAM)
	t.set_color("font_pressed_color", "TabButton", INK)
	t.set_color("font_hover_pressed_color", "TabButton", INK)

	# Console tab plates: a leather folder tab joining the console when active, a darker one
	# behind it when not (frames/tab_off.png).
	_variation(t, "ConsoleTab", "Button")
	var ctab_on := frame("tab_off", Vector4(34, 14, 34, 2), Vector4(20, 4, 20, 2))
	ctab_on.expand_margin_bottom = 4
	var ctab_off := frame("tab_off", Vector4(34, 14, 34, 2), Vector4(20, 6, 20, 0), Color(0.55, 0.45, 0.42))
	var ctab_hover := frame("tab_off", Vector4(34, 14, 34, 2), Vector4(20, 6, 20, 0), Color(0.8, 0.68, 0.62))
	t.set_stylebox("normal", "ConsoleTab", ctab_off)
	t.set_stylebox("hover", "ConsoleTab", ctab_hover)
	t.set_stylebox("pressed", "ConsoleTab", ctab_on)
	t.set_stylebox("hover_pressed", "ConsoleTab", ctab_on)
	t.set_font("font", "ConsoleTab", font("title"))
	t.set_color("font_color", "ConsoleTab", Color(PAPER_DARK, 0.75))
	t.set_color("font_hover_color", "ConsoleTab", CREAM)
	t.set_color("font_pressed_color", "ConsoleTab", Color("ffd36a"))
	t.set_color("font_hover_pressed_color", "ConsoleTab", Color("ffd36a"))
	t.set_color("font_outline_color", "ConsoleTab", INK)
	t.set_constant("outline_size", "ConsoleTab", 4)

	# Bars
	var bar_bg := flat(Color("3a1d18"), INK, 2, 7, Vector4(0, 0, 0, 0))
	var bar_fill := flat(GOOD, INK, 2, 7, Vector4(0, 0, 0, 0))
	t.set_stylebox("background", "ProgressBar", bar_bg)
	t.set_stylebox("fill", "ProgressBar", bar_fill)
	t.set_font_size("font_size", "ProgressBar", 12)

	# Inputs
	var edit := flat(Color("fffaf0"), INK, 3, 10, Vector4(12, 8, 12, 8))
	var edit_focus := edit.duplicate() as StyleBoxFlat
	edit_focus.border_color = RED
	t.set_stylebox("normal", "LineEdit", edit)
	t.set_stylebox("focus", "LineEdit", edit_focus)
	t.set_color("font_color", "LineEdit", INK)
	t.set_color("caret_color", "LineEdit", RED)
	t.set_color("selection_color", "LineEdit", Color(GOLD, 0.5))
	t.set_font_size("font_size", "LineEdit", 22)

	var box_off := svg_icon(_SVG_BOX.replace("CHECK", ""))
	var box_on := svg_icon(_SVG_BOX.replace("CHECK", _SVG_TICK))
	for type_name in ["CheckBox", "CheckButton"]:
		t.set_icon("checked", type_name, box_on)
		t.set_icon("unchecked", type_name, box_off)
		t.set_icon("checked_disabled", type_name, box_on)
		t.set_icon("unchecked_disabled", type_name, box_off)
		var empty := StyleBoxEmpty.new()
		empty.content_margin_left = 4
		empty.content_margin_right = 4
		for s in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
			t.set_stylebox(s, type_name, empty)
		for c in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
			t.set_color(c, type_name, INK)
		t.set_font_size("font_size", type_name, 20)
	t.set_icon("on", "CheckButton", box_on)
	t.set_icon("off", "CheckButton", box_off)

	var groove := flat(Color("3a1d18"), INK, 2, 6, Vector4(0, 5, 0, 5))
	var groove_fill := flat(RED, INK, 2, 6, Vector4(0, 5, 0, 5))
	t.set_stylebox("slider", "HSlider", groove)
	t.set_stylebox("grabber_area", "HSlider", groove_fill)
	t.set_stylebox("grabber_area_highlight", "HSlider", groove_fill)
	var knob := svg_icon(_SVG_KNOB)
	t.set_icon("grabber", "HSlider", knob)
	t.set_icon("grabber_highlight", "HSlider", knob)

	var scroll := flat(Color(0, 0, 0, 0.12), Color(0, 0, 0, 0), 0, 6, Vector4(4, 4, 4, 4))
	var grab := flat(TAN, INK, 2, 6, Vector4(4, 4, 4, 4))
	var grab_hi := flat(GOLD, INK, 2, 6, Vector4(4, 4, 4, 4))
	t.set_stylebox("scroll", "VScrollBar", scroll)
	t.set_stylebox("grabber", "VScrollBar", grab)
	t.set_stylebox("grabber_highlight", "VScrollBar", grab_hi)
	t.set_stylebox("grabber_pressed", "VScrollBar", grab_hi)

	t.set_stylebox("panel", "TooltipPanel", frame("panel", Vector4(30, 30, 30, 30), Vector4(14, 10, 14, 12)))
	t.set_color("font_color", "TooltipLabel", INK)
	return t


static func _variation(t: Theme, variation: String, base: String) -> void:
	t.set_type_variation(variation, base)


const _SVG_BOX := """<svg xmlns="http://www.w3.org/2000/svg" width="34" height="34" viewBox="0 0 34 34">
<rect x="3" y="4" width="26" height="26" rx="7" fill="#c9a777"/>
<rect x="3" y="2" width="26" height="26" rx="7" fill="#fffaf0" stroke="#2a1414" stroke-width="3"/>
CHECK</svg>"""
const _SVG_TICK := """<path d="M8.5 15.5 L14 21 L25 7.5" fill="none" stroke="#d8342a" stroke-width="5" stroke-linecap="round" stroke-linejoin="round"/>"""
const _SVG_KNOB := """<svg xmlns="http://www.w3.org/2000/svg" width="30" height="30" viewBox="0 0 30 30">
<circle cx="15" cy="16.5" r="11.5" fill="#a86d10"/>
<circle cx="15" cy="14.5" r="11.5" fill="#f2b320" stroke="#2a1414" stroke-width="3"/>
<circle cx="15" cy="14.5" r="6" fill="none" stroke="#c98a12" stroke-width="2"/>
<circle cx="11" cy="10" r="2.5" fill="#fff3c0"/></svg>"""
