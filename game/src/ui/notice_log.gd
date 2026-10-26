class_name NoticeLog
extends VBoxContainer
## Memo log: notices from head office slide in as paper slips with an icon, newest on top.
## Recent ones stay visible for a while and then fade; the "Memos" tab expands the history.

const SHOW_SEC := 14.0
const FADE_SEC := 1.2
const MAX_VISIBLE := 5
const MAX_HISTORY := 40

var _header: Button
var _recent: VBoxContainer
var _history_panel: PanelContainer
var _history: VBoxContainer
var _entries: Array = []  # {text, icon, bad, time, count}
var _expanded := false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", 6)
	_header = Button.new()
	_header.theme_type_variation = "TabButton"
	_header.focus_mode = Control.FOCUS_NONE
	_header.icon = UiTheme.icon("warning")
	_header.expand_icon = true
	_header.add_theme_constant_override("icon_max_width", 26)
	_header.add_theme_font_size_override("font_size", 18)
	_header.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_header.toggle_mode = true
	_header.toggled.connect(func(on: bool) -> void: set_expanded(on))
	add_child(_header)
	_recent = VBoxContainer.new()
	_recent.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_recent.add_theme_constant_override("separation", 6)
	add_child(_recent)
	_history_panel = PanelContainer.new()
	_history_panel.visible = false
	add_child(_history_panel)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(430, 380)
	_history_panel.add_child(scroll)
	_history = VBoxContainer.new()
	_history.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_history.add_theme_constant_override("separation", 6)
	scroll.add_child(_history)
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
		var first := _recent.get_child(0) if _recent.get_child_count() > 0 else null
		if first:
			first.queue_free()
			_recent.remove_child(first)
		var s := _slip(_entries[0], true)
		_recent.add_child(s)
		_recent.move_child(s, 0)
		_update_header()
		return
	var e := {"text": text, "icon": UiCatalog.notice_icon(text), "bad": UiCatalog.notice_is_bad(text), "time": now, "count": 1}
	_entries.push_front(e)
	if _entries.size() > MAX_HISTORY:
		_entries.pop_back()
	var slip := _slip(e, true)
	_recent.add_child(slip)
	_recent.move_child(slip, 0)
	while _recent.get_child_count() > MAX_VISIBLE:
		var last := _recent.get_child(_recent.get_child_count() - 1)
		_recent.remove_child(last)
		last.queue_free()
	# Slide in from the left.
	slip.modulate.a = 0.0
	var tw := slip.create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(slip, "modulate:a", 1.0, 0.18)
	_update_header()
	if _expanded:
		_history.add_child(_slip(e, false))
		_history.move_child(_history.get_child(_history.get_child_count() - 1), 0)


func _update_header() -> void:
	_header.text = "Memos (%d)" % _entries.size()
	_header.visible = not _entries.is_empty()


func _slip(e: Dictionary, timed: bool) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := UiTheme.flat(UiTheme.PAPER, UiTheme.INK, 3, 10, Vector4(10, 6, 14, 7))
	sb.border_width_left = 8
	sb.border_color = UiTheme.BAD if e["bad"] else UiTheme.INK
	sb.shadow_color = Color(0, 0, 0, 0.35)
	sb.shadow_size = 4
	sb.shadow_offset = Vector2(2, 3)
	p.add_theme_stylebox_override("panel", sb)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.custom_minimum_size = Vector2(420, 0)
	p.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	if timed:
		p.set_meta("born", float(e["time"]))
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 10)
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(hb)
	var ic := TextureRect.new()
	ic.texture = UiTheme.icon(e["icon"])
	ic.custom_minimum_size = Vector2(40, 40)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(ic)
	var l := Label.new()
	l.theme_type_variation = "Body"
	l.add_theme_font_size_override("font_size", 17)
	l.text = e["text"] + ("  ×%d" % e["count"] if int(e["count"]) > 1 else "")
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(340, 0)
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(l)
	return p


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
