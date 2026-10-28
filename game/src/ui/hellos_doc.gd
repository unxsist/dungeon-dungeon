class_name HellosDoc
extends RefCounted
## Head Office's paperwork, painted (the kit's docs_* pieces): the
## letterhead page with its oxblood band and brass crest (the Performance Review, the briefing
## letter), the desk blotter it lies on, the manila folder, the clipboard, the instant photo with a
## strip of tape, rubber stamps (VICTORY, DEFEAT, CONFIDENTIAL, PROMOTED, ... and the A-F grades)
## that slam on, KPI index cards, Lucifer's signature, checklist rows and the "What's new" memo.
## Everything on paper reads in ink (UiTheme.paper); the labels use the Doc* variations.

const STAMP_RED := Color("c8281e")
const STAMP_GREEN := Color("2e7d32")
## The letterhead band's height in UI units (docs_letterhead's top slice): letterhead() fills it.
const BAND_H := 54.0
## Words with a painted rubber stamp (docs_stamp_<word>, stamp_<word>).
const STAMPS := {"VICTORY": "docs_stamp_victory", "VICTORY!": "docs_stamp_victory", "DEFEAT": "docs_stamp_defeat",
	"CONFIDENTIAL": "docs_stamp_confidential", "PROMOTED": "docs_stamp_promoted", "TERMINATED": "docs_stamp_terminated",
	"APPROVED": "stamp_approved", "DENIED": "stamp_denied"}
## The instant photo's window (docs_photo): insets as fractions of its size (left, top, right, bottom).
const PHOTO_WINDOW := Vector4(0.069, 0.062, 0.064, 0.188)


## A letterhead page: cream paper under an oxblood band (put letterhead() first: it fills the
## band). pad: the side padding.
static func page(pad := 40.0) -> PanelContainer:
	var p := PanelContainer.new()
	p.theme_type_variation = "DocPage"
	p.add_theme_stylebox_override("panel", UiTheme.paint("docs_letterhead", Vector4(pad, 2, pad, pad * 0.8)))
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiTheme.paper(p)
	return p


## A plain sheet of paper (no band): a page clipped to a clipboard, a letter in a folder.
static func sheet(pad := 26.0) -> PanelContainer:
	var p := PanelContainer.new()
	# (Below the sheet's red rule along its top.)
	p.add_theme_stylebox_override("panel", UiTheme.paint("page", Vector4(pad, pad + 22.0, pad, pad)))
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiTheme.paper(p)
	return p


## The desk the paperwork lies on: an oxblood leather blotter with brass corners.
static func blotter(pad := 44.0) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UiTheme.paint("docs_blotter", Vector4(pad, pad, pad, pad)))
	return p


## A manila folder; its first child row sits on the tab (folder_tab()).
static func folder(pad := 24.0) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UiTheme.paint("docs_folder", Vector4(pad, 10, pad, pad)))
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiTheme.paper(p)
	return p


## The words on a folder's tab (the first row in a folder()).
static func folder_tab(text: String) -> Control:
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", 22)
	m.add_theme_constant_override("margin_bottom", 6)
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := label(text, "DocHeading", 20, UiTheme.INK_2)
	m.add_child(l)
	return m


## A clipboard: the lacquer board with the brass clip over its top edge, holding a sheet. Returns
## the board; add the sheet's content to the VBox it returns in `content`.
static func clipboard(width: float) -> Dictionary:
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", -34)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var clip := picture(UiTheme.paint_tex("docs_clip"), Vector2(150, 58))
	clip.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	clip.z_index = 1
	var board := PanelContainer.new()
	board.add_theme_stylebox_override("panel", UiTheme.paint("docs_clipboard", Vector4(16, 26, 16, 18)))
	board.custom_minimum_size = Vector2(width, 0)
	board.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(clip)
	root.add_child(board)
	var paper := sheet(24)
	board.add_child(paper)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	paper.add_child(vb)
	return {"root": root, "content": vb}


## An instant photo of a picture, side px square, with an ink caption under it, tilted; prop
## "tape" (a strip over its top edge), "pin" (a red push pin), "clip" (a paper clip) or "".
static func photo(tex: Texture2D, side: float, caption: String, tilt_deg: float, prop := "tape") -> Control:
	var w := side / (1.0 - PHOTO_WINDOW.x - PHOTO_WINDOW.z)
	var h := side / (1.0 - PHOTO_WINDOW.y - PHOTO_WINDOW.w)
	var box := Control.new()
	box.custom_minimum_size = Vector2(w, h)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var pic := TextureRect.new()
	pic.texture = tex
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	pic.clip_contents = true
	pic.position = Vector2(w * PHOTO_WINDOW.x, h * PHOTO_WINDOW.y) - Vector2(2, 2)
	pic.size = Vector2(side, side) + Vector2(4, 4)
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(pic)
	var frame := picture(UiTheme.paint_tex("docs_photo"), Vector2(w, h))
	frame.stretch_mode = TextureRect.STRETCH_SCALE
	frame.size = Vector2(w, h)
	box.add_child(frame)
	if caption != "":
		var l := label(caption, "DocHeading", int(clampf(side * 0.075, 16, 26)), UiTheme.INK_2)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		l.position = Vector2(0, h * (1.0 - PHOTO_WINDOW.w))
		l.size = Vector2(w, h * PHOTO_WINDOW.w)
		l.clip_text = true
		box.add_child(l)
	_prop(box, prop, Vector2(w, h))
	box.pivot_offset = Vector2(w, h) / 2.0
	box.rotation = deg_to_rad(tilt_deg)
	return box


## A picture hung at pos (px size, tilted) off a zero-size spot: add it first to a container to lay a
## paper clip or a pin over its edge without the container laying it out.
static func hang(tex: Texture2D, px: Vector2, pos: Vector2, tilt_deg := 0.0) -> Control:
	var spot := Control.new()
	spot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spot.custom_minimum_size = Vector2.ZERO
	var pic := picture(tex, px)
	pic.size = px
	pic.position = pos
	pic.rotation = deg_to_rad(tilt_deg)
	pic.z_index = 1
	spot.add_child(pic)
	return spot


## Put an office prop over a control's top edge: "tape", "pin", "clip" or "" (nothing).
static func _prop(box: Control, prop: String, size: Vector2) -> void:
	match prop:
		"tape":
			var t := picture(UiTheme.paint_tex("docs_tape"), Vector2(size.x * 0.46, size.x * 0.46 * 0.3))
			t.size = t.custom_minimum_size
			t.position = Vector2((size.x - t.size.x) / 2.0, -t.size.y * 0.45)
			t.rotation = deg_to_rad(-3.0)
			box.add_child(t)
		"pin":
			var pin := picture(UiTheme.paint_tex("pin"), Vector2(34, 52))
			pin.size = pin.custom_minimum_size
			pin.position = Vector2(size.x / 2.0 - 17, -30)
			box.add_child(pin)
		"clip":
			var c := picture(UiTheme.paint_tex("paperclip"), Vector2(30, 72))
			c.size = c.custom_minimum_size
			c.position = Vector2(size.x * 0.68, -30)
			box.add_child(c)


## The letterhead in the page's band: the brass crest, HELL, INC. and the department in cream, and a
## right-hand caption.
static func letterhead(department: String, right := "") -> Control:
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 12)
	hb.custom_minimum_size = Vector2(0, BAND_H)
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var crest := picture(UiTheme.paint_tex("docs_crest"), Vector2(46, 46))
	crest.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hb.add_child(crest)
	var name_l := label("HELL, INC.", "Title", 26, UiTheme.TEXT)
	name_l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hb.add_child(name_l)
	var dept := label("·  " + department.to_upper(), "Caption", 13, UiTheme.GOLD)
	dept.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dept.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hb.add_child(dept)
	if right != "":
		var r := label(right.to_upper(), "Caption", 13, UiTheme.TEXT_2)
		r.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		hb.add_child(r)
	return hb


## Kept for old callers: the file name a document had in the HellOS viewer, now a plain caption.
static func viewer_bar(file_name: String) -> Control:
	var l := label(file_name, "Caption", 12, UiTheme.TEXT_3)
	l.visible = false
	return l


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


static func picture(t: Texture2D, px: Vector2) -> TextureRect:
	var r := TextureRect.new()
	r.texture = t
	r.custom_minimum_size = px
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


## A wrapped paragraph of document text.
static func paragraph(text: String, width: float, font_size := 18) -> Label:
	var l := label(text, "DocBody", font_size)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(width, 0)
	return l


## A section heading in the display face with a brass hairline under it.
static func heading(text: String, font_size := 22) -> Control:
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 2)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(label(text, "DocTitle", font_size, UiTheme.INK))
	vb.add_child(rule())
	return vb


## A small tracked-caps overline in ink red ("PERFORMANCE REVIEW").
static func overline(text: String, color := STAMP_RED) -> Label:
	var l := label(text.to_upper(), "Caption", 13, color)
	return l


static func rule() -> ColorRect:
	var r := ColorRect.new()
	r.color = Color(UiTheme.TAN, 0.9)
	r.custom_minimum_size = Vector2(0, 2)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


## A KPI index card: a painted icon, the number in the display face, what it counts.
static func kpi(icon_name: String, caption: String, value: String, width := 190.0) -> Control:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UiTheme.paint("tooltip", Vector4(16, 12, 16, 14)))
	p.custom_minimum_size = Vector2(width, 0)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 12)
	p.add_child(hb)
	var ic := picture(_kpi_tex(icon_name), Vector2(44, 44))
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hb.add_child(ic)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", -4)
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(vb)
	var cap := label(caption.to_upper(), "Caption", 12, UiTheme.INK_3)
	cap.clip_text = true
	cap.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	vb.add_child(cap)
	vb.add_child(label(value, "DocValue", 34))
	return p


## A KPI's icon: the kit's painted one where there is one (gold, souls, the clock, the Boss, audits),
## else the UI icon.
static func _kpi_tex(icon_name: String) -> Texture2D:
	var painted := {"gold": "kpi_gold", "hourglass": "kpi_clock", "time": "kpi_clock", "audit": "kpi_audit", "heart": "kpi_boss",
		"boss": "kpi_boss", "soul": "kpi_soul", "trophy": "docs_trophy", "score": "docs_trophy"}
	if painted.has(icon_name):
		var t := UiTheme.paint_tex(String(painted[icon_name]))
		if t:
			return t
	return UiTheme.icon(icon_name)


## A rubber stamp: the painted imprint of a known word (STAMPS), else the word in stamp ink,
## tilted. Its Label child keeps the text (tests read it). Animate its scale to slam it down.
static func stamp(text: String, color := STAMP_RED, tilt_deg := -8.0, font_size := 34) -> Control:
	var box := PanelContainer.new()
	box.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var pic := TextureRect.new()
	pic.name = "Imprint"
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(pic)
	var l := label(text, "DocTitle", font_size, color)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	box.add_child(l)
	set_stamp(box, text, color, font_size)
	box.rotation = deg_to_rad(tilt_deg)
	box.resized.connect(func() -> void: box.pivot_offset = box.size * 0.5)
	return box


## Change what a stamp() says.
static func set_stamp(box: Control, text: String, color := STAMP_RED, font_size := 34) -> void:
	var pic := box.get_child(0) as TextureRect
	var l := box.get_child(1) as Label
	l.text = text
	l.add_theme_color_override("font_color", color)
	var piece := String(STAMPS.get(text.to_upper(), ""))
	var tex := UiTheme.paint_tex(piece) if piece != "" else null
	pic.texture = tex
	pic.visible = tex != null
	# The painted word replaces the label (which stays, invisible, for its text).
	l.self_modulate.a = 0.0 if tex else 1.0
	var h := font_size * 2.3
	pic.custom_minimum_size = Vector2(h * tex.get_width() / maxf(1.0, tex.get_height()), h) if tex else Vector2.ZERO


## A grade stamp ("A".."D", "F"): the painted ring with the letter, tilted.
static func grade_stamp(grade: String, px: float) -> Control:
	var t := UiTheme.paint_tex("docs_grade_" + grade.to_lower())
	if t == null:
		return CampaignArt.grade_stamp(grade, px)
	var r := picture(t, Vector2(px, px))
	r.pivot_offset = Vector2(px, px) / 2.0
	r.rotation = deg_to_rad(-10.0)
	return r


## The signature line: Lucifer's scrawl over a rule, his name and title, the date, and the wax seal.
static func signature(title := "Chief Executive Overlord") -> Control:
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 30)
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sig := VBoxContainer.new()
	sig.add_theme_constant_override("separation", 0)
	hb.add_child(sig)
	var scrawl := picture(UiTheme.hellos("signature"), Vector2(230, 66))
	scrawl.modulate = Color("1d1414")
	scrawl.rotation = deg_to_rad(-3.0)
	sig.add_child(scrawl)
	var line := ColorRect.new()
	line.color = UiTheme.INK_3
	line.custom_minimum_size = Vector2(250, 2)
	sig.add_child(line)
	sig.add_child(label("Lucifer M.  ·  " + title, "DocMuted", 14))
	var date := VBoxContainer.new()
	date.alignment = BoxContainer.ALIGNMENT_END
	hb.add_child(date)
	var now := Time.get_date_dict_from_system()
	date.add_child(label("%04d-%02d-%02d" % [int(now.get("year", 2026)), int(now.get("month", 1)), int(now.get("day", 1))], "DocBody", 17))
	var dl := ColorRect.new()
	dl.color = UiTheme.INK_3
	dl.custom_minimum_size = Vector2(140, 2)
	date.add_child(dl)
	date.add_child(label("Date (Hell Standard Time)", "DocMuted", 14))
	var fill := Control.new()
	fill.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(fill)
	var seal := picture(UiTheme.paint_tex("wax_seal"), Vector2(84, 80))
	seal.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	seal.rotation = deg_to_rad(8.0)
	hb.add_child(seal)
	return hb


## A checklist row on paper: the painted box (ticked in red ink or open) or a gold star socket
## (bonus), and the text.
static func check_row(text: String, done: bool, bonus: bool, width: float, font_size := 18) -> Control:
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 10)
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ic := picture(star(done) if bonus else UiTheme.check(done, true), Vector2(28, 28))
	ic.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	hb.add_child(ic)
	var l := label(text, "DocBody", font_size, UiTheme.INK if done or not bonus else UiTheme.INK_2)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(width - 40, 0)
	hb.add_child(l)
	return hb


## The painted star: gold, or its empty socket.
static func star(on: bool) -> Texture2D:
	var t := UiTheme.paint_tex("docs_star_on" if on else "docs_star_off")
	return t if t else CampaignArt.tex("star" if on else "star_empty")


## "What's new": what mission n introduces, as a memo of NEW items (its stamp, a big icon, the name
## and what it is), in columns. On a dark ground it is a memo slip of its own; on paper
## (dark = false) it is a soft band in the page. Null when nothing is new.
static func changelog(n: int, heading_text: String, width: float, dark := true, columns := 2) -> Control:
	var items := Campaign.new_items(n)
	if items.is_empty():
		return null
	var box := PanelContainer.new()
	box.name = "NewStrip"
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if dark:
		box.add_theme_stylebox_override("panel", UiTheme.paint("docs_sticky", Vector4(22, 22, 22, 20)))
	else:
		box.add_theme_stylebox_override("panel", UiTheme.paint("tooltip", Vector4(20, 14, 20, 16)))
	UiTheme.paper(box)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	box.add_child(vb)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	vb.add_child(head)
	var badge := picture(UiTheme.paint_tex("new_badge"), Vector2(46, 45))
	badge.rotation = deg_to_rad(-8.0)
	badge.pivot_offset = Vector2(23, 22)
	head.add_child(badge)
	var title := label(heading_text, "DocTitle", 24)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.custom_minimum_size = Vector2(width - 120, 0)
	head.add_child(title)
	var grid := GridContainer.new()
	grid.columns = columns
	grid.add_theme_constant_override("h_separation", 22)
	grid.add_theme_constant_override("v_separation", 10)
	vb.add_child(grid)
	var col_w := (width - 48.0 - 22.0 * (columns - 1)) / columns
	for item in items:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		row.custom_minimum_size = Vector2(col_w, 0)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var tex: Texture2D = item["icon"]
		var pic := picture(tex, Vector2(48, 48))
		pic.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		row.add_child(pic)
		var text := VBoxContainer.new()
		text.add_theme_constant_override("separation", -2)
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(text)
		text.add_child(label(String(item["name"]), "DocHeading", 19))
		var cap: String = String(item["blurb"]) if String(item["blurb"]) != "" else String(CampaignArt.CATEGORY_CAPTION.get(String(item["cat"]), ""))
		if cap != "":
			var c := label(cap, "DocMuted", 15)
			c.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			c.custom_minimum_size = Vector2(col_w - 62, 0)
			text.add_child(c)
		grid.add_child(row)
	return box


## Scale a modal's root control down to fit its parent's rect (UI scale 1.25 leaves fewer design
## units), never up; centred. Call from the modal's resized signal / after building.
static func fit(root: Control, parent_size: Vector2, margin := 24.0) -> void:
	var want := root.get_combined_minimum_size()
	if want.x <= 0.0 or want.y <= 0.0:
		return
	var k := minf(1.0, minf((parent_size.x - margin * 2.0) / want.x, (parent_size.y - margin * 2.0) / want.y))
	root.size = want
	root.pivot_offset = want / 2.0
	root.position = (parent_size - want) / 2.0
	root.set_meta("fit_scale", k)
	root.scale = Vector2(k, k)
	# Fit again when the content changes size (a list filled later, a page swapped).
	if not root.has_meta("fit_hooked"):
		root.set_meta("fit_hooked", true)
		root.minimum_size_changed.connect(func() -> void:
			var parent := root.get_parent() as Control
			if parent and root.is_visible_in_tree():
				fit.call_deferred(root, parent.size, margin))
