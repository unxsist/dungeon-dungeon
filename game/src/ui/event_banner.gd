class_name EventBanner
extends Control
## Big ribbon banner for the moments that matter (hero waves, raids, a branch closing): it
## pops in under the resource bar with a sticker icon and a memo-slip subtitle, stays a few
## seconds and folds away. Banners that arrive meanwhile wait their turn (at most a few).
## A banner about a place (at) can be clicked to go there.

signal jump(tile: Vector2i)

const MAX_QUEUE := 3

var _queue: Array = []
var _busy := false
var _stack: VBoxContainer
var _ribbon: PanelContainer
var _icon: TextureRect
var _title: Label
var _slip: PanelContainer
var _sub: Label
var _at := Vector2i(-1, -1)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stack = VBoxContainer.new()
	_stack.add_theme_constant_override("separation", -10)
	_stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stack.visible = false
	_stack.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT and _at.x >= 0:
			jump.emit(_at)
			_stack.accept_event())
	add_child(_stack)
	_ribbon = PanelContainer.new()
	_ribbon.theme_type_variation = "Ribbon"
	_ribbon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_ribbon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ribbon.z_index = 1
	_stack.add_child(_ribbon)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 14)
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ribbon.add_child(hb)
	_icon = TextureRect.new()
	_icon.custom_minimum_size = Vector2(72, 72)
	_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_icon.pivot_offset = Vector2(36, 36)
	_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(_icon)
	_title = Label.new()
	_title.theme_type_variation = "TitleLight"
	_title.add_theme_font_size_override("font_size", 48)
	_title.add_theme_constant_override("outline_size", 10)
	_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(_title)
	_slip = PanelContainer.new()
	var sb := UiTheme.flat(UiTheme.PAPER, UiTheme.INK, 3, 8, Vector4(22, 12, 22, 8))
	sb.shadow_color = Color(0, 0, 0, 0.3)
	sb.shadow_size = 4
	sb.shadow_offset = Vector2(2, 4)
	_slip.add_theme_stylebox_override("panel", sb)
	_slip.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_slip.rotation = -0.012
	_slip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stack.add_child(_slip)
	_sub = Label.new()
	_sub.theme_type_variation = "Bold"
	_sub.add_theme_font_size_override("font_size", 21)
	_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_slip.add_child(_sub)


## Queue a banner. tint colours the title (cream by default); at: the tile it is about.
func show_banner(title: String, sub: String, icon_name: String, tint := UiTheme.CREAM, secs := 3.5, at := Vector2i(-1, -1)) -> void:
	if _queue.size() >= MAX_QUEUE:
		return
	_queue.append([title, sub, icon_name, tint, secs, at])
	if not _busy:
		_next()


func _next() -> void:
	if _queue.is_empty():
		_busy = false
		_stack.visible = false
		return
	_busy = true
	var b: Array = _queue.pop_front()
	_at = b[5]
	_stack.mouse_filter = Control.MOUSE_FILTER_STOP if _at.x >= 0 else Control.MOUSE_FILTER_IGNORE
	_stack.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_title.text = b[0]
	_title.add_theme_color_override("font_color", b[3])
	_sub.text = b[1] + ("   (click to go there)" if _at.x >= 0 else "")
	_slip.visible = b[1] != ""
	_icon.texture = UiTheme.icon(b[2])
	_stack.visible = true
	_stack.reset_size()
	var sz := _stack.get_combined_minimum_size()
	_stack.size = sz
	_stack.position = Vector2(-sz.x / 2.0, 0)
	_stack.pivot_offset = Vector2(sz.x / 2.0, 30)
	_stack.scale = Vector2(0.55, 0.55)
	_stack.modulate.a = 0.0
	_stack.rotation = -0.05
	_icon.rotation = 0.0
	var tw := create_tween()
	tw.tween_property(_stack, "scale", Vector2.ONE, 0.38).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(_stack, "modulate:a", 1.0, 0.18)
	tw.parallel().tween_property(_stack, "rotation", 0.0, 0.45).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(_icon, "rotation", 0.18, 0.12)
	tw.tween_property(_icon, "rotation", -0.1, 0.16)
	tw.tween_property(_icon, "rotation", 0.0, 0.2)
	tw.tween_interval(float(b[4]))
	tw.tween_property(_stack, "scale:y", 0.0, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tw.parallel().tween_property(_stack, "modulate:a", 0.0, 0.25)
	tw.tween_callback(_next)



# --- Explore: corporate event announcements, the pinned event memo, discoveries -------------

const CORP_TINT := Color("ffe08a")
const FOUND_TINT := Color("c8f5d2")
## Discovery banners: Explore.FOUND key -> [title, subtitle, icon].
const FOUND_BANNERS := {
	"gem": ["GEM SEAM FOUND", "It never runs out. Mark it for digging", "poi_gem"],
	"vent": ["SOUL VENT FOUND", "Claim it for a soul a second, forever", "poi_vent"],
	"crate": ["LOST PROPERTY", "Claim the floor next to it to open it", "poi_crate"],
	"ruin": ["ABANDONED OFFICE", "Reach it with your territory: free room, free staff", "poi_ruin"],
	"ruin_hostile": ["ABANDONED OFFICE", "Its ex-employees want their severance", "poi_ruin"],
	"outpost": ["HEAVENLY FIELD OFFICE", "Sleeping auditors guard Heaven's petty cash", "poi_outpost"],
}

var _corp_client: Client
## The pinned memo: the running corporate event and how long it has left.
var _memo: PanelContainer
var _memo_icon: TextureRect
var _memo_title: Label
var _memo_sub: Label


## Follow the client for corporate events (CorpEvents) and discoveries (Explore).
func watch(c: Client) -> void:
	_corp_client = c
	if not c.events_applied.is_connected(_on_explore_events):
		c.events_applied.connect(_on_explore_events)
	if not _memo:
		_build_memo()


func _build_memo() -> void:
	_memo = PanelContainer.new()
	var sb := UiTheme.flat(UiTheme.PAPER, UiTheme.INK, 3, 10, Vector4(14, 6, 18, 6))
	sb.shadow_color = Color(0, 0, 0, 0.3)
	sb.shadow_size = 4
	sb.shadow_offset = Vector2(2, 3)
	_memo.add_theme_stylebox_override("panel", sb)
	_memo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_memo.rotation = 0.01
	_memo.visible = false
	add_child(_memo)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 10)
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_memo.add_child(hb)
	_memo_icon = TextureRect.new()
	_memo_icon.custom_minimum_size = Vector2(44, 44)
	_memo_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_memo_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_memo_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(_memo_icon)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", -4)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(vb)
	_memo_title = Label.new()
	_memo_title.theme_type_variation = "Title"
	_memo_title.add_theme_font_size_override("font_size", 22)
	_memo_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(_memo_title)
	_memo_sub = Label.new()
	_memo_sub.theme_type_variation = "Small"
	_memo_sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(_memo_sub)


func _on_explore_events(events: Array) -> void:
	var st := _corp_client.state
	for ev: Dictionary in events:
		if ev["t"] == GameState.Ev.CORP and String(ev["e"]) != "":
			var e := String(ev["e"])
			var secs := maxi(0, ceili((int(ev["s"]) - st.tick) / float(Defs.TICK_RATE)))
			var when := "Starts in %d seconds: " % secs if secs > 0 else ""
			show_banner("MEMO: %s" % CorpEvents.title(e).to_upper(), when + CorpEvents.subtitle(e), CorpEvents.icon(e), CORP_TINT, 4.0)
		elif ev["t"] == GameState.Ev.FX and String(ev["fx"]) == "poi_found" and int(ev.get("f", -1)) == _corp_client.faction:
			var b: Array = FOUND_BANNERS.get(String(ev.get("poi", "")), [])
			if not b.is_empty():
				show_banner(b[0], b[1], b[2], FOUND_TINT, 2.5, ev.get("p", Vector2i(-1, -1)))


func _process(_delta: float) -> void:
	if not _memo or not _corp_client or not _corp_client.is_ready():
		return
	var st := _corp_client.state
	var on := st.corp_event != ""
	# Keep out of the way of the hand's mode banner and of big banners.
	var hud := get_parent()
	var mode_banner: Control = hud.get("_banner") if hud else null
	if mode_banner and mode_banner.visible:
		on = false
	if _busy:
		on = false
	_memo.visible = on
	if not on:
		return
	var e := st.corp_event
	var running := st.tick >= st.corp_start
	var secs := maxi(0, ceili(((st.corp_until if running else st.corp_start) - st.tick) / float(Defs.TICK_RATE)))
	_memo_icon.texture = UiTheme.icon(CorpEvents.icon(e))
	_memo_title.text = "%s  %d:%02d" % [CorpEvents.title(e).to_upper(), secs / 60, secs % 60]
	_memo_sub.text = CorpEvents.subtitle(e) if running else "Starts soon: " + CorpEvents.subtitle(e)
	var sz := _memo.get_combined_minimum_size()
	_memo.size = sz
	_memo.position = Vector2(-sz.x / 2.0, -92)
