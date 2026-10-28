extends Node
## Entry point: builds the view, creates the client, then either shows the main menu (over a
## live attract-mode dungeon) or starts a session directly. Any command-line flag skips the
## menu, so dev tooling (--screenshot, --scenario, --host, --join, ...) starts straight away;
## so do tests that run their own SceneTree script. The menu restarts this scene with a boot
## dictionary in Session's "boot" meta (see MainMenu.start).
##
## Dev flags (after `--`):
##   --menu                 show the main menu even with other flags (for screenshots);
##                          --menu-dialog=skirmish|multiplayer|load|career|settings[:TAB]|host|join
##                          opens a dialog (TAB: 0-4, Settings tab)
##   --load=SLOT            load a save (auto, quick, 1-8; see SaveSlots) instead of a new match
##   --ui-tip=..., --ui-select=KIND, --ui-pause, --ui-settings, --ui-help, --ui-memos,
##   --ui-tab=N             HUD states for screenshots (see Hud.dev)
##   --demo                 mark a dig area around the heart on start
##   --screenshot=PATH      render offscreen at --shot-size (default 1600x900), save after
##                          --shot-delay seconds (default 6) and quit. With --shots=N, saves
##                          N frames --shot-interval seconds apart as PATH_0.png, PATH_1.png...
##   --yaw=DEG --pitch=DEG --zoom=DIST  initial camera
##   --follow-imp           camera follows your first imp
##   --focus=X,Y            camera looks at tile X,Y
##   --hand-demo            pick up two imps; the pointer sits mid-screen (shows the hand)
##   --scenario=NAME        host-side setup from DevScenarios (e.g. rooms); rival fast-forwards
##                          the match with every keeper on AI and looks at the rival's base
##   --players=N --ai=easy|normal|hard --size=small|medium|large --seed=N --no-heroes
##                          match settings (see Session / MatchConfig)
##   --build-demo=X,Y,X2,Y2 show a Lair build drag from tile X,Y to X2,Y2
##   --hover-kind=N         keep the pointer on your first creature of kind N (Defs.Creature)
##   --back-view            show every puppet from behind (art review)
##   --tutorial             Orientation Day (the guided first match); --tutorial-step=N starts at
##                          step N (0-based, Tutorial.STEPS) with what the earlier steps built
##   --no-advisor           hide the "What now?" advisor panel
##   --ui-save=SLOT[,SLOT]  save into those slots after a second (for load-screen screenshots)
##   --ui-files=save|load   open the coffee break's filing cabinet; --ui-speed=0|1|2|3 sets the speed;
##                          --ui-stamp quick saves the way F5 does (the FILED stamp)

## Seed and scenario of the dungeon running behind the main menu.
const MENU_SEED := 4242
const MENU_SCENARIO := "rooms"

var _world: WorldView
var _root: Node
var _shot_viewport: SubViewport
var _follow := false
var _hud: Hud
var _menu: MainMenu
var _menu_yaw := 20.0
var _narrator: Narrator
var _subtitles: Subtitles
var _objectives: ObjectivesPanel
var _advisor: Advisor
var _guide: TutorialGuide
var _tutorial_host: TutorialHost
var _tutorial := false
var _restarting := false
var _saves: SaveDirector
var _boot: Dictionary = {}
var _loaded := false
var _settings_rev := -1
var _base_pan := 34.0
var _base_rotate := 1.8


func _ready() -> void:
	var args := Session.parse_args()
	GameSettings.load_settings()
	Keybinds.ensure()
	GameSettings.watch_tree(get_tree())
	var boot: Dictionary = Session.get_meta("boot", {})
	if Session.has_meta("boot"):
		Session.remove_meta("boot")
	if args.has("screenshot"):
		SaveSlots.DIR = "user://shot_saves/"  # screenshot runs never touch the player's saves
	if boot.is_empty() and args.has("load"):
		boot = {"mode": "load", "slot": String(args["load"])}
	_boot = boot
	var under_test := get_tree().get_script() != null
	# Campaign hook: the career map (boot mode "campaign", or --campaign) runs without a match.
	if CampaignRuntime.intercept(self, args, boot):
		return
	var menu_mode := String(boot.get("mode", "")) == "menu" or args.has("menu") \
		or (boot.is_empty() and args.is_empty() and not under_test)
	_root = self
	if args.has("screenshot"):
		var size := String(args.get("shot-size", "1600x900")).split("x")
		_shot_viewport = SubViewport.new()
		_shot_viewport.size = Vector2i(int(size[0]), int(size[1]))
		_shot_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		_shot_viewport.msaa_3d = Viewport.MSAA_DISABLED
		# ICONS: the root viewport's 2D filter (mipmapped, so icons shrink cleanly); a SubViewport defaults to plain linear.
		_shot_viewport.canvas_item_default_texture_filter = ProjectSettings.get_setting("rendering/textures/canvas_textures/default_texture_filter", 1)
		add_child(_shot_viewport)
		_root = _shot_viewport

	GameSettings.apply(_shot_viewport == null and not under_test)

	_world = WorldView.new()
	_world.name = "World"
	_root.add_child(_world)
	_world.rig.edge_pan = GameSettings.edge_pan and not _shot_viewport and not under_test
	_base_pan = _world.rig.pan_speed
	_base_rotate = _world.rig.rotate_speed

	var ui := CanvasLayer.new()
	ui.name = "UI"
	_root.add_child(ui)

	var client := Session.create_client()
	_world.bind(client)
	client.snapshot_loaded.connect(_on_started.bind(client), CONNECT_ONE_SHOT)
	if menu_mode:
		_menu = MainMenu.new()
		_menu.name = "MainMenu"
		ui.add_child(_menu)
		_menu.start.connect(_restart)
		_menu.load_slot.connect(func(slot: String) -> void: _restart({"mode": "load", "slot": slot}))
		# The dungeon behind the menu runs on its own: no hand, no camera controls.
		_world.hand.set_process(false)
		_world.hand.set_process_unhandled_input(false)
		_world.rig.set_process(false)
		_world.rig.set_process_unhandled_input(false)
		_set_pointer_cursor()
		Session.start_singleplayer({"seed": MENU_SEED, "heroes": false, "ai": "easy"})
		return
	_hud = Hud.new()
	_hud.name = "Hud"
	ui.add_child(_hud)
	_hud.setup(client, _world.hand)
	_hud.quit_to_menu.connect(_restart.bind({"mode": "menu"}))
	_hud.play_again.connect(func() -> void: _restart(_replay_boot()))
	_tutorial = String(boot.get("mode", "")) == "tutorial" or args.has("tutorial")
	# A save to load: read it now, so a bad file goes back to the menu before anything starts.
	var save: Dictionary = {}
	if String(boot.get("mode", "")) == "load":
		save = SaveSlots.read(String(boot.get("slot", "")))
		var why := SaveGame.check(save) if not save.is_empty() else "That file is missing or damaged."
		if why != "":
			push_warning("Can't load slot %s: %s" % [boot.get("slot", ""), why])
			Session.set_meta("menu_notice", why)
			_restart.call_deferred({"mode": "menu"})
			return
		_loaded = true
		# Play again / campaign hooks see the boot that started the saved match.
		_boot = (save.get("boot", {}) as Dictionary).duplicate()
	_narrator = Narrator.new()
	_narrator.name = "Narrator"
	if _tutorial or _loaded:
		_narrator.welcome_key = ""  # Orientation Day opens with its own briefing; a loaded match says welcome back.
	_root.add_child(_narrator)
	_narrator.setup(client)
	_add_guidance()
	_add_saves(ui)
	if not _boot.is_empty():
		Session.set_meta("last_boot", _boot)
	if (not under_test and not _shot_viewport) or args.has("loading-card"):  # POLISH: a card before the work starts
		await LoadingCard.show_over(ui, _world, _loaded, args.has("loading-card"))
	_start_session(boot, save, args)
	Session.set_speed(1.0)


## Start the match the boot dictionary asks for (see MainMenu.start; mode "load" brings back a
## save, an empty boot reads the command line).
func _start_session(boot: Dictionary, save: Dictionary, args: Dictionary) -> void:
	match String(boot.get("mode", "")):
		"single":
			Session.start_singleplayer(boot)
		"tutorial":
			Session.start_singleplayer(Tutorial.config())
		"host":
			Session.start_lan_host(boot, int(boot.get("port", EnetLinks.DEFAULT_PORT)))
		"join":
			Session.join_lan(String(boot["address"]), int(boot.get("port", EnetLinks.DEFAULT_PORT)))
		"load":
			Session.load_game(save)
		# Campaign hook: mission boots start here (their boot dictionary carries MatchConfig keys).
		"":
			if _tutorial or args.has("tutorial"):
				Session.start_singleplayer(Tutorial.config())
			else:
				Session.start_from_cmdline()
		_:
			# Any other mode with match settings: a single player match with them.
			Session.start_singleplayer(boot)


## Where the camera looks, for the save (SaveGame extra "view").
func _view_state() -> Variant:
	var rig := _world.rig
	return {"at": rig.position, "yaw": rad_to_deg(float(rig.get("_yaw"))), "pitch": float(rig.get("_pitch")),
		"dist": float(rig.get("_target_dist"))}


## Callables held by static registries must not outlive this scene (a crash at exit otherwise).
func _exit_tree() -> void:
	SaveGame.unregister_extra("view")


## Saving and loading during the match: F5 / F9, autosave, the pause menu's filing cabinet.
func _add_saves(ui: CanvasLayer) -> void:
	_saves = SaveDirector.new()
	_saves.name = "SaveDirector"
	add_child(_saves)
	var block := "Orientation Day can't be filed: HR insists you finish it in one sitting." if _tutorial else ""
	_saves.setup(_hud, ui, _shot_viewport if _shot_viewport else get_viewport(), _boot, block)
	_saves.load_requested.connect(func(slot: String) -> void: _restart({"mode": "load", "slot": slot}))
	_hud.pause_menu.director = _saves
	_hud.pause_menu.load_requested.connect(func(slot: String) -> void: _restart({"mode": "load", "slot": slot}))
	_hud.pause_menu.handbook.connect(_hud.toggle_help)
	_hud.results.load_requested.connect(func(slot: String) -> void: _restart({"mode": "load", "slot": slot}))
	# The camera goes in the save too (client side, through the extras), so a load looks where you were.
	SaveGame.register_extra("view", _view_state)


## Subtitles for Head Office, and the objectives memo: Orientation Day's checklist in the
## tutorial, the "What now?" advisor in other matches. The HUD may offer a slot for the memo
## (objectives_slot); otherwise it goes under the branch status, and the memo log moves down.
func _add_guidance() -> void:
	_subtitles = Subtitles.new()
	_subtitles.name = "Subtitles"
	_hud.add_child(_subtitles)
	_hud.move_child(_subtitles, _hud.pause_menu.get_index())  # under the coffee break and the results
	_subtitles.setup(_narrator)
	var args := Session.parse_args()
	if not args.has("screenshot") and not args.has("mute") \
			and (AudioDirector.get_volume("Voice") <= 0.01 or AudioDirector.get_volume("Master") <= 0.01):
		# Saved settings can silence Head Office: say so, instead of leaving the player wondering.
		_hud.show_notice.call_deferred("Head Office is muted: turn up the Narrator volume in Settings.")
	if args.has("no-advisor") and not _tutorial:
		return
	_objectives = ObjectivesPanel.new()
	_objectives.name = "ObjectivesPanel"
	var slot: Variant = _hud.get("objectives_slot")
	if slot is Control:
		(slot as Control).add_child(_objectives)
	else:
		_objectives.position = Vector2(16, 176)
		_hud.add_child(_objectives)
		_objectives.resized.connect(func() -> void:
			_hud.notices.position.y = _objectives.position.y + (_objectives.size.y + 10.0 if _objectives.visible else 0.0))
	if not _tutorial:
		_start_advisor()


func _start_advisor() -> void:
	_advisor = Advisor.new()
	_advisor.name = "Advisor"
	add_child(_advisor)
	_advisor.setup(Session.client, _objectives, _world.rig)


## The same match settings again (a fresh map unless a seed was set).
func _replay_boot() -> Dictionary:
	var b: Dictionary = Session.get_meta("last_boot", {})
	if b.is_empty() or String(b.get("mode", "")) == "load":
		b = Session.config.duplicate()
		b.erase("seed_used")
		b["mode"] = "single"
	return b


## Restart this scene with a new boot dictionary (from the menu, or back to it). Careful about
## it (a crash on the way back to the menu was reported on macOS): unpause, silence and stop every
## node of the scene so nothing ticks against a freed session, reset the cursor, then shut the
## session down and reload on a later frame.
func _restart(boot: Dictionary) -> void:
	if _restarting:
		return
	_restarting = true
	Session.set_meta("boot", boot)
	var tree := get_tree()
	tree.paused = false
	if Session.host:
		Session.host.auto_tick = false
	if _saves:
		_saves.process_mode = Node.PROCESS_MODE_DISABLED
	if _tutorial_host and Session.host and Session.host.ticked.is_connected(_tutorial_host.on_ticked):
		Session.host.ticked.disconnect(_tutorial_host.on_ticked)
	_stop_audio(self)
	for n: Node in get_children():
		n.process_mode = Node.PROCESS_MODE_DISABLED
	Input.set_custom_mouse_cursor(null, Input.CURSOR_ARROW)
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)
	await tree.process_frame
	Session.shutdown()
	await tree.process_frame
	await tree.process_frame
	tree.reload_current_scene()


## Stop every audio player under a node (their streams must not outlive the scene mid-mix).
static func _stop_audio(root: Node) -> void:
	for n in root.find_children("*", "", true, false):
		if n is AudioStreamPlayer:
			(n as AudioStreamPlayer).stop()
		elif n is AudioStreamPlayer3D:
			(n as AudioStreamPlayer3D).stop()


func _set_pointer_cursor() -> void:
	var img: Image = (load(HandController.CURSORS["point"][0]) as Texture2D).get_image()
	var k := HandController.CURSOR_WIDTH / img.get_width()
	img.resize(int(img.get_width() * k), int(img.get_height() * k), Image.INTERPOLATE_LANCZOS)
	Input.set_custom_mouse_cursor(ImageTexture.create_from_image(img), Input.CURSOR_ARROW, HandController.CURSORS["point"][1] * k)


func _on_started(client: Client) -> void:
	var args := Session.parse_args()
	_apply_settings()
	if _menu:
		_start_attract(client, args)
	elif _loaded:
		var view: Dictionary = SaveGame.loaded_extra.get("view", {})
		var me := client.my_faction()
		if view.has("at"):
			_world.rig.focus(view["at"], true)
			_world.rig.set_view(float(view["yaw"]), float(view["pitch"]), float(view["dist"]))
		elif me:
			_world.rig.focus(TerrainMesher.tile_center(client.state.grid, me.heart), true)
		_narrator.say.call_deferred("game_loaded")
	elif _tutorial:
		_start_tutorial(client, args)
	elif args.has("scenario") and Session.host:
		DevScenarios.apply(String(args["scenario"]), Session.host.sim, client.faction)
		if String(args["scenario"]) == "rival" and not args.has("focus"):
			# Look at the rival's base (and its war tunnel towards you).
			var rival := client.state.factions[(client.faction + 1) % client.state.factions.size()]
			var dir := Vector2i(signi(client.state.grid.width / 2 - rival.heart.x), signi(client.state.grid.height / 2 - rival.heart.y))
			_world.rig.focus(TerrainMesher.tile_center(client.state.grid, rival.heart + dir * 2), true)
	# Campaign hook: a mission (GameState.mission) gets its objectives, briefing and debrief.
	CampaignRuntime.on_session_started(self, client, _hud, _world, _narrator)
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
	if _hud:
		_hud.dev.call_deferred(args)
		_dev_saves.call_deferred(args)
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


## Orientation Day: the host side sets the map up, the guide walks the player through.
func _start_tutorial(client: Client, args: Dictionary) -> void:
	var from := int(args.get("tutorial-step", 0))
	if Session.host:
		_tutorial_host = TutorialHost.new(Session.host.sim, client.faction)
		_tutorial_host.setup()
		if from > 0:
			_tutorial_host.fast_forward(from)
		Session.host.ticked.connect(_tutorial_host.on_ticked)
	_guide = TutorialGuide.new()
	_guide.name = "TutorialGuide"
	add_child(_guide)
	_guide.setup(client, _hud, _world, _narrator, _tutorial_host, _objectives)
	_guide.left.connect(func() -> void:
		_guide.panel.set_items([])
		_start_advisor())
	# The host's setup events arrive with the next tick; start once they are in.
	await get_tree().create_timer(0.3).timeout
	_guide.start(from)
	var h := client.my_faction().heart
	_world.rig.focus(TerrainMesher.tile_center(client.state.grid, h + Tutorial.toward_centre(client.state.grid, h) * 2), true)


## Menu background: the furnished "rooms" dungeon, with the camera slowly circling it.
func _start_attract(client: Client, args: Dictionary) -> void:
	if Session.host:
		DevScenarios.apply(MENU_SCENARIO, Session.host.sim, client.faction)
	var g := client.state.grid
	var h := client.my_faction().heart
	var dir := Vector2i(signi(g.width / 2 - h.x), signi(g.height / 2 - h.y))
	_world.rig.focus(TerrainMesher.tile_center(g, h + Vector2i(5 * dir.x, 3 * dir.y)), true)
	_world.rig.set_view(_menu_yaw, 50.0, 40.0)
	if args.has("menu-dialog"):
		_menu.open_dialog(String(args["menu-dialog"]))


func _process(delta: float) -> void:
	if GameSettings.revision != _settings_rev:
		_apply_settings()
	if _menu and Session.client and Session.client.is_ready():
		_menu_yaw += delta * 2.5
		_world.rig.set_view(_menu_yaw, 50.0, 40.0)
		return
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


## Settings that act on the running scene (camera, 3D detail, the advisor); GameSettings.apply
## did the window and audio already. Runs again whenever the settings are saved.
func _apply_settings() -> void:
	_settings_rev = GameSettings.revision
	if not _world:
		return  # the career map runs without a dungeon
	var rig := _world.rig
	rig.pan_speed = _base_pan * GameSettings.pan_speed
	rig.rotate_speed = _base_rotate * GameSettings.rotate_speed
	rig.invert_zoom = GameSettings.invert_zoom
	if not _menu:
		rig.edge_pan = GameSettings.edge_pan and not _shot_viewport and get_tree().get_script() == null
	GameSettings.apply_view(_shot_viewport if _shot_viewport else get_viewport(), _world)
	if _advisor and _objectives and not _tutorial:
		_advisor.process_mode = Node.PROCESS_MODE_INHERIT if GameSettings.advisor else Node.PROCESS_MODE_DISABLED
		_objectives.visible = GameSettings.advisor


## Single player: losing the window opens the coffee break (Settings > Gameplay).
func _notification(what: int) -> void:
	if what != NOTIFICATION_APPLICATION_FOCUS_OUT or not _hud or not GameSettings.pause_on_focus_loss:
		return
	if _shot_viewport or get_tree().get_script() != null or Session.enet or _restarting:
		return
	if Session.client and Session.client.is_ready() and not _hud.results.visible:
		_hud.open_pause()


## Dev flags for screenshots of saving: --ui-save=SLOT[,SLOT...], --ui-files=save|load, --ui-speed=N.
func _dev_saves(args: Dictionary) -> void:
	if not (args.has("ui-save") or args.has("ui-files") or args.has("ui-speed") or args.has("ui-stamp")):
		return
	await get_tree().create_timer(1.0).timeout
	if args.has("ui-save"):
		for slot in String(args["ui-save"]).split(","):
			await _saves.save_to(slot, true)
			await get_tree().create_timer(0.4).timeout
	if args.has("ui-speed"):
		Session.set_speed(float(args["ui-speed"]))
	if args.has("ui-stamp"):
		await _saves.save_to(SaveSlots.QUICK)
	if args.has("ui-files"):
		_hud.open_pause()
		await get_tree().process_frame
		_hud.pause_menu._open_files(SaveLoadPanel.Mode.SAVE if String(args["ui-files"]) == "save" else SaveLoadPanel.Mode.LOAD)
