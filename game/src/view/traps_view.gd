class_name TrapsView
extends Node3D
## Traps and doors from the client mirror (GameState.arsenal.traps), modelled in
## art/blender/traps.py and animated here:
##   - blueprints are translucent ghosts in the keeper's colour (a crate bobs over the ones
##     the Workshop has crafted, waiting for an imp), imps carry crates over their heads;
##   - doors swing open while one of their keeper's creatures is next to them (the vault
##     wheel spins), shake when hit;
##   - the shredder's blades pop up and spin, red tape unrolls, the alarm bell swings and
##     its lamp flashes when they fire (FX "trap_fire").
## Enemies don't see a trap until it has fired once ("seen"). Particles and text live in FxLayer.

const OPEN_SPEED := 4.0
const OPEN_ANGLE := deg_to_rad(88.0)
const RING_SEC := 4.0

var client: Client
var creatures: CreatureLayer
## Vector2i -> view state of one trap or door
var _items: Dictionary = {}
## creature id -> crate node carried overhead
var _crates: Dictionary = {}
var _cursor: Node3D
var _cursor_kind := -1
var _cursor_ok := true
var _ghost_mats: Dictionary = {}  # Color -> StandardMaterial3D
var _t := 0.0


func setup(c: Client, creature_layer: CreatureLayer) -> void:
	client = c
	creatures = creature_layer
	for n in get_children():
		n.queue_free()
	_items.clear()
	_crates.clear()
	_cursor = null
	_cursor_kind = -1
	if not client.events_applied.is_connected(_on_events):
		client.events_applied.connect(_on_events)
	for p: Vector2i in client.state.arsenal.traps:
		_sync(p)


func _on_events(events: Array) -> void:
	for ev: Dictionary in events:
		match ev["t"]:
			GameState.Ev.TRAP:
				_sync(ev["p"])
			GameState.Ev.TILE:
				# A wall dug out next to a door may turn it: re-place it.
				for d in Grid.DIRS4:
					if _items.has(ev["p"] + d) and _items[ev["p"] + d]["door"]:
						_orient(_items[ev["p"] + d], ev["p"] + d)
			GameState.Ev.FX:
				var it: Dictionary = _items.get(ev.get("p", Vector2i(-1, -1)), {})
				if it.is_empty():
					continue
				match ev["fx"]:
					"trap_fire":
						it["fired"] = _t
					"door_hit":
						it["hit"] = _t


func _sync(p: Vector2i) -> void:
	var rec := client.state.arsenal.trap_at(p)
	var it: Dictionary = _items.get(p, {})
	if rec.is_empty():
		if not it.is_empty():
			it["root"].queue_free()
			_items.erase(p)
		return
	var ghost := int(rec["s"]) != Defs.TrapState.ARMED
	if it.is_empty() or it["kind"] != rec["k"] or it["ghost"] != ghost:
		if not it.is_empty():
			it["root"].queue_free()
		it = _make(p, rec, ghost)
		_items[p] = it
	it["rec"] = rec


func _make(p: Vector2i, rec: Dictionary, ghost: bool) -> Dictionary:
	var kind: int = rec["k"]
	var root := Node3D.new()
	add_child(root)
	var model := Models.instance(String(Defs.trap_prop(kind, "model")))
	root.add_child(model)
	var f: int = rec["f"]
	var col := GameSettings.keeper_color(f, client.state)
	if ghost:
		_ghostify(model, col)
	else:
		Models.tint(model, "faction", col, 0.4)
	var it := {"root": root, "model": model, "kind": kind, "ghost": ghost, "door": Defs.is_door(kind),
		"rec": rec, "open": 0.0, "fired": -100.0, "hit": -100.0, "phase": randf() * TAU}
	for part in ["LeafL", "LeafR", "Wheel", "BladeA", "BladeB", "Roll", "Tape", "Bell", "Lamp"]:
		it[part] = model.find_child(part, true, false)
	if it["Wheel"] and it["LeafR"]:
		(it["Wheel"] as Node3D).reparent(it["LeafR"], true)
	if it["Lamp"]:
		_lamp(it, 0.3)
	if ghost:
		# Crafted and waiting for an imp: a crate bobs over the ghost.
		var crate := Models.instance("trap_crate")
		crate.scale = Vector3.ONE * 0.7
		crate.position = Vector3(0, 3.4, 0)
		root.add_child(crate)
		it["crate"] = crate
	_orient(it, p)
	return it


func _orient(it: Dictionary, p: Vector2i) -> void:
	var g := client.state.grid
	var root: Node3D = it["root"]
	root.position = TerrainMesher.tile_center(g, p)
	if it["door"]:
		# Span the corridor: walls east and west -> the door runs along X.
		var solid := func(q: Vector2i) -> bool: return not g.in_bounds(q) or Defs.is_solid(g.get_kind(q))
		var we: bool = solid.call(p + Vector2i(-1, 0)) and solid.call(p + Vector2i(1, 0))
		root.rotation.y = 0.0 if we else PI / 2
	else:
		root.rotation.y = int(TerrainMesher.tile_seed(p) * 4.0) * PI / 2


func _ghostify(model: Node3D, col: Color) -> void:
	var key := col
	if not _ghost_mats.has(key):
		var m := StandardMaterial3D.new()
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = Color(col.lerp(Color(0.6, 0.85, 1.0), 0.45), 0.35)
		m.emission_enabled = true
		m.cull_mode = BaseMaterial3D.CULL_BACK
		m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_ALWAYS
		_ghost_mats[key] = m
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		mi.material_override = _ghost_mats[key]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Placement preview for the hand's trap tool (kind < 0 hides it).
func show_cursor(kind: int, tile: Vector2i, ok: bool) -> void:
	var g := client.state.grid if client else null
	if kind < 0 or not g or not g.in_bounds(tile):
		if _cursor:
			_cursor.visible = false
		return
	if kind != _cursor_kind or ok != _cursor_ok or not _cursor:
		if _cursor:
			_cursor.queue_free()
		_cursor = Node3D.new()
		add_child(_cursor)
		var model := Models.instance(String(Defs.trap_prop(kind, "model")))
		_cursor.add_child(model)
		_ghostify(model, GameSettings.keeper_color(client.faction, client.state) if ok else Color(0.35, 0.35, 0.38))
		_cursor_kind = kind
		_cursor_ok = ok
	_cursor.visible = true
	var it := {"root": _cursor, "door": Defs.is_door(kind)}
	_orient(it, tile)


func _process(delta: float) -> void:
	if not client or not client.is_ready():
		return
	_t += delta
	var s := client.state
	# Who stands next to each door (its keeper's creatures open it).
	var near: Dictionary = {}
	for c: Creature in s.creatures.values():
		if c.state == Defs.CState.HELD:
			continue
		for t: Vector2i in [c.tile, c.from_tile]:
			for dy in range(-1, 2):
				for dx in range(-1, 2):
					var q := t + Vector2i(dx, dy)
					var it: Dictionary = _items.get(q, {})
					if not it.is_empty() and it["door"] and int(it["rec"]["f"]) == c.faction:
						near[q] = true
	for p: Vector2i in _items:
		var it: Dictionary = _items[p]
		var rec: Dictionary = it["rec"]
		var root: Node3D = it["root"]
		var mine := int(rec["f"]) == client.faction
		root.visible = mine or bool(rec["seen"]) or (it["door"] and not it["ghost"])
		if not root.visible:
			continue
		if it["ghost"]:
			_animate_ghost(it, rec)
			continue
		if it["door"]:
			_animate_door(it, near.has(p), delta)
		else:
			_animate_trap(it)
	_update_crates()


func _animate_ghost(it: Dictionary, rec: Dictionary) -> void:
	var model: Node3D = it["model"]
	var k := 0.5 + 0.5 * sin(_t * 3.0 + it["phase"])
	model.scale = Vector3.ONE * (0.96 + 0.04 * k)
	var crate: Node3D = it["crate"]
	crate.visible = int(rec["s"]) == Defs.TrapState.CRAFTED
	if crate.visible:
		crate.position.y = 3.2 + 0.25 * sin(_t * 2.5 + it["phase"])
		crate.rotation.y = _t * 0.8


func _animate_door(it: Dictionary, open: bool, delta: float) -> void:
	it["open"] = move_toward(it["open"], 1.0 if open else 0.0, delta * OPEN_SPEED)
	var a: float = ease(it["open"], -2.0) * OPEN_ANGLE
	var shake := 0.0
	var since: float = _t - it["hit"]
	if since < 0.3:
		shake = sin(since * 60.0) * (0.3 - since) * 0.25
	if it["LeafL"]:
		(it["LeafL"] as Node3D).rotation.y = a + shake
	if it["LeafR"]:
		(it["LeafR"] as Node3D).rotation.y = -a - shake
	if it["Wheel"]:
		(it["Wheel"] as Node3D).rotation.z = a * 3.0
	# Battered doors lean a little.
	var hp_frac := float(it["rec"]["hp"]) / float(Defs.trap_prop(it["kind"], "hp", 1))
	(it["model"] as Node3D).rotation.z = (1.0 - hp_frac) * 0.06 * sin(it["phase"])


func _animate_trap(it: Dictionary) -> void:
	var since: float = _t - it["fired"]
	match int(it["kind"]):
		Defs.Trap.SHREDDER:
			# Pop up and spin, then sink back into the floor.
			var up := clampf(since / 0.12, 0.0, 1.0) * clampf((1.6 - since) / 0.5, 0.0, 1.0)
			var spin := 26.0 * clampf((2.0 - since) / 2.0, 0.0, 1.0)
			for n: String in ["BladeA", "BladeB"]:
				var b: Node3D = it[n]
				if not b:
					continue
				b.position.y = 0.35 + up * 0.55
				b.rotation.x += spin * get_process_delta_time() * (1.0 if n == "BladeA" else -1.0)
		Defs.Trap.RED_TAPE:
			var out := clampf(since / 0.25, 0.0, 1.0) * clampf((3.5 - since) / 1.5, 0.0, 1.0)
			var tape: Node3D = it["Tape"]
			if tape:
				tape.scale = Vector3(1.0 + out * 0.5, 1.0, 1.0 + out * 2.2)
			var roll: Node3D = it["Roll"]
			if roll and since < 3.5:
				roll.rotation.x = -since * 9.0 if since < 0.25 else -2.25 + (since - 0.25) * 1.5
		Defs.Trap.ALARM:
			var ringing := since < RING_SEC
			var bell: Node3D = it["Bell"]
			if bell:
				bell.rotation.x = sin(since * 22.0) * 0.45 * clampf((RING_SEC - since) / RING_SEC, 0.0, 1.0) if ringing else 0.0
			if it["Lamp"]:
				_lamp(it, (6.0 if fmod(since, 0.4) < 0.2 else 0.5) if ringing else 0.3)


## The alarm lamp's glow (each bell owns its lamp material).
func _lamp(it: Dictionary, energy: float) -> void:
	if not it.has("lamp_mat"):
		var mi: MeshInstance3D = it["Lamp"]
		var mats := []
		for s in mi.mesh.get_surface_count():
			var m := mi.get_active_material(s) as StandardMaterial3D
			if m and m.resource_name.begins_with("alarm_lamp"):
				m = m.duplicate()
				mi.set_surface_override_material(s, m)
				mats.append(m)
		it["lamp_mat"] = mats
	for m: StandardMaterial3D in it["lamp_mat"]:
		m.emission_energy_multiplier = energy


## Imps delivering a trap carry its crate over their heads.
func _update_crates() -> void:
	var carried: Dictionary = {}
	for p: Vector2i in client.state.arsenal.traps:
		var rec: Dictionary = client.state.arsenal.traps[p]
		if int(rec["s"]) == Defs.TrapState.CARRIED and (int(rec["f"]) == client.faction or rec["seen"]):
			carried[int(rec["by"])] = true
	for id: int in _crates.keys():
		if not carried.has(id) or not creatures.get_puppet(id):
			_crates[id].queue_free()
			_crates.erase(id)
	for id: int in carried:
		var puppet := creatures.get_puppet(id)
		if not puppet:
			continue
		if not _crates.has(id):
			var crate := Models.instance("trap_crate")
			crate.scale = Vector3.ONE * 0.85
			add_child(crate)
			_crates[id] = crate
		var crate: Node3D = _crates[id]
		crate.visible = puppet.visible
		crate.position = puppet.global_position + Vector3(0, 2.5 + 0.06 * sin(_t * 9.0 + id), 0)
		crate.rotation.z = 0.08 * sin(_t * 9.0 + id)
