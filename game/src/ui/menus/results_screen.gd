class_name ResultsScreen
extends Control
## End-of-match screen ("performance review"): a Victory or Defeat ribbon, the branch manager
## celebrating or carrying out his box, your match statistics (MatchRules, replicated in
## Faction.stats), how every branch fared, and Play again / Main menu. "Keep watching" closes it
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


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0.08, 0.02, 0.02, 0.66)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", -40)
	center.add_child(row)
	_card = row

	_mascot = TextureRect.new()
	_mascot.custom_minimum_size = Vector2(420, 620)
	_mascot.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_mascot.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_mascot.size_flags_vertical = Control.SIZE_SHRINK_END
	_mascot.z_index = 2
	_mascot.pivot_offset = Vector2(210, 600)
	row.add_child(_mascot)

	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", -20)
	stack.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(stack)
	var ribbon := PanelContainer.new()
	ribbon.theme_type_variation = "Ribbon"
	ribbon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	ribbon.z_index = 1
	stack.add_child(ribbon)
	_ribbon_title = Label.new()
	_ribbon_title.theme_type_variation = "TitleLight"
	_ribbon_title.add_theme_font_size_override("font_size", 60)
	_ribbon_title.add_theme_constant_override("outline_size", 12)
	ribbon.add_child(_ribbon_title)

	var paper := PanelContainer.new()
	paper.add_theme_stylebox_override("panel", UiTheme.paper_panel(40))
	paper.custom_minimum_size = Vector2(760, 0)
	stack.add_child(paper)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 14)
	paper.add_child(vb)
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 14)
	vb.add_child(spacer)
	_verdict = Label.new()
	_verdict.theme_type_variation = "Bold"
	_verdict.add_theme_font_size_override("font_size", 22)
	_verdict.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_verdict.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_verdict.custom_minimum_size = Vector2(680, 0)
	vb.add_child(_verdict)

	vb.add_child(_heading("Performance review"))
	_stats = GridContainer.new()
	_stats.columns = 2
	_stats.add_theme_constant_override("h_separation", 26)
	_stats.add_theme_constant_override("v_separation", 8)
	vb.add_child(_stats)

	vb.add_child(_heading("Branches"))
	_branches = VBoxContainer.new()
	_branches.add_theme_constant_override("separation", 6)
	vb.add_child(_branches)

	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 18)
	vb.add_child(buttons)
	buttons.add_child(_button("Play again", "heart", func() -> void:
		_unpause()
		play_again.emit()))
	buttons.add_child(_button("Main menu", "exit", func() -> void:
		_unpause()
		quit_to_menu.emit()))
	_appeal = _button("File an appeal", "", func() -> void:
		_unpause()
		load_requested.emit(SaveSlots.latest()))
	_appeal.icon = UiTheme.texture("res://assets/ui/menu/menu_load.png")
	_appeal.tooltip_text = "Reopen your newest save"
	_appeal.visible = false
	buttons.add_child(_appeal)
	var watch := Button.new()
	watch.text = "Keep watching the dungeon"
	watch.theme_type_variation = "RowButton"
	watch.add_theme_font_size_override("font_size", 17)
	watch.add_theme_color_override("font_color", UiTheme.MUTED)
	watch.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	watch.focus_mode = Control.FOCUS_NONE
	watch.pressed.connect(close)
	vb.add_child(watch)


func _heading(text: String) -> Control:
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 10)
	var l := Label.new()
	l.theme_type_variation = "Title"
	l.text = text
	l.add_theme_font_size_override("font_size", 24)
	l.add_theme_color_override("font_color", UiTheme.DEEP_RED)
	hb.add_child(l)
	var line := ColorRect.new()
	line.color = Color(UiTheme.INK, 0.18)
	line.custom_minimum_size = Vector2(0, 2)
	line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hb.add_child(line)
	return hb


func _button(text: String, icon_name: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.icon = UiTheme.icon(icon_name)
	b.expand_icon = true
	b.add_theme_constant_override("icon_max_width", 38)
	b.theme_type_variation = "BigButton"
	b.add_theme_font_size_override("font_size", 28)
	b.custom_minimum_size = Vector2(270, 72)
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(action)
	return b


## Fill in the review for the viewing keeper (faction -1: a spectator) and show it.
func open(state: GameState, faction: int, pause_tree: bool) -> void:
	var me := state.factions[faction] if faction >= 0 and faction < state.factions.size() else null
	_victory = state.winner >= 0 and state.winner == faction
	var lost := me != null and not me.alive
	_appeal.visible = lost and pause_tree and not SaveSlots.latest().is_empty()
	_ribbon_title.text = "VICTORY!" if _victory else ("DEFEAT" if lost else "MATCH OVER")
	_ribbon_title.add_theme_color_override("font_color", Color("ffe08a") if _victory else UiTheme.CREAM)
	_mascot.texture = UiTheme.texture("res://assets/ui/results_%s.png" % ("victory" if _victory or not lost else "defeat"))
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
		_stats.add_child(_stat(r[1], r[2], value))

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
	_card.pivot_offset = _card.size / 2.0
	_card.scale = Vector2(0.8, 0.8)
	_card.modulate.a = 0.0
	var tw := create_tween().set_parallel(true)
	tw.tween_property(_card, "scale", Vector2.ONE, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(_card, "modulate:a", 1.0, 0.25)


static func _who(state: GameState, by: int) -> String:
	if by >= 0 and by < state.factions.size():
		return state.factions[by].display_name
	return "the Heavenly Compliance Department"


static func _clock(ticks: int) -> String:
	var secs := maxi(0, ticks) / Defs.TICK_RATE
	if secs >= 3600:
		return "%d:%02d:%02d" % [secs / 3600, secs / 60 % 60, secs % 60]
	return "%d:%02d" % [secs / 60, secs % 60]


func _stat(icon_name: String, label: String, value: String) -> Control:
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 10)
	hb.custom_minimum_size = Vector2(330, 0)
	var ic := TextureRect.new()
	ic.texture = UiTheme.icon(icon_name)
	ic.custom_minimum_size = Vector2(40, 40)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	hb.add_child(ic)
	var l := Label.new()
	l.theme_type_variation = "Body"
	l.text = label
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(l)
	var v := Label.new()
	v.add_theme_font_override("font", UiTheme.font("title"))
	v.add_theme_font_size_override("font_size", 26)
	v.add_theme_color_override("font_color", UiTheme.INK)
	v.text = value
	hb.add_child(v)
	return hb


func _branch_row(state: GameState, fac: Faction, mine: int) -> Control:
	var panel := PanelContainer.new()
	var you := fac.id == mine
	var sb := UiTheme.flat(Color(1, 0.96, 0.86, 0.9) if you else Color(UiTheme.PAPER_DARK, 0.6), UiTheme.INK if you else Color(UiTheme.INK, 0.35), 2, 10, Vector4(12, 6, 14, 6))
	panel.add_theme_stylebox_override("panel", sb)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 12)
	panel.add_child(hb)
	var chip := PanelContainer.new()
	chip.add_theme_stylebox_override("panel", UiTheme.flat(fac.color, UiTheme.INK, 2, 6, Vector4.ZERO))
	chip.custom_minimum_size = Vector2(22, 22)
	chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hb.add_child(chip)
	var name_l := Label.new()
	name_l.theme_type_variation = "Bold"
	name_l.text = fac.display_name
	name_l.custom_minimum_size = Vector2(150, 0)
	hb.add_child(name_l)
	var who := Label.new()
	who.theme_type_variation = "Small"
	who.text = "You" if you else ("AI · %s" % KeeperAI.LEVEL_TITLES[fac.ai] if fac.ai >= 0 else "Colleague")
	who.custom_minimum_size = Vector2(110, 0)
	hb.add_child(who)
	var status := Label.new()
	status.theme_type_variation = "Body"
	status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hb.add_child(status)
	var ic := TextureRect.new()
	ic.custom_minimum_size = Vector2(32, 32)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	hb.add_child(ic)
	if fac.alive:
		var won := state.winner == fac.id
		status.text = "Last branch standing" if won else "Still open"
		status.add_theme_color_override("font_color", UiTheme.GOOD.darkened(0.15))
		ic.texture = UiTheme.icon("trophy" if won else "heart")
	else:
		status.text = "Closed at %s by %s" % [_clock(fac.defeated_at), _who(state, fac.defeated_by).trim_prefix("the ")]
		status.add_theme_color_override("font_color", UiTheme.BAD)
		ic.texture = UiTheme.icon("audit" if fac.defeated_by == Defs.HEROES else "raid")
	return panel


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
