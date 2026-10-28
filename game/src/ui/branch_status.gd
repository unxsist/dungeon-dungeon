class_name BranchStatus
extends PanelContainer
## The Boss and audit widgets on the HUD's top bar. The Boss (the Heart internally): his painted
## head, a chunky painted health meter (lava red; a pale ghost of the last hits drains after it;
## "UNDER ATTACK" written on it while he takes hits) and his uptime in per cent. His head wakes up
## and shakes while he takes hits. The next Heavenly audit (hero wave): a halo and "Audit in 4:20",
## "Starting soon" in the warning window, "Auditors: 5 on site" while heroes are about; it hides
## when waves are off.

## Kept for older callers: the uptime history is gone (the bar shows the HP).
const BAR_SEC := 3.0
const BARS := 20
## The health meter's size (narrow: a big UI scale).
const HP_BAR := Vector2(170, 28)
const HP_BAR_NARROW := Vector2(110, 26)

var client: Client
var tooltip: UiTooltip
## paint-float: a frame for each widget (the Boss, the audit: two floating capsules), set before
## it enters the tree; null draws none (one row on a bar).
var capsule: StyleBox
## The capsules' height.
var capsule_h := 58.0

var _heart_bar: Control
var _heart_value: Label
var _heart_icon: TextureRect
var _heart_caption: Label
var _state_pill: PanelContainer
var _state_label: Label
var _wave_box: PanelContainer
var _wave_sep: Control
var _wave_value: Label
var _wave_caption: Label
var _wave_icon: TextureRect
var _wave_dot: Control
## Uptime history: the lowest HP fraction in each slot, newest last.
var _history: Array[float] = []
var _slot_min := 1.0
var _slot_t := 0.0
var _last_hp := -1
var _hit_glow := 0.0
## The fill's pale ghost: where the HP was a moment ago (drains after a hit).
var _ghost := 1.0
var _t := 0.0


func _ready() -> void:
	add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_filter = Control.MOUSE_FILTER_IGNORE if capsule else Control.MOUSE_FILTER_STOP
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 14 if capsule else 10)
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(hb)

	# The Boss: his head, the painted meter (it says so when he's under attack), the percentage.
	var heart_box := PanelContainer.new()
	heart_box.theme_type_variation = "Kpi"
	heart_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	heart_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_frame(heart_box)
	hb.add_child(heart_box)
	var heart := HBoxContainer.new()
	heart.add_theme_constant_override("separation", 8)
	heart.mouse_filter = Control.MOUSE_FILTER_IGNORE
	heart_box.add_child(heart)
	_heart_icon = _icon("boss", 50)
	heart.add_child(_heart_icon)
	_heart_bar = Control.new()
	_heart_bar.custom_minimum_size = HP_BAR
	_heart_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_heart_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_heart_bar.draw.connect(_draw_uptime)
	heart.add_child(_heart_bar)
	_heart_value = Label.new()
	_heart_value.theme_type_variation = "Value"
	_heart_value.add_theme_font_size_override("font_size", 27)
	_heart_value.custom_minimum_size = Vector2(70, 0)
	_heart_value.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_heart_value.mouse_filter = Control.MOUSE_FILTER_IGNORE
	heart.add_child(_heart_value)
	# (Kept for older callers; the meter writes its state on itself now.)
	_heart_caption = Label.new()
	_state_pill = PanelContainer.new()
	_state_label = Label.new()

	_wave_sep = Control.new()
	_wave_sep.custom_minimum_size = Vector2(0 if capsule else 12, 0)
	_wave_sep.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(_wave_sep)
	_wave_box = PanelContainer.new()
	_wave_box.theme_type_variation = "Kpi"
	_wave_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_wave_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_frame(_wave_box)
	hb.add_child(_wave_box)
	var wave := HBoxContainer.new()
	wave.add_theme_constant_override("separation", 8)
	wave.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_wave_box.add_child(wave)
	_wave_icon = _icon("audit", 48)
	wave.add_child(_wave_icon)
	var wv := VBoxContainer.new()
	wv.add_theme_constant_override("separation", -7)
	wv.alignment = BoxContainer.ALIGNMENT_CENTER
	wv.custom_minimum_size = Vector2(150, 0)
	wv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wave.add_child(wv)
	_wave_value = Label.new()
	_wave_value.theme_type_variation = "Value"
	_wave_value.add_theme_font_size_override("font_size", 25)
	_wave_value.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wv.add_child(_wave_value)
	_wave_caption = Label.new()
	_wave_caption.theme_type_variation = "Caption"
	_wave_caption.add_theme_font_size_override("font_size", 13)
	_wave_caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wv.add_child(_wave_caption)
	_wave_caption.visible = false
	_wave_dot = Control.new()
	for n: Control in [_heart_caption, _state_pill, _state_label, _wave_dot]:
		n.visible = false
		hb.add_child(n)


## A widget's own capsule (paint-float), taking the mouse (its tooltip).
func _frame(box: PanelContainer) -> void:
	if not capsule:
		return
	box.add_theme_stylebox_override("panel", capsule)
	box.custom_minimum_size.y = capsule_h
	box.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	box.mouse_filter = Control.MOUSE_FILTER_STOP


## Narrow screens (a big UI scale): a shorter meter.
func set_compact(on: bool) -> void:
	_heart_bar.custom_minimum_size = HP_BAR_NARROW if on else HP_BAR
	_heart_value.custom_minimum_size.x = 0.0 if on else 70.0
	(_wave_value.get_parent() as Control).custom_minimum_size.x = 0.0 if on else 150.0
	_wave_sep.custom_minimum_size.x = 0.0 if on or capsule else 12.0


func setup(c: Client, tip: UiTooltip) -> void:
	client = c
	tooltip = tip
	var says := func() -> Dictionary:
		var me := client.my_faction()
		var lines := []
		if me:
			lines.append(["heart", "%s / %s HP" % [UiTheme.num(me.heart_hp), UiTheme.num(Defs.HEART_HP)]])
		var body := "Your CEO, asleep at his desk. Heroes and rival keepers' staff beat on him when nobody stops them; at 0% uptime your branch is closed. He mends when left alone for a while. Keep fighters near him."
		if client.state.next_wave >= 0:
			lines.append(["audit", "Next audit: wave %d" % (client.state.wave + 1)])
			body += "\n\nThe Heavenly Compliance Department books an audit (a hero wave) through your Pearly Gate now and then. You get a warning first. Declining is not an option."
		return {"title": "The Boss & Audits", "icon": UiTheme.icon("boss"), "body": body, "lines": lines,
			"hint": "Space: go to the Boss."}
	if capsule:
		tooltip.attach(get_child(0).get_child(0), says)
		tooltip.attach(_wave_box, says)
	else:
		tooltip.attach(self, says)


func _icon(icon_name: String, px: float) -> TextureRect:
	var ic := TextureRect.new()
	ic.texture = UiTheme.kpi_icon(icon_name)
	ic.custom_minimum_size = Vector2(px, px)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.pivot_offset = Vector2(px, px) / 2.0
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return ic


## The health meter: the painted groove, a pale ghost of recent damage, the glossy fill (lava red,
## darker as it drops), and "UNDER ATTACK" on it while he's hit.
func _draw_uptime() -> void:
	var r := Rect2(Vector2.ZERO, _heart_bar.size)
	_heart_bar.draw_style_box(UiTheme.paint("hud_meter", Vector4.ZERO), r)
	var me := client.my_faction() if client and client.is_ready() else null
	var frac := clampf(float(me.heart_hp) / Defs.HEART_HP, 0.0, 1.0) if me else 1.0
	var inner := Rect2(r.position + Vector2(4, 4), r.size - Vector2(8, 8))
	var ghost := maxf(frac, _ghost)
	var min_w := inner.size.y
	if ghost > frac + 0.002:
		_heart_bar.draw_style_box(UiTheme.paint("hud_meter_fill", Vector4.ZERO, Color("fff0d0")), Rect2(inner.position, Vector2(maxf(min_w, inner.size.x * ghost), inner.size.y)))
	if frac > 0.0:
		var col := _meter_color(frac).lerp(Color.WHITE, 0.25 * _hit_glow)
		_heart_bar.draw_style_box(UiTheme.paint("hud_meter_fill", Vector4.ZERO, col), Rect2(inner.position, Vector2(maxf(min_w, inner.size.x * frac), inner.size.y)))
	if _hit_glow > 0.0:
		var f := UiTheme.font("title")
		var text := "UNDER ATTACK"
		var fs := 16
		var w := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var at := Vector2((r.size.x - w) * 0.5, r.size.y * 0.5 + fs * 0.36)
		var a := 0.6 + 0.4 * absf(sin(_t * 8.0))
		_heart_bar.draw_string_outline(f, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 5, Color(UiTheme.BG, a))
		_heart_bar.draw_string(f, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(UiTheme.TEXT, a))


## The meter's red: the lacquer's lava red, deeper as he weakens.
static func _meter_color(frac: float) -> Color:
	return Color("e8452c").lerp(Color("9e1b14"), clampf(1.0 - frac * 1.4, 0.0, 1.0))


static func _state_color(frac: float) -> Color:
	if frac >= 0.995:
		return UiTheme.GOOD
	if frac >= 0.4:
		return UiTheme.WARN
	return UiTheme.BAD


func _process(delta: float) -> void:
	if not client or not client.is_ready():
		return
	var me := client.my_faction()
	visible = me != null and me.alive
	if not visible:
		return
	_t += delta
	var frac := clampf(float(me.heart_hp) / Defs.HEART_HP, 0.0, 1.0)
	if _last_hp >= 0 and me.heart_hp < _last_hp:
		_hit_glow = 1.0
	_last_hp = me.heart_hp
	_hit_glow = maxf(0.0, _hit_glow - delta * 0.6)
	_ghost = maxf(frac, move_toward(_ghost, frac, delta * 0.25) if _hit_glow < 0.5 else _ghost)
	# Uptime history.
	_slot_min = minf(_slot_min, frac)
	_slot_t += delta
	if _slot_t >= BAR_SEC:
		_slot_t = 0.0
		_history.append(_slot_min)
		if _history.size() > BARS:
			_history.pop_front()
		_slot_min = frac
	_heart_bar.queue_redraw()
	_heart_value.text = "%d%%" % ceili(frac * 100.0)
	var col := _state_color(minf(frac, 1.0 if _hit_glow <= 0.0 else 0.99))
	_heart_value.add_theme_color_override("font_color", UiTheme.TEXT if col == UiTheme.GOOD else col)
	var beat := 1.0 + (0.12 if frac < 0.35 else 0.0) * maxf(0.0, sin(_t * 9.0))
	_heart_icon.scale = Vector2.ONE * beat
	_heart_icon.rotation = sin(_t * 40.0) * 0.12 * _hit_glow
	# He wakes up while he's being hit.
	var awake := _hit_glow > 0.0
	_heart_icon.modulate = Color(1.25, 0.85, 0.8) if awake else Color.WHITE

	var st := client.state
	var waves := st.next_wave >= 0
	_wave_box.visible = waves
	_wave_sep.visible = waves
	if not waves:
		return
	var heroes := 0
	for c: Creature in st.creatures.values():
		if Defs.is_hero(c.kind) and c.faction == Defs.HEROES and c.state != Defs.CState.DOWN and c.state != Defs.CState.CARRIED:
			heroes += 1
	var dot := UiTheme.TEXT_3
	if heroes > 0:
		_wave_value.text = "Auditors: %d" % heroes
		_wave_value.add_theme_color_override("font_color", UiTheme.BAD)
		_caption("AUDIT %d IN PROGRESS" % st.wave, UiTheme.BAD)
		_wave_icon.rotation = sin(_t * 5.0) * 0.1
		dot = UiTheme.BAD if fmod(_t, 1.0) < 0.6 else Color(UiTheme.BAD, 0.25)
	else:
		var secs := maxi(0, ceili((st.next_wave - st.tick) / float(Defs.TICK_RATE)))
		var soon := secs <= Defs.WAVE_WARNING_TICKS / Defs.TICK_RATE
		_wave_value.text = "Audit in %d:%02d" % [secs / 60, secs % 60]
		_wave_value.add_theme_color_override("font_color", UiTheme.WARN if soon else UiTheme.TEXT)
		_caption("STARTING SOON" if soon else "", UiTheme.WARN)
		_wave_icon.rotation = sin(_t * 22.0) * 0.12 if soon else 0.0
		dot = UiTheme.WARN if soon else UiTheme.INFO
	_wave_dot.set_meta("color", dot)


## The small word under the audit countdown ("" hides it).
func _caption(text: String, color: Color) -> void:
	if _wave_caption.text != text:
		_wave_caption.text = text
		_wave_caption.visible = text != ""
	_wave_caption.add_theme_color_override("font_color", color)


## What the Boss's tooltip hangs on (dev: --ui-tip=boss).
func tip_target() -> Control:
	return get_child(0).get_child(0) if capsule else self
