class_name CampaignRuntime
extends Node
## Glue between the campaign and a running match. main.gd calls two hooks:
##   intercept(main, args, boot)        boot mode "campaign" or --campaign: show the CampaignScreen
##                                      on its own (no match) and return true
##   on_session_started(main, client, hud, world, narrator)   a match started; if it is a mission
##                                      (GameState.mission set by MatchConfig), run it
## For a mission it sets up the host side (Objectives, ticked after every step), the mission's
## checklist in the HUD's objectives slot, the briefing memo (pauses until "Get to work"), Head
## Office's lines (FX "mission_say"), and at the end the Performance Review (MissionDebrief), which
## records the result in the career (Campaign.record) and offers Continue / Retry / Main menu.
##
## Dev flags: --campaign (the map; --campaign-pick=N selects mission N, --campaign-hover=N hovers it,
## --campaign-career=N pretends N missions are done, --campaign-note=TEXT shows Head Office's career memo), --mission=N (boot it), --no-briefing,
## --mission-end=won|lost (finish at once, for debrief screenshots), --mission-warmup=SECS (play the
## mission that long with your keeper on AI first, triggers and all, for mid-mission screenshots).

const DEBRIEF_DELAY := 2.5
## SaveGame extra holding the running mission's Objectives (host side).
const SAVE_KEY := "objectives"
const MUSIC := ["res://assets/audio/music/campaign.ogg", "res://assets/audio/music/office_hours.ogg"]

var main: Node
var client: Client
var hud: Node
var world: Node
var narrator: Node
var objectives: Objectives
var panel: ObjectivesPanel
var briefing: MissionBriefing
var debrief: MissionDebrief
var screen: CampaignScreen
## The NEW badges and the pointer on what this mission introduces.
var intro: MissionIntro
var number := 0
var _end_at := -1.0
var _recorded := false
var _ended := false


## The Session autoload, looked up at runtime (test scripts compile this class before autoloads exist).
static func session() -> Node:
	return (Engine.get_main_loop() as SceneTree).root.get_node_or_null("Session")


static func cmd_args() -> Dictionary:
	var s := session()
	return s.call("parse_args") if s else {}


# --- Hooks ----------------------------------------------------------------------

static func intercept(owner: Node, args: Dictionary, boot: Dictionary) -> bool:
	var mode := String(boot.get("mode", ""))
	if mode != "campaign" and not (boot.is_empty() and args.has("campaign") and not args.has("mission")):
		return false
	var rt := CampaignRuntime.new()
	rt.name = "CampaignRuntime"
	rt.main = owner
	owner.add_child(rt)
	rt.open_screen(args, boot)
	return true


static func on_session_started(owner: Node, c: Client, h: Node, w: Node, n: Node) -> void:
	if ChallengeRuntime.on_session_started(owner, c, h, w, n):  # REPLAY: challenges run their own runtime
		return
	if c == null or not c.is_ready() or c.state.mission.is_empty():
		return
	var rt := CampaignRuntime.new()
	rt.name = "CampaignRuntime"
	rt.main = owner
	owner.add_child(rt)
	rt.start_mission(c, h, w, n)


# --- The campaign map on its own ---------------------------------------------------

func open_screen(args: Dictionary, boot: Dictionary) -> void:
	GameSettings.apply(not args.has("screenshot"))
	var parent: Node = self
	var vp: SubViewport = null
	if args.has("screenshot"):
		var sz := String(args.get("shot-size", "1600x900")).split("x")
		vp = SubViewport.new()
		vp.size = Vector2i(int(sz[0]), int(sz[1]))
		vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		add_child(vp)
		parent = vp
	var layer := CanvasLayer.new()
	parent.add_child(layer)
	var root := UiRoot.new()
	layer.add_child(root)
	if main and main.has_method("_set_pointer_cursor"):
		main.call("_set_pointer_cursor")  # not the tool cursor a mission left behind
	screen = CampaignScreen.new()
	if args.has("campaign-career"):
		screen.career = _fake_career(int(args["campaign-career"]))
	screen.focus_mission = int(boot.get("focus", args.get("campaign-pick", 0)))
	root.add_child(screen)
	screen.start_mission.connect(_restart)
	screen.closed.connect(func() -> void: _restart({"mode": "menu"}))
	if args.has("campaign-hover"):
		screen.hover(int(args["campaign-hover"]))
	# A one-off memo from Head Office (a career carried over from the eight-mission ladder).
	var note := String(args.get("campaign-note", "")) if args.has("campaign-note") else Campaign.take_note(Campaign.load_career())
	if note != "":
		root.add_child(_note_card(note))
	if not args.has("screenshot") and not args.has("mute"):
		_play_music()
	if vp:
		await get_tree().create_timer(float(args.get("shot-delay", 2.0))).timeout
		await RenderingServer.frame_post_draw
		vp.get_texture().get_image().save_png(String(args["screenshot"]))
		print("Saved screenshot to ", args["screenshot"])
		get_tree().quit()


## Head Office's memo card over the map, with a button that puts it away.
static func _note_card(text: String) -> Control:
	var center := CenterContainer.new()
	center.name = "CareerNote"
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var paper := PanelContainer.new()
	paper.add_theme_stylebox_override("panel", UiTheme.paper_panel(30))
	paper.rotation = deg_to_rad(-1.5)
	center.add_child(paper)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	paper.add_child(vb)
	vb.add_child(CampaignArt.label("Memo: the Corporate Ladder", "Title", 32, UiTheme.DEEP_RED))
	var l := CampaignArt.label(text, "Body", 20)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(620, 0)
	vb.add_child(l)
	var ok := Button.new()
	ok.text = "Noted"
	ok.theme_type_variation = "BigButton"
	ok.add_theme_font_size_override("font_size", 22)
	ok.custom_minimum_size = Vector2(200, 54)
	ok.size_flags_horizontal = Control.SIZE_SHRINK_END
	ok.focus_mode = Control.FOCUS_NONE
	ok.pressed.connect(center.queue_free)
	vb.add_child(ok)
	return center


## A career with the first n missions done (screenshots), not saved.
static func _fake_career(n: int) -> Dictionary:
	var c := {"completed": {}, "grades": {}, "stars": {}, "times": {}, "last": mini(n + 1, Campaign.count())}
	var grades := ["A", "B", "A", "C", "B", "A", "B", "A"]
	for i in range(1, n + 1):
		c["completed"][i] = true
		c["grades"][i] = grades[(i - 1) % grades.size()]
		c["stars"][i] = 3 if grades[(i - 1) % grades.size()] == "A" else 2
	return c


func _play_music() -> void:
	for p: String in MUSIC:
		if ResourceLoader.exists(p):
			var player := AudioStreamPlayer.new()
			player.stream = load(p)
			player.bus = "Music" if AudioServer.get_bus_index("Music") >= 0 else "Master"
			player.volume_db = -4.0
			add_child(player)
			player.play()
			return


func _restart(boot: Dictionary) -> void:
	if main and main.has_method("_restart"):
		main.call("_restart", boot)
		return
	session().set_meta("boot", boot)
	get_tree().paused = false
	await get_tree().process_frame
	session().call("shutdown")
	get_tree().reload_current_scene()


# --- A mission in progress ------------------------------------------------------

func start_mission(c: Client, h: Node, w: Node, n: Node) -> void:
	client = c
	hud = h
	world = w
	narrator = n
	# Keep the checklist current under the briefing memo (which pauses the match).
	process_mode = Node.PROCESS_MODE_ALWAYS
	number = int(client.state.mission.get("n", 0))
	var saved_number := number
	var id := String(client.state.mission.get("id", ""))
	if id != "" and (number < 1 or number > Campaign.count() or String(Campaign.level(number)["mission"].get("id", "")) != id):
		# A save from before the ladder was restructured: the mission moved levels (or is gone).
		number = Campaign.number_of(id)
		if number <= 0:
			push_warning("CampaignRuntime: mission %s is no longer in the campaign; playing on without objectives" % id)
			queue_free()
			return
	var lv := Campaign.level(number)
	var args := cmd_args()
	var host: Host = session().get("host")
	var loaded := SaveGame.loaded_extra.has(SAVE_KEY)
	if host:
		objectives = Objectives.new(host.sim, lv, client.faction, number)
		# A loaded mission carries on where it was saved (see Objectives.save_data).
		var saved: Variant = SaveGame.loaded_extra.get(SAVE_KEY, null)
		if saved is Dictionary and int((saved as Dictionary).get("number", 0)) == saved_number:
			objectives.load_data(saved)
			objectives.number = number
		else:
			objectives.setup()
		host.ticked.connect(objectives.on_ticked)
		SaveGame.register_extra(SAVE_KEY, _save_objectives)
		if args.has("mission-warmup") and not loaded:
			_warmup(host, int(float(args["mission-warmup"]) * Defs.TICK_RATE))
	if world and String(lv["mission"].get("look", "")) == "furnace":  # HEAT: the furnace level runs hot
		world.add_child(HeatLook.new())
	if narrator and not loaded:
		narrator.set("welcome_key", String(lv["mission"].get("say_brief", "")))
	if hud:
		# The mission has its own end screen.
		hud.set("_results_shown", true)
		panel = ObjectivesPanel.new()
		panel.name = "MissionPanel"
		var slot: Variant = hud.get("objectives_slot")
		if slot is Control:
			(slot as Control).add_child(panel)
			(slot as Control).move_child(panel, 0)
		else:
			panel.position = Vector2(16, 176)
			hud.add_child(panel)
		panel.set_header(String(lv["mission"].get("title", "Mission")), CampaignArt.tex("briefcase"))
		panel.set_actions([["brief", "Memo"]])
		panel.action.connect(func(id: String) -> void:
			if id == "brief":
				show_briefing())
	client.events_applied.connect(_on_events)
	if hud:
		intro = MissionIntro.new()
		intro.name = "MissionIntro"
		hud.add_child(intro)
	if not args.has("no-briefing") and not args.has("mission-end") and not loaded:
		show_briefing.call_deferred()
	else:
		_start_intro.call_deferred()
	if args.has("mission-end") and objectives:
		_dev_end.call_deferred(String(args["mission-end"]))


## Badge what the mission introduces (once, when the briefing first closes); the pointer only the
## first time the mission is played (Campaign career "seen").
func _start_intro() -> void:
	if intro == null or not intro.items.is_empty() or _ended:
		return
	var args := cmd_args()
	var dev := args.has("campaign-career") or args.has("screenshot")
	var fresh := not (Campaign.load_career()["seen"] as Dictionary).has(number) or dev
	intro.start(hud, number, fresh and not SaveGame.loaded_extra.has(SAVE_KEY))
	if fresh and not dev:
		Campaign.mark_seen(number)


## The mission's host-only progress, for save files (SaveGame extra SAVE_KEY).
func _save_objectives() -> Variant:
	return objectives.save_data() if objectives else null


func _exit_tree() -> void:
	SaveGame.unregister_extra(SAVE_KEY)


func show_briefing() -> void:
	if not hud or (briefing and briefing.visible) or _ended:
		return
	if briefing == null:
		briefing = MissionBriefing.new()
		briefing.z_index = 6
		hud.add_child(briefing)
		briefing.started.connect(func() -> void:
			get_tree().paused = false
			_start_intro())
		briefing.back_to_map.connect(func() -> void: _restart({"mode": "campaign", "focus": number}))
	briefing.open(number, Campaign.level(number), session().get("enet") == null, client.state.tick > 0)


func _on_events(events: Array) -> void:
	for ev: Dictionary in events:
		if int(ev["t"]) == GameState.Ev.FX and String(ev.get("fx", "")) == "mission_say" \
				and int(ev.get("f", -1)) == client.faction and narrator:
			narrator.call("say", String(ev.get("key", "")))


func _process(delta: float) -> void:
	if not client or not client.is_ready():
		return
	var st := client.state.mission
	if st.is_empty():
		return
	if panel:
		if (st.get("obj", []) as Array).is_empty():
			# Before the first tick (the briefing pauses the match): the level's own list.
			st = st.duplicate()
			st["obj"] = Objectives.preview(Campaign.level(number))
		var rows := objective_rows(st, client.state.tick)
		panel.set_items(rows)
		var primaries := 0
		var done := 0
		for o: Dictionary in st.get("obj", []):
			if not o["bonus"]:
				primaries += 1
				if o["done"]:
					done += 1
		panel.set_header(String(st.get("title", "")), CampaignArt.tex("briefcase"), "%d/%d" % [done, primaries])
	if String(st.get("result", "")) != "" and not _ended:
		_ended = true
		if intro:
			intro.stop()
		_end_at = DEBRIEF_DELAY
		_record(st)
	if _end_at >= 0.0:
		_end_at -= delta
		if _end_at < 0.0:
			show_debrief()


func _record(st: Dictionary) -> void:
	if _recorded:
		return
	_recorded = true
	var args := cmd_args()
	# --campaign-career=N and screenshots: a pretend career, never saved.
	var fake := args.has("campaign-career") or args.has("screenshot")
	var career := _fake_career(int(args.get("campaign-career", number - 1))) if fake else Campaign.load_career()
	var res := Campaign.record(career, number, st)
	if not fake:
		Campaign.save_career(career)
	set_meta("record", res)
	set_meta("career", career)


func show_debrief() -> void:
	if not hud:
		return
	if briefing:
		briefing.visible = false
	if hud.get("pause_menu") is Control:
		hud.get("pause_menu").call("close")
	debrief = MissionDebrief.new()
	debrief.z_index = 7
	hud.add_child(debrief)
	var career: Dictionary = get_meta("career", Campaign.load_career())
	var res: Dictionary = get_meta("record", {})
	var me := client.my_faction()
	debrief.open(number, Campaign.level(number), client.state.mission, career, res, session().get("enet") == null, me.stats if me else {})
	debrief.continue_pressed.connect(func() -> void: _restart({"mode": "campaign", "focus": mini(number + 1, Campaign.count()) if client.state.mission.get("result", "") == "won" else number}))
	debrief.retry_pressed.connect(func() -> void: _restart(Campaign.boot(number)))
	debrief.menu_pressed.connect(func() -> void: _restart({"mode": "menu"}))
	if bool(res.get("new_rank", false)) and narrator:
		narrator.call("say", "cmp_promoted")


## Dev: run the mission for a while with the player's keeper on AI (objectives and triggers tick).
func _warmup(host: Host, ticks: int) -> void:
	var f := client.faction
	host.sim.set_keeper_ai(f, KeeperAI.Level.NORMAL)
	for i in ticks:
		host.step_once()
		if objectives.result != "":
			break
	host.sim.set_keeper_ai(f, -1)
	print("CampaignRuntime: warmed mission %d up to %d:%02d" % [number, host.sim.state.tick / 1200, host.sim.state.tick / 20 % 60])


func _dev_end(res: String) -> void:
	await get_tree().create_timer(0.5).timeout
	if res == "won":
		for o in objectives.objs:
			if not o["bonus"]:
				o["done"] = true
		objectives._finish("won", "")
	else:
		var why := "The Boss fell. Your branch has been closed."
		if not objectives.fails.is_empty():
			why = String(objectives.fails[0].get("text", why))
		objectives._finish("lost", why)


# --- The checklist ----------------------------------------------------------------

## ObjectivesPanel rows for a mission status: primaries with checkboxes, bonuses with stars,
## progress after a dot ("Bank 3,000 gold · 2,140 / 3,000").
static func objective_rows(st: Dictionary, tick: int) -> Array:
	var rows: Array = []
	for o: Dictionary in st.get("obj", []):
		var text := String(o["text"])
		var prog := progress_text(o, tick)
		if prog != "" and not o["done"] and not o["failed"]:
			text += "  ·  " + prog
		if o["failed"]:
			text += "  ·  missed"
		var row := {"text": text, "hint": String(o.get("hint", "")), "done": bool(o["done"]) or bool(o["failed"])}
		if o["bonus"]:
			row["icon"] = CampaignArt.tex("star" if o["done"] else "star_empty")
		elif o["failed"]:
			row["icon"] = CampaignArt.tex("lock_chain")
		rows.append(row)
	return rows


static func progress_text(o: Dictionary, tick: int) -> String:
	var cur := int(o.get("cur", 0))
	var goal := int(o.get("goal", 0))
	match String(o.get("kind", "")):
		"gold", "mined", "race":
			return "%s / %s" % [UiTheme.num(cur), UiTheme.num(goal)]
		"staff", "headhunt", "close", "audits", "paydays", "imps", "rooms", "slaps", "assign", "cast", "traps", "walk_ins", "sites":
			return "%d / %d" % [cur, goal]
		"room":
			return "%d / %d tiles" % [cur, goal]
		"time", "survive":
			var left := maxi(0, goal - tick / Defs.TICK_RATE)
			return ("%d:%02d left" % [left / 60, left % 60]) if String(o["kind"]) == "time" else ("%d:%02d to go" % [left / 60, left % 60])
		"boss_hp":
			return "now %d%%" % cur
		"lost":
			return "%d lost" % cur
	return ""
