class_name Props
extends Node3D
## Placeholder 3D props: faction hearts ("Branch Furnace") and portals.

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


func on_event(ev: Dictionary) -> void:
	if ev["t"] == GameState.Ev.TILE and _portals.has(ev["p"]):
		var ring: MeshInstance3D = _portals[ev["p"]].get_node("Ring")
		var o: int = ev["o"]
		var col: Color = client.state.factions[o].color if o >= 0 else Color(0.7, 0.3, 1.0)
		(ring.material_override as StandardMaterial3D).emission = col
		(_portals[ev["p"]].get_node("Light") as OmniLight3D).light_color = col


func _process(delta: float) -> void:
	_t += delta
	for h in _hearts:
		var core: Node3D = h.get_node("Core")
		var beat := pow(maxf(sin(_t * 2.6), 0.0), 8.0)
		core.scale = Vector3.ONE * (1.0 + beat * 0.12)
		core.position.y = 3.2 + sin(_t * 1.2) * 0.15
		h.get_node("Ring").rotation.y = _t * 0.6
		(h.get_node("Light") as OmniLight3D).light_energy = 1.6 + beat * 1.0
	for p: Node3D in _portals.values():
		p.get_node("Ring").rotation.y = _t * 1.4


func _make_heart(f: Faction) -> Node3D:
	var g := client.state.grid
	var root := Node3D.new()
	root.name = "Heart_%d" % f.id
	root.position = TerrainMesher.tile_center(g, f.heart)
	add_child(root)

	var base := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 1.3
	cyl.bottom_radius = 1.7
	cyl.height = 1.6
	base.mesh = cyl
	var stone := StandardMaterial3D.new()
	stone.albedo_color = Color(0.22, 0.14, 0.13)
	stone.roughness = 0.9
	base.material_override = stone
	base.position.y = 0.8
	root.add_child(base)

	var core := MeshInstance3D.new()
	core.name = "Core"
	var sphere := SphereMesh.new()
	sphere.radius = 0.9
	sphere.height = 1.8
	core.mesh = sphere
	var glow := StandardMaterial3D.new()
	glow.albedo_color = f.color
	glow.emission_enabled = true
	glow.emission = f.color.lerp(Color(1.0, 0.6, 0.2), 0.3)
	glow.emission_energy_multiplier = 1.0
	core.material_override = glow
	root.add_child(core)

	var ring := MeshInstance3D.new()
	ring.name = "Ring"
	var torus := TorusMesh.new()
	torus.inner_radius = 1.4
	torus.outer_radius = 1.6
	ring.mesh = torus
	var brass := StandardMaterial3D.new()
	brass.albedo_color = Color(0.75, 0.55, 0.25)
	brass.metallic = 0.8
	brass.roughness = 0.35
	ring.material_override = brass
	ring.position.y = 3.2
	ring.rotation.x = 0.4
	root.add_child(ring)

	var light := OmniLight3D.new()
	light.name = "Light"
	light.light_color = f.color.lerp(Color(1.0, 0.75, 0.55), 0.8)
	light.light_energy = 1.6
	light.omni_range = 14.0
	light.shadow_enabled = true
	light.position.y = 3.4
	root.add_child(light)
	return root


func _make_portal(p: Vector2i) -> Node3D:
	var g := client.state.grid
	var root := Node3D.new()
	root.name = "Portal_%d_%d" % [p.x, p.y]
	root.position = TerrainMesher.tile_center(g, p)
	add_child(root)
	var ring := MeshInstance3D.new()
	ring.name = "Ring"
	var torus := TorusMesh.new()
	torus.inner_radius = 1.5
	torus.outer_radius = 1.75
	ring.mesh = torus
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.2, 0.1, 0.25)
	mat.emission_enabled = true
	mat.emission = Color(0.7, 0.3, 1.0)
	mat.emission_energy_multiplier = 2.5
	ring.material_override = mat
	ring.position.y = 2.2
	ring.rotation.x = PI / 2
	root.add_child(ring)
	var light := OmniLight3D.new()
	light.name = "Light"
	light.light_color = Color(0.7, 0.3, 1.0)
	light.light_energy = 3.0
	light.omni_range = 14.0
	light.position.y = 2.0
	root.add_child(light)
	return root
