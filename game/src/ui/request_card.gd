class_name RequestCard
extends PanelContainer
## DRAMA: Head Office's request to your branch (GameState.requests, see HeadOffice), as a letter on
## brass-framed paper under the top bar's right end (clear of the subtitles and the console). On offer: who's asking, what, the reward and the penalty, Accept and
## Decline, and a ring counting down the time to answer. Accepted: a compact card with the progress and
## the deadline ring (click it for the details). Settled: stamped APPROVED or FAILED for a few seconds.
## Theme variations only (Small, Title, Body, Bold; the default panel and buttons), so the HUD's
## restyle applies. Commands go to the host (Simulation.Cmd.ANSWER_REQUEST).

const WIDTH := 450.0
const ICON_PX := 44.0

var _client: Client
var _icon: TextureRect
var _from: Label
var _title: Label
var _body: Label
var _terms: HBoxContainer
var _reward: Label
var _penalty: Label
var _buttons: HBoxContainer
var _accept: Button
var _decline: Button
var _progress: HBoxContainer
var _bar: ProgressBar
var _bar_text: Label
var _result: Label
var _ring: _Ring
var _sig := ""
var _expanded := false
var _sent := false


func _ready() -> void:
	name = "RequestCard"
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_preset(Control.PRESET_TOP_RIGHT)
	grow_horizontal = Control.GROW_DIRECTION_BEGIN
	grow_vertical = Control.GROW_DIRECTION_END
	custom_minimum_size = Vector2(WIDTH, 0)
	offset_right = -Hud.EDGE - 14.0
	offset_left = offset_right - WIDTH
	offset_top = Hud.TOP_H + 14.0
	offset_bottom = offset_top
	visible = false
	gui_input.connect(_on_input)
	add_theme_stylebox_override("panel", UiTheme.paper_raised(24))
	UiTheme.paper(self)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(vb)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(head)
	_icon = TextureRect.new()
	_icon.texture = UiTheme.icon("drama_request")
	_icon.custom_minimum_size = Vector2(ICON_PX, ICON_PX)
	_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_icon.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_child(_icon)
	var who := VBoxContainer.new()
	who.add_theme_constant_override("separation", -2)
	who.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	who.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_child(who)
	_from = _label("Small", 13)
	_from.text = "HEAD OFFICE  ·  REQUEST"
	_from.theme_type_variation = "Caption"
	_from.add_theme_color_override("font_color", UiTheme.INK_BAD)
	who.add_child(_from)
	_title = _label("Heading", 22)
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	who.add_child(_title)
	_ring = _Ring.new()
	_ring.custom_minimum_size = Vector2(54, 54)
	_ring.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_child(_ring)

	_body = _label("Body", 15)
	_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(_body)
	_terms = HBoxContainer.new()
	_terms.add_theme_constant_override("separation", 6)
	_terms.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(_terms)
	_terms.add_child(_pic("drama_won", 20))
	_reward = _label("Bold", 14)
	_reward.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_reward.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_terms.add_child(_reward)
	_terms.add_child(_pic("drama_failed", 20))
	_penalty = _label("Bold", 14)
	_penalty.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_penalty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_terms.add_child(_penalty)

	_buttons = HBoxContainer.new()
	_buttons.add_theme_constant_override("separation", 10)
	_buttons.alignment = BoxContainer.ALIGNMENT_END
	vb.add_child(_buttons)
	_decline = Button.new()
	_decline.text = "Decline"
	_decline.focus_mode = Control.FOCUS_NONE
	_decline.pressed.connect(_answer.bind(false))
	_buttons.add_child(_decline)
	_accept = Button.new()
	_accept.theme_type_variation = "PrimaryButton"
	_accept.text = "Accept"
	_accept.focus_mode = Control.FOCUS_NONE
	_accept.pressed.connect(_answer.bind(true))
	_buttons.add_child(_accept)

	_progress = HBoxContainer.new()
	_progress.add_theme_constant_override("separation", 8)
	_progress.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(_progress)
	_bar = ProgressBar.new()
	_bar.show_percentage = false
	_bar.custom_minimum_size = Vector2(0, 18)
	_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_progress.add_child(_bar)
	_bar_text = _label("Bold", 14)
	_progress.add_child(_bar_text)

	_result = _label("Body", 15)
	_result.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(_result)


func _label(variation: String, px: int) -> Label:
	var l := Label.new()
	l.theme_type_variation = variation
	l.add_theme_font_size_override("font_size", px)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _pic(icon_name: String, px: float) -> TextureRect:
	var t := TextureRect.new()
	t.texture = UiTheme.icon(icon_name)
	t.custom_minimum_size = Vector2(px, px)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return t


func _process(_delta: float) -> void:
	var hud := get_parent() as Hud
	_client = hud.client if hud else null
	if not _client or not _client.is_ready():
		visible = false
		return
	var r: Dictionary = _client.state.requests.get(_client.faction, {})
	var me := _client.my_faction()
	visible = not r.is_empty() and me != null and me.alive and not hud.pause_menu.visible and not hud.results.visible
	if not visible:
		_sig = ""
		return
	var s := String(r["s"])
	var tick := _client.render_tick()
	var sig := "%s|%s|%d|%s" % [r["id"], s, int(r.get("prog", 0)), str(_expanded)]
	if sig != _sig:
		if s != "offer":
			_sent = false
		_sig = sig
		_fill(r, s)
	# The ring: time left to answer (offer) or to deliver (active).
	var total := float(Defs.HO_OFFER_TICKS) if s == "offer" else float(int(Defs.REQUEST_PROPS[r["id"]]["secs"]) * Defs.TICK_RATE)
	if String(Defs.REQUEST_PROPS[r["id"]]["check"]) == "no_loss":
		total = maxf(1.0, float(int(r["until"]) - int(r.get("at", 0))))
	var left := maxf(0.0, float(int(r["until"])) - tick)
	_ring.visible = s == "offer" or s == "active"
	_ring.frac = clampf(left / maxf(1.0, total), 0.0, 1.0)
	_ring.text = "%d" % ceili(left / Defs.TICK_RATE) if left < 100 * Defs.TICK_RATE else "%d:%02d" % [int(left / Defs.TICK_RATE) / 60, int(left / Defs.TICK_RATE) % 60]
	_ring.queue_redraw()
	# Shrink back as the content changes (it hangs from the top bar).
	var m := get_combined_minimum_size()
	offset_bottom = offset_top + m.y


func _fill(r: Dictionary, s: String) -> void:
	_title.text = String(r["title"])
	_body.text = String(r["text"])
	_reward.text = "Reward: %s" % r.get("rtext", "")
	_penalty.text = "Penalty: %s" % r.get("ptext", "")
	var offer := s == "offer"
	var active := s == "active"
	var done := s == "won" or s == "lost" or s == "declined"
	_from.text = {"offer": "HEAD OFFICE  ·  NEW REQUEST", "active": "HEAD OFFICE  ·  IN PROGRESS", "won": "HEAD OFFICE  ·  APPROVED",
		"lost": "HEAD OFFICE  ·  FAILED", "declined": "HEAD OFFICE  ·  DECLINED"}.get(s, "HEAD OFFICE")
	_icon.texture = UiTheme.icon({"won": "drama_won", "lost": "drama_failed"}.get(s, "drama_request"))
	_body.visible = offer or (active and _expanded)
	_terms.visible = offer or (active and _expanded)
	_buttons.visible = offer
	_accept.disabled = _sent
	_decline.disabled = _sent
	var goal := int(r.get("goal", 1))
	var unit := String(r.get("unit", ""))
	_progress.visible = active and unit != ""
	if _progress.visible:
		var prog := int(r.get("prog", 0))
		_bar.value = clampf(float(prog) / maxf(1.0, goal), 0.0, 1.0) * 100.0
		_bar_text.text = "%s / %s %s" % [HeadOffice._num(prog), HeadOffice._num(goal), unit]
	_result.visible = done
	match s:
		"won":
			_result.text = "%s." % r.get("result", "Head Office is pleased")
		"lost":
			_result.text = "%s." % r.get("result", "Head Office is disappointed")
		"declined":
			_result.text = "Head Office has noted your lack of ambition."


func _answer(yes: bool) -> void:
	if not _client or _sent:
		return
	_sent = true
	_accept.disabled = true
	_decline.disabled = true
	_client.send_command({"c": Simulation.Cmd.ANSWER_REQUEST, "yes": yes})


func _on_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var r: Dictionary = _client.state.requests.get(_client.faction, {}) if _client else {}
		if not r.is_empty() and String(r["s"]) == "active":
			_expanded = not _expanded
		accept_event()


## Dev (--ui-request[=ID[:active|won|lost]]): Head Office offers keeper 0 that request now (single
## player only: it goes through the local host).
static func dev(spec: String) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var session: Node = tree.root.get_node_or_null("Session") if tree else null
	var host: Host = session.get("host") if session else null
	var client := ProfileRows.session_client()
	if not host or not client:
		return
	var parts := spec.split(":")
	var id := parts[0] if parts[0] in Defs.REQUEST_PROPS else "q3_gold"
	var then := parts[1] if parts.size() > 1 else ""
	host.sim.head_office.offer_now(client.faction, id, then)


## The deadline ring: a circle that empties as time runs out, the seconds in the middle.
class _Ring:
	extends Control
	var frac := 1.0
	var text := ""

	func _draw() -> void:
		var c := size / 2.0
		var r := minf(size.x, size.y) / 2.0 - 4.0
		var ink := get_theme_color("font_color", "Title")
		draw_arc(c, r, 0.0, TAU, 48, Color(ink, 0.18), 6.0, true)
		if frac > 0.0:
			draw_arc(c, r, -PI / 2.0, -PI / 2.0 + TAU * frac, 48, ink, 6.0, true)
		var font := get_theme_font("font", "Bold")
		var px := 17 if text.length() <= 2 else 13
		var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, -1, px).x
		draw_string(font, c + Vector2(-w / 2.0, px * 0.36), text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, ink)
