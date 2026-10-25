class_name FxLayer
extends Node3D
## Cosmetic one-shot effects driven by FX events.

var client: Client
var creatures: CreatureLayer
var _coin_tex: Texture2D
var _star_tex: Texture2D
var _slap_tex: Texture2D


func setup(c: Client, creature_layer: CreatureLayer) -> void:
	client = c
	creatures = creature_layer
	_coin_tex = load("res://assets/fx/coin.svg")
	_star_tex = load("res://assets/fx/star.svg")
	_slap_tex = load("res://assets/fx/slap.svg")


func on_event(ev: Dictionary) -> void:
	if ev["t"] != GameState.Ev.FX:
		return
	var g := client.state.grid
	var p: Vector2i = ev.get("p", Vector2i(-1, -1))
	if not g.in_bounds(p):
		return
	var at := TerrainMesher.tile_center(g, p)
	match ev["fx"]:
		"hit":
			var cr := client.state.get_creature(ev.get("id", -1))
			var from := TerrainMesher.tile_center(g, cr.tile) if cr else at
			var face := from.lerp(at, 0.5) + Vector3(0, 1.2, 0)
			var gold := g.get_kind(p) == Defs.Tile.GOLD
			_burst(face, Color(0.55, 0.32, 0.2), 8, 0.18, 3.0, 0.5)
			if gold:
				_burst(face, Color(1.0, 0.8, 0.25), 5, 0.12, 4.0, 0.6, true)
		"dug":
			_burst(at + Vector3(0, 1.5, 0), Color(0.5, 0.3, 0.2), 30, 0.32, 5.0, 0.9)
		"claim":
			var f: int = ev.get("f", 0)
			var col: Color = client.state.factions[f].color if f < client.state.factions.size() else Color.WHITE
			_burst(at + Vector3(0, 0.2, 0), col.lightened(0.3), 16, 0.12, 3.0, 0.8, true)
		"coins":
			_textured_burst(at + Vector3(0, 1.5, 0), _coin_tex, 12, 0.35, 5.0, 1.0)
		"summon":
			_burst(at + Vector3(0, 0.6, 0), Color(0.9, 0.3, 1.0), 40, 0.2, 4.0, 0.8, true)
		"portal_spawn":
			_burst(at + Vector3(0, 1.0, 0), Color(0.75, 0.35, 1.0), 70, 0.25, 6.0, 1.1, true)
			_burst(at + Vector3(0, 0.3, 0), Color(1.0, 0.6, 0.2), 30, 0.18, 3.0, 0.8, true)
		"build":
			var r: int = ev.get("r", Defs.Room.TREASURY)
			_burst(at + Vector3(0, 0.5, 0), Defs.room_prop(r, "color"), 40, 0.18, 4.0, 0.9, true)
		"eat":
			_burst(at + Vector3(0, 0.8, 0), Color(1.0, 0.65, 0.3), 10, 0.1, 2.0, 0.6)
		"reinforce":
			_burst(at + Vector3(0, 1.5, 0), Color(0.7, 0.68, 0.65), 18, 0.2, 3.0, 0.7)
		"drop":
			_burst(at + Vector3(0, 0.1, 0), Color(0.6, 0.45, 0.35), 14, 0.2, 2.5, 0.5)
		"slap":
			var puppet := creatures.get_puppet(ev.get("id", -1))
			var pos := puppet.global_position if puppet else at
			_pop(pos + Vector3(0, 1.4, 0), _slap_tex, 0.9)
			_textured_burst(pos + Vector3(0, 1.4, 0), _star_tex, 6, 0.2, 4.0, 0.6)


func _burst(at: Vector3, color: Color, amount: int, size: float, speed: float, life: float,
		glow: bool = false) -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 0.95
	p.amount = amount
	p.lifetime = life
	p.direction = Vector3.UP
	p.spread = 70.0
	p.initial_velocity_min = speed * 0.5
	p.initial_velocity_max = speed
	p.gravity = Vector3(0, -9.0, 0)
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.2
	var mesh := QuadMesh.new()
	mesh.size = Vector2(size, size)
	var mat := StandardMaterial3D.new()
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.albedo_color = color
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if glow:
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_energy_multiplier = 2.0
	mesh.material = mat
	p.mesh = mesh
	p.position = at
	add_child(p)
	p.emitting = true
	get_tree().create_timer(life + 0.2).timeout.connect(p.queue_free)


func _textured_burst(at: Vector3, tex: Texture2D, amount: int, size: float, speed: float, life: float) -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 0.9
	p.amount = amount
	p.lifetime = life
	p.direction = Vector3.UP
	p.spread = 50.0
	p.initial_velocity_min = speed * 0.6
	p.initial_velocity_max = speed
	p.gravity = Vector3(0, -12.0, 0)
	var mesh := QuadMesh.new()
	mesh.size = Vector2(size, size)
	var mat := StandardMaterial3D.new()
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.albedo_texture = tex
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mesh.material = mat
	p.mesh = mesh
	p.position = at
	add_child(p)
	p.emitting = true
	get_tree().create_timer(life + 0.2).timeout.connect(p.queue_free)


## A sprite that pops in and fades (comic "SLAP!").
func _pop(at: Vector3, tex: Texture2D, life: float) -> void:
	var s := Sprite3D.new()
	s.texture = tex
	s.pixel_size = 0.008
	s.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	s.shaded = false
	s.no_depth_test = true
	s.position = at
	s.scale = Vector3.ONE * 0.2
	add_child(s)
	var tw := create_tween()
	tw.tween_property(s, "scale", Vector3.ONE * 1.2, 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(s, "modulate:a", 0.0, life)
	tw.tween_callback(s.queue_free)
