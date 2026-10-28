class_name AlertLayer
extends Control
## Where the trouble is: fights, intruders, raids and Boss attacks (from Client.alert and from
## combat FX in your territory) get an arrow on the screen edge when they are off-screen, and a
## pulsing ring when they are on it. Click an arrow to go there. Alerts expire after LIFE_SEC
## unless something happens there again; nearby alerts of the same kind merge.

signal jump(tile: Vector2i)
## A new alert (or an old one flaring up again), for minimap pings.
signal pinged(tile: Vector2i, color: Color)

const LIFE_SEC := 7.0
const MERGE_TILES := 5
## Seconds between pings for the same alert.
const PING_SEC := 2.0
const ARROW_PX := 76.0
const BADGE_R := 30.0
## Arrows stay inside this margin (left, top, right, bottom), clear of the HUD's top capsules, info
## line and bottom clusters (the default; the Hud sets edge_margin from its layout).
const EDGE_MARGIN := Vector4(56, 140, 56, 330)
## Alert kinds: colour and icon. Keys are narrator keys where there is one.
const KINDS := {
	"heart": [Color("ff4d5e"), "boss_hit"],
	"raided": [Color("ff4d5e"), "raid"],
	"fight": [Color("f5a524"), "fight"],
	"intruders": [Color("ff6a47"), "fight"],
	"down": [Color("f5b82e"), "foe"],
	"wave": [Color("62c8ea"), "audit"],
}

var edge_margin := EDGE_MARGIN
var camera: Camera3D
var grid: Grid
## {tile, key, until, pinged, button}
var alerts: Array = []


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


## Raise (or refresh) an alert of a kind at a tile.
func raise(tile: Vector2i, key: String) -> void:
	if not KINDS.has(key):
		key = "fight"
	var now := Time.get_ticks_msec() / 1000.0
	for a: Dictionary in alerts:
		if a["key"] == key and (a["tile"] as Vector2i).distance_to(tile) <= MERGE_TILES:
			a["tile"] = tile
			a["until"] = now + LIFE_SEC
			if now - float(a["pinged"]) >= PING_SEC:
				a["pinged"] = now
				pinged.emit(tile, KINDS[key][0])
			return
	var b := TextureButton.new()
	b.texture_normal = UiTheme.icon("arrow")
	b.ignore_texture_size = true
	b.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
	b.size = Vector2(ARROW_PX, ARROW_PX)
	b.pivot_offset = b.size / 2.0
	b.focus_mode = Control.FOCUS_NONE
	b.modulate = KINDS[key][0].lerp(Color.WHITE, 0.35)
	var ic := TextureRect.new()
	ic.texture = UiTheme.icon(KINDS[key][1])
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.size = Vector2(46, 46)
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# The icon sits on top of the arrow and doesn't turn with it (set in _process).
	add_child(b)
	add_child(ic)
	var a := {"tile": tile, "key": key, "until": now + LIFE_SEC, "pinged": now, "button": b, "icon": ic}
	b.pressed.connect(func() -> void: jump.emit(a["tile"]))
	alerts.append(a)
	pinged.emit(tile, KINDS[key][0])


func clear() -> void:
	for a: Dictionary in alerts:
		(a["button"] as Node).queue_free()
		(a["icon"] as Node).queue_free()
	alerts.clear()


func _process(_delta: float) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	for a: Dictionary in alerts.duplicate():
		if now > float(a["until"]):
			(a["button"] as Node).queue_free()
			(a["icon"] as Node).queue_free()
			alerts.erase(a)
	if not camera or not grid or not is_inside_tree():
		return

	var vp_rect := camera.get_viewport().get_visible_rect()
	var to_local := get_global_transform_with_canvas().affine_inverse()
	var area := Rect2(Vector2.ZERO, size)
	var m := edge_margin
	var inner := Rect2(area.position + Vector2(m.x, m.y), area.size - Vector2(m.x + m.z, m.y + m.w))
	var centre := inner.get_center()
	for a: Dictionary in alerts:
		var b: TextureButton = a["button"]
		var ic: TextureRect = a["icon"]
		var world := TerrainMesher.tile_center(grid, a["tile"]) + Vector3(0, 1.0, 0)
		var behind := camera.is_position_behind(world)
		var screen := camera.unproject_position(world)
		var p := to_local * screen
		if behind:
			p = centre + (centre - p) * 1000.0
		var on_screen := not behind and vp_rect.has_point(screen) and area.grow(-8).has_point(p)
		a["on_screen"] = on_screen
		a["at"] = p
		b.visible = not on_screen
		ic.visible = not on_screen
		if on_screen:
			continue
		# Clamp onto the edge along the line from the centre.
		var d := p - centre
		var k := 1.0
		if absf(d.x) > 0.001:
			k = minf(k, (inner.size.x * 0.5) / absf(d.x))
		if absf(d.y) > 0.001:
			k = minf(k, (inner.size.y * 0.5) / absf(d.y))
		var at := centre + d * k
		var pulse := 1.0 + 0.1 * sin(now * 7.0)
		b.position = at - b.size / 2.0
		b.rotation = d.angle()
		b.scale = Vector2.ONE * pulse
		# The badge with the icon trails the arrow, towards the screen centre.
		a["badge"] = at - d.normalized() * (ARROW_PX * 0.5 + BADGE_R - 4.0)
		ic.position = a["badge"] - ic.size / 2.0

	queue_redraw()


func _draw() -> void:
	var now := Time.get_ticks_msec() / 1000.0
	for a: Dictionary in alerts:
		if not a.get("on_screen", false):
			if a.has("badge"):
				var c: Vector2 = a["badge"]
				# A brass-rimmed lacquer badge (amber for the milder alerts).
				draw_circle(c + Vector2(0, 3), BADGE_R + 3.0, Color(0, 0, 0, 0.25))
				var col: Color = KINDS[a["key"]][0]
				var tex := UiTheme.paint_tex("badge_round_warn" if col.h > 0.07 and col.h < 0.2 else "badge_round")
				var r := BADGE_R + 4.0
				draw_texture_rect(tex, Rect2(c - Vector2(r, r), Vector2(r, r) * 2.0), false)
			continue
		var col: Color = KINDS[a["key"]][0]
		var t := fmod(now * 1.2, 1.0)
		var at: Vector2 = a["at"]
		draw_arc(at, 22.0 + 30.0 * t, 0.0, TAU, 40, Color(col, 0.9 * (1.0 - t)), 5.0, true)
		draw_arc(at, 20.0, 0.0, TAU, 32, Color(UiTheme.BG, 0.6), 6.0, true)
		draw_arc(at, 20.0, 0.0, TAU, 32, col, 3.0, true)
