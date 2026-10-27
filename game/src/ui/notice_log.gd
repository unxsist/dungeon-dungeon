class_name NoticeLog
extends HBoxContainer
## Memo ticker on the console's top edge: the newest notice from head office as a paper slip
## (two lines at most, the full text in its tooltip) that fades after a while, and a "Memos"
## button that opens the history above the console. A memo that happened somewhere
## (Client.alert) has a pin: click it to go there.

signal jump(tile: Vector2i)

const SHOW_SEC := 9.0
const FADE_SEC := 1.2
const MAX_HISTORY := 40
const HISTORY_SIZE := Vector2(470, 380)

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


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", 6)
	_recent = MarginContainer.new()
	_recent.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_recent.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_recent)
	_header = Button.new()
	_header.theme_type_variation = "ConsoleTab"
	_header.focus_mode = Control.FOCUS_NONE
	_header.icon = UiTheme.icon("warning")
	_header.expand_icon = true
	_header.add_theme_constant_override("icon_max_width", 24)
	_header.add_theme_constant_override("h_separation", 5)
	_header.add_theme_font_size_override("font_size", 17)
	_header.size_flags_vertical = Control.SIZE_SHRINK_END
	_header.custom_minimum_size = Vector2(0, CommandPanel.TAB_H)
	_header.toggle_mode = true
	_header.toggled.connect(func(on: bool) -> void: set_expanded(on))
	add_child(_header)
	# The history opens upwards from the button, over the dungeon.
	_history_anchor = Control.new()
	_history_anchor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_history_anchor)
	_history_panel = PanelContainer.new()
	_history_panel.visible = false
	_history_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_history_panel.size = HISTORY_SIZE
	_history_panel.position = Vector2(-HISTORY_SIZE.x, -HISTORY_SIZE.y - 8)
	_history_anchor.add_child(_history_panel)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	_history_panel.add_child(vb)
	var title := Label.new()
	title.theme_type_variation = "Title"
	title.text = "Memos from Head Office"
	title.add_theme_font_size_override("font_size", 22)
	vb.add_child(title)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(scroll)
	_history = VBoxContainer.new()
	_history.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_history.add_theme_constant_override("separation", 5)
	scroll.add_child(_history)
	_update_header()


func set_expanded(on: bool) -> void:
	_expanded = on
	_header.set_pressed_no_signal(on)
	_history_panel.visible = on
	if on:
		for ch in _history.get_children():
			ch.queue_free()
		for e: Dictionary in _entries:
			_history.add_child(_slip(e, false))
		_fit_history.call_deferred()


## The history is as tall as its memos, up to HISTORY_SIZE.
func _fit_history() -> void:
	var h := minf(HISTORY_SIZE.y, 64.0 + _history.get_combined_minimum_size().y)
	_history_panel.size = Vector2(HISTORY_SIZE.x, h)
	_history_panel.position = Vector2(-HISTORY_SIZE.x, -h - 8)


func push(text: String) -> void:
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
	var slip := _show(e)
	# Slide in.
	slip.modulate.a = 0.0
	slip.position.y = 10.0
	var tw := slip.create_tween().set_parallel().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(slip, "modulate:a", 1.0, 0.18)
	tw.tween_property(slip, "position:y", 0.0, 0.25)
	_update_header()
	_header.pivot_offset = _header.size / 2.0
	_header.scale = Vector2(1.12, 1.12)
	_header.create_tween().tween_property(_header, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK)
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
	_header.text = "Memos %d" % _entries.size() if not _entries.is_empty() else "Memos"


func _slip(e: Dictionary, timed: bool) -> PanelContainer:
	var at: Vector2i = e["at"]
	var p := PanelContainer.new()
	var sb := UiTheme.flat(UiTheme.PAPER, UiTheme.INK, 2, 8, Vector4(6, 2, 8, 3))
	sb.border_width_left = 6
	sb.border_color = UiTheme.BAD if e["bad"] else UiTheme.INK
	sb.shadow_color = Color(0, 0, 0, 0.3)
	sb.shadow_size = 3
	sb.shadow_offset = Vector2(1, 2)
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
			tooltip.attach(p, func() -> Dictionary: return {"title": "Memo", "icon": UiTheme.icon(e["icon"]), "body": text,
				"hint": "Click to go there." if at.x >= 0 else ""})
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 6)
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(hb)
	hb.add_child(_icon(UiTheme.icon(e["icon"]), 26 if timed else 30))
	var l := Label.new()
	l.theme_type_variation = "Body"
	l.add_theme_font_size_override("font_size", 14 if timed else 15)
	l.add_theme_constant_override("line_spacing", -3)
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	l.custom_minimum_size = Vector2(60, 0)
	if timed:
		l.custom_minimum_size.y = 34
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		l.max_lines_visible = 2
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(l)
	if at.x >= 0:
		hb.add_child(_icon(UiTheme.icon("ping"), 22))
	return p


func _icon(tex: Texture2D, px: float) -> TextureRect:
	var ic := TextureRect.new()
	ic.texture = tex
	ic.custom_minimum_size = Vector2(px, px)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return ic


func _process(_delta: float) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	for ch in _recent.get_children():
		if not ch.has_meta("born"):
			continue
		var age := now - float(ch.get_meta("born"))
		if age > SHOW_SEC:
			var k := (age - SHOW_SEC) / FADE_SEC
			if k >= 1.0:
				_recent.remove_child(ch)
				ch.queue_free()
			else:
				(ch as CanvasItem).modulate.a = 1.0 - k
