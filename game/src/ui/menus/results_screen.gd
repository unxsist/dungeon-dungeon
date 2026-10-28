class_name ResultsScreen
extends Control
## End-of-match screen: Head Office's Performance Review, a HellOS document (HellosDoc) with a
## VICTORY / DEFEAT stamp, your match statistics as KPI tiles (MatchRules, replicated in
## Faction.stats), how every branch fared, Lucifer's signature, the branch manager celebrating or
## carrying out his box beside it, and Play again / Main menu. "Keep watching" closes it
## so a defeated keeper can watch the rest of the match. Pauses single player while open.

signal play_again
signal quit_to_menu
## "File an appeal": reopen the newest save (shown after a defeat when there is one).
signal load_requested(slot: String)

const STAT_ROWS := [
	["time", "hourglass", "Time in office"],
	["gold", "gold", "Gold mined"],
	["hired", "staff", "Staff hired"],
	["heroes", "halo_broken", "Heroes defeated"],
	["foes", "foe", "Enemy staff defeated"],
	["lost", "exit", "Staff lost"],
]
const WIN_LINES := [
	"Head office is thrilled. Corner office, here you come.",
	"Every rival branch closed. Employee of the Month, every month.",
	"Quarterly targets: crushed. Rivals: also crushed.",
]
const LOSE_LINES := [
	"Please collect your things. Your stapler stays.",
	"Head office has accepted your resignation. You didn't offer one.",
	"Your branch has been restructured out of existence.",
]

var _paused_tree := false
var _mascot: TextureRect
var _ribbon_title: Label
var _verdict: Label
var _stats: GridContainer
var _branches: VBoxContainer
var _card: Control
var _t := 0.0
var _victory := false
var _appeal: Button
var _stamp: Control
var _doc_title: Label
var _file: Label
var _paper: PanelContainer
var _letterhead: Control
var _over: Label
var _dim: ColorRect
var _glow: TextureRect


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_dim = ColorRect.new()
	_dim.color = Color(UiTheme.BG, 0.8)
	_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_dim)
	# A warm glow behind the page for a win (a soft radial light, nothing drawn on top of it).
	_glow = TextureRect.new()
	var grad := GradientTexture2D.new()
	grad.fill = GradientTexture2D.FILL_RADIAL
	grad.fill_from = Vector2(0.5, 0.5)
	grad.fill_to = Vector2(1.0, 0.5)
	var g := Gradient.new()
	g.set_color(0, Color(UiTheme.GOLD, 0.30))
	g.set_color(1, Color(UiTheme.GOLD, 0.0))
	grad.gradient = g
	_glow.texture = grad
	_glow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_glow.stretch_mode = TextureRect.STRETCH_SCALE
	_glow.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_glow)
	var holder := Control.new()
	holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(holder)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", -30)
	holder.add_child(row)
	_card = row
	resized.connect(_fit)

	_mascot = TextureRect.new()
	_mascot.custom_minimum_size = Vector2(400, 600)
	_mascot.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_mascot.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_mascot.size_flags_vertical = Control.SIZE_SHRINK_END
	_mascot.z_index = 2
	_mascot.pivot_offset = Vector2(200, 580)
	row.add_child(_mascot)

	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 16)
	stack.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(stack)
	var bar := HellosDoc.viewer_bar("Performance_Review.pdf")
	_file = bar as Label
	stack.add_child(bar)
	# The review: a letterhead page for a win, Human Resources' pink slip for a loss.
	_paper = HellosDoc.page(46)
	_paper.custom_minimum_size = Vector2(920, 0)
	_paper.rotation = deg_to_rad(-0.5)
	stack.add_child(_paper)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 14)
	_paper.add_child(vb)
	_letterhead = HellosDoc.letterhead("Human Resources", "Confidential")
	vb.add_child(_letterhead)
	# A paper clip over the page's top edge.
	var clip := HellosDoc.hang(UiTheme.paint_tex("paperclip"), Vector2(36, 86), Vector2(-20, -44), 4.0)
	_letterhead.add_child(clip)
	_letterhead.move_child(clip, 0)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 20)
	vb.add_child(head)
	var names := VBoxContainer.new()
	names.add_theme_constant_override("separation", 0)
	names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(names)
	_over = HellosDoc.overline("Performance review")
	names.add_child(_over)
	_doc_title = HellosDoc.label("", "DocTitle", 54)
	names.add_child(_doc_title)
	_verdict = HellosDoc.label("", "DocBody", 20)
	_verdict.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_verdict.custom_minimum_size = Vector2(540, 0)
	names.add_child(_verdict)
	_stamp = HellosDoc.stamp("VICTORY!", HellosDoc.STAMP_GREEN, -9.0, 40)
	_stamp.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_ribbon_title = _stamp.get_child(1) as Label
	head.add_child(_stamp)

	vb.add_child(HellosDoc.heading("Key performance indicators"))
	_stats = GridContainer.new()
	_stats.columns = 3
	_stats.add_theme_constant_override("h_separation", 14)
	_stats.add_theme_constant_override("v_separation", 12)
	vb.add_child(_stats)

	vb.add_child(HellosDoc.heading("Branch rankings"))
	_branches = VBoxContainer.new()
	_branches.add_theme_constant_override("separation", 2)
	vb.add_child(_branches)
	vb.add_child(HellosDoc.signature())

	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_END
	buttons.add_theme_constant_override("separation", 14)
	stack.add_child(buttons)
	var watch := Button.new()
	watch.text = "Keep watching the dungeon"
	watch.theme_type_variation = "GhostButton"
	watch.add_theme_font_size_override("font_size", 18)
	watch.custom_minimum_size = Vector2(0, 60)
	watch.focus_mode = Control.FOCUS_NONE
	watch.pressed.connect(close)
	buttons.add_child(watch)
	var fill := Control.new()
	fill.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	buttons.add_child(fill)
	_appeal = _button("File an appeal", "", func() -> void:
		_unpause()
		load_requested.emit(SaveSlots.latest()))
	_appeal.visible = false
	buttons.add_child(_appeal)
	buttons.add_child(_button("Main menu", "", func() -> void:
		_unpause()
		quit_to_menu.emit()))
	var again := _button("Play again", "", func() -> void:
		_unpause()
		play_again.emit())
	again.theme_type_variation = "BigButton"
	again.add_theme_font_size_override("font_size", 28)
	again.custom_minimum_size = Vector2(240, 66)
	buttons.add_child(again)


func _button(text: String, icon_name: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.icon = UiTheme.icon(icon_name) if icon_name != "" else null
	b.expand_icon = true
	b.add_theme_constant_override("icon_max_width", 24)
	b.add_theme_font_size_override("font_size", 19)
	b.custom_minimum_size = Vector2(170, 60)
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(action)
	return b


func _fit() -> void:
	if _card and visible:
		HellosDoc.fit(_card, size, 16.0)


## Fill in the review for the viewing keeper (faction -1: a spectator) and show it.
func open(state: GameState, faction: int, pause_tree: bool) -> void:
	var me := state.factions[faction] if faction >= 0 and faction < state.factions.size() else null
	_victory = state.winner >= 0 and state.winner == faction
	var lost := me != null and not me.alive
	_appeal.visible = lost and pause_tree and not SaveSlots.latest().is_empty()
	var word := "VICTORY!" if _victory else ("DEFEAT" if lost else "MATCH OVER")
	HellosDoc.set_stamp(_stamp, word, HellosDoc.STAMP_GREEN if _victory else HellosDoc.STAMP_RED, 40)
	_doc_title.text = me.display_name if me else "Branch review"
	_file.text = "Performance_Review_%s.pdf" % (me.display_name.replace(" ", "_") if me else "Spectator")
	# A loss comes on Human Resources' pink carbon copy, under a colder light.
	_paper.add_theme_stylebox_override("panel", UiTheme.paint("pink_slip", Vector4(46, 40, 46, 36)) if lost
		else UiTheme.paint("docs_letterhead", Vector4(46, 2, 46, 36)))
	_letterhead.visible = not lost
	_over.text = "NOTICE OF TERMINATION  ·  HUMAN RESOURCES" if lost else "PERFORMANCE REVIEW"
	_glow.visible = _victory
	_dim.color = Color("12060a", 0.86) if lost else Color(UiTheme.BG, 0.78)
	_mascot.texture = _mascot_tex("victory" if _victory or not lost else "defeat")
	var pick := (state.map_seed + faction) % 3
	if _victory:
		_verdict.text = "%s is the last branch standing.\n%s" % [me.display_name, WIN_LINES[pick]]
	elif lost:
		_verdict.text = "%s was shut down by %s.\n%s" % [me.display_name, _who(state, me.defeated_by), LOSE_LINES[pick]]
	elif state.winner >= 0:
		_verdict.text = "%s is the last branch standing." % state.factions[state.winner].display_name
	else:
		_verdict.text = "Every branch has been closed. Heaven files the paperwork."

	for ch in _stats.get_children():
		ch.queue_free()
	var stats: Dictionary = me.stats if me else {}
	var end_tick := me.defeated_at if lost else (state.ended_at if state.ended_at >= 0 else state.tick)
	for r: Array in STAT_ROWS:
		var value := ""
		if r[0] == "time":
			value = _clock(end_tick)
		else:
			value = UiTheme.num(int(stats.get(r[0], 0)))
		_stats.add_child(HellosDoc.kpi(r[1], r[2], value, 262.0))

	for ch in _branches.get_children():
		ch.queue_free()
	var order := state.factions.duplicate()
	order.sort_custom(func(a: Faction, b: Faction) -> bool:
		var ka := 1000000 if a.alive else a.defeated_at
		var kb := 1000000 if b.alive else b.defeated_at
		return ka > kb or (ka == kb and a.id < b.id))
	for fac: Faction in order:
		_branches.add_child(_branch_row(state, fac, faction))

	visible = true
	_paused_tree = pause_tree
	if pause_tree:
		get_tree().paused = true
	_fit()
	var k: float = _card.get_meta("fit_scale", 1.0)
	_card.scale = Vector2(k, k) * 0.8
	_card.modulate.a = 0.0
	var tw := create_tween().set_parallel(true)
	tw.tween_property(_card, "scale", Vector2(k, k), 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(_card, "modulate:a", 1.0, 0.25)
	# The stamp slams down (a thump when it lands).
	_stamp.scale = Vector2(2.4, 2.4)
	_stamp.modulate.a = 0.0
	var st := create_tween()
	st.tween_interval(0.5)
	st.tween_property(_stamp, "modulate:a", 1.0, 0.05)
	st.parallel().tween_property(_stamp, "scale", Vector2.ONE, 0.2).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	st.tween_callback(func() -> void: MenuFx.sfx(self, "ui_stamp"))
	st.tween_property(_stamp, "scale", Vector2(1.06, 1.06), 0.06)
	st.tween_property(_stamp, "scale", Vector2.ONE, 0.1)


## The branch manager celebrating or carrying out his box (the painted kit's, else the old sticker).
static func _mascot_tex(which: String) -> Texture2D:
	var t := UiTheme.paint_tex("docs_results_" + which)
	return t if t else UiTheme.texture("res://assets/ui/results_%s.png" % which)


static func _who(state: GameState, by: int) -> String:
	if by >= 0 and by < state.factions.size():
		return state.factions[by].display_name
	return "the Heavenly Compliance Department"


static func _clock(ticks: int) -> String:
	var secs := maxi(0, ticks) / Defs.TICK_RATE
	if secs >= 3600:
		return "%d:%02d:%02d" % [secs / 3600, secs / 60 % 60, secs % 60]
	return "%d:%02d" % [secs / 60, secs % 60]


func _branch_row(state: GameState, fac: Faction, mine: int) -> Control:
	var panel := PanelContainer.new()
	var you := fac.id == mine
	# Your line is marked in highlighter; the others are plain lines on the form.
	panel.add_theme_stylebox_override("panel", UiTheme.paint("chip", Vector4(14, 6, 16, 6), Color("f7dc7a", 0.75)) if you
		else UiTheme.flat(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 0, Vector4(14, 6, 16, 6)))
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 12)
	panel.add_child(hb)
	var chip := HellosDoc.picture(UiTheme.paint_tex("badge_round"), Vector2(22, 22))
	chip.modulate = GameSettings.keeper_color(fac.id, state).lightened(0.15)
	chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hb.add_child(chip)
	var name_l := HellosDoc.label(fac.display_name, "DocTitle", 22)
	name_l.custom_minimum_size = Vector2(190, 0)
	hb.add_child(name_l)
	var who := HellosDoc.label("You" if you else ("AI · %s" % KeeperAI.LEVEL_TITLES[fac.ai] if fac.ai >= 0 else "Colleague"), "DocMuted", 16)
	who.custom_minimum_size = Vector2(120, 0)
	who.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hb.add_child(who)
	var status := HellosDoc.label("", "Bold", 17)
	status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hb.add_child(status)
	var ic := HellosDoc.picture(null, Vector2(30, 30))
	hb.add_child(ic)
	if fac.alive:
		var won := state.winner == fac.id
		status.text = "Last branch standing" if won else "Still open"
		status.add_theme_color_override("font_color", UiTheme.INK_GOOD)
		ic.texture = UiTheme.paint_tex("docs_trophy") if won else UiTheme.paint_tex("kpi_boss")
	else:
		status.text = "Closed at %s by %s" % [_clock(fac.defeated_at), _who(state, fac.defeated_by).trim_prefix("the ")]
		status.add_theme_color_override("font_color", UiTheme.INK_BAD)
		ic.texture = UiTheme.paint_tex("kpi_audit") if fac.defeated_by == Defs.HEROES else UiTheme.icon("raid")
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 2)
	vb.add_child(panel)
	vb.add_child(HellosDoc.rule())
	return vb


func close() -> void:
	visible = false
	_unpause()


func _unpause() -> void:
	if _paused_tree:
		get_tree().paused = false
		_paused_tree = false


func _process(delta: float) -> void:
	if not visible:
		return
	_t += delta
	if _victory:
		_mascot.rotation = sin(_t * 3.0) * 0.04
		_mascot.position.y = -absf(sin(_t * 3.0)) * 14.0
	else:
		_mascot.rotation = sin(_t * 1.2) * 0.015
