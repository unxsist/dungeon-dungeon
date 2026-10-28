class_name ChallengeScreen
extends Control
## The Employee Assessment Centre (main menu "Challenges"): the list of challenges (Challenges)
## with the medal earned and the best result for each, and the selected one's brief, medal targets
## and record, with "Start assessment". Built from UiTheme variations and frames only, so the
## HellOS reskin applies. Mounted by MainMenu (open_on / resume_on); `start` carries the boot
## dictionary of the chosen challenge. Dev (screenshots): --challenges-demo shows made-up records.

signal start(boot: Dictionary)
signal closed

var selected := ""
var _rows: Dictionary = {}
var _detail: VBoxContainer
var _records: Dictionary = {}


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
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	var paper := PanelContainer.new()
	paper.custom_minimum_size = Vector2(1480, 860)
	center.add_child(paper)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 14)
	paper.add_child(vb)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 16)
	vb.add_child(head)
	head.add_child(ChallengeCard.icon_rect(UiTheme.icon("challenges"), 84))
	var titles := VBoxContainer.new()
	titles.add_theme_constant_override("separation", 0)
	titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(titles)
	titles.add_child(ChallengeCard.label("Employee Assessment Centre", "Title", 46))
	titles.add_child(ChallengeCard.label("Short tests of one skill each. Everything is unlocked. Medals are forever (HR keeps a copy).", "Small"))
	var tally := HBoxContainer.new()
	tally.name = "Tally"
	tally.add_theme_constant_override("separation", 6)
	tally.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(tally)

	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 22)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(body)
	var list := VBoxContainer.new()
	list.name = "List"
	list.add_theme_constant_override("separation", 6)
	list.custom_minimum_size = Vector2(700, 0)
	body.add_child(list)
	var group := ButtonGroup.new()
	for c: Dictionary in Challenges.LIST:
		var cid := String(c["id"])
		var b := _row(cid, group)
		list.add_child(b)
		_rows[cid] = b
	var well := PanelContainer.new()
	well.theme_type_variation = "Chip"
	well.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(well)
	_detail = VBoxContainer.new()
	_detail.add_theme_constant_override("separation", 12)
	well.add_child(_detail)

	var foot := HBoxContainer.new()
	foot.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_child(foot)
	var back := Button.new()
	back.text = "Back"
	back.name = "Back"
	back.focus_mode = Control.FOCUS_NONE
	back.custom_minimum_size = Vector2(200, 60)
	back.pressed.connect(func() -> void: closed.emit())
	foot.add_child(back)
	refresh()


func _row(cid: String, group: ButtonGroup) -> Button:
	var b := Button.new()
	b.name = cid
	b.theme_type_variation = "RowButton"
	b.toggle_mode = true
	b.button_group = group
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(700, 92)
	b.pressed.connect(func() -> void: select(cid))
	var hb := HBoxContainer.new()
	hb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hb.offset_left = 10
	hb.offset_right = -10
	hb.add_theme_constant_override("separation", 14)
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(hb)
	hb.add_child(ChallengeCard.icon_rect(UiTheme.icon(String(Challenges.info(cid).get("icon", "challenges"))), 62))
	var vb := VBoxContainer.new()
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", -2)
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(vb)
	var n := Challenges.index_of(cid) + 1
	vb.add_child(ChallengeCard.label("%d. %s" % [n, Challenges.title(cid)], "Title", 27))
	var sub := ChallengeCard.label("", "Small")
	sub.name = "Sub"
	vb.add_child(sub)
	var medal := ChallengeCard.icon_rect(ChallengeCard.medal_icon(0), 64)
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
		tally.add_child(ChallengeCard.icon_rect(ChallengeCard.medal_icon(k + 1), 46))
		tally.add_child(ChallengeCard.label("%d/%d" % [t[k], Challenges.count()], "Title", 26))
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
		c.queue_free()
	var lv := Challenges.level(cid)
	var m: Dictionary = lv["mission"]
	_detail.add_child(ChallengeCard.label(String(Challenges.info(cid).get("idea", "")).to_upper() + "  ·  " + String(m.get("region", "")), "Small"))
	_detail.add_child(ChallengeCard.label(String(m.get("title", "")), "Title", 38))
	_detail.add_child(ChallengeCard.wrapped(String(m.get("pitch", "")), "Bold", 640, 21))
	var brief: Array = lv["briefing"]
	if brief.size() > 1:
		_detail.add_child(ChallengeCard.wrapped(String(brief[1]), "Body", 640))
	_detail.add_child(ChallengeCard.label("The assessment", "Title", 24))
	for o: Dictionary in Objectives.preview(lv):
		if not o["bonus"]:
			_detail.add_child(ChallengeCard.wrapped("•  " + String(o["text"]), "Body", 640))
	_detail.add_child(ChallengeCard.label("Medals", "Title", 24))
	var rec := Challenges.record_of(_records, cid)
	for medal in [3, 2, 1]:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		_detail.add_child(row)
		row.add_child(ChallengeCard.icon_rect(ChallengeCard.medal_icon(medal if int(rec["medal"]) >= medal else 0), 40))
		row.add_child(ChallengeCard.label(Challenges.MEDAL_NAMES[medal], "Bold"))
		row.add_child(ChallengeCard.label(Challenges.target_text(cid, medal), "Body"))
	if int(rec["tries"]) > 0:
		var best := Challenges.value_text(cid, int(rec["best"])) if int(rec["best"]) >= 0 else "no win yet"
		_detail.add_child(ChallengeCard.label("Your record: %s  ·  %d tr%s" % [best, int(rec["tries"]),
			"y" if int(rec["tries"]) == 1 else "ies"], "Small"))
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_detail.add_child(spacer)
	var go := Button.new()
	go.name = "Start"
	go.text = "Start assessment" if int(rec["tries"]) == 0 else "Try again"
	go.theme_type_variation = "BigButton"
	go.focus_mode = Control.FOCUS_NONE
	go.custom_minimum_size = Vector2(320, 66)
	go.size_flags_horizontal = Control.SIZE_SHRINK_END
	go.pressed.connect(func() -> void:
		MenuFx.sfx(self, "ui_punch_clock")
		start.emit(Challenges.boot(cid)))
	_detail.add_child(go)


func _unhandled_input(event: InputEvent) -> void:
	if visible and event is InputEventKey and event.pressed and event.physical_keycode == KEY_ESCAPE:
		closed.emit()
		get_viewport().set_input_as_handled()
