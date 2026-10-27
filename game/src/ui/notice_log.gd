class_name NoticeLog
extends VBoxContainer
## Memo log above the site plan: notices from head office slide in as paper slips with an icon,
## newest at the bottom. A few recent ones stay for a moment and then fade, so the log is empty
## when nothing happens; the "Memos" tab opens the history. A memo that happened somewhere
## (Client.alert) has a pin: click it to go there.

signal jump(tile: Vector2i)

const SHOW_SEC := 9.0
const FADE_SEC := 1.2
const MAX_VISIBLE := 3
const MAX_HISTORY := 40
const SLIP_WIDTH := 380.0

## Global y the memo stack may not grow above (the HUD sets it under its left column, so memos
## never cover the mission checklist or the advisor); older memos make room first.
var top_limit := -INF

var _header: Button
var _recent: VBoxContainer
var _history_panel: PanelContainer
var _history: VBoxContainer
var _entries: Array = []  # {text, icon, bad, time, count, at: Vector2i}
var _expanded := false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	alignment = BoxContainer.ALIGNMENT_END
	add_theme_constant_override("separation", 5)
	_history_panel = PanelContainer.new()
	_history_panel.visible = false
	add_child(_history_panel)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(SLIP_WIDTH + 10, 360)
	_history_panel.add_child(scroll)
	_history = VBoxContainer.new()
	_history.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_history.add_theme_constant_override("separation", 5)
	scroll.add_child(_history)
	_recent = VBoxContainer.new()
	_recent.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_recent.add_theme_constant_override("separation", 5)
	add_child(_recent)
	_header = Button.new()
	_header.theme_type_variation = "TabButton"
	_header.focus_mode = Control.FOCUS_NONE
	_header.icon = UiTheme.icon("warning")
	_header.add_theme_constant_override("icon_max_width", 22)
	_header.add_theme_font_size_override("font_size", 15)
	_header.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_header.toggle_mode = true
	_header.toggled.connect(func(on: bool) -> void: set_expanded(on))
	add_child(_header)
	_update_header()


func set_expanded(on: bool) -> void:
	_expanded = on
	_header.set_pressed_no_signal(on)
	_history_panel.visible = on
	_recent.visible = not on
	if on:
		for ch in _history.get_children():
			ch.queue_free()
		for e: Dictionary in _entries:
			_history.add_child(_slip(e, false))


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
	var slip := _slip(e, true)
	_recent.add_child(slip)
	while _recent.get_child_count() > MAX_VISIBLE:
		var first := _recent.get_child(0)
		_recent.remove_child(first)
		first.queue_free()
	# Slide in.
	slip.modulate.a = 0.0
	var tw := slip.create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(slip, "modulate:a", 1.0, 0.18)
	_update_header()
	if _expanded:
		var h := _slip(e, false)
		_history.add_child(h)
		_history.move_child(h, 0)


## The newest memo happened at this tile (Client.alert follows its notice).
func tag_newest(tile: Vector2i) -> void:
	if _entries.is_empty() or (_entries[0]["at"] as Vector2i).x >= 0:
		return
	_entries[0]["at"] = tile
	_replace_newest()


func _replace_newest() -> void:
	var n := _recent.get_child_count()
	if n > 0:
		var last := _recent.get_child(n - 1)
		_recent.remove_child(last)
		last.queue_free()
	_recent.add_child(_slip(_entries[0], true))
	_update_header()


func _update_header() -> void:
	_header.text = "Memos (%d)" % _entries.size()
	_header.visible = not _entries.is_empty()


func _slip(e: Dictionary, timed: bool) -> PanelContainer:
	var at: Vector2i = e["at"]
	var p := PanelContainer.new()
	var sb := UiTheme.flat(UiTheme.PAPER, UiTheme.INK, 2, 9, Vector4(8, 4, 10, 5))
	sb.border_width_left = 7
	sb.border_color = UiTheme.BAD if e["bad"] else UiTheme.INK
	sb.shadow_color = Color(0, 0, 0, 0.3)
	sb.shadow_size = 3
	sb.shadow_offset = Vector2(2, 3)
	p.add_theme_stylebox_override("panel", sb)
	p.custom_minimum_size = Vector2(SLIP_WIDTH, 0)
	p.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if at.x >= 0:
		p.mouse_filter = Control.MOUSE_FILTER_STOP
		p.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		p.tooltip_text = ""
		p.gui_input.connect(func(ev: InputEvent) -> void:
			if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
				jump.emit(at)
				p.accept_event())
	if timed:
		p.set_meta("born", float(e["time"]))
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 8)
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(hb)
	hb.add_child(_icon(UiTheme.icon(e["icon"]), 32))
	var l := Label.new()
	l.theme_type_variation = "Body"
	l.add_theme_font_size_override("font_size", 15)
	l.text = e["text"] + ("  ×%d" % e["count"] if int(e["count"]) > 1 else "")
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(SLIP_WIDTH - (96 if at.x >= 0 else 60), 0)
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(l)
	if at.x >= 0:
		hb.add_child(_icon(UiTheme.icon("ping"), 26))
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
	if not _expanded and _recent.get_child_count() > 1 and get_global_rect().position.y < top_limit:
		var oldest := _recent.get_child(0)
		_recent.remove_child(oldest)
		oldest.queue_free()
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
