class_name SaveDirector
extends Node
## Save and load during a single player match: quick save / quick load (F5 / F9, rebindable),
## the autosave every GameSettings.autosave_minutes of play, and saves into a drawer of the
## filing cabinet from the pause menu. Each save gets a thumbnail of the dungeon (the HUD hidden
## for one frame) and a "FILED" stamp. Loading asks main.gd to restart into the save
## (load_requested), so a loaded match always starts from a clean scene.

signal load_requested(slot: String)
signal saved(slot: String)

var hud: Hud
## The CanvasLayer to hide for the thumbnail, and the viewport to grab it from.
var ui_layer: CanvasLayer
var viewport: Viewport
## The boot dictionary that started the match (kept in the save, for Play again and campaigns).
var boot: Dictionary = {}
## Why this match can't be saved at all ("": it can), e.g. the tutorial.
var blocked := ""

var _busy := false
var _next_auto := -1
var _stamp: TextureRect
## Tick of the last save (or of the start / the load).
var _saved_tick := -1
## A thumbnail grabbed ahead (the pause menu opening), valid while the tick stays the same.
var _thumb: Image
var _thumb_tick := -1


func setup(h: Hud, layer: CanvasLayer, vp: Viewport, boot_dict: Dictionary, block := "") -> void:
	hud = h
	ui_layer = layer
	viewport = vp
	boot = boot_dict
	blocked = block
	process_mode = Node.PROCESS_MODE_ALWAYS
	_stamp = TextureRect.new()
	_stamp.texture = UiTheme.texture("res://assets/ui/menu/stamp_filed.png")
	_stamp.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_stamp.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_stamp.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_stamp.offset_left = -330
	_stamp.offset_right = -110
	_stamp.offset_top = 330
	_stamp.offset_bottom = 520
	_stamp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stamp.visible = false
	_stamp.z_index = 20
	hud.add_child(_stamp)


## "" when the running match can be saved now, else why not (for the player).
func why_not() -> String:
	if blocked != "":
		return blocked
	if not Session.host or not Session.client or not Session.client.is_ready():
		return "Head office is still setting up your branch."
	if Session.enet:
		return "LAN matches can't be saved yet. Head office is working on it (they say)."
	var me := Session.client.my_faction()
	if Session.client.state.ended_at >= 0 or (me and not me.alive):
		return "This branch's file is closed: the match is over."
	return ""


func can_save() -> bool:
	return why_not() == ""


## Save into a slot. Returns OK, or an error (and tells the player why).
func save_to(slot: String, quiet := false) -> Error:
	var why := why_not()
	if why != "":
		hud.show_notice(why)
		MenuFx.sfx(hud, "ui_error")
		return ERR_UNAVAILABLE
	if _busy:
		return ERR_BUSY
	_busy = true
	var thumb := _thumb if _thumb and _thumb_tick == Session.client.state.tick else await _thumbnail()
	var data := Session.capture_save(boot)
	if slot == SaveSlots.AUTO:
		data["meta"]["auto"] = true
	var err := SaveSlots.write(slot, data, thumb)
	_busy = false
	_schedule_auto()
	if err == OK:
		_saved_tick = Session.client.state.tick
	if err != OK:
		hud.show_notice("The filing cabinet is jammed (error %d). Nothing was saved." % err)
		MenuFx.sfx(hud, "ui_error")
		return err
	saved.emit(slot)
	if not quiet:
		_show_stamp()
		hud.show_notice("Filed under \"%s\": %s, %s in office." % [SaveSlots.title(slot), data["meta"]["title"],
			SaveGame.time_text(int(data["meta"]["tick"]))])
		if slot != SaveSlots.AUTO and hud.get_parent():
			var n := get_tree().root.find_children("*", "Narrator", true, false)
			if not n.is_empty():
				(n[0] as Narrator).say("game_saved")
	print("SaveDirector: saved slot %s at tick %d" % [slot, Session.client.state.tick])
	return OK


## Seconds of play since the match was last saved (or started, or loaded).
func unsaved_seconds() -> float:
	if not Session.client or not Session.client.is_ready():
		return 0.0
	if _saved_tick < 0:
		_saved_tick = Session.client.state.tick
	return float(Session.client.state.tick - _saved_tick) / Defs.TICK_RATE


## Grab the thumbnail now (before a menu covers the dungeon) for a save made at this tick.
func prepare_thumbnail() -> void:
	if not Session.client or not Session.client.is_ready() or DisplayServer.get_name() == "headless":
		return
	_thumb = await _thumbnail()
	_thumb_tick = Session.client.state.tick


func quick_save() -> void:
	save_to(SaveSlots.QUICK)


func quick_load() -> void:
	if Session.enet:
		hud.show_notice("Loading would close the branch for everyone. Not during a LAN match.")
		MenuFx.sfx(hud, "ui_error")
		return
	if SaveSlots.meta(SaveSlots.QUICK).is_empty():
		hud.show_notice("No quick save yet. Press %s to make one." % Keybinds.label(&"quick_save"))
		MenuFx.sfx(hud, "ui_error")
		return
	load_requested.emit(SaveSlots.QUICK)


## The dungeon without the HUD, grabbed after one frame with the UI hidden.
func _thumbnail() -> Image:
	if not viewport or DisplayServer.get_name() == "headless":
		return null
	var was := ui_layer.visible if ui_layer else false
	if ui_layer:
		ui_layer.visible = false
	await RenderingServer.frame_post_draw
	var img := viewport.get_texture().get_image()
	if ui_layer:
		ui_layer.visible = was
	if not img or img.is_empty():
		return null
	var w := img.get_width()
	var h := img.get_height()
	# Centre crop to 16:9, then the thumbnail size.
	var want_h := int(w * 9.0 / 16.0)
	if want_h < h:
		img = img.get_region(Rect2i(0, (h - want_h) / 2, w, want_h))
	img.resize(SaveSlots.THUMB_SIZE.x, SaveSlots.THUMB_SIZE.y, Image.INTERPOLATE_LANCZOS)
	return img


func _show_stamp() -> void:
	MenuFx.sfx(hud, "ui_stamp")
	_stamp.visible = true
	_stamp.pivot_offset = (_stamp.size if _stamp.size != Vector2.ZERO else Vector2(220, 190)) * 0.5
	_stamp.scale = Vector2(1.8, 1.8)
	_stamp.modulate.a = 0.0
	_stamp.rotation = deg_to_rad(-14)
	var tw := _stamp.create_tween()
	tw.set_parallel(true)
	tw.tween_property(_stamp, "scale", Vector2.ONE, 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_property(_stamp, "modulate:a", 1.0, 0.08)
	tw.tween_property(_stamp, "rotation", deg_to_rad(-8), 0.12)
	tw.chain().tween_interval(1.1)
	tw.chain().tween_property(_stamp, "modulate:a", 0.0, 0.5)
	tw.chain().tween_callback(func() -> void: _stamp.visible = false)


func _schedule_auto() -> void:
	var mins := GameSettings.autosave_minutes
	if mins <= 0 or not Session.client or not Session.client.is_ready():
		_next_auto = -1
		return
	_next_auto = Session.client.state.tick + mins * 60 * Defs.TICK_RATE


func _process(_delta: float) -> void:
	if not Session.client or not Session.client.is_ready() or get_tree().paused:
		return
	if _saved_tick < 0:
		_saved_tick = Session.client.state.tick
	if _next_auto < 0:
		if GameSettings.autosave_minutes > 0:
			_schedule_auto()
		return
	if GameSettings.autosave_minutes <= 0:
		_next_auto = -1
		return
	if Session.client.state.tick >= _next_auto and not _busy:
		if can_save():
			save_to(SaveSlots.AUTO, true)
			hud.show_notice("Autosaved. Head office keeps a copy of everything.")
		else:
			_schedule_auto()


func _unhandled_input(event: InputEvent) -> void:
	if Keybinds.pressed(event, &"quick_save"):
		quick_save()
		get_viewport().set_input_as_handled()
	elif Keybinds.pressed(event, &"quick_load"):
		quick_load()
		get_viewport().set_input_as_handled()
