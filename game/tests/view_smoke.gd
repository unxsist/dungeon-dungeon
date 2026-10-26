extends SceneTree
## End-to-end input smoke test: boots the real main scene and drives the hand.
##   godot --headless --path game -s res://tests/view_smoke.gd

var _fails := 0


func check(cond: bool, what: String) -> void:
	print(("  ok   " if cond else "  FAIL ") + what)
	if not cond:
		_fails += 1


func _initialize() -> void:
	_run.call_deferred()


func _wait(sec: float) -> void:
	await create_timer(sec).timeout


func _click(hand: HandController, screen: Vector2, button: int, release: bool = true) -> void:
	hand.pointer_override = screen
	await process_frame
	await process_frame
	var ev := InputEventMouseButton.new()
	ev.button_index = button
	ev.pressed = true
	ev.position = screen
	hand._unhandled_input(ev)
	if release:
		var up := ev.duplicate()
		up.pressed = false
		hand._unhandled_input(up)


func _run() -> void:
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await _wait(0.5)
	var client: Client = root.get_node("Session").client
	check(client.is_ready(), "client has state")
	var world: WorldView = main.get_node("World")
	var hand := world.hand
	var cam := world.rig.camera
	var me := client.my_faction()
	var g := client.state.grid

	# Pick up an imp by clicking on it.
	var imp_id := -1
	for c: Creature in client.state.creatures.values():
		if c.faction == client.faction and c.state != Defs.CState.HELD:
			imp_id = c.id
			break
	var puppet := world.creatures.get_puppet(imp_id)
	await _click(hand, cam.unproject_position(puppet.global_position + Vector3(0, 0.8, 0)), MOUSE_BUTTON_LEFT)
	await _wait(0.3)
	check(me.hand.has(imp_id), "LMB on imp picks it up")

	# Drop it on the heart room.
	var target := me.heart + Vector2i(2, 2)
	await _click(hand, cam.unproject_position(TerrainMesher.tile_center(g, target)), MOUSE_BUTTON_RIGHT)
	await _wait(0.3)
	check(me.hand.is_empty(), "RMB drops it")
	check(client.state.get_creature(imp_id).tile == target, "dropped on the tile under the cursor")

	# Slap it.
	await _wait(1.0)
	puppet = world.creatures.get_puppet(imp_id)
	await _click(hand, cam.unproject_position(puppet.global_position + Vector3(0, 0.8, 0)), MOUSE_BUTTON_RIGHT)
	await _wait(0.3)
	check(client.state.get_creature(imp_id).slapped_until > client.state.tick, "RMB on imp slaps it")

	# Drag-mark a block of earth next to the heart room.
	var a := me.heart + Vector2i(3, -1)
	var b := me.heart + Vector2i(4, 1)
	await _click(hand, cam.unproject_position(TerrainMesher.tile_center(g, a) + Vector3(0, 3, 0)), MOUSE_BUTTON_LEFT, false)
	hand.pointer_override = cam.unproject_position(TerrainMesher.tile_center(g, b) + Vector3(0, 3, 0))
	await process_frame
	await process_frame
	var up := InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	up.pressed = false
	hand._unhandled_input(up)
	await _wait(0.3)
	var marked := 0
	for y in range(a.y, b.y + 1):
		for x in range(a.x, b.x + 1):
			if g.is_marked_by(Vector2i(x, y), client.faction) or not Defs.is_diggable(g.get_kind(Vector2i(x, y))):
				marked += 1
	check(marked == 6, "drag marks a 2x3 block for digging (%d/6)" % marked)

	# Summon an imp.
	var imps := client.state.count_creatures(client.faction, Defs.Creature.IMP)
	var key := InputEventKey.new()
	key.physical_keycode = KEY_1
	key.pressed = true
	hand._unhandled_input(key)
	check(hand.mode == HandController.Mode.SUMMON, "1 enters summon mode")
	await _click(hand, cam.unproject_position(TerrainMesher.tile_center(g, me.heart + Vector2i(-2, 2))), MOUSE_BUTTON_LEFT)
	await _wait(0.3)
	check(client.state.count_creatures(client.faction, Defs.Creature.IMP) == imps + 1, "LMB in summon mode summons an imp")

	# Build a Lair by dragging in build mode (claim the floor host-side first).
	key.physical_keycode = KEY_ESCAPE
	hand._unhandled_input(key)
	var sim: Simulation = root.get_node("Session").host.sim
	var la := me.heart + Vector2i(3, -1)
	var lb := me.heart + Vector2i(4, 1)
	for y in range(la.y, lb.y + 1):
		for x in range(la.x, lb.x + 1):
			var p := Vector2i(x, y)
			sim.emit({"t": GameState.Ev.TILE, "p": p, "k": Defs.Tile.FLOOR, "o": client.faction, "h": 0, "e": g.get_elev(me.heart)})
	await _wait(0.3)
	var gold_before := me.gold
	key.physical_keycode = KEY_3
	hand._unhandled_input(key)
	check(hand.mode == HandController.Mode.BUILD and hand.build_room == Defs.Room.LAIR, "3 enters Lair build mode")
	await _click(hand, cam.unproject_position(TerrainMesher.tile_center(g, la)), MOUSE_BUTTON_LEFT, false)
	hand.pointer_override = cam.unproject_position(TerrainMesher.tile_center(g, lb))
	await process_frame
	await process_frame
	var release := InputEventMouseButton.new()
	release.button_index = MOUSE_BUTTON_LEFT
	release.pressed = false
	hand._unhandled_input(release)
	await _wait(0.3)
	var lair := 0
	for y in range(la.y, lb.y + 1):
		for x in range(la.x, lb.x + 1):
			if g.get_room(Vector2i(x, y)) == Defs.Room.LAIR:
				lair += 1
	check(lair == 6, "drag in build mode builds a 2x3 Lair (%d/6)" % lair)
	check(me.gold == gold_before - 6 * int(Defs.room_prop(Defs.Room.LAIR, "cost")), "building costs gold")
	var beds := 0
	for n: Node in world.room_decor.find_children("*", "", true, false):
		if n.get_parent() and String(n.get_parent().name).begins_with("Room_") and n.get_child_count() > 0:
			beds += 1
	check(beds >= 6, "the new Lair is furnished (%d pieces)" % beds)
	check(world.room_decor.use_spot(la)["lie"], "sleepers lie down on Lair furniture")

	# Order a trap: trap mode, click on claimed floor -> a blueprint (with a ghost in the view).
	var spot := me.heart + Vector2i(5, 0)
	sim.emit({"t": GameState.Ev.TILE, "p": spot, "k": Defs.Tile.FLOOR, "o": client.faction, "h": 0, "e": g.get_elev(me.heart)})
	await _wait(0.3)
	hand.set_mode(HandController.Mode.TRAP, Defs.Trap.RED_TAPE)
	await _click(hand, cam.unproject_position(TerrainMesher.tile_center(g, spot)), MOUSE_BUTTON_LEFT)
	await _wait(0.3)
	var rec := client.state.arsenal.trap_at(spot)
	check(rec.get("s", -1) == Defs.TrapState.BLUEPRINT, "LMB in trap mode places a blueprint")
	check(world.traps._items.has(spot) and world.traps._items[spot]["ghost"], "the blueprint shows as a ghost")
	hand.set_mode(HandController.Mode.DISMANTLE)
	await _click(hand, cam.unproject_position(TerrainMesher.tile_center(g, spot)), MOUSE_BUTTON_LEFT)
	await _wait(0.3)
	check(not client.state.arsenal.traps.has(spot), "LMB in dismantle mode cancels it")

	print("VIEW SMOKE: ", "PASSED" if _fails == 0 else "FAILED (%d)" % _fails)
	quit(1 if _fails > 0 else 0)
