class_name MissionBriefing
extends Control
## The Head Office memo that opens a mission: the vignette in a paper frame, the memo (TO / FROM /
## RE and its paragraphs), the objectives and bonus objectives, what the mission clears you for,
## and "Get to work". Pauses single player while open; Head Office reads the memo out meanwhile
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
	dim.color = Color(0.07, 0.02, 0.02, 0.7)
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
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", -26)
	_card.add_child(row)

	# Left: the vignette, pinned to the memo with a paper clip feel.
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 14)
	left.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	left.z_index = 1
	row.add_child(left)
	_vignette = CampaignArt.polaroid(n, 400, -4.0)
	left.add_child(_vignette)
	var where := CampaignArt.label("Mission %d of %d  ·  %s" % [n, Campaign.count(), String(m.get("region", ""))], "Bold", 20, UiTheme.CREAM)
	where.add_theme_color_override("font_outline_color", UiTheme.INK)
	where.add_theme_constant_override("outline_size", 8)
	where.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	left.add_child(where)

	# Right: the memo.
	var paper := PanelContainer.new()
	paper.add_theme_stylebox_override("panel", UiTheme.paper_panel(36))
	paper.custom_minimum_size = Vector2(820, 0)
	row.add_child(paper)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	paper.add_child(vb)
	_body = vb
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 14)
	vb.add_child(head)
	var title := CampaignArt.label(String(m.get("title", "Mission")), "Title", 46, UiTheme.DEEP_RED)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	var stamp := CampaignArt.label("CONFIDENTIAL", "Title", 22, CampaignArt.STAMP_RED)
	stamp.rotation = deg_to_rad(-8.0)
	stamp.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var sb := UiTheme.flat(Color(0, 0, 0, 0), CampaignArt.STAMP_RED, 3, 6, Vector4(10, 2, 10, 2))
	var stamp_box := PanelContainer.new()
	stamp_box.add_theme_stylebox_override("panel", sb)
	stamp_box.rotation = deg_to_rad(-8.0)
	stamp_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	stamp.rotation = 0.0
	stamp_box.add_child(stamp)
	head.add_child(stamp_box)

	var paras: Array = lv.get("briefing", [])
	var first := true
	for p: String in paras:
		if first and (p.begins_with("TO:") or p.begins_with("FROM:")):
			var memo_head := CampaignArt.label(p, "Small", 17, UiTheme.MUTED)
			memo_head.add_theme_font_override("font", UiTheme.font(600))
			vb.add_child(memo_head)
			vb.add_child(_rule())
		else:
			var l := CampaignArt.label(p.replace("\n", " "), "Body", 19)
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			l.custom_minimum_size = Vector2(740, 0)
			vb.add_child(l)
		first = false

	vb.add_child(_rule())
	var goals := HBoxContainer.new()
	goals.add_theme_constant_override("separation", 30)
	vb.add_child(goals)
	goals.add_child(_goal_list("Objectives", lv["objectives"]["primary"], false))
	goals.add_child(_goal_list("Bonus", lv["objectives"]["bonus"], true))
	var grants := Campaign.grant_titles(n)
	if not grants.is_empty():
		var g := HBoxContainer.new()
		g.add_theme_constant_override("separation", 10)
		g.add_child(CampaignArt.picture(CampaignArt.tex("medal"), Vector2(34, 34)))
		var gl := CampaignArt.label("On completion, Head Office clears you for: " + ", ".join(grants) + ".", "Small", 17, UiTheme.MUTED)
		gl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		gl.custom_minimum_size = Vector2(680, 0)
		gl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		g.add_child(gl)
		vb.add_child(g)

	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_END
	buttons.add_theme_constant_override("separation", 16)
	vb.add_child(buttons)
	var back := Button.new()
	back.name = "BackToMap"
	back.text = "Abandon mission" if in_progress else "Back to the map"
	back.theme_type_variation = "RowButton"
	back.add_theme_font_size_override("font_size", 18)
	back.add_theme_color_override("font_color", UiTheme.MUTED)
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
	go.icon = CampaignArt.tex("briefcase")
	go.expand_icon = true
	go.add_theme_constant_override("icon_max_width", 40)
	go.theme_type_variation = "BigButton"
	go.add_theme_font_size_override("font_size", 28)
	go.custom_minimum_size = Vector2(300, 70)
	go.focus_mode = Control.FOCUS_NONE
	go.pressed.connect(close)
	buttons.add_child(go)
	_abandon = _abandon_bar()
	vb.add_child(_abandon)

	visible = true
	_paused = pause_tree
	if pause_tree:
		get_tree().paused = true
	row.pivot_offset = row.get_combined_minimum_size() / 2.0
	row.scale = Vector2(0.85, 0.85)
	row.modulate.a = 0.0
	var tw := create_tween().set_parallel(true)
	tw.tween_property(row, "scale", Vector2.ONE, 0.4).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(row, "modulate:a", 1.0, 0.25)


## "Abandon this branch?": leaving mid-mission loses it (the career only counts wins).
func _abandon_bar() -> Control:
	var p := PanelContainer.new()
	p.name = "AbandonBar"
	p.add_theme_stylebox_override("panel", UiTheme.flat(Color("fff3dc"), UiTheme.RED, 3, 12, Vector4(14, 10, 14, 10)))
	p.visible = false
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 12)
	p.add_child(hb)
	var l := CampaignArt.label("Abandon this branch and go back to the map? The mission will be lost, and so will your progress in it.",
		"Bold", 17, UiTheme.DEEP_RED)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(l)
	var yes := Button.new()
	yes.name = "AbandonYes"
	yes.text = "Abandon"
	yes.focus_mode = Control.FOCUS_NONE
	yes.pressed.connect(func() -> void:
		_unpause()
		back_to_map.emit())
	hb.add_child(yes)
	var no := Button.new()
	no.text = "Keep working"
	no.focus_mode = Control.FOCUS_NONE
	no.pressed.connect(func() -> void: p.visible = false)
	hb.add_child(no)
	return p


func _rule() -> Control:
	var line := ColorRect.new()
	line.color = Color(UiTheme.INK, 0.16)
	line.custom_minimum_size = Vector2(0, 2)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return line


func _goal_list(heading: String, specs: Array, bonus: bool) -> Control:
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 4)
	vb.custom_minimum_size = Vector2(360, 0)
	vb.add_child(CampaignArt.label(heading, "Title", 22, UiTheme.DEEP_RED))
	for spec: Dictionary in specs:
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 8)
		var icon := CampaignArt.tex("star_empty") if bonus else ObjectivesPanel.art("check_empty")
		hb.add_child(CampaignArt.picture(icon, Vector2(26, 26)))
		var l := CampaignArt.label(String(spec.get("text", "")), "Bold", 17)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size = Vector2(320, 0)
		hb.add_child(l)
		vb.add_child(hb)
	if specs.is_empty():
		vb.add_child(CampaignArt.label("None. Head Office is not that generous.", "Small", 16, UiTheme.MUTED))
	return vb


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
	_vignette.rotation = deg_to_rad(-4.0 + sin(_t * 1.3) * 0.8)


func _unhandled_input(event: InputEvent) -> void:
	if visible and event is InputEventKey and event.pressed and (event.keycode == KEY_ENTER or event.keycode == KEY_SPACE):
		close()
		get_viewport().set_input_as_handled()
