class_name Props
extends Node3D
## Landmarks as 3D models (assets/models): faction hearts ("Branch Furnace"), portals and
## the heroes' Pearly Gates.
## The heart's logo plaque and a claimed portal's energy take the owner's colour.

const HEART_SCALE := 1.35
const PORTAL_SCALE := 1.2
const GATE_SCALE := 1.1
const NEUTRAL := Color(0.7, 0.3, 1.0)

var client: Client
var _hearts: Array[Node3D] = []
var _portals: Dictionary = {}  # Vector2i -> Node3D
var _t := 0.0


func setup(c: Client) -> void:
	client = c
	for n in get_children():
		n.queue_free()
	_hearts.clear()
	_portals.clear()
	var g := client.state.grid
	for f in client.state.factions:
		_hearts.append(_make_heart(f))
	for i in g.kind.size():
		if g.kind[i] == Defs.Tile.PORTAL:
			var p := g.pos(i)
			_portals[p] = _make_portal(p)
			_color_portal(p, g.get_owner(p))
		elif g.kind[i] == Defs.Tile.GATE:
			_make_gate(g.pos(i))


func on_event(ev: Dictionary) -> void:
	if ev["t"] == GameState.Ev.TILE and _portals.has(ev["p"]):
		_color_portal(ev["p"], ev["o"])


func _color_portal(p: Vector2i, o: int) -> void:
	var col: Color = client.state.factions[o].color if o >= 0 else NEUTRAL
	var root: Node3D = _portals[p]
	(root.get_node("Light") as OmniLight3D).light_color = col
	Models.tint(root.get_node("Model"), "portal_glow", col.darkened(0.2), 1.1)


func _process(delta: float) -> void:
	_t += delta
	for n in _hearts.size():
		var h := _hearts[n]
		var fac := client.state.factions[n]
		# A closed branch's furnace goes cold.
		var alive := fac.alive
		var beat := pow(maxf(sin(_t * 2.6), 0.0), 8.0) if alive else 0.0
		var model: Node3D = h.get_node("Model")
		model.scale = Vector3(1.0 + beat * 0.04, 1.0 + beat * 0.07, 1.0 + beat * 0.04) * HEART_SCALE
		(h.get_node("Light") as OmniLight3D).light_energy = (1.8 + beat * 1.4) if alive else 0.15
		if not alive and not h.has_meta("cold"):
			h.set_meta("cold", true)
			Models.set_glow(model, "glow", 0.0)


func _make_heart(f: Faction) -> Node3D:
	var root := Node3D.new()
	root.name = "Heart_%d" % f.id
	root.position = TerrainMesher.tile_center(client.state.grid, f.heart)
	add_child(root)
	var model := Models.instance("heart")
	model.name = "Model"
	model.scale = Vector3.ONE * HEART_SCALE
	Models.tint(model, "faction", f.color, 2.0)
	root.add_child(model)
	var light := OmniLight3D.new()
	light.name = "Light"
	light.light_color = Color(1.0, 0.55, 0.2)
	light.light_energy = 1.8
	light.omni_range = 14.0
	light.shadow_enabled = true
	light.position = Vector3(0, 1.4, 1.8)
	root.add_child(light)
	return root


func _make_portal(p: Vector2i) -> Node3D:
	var root := Node3D.new()
	root.name = "Portal_%d_%d" % [p.x, p.y]
	root.position = TerrainMesher.tile_center(client.state.grid, p)
	add_child(root)
	var model := Models.instance("portal")
	model.name = "Model"
	model.scale = Vector3.ONE * PORTAL_SCALE
	root.add_child(model)
	var light := OmniLight3D.new()
	light.name = "Light"
	light.light_color = NEUTRAL
	light.light_energy = 3.0
	light.omni_range = 14.0
	light.position = Vector3(0, 2.0, 1.2)
	root.add_child(light)
	return root


func _make_gate(p: Vector2i) -> void:
	var root := Node3D.new()
	root.name = "Gate_%d_%d" % [p.x, p.y]
	root.position = TerrainMesher.tile_center(client.state.grid, p)
	add_child(root)
	var model := Models.instance("pearly_gate")
	model.scale = Vector3.ONE * GATE_SCALE
	root.add_child(model)
	var light := OmniLight3D.new()
	light.light_color = Color(0.85, 0.92, 1.0)
	light.light_energy = 1.4
	light.omni_range = 10.0
	light.position = Vector3(0, 2.5, 1.6)
	root.add_child(light)
