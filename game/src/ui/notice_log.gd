class_name NoticeLog
extends HBoxContainer
## The memo ticker in the console (the Hud puts it in a sunken brass-rimmed groove): the newest
## notice from the department that sent it (@HeadOffice, @Payroll, @HR, @Security, @R&D: sender()),
## one line in cream with the full text in its tooltip, dimming after a while; and the fax machine, the inbox button that
## opens the memo tray (a brass-framed sheet) above the console with the history. New memos come off the fax
## (it shudders and prints); bad news makes it screech. A memo that happened somewhere
## (Client.alert) has a pin: click it to go there.

signal jump(tile: Vector2i)

const SHOW_SEC := 9.0
const FADE_SEC := 1.2
const MAX_HISTORY := 40
const HISTORY_SIZE := Vector2(520, 440)
## Seconds between two fax screeches.
const FAX_GAP_SEC := 25.0

## The HUD's tooltip (full text of a slip).
var tooltip: UiTooltip

var _header: Button
## Holds the newest slip (at most one).
var _recent: Control
var _history_anchor: Control
var _history_panel: PanelContainer
var _history: VBoxContainer
var _entries: Array = []  # {text, icon, bad, time, count, at: Vector2i}
var _expanded := false
var _unread := 0
var _unread_badge: Label
var _paper: Control
var _fax_t := -100.0
var _print_t := 1.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", 6)
	_recent = MarginContainer.new()
	_recent.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_recent.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_recent)
	var quiet := Label.new()
	quiet.theme_type_variation = "Small"
	quiet.text = "No new memos from Head Office."
	quiet.add_theme_color_override("font_color", Color(UiTheme.TEXT_3, 0.8))
	quiet.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	quiet.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_recent.add_child(quiet)
	# The fax machine: the inbox.
	_header = Button.new()
	_header.name = "Memos"
	_header.theme_type_variation = "IconButton"
	_header.focus_mode = Control.FOCUS_NONE
	_header.icon = UiTheme.paint_tex("fax") if UiTheme.paint_tex("fax") else UiTheme.hellos("fax")
	_header.expand_icon = true
	_header.add_theme_constant_override("icon_max_width", 30)
	_header.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_header.custom_minimum_size = Vector2(46, 40)
	_header.toggle_mode = true
	_header.toggled.connect(func(on: bool) -> void: set_expanded(on))
	add_child(_header)
	_paper = Control.new()
	_paper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_paper.draw.connect(_draw_paper)
	_header.add_child(_paper)
	_unread_badge = Label.new()
	_unread_badge.theme_type_variation = "KbdText"
	_unread_badge.add_theme_color_override("font_color", Color.WHITE)
	_unread_badge.add_theme_font_size_override("font_size", 12)
	_unread_badge.add_theme_stylebox_override("normal", UiTheme.bubble())
	_unread_badge.position = Vector2(32, -8)
	_unread_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_header.add_child(_unread_badge)
	# The history opens upwards from the button, over the dungeon.
	_history_anchor = Control.new()
	_history_anchor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_history_anchor)
	_history_panel = PanelContainer.new()
	_history_panel.theme_type_variation = "CardRaised"
	_history_panel.add_theme_stylebox_override("panel", UiTheme.paper_raised(24))
	UiTheme.paper(_history_panel)
	_history_panel.visible = false
	_history_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_history_panel.z_index = 2  # over Head Office's subtitles
	_history_panel.size = HISTORY_SIZE
	_history_panel.position = Vector2(-HISTORY_SIZE.x, -HISTORY_SIZE.y - 8)
	_history_anchor.add_child(_history_panel)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	_history_panel.add_child(vb)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	vb.add_child(head)
	var title := Label.new()
	title.theme_type_variation = "Title"
	title.text = "Memos"
	title.add_theme_font_size_override("font_size", 28)
	head.add_child(title)
	var sub := Label.new()
	sub.theme_type_variation = "TextMuted"
	sub.text = "From Head Office, by fax"
	sub.add_theme_font_size_override("font_size", 15)
	sub.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sub.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(sub)
	vb.add_child(HSeparator.new())
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(scroll)
	_history = VBoxContainer.new()
	_history.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_history.add_theme_constant_override("separation", 2)
	scroll.add_child(_history)
	_update_header()


func set_expanded(on: bool) -> void:
	_expanded = on
	_header.set_pressed_no_signal(on)
	_history_panel.visible = on
	if on:
		_unread = 0
		_update_header()
		for ch in _history.get_children():
			ch.queue_free()
		for e: Dictionary in _entries:
			_history.add_child(_slip(e, false))
		_fit_history.call_deferred()


## The history is as tall as its memos, up to HISTORY_SIZE.
func _fit_history() -> void:
	var h := minf(HISTORY_SIZE.y, 124.0 + _history.get_combined_minimum_size().y)
	_history_panel.size = Vector2(HISTORY_SIZE.x, h)
	_history_panel.position = Vector2(-HISTORY_SIZE.x, -h - 10)


## A new memo; quiet ones only go into the history (the Hud shows refusals as a Hell 95 box).
func push(text: String, quiet := false) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	# Repeats of the newest memo just bump a counter.
	if not _entries.is_empty() and _entries[0]["text"] == text and now - float(_entries[0]["time"]) < SHOW_SEC:
		_entries[0]["count"] = int(_entries[0]["count"]) + 1
		_entries[0]["time"] = now
		_replace_newest()
		return
	var e := {"text": text, "icon": UiCatalog.notice_icon(text), "bad": UiCatalog.notice_is_bad(text), "time": now, "count": 1,
		"at": Vector2i(-1, -1)}
	_entries.push_front(e)
	if _entries.size() > MAX_HISTORY:
		_entries.pop_back()
	if quiet:
		if _expanded:
			var q := _slip(e, false)
			_history.add_child(q)
			_history.move_child(q, 0)
			_fit_history.call_deferred()
		return
	var slip := _show(e)
	# Slide up into place.
	slip.modulate.a = 0.0
	slip.position.y = 12.0
	var tw := slip.create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(slip, "modulate:a", 1.0, 0.18)
	tw.tween_property(slip, "position:y", 0.0, 0.25)
	if not _expanded:
		_unread += 1
	_update_header()
	# The fax prints it.
	_print_t = 0.0
	if e["bad"] and now - _fax_t > FAX_GAP_SEC:
		_fax_t = now
		MenuFx.sfx(self, "ui_fax")
	if _expanded:
		var h := _slip(e, false)
		_history.add_child(h)
		_history.move_child(h, 0)
		_fit_history.call_deferred()


## The newest memo happened at this tile (Client.alert follows its notice).
func tag_newest(tile: Vector2i) -> void:
	if _entries.is_empty() or (_entries[0]["at"] as Vector2i).x >= 0:
		return
	_entries[0]["at"] = tile
	_replace_newest()


func _replace_newest() -> void:
	_show(_entries[0])
	_update_header()


## Put a slip for this memo in the ticker, replacing the one there.
func _show(e: Dictionary) -> Control:
	for ch in _recent.get_children():
		_recent.remove_child(ch)
		ch.queue_free()
	var slip := _slip(e, true)
	_recent.add_child(slip)
	return slip


func _update_header() -> void:
	_unread_badge.text = str(_unread) if _unread < 100 else "99+"
	_unread_badge.visible = _unread > 0
	_unread_badge.reset_size()


## The department a memo comes from, by its icon: [handle, avatar icon, avatar colour, name colour].
static func sender(icon_name: String) -> Array:
	match icon_name:
		"gold", "broke", "clock", "soul":
			return ["Payroll", "gold", Color("5a3a12"), Color("ffb36b")]
		"staff", "imp", "exit", "strike", "hand", "bed_full", "no_snacks":
			return ["HR", "staff", Color("4a1d24"), UiTheme.LAVA_HI]
		"fight", "foe", "raid", "audit", "boss_hit", "halo_broken":
			return ["Security", "audit", Color("4a3a14"), UiTheme.WARN]
		"research", "craft":
			return ["R&D", "research", Color("173a48"), UiTheme.INFO]
		"dig":
			return ["Facilities", "dig", Color("3a3030"), UiTheme.TEXT_2]
	return ["HeadOffice", "", Color("4a1612"), UiTheme.GOLD]


## A sender's round avatar (HeadOffice wears the HellOS mark).
static func sender_avatar(who: Array, px: float) -> PanelContainer:
	var tex := UiTheme.icon(String(who[1])) if String(who[1]) != "" else UiTheme.hellos("hellos_mark")
	return UiTheme.avatar(tex, who[2], px)


func _slip(e: Dictionary, timed: bool) -> PanelContainer:
	var at: Vector2i = e["at"]
	var who := sender(String(e["icon"]))
	var p := PanelContainer.new()
	if timed:
		# Cream on the ticker's lacquer.
		var pad := StyleBoxEmpty.new()
		pad.content_margin_left = 4
		pad.content_margin_right = 4
		p.add_theme_stylebox_override("panel", pad)
	else:
		var sb := UiTheme.flat(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 10, Vector4(6, 6, 6, 6))
		if e["bad"]:
			sb.bg_color = Color(UiTheme.INK_BAD, 0.08)
		p.add_theme_stylebox_override("panel", sb)
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.size_flags_vertical = Control.SIZE_SHRINK_END if timed else Control.SIZE_FILL
	p.mouse_filter = Control.MOUSE_FILTER_PASS if timed else Control.MOUSE_FILTER_IGNORE
	if at.x >= 0:
		p.mouse_filter = Control.MOUSE_FILTER_STOP
		p.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		p.gui_input.connect(func(ev: InputEvent) -> void:
			if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
				jump.emit(at)
				p.accept_event())
	var text: String = e["text"] + ("  ×%d" % e["count"] if int(e["count"]) > 1 else "")
	if timed:
		p.set_meta("born", float(e["time"]))
		if tooltip:
			tooltip.attach(p, func() -> Dictionary: return {"title": "@" + String(who[0]), "icon": UiTheme.icon(String(e["icon"])), "body": text,
				"hint": "Click to go there." if at.x >= 0 else ""})
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 8)
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(hb)
	hb.add_child(sender_avatar(who, 32 if timed else 34))
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 0)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(col)
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 6 if timed else 8)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(line)
	var handle := Label.new()
	handle.theme_type_variation = "Bold"
	handle.text = "@" + String(who[0])
	handle.add_theme_font_size_override("font_size", 16)
	handle.add_theme_color_override("font_color", who[3] if timed else (who[3] as Color).darkened(0.5))
	handle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_child(handle)
	var l := Label.new()
	l.theme_type_variation = "Body"
	l.add_theme_font_size_override("font_size", 16)
	if timed:
		# paint-float: one line on the ticker, the sender's handle and the memo (the tooltip has it
		# whole); no timestamp (it is always "now").
		l.add_theme_color_override("font_color", Color("ffc4b6") if e["bad"] else UiTheme.TEXT)
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.text = text
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.custom_minimum_size = Vector2(60, 0)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if timed:
		l.clip_text = true
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		line.add_child(l)
	else:
		var when := Label.new()
		when.theme_type_variation = "TextMuted"
		when.text = _ago(float(e["time"]))
		when.add_theme_font_size_override("font_size", 14)
		when.mouse_filter = Control.MOUSE_FILTER_IGNORE
		line.add_child(when)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		col.add_child(l)
	if at.x >= 0:
		hb.add_child(_icon(UiTheme.icon("ping"), 20))
	return p


static func _ago(t: float) -> String:
	var s := int(Time.get_ticks_msec() / 1000.0 - t)
	if s < 60:
		return "just now"
	if s < 3600:
		return "%d min ago" % (s / 60)
	return "%d h ago" % (s / 3600)


func _icon(tex: Texture2D, px: float) -> TextureRect:
	var ic := TextureRect.new()
	ic.texture = tex
	ic.custom_minimum_size = Vector2(px, px)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return ic


## A sheet of paper sliding out of the fax's top while it prints.
func _draw_paper() -> void:
	if _print_t >= 1.0:
		return
	var k := clampf(_print_t / 0.6, 0.0, 1.0)
	var w := 14.0
	var h := 12.0 * k
	var x := (_header.size.x - w) * 0.5
	_paper.draw_rect(Rect2(x, 6.0 - h, w, h), UiTheme.TEXT)
	for i in int(h / 3.0):
		_paper.draw_line(Vector2(x + 3, 6.0 - h + 2 + i * 3), Vector2(x + w - 3, 6.0 - h + 2 + i * 3), UiTheme.TEXT_3, 1.0)


func _process(delta: float) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	if _print_t < 1.0:
		_print_t = minf(1.0, _print_t + delta)
		_header.pivot_offset = _header.size * 0.5
		_header.rotation = sin(_print_t * 70.0) * 0.05 * (1.0 - _print_t)
		_paper.queue_redraw()
	for ch in _recent.get_children():
		if not ch.has_meta("born"):
			continue
		var age := now - float(ch.get_meta("born"))
		if age > SHOW_SEC:
			# Old news dims but stays on the ticker until the next memo.
			(ch as CanvasItem).modulate.a = 1.0 - 0.45 * clampf((age - SHOW_SEC) / FADE_SEC, 0.0, 1.0)
