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

	# Tags only when they matter: nothing over healthy staff, the tag on hover / selection, every
	# tag while the show-tags key (Alt) is held; bars when hurt or fighting.
	var tm := _tag(world, mine.id)
	check(tm == null or not tm.visible, "healthy staff show no tag")
	var hud: Node = main.find_child("Hud", true, false)  # (untyped: Hud compiles against the Session autoload)
	hud.set("selected_id", mine.id)
	await _wait(0.1)
	tm = _tag(world, mine.id)
	check(tm != null and tm.visible and tm.badge.visible and tm.frame.visible, "the selected creature shows its badge and HP bar")
	check(tm != null and tm.level.text == "3", "the badge shows the level")
	hud.set("selected_id", -1)
	await _wait(0.1)
	check(not tm.visible, "...and hides it again once unselected")
	var ti := _tag(world, imp.id)
	check(ti == null or not ti.visible, "a healthy imp has no tag")
	Input.action_press(&"show_tags")
	await _wait(0.1)
	ti = _tag(world, imp.id)
	check(ti != null and ti.visible and _tag(world, mine.id).visible and _tag(world, hero.id) != null and _tag(world, hero.id).visible,
		"holding the show-tags key (%s) shows every tag" % Keybinds.label(&"show_tags"))
	Input.action_release(&"show_tags")
	await _wait(0.1)
	check(not ti.visible and not tm.visible, "letting go hides them again")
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
	# (The flash fades in a sixth of a second: watch every frame, a busy machine skips some.)
	var flashed := false
	for i in 60:
		await process_frame
		flashed = flashed or pr._hit_flash > 0.0
		if flashed:
			break
	check(flashed, "the victim of a strike flashes")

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
	check(pm.hoisted and pi.hoist > 0.0 and pm.position.y > pi.position.y + pi.top() * 0.9,
		"a troll is too big for an imp's back: hoisted overhead")
	check(absf(pi._pivots["arm_front"].rotation_degrees.z) > 120.0, "the imp holds it up with its arms (%.0f)" % pi._pivots["arm_front"].rotation_degrees.z)
	check(tm.visible and tm.ko.visible and tm.position.y > pm.position.y, "a carried creature shows its tag (K.O.) over the load")
	sim.emit({"t": GameState.Ev.FX, "fx": "rescue_drop", "id": imp.id, "v": mine.id, "p": imp.tile})
	sim.emit({"t": GameState.Ev.STATE, "id": mine.id, "s": Defs.CState.IDLE, "tg": Vector2i(-1, -1)})
	await _wait(0.3)
	check(pm.scale.is_equal_approx(Vector3.ONE) and absf(pm.position.y - pi.position.y) < 1.0, "dropped: back on its feet at full size")

	# A crowd: tags of creatures on the same tile stack instead of overlapping (QA: with Alt held;
	# without it a big fight thins its tags out, below).
	layer.show_all_tags = true
	var crowd: Array[Creature] = []
	for n in 4:
		var c := sim.spawn_creature(Defs.Creature.GOBLIN, rival if n % 2 else f, spot + Vector2i(1, 0), 2)
		sim.ai.brain(c)["wait"] = 1000000
		crowd.append(c)
	await _wait(0.3)
	for c in crowd:
		sim.emit({"t": GameState.Ev.STATE, "id": c.id, "s": Defs.CState.FIGHT, "tg": spot})
	await _wait(0.3)
	var cam := world.rig.camera
	var pile := spot + Vector2i(1, 0)
	var rects: Array[Rect2] = []
	for c: Creature in client.state.creatures.values():
		var t := _tag(world, c.id)
		if c.tile == pile and t and t.visible:
			var e := t.extent()
			var k := t.basis.get_scale().x
			var at := Vector2(t.position.dot(cam.global_transform.basis.x), t.position.dot(cam.global_transform.basis.y))
			rects.append(Rect2(at + e.position * k, e.size * k))
	var clear := rects.size() >= 4
	for i in rects.size():
		for j in range(i + 1, rects.size()):
			clear = clear and not rects[i].grow(-0.01).intersects(rects[j].grow(-0.01))
	check(clear, "four fighters (and a K.O.) on one tile: their tags don't overlap (%d tags)" % rects.size())
	# A bigger crowd: the pile stops at CreatureLayer.MAX_STACK, its higher tags fade.
	for n in 4:
		var c := sim.spawn_creature(Defs.Creature.GOBLIN, rival if n % 2 else f, pile, 2)
		sim.ai.brain(c)["wait"] = 1000000
		crowd.append(c)
	await _wait(0.3)
	for c in crowd:
		sim.emit({"t": GameState.Ev.STATE, "id": c.id, "s": Defs.CState.FIGHT, "tg": spot})
	await _wait(0.3)
	var shown := 0
	var faded := 0
	for c: Creature in client.state.creatures.values():
		var t := _tag(world, c.id)
		if c.tile == pile and t and t.visible:
			shown += 1
			if t.frame.modulate.a < 0.99:
				faded += 1
	check(shown == CreatureLayer.MAX_STACK and faded == CreatureLayer.MAX_STACK - 1,
		"nine creatures on one tile: a pile of %d tags, the higher ones faded (%d shown, %d faded)" % [CreatureLayer.MAX_STACK, shown, faded])
	# QA: without Alt, a fight of CombatFeel.CROWD_FIGHT or more shows tags only for your own hurt
	# staff, the hovered or selected one and knock-outs; the zone and the readout carry the rest.
	layer.show_all_tags = false
	var hurt_mine: Creature = crowd[0]
	var hurt_theirs: Creature = crowd[1]
	sim.emit({"t": GameState.Ev.HP, "id": hurt_mine.id, "hp": hurt_mine.hp / 2})
	sim.emit({"t": GameState.Ev.HP, "id": hurt_theirs.id, "hp": hurt_theirs.hp / 2})
	await _wait(0.6)
	var big_fight: bool = layer.crowded.has(crowd[2].id)
	var tagged: Array[int] = []
	for c: Creature in crowd:
		var t := _tag(world, c.id)
		if t and t.visible:
			tagged.append(c.id)
	check(big_fight, "an eight-creature fight counts as crowded")
	check(tagged == [hurt_mine.id], "in a big fight only your own hurt staff keep a tag (%s)" % [tagged])
	hud.set("selected_id", crowd[3].id)
	await _wait(0.2)
	var sel_tag := _tag(world, crowd[3].id)
	check(sel_tag != null and sel_tag.visible, "... and the selected one")
	hud.set("selected_id", -1)

	# Meetings: staff standing in a Conference Room while one is on listen (chin in hand).
	var listener := layer.get_puppet(crowd[0].id)
	listener.meeting = true
	listener.anim_state = Defs.CState.IDLE
	listener._meeting_pose(1.0)
	check(absf(listener._pivots["arm_front"].rotation_degrees.z) > 90.0 or absf(listener._pivots["arm_back"].rotation_degrees.z) > 90.0
		or listener._zzz.visible, "meeting attendees listen (a hand at the chin or up), or doze off")
	listener.meeting = false

	# Casual Friday: ties come off (and fly away), back on afterwards.
	var tie_on := pm._tie != null and pm._tie.visible
	var t0 := client.state.tick
	sim.emit({"t": GameState.Ev.CORP, "e": "casual_friday", "s": t0, "u": t0 + 400, "n": -1})
	await _wait(0.4)
	var flying := 0
	for n: Node in layer.get_children():
		if n.get_child_count() == 1 and n.get_child(0) is Sprite3D and not n is PaperPuppet and not n is CreatureTag:
			flying += 1
	check(tie_on and not pm._tie.visible and pm.casual, "Casual Friday: ties come off")
	check(flying >= 1, "and fly away (%d)" % flying)
	sim.emit({"t": GameState.Ev.CORP, "e": "", "s": 0, "u": 0, "n": -1})
	await _wait(0.3)
	check(not pm.casual, "the dress code is back afterwards")

	# Rally flag FX: pulse rings on the floor.
	var before := world.fx.get_child_count()
	sim.emit({"t": GameState.Ev.FX, "fx": "rally", "f": f, "p": spot})
	await _wait(0.2)
	check(world.fx.get_child_count() >= before + 3, "rally FX sends out pulse rings")

	await _wait(0.3)
	print("OVERLAY SMOKE: ", "PASSED" if _fails == 0 else "FAILED (%d)" % _fails)
	quit(1 if _fails > 0 else 0)
