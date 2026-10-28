class_name BranchStatus
extends PanelContainer
## The Boss and audit widgets on the HUD's top bar. The Boss (the Heart internally): his painted
## head, "Boss uptime 87%" and a health bar (green, amber after hits, red when low; a pale ghost of
## the last hits drains after it). His head wakes up and shakes while he takes hits. The next
## Heavenly audit (hero wave): a halo, "in 4:20", "Starting soon" in the warning window, "5 on
## site" while heroes are about; it hides when waves are off.

## Kept for older callers: the uptime history is gone (the bar shows the HP).
const BAR_SEC := 3.0
const BARS := 20
## The health bar's size.
const HP_BAR := Vector2(150, 14)

var client: Client
var tooltip: UiTooltip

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
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 8)
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(hb)

	var heart_box := PanelContainer.new()
	heart_box.theme_type_variation = "Kpi"
	heart_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	heart_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hb.add_child(heart_box)
	var heart := HBoxContainer.new()
	heart.add_theme_constant_override("separation", 8)
	heart.mouse_filter = Control.MOUSE_FILTER_IGNORE
	heart_box.add_child(heart)
	_heart_icon = _icon("boss", 36)
	heart.add_child(_heart_icon)
	var hv := VBoxContainer.new()
	hv.add_theme_constant_override("separation", 1)
	hv.alignment = BoxContainer.ALIGNMENT_CENTER
	hv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	heart.add_child(hv)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 6)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hv.add_child(top)
	_heart_caption = Label.new()
	_heart_caption.theme_type_variation = "Caption"
	_heart_caption.add_theme_font_size_override("font_size", 10)
	_heart_caption.text = "BOSS UPTIME"
	_heart_caption.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_heart_caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(_heart_caption)
	_heart_value = Label.new()
	_heart_value.theme_type_variation = "Value"
	_heart_value.add_theme_font_size_override("font_size", 15)
	_heart_value.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(_heart_value)
	_state_pill = PanelContainer.new()
	_state_pill.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	_state_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_state_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(_state_pill)
	_state_label = Label.new()
	_state_label.theme_type_variation = "Caption"
	_state_label.add_theme_font_size_override("font_size", 9)
	_state_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_state_pill.add_child(_state_label)
	_heart_bar = Control.new()
	_heart_bar.custom_minimum_size = HP_BAR
	_heart_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_heart_bar.draw.connect(_draw_uptime)
	hv.add_child(_heart_bar)

	_wave_sep = Control.new()
	_wave_sep.custom_minimum_size = Vector2(0, 0)
	hb.add_child(_wave_sep)
	_wave_box = PanelContainer.new()
	_wave_box.theme_type_variation = "Kpi"
	_wave_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_wave_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hb.add_child(_wave_box)
	var wave := HBoxContainer.new()
	wave.add_theme_constant_override("separation", 8)
	wave.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_wave_box.add_child(wave)
	_wave_icon = _icon("audit", 34)
	wave.add_child(_wave_icon)
	var wv := VBoxContainer.new()
	wv.add_theme_constant_override("separation", 0)
	wv.alignment = BoxContainer.ALIGNMENT_CENTER
	wv.custom_minimum_size = Vector2(104, 0)
	wv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wave.add_child(wv)
	var wtop := HBoxContainer.new()
	wtop.add_theme_constant_override("separation", 5)
	wtop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wv.add_child(wtop)
	_wave_dot = Control.new()
	_wave_dot.custom_minimum_size = Vector2(0, 8)
	_wave_dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_wave_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wtop.add_child(_wave_dot)
	_wave_value = Label.new()
	_wave_value.theme_type_variation = "Value"
	_wave_value.add_theme_font_size_override("font_size", 20)
	_wave_value.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wtop.add_child(_wave_value)
	_wave_caption = Label.new()
	_wave_caption.theme_type_variation = "Caption"
	_wave_caption.add_theme_font_size_override("font_size", 10)
	_wave_caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wv.add_child(_wave_caption)


func setup(c: Client, tip: UiTooltip) -> void:
	client = c
	tooltip = tip
	tooltip.attach(self, func() -> Dictionary:
		var me := client.my_faction()
		var lines := []
		if me:
			lines.append(["heart", "%s / %s HP" % [UiTheme.num(me.heart_hp), UiTheme.num(Defs.HEART_HP)]])
		var body := "Your CEO, asleep at his desk. Heroes and rival keepers' staff beat on him when nobody stops them; at 0% uptime your branch is closed. He mends when left alone for a while. Keep fighters near him."
		if client.state.next_wave >= 0:
			lines.append(["audit", "Next audit: wave %d" % (client.state.wave + 1)])
			body += "\n\nThe Heavenly Compliance Department books an audit (a hero wave) through your Pearly Gate now and then. You get a warning first. Declining is not an option."
		return {"title": "The Boss & Audits", "icon": UiTheme.icon("boss"), "body": body, "lines": lines,
			"hint": "Space: go to the Boss."})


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


## The health bar: the painted groove, a pale ghost of recent damage, the fill in the state's colour.
func _draw_uptime() -> void:
	var r := Rect2(Vector2.ZERO, _heart_bar.size)
	_heart_bar.draw_style_box(UiTheme.bar_track(), r)
	var me := client.my_faction() if client and client.is_ready() else null
	var frac := clampf(float(me.heart_hp) / Defs.HEART_HP, 0.0, 1.0) if me else 1.0
	var inner := r.grow(-2.0)
	var ghost := maxf(frac, _ghost)
	if ghost > frac + 0.002:
		_heart_bar.draw_style_box(UiTheme.bar_fill(Color("fff0d0")), Rect2(inner.position, Vector2(maxf(10.0, inner.size.x * ghost), inner.size.y)))
	if frac > 0.0:
		var col := _state_color(minf(frac, 1.0 if _hit_glow <= 0.0 else 0.99))
		_heart_bar.draw_style_box(UiTheme.bar_fill(col.lightened(0.2)), Rect2(inner.position, Vector2(maxf(10.0, inner.size.x * frac), inner.size.y)))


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
	var state := "· OPERATIONAL" if col == UiTheme.GOOD else ("· DEGRADED" if col == UiTheme.WARN else "· MAJOR OUTAGE")
	if _state_label.text != state:
		_state_label.text = state
		_state_label.add_theme_color_override("font_color", UiTheme.TEXT_3 if col == UiTheme.GOOD else col)
	var beat := 1.0 + (0.12 if frac < 0.35 else 0.0) * maxf(0.0, sin(_t * 9.0))
	_heart_icon.scale = Vector2.ONE * beat
	_heart_icon.rotation = sin(_t * 40.0) * 0.12 * _hit_glow
	# He wakes up while he's being hit.
	var awake := _hit_glow > 0.0
	_heart_icon.modulate = Color(1.25, 0.85, 0.8) if awake else Color.WHITE
	_heart_caption.text = "BOSS UNDER ATTACK" if awake else "BOSS UPTIME"
	_heart_caption.add_theme_color_override("font_color", UiTheme.BAD if awake else UiTheme.TEXT_3)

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
		_wave_value.text = "%d on site" % heroes
		_wave_value.add_theme_color_override("font_color", UiTheme.BAD)
		_wave_caption.text = "AUDIT %d · IN PROGRESS" % st.wave
		_wave_icon.rotation = sin(_t * 5.0) * 0.1
		dot = UiTheme.BAD if fmod(_t, 1.0) < 0.6 else Color(UiTheme.BAD, 0.25)
	else:
		var secs := maxi(0, ceili((st.next_wave - st.tick) / float(Defs.TICK_RATE)))
		var soon := secs <= Defs.WAVE_WARNING_TICKS / Defs.TICK_RATE
		_wave_value.text = "in %d:%02d" % [secs / 60, secs % 60]
		_wave_value.add_theme_color_override("font_color", UiTheme.WARN if soon else UiTheme.TEXT)
		_wave_caption.text = "STARTING SOON" if soon else "AUDIT %d · HEAVEN" % (st.wave + 1)
		_wave_icon.rotation = sin(_t * 22.0) * 0.12 if soon else 0.0
		dot = UiTheme.WARN if soon else UiTheme.INFO
	_wave_dot.set_meta("color", dot)
	_wave_dot.queue_redraw()
