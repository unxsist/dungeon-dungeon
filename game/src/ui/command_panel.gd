class_name CommandPanel
extends VBoxContainer
## Bottom command panel with tabs: Rooms (data-driven from Defs, plus Sell), Spells
## (Defs.SPELL_PROPS: cost, cooldown shutter, padlock until researched), Traps
## (Defs.TRAP_PROPS: crafting cost, plus Dismantle) and Staff (one card per creature type;
## click to jump to the next one). Flavour and icons come from UiCatalog.

signal creature_requested(id: int)

enum Tab { ROOMS, SPELLS, TRAPS, STAFF }

var client: Client
var hand: HandController
var tooltip: UiTooltip

var _tabs: Array[Button] = []
var _pages: Array[Control] = []
var _room_btns: Dictionary = {}  # room (or -1 for sell) -> CommandButton
var _spell_btns: Array[CommandButton] = []
var _trap_btns: Dictionary = {}  # trap kind (or -1 for dismantle) -> CommandButton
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
	for entry in [["Rooms", "room_workshop"], ["Spells", "spell_summon_imp"], ["Traps", "trap_shredder"], ["Staff", "staff"]]:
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
	for i in Tab.size():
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
	for spell: int in UiCatalog.spells():
		var info: Dictionary = UiCatalog.SPELL_INFO.get(spell, {})
		var key := OS.get_keycode_string(info["key"]) if info.has("key") else ""
		var b := CommandButton.new(UiCatalog.spell_label(spell), UiCatalog.spell_icon(spell), key, "soul")
		b.toggled.connect(_on_spell_toggled.bind(spell, b))
		tooltip.attach(b, _spell_tip.bind(spell), self)
		b.set_meta("spell", spell)
		_pages[Tab.SPELLS].add_child(b)
		_spell_btns.append(b)

	# Traps and doors
	for kind: int in UiCatalog.traps():
		var b := CommandButton.new(UiCatalog.trap_label(kind), UiCatalog.trap_icon(kind), "", "craft")
		b.toggled.connect(func(on: bool) -> void:
			hand.set_mode(HandController.Mode.TRAP if on else HandController.Mode.HAND, kind if on else Defs.Room.NONE))
		tooltip.attach(b, _trap_tip.bind(kind), self)
		_pages[Tab.TRAPS].add_child(b)
		_trap_btns[kind] = b
	_pages[Tab.TRAPS].add_child(_divider())
	var dismantle := CommandButton.new("Dismantle", UiTheme.icon("sell"), "", "craft")
	dismantle.set_cost("%d%% back" % int(Defs.TRAP_REFUND * 100))
	dismantle.toggled.connect(func(on: bool) -> void:
		hand.set_mode(HandController.Mode.DISMANTLE if on else HandController.Mode.HAND))
	tooltip.attach(dismantle, func() -> Dictionary: return {
		"title": "Dismantle", "icon": UiTheme.icon("sell"),
		"body": "Cancel a blueprint, or take a trap or door apart for some of its crafting points.",
		"lines": [["craft", "Refund: %d%% of the crafting cost" % int(Defs.TRAP_REFUND * 100)]],
		"hint": "Click on your trap. Right-click or Esc to stop."}, self)
	_pages[Tab.TRAPS].add_child(dismantle)
	_trap_btns[-1] = dismantle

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


func _on_spell_toggled(on: bool, spell: int, b: CommandButton) -> void:
	if spell == Defs.Spell.SUMMON_IMP:
		hand.set_mode(HandController.Mode.SUMMON if on else HandController.Mode.HAND)
		return
	# A meeting in progress: the button adjourns it.
	if spell == Defs.Spell.MEETING and on and client.state.arsenal.rally_of(client.faction).x >= 0:
		client.send_command({"c": Simulation.Cmd.CAST, "s": spell, "off": true})
		b.set_pressed_no_signal(false)
		if hand.mode == HandController.Mode.SPELL:
			hand.set_mode(HandController.Mode.HAND)
		return
	hand.set_mode(HandController.Mode.SPELL if on else HandController.Mode.HAND, spell if on else Defs.Room.NONE)


func _spell_tip(spell: int) -> Dictionary:
	var info: Dictionary = UiCatalog.SPELL_INFO.get(spell, {})
	var me := client.my_faction()
	var a := client.state.arsenal
	var cost := UiCatalog.spell_cost(spell, client)
	var lines: Array = [["soul", "Costs %d souls" % cost, UiTheme.INK if _souls() >= cost else UiTheme.BAD]]
	var cd := int(Defs.spell_prop(spell, "cooldown", 0))
	if cd > 0:
		var wait := UiCatalog.spell_wait(spell, client)
		lines.append(["clock", "Recharges in %d s" % (cd / Defs.TICK_RATE) if wait <= 0.0 else "Ready in %d s" % ceili(wait),
			UiTheme.INK if wait <= 0.0 else UiTheme.BAD])
	var hint: String = info.get("hint", "")
	if not a.is_unlocked(client.faction, spell):
		var need := int(Defs.spell_prop(spell, "research"))
		lines.append(["research", "Classified: unlocks at %d research (you have %d)" % [need, me.research if me else 0], UiTheme.BAD])
		hint = "Succubi research in the Library to unlock it."
	elif spell == Defs.Spell.MEETING and a.rally_of(client.faction).x >= 0:
		lines.append(["warning", "A meeting is in progress."])
		hint = "Press to adjourn the meeting."
	return {"title": UiCatalog.spell_name(spell), "icon": UiCatalog.spell_icon(spell),
		"body": info.get("blurb", ""), "lines": lines, "hint": hint}


func _trap_tip(kind: int) -> Dictionary:
	var info: Dictionary = UiCatalog.TRAP_INFO.get(kind, {})
	var me := client.my_faction()
	var cost := int(Defs.trap_prop(kind, "craft"))
	var lines: Array = [["craft", "Crafting: %d points (you have %d)" % [cost, me.craft if me else 0]]]
	var placed := 0
	var armed := 0
	for p: Vector2i in client.state.arsenal.traps:
		var rec: Dictionary = client.state.arsenal.traps[p]
		if int(rec["f"]) == client.faction and int(rec["k"]) == kind:
			placed += 1
			if int(rec["s"]) == Defs.TrapState.ARMED:
				armed += 1
	if placed > 0:
		lines.append(["staff", "%d installed, %d on order" % [armed, placed - armed]])
	if Defs.is_door(kind):
		lines.append(["warning", "Only in a corridor 1 tile wide, between two walls."])
	var has_shop := false
	var g := client.state.grid
	for i in g.room.size():
		if g.room[i] == Defs.Room.WORKSHOP and g.owner[i] == client.faction + 1:
			has_shop = true
			break
	if not has_shop:
		lines.append(["room_workshop", "No Workshop: nothing gets crafted!", UiTheme.BAD])
	return {"title": UiCatalog.trap_name(kind), "icon": UiCatalog.trap_icon(kind), "body": info.get("blurb", ""),
		"lines": lines, "hint": "Click on your claimed floor to order one. Trolls craft it, an imp installs it."}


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
		var spell: int = b.get_meta("spell")
		b.set_pressed_no_signal((m == HandController.Mode.SUMMON and spell == Defs.Spell.SUMMON_IMP)
			or (m == HandController.Mode.SPELL and spell == room))
		b.queue_redraw()
	for key: int in _trap_btns:
		var b: CommandButton = _trap_btns[key]
		b.set_pressed_no_signal((m == HandController.Mode.TRAP and key == room) or (m == HandController.Mode.DISMANTLE and key == -1))
		b.queue_redraw()
	# Jump to the tab of the tool that was picked by hotkey.
	if m == HandController.Mode.BUILD or m == HandController.Mode.SELL:
		show_tab(Tab.ROOMS)
	elif m == HandController.Mode.SUMMON or m == HandController.Mode.SPELL:
		show_tab(Tab.SPELLS)
	elif m == HandController.Mode.TRAP or m == HandController.Mode.DISMANTLE:
		show_tab(Tab.TRAPS)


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
	var a := client.state.arsenal
	for b in _spell_btns:
		var spell: int = b.get_meta("spell")
		var open := a.is_unlocked(client.faction, spell)
		var cost := UiCatalog.spell_cost(spell, client)
		b.cost_icon.texture = UiTheme.icon("soul" if open else "research")
		if open:
			b.set_cost("%d" % cost, me.souls >= cost)
		else:
			b.set_cost("%d / %d" % [mini(me.research, int(Defs.spell_prop(spell, "research"))), int(Defs.spell_prop(spell, "research"))])
		if b.locked == open:
			b.locked = not open
			b.disabled = not open
			b.show_lock(not open)
		var cd := int(Defs.spell_prop(spell, "cooldown", 0))
		var wait := UiCatalog.spell_wait(spell, client)
		b.cooldown = wait * Defs.TICK_RATE / cd if cd > 0 and open else 0.0
		b.cooldown_text = "%d" % ceili(wait) if wait > 0.0 else ""
	for kind: int in _trap_btns:
		if kind < 0:
			continue
		var cost := int(Defs.trap_prop(kind, "craft"))
		(_trap_btns[kind] as CommandButton).set_cost("%d" % cost, me.craft >= cost)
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
