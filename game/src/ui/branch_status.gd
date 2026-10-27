class_name BranchStatus
extends PanelContainer
## The Boss and audit part of the HUD's top bar: the Boss's hit points (the Heart internally) and
## the countdown to the next Heavenly audit (hero wave). Draws no frame of its own. The Boss wakes up (icon), shakes and glows
## red while he takes hits; the countdown turns into "AUDIT UNDER WAY" while heroes are about,
## and hides when waves are off.

var client: Client
var tooltip: UiTooltip

var _heart_bar: ProgressBar
var _heart_fill: StyleBoxFlat
var _heart_value: Label
var _heart_icon: TextureRect
var _heart_caption: Label
var _wave_box: HBoxContainer
var _wave_sep: Control
var _wave_value: Label
var _wave_caption: Label
var _wave_icon: TextureRect
var _last_hp := -1
var _hit_glow := 0.0
var _t := 0.0


func _ready() -> void:
	add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	mouse_filter = Control.MOUSE_FILTER_STOP
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 8)
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(hb)

	var heart := HBoxContainer.new()
	heart.add_theme_constant_override("separation", 8)
	heart.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(heart)
	_heart_icon = _icon("boss", 42)
	heart.add_child(_heart_icon)
	var hv := VBoxContainer.new()
	hv.add_theme_constant_override("separation", 1)
	hv.alignment = BoxContainer.ALIGNMENT_CENTER
	hv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	heart.add_child(hv)
	var top := HBoxContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hv.add_child(top)
	_heart_caption = Label.new()
	_heart_caption.theme_type_variation = "Caption"
	_heart_caption.add_theme_font_size_override("font_size", 11)
	_heart_caption.text = "THE BOSS"
	_heart_caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_heart_caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(_heart_caption)
	_heart_value = Label.new()
	_heart_value.theme_type_variation = "Value"
	_heart_value.add_theme_font_size_override("font_size", 18)
	_heart_value.add_theme_constant_override("outline_size", 5)
	_heart_value.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(_heart_value)
	_heart_bar = ProgressBar.new()
	_heart_bar.show_percentage = false
	_heart_bar.custom_minimum_size = Vector2(150, 12)
	_heart_bar.max_value = 1.0
	_heart_bar.step = 0.001
	_heart_fill = UiTheme.flat(Color("e0483b"), UiTheme.INK, 2, 6, Vector4.ZERO)
	_heart_bar.add_theme_stylebox_override("fill", _heart_fill)
	_heart_bar.add_theme_stylebox_override("background", UiTheme.flat(Color("2a0c0b"), UiTheme.INK, 2, 6, Vector4.ZERO))
	_heart_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hv.add_child(_heart_bar)

	_wave_sep = _sep()
	hb.add_child(_wave_sep)
	_wave_box = HBoxContainer.new()
	_wave_box.add_theme_constant_override("separation", 6)
	_wave_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(_wave_box)
	_wave_icon = _icon("audit", 38)
	_wave_box.add_child(_wave_icon)
	var wv := VBoxContainer.new()
	wv.add_theme_constant_override("separation", -4)
	wv.alignment = BoxContainer.ALIGNMENT_CENTER
	wv.custom_minimum_size = Vector2(96, 0)
	wv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_wave_box.add_child(wv)
	_wave_value = Label.new()
	_wave_value.theme_type_variation = "Value"
	_wave_value.add_theme_font_size_override("font_size", 21)
	_wave_value.add_theme_constant_override("outline_size", 5)
	_wave_value.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wv.add_child(_wave_value)
	_wave_caption = Label.new()
	_wave_caption.theme_type_variation = "Caption"
	_wave_caption.add_theme_font_size_override("font_size", 11)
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
		var body := "Your CEO, asleep at his desk. Heroes and rival keepers' staff beat on him when nobody stops them; at 0 HP your branch is closed. He mends when left alone for a while. Keep fighters near him."
		if client.state.next_wave >= 0:
			lines.append(["audit", "Next audit: wave %d" % (client.state.wave + 1)])
			body += "\n\nThe Heavenly Compliance Department sends an audit (a hero wave) through your Pearly Gate now and then. You get a warning first."
		return {"title": "The Boss & Audits", "icon": UiTheme.icon("boss"), "body": body, "lines": lines,
			"hint": "Space: go to the Boss."})


func _icon(icon_name: String, px: float) -> TextureRect:
	var ic := TextureRect.new()
	ic.texture = UiTheme.icon(icon_name)
	ic.custom_minimum_size = Vector2(px, px)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.pivot_offset = Vector2(px, px) / 2.0
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return ic


func _sep() -> Control:
	var s := ColorRect.new()
	s.color = Color(UiTheme.GOLD, 0.3)
	s.custom_minimum_size = Vector2(2, 30)
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	s.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", 8)
	m.add_theme_constant_override("margin_right", 6)
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.add_child(s)
	return m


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
	_heart_bar.value = frac
	_heart_fill.bg_color = Color("f2b320").lerp(Color("e0483b"), clampf(1.6 - frac * 1.6, 0.0, 1.0) * 0.7 + 0.3).lerp(Color("ff5a3c"), _hit_glow * absf(sin(_t * 14.0)))
	_heart_value.text = "%d%%" % ceili(frac * 100.0)
	_heart_value.add_theme_color_override("font_color", Color("ffd0c0") if frac > 0.35 else Color("ff7a5c"))
	var beat := 1.0 + (0.12 if frac < 0.35 else 0.05) * maxf(0.0, sin(_t * (9.0 if _hit_glow > 0.0 else 4.0)))
	_heart_icon.scale = Vector2.ONE * beat
	_heart_icon.rotation = sin(_t * 40.0) * 0.12 * _hit_glow
	# He wakes up while he's being hit.
	var awake := _hit_glow > 0.0
	_heart_icon.texture = UiTheme.icon("boss_hit" if awake else "boss")
	_heart_caption.text = "UNDER ATTACK!" if awake else "THE BOSS"
	_heart_caption.add_theme_color_override("font_color", Color("ff8a6a") if awake else UiTheme.GOLD.lerp(UiTheme.CREAM, 0.35))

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
	if heroes > 0:
		_wave_value.text = "%d heroes" % heroes
		_wave_value.add_theme_color_override("font_color", Color("bfeeff"))
		_wave_caption.text = "AUDIT %d UNDER WAY" % st.wave
		_wave_icon.rotation = sin(_t * 5.0) * 0.1
	else:
		var secs := maxi(0, ceili((st.next_wave - st.tick) / float(Defs.TICK_RATE)))
		var soon := secs <= Defs.WAVE_WARNING_TICKS / Defs.TICK_RATE
		_wave_value.text = "%d:%02d" % [secs / 60, secs % 60]
		_wave_value.add_theme_color_override("font_color", Color("ff8a6a") if soon else UiTheme.CREAM)
		_wave_caption.text = "NEXT AUDIT"
		_wave_icon.rotation = sin(_t * 22.0) * 0.12 if soon else 0.0
