class_name ChallengeScreen
extends Control
## The Employee Assessment Centre (main menu "Challenges"): the list of challenges (Challenges)
## with the medal earned and the best result for each, and the selected one's brief, medal targets
## and record, with "Start assessment". On the desk blotter: the list as paper index tabs with the
## painted medal each earned, the brass-plated medal tally, the detail as an assessment form on
## letterhead (HellosDoc). Mounted by MainMenu (open_on / resume_on); `start` carries the boot
## dictionary of the chosen challenge. Dev (screenshots): --challenges-demo shows made-up records.

signal start(boot: Dictionary)
signal closed

var selected := ""
var _rows: Dictionary = {}
var _detail: VBoxContainer
var _records: Dictionary = {}
var _desk: Control


## Open the screen over the main menu (hides its front page; Back brings it back).
static func open_on(menu: Control) -> ChallengeScreen:
	var scr: ChallengeScreen = menu.get_node_or_null("ChallengeScreen")
	if scr == null:
		scr = ChallengeScreen.new()
		scr.name = "ChallengeScreen"
		menu.add_child(scr)
		scr.start.connect(func(boot: Dictionary) -> void:
			if menu.has_method("_go"):
				menu.call("_go", boot)
			elif menu.has_signal("start"):
				menu.emit_signal("start", boot))
		scr.closed.connect(func() -> void:
			scr.visible = false
			if menu.has_method("_close_dialogs"):
				menu.call("_close_dialogs"))
	if menu.has_method("_close_dialogs"):
		menu.call("_close_dialogs")
	if menu.has_method("_set_front"):
		menu.call("_set_front", false)
	scr.refresh()
	scr.visible = true
	MenuFx.sfx(menu, "ui_whoosh")
	return scr


## Back on the menu after a challenge's "All challenges": open the list again.
static func resume_on(menu: Control) -> void:
	var s := (Engine.get_main_loop() as SceneTree).root.get_node_or_null("Session")
	if s and s.has_meta(ChallengeRuntime.MENU_META):
		var what := String(s.get_meta(ChallengeRuntime.MENU_META))
		s.remove_meta(ChallengeRuntime.MENU_META)
		if what == "challenges" and is_instance_valid(menu):
			open_on(menu)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(UiTheme.BG, 0.55)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	var holder := Control.new()
	holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(holder)
	var desk := HellosDoc.blotter(44)
	desk.custom_minimum_size = Vector2(1560, 900)
	holder.add_child(desk)
	_desk = desk
	resized.connect(_fit)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 16)
	desk.add_child(vb)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 18)
	vb.add_child(head)
	head.add_child(ChallengeCard.icon_rect(UiTheme.icon("challenges"), 88))
	var titles := VBoxContainer.new()
	titles.add_theme_constant_override("separation", -2)
	titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(titles)
	titles.add_child(ChallengeCard.label("Employee Assessment Centre", "TitleLight", 52))
	titles.add_child(ChallengeCard.label("Short tests of one skill each. Everything is unlocked. Medals are forever (HR keeps a copy).", "Bold", 18))
	var plate := PanelContainer.new()
	plate.add_theme_stylebox_override("panel", UiTheme.paint("plate", Vector4(34, 8, 34, 10)))
	plate.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(plate)
	var tally := HBoxContainer.new()
	tally.name = "Tally"
	tally.add_theme_constant_override("separation", 8)
	plate.add_child(tally)

	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 28)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(body)
	var list := VBoxContainer.new()
	list.name = "List"
	list.add_theme_constant_override("separation", 8)
	list.custom_minimum_size = Vector2(640, 0)
	body.add_child(list)
	var group := ButtonGroup.new()
	for c: Dictionary in Challenges.LIST:
		var cid := String(c["id"])
		var b := _row(cid, group)
		list.add_child(b)
		_rows[cid] = b
	var lfill := Control.new()
	lfill.size_flags_vertical = Control.SIZE_EXPAND_FILL
	list.add_child(lfill)
	var back := Button.new()
	back.text = "Back"
	back.name = "Back"
	back.focus_mode = Control.FOCUS_NONE
	back.add_theme_font_size_override("font_size", 20)
	back.custom_minimum_size = Vector2(200, 60)
	back.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	back.pressed.connect(func() -> void: closed.emit())
	list.add_child(back)
	var form := HellosDoc.page(40)
	form.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	form.rotation = deg_to_rad(0.4)
	body.add_child(form)
	_detail = VBoxContainer.new()
	_detail.add_theme_constant_override("separation", 12)
	form.add_child(_detail)
	refresh()


func _fit() -> void:
	if _desk:
		HellosDoc.fit(_desk, size, 20.0)


func _row(cid: String, group: ButtonGroup) -> Button:
	var b := Button.new()
	b.name = cid
	b.toggle_mode = true
	b.button_group = group
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(640, 96)
	# A paper index card; the picked one wears the gold frame and its ember glow.
	var tp := Vector4(10, 8, 10, 8)
	b.add_theme_stylebox_override("normal", UiTheme.paint("tile", tp))
	b.add_theme_stylebox_override("hover", UiTheme.paint("tile_hover", tp))
	b.add_theme_stylebox_override("pressed", UiTheme.paint("tile_on", tp))
	b.add_theme_stylebox_override("hover_pressed", UiTheme.paint("tile_on_hover", tp))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	UiTheme.paper(b)
	b.pressed.connect(func() -> void: select(cid))
	var hb := HBoxContainer.new()
	hb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hb.offset_left = 16
	hb.offset_right = -16
	hb.add_theme_constant_override("separation", 16)
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(hb)
	hb.add_child(ChallengeCard.icon_rect(UiTheme.icon(String(Challenges.info(cid).get("icon", "challenges"))), 66))
	var vb := VBoxContainer.new()
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", -4)
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(vb)
	var n := Challenges.index_of(cid) + 1
	vb.add_child(HellosDoc.label("%d. %s" % [n, Challenges.title(cid)], "DocTitle", 30))
	var sub := HellosDoc.label("", "DocMuted", 16)
	sub.name = "Sub"
	vb.add_child(sub)
	var medal := ChallengeCard.icon_rect(ChallengeCard.medal_icon(0), 52)  # inside the row's rim
	medal.name = "Medal"
	hb.add_child(medal)
	for c in [vb, sub, medal]:
		(c as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	return b


## Re-read the records and redraw medals, bests, the tally and the selection.
func refresh() -> void:
	if _detail == null:
		return
	_records = Challenges.load_records()
	var s := get_tree().root.get_node_or_null("Session")
	if s and (s.call("parse_args") as Dictionary).has("challenges-demo"):
		_records = {"strike_breaker": {"medal": 3, "best": 34, "tries": 4, "wins": 3},
			"skeleton_crew": {"medal": 2, "best": 71, "tries": 2, "wins": 1},
			"lean_startup": {"medal": 1, "best": 302, "tries": 1, "wins": 1},
			"red_tape": {"medal": 0, "best": -1, "tries": 2, "wins": 0}}
	for cid: String in _rows:
		var b: Button = _rows[cid]
		var rec := Challenges.record_of(_records, cid)
		var medal: TextureRect = b.find_child("Medal", true, false)
		medal.texture = ChallengeCard.medal_icon(int(rec["medal"]))
		medal.modulate = ChallengeCard.EMPTY_TINT if int(rec["medal"]) == 0 else Color.WHITE
		var sub: Label = b.find_child("Sub", true, false)
		var idea := String(Challenges.info(cid).get("idea", ""))
		if int(rec["best"]) >= 0:
			sub.text = "%s  ·  best %s" % [idea, Challenges.value_text(cid, int(rec["best"]))]
		elif int(rec["tries"]) > 0:
			sub.text = "%s  ·  %d tr%s, no win yet" % [idea, int(rec["tries"]), "y" if int(rec["tries"]) == 1 else "ies"]
		else:
			sub.text = "%s  ·  not attempted" % idea
	var tally: HBoxContainer = find_child("Tally", true, false)
	for c in tally.get_children():
		c.queue_free()
	var t := Challenges.tally(_records)
	for k in [2, 1, 0]:
		tally.add_child(ChallengeCard.icon_rect(ChallengeCard.medal_icon(k + 1), 48))
		var count := ChallengeCard.label("%d/%d" % [t[k], Challenges.count()], "Title", 28)
		count.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		tally.add_child(count)
	if selected == "":
		selected = _first_unfinished()
	select(selected)


func _first_unfinished() -> String:
	for cid in Challenges.ids():
		if int(Challenges.record_of(_records, cid)["medal"]) < 3:
			return cid
	return Challenges.ids()[0]


func select(cid: String) -> void:
	selected = cid
	(_rows[cid] as Button).set_pressed_no_signal(true)
	for c in _detail.get_children():
		_detail.remove_child(c)
		c.queue_free()
	var lv := Challenges.level(cid)
	var m: Dictionary = lv["mission"]
	var n := Challenges.index_of(cid) + 1
	_detail.add_child(HellosDoc.letterhead("Assessment Centre", "Assessment %d of %d" % [n, Challenges.count()]))
	_detail.add_child(HellosDoc.overline(String(Challenges.info(cid).get("idea", "")) + "  ·  " + String(m.get("region", ""))))
	_detail.add_child(HellosDoc.label(String(m.get("title", "")), "DocTitle", 50))
	_detail.add_child(HellosDoc.paragraph(String(m.get("pitch", "")), 640, 22))
	var brief: Array = lv["briefing"]
	if brief.size() > 1:
		_detail.add_child(HellosDoc.paragraph(String(brief[1]), 640, 18))
	_detail.add_child(HellosDoc.heading("The assessment"))
	for o: Dictionary in Objectives.preview(lv):
		if not o["bonus"]:
			_detail.add_child(HellosDoc.check_row(String(o["text"]), false, false, 640))
	_detail.add_child(HellosDoc.heading("Medals"))
	var rec := Challenges.record_of(_records, cid)
	for medal in [3, 2, 1]:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		_detail.add_child(row)
		var pic := ChallengeCard.icon_rect(ChallengeCard.medal_icon(medal), 50)
		if int(rec["medal"]) < medal:  # not earned yet: the medal faded, so each target shows which one it is
			pic.modulate = Color(1, 1, 1, 0.38)
		row.add_child(pic)
		var name_l := HellosDoc.label(Challenges.MEDAL_NAMES[medal], "DocTitle", 24)
		name_l.custom_minimum_size = Vector2(100, 0)
		name_l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(name_l)
		var what := HellosDoc.label(Challenges.target_text(cid, medal), "DocBody", 19)
		what.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(what)
	if int(rec["tries"]) > 0:
		var best := Challenges.value_text(cid, int(rec["best"])) if int(rec["best"]) >= 0 else "no win yet"
		_detail.add_child(HellosDoc.label("Your record: %s  ·  %d tr%s" % [best, int(rec["tries"]),
			"y" if int(rec["tries"]) == 1 else "ies"], "DocMuted", 16))
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_detail.add_child(spacer)
	var go := Button.new()
	go.name = "Start"
	go.text = "Start assessment" if int(rec["tries"]) == 0 else "Try again"
	go.theme_type_variation = "BigButton"
	go.add_theme_font_size_override("font_size", 28)
	go.focus_mode = Control.FOCUS_NONE
	go.custom_minimum_size = Vector2(320, 68)
	go.size_flags_horizontal = Control.SIZE_SHRINK_END
	go.pressed.connect(func() -> void:
		MenuFx.sfx(self, "ui_punch_clock")
		start.emit(Challenges.boot(cid)))
	_detail.add_child(go)
	_fit.call_deferred()


func _unhandled_input(event: InputEvent) -> void:
	if visible and event is InputEventKey and event.pressed and event.physical_keycode == KEY_ESCAPE:
		closed.emit()
		get_viewport().set_input_as_handled()
