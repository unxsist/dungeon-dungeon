class_name SaveLoadPanel
extends PanelContainer
## The filing cabinet: every save slot as a card with its thumbnail, the branch, time in office,
## gold, staff, the site and the date. Save mode writes into a drawer (the autosave drawer is
## read-only; a full drawer asks before it is overwritten); load mode opens a file, and each
## card can be shredded (deleted, after asking). Used by the pause menu and the main menu.

signal load_slot(slot: String)
signal closed

enum Mode { SAVE, LOAD }

var mode := Mode.LOAD
## Save mode: Callable(slot) -> Error (SaveDirector.save_to); awaited.
var save_fn: Callable
## Load mode in a running match: loading throws away the match, so ask first.
var confirm_load := false

var _title: Label
var _sub: Label
var _list: GridContainer
## slot -> tick (msec) of the first click, for two-click confirmations
var _armed: Dictionary = {}
var _busy := false


func _ready() -> void:
	add_theme_stylebox_override("panel", UiTheme.paper_panel(30))
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	add_child(vb)
	var head := HBoxContainer.new()
	head.alignment = BoxContainer.ALIGNMENT_CENTER
	head.add_theme_constant_override("separation", 14)
	vb.add_child(head)
	var icon := TextureRect.new()
	icon.texture = UiTheme.texture("res://assets/ui/menu/menu_load.png")
	icon.custom_minimum_size = Vector2(64, 64)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	head.add_child(icon)
	_title = Label.new()
	_title.theme_type_variation = "Title"
	_title.add_theme_font_size_override("font_size", 38)
	head.add_child(_title)
	_sub = Label.new()
	_sub.theme_type_variation = "Small"
	_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(_sub)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(1270, 610)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vb.add_child(scroll)
	_list = GridContainer.new()
	_list.columns = 2
	_list.add_theme_constant_override("h_separation", 14)
	_list.add_theme_constant_override("v_separation", 12)
	scroll.add_child(_list)
	var back := Button.new()
	back.text = "Back"
	back.theme_type_variation = "BigButton"
	back.custom_minimum_size = Vector2(240, 64)
	back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	back.pressed.connect(func() -> void: closed.emit())
	vb.add_child(back)


func open(m: Mode) -> void:
	mode = m
	_armed.clear()
	_title.text = "File the branch" if mode == Mode.SAVE else "Filing cabinet"
	_sub.text = "Pick a drawer to save into. Head office keeps a copy anyway." if mode == Mode.SAVE \
		else "Pick a file to reopen. Your staff will pretend they were working the whole time."
	refresh()
	MenuFx.sfx(self, "ui_drawer")


func refresh() -> void:
	for ch in _list.get_children():
		ch.queue_free()
	var any := false
	for slot in SaveSlots.all_slots():
		var meta := SaveSlots.meta(slot)
		if mode == Mode.LOAD and meta.is_empty():
			continue
		any = true
		_list.add_child(_card(slot, meta))
	if not any:
		var l := Label.new()
		l.theme_type_variation = "Bold"
		l.text = "The cabinet is empty. Start a branch and press %s to file it." % Keybinds.label(&"quick_save")
		_list.add_child(l)


func _card(slot: String, meta: Dictionary) -> Control:
	var b := Button.new()
	b.theme_type_variation = "RowButton"
	b.custom_minimum_size = Vector2(620, 138)
	b.focus_mode = Control.FOCUS_NONE
	b.name = "Slot_" + slot
	var bg := PanelContainer.new()
	bg.add_theme_stylebox_override("panel", UiTheme.flat(Color(1, 0.98, 0.93, 0.85), UiTheme.TAN, 2, 12, Vector4(10, 8, 10, 8)))
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(bg)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 14)
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg.add_child(hb)
	var thumb_frame := PanelContainer.new()
	thumb_frame.add_theme_stylebox_override("panel", UiTheme.flat(UiTheme.OXBLOOD, UiTheme.INK, 3, 6, Vector4(3, 3, 3, 3)))
	thumb_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	thumb_frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hb.add_child(thumb_frame)
	var thumb := TextureRect.new()
	thumb.custom_minimum_size = Vector2(192, 108)
	thumb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	thumb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	thumb.texture = SaveSlots.thumbnail(slot) if not meta.is_empty() else null
	if not thumb.texture:
		thumb.texture = UiTheme.texture("res://assets/ui/menu/menu_save.png" if meta.is_empty() else "res://assets/ui/logo_small.png")
		thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	thumb_frame.add_child(thumb)
	var info := VBoxContainer.new()
	info.add_theme_constant_override("separation", 0)
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(info)
	var top := HBoxContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info.add_child(top)
	var drawer := Label.new()
	drawer.theme_type_variation = "Caption"
	drawer.text = SaveSlots.title(slot).to_upper()
	drawer.add_theme_color_override("font_color", UiTheme.DEEP_RED)
	drawer.add_theme_font_size_override("font_size", 14)
	drawer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(drawer)
	if not meta.is_empty():
		var when := Label.new()
		when.theme_type_variation = "Small"
		when.add_theme_font_size_override("font_size", 14)
		when.text = SaveSlots.date_text(int(meta.get("saved", 0)))
		top.add_child(when)
	var name_l := Label.new()
	name_l.theme_type_variation = "Title"
	name_l.add_theme_font_size_override("font_size", 24)
	name_l.text = String(meta.get("title", "Empty drawer")) if not meta.is_empty() else "Empty drawer"
	name_l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_l.custom_minimum_size = Vector2(300, 0)
	info.add_child(name_l)
	var line := Label.new()
	line.theme_type_variation = "Body"
	line.add_theme_font_size_override("font_size", 16)
	if meta.is_empty():
		line.text = "Autosaves land here." if slot == SaveSlots.AUTO else ("%s saves land here." % Keybinds.label(&"quick_save") if slot == SaveSlots.QUICK else "Room for one more branch.")
	else:
		line.text = "%s in office · %s gold · %d staff, %d imps" % [SaveGame.time_text(int(meta.get("tick", 0))),
			UiTheme.num(int(meta.get("gold", 0))), int(meta.get("staff", 0)), int(meta.get("imps", 0))]
	info.add_child(line)
	var bottom := HBoxContainer.new()
	bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info.add_child(bottom)
	var map := Label.new()
	map.theme_type_variation = "Small"
	map.add_theme_font_size_override("font_size", 14)
	map.add_theme_color_override("font_color", UiTheme.MUTED)
	map.text = String(meta.get("map", "")) + (" · audit %d" % int(meta.get("wave", 0)) if int(meta.get("wave", 0)) > 0 else "")
	map.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	map.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bottom.add_child(map)
	var status := Label.new()
	status.name = "Status"
	status.theme_type_variation = "Bold"
	status.add_theme_font_size_override("font_size", 15)
	status.add_theme_color_override("font_color", UiTheme.BAD)
	info.add_child(status)
	if mode == Mode.LOAD:
		var shred := Button.new()
		shred.text = "Shred"
		shred.tooltip_text = "Delete this save"
		shred.focus_mode = Control.FOCUS_NONE
		shred.add_theme_font_size_override("font_size", 15)
		shred.custom_minimum_size = Vector2(76, 32)
		shred.pressed.connect(_shred.bind(slot, status))
		bottom.add_child(shred)
	var writable := mode == Mode.LOAD or slot != SaveSlots.AUTO
	b.disabled = not writable
	if not writable:
		status.text = "Head office fills this drawer by itself."
		status.add_theme_color_override("font_color", UiTheme.MUTED)
	b.pressed.connect(_pick.bind(slot, meta, status))
	return b


func _pick(slot: String, meta: Dictionary, status: Label) -> void:
	if _busy:
		return
	MenuFx.sfx(self, "ui_click")
	if mode == Mode.SAVE:
		if not meta.is_empty() and not _confirmed(slot):
			status.text = "Already filed. Click again to overwrite."
			return
		_busy = true
		var err: Variant = await save_fn.call(slot)
		_busy = false
		if err == OK:
			refresh()
		else:
			status.text = "Couldn't file it."
		return
	var data := SaveSlots.read(slot)
	var why := SaveGame.check(data) if not data.is_empty() else "The file is damaged. Legal is looking into it."
	if why != "":
		status.text = why
		MenuFx.sfx(self, "ui_error")
		return
	if confirm_load and not _confirmed(slot):
		status.text = "Unsaved progress here will be lost. Click again to open."
		return
	load_slot.emit(slot)


func _shred(slot: String, status: Label) -> void:
	if not _confirmed("shred:" + slot):
		status.text = "Click Shred again to delete it for good."
		return
	SaveSlots.delete(slot)
	MenuFx.sfx(self, "ui_click")
	refresh()


## Second click on the same thing within 3 seconds.
func _confirmed(key: String) -> bool:
	var now := Time.get_ticks_msec()
	if _armed.has(key) and now - int(_armed[key]) < 3000:
		_armed.erase(key)
		return true
	_armed[key] = now
	return false


func _unhandled_input(event: InputEvent) -> void:
	if visible and event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_ESCAPE:
		closed.emit()
		get_viewport().set_input_as_handled()
