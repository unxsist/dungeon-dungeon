class_name MissionIntro
extends Control
## Introduces what a campaign mission brings (Campaign.new_items) in the HUD: every new room,
## spell, trap and hire gets a "NEW" badge on its button until it is first used, and the first
## time the mission is played a pointer walks the player through them, one button at a time
## (on the console tab first when the button is on a tab that isn't open). Head Office's spoken
## introductions come from the level's triggers (cmp_new_* lines); this is the visual half.
##
## Buttons come from Hud.command_button(kind, id) (kind "room" | "spell" | "trap" | "staff") and
## tabs from Hud.console_tab(name) when the HUD has them, else from the CommandPanel's own lists.
## A full-rect overlay on the HUD that never takes the mouse.

const POINT_SECS := 7.0
const KIND_OF := {"rooms": "room", "spells": "spell", "traps": "trap", "creatures": "staff"}
const TAB_OF := {"rooms": "rooms", "spells": "spells", "traps": "traps", "creatures": "staff"}

var hud: Node
var number := 0
## [{cat, id (Defs id), name, button (Control or null), badge (Control or null), used}]
var items: Array[Dictionary] = []
var pointer: TutorialPointer
var _queue: Array[int] = []
var _at := -1
var _left := 0.0
var _point := false
var _t := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	process_mode = Node.PROCESS_MODE_ALWAYS


## The mission is over: no more pointing, badges off.
func stop() -> void:
	_point = false
	if pointer:
		pointer.clear()
	for item in items:
		if is_instance_valid(item["badge"]):
			(item["badge"] as Control).queue_free()
		item["used"] = true
	set_process(false)


## Badge mission n's new buttons; point at them too when point_at_them (the first time).
func start(h: Node, n: int, point_at_them: bool) -> void:
	hud = h
	number = n
	_point = point_at_them
	for item in Campaign.new_items(n):
		var cat := String(item["cat"])
		if not KIND_OF.has(cat):
			continue
		var id := Campaign.id_of(cat, String(item["id"]))
		if id < 0 or (cat == "creatures" and id == Defs.Creature.IMP):
			continue
		items.append({"cat": cat, "id": id, "name": String(item["name"]), "button": null, "badge": null, "used": false})
	if items.is_empty():
		return
	pointer = TutorialPointer.new()
	pointer.name = "MissionIntroPointer"
	add_child(pointer)
	for i in items.size():
		_queue.append(i)
	_attach()


## The button of a new thing: the HUD's own lookup when it has one, else the command panel's lists.
func button_for(cat: String, id: int) -> Control:
	if hud == null:
		return null
	if hud.has_method("command_button"):
		var b: Variant = hud.call("command_button", KIND_OF[cat], id)
		if b is Control:
			return b
	var panel: Variant = hud.get("commands")
	if not panel is Node:
		return null
	match cat:
		"rooms":
			var d: Variant = (panel as Node).get("_room_btns")
			if d is Dictionary and (d as Dictionary).has(id):
				return d[id]
		"traps":
			var d: Variant = (panel as Node).get("_trap_btns")
			if d is Dictionary and (d as Dictionary).has(id):
				return d[id]
		"spells":
			var a: Variant = (panel as Node).get("_spell_btns")
			if a is Array:
				for b: Control in a:
					if int(b.get_meta("spell", -1)) == id:
						return b
	return null


## The console tab a category's buttons live on, or null.
func tab_for(cat: String) -> Control:
	if hud == null:
		return null
	if hud.has_method("console_tab"):
		var t: Variant = hud.call("console_tab", TAB_OF[cat])
		if t is Control:
			return t
	var panel: Variant = hud.get("commands")
	if not panel is Node:
		return null
	var tabs: Variant = (panel as Node).get("_tabs")
	var i := {"rooms": 0, "spells": 1, "traps": 2}.get(cat, -1) as int
	if tabs is Array and i >= 0 and i < (tabs as Array).size():
		return tabs[i]
	return null


## Badge every new button that exists by now (the HUD may build some later, or rebuild them).
func _attach() -> void:
	for i in items.size():
		var item := items[i]
		if item["used"]:
			continue
		var b := button_for(String(item["cat"]), int(item["id"]))
		if b == null or (item["button"] == b and is_instance_valid(item["badge"])):
			continue
		item["button"] = b
		item["badge"] = _badge(b)
		if b is BaseButton:
			var on_use := _used.bind(i)
			if not (b as BaseButton).pressed.is_connected(on_use):
				(b as BaseButton).pressed.connect(on_use)


func _used(i: int) -> void:
	if i < 0 or i >= items.size():
		return
	var item := items[i]
	item["used"] = true
	if is_instance_valid(item["badge"]):
		(item["badge"] as Control).queue_free()
	item["badge"] = null
	if _at == i:
		_next()


## The "NEW" pill in the top-right corner of a button.
static func _badge(b: Control) -> Control:
	var tag := PanelContainer.new()
	tag.name = "NewBadge"
	tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := UiTheme.flat(UiTheme.LAVA, UiTheme.BG, 2, 999, Vector4(7, 0, 7, 1))
	sb.shadow_color = Color(UiTheme.LAVA, 0.45)
	sb.shadow_size = 6
	tag.add_theme_stylebox_override("panel", sb)
	var l := Label.new()
	l.text = "NEW"
	l.add_theme_font_override("font", UiTheme.font("caps"))
	l.add_theme_font_size_override("font_size", 11)
	l.add_theme_color_override("font_color", Color.WHITE)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tag.add_child(l)
	tag.z_index = 5
	b.add_child(tag)
	tag.position = Vector2(maxf(0.0, b.size.x - 30.0), -8.0)
	return tag


func _next() -> void:
	_at = -1
	while not _queue.is_empty():
		var i: int = _queue.pop_front()
		if not items[i]["used"]:
			_at = i
			_left = POINT_SECS
			return
	if pointer:
		pointer.clear()
	_point = false


func _process(delta: float) -> void:
	if items.is_empty():
		return
	_t += delta
	# Keep badges in their corner (buttons resize with the layout) and re-attach rebuilt buttons.
	if int(_t * 2.0) != int((_t - delta) * 2.0):
		_attach()
	for item in items:
		var badge: Variant = item["badge"]
		if badge is Control and is_instance_valid(badge) and is_instance_valid(item["button"]):
			var b: Control = item["button"]
			(badge as Control).position = Vector2(maxf(0.0, b.size.x - 30.0), -8.0)
			(badge as Control).scale = Vector2.ONE * (1.0 + 0.06 * sin(_t * 5.0))
	if not _point or get_tree().paused:
		return
	if _at < 0:
		_next()
		if _at < 0:
			return
	_left -= delta
	if _left <= 0.0:
		_next()
		return
	var item := items[_at]
	var b: Variant = item["button"]
	if b is Control and is_instance_valid(b) and (b as Control).is_visible_in_tree():
		pointer.point_control(b, "New: " + String(item["name"]))
		return
	# On a tab that isn't open (or not built yet): point at the tab.
	var tab := tab_for(String(item["cat"]))
	if tab and tab.is_visible_in_tree():
		pointer.point_control(tab, "New: " + String(item["name"]))
	else:
		pointer.clear()
