class_name CommandPanel
extends VBoxContainer
## The HUD's floating tray (bottom centre): a rounded lacquer tray with a row of lacquer tab plates
## standing on its top rim (Rooms, Spells, Traps, Staff, Goals), showing one page at a time. Rooms
## (data-driven from Defs, plus Sell), Spells (Defs.SPELL_PROPS: cost, cooldown shutter, padlock until
## researched) and Traps (Defs.TRAP_PROPS: crafting cost, plus Dismantle) are grids of CommandButton
## paper tiles, two rows high, as many columns as the width allows; Staff holds the RosterPanel and
## Goals the objectives slot (mission checklist, Orientation Day, "What now?"), both given by the Hud
## (set_page). The tab plates carry their icon and the name in the display face (icons only when
## folded). The Hud sizes the tray (preferred_width()) and places it.
## Texts and icons come from UiCatalog; the card names show in the tooltips and the info line.

enum Tab { ROOMS, SPELLS, TRAPS, STAFF, GOALS }

## Nav entries: [title, icon, name for Hud.console_tab()].
const TABS := [["Rooms", "room_workshop", "rooms"], ["Spells", "spell_summon_imp", "spells"],
	["Traps", "trap_shredder", "traps"], ["Staff", "staff", "staff"], ["Goals", "trophy", "goals"]]
## The fewest columns the grid pages lay out (the narrowest tray fits these at SIZE.x).
const COLUMNS := 6
## Kept for older callers: the tab plates stand on the tray's rim.
const TAB_H := 0.0
## A tab plate's width and height, the space between them; folded (icons only) width. The plates
## overlap the tray's rim by NAV_OVERLAP.
const NAV_W := 132.0
const NAV_H := 44.0
const NAV_GAP := 6.0
const NAV_FOLDED_W := 62.0
const NAV_OVERLAP := 16.0
## Space between cards; the widest a card grows; the width the tray asks for per card.
const GAP := 8.0
const CARD_MAX_W := 140.0
const CARD_PREF_W := 122.0
## The tiles' padding inside the tray's frame (left, top under the tabs, right, bottom).
const TRAY_PAD := 8.0
const TRAY_FRAME := Vector4(14, 22, 14, 12)

var client: Client
var hand: HandController
var tooltip: UiTooltip
## The row of tab plates.
var tab_row: HBoxContainer
## Columns and card size the grids use now (RosterPanel follows them).
var columns := COLUMNS
var card_size := CommandButton.SIZE

var _tabs: Array[Button] = []
var _pages: Array[Control] = []
var _grids: Array[GridContainer] = []
var _body: Control
var _room_btns: Dictionary = {}  # room (or -1 for sell) -> CommandButton
var _spell_btns: Array[CommandButton] = []
var _keys_rev := -1  # Keybinds.revision the hotkey badges show
var _trap_btns: Dictionary = {}  # trap kind (or -1 for dismantle) -> CommandButton
var _tab := Tab.ROOMS
var _fit_key := ""


## The tray's frame: drawn behind the tab plates, and it leaves clicks on them to them.
class _Tray extends PanelContainer:
	var tabs: Array[Button] = []

	func _has_point(p: Vector2) -> bool:
		if not Rect2(Vector2.ZERO, size).has_point(p):
			return false
		var at := get_global_transform() * p
		for t in tabs:
			if t.is_visible_in_tree() and t.get_global_rect().has_point(at):
				return false
		return true


func setup(c: Client, h: HandController, tip: UiTooltip) -> void:
	client = c
	hand = h
	tooltip = tip
	_build()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", int(-NAV_OVERLAP))
	tab_row = HBoxContainer.new()
	tab_row.name = "Tabs"
	tab_row.add_theme_constant_override("separation", int(NAV_GAP))
	tab_row.alignment = BoxContainer.ALIGNMENT_CENTER
	tab_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(tab_row)
	var group := ButtonGroup.new()
	for entry: Array in TABS:
		var b := Button.new()
		b.name = "Tab_" + String(entry[2])
		b.text = entry[0]
		b.icon = UiTheme.icon(entry[1])
		b.expand_icon = true
		b.alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.add_theme_constant_override("icon_max_width", 30)
		b.add_theme_constant_override("h_separation", 8)
		b.add_theme_font_override("font", UiTheme.font("title"))
		b.add_theme_font_size_override("font_size", 21)
		b.add_theme_constant_override("outline_size", 0)
		b.add_theme_color_override("font_shadow_color", Color("1a0406", 0.5))
		b.add_theme_constant_override("shadow_offset_y", 2)
		b.add_theme_constant_override("shadow_offset_x", 0)
		b.theme_type_variation = "NavButton"
		for st in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
			var sb := (UiTheme.get_theme().get_stylebox(st, "NavButton") as StyleBox).duplicate() as StyleBox
			sb.content_margin_left = 12
			sb.content_margin_right = 14
			sb.content_margin_top = 3
			sb.content_margin_bottom = 5
			b.add_theme_stylebox_override(st, sb)
		b.toggle_mode = true
		b.button_group = group
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(NAV_W, NAV_H)
		var idx := _tabs.size()
		b.pressed.connect(func() -> void: show_tab(idx))
		tab_row.add_child(b)
		_tabs.append(b)
	# The tray: a rounded lacquer tray floating over the dungeon, the tiles lying on it (empty places
	# get a stitched slot).
	var tray := _Tray.new()
	tray.name = "Tray"
	tray.tabs = _tabs
	tray.show_behind_parent = true  # the tab plates stand in front of its rim
	tray.add_theme_stylebox_override("panel", UiTheme.paint_float(UiTheme.kit("hud_tray", "icon_btn"), TRAY_FRAME + Vector4(TRAY_PAD, TRAY_PAD, TRAY_PAD, TRAY_PAD)))
	tray.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tray.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tray.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(tray)
	_body = Control.new()
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.custom_minimum_size = Vector2(COLUMNS * CommandButton.SIZE.x + (COLUMNS - 1) * GAP, 2 * CommandButton.SIZE.y + GAP)
	_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_body.resized.connect(_fit)
	tray.add_child(_body)
	for i in Tab.size():
		var page := MarginContainer.new()
		page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		page.add_theme_constant_override("margin_top", 0)
		page.add_theme_constant_override("margin_bottom", 0)
		page.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_pages.append(page)
		_body.add_child(page)
		if i <= Tab.TRAPS:
			var grid := GridContainer.new()
			grid.columns = COLUMNS
			grid.add_theme_constant_override("h_separation", int(GAP))
			grid.add_theme_constant_override("v_separation", int(GAP))
			grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			grid.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
			page.add_child(grid)
			_grids.append(grid)
	show_tab(Tab.ROOMS)


## Lay the grids out for the body's width: two rows of cards, as wide as fits (wide layout from
## CommandButton.WIDE_MIN), centred.
func _fit() -> void:
	var avail := _body.size.x
	var key := "%d:%s" % [int(avail), str(_visible_counts())]
	if key == _fit_key:
		return
	_fit_key = key
	var most := 0
	for n: int in _visible_counts():
		most = maxi(most, n)
	var fit_cols := maxi(1, int((avail + GAP) / (CommandButton.SIZE.x + GAP)))
	columns = clampi(maxi(COLUMNS, ceili(most / 2.0)), 1, fit_cols)
	var w := clampf((avail - (columns - 1) * GAP) / columns, CommandButton.SIZE.x, CARD_MAX_W)
	card_size = Vector2(floorf(w), CommandButton.SIZE.y)
	for grid in _grids:
		grid.columns = columns
		for b in grid.get_children():
			if b.has_meta("filler"):
				grid.remove_child(b)
				b.queue_free()
		var shown := 0
		for b in grid.get_children():
			(b as Control).custom_minimum_size = card_size
			if b is CommandButton:
				(b as CommandButton).set_wide(card_size.x >= CommandButton.WIDE_MIN)
			if (b as Control).visible:
				shown += 1
		# Fill out the last row with empty stitched slots.
		var rows := maxi(1, ceili(shown / float(columns)))
		for k in rows * columns - shown:
			var slot := Panel.new()
			slot.set_meta("filler", true)
			slot.add_theme_stylebox_override("panel", UiTheme.paint("slot", Vector4.ZERO, Color(1, 1, 1, 0.35)))
			slot.custom_minimum_size = card_size
			slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
			grid.add_child(slot)


func _visible_counts() -> Array:
	var out := []
	for grid in _grids:
		var n := 0
		for b in grid.get_children():
			if (b as Control).visible and not b.has_meta("filler"):
				n += 1
		out.append(n)
	return out


## Fold the tab plates to their icons (narrow screens) or unfold them.
func set_nav_folded(on: bool) -> void:
	if on == (_tabs[0].custom_minimum_size.x < NAV_W):
		return
	for i in _tabs.size():
		_tabs[i].text = "" if on else String(TABS[i][0])
		_tabs[i].custom_minimum_size.x = NAV_FOLDED_W if on else NAV_W


## The tray's width for its widest page: CARD_PREF_W per column, at least COLUMNS of them.
func preferred_width() -> float:
	var most := 0
	for n: int in _visible_counts():
		most = maxi(most, n)
	var cols := maxi(COLUMNS, ceili(most / 2.0))
	return cols * CARD_PREF_W + (cols - 1) * GAP + 2.0 * TRAY_PAD + TRAY_FRAME.x + TRAY_FRAME.z


## The Staff and Goals pages are given by the Hud (the roster, the objectives slot).
func set_page(i: int, content: Control) -> void:
	(_pages[i] as Control).add_child(content)


## A tab plate by name ("rooms", "spells", "traps", "staff", "goals"), or null.
func tab_button(tab_name: String) -> Button:
	for i in TABS.size():
		if String(TABS[i][2]) == tab_name:
			return _tabs[i]
	return null


func _build() -> void:
	# Rooms
	for room: int in UiCatalog.rooms():
		var b := CommandButton.new(UiCatalog.room_label(room), UiCatalog.room_icon(room), UiCatalog.room_hotkey(room))
		b.toggled.connect(func(on: bool) -> void:
			hand.set_mode(HandController.Mode.BUILD if on else HandController.Mode.HAND, room if on else Defs.Room.NONE))
		tooltip.attach(b, _room_tip.bind(room), self)
		_grids[Tab.ROOMS].add_child(b)
		_room_btns[room] = b
	var sell := CommandButton.new("Sell", UiTheme.icon("sell"), _sell_key())
	sell.set_cost("50% back")
	sell.toggled.connect(func(on: bool) -> void:
		hand.set_mode(HandController.Mode.SELL if on else HandController.Mode.HAND))
	tooltip.attach(sell, func() -> Dictionary: return {
		"title": "Sell Rooms", "icon": UiTheme.icon("sell"),
		"body": "Drag over your rooms to sell the tiles back to head office. Whatever stood there goes too.",
		"lines": [["gold", "Refund: %d%% of the build cost" % int(Defs.SELL_REFUND * 100)]],
		"hint": "Right-click or Esc to stop selling."}, self)
	_grids[Tab.ROOMS].add_child(sell)
	_room_btns[-1] = sell

	# Spells
	for spell: int in UiCatalog.spells():
		var info: Dictionary = UiCatalog.SPELL_INFO.get(spell, {})
		var key := OS.get_keycode_string(info["key"]) if info.has("key") else ""
		var b := CommandButton.new(UiCatalog.spell_label(spell), UiCatalog.spell_icon(spell), key, "soul")
		b.toggled.connect(_on_spell_toggled.bind(spell, b))
		tooltip.attach(b, _spell_tip.bind(spell), self)
		b.set_meta("spell", spell)
		_grids[Tab.SPELLS].add_child(b)
		_spell_btns.append(b)

	# Traps and doors
	for kind: int in UiCatalog.traps():
		var b := CommandButton.new(UiCatalog.trap_label(kind), UiCatalog.trap_icon(kind), "", "craft")
		b.toggled.connect(func(on: bool) -> void:
			hand.set_mode(HandController.Mode.TRAP if on else HandController.Mode.HAND, kind if on else Defs.Room.NONE))
		tooltip.attach(b, _trap_tip.bind(kind), self)
		_grids[Tab.TRAPS].add_child(b)
		_trap_btns[kind] = b
	var dismantle := CommandButton.new("Dismantle", UiTheme.icon("sell"), "", "craft")
	dismantle.set_cost("%d%% back" % int(Defs.TRAP_REFUND * 100))
	dismantle.toggled.connect(func(on: bool) -> void:
		hand.set_mode(HandController.Mode.DISMANTLE if on else HandController.Mode.HAND))
	tooltip.attach(dismantle, func() -> Dictionary: return {
		"title": "Dismantle", "icon": UiTheme.icon("sell"),
		"body": "Cancel a blueprint, or take a trap or door apart for some of its crafting points.",
		"lines": [["craft", "Refund: %d%% of the crafting cost" % int(Defs.TRAP_REFUND * 100)]],
		"hint": "Click on your trap. Right-click or Esc to stop."}, self)
	_grids[Tab.TRAPS].add_child(dismantle)
	_trap_btns[-1] = dismantle
	hand.mode_changed.connect(_on_mode_changed)
	_fit_key = ""
	_fit()


func show_tab(i: int) -> void:
	_tab = i as Tab
	for n in _pages.size():
		_pages[n].visible = n == i
		_tabs[n].set_pressed_no_signal(n == i)


## Next tab (Tab key), skipping hidden ones (a mission without traps).
func cycle_tab() -> void:
	for k in range(1, _pages.size() + 1):
		var n := (_tab + k) % _pages.size()
		if _tabs[n].visible:
			show_tab(n)
			return


func _sell_key() -> String:
	var ks := Keybinds.keys(&"tool_sell")
	return Keybinds.key_name(ks[0]) if not ks.is_empty() else ""


## Hotkey badges follow Settings > Controls (Keybinds.revision changes on every rebind).
func _refresh_hotkeys() -> void:
	if _keys_rev == Keybinds.revision:
		return
	_keys_rev = Keybinds.revision
	for room: int in _room_btns:
		(_room_btns[room] as CommandButton).set_hotkey(_sell_key() if room < 0 else UiCatalog.room_hotkey(room))
	for b in _spell_btns:
		if int(b.get_meta("spell")) == Defs.Spell.SUMMON_IMP:
			var ks := Keybinds.keys(&"tool_summon")
			(b as CommandButton).set_hotkey(Keybinds.key_name(ks[0]) if not ks.is_empty() else "")


func _souls() -> int:
	var me := client.my_faction()
	return me.souls if me else 0


func _room_tip(room: int) -> Dictionary:
	var cost := Mutators.room_cost_of(client.state, room) if client and client.is_ready() else int(Defs.room_prop(room, "cost"))
	var lines: Array = [["gold", "%d gold per tile" % cost]]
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
	if spell == UiCatalog.rally_spell() and on and client.state.arsenal.rally_of(client.faction).x >= 0:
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
	var lines: Array = [["soul", "Costs %d souls (you have %d)" % [cost, _souls()], UiTheme.INK if _souls() >= cost else UiTheme.BAD]]
	var cd := int(Defs.spell_prop(spell, "cooldown", 0))
	if cd > 0:
		var wait := UiCatalog.spell_wait(spell, client)
		lines.append(["clock", "Recharges for %d s after each cast" % (cd / Defs.TICK_RATE) if wait <= 0.0 else "Ready in %d s" % ceili(wait),
			UiTheme.INK if wait <= 0.0 else UiTheme.BAD])
	var hint := UiCatalog.spell_how(spell)
	if not a.is_unlocked(client.faction, spell):
		var need := int(Defs.spell_prop(spell, "research"))
		lines.append(["research", "Locked: unlocks at %d research (you have %d)" % [need, me.research if me else 0], UiTheme.BAD])
		hint = "Succubi research in the Library to unlock it."
	elif spell == UiCatalog.rally_spell() and a.rally_of(client.faction).x >= 0:
		lines.append(["warning", "Your fighters are gathered at the flag."])
		hint = "Press to call them back to work."
	var body := UiCatalog.spell_text(spell)
	if info.has("flavour"):
		body += "\n" + String(info["flavour"])
	return {"title": UiCatalog.spell_name(spell), "icon": UiCatalog.spell_icon(spell),
		"body": body, "lines": lines, "hint": hint}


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
	var has_shop := false
	var g := client.state.grid
	for i in g.room.size():
		if g.room[i] == Defs.Room.WORKSHOP and g.owner[i] == client.faction + 1:
			has_shop = true
			break
	if not has_shop:
		lines.append(["room_workshop", "No Workshop: nothing gets crafted!", UiTheme.BAD])
	var body := UiCatalog.trap_text(kind)
	if info.has("flavour"):
		body += "\n" + String(info["flavour"])
	var where := "a corridor 1 tile wide on your claimed floor" if Defs.is_door(kind) else "your claimed floor"
	return {"title": UiCatalog.trap_name(kind), "icon": UiCatalog.trap_icon(kind), "body": body, "lines": lines,
		"hint": "Click on %s to order one. Trolls in the Workshop craft it with crafting points, then an imp installs it." % where}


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
	_campaign_filter()
	_refresh_hotkeys()
	_fit()
	for room: int in _room_btns:
		if room < 0:
			continue
		var cost := Mutators.room_cost_of(client.state, room)
		(_room_btns[room] as CommandButton).set_cost("%d" % cost, me.gold >= cost)
	var a := client.state.arsenal
	for b in _spell_btns:
		var spell: int = b.get_meta("spell")
		var open := a.is_unlocked(client.faction, spell)
		var cost := UiCatalog.spell_cost(spell, client)
		b.cost_icon.texture = CommandButton.cost_tex("soul" if open else "research")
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


# --- Campaign hook ------------------------------------------------------------------

## A campaign mission only offers some rooms, spells and traps (Objectives.allows): hide the rest.
func _campaign_filter() -> void:
	var st := client.state
	if st.mission.is_empty():
		return
	for room: int in _room_btns:
		if room >= 0:
			(_room_btns[room] as Control).visible = Objectives.allows(st, "rooms", room)
	for b in _spell_btns:
		b.visible = Objectives.allows(st, "spells", int(b.get_meta("spell")))
	var any_trap := false
	for kind: int in _trap_btns:
		if kind >= 0:
			var on := Objectives.allows(st, "traps", kind)
			(_trap_btns[kind] as Control).visible = on
			any_trap = any_trap or on
	if _tabs.size() > Tab.TRAPS:
		_tabs[Tab.TRAPS].visible = any_trap
		if not any_trap and _tab == Tab.TRAPS:
			show_tab(Tab.ROOMS)
