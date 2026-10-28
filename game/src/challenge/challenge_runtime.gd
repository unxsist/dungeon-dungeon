class_name ChallengeRuntime
extends Node
## Glue between a challenge (Challenges) and a running match, like CampaignRuntime for missions:
## CampaignRuntime.on_session_started hands GameState.mission with a "challenge" id over to
## on_session_started() here. The host side runs ChallengeObjectives (ticked after every step);
## the HUD gets the checklist in its objectives slot; ChallengeCard shows the briefing (the match
## waits until "Start the clock") and, at the end, the medal, which is recorded in
## user://challenges.cfg (not for screenshot runs). Head Office says chl_intro, then a medal line.
##
## Dev flags: --challenge=ID (boot it), --no-briefing, --challenge-end=gold|silver|bronze|lost
## (finish at once, for result screenshots).

const RESULT_DELAY := 2.0
const SAVE_KEY := "challenge"
## Back on the main menu, open the challenge list (Session meta, read by ChallengeScreen.resume_on).
const MENU_META := "menu_open"

var main: Node
var client: Client
var hud: Node
var narrator: Node
var id := ""
var objectives: ChallengeObjectives
var panel: ObjectivesPanel
var card: ChallengeCard
var _end_at := -1.0
var _ended := false
var _dev_value := -1
## The best medal so far (the checklist's badge).
var _best_medal := 0


static func session() -> Node:
	return (Engine.get_main_loop() as SceneTree).root.get_node_or_null("Session")


## A challenge started: run it. Returns false for anything else (missions, skirmishes).
static func on_session_started(owner: Node, c: Client, h: Node, _w: Node, n: Node) -> bool:
	if c == null or not c.is_ready() or not c.state.mission.has("challenge"):
		return false
	var rt := ChallengeRuntime.new()
	rt.name = "ChallengeRuntime"
	rt.main = owner
	owner.add_child(rt)
	rt.start(c, h, n)
	return true


func start(c: Client, h: Node, n: Node) -> void:
	client = c
	hud = h
	narrator = n
	process_mode = Node.PROCESS_MODE_ALWAYS
	id = String(client.state.mission.get("challenge", ""))
	var lv := Challenges.level(id)
	_best_medal = int(Challenges.record_of(Challenges.load_records(), id)["medal"])
	var args: Dictionary = session().call("parse_args") if session() else {}
	var host: Host = session().get("host") if session() else null
	var loaded := SaveGame.loaded_extra.has(SAVE_KEY)
	if host:
		objectives = ChallengeObjectives.new(host.sim, lv, client.faction, 0)
		var saved: Variant = SaveGame.loaded_extra.get(SAVE_KEY, null)
		if saved is Dictionary:
			objectives.load_data(saved)
		else:
			objectives.setup()
		host.ticked.connect(objectives.on_ticked)
		SaveGame.register_extra(SAVE_KEY, _save_objectives)
	if narrator and not loaded:
		narrator.set("welcome_key", String(lv["mission"].get("say_brief", "")))
	if hud:
		hud.set("_results_shown", true)
		panel = ObjectivesPanel.new()
		panel.name = "ChallengePanel"
		var slot: Variant = hud.get("objectives_slot")
		if slot is Control:
			(slot as Control).add_child(panel)
			(slot as Control).move_child(panel, 0)
		else:
			panel.position = Vector2(16, 176)
			hud.add_child(panel)
		panel.set_actions([["brief", "Medals"]])
		panel.action.connect(func(a: String) -> void:
			if a == "brief" and not _ended:
				_show_briefing())
		card = ChallengeCard.new()
		card.name = "ChallengeCard"
		card.z_index = 7
		hud.add_child(card)
		card.started.connect(func() -> void: get_tree().paused = false)
		card.to_list.connect(func() -> void: _restart({"mode": "menu"}, true))
		card.to_menu.connect(func() -> void: _restart({"mode": "menu"}))
		card.retry.connect(func() -> void: _restart(Challenges.boot(id)))
		card.next_challenge.connect(func() -> void: _restart(Challenges.boot(Challenges.next_of(id))))
	if not args.has("no-briefing") and not args.has("challenge-end") and not loaded:
		_show_briefing.call_deferred()
	if args.has("challenge-end") and objectives:
		_dev_end.call_deferred(String(args["challenge-end"]))


func _show_briefing() -> void:
	if not card:
		return
	# Let the HUD and the camera settle on the first frames, then wait for the player.
	for i in 3:
		await get_tree().process_frame
	# Single player waits while the card is up (a LAN host can't pause the others).
	if session() and session().get("enet") == null:
		get_tree().paused = true
	card.open_briefing(id)


func _save_objectives() -> Variant:
	return objectives.save_data() if objectives else null


func _exit_tree() -> void:
	SaveGame.unregister_extra(SAVE_KEY)


func _process(delta: float) -> void:
	if not client or not client.is_ready():
		return
	var st := client.state.mission
	if st.is_empty():
		return
	if panel:
		if (st.get("obj", []) as Array).is_empty():
			st = st.duplicate()
			st["obj"] = Objectives.preview(Challenges.level(id))
		panel.set_items(CampaignRuntime.objective_rows(_shown_as_campaign(st), client.state.tick))
		panel.set_header(String(st.get("title", "")), ChallengeCard.medal_icon(_best_medal), _clock(st))
	if String(st.get("result", "")) != "" and not _ended:
		_ended = true
		_end_at = RESULT_DELAY
	if _end_at >= 0.0:
		_end_at -= delta
		if _end_at < 0.0:
			_show_result()


## The status with challenge-only objective kinds shown like their campaign cousins ("3 / 5").
static func _shown_as_campaign(st: Dictionary) -> Dictionary:
	var out := st.duplicate()
	var obj: Array = []
	for o: Dictionary in st.get("obj", []):
		var row := o.duplicate()
		if String(row.get("kind", "")) == "paid_up":
			row["kind"] = "staff"
		obj.append(row)
	out["obj"] = obj
	return out


## The header's right side: the clock (counting up; the medal targets are in the card).
func _clock(st: Dictionary) -> String:
	var t := int(st.get("time", client.state.tick)) if String(st.get("result", "")) != "" else client.state.tick
	t /= Defs.TICK_RATE
	return "%d:%02d" % [t / 60, t % 60]


func _show_result() -> void:
	var st := client.state.mission
	var won := String(st.get("result", "")) == "won"
	var value := Challenges.measure(id, client.state, client.faction) if _dev_value < 0 else _dev_value
	var args: Dictionary = session().call("parse_args") if session() else {}
	var res := Challenges.record(id, won, value, not args.has("screenshot"))
	_best_medal = maxi(_best_medal, int(res["medal"]))
	if hud and hud.get("pause_menu") is Control:
		hud.get("pause_menu").call("close")
	if card:
		card.open_result(id, won, res, String(st.get("why", "")))
	if narrator:
		narrator.call("say", ["chl_failed", "chl_bronze", "chl_silver", "chl_gold"][int(res["medal"])])


func _restart(boot: Dictionary, to_list := false) -> void:
	if to_list and session():
		session().set_meta(MENU_META, "challenges")
	get_tree().paused = false
	if main and main.has_method("_restart"):
		main.call("_restart", boot)
		return
	session().set_meta("boot", boot)
	await get_tree().process_frame
	session().call("shutdown")
	get_tree().reload_current_scene()


## Dev: finish at once with a given medal (the measured value set to just make it) or a loss.
func _dev_end(res: String) -> void:
	await get_tree().create_timer(0.5).timeout
	var r := Challenges.rule(id)
	match res:
		"gold", "silver":
			_dev_value = int(r.get(res, 0))
		"bronze":
			var by := String(r.get("by", "time"))
			_dev_value = int(r.get("silver", 0)) + (12 if Challenges.lower_is_better(by) else -12)
	if res == "lost":
		var why := "The Boss fell."
		if not objectives.fails.is_empty():
			why = String(objectives.fails[0].get("text", why))
		objectives._finish("lost", why)
	else:
		for o in objectives.objs:
			if not o["bonus"]:
				o["done"] = true
		objectives._finish("won", "")
