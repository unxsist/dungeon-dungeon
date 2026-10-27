class_name MissionDebrief
extends Control
## The end of a mission: Head Office's Performance Review. A grade stamp (A-D, F for a failed
## mission) slams onto the memo, the stars pop in, the objectives are ticked off, the time against
## par and the losses are listed, the debrief is read out, the new unlocks are revealed and, when
## the career moved up a rank, a promotion ribbon unrolls. Continue (the map), Retry or Main menu.
## Pauses single player while open.

signal continue_pressed
signal retry_pressed
signal menu_pressed

var _paused := false
var _card: Control
var _mascot: TextureRect
var _stamp: Control
var _stars: Array[TextureRect] = []
var _promo: Control
var _t := 0.0
var _won := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0.07, 0.02, 0.02, 0.72)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	_card = CenterContainer.new()
	_card.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_card)


## status: GameState.mission (result, grade, stars, obj, time, lost, ...); career: the saved
## career after recording; res: Campaign.record's answer; stats: the keeper's Faction.stats.
func open(n: int, lv: Dictionary, status: Dictionary, career: Dictionary, res: Dictionary, pause_tree: bool,
		stats: Dictionary = {}) -> void:
	_won = String(status.get("result", "")) == "won"
	var m: Dictionary = lv["mission"]
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", -36)
	_card.add_child(row)
	_mascot = CampaignArt.picture(UiTheme.texture("res://assets/ui/results_%s.png" % ("victory" if _won else "defeat")), Vector2(380, 560))
	_mascot.size_flags_vertical = Control.SIZE_SHRINK_END
	_mascot.z_index = 2
	_mascot.pivot_offset = Vector2(190, 540)
	row.add_child(_mascot)

	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", -22)
	stack.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(stack)
	var ribbon := PanelContainer.new()
	ribbon.theme_type_variation = "Ribbon"
	ribbon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	ribbon.z_index = 1
	stack.add_child(ribbon)
	var rt := CampaignArt.label("PERFORMANCE REVIEW" if _won else "MISSION FAILED", "TitleLight", 50)
	rt.add_theme_constant_override("outline_size", 12)
	rt.add_theme_color_override("font_color", Color("ffe08a") if _won else UiTheme.CREAM)
	ribbon.add_child(rt)

	var paper := PanelContainer.new()
	paper.add_theme_stylebox_override("panel", UiTheme.paper_panel(34))
	paper.custom_minimum_size = Vector2(900, 0)
	stack.add_child(paper)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 34)
	paper.add_child(margin)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	margin.add_child(vb)
	vb.add_child(_space(16))

	# Head: the mission, the grade stamp, the stars.
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 18)
	vb.add_child(head)
	var names := VBoxContainer.new()
	names.add_theme_constant_override("separation", -4)
	names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(names)
	names.add_child(CampaignArt.label("Mission %d  ·  %s" % [n, String(m.get("region", ""))], "Small", 18, UiTheme.MUTED))
	names.add_child(CampaignArt.label(String(m.get("title", "")), "Title", 44, UiTheme.DEEP_RED))
	var star_row := HBoxContainer.new()
	star_row.add_theme_constant_override("separation", 4)
	names.add_child(star_row)
	var got := int(status.get("stars", 0)) if _won else 0
	for i in 3:
		var s := CampaignArt.picture(CampaignArt.tex("star" if i < got else "star_empty"), Vector2(52, 52))
		s.pivot_offset = Vector2(26, 26)
		s.scale = Vector2.ZERO if i < got else Vector2.ONE
		star_row.add_child(s)
		_stars.append(s)
	var best := String(career.get("grades", {}).get(n, ""))
	if _won and best != "" and best != String(status.get("grade", "")):
		names.add_child(CampaignArt.label("Best on file: %s" % best, "Small", 16, UiTheme.MUTED))
	_stamp = CampaignArt.grade_stamp(String(status.get("grade", "F")) if _won else "F", 170)
	head.add_child(_stamp)

	if not _won:
		var why := CampaignArt.label(String(status.get("why", "")), "Bold", 20, UiTheme.BAD)
		why.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		why.custom_minimum_size = Vector2(820, 0)
		vb.add_child(why)

	# Objectives and numbers side by side.
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 30)
	vb.add_child(cols)
	var objs := VBoxContainer.new()
	objs.add_theme_constant_override("separation", 4)
	objs.custom_minimum_size = Vector2(470, 0)
	cols.add_child(objs)
	objs.add_child(_heading("Objectives"))
	for o: Dictionary in status.get("obj", []):
		objs.add_child(_objective(o))
	var nums := VBoxContainer.new()
	nums.add_theme_constant_override("separation", 6)
	nums.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_child(nums)
	nums.add_child(_heading("The numbers"))
	var t := int(status.get("time", 0))
	var par := int(status.get("par", 900))
	nums.add_child(_stat("hourglass", "Time", "%s  (par %s)" % [ResultsScreen._clock(t), ResultsScreen._clock(par * Defs.TICK_RATE)]))
	nums.add_child(_stat("exit", "Staff lost", str(int(status.get("lost", 0)))))
	if stats.has("gold"):
		nums.add_child(_stat("gold", "Gold mined", UiTheme.num(int(stats["gold"]))))
	if int(status.get("headhunted", 0)) > 0:
		nums.add_child(_stat("staff", "Headhunted", str(int(status["headhunted"]))))
	if int(status.get("audits", 0)) > 0:
		nums.add_child(_stat("audit", "Audits survived", str(int(status["audits"]))))
	if _won:
		nums.add_child(_stat("trophy", "Score", "%d / 100" % int(status.get("score", 0))))

	# Head Office's words.
	for p: String in lv.get("debrief_won" if _won else "debrief_lost", []):
		var l := CampaignArt.label(p.replace("\n", " "), "Body", 18)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size = Vector2(820, 0)
		vb.add_child(l)

	# Unlocks and promotion.
	var grants: Dictionary = m.get("grants", {})
	if _won and Campaign.clears_anything(grants):
		var g := HBoxContainer.new()
		g.add_theme_constant_override("separation", 10)
		vb.add_child(g)
		g.add_child(CampaignArt.label("NEW: " if bool(res.get("first", false)) else "Cleared for:", "Title", 22, UiTheme.DEEP_RED))
		for cat in Campaign.CATEGORIES:
			for name: String in grants.get(cat, []):
				var tex := CampaignArt.grant_icon(cat, name)
				var item := HBoxContainer.new()
				item.add_theme_constant_override("separation", 4)
				if tex:
					item.add_child(CampaignArt.picture(tex, Vector2(34, 34)))
				item.add_child(CampaignArt.label(_grant_name(cat, name), "Bold", 16))
				g.add_child(item)
	# Heaven escalates: the hero this mission introduced joins the regular audits from now on.
	var heroes: Array = grants.get("heroes", [])
	if _won and not heroes.is_empty():
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 10)
		vb.add_child(hb)
		hb.add_child(CampaignArt.label("Heaven escalates:", "Title", 22, UiTheme.DEEP_RED))
		for name: String in heroes:
			var item := HBoxContainer.new()
			item.add_theme_constant_override("separation", 4)
			var tex := CampaignArt.grant_icon("creatures", name)
			if tex:
				item.add_child(CampaignArt.picture(tex, Vector2(34, 34)))
			item.add_child(CampaignArt.label(_grant_name("creatures", name) + "s now join its audits", "Bold", 16))
			hb.add_child(item)
	if _won and bool(res.get("new_rank", false)):
		_promo = _promotion(Campaign.completed_count(career))
		vb.add_child(_promo)

	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 16)
	vb.add_child(buttons)
	var last := n >= Campaign.count()
	buttons.add_child(_button("Next posting" if _won and not last else "Career map", "folder", func() -> void:
		_unpause()
		continue_pressed.emit()))
	buttons.add_child(_button("Retry", "briefcase", func() -> void:
		_unpause()
		retry_pressed.emit(), 220))
	var menu := Button.new()
	menu.text = "Main menu"
	menu.theme_type_variation = "RowButton"
	menu.add_theme_font_size_override("font_size", 18)
	menu.add_theme_color_override("font_color", UiTheme.MUTED)
	menu.focus_mode = Control.FOCUS_NONE
	menu.pressed.connect(func() -> void:
		_unpause()
		menu_pressed.emit())
	buttons.add_child(menu)

	visible = true
	_paused = pause_tree
	if pause_tree:
		get_tree().paused = true
	_animate(row)


func _animate(row: Control) -> void:
	row.pivot_offset = row.get_combined_minimum_size() / 2.0
	row.scale = Vector2(0.85, 0.85)
	row.modulate.a = 0.0
	var tw := create_tween().set_parallel(true)
	tw.tween_property(row, "scale", Vector2.ONE, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(row, "modulate:a", 1.0, 0.25)
	# The stamp slams down, then the stars pop in one by one.
	_stamp.scale = Vector2(2.6, 2.6)
	_stamp.modulate.a = 0.0
	var st := create_tween()
	st.tween_interval(0.55)
	st.tween_property(_stamp, "modulate:a", 1.0, 0.05)
	st.parallel().tween_property(_stamp, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	st.tween_property(_stamp, "scale", Vector2(1.08, 1.08), 0.06)
	st.tween_property(_stamp, "scale", Vector2.ONE, 0.1)
	for s in _stars:
		if s.scale == Vector2.ZERO:
			st.tween_property(s, "scale", Vector2(1.3, 1.3), 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			st.tween_property(s, "scale", Vector2.ONE, 0.08)
	if _promo:
		_promo.modulate.a = 0.0
		st.tween_property(_promo, "modulate:a", 1.0, 0.3)


static func _grant_name(cat: String, name: String) -> String:
	var id := -1
	match cat:
		"rooms":
			id = LevelLoader.room_id(name)
			return String(Defs.room_prop(id, "name")) if id >= 0 else name
		"spells":
			id = LevelLoader.spell_id(name)
			return String(Defs.spell_prop(id, "name")) if id >= 0 else name
		"traps":
			id = LevelLoader.trap_id(name)
			return String(Defs.trap_prop(id, "name")) if id >= 0 else name
		"creatures":
			id = LevelLoader.creature_id(name)
			return Defs.creature_title(id) if id >= 0 else name.capitalize()
	return name


func _promotion(completed: int) -> Control:
	var panel := PanelContainer.new()
	var sb := UiTheme.flat(Color("fff3c4"), UiTheme.GOLD.darkened(0.3), 3, 14, Vector4(16, 8, 16, 8))
	panel.add_theme_stylebox_override("panel", sb)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 14)
	panel.add_child(hb)
	hb.add_child(CampaignArt.picture(CampaignArt.rank_badge(completed), Vector2(84, 84)))
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", -4)
	vb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hb.add_child(vb)
	vb.add_child(CampaignArt.label("PROMOTED!", "Title", 30, UiTheme.DEEP_RED))
	vb.add_child(CampaignArt.label("You are now %s." % Campaign.rank_title(completed), "Bold", 20))
	return panel


func _heading(text: String) -> Control:
	return CampaignArt.label(text, "Title", 22, UiTheme.DEEP_RED)


func _objective(o: Dictionary) -> Control:
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 8)
	var icon: Texture2D
	if o["bonus"]:
		icon = CampaignArt.tex("star" if o["done"] else "star_empty")
	else:
		icon = ObjectivesPanel.art("check_done") if o["done"] else CampaignArt.tex("lock_chain")
	hb.add_child(CampaignArt.picture(icon, Vector2(28, 28)))
	var l := CampaignArt.label(String(o["text"]), "Bold", 17, UiTheme.INK if o["done"] else UiTheme.MUTED)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(420, 0)
	hb.add_child(l)
	return hb


func _stat(icon_name: String, label: String, value: String) -> Control:
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 8)
	hb.add_child(CampaignArt.picture(UiTheme.icon(icon_name), Vector2(32, 32)))
	var l := CampaignArt.label(label, "Body", 18)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(l)
	var v := CampaignArt.label(value, "Title", 21, UiTheme.INK)
	hb.add_child(v)
	return hb


func _space(h: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, h)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


func _button(text: String, icon_name: String, action: Callable, w := 280) -> Button:
	var b := Button.new()
	b.text = text
	b.icon = CampaignArt.tex(icon_name)
	b.expand_icon = true
	b.add_theme_constant_override("icon_max_width", 38)
	b.theme_type_variation = "BigButton"
	b.add_theme_font_size_override("font_size", 26)
	b.custom_minimum_size = Vector2(w, 68)
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(action)
	return b


func _unpause() -> void:
	if _paused:
		get_tree().paused = false
		_paused = false


func _process(delta: float) -> void:
	if not visible or _mascot == null:
		return
	_t += delta
	if _won:
		_mascot.rotation = sin(_t * 3.0) * 0.04
		_mascot.position.y = -absf(sin(_t * 3.0)) * 12.0
	else:
		_mascot.rotation = sin(_t * 1.2) * 0.015
