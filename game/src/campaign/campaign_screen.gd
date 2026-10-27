class_name CampaignScreen
extends Control
## "Hell, Inc.: Regional Operations": the career map. A painted paper diorama of Hell's districts
## (GPT image, assets/ui/campaign/map.jpg) pinned to Head Office's desk, with a pin per mission
## (locked, open or done, with stars and the best grade), a dotted trail between them, the
## player's paper demon hopping from pin to pin, a bat courier flying memos across and the mail
## cart doing its rounds. Hover or click a pin for its mission card (pitch, objectives, rewards,
## best grade; Start mission). On the left, the Personnel File: rank, stars, what Head Office has
## cleared you for, and "Reset career".
##
## Lays itself out in its parent's rect (a UiRoot, 1920x1080 design units). Emits start_mission
## with the boot dictionary of the chosen mission, or closed (Main menu).

signal start_mission(boot: Dictionary)
signal closed

const MAP_SIZE := Vector2(1536, 1024)
const FILE_W := 500.0
const PIN := 92.0
const CARD_W := 456.0

## The career shown (Campaign.load_career() unless set before _ready).
var career: Dictionary = {}
## Mission selected first (0: the next one to play).
var focus_mission := 0
var selected := 1
var hovered := 0

var _board: Control
var _map: TextureRect
var _trail: Control
var _pins: Array[TextureButton] = []
var _tags: Array[Control] = []
var _hq: Control
var _avatar: TextureRect
var _avatar_at := 1
var _hopping := false
var _bat: TextureRect
var _bat_t := -4.0
var _cart: TextureRect
var _cart_d := 0.0
var _card: PanelContainer
var _card_for := -1
var _file: PanelContainer
var _reset_btn: Button
var _reset_armed := 0.0
var _embers: CPUParticles2D
var _t := 0.0
var _textures := {}


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	if career.is_empty():
		career = Campaign.load_career()
	var next := mini(Campaign.next_mission(career), Campaign.count())
	selected = focus_mission if focus_mission > 0 and Campaign.is_open(career, focus_mission) else next
	_avatar_at = selected
	# Coming back from a won mission: start on the one just done and hop over.
	if focus_mission > 1 and (career["completed"] as Dictionary).has(focus_mission - 1):
		_avatar_at = focus_mission - 1
	for k in ["pin_open", "pin_done", "pin_locked", "avatar", "avatar_hop", "bat1", "bat2", "cart"]:
		_textures[k] = CampaignArt.tex(k)
	_build()
	resized.connect(_layout)
	_layout.call_deferred()
	if _avatar_at != selected:
		get_tree().create_timer(0.9).timeout.connect(func() -> void: _hop_to(selected))


# --- Building ---------------------------------------------------------------------

func _build() -> void:
	var desk := ColorRect.new()
	desk.color = Color("2a0f0c")
	desk.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	desk.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(desk)
	var glow := TextureRect.new()
	var grad := GradientTexture2D.new()
	grad.fill = GradientTexture2D.FILL_RADIAL
	grad.fill_from = Vector2(0.6, 0.55)
	grad.fill_to = Vector2(1.15, 1.1)
	var g := Gradient.new()
	g.set_color(0, Color(0.55, 0.16, 0.08, 0.85))
	g.set_color(1, Color(0.05, 0.01, 0.01, 0.0))
	grad.gradient = g
	glow.texture = grad
	glow.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(glow)

	# The map board: a paper-framed print with the pins, trail and critters on it.
	_board = Control.new()
	_board.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_board)
	var frame := Panel.new()
	var sb := UiTheme.flat(Color("fbf3e2"), Color(UiTheme.INK, 0.6), 3, 8, Vector4.ZERO)
	sb.shadow_color = Color(0, 0, 0, 0.55)
	sb.shadow_size = 18
	sb.shadow_offset = Vector2(6, 10)
	frame.add_theme_stylebox_override("panel", sb)
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.name = "Frame"
	_board.add_child(frame)
	_map = TextureRect.new()
	_map.texture = CampaignArt.tex("map")
	_map.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_map.stretch_mode = TextureRect.STRETCH_SCALE
	_map.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/campaign_map.gdshader")
	_map.material = mat
	_board.add_child(_map)
	_embers = CPUParticles2D.new()
	_embers.amount = 46
	_embers.lifetime = 7.0
	_embers.preprocess = 7.0
	_embers.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	_embers.direction = Vector2(0.15, -1)
	_embers.spread = 18.0
	_embers.gravity = Vector2(0, -6)
	_embers.initial_velocity_min = 12.0
	_embers.initial_velocity_max = 34.0
	_embers.scale_amount_min = 2.0
	_embers.scale_amount_max = 4.5
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1.0, 0.75, 0.3, 0.0))
	ramp.add_point(0.15, Color(1.0, 0.6, 0.2, 0.9))
	ramp.set_color(ramp.get_point_count() - 1, Color(1.0, 0.3, 0.1, 0.0))
	_embers.color_ramp = ramp
	_board.add_child(_embers)
	_trail = Control.new()
	_trail.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_trail.draw.connect(_draw_trail)
	_board.add_child(_trail)
	_cart = _sprite("cart", Vector2(64, 64))
	_board.add_child(_cart)

	_hq = _tag("HEAD OFFICE", "Corner office: Chief Executive Overlord", true)
	_board.add_child(_hq)
	for n in range(1, Campaign.count() + 1):
		var tag := _mission_tag(n)
		_board.add_child(tag)
		_tags.append(tag)
	for n in range(1, Campaign.count() + 1):
		var b := TextureButton.new()
		b.ignore_texture_size = true
		b.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
		b.custom_minimum_size = Vector2(PIN, PIN)
		b.size = Vector2(PIN, PIN)
		b.pivot_offset = Vector2(PIN * 0.5, PIN * 0.95)
		b.focus_mode = Control.FOCUS_NONE
		b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		b.texture_normal = _pin_texture(n)
		b.mouse_entered.connect(func() -> void: hover(n))
		b.mouse_exited.connect(func() -> void:
			if hovered == n:
				hover(0))
		b.gui_input.connect(_on_pin_input.bind(n))
		_board.add_child(b)
		_pins.append(b)
	_avatar = _sprite("avatar", Vector2(84, 90))
	_avatar.pivot_offset = Vector2(42, 88)
	_board.add_child(_avatar)
	_bat = _sprite("bat1", Vector2(76, 76))
	_board.add_child(_bat)

	# The title ribbon over the top edge of the map.
	var ribbon := PanelContainer.new()
	ribbon.theme_type_variation = "Ribbon"
	ribbon.name = "Ribbon"
	ribbon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", -10)
	ribbon.add_child(rv)
	var title := CampaignArt.label("Hell, Inc.: Regional Operations", "TitleLight", 40)
	title.add_theme_constant_override("outline_size", 10)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rv.add_child(title)
	var sub := CampaignArt.label("THE CORPORATE LADDER", "Small", 15, Color("ffe08a"))
	sub.add_theme_constant_override("outline_size", 6)
	sub.add_theme_color_override("font_outline_color", UiTheme.OXBLOOD)
	sub.add_theme_font_override("font", UiTheme.font(700))
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rv.add_child(sub)
	add_child(ribbon)

	var column := VBoxContainer.new()
	column.name = "Column"
	column.add_theme_constant_override("separation", 10)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(column)
	_file = _personnel_file()
	column.add_child(_file)
	_card = PanelContainer.new()
	_card.add_theme_stylebox_override("panel", UiTheme.paper_panel(20))
	_card.custom_minimum_size = Vector2(CARD_W, 0)
	_card.mouse_filter = Control.MOUSE_FILTER_STOP
	_card.rotation = deg_to_rad(0.6)
	column.add_child(_card)

	var hint := CampaignArt.label("Click a pin for its brief  ·  Enter starts  ·  ← → pick  ·  Esc: main menu", "Small", 16, Color(UiTheme.CREAM, 0.75))
	hint.name = "Hint"
	add_child(hint)


func _sprite(key: String, sz: Vector2) -> TextureRect:
	var r := TextureRect.new()
	r.texture = _textures.get(key)
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.size = sz
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


func _pin_texture(n: int) -> Texture2D:
	if (career["completed"] as Dictionary).has(n):
		return _textures["pin_done"]
	return _textures["pin_open"] if Campaign.is_open(career, n) else _textures["pin_locked"]


## A paper name tag under a pin: the district, the mission, and for done missions stars and grade.
func _mission_tag(n: int) -> Control:
	var lv := Campaign.level(n)
	var m: Dictionary = lv["mission"]
	var open := Campaign.is_open(career, n)
	var tag := _tag("%d · %s" % [n, String(m.get("title", ""))], String(m.get("region", "")), false, open)
	if (career["completed"] as Dictionary).has(n):
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 6)
		hb.alignment = BoxContainer.ALIGNMENT_CENTER
		hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hb.add_child(CampaignArt.stars(int(career["stars"].get(n, 1)), 24))
		var g := CampaignArt.label(String(career["grades"].get(n, "")), "Title", 24, CampaignArt.STAMP_RED)
		hb.add_child(g)
		(tag.get_child(0) as VBoxContainer).add_child(hb)
	return tag


func _tag(top: String, bottom: String, big: bool, open := true) -> PanelContainer:
	var p := PanelContainer.new()
	var bg := Color("fff6e4") if open else Color("cbbfae")
	var sb := UiTheme.flat(bg, Color(UiTheme.INK, 0.85), 2, 8, Vector4(10, 3, 10, 4))
	sb.shadow_color = Color(0, 0, 0, 0.35)
	sb.shadow_size = 4
	sb.shadow_offset = Vector2(2, 3)
	p.add_theme_stylebox_override("panel", sb)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", -5)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(vb)
	var t := CampaignArt.label(top, "Title", 24 if big else 19, UiTheme.DEEP_RED if open else UiTheme.MUTED)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(t)
	var b := CampaignArt.label(bottom, "Small", 15 if big else 14, UiTheme.MUTED)
	b.add_theme_font_override("font", UiTheme.font(600))
	b.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(b)
	return p


# --- The Personnel File -------------------------------------------------------------

func _personnel_file() -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UiTheme.paper_panel(22))
	p.custom_minimum_size = Vector2(CARD_W, 0)
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	p.rotation = deg_to_rad(-1.2)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	p.add_child(vb)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	vb.add_child(head)
	head.add_child(CampaignArt.picture(CampaignArt.tex("folder"), Vector2(54, 54)))
	var ht := VBoxContainer.new()
	ht.add_theme_constant_override("separation", -6)
	head.add_child(ht)
	ht.add_child(CampaignArt.label("PERSONNEL FILE", "Title", 28, UiTheme.DEEP_RED))
	ht.add_child(CampaignArt.label("Branch 666 · Employee no. 000000666", "Small", 14, UiTheme.MUTED))
	vb.add_child(_rule())

	var done := Campaign.completed_count(career)
	var who := HBoxContainer.new()
	who.add_theme_constant_override("separation", 12)
	vb.add_child(who)
	var photo := PanelContainer.new()
	photo.add_theme_stylebox_override("panel", UiTheme.flat(Color.WHITE, Color(UiTheme.INK, 0.5), 2, 4, Vector4(5, 5, 5, 5)))
	photo.rotation = deg_to_rad(3.0)
	photo.add_child(CampaignArt.picture(UiTheme.texture("res://assets/ui/mascot.png"), Vector2(78, 90)))
	who.add_child(photo)
	var rank := VBoxContainer.new()
	rank.add_theme_constant_override("separation", 0)
	rank.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	who.add_child(rank)
	rank.add_child(CampaignArt.label("Current rank", "Small", 14, UiTheme.MUTED))
	var rt := CampaignArt.label(Campaign.rank_title(done), "Title", 24)
	rt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rt.custom_minimum_size = Vector2(260, 0)
	rank.add_child(rt)
	var badge := CampaignArt.picture(CampaignArt.rank_badge(done), Vector2(64, 64))
	rank.add_child(badge)

	var next_rank := ""
	var ri := Campaign.rank_index(done)
	if ri + 1 < Campaign.RANKS.size():
		var need := int(Campaign.RANKS[ri + 1][0]) - done
		next_rank = "Next: %s, %d mission%s away" % [Campaign.RANKS[ri + 1][1], need, "" if need == 1 else "s"]
	else:
		next_rank = "The top of the ladder. Try not to look down."
	var nr := CampaignArt.label(next_rank, "Small", 15, UiTheme.MUTED)
	nr.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	nr.custom_minimum_size = Vector2(CARD_W - 50, 0)
	vb.add_child(nr)
	var bar := ProgressBar.new()
	bar.max_value = Campaign.count()
	bar.value = done
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, 14)
	vb.add_child(bar)

	var stats := GridContainer.new()
	stats.columns = 2
	stats.add_theme_constant_override("h_separation", 12)
	stats.add_theme_constant_override("v_separation", 2)
	vb.add_child(stats)
	for r: Array in [["Missions done", "%d / %d" % [done, Campaign.count()]],
			["Stars earned", "%d / %d" % [Campaign.total_stars(career), Campaign.count() * 3]]]:
		var l := CampaignArt.label(r[0], "Body", 17)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		stats.add_child(l)
		var v := CampaignArt.label(r[1], "Title", 20, UiTheme.INK)
		stats.add_child(v)
	vb.add_child(_rule())
	vb.add_child(CampaignArt.label("Cleared by Head Office", "Title", 20, UiTheme.DEEP_RED))
	# (A flow, not a fixed grid: a full career's worth of icons wraps inside the card.)
	var grid := HFlowContainer.new()
	grid.add_theme_constant_override("h_separation", 4)
	grid.add_theme_constant_override("v_separation", 4)
	vb.add_child(grid)
	var names := Campaign.offered_names(mini(Campaign.next_mission(career), Campaign.count() + 1))
	for cat in Campaign.CATEGORIES:
		for name: String in names[cat]:
			if name == "IMP" or name == "SUMMON_IMP":
				continue
			var t := CampaignArt.grant_icon(cat, name)
			if t:
				var icon := CampaignArt.picture(t, Vector2(34, 34))
				icon.tooltip_text = MissionDebrief._grant_name(cat, name)
				icon.mouse_filter = Control.MOUSE_FILTER_PASS
				grid.add_child(icon)
	vb.add_child(_rule())
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 10)
	vb.add_child(buttons)
	var back := Button.new()
	back.text = "Main menu"
	back.icon = UiTheme.icon("exit")
	back.expand_icon = true
	back.add_theme_constant_override("icon_max_width", 28)
	back.focus_mode = Control.FOCUS_NONE
	back.add_theme_font_size_override("font_size", 18)
	back.pressed.connect(func() -> void: closed.emit())
	buttons.add_child(back)
	_reset_btn = Button.new()
	_reset_btn.text = "Reset career"
	_reset_btn.theme_type_variation = "RowButton"
	_reset_btn.focus_mode = Control.FOCUS_NONE
	_reset_btn.add_theme_font_size_override("font_size", 16)
	_reset_btn.add_theme_color_override("font_color", UiTheme.MUTED)
	_reset_btn.pressed.connect(_on_reset)
	buttons.add_child(_reset_btn)
	return p


func _grade_summary() -> String:
	var out := ""
	for n in range(1, Campaign.count() + 1):
		out += String(career["grades"].get(n, "·"))
	return out


func _rule() -> Control:
	var line := ColorRect.new()
	line.color = Color(UiTheme.INK, 0.16)
	line.custom_minimum_size = Vector2(0, 2)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return line


func _on_reset() -> void:
	if _reset_armed <= 0.0:
		_reset_armed = 4.0
		_reset_btn.text = "Really? Click again to shred it"
		_reset_btn.add_theme_color_override("font_color", UiTheme.BAD)
		return
	Campaign.reset_career()
	career = Campaign.load_career()
	_rebuild()


func _rebuild() -> void:
	for c in get_children():
		remove_child(c)
		c.queue_free()
	_pins.clear()
	_tags.clear()
	_card_for = -1
	_reset_armed = 0.0
	selected = 1
	_avatar_at = 1
	_build()
	_layout.call_deferred()


# --- Layout ---------------------------------------------------------------------

## The map's rect, inside the screen right of the Personnel File.
func _map_rect() -> Rect2:
	var area := Rect2(Vector2(FILE_W, 70), size - Vector2(FILE_W + 24, 110))
	var k := minf(area.size.x / MAP_SIZE.x, area.size.y / MAP_SIZE.y)
	var s := MAP_SIZE * k
	return Rect2(area.position + (area.size - s) / 2.0, s)


func pin_point(n: int) -> Vector2:
	var p: Vector2 = Campaign.HQ_PIN if n > Campaign.count() else Campaign.MISSIONS[n - 1]["pin"]
	return p * _board.size


func _layout() -> void:
	var r := _map_rect()
	_board.position = r.position
	_board.size = r.size
	var frame: Control = _board.get_node("Frame")
	frame.position = Vector2(-12, -12)
	frame.size = r.size + Vector2(24, 24)
	_map.position = Vector2.ZERO
	_map.size = r.size
	_trail.size = r.size
	_embers.position = Vector2(r.size.x / 2.0, r.size.y + 10)
	_embers.emission_rect_extents = Vector2(r.size.x / 2.0, 8)
	for i in _pins.size():
		var at := pin_point(i + 1)
		_pins[i].position = at - Vector2(PIN * 0.5, PIN * 0.95)
		var tag := _tags[i]
		tag.reset_size()
		tag.position = at + Vector2(-tag.size.x / 2.0, 6)
	_hq.reset_size()
	_hq.position = pin_point(Campaign.count() + 1) + Vector2(-_hq.size.x / 2.0, 70)
	var ribbon: Control = get_node("Ribbon")
	ribbon.reset_size()
	ribbon.position = Vector2(r.position.x + r.size.x / 2.0 - ribbon.size.x / 2.0, r.position.y - 52)
	var column: Control = get_node("Column")
	column.reset_size()
	column.position = Vector2(22, maxf(8.0, (size.y - column.size.y) / 2.0))
	var hint: Control = get_node("Hint")
	hint.reset_size()
	hint.position = Vector2(r.position.x + r.size.x / 2.0 - hint.size.x / 2.0, r.end.y + 16)
	_place_avatar(pin_point(_avatar_at))
	_trail.queue_redraw()
	_show_card(hovered if hovered > 0 else selected)


func _place_avatar(at: Vector2) -> void:
	_avatar.position = at + Vector2(-PIN * 0.5 - 70, -84)


# --- The trail ------------------------------------------------------------------

func _draw_trail() -> void:
	var done: Dictionary = career["completed"]
	for n in range(1, Campaign.count() + 1):
		var a := pin_point(n) + Vector2(0, -6)
		var b := pin_point(n + 1) + Vector2(0, -6)
		# Walked (both ends done, or the last leg to Head Office): gold. The way to the next
		# mission: marching cream dots. The rest: dark.
		var walked := done.has(n) and (done.has(n + 1) or n == Campaign.count())
		var frontier := done.has(n) and not walked
		var col := Color("ffd45a") if walked else (Color("fff1d0") if frontier else Color(0.15, 0.08, 0.06, 0.75))
		_dots(a, b, col, 7.0 if walked or frontier else 5.5, 22.0, (_t * 18.0) if frontier else 0.0)


## A dotted paper trail from a to b (bowed a little), marching by offset px.
func _dots(a: Vector2, b: Vector2, col: Color, r: float, gap: float, offset: float) -> void:
	var mid := (a + b) / 2.0 + (b - a).orthogonal().normalized() * (b - a).length() * 0.08
	var length := (b - a).length() * 1.05
	var steps := int(length / gap)
	for i in steps:
		var t := (float(i) + fmod(offset / gap, 1.0)) / float(steps)
		if t < 0.06 or t > 0.94:
			continue
		var p := a.lerp(mid, t).lerp(mid.lerp(b, t), t)
		_trail.draw_circle(p + Vector2(1.5, 2.5), r + 1.0, Color(0, 0, 0, 0.35))
		_trail.draw_circle(p, r + 1.5, Color(UiTheme.INK, 0.9))
		_trail.draw_circle(p, r, col)


# --- Mission card ---------------------------------------------------------------

func hover(n: int) -> void:
	hovered = n
	_show_card(n if n > 0 else selected)


func select(n: int) -> void:
	if n < 1 or n > Campaign.count():
		return
	selected = n
	if Campaign.is_open(career, n) and n != _avatar_at:
		_hop_to(n)
	_show_card(hovered if hovered > 0 else n)


func _on_pin_input(e: InputEvent, n: int) -> void:
	if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		if e.double_click and Campaign.is_open(career, n):
			_start(n)
		else:
			select(n)


func _start(n: int) -> void:
	if Campaign.is_open(career, n):
		start_mission.emit(Campaign.boot(n))


func _show_card(n: int) -> void:
	if n < 1 or n > Campaign.count():
		_card.visible = false
		return
	if n != _card_for:
		_card_for = n
		_fill_card(n)
		_card.reset_size()
		var column: Control = get_node_or_null("Column")
		if column:
			column.reset_size()
			column.position.y = maxf(8.0, (size.y - column.size.y) / 2.0)
	_card.visible = true


func _fill_card(n: int) -> void:
	for c in _card.get_children():
		_card.remove_child(c)
		c.queue_free()
	var lv := Campaign.level(n)
	var m: Dictionary = lv["mission"]
	var open := Campaign.is_open(career, n)
	var done := (career["completed"] as Dictionary).has(n)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	_card.add_child(vb)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 16)
	vb.add_child(top)
	var pic := CampaignArt.polaroid(n, 112, -3.0)
	if not open:
		pic.modulate = Color(0.55, 0.5, 0.5)
	top.add_child(pic)
	var names := VBoxContainer.new()
	names.add_theme_constant_override("separation", 2)
	names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(names)
	names.add_child(CampaignArt.label("Mission %d  ·  %s" % [n, String(m.get("region", ""))], "Small", 15, UiTheme.MUTED))
	var t := CampaignArt.label(String(m.get("title", "")), "Title", 26, UiTheme.DEEP_RED)
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	t.custom_minimum_size = Vector2(260, 0)
	names.add_child(t)
	var pitch := CampaignArt.label(String(m.get("pitch", "")), "Body", 16)
	pitch.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	pitch.custom_minimum_size = Vector2(260, 0)
	names.add_child(pitch)
	if done:
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 10)
		hb.add_child(CampaignArt.stars(int(career["stars"].get(n, 1)), 32))
		var best := CampaignArt.label("Best: %s" % String(career["grades"].get(n, "")), "Title", 22, CampaignArt.STAMP_RED)
		best.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		hb.add_child(best)
		names.add_child(hb)

	if not open:
		var lock := HBoxContainer.new()
		lock.add_theme_constant_override("separation", 10)
		lock.add_child(CampaignArt.picture(CampaignArt.tex("lock_chain"), Vector2(44, 44)))
		var l := CampaignArt.label("Locked. Head Office wants \"%s\" done first." % Campaign.title(n - 1), "Bold", 17, UiTheme.MUTED)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size = Vector2(350, 0)
		l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		lock.add_child(l)
		vb.add_child(lock)
		return

	vb.add_child(_rule())
	for spec: Dictionary in lv["objectives"]["primary"]:
		vb.add_child(_goal_row(ObjectivesPanel.art("check_empty"), String(spec.get("text", "")), false))
	for spec: Dictionary in lv["objectives"]["bonus"]:
		vb.add_child(_goal_row(CampaignArt.tex("star_empty"), String(spec.get("text", "")), true))
	var grants: Dictionary = m.get("grants", {})
	if Campaign.clears_anything(grants):
		# Medal, "Reward:" and the icons wrap within the card; the names go underneath.
		var g := HFlowContainer.new()
		g.add_theme_constant_override("h_separation", 6)
		g.add_theme_constant_override("v_separation", 4)
		g.add_child(CampaignArt.picture(CampaignArt.tex("medal"), Vector2(30, 30)))
		var rl := CampaignArt.label("Reward:", "Bold", 16, UiTheme.MUTED)
		rl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		g.add_child(rl)
		var icons := 0
		for cat in Campaign.CATEGORIES:
			for name: String in grants.get(cat, []):
				var tex := CampaignArt.grant_icon(cat, name)
				if tex:
					var ic := CampaignArt.picture(tex, Vector2(34, 34))
					ic.tooltip_text = MissionDebrief._grant_name(cat, name)
					ic.mouse_filter = Control.MOUSE_FILTER_PASS
					g.add_child(ic)
					icons += 1
		vb.add_child(g)
		# The names only when there are few (every icon has its name as a tooltip).
		if icons <= 4:
			var gl := CampaignArt.label(", ".join(Campaign.grant_titles(n)), "Small", 14, UiTheme.MUTED)
			gl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			gl.custom_minimum_size = Vector2(CARD_W - 60, 0)
			vb.add_child(gl)
	var go := Button.new()
	go.text = "Replay mission" if done else "Start mission"
	go.icon = CampaignArt.tex("briefcase")
	go.expand_icon = true
	go.add_theme_constant_override("icon_max_width", 36)
	go.theme_type_variation = "BigButton"
	go.add_theme_font_size_override("font_size", 24)
	go.custom_minimum_size = Vector2(0, 62)
	go.focus_mode = Control.FOCUS_NONE
	go.pressed.connect(_start.bind(n))
	vb.add_child(go)


func _goal_row(icon: Texture2D, text: String, bonus: bool) -> Control:
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 8)
	hb.add_child(CampaignArt.picture(icon, Vector2(24, 24)))
	var l := CampaignArt.label(text, "Bold" if not bonus else "Body", 16, UiTheme.INK if not bonus else UiTheme.MUTED)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(380, 0)
	hb.add_child(l)
	return hb


# --- Life on the map --------------------------------------------------------------

## The paper demon hops to mission n's pin.
func _hop_to(n: int) -> void:
	if _hopping:
		return
	_hopping = true
	var from := _avatar.position
	var to := pin_point(n) + Vector2(-PIN * 0.5 - 70, -84)
	_avatar.texture = _textures.get("avatar_hop")
	_avatar.flip_h = to.x < from.x
	var tw := create_tween()
	var dur := clampf(from.distance_to(to) / 700.0, 0.45, 1.1)
	tw.tween_method(func(t: float) -> void:
		_avatar.position = from.lerp(to, t) + Vector2(0, -sin(t * PI) * (90.0 + from.distance_to(to) * 0.12))
		_avatar.rotation = sin(t * TAU) * 0.15, 0.0, 1.0, dur).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_callback(func() -> void:
		_avatar.texture = _textures.get("avatar")
		_avatar.rotation = 0.0
		_avatar_at = n
		_hopping = false
		var pin := _pins[n - 1]
		var bounce := create_tween()
		bounce.tween_property(pin, "scale", Vector2(1.25, 0.8), 0.08)
		bounce.tween_property(pin, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT))


func _process(delta: float) -> void:
	_t += delta
	if _reset_armed > 0.0:
		_reset_armed -= delta
		if _reset_armed <= 0.0 and _reset_btn:
			_reset_btn.text = "Reset career"
			_reset_btn.add_theme_color_override("font_color", UiTheme.MUTED)
	if _board == null or _board.size.x <= 0:
		return
	# Pins bob; the open one bounces, the hovered one grows.
	for i in _pins.size():
		var n := i + 1
		var b := _pins[i]
		var at := pin_point(n) - Vector2(PIN * 0.5, PIN * 0.95)
		var bob := sin(_t * 2.2 + i * 0.9) * 3.0
		if Campaign.is_open(career, n) and not (career["completed"] as Dictionary).has(n):
			bob = -absf(sin(_t * 3.2)) * 9.0
		b.position = at + Vector2(0, bob)
		var want := 1.18 if n == hovered else (1.08 if n == selected else 1.0)
		if not _hopping or n != _avatar_at:
			b.scale = b.scale.lerp(Vector2(want, want), minf(1.0, delta * 10.0))
	if not _hopping:
		_avatar.position.y = pin_point(_avatar_at).y - 84 + sin(_t * 4.0) * 2.5
		_avatar.rotation = sin(_t * 2.0) * 0.03
	_trail.queue_redraw()
	_tick_bat(delta)
	_tick_cart(delta)


## The bat courier crosses the map with a memo every so often.
func _tick_bat(delta: float) -> void:
	_bat_t += delta
	var period := 16.0
	var t := fmod(_bat_t, period) / 7.0
	if _bat_t < 0.0 or t > 1.0:
		_bat.visible = false
		return
	_bat.visible = true
	var w := _board.size
	var lap := int(_bat_t / period)
	var y0 := w.y * (0.3 + 0.35 * float(lap % 3) / 2.0)
	var right := lap % 2 == 0
	var x := lerpf(-90.0, w.x + 10.0, t) if right else lerpf(w.x + 10.0, -90.0, t)
	_bat.position = Vector2(x, y0 + sin(t * TAU * 2.0) * 26.0 - t * 60.0)
	_bat.flip_h = not right
	_bat.texture = _textures["bat1"] if int(_t * 7.0) % 2 == 0 else _textures["bat2"]


## The mail cart trundles along the walked part of the trail, back and forth.
func _tick_cart(delta: float) -> void:
	var last := clampi(Campaign.next_mission(career), 1, Campaign.count())
	if last < 2:
		_cart.visible = false
		return
	_cart.visible = true
	_cart_d += delta * 0.09
	var legs := last - 1
	var u := fmod(_cart_d, 2.0 * legs)
	var back := u > legs
	if back:
		u = 2.0 * legs - u
	var leg := mini(int(u), legs - 1)
	var f := u - leg
	var a := pin_point(leg + 1) + Vector2(0, -6)
	var b := pin_point(leg + 2) + Vector2(0, -6)
	var mid := (a + b) / 2.0 + (b - a).orthogonal().normalized() * (b - a).length() * 0.08
	var p := a.lerp(mid, f).lerp(mid.lerp(b, f), f)
	_cart.position = p - Vector2(32, 52)
	var going := (b - a).x * (-1.0 if back else 1.0)
	_cart.flip_h = going < 0.0
	_cart.rotation = sin(_t * 9.0) * 0.04


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed):
		return
	match event.keycode:
		KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
			_start(selected)
		KEY_RIGHT, KEY_D:
			if Campaign.is_open(career, selected + 1):
				select(selected + 1)
		KEY_LEFT, KEY_A:
			select(maxi(1, selected - 1))
		KEY_ESCAPE:
			closed.emit()
		_:
			return
	get_viewport().set_input_as_handled()
