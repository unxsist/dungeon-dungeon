class_name UiTheme
extends RefCounted
## The game's look: HellOS, Hell, Inc.'s own corporate software. A near-black workspace of flat
## cards with rounded corners and soft shadows, lava-red accents, warm off-white text and one
## accent per state (GOOD / WARN / BAD), with Inter for text and Bricolage Grotesque for titles and
## big numbers. A few retro gags (DialogRetro: the "Hell 95" error box) live here too.
##
## Every UI root sets `theme = UiTheme.get_theme()`; widgets pick variations by name
## (theme_type_variation = "Card", "Pill", "Title", "Value", ...). The variations:
##   panels   Card (= PanelContainer), CardRaised (popovers, dialogs), PanelDark (glass over the
##            world), Well (a sunken area), Kpi (a header stat), Chip, Pill / PillGood / PillWarn /
##            PillBad / PillAccent / PillInfo, Toast, Avatar (round; UiTheme.avatar() builds one with
##            an icon), Kbd (a key cap), Ribbon (an accent banner), Tooltip, DialogRetro /
##            DialogRetroTitle (Hell 95; Hell95Dialog builds the whole box)
##   docs     DocPage, DocKpi; labels DocTitle, DocHeading, DocBody, DocMuted, DocValue (HellosDoc)
##   labels   Title, TitleLight, Heading, Value, Caption (tracked caps), Small, Body, Bold, Mono,
##            KbdText, PillText, TextGood / TextWarn / TextBad / TextAccent / TextMuted, RetroText
##   buttons  Button (secondary), BigButton / PrimaryButton (lava), GhostButton, DangerButton,
##            RowButton (flat list rows), TabButton (underlined tabs), ConsoleTab, NavButton
##            (sidebar entries), ToolCard (a selectable card: console tools, app tiles), Segment
##            (segmented controls), IconButton (square header buttons), ButtonRetro
##   helpers  card(), raised(), pill(color), kbd(), avatar(tex, color), check(done), state_color(),
##            HellosDoc (document pages), HellosSpinner (the pentagram), Hell95Dialog
## The old palette names (INK, PAPER, CREAM, ...) are kept and mean what they meant on the paper
## look: INK is the text colour, PAPER the card colour, so older code reads right on the dark UI.
##
## Art lives in res://assets/ui/: icons/<name>.png (flat HellOS icons, 256 px), hellos/*.png
## (the assistant, avatars, spinner, retro bits), portraits/<creature>.png. See art/tools/ui_assets.py.

# --- HellOS tokens ----------------------------------------------------------------------------
## The app's backdrop and the darkest wells.
const BG := Color("0f0b0c")
## Cards and panels, then raised (inputs, hovered rows), then pressed / selected.
const SURFACE := Color("1a1314")
const SURFACE_2 := Color("231a1b")
const SURFACE_3 := Color("2e2224")
## Hairline borders, and stronger ones.
const LINE := Color("392b2d")
const LINE_2 := Color("54403f")
## Text: primary (warm off-white), secondary, muted.
const TEXT := Color("f3e9dc")
const TEXT_2 := Color("c4b4a6")
const TEXT_3 := Color("8f7d73")
## The brand accent, and its hover / pressed shades.
const LAVA := Color("e8452c")
const LAVA_HI := Color("ff6a47")
const LAVA_LO := Color("a3281c")
## One accent per state.
const WARN := Color("f5a524")
const INFO := Color("62c8ea")

## Documents (HellosDoc): light pages opened in the dark viewer.
const DOC_BG := Color("f7f1e8")
const DOC_TILE := Color("eee4d6")
const DOC_LINE := Color("e0d3c1")
const DOC_INK := Color("2a1a18")
const DOC_MUTED := Color("806a5e")

# --- The old palette names, remapped onto HellOS ------------------------------------------------
const INK := TEXT
const PAPER := SURFACE
const PAPER_DARK := SURFACE_2
const TAN := LINE_2
const CREAM := TEXT
const RED := LAVA
const DEEP_RED := LAVA_HI
const OXBLOOD := Color("2b1416")
const GOLD := Color("f5b82e")
const GOOD := Color("3ecf8e")
const BAD := Color("ff4d5e")
const SOUL := INFO
const MUTED := TEXT_3

const FONT_BODY := "res://assets/fonts/Inter.ttf"
const FONT_TITLE := "res://assets/fonts/BricolageGrotesque.ttf"
const FONT_MONO := "res://assets/fonts/JetBrainsMono.ttf"
## The old paper look's faces (kept for the odd cartoon sign).
const FONT_CARTOON := "res://assets/fonts/LilitaOne-Regular.ttf"

static var _theme: Theme
static var _fonts: Dictionary = {}
static var _textures: Dictionary = {}


static func get_theme() -> Theme:
	if not _theme:
		_theme = _build()
	return _theme


## Inter at a weight (300-800); "title" (or "display") for Bricolage Grotesque ExtraBold, "heading"
## for its Bold, "mono" for JetBrains Mono, "tnum" for Inter SemiBold with tabular figures (numbers
## that don't wobble), "caps" for tracked Inter SemiBold (overlines), "retro" for unsmoothed Inter
## Bold (the Hell 95 dialog), "cartoon" for Lilita One.
static func font(weight: Variant = 500) -> Font:
	var key := str(weight)
	if _fonts.has(key):
		return _fonts[key]
	var ts := TextServerManager.get_primary_interface()
	var f: Font
	if weight is String:
		match String(weight):
			"title", "display":
				f = _axes(FONT_TITLE, {"wght": 800, "wdth": 92, "opsz": 48})
			"heading":
				f = _axes(FONT_TITLE, {"wght": 700, "wdth": 96, "opsz": 24})
			"mono":
				f = _axes(FONT_MONO, {"wght": 600})
			"tnum":
				var v := _axes(FONT_BODY, {"wght": 650}) as FontVariation
				v.opentype_features = {ts.name_to_tag("tnum"): 1}
				f = v
			"caps":
				var v := _axes(FONT_BODY, {"wght": 650}) as FontVariation
				v.spacing_glyph = 1
				f = v
			"retro":
				var ff := (load(FONT_BODY) as FontFile).duplicate() as FontFile
				ff.antialiasing = TextServer.FONT_ANTIALIASING_NONE
				ff.hinting = TextServer.HINTING_NORMAL
				var v := FontVariation.new()
				v.base_font = ff
				v.variation_opentype = {ts.name_to_tag("wght"): 700}
				f = v
			"cartoon":
				f = load(FONT_CARTOON)
			_:
				f = _axes(FONT_BODY, {"wght": 500})
	else:
		f = _axes(FONT_BODY, {"wght": int(weight)})
	_fonts[key] = f
	return f


static func _axes(path: String, axes: Dictionary) -> Font:
	var ts := TextServerManager.get_primary_interface()
	var v := FontVariation.new()
	v.base_font = load(path)
	var coords := {}
	for axis: String in axes:
		coords[ts.name_to_tag(axis)] = axes[axis]
	v.variation_opentype = coords
	return v


## A UI icon by name (res://assets/ui/icons/<name>.png), or null.
static func icon(icon_name: String) -> Texture2D:
	return _tex("res://assets/ui/icons/%s.png" % icon_name)


## HellOS art by name (res://assets/ui/hellos/<name>.png: the assistant, avatars, the spinner...).
static func hellos(art_name: String) -> Texture2D:
	return _tex("res://assets/ui/hellos/%s.png" % art_name)


## A round avatar: a disc in a colour with a flat icon on it (chat senders, profile pictures).
static func avatar(tex: Texture2D, color: Color, px := 32.0) -> PanelContainer:
	var p := PanelContainer.new()
	p.theme_type_variation = "Avatar"
	p.add_theme_stylebox_override("panel", flat(color, Color(0, 0, 0, 0), 0, 999, Vector4(px * 0.16, px * 0.16, px * 0.16, px * 0.16)))
	p.custom_minimum_size = Vector2(px, px)
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ic := TextureRect.new()
	ic.texture = tex
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(ic)
	return p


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


# --- HellOS boxes ---------------------------------------------------------------------------------

## A card: SURFACE, a hairline border, 14 px corners and a soft shadow.
static func card(pad := 16.0, bg := SURFACE, radius := 14) -> StyleBoxFlat:
	var sb := flat(bg, LINE, 1, radius, Vector4(pad, pad, pad, pad))
	sb.shadow_color = Color(0, 0, 0, 0.35)
	sb.shadow_size = 10
	sb.shadow_offset = Vector2(0, 4)
	return sb


## A raised card (popovers, dialogs, toasts): one step lighter, a deeper shadow.
static func raised(pad := 16.0, radius := 16) -> StyleBoxFlat:
	var sb := flat(SURFACE_2, LINE_2, 1, radius, Vector4(pad, pad, pad, pad))
	sb.shadow_color = Color(0, 0, 0, 0.5)
	sb.shadow_size = 22
	sb.shadow_offset = Vector2(0, 8)
	return sb


## A pill in a state colour: the colour at low alpha behind, a faint rim of it.
static func pill(color: Color, pad := Vector4(10, 3, 10, 4)) -> StyleBoxFlat:
	return flat(Color(color, 0.16), Color(color, 0.42), 1, 999, pad)


## A key cap for keyboard-shortcut badges.
static func kbd(pad := Vector4(6, 0, 6, 2)) -> StyleBoxFlat:
	var sb := flat(SURFACE_3, LINE_2, 1, 6, pad)
	sb.border_width_bottom = 3
	return sb


## The old paper card, now a HellOS card.
static func paper_panel(pad := 18.0) -> StyleBoxFlat:
	return card(pad)


static func dark_panel(pad := 16.0) -> StyleBoxFlat:
	var sb := flat(Color(BG, 0.9), LINE, 1, 14, Vector4(pad, pad, pad, pad))
	sb.shadow_color = Color(0, 0, 0, 0.35)
	sb.shadow_size = 12
	return sb


## The HUD's bottom console: the workspace, flush with the screen's bottom edge.
static func console_panel() -> StyleBoxFlat:
	var sb := flat(Color(BG, 0.97), LINE, 1, 18, Vector4(16, 14, 16, 12))
	sb.border_width_bottom = 0
	sb.corner_radius_bottom_left = 0
	sb.corner_radius_bottom_right = 0
	sb.shadow_color = Color(0, 0, 0, 0.45)
	sb.shadow_size = 18
	return sb


## The HUD's slim top bar: the app header.
static func topbar_panel() -> StyleBoxFlat:
	var sb := flat(Color(BG, 0.97), LINE, 1, 0, Vector4(14, 4, 12, 4))
	sb.border_width_top = 0
	sb.border_width_left = 0
	sb.border_width_right = 0
	sb.shadow_color = Color(0, 0, 0, 0.4)
	sb.shadow_size = 14
	return sb


## A sunken well (the site plan's widget, the tray).
static func well_panel(pad := 16.0) -> StyleBoxFlat:
	return flat(SURFACE, LINE, 1, 14, Vector4(pad, pad, pad, pad))


## A small name plate: the branch switcher.
static func plate_panel() -> StyleBoxFlat:
	return flat(SURFACE_2, LINE_2, 1, 10, Vector4(10, 3, 12, 4))


static func flat(bg: Color, border: Color = LINE, width := 1, radius := 10, pad := Vector4(10, 6, 10, 6)) -> StyleBoxFlat:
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
	sb.corner_detail = 10
	return sb


## The Hell 95 bevel: light top-left edges and hard dark bottom-right ones, two pixels each
## (pressed: inverted), as a tiny 9-patch.
static func retro_box(bg := Color("c3bcb4"), pad := Vector4(8, 6, 8, 6), pressed := false) -> StyleBoxTexture:
	var key := "retro:%s:%s" % [bg.to_html(), pressed]
	if not _textures.has(key):
		var hi := [Color("fffaf2"), bg.lightened(0.3)]
		var lo := [Color("1a1010"), bg.darkened(0.35)]
		if pressed:
			var swap: Array = hi
			hi = lo
			lo = swap
		var n := 8
		var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
		img.fill(bg)
		for i in n:
			for ring in 2:
				img.set_pixel(i, ring, hi[ring])
				img.set_pixel(ring, i, hi[ring])
		for i in n:
			for ring in 2:
				if i >= ring:
					img.set_pixel(i, n - 1 - ring, lo[ring])
					img.set_pixel(n - 1 - ring, i, lo[ring])
		_textures[key] = ImageTexture.create_from_image(img)
	var sb := StyleBoxTexture.new()
	sb.texture = _textures[key]
	sb.texture_margin_left = 3
	sb.texture_margin_top = 3
	sb.texture_margin_right = 3
	sb.texture_margin_bottom = 3
	sb.content_margin_left = pad.x
	sb.content_margin_top = pad.y
	sb.content_margin_right = pad.z
	sb.content_margin_bottom = pad.w
	return sb


## Format 12345 as "12,345".
static func num(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if n < 0 else "") + s + out


## Rasterize a small SVG (switches, check marks, the slider knob) at 2x with a half-size override.
static func svg_icon(svg: String) -> Texture2D:
	if _textures.has(svg):
		return _textures[svg]
	var img := Image.new()
	img.load_svg_from_string(svg, 2.0)
	var it := ImageTexture.create_from_image(img)
	it.set_size_override(img.get_size() / 2)
	_textures[svg] = it
	return it


## A checklist box: ticked (green, with a tick) or open; light: an open box for document pages.
static func check(done: bool, light := false) -> Texture2D:
	if done:
		return svg_icon(_SVG_BOX.replace("CHECK", _SVG_TICK).replace("FILL", "#3ecf8e").replace("RIM", "#3ecf8e"))
	if light:
		return svg_icon(_SVG_BOX.replace("CHECK", "").replace("FILL", "#fffaf3").replace("RIM", "#a8968a"))
	return svg_icon(_SVG_BOX.replace("CHECK", "").replace("FILL", "#231a1b").replace("RIM", "#6a5250"))


## Text colour for a state: "good", "warn", "bad", "accent", else TEXT.
static func state_color(state: String) -> Color:
	match state:
		"good":
			return GOOD
		"warn":
			return WARN
		"bad":
			return BAD
		"accent":
			return LAVA_HI
		"info":
			return INFO
		"muted":
			return TEXT_3
	return TEXT


static func _build() -> Theme:
	var t := Theme.new()
	t.default_font = font(500)
	t.default_font_size = 19

	# Labels
	t.set_color("font_color", "Label", TEXT)
	t.set_color("font_outline_color", "Label", BG)
	_label(t, "Title", font("title"), 30, TEXT)
	_label(t, "TitleLight", font("title"), 30, TEXT)
	t.set_color("font_outline_color", "TitleLight", Color(BG, 0.85))
	t.set_constant("outline_size", "TitleLight", 8)
	_label(t, "Heading", font("heading"), 22, TEXT)
	_label(t, "Value", font("tnum"), 24, TEXT)
	_label(t, "Caption", font("caps"), 12, TEXT_3)
	_label(t, "Small", font(500), 16, TEXT_2)
	_label(t, "Body", font(450), 18, TEXT)
	_label(t, "Bold", font(600), 18, TEXT)
	_label(t, "Mono", font("mono"), 15, TEXT_2)
	_label(t, "KbdText", font("mono"), 12, TEXT_2)
	_label(t, "TextGood", font(600), 16, GOOD)
	_label(t, "TextWarn", font(600), 16, WARN)
	_label(t, "TextBad", font(600), 16, BAD)
	_label(t, "TextAccent", font(600), 16, LAVA_HI)
	_label(t, "TextMuted", font(500), 15, TEXT_3)
	_label(t, "PillText", font(600), 12, TEXT_2)
	_label(t, "RetroText", font("retro"), 15, Color("1a1010"))
	# On document pages.
	_label(t, "DocTitle", font("title"), 40, DOC_INK)
	_label(t, "DocHeading", font("heading"), 18, DOC_INK)
	_label(t, "DocBody", font(450), 17, DOC_INK)
	_label(t, "DocMuted", font(500), 14, DOC_MUTED)
	_label(t, "DocValue", font("title"), 30, DOC_INK)

	# Panels
	t.set_stylebox("panel", "PanelContainer", card())
	t.set_stylebox("panel", "Panel", card())
	_variation(t, "Card", "PanelContainer")
	t.set_stylebox("panel", "Card", card())
	_variation(t, "CardRaised", "PanelContainer")
	t.set_stylebox("panel", "CardRaised", raised())
	_variation(t, "PanelDark", "PanelContainer")
	t.set_stylebox("panel", "PanelDark", dark_panel())
	_variation(t, "Ribbon", "PanelContainer")
	var ribbon := flat(LAVA, LAVA_HI, 1, 12, Vector4(28, 8, 28, 10))
	ribbon.shadow_color = Color(LAVA, 0.35)
	ribbon.shadow_size = 18
	t.set_stylebox("panel", "Ribbon", ribbon)
	_variation(t, "Chip", "PanelContainer")
	t.set_stylebox("panel", "Chip", flat(SURFACE_2, LINE, 1, 999, Vector4(10, 4, 12, 4)))
	_variation(t, "DocPage", "PanelContainer")
	var doc := flat(DOC_BG, Color(0, 0, 0, 0), 0, 6, Vector4(40, 32, 40, 32))
	doc.shadow_color = Color(0, 0, 0, 0.55)
	doc.shadow_size = 30
	doc.shadow_offset = Vector2(0, 10)
	t.set_stylebox("panel", "DocPage", doc)
	_variation(t, "DocKpi", "PanelContainer")
	t.set_stylebox("panel", "DocKpi", flat(DOC_TILE, Color(0, 0, 0, 0), 0, 10, Vector4(14, 10, 14, 10)))
	_variation(t, "Kpi", "PanelContainer")
	t.set_stylebox("panel", "Kpi", flat(SURFACE, LINE, 1, 10, Vector4(8, 3, 12, 3)))
	_variation(t, "Pill", "PanelContainer")
	t.set_stylebox("panel", "Pill", flat(SURFACE_3, Color(0, 0, 0, 0), 0, 999, Vector4(10, 3, 10, 4)))
	for p: Array in [["PillGood", GOOD], ["PillWarn", WARN], ["PillBad", BAD], ["PillAccent", LAVA_HI], ["PillInfo", INFO]]:
		_variation(t, p[0], "PanelContainer")
		t.set_stylebox("panel", p[0], pill(p[1]))
	_variation(t, "Toast", "PanelContainer")
	t.set_stylebox("panel", "Toast", raised(12, 14))
	_variation(t, "Avatar", "PanelContainer")
	t.set_stylebox("panel", "Avatar", flat(SURFACE_3, LINE_2, 2, 999, Vector4.ZERO))
	_variation(t, "Kbd", "PanelContainer")
	t.set_stylebox("panel", "Kbd", kbd())
	_variation(t, "Well", "PanelContainer")
	t.set_stylebox("panel", "Well", flat(Color(BG, 0.6), LINE, 1, 12, Vector4(10, 8, 10, 8)))
	_variation(t, "Tooltip", "PanelContainer")
	t.set_stylebox("panel", "Tooltip", raised(14, 14))
	_variation(t, "DialogRetro", "PanelContainer")
	t.set_stylebox("panel", "DialogRetro", retro_box(Color("c3bcb4"), Vector4(4, 4, 4, 4)))
	_variation(t, "DialogRetroTitle", "PanelContainer")
	t.set_stylebox("panel", "DialogRetroTitle", flat(Color("8e1c1c"), Color(0, 0, 0, 0), 0, 0, Vector4(8, 3, 4, 3)))

	# Buttons: flat, rounded, one hairline; toggled ones take the lava accent.
	var normal := flat(SURFACE_2, LINE_2, 1, 10, Vector4(16, 8, 16, 9))
	var hover := flat(SURFACE_3, Color("6a5250"), 1, 10, Vector4(16, 8, 16, 9))
	var pressed := flat(Color(LAVA, 0.2), LAVA, 1, 10, Vector4(16, 8, 16, 9))
	var disabled := flat(Color(SURFACE_2, 0.5), Color(LINE, 0.6), 1, 10, Vector4(16, 8, 16, 9))
	var focus := flat(Color(0, 0, 0, 0), Color(LAVA_HI, 0.7), 2, 11, Vector4.ZERO)
	focus.expand_margin_left = 2
	focus.expand_margin_right = 2
	focus.expand_margin_top = 2
	focus.expand_margin_bottom = 2
	_buttons(t, "Button", normal, hover, pressed, disabled, TEXT, TEXT_3)
	t.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	t.set_font("font", "Button", font(600))
	t.set_font_size("font_size", "Button", 19)
	t.set_color("icon_normal_color", "Button", Color.WHITE)
	t.set_constant("h_separation", "Button", 10)
	# Primary: the lava call to action.
	for v in ["BigButton", "PrimaryButton"]:
		_variation(t, v, "Button")
		var p_normal := flat(LAVA, Color(LAVA_HI, 0.6), 1, 12, Vector4(22, 10, 22, 11))
		p_normal.shadow_color = Color(LAVA, 0.28)
		p_normal.shadow_size = 12
		p_normal.shadow_offset = Vector2(0, 3)
		var p_hover := p_normal.duplicate() as StyleBoxFlat
		p_hover.bg_color = LAVA_HI
		var p_pressed := p_normal.duplicate() as StyleBoxFlat
		p_pressed.bg_color = LAVA_LO
		p_pressed.shadow_size = 4
		var p_disabled := p_normal.duplicate() as StyleBoxFlat
		p_disabled.bg_color = Color(LAVA, 0.35)
		p_disabled.shadow_size = 0
		_buttons(t, v, p_normal, p_hover, p_pressed, p_disabled, Color("fff6ee"), Color(TEXT, 0.5))
	t.set_font("font", "BigButton", font("heading"))
	t.set_font_size("font_size", "BigButton", 24)
	t.set_font("font", "PrimaryButton", font(650))
	# Ghost: a hairline, no fill.
	_variation(t, "GhostButton", "Button")
	_buttons(t, "GhostButton", flat(Color(0, 0, 0, 0), LINE_2, 1, 10, Vector4(14, 7, 14, 8)),
		flat(Color(TEXT, 0.06), Color("6a5250"), 1, 10, Vector4(14, 7, 14, 8)),
		flat(Color(LAVA, 0.16), LAVA, 1, 10, Vector4(14, 7, 14, 8)),
		flat(Color(0, 0, 0, 0), Color(LINE, 0.5), 1, 10, Vector4(14, 7, 14, 8)), TEXT_2, TEXT_3)
	t.set_color("font_hover_color", "GhostButton", TEXT)
	_variation(t, "DangerButton", "Button")
	_buttons(t, "DangerButton", flat(Color(BAD, 0.12), Color(BAD, 0.5), 1, 10, Vector4(14, 7, 14, 8)),
		flat(Color(BAD, 0.22), BAD, 1, 10, Vector4(14, 7, 14, 8)),
		flat(Color(BAD, 0.35), BAD, 1, 10, Vector4(14, 7, 14, 8)),
		flat(Color(BAD, 0.05), Color(BAD, 0.2), 1, 10, Vector4(14, 7, 14, 8)), Color("ffb3ba"), TEXT_3)
	# Flat buttons for list rows and close crosses.
	_variation(t, "RowButton", "Button")
	_buttons(t, "RowButton", flat(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 8, Vector4(6, 4, 6, 4)),
		flat(Color(TEXT, 0.07), Color(0, 0, 0, 0), 0, 8, Vector4(6, 4, 6, 4)),
		flat(Color(LAVA, 0.18), Color(0, 0, 0, 0), 0, 8, Vector4(6, 4, 6, 4)),
		flat(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 8, Vector4(6, 4, 6, 4)), TEXT_2, TEXT_3)
	t.set_color("font_hover_color", "RowButton", TEXT)
	# Sidebar entries: a lava bar on the left when active.
	_variation(t, "NavButton", "Button")
	var nav_on := flat(SURFACE_3, Color(0, 0, 0, 0), 0, 10, Vector4(14, 8, 14, 8))
	nav_on.border_width_left = 3
	nav_on.border_color = LAVA
	_buttons(t, "NavButton", flat(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 10, Vector4(14, 8, 14, 8)),
		flat(Color(TEXT, 0.06), Color(0, 0, 0, 0), 0, 10, Vector4(14, 8, 14, 8)), nav_on,
		flat(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 10, Vector4(14, 8, 14, 8)), TEXT_2, TEXT_3)
	t.set_color("font_hover_color", "NavButton", TEXT)
	t.set_color("font_pressed_color", "NavButton", TEXT)
	t.set_color("font_hover_pressed_color", "NavButton", TEXT)
	# Tabs: text tabs with a lava underline when active.
	for v in ["TabButton", "ConsoleTab"]:
		_variation(t, v, "Button")
		var pad := Vector4(16, 6, 16, 8) if v == "TabButton" else Vector4(12, 4, 12, 6)
		var tab_on := flat(Color(TEXT, 0.06), LAVA, 0, 8, pad)
		tab_on.border_width_bottom = 3
		tab_on.corner_radius_bottom_left = 0
		tab_on.corner_radius_bottom_right = 0
		var tab_off := flat(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 8, pad)
		tab_off.border_width_bottom = 3
		var tab_hover := flat(Color(TEXT, 0.05), Color(LINE_2, 0.9), 0, 8, pad)
		tab_hover.border_width_bottom = 3
		tab_hover.corner_radius_bottom_left = 0
		tab_hover.corner_radius_bottom_right = 0
		_buttons(t, v, tab_off, tab_hover, tab_on, tab_off, TEXT_3, Color(TEXT_3, 0.5))
		t.set_color("font_hover_color", v, TEXT)
		t.set_color("font_pressed_color", v, TEXT)
		t.set_color("font_hover_pressed_color", v, TEXT)
		t.set_font("font", v, font(650))
	t.set_font_size("font_size", "TabButton", 19)
	t.set_font_size("font_size", "ConsoleTab", 16)
	# Tool cards (the console's tray, the staff tiles): a card that takes the lava accent when on.
	_variation(t, "ToolCard", "Button")
	var tc_on := flat(Color(LAVA, 0.16), LAVA, 2, 12, Vector4(6, 6, 6, 6))
	tc_on.shadow_color = Color(LAVA, 0.3)
	tc_on.shadow_size = 10
	_buttons(t, "ToolCard", flat(SURFACE_2, LINE, 1, 12, Vector4(6, 6, 6, 6)), flat(SURFACE_3, Color("6a5250"), 1, 12, Vector4(6, 6, 6, 6)),
		tc_on, flat(Color(SURFACE_2, 0.6), Color(LINE, 0.6), 1, 12, Vector4(6, 6, 6, 6)), TEXT, TEXT_3)
	# Segmented controls (game speed, small choices): the active segment is a raised chip.
	_variation(t, "Segment", "Button")
	var seg_on := flat(SURFACE_3, Color(LAVA, 0.8), 1, 8, Vector4(6, 2, 6, 3))
	_buttons(t, "Segment", flat(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 8, Vector4(6, 2, 6, 3)),
		flat(Color(TEXT, 0.07), Color(0, 0, 0, 0), 0, 8, Vector4(6, 2, 6, 3)), seg_on,
		flat(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 8, Vector4(6, 2, 6, 3)), TEXT_3, Color(TEXT_3, 0.5))
	t.set_color("font_hover_color", "Segment", TEXT)
	t.set_color("font_pressed_color", "Segment", TEXT)
	t.set_color("font_hover_pressed_color", "Segment", TEXT)
	t.set_font("font", "Segment", font("tnum"))
	t.set_font_size("font_size", "Segment", 14)
	# Icon buttons in the header (help, pause).
	_variation(t, "IconButton", "Button")
	_buttons(t, "IconButton", flat(SURFACE, LINE, 1, 10, Vector4(4, 2, 4, 2)), flat(SURFACE_3, LINE_2, 1, 10, Vector4(4, 2, 4, 2)),
		flat(Color(LAVA, 0.2), LAVA, 1, 10, Vector4(4, 2, 4, 2)), flat(SURFACE, LINE, 1, 10, Vector4(4, 2, 4, 2)), TEXT_2, TEXT_3)
	t.set_color("font_hover_color", "IconButton", TEXT)
	t.set_font("font", "IconButton", font(700))
	t.set_font_size("font_size", "IconButton", 17)
	# Hell 95 buttons.
	_variation(t, "ButtonRetro", "Button")
	_buttons(t, "ButtonRetro", retro_box(Color("c3bcb4"), Vector4(16, 4, 16, 5)), retro_box(Color("cfc8c0"), Vector4(16, 4, 16, 5)),
		retro_box(Color("b4ada5"), Vector4(17, 5, 15, 4), true), retro_box(Color("c3bcb4"), Vector4(16, 4, 16, 5)), Color("1a1010"), Color("7a706a"))
	t.set_font("font", "ButtonRetro", font("retro"))
	t.set_font_size("font_size", "ButtonRetro", 15)

	# Bars: slim rounded tracks.
	t.set_stylebox("background", "ProgressBar", flat(SURFACE_3, Color(0, 0, 0, 0), 0, 999, Vector4.ZERO))
	t.set_stylebox("fill", "ProgressBar", flat(GOOD, Color(0, 0, 0, 0), 0, 999, Vector4.ZERO))
	t.set_font_size("font_size", "ProgressBar", 12)

	# Inputs
	var edit := flat(SURFACE_2, LINE_2, 1, 10, Vector4(12, 8, 12, 8))
	var edit_focus := edit.duplicate() as StyleBoxFlat
	edit_focus.border_color = LAVA
	edit_focus.set_border_width_all(2)
	t.set_stylebox("normal", "LineEdit", edit)
	t.set_stylebox("focus", "LineEdit", edit_focus)
	t.set_color("font_color", "LineEdit", TEXT)
	t.set_color("font_placeholder_color", "LineEdit", TEXT_3)
	t.set_color("caret_color", "LineEdit", LAVA_HI)
	t.set_color("selection_color", "LineEdit", Color(LAVA, 0.4))
	t.set_font_size("font_size", "LineEdit", 20)

	# Check boxes are rounded squares, check buttons are switches.
	var box_off := svg_icon(_SVG_BOX.replace("CHECK", "").replace("FILL", "#231a1b").replace("RIM", "#6a5250"))
	var box_on := svg_icon(_SVG_BOX.replace("CHECK", _SVG_TICK).replace("FILL", "#e8452c").replace("RIM", "#e8452c"))
	var sw_off := svg_icon(_SVG_SWITCH.replace("TRACK", "#2e2224").replace("RIM", "#54403f").replace("KX", "13").replace("KNOB", "#c4b4a6"))
	var sw_on := svg_icon(_SVG_SWITCH.replace("TRACK", "#e8452c").replace("RIM", "#ff6a47").replace("KX", "31").replace("KNOB", "#fff6ee"))
	for type_name in ["CheckBox", "CheckButton"]:
		var on := box_on if type_name == "CheckBox" else sw_on
		var off := box_off if type_name == "CheckBox" else sw_off
		t.set_icon("checked", type_name, on)
		t.set_icon("unchecked", type_name, off)
		t.set_icon("checked_disabled", type_name, on)
		t.set_icon("unchecked_disabled", type_name, off)
		var empty := StyleBoxEmpty.new()
		empty.content_margin_left = 4
		empty.content_margin_right = 4
		for s in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
			t.set_stylebox(s, type_name, empty)
		for c in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
			t.set_color(c, type_name, TEXT)
		t.set_font_size("font_size", type_name, 18)
		t.set_constant("h_separation", type_name, 10)
	t.set_icon("on", "CheckButton", sw_on)
	t.set_icon("off", "CheckButton", sw_off)
	t.set_icon("on_disabled", "CheckButton", sw_on)
	t.set_icon("off_disabled", "CheckButton", sw_off)

	var groove := flat(SURFACE_3, Color(0, 0, 0, 0), 0, 999, Vector4(0, 3, 0, 3))
	var groove_fill := flat(LAVA, Color(0, 0, 0, 0), 0, 999, Vector4(0, 3, 0, 3))
	t.set_stylebox("slider", "HSlider", groove)
	t.set_stylebox("grabber_area", "HSlider", groove_fill)
	t.set_stylebox("grabber_area_highlight", "HSlider", groove_fill)
	var knob := svg_icon(_SVG_KNOB)
	t.set_icon("grabber", "HSlider", knob)
	t.set_icon("grabber_highlight", "HSlider", knob)

	var scroll := flat(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 999, Vector4(3, 3, 3, 3))
	var grab := flat(Color(TEXT, 0.16), Color(0, 0, 0, 0), 0, 999, Vector4(3, 3, 3, 3))
	var grab_hi := flat(Color(TEXT, 0.3), Color(0, 0, 0, 0), 0, 999, Vector4(3, 3, 3, 3))
	for sb_type in ["VScrollBar", "HScrollBar"]:
		t.set_stylebox("scroll", sb_type, scroll)
		t.set_stylebox("grabber", sb_type, grab)
		t.set_stylebox("grabber_highlight", sb_type, grab_hi)
		t.set_stylebox("grabber_pressed", sb_type, grab_hi)

	t.set_stylebox("panel", "TooltipPanel", raised(10, 10))
	t.set_color("font_color", "TooltipLabel", TEXT)
	return t


static func _label(t: Theme, variation: String, f: Font, size: int, color: Color) -> void:
	_variation(t, variation, "Label")
	t.set_font("font", variation, f)
	t.set_font_size("font_size", variation, size)
	t.set_color("font_color", variation, color)


static func _buttons(t: Theme, type_name: String, normal: StyleBox, hover: StyleBox, pressed: StyleBox, disabled: StyleBox,
		text: Color, text_off: Color) -> void:
	t.set_stylebox("normal", type_name, normal)
	t.set_stylebox("hover", type_name, hover)
	t.set_stylebox("pressed", type_name, pressed)
	t.set_stylebox("hover_pressed", type_name, pressed)
	t.set_stylebox("disabled", type_name, disabled)
	t.set_stylebox("focus", type_name, StyleBoxEmpty.new())
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		t.set_color(c, type_name, text)
	t.set_color("font_disabled_color", type_name, text_off)


static func _variation(t: Theme, variation: String, base: String) -> void:
	t.set_type_variation(variation, base)


const _SVG_BOX := """<svg xmlns="http://www.w3.org/2000/svg" width="28" height="28" viewBox="0 0 28 28">
<rect x="3" y="3" width="22" height="22" rx="6" fill="FILL" stroke="RIM" stroke-width="2"/>
CHECK</svg>"""
const _SVG_TICK := """<path d="M8.5 14.5 L12.5 18.5 L20 9.5" fill="none" stroke="#fff6ee" stroke-width="3.2" stroke-linecap="round" stroke-linejoin="round"/>"""
const _SVG_SWITCH := """<svg xmlns="http://www.w3.org/2000/svg" width="46" height="28" viewBox="0 0 46 28">
<rect x="2" y="3" width="42" height="22" rx="11" fill="TRACK" stroke="RIM" stroke-width="1.5"/>
<circle cx="KX" cy="14" r="8" fill="KNOB"/></svg>"""
const _SVG_KNOB := """<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24">
<circle cx="12" cy="13" r="9" fill="#000" fill-opacity="0.35"/>
<circle cx="12" cy="12" r="9" fill="#fff6ee"/>
<circle cx="12" cy="12" r="4" fill="#e8452c"/></svg>"""
