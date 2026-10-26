extends SceneTree
## Creature overlay smoke test: boots the main scene, spawns own, rival and hero creatures on
## the host and checks the faction dress, the level/HP tags, fighting and K.O. markers, a
## carried creature and the headhunt contract (CreatureLayer, CreatureTag, PaperPuppet, FxLayer).
##   godot --headless --path game -s res://tests/overlay_smoke.gd

var _fails := 0


func check(cond: bool, what: String) -> void:
	print(("  ok   " if cond else "  FAIL ") + what)
	if not cond:
		_fails += 1


func _initialize() -> void:
	_run.call_deferred()


func _wait(sec: float) -> void:
	await create_timer(sec).timeout


func _tag(world: WorldView, id: int) -> CreatureTag:
	return world.creatures._tags.get(id)


func _run() -> void:
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await _wait(0.6)
	var session: Node = root.get_node("Session")
	var client: Client = session.client
	var sim: Simulation = session.host.sim
	var world: WorldView = main.get_node("World")
	var f := client.faction
	var rival := 1 - f
	var h := client.state.factions[f].heart
	var spot := h + Vector2i(0, 2)
	for x in range(-1, 4):
		sim.emit({"t": GameState.Ev.TILE, "p": spot + Vector2i(x, 0), "k": Defs.Tile.FLOOR, "o": f, "h": 0,
			"e": client.state.grid.get_elev(h)})
	var mine := sim.spawn_creature(Defs.Creature.TROLL, f, spot, 3)
	var theirs := sim.spawn_creature(Defs.Creature.GOBLIN, rival, spot + Vector2i(1, 0), 2)
	var imp := sim.spawn_creature(Defs.Creature.IMP, f, spot + Vector2i(2, 0))
	var hero := sim.spawn_creature(Defs.Creature.ANGEL, Defs.HEROES, spot + Vector2i(3, 0))
	for c: Creature in client.state.creatures.values():
		sim.ai.brain(c)["wait"] = 1000000
	for c in [mine, theirs, imp, hero]:
		sim.ai.brain(c)["wait"] = 1000000
	await _wait(0.4)
	var layer := world.creatures

	# Faction dress.
	var pm := layer.get_puppet(mine.id)
	var pr := layer.get_puppet(theirs.id)
	check(pm != null and pr != null, "puppets exist")
	check(pr.get_node_or_null("TeamRing") != null, "a rival's creature stands in a keeper-coloured ring")
	check(pm.get_node_or_null("TeamRing") == null, "your own staff have no ring")
	var sil_r: Sprite3D = pr._parts["body"]["sil"]
	var sil_m: Sprite3D = pm._parts["body"]["sil"]
	check(sil_r.modulate != Color.WHITE and sil_m.modulate == Color.WHITE, "rival paper border is tinted, yours is white")
	check(pm._tie != null and pm._tie.visible, "your staff wear a tie")
	check(pr._tie != null and pr._tie.modulate.is_equal_approx(client.state.factions[rival].color), "the rival's tie is in its keeper's colour")
	var ph := layer.get_puppet(hero.id)
	check(ph._tie == null or not ph._tie.visible, "heroes wear no tie")

	# Tags: badges for staff, nothing for a healthy imp, bars only when hurt/fighting.
	var tm := _tag(world, mine.id)
	check(tm != null and tm.visible and tm.badge.visible, "staff show a level badge")
	check(tm != null and tm.level.text == "3", "the badge shows the level")
	check(tm != null and not tm.frame.visible, "no HP bar at full health")
	var ti := _tag(world, imp.id)
	check(ti == null or not ti.visible, "a healthy imp has no tag")
	sim.emit({"t": GameState.Ev.HP, "id": imp.id, "hp": 2})
	await _wait(0.3)
	ti = _tag(world, imp.id)
	check(ti != null and ti.visible and ti.frame.visible, "a hurt imp shows its tag with an HP bar")
	sim.emit({"t": GameState.Ev.STATE, "id": theirs.id, "s": Defs.CState.FIGHT, "tg": mine.tile})
	await _wait(0.3)
	var tr := _tag(world, theirs.id)
	check(tr != null and tr.frame.visible and tr.fight.visible, "fighting shows the HP bar and the crossed swords")
	check(tr != null and tr.badge.modulate.is_equal_approx(client.state.factions[rival].color), "the rival's badge is in its keeper's colour")

	# A hit: white flash and the impact FX don't break anything.
	sim.emit({"t": GameState.Ev.FX, "fx": "strike", "id": mine.id, "victim": theirs.id, "p": theirs.tile, "dmg": 4})
	await _wait(0.1)
	check(pr._hit_flash > 0.0, "the victim of a strike flashes")

	# Knocked out: K.O. label, stars and birds.
	sim.emit({"t": GameState.Ev.STATE, "id": theirs.id, "s": Defs.CState.DOWN, "tg": Vector2i(-1, -1)})
	sim.emit({"t": GameState.Ev.HP, "id": theirs.id, "hp": 0})
	await _wait(0.3)
	check(tr.ko.visible and pr._stars.visible and not pr._birds.is_empty(), "K.O.: label, stars and birds")

	# Headhunt: contract while onboarding, gone once hired.
	sim.emit({"t": GameState.Ev.FX, "fx": "headhunt_start", "id": theirs.id, "p": theirs.tile})
	await _wait(0.3)
	check(tr.contract != null and tr.contract.visible, "headhunt_start shows the NEW HIRE contract")
	sim.emit({"t": GameState.Ev.FX, "fx": "headhunted", "id": theirs.id, "f": f, "p": theirs.tile})
	await _wait(0.3)
	check(not tr.contract.visible, "headhunted removes the contract")

	# Carried over an imp's shoulders (a stand-in state until the SIM's CARRIED lands).
	var carried_state: int = Defs.CState.get("CARRIED", -1)
	if carried_state < 0:
		carried_state = 99
		PaperPuppet.CARRIED = carried_state
	sim.emit({"t": GameState.Ev.STATE, "id": mine.id, "s": carried_state, "tg": Vector2i(-1, -1)})
	sim.emit({"t": GameState.Ev.FX, "fx": "rescue_pickup", "id": imp.id, "v": mine.id, "p": imp.tile})
	await _wait(0.4)
	var pi := layer.get_puppet(imp.id)
	check(pm.position.y > pi.position.y + 1.0 and Vector2(pm.position.x, pm.position.z).distance_to(Vector2(pi.position.x, pi.position.z)) < 0.6,
		"a carried creature rides on the imp's shoulders")
	check(absf(pm._body_root.rotation.z) > 1.4, "a carried biped is held horizontal")
	check(tm.visible == false, "a carried creature shows no tag")
	sim.emit({"t": GameState.Ev.FX, "fx": "rescue_drop", "id": imp.id, "v": mine.id, "p": imp.tile})
	sim.emit({"t": GameState.Ev.STATE, "id": mine.id, "s": Defs.CState.IDLE, "tg": Vector2i(-1, -1)})
	await _wait(0.3)
	check(pm.scale.is_equal_approx(Vector3.ONE) and absf(pm.position.y - pi.position.y) < 1.0, "dropped: back on its feet at full size")

	# Rally flag FX: pulse rings on the floor.
	var before := world.fx.get_child_count()
	sim.emit({"t": GameState.Ev.FX, "fx": "rally", "f": f, "p": spot})
	await _wait(0.2)
	check(world.fx.get_child_count() >= before + 3, "rally FX sends out pulse rings")

	await _wait(0.3)
	print("OVERLAY SMOKE: ", "PASSED" if _fails == 0 else "FAILED (%d)" % _fails)
	quit(1 if _fails > 0 else 0)
