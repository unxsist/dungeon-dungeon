class_name FightReadout
extends Control
## COMBAT: who is winning, at a glance. A small readout floats over every fight on screen (the
## melee clusters CombatFeel finds): your N vs their M, with a tug-of-war bar of the two sides'
## total HP in their colours, and who you are fighting. Fights you aren't in show the two biggest
## sides. Built from UiTheme variations only (HELLOS restyles it); the side colours are the keepers'.
## Mounted by Hud.setup (mount()); the fights' alerts and minimap pings come from Hud's own
## "fight" alerts.

## At most this many readouts at once (the fights nearest the screen centre win).
const MAX_SHOWN := 4
## World units above the fight's centre the readout hangs.
const LIFT := 7.5
const REFRESH := 0.2

var client: Client
var hud: Control
var _cards: Array[Dictionary] = []
var _t := 0.0
var _fights: Array[Dictionary] = []


static func mount(h: Control) -> FightReadout:
	var r := FightReadout.new()
	r.name = "FightReadout"
	r.client = h.get("client")
	r.hud = h
	h.add_child(r)
	var alerts: Node = h.get("alerts")
	if alerts:
		h.move_child(r, alerts.get_index())  # under the alerts, the tooltip and the menus
	return r


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for n in MAX_SHOWN:
		_cards.append(_make_card())


func _make_card() -> Dictionary:
	var panel := PanelContainer.new()
	panel.theme_type_variation = "PanelDark"
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.visible = false
	add_child(panel)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 2)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(vb)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(row)
	var left := Label.new()
	left.theme_type_variation = "Value"
	left.add_theme_font_size_override("font_size", 27)
	left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(left)
	var bar := TugBar.new()
	bar.custom_minimum_size = Vector2(150, 24)
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(bar)
	var right := Label.new()
	right.theme_type_variation = "Value"
	right.add_theme_font_size_override("font_size", 27)
	right.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(right)
	var cap := Label.new()
	cap.theme_type_variation = "Caption"
	cap.add_theme_font_size_override("font_size", 13)
	cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(cap)
	return {"panel": panel, "left": left, "right": right, "bar": bar, "cap": cap, "key": -1}


func _camera() -> Camera3D:
	var hand: Variant = hud.get("hand") if hud else null
	if hand is HandController and (hand as HandController).rig:
		return (hand as HandController).rig.camera
	return get_viewport().get_camera_3d()


func _process(delta: float) -> void:
	if not client or not client.is_ready() or not is_visible_in_tree():
		return
	_t -= delta
	if _t <= 0.0:
		_t = REFRESH
		var feel := get_tree().get_first_node_in_group("combat_feel") as CombatFeel
		_fights = feel.fights if feel else CombatFeel.find_fights(client.state, null)
	var cam := _camera()
	if not cam:
		return
	var st := client.state
	var g := st.grid
	var to_local := get_global_transform_with_canvas().affine_inverse()
	var vp_rect := cam.get_viewport().get_visible_rect()
	var area := Rect2(Vector2(0, 110), size - Vector2(0, 360))
	var centre := size * 0.5
	var shown: Array = []
	for fight in _fights:
		var at: Vector2 = fight["at"]
		var tile := Vector2i(roundi(at.x), roundi(at.y))
		if not g.in_bounds(tile):
			continue
		var world := Vector3((at.x + 0.5) * Defs.TILE_SIZE, TerrainMesher.tile_center(g, tile).y + LIFT, (at.y + 0.5) * Defs.TILE_SIZE)
		if cam.is_position_behind(world):
			continue
		var screen := cam.unproject_position(world)
		var p := to_local * screen
		if not vp_rect.has_point(screen) or not area.has_point(p):
			continue
		shown.append([p.distance_squared_to(centre), p, fight])
	shown.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
	for i in _cards.size():
		var c: Dictionary = _cards[i]
		var panel: PanelContainer = c["panel"]
		if i >= shown.size():
			panel.visible = false
			continue
		var fight: Dictionary = shown[i][2]
		_fill(c, fight)
		panel.visible = true
		panel.reset_size()
		var p: Vector2 = shown[i][1] - Vector2(panel.size.x * 0.5, panel.size.y)
		p.x = clampf(p.x, 8.0, size.x - panel.size.x - 8.0)
		p.y = maxf(p.y, Hud.TOP_H + 10.0)  # never over the top bar
		panel.position = p.round()


func _fill(c: Dictionary, fight: Dictionary) -> void:
	var st := client.state
	var me := client.faction
	var two := CombatFeel.two_sides(fight, me)
	var a: Dictionary = fight["sides"][two[0]]
	var b: Dictionary = fight["sides"][two[1]]
	(c["left"] as Label).text = str(int(a["n"]))
	(c["right"] as Label).text = str(int(b["n"]))
	var bar: TugBar = c["bar"]
	bar.col_a = CombatFeel.side_color(two[0], st)
	bar.col_b = CombatFeel.side_color(two[1], st)
	var total := maxf(1.0, float(a["hp"]) + float(b["hp"]))
	bar.target = float(a["hp"]) / total
	if int(c["key"]) != int(fight["key"]):
		c["key"] = fight["key"]
		bar.share = bar.target
	var cap := "%s vs %s" % [side_name(two[0], st, me), side_name(two[1], st, me)]
	if (fight["sides"] as Dictionary).size() > 2:
		cap += " +%d" % ((fight["sides"] as Dictionary).size() - 2)
	(c["cap"] as Label).text = cap


## What a side is called in a readout: "You", a rival (by its persona's name when it has one), "Audit".
static func side_name(side: int, st: GameState, me: int) -> String:
	if side == me:
		return "You"
	if side >= 0 and side < st.factions.size():
		var fac := st.factions[side]
		return Rivals.display(fac.persona).split(" ")[0] if fac.persona != "" else fac.display_name
	if side == Defs.NEUTRAL:
		return "Ex-staff"
	return "Audit"


## The tug-of-war: side A's share of the fight's HP from the left in A's colour, the rest in B's,
## sliding as the fight turns. Ink outline and notch from UiTheme.
class TugBar extends Control:
	var col_a := Color.WHITE
	var col_b := Color.WHITE
	var share := 0.5
	var target := 0.5

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _process(delta: float) -> void:
		var s := lerpf(share, target, clampf(delta * 6.0, 0.0, 1.0))
		if absf(s - share) > 0.0005:
			share = s
			queue_redraw()

	## The painted meter's groove, each side's glossy fill in its colour, the brass knob at the line.
	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		draw_style_box(UiTheme.paint("hud_meter", Vector4.ZERO), r)
		var inner := r.grow(-4.0)
		var cut := roundf(inner.size.x * clampf(share, 0.0, 1.0))
		if cut > 0.0:
			draw_style_box(UiTheme.paint("hud_meter_fill", Vector4.ZERO, col_a), Rect2(inner.position, Vector2(cut, inner.size.y)))
		if inner.size.x - cut > 0.0:
			draw_style_box(UiTheme.paint("hud_meter_fill", Vector4.ZERO, col_b), Rect2(inner.position + Vector2(cut, 0), Vector2(inner.size.x - cut, inner.size.y)))
		var knob := UiTheme.paint_tex("knob")
		if knob:
			var k := r.size.y + 4.0
			draw_texture_rect(knob, Rect2(Vector2(inner.position.x + cut - k * 0.5, (r.size.y - k) * 0.5), Vector2(k, k)), false)
