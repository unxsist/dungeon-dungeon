class_name CommandPanel
extends VBoxContainer
## Bottom command panel with tabs: Rooms (data-driven from Defs, plus Sell), Spells
## (UiCatalog.SPELLS) and Staff (one card per creature type; click to jump to the next one).

signal creature_requested(id: int)

enum Tab { ROOMS, SPELLS, STAFF }

var client: Client
var hand: HandController
var tooltip: UiTooltip

var _tabs: Array[Button] = []
var _pages: Array[Control] = []
var _room_btns: Dictionary = {}  # room (or -1 for sell) -> CommandButton
var _spell_btns: Array[CommandButton] = []
var _staff_btns: Dictionary = {}  # creature kind -> CommandButton
var _staff_cycle: Dictionary = {}
var _tab := Tab.ROOMS


func setup(c: Client, h: HandController, tip: UiTooltip) -> void:
	client = c
	hand = h
	tooltip = tip
	_build()


func _build() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", 0)
	var tab_row := HBoxContainer.new()
	tab_row.add_theme_constant_override("separation", 6)
	tab_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tab_margin := MarginContainer.new()
	tab_margin.add_theme_constant_override("margin_left", 26)
	tab_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tab_margin.add_child(tab_row)
	add_child(tab_margin)
	var group := ButtonGroup.new()
	for entry in [["Rooms", "room_workshop"], ["Spells", "spell_summon_imp"], ["Staff", "staff"]]:
		var b := Button.new()
		b.text = entry[0]
		b.icon = UiTheme.icon(entry[1])
		b.expand_icon = true
		b.add_theme_constant_override("icon_max_width", 30)
		b.theme_type_variation = "TabButton"
		b.toggle_mode = true
		b.button_group = group
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(130, 46)
		b.size_flags_vertical = Control.SIZE_SHRINK_END
		var idx := _tabs.size()
		b.pressed.connect(func() -> void: show_tab(idx))
		tab_row.add_child(b)
		_tabs.append(b)

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiTheme.paper_panel(16))
	add_child(panel)
	for i in 3:
		var page := HBoxContainer.new()
		page.add_theme_constant_override("separation", 10)
		page.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_pages.append(page)
		panel.add_child(page)

	# Rooms
	for room: int in UiCatalog.rooms():
		var b := CommandButton.new(UiCatalog.room_name(room), UiCatalog.room_icon(room), UiCatalog.room_hotkey(room))
		b.toggled.connect(func(on: bool) -> void:
			hand.set_mode(HandController.Mode.BUILD if on else HandController.Mode.HAND, room if on else Defs.Room.NONE))
		tooltip.attach(b, _room_tip.bind(room), self)
		_pages[Tab.ROOMS].add_child(b)
		_room_btns[room] = b
	_pages[Tab.ROOMS].add_child(_divider())
	var sell := CommandButton.new("Sell", UiTheme.icon("sell"), _sell_key())
	sell.set_cost("50% back")
	sell.toggled.connect(func(on: bool) -> void:
		hand.set_mode(HandController.Mode.SELL if on else HandController.Mode.HAND))
	tooltip.attach(sell, func() -> Dictionary: return {
		"title": "Sell Rooms", "icon": UiTheme.icon("sell"),
		"body": "Drag over your rooms to sell the tiles back to head office.",
		"lines": [["gold", "Refund: %d%% of the build cost" % int(Defs.SELL_REFUND * 100)]],
		"hint": "Right-click or Esc to stop selling."}, self)
	_pages[Tab.ROOMS].add_child(sell)
	_room_btns[-1] = sell

	# Spells
	for spell: Dictionary in UiCatalog.SPELLS:
		var key := OS.get_keycode_string(spell.get("key", KEY_NONE)) if spell.has("key") else ""
		var b := CommandButton.new(spell["name"], UiTheme.icon(spell["icon"]), key, "soul")
		b.toggled.connect(func(on: bool) -> void:
			hand.set_mode(spell["mode"] if on else HandController.Mode.HAND))
		tooltip.attach(b, func() -> Dictionary: return {
			"title": spell["name"], "icon": UiTheme.icon(spell["icon"]), "body": spell["blurb"],
			"lines": [["soul", "Costs %d souls" % UiCatalog.spell_cost(spell, client),
				UiTheme.INK if _souls() >= UiCatalog.spell_cost(spell, client) else UiTheme.BAD]],
			"hint": "Then click on your own territory."}, self)
		b.set_meta("spell", spell)
		_pages[Tab.SPELLS].add_child(b)
		_spell_btns.append(b)
	for locked: Dictionary in UiCatalog.LOCKED_SPELLS:
		var b := CommandButton.new(locked["name"], UiTheme.icon(locked["icon"]), "", "research")
		b.set_cost("Classified")
		b.locked = true
		b.disabled = true
		b.mouse_filter = Control.MOUSE_FILTER_STOP
		tooltip.attach(b, func() -> Dictionary: return {
			"title": locked["name"], "icon": UiTheme.icon("spell_locked"), "body": locked["blurb"]}, self)
		var lock := TextureRect.new()
		lock.texture = UiTheme.icon("spell_locked")
		lock.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		lock.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		lock.size = Vector2(44, 44)
		lock.position = Vector2(72, 44)
		lock.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(lock)
		_pages[Tab.SPELLS].add_child(b)

	# Staff
	for kind: int in Defs.CREATURE_PROPS:
		var b := CommandButton.new(String(Defs.creature_prop(kind, "name")), UiTheme.portrait(kind), "", "staff")
		b.toggle_mode = false
		b.pressed.connect(_cycle_kind.bind(kind))
		tooltip.attach(b, _staff_tip.bind(kind), self)
		_pages[Tab.STAFF].add_child(b)
		_staff_btns[kind] = b
	# Keep the panel as wide as its widest page so the tabs don't jump around.
	var widest := 0.0
	for page in _pages:
		widest = maxf(widest, page.get_combined_minimum_size().x)
	for page in _pages:
		page.custom_minimum_size.x = widest
		page.alignment = BoxContainer.ALIGNMENT_CENTER
	show_tab(Tab.ROOMS)
	hand.mode_changed.connect(_on_mode_changed)


func show_tab(i: int) -> void:
	_tab = i as Tab
	for n in _pages.size():
		_pages[n].visible = n == i
		_tabs[n].set_pressed_no_signal(n == i)


func cycle_tab() -> void:
	show_tab((_tab + 1) % _pages.size())


func _divider() -> Control:
	var c := ColorRect.new()
	c.color = Color(UiTheme.INK, 0.2)
	c.custom_minimum_size = Vector2(3, 120)
	c.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


func _sell_key() -> String:
	return OS.get_keycode_string(HandController.SELL_KEY)


func _souls() -> int:
	var me := client.my_faction()
	return me.souls if me else 0


func _room_tip(room: int) -> Dictionary:
	var lines: Array = [["gold", "%d gold per tile" % int(Defs.room_prop(room, "cost"))]]
	var attracts := UiCatalog.room_attracts(room)
	if not attracts.is_empty():
		var names: Array[String] = []
		for k in attracts:
			names.append(String(Defs.creature_prop(k, "name")))
		lines.append(["staff", "Attracts: " + ", ".join(names)])
	var workers := UiCatalog.room_workers(room)
	if not workers.is_empty():
		var names: Array[String] = []
		for k in workers:
			names.append(String(Defs.creature_prop(k, "name")))
		lines.append(["craft", "Workplace of: " + ", ".join(names)])
	return {"title": UiCatalog.room_name(room), "icon": UiCatalog.room_icon(room),
		"body": UiCatalog.room_blurb(room), "lines": lines,
		"hint": "Drag on your claimed floor to build. Right-click or Esc to stop."}


func _staff_tip(kind: int) -> Dictionary:
	var n := client.state.count_creatures(client.faction, kind) if client.is_ready() else 0
	var lines: Array = [["staff", "On payroll: %d" % n]]
	var wage: int = Defs.cprop(kind, "wage", 0)
	if wage > 0:
		lines.append(["gold", "Wage: %d gold per payday" % wage])
	var attract: Dictionary = Defs.cprop(kind, "attract", {})
	if not attract.is_empty():
		var rooms: Array[String] = []
		for r: int in attract:
			rooms.append(UiCatalog.room_name(r) + ("" if int(attract[r]) <= 1 else " (%d tiles)" % attract[r]))
		lines.append(["room_lair", "Needs: " + ", ".join(rooms)])
	return {"title": Defs.creature_title(kind), "icon": UiTheme.portrait(kind),
		"body": UiCatalog.CREATURE_BLURBS.get(kind, ""), "lines": lines,
		"hint": "Click to find the next one." if n > 0 else "None on payroll yet."}


func _cycle_kind(kind: int) -> void:
	var ids: Array[int] = []
	for c: Creature in client.state.creatures.values():
		if c.faction == client.faction and c.kind == kind:
			ids.append(c.id)
	if ids.is_empty():
		return
	ids.sort()
	var i := (int(_staff_cycle.get(kind, -1)) + 1) % ids.size()
	_staff_cycle[kind] = i
	creature_requested.emit(ids[i])


func _on_mode_changed(m: int, room: int) -> void:
	for key: int in _room_btns:
		var on := (m == HandController.Mode.BUILD and key == room) or (m == HandController.Mode.SELL and key == -1)
		var b: CommandButton = _room_btns[key]
		b.set_pressed_no_signal(on)
		b.queue_redraw()
	for b in _spell_btns:
		b.set_pressed_no_signal(m == (b.get_meta("spell") as Dictionary)["mode"])
		b.queue_redraw()
	# Jump to the tab of the tool that was picked by hotkey.
	if m == HandController.Mode.BUILD or m == HandController.Mode.SELL:
		show_tab(Tab.ROOMS)
	elif m != HandController.Mode.HAND:
		for b in _spell_btns:
			if b.button_pressed:
				show_tab(Tab.SPELLS)


func _process(_delta: float) -> void:
	if not client or not client.is_ready():
		return
	var me := client.my_faction()
	if not me:
		return
	for room: int in _room_btns:
		if room < 0:
			continue
		var cost := int(Defs.room_prop(room, "cost"))
		(_room_btns[room] as CommandButton).set_cost("%d / tile" % cost, me.gold >= cost)
	for b in _spell_btns:
		var cost := UiCatalog.spell_cost(b.get_meta("spell"), client)
		b.set_cost("%d" % cost, me.souls >= cost)
	if _tab == Tab.STAFF:
		var counts := {}
		var working := {}
		for c: Creature in client.state.creatures.values():
			if c.faction == client.faction:
				counts[c.kind] = int(counts.get(c.kind, 0)) + 1
				if c.state in [Defs.CState.WORK, Defs.CState.DIG, Defs.CState.CLAIM, Defs.CState.REINFORCE]:
					working[c.kind] = int(working.get(c.kind, 0)) + 1
		for kind: int in _staff_btns:
			var b: CommandButton = _staff_btns[kind]
			var n := int(counts.get(kind, 0))
			b.set_cost("×%d   %d busy" % [n, int(working.get(kind, 0))] if n > 0 else "none yet")
			b.locked = n == 0
