class_name HellosDoc
extends RefCounted
## HellOS documents: the light pages Head Office sends (the Performance Review after a match or a
## mission, the mission email's changelog), opened in a dark viewer. Builders for the parts:
## the viewer bar (a file name, "Page 1 of 1"), the letterhead, headings, KPI tiles, the rubber
## stamp, the signature line, checklist rows and the "What's new in this release" changelog.
## Pages use the theme's Doc* variations (DocPage, DocTitle, DocHeading, DocBody, DocMuted,
## DocValue, DocKpi), so they restyle with UiTheme.

const STAMP_RED := Color("c8281e")


## A light document page.
static func page(pad := 40.0) -> PanelContainer:
	var p := PanelContainer.new()
	p.theme_type_variation = "DocPage"
	var sb := (UiTheme.get_theme().get_stylebox("panel", "DocPage") as StyleBoxFlat).duplicate() as StyleBoxFlat
	sb.content_margin_left = pad
	sb.content_margin_right = pad
	sb.content_margin_top = pad * 0.8
	sb.content_margin_bottom = pad * 0.8
	p.add_theme_stylebox_override("panel", sb)
	return p


## The viewer's bar over a page: a file icon and name, the page count, the zoom.
static func viewer_bar(file_name: String) -> Control:
	var bar := PanelContainer.new()
	bar.add_theme_stylebox_override("panel", UiTheme.flat(UiTheme.SURFACE_2, UiTheme.LINE_2, 1, 12, Vector4(14, 7, 14, 7)))
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 10)
	bar.add_child(hb)
	var ic := TextureRect.new()
	ic.texture = UiTheme.hellos("document") if UiTheme.hellos("document") else UiTheme.hellos("app_handbook")
	ic.custom_minimum_size = Vector2(22, 22)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	hb.add_child(ic)
	var name_l := Label.new()
	name_l.theme_type_variation = "Bold"
	name_l.text = file_name
	name_l.add_theme_font_size_override("font_size", 15)
	name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(name_l)
	for t in ["Page 1 of 1", "100%", "Read-only"]:
		var l := Label.new()
		l.theme_type_variation = "TextMuted"
		l.text = t
		l.add_theme_font_size_override("font_size", 13)
		hb.add_child(l)
	return bar


## The letterhead: the logo, "HELL, INC. · <department>", and a right-hand caption.
static func letterhead(department: String, right := "") -> Control:
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 10)
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var logo := TextureRect.new()
	logo.texture = UiTheme.hellos("hellos_mark")
	logo.custom_minimum_size = Vector2(26, 26)
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	hb.add_child(logo)
	var l := label("HELL, INC.  ·  " + department.to_upper(), "DocMuted", 12)
	l.add_theme_font_override("font", UiTheme.font("caps"))
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hb.add_child(l)
	if right != "":
		var r := label(right, "DocMuted", 12)
		r.add_theme_font_override("font", UiTheme.font("caps"))
		r.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		hb.add_child(r)
	return hb


static func label(text: String, variation: String, font_size: int = 0, color: Variant = null) -> Label:
	var l := Label.new()
	l.text = text
	l.theme_type_variation = variation
	if font_size > 0:
		l.add_theme_font_size_override("font_size", font_size)
	if color != null:
		l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## A wrapped paragraph of document text.
static func paragraph(text: String, width: float, font_size := 17) -> Label:
	var l := label(text, "DocBody", font_size)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(width, 0)
	return l


## A section heading with a hairline under it.
static func heading(text: String) -> Control:
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 4)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(label(text, "DocHeading", 18))
	vb.add_child(rule())
	return vb


static func rule() -> ColorRect:
	var r := ColorRect.new()
	r.color = UiTheme.DOC_LINE
	r.custom_minimum_size = Vector2(0, 1)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


## A KPI tile: an icon, the number, what it counts.
static func kpi(icon_name: String, caption: String, value: String, width := 190.0) -> Control:
	var p := PanelContainer.new()
	p.theme_type_variation = "DocKpi"
	p.custom_minimum_size = Vector2(width, 0)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 0)
	p.add_child(vb)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 8)
	vb.add_child(top)
	var ic := TextureRect.new()
	ic.texture = UiTheme.icon(icon_name)
	ic.custom_minimum_size = Vector2(24, 24)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	top.add_child(ic)
	var cap := label(caption.to_upper(), "DocMuted", 11)
	cap.add_theme_font_override("font", UiTheme.font("caps"))
	cap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(cap)
	vb.add_child(label(value, "DocValue", 30))
	return p


## A rubber stamp: the text in a red box, tilted (animate its scale to slam it down).
static func stamp(text: String, color := STAMP_RED, tilt_deg := -10.0, font_size := 34) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := UiTheme.flat(Color(color, 0.06), Color(color, 0.85), 4, 10, Vector4(18, 4, 18, 6))
	p.add_theme_stylebox_override("panel", sb)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := label(text, "DocTitle", font_size, color)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	p.add_child(l)
	p.rotation = deg_to_rad(tilt_deg)
	p.resized.connect(func() -> void: p.pivot_offset = p.size * 0.5)
	return p


## The signature line: Lucifer's scrawl over a rule, his name and title, and the date.
static func signature(title := "Chief Executive Overlord") -> Control:
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 30)
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sig := VBoxContainer.new()
	sig.add_theme_constant_override("separation", 0)
	hb.add_child(sig)
	var scrawl := TextureRect.new()
	scrawl.texture = UiTheme.hellos("signature")
	scrawl.custom_minimum_size = Vector2(220, 64)
	scrawl.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	scrawl.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	scrawl.modulate = Color("1d1414")
	scrawl.rotation = deg_to_rad(-3.0)
	sig.add_child(scrawl)
	var line := ColorRect.new()
	line.color = UiTheme.DOC_MUTED
	line.custom_minimum_size = Vector2(240, 1)
	sig.add_child(line)
	sig.add_child(label("Lucifer M.  ·  " + title, "DocMuted", 13))
	var date := VBoxContainer.new()
	date.alignment = BoxContainer.ALIGNMENT_END
	hb.add_child(date)
	var now := Time.get_date_dict_from_system()
	date.add_child(label("%04d-%02d-%02d" % [int(now.get("year", 2026)), int(now.get("month", 1)), int(now.get("day", 1))], "DocBody", 15))
	var dl := ColorRect.new()
	dl.color = UiTheme.DOC_MUTED
	dl.custom_minimum_size = Vector2(130, 1)
	date.add_child(dl)
	date.add_child(label("Date (Hell Standard Time)", "DocMuted", 13))
	return hb


## A checklist row on a page: a box (ticked or not) or a star (bonus), and the text.
static func check_row(text: String, done: bool, bonus: bool, width: float) -> Control:
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 10)
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ic := TextureRect.new()
	ic.texture = CampaignArt.tex("star" if done else "star_empty") if bonus else UiTheme.check(done, true)
	ic.custom_minimum_size = Vector2(22, 22)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	hb.add_child(ic)
	var l := label(text, "DocBody", 16, UiTheme.DOC_INK if done or not bonus else UiTheme.DOC_MUTED)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(width - 32, 0)
	hb.add_child(l)
	return hb


## "What's new in this release": what mission n introduces as a changelog, one row per thing
## (a NEW tag, its icon, name and what it is), on a dark or light ground. Null when nothing is new.
static func changelog(n: int, heading_text: String, width: float, dark := true) -> Control:
	var items := Campaign.new_items(n)
	if items.is_empty():
		return null
	var box := PanelContainer.new()
	box.name = "NewStrip"
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if dark:
		box.add_theme_stylebox_override("panel", UiTheme.flat(UiTheme.SURFACE, UiTheme.LINE, 1, 14, Vector4(16, 12, 16, 14)))
	else:
		box.add_theme_stylebox_override("panel", UiTheme.flat(UiTheme.DOC_TILE, Color(0, 0, 0, 0), 0, 12, Vector4(16, 12, 16, 14)))
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	box.add_child(vb)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	vb.add_child(head)
	var title := label(heading_text, "Heading" if dark else "DocHeading", 18)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	var ver := label("v%d.0" % n, "PillText" if dark else "DocMuted", 12)
	ver.add_theme_stylebox_override("normal", UiTheme.pill(UiTheme.LAVA_HI if dark else STAMP_RED, Vector4(8, 0, 8, 1)))
	if dark:
		ver.add_theme_color_override("font_color", UiTheme.LAVA_HI)
	else:
		ver.add_theme_color_override("font_color", STAMP_RED)
	head.add_child(ver)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 20)
	grid.add_theme_constant_override("v_separation", 10)
	vb.add_child(grid)
	var col_w := (width - 52.0) / 2.0
	for item in items:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		row.custom_minimum_size = Vector2(col_w, 0)
		var tag := label("NEW", "PillText", 10)
		tag.add_theme_color_override("font_color", Color.WHITE)
		tag.add_theme_stylebox_override("normal", UiTheme.flat(UiTheme.LAVA, Color(0, 0, 0, 0), 0, 6, Vector4(6, 1, 6, 2)))
		tag.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		row.add_child(tag)
		var tex: Texture2D = item["icon"]
		if tex:
			var pic := TextureRect.new()
			pic.texture = tex
			pic.custom_minimum_size = Vector2(32, 32)
			pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			pic.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
			row.add_child(pic)
		var text := VBoxContainer.new()
		text.add_theme_constant_override("separation", -1)
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(text)
		text.add_child(label(String(item["name"]), "Bold" if dark else "DocHeading", 16))
		var cap: String = String(item["blurb"]) if String(item["blurb"]) != "" else String(CampaignArt.CATEGORY_CAPTION.get(String(item["cat"]), ""))
		if cap != "":
			var c := label(cap, "TextMuted" if dark else "DocMuted", 13)
			c.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			c.custom_minimum_size = Vector2(col_w - 90, 0)
			text.add_child(c)
		grid.add_child(row)
	return box
