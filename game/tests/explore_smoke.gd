extends SceneTree
## Explore smoke test: boots a match with fog of war and points of interest, and checks the
## fog in the terrain (uncharted material, reveals rebuilding chunks), the "?" marks and props of
## points of interest, hidden rival creatures and landmarks, the minimap, the corporate event
## banner with its pinned memo, and a crate opening on the client.
##   godot --headless --path game -s res://tests/explore_smoke.gd

var _fails := 0


func check(cond: bool, what: String) -> void:
	print(("  ok   " if cond else "  FAIL ") + what)
	if not cond:
		_fails += 1


func _initialize() -> void:
	_run.call_deferred()


func _wait(sec: float) -> void:
	await create_timer(sec).timeout


func _uses_material(terrain: TerrainView, key: String) -> bool:
	var mat: Material = terrain._materials.get(key)
	if not mat:
		return false
	for mi: MeshInstance3D in terrain._chunks.values():
		for s in mi.mesh.get_surface_count():
			if mi.mesh.surface_get_material(s) == mat:
				return true
	return false


func _run() -> void:
	var session: Node = root.get_node("Session")
	session.set_meta("boot", {"mode": "single", "seed": 7, "size": "medium", "keepers": 2, "heroes": false,
		"ai": "easy", "fog": true, "events": true})
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await _wait(0.8)
	var client: Client = session.client
	var sim: Simulation = session.host.sim
	var world: WorldView = main.get_node("World")
	var hud: Node = main.find_child("Hud", true, false)  # (untyped: Hud compiles against the Session autoload)
	var f := client.faction
	var g := client.state.grid
	var me := client.state.factions[f]
	var rival := client.state.factions[1 - f]
	check(Explore.fog_on(client.state), "the match has fog of war")
	check(_uses_material(world.terrain, "fog"), "uncharted tiles are drawn as fog")

	# Points of interest: uncharted ones get a "?" over the fog.
	var pois := world.terrain.pois
	var marks := 0
	for it: Dictionary in pois._items.values():
		for n: Node in it["nodes"]:
			if n is Sprite3D:
				marks += 1
	check(marks >= 4, "uncharted points of interest show a \"?\" (%d)" % marks)

	# Rival landmarks and creatures stay hidden in the fog.
	await _wait(0.5)
	var boss_root: Node3D = world.props.get_node_or_null("Heart_%d" % rival.id)
	check(boss_root != null and not boss_root.visible, "the rival's Boss is hidden in the fog")
	var spy := sim.spawn_creature(Defs.Creature.TROLL, rival.id, rival.heart + Vector2i(0, 2))
	sim.ai.brain(spy)["wait"] = 1000000
	await _wait(0.6)
	var pup := world.creatures.get_puppet(spy.id)
	check(pup != null and not pup.visible, "a rival creature outside your sight is not drawn")

	# A crate next to the base: revealed, given a prop, then opened by claiming next to it.
	var h := me.heart
	var at := h + Vector2i(0, 4)
	sim.emit({"t": GameState.Ev.TILE, "p": at, "k": Defs.Tile.CRATE, "o": -1, "h": Defs.Loot.SOULS, "e": g.get_elev(h)})
	sim.emit({"t": GameState.Ev.REVEAL, "f": f, "i": PackedInt32Array([g.idx(at)])})
	sim.explore.rescan()
	await _wait(0.4)
	var it: Dictionary = pois._items.get(g.idx(at), {})
	var prop := false
	for n: Node in it.get("nodes", []):
		if not n is Sprite3D:
			prop = true
	check(prop, "a charted crate gets its 3D prop")
	var souls := client.my_faction().souls
	sim.emit({"t": GameState.Ev.TILE, "p": h + Vector2i(0, 3), "k": Defs.Tile.FLOOR, "o": f, "h": 0, "e": g.get_elev(h)})
	await _wait(0.8)
	check(g.get_kind(at) == Defs.Tile.FLOOR and client.my_faction().souls >= souls + 100, "the crate opened and paid out")
	check(not pois._items.has(g.idx(at)), "the crate's prop is gone")

	# Digging explores: the chunk around a newly explored tile is rebuilt.
	var before := 0
	for v in g.explored:
		if v & (1 << f):
			before += 1
	client.send_command({"c": Simulation.Cmd.MARK_DIG, "a": h + Vector2i(-6, -6), "b": h + Vector2i(6, -3), "on": true})
	await _wait(6.0)
	var after := 0
	for v in g.explored:
		if v & (1 << f):
			after += 1
	check(after > before, "the client's fog lifts as the imps dig (%d -> %d tiles)" % [before, after])

	# Corporate event: a banner, then the pinned memo while it runs.
	sim.corp.announce("office_party", 20)
	await _wait(0.3)
	check(hud.get("banners")._busy, "the event is announced with a banner")
	await _wait(5.5)
	check(hud.get("banners")._memo and hud.get("banners")._memo.visible, "the running event is pinned under the resource bar")
	check(UiCatalog.notice_icon("MEMO from Head Office: Office Party in 10 seconds.") == "ev_office_party", "event memos get their icon")

	# The minimap draws without errors with fog and points of interest.
	check(hud.get("minimap")._pois.size() >= 4, "the minimap lists points of interest")
	print("EXPLORE SMOKE: %s" % ("PASSED" if _fails == 0 else "FAILED (%d)" % _fails))
	quit(1 if _fails > 0 else 0)
