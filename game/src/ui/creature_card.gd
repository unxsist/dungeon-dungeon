class_name CreatureCard
extends PanelContainer
## Personnel file for one creature in the console's file box (a paper card; the Hud makes it a
## paper surface): portrait, title, level, a stamped label for what it's doing, HP (level-scaled)
## and experience, mood / energy / food as painted meters with their values, wage and wages owed,
## in two columns. Works for heroes and
## rival keepers' creatures too (no needs, no wage; the side shows in the subtitle).

signal closed

## The polaroid's size, and the photo's place in it (fractions of the frame art).
const PHOTO := Vector2(112, 118)
const PHOTO_HOLE := Rect2(0.085, 0.085, 0.83, 0.65)
## The stamped activity label's widest text.
const ACTIVITY_MAX_W := 280.0

var _portrait: TextureRect
var _photo: TextureRect
var _seal: TextureRect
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
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	add_child(row)
	# The photo: the portrait clipped into a paper-clipped polaroid.
	_photo = TextureRect.new()
	_photo.texture = UiTheme.paint_tex("frame_photo")
	_photo.custom_minimum_size = PHOTO
	_photo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_photo.stretch_mode = TextureRect.STRETCH_SCALE
	_photo.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_photo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(_photo)
	_portrait = TextureRect.new()
	_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_portrait.position = PHOTO * PHOTO_HOLE.position
	_portrait.size = PHOTO * PHOTO_HOLE.size
	_portrait.clip_contents = true
	_portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_photo.add_child(_portrait)
	_photo.move_child(_portrait, 0)
	# (The clip sits over the photo: draw the frame's clip again on top.)
	var clip := TextureRect.new()
	clip.texture = UiTheme.paint_tex("paperclip")
	clip.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	clip.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	clip.size = Vector2(16, 34)
	clip.position = Vector2(7, -9)
	clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_photo.add_child(clip)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 3)
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(vb)
	var head := VBoxContainer.new()
	vb.add_child(head)
	var title_row := HBoxContainer.new()
	title_row.add_theme_constant_override("separation", 6)
	head.add_child(title_row)
	_title = Label.new()
	_title.theme_type_variation = "Title"
	_title.add_theme_font_size_override("font_size", 27)
	_title.clip_text = true
	_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_row.add_child(_title)
	_close = Button.new()
	_close.text = "×"
	_close.theme_type_variation = "RowButton"
	_close.add_theme_font_size_override("font_size", 26)
	_close.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_close.focus_mode = Control.FOCUS_NONE
	_close.pressed.connect(func() -> void: closed.emit())
	title_row.add_child(_close)
	# The subtitle, and what it's doing as a stamped label at its end.
	var sub_row := HBoxContainer.new()
	sub_row.add_theme_constant_override("separation", 8)
	head.add_child(sub_row)
	_sub = Label.new()
	_sub.theme_type_variation = "Body"
	_sub.add_theme_font_size_override("font_size", 16)
	_sub.add_theme_color_override("font_color", UiTheme.INK_2)
	_sub.clip_text = true
	_sub.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_sub.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sub.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sub_row.add_child(_sub)
	# paint-float: what it's doing gets its own line (the subtitle keeps its whole width).
	var status_row := HBoxContainer.new()
	status_row.add_theme_constant_override("separation", 8)
	head.add_child(status_row)
	head.add_theme_constant_override("separation", 0)
	_status = PanelContainer.new()
	_status.theme_type_variation = "PillGood"
	_status.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	status_row.add_child(_status)
	_activity = Label.new()
	_activity.theme_type_variation = "TextGood"
	_activity.add_theme_font_size_override("font_size", 15)
	_activity.clip_text = true
	_activity.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_status.add_child(_activity)

	# (The blurb is in the Staff tab's tooltip; the file has no room for it.)
	_blurb = Label.new()
	_blurb.visible = false
	add_child(_blurb)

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
		l.add_theme_font_size_override("font_size", 15)
		l.add_theme_color_override("font_color", UiTheme.INK_2)
		l.custom_minimum_size = Vector2(48, 0)
		hb.add_child(l)
		var pb := ProgressBar.new()
		pb.custom_minimum_size = Vector2(72, 20)
		pb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		pb.show_percentage = false
		var fill := UiTheme.bar_fill(UiTheme.GOOD)
		pb.add_theme_stylebox_override("fill", fill)
		pb.set_meta("fill", fill)
		hb.add_child(pb)
		var v := Label.new()
		v.add_theme_font_override("font", UiTheme.font("tnum"))
		v.add_theme_font_size_override("font_size", 14)
		v.add_theme_color_override("font_color", Color("fffaf0"))
		# paint-float: a thin rim and a soft drop instead of a heavy outline (it smudged at 1440p).
		v.add_theme_color_override("font_outline_color", Color("2a1210", 0.7))
		v.add_theme_constant_override("outline_size", 2)
		v.add_theme_color_override("font_shadow_color", Color("2a1210", 0.55))
		v.add_theme_constant_override("shadow_offset_x", 0)
		v.add_theme_constant_override("shadow_offset_y", 1)
		v.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		v.offset_top = -2
		v.clip_text = true
		v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pb.add_child(v)
		grid.add_child(hb)
		_bars[bar_name] = [hb, pb, v]

	_money_row = HBoxContainer.new()
	_money_row.add_theme_constant_override("separation", 6)
	_money_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_child(_money_row)
	var coin := TextureRect.new()
	coin.texture = CommandButton.cost_tex("gold")
	coin.custom_minimum_size = Vector2(20, 20)
	coin.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	coin.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_money_row.add_child(coin)
	_wage = Label.new()
	_wage.theme_type_variation = "Bold"
	_wage.add_theme_font_size_override("font_size", 15)
	_wage.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_money_row.add_child(_wage)
	_owed = Label.new()
	_owed.theme_type_variation = "TextBad"
	_owed.add_theme_font_size_override("font_size", 14)
	_owed.add_theme_stylebox_override("normal", UiTheme.pill(UiTheme.BAD, Vector4(8, 0, 8, 1), true))
	_money_row.add_child(_owed)
	set_meta("drama", ProfileRows.mount(vb, _title, _sub))  # DRAMA: name, job title, traits

	# Your own staff's file carries the company seal in its corner.
	_seal = TextureRect.new()
	_seal.texture = UiTheme.paint_tex("wax_seal")
	_seal.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_seal.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_seal.custom_minimum_size = Vector2(42, 42)
	_seal.size = Vector2(42, 42)
	_seal.rotation = 0.18
	_seal.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_photo.add_child(_seal)
	_seal.position = Vector2(PHOTO.x - 36, PHOTO.y - 38)


## The round badge portrait's inner square (the photo shows the face, not the badge's ring).
static func photo_of(kind: int) -> Texture2D:
	var tex := UiTheme.portrait(kind)
	if not tex:
		return null
	var at := AtlasTexture.new()
	at.atlas = tex
	var s := tex.get_size()
	at.region = Rect2(s * 0.2, s * 0.6)
	return at


func show_creature(c: Creature, pinned: bool) -> void:
	var cl := ProfileRows.session_client()  # QA: the match's mutators (wages, Glass Ceiling)
	_pinned = pinned
	_close.visible = pinned
	_portrait.texture = photo_of(c.kind)
	_seal.visible = cl != null and c.faction == cl.faction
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
	_activity.text = verb
	# A long activity stops at ACTIVITY_MAX_W (the subtitle keeps some room).
	var f := _activity.get_theme_font("font")
	var w := f.get_string_size(verb, HORIZONTAL_ALIGNMENT_LEFT, -1, _activity.get_theme_font_size("font_size")).x + 2.0 if f else 100.0
	_activity.custom_minimum_size.x = minf(w, ACTIVITY_MAX_W)
	var alarming := c.state in [Defs.CState.FIGHT, Defs.CState.STRIKE, Defs.CState.DAZED, Defs.CState.DOWN]
	var idle := c.state in [Defs.CState.IDLE, Defs.CState.SLEEP, Defs.CState.HELD]
	var col := UiTheme.BAD if alarming else (UiTheme.TAN if idle else UiTheme.GOOD)
	_activity.add_theme_color_override("font_color", UiTheme.INK_BAD if alarming else (UiTheme.INK_2 if idle else UiTheme.INK_GOOD))
	_status.add_theme_stylebox_override("panel", UiTheme.pill(col, Vector4(10, 1, 10, 2), true))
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
	_wage.text = "%d per payday" % wage
	_owed.visible = c.owed > 0
	_owed.text = "Owed %d" % c.owed
	(get_meta("drama") as ProfileRows).show_creature(c)  # DRAMA


func _set_bar(bar_name: String, value: float, color: Color, text: String) -> void:
	var pb: ProgressBar = _bars[bar_name][1]
	pb.value = clampf(value, 0.0, 1.0) * 100.0
	(pb.get_meta("fill") as StyleBoxTexture).modulate_color = color.lightened(0.08)
	(_bars[bar_name][2] as Label).text = text
