class_name MissionBriefing
extends Control
## The Head Office email that opens a mission (HellOS's mail client): the subject and sender (from
## the memo's TO / FROM / RE), the paragraphs, "What's new in this release" (a changelog of what the
## mission introduces), and two attachments: the site photo (the vignette) and Q3_Objectives.pptx
## (the objectives and stretch goals as a checklist slide); then "Get to work". Pauses single player while open; Head Office reads the memo out meanwhile
## (the mission's say_brief line, as the match's welcome line). Reopened from the mission panel;
## once the mission is under way, leaving for the map asks first (the branch would be abandoned).

signal started
signal back_to_map

var _paused := false
var _card: Control
var _body: VBoxContainer
var _vignette: Control
var _t := 0.0
## The "abandon this mission?" bar (shown by the back button once the mission is under way).
var _abandon: Control


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(UiTheme.BG, 0.82)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	_card = CenterContainer.new()
	_card.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_card)
	visible = false


## Fill in mission n (lv: its parsed level) and show it. in_progress: the mission has been played
## (going back to the map abandons it, so ask first).
func open(n: int, lv: Dictionary, pause_tree: bool, in_progress: bool = false) -> void:
	for c in _card.get_children():
		c.queue_free()
	var m: Dictionary = lv["mission"]
	# The memo's TO / FROM / RE lines become the email's header.
	var paras: Array = lv.get("briefing", [])
	var hdr := {"TO": "Junior Keeper, Branch 666", "FROM": "Head Office", "RE": String(m.get("title", "Mission"))}
	var body: Array[String] = []
	for p: String in paras:
		if p.begins_with("TO:") or p.begins_with("FROM:") or p.begins_with("RE:"):
			for line in p.split("\n"):
				var k := line.get_slice(":", 0).strip_edges()
				if hdr.has(k):
					hdr[k] = line.substr(line.find(":") + 1).strip_edges()
		else:
			body.append(p.replace("\n", " "))

	var window := PanelContainer.new()
	window.add_theme_stylebox_override("panel", UiTheme.raised(0, 20))
	_card.add_child(window)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 0)
	window.add_child(vb)
	_body = vb
	# The mail client's toolbar.
	var tool := PanelContainer.new()
	var tsb := UiTheme.flat(UiTheme.SURFACE, Color(0, 0, 0, 0), 0, 20, Vector4(24, 10, 24, 10))
	tsb.corner_radius_bottom_left = 0
	tsb.corner_radius_bottom_right = 0
	tool.add_theme_stylebox_override("panel", tsb)
	vb.add_child(tool)
	var tools := HBoxContainer.new()
	tools.add_theme_constant_override("separation", 18)
	tool.add_child(tools)
	tools.add_child(_icon(UiTheme.hellos("hellos_mark"), 22))
	tools.add_child(CampaignArt.label("Hellmail  ›  Inbox  ›  Head Office", "Small", 14))
	var fill := Control.new()
	fill.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tools.add_child(fill)
	for t in ["Reply", "Forward", "Archive"]:
		var l := CampaignArt.label(t, "TextMuted", 14)
		tools.add_child(l)
	var pad := MarginContainer.new()
	for side in ["left", "right"]:
		pad.add_theme_constant_override("margin_" + side, 32)
	pad.add_theme_constant_override("margin_top", 22)
	pad.add_theme_constant_override("margin_bottom", 24)
	vb.add_child(pad)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 14)
	pad.add_child(col)

	# Subject and sender.
	var subj := HBoxContainer.new()
	subj.add_theme_constant_override("separation", 12)
	col.add_child(subj)
	var title := CampaignArt.label(String(m.get("title", "Mission")), "Title", 38)
	subj.add_child(title)
	var conf := CampaignArt.label("Confidential", "TextBad", 12)
	conf.add_theme_stylebox_override("normal", UiTheme.pill(UiTheme.BAD, Vector4(9, 1, 9, 2)))
	conf.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	subj.add_child(conf)
	var where := CampaignArt.label("Mission %d of %d" % [n, Campaign.count()], "PillText", 12)
	where.add_theme_stylebox_override("normal", UiTheme.pill(UiTheme.TEXT_2, Vector4(9, 1, 9, 2)))
	where.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	subj.add_child(where)
	var sender := HBoxContainer.new()
	sender.add_theme_constant_override("separation", 12)
	col.add_child(sender)
	sender.add_child(UiTheme.avatar(UiTheme.hellos("hellos_mark"), Color("4a1612"), 42))
	var from := VBoxContainer.new()
	from.add_theme_constant_override("separation", -2)
	from.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sender.add_child(from)
	var from_row := HBoxContainer.new()
	from_row.add_theme_constant_override("separation", 8)
	from.add_child(from_row)
	from_row.add_child(CampaignArt.label(String(hdr["FROM"]), "Bold", 16))
	from_row.add_child(CampaignArt.label("<orders@hell.inc>", "TextMuted", 14))
	from.add_child(CampaignArt.label("to %s  ·  re: %s" % [hdr["TO"], hdr["RE"]], "TextMuted", 14))
	sender.add_child(CampaignArt.label("%s  ·  2 attachments" % String(m.get("region", "")), "TextMuted", 14))
	var rule := ColorRect.new()
	rule.color = UiTheme.LINE
	rule.custom_minimum_size = Vector2(0, 1)
	col.add_child(rule)

	# The mail on the left; the attachments (the site photo, the objectives deck) on the right.
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 28)
	col.add_child(cols)
	var mail := VBoxContainer.new()
	mail.add_theme_constant_override("separation", 12)
	mail.custom_minimum_size = Vector2(620, 0)
	cols.add_child(mail)
	for p in body:
		var l := CampaignArt.label(p, "Body", 17)
		l.add_theme_color_override("font_color", UiTheme.TEXT_2)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size = Vector2(620, 0)
		mail.add_child(l)
	var strip := HellosDoc.changelog(n, "What's new in this release" if n > 1 else "Your first day: the basics", 620, true)
	if strip:
		mail.add_child(strip)
	var side := VBoxContainer.new()
	side.add_theme_constant_override("separation", 12)
	side.custom_minimum_size = Vector2(380, 0)
	cols.add_child(side)
	_vignette = _attachment_photo(n, m)
	side.add_child(_vignette)
	side.add_child(_deck(lv))

	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_END
	buttons.add_theme_constant_override("separation", 12)
	col.add_child(buttons)
	var back := Button.new()
	back.name = "BackToMap"
	back.text = "Abandon mission" if in_progress else "Back to the map"
	back.theme_type_variation = "GhostButton"
	back.add_theme_font_size_override("font_size", 17)
	back.custom_minimum_size = Vector2(0, 52)
	back.focus_mode = Control.FOCUS_NONE
	back.pressed.connect(func() -> void:
		if in_progress:
			_abandon.visible = true
			return
		_unpause()
		back_to_map.emit())
	buttons.add_child(back)
	var go := Button.new()
	go.text = "Get to work"
	go.icon = UiTheme.hellos("app_continue")
	go.expand_icon = true
	go.add_theme_constant_override("icon_max_width", 26)
	go.theme_type_variation = "PrimaryButton"
	go.add_theme_font_size_override("font_size", 20)
	go.custom_minimum_size = Vector2(240, 52)
	go.focus_mode = Control.FOCUS_NONE
	go.pressed.connect(close)
	buttons.add_child(go)
	_abandon = _abandon_bar()
	col.add_child(_abandon)

	visible = true
	_paused = pause_tree
	if pause_tree:
		get_tree().paused = true
	window.pivot_offset = window.get_combined_minimum_size() / 2.0
	window.scale = Vector2(0.94, 0.94)
	window.modulate.a = 0.0
	var tw := create_tween().set_parallel(true)
	tw.tween_property(window, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(window, "modulate:a", 1.0, 0.2)


func _icon(t: Texture2D, px: float) -> TextureRect:
	return CampaignArt.picture(t, Vector2(px, px))


## The site photo, as an attachment: the vignette and its file name.
func _attachment_photo(n: int, m: Dictionary) -> Control:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UiTheme.flat(UiTheme.SURFACE, UiTheme.LINE, 1, 14, Vector4(10, 10, 10, 10)))
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	p.add_child(vb)
	var pic := TextureRect.new()
	pic.texture = CampaignArt.vignette(n)
	pic.custom_minimum_size = Vector2(358, 200)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	pic.clip_contents = true
	vb.add_child(pic)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	vb.add_child(row)
	row.add_child(_icon(UiTheme.hellos("folder") if UiTheme.hellos("folder") else UiTheme.hellos("app_load"), 18))
	row.add_child(CampaignArt.label("site_photo_%s.jpg" % String(m.get("region", "site")).to_lower().replace(" ", "_"), "Small", 13))
	return p


## The objectives deck, as an attachment: a light slide with the checklist and the stretch goals.
func _deck(lv: Dictionary) -> Control:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UiTheme.flat(UiTheme.SURFACE, UiTheme.LINE, 1, 14, Vector4(10, 10, 10, 10)))
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	p.add_child(vb)
	var slide := PanelContainer.new()
	slide.add_theme_stylebox_override("panel", UiTheme.flat(UiTheme.DOC_BG, Color(0, 0, 0, 0), 0, 6, Vector4(18, 14, 18, 16)))
	vb.add_child(slide)
	var s := VBoxContainer.new()
	s.add_theme_constant_override("separation", 6)
	slide.add_child(s)
	var bar := ColorRect.new()
	bar.color = UiTheme.LAVA
	bar.custom_minimum_size = Vector2(40, 4)
	bar.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	s.add_child(bar)
	s.add_child(HellosDoc.label("Q3 Objectives", "DocHeading", 22))
	for spec: Dictionary in lv["objectives"]["primary"]:
		s.add_child(HellosDoc.check_row(String(spec.get("text", "")), false, false, 320))
	var bonus: Array = lv["objectives"]["bonus"]
	if not bonus.is_empty():
		var st := HellosDoc.label("STRETCH GOALS", "DocMuted", 11)
		st.add_theme_font_override("font", UiTheme.font("caps"))
		s.add_child(st)
		for spec: Dictionary in bonus:
			s.add_child(HellosDoc.check_row(String(spec.get("text", "")), false, true, 320))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	vb.add_child(row)
	row.add_child(_icon(UiTheme.hellos("document") if UiTheme.hellos("document") else UiTheme.hellos("app_handbook"), 18))
	row.add_child(CampaignArt.label("Q3_Objectives.pptx  ·  1 slide", "Small", 13))
	return p


## "Abandon this branch?": leaving mid-mission loses it (the career only counts wins).
func _abandon_bar() -> Control:
	var p := PanelContainer.new()
	p.name = "AbandonBar"
	p.add_theme_stylebox_override("panel", UiTheme.flat(Color(UiTheme.BAD, 0.1), Color(UiTheme.BAD, 0.6), 1, 12, Vector4(14, 10, 14, 10)))
	p.visible = false
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 12)
	p.add_child(hb)
	var l := CampaignArt.label("Abandon this branch and go back to the map? The mission will be lost, and so will your progress in it.",
		"Bold", 16)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(l)
	var yes := Button.new()
	yes.name = "AbandonYes"
	yes.text = "Abandon"
	yes.theme_type_variation = "DangerButton"
	yes.focus_mode = Control.FOCUS_NONE
	yes.pressed.connect(func() -> void:
		_unpause()
		back_to_map.emit())
	hb.add_child(yes)
	var no := Button.new()
	no.text = "Keep working"
	no.theme_type_variation = "GhostButton"
	no.focus_mode = Control.FOCUS_NONE
	no.pressed.connect(func() -> void: p.visible = false)
	hb.add_child(no)
	return p


func close() -> void:
	visible = false
	_unpause()
	started.emit()


func _unpause() -> void:
	if _paused:
		get_tree().paused = false
		_paused = false


func _process(delta: float) -> void:
	if not visible or _vignette == null:
		return
	_t += delta


func _unhandled_input(event: InputEvent) -> void:
	if visible and event is InputEventKey and event.pressed and (event.keycode == KEY_ENTER or event.keycode == KEY_SPACE):
		close()
		get_viewport().set_input_as_handled()
