class_name MissionBriefing
extends Control
## The dossier Head Office leaves on your desk before a mission (HellosDoc's painted paperwork):
## on the leather blotter, the site photo taped down and the site card (where, how hot, who runs
## the rival branch, with their ID photo clipped on) on the left; in the middle the manila folder
## with Head Office's letter (TO / FROM / RE from the memo, the paragraphs, a CONFIDENTIAL stamp);
## on the right the objectives clipped to a clipboard (stretch goals as star sockets) and the
## "What's new" memo with its NEW stamp (what the mission introduces), over "Get to work". Pauses
## single player while open; Head Office reads the memo out meanwhile (the mission's say_brief
## line, as the match's welcome line). Reopened from the mission panel; once the mission is under
## way, leaving for the map asks first (the branch would be abandoned).

signal started
signal back_to_map

const LETTER_W := 700.0
const SIDE_W := 400.0

var _paused := false
var _card: Control
var _desk: Control
var _vignette: Control
var _t := 0.0
## The "abandon this mission?" bar (shown by the back button once the mission is under way).
var _abandon: Control


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(UiTheme.BG, 0.78)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	_card = Control.new()
	_card.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_card)
	resized.connect(_fit)
	visible = false


## Fill in mission n (lv: its parsed level) and show it. in_progress: the mission has been played
## (going back to the map abandons it, so ask first).
func open(n: int, lv: Dictionary, pause_tree: bool, in_progress: bool = false) -> void:
	for c in _card.get_children():
		c.queue_free()
	var m: Dictionary = lv["mission"]
	# The memo's TO / FROM / RE lines head the letter.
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

	var desk := HellosDoc.blotter(46)
	desk.mouse_filter = Control.MOUSE_FILTER_STOP
	_card.add_child(desk)
	_desk = desk
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 34)
	desk.add_child(cols)
	cols.add_child(_site_column(n, m))
	var mid := VBoxContainer.new()
	mid.add_theme_constant_override("separation", 18)
	cols.add_child(mid)
	mid.add_child(_letter(n, m, hdr, body))
	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 20)
	right.custom_minimum_size = Vector2(SIDE_W + 40, 0)
	cols.add_child(right)
	right.add_child(_objectives(lv))
	# "What's new" is a memo beside the clipboard; a long one lies under the letter, in columns.
	var many := Campaign.new_items(n).size() > 4
	var strip := HellosDoc.changelog(n, "What's new" if n > 1 else "Your first day: the basics",
		LETTER_W + 120 if many else SIDE_W + 40, true, 3 if many else 1)
	if strip:
		strip.rotation = deg_to_rad(0.5 if many else 0.8)
		(mid if many else right).add_child(strip)
	var fill := Control.new()
	fill.size_flags_vertical = Control.SIZE_EXPAND_FILL
	fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	right.add_child(fill)
	_abandon = _abandon_bar()
	right.add_child(_abandon)
	right.add_child(_buttons(in_progress))

	visible = true
	_paused = pause_tree
	if pause_tree:
		get_tree().paused = true
	_fit()
	var k: float = desk.get_meta("fit_scale", 1.0)
	desk.scale = Vector2(k, k) * 0.94
	desk.modulate.a = 0.0
	var tw := create_tween().set_parallel(true)
	tw.tween_property(desk, "scale", Vector2(k, k), 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(desk, "modulate:a", 1.0, 0.2)


func _fit() -> void:
	if _desk and is_instance_valid(_desk):
		HellosDoc.fit(_desk, size, 18.0)


## The left column: the site photo taped to the desk, and the site card with the rival's ID photo.
func _site_column(n: int, m: Dictionary) -> Control:
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 34)
	col.custom_minimum_size = Vector2(SIDE_W - 40, 0)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var top := Control.new()
	top.custom_minimum_size = Vector2(0, 14)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(top)
	_vignette = HellosDoc.photo(CampaignArt.vignette(n), 300, String(m.get("region", "")), -3.0, "tape")
	_vignette.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	col.add_child(_vignette)
	col.add_child(_site_card(n, m))
	return col


## The site card: an index card with where the branch is, how hot, and who runs the rival branch.
func _site_card(n: int, m: Dictionary) -> Control:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UiTheme.paint("tooltip", Vector4(22, 16, 22, 20)))
	card.rotation = deg_to_rad(1.2)
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiTheme.paper(card)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	card.add_child(vb)
	vb.add_child(HellosDoc.overline("Site report"))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 2)
	vb.add_child(grid)
	var rows: Array = [["Site", String(m.get("region", ""))], ["Level", "%s  ·  %s" % [TowerView.level_name(n), TowerView.temperature_text(n)]],
		["Posting", "Mission %d of %d" % [n, Campaign.count()]]]
	var rival := _rival_of(m)
	if not rival.is_empty():
		rows.append(["Rival", String(rival["branch"])])
	for r: Array in rows:
		grid.add_child(HellosDoc.label(String(r[0]).to_upper(), "Caption", 12, UiTheme.INK_3))
		var v := HellosDoc.label(String(r[1]), "DocHeading", 18)
		v.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.custom_minimum_size = Vector2(SIDE_W - 190, 0)
		grid.add_child(v)
	if rival.has("portrait"):
		var gap := Control.new()
		gap.custom_minimum_size = Vector2(0, 16)
		gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.add_child(gap)
		vb.add_child(_rival_row(rival))
	return card


## The rival named by the level ([mission] rival = persona): their ID photo, clipped on, and name.
func _rival_row(rival: Dictionary) -> Control:
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 14)
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var photo := HellosDoc.photo(rival["portrait"], 96, "", -4.0, "clip")
	hb.add_child(photo)
	var who := VBoxContainer.new()
	who.add_theme_constant_override("separation", -2)
	who.alignment = BoxContainer.ALIGNMENT_CENTER
	who.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(who)
	who.add_child(HellosDoc.label(String(rival["name"]), "DocTitle", 22))
	var t := HellosDoc.label(String(rival["title"]), "DocMuted", 15)
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	t.custom_minimum_size = Vector2(SIDE_W - 200, 0)
	who.add_child(t)
	who.add_child(HellosDoc.label(String(rival["style"]), "TextBad", 15))
	return hb


## The level's rival branch: its name, and the persona's (name, title, portrait) when it has one.
static func _rival_of(m: Dictionary) -> Dictionary:
	var spec: Variant = m.get("keeper", null)
	if spec == null and not (m.get("keepers", []) as Array).is_empty():
		spec = (m["keepers"] as Array)[0]
	if not spec is Dictionary:
		return {}
	var out := {"branch": String((spec as Dictionary).get("name", "A rival branch"))}
	var persona := String(m.get("rival", ""))
	if Rivals.PERSONAS.has(persona):
		var p: Dictionary = Rivals.PERSONAS[persona]
		var tex := UiTheme.texture("res://assets/ui/rivals/%s.png" % String(p["portrait"]))
		if tex:
			out["portrait"] = tex
		out["name"] = p["name"]
		out["title"] = p["title"]
		out["style"] = p["style"]
	return out


## The letter in its folder: the tab, the letterhead, TO / FROM / RE, the title, the paragraphs,
## the CONFIDENTIAL stamp and Head Office's sign-off.
func _letter(n: int, m: Dictionary, hdr: Dictionary, body: Array[String]) -> Control:
	var folder := HellosDoc.folder(20)
	folder.rotation = deg_to_rad(-0.6)
	folder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 4)
	folder.add_child(vb)
	vb.add_child(HellosDoc.folder_tab("MISSION %d  ·  %s" % [n, TowerView.level_name(n)]))
	var page := HellosDoc.page(40)
	page.custom_minimum_size = Vector2(LETTER_W + 80, 0)
	page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(page)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 14)
	page.add_child(col)
	col.add_child(HellosDoc.letterhead("Head Office", "Internal memo"))
	# TO / FROM / RE, typed on the form, with the stamp beside them.
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 16)
	col.add_child(head)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 0)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(grid)
	for k in ["TO", "FROM", "RE"]:
		grid.add_child(HellosDoc.label(k + ":", "Caption", 13, UiTheme.INK_3))
		var v := HellosDoc.label(String(hdr[k]), "Bold", 17, UiTheme.INK)
		v.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.custom_minimum_size = Vector2(LETTER_W - 300, 0)
		grid.add_child(v)
	var stamp := HellosDoc.stamp("CONFIDENTIAL", HellosDoc.STAMP_RED, -7.0, 26)
	stamp.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	stamp.modulate.a = 0.92
	head.add_child(stamp)
	col.add_child(HellosDoc.rule())
	var title := HellosDoc.label(String(m.get("title", "Mission")), "DocTitle", 50)
	col.add_child(title)
	for p in body:
		col.add_child(HellosDoc.paragraph(p, LETTER_W, 19))
	var gap := Control.new()
	gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(gap)
	var sign := HBoxContainer.new()
	sign.alignment = BoxContainer.ALIGNMENT_END
	sign.add_theme_constant_override("separation", 12)
	col.add_child(sign)
	var by := VBoxContainer.new()
	by.add_theme_constant_override("separation", -4)
	sign.add_child(by)
	by.add_child(HellosDoc.label("Head Office", "DocTitle", 24, UiTheme.INK_2))
	by.add_child(HellosDoc.label("Hell, Inc.", "DocMuted", 14))
	var seal := HellosDoc.picture(UiTheme.paint_tex("wax_seal"), Vector2(70, 66))
	seal.rotation = deg_to_rad(10.0)
	sign.add_child(seal)
	return folder


## The objectives clipped to the clipboard: the checklist and the stretch goals.
func _objectives(lv: Dictionary) -> Control:
	var board := HellosDoc.clipboard(SIDE_W + 40)
	var s: VBoxContainer = board["content"]
	s.add_child(HellosDoc.overline("Quarterly objectives"))
	s.add_child(HellosDoc.label("This quarter, you will", "DocTitle", 26))
	for spec: Dictionary in lv["objectives"]["primary"]:
		s.add_child(HellosDoc.check_row(String(spec.get("text", "")), false, false, SIDE_W - 20))
	var bonus: Array = lv["objectives"]["bonus"]
	if not bonus.is_empty():
		var gap := Control.new()
		gap.custom_minimum_size = Vector2(0, 4)
		s.add_child(gap)
		s.add_child(HellosDoc.overline("Stretch goals", UiTheme.INK_WARN))
		for spec: Dictionary in bonus:
			s.add_child(HellosDoc.check_row(String(spec.get("text", "")), false, true, SIDE_W - 20, 17))
	var root: Control = board["root"]
	root.rotation = deg_to_rad(0.6)
	return root


func _buttons(in_progress: bool) -> Control:
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_END
	buttons.add_theme_constant_override("separation", 14)
	var back := Button.new()
	back.name = "BackToMap"
	back.text = "Abandon mission" if in_progress else "Back to the map"
	back.add_theme_font_size_override("font_size", 19)
	back.custom_minimum_size = Vector2(0, 64)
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
	go.theme_type_variation = "BigButton"
	go.add_theme_font_size_override("font_size", 28)
	go.custom_minimum_size = Vector2(230, 68)
	go.focus_mode = Control.FOCUS_NONE
	go.pressed.connect(close)
	buttons.add_child(go)
	return buttons


## "Abandon this branch?": leaving mid-mission loses it (the career only counts wins). A pink slip.
func _abandon_bar() -> Control:
	var p := PanelContainer.new()
	p.name = "AbandonBar"
	p.add_theme_stylebox_override("panel", UiTheme.paint("pink_slip", Vector4(20, 34, 20, 16)))
	UiTheme.paper(p)
	p.visible = false
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	p.add_child(vb)
	var l := HellosDoc.label("Abandon this branch and go back to the map? The mission will be lost, and so will your progress in it.",
		"Bold", 17)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(SIDE_W - 10, 0)
	vb.add_child(l)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 12)
	hb.alignment = BoxContainer.ALIGNMENT_END
	vb.add_child(hb)
	var no := Button.new()
	no.text = "Keep working"
	no.theme_type_variation = "GhostButton"
	no.focus_mode = Control.FOCUS_NONE
	no.pressed.connect(func() -> void: p.visible = false)
	hb.add_child(no)
	var yes := Button.new()
	yes.name = "AbandonYes"
	yes.text = "Abandon"
	yes.theme_type_variation = "DangerButton"
	yes.focus_mode = Control.FOCUS_NONE
	yes.pressed.connect(func() -> void:
		_unpause()
		back_to_map.emit())
	hb.add_child(yes)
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
