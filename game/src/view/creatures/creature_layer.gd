class_name CreatureLayer
extends Node3D
## Presents creatures from the client mirror as paper puppets. Positions are
## interpolated from the replicated step data (from_tile -> tile over t0..t1).

const STEP_HOP := 0.12
const DIG_OFFSET := 0.1     ## fraction of a tile towards the wall being dug
const CROWD_JITTER := 0.14  ## fraction of a tile

var client: Client
## Room furniture, for where creatures stand (or lie) while using a room tile.
var decor: RoomDecor
## Screen/world position of the keeper's hand, set by the HandController.
var hand_world := Vector3.ZERO
var hand_visible := false

var _puppets: Dictionary = {}   # id -> PaperPuppet
var _hovered := -1


func setup(c: Client) -> void:
	client = c
	for p in _puppets.values():
		p.queue_free()
	_puppets.clear()
	for cr: Creature in client.state.creatures.values():
		_add(cr)


func on_event(ev: Dictionary) -> void:
	match ev["t"]:
		GameState.Ev.SPAWN:
			var cr := client.state.get_creature(ev["c"]["id"])
			if cr:
				_add(cr)
		GameState.Ev.DESPAWN:
			var p: PaperPuppet = _puppets.get(ev["id"])
			if p:
				p.queue_free()
				_puppets.erase(ev["id"])
		GameState.Ev.FX:
			var p: PaperPuppet = _puppets.get(ev.get("id", -1))
			if not p:
				return
			match ev["fx"]:
				"hit", "fight":
					p.play_hit()
				"slap", "ko":
					p.play_slap()
				"drop", "summon", "portal_spawn":
					p.land()


func get_puppet(id: int) -> PaperPuppet:
	return _puppets.get(id)


func set_hovered(id: int) -> void:
	if id == _hovered:
		return
	var old: PaperPuppet = _puppets.get(_hovered)
	if old:
		old.highlighted = false
	_hovered = id
	var p: PaperPuppet = _puppets.get(id)
	if p:
		p.highlighted = true


## Returns the id of the creature closest to a screen position, or -1.
func pick(cam: Camera3D, screen_pos: Vector2, only_faction: int = -1, radius_px: float = 46.0) -> int:
	var best := -1
	var best_d := radius_px
	for id in _puppets:
		var p: PaperPuppet = _puppets[id]
		if not p.visible:
			continue
		var cr := client.state.get_creature(id)
		if not cr or cr.state == Defs.CState.HELD:
			continue
		if only_faction >= 0 and cr.faction != only_faction:
			continue
		var world := p.global_position + Vector3(0, 0.8, 0)
		if cam.is_position_behind(world):
			continue
		var d := cam.unproject_position(world).distance_to(screen_pos)
		var scale := clampf(30.0 / cam.global_position.distance_to(world), 0.6, 2.0)
		if d < best_d * scale:
			best_d = d / scale
			best = id
	return best


func _add(cr: Creature) -> void:
	if _puppets.has(cr.id):
		return
	var p := PaperPuppet.new(cr.kind)
	p.name = "Creature_%d" % cr.id
	add_child(p)
	_puppets[cr.id] = p
	p.position = _tile_pos(cr.tile, cr.id)


func _process(_delta: float) -> void:
	if not client or not client.is_ready():
		return
	var g := client.state.grid
	var rt := client.render_tick()
	var cam := get_viewport().get_camera_3d()
	var cam_right := cam.global_transform.basis.x if cam else Vector3.RIGHT
	# Ground-plane direction pointing away from the camera: moving along it shows the back.
	var cam_away := -cam.global_transform.basis.z if cam else Vector3.FORWARD
	cam_away.y = 0.0
	cam_away = cam_away.normalized()
	var my_hand: Array[int] = []
	var me := client.my_faction()
	if me:
		my_hand = me.hand

	for id in _puppets:
		var p: PaperPuppet = _puppets[id]
		var cr := client.state.get_creature(id)
		if not cr:
			continue
		p.anim_state = cr.state
		p.carrying = cr.carry > 0
		if cr.owed > 0:
			p.mood_icon = "unpaid"
		elif Defs.creature_prop(cr.kind, "needs") and cr.mood < Defs.MOOD_COMPLAIN:
			p.mood_icon = "angry"
		else:
			p.mood_icon = ""
		p.slapped = client.state.tick < cr.slapped_until

		if cr.state == Defs.CState.HELD:
			var slot := my_hand.find(id)
			p.visible = slot >= 0 and hand_visible
			if p.visible:
				var offs := Vector3((slot - (my_hand.size() - 1) * 0.5) * 0.7, 2.2 + slot * 0.15, 0)
				p.position = p.position.lerp(hand_world + cam_right * offs.x + Vector3(0, offs.y, 0), 0.35)
				p.hop = 0.0
			continue
		p.visible = true

		var from := _tile_pos(cr.from_tile, id)
		var to := _tile_pos(cr.tile, id)
		var pos := to
		var hop := 0.0
		if rt < cr.t1 and cr.t1 > cr.t0:
			var f := clampf((rt - cr.t0) / float(cr.t1 - cr.t0), 0.0, 1.0)
			pos = from.lerp(to, f)
			hop = sin(PI * f) * (STEP_HOP + absf(to.y - from.y) * 0.6)
			var move := to - from
			p.set_facing(move.dot(cam_right))
			_face_depth(p, move, cam_away)
		elif decor and _uses_room(cr) and g.get_room(cr.tile) != Defs.Room.NONE:
			# Using (or just standing on) a furnished tile: stand in front of the furniture,
			# lie on it only when sleeping.
			var spot := decor.use_spot(cr.tile)
			pos = spot["pos"]
			p.lying_on_furniture = spot["lie"] and cr.state == Defs.CState.SLEEP
			if not p.lying_on_furniture and spot["lie"]:
				pos = TerrainMesher.tile_center(g, cr.tile) + Vector3(0, 0, 1.3)
			var to_center := TerrainMesher.tile_center(g, cr.tile) - pos
			p.set_facing(to_center.dot(cam_right))
		elif (cr.state == Defs.CState.DIG or cr.state == Defs.CState.REINFORCE or cr.state == Defs.CState.FIGHT) \
				and g.in_bounds(cr.target) and cr.target != cr.tile:
			var dir := Vector3(cr.target.x - cr.tile.x, 0, cr.target.y - cr.tile.y)
			pos += dir * Defs.TILE_SIZE * DIG_OFFSET
			p.set_facing(dir.dot(cam_right))
			_face_depth(p, dir, cam_away)
		if not (decor and _uses_room(cr)):
			p.lying_on_furniture = false
		p.position = pos
		p.hop = hop


## Back view while heading clearly away from the camera, front view when clearly towards it;
## sideways keeps the current view (no flicker on diagonal paths).
static func _face_depth(p: PaperPuppet, dir: Vector3, cam_away: Vector3) -> void:
	var flat := Vector3(dir.x, 0, dir.z)
	if flat.length_squared() < 0.0001:
		return
	var d := flat.normalized().dot(cam_away)
	if d > 0.45:
		p.set_back_view(true)
	elif d < -0.2:
		p.set_back_view(false)


static func _uses_room(cr: Creature) -> bool:
	return cr.state != Defs.CState.HELD and cr.state != Defs.CState.WALK


func _tile_pos(t: Vector2i, id: int) -> Vector3:
	var g := client.state.grid
	if not g.in_bounds(t):
		return Vector3.ZERO
	var base := TerrainMesher.tile_center(g, t)
	# Spread creatures that share a tile.
	var h := float((id * 2654435761) & 0xffff) / 65535.0
	var a := h * TAU
	var r := CROWD_JITTER * Defs.TILE_SIZE * (0.4 + 0.6 * fmod(h * 7.0, 1.0))
	return base + Vector3(cos(a) * r, 0, sin(a) * r)
