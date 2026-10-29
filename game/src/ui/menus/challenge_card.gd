class_name ChallengeCard
extends Control
## The Employee Assessment Centre's card over a running challenge (ChallengeRuntime): the
## briefing before the clock starts (what to do, the medals, your best), and the result at the end
## (the medal, the measured value against the targets, a new personal best), as an assessment form
## on Head Office letterhead (HellosDoc) with the painted medals (docs_medal_*).

signal started
signal retry
signal next_challenge
signal to_list
signal to_menu

var id := ""
var _card: VBoxContainer
var _paper: PanelContainer


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(UiTheme.BG, 0.72)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	var holder := Control.new()
	holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(holder)
	var paper := HellosDoc.page(44)
	paper.name = "Paper"
	paper.custom_minimum_size = Vector2(900, 0)
	paper.mouse_filter = Control.MOUSE_FILTER_STOP
	paper.rotation = deg_to_rad(-0.4)
	holder.add_child(paper)
	_paper = paper
	_card = VBoxContainer.new()
	_card.add_theme_constant_override("separation", 14)
	paper.add_child(_card)
	resized.connect(_fit)
	visible = false


func _fit() -> void:
	if _paper:
		HellosDoc.fit(_paper, size, 20.0)


static func label(text: String, variation: String, size := 0) -> Label:
	var l := Label.new()
	l.text = text
	l.theme_type_variation = variation
	if size > 0:
		l.add_theme_font_size_override("font_size", size)
	return l


static func wrapped(text: String, variation: String, width := 780.0, size := 0) -> Label:
	var l := label(text, variation, size)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(width, 0)
	return l


static func icon_rect(tex: Texture2D, px: float) -> TextureRect:
	var t := TextureRect.new()
	t.texture = tex
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.custom_minimum_size = Vector2(px, px)
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return t


## Tint for the empty medal slot: the cream slot would vanish on paper otherwise.
const EMPTY_TINT := Color(0.8, 0.68, 0.52)


## The painted medal (gold, silver, bronze, or the empty slot for none).
static func medal_icon(medal: int) -> Texture2D:
	var t := UiTheme.paint_tex("docs_medal_" + Challenges.MEDALS[clampi(medal, 0, 3)])
	return t if t else UiTheme.icon("medal_" + Challenges.MEDALS[clampi(medal, 0, 3)])


func _clear() -> void:
	for c in _card.get_children():
		_card.remove_child(c)
		c.queue_free()
	_card.add_child(HellosDoc.letterhead("Employee Assessment Centre", "Assessment %d of %d" % [Challenges.index_of(id) + 1, Challenges.count()]))


## Show the form (after filling it): fitted to the screen.
func _show() -> void:
	visible = true
	_paper.reset_size()
	_fit.call_deferred()


func _header(title_text: String, sub: String) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	_card.add_child(row)
	row.add_child(icon_rect(UiTheme.icon(String(Challenges.info(id).get("icon", "challenges"))), 84))
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 0)
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(vb)
	vb.add_child(HellosDoc.overline(sub))
	vb.add_child(HellosDoc.label(title_text, "DocTitle", 50))


## The medal ladder: one row per medal with what it takes; earned rows get a tick.
func _ladder(earned: int) -> void:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	_card.add_child(box)
	for medal in [3, 2, 1]:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		box.add_child(row)
		row.add_child(icon_rect(medal_icon(medal), 52))
		var name_l := HellosDoc.label(Challenges.MEDAL_NAMES[medal], "DocTitle", 24)
		name_l.custom_minimum_size = Vector2(100, 0)
		name_l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(name_l)
		var what := HellosDoc.label(Challenges.target_text(id, medal), "DocBody", 19)
		what.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(what)
		if earned >= medal:
			var tick := icon_rect(UiTheme.check(true), 30)
			tick.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			row.add_child(tick)


func _buttons(list: Array) -> void:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 14)
	_card.add_child(row)
	for b: Array in list:
		var btn := Button.new()
		btn.text = String(b[0])
		btn.name = String(b[0]).replace(" ", "")
		btn.focus_mode = Control.FOCUS_NONE
		btn.add_theme_font_size_override("font_size", 19)
		btn.custom_minimum_size = Vector2(180, 60)
		if bool(b[2]):
			btn.theme_type_variation = "BigButton"
			btn.add_theme_font_size_override("font_size", 28)
			btn.custom_minimum_size = Vector2(250, 66)
		btn.pressed.connect(b[1])
		row.add_child(btn)


## Before the clock starts: the brief, the objectives, the medals and your best.
func open_briefing(challenge: String) -> void:
	id = challenge
	_clear()
	var lv := Challenges.level(id)
	var m: Dictionary = lv["mission"]
	_header(String(m.get("title", "")), "%s  ·  %s" % [String(Challenges.info(id).get("idea", "")), String(m.get("region", ""))])
	_card.add_child(HellosDoc.paragraph(String(m.get("pitch", "")), 800, 22))
	for para: String in lv["briefing"]:
		_card.add_child(HellosDoc.paragraph(para, 800, 18))
	_card.add_child(HellosDoc.heading("The assessment"))
	for o: Dictionary in Objectives.preview(lv):
		if not o["bonus"]:
			_card.add_child(HellosDoc.check_row(String(o["text"]) + ("  ·  " + String(o["hint"]) if String(o["hint"]) != "" else ""), false, false, 800))
	var over: PackedStringArray = []
	for f: Dictionary in lv["objectives"]["fail"]:
		match String(f.get("kind", "")):
			"time":
				over.append("the clock passes %d:%02d" % [int(f.get("secs", 0)) / 60, int(f.get("secs", 0)) % 60])
			"quit":
				over.append("anyone quits")
	over.append("the Boss falls")
	var fail := HellosDoc.label("Over if " + ", or if ".join(over) + ".", "DocMuted", 16)
	fail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	fail.custom_minimum_size = Vector2(800, 0)
	_card.add_child(fail)
	_card.add_child(HellosDoc.heading("Medals"))
	var rec := Challenges.record_of(Challenges.load_records(), id)
	_ladder(int(rec["medal"]))
	_card.add_child(HellosDoc.label(_best_line(rec), "DocMuted", 16))
	_buttons([["All challenges", func() -> void: to_list.emit(), false],
		["Start the clock", func() -> void:
			visible = false
			started.emit(), true]])
	_show()


func _best_line(rec: Dictionary) -> String:
	if int(rec["tries"]) == 0:
		return "Your record: not attempted yet."
	var best := Challenges.value_text(id, int(rec["best"])) if int(rec["best"]) >= 0 else "no win yet"
	return "Your record: %s medal  ·  best %s  ·  %d tr%s" % [Challenges.MEDAL_NAMES[int(rec["medal"])], best,
		int(rec["tries"]), "y" if int(rec["tries"]) == 1 else "ies"]


## The result: res from Challenges.record(); why: the reason when lost.
func open_result(challenge: String, won: bool, res: Dictionary, why: String) -> void:
	id = challenge
	_clear()
	var medal := int(res.get("medal", 0))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 22)
	_card.add_child(row)
	var big := icon_rect(medal_icon(medal), 150)
	big.name = "Medal"
	row.add_child(big)
	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(vb)
	vb.add_child(HellosDoc.overline("Assessment result  ·  " + Challenges.title(id)))
	var head := "%s medal" % Challenges.MEDAL_NAMES[medal] if won else "Assessment failed"
	vb.add_child(HellosDoc.label(head, "DocTitle", 58, UiTheme.INK if won else UiTheme.INK_BAD))
	if won:
		var by := String(Challenges.rule(id).get("by", "time"))
		var what: String = {"time": "Time", "boss": "Boss health", "gold": "Gold in the bank", "lost": "Staff lost"}.get(by, "Result")
		vb.add_child(HellosDoc.label("%s: %s" % [what, Challenges.value_text(id, int(res.get("value", 0)))], "DocTitle", 28, UiTheme.INK_2))
	else:
		vb.add_child(HellosDoc.paragraph(why, 560, 19))
	if bool(res.get("new_best", false)) and int(res.get("prev_best", -1)) >= 0:
		vb.add_child(HellosDoc.label("New personal best! (was %s)" % Challenges.value_text(id, int(res["prev_best"])), "Bold", 18, UiTheme.INK_GOOD))
	elif bool(res.get("new_medal", false)):
		vb.add_child(HellosDoc.label("A new medal for the trophy cabinet.", "Bold", 18, UiTheme.INK_GOOD))
	var stamp := HellosDoc.stamp("APPROVED" if won else "DENIED", HellosDoc.STAMP_GREEN if won else HellosDoc.STAMP_RED, -10.0, 26)
	stamp.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(stamp)
	_card.add_child(HellosDoc.rule())
	_ladder(medal)
	var lv := Challenges.level(id)
	var key := "debrief_won" if won else "debrief_lost"
	for para: String in lv.get(key, []):
		_card.add_child(HellosDoc.paragraph(para, 800, 18))
	_buttons([["Main menu", func() -> void: to_menu.emit(), false],
		["All challenges", func() -> void: to_list.emit(), false],
		["Retry", func() -> void: retry.emit(), medal < 3],
		["Next challenge", func() -> void: next_challenge.emit(), medal >= 3]])
	_show()
