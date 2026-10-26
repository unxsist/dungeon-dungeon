class_name Hud
extends Control
## Paper-style HUD: resources, spell and room bar, hand, notices, debug overlay (F3).

const PAPER := Color(0.96, 0.93, 0.86)
const INK := Color(0.16, 0.07, 0.07)

var client: Client
var hand: HandController

var _gold: Label
var _souls: Label
var _imps: Label
var _staff: Label
var _research: Label
var _craft: Label
var _payday: Label
var _card: PanelContainer
var _card_title: Label
var _card_state: Label
var _card_bars: Dictionary = {}
var _card_wage: Label
var _room_btns: Dictionary = {}  # Defs.Room (or -1 for sell) -> Button
var _hand_label: Label
var _summon_btn: Button
var _notice: Label
var _debug: Label
var _notice_tween: Tween


func setup(c: Client, hand_controller: HandController) -> void:
	client = c
	hand = hand_controller
	client.notice.connect(show_notice)
	client.desync.connect(func(t: int) -> void: show_notice("Desync at tick %d!" % t))
	hand.mode_changed.connect(_on_mode_changed)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	var top := HBoxContainer.new()
	top.position = Vector2(20, 16)
	top.add_theme_constant_override("separation", 14)
	add_child(top)
	_gold = _tag(top, "Gold", Color(0.85, 0.62, 0.1))
	_souls = _tag(top, "Souls", Color(0.55, 0.3, 0.85))
	_imps = _tag(top, "Imps", Color(0.85, 0.25, 0.2))
	_staff = _tag(top, "Staff", Color(0.3, 0.3, 0.35))
	_research = _tag(top, "Research", Color(0.35, 0.55, 1.0))
	_craft = _tag(top, "Crafting", Color(1.0, 0.5, 0.2))
	_payday = _tag(top, "Payday", Color(0.2, 0.6, 0.3))
	_build_card()

	var bar := HBoxContainer.new()
	_anchor(bar, Control.PRESET_CENTER_BOTTOM, Rect2(-760, -92, 1520, 64))
	bar.alignment = BoxContainer.ALIGNMENT_CENTER
	bar.add_theme_constant_override("separation", 12)
	add_child(bar)
	_summon_btn = Button.new()
	_summon_btn.text = "[1] Summon Imp"
	_summon_btn.custom_minimum_size = Vector2(270, 60)
	_summon_btn.toggle_mode = true
	_summon_btn.focus_mode = Control.FOCUS_NONE
	_style_button(_summon_btn)
	_summon_btn.toggled.connect(func(on: bool) -> void:
		hand.set_mode(HandController.Mode.SUMMON if on else HandController.Mode.HAND))
	bar.add_child(_summon_btn)
	var keys := {Defs.Room.TREASURY: 2, Defs.Room.LAIR: 3, Defs.Room.BREAK_ROOM: 4, Defs.Room.LIBRARY: 5, Defs.Room.WORKSHOP: 6, Defs.Room.TRAINING: 8}
	for room: int in Defs.BUILDABLE_ROOMS:
		var b := _tool_button(bar, "[%d] %s\n%d gold/tile" % [keys[room], Defs.room_prop(room, "name"), Defs.room_prop(room, "cost")],
			Defs.room_prop(room, "color"))
		b.toggled.connect(func(on: bool) -> void:
			hand.set_mode(HandController.Mode.BUILD if on else HandController.Mode.HAND, room if on else Defs.Room.NONE))
		_room_btns[room] = b
	var sell := _tool_button(bar, "[7] Sell\nhalf back", Color(1.0, 0.3, 0.25))
	sell.toggled.connect(func(on: bool) -> void:
		hand.set_mode(HandController.Mode.SELL if on else HandController.Mode.HAND))
	_room_btns[-1] = sell

	_hand_label = Label.new()
	_anchor(_hand_label, Control.PRESET_BOTTOM_RIGHT, Rect2(-240, -84, 210, 50))
	_style_label(_hand_label, 22)
	add_child(_hand_label)

	_notice = Label.new()
	_anchor(_notice, Control.PRESET_CENTER_TOP, Rect2(-360, 90, 720, 48))
	_notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_style_label(_notice, 24)
	_notice.modulate.a = 0.0
	add_child(_notice)

	_debug = Label.new()
	_anchor(_debug, Control.PRESET_TOP_RIGHT, Rect2(-330, 16, 310, 120))
	_debug.add_theme_color_override("font_color", Color(1, 1, 1, 0.85))
	_debug.add_theme_color_override("font_outline_color", Color.BLACK)
	_debug.add_theme_constant_override("outline_size", 6)
	_debug.visible = false
	add_child(_debug)

	var help := Label.new()
	_anchor(help, Control.PRESET_BOTTOM_LEFT, Rect2(20, -180, 620, 80))
	help.text = "LMB drag: mark digging   LMB creature: pick up   RMB: drop / slap   hover: info\n2-6: build rooms (drag on claimed floor)   7: sell   Esc/RMB: back to hand\nWASD/MMB: pan   Wheel: zoom   Q/E: rotate   Space: heart   F3: debug   F8: cheat"
	help.add_theme_color_override("font_color", Color(1, 0.92, 0.85, 0.75))
	help.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	help.add_theme_constant_override("outline_size", 5)
	help.add_theme_font_size_override("font_size", 15)
	add_child(help)


## Anchor a control to a preset and place it with offsets from that anchor.
func _anchor(c: Control, preset: Control.LayoutPreset, r: Rect2) -> void:
	c.set_anchors_preset(preset)
	c.offset_left = r.position.x
	c.offset_top = r.position.y
	c.offset_right = r.position.x + r.size.x
	c.offset_bottom = r.position.y + r.size.y


func _tag(parent: Control, title: String, accent: Color) -> Label:
	var panel := PanelContainer.new()
	var sb := _paper_box()
	sb.border_color = accent.darkened(0.35)
	panel.add_theme_stylebox_override("panel", sb)
	parent.add_child(panel)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 10)
	panel.add_child(hb)
	var t := Label.new()
	t.text = title
	t.add_theme_color_override("font_color", accent.darkened(0.3))
	t.add_theme_font_size_override("font_size", 18)
	hb.add_child(t)
	var v := Label.new()
	v.add_theme_color_override("font_color", INK)
	v.add_theme_font_size_override("font_size", 26)
	v.custom_minimum_size = Vector2(70, 0)
	hb.add_child(v)
	return v


func _paper_box() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = PAPER
	sb.border_color = INK
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(10)
	sb.content_margin_left = 16
	sb.content_margin_right = 16
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	sb.shadow_color = Color(0, 0, 0, 0.45)
	sb.shadow_size = 6
	sb.shadow_offset = Vector2(3, 4)
	return sb


func _style_button(b: Button) -> void:
	var normal := _paper_box()
	var hover := _paper_box()
	hover.bg_color = Color(1.0, 0.97, 0.9)
	var pressed := _paper_box()
	pressed.bg_color = Color(0.92, 0.78, 1.0)
	pressed.border_color = Color(0.45, 0.15, 0.6)
	for s in ["normal", "focus"]:
		b.add_theme_stylebox_override(s, normal)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", pressed)
	b.add_theme_stylebox_override("hover_pressed", pressed)
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(c, INK)
	b.add_theme_font_size_override("font_size", 20)


const STATE_TEXT := {
	Defs.CState.IDLE: "Loitering", Defs.CState.WALK: "Walking", Defs.CState.DIG: "Digging",
	Defs.CState.CLAIM: "Claiming", Defs.CState.HELD: "In your hand", Defs.CState.DAZED: "Dazed",
	Defs.CState.SLEEP: "Sleeping", Defs.CState.EAT: "Snacking", Defs.CState.REINFORCE: "Reinforcing walls",
	Defs.CState.WORK: "Working", Defs.CState.FIGHT: "Brawling!", Defs.CState.STRIKE: "On strike!",
}
const WORK_TEXT := {
	Defs.Creature.SUCCUBUS: "Doing HR paperwork", Defs.Creature.TROLL: "Crafting in the workshop",
	Defs.Creature.GOBLIN: "Auditing the treasury",
}


## Paper card with details of the creature under the cursor.
func _build_card() -> void:
	_card = PanelContainer.new()
	_card.add_theme_stylebox_override("panel", _paper_box())
	_anchor(_card, Control.PRESET_BOTTOM_RIGHT, Rect2(-330, -360, 300, 250))
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.visible = false
	add_child(_card)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 4)
	_card.add_child(vb)
	_card_title = Label.new()
	_card_title.add_theme_color_override("font_color", INK)
	_card_title.add_theme_font_size_override("font_size", 22)
	vb.add_child(_card_title)
	_card_state = Label.new()
	_card_state.add_theme_color_override("font_color", INK.lightened(0.3))
	_card_state.add_theme_font_size_override("font_size", 16)
	vb.add_child(_card_state)
	for bar_name in ["HP", "Mood", "Energy", "Food"]:
		var hb := HBoxContainer.new()
		var l := Label.new()
		l.text = bar_name
		l.custom_minimum_size = Vector2(70, 0)
		l.add_theme_color_override("font_color", INK)
		l.add_theme_font_size_override("font_size", 15)
		hb.add_child(l)
		var pb := ProgressBar.new()
		pb.custom_minimum_size = Vector2(190, 18)
		pb.show_percentage = false
		var bg := StyleBoxFlat.new()
		bg.bg_color = Color(0.85, 0.8, 0.72)
		bg.set_corner_radius_all(6)
		var fill := StyleBoxFlat.new()
		fill.set_corner_radius_all(6)
		pb.add_theme_stylebox_override("background", bg)
		pb.add_theme_stylebox_override("fill", fill)
		pb.set_meta("fill", fill)
		hb.add_child(pb)
		vb.add_child(hb)
		_card_bars[bar_name] = pb
	_card_wage = Label.new()
	_card_wage.add_theme_color_override("font_color", INK)
	_card_wage.add_theme_font_size_override("font_size", 15)
	vb.add_child(_card_wage)


func _update_card() -> void:
	var c := client.state.get_creature(hand.hover_creature) if hand.hover_creature >= 0 else null
	_card.visible = c != null
	if not c:
		return
	_card_title.text = Defs.creature_title(c.kind)
	var verb: String = STATE_TEXT.get(c.state, "")
	if c.state == Defs.CState.WORK:
		verb = WORK_TEXT.get(c.kind, verb)
	_card_state.text = "Level %d  ·  %s" % [c.level, verb]
	var needs: bool = Defs.creature_prop(c.kind, "needs")
	_set_bar("HP", float(c.hp) / float(Defs.creature_prop(c.kind, "hp")), Color(0.85, 0.25, 0.2))
	for bar_name in ["Mood", "Energy", "Food"]:
		_card_bars[bar_name].get_parent().visible = needs
	if needs:
		var mood_col := Color(0.3, 0.75, 0.3) if c.mood >= Defs.MOOD_COMPLAIN else (Color(0.95, 0.6, 0.1) if c.mood >= Defs.MOOD_FIGHT else Color(0.9, 0.15, 0.15))
		_set_bar("Mood", c.mood / 100.0, mood_col)
		_set_bar("Energy", c.energy / 100.0, Color(0.35, 0.55, 1.0))
		_set_bar("Food", c.food / 100.0, Color(1.0, 0.6, 0.2))
	var wage: int = Defs.cprop(c.kind, "wage", 0)
	_card_wage.visible = wage > 0
	_card_wage.text = "Wage %d gold%s" % [wage, ("   OWED %d!" % c.owed) if c.owed > 0 else ""]
	_card_wage.add_theme_color_override("font_color", Color(0.75, 0.1, 0.05) if c.owed > 0 else INK)


func _set_bar(bar_name: String, value: float, color: Color) -> void:
	var pb: ProgressBar = _card_bars[bar_name]
	pb.value = clampf(value, 0.0, 1.0) * 100.0
	(pb.get_meta("fill") as StyleBoxFlat).bg_color = color


func _tool_button(parent: Control, text: String, accent: Color) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(170, 60)
	b.clip_text = false
	b.toggle_mode = true
	b.focus_mode = Control.FOCUS_NONE
	_style_button(b)
	b.add_theme_font_size_override("font_size", 16)
	var pressed := _paper_box()
	pressed.bg_color = PAPER.lerp(accent, 0.45)
	pressed.border_color = accent.darkened(0.45)
	b.add_theme_stylebox_override("pressed", pressed)
	b.add_theme_stylebox_override("hover_pressed", pressed)
	var normal := _paper_box()
	normal.border_color = accent.darkened(0.3)
	b.add_theme_stylebox_override("normal", normal)
	parent.add_child(b)
	return b


func _style_label(l: Label, size: int) -> void:
	l.add_theme_stylebox_override("normal", _paper_box())
	l.add_theme_color_override("font_color", INK)
	l.add_theme_font_size_override("font_size", size)


func show_notice(text: String) -> void:
	_notice.text = text
	if _notice_tween:
		_notice_tween.kill()
	_notice.modulate.a = 1.0
	_notice_tween = create_tween()
	_notice_tween.tween_interval(2.2)
	_notice_tween.tween_property(_notice, "modulate:a", 0.0, 0.6)


func _on_mode_changed(m: int, room: int) -> void:
	_summon_btn.set_pressed_no_signal(m == HandController.Mode.SUMMON)
	for key: int in _room_btns:
		var on := (m == HandController.Mode.BUILD and key == room) or (m == HandController.Mode.SELL and key == -1)
		_room_btns[key].set_pressed_no_signal(on)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.physical_keycode == KEY_F3:
		_debug.visible = not _debug.visible


func _process(_delta: float) -> void:
	if not client or not client.is_ready():
		return
	var me := client.my_faction()
	if not me:
		_gold.text = "-"
		return
	var imps := client.state.count_creatures(client.faction, Defs.Creature.IMP)
	var treasury := 0
	var staff := 0
	var g := client.state.grid
	for i in g.room.size():
		if g.room[i] == Defs.Room.TREASURY and g.owner[i] == client.faction + 1:
			treasury += 1
	for c: Creature in client.state.creatures.values():
		if c.faction == client.faction and not Defs.creature_prop(c.kind, "worker"):
			staff += 1
	var cap := Defs.HEART_GOLD_CAPACITY + treasury * Defs.TREASURY_TILE_CAPACITY
	_gold.text = "%d / %d" % [me.gold, cap]
	_gold.add_theme_color_override("font_color", Color(0.75, 0.1, 0.05) if me.gold >= cap else INK)
	_souls.text = str(me.souls)
	_imps.text = str(imps)
	_staff.text = str(staff)
	_research.text = str(me.research)
	_craft.text = str(me.craft)
	var secs := ceili(Simulation.ticks_to_payday(client.state.tick) / float(Defs.TICK_RATE))
	_payday.text = "%d:%02d" % [secs / 60, secs % 60]
	_update_card()
	var cost := Defs.summon_imp_cost(imps)
	_summon_btn.text = "[1] Summon Imp  (%d souls)" % cost
	_summon_btn.modulate = Color.WHITE if me.souls >= cost else Color(1, 1, 1, 0.6)
	_hand_label.visible = not me.hand.is_empty()
	_hand_label.text = "Hand: %d / %d" % [me.hand.size(), Defs.HAND_CAPACITY]
	if _debug.visible:
		_debug.text = "FPS %d\ntick %d (render %.1f)\nfaction %d  creatures %d\ndesyncs %d" % [
			Engine.get_frames_per_second(), client.state.tick, client.render_tick(),
			client.faction, client.state.creatures.size(), client.desync_count]
