class_name CreatureCard
extends PanelContainer
## Personnel file for one creature in the console's detail box: portrait, title, level,
## activity, HP (level-scaled) and experience bars, mood / energy / food bars, wage and wages
## owed, in two columns. Works for heroes and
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
var _pinned := false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 4)
	add_child(vb)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	vb.add_child(head)
	_portrait = TextureRect.new()
	_portrait.custom_minimum_size = Vector2(66, 66)
	_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	head.add_child(_portrait)
	var info := VBoxContainer.new()
	info.add_theme_constant_override("separation", -3)
	info.alignment = BoxContainer.ALIGNMENT_CENTER
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(info)
	_title = Label.new()
	_title.theme_type_variation = "Title"
	_title.add_theme_font_size_override("font_size", 21)
	_title.clip_text = true
	_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	info.add_child(_title)
	_sub = Label.new()
	_sub.theme_type_variation = "Small"
	_sub.add_theme_font_size_override("font_size", 14)
	_sub.clip_text = true
	_sub.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	info.add_child(_sub)
	_activity = Label.new()
	_activity.theme_type_variation = "Bold"
	_activity.add_theme_font_size_override("font_size", 16)
	_activity.clip_text = true
	_activity.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	info.add_child(_activity)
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
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 3)
	vb.add_child(grid)
	for bar_name in ["HP", "XP", "Mood", "Energy", "Food"]:
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 6)
		hb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var l := Label.new()
		l.text = bar_name
		l.theme_type_variation = "Bold"
		l.add_theme_font_size_override("font_size", 14)
		l.custom_minimum_size = Vector2(52, 0)
		hb.add_child(l)
		var pb := ProgressBar.new()
		pb.custom_minimum_size = Vector2(0, 19)
		pb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		pb.show_percentage = false
		var fill := UiTheme.flat(UiTheme.GOOD, UiTheme.INK, 2, 7, Vector4.ZERO)
		pb.add_theme_stylebox_override("fill", fill)
		pb.set_meta("fill", fill)
		hb.add_child(pb)
		var v := Label.new()
		v.theme_type_variation = "Bold"
		v.add_theme_font_size_override("font_size", 13)
		v.add_theme_color_override("font_color", UiTheme.CREAM)
		v.add_theme_color_override("font_outline_color", UiTheme.INK)
		v.add_theme_constant_override("outline_size", 4)
		v.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		v.offset_top = -2
		pb.add_child(v)
		grid.add_child(hb)
		_bars[bar_name] = [hb, pb, v]

	_money_row = HBoxContainer.new()
	_money_row.add_theme_constant_override("separation", 6)
	_money_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_child(_money_row)
	var coin := TextureRect.new()
	coin.texture = UiTheme.icon("gold")
	coin.custom_minimum_size = Vector2(22, 22)
	coin.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	coin.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_money_row.add_child(coin)
	_wage = Label.new()
	_wage.theme_type_variation = "Bold"
	_wage.add_theme_font_size_override("font_size", 14)
	_wage.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_money_row.add_child(_wage)
	_owed = Label.new()
	_owed.add_theme_font_override("font", UiTheme.font("title"))
	_owed.add_theme_font_size_override("font_size", 14)
	_owed.add_theme_color_override("font_color", UiTheme.CREAM)
	_owed.add_theme_stylebox_override("normal", UiTheme.flat(UiTheme.BAD, UiTheme.INK, 2, 6, Vector4(7, 0, 7, 1)))
	_owed.rotation = -0.06
	_money_row.add_child(_owed)
	set_meta("drama", ProfileRows.mount(vb, _title, _sub))  # DRAMA: name, job title, traits


func show_creature(c: Creature, pinned: bool) -> void:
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
	_activity.add_theme_color_override("font_color", UiTheme.BAD if alarming else UiTheme.GOOD.darkened(0.1))
	_blurb.text = UiCatalog.CREATURE_BLURBS.get(c.kind, "")
	var max_hp := float(Defs.max_hp(c.kind, c.level))
	_set_bar("HP", c.hp / max_hp, Color("e0483b") if c.hp > 0 else Color("7a5a4a"), "%d / %d" % [c.hp, int(max_hp)] if c.hp > 0 else "Knocked out")
	var xp_row: bool = not Defs.is_hero(c.kind) and not Defs.creature_prop(c.kind, "worker")
	(_bars["XP"][0] as Control).visible = xp_row
	if xp_row:
		if c.level >= Defs.MAX_LEVEL:
			_set_bar("XP", 1.0, UiTheme.GOLD, "Max level")
		else:
			var need := Defs.xp_to_next(c.level)
			_set_bar("XP", float(c.xp) / need, Color("f2b320"), "%d / %d" % [c.xp, need])
	var needs: bool = Defs.creature_prop(c.kind, "needs")
	for bar_name in ["Mood", "Energy", "Food"]:
		(_bars[bar_name][0] as Control).visible = needs
	if needs:
		_set_bar("Mood", c.mood / 100.0, UiCatalog.mood_color(c.mood), UiCatalog.mood_word(c.mood))
		_set_bar("Energy", c.energy / 100.0, Color("5b8ff0"), "%d%%" % int(c.energy))
		_set_bar("Food", c.food / 100.0, Color("f39a2c"), "%d%%" % int(c.food))
	var wage: int = Defs.cprop(c.kind, "wage", 0)
	_money_row.visible = wage > 0
	_wage.text = "%d / payday" % wage
	_owed.visible = c.owed > 0
	_owed.text = "OWED %d" % c.owed
	(get_meta("drama") as ProfileRows).show_creature(c)  # DRAMA


func _set_bar(bar_name: String, value: float, color: Color, text: String) -> void:
	var pb: ProgressBar = _bars[bar_name][1]
	pb.value = clampf(value, 0.0, 1.0) * 100.0
	(pb.get_meta("fill") as StyleBoxFlat).bg_color = color
	(_bars[bar_name][2] as Label).text = text
