class_name WarningsStrip
extends VBoxContainer
## Small paper chips for the problems going on right now (the Boss under attack, intruders,
## a full Lair, no snacks, not enough gold for payday, strikes, knocked-out staff, a full
## treasury). Each chip says where: click it to jump there. compute() is static for tests.

signal jump(tile: Vector2i)

const REFRESH_SEC := 0.5
## The Boss counts as under attack this long after his HP last dropped.
const BOSS_HIT_SEC := 6.0
## Warn about payday this many seconds ahead when the gold won't cover it.
const PAYDAY_WARN_SEC := 60

var client: Client
var tooltip: UiTooltip
var _chips: Dictionary = {}  # key -> Button
var _timer := 0.0
var _last_hp := -1
var _hit_at := -100.0


func setup(c: Client, tip: UiTooltip) -> void:
	client = c
	tooltip = tip


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", 4)


func _process(delta: float) -> void:
	if not client or not client.is_ready():
		return
	var me := client.my_faction()
	var now := Time.get_ticks_msec() / 1000.0
	if me:
		if _last_hp >= 0 and me.heart_hp < _last_hp:
			_hit_at = now
		_last_hp = me.heart_hp
	_timer -= delta
	if _timer > 0.0:
		return
	_timer = REFRESH_SEC
	var list := compute(client, now - _hit_at < BOSS_HIT_SEC)
	var seen := {}
	for i in list.size():
		var w: Dictionary = list[i]
		seen[w["key"]] = true
		var b: Button = _chips.get(w["key"])
		if not b:
			b = _make_chip(w["key"])
		b.text = w["text"]
		b.icon = UiTheme.icon(w["icon"])
		b.set_meta("info", w)
		move_child(b, i)
	for key: String in _chips.keys():
		if not seen.has(key):
			(_chips[key] as Node).queue_free()
			_chips.erase(key)


func _make_chip(key: String) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_constant_override("icon_max_width", 30)
	b.add_theme_constant_override("h_separation", 8)
	b.add_theme_font_override("font", UiTheme.font(600))
	b.add_theme_font_size_override("font_size", 17)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var bad := key in ["boss", "intruders"]
	for state in ["normal", "hover", "pressed"]:
		var sb := UiTheme.flat(UiTheme.PAPER if state != "hover" else UiTheme.CREAM, UiTheme.INK, 2, 8, Vector4(8, 3, 14, 3))
		sb.shadow_color = Color(0, 0, 0, 0.3)
		sb.shadow_size = 3
		sb.shadow_offset = Vector2(1, 2)
		sb.border_width_left = 6
		sb.border_color = UiTheme.BAD if bad else Color("e08a1e")
		b.add_theme_stylebox_override(state, sb)
	for col in ["font_color", "font_hover_color", "font_pressed_color"]:
		b.add_theme_color_override(col, UiTheme.BAD if bad else UiTheme.INK)
	b.pressed.connect(func() -> void:
		var w: Dictionary = b.get_meta("info", {})
		if w.has("at") and (w["at"] as Vector2i).x >= 0:
			jump.emit(w["at"]))
	if tooltip:
		tooltip.attach(b, func() -> Dictionary:
			var w: Dictionary = b.get_meta("info", {})
			return {"title": w.get("text", ""), "icon": UiTheme.icon(w.get("icon", "warning")), "body": w.get("tip", ""),
				"hint": "Click to go there."})
	add_child(b)
	_chips[key] = b
	return b


## The warnings for the client's keeper, most urgent first:
## [{key, icon, text, tip, at: Vector2i}]. boss_hit: his HP dropped a moment ago.
static func compute(client: Client, boss_hit: bool = false) -> Array:
	var out: Array = []
	var st := client.state
	var me := client.my_faction()
	if not me or not me.alive:
		return out
	var f := client.faction
	var g := st.grid
	if boss_hit:
		out.append({"key": "boss", "icon": "boss_hit", "text": "The Boss is under attack!",
			"tip": "Something is hitting the Boss (%d%% HP). Grab your fighters and drop them next to his desk." % (100 * me.heart_hp / Defs.HEART_HP),
			"at": me.heart})
	var intruders: Array[Creature] = []
	var down: Array[Creature] = []
	var strikers: Array[Creature] = []
	for c: Creature in st.creatures.values():
		if c.faction != f:
			if c.state != Defs.CState.HELD and c.state != Defs.CState.DOWN and g.in_bounds(c.tile) and g.is_owned_by(c.tile, f):
				intruders.append(c)
		elif c.state == Defs.CState.DOWN:
			down.append(c)
		elif c.state == Defs.CState.STRIKE:
			strikers.append(c)
	if not intruders.is_empty():
		out.append({"key": "intruders", "icon": "fight", "text": "%d intruder%s" % [intruders.size(), "" if intruders.size() == 1 else "s"],
			"tip": "Enemies are inside your territory. Drop fighters on them, or set traps in their way.",
			"at": intruders[0].tile})
	if not down.is_empty():
		out.append({"key": "down", "icon": "foe", "text": "%d knocked out" % down.size(),
			"tip": "Knocked-out staff lie where they fell until they get up. Enemies can finish them off: pick them up and drop them somewhere safe, or cast a Sick Day.",
			"at": down[0].tile})
	var staff := RoomInfo.recruits(st, f)
	var lair := RoomInfo.tiles_of(g, f, Defs.Room.LAIR)
	var homeless := RoomInfo.bedless(st, f)
	if not staff.is_empty() and (homeless > 0 or staff.size() >= mini(lair.size(), Defs.MAX_RECRUITS)):
		out.append({"key": "lair", "icon": "bed_full",
			"text": "Lair full" if homeless == 0 else "%d without a bed" % homeless,
			"tip": "Every Lair tile is one bed and one recruit. Staff without a bed sleep on the floor and get grumpy, and the portal lets nobody new in. Build more Lair tiles.",
			"at": g.pos(lair[0]) if not lair.is_empty() else me.heart})
	if not staff.is_empty():
		var breakroom := RoomInfo.tiles_of(g, f, Defs.Room.BREAK_ROOM)
		var snacks := 0
		for i in breakroom:
			snacks += g.room_val[i]
		var hungry := 0
		for c in staff:
			if c.food < Defs.FOOD_LOW:
				hungry += 1
		if breakroom.is_empty() or (snacks == 0 and hungry > 0):
			out.append({"key": "snacks", "icon": "no_snacks", "text": "No Break Room" if breakroom.is_empty() else "Out of snacks",
				"tip": "Hungry staff lose mood fast. Each Break Room tile holds %d snacks and restocks slowly: a bigger Break Room feeds more staff." % Defs.SNACKS_PER_TILE,
				"at": g.pos(breakroom[0]) if not breakroom.is_empty() else me.heart})
	var bill := 0
	for c in staff:
		bill += int(Defs.cprop(c.kind, "wage", 0)) + c.owed
	var secs := ceili(Simulation.ticks_to_payday(st.tick) / float(Defs.TICK_RATE))
	if bill > me.gold and secs <= PAYDAY_WARN_SEC:
		out.append({"key": "payday", "icon": "broke", "text": "Payday in %d s: %s gold short" % [secs, UiTheme.num(bill - me.gold)],
			"tip": "The wage bill is %s gold and you have %s. Unpaid staff sulk, strike and quit. Dig gold!" % [UiTheme.num(bill), UiTheme.num(me.gold)],
			"at": me.heart})
	if not strikers.is_empty():
		out.append({"key": "strike", "icon": "strike", "text": "%d on strike" % strikers.size(),
			"tip": "Unpaid staff stop working until they get their wages.", "at": strikers[0].tile})
	var cap := Defs.HEART_GOLD_CAPACITY + RoomInfo.tiles_of(g, f, Defs.Room.TREASURY).size() * Defs.TREASURY_TILE_CAPACITY
	if me.gold >= cap:
		var t := RoomInfo.tiles_of(g, f, Defs.Room.TREASURY)
		out.append({"key": "treasury", "icon": "gold", "text": "Treasury full",
			"tip": "Imps can't bring more gold home. Build more Treasury tiles.", "at": g.pos(t[0]) if not t.is_empty() else me.heart})
	return out
