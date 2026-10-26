extends Node
## Entry point: builds the view, creates the client, then starts a session
## (single player by default; see Session for --host / --join).
##
## Dev flags (after `--`):
##   --demo                 mark a dig area around the heart on start
##   --screenshot=PATH      render offscreen at --shot-size (default 1600x900), save after
##                          --shot-delay seconds (default 6) and quit. With --shots=N, saves
##                          N frames --shot-interval seconds apart as PATH_0.png, PATH_1.png...
##   --yaw=DEG --pitch=DEG --zoom=DIST  initial camera
##   --follow-imp           camera follows your first imp
##   --focus=X,Y            camera looks at tile X,Y
##   --hand-demo            pick up two imps; the pointer sits mid-screen (shows the hand)
##   --scenario=NAME        host-side setup from DevScenarios (e.g. rooms)
##   --build-demo=X,Y,X2,Y2 show a Lair build drag from tile X,Y to X2,Y2
##   --hover-kind=N         keep the pointer on your first creature of kind N (Defs.Creature)
##   --back-view            show every puppet from behind (art review)

var _world: WorldView
var _root: Node
var _shot_viewport: SubViewport
var _follow := false


func _ready() -> void:
	var args := Session.parse_args()
	_root = self
	if args.has("screenshot"):
		var size := String(args.get("shot-size", "1600x900")).split("x")
		_shot_viewport = SubViewport.new()
		_shot_viewport.size = Vector2i(int(size[0]), int(size[1]))
		_shot_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		_shot_viewport.msaa_3d = Viewport.MSAA_DISABLED
		add_child(_shot_viewport)
		_root = _shot_viewport

	_world = WorldView.new()
	_world.name = "World"
	_root.add_child(_world)
	if _shot_viewport:
		_world.rig.edge_pan = false

	var ui := CanvasLayer.new()
	ui.name = "UI"
	_root.add_child(ui)
	var hud := Hud.new()
	hud.name = "Hud"
	ui.add_child(hud)

	var client := Session.create_client()
	_world.bind(client)
	hud.setup(client, _world.hand)
	client.snapshot_loaded.connect(_on_started.bind(client), CONNECT_ONE_SHOT)
	Session.start_from_cmdline()


func _on_started(client: Client) -> void:
	var args := Session.parse_args()
	if args.has("scenario") and Session.host:
		DevScenarios.apply(String(args["scenario"]), Session.host.sim, client.faction)
	if args.has("demo") and client.my_faction():
		var h := client.my_faction().heart
		client.send_command({"c": Simulation.Cmd.MARK_DIG, "a": h + Vector2i(-6, -6), "b": h + Vector2i(6, 6), "on": true})
	if args.has("yaw") or args.has("zoom") or args.has("pitch"):
		_world.rig.set_view(float(args.get("yaw", 0.0)), float(args.get("pitch", 55.0)), float(args.get("zoom", 38.0)))
	_follow = args.has("follow-imp")
	if args.has("focus"):
		var xy := String(args["focus"]).split(",")
		_world.rig.focus(TerrainMesher.tile_center(client.state.grid, Vector2i(int(xy[0]), int(xy[1]))), true)
	if args.has("hand-demo"):
		var n := 0
		for c: Creature in client.state.creatures.values():
			if c.faction == client.faction and n < 2:
				client.send_command({"c": Simulation.Cmd.PICKUP, "id": c.id})
				n += 1
		var vp := _shot_viewport if _shot_viewport else get_viewport()
		_world.hand.pointer_override = Vector2(vp.size) * Vector2(0.55, 0.5)
	if args.has("back-view"):
		_force_back.call_deferred()
	if args.has("hover-kind"):
		_hover_kind.call_deferred(int(args["hover-kind"]))
	if args.has("build-demo"):
		_build_demo.call_deferred(String(args["build-demo"]).split(","))
	if args.has("screenshot"):
		var path := String(args["screenshot"])
		var shots := int(args.get("shots", 1))
		await get_tree().create_timer(float(args.get("shot-delay", 6.0))).timeout
		for i in shots:
			await RenderingServer.frame_post_draw
			var img := _shot_viewport.get_texture().get_image()
			var out := path if shots == 1 else path.get_basename() + "_%d.png" % i
			img.save_png(out)
			print("Saved screenshot to ", out)
			if i < shots - 1:
				await get_tree().create_timer(float(args.get("shot-interval", 1.0))).timeout
		get_tree().quit()


func _process(_delta: float) -> void:
	if not _follow or not Session.client or not Session.client.is_ready():
		return
	for c: Creature in Session.client.state.creatures.values():
		if c.faction == Session.client.faction:
			var p := _world.creatures.get_puppet(c.id)
			if p:
				_world.rig.focus(p.global_position)
			return


func _build_demo(xy: PackedStringArray) -> void:
	var hand := _world.hand
	hand.set_mode(HandController.Mode.BUILD, Defs.Room.LAIR)
	hand._drag_start = Vector2i(int(xy[0]), int(xy[1]))
	var target := Vector2i(int(xy[2]), int(xy[3]))
	while true:
		await get_tree().process_frame
		var cam := _world.rig.camera
		hand.pointer_override = cam.unproject_position(TerrainMesher.tile_center(Session.client.state.grid, target))


func _hover_kind(kind: int) -> void:
	while true:
		await get_tree().process_frame
		for c: Creature in Session.client.state.creatures.values():
			if c.faction == Session.client.faction and c.kind == kind:
				var p := _world.creatures.get_puppet(c.id)
				if p:
					_world.hand.pointer_override = _world.rig.camera.unproject_position(p.global_position + Vector3(0, 0.8, 0))
					_world.rig.focus(p.global_position)
				break


func _force_back() -> void:
	while true:
		await get_tree().process_frame
		for p: PaperPuppet in _world.creatures.find_children("*", "PaperPuppet", false, false):
			p.set_back_view(true)
