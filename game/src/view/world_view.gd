class_name WorldView
extends Node3D
## Root of the 3D presentation. Reads the client mirror, never the host.

var client: Client
var terrain: TerrainView
var creatures: CreatureLayer
var fx: FxLayer
var props: Props
var room_decor: RoomDecor
var traps: TrapsView
## Last seen room type per tile, so snack/bed changes don't rebuild terrain.
var _room_cache := PackedByteArray()
var rig: CameraRig
var hand: HandController


func _ready() -> void:
	_build_environment()
	terrain = TerrainView.new()
	terrain.name = "Terrain"
	add_child(terrain)
	props = Props.new()
	props.name = "Props"
	add_child(props)
	room_decor = RoomDecor.new()
	room_decor.name = "RoomDecor"
	add_child(room_decor)
	creatures = CreatureLayer.new()
	creatures.name = "Creatures"
	add_child(creatures)
	traps = TrapsView.new()
	traps.name = "Traps"
	add_child(traps)
	fx = FxLayer.new()
	fx.name = "Fx"
	add_child(fx)
	rig = CameraRig.new()
	rig.name = "CameraRig"
	add_child(rig)
	fx.rig = rig  # big hits shake the camera
	hand = HandController.new()
	hand.name = "Hand"
	add_child(hand)
	add_child(AudioDirector.new())
	add_child(DramaView.new())  # DRAMA: office fires, resignation letters, career FX


func bind(c: Client) -> void:
	client = c
	client.snapshot_loaded.connect(_on_snapshot)
	client.events_applied.connect(_on_events)


func _on_snapshot() -> void:
	var s := client.state
	var me := client.my_faction()
	# POLISH: the terrain streams in around where the camera starts (no freeze on load or join).
	terrain.setup(s.grid, client.faction, s.factions, me.heart if me else Vector2i(s.grid.width / 2, s.grid.height / 2))
	terrain.bind_client(client)  # fog of war and points of interest (Explore)
	props.setup(client)
	room_decor.setup(client)
	_room_cache = s.grid.room.duplicate()
	creatures.setup(client)
	creatures.decor = room_decor
	fx.setup(client, creatures)
	traps.setup(client, creatures)
	rig.setup(s.grid)
	hand.setup(client, rig, creatures)
	hand.traps_view = traps
	var focus := Vector2i(s.grid.width / 2, s.grid.height / 2)
	if me:
		focus = me.heart
	rig.focus(TerrainMesher.tile_center(s.grid, focus) + Vector3(0, 0, 6), true)
	# Dev: --overlay-demo lines up staff, rivals and heroes showing the creature overlays.
	# (Session is looked up by path: the test runners compile this before autoloads exist.)
	var session := get_node_or_null("/root/Session")
	if "--overlay-demo" in OS.get_cmdline_user_args() and session and session.host and not has_node("OverlayDemo"):
		OverlayDemo.start(self, session.host.sim, client.faction)


func _on_events(events: Array) -> void:
	for ev in events:
		match ev["t"]:
			GameState.Ev.TILE, GameState.Ev.MARK:
				terrain.mark_dirty(ev["p"], ev["t"] == GameState.Ev.MARK)  # POLISH: a mark re-meshes one tile
				props.on_event(ev)
				if ev["t"] == GameState.Ev.TILE:
					_sync_room(ev["p"])
			GameState.Ev.ROOM:
				_sync_room(ev["p"])
			GameState.Ev.SPAWN, GameState.Ev.DESPAWN:
				creatures.on_event(ev)
			GameState.Ev.FX:
				creatures.on_event(ev)
				fx.on_event(ev)


func _sync_room(p: Vector2i) -> void:
	var g := client.state.grid
	var i := g.idx(p)
	if _room_cache[i] != g.room[i]:
		_room_cache[i] = g.room[i]
		terrain.mark_dirty(p)
	room_decor.refresh_tile(p)


func _build_environment() -> void:
	# Tuned for the Compatibility renderer (no SSAO: occlusion is baked into the terrain).
	# Warm key light, cool violet ambient so shadows read as shadows, not as more red.
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.05, 0.025, 0.03)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.56, 0.52, 0.66)
	env.ambient_light_energy = 0.5
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.05
	env.glow_enabled = true
	env.glow_intensity = 0.55
	env.glow_strength = 1.0
	env.glow_bloom = 0.02
	env.glow_hdr_threshold = 1.0
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	env.fog_enabled = true
	env.fog_light_color = Color(0.12, 0.06, 0.08)
	env.fog_density = 0.0025
	env.fog_sky_affect = 0.0
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.05
	env.adjustment_contrast = 1.06
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.light_color = Color(1.0, 0.9, 0.8)
	sun.light_energy = 0.95
	sun.rotation = Vector3(deg_to_rad(-58), deg_to_rad(28), 0)
	sun.shadow_enabled = true
	sun.shadow_opacity = 0.75
	sun.directional_shadow_max_distance = 140.0
	add_child(sun)
