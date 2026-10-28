class_name UiTheme
extends RefCounted
## The game's look: "Executive Lacquer", the furniture of a demonic CEO's office, painted. Bars,
## consoles, plates and dark panels are oxblood lacquer and red leather with polished brass trim
## (cream text); cards, tiles, tooltips, memos and documents are cream letterhead paper (dark ink
## text); one ember-orange accent marks what is selected or active. Every frame, button and control
## is GPT-image art from the painted kit (res://assets/ui/paint/, built
## by art/tools/ui_assets.py paint) drawn as 9-slice StyleBoxTextures; flat boxes only for
## invisible spacers and functional overlays. Type: Lilita One for titles, numbers and big buttons,
## Nunito for everything else.
##
## Two surfaces, two themes. UiRoot sets `theme = UiTheme.get_theme()`: leather, cream text. A
## paper surface sets UiTheme.paper(control) (= `theme = UiTheme.paper_theme()`) so everything in
## it reads in ink, and the panel variations in it turn to paper. Widgets pick variations by name
## (theme_type_variation = "Card", "Pill", "Title", "Value", ...):
##   panels   Card (= PanelContainer: leather, paper in the paper theme), CardRaised (dialogs,
##            popovers: brass-framed paper in the paper theme), PanelDark (leather over the world),
##            Well (a sunken brass-rimmed pocket), Kpi (a top-bar stat: no frame), Chip, Pill /
##            PillGood / PillWarn / PillBad / PillAccent / PillInfo (small stamped labels, tinted),
##            Toast (a memo slip), Avatar (round; UiTheme.avatar() builds one with an icon), Kbd (a
##            key cap), Ribbon (the red banner), Tooltip (an index card), DialogRetro /
##            DialogRetroTitle (Hell95Dialog, now a pink slip)
##   docs     DocPage (a letterhead page), DocKpi; labels DocTitle, DocHeading, DocBody, DocMuted,
##            DocValue (HellosDoc)
##   labels   Title, TitleLight (cream with an outline, over the world), Heading, Value (numbers),
##            Caption (tracked caps), Small, Body, Bold, Mono, KbdText, PillText, TextGood /
##            TextWarn / TextBad / TextAccent / TextMuted, RetroText
##   buttons  Button (dark lacquer, brass rim), BigButton / PrimaryButton (glossy red lacquer, gold
##            rim), GhostButton (a brass wire frame), DangerButton (black lacquer, red rim),
##            RowButton (list rows: a soft plate on hover), TabButton / ConsoleTab / NavButton
##            (lacquer plates; the selected one is red with an ember glow), ToolCard (a paper tile:
##            console tools, app tiles), Segment, IconButton (square lacquer), ButtonRetro
##   helpers  paint(name, pad, tint), paper(control), card(), raised(), paper_card(), pill(color),
##            kbd(), avatar(tex, color), check(done), state_color(state, on_paper), console_panel(),
##            topbar_panel(), well_panel(), plate_panel()
## Colour names: TEXT / TEXT_2 / TEXT_3 are cream on leather, INK / INK_2 / INK_3 are ink on paper;
## SURFACE* are the lacquer tones, PAPER* the paper ones; GOOD / WARN / BAD / INFO read on both (the
## paper theme's Text* labels use the deeper INK_GOOD / INK_WARN / INK_BAD).
##
## Art: res://assets/ui/paint/<name>.png (2x, margins in UiPaintSlices), icons/<name>.png,
## portraits/<creature>.png, hellos/*.png (older art some screens still use). See the art notesREADME_ui.md.

# --- Lacquer and leather (cream text) -------------------------------------------------------------
## The deepest lacquer: wells, backdrops.
const BG := Color("2a0a0c")
## Lacquer tones: base, raised, pressed.
const SURFACE := Color("5a1418")
const SURFACE_2 := Color("6a1a1e")
const SURFACE_3 := Color("7a1e22")
## Rules and hairlines on lacquer: dim brass, then polished brass.
const LINE := Color("8a5a2a")
const LINE_2 := Color("c8902a")
## Text on lacquer: cream, parchment, muted tan.
const TEXT := Color("f6ebd3")
const TEXT_2 := Color("e6d2ac")
const TEXT_3 := Color("d6b690")
## The ember accent (selection, call to action), and its hover / pressed shades.
const LAVA := Color("e8452c")
const LAVA_HI := Color("ff7a2e")
const LAVA_LO := Color("a8352f")
## States (readable on lacquer and on paper).
const GOOD := Color("6cc070")
const WARN := Color("f2a93b")
const BAD := Color("e8483a")
const INFO := Color("4fc3f7")

# --- Paper (ink text) ------------------------------------------------------------------------------
const PAPER := Color("f4e6c8")
const PAPER_DARK := Color("e3cfa6")
const TAN := Color("c9ae7e")
## Ink: text, secondary, muted.
const INK := Color("2b1610")
const INK_2 := Color("5a3f30")
const INK_3 := Color("75584a")
## States on paper.
const INK_GOOD := Color("2e7d32")
const INK_WARN := Color("a8620a")
const INK_BAD := Color("b3261e")

## Documents (HellosDoc): letterhead pages.
const DOC_BG := PAPER
const DOC_TILE := Color("ead9b5")
const DOC_LINE := TAN
const DOC_INK := INK
const DOC_MUTED := INK_3

# --- Other names code uses ---------------------------------------------------------------------------
const CREAM := TEXT
const RED := Color("c2332a")
const DEEP_RED := Color("8e1c1c")
const OXBLOOD := SURFACE
const GOLD := Color("f4c55a")
const BRASS := Color("c8902a")
const SOUL := INFO
const MUTED := INK_3

const FONT_BODY := "res://assets/fonts/Nunito.ttf"
const FONT_TITLE := "res://assets/fonts/LilitaOne-Regular.ttf"
const FONT_MONO := "res://assets/fonts/JetBrainsMono.ttf"
const FONT_CARTOON := FONT_TITLE

static var _theme: Theme
static var _paper_theme: Theme
static var _fonts: Dictionary = {}
static var _textures: Dictionary = {}


## The leather theme (cream text): UiRoot's.
static func get_theme() -> Theme:
	if not _theme:
		_theme = _build(false)
	return _theme


## The paper theme (ink text, paper panels): for cards, tiles, tooltips, memos, documents.
static func paper_theme() -> Theme:
	if not _paper_theme:
		_paper_theme = _build(true)
	return _paper_theme


## Make a control a paper surface: it and everything in it reads in ink.
static func paper(c: Control) -> Control:
	c.theme = paper_theme()
	return c


## Nunito at a weight (200-1000); "title" (or "display", "heading", "cartoon") for Lilita One,
## "mono" for JetBrains Mono, "tnum" for heavy Nunito with tabular figures (numbers that don't
## wobble), "caps" for tracked heavy Nunito (overlines), "retro" for bold Nunito (old callers).
static func font(weight: Variant = 600) -> Font:
	var key := str(weight)
	if _fonts.has(key):
		return _fonts[key]
	var ts := TextServerManager.get_primary_interface()
	var f: Font
	if weight is String:
		match String(weight):
			"title", "display", "heading", "cartoon":
				f = load(FONT_TITLE)
			"mono":
				f = _axes(FONT_MONO, {"wght": 600})
			"tnum":
				var v := _axes(FONT_BODY, {"wght": 800}) as FontVariation
				v.opentype_features = {ts.name_to_tag("tnum"): 1}
				f = v
			"caps":
				var v := _axes(FONT_BODY, {"wght": 850}) as FontVariation
				v.spacing_glyph = 1
				f = v
			"retro":
				f = _axes(FONT_BODY, {"wght": 750})
			_:
				f = _axes(FONT_BODY, {"wght": 600})
	else:
		f = _axes(FONT_BODY, {"wght": int(weight) + 100})  # Nunito runs lighter than Inter did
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


## A painted resource icon (kpi_gold, kpi_soul, ...) for a resource name ("gold", "soul",
## "research", "craft", "clock", "boss", "audit"), else the icon of that name.
static func kpi_icon(icon_name: String) -> Texture2D:
	var t := paint_tex("kpi_" + icon_name)
	return t if t else icon(icon_name)


## Older HellOS art by name (res://assets/ui/hellos/<name>.png).
static func hellos(art_name: String) -> Texture2D:
	return _tex("res://assets/ui/hellos/%s.png" % art_name)


## A piece of the painted kit as a texture at UI size (the 2x source reports half its pixels).
static func paint_tex(piece: String) -> Texture2D:
	var key := "paint:" + piece
	if _textures.has(key):
		return _textures[key]
	var path := "res://assets/ui/paint/%s.png" % piece
	var it: ImageTexture = null
	if ResourceLoader.exists(path):
		var img: Image = (load(path) as Texture2D).get_image()
		if _mipmapped(piece):
			if not img.has_mipmaps():
				img.generate_mipmaps()  # ICONS: shrinks cleanly (the 2D filter is mipmapped)
		elif img.has_mipmaps():
			img.clear_mipmaps()
		it = ImageTexture.create_from_image(img)
		it.set_size_override(img.get_size() / 2)
	_textures[key] = it
	return it


## paint-float: whether a kit piece gets mipmaps. 9-slice frames don't: their corners always draw
## at 0.5-1x of the 2x art (1080p-4K), where a mipmapped (trilinear) filter blends in the half-size
## level and blurs every frame (badly at 1440p); plain linear stays crisp. Pictures drawn far below
## their size (icons, glyphs, mascots) keep them, except the big ones drawn near their size.
static func _mipmapped(piece: String) -> bool:
	if UiPaintSlices.TABLE.get(piece, {}).has("margins"):
		return false
	return not (piece.begins_with("hud_map_bezel") or piece == "frame_photo")


## A kit piece's name if it is installed, else the fallback's (paint-float: the HUD's own pieces
## replace stand-ins from the kit once they are painted).
static func kit(piece: String, fallback: String) -> String:
	return piece if UiPaintSlices.TABLE.has(piece) and paint_tex(piece) else fallback


## Pad (UI units) around a floating piece for its baked drop shadow (art/tools/ui_assets.py FLOAT_PAD).
const FLOAT_PAD := 14.0


## A floating HUD frame: the kit piece over its own soft drop shadow (<piece>_float, made by
## ui_assets.py), drawn so the piece itself fills the control and the shadow spills around it.
## pad: content padding (negative: the piece's slice margins).
static func paint_float(piece: String, pad := Vector4(-1, -1, -1, -1), tint := Color.WHITE) -> StyleBoxTexture:
	var m: Array = UiPaintSlices.TABLE.get(piece, {}).get("margins", [8, 8, 8, 8])
	var p := Vector4(pad.x if pad.x >= 0 else m[0], pad.y if pad.y >= 0 else m[1], pad.z if pad.z >= 0 else m[2], pad.w if pad.w >= 0 else m[3])
	if not paint_tex(piece + "_float"):
		return paint(piece, p, tint)
	var sb := paint(piece + "_float", p, tint)
	sb.expand_margin_left = FLOAT_PAD
	sb.expand_margin_top = FLOAT_PAD
	sb.expand_margin_right = FLOAT_PAD
	sb.expand_margin_bottom = FLOAT_PAD
	return sb


## A painted 9-slice frame: the kit piece with its margins (UiPaintSlices), content padding pad
## (x = left, y = top, z = right, w = bottom; negative: the slice margins), tinted.
static func paint(piece: String, pad := Vector4(-1, -1, -1, -1), tint := Color.WHITE) -> StyleBoxTexture:
	var sb := StyleBoxTexture.new()
	sb.texture = paint_tex(piece)
	var base := piece
	for suffix in ["_hover", "_pressed", "_disabled"]:
		base = base.trim_suffix(suffix)
	var m: Array = UiPaintSlices.TABLE.get(base, {}).get("margins", [8, 8, 8, 8])
	sb.texture_margin_left = m[0]
	sb.texture_margin_top = m[1]
	sb.texture_margin_right = m[2]
	sb.texture_margin_bottom = m[3]
	sb.content_margin_left = pad.x if pad.x >= 0 else m[0]
	sb.content_margin_top = pad.y if pad.y >= 0 else m[1]
	sb.content_margin_right = pad.z if pad.z >= 0 else m[2]
	sb.content_margin_bottom = pad.w if pad.w >= 0 else m[3]
	sb.modulate_color = tint
	return sb


## A round avatar: a disc in a colour with an icon on it, in a brass ring.
static func avatar(tex: Texture2D, color: Color, px := 32.0) -> PanelContainer:
	var p := PanelContainer.new()
	p.theme_type_variation = "Avatar"
	p.add_theme_stylebox_override("panel", flat(color, Color(0, 0, 0, 0), 0, 999, Vector4.ZERO))
	p.custom_minimum_size = Vector2(px, px)
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m := MarginContainer.new()
	for side in ["left", "top", "right", "bottom"]:
		m.add_theme_constant_override("margin_" + side, int(px * 0.2))
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(m)
	var ic := TextureRect.new()
	ic.texture = tex
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.add_child(ic)
	var ring := TextureRect.new()
	ring.texture = paint_tex("ring")
	ring.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ring.stretch_mode = TextureRect.STRETCH_SCALE
	ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(ring)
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


## A 9-patch frame from res://assets/ui/frames (the older painted frames). The sources are drawn
## at 2x, so the texture reports half its pixel size and margins are in UI units.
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


# --- Painted boxes ---------------------------------------------------------------------------------

static func _pad(p: float) -> Vector4:
	return Vector4(p, p, p, p)


## A leather card (the leather theme's Card). bg and radius are kept for old callers.
static func card(pad := 16.0, _bg := SURFACE, _radius := 14) -> StyleBox:
	return paint("panel_dark", _pad(maxf(pad, 14.0)))


## A raised panel (dialogs, popovers on leather).
static func raised(pad := 16.0, _radius := 16) -> StyleBox:
	return paint("panel_dark", _pad(maxf(pad, 16.0)))


## A paper card (put it on a paper(...) surface so its text reads in ink).
static func paper_card(pad := 16.0) -> StyleBox:
	return paint("card", _pad(maxf(pad, 14.0)))


## A brass-framed paper dialog.
static func paper_raised(pad := 20.0) -> StyleBox:
	return paint("card_raised", _pad(maxf(pad, 22.0)))


## A small stamped label in a state colour: on paper a pastel chip (ink text reads on it), on
## leather a dark one (light text reads on it).
static func pill(color: Color, pad := Vector4(10, 3, 10, 4), on_paper := false) -> StyleBox:
	return paint("chip", Vector4(maxf(pad.x, 9), pad.y + 1, maxf(pad.z, 9), pad.w + 1), pastel(color) if on_paper else color.darkened(0.62))


## A colour softened for tinting cream art (chips, badges): readable ink stays on it.
static func pastel(color: Color) -> Color:
	return color.lerp(Color.WHITE, 0.45)


## A small red count bubble (unread memos, badge counts): a chip lacquered red.
static func bubble() -> StyleBox:
	return paint("chip", Vector4(6, 0, 6, 1), Color("e2412f"))


## A key cap for keyboard-shortcut badges.
static func kbd(pad := Vector4(7, 1, 7, 4)) -> StyleBox:
	return paint("keycap", pad)


## The old paper card: paper.
static func paper_panel(pad := 18.0) -> StyleBox:
	return paper_card(pad)


static func dark_panel(pad := 16.0) -> StyleBox:
	return paint("panel_dark", _pad(maxf(pad, 14.0)))


## The HUD's bottom console: a lacquer slab with a brass rail, flush with the screen's bottom edge.
static func console_panel() -> StyleBox:
	var sb := paint("console", Vector4(16, 14, 16, 8))
	sb.expand_margin_bottom = 6  # its bottom outline sits under the screen's edge
	return sb


## The HUD's slim top bar: lacquer with a brass rail along the bottom.
static func topbar_panel() -> StyleBox:
	var sb := paint("topbar", Vector4(14, 3, 12, 9))
	sb.expand_margin_top = 4
	return sb


## A sunken well (the site plan, the tray).
static func well_panel(pad := 16.0) -> StyleBox:
	return paint("well", _pad(pad))


## A brass-framed lacquer name plate (the branch plate).
static func plate_panel() -> StyleBox:
	return paint("plate", Vector4(26, 5, 26, 6))


## A flat box: only for invisible spacers, hit areas and functional overlays (meters drawn in
## code, scrims). Every visible frame comes from the painted kit (paint()).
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


## Kept for old callers: the pink slip's buttons are the kit's now.
static func retro_box(_bg := Color("c3bcb4"), pad := Vector4(8, 6, 8, 6), pressed := false) -> StyleBox:
	return paint("btn_secondary_pressed" if pressed else "btn_secondary", pad)


## Format 12345 as "12,345".
static func num(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if n < 0 else "") + s + out


## Rasterize a small SVG at 2x with a half-size override (kept for older callers).
static func svg_icon(svg: String) -> Texture2D:
	if _textures.has(svg):
		return _textures[svg]
	var img := Image.new()
	img.load_svg_from_string(svg, 2.0)
	var it := ImageTexture.create_from_image(img)
	it.set_size_override(img.get_size() / 2)
	_textures[svg] = it
	return it


## A checklist box: the painted paper box, ticked in red ink or open. (light is kept for old
## callers: the box is paper on every surface.)
static func check(done: bool, _light := false) -> Texture2D:
	return paint_tex("check_on" if done else "check_off")


## Text colour for a state: "good", "warn", "bad", "accent", "info", "muted", else the text colour;
## on_paper: the ink versions.
static func state_color(state: String, on_paper := false) -> Color:
	match state:
		"good":
			return INK_GOOD if on_paper else GOOD
		"warn":
			return INK_WARN if on_paper else WARN
		"bad":
			return INK_BAD if on_paper else BAD
		"accent":
			return LAVA_LO if on_paper else LAVA_HI
		"info":
			return Color("1d6f99") if on_paper else INFO
		"muted":
			return INK_3 if on_paper else TEXT_3
	return INK if on_paper else TEXT


## A colour picked for leather, as it should read on paper: the states turn to their ink versions,
## cream text to ink; anything else stays.
static func ink_of(color: Color) -> Color:
	match color:
		GOOD:
			return INK_GOOD
		WARN:
			return INK_WARN
		BAD:
			return INK_BAD
		TEXT, GOLD:
			return INK
		TEXT_2:
			return INK_2
		TEXT_3:
			return INK_3
		LAVA_HI:
			return LAVA_LO
		INFO:
			return Color("1d6f99")
	return color


static func _build(on_paper: bool) -> Theme:
	var t := Theme.new()
	t.default_font = font(500)
	t.default_font_size = 19
	# Text on this surface: main, secondary, muted; states.
	var fg := INK if on_paper else TEXT
	var fg2 := INK_2 if on_paper else TEXT_2
	var fg3 := INK_3 if on_paper else TEXT_3
	var shadow := Color(0, 0, 0, 0) if on_paper else Color("1a0406", 0.55)

	# Labels
	t.set_color("font_color", "Label", fg)
	t.set_color("font_outline_color", "Label", BG)
	t.set_color("font_shadow_color", "Label", Color(0, 0, 0, 0))
	_label(t, "Title", font("title"), 30, fg, shadow)
	_label(t, "TitleLight", font("title"), 30, TEXT)
	t.set_color("font_outline_color", "TitleLight", Color("2a1210"))
	t.set_constant("outline_size", "TitleLight", 9)
	_label(t, "Heading", font("heading"), 22, fg, shadow)
	_label(t, "Value", font("title"), 24, fg, shadow)
	_label(t, "Caption", font("caps"), 13, fg3)
	_label(t, "Small", font(500), 16, fg2)
	_label(t, "Body", font(500), 18, fg)
	_label(t, "Bold", font(700), 18, fg)
	_label(t, "Mono", font("mono"), 15, fg2)
	_label(t, "KbdText", font(800), 13, INK)
	_label(t, "TextGood", font(700), 16, INK_GOOD if on_paper else GOOD)
	_label(t, "TextWarn", font(700), 16, INK_WARN if on_paper else WARN)
	_label(t, "TextBad", font(700), 16, INK_BAD if on_paper else BAD)
	_label(t, "TextAccent", font(700), 16, LAVA_LO if on_paper else LAVA_HI)
	_label(t, "TextMuted", font(600), 16, fg3)
	_label(t, "PillText", font(800), 14, fg2)
	_label(t, "RetroText", font(600), 16, INK)
	# On document pages.
	_label(t, "DocTitle", font("title"), 40, DOC_INK)
	_label(t, "DocHeading", font("heading"), 19, DOC_INK)
	_label(t, "DocBody", font(500), 17, DOC_INK)
	_label(t, "DocMuted", font(500), 14, DOC_MUTED)
	_label(t, "DocValue", font("title"), 30, DOC_INK)
	t.set_color("default_color", "RichTextLabel", fg)
	t.set_font("normal_font", "RichTextLabel", font(500))
	t.set_font("bold_font", "RichTextLabel", font(800))

	# Panels: the surface's own in this theme (leather, or paper in the paper theme).
	var panel := paint("card", _pad(18)) if on_paper else paint("panel_dark", _pad(20))
	t.set_stylebox("panel", "PanelContainer", panel)
	t.set_stylebox("panel", "Panel", panel)
	_variation(t, "Card", "PanelContainer")
	t.set_stylebox("panel", "Card", panel)
	_variation(t, "CardRaised", "PanelContainer")
	t.set_stylebox("panel", "CardRaised", paint("card_raised", _pad(26)) if on_paper else paint("panel_dark", _pad(24)))
	_variation(t, "PanelDark", "PanelContainer")
	t.set_stylebox("panel", "PanelDark", paint("panel_dark", _pad(16)))
	_variation(t, "Ribbon", "PanelContainer")
	t.set_stylebox("panel", "Ribbon", paint("ribbon", Vector4(96, 14, 96, 18)))
	_variation(t, "Chip", "PanelContainer")
	t.set_stylebox("panel", "Chip", pill(PAPER, Vector4(10, 3, 12, 3), true) if on_paper else pill(SURFACE_3, Vector4(10, 3, 12, 3)))
	_variation(t, "DocPage", "PanelContainer")
	t.set_stylebox("panel", "DocPage", paint("page", Vector4(48, 44, 48, 40)))
	_variation(t, "DocKpi", "PanelContainer")
	t.set_stylebox("panel", "DocKpi", paint("tile", Vector4(16, 12, 16, 12)))
	_variation(t, "Kpi", "PanelContainer")
	var kpi := StyleBoxEmpty.new()
	kpi.content_margin_left = 6
	kpi.content_margin_right = 10
	kpi.content_margin_top = 2
	kpi.content_margin_bottom = 2
	t.set_stylebox("panel", "Kpi", kpi)
	_variation(t, "Pill", "PanelContainer")
	t.set_stylebox("panel", "Pill", pill(PAPER_DARK, Vector4(10, 3, 10, 4), true) if on_paper else pill(SURFACE_3))
	for p: Array in [["PillGood", GOOD], ["PillWarn", WARN], ["PillBad", BAD], ["PillAccent", LAVA_HI], ["PillInfo", INFO]]:
		_variation(t, p[0], "PanelContainer")
		t.set_stylebox("panel", p[0], pill(p[1], Vector4(10, 3, 10, 4), on_paper))
	_variation(t, "Toast", "PanelContainer")
	t.set_stylebox("panel", "Toast", paint("memo", Vector4(40, 12, 18, 10)) if on_paper else paint("panel_dark", _pad(14)))
	_variation(t, "Avatar", "PanelContainer")
	t.set_stylebox("panel", "Avatar", flat(SURFACE_3, Color(0, 0, 0, 0), 0, 999, Vector4.ZERO))
	_variation(t, "Kbd", "PanelContainer")
	t.set_stylebox("panel", "Kbd", kbd())
	_variation(t, "Well", "PanelContainer")
	t.set_stylebox("panel", "Well", paint("well", _pad(14)))
	_variation(t, "Tooltip", "PanelContainer")
	t.set_stylebox("panel", "Tooltip", paint_float("tooltip", Vector4(18, 14, 18, 16)))  # paint-float: a soft shadow under it
	_variation(t, "DialogRetro", "PanelContainer")
	t.set_stylebox("panel", "DialogRetro", paint("card_raised", _pad(20)))
	_variation(t, "DialogRetroTitle", "PanelContainer")
	t.set_stylebox("panel", "DialogRetroTitle", paint("plate", Vector4(28, 6, 28, 8)))

	# Buttons: painted, every state. Pressed text sinks a pixel.
	_painted(t, "Button", "btn_secondary", Vector4(20, 8, 20, 10), TEXT, Color(TEXT, 0.5))
	t.set_font("font", "Button", font(700))
	t.set_font_size("font_size", "Button", 19)
	t.set_color("icon_normal_color", "Button", Color.WHITE)
	t.set_constant("h_separation", "Button", 10)
	t.set_color("font_outline_color", "Button", Color("2a1210", 0.6))
	for v in ["BigButton", "PrimaryButton"]:
		_variation(t, v, "Button")
		_painted(t, v, "btn_primary", Vector4(26, 10, 26, 12), Color("fff4e2"), Color(TEXT, 0.55))
		t.set_constant("outline_size", v, 4)
	t.set_font("font", "BigButton", font("title"))
	t.set_font_size("font_size", "BigButton", 25)
	t.set_font("font", "PrimaryButton", font(800))
	_variation(t, "GhostButton", "Button")
	_painted(t, "GhostButton", "btn_ghost", Vector4(18, 7, 18, 9), fg, Color(fg3, 0.6))
	t.set_font("font", "GhostButton", font(700))
	_variation(t, "DangerButton", "Button")
	_painted(t, "DangerButton", "btn_danger", Vector4(18, 7, 18, 9), Color("ffd9cf"), Color(TEXT, 0.5))
	# List rows and close crosses: nothing until hovered, then a soft plate.
	_variation(t, "RowButton", "Button")
	var row_hover := paint("chip", Vector4(8, 4, 8, 4), Color(PAPER_DARK, 0.9)) if on_paper else paint("nav_off", Vector4(8, 4, 8, 4), Color(1, 1, 1, 0.55))
	var row_down := paint("chip", Vector4(8, 4, 8, 4), Color(pastel(LAVA_HI), 0.9)) if on_paper else paint("nav_on", Vector4(8, 4, 8, 4), Color(1, 1, 1, 0.7))
	_buttons(t, "RowButton", _empty(Vector4(8, 4, 8, 4)), row_hover, row_down, _empty(Vector4(8, 4, 8, 4)), fg2, fg3)
	t.set_color("font_hover_color", "RowButton", fg)
	t.set_font("font", "RowButton", font(700))
	# Tabs and nav entries: lacquer plates; the selected one is red with an ember glow.
	for v in ["NavButton", "TabButton", "ConsoleTab"]:
		_variation(t, v, "Button")
		var pad := Vector4(16, 6, 16, 8)
		_buttons(t, v, paint("nav_off", pad), paint("nav_off_hover", pad), paint("nav_on", pad), paint("nav_off_disabled", pad), TEXT_2, Color(TEXT_2, 0.45))
		t.set_stylebox("hover_pressed", v, paint("nav_on_hover", pad))
		t.set_color("font_hover_color", v, TEXT)
		t.set_color("font_pressed_color", v, Color("fff4e2"))
		t.set_color("font_hover_pressed_color", v, Color("fff4e2"))
		t.set_font("font", v, font(800))
	t.set_font_size("font_size", "TabButton", 19)
	t.set_font_size("font_size", "ConsoleTab", 16)
	t.set_font_size("font_size", "NavButton", 17)
	# Tool cards: paper tiles in the paper theme (the console's tray: CommandButton is paper), the
	# selected one wearing the gold frame and its ember glow; on leather, leather tiles.
	_variation(t, "ToolCard", "Button")
	var tp := Vector4(8, 8, 8, 8)
	if on_paper:
		_buttons(t, "ToolCard", paint("tile", tp), paint("tile_hover", tp), paint("tile_on", tp), paint("tile_disabled", tp), INK, INK_3)
		t.set_stylebox("hover_pressed", "ToolCard", paint("tile_on_hover", tp))
	else:
		var lp := Vector4(12, 10, 12, 10)
		_buttons(t, "ToolCard", paint("panel_dark", lp), paint("panel_dark", lp, Color(1.18, 1.1, 1.05)), paint("panel_dark", lp, Color(1.45, 1.05, 0.8)),
			paint("panel_dark", lp, Color(0.7, 0.62, 0.62, 0.8)), TEXT, TEXT_3)
	# Segmented controls (game speed, small choices): small plates.
	_variation(t, "Segment", "Button")
	var sp := Vector4(8, 2, 8, 4)
	_buttons(t, "Segment", paint("nav_off", sp), paint("nav_off_hover", sp), paint("nav_on", sp), paint("nav_off_disabled", sp), TEXT_2, Color(TEXT_2, 0.45))
	t.set_color("font_pressed_color", "Segment", Color("fff4e2"))
	t.set_color("font_hover_pressed_color", "Segment", Color("fff4e2"))
	t.set_font("font", "Segment", font("tnum"))
	t.set_font_size("font_size", "Segment", 14)
	# Square lacquer buttons (help, pause, the fax).
	_variation(t, "IconButton", "Button")
	_painted(t, "IconButton", "icon_btn", Vector4(6, 4, 6, 6), TEXT, TEXT_3)
	t.set_font("font", "IconButton", font("title"))
	t.set_font_size("font_size", "IconButton", 18)
	_variation(t, "ButtonRetro", "Button")
	_painted(t, "ButtonRetro", "btn_secondary", Vector4(20, 5, 20, 7), TEXT, TEXT_3)
	t.set_font("font", "ButtonRetro", font(800))
	t.set_font_size("font_size", "ButtonRetro", 16)
	# Drop-downs: a lacquer button with a brass chevron; the list is leather.
	_painted(t, "OptionButton", "btn_secondary", Vector4(18, 7, 40, 9), TEXT, TEXT_3)
	t.set_icon("arrow", "OptionButton", paint_tex("chevron"))
	t.set_constant("arrow_margin", "OptionButton", 14)
	t.set_stylebox("panel", "PopupMenu", paint("panel_dark", _pad(12)))
	t.set_stylebox("hover", "PopupMenu", paint("nav_on", Vector4(8, 4, 8, 4)))
	t.set_color("font_color", "PopupMenu", TEXT)
	t.set_color("font_hover_color", "PopupMenu", Color("fff4e2"))
	t.set_font("font", "PopupMenu", font(700))

	# Bars: a brass-rimmed groove and a glossy fill (tinted: green by default).
	t.set_stylebox("background", "ProgressBar", bar_track())
	t.set_stylebox("fill", "ProgressBar", bar_fill(GOOD))
	t.set_font_size("font_size", "ProgressBar", 14)

	# Inputs: sunken paper fields, ink text.
	var edit := paint("input", Vector4(14, 8, 14, 9))
	var edit_focus := paint("input", Vector4(14, 8, 14, 9), Color("fff3dc"))
	for type_name in ["LineEdit", "TextEdit"]:
		t.set_stylebox("normal", type_name, edit)
		t.set_stylebox("focus", type_name, edit_focus)
		t.set_stylebox("read_only", type_name, edit)
		t.set_color("font_color", type_name, INK)
		t.set_color("font_placeholder_color", type_name, INK_3)
		t.set_color("caret_color", type_name, DEEP_RED)
		t.set_color("selection_color", type_name, Color(LAVA_HI, 0.35))
		t.set_font_size("font_size", type_name, 20)

	# Check boxes and check buttons: the paper box, ticked in red ink.
	var on := check(true)
	var off := check(false)
	for type_name in ["CheckBox", "CheckButton"]:
		for k in ["checked", "checked_disabled", "on", "on_disabled"]:
			t.set_icon(k, type_name, on)
		for k in ["unchecked", "unchecked_disabled", "off", "off_disabled"]:
			t.set_icon(k, type_name, off)
		var empty := _empty(Vector4(4, 2, 4, 2))
		for s in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
			t.set_stylebox(s, type_name, empty)
		for c in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
			t.set_color(c, type_name, fg)
		t.set_font_size("font_size", type_name, 18)
		t.set_constant("h_separation", type_name, 10)

	# Sliders: the groove, a lava fill and the brass knob.
	t.set_stylebox("slider", "HSlider", bar_track())
	t.set_stylebox("grabber_area", "HSlider", bar_fill(LAVA_HI))
	t.set_stylebox("grabber_area_highlight", "HSlider", bar_fill(LAVA_HI))
	var knob := paint_tex("knob")
	t.set_icon("grabber", "HSlider", knob)
	t.set_icon("grabber_highlight", "HSlider", knob)

	# Scroll bars: a brass grabber in a faint groove.
	var groove := flat(Color(BG, 0.35), Color(0, 0, 0, 0), 0, 999, Vector4(4, 4, 4, 4))
	for sb_type in ["VScrollBar", "HScrollBar"]:
		t.set_stylebox("scroll", sb_type, groove)
		t.set_stylebox("grabber", sb_type, paint("scroll_grabber", Vector4(5, 10, 5, 10)))
		t.set_stylebox("grabber_highlight", sb_type, paint("scroll_grabber", Vector4(5, 10, 5, 10), Color(1.15, 1.1, 1.0)))
		t.set_stylebox("grabber_pressed", sb_type, paint("scroll_grabber", Vector4(5, 10, 5, 10), Color(0.85, 0.85, 0.85)))

	var rule := StyleBoxLine.new()
	rule.color = Color(TAN, 0.8) if on_paper else Color(LINE, 0.8)
	rule.thickness = 2
	t.set_stylebox("separator", "HSeparator", rule)
	t.set_constant("separation", "HSeparator", 8)

	t.set_stylebox("panel", "TooltipPanel", paint("tooltip", Vector4(14, 10, 14, 12)))
	t.set_color("font_color", "TooltipLabel", INK)
	t.set_font("font", "TooltipLabel", font(600))
	return t


## The progress bar's groove.
static func bar_track() -> StyleBox:
	return paint("bar_track", Vector4(4, 4, 4, 4))


## A glossy bar fill in a colour, inset into the groove.
static func bar_fill(color: Color) -> StyleBoxTexture:
	var sb := paint("bar_fill", Vector4(2, 2, 2, 2), color.lightened(0.08))
	sb.expand_margin_left = -2
	sb.expand_margin_right = -2
	sb.expand_margin_top = -2
	sb.expand_margin_bottom = -2
	return sb


static func _empty(pad: Vector4) -> StyleBoxEmpty:
	var sb := StyleBoxEmpty.new()
	sb.content_margin_left = pad.x
	sb.content_margin_top = pad.y
	sb.content_margin_right = pad.z
	sb.content_margin_bottom = pad.w
	return sb


static func _label(t: Theme, variation: String, f: Font, size: int, color: Color, shadow := Color(0, 0, 0, 0)) -> void:
	_variation(t, variation, "Label")
	t.set_font("font", variation, f)
	t.set_font_size("font_size", variation, size)
	t.set_color("font_color", variation, color)
	if shadow.a > 0.0:
		t.set_color("font_shadow_color", variation, shadow)
		t.set_constant("shadow_offset_x", variation, 0)
		t.set_constant("shadow_offset_y", variation, 2)


## A button type from a kit piece and its derived states (<piece>_hover / _pressed / _disabled).
static func _painted(t: Theme, type_name: String, piece: String, pad: Vector4, text: Color, text_off: Color) -> void:
	var down := Vector4(pad.x, pad.y + 2, pad.z, maxf(0, pad.w - 2))
	_buttons(t, type_name, paint(piece, pad), paint(piece + "_hover", pad), paint(piece + "_pressed", down), paint(piece + "_disabled", pad), text, text_off)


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
