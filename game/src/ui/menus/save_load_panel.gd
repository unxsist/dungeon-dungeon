class_name SaveLoadPanel
extends PanelContainer
## The filing cabinet: an open drawer of manila folders, one per save slot (the autosave, the
## quick save and drawers 1-8), each with a snapshot of the dungeon clipped to it, the branch,
## time in office, gold, staff and the date. Save mode files into a folder (the autosave folder is
## read-only; a full one asks before it is overwritten); load mode opens one, and each can be
## shredded (deleted, after asking). Used by the pause menu and the main menu.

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

## A folder's size, and how many sit side by side in the drawer.
const FOLDER := Vector2(250, 300)
const COLUMNS := 5


func _ready() -> void:
	add_theme_stylebox_override("panel", UiTheme.paint("menu_drawer", Vector4(46, 40, 46, 38)))
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 16)
	add_child(vb)
	# The drawer's label holder (the title on a card), and what to do.
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 22)
	vb.add_child(head)
	var label := PanelContainer.new()
	label.add_theme_stylebox_override("panel", UiTheme.paint("menu_label", Vector4(44, 8, 44, 12)))
	UiTheme.paper(label)
	label.custom_minimum_size = Vector2(380, 0)
	head.add_child(label)
	_title = Label.new()
	_title.theme_type_variation = "Title"
	_title.add_theme_font_size_override("font_size", 40)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_child(_title)
	_sub = Label.new()
	_sub.theme_type_variation = "Body"
	_sub.add_theme_font_size_override("font_size", 20)
	_sub.add_theme_color_override("font_color", UiTheme.TEXT_2)
	_sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_sub.custom_minimum_size = Vector2(760, 0)
	_sub.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sub.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(_sub)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(COLUMNS * FOLDER.x + (COLUMNS - 1) * 16 + 14, FOLDER.y * 2 + 18)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vb.add_child(scroll)
	_list = GridContainer.new()
	_list.columns = COLUMNS
	_list.add_theme_constant_override("h_separation", 16)
	_list.add_theme_constant_override("v_separation", 18)
	scroll.add_child(_list)
	var foot := HBoxContainer.new()
	foot.alignment = BoxContainer.ALIGNMENT_END
	vb.add_child(foot)
	var back := MenuPlates.small("Close", "mi_back", 62.0, 24)
	back.custom_minimum_size = Vector2(200, 62)
	back.pressed.connect(func() -> void: closed.emit())
	foot.add_child(back)


func open(m: Mode) -> void:
	mode = m
	_armed.clear()
	_title.text = "File it" if mode == Mode.SAVE else "Open a file"
	_sub.text = "Pick a folder to file this branch in. Head Office keeps a copy anyway." if mode == Mode.SAVE \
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
		l.theme_type_variation = "Heading"
		l.add_theme_font_size_override("font_size", 24)
		l.add_theme_color_override("font_color", UiTheme.TEXT_2)
		l.text = "This drawer is empty. Start a branch and press %s to file it." % Keybinds.label(&"quick_save")
		_list.add_child(l)


## One folder: its tab names the slot; the snapshot clipped on, the branch, time in office, gold and
## staff, the date; a status line for two-click confirmations; Shred in load mode.
func _card(slot: String, meta: Dictionary) -> Control:
	var b := Button.new()
	b.name = "Slot_" + slot
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = FOLDER
	var pad := Vector4(18, 16, 18, 14)
	b.add_theme_stylebox_override("normal", UiTheme.paint("menu_folder", pad))
	b.add_theme_stylebox_override("hover", UiTheme.paint("menu_folder_on", pad))
	b.add_theme_stylebox_override("pressed", UiTheme.paint("menu_folder_pressed", pad))
	b.add_theme_stylebox_override("hover_pressed", UiTheme.paint("menu_folder_pressed", pad))
	b.add_theme_stylebox_override("disabled", UiTheme.paint("menu_folder", pad, Color(0.86, 0.8, 0.74)))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	UiTheme.paper(b)
	var empty := meta.is_empty()
	var vb := VBoxContainer.new()
	vb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vb.offset_left = 13
	vb.offset_top = 8
	vb.offset_right = -16
	vb.offset_bottom = -12
	vb.add_theme_constant_override("separation", 4)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(vb)
	# The tab: the slot's name.
	var tab := Label.new()
	tab.theme_type_variation = "Heading"
	tab.text = SaveSlots.title(slot)
	tab.add_theme_font_size_override("font_size", 17)
	tab.custom_minimum_size = Vector2(0, 28)
	vb.add_child(tab)
	# The snapshot, in a white border, with a paper clip.
	var photo := PanelContainer.new()
	photo.add_theme_stylebox_override("panel", UiTheme.paint("card", Vector4(6, 6, 6, 6)))
	photo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	photo.rotation = deg_to_rad(-1.5 if hash(slot) % 2 == 0 else 1.5)
	vb.add_child(photo)
	var thumb := TextureRect.new()
	thumb.custom_minimum_size = Vector2(FOLDER.x - 48, 116)
	thumb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	thumb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	thumb.texture = SaveSlots.thumbnail(slot) if not empty else null
	if not thumb.texture:
		thumb.texture = UiTheme.paint_tex("mi_memo" if empty else "menu_logo_small")
		thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		thumb.modulate.a = 0.35 if empty else 1.0
	photo.add_child(thumb)
	if not empty:
		var clip := TextureRect.new()
		clip.texture = UiTheme.paint_tex("paperclip")
		clip.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		clip.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		clip.size = Vector2(24, 46)
		clip.position = Vector2(FOLDER.x - 62, 26)
		clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(clip)
	var lines: Array = []
	if empty:
		lines = [["Autosaves land here." if slot == SaveSlots.AUTO else ("%s saves land here." % Keybinds.label(&"quick_save") if slot == SaveSlots.QUICK else "Empty. Room for one more branch."), "Body"]]
	else:
		lines = [[String(meta.get("title", "")), "Bold"],
			["%s in office  ·  %s gold" % [SaveGame.time_text(int(meta.get("tick", 0))), UiTheme.num(int(meta.get("gold", 0)))], "Small"],
			["%d staff + %d imps  ·  %s" % [int(meta.get("staff", 0)), int(meta.get("imps", 0)), SaveSlots.date_text(int(meta.get("saved", 0)))], "Small"]]
	for ln: Array in lines:
		var l := Label.new()
		l.theme_type_variation = ln[1]
		l.text = ln[0]
		l.add_theme_font_size_override("font_size", 17 if ln[1] == "Bold" else 14)
		l.add_theme_color_override("font_color", UiTheme.INK if ln[1] == "Bold" else UiTheme.INK_2)
		l.clip_text = ln[1] != "Body"
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if ln[1] == "Body" else TextServer.AUTOWRAP_OFF
		if ln[1] != "Body":
			l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS  # (a wrapped label that may trim has no height)
		l.custom_minimum_size = Vector2(FOLDER.x - 40, 0)
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.add_child(l)
	if not empty and int(meta.get("wave", 0)) > 0:
		vb.get_child(vb.get_child_count() - 2).text += "  ·  audit %d" % int(meta.get("wave", 0))
	var fill := Control.new()
	fill.size_flags_vertical = Control.SIZE_EXPAND_FILL
	fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(fill)
	var status := Label.new()
	status.name = "Status"
	status.theme_type_variation = "TextBad"
	status.add_theme_font_size_override("font_size", 14)
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.custom_minimum_size = Vector2(FOLDER.x - 40, 0)
	status.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(status)
	if mode == Mode.LOAD:
		var shred := Button.new()
		shred.name = "Shred"
		shred.text = "Shred"
		shred.theme_type_variation = "DangerButton"
		shred.icon = UiTheme.paint_tex("mi_shred")
		shred.expand_icon = true
		shred.add_theme_constant_override("icon_max_width", 20)
		shred.tooltip_text = "Delete this save"
		shred.focus_mode = Control.FOCUS_NONE
		shred.add_theme_font_size_override("font_size", 15)
		shred.custom_minimum_size = Vector2(0, 36)
		shred.size_flags_horizontal = Control.SIZE_SHRINK_END
		shred.mouse_filter = Control.MOUSE_FILTER_STOP
		shred.pressed.connect(_shred.bind(slot, status))
		vb.add_child(shred)
	var writable := mode == Mode.LOAD or slot != SaveSlots.AUTO
	b.disabled = not writable
	if not writable:
		status.text = "Read-only: Head Office files this one."
		status.add_theme_color_override("font_color", UiTheme.INK_3)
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
