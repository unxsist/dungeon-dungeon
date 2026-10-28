class_name CampaignScreen
extends Control
## The career map: "the corporate ladder", and in Hell, promotion means going down. Hell, Inc.'s
## headquarters as a 3D cross-section of the ground (TowerView, rendered into a SubViewport with
## its own world): a drab office block on the street, and under it one basement level per campaign
## mission, B1 to B12, down to the Executive Suite at the core, with the player's paper imp riding
## the elevator car down the shaft. Pick a level with the mouse (hover shows its card, click rides
## there, double-click starts), the wheel (down = deeper) or the arrow keys; Enter starts the
## mission the car stopped at. The panels are Head Office's paperwork (HellosDoc, the painted kit):
## on the left the Personnel File, a manila folder holding your ID photo, rank and insignia, career
## progress, stars and the access Head Office has cleared you for (Main menu, Reset career); on the
## right the mission card, a work order on brass-framed paper (key, status stamp, the pitch, the
## objectives and stretch goals, rewards, best grade, Start/Replay); at the top the brass floor
## dial over the shaft; at the bottom the key hints on a brass plate.
##
## Dev flags (read here): --campaign-overview stays on the whole cross-section,
## --campaign-themes=a,b,... dresses levels 1, 2, ... in those themes (art review),
## --campaign-photos runs TowerPhotos.
##
## Lays itself out in its parent's rect (a UiRoot, 1920x1080 design units). Emits start_mission
## with the boot dictionary of the chosen mission, or closed (Main menu).

signal start_mission(boot: Dictionary)
signal closed

const SIDE_W := 452.0
## The floor dial's width (UI units).
const DIAL_W := 220.0
const MARGIN := 30.0
## The opening glide from the street down to the car (seconds).
const GLIDE := 1.6

## The career shown (Campaign.load_career() unless set before _ready).
var career: Dictionary = {}
## Mission selected first (0: the next one to play).
var focus_mission := 0
## The mission picked: where the car is (or is riding to).
var selected := 1
## The level under the mouse (0: none).
var hovered := 0
## The level the car stopped at last (it may be riding away from it).
var car_floor: int:
	get:
		return tower.car_floor if tower else 0

var tower: TowerView
var _vp: SubViewport
var _view: TextureRect
var _card: PanelContainer
var _card_for := -1
var _file: PanelContainer
var _column: VBoxContainer
var _indicator: PanelContainer
var _ind_num: Label
var _ind_up: Label
var _ind_down: Label
var _needle: TextureRect
var _hint: Control
var _reset_btn: Button
var _reset_armed := 0.0
var _last_click := -10.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	if CampaignRuntime.cmd_args().has("campaign-photos"):
		add_child(TowerPhotos.new())
		return
	if career.is_empty():
		career = Campaign.load_career()
	var next := mini(Campaign.next_mission(career), Campaign.count())
	selected = focus_mission if focus_mission > 0 and Campaign.is_open(career, focus_mission) else next
	# The car starts where the player was: on the mission just done when coming back from a
	# win (it then rides down), at the street on a new career, else at the picked level.
	var start := selected
	var veil := 0
	var last := Campaign.count()
	var all_done := Campaign.next_mission(career) > last
	if focus_mission == last and all_done:
		# Back from the last mission: down to the Executive Suite, whose lights come on.
		start = last
		selected = last + 1
		veil = last + 1
	elif focus_mission > 1 and (career["completed"] as Dictionary).has(focus_mission - 1):
		start = focus_mission - 1
		# Back from a win: the next level's excavation is done when the car gets there.
		if not (career["completed"] as Dictionary).has(focus_mission):
			veil = focus_mission
	elif Campaign.completed_count(career) == 0 and focus_mission <= 1:
		start = 0
	_build_view(start, veil, start if veil > 0 else 0)
	_build_ui()
	resized.connect(_layout)
	_layout.call_deferred()
	# Open at the street and glide down to the car (--campaign-overview: stay on the whole thing).
	var args := CampaignRuntime.cmd_args()
	var ride_at := 0.9
	if args.has("campaign-overview"):
		tower.overview = 1.0
	elif not args.has("campaign-hover"):
		tower.glide_in(0.2, GLIDE)
		ride_at = GLIDE + 0.3
	if veil > 0:
		get_tree().create_timer(ride_at).timeout.connect(func() -> void:
			if is_instance_valid(tower):
				tower.stamp_plaque(start))
		ride_at += 0.6
	if start != selected:
		get_tree().create_timer(ride_at).timeout.connect(func() -> void:
			if is_instance_valid(tower):
				tower.ride_to(selected))


# --- The cross-section ------------------------------------------------------------------------

func _build_view(start: int, veil: int, stamp: int) -> void:
	_vp = SubViewport.new()
	_vp.own_world_3d = true
	_vp.msaa_3d = Viewport.MSAA_4X
	_vp.size = Vector2i(1600, 900)
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_vp)
	tower = TowerView.new()
	var args := CampaignRuntime.cmd_args()
	if args.has("campaign-themes"):
		tower.themes = String(args["campaign-themes"]).split(",")
	_vp.add_child(tower)
	tower.setup(career, start, veil, stamp)
	tower.passing.connect(_on_passing)
	tower.arrived.connect(func(n: int) -> void:
		if n == tower.veiled:
			tower.unveil(n))
	_view = TextureRect.new()
	_view.name = "Tower"
	_view.texture = _vp.get_texture()
	_view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_view.stretch_mode = TextureRect.STRETCH_SCALE
	_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_view.mouse_filter = Control.MOUSE_FILTER_STOP
	_view.gui_input.connect(_on_view_input)
	_view.mouse_exited.connect(func() -> void: hover(0))
	add_child(_view)


## Render the map at the rect's real pixel size (sharp at any window or --shot-size).
func _fit_viewport() -> void:
	if not _vp or not is_inside_tree():
		return
	var k := get_global_transform_with_canvas().get_scale().x * get_viewport().get_final_transform().get_scale().x
	var want := Vector2i(clampi(roundi(size.x * k), 64, 3840), clampi(roundi(size.y * k), 64, 2160))
	if _vp.size != want:
		_vp.size = want


func _view_point(local: Vector2) -> Vector2:
	return local * Vector2(_vp.size) / _view.size


func _on_view_input(e: InputEvent) -> void:
	if e is InputEventMouseMotion:
		var n := tower.floor_at(_view_point(e.position))
		hover(n if n >= 1 and n <= tower.top_floor() else 0)
	elif e is InputEventMouseButton and e.pressed:
		match e.button_index:
			MOUSE_BUTTON_WHEEL_DOWN:
				_step(1)
			MOUSE_BUTTON_WHEEL_UP:
				_step(-1)
			MOUSE_BUTTON_LEFT:
				var n := tower.floor_at(_view_point(e.position))
				if n == tower.top_floor() and _rideable(n):
					select(n)
					return
				if n < 1 or n > Campaign.count():
					return
				if (e.double_click or (n == selected and Time.get_ticks_msec() / 1000.0 - _last_click < 0.4)) and Campaign.is_open(career, n):
					_start(n)
				elif Campaign.is_open(career, n):
					select(n)
				else:
					tower.refuse()
				_last_click = Time.get_ticks_msec() / 1000.0


## One level deeper (+1: the next mission) or back up (-1) from the picked one; a locked level
## makes the car shake.
func _step(dir: int) -> void:
	var n := selected + dir
	if n < 1:
		return
	if not _rideable(n):
		tower.refuse()
		return
	select(n)


## The car stops at open levels, and at the Executive Suite once every level is cleared.
func _rideable(n: int) -> bool:
	if n == Campaign.count() + 1:
		return Campaign.next_mission(career) > Campaign.count()
	return n >= 1 and n <= Campaign.count() and Campaign.is_open(career, n)


# --- The UI around it -----------------------------------------------------------------

func _build_ui() -> void:
	# Soft vignettes behind the side columns keep the paper readable over the sky.
	for side in [0, 1]:
		var shade := TextureRect.new()
		var grad := GradientTexture2D.new()
		grad.fill_from = Vector2(0.0 if side == 0 else 1.0, 0.5)
		grad.fill_to = Vector2(1.0 if side == 0 else 0.0, 0.5)
		var g := Gradient.new()
		g.set_color(0, Color(UiTheme.BG, 0.78))
		g.set_color(1, Color(UiTheme.BG, 0.0))
		grad.gradient = g
		shade.texture = grad
		shade.name = "Shade%d" % side
		shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
		shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		shade.stretch_mode = TextureRect.STRETCH_SCALE
		add_child(shade)

	_column = VBoxContainer.new()
	_column.name = "Column"
	_column.add_theme_constant_override("separation", 14)
	_column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_column)
	_column.add_child(_title())
	_file = _personnel_file()
	_column.add_child(_file)

	_card = PanelContainer.new()
	_card.name = "Card"
	_card.add_theme_stylebox_override("panel", UiTheme.paint("card_raised", Vector4(30, 26, 30, 28)))
	UiTheme.paper(_card)
	_card.custom_minimum_size = Vector2(SIDE_W, 0)
	_card.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_card)

	_indicator = _floor_indicator()
	add_child(_indicator)

	_hint = PanelContainer.new()
	_hint.name = "Hint"
	_hint.add_theme_stylebox_override("panel", UiTheme.paint("plate", Vector4(30, 8, 30, 10)))
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var keys := HBoxContainer.new()
	keys.add_theme_constant_override("separation", 8)
	_hint.add_child(keys)
	for pair: Array in [["↓ ↑", "ride the elevator"], ["Click", "a level"], ["Enter", "start"], ["Esc", "main menu"]]:
		var cap := PanelContainer.new()
		cap.theme_type_variation = "Kbd"
		keys.add_child(cap)
		cap.add_child(CampaignArt.label(pair[0], "KbdText", 15))
		var l := CampaignArt.label(pair[1], "Bold", 17, UiTheme.TEXT)
		l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		keys.add_child(l)
	add_child(_hint)
	_update_indicator(tower.car_floor)


func _title() -> Control:
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 0)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(CampaignArt.label("CAREER", "Caption", 14, UiTheme.GOLD))
	vb.add_child(CampaignArt.label("Hell, Inc. Headquarters", "TitleLight", 44))
	var sub := CampaignArt.label("The corporate ladder. In Hell, promotion means going down.", "Bold", 17, UiTheme.TEXT_2)
	sub.add_theme_color_override("font_outline_color", Color("2a1210"))
	sub.add_theme_constant_override("outline_size", 6)
	vb.add_child(sub)
	return vb


## The elevator's level indicator: the brass floor dial over the lift door, its needle swinging from
## G to HQ as the car rides, and under it a brass plate with the level (G, B1..B12, HQ) between
## arrows that light while the car moves.
func _floor_indicator() -> PanelContainer:
	var p := PanelContainer.new()
	p.name = "Indicator"
	p.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", -10)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(vb)
	# The dial and its needle and hub cap, laid out as in the painting (DIAL_* in its units).
	var dial := Control.new()
	dial.custom_minimum_size = Vector2(DIAL_W, DIAL_W * 118.0 / 210.0)
	dial.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	dial.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(dial)
	var k := DIAL_W / 210.0
	var face := CampaignArt.picture(UiTheme.paint_tex("docs_floor_dial"), dial.custom_minimum_size)
	face.size = dial.custom_minimum_size
	dial.add_child(face)
	_needle = CampaignArt.picture(UiTheme.paint_tex("docs_dial_needle"), Vector2(15.6, 64.2) * k)
	_needle.stretch_mode = TextureRect.STRETCH_SCALE
	_needle.size = _needle.custom_minimum_size
	_needle.position = Vector2(97.5, 30.3) * k
	_needle.pivot_offset = Vector2(105.3 - 97.5, 102.0 - 30.3) * k
	dial.add_child(_needle)
	var hub := CampaignArt.picture(UiTheme.paint_tex("docs_dial_hub"), Vector2(25.2, 25.2) * k)
	hub.size = hub.custom_minimum_size
	hub.position = Vector2(92.7, 89.4) * k
	dial.add_child(hub)
	var plate := PanelContainer.new()
	plate.add_theme_stylebox_override("panel", UiTheme.paint("plate", Vector4(26, 2, 26, 6)))
	plate.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(plate)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 10)
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	plate.add_child(hb)
	_ind_down = CampaignArt.label("▼", "Title", 18, Color(UiTheme.LAVA_HI, 0.25))
	_ind_down.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var cap := CampaignArt.label("LEVEL", "Caption", 12, UiTheme.GOLD)
	cap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_ind_num = CampaignArt.label("1", "Title", 34, UiTheme.TEXT)
	_ind_num.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_ind_num.custom_minimum_size = Vector2(64, 0)
	_ind_up = CampaignArt.label("▲", "Title", 18, Color(UiTheme.LAVA_HI, 0.25))
	_ind_up.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hb.add_child(_ind_down)
	hb.add_child(cap)
	hb.add_child(_ind_num)
	hb.add_child(_ind_up)
	return p


## The needle's angle (degrees from straight up) for level lv (0 the street .. count() + 1 the core).
static func needle_angle(lv: float) -> float:
	return lerpf(-78.0, 78.0, clampf(lv / float(Campaign.count() + 1), 0.0, 1.0))


func _on_passing(n: int) -> void:
	_update_indicator(n)


func _update_indicator(n: int) -> void:
	if not _ind_num:
		return
	_ind_num.text = TowerView.level_name(n)
	var going := tower.target_floor - n if tower.riding else 0
	_ind_down.add_theme_color_override("font_color", Color(UiTheme.LAVA_HI, 1.0 if going > 0 else 0.25))
	_ind_up.add_theme_color_override("font_color", Color(UiTheme.LAVA_HI, 1.0 if going < 0 else 0.25))


# --- The Personnel File -------------------------------------------------------------

func _personnel_file() -> PanelContainer:
	var p := HellosDoc.folder(22)
	p.custom_minimum_size = Vector2(SIDE_W, 0)
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 4)
	p.add_child(col)
	col.add_child(HellosDoc.folder_tab("PERSONNEL FILE"))
	var sheet := HellosDoc.sheet(22)
	col.add_child(sheet)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	sheet.add_child(vb)

	# The ID photo clipped on, the rank, the insignia.
	var done := Campaign.completed_count(career)
	var who := HBoxContainer.new()
	who.add_theme_constant_override("separation", 16)
	vb.add_child(who)
	var face := UiTheme.texture("res://assets/ui/rivals/portrait_manager.png")
	if face == null:
		face = UiTheme.portrait(Defs.Creature.IMP)
	who.add_child(HellosDoc.photo(face, 96, "", -4.0, "clip"))
	var rank := VBoxContainer.new()
	rank.add_theme_constant_override("separation", 0)
	rank.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	who.add_child(rank)
	rank.add_child(HellosDoc.overline("Employee of Branch 666"))
	var rt := HellosDoc.label(Campaign.rank_title(done), "DocTitle", 27)
	rt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rt.custom_minimum_size = Vector2(200, 0)
	rank.add_child(rt)
	rank.add_child(HellosDoc.label("Employee no. 000000666", "DocMuted", 14))
	var badge := CampaignArt.picture(CampaignArt.rank_badge(done), Vector2(70, 70))
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	who.add_child(badge)
	var next_rank := ""
	var ri := Campaign.rank_index(done)
	if ri + 1 < Campaign.RANKS.size():
		var need := int(Campaign.RANKS[ri + 1][0]) - done
		next_rank = "Next: %s, %d mission%s away" % [Campaign.RANKS[ri + 1][1], need, "" if need == 1 else "s"]
	else:
		next_rank = "Rock bottom. Congratulations."
	var nr := HellosDoc.label(next_rank, "DocBody", 16, UiTheme.INK_2)
	nr.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	nr.custom_minimum_size = Vector2(SIDE_W - 90, 0)
	vb.add_child(nr)

	# Career progress: the bar and two KPI cards.
	var prog := HBoxContainer.new()
	prog.add_theme_constant_override("separation", 8)
	vb.add_child(prog)
	prog.add_child(HellosDoc.label("CAREER PROGRESS", "Caption", 12, UiTheme.INK_3))
	var pct := HellosDoc.label("%d%%" % roundi(100.0 * done / Campaign.count()), "DocHeading", 17)
	pct.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pct.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	prog.add_child(pct)
	var bar := ProgressBar.new()
	bar.max_value = Campaign.count()
	bar.value = done
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, 14)
	bar.add_theme_stylebox_override("fill", UiTheme.bar_fill(UiTheme.LAVA_HI))
	vb.add_child(bar)
	var stats := HBoxContainer.new()
	stats.add_theme_constant_override("separation", 10)
	vb.add_child(stats)
	stats.add_child(HellosDoc.kpi("trophy", "Levels cleared", "%d / %d" % [done, Campaign.count()], 160))
	var stars := HellosDoc.kpi("star", "Stars earned", "%d / %d" % [Campaign.total_stars(career), Campaign.count() * 3], 160)
	((stars.get_child(0) as HBoxContainer).get_child(0) as TextureRect).texture = HellosDoc.star(true)
	stats.add_child(stars)
	for k in stats.get_children():
		(k as Control).size_flags_horizontal = Control.SIZE_EXPAND_FILL

	# What Head Office has cleared you for: the icons, on the sheet.
	vb.add_child(HellosDoc.label("ACCESS GRANTED", "Caption", 12, UiTheme.INK_3))
	var grid := HFlowContainer.new()
	grid.add_theme_constant_override("h_separation", 2)
	grid.add_theme_constant_override("v_separation", 2)
	vb.add_child(grid)
	var names := Campaign.offered_names(mini(Campaign.next_mission(career), Campaign.count() + 1))
	for cat in Campaign.CATEGORIES:
		for name: String in names[cat]:
			if name == "IMP" or name == "SUMMON_IMP":
				continue
			var t := CampaignArt.grant_icon(cat, name)
			if t:
				var chip := CampaignArt.picture(t, Vector2(34, 34))
				chip.tooltip_text = MissionDebrief._grant_name(cat, name)
				chip.mouse_filter = Control.MOUSE_FILTER_PASS
				grid.add_child(chip)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 10)
	col.add_child(buttons)
	var back := Button.new()
	back.text = "Main menu"
	back.focus_mode = Control.FOCUS_NONE
	back.add_theme_font_size_override("font_size", 18)
	back.custom_minimum_size = Vector2(160, 52)
	back.pressed.connect(func() -> void: closed.emit())
	buttons.add_child(back)
	_reset_btn = Button.new()
	_reset_btn.text = "Reset career"
	_reset_btn.theme_type_variation = "RowButton"
	_reset_btn.focus_mode = Control.FOCUS_NONE
	_reset_btn.add_theme_font_size_override("font_size", 15)
	_reset_btn.add_theme_color_override("font_color", UiTheme.INK_2)
	_reset_btn.pressed.connect(_on_reset)
	buttons.add_child(_reset_btn)
	return p


func _rule() -> Control:
	var line := ColorRect.new()
	line.color = Color(UiTheme.TAN, 0.9)
	line.custom_minimum_size = Vector2(0, 1)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return line


func _on_reset() -> void:
	if _reset_armed <= 0.0:
		_reset_armed = 4.0
		_reset_btn.text = "Really? Click again to shred it"
		_reset_btn.add_theme_color_override("font_color", UiTheme.INK_BAD)
		_reset_btn.add_theme_color_override("font_hover_color", UiTheme.INK_BAD)
		return
	Campaign.reset_career()
	career = Campaign.load_career()
	_rebuild()


func _rebuild() -> void:
	_column.queue_free()
	_card.queue_free()
	_indicator.queue_free()
	_hint.queue_free()
	for side in [0, 1]:
		var s := get_node_or_null("Shade%d" % side)
		if s:
			s.queue_free()
	_card_for = -1
	_reset_armed = 0.0
	selected = 1
	hovered = 0
	tower.refresh(career)
	tower.place_at(0)
	_build_ui()
	_layout.call_deferred()
	tower.ride_to(1)


# --- Layout ---------------------------------------------------------------------------

func _layout() -> void:
	_fit_viewport()
	for side in [0, 1]:
		var s: Control = get_node_or_null("Shade%d" % side)
		if s:
			s.size = Vector2(SIDE_W + MARGIN * 4, size.y)
			s.position = Vector2(0.0 if side == 0 else size.x - s.size.x, 0)
	_column.reset_size()
	_column.position = Vector2(MARGIN, maxf(MARGIN, (size.y - _column.size.y) / 2.0))
	_place_indicator()
	_hint.reset_size()
	_hint.position = Vector2((size.x - _hint.size.x) / 2.0, size.y - _hint.size.y - 14)
	_show_card(hovered if hovered > 0 else selected)


## The indicator hangs at the top of the screen over the shaft, like the dial over a lift door.
func _place_indicator() -> void:
	_indicator.reset_size()
	var x := size.x / 2.0
	if tower and tower.camera and _vp.size.x > 0:
		var p := tower.camera.unproject_position(Vector3(TowerView.CAR_X, tower.camera.position.y, 0.0))
		x = p.x / float(_vp.size.x) * size.x
	_indicator.position = Vector2(x - _indicator.size.x / 2.0, 6)


func _place_card() -> void:
	_card.reset_size()
	_card.position = Vector2(size.x - SIDE_W - MARGIN, maxf(MARGIN, (size.y - _card.size.y) / 2.0))


# --- Mission card ---------------------------------------------------------------------

func hover(n: int) -> void:
	hovered = n
	if tower:
		tower.set_hovered(n)
	if _view:
		var open := _rideable(n)
		_view.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if open else Control.CURSOR_ARROW
	_show_card(n if n > 0 else selected)


func select(n: int) -> void:
	if n < 1 or n > Campaign.count() + 1:
		return
	if n > Campaign.count() and not _rideable(n):
		return
	selected = n
	if _rideable(n):
		if n != tower.target_floor:
			tower.sfx("elevator_click", -4.0)
		tower.ride_to(n)
	_show_card(hovered if hovered > 0 else n)


func _start(n: int) -> void:
	if n >= 1 and n <= Campaign.count() and Campaign.is_open(career, n):
		start_mission.emit(Campaign.boot(n))


func _show_card(n: int) -> void:
	if not _card:
		return
	if n < 1 or n > Campaign.count() + 1:
		_card.visible = false
		return
	if n != _card_for:
		_card_for = n
		_fill_card(n)
	_card.visible = true
	_place_card()


## The mission card, a work order on brass-framed paper: its key (B3-0333) and status stamp, the
## title and pitch, the fields, the objectives and stretch goals, the reward, the best grade, Start.
func _fill_card(n: int) -> void:
	for c in _card.get_children():
		_card.remove_child(c)
		c.queue_free()
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	_card.add_child(vb)
	if n > Campaign.count():
		_fill_suite(vb)
		return
	var lv := Campaign.level(n)
	var m: Dictionary = lv["mission"]
	var open := Campaign.is_open(career, n)
	var done := (career["completed"] as Dictionary).has(n)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	vb.add_child(head)
	var where := HellosDoc.label("Level B%d  ·  %s" % [n, String(m.get("region", ""))], "Caption", 13, UiTheme.INK_BAD)
	where.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	where.clip_text = true
	where.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	head.add_child(where)
	head.add_child(HellosDoc.label("WORK ORDER B%d-%04d" % [n, n * 111], "Caption", 12, UiTheme.INK_3))
	var title_row := HBoxContainer.new()
	title_row.add_theme_constant_override("separation", 10)
	vb.add_child(title_row)
	var t := HellosDoc.label(String(m.get("title", "")), "DocTitle", 38)
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	t.custom_minimum_size = Vector2(SIDE_W - 190, 0)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_row.add_child(t)
	# The status, stamped: done (APPROVED), to do (a red pill), locked (the padlock).
	var status := "Done" if done else ("To do" if open else "Locked")
	if done:
		var st := HellosDoc.stamp("APPROVED", HellosDoc.STAMP_GREEN, -8.0, 20)
		st.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		title_row.add_child(st)
		(st.get_child(1) as Label).text = status
	elif not open:
		var lock_box := VBoxContainer.new()
		lock_box.add_theme_constant_override("separation", -4)
		lock_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		lock_box.add_child(CampaignArt.picture(UiTheme.paint_tex("padlock"), Vector2(48, 60)))
		var ll := HellosDoc.label(status, "Caption", 12, UiTheme.INK_3)
		ll.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lock_box.add_child(ll)
		title_row.add_child(lock_box)
	else:
		var pill := HellosDoc.label(status, "PillText", 14, UiTheme.INK_BAD)
		pill.add_theme_stylebox_override("normal", UiTheme.pill(UiTheme.BAD, Vector4(12, 3, 12, 4), true))
		pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		title_row.add_child(pill)
	var pitch := HellosDoc.label(String(m.get("pitch", "")), "DocBody", 18)
	pitch.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	pitch.custom_minimum_size = Vector2(SIDE_W - 60, 0)
	vb.add_child(pitch)
	# The work order's fields.
	var fields := GridContainer.new()
	fields.columns = 2
	fields.add_theme_constant_override("h_separation", 14)
	fields.add_theme_constant_override("v_separation", 0)
	vb.add_child(fields)
	for f: Array in [["Assignee", "You"], ["Priority", "Highest (eternal)"], ["Reporter", "Head Office"]]:
		fields.add_child(HellosDoc.label(String(f[0]).to_upper(), "Caption", 12, UiTheme.INK_3))
		fields.add_child(HellosDoc.label(f[1], "Bold", 16, UiTheme.INK_2))
	if done:
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 12)
		for i in 3:
			hb.add_child(CampaignArt.picture(HellosDoc.star(i < int(career["stars"].get(n, 1))), Vector2(34, 34)))
		var best := HellosDoc.label("Best grade", "Caption", 12, UiTheme.INK_3)
		best.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		best.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		best.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		hb.add_child(best)
		hb.add_child(HellosDoc.grade_stamp(String(career["grades"].get(n, "C")), 64))
		vb.add_child(hb)

	if not open:
		var lock := HBoxContainer.new()
		lock.add_theme_constant_override("separation", 10)
		var l := HellosDoc.label("Locked: under excavation until \"%s\" is done." % Campaign.title(n - 1), "DocHeading", 18, UiTheme.INK_2)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size = Vector2(SIDE_W - 70, 0)
		lock.add_child(l)
		vb.add_child(_rule())
		vb.add_child(lock)
		return

	vb.add_child(_rule())
	vb.add_child(HellosDoc.label("OBJECTIVES", "Caption", 12, UiTheme.INK_3))
	for spec: Dictionary in lv["objectives"]["primary"]:
		vb.add_child(HellosDoc.check_row(String(spec.get("text", "")), false, false, SIDE_W - 60, 17))
	if not (lv["objectives"]["bonus"] as Array).is_empty():
		vb.add_child(HellosDoc.label("STRETCH GOALS", "Caption", 12, UiTheme.INK_WARN))
	for spec: Dictionary in lv["objectives"]["bonus"]:
		vb.add_child(HellosDoc.check_row(String(spec.get("text", "")), false, true, SIDE_W - 60, 16))
	var grants: Dictionary = m.get("grants", {})
	if Campaign.clears_anything(grants):
		# "Reward" and the icons wrap within the card; the names go underneath.
		var g := HFlowContainer.new()
		g.add_theme_constant_override("h_separation", 6)
		g.add_theme_constant_override("v_separation", 4)
		var rl := HellosDoc.label("REWARD", "Caption", 12, UiTheme.INK_3)
		rl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		g.add_child(rl)
		var icons := 0
		for cat in Campaign.CATEGORIES:
			for name: String in grants.get(cat, []):
				var tex := CampaignArt.grant_icon(cat, name)
				if tex:
					var chip := CampaignArt.picture(tex, Vector2(38, 38))
					chip.tooltip_text = MissionDebrief._grant_name(cat, name)
					chip.mouse_filter = Control.MOUSE_FILTER_PASS
					g.add_child(chip)
					icons += 1
		vb.add_child(g)
		# The names only when there are few (every icon has its name as a tooltip).
		if icons <= 4:
			var gl := HellosDoc.label(", ".join(Campaign.grant_titles(n)), "DocMuted", 15)
			gl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			gl.custom_minimum_size = Vector2(SIDE_W - 60, 0)
			vb.add_child(gl)
	var go := Button.new()
	go.text = "Replay mission" if done else "Start mission"
	go.theme_type_variation = "BigButton"
	go.add_theme_font_size_override("font_size", 28)
	go.custom_minimum_size = Vector2(0, 66)
	go.focus_mode = Control.FOCUS_NONE
	go.pressed.connect(_start.bind(n))
	vb.add_child(go)


## The Executive Suite's card: where the ladder ends, at the bottom.
func _fill_suite(vb: VBoxContainer) -> void:
	var done := Campaign.next_mission(career) > Campaign.count()
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	vb.add_child(head)
	var where := HellosDoc.label("The Core  ·  Head Office", "Caption", 13, UiTheme.INK_BAD)
	where.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(where)
	var pill := HellosDoc.label("Invited" if done else "Restricted", "PillText", 14, UiTheme.INK_GOOD if done else UiTheme.INK_3)
	pill.add_theme_stylebox_override("normal", UiTheme.pill(UiTheme.GOOD if done else UiTheme.TAN, Vector4(12, 3, 12, 4), true))
	head.add_child(pill)
	vb.add_child(HellosDoc.label("The Executive Suite", "DocTitle", 38))
	var l := HellosDoc.label("The corner office of the Chief Executive Overlord, at the bottom of everything, at 6,660°C. Floor-to-ceiling views of the molten core, a throne with horns and a globe nobody spins. The Chairman of the Board is right underneath. Avoid eye contact.",
		"DocBody", 18)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(SIDE_W - 60, 0)
	vb.add_child(l)
	vb.add_child(_rule())
	var s := HellosDoc.label("The key is yours. Mind the horns on the chair." if done
		else "Clear every level above it to be invited down.", "DocHeading", 18, UiTheme.INK if done else UiTheme.INK_3)
	s.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	s.custom_minimum_size = Vector2(SIDE_W - 60, 0)
	vb.add_child(s)


# --- Every frame and the keyboard ------------------------------------------------------------

func _process(delta: float) -> void:
	if not _vp:
		return
	# (The main menu keeps this screen around hidden: don't render the tower then.)
	var mode := SubViewport.UPDATE_ALWAYS if is_visible_in_tree() else SubViewport.UPDATE_DISABLED
	if _vp.render_target_update_mode != mode:
		_vp.render_target_update_mode = mode
	_fit_viewport()
	if tower and tower.riding:
		_update_indicator(roundi(TowerView.level_at(tower.car.position.y)))
	# The needle follows the car (with a little brass wobble when it stops).
	if _needle and tower and tower.car:
		var want := needle_angle(TowerView.level_at(tower.car.position.y))
		_needle.rotation_degrees = lerpf(_needle.rotation_degrees, want, minf(1.0, delta * 9.0))
	if _indicator:
		_place_indicator()
	if _reset_armed > 0.0:
		_reset_armed -= delta
		if _reset_armed <= 0.0 and _reset_btn:
			_reset_btn.text = "Reset career"
			_reset_btn.add_theme_color_override("font_color", UiTheme.INK_2)
			_reset_btn.add_theme_color_override("font_hover_color", UiTheme.INK)


func _unhandled_input(event: InputEvent) -> void:
	if not tower or not visible or not (event is InputEventKey and event.pressed):
		return
	match event.keycode:
		KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
			_start(selected)
		KEY_DOWN, KEY_S, KEY_RIGHT, KEY_D, KEY_PAGEDOWN:
			_step(1)
		KEY_UP, KEY_W, KEY_LEFT, KEY_A, KEY_PAGEUP:
			_step(-1)
		KEY_ESCAPE:
			closed.emit()
		_:
			return
	get_viewport().set_input_as_handled()
