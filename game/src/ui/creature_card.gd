class_name CreatureCard
extends PanelContainer
## Personnel file for one creature in the console's file box (a paper card; the Hud makes it a
## paper surface): portrait, title, level, a stamped label for what it's doing, HP (level-scaled)
## and experience, mood / energy / food as painted meters with their values, wage and wages owed,
## in two columns. Works for heroes and
## rival keepers' creatures too (no needs, no wage; the side shows in the subtitle).

signal closed

var _portrait: TextureRect
var _title: Label
var _sub: Label
var _activity: Label
var _blurb: Label
var _bars: Dictionary = {}
var _wage: Label
var _owed: Label
var _money_row: HBoxContainer
var _close: Button
var _status: PanelContainer
var _pinned := false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 2)
	add_child(vb)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	vb.add_child(head)
	_portrait = TextureRect.new()
	_portrait.custom_minimum_size = Vector2(52, 52)
	_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	head.add_child(_portrait)
	var info := VBoxContainer.new()
	info.add_theme_constant_override("separation", -3)
	info.alignment = BoxContainer.ALIGNMENT_CENTER
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(info)
	_title = Label.new()
	_title.theme_type_variation = "Heading"
	_title.add_theme_font_size_override("font_size", 19)
	_title.clip_text = true
	_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	info.add_child(_title)
	_sub = Label.new()
	_sub.theme_type_variation = "TextMuted"
	_sub.add_theme_font_size_override("font_size", 13)
	_sub.clip_text = true
	_sub.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	info.add_child(_sub)
	# What it's doing, as a status pill.
	var status_row := HBoxContainer.new()
	info.add_child(status_row)
	_status = PanelContainer.new()
	_status.theme_type_variation = "PillGood"
	status_row.add_child(_status)
	_activity = Label.new()
	_activity.theme_type_variation = "TextGood"
	_activity.add_theme_font_size_override("font_size", 13)
	_status.add_child(_activity)
	_close = Button.new()
	_close.text = "×"
	_close.theme_type_variation = "RowButton"
	_close.add_theme_font_size_override("font_size", 26)
	_close.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_close.focus_mode = Control.FOCUS_NONE
	_close.pressed.connect(func() -> void: closed.emit())
	head.add_child(_close)

	# (The blurb is in the Staff tab's tooltip; the file has no room for it.)
	_blurb = Label.new()
	_blurb.visible = false

	# Bars in two columns, the value written on the bar.
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 18)
	grid.add_theme_constant_override("v_separation", 1)
	vb.add_child(grid)
	for bar_name in ["HP", "XP", "Mood", "Energy", "Food"]:
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 6)
		hb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var l := Label.new()
		l.text = bar_name
		l.theme_type_variation = "TextMuted"
		l.add_theme_font_size_override("font_size", 13)
		l.custom_minimum_size = Vector2(48, 0)
		hb.add_child(l)
		var pb := ProgressBar.new()
		pb.custom_minimum_size = Vector2(0, 10)
		pb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		pb.show_percentage = false
		var fill := UiTheme.bar_fill(UiTheme.GOOD)
		pb.add_theme_stylebox_override("fill", fill)
		pb.set_meta("fill", fill)
		hb.add_child(pb)
		var v := Label.new()
		v.theme_type_variation = "Small"
		v.add_theme_font_override("font", UiTheme.font("tnum"))
		v.add_theme_font_size_override("font_size", 12)
		v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		v.custom_minimum_size = Vector2(62, 0)
		v.clip_text = true
		hb.add_child(v)
		grid.add_child(hb)
		_bars[bar_name] = [hb, pb, v]

	_money_row = HBoxContainer.new()
	_money_row.add_theme_constant_override("separation", 6)
	_money_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_child(_money_row)
	var coin := TextureRect.new()
	coin.texture = UiTheme.kpi_icon("gold")
	coin.custom_minimum_size = Vector2(22, 22)
	coin.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	coin.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_money_row.add_child(coin)
	_wage = Label.new()
	_wage.theme_type_variation = "Small"
	_wage.add_theme_font_size_override("font_size", 13)
	_wage.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_money_row.add_child(_wage)
	_owed = Label.new()
	_owed.theme_type_variation = "TextBad"
	_owed.add_theme_font_size_override("font_size", 12)
	_owed.add_theme_stylebox_override("normal", UiTheme.pill(UiTheme.BAD, Vector4(8, 0, 8, 1), true))
	_money_row.add_child(_owed)
	set_meta("drama", ProfileRows.mount(vb, _title, _sub))  # DRAMA: name, job title, traits


func show_creature(c: Creature, pinned: bool) -> void:
	var cl := ProfileRows.session_client()  # QA: the match's mutators (wages, Glass Ceiling)
	_pinned = pinned
	_close.visible = pinned
	_portrait.texture = UiTheme.portrait(c.kind)
	_title.text = Defs.creature_title(c.kind)
	var side := ""
	if c.faction == Defs.NEUTRAL:
		# Explore: dozing applicants, disgruntled ex-employees and outpost guards belong to nobody.
		side = "  ·  Heavenly field office" if Defs.is_hero(c.kind) else "  ·  Unaffiliated"
	elif Defs.is_hero(c.kind):
		side = "  ·  Heaven"
	elif Session.client and c.faction != Session.client.faction and c.faction < Session.client.state.factions.size():
		side = "  ·  " + Session.client.state.factions[c.faction].display_name
	_sub.text = "Level %d  ·  %s%s" % [c.level, Defs.creature_prop(c.kind, "name"), side]
	var verb := UiCatalog.activity(c)
	_activity.text = "● " + verb
	var alarming := c.state in [Defs.CState.FIGHT, Defs.CState.STRIKE, Defs.CState.DAZED, Defs.CState.DOWN]
	var idle := c.state in [Defs.CState.IDLE, Defs.CState.SLEEP, Defs.CState.HELD]
	var col := UiTheme.BAD if alarming else (UiTheme.TAN if idle else UiTheme.GOOD)
	_activity.add_theme_color_override("font_color", UiTheme.INK_BAD if alarming else (UiTheme.INK_2 if idle else UiTheme.INK_GOOD))
	_status.add_theme_stylebox_override("panel", UiTheme.pill(col, Vector4(8, 0, 9, 1), true))
	_blurb.text = UiCatalog.CREATURE_BLURBS.get(c.kind, "")
	var max_hp := float(Defs.max_hp(c.kind, c.level))
	_set_bar("HP", c.hp / max_hp, UiTheme.LAVA_HI if c.hp > 0 else UiTheme.INK_3, "%d / %d" % [c.hp, int(max_hp)] if c.hp > 0 else "Knocked out")
	var xp_row: bool = not Defs.is_hero(c.kind) and not Defs.creature_prop(c.kind, "worker")
	(_bars["XP"][0] as Control).visible = xp_row
	if xp_row:
		var cap := Mutators.max_level(cl.state) if cl and cl.is_ready() else Defs.MAX_LEVEL  # QA: Glass Ceiling
		if c.level >= cap:
			_set_bar("XP", 1.0, UiTheme.GOLD, "Max level" if cap == Defs.MAX_LEVEL else "Glass ceiling")
		else:
			var need := Defs.xp_to_next(c.level)
			_set_bar("XP", float(c.xp) / need, UiTheme.GOLD, "%d / %d" % [c.xp, need])
	var needs: bool = Defs.creature_prop(c.kind, "needs")
	for bar_name in ["Mood", "Energy", "Food"]:
		(_bars[bar_name][0] as Control).visible = needs
	if needs:
		_set_bar("Mood", c.mood / 100.0, UiCatalog.mood_color(c.mood), UiCatalog.mood_word(c.mood))
		_set_bar("Energy", c.energy / 100.0, UiTheme.INFO, "%d%%" % int(c.energy))
		_set_bar("Food", c.food / 100.0, Color("ff8a3d"), "%d%%" % int(c.food))
	var wage: int = Mutators.wage_of(cl.state, c) if cl and cl.is_ready() else int(Defs.cprop(c.kind, "wage", 0))  # QA
	_money_row.visible = wage > 0 or c.owed > 0
	_wage.text = "%d / payday" % wage
	_owed.visible = c.owed > 0
	_owed.text = "Owed %d" % c.owed
	(get_meta("drama") as ProfileRows).show_creature(c)  # DRAMA


func _set_bar(bar_name: String, value: float, color: Color, text: String) -> void:
	var pb: ProgressBar = _bars[bar_name][1]
	pb.value = clampf(value, 0.0, 1.0) * 100.0
	(pb.get_meta("fill") as StyleBoxTexture).modulate_color = color.lightened(0.08)
	(_bars[bar_name][2] as Label).text = text
