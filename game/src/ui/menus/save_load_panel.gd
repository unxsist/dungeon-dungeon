class_name SaveLoadPanel
extends PanelContainer
## The filing cabinet, as HellOS's file browser ("My Documents › Branch 666 › Saves"): a list
## view, every save slot a row with its thumbnail, file name, the branch, time in office, gold,
## staff, the site and the date. Save mode writes into a drawer (the autosave drawer is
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


## Column widths of the list view: file, branch, in office, gold, staff, modified.
const COLS := [380, 190, 110, 110, 130, 170]


func _ready() -> void:
	add_theme_stylebox_override("panel", UiTheme.raised(26, 20))
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	add_child(vb)
	# The path bar.
	var path := HBoxContainer.new()
	path.add_theme_constant_override("separation", 10)
	vb.add_child(path)
	var icon := TextureRect.new()
	icon.texture = UiTheme.hellos("folder") if UiTheme.hellos("folder") else UiTheme.hellos("app_load")
	icon.custom_minimum_size = Vector2(26, 26)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	path.add_child(icon)
	for i in 3:
		var crumb := Label.new()
		crumb.theme_type_variation = "Small" if i < 2 else "Bold"
		crumb.text = ["My Documents", "Branch 666", "Saves"][i]
		crumb.add_theme_font_size_override("font_size", 15)
		path.add_child(crumb)
		if i < 2:
			var sep := Label.new()
			sep.theme_type_variation = "TextMuted"
			sep.text = "›"
			path.add_child(sep)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	path.add_child(spacer)
	var search := Label.new()
	search.theme_type_variation = "TextMuted"
	search.text = "Search souls…"
	search.add_theme_font_size_override("font_size", 14)
	search.add_theme_stylebox_override("normal", UiTheme.flat(UiTheme.SURFACE, UiTheme.LINE, 1, 8, Vector4(12, 4, 60, 5)))
	path.add_child(search)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 14)
	vb.add_child(head)
	_title = Label.new()
	_title.theme_type_variation = "Title"
	_title.add_theme_font_size_override("font_size", 34)
	head.add_child(_title)
	_sub = Label.new()
	_sub.theme_type_variation = "TextMuted"
	_sub.add_theme_font_size_override("font_size", 15)
	_sub.size_flags_vertical = Control.SIZE_SHRINK_END
	head.add_child(_sub)
	# Column titles.
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 0)
	vb.add_child(cols)
	for i in COLS.size():
		var c := Label.new()
		c.theme_type_variation = "Caption"
		c.text = ["NAME", "BRANCH", "IN OFFICE", "GOLD", "STAFF", "MODIFIED"][i]
		c.custom_minimum_size = Vector2(COLS[i], 0)
		cols.add_child(c)
	var rule := ColorRect.new()
	rule.color = UiTheme.LINE
	rule.custom_minimum_size = Vector2(0, 1)
	vb.add_child(rule)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(1220, 560)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vb.add_child(scroll)
	_list = GridContainer.new()
	_list.columns = 1
	_list.add_theme_constant_override("v_separation", 4)
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_list)
	var foot := HBoxContainer.new()
	foot.alignment = BoxContainer.ALIGNMENT_END
	vb.add_child(foot)
	var back := Button.new()
	back.text = "Close"
	back.theme_type_variation = "GhostButton"
	back.custom_minimum_size = Vector2(160, 48)
	back.pressed.connect(func() -> void: closed.emit())
	foot.add_child(back)


func open(m: Mode) -> void:
	mode = m
	_armed.clear()
	_title.text = "Save as…" if mode == Mode.SAVE else "Open file"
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
		l.theme_type_variation = "TextMuted"
		l.text = "This folder is empty. Start a branch and press %s to file it." % Keybinds.label(&"quick_save")
		_list.add_child(l)


## One row of the list view: thumbnail and file name, then the columns, then Shred (load mode).
func _card(slot: String, meta: Dictionary) -> Control:
	var b := Button.new()
	b.theme_type_variation = "RowButton"
	b.custom_minimum_size = Vector2(1200, 82)
	b.focus_mode = Control.FOCUS_NONE
	b.name = "Slot_" + slot
	var hb := HBoxContainer.new()
	hb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hb.add_theme_constant_override("separation", 0)
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(hb)
	var empty := meta.is_empty()
	var name_clip := Control.new()
	name_clip.custom_minimum_size = Vector2(COLS[0], 0)
	name_clip.clip_contents = true
	name_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(name_clip)
	# Name: thumbnail, file name, kind (or the status of a click).
	var name_box := HBoxContainer.new()
	name_box.add_theme_constant_override("separation", 12)
	name_box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	name_box.offset_right = -16
	name_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_clip.add_child(name_box)
	var thumb_frame := PanelContainer.new()
	thumb_frame.add_theme_stylebox_override("panel", UiTheme.flat(UiTheme.SURFACE_3, UiTheme.LINE_2, 1, 8, Vector4(2, 2, 2, 2)))
	thumb_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	thumb_frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	name_box.add_child(thumb_frame)
	var thumb := TextureRect.new()
	thumb.custom_minimum_size = Vector2(112, 63)
	thumb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	thumb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	thumb.texture = SaveSlots.thumbnail(slot) if not empty else null
	if not thumb.texture:
		thumb.texture = UiTheme.hellos("app_save" if empty else "hellos_mark")
		thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		thumb.modulate.a = 0.45 if empty else 1.0
	thumb_frame.add_child(thumb)
	var info := VBoxContainer.new()
	info.add_theme_constant_override("separation", 0)
	info.alignment = BoxContainer.ALIGNMENT_CENTER
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_box.add_child(info)
	var file := Label.new()
	file.theme_type_variation = "Bold"
	file.add_theme_font_size_override("font_size", 16)
	file.text = SaveSlots.title(slot).replace(" ", "_") + ".hell"
	file.add_theme_color_override("font_color", UiTheme.TEXT_3 if empty else UiTheme.TEXT)
	info.add_child(file)
	var kind := Label.new()
	kind.theme_type_variation = "TextMuted"
	kind.add_theme_font_size_override("font_size", 13)
	if empty:
		kind.text = "Autosaves land here." if slot == SaveSlots.AUTO else ("%s saves land here." % Keybinds.label(&"quick_save") if slot == SaveSlots.QUICK else "Empty drawer. Room for one more branch.")
	else:
		kind.text = String(meta.get("map", "")) + (" · audit %d" % int(meta.get("wave", 0)) if int(meta.get("wave", 0)) > 0 else "")
	kind.clip_text = true
	kind.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	info.add_child(kind)
	var status := Label.new()
	status.name = "Status"
	status.theme_type_variation = "TextBad"
	status.add_theme_font_size_override("font_size", 13)
	info.add_child(status)
	# The columns.
	var vals := ["", "", "", "", ""]
	if not empty:
		vals = [String(meta.get("title", "")), SaveGame.time_text(int(meta.get("tick", 0))), UiTheme.num(int(meta.get("gold", 0))),
			"%d + %d imps" % [int(meta.get("staff", 0)), int(meta.get("imps", 0))], SaveSlots.date_text(int(meta.get("saved", 0)))]
	for i in vals.size():
		var l := Label.new()
		l.theme_type_variation = "Body" if i == 0 else "Small"
		l.add_theme_font_size_override("font_size", 15)
		if i > 0:
			l.add_theme_font_override("font", UiTheme.font("tnum"))
		l.text = String(vals[i]) if String(vals[i]) != "" else "—"
		l.custom_minimum_size = Vector2(COLS[i + 1], 0)
		l.clip_text = true
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		hb.add_child(l)
	if mode == Mode.LOAD:
		var shred := Button.new()
		shred.text = "Shred"
		shred.theme_type_variation = "DangerButton"
		shred.tooltip_text = "Delete this save"
		shred.focus_mode = Control.FOCUS_NONE
		shred.add_theme_font_size_override("font_size", 14)
		shred.custom_minimum_size = Vector2(76, 32)
		shred.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		shred.pressed.connect(_shred.bind(slot, status))
		hb.add_child(shred)
	var writable := mode == Mode.LOAD or slot != SaveSlots.AUTO
	b.disabled = not writable
	if not writable:
		status.text = "Read-only: Head Office fills this drawer by itself."
		status.add_theme_color_override("font_color", UiTheme.TEXT_3)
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
