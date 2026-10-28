class_name MissionDebrief
extends Control
## The end of a mission: Head Office's Performance Review on letterhead (HellosDoc), or for a failed
## mission a notice on Human Resources' pink slip. A grade stamp (A-D, F for a failed mission)
## slams onto the page, the stars pop in, the objectives are ticked off, the time against par and
## the losses are listed as KPI cards, the debrief is read out, the next posting's new things are
## listed and, when the career moved up a rank, the promotion card shows the new insignia with a
## PROMOTED stamp. Continue (the map), Retry or Main menu.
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
var _row: Control


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(UiTheme.BG, 0.84)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	_card = Control.new()
	_card.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_card)
	resized.connect(_fit)


## status: GameState.mission (result, grade, stars, obj, time, lost, ...); career: the saved
## career after recording; res: Campaign.record's answer; stats: the keeper's Faction.stats.
func open(n: int, lv: Dictionary, status: Dictionary, career: Dictionary, res: Dictionary, pause_tree: bool,
		stats: Dictionary = {}) -> void:
	_won = String(status.get("result", "")) == "won"
	var m: Dictionary = lv["mission"]
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", -30)
	_card.add_child(row)
	_row = row
	_mascot = CampaignArt.picture(ResultsScreen._mascot_tex("victory" if _won else "defeat"), Vector2(360, 540))
	_mascot.size_flags_vertical = Control.SIZE_SHRINK_END
	_mascot.z_index = 2
	_mascot.pivot_offset = Vector2(180, 520)
	row.add_child(_mascot)

	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 14)
	stack.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(stack)
	stack.add_child(HellosDoc.viewer_bar("Performance_Review_M%02d_%s.pdf" % [n, String(m.get("title", "")).replace(" ", "_")]))
	# A win is reviewed on letterhead; a failed mission comes on Human Resources' pink slip.
	var paper := HellosDoc.page(40)
	if not _won:
		paper.add_theme_stylebox_override("panel", UiTheme.paint("pink_slip", Vector4(40, 40, 40, 32)))
	paper.custom_minimum_size = Vector2(980, 0)
	paper.rotation = deg_to_rad(-0.4)
	stack.add_child(paper)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	paper.add_child(vb)
	if _won:
		var lh := HellosDoc.letterhead("Human Resources", "Mission %d of %d  ·  %s" % [n, Campaign.count(), String(m.get("region", ""))])
		var clip := HellosDoc.hang(UiTheme.paint_tex("paperclip"), Vector2(34, 82), Vector2(-18, -42), 4.0)
		lh.add_child(clip)
		lh.move_child(clip, 0)
		vb.add_child(lh)

	# Head: the mission, the stars, the grade stamp.
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 18)
	vb.add_child(head)
	var names := VBoxContainer.new()
	names.add_theme_constant_override("separation", 0)
	names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(names)
	names.add_child(HellosDoc.overline("Performance review  ·  Mission %d, %s" % [n, String(m.get("region", ""))] if _won
		else "Notice of mission failure  ·  Human Resources"))
	names.add_child(HellosDoc.label(String(m.get("title", "")), "DocTitle", 54))
	var star_row := HBoxContainer.new()
	star_row.add_theme_constant_override("separation", 6)
	names.add_child(star_row)
	var got := int(status.get("stars", 0)) if _won else 0
	for i in 3:
		var s := CampaignArt.picture(HellosDoc.star(i < got), Vector2(50, 50))
		s.pivot_offset = Vector2(25, 25)
		s.scale = Vector2.ZERO if i < got else Vector2.ONE
		star_row.add_child(s)
		_stars.append(s)
	var best := String(career.get("grades", {}).get(n, ""))
	if _won and best != "" and best != String(status.get("grade", "")):
		names.add_child(HellosDoc.label("Best on file: %s" % best, "DocMuted", 16))
	_stamp = HellosDoc.grade_stamp(String(status.get("grade", "F")) if _won else "F", 160)
	head.add_child(_stamp)

	if not _won:
		var why := HellosDoc.label(String(status.get("why", "")), "DocTitle", 24, UiTheme.INK_BAD)
		why.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		why.custom_minimum_size = Vector2(900, 0)
		vb.add_child(why)

	# The numbers as KPI cards.
	var t := int(status.get("time", 0))
	var par := int(status.get("par", 900))
	var kpis := HBoxContainer.new()
	kpis.add_theme_constant_override("separation", 12)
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
	var shown := mini(tiles.size(), 4)
	for tile: Array in tiles.slice(0, shown):
		kpis.add_child(HellosDoc.kpi(tile[0], tile[1], tile[2], (900.0 - 12.0 * (shown - 1)) / shown))

	# Objectives and Head Office's words side by side.
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 34)
	vb.add_child(cols)
	var objs := VBoxContainer.new()
	objs.add_theme_constant_override("separation", 6)
	objs.custom_minimum_size = Vector2(440, 0)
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
		words.add_child(HellosDoc.paragraph(p.replace("\n", " "), 430, 18))

	# What the next posting brings (it is on offer from then on).
	if _won and n < Campaign.count():
		var strip := HellosDoc.changelog(n + 1, "Next posting: %s brings" % Campaign.title(n + 1), 900, false, 3)
		if strip:
			vb.add_child(strip)
	if _won and bool(res.get("new_rank", false)):
		_promo = _promotion(Campaign.completed_count(career))
		vb.add_child(_promo)
	vb.add_child(HellosDoc.signature())

	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_END
	buttons.add_theme_constant_override("separation", 14)
	stack.add_child(buttons)
	var menu := Button.new()
	menu.text = "Main menu"
	menu.theme_type_variation = "GhostButton"
	menu.add_theme_font_size_override("font_size", 18)
	menu.custom_minimum_size = Vector2(170, 60)
	menu.focus_mode = Control.FOCUS_NONE
	menu.pressed.connect(func() -> void:
		_unpause()
		menu_pressed.emit())
	buttons.add_child(menu)
	var fill := Control.new()
	fill.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	buttons.add_child(fill)
	var last := n >= Campaign.count()
	var retry := _button("Retry" if _won else "Try again", func() -> void:
		_unpause()
		retry_pressed.emit(), 170)
	buttons.add_child(retry)
	var go := _button("Next posting" if _won and not last else "Career map", func() -> void:
		_unpause()
		continue_pressed.emit())
	go.theme_type_variation = "BigButton"
	go.add_theme_font_size_override("font_size", 28)
	go.custom_minimum_size = Vector2(260, 66)
	buttons.add_child(go)

	visible = true
	_paused = pause_tree
	if pause_tree:
		get_tree().paused = true
	_fit()
	_animate(row)


func _fit() -> void:
	if _row and is_instance_valid(_row):
		HellosDoc.fit(_row, size, 14.0)


func _animate(row: Control) -> void:
	var k: float = row.get_meta("fit_scale", 1.0)
	row.scale = Vector2(k, k) * 0.85
	row.modulate.a = 0.0
	var tw := create_tween().set_parallel(true)
	tw.tween_property(row, "scale", Vector2(k, k), 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(row, "modulate:a", 1.0, 0.25)
	# The stamp slams down (a thump), then the stars pop in one by one.
	_stamp.scale = Vector2(2.6, 2.6)
	_stamp.modulate.a = 0.0
	var st := create_tween()
	st.tween_interval(0.55)
	st.tween_property(_stamp, "modulate:a", 1.0, 0.05)
	st.parallel().tween_property(_stamp, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	st.tween_callback(func() -> void: MenuFx.sfx(self, "ui_stamp"))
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


## The promotion: the new rank's insignia, a PROMOTED stamp and the new title, on an index card.
func _promotion(completed: int) -> Control:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiTheme.paint("card_raised", Vector4(26, 18, 26, 18)))
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 18)
	panel.add_child(hb)
	hb.add_child(CampaignArt.picture(CampaignArt.rank_badge(completed), Vector2(96, 96)))
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", -2)
	vb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(vb)
	vb.add_child(HellosDoc.label("PROMOTED! Downwards, naturally.", "DocTitle", 30, HellosDoc.STAMP_RED))
	vb.add_child(HellosDoc.label("You are now %s." % Campaign.rank_title(completed), "DocBody", 20))
	var stamp := HellosDoc.stamp("PROMOTED", HellosDoc.STAMP_GREEN, -8.0, 26)
	stamp.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hb.add_child(stamp)
	return panel


func _objective(o: Dictionary) -> Control:
	return HellosDoc.check_row(String(o["text"]), bool(o["done"]), bool(o["bonus"]), 440)


func _space(h: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, h)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


func _button(text: String, action: Callable, w := 280) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", 19)
	b.custom_minimum_size = Vector2(w, 60)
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
