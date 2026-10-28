class_name ObjectivesPanel
extends PanelContainer
## A collapsible checklist memo: the tutorial's objectives ("Orientation Day") or the skirmish
## advisor's suggestions ("What now?"). Rows are {text, hint, done, icon, at}; rows are only
## rebuilt when their content changes, so nothing jumps around while the player reads.
## Optional action buttons (Skip step, Got it, ...) sit under the rows and fire `action(id)`.
## A row with "at" >= 0 (a tile index) is clickable and fires `jump(at)`.
## The HUD shows these in its console's Goals tab and a digest of them (GoalsDigest, reading
## title / icon / count / items / actions) in the console's file box while nothing is picked.

signal action(id: String)
signal jump(at: int)
signal toggled(expanded: bool)
## The header, rows or actions changed.
signal changed

var title := ""
var icon: Texture2D
var count := ""
## The rows and actions last set (see set_items / set_actions).
var items: Array = []
var actions: Array = []

const WIDTH := 372.0
const ART := "res://assets/ui/tutorial/"

var expanded := true
var _icon: TextureRect
var _title: Label
var _count: Label
var _fold: Button
var _body: VBoxContainer
var _rows: VBoxContainer
var _actions: HBoxContainer
var _sig := ""
var _act_sig := ""
var _flash := 0.0


func _ready() -> void:
	add_theme_stylebox_override("panel", UiTheme.card(14))
	custom_minimum_size = Vector2(WIDTH, 0)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	add_child(vb)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	vb.add_child(head)
	_icon = TextureRect.new()
	_icon.custom_minimum_size = Vector2(34, 34)
	_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_child(_icon)
	_title = Label.new()
	_title.theme_type_variation = "Heading"
	_title.add_theme_font_size_override("font_size", 20)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_title)
	_count = Label.new()
	_count.theme_type_variation = "PillText"
	_count.add_theme_stylebox_override("normal", UiTheme.pill(UiTheme.TEXT_2, Vector4(8, 0, 8, 1)))
	head.add_child(_count)
	_fold = Button.new()
	_fold.theme_type_variation = "RowButton"
	_fold.focus_mode = Control.FOCUS_NONE
	_fold.text = "–"
	_fold.add_theme_font_size_override("font_size", 22)
	_fold.custom_minimum_size = Vector2(30, 30)
	_fold.pressed.connect(func() -> void: set_expanded(not expanded))
	head.add_child(_fold)
	_body = VBoxContainer.new()
	_body.add_theme_constant_override("separation", 8)
	vb.add_child(_body)
	_rows = VBoxContainer.new()
	_rows.add_theme_constant_override("separation", 6)
	_body.add_child(_rows)
	_actions = HBoxContainer.new()
	_actions.add_theme_constant_override("separation", 8)
	_actions.alignment = BoxContainer.ALIGNMENT_END
	_body.add_child(_actions)


## Panel art by name: HellOS check boxes, the Impclip assistant for the advisor, else the
## tutorial's art (res://assets/ui/tutorial/<file>.png).
static func art(file: String) -> Texture2D:
	match file:
		"check_done", "check_empty":
			return UiTheme.check(file == "check_done")
		"advisor":
			if UiTheme.hellos("impclip_think"):
				return UiTheme.hellos("impclip_think")
		"orientation":
			if UiTheme.hellos("app_orientation"):
				return UiTheme.hellos("app_orientation")
	var p := ART + file + ".png"
	return UiTheme.texture(p) if ResourceLoader.exists(p) else null


func set_header(header: String, tex: Texture2D, n := "") -> void:
	if header == title and tex == icon and n == count:
		return
	title = header
	icon = tex
	count = n
	_title.text = header
	_icon.texture = tex
	_icon.visible = tex != null
	_count.text = n
	changed.emit()


func set_expanded(on: bool) -> void:
	expanded = on
	_body.visible = on
	_fold.text = "–" if on else "+"
	reset_size()
	toggled.emit(on)


## Rows: [{text, hint (optional), done (bool), icon (Texture2D, optional), at (tile index, optional),
## title (bool: a heading row)}].
func set_items(rows: Array) -> void:
	var sig := JSON.stringify(rows.map(func(r: Dictionary) -> Array:
		return [r.get("text", ""), r.get("hint", ""), r.get("done", false), r.get("at", -1)]))
	if sig == _sig:
		return
	var grew := rows.size() > _rows.get_child_count() or _sig == ""
	_sig = sig
	items = rows
	for c in _rows.get_children():
		_rows.remove_child(c)
		c.queue_free()
	for r: Dictionary in rows:
		_rows.add_child(_row(r))
	if grew:
		_flash = 1.0
	reset_size()
	changed.emit()


## Buttons under the rows: [[id, text], ...].
func set_actions(list: Array) -> void:
	var sig := str(list)
	if sig == _act_sig:
		return
	_act_sig = sig
	actions = list
	for c in _actions.get_children():
		_actions.remove_child(c)
		c.queue_free()
	for a: Array in list:
		var b := Button.new()
		b.text = a[1]
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_size_override("font_size", 16)
		b.custom_minimum_size = Vector2(0, 34)
		var id: String = a[0]
		b.pressed.connect(func() -> void: action.emit(id))
		_actions.add_child(b)
	_actions.visible = not list.is_empty()
	reset_size()
	changed.emit()


func _row(r: Dictionary) -> Control:
	var done := bool(r.get("done", false))
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 8)
	var check := TextureRect.new()
	var tex: Texture2D = r.get("icon", null)
	if tex == null:
		tex = art("check_done" if done else "check_empty")
	check.texture = tex
	check.custom_minimum_size = Vector2(22, 22)
	check.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	check.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	check.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	check.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(check)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", -2)
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(vb)
	var t := Label.new()
	t.theme_type_variation = "Heading" if r.get("title", false) else "Bold"
	t.add_theme_font_size_override("font_size", 18 if r.get("title", false) else 17)
	if r.get("title", false):
		t.add_theme_color_override("font_color", UiTheme.DEEP_RED)
	t.text = String(r.get("text", ""))
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	t.custom_minimum_size = Vector2(WIDTH - 80, 0)
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if done:
		t.add_theme_color_override("font_color", UiTheme.MUTED)
	vb.add_child(t)
	var hint := String(r.get("hint", ""))
	if hint != "" and not done:
		var h := Label.new()
		h.theme_type_variation = "Small"
		h.add_theme_font_size_override("font_size", 14)
		h.text = hint
		h.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		h.custom_minimum_size = Vector2(WIDTH - 80, 0)
		h.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.add_child(h)
	var at := int(r.get("at", -1))
	if at >= 0:
		hb.mouse_filter = Control.MOUSE_FILTER_STOP
		hb.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		hb.gui_input.connect(func(e: InputEvent) -> void:
			if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
				jump.emit(at))
	return hb


func _process(delta: float) -> void:
	# A short glow when new objectives arrive.
	if _flash > 0.0:
		_flash = maxf(0.0, _flash - delta * 1.5)
		self_modulate = Color.WHITE.lerp(Color(1.35, 1.1, 1.0), _flash)
