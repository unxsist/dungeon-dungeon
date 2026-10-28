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


func _screen(cam: Camera3D, g: Grid, p: Vector2i) -> Vector2:
	var at := TerrainMesher.tile_center(g, p)
	if Defs.is_solid(g.get_kind(p)):
		at.y = TerrainMesher.base_y(g, p)
	return cam.unproject_position(at)


func _press(hand: HandController, screen: Vector2, pressed: bool) -> void:
	hand.pointer_override = screen
	await process_frame
	await process_frame
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = pressed
	ev.position = screen
	hand._unhandled_input(ev)


## Diggable tiles in a rectangle and how many of them I have marked.
func _dig_count(g: Grid, f: int, a: Vector2i, b: Vector2i) -> Vector2i:
	var n := Vector2i.ZERO
	for y in range(mini(a.y, b.y), maxi(a.y, b.y) + 1):
		for x in range(mini(a.x, b.x), maxi(a.x, b.x) + 1):
			var p := Vector2i(x, y)
			if Defs.is_diggable(g.get_kind(p)):
				n.x += 1
				if g.is_marked_by(p, f):
					n.y += 1
	return n


## A diggable tile with `n` diggable tiles in a row towards +x, near the heart.
func _earth_run(g: Grid, from: Vector2i, n: int) -> Vector2i:
	for r in range(3, 14):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var p := from + Vector2i(dx, dy)
				var ok := true
				for k in n:
					var q := p + Vector2i(k, 0)
					if not g.in_bounds(q) or not Defs.is_diggable(g.get_kind(q)) or g.marks[g.idx(q)] != 0:
						ok = false
						break
				if ok:
					return p
	return Vector2i(-1, -1)


## The ways a dig drag used to get lost: released over the HUD or off the map, a release that
## never arrived, drags that begin on floor, and clicks on rock next to a working imp.
func _drag_checks(client: Client, hand: HandController, cam: Camera3D, g: Grid, me: Faction) -> void:
	var f := client.faction
	# Released off the map: the drag ends on the last tile it was over.
	var a := _earth_run(g, me.heart, 3)
	await _press(hand, _screen(cam, g, a), true)
	hand.pointer_override = _screen(cam, g, a + Vector2i(2, 0))
	await process_frame
	await process_frame
	await _press(hand, Vector2(800, -4000), false)
	await _wait(0.3)
	check(hand.hover_tile.x < 0 and _dig_count(g, f, a, a + Vector2i(2, 0)) == Vector2i(3, 3), "a drag released off the map still marks")

	# A press whose release never came: the next press starts over.
	var b := _earth_run(g, me.heart, 2)
	await _press(hand, _screen(cam, g, b), true)
	var c := _earth_run(g, me.heart, 2)
	if c == b:
		c = _earth_run(g, me.heart + Vector2i(0, 5), 2)
	await _press(hand, _screen(cam, g, c), true)
	await _press(hand, _screen(cam, g, c + Vector2i(1, 0)), false)
	await _wait(0.3)
	check(_dig_count(g, f, c, c + Vector2i(1, 0)).y == 2, "a stale drag does not swallow the next one")

	# A drag that begins on the floor marks the rock inside it.
	var floor_tile := me.heart + Vector2i(2, 2)
	var far := Vector2i(-1, -1)
	for r in range(1, 6):
		var q := floor_tile + Vector2i(r, r)
		if g.in_bounds(q) and _dig_count(g, f, floor_tile, q).x - _dig_count(g, f, floor_tile, q).y >= 2:
			far = q
			break
	if far.x >= 0:
		await _press(hand, _screen(cam, g, floor_tile), true)
		await _press(hand, _screen(cam, g, far), false)
		await _wait(0.3)
		var n := _dig_count(g, f, floor_tile, far)
		check(n.x == n.y, "a drag that starts on floor marks the rock inside (%d/%d)" % [n.y, n.x])
	# ...and a click on the floor marks nothing.
	await _press(hand, _screen(cam, g, me.heart + Vector2i(1, 1)), true)
	await _press(hand, _screen(cam, g, me.heart + Vector2i(1, 1)), false)
	check(not hand.dragging(), "a click on floor leaves no drag behind")

	# A click on rock right next to an imp marks the rock instead of grabbing the imp.
	var rock := _earth_run(g, me.heart, 1)
	var imp: Creature = null
	for cr: Creature in client.state.creatures.values():
		if cr.faction == f and cr.kind == Defs.Creature.IMP and cr.state != Defs.CState.HELD:
			imp = cr
			break
	var beside := Vector2i(-1, -1)
	for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		if g.in_bounds(rock + d) and g.is_walkable(rock + d):
			beside = rock + d
			break
	if imp and beside.x >= 0:
		var sim: Simulation = root.get_node("Session").host.sim
		sim.emit({"t": GameState.Ev.PLACE, "id": imp.id, "p": beside})
		await _wait(0.3)
		await _press(hand, _screen(cam, g, rock), true)
		await _press(hand, _screen(cam, g, rock), false)
		await _wait(0.3)
		check(not me.hand.has(imp.id) and g.is_marked_by(rock, f), "a click on rock next to an imp marks the rock")
	hand.pointer_override = Vector2(-1, -1)


## Fog of war (Explore): tools can't target uncharted tiles, dig orders reach only DIG_REACH into
## the fog, uncharted tiles and points of interest get a card, effects in the fog don't show and
## neutral creatures are "Unaffiliated".
func _fog_checks(main: Node, client: Client, world: WorldView) -> void:
	var hand := world.hand
	var cam := world.rig.camera
	var g := client.state.grid
	var f := client.faction
	var st := client.state
	var sim: Simulation = root.get_node("Session").host.sim
	check(Explore.fog_on(st), "the default match has fog of war")
	# A diggable uncharted tile far beyond dig reach, and an uncharted floor tile.
	var deep := Vector2i(-1, -1)
	var dark_floor := Vector2i(-1, -1)
	for i in g.kind.size():
		if Explore.known(st, f, i):
			continue
		if deep.x < 0 and Defs.is_diggable(g.kind[i]) and not Explore.can_dig(st, f, i):
			deep = g.pos(i)
		if dark_floor.x < 0 and g.is_walkable(g.pos(i)):
			dark_floor = g.pos(i)
	check(deep.x >= 0 and dark_floor.x >= 0, "the map has uncharted rock and floor")
	world.rig.focus(TerrainMesher.tile_center(g, deep), true)
	await _wait(0.3)
	hand.set_mode(HandController.Mode.HAND)
	hand.pointer_override = _screen(cam, g, deep)
	await process_frame
	await process_frame
	check(hand.hover_tile == deep, "the pointer is over the uncharted rock")
	check(hand.cursor_name() == "no", "no pickaxe deep in the fog (%s)" % hand.cursor_name())
	await _press(hand, _screen(cam, g, deep), true)
	await _press(hand, _screen(cam, g, deep), false)
	await _wait(0.3)
	check(not hand.dragging() and not g.is_marked_by(deep, f), "a click deep in the fog marks nothing")
	check(not hand._can_cast_at(dark_floor), "spells can't target uncharted floor")
	hand.set_mode(HandController.Mode.TRAP, Defs.Trap.RED_TAPE)
	check(not hand._can_trap(dark_floor), "traps can't go on uncharted floor")
	hand.set_mode(HandController.Mode.SUMMON)
	check(not hand._can_place(dark_floor), "imps can't be summoned into the fog")
	hand.set_mode(HandController.Mode.HAND)
	# Cards: uncharted ground and a point of interest.
	var d := RoomInfo.describe(client, deep)
	check(d.get("title", "") == "Uncharted" and d.get("icon") != null, "uncharted tiles get a card (%s)" % d.get("title", ""))
	var hud: Node = main.find_child("Hud", true, false)
	hud.set("_room_hover", deep)
	hud.set("_room_hover_time", 10.0)
	var shown: Dictionary = hud.call("_room_info", 0.1)
	check(shown.get("title", "") == "Uncharted", "hovering the fog shows the Uncharted card")
	var h := client.my_faction().heart
	var gem := h + Vector2i(0, -3)
	sim.emit({"t": GameState.Ev.TILE, "p": gem, "k": Defs.Tile.GEM, "o": -1, "h": 0, "e": g.get_elev(h)})
	sim.emit({"t": GameState.Ev.REVEAL, "f": f, "i": PackedInt32Array([g.idx(gem)])})
	await _wait(0.3)
	d = RoomInfo.describe(client, gem)
	check(d.get("title", "") == "Gem Seam" and not (d.get("lines", []) as Array).is_empty(), "a gem seam gets a card with its yield")
	# Effects of others' doing in the fog don't show; your own (and ones in sight) do.
	var rival := (f + 1) % st.factions.size()
	check(world.fx.in_fog({"t": GameState.Ev.FX, "fx": "hit", "p": deep, "f": rival}), "a rival's hit in the fog is hidden")
	check(not world.fx.in_fog({"t": GameState.Ev.FX, "fx": "hit", "p": deep, "f": f}), "your own effects always show")
	check(not world.fx.in_fog({"t": GameState.Ev.FX, "fx": "hit", "p": h, "f": rival}), "effects in sight show")
	# Neutral staff are nobody's. (A stand-alone creature: a real applicant inside your territory
	# signs on with you at once.)
	var temp := Creature.new()
	temp.kind = Defs.Creature.GOBLIN
	temp.faction = Defs.NEUTRAL
	temp.level = 1
	temp.hp = Defs.max_hp(temp.kind, 1)
	var card: Node = hud.get("card")  # (untyped: the HUD compiles against the Session autoload)
	card.call("show_creature", temp, false)
	var sub: String = (card.get("_sub") as Label).text
	check(sub.contains("Unaffiliated"), "the card says a neutral creature is Unaffiliated (%s)" % sub)
	world.rig.focus(TerrainMesher.tile_center(g, h), true)
	hand.pointer_override = Vector2(-1, -1)
	await _wait(0.3)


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
	# Hovering it: the HUD's info line and file box describe it.
	var hud: Node = main.find_child("Hud", true, false)
	for i in 30:  # (it may be walking: aim again every frame)
		hand.pointer_override = cam.unproject_position(puppet.global_position + Vector3(0, 0.8, 0))
		await process_frame
		if hand.hover_creature == imp_id and hud.get("_banner").visible and hud.get("card").visible:
			break
	var kind := client.state.get_creature(imp_id).kind
	check(hand.hover_creature == imp_id and hud.get("_banner").visible
		and (hud.get("_banner_title") as Label).text == ProfileRows.display_name(client.state.get_creature(imp_id)),
		"hovering a creature fills the info line (with its name; DRAMA)")
	check(hud.get("card").visible, "...and the console's file box")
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
	await _drag_checks(client, hand, cam, g, me)

	# Cursors: one per tool, all of them on disk.
	for n: String in HandController.CURSORS:
		check(ResourceLoader.exists(HandController.CURSORS[n][0]), "cursor art for %s" % n)
	var rock := _earth_run(g, me.heart, 1)
	hand.pointer_override = _screen(cam, g, rock)
	await process_frame
	await process_frame
	check(hand.cursor_name() == "dig", "the pickaxe over rock (%s)" % hand.cursor_name())
	hand.set_mode(HandController.Mode.BUILD, Defs.Room.LAIR)
	await process_frame
	check(hand.cursor_name() == "no", "build mode over rock says no (%s)" % hand.cursor_name())
	hand.set_mode(HandController.Mode.HAND)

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

	# The office rooms sit on Shift + the classic room keys, and follow rebinding.
	var shift_key := InputEventKey.new()
	shift_key.physical_keycode = KEY_2
	shift_key.shift_pressed = true
	shift_key.pressed = true
	hand._unhandled_input(shift_key)
	check(hand.mode == HandController.Mode.BUILD and hand.build_room == Defs.Room.HR_OFFICE, "Shift+2 enters HR Office build mode")
	shift_key.physical_keycode = KEY_5
	hand._unhandled_input(shift_key)
	check(hand.build_room == Defs.Room.SERVER, "Shift+5 builds the Server Room")
	hand.set_mode(HandController.Mode.HAND)
	Keybinds.bind(&"build_conference", 0, KEY_H)
	var h_key := InputEventKey.new()
	h_key.physical_keycode = KEY_H
	h_key.pressed = true
	hand._unhandled_input(h_key)
	check(hand.mode == HandController.Mode.BUILD and hand.build_room == Defs.Room.CONFERENCE, "a rebound key builds its room")
	hand.set_mode(HandController.Mode.HAND)
	shift_key.physical_keycode = KEY_4
	hand._unhandled_input(shift_key)
	check(hand.mode == HandController.Mode.HAND, "its old Shift+4 is free again")
	check(UiCatalog.room_hotkey(Defs.Room.CONFERENCE) == Keybinds.key_name(KEY_H) and UiCatalog.room_hotkey(Defs.Room.HR_OFFICE) == "Shift+2",
		"room hotkey labels follow the bindings (%s, %s)" % [UiCatalog.room_hotkey(Defs.Room.CONFERENCE), UiCatalog.room_hotkey(Defs.Room.HR_OFFICE)])
	Keybinds.reset()
	hand.set_mode(HandController.Mode.HAND)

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

	await _fog_checks(main, client, world)

	print("VIEW SMOKE: ", "PASSED" if _fails == 0 else "FAILED (%d)" % _fails)
	quit(1 if _fails > 0 else 0)
