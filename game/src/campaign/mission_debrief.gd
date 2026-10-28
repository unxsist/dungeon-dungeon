class_name MissionDebrief
extends Control
## The end of a mission: Head Office's Performance Review, a HellOS document (HellosDoc). A grade
## stamp (A-D, F for a failed mission) slams onto the page, the stars pop in, the objectives are ticked off, the time against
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
	dim.color = Color(UiTheme.BG, 0.84)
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
	row.add_theme_constant_override("separation", -24)
	_card.add_child(row)
	_mascot = CampaignArt.picture(UiTheme.texture("res://assets/ui/results_%s.png" % ("victory" if _won else "defeat")), Vector2(340, 500))
	_mascot.size_flags_vertical = Control.SIZE_SHRINK_END
	_mascot.z_index = 2
	_mascot.pivot_offset = Vector2(170, 480)
	row.add_child(_mascot)

	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 10)
	stack.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(stack)
	stack.add_child(HellosDoc.viewer_bar("Performance_Review_M%02d_%s.pdf" % [n, String(m.get("title", "")).replace(" ", "_")]))
	var paper := HellosDoc.page(34)
	paper.custom_minimum_size = Vector2(960, 0)
	stack.add_child(paper)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	paper.add_child(vb)
	vb.add_child(HellosDoc.letterhead("Human Resources", "Mission %d of %d  ·  %s" % [n, Campaign.count(), String(m.get("region", ""))]))

	# Head: the mission, the stars, the grade stamp.
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 18)
	vb.add_child(head)
	var names := VBoxContainer.new()
	names.add_theme_constant_override("separation", 2)
	names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(names)
	var over := HellosDoc.label("PERFORMANCE REVIEW" if _won else "PERFORMANCE REVIEW  ·  MISSION FAILED", "DocMuted", 12)
	over.add_theme_font_override("font", UiTheme.font("caps"))
	names.add_child(over)
	names.add_child(HellosDoc.label(String(m.get("title", "")), "DocTitle", 42))
	var star_row := HBoxContainer.new()
	star_row.add_theme_constant_override("separation", 4)
	names.add_child(star_row)
	var got := int(status.get("stars", 0)) if _won else 0
	for i in 3:
		var s := CampaignArt.picture(CampaignArt.tex("star" if i < got else "star_empty"), Vector2(44, 44))
		s.pivot_offset = Vector2(22, 22)
		s.scale = Vector2.ZERO if i < got else Vector2.ONE
		star_row.add_child(s)
		_stars.append(s)
	var best := String(career.get("grades", {}).get(n, ""))
	if _won and best != "" and best != String(status.get("grade", "")):
		names.add_child(HellosDoc.label("Best on file: %s" % best, "DocMuted", 15))
	_stamp = CampaignArt.grade_stamp(String(status.get("grade", "F")) if _won else "F", 150)
	head.add_child(_stamp)

	if not _won:
		var why := HellosDoc.label(String(status.get("why", "")), "DocHeading", 18, HellosDoc.STAMP_RED)
		why.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		why.custom_minimum_size = Vector2(880, 0)
		vb.add_child(why)

	# The numbers as KPI tiles.
	var t := int(status.get("time", 0))
	var par := int(status.get("par", 900))
	var kpis := HBoxContainer.new()
	kpis.add_theme_constant_override("separation", 10)
	vb.add_child(kpis)
	var tiles: Array = [["hourglass", "Time (par %s)" % ResultsScreen._clock(par * Defs.TICK_RATE), ResultsScreen._clock(t)],
		["exit", "Staff lost", str(int(status.get("lost", 0)))]]
	if stats.has("gold"):
		tiles.append(["gold", "Gold mined", UiTheme.num(int(stats["gold"]))])
	if int(status.get("headhunted", 0)) > 0:
		tiles.append(["staff", "Headhunted", str(int(status["headhunted"]))])
	if int(status.get("audits", 0)) > 0:
		tiles.append(["audit", "Audits survived", str(int(status["audits"]))])
	if _won:
		tiles.append(["trophy", "Score", "%d / 100" % int(status.get("score", 0))])
	for tile: Array in tiles.slice(0, 5):
		kpis.add_child(HellosDoc.kpi(tile[0], tile[1], tile[2], (880.0 - 10.0 * (mini(tiles.size(), 5) - 1)) / mini(tiles.size(), 5)))

	# Objectives and Head Office's words side by side.
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 30)
	vb.add_child(cols)
	var objs := VBoxContainer.new()
	objs.add_theme_constant_override("separation", 6)
	objs.custom_minimum_size = Vector2(420, 0)
	cols.add_child(objs)
	objs.add_child(HellosDoc.heading("Objectives"))
	for o: Dictionary in status.get("obj", []):
		objs.add_child(_objective(o))
	var words := VBoxContainer.new()
	words.add_theme_constant_override("separation", 6)
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_child(words)
	words.add_child(HellosDoc.heading("Manager's comments"))
	for p: String in lv.get("debrief_won" if _won else "debrief_lost", []):
		words.add_child(HellosDoc.paragraph(p.replace("\n", " "), 420, 16))

	# What the next posting brings (it is on offer from then on).
	if _won and n < Campaign.count():
		var strip := HellosDoc.changelog(n + 1, "Next posting: %s brings" % Campaign.title(n + 1), 880, false)
		if strip:
			vb.add_child(strip)
	if _won and bool(res.get("new_rank", false)):
		_promo = _promotion(Campaign.completed_count(career))
		vb.add_child(_promo)
	vb.add_child(HellosDoc.signature())

	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_END
	buttons.add_theme_constant_override("separation", 12)
	stack.add_child(buttons)
	var menu := Button.new()
	menu.text = "Main menu"
	menu.theme_type_variation = "RowButton"
	menu.add_theme_font_size_override("font_size", 16)
	menu.focus_mode = Control.FOCUS_NONE
	menu.pressed.connect(func() -> void:
		_unpause()
		menu_pressed.emit())
	buttons.add_child(menu)
	var fill := Control.new()
	fill.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	buttons.add_child(fill)
	var last := n >= Campaign.count()
	buttons.add_child(_button("Retry", "app_continue", func() -> void:
		_unpause()
		retry_pressed.emit(), 160))
	var go := _button("Next posting" if _won and not last else "Career map", "app_career", func() -> void:
		_unpause()
		continue_pressed.emit())
	go.theme_type_variation = "PrimaryButton"
	buttons.add_child(go)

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
	var sb := UiTheme.flat(Color(UiTheme.GOLD, 0.18), Color(UiTheme.GOLD.darkened(0.25), 0.8), 1, 12, Vector4(16, 8, 16, 8))
	panel.add_theme_stylebox_override("panel", sb)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 14)
	panel.add_child(hb)
	hb.add_child(CampaignArt.picture(CampaignArt.rank_badge(completed), Vector2(84, 84)))
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", -4)
	vb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hb.add_child(vb)
	vb.add_child(HellosDoc.label("PROMOTED! Downwards, naturally.", "DocHeading", 24, HellosDoc.STAMP_RED))
	vb.add_child(HellosDoc.label("You are now %s." % Campaign.rank_title(completed), "DocBody", 18))
	return panel


func _objective(o: Dictionary) -> Control:
	return HellosDoc.check_row(String(o["text"]), bool(o["done"]), bool(o["bonus"]), 420)


func _space(h: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, h)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


func _button(text: String, icon_name: String, action: Callable, w := 280) -> Button:
	var b := Button.new()
	b.text = text
	b.icon = UiTheme.hellos(icon_name)
	b.expand_icon = true
	b.add_theme_constant_override("icon_max_width", 24)
	b.theme_type_variation = "GhostButton"
	b.add_theme_font_size_override("font_size", 18)
	b.custom_minimum_size = Vector2(w, 52)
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
