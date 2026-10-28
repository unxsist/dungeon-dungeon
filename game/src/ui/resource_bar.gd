class_name ResourceBar
extends PanelContainer
## The resources in the HUD's top-left capsule: gold (and the vault's capacity), souls, research, crafting
## and the payday countdown, each a big painted icon and a number in the display face on the
## lacquer; a small stamped word under the number only when there's news (the vault is FULL, the
## wage bill is SHORT). Each has a tooltip (the vault's capacity, the wage bill); numbers tick up
## and down instead of jumping. Draws no frame of its own.
## (Head counts are on the console's Staff page.)

var client: Client
var tooltip: UiTooltip

## The icons' size on the bar.
const ICON := 40.0

var _items: Dictionary = {}  # key -> {box, value: Label, caption: Label, icon: TextureRect, text}
var _cap := 0
var _pulse := 0.0
## Shown numbers ease towards the real ones.
var _shown: Dictionary = {}


func _ready() -> void:
	add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 14)
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(hb)
	_add(hb, "gold", "gold", "", 62)
	_add(hb, "souls", "soul", "", 44)
	_add(hb, "research", "research", "", 30)
	_add(hb, "craft", "craft", "", 30)
	_add(hb, "payday", "clock", "", 52)


func setup(c: Client, tip: UiTooltip) -> void:
	client = c
	tooltip = tip
	tooltip.attach(_items["gold"]["box"], func() -> Dictionary: return {
		"title": "Gold", "icon": UiTheme.icon("gold"),
		"body": "Imps mine it from gold veins and carry it home. Pays for rooms and wages.",
		"lines": [["gold", "Stored %s of %s" % [UiTheme.num(_gold()), UiTheme.num(_cap)]],
			["room_treasury", "The Boss's desk holds %s, each Treasury tile %s more" % [UiTheme.num(Defs.HEART_GOLD_CAPACITY), UiTheme.num(Defs.TREASURY_TILE_CAPACITY)]]],
	})
	tooltip.attach(_items["souls"]["box"], func() -> Dictionary: return {
		"title": "Souls", "icon": UiTheme.icon("soul"),
		"body": "Trickle in from every tile of territory you own. Spent on spells like Summon Imp.",
	})
	tooltip.attach(_items["research"]["box"], func() -> Dictionary: return {
		"title": "Research", "icon": UiTheme.icon("research"),
		"body": "Paperwork filed by the Succubus from HR in the Library. Unlocks new spells: hover a locked spell to see how much it needs.",
	})
	tooltip.attach(_items["craft"]["box"], func() -> Dictionary: return {
		"title": "Crafting", "icon": UiTheme.icon("craft"),
		"body": "Made by the Union Rep Troll in the Workshop. Spent on the traps and doors you order on the Traps tab.",
	})
	tooltip.attach(_items["payday"]["box"], func() -> Dictionary: return {
		"title": "Payday", "icon": UiTheme.icon("clock"),
		"body": "Every recruit expects their wage when the clock runs out. Unpaid staff sulk, strike, brawl and quit.",
		"lines": [["gold", "Wage bill: %s gold" % UiTheme.num(_wage_bill()), UiTheme.BAD if _wage_bill() > _gold() else UiTheme.INK]],
	})


## One KPI: a big icon, the value, and a small caption under it (hidden while empty).
func _add(parent: Control, key: String, icon_name: String, caption: String, min_w: float) -> void:
	var box := PanelContainer.new()
	box.theme_type_variation = "Kpi"
	box.mouse_filter = Control.MOUSE_FILTER_STOP
	box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	parent.add_child(box)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 6)
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(hb)
	var ic := TextureRect.new()
	ic.texture = UiTheme.kpi_icon(icon_name)
	ic.custom_minimum_size = Vector2(ICON, ICON)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.pivot_offset = Vector2(ICON, ICON) / 2.0
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(ic)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", -7)
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.custom_minimum_size = Vector2(min_w, 0)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(vb)
	var v := Label.new()
	v.theme_type_variation = "Value"
	v.add_theme_font_size_override("font_size", 27)
	v.text = "-"
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(v)
	var cap := Label.new()
	cap.theme_type_variation = "Caption"
	cap.text = caption
	cap.visible = caption != ""
	cap.add_theme_font_size_override("font_size", 13)
	cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(cap)
	_items[key] = {"box": box, "value": v, "caption": cap, "icon": ic, "text": vb}


func _gold() -> int:
	var me := client.my_faction() if client else null
	return me.gold if me else 0


func _wage_bill() -> int:
	var n := 0
	if not client or not client.is_ready():
		return 0
	for c: Creature in client.state.creatures.values():
		if c.faction == client.faction:
			n += Mutators.wage_of(client.state, c) + c.owed  # QA: mutators and traits
	return n


## A number that rolls towards its new value (a fifth of a second for any change).
func _roll(key: String, target: int, delta: float) -> int:
	var shown: float = _shown.get(key, float(target))
	if absf(shown - target) < 0.5:
		shown = target
	else:
		shown = move_toward(shown, target, maxf(1.0, absf(target - shown)) * delta * 6.0 + 1.0)
	_shown[key] = shown
	return roundi(shown)


func _set_value(key: String, text: String, color := UiTheme.TEXT) -> void:
	var l: Label = _items[key]["value"]
	l.text = text
	l.add_theme_color_override("font_color", color)


## Narrow screens (a big UI scale): tighter spacing.
func set_compact(on: bool) -> void:
	var hb := get_child(0) as HBoxContainer
	hb.add_theme_constant_override("separation", 6 if on else 14)


## The small word under a value ("" hides it).
func _caption(key: String, text: String, color: Color) -> void:
	var cap: Label = _items[key]["caption"]
	if cap.text != text:
		cap.text = text
		cap.visible = text != ""
		cap.add_theme_color_override("font_color", color)


var _count_t := 0.0


func _process(delta: float) -> void:
	if not client or not client.is_ready():
		return
	var me := client.my_faction()
	if not me:
		return
	# POLISH: counting Treasury tiles walks the whole map; twice a second is plenty.
	_count_t -= delta
	if _count_t <= 0.0:
		_count_t = 0.5
		var g := client.state.grid
		var treasury := 0
		for i in g.room.size():
			if g.room[i] == Defs.Room.TREASURY and g.owner[i] == client.faction + 1:
				treasury += 1
		_cap = Defs.HEART_GOLD_CAPACITY + treasury * Defs.TREASURY_TILE_CAPACITY
	var full := me.gold >= _cap
	_set_value("gold", UiTheme.num(_roll("gold", me.gold, delta)), UiTheme.TEXT if not full else UiTheme.WARN)
	_caption("gold", "VAULT FULL" if full else "", UiTheme.WARN)
	_set_value("souls", UiTheme.num(_roll("souls", me.souls, delta)))
	_set_value("research", UiTheme.num(_roll("research", me.research, delta)))
	_set_value("craft", UiTheme.num(_roll("craft", me.craft, delta)))
	var staff := 0
	for c: Creature in client.state.creatures.values():
		if c.faction == client.faction and not Defs.creature_prop(c.kind, "worker"):
			staff += 1
	var secs := ceili(Simulation.ticks_to_payday(client.state.tick) / float(Defs.TICK_RATE))
	var soon := secs <= 15 and staff > 0
	var short := staff > 0 and _wage_bill() > me.gold
	_set_value("payday", "%d:%02d" % [secs / 60, secs % 60], UiTheme.BAD if soon and short else (UiTheme.WARN if soon else UiTheme.TEXT))
	_caption("payday", "WAGES SHORT" if short and secs <= 60 else "", UiTheme.BAD)
	# The clock rings when payday is close.
	var clock: TextureRect = _items["payday"]["icon"]
	_pulse += delta
	clock.rotation = sin(_pulse * 30.0) * 0.12 if soon else 0.0
	clock.scale = Vector2.ONE * (1.0 + (0.08 * absf(sin(_pulse * 6.0)) if soon else 0.0))
