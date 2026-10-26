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
## Combat overlays: id -> {root, fg, bg, lv, ko} floating HP bars, level tags and K.O. marks;
## id -> render time (seconds) of the creature's last hit given or taken.
var _bars: Dictionary = {}
var _fought_at: Dictionary = {}
var _clock := 0.0
const BAR_WIDTH := 1.1
const BAR_SHOW_SEC := 5.0


## Ring materials per keeper colour.
var _ring_mats: Dictionary = {}

func setup(c: Client) -> void:
	client = c
	for p in _puppets.values():
		p.queue_free()
	_puppets.clear()
	for id in _bars.keys():
		_drop_bar(id)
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
			_drop_bar(ev["id"])
		GameState.Ev.FX:
			if ev["fx"] == "strike":
				_fought_at[ev.get("id", -1)] = _clock
				_fought_at[ev.get("victim", -1)] = _clock
				var v: PaperPuppet = _puppets.get(ev.get("victim", -1))
				if v:
					v.play_slap()
			var p: PaperPuppet = _puppets.get(ev.get("id", -1))
			if not p:
				return
			match ev["fx"]:
				"strike", "heart_hit":
					p.play_hit()
				"level_up", "hero_arrive":
					p.land()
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
	if cr.faction != client.faction and not Defs.is_hero(cr.kind) and cr.faction < client.state.factions.size():
		p.add_child(_team_ring(cr))


## A rival keeper's creature stands in a ring of its keeper's colour.
func _team_ring(cr: Creature) -> MeshInstance3D:
	var col: Color = client.state.factions[cr.faction].color
	var key := "ring:%s" % col.to_html()
	if not _ring_mats.has(key):
		var grad := Gradient.new()
		grad.offsets = PackedFloat32Array([0.0, 0.6, 0.7, 0.86, 1.0])
		grad.colors = PackedColorArray([Color(col, 0.0), Color(col, 0.0), Color(col.lightened(0.15), 0.95), Color(col, 0.8), Color(col, 0.0)])
		var gt := GradientTexture2D.new()
		gt.gradient = grad
		gt.fill = GradientTexture2D.FILL_RADIAL
		gt.fill_from = Vector2(0.5, 0.5)
		gt.fill_to = Vector2(1.0, 0.5)
		var mat := StandardMaterial3D.new()
		mat.albedo_texture = gt
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		mat.render_priority = 1
		_ring_mats[key] = mat
	var size: Vector2 = PaperPuppet.rig_for(cr.kind)["shadow"]
	var d := maxf(size.x, size.y * 1.6) * 1.15
	var mi := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(d, d * 0.75)
	quad.orientation = PlaneMesh.FACE_Y
	mi.mesh = quad
	mi.material_override = _ring_mats[key]
	mi.position.y = 0.06
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.name = "TeamRing"
	return mi


func _process(_delta: float) -> void:
	if not client or not client.is_ready():
		return
	_clock += _delta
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
			if _bars.has(id):
				_bars[id]["root"].visible = false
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
		_update_bar(id, cr, p, cam)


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


# --- Combat overlays ------------------------------------------------------------

## HP bar above heroes, fighters and the knocked-out; "Lv N" tag; "K.O." over downed staff.
func _update_bar(id: int, cr: Creature, p: PaperPuppet, cam: Camera3D) -> void:
	var max_hp := Defs.max_hp(cr.kind, cr.level)
	var down := cr.state == Defs.CState.DOWN
	var show := Defs.is_hero(cr.kind) or down or cr.state == Defs.CState.FIGHT \
		or (_clock - float(_fought_at.get(id, -100.0)) < BAR_SHOW_SEC and cr.hp < max_hp)
	var bar: Dictionary = _bars.get(id, {})
	if not show:
		if not bar.is_empty():
			bar["root"].visible = false
		return
	if bar.is_empty():
		bar = _make_bar()
		_bars[id] = bar
	var root: Node3D = bar["root"]
	root.visible = true
	var top := float(PaperPuppet.rig_for(cr.kind)["height"]) * PaperPuppet.UNIT
	var up := Vector3(0, (0.9 if down else top + 0.25) + p.hop, 0)
	if cam:
		# Follow the puppet's lean towards the camera so the bar stays over its head.
		var cb := cam.global_transform.basis
		up = Basis.from_euler(Vector3(cam.global_rotation.x * PaperPuppet.CAMERA_LEAN, atan2(cb.z.x, cb.z.z), 0.0)) * up
	root.position = p.position + up
	if cam:
		root.global_basis = cam.global_basis
	var frac := clampf(float(cr.hp) / float(max_hp), 0.0, 1.0)
	var fg: MeshInstance3D = bar["fg"]
	fg.scale.x = maxf(frac, 0.001)
	fg.position.x = -BAR_WIDTH * (1.0 - frac) * 0.5
	var col := Color(0.35, 0.85, 1.0) if Defs.is_hero(cr.kind) else Color(0.3, 0.9, 0.3).lerp(Color(1.0, 0.25, 0.15), 1.0 - frac)
	(fg.material_override as StandardMaterial3D).albedo_color = col
	var lv: Label3D = bar["lv"]
	lv.visible = cr.level > 1
	lv.text = "Lv%d" % cr.level
	var ko: Label3D = bar["ko"]
	ko.visible = down
	if down:
		ko.modulate.a = 0.65 + 0.35 * sin(_clock * 6.0)


func _make_bar() -> Dictionary:
	var root := Node3D.new()
	add_child(root)
	var bg := _bar_quad(Vector2(BAR_WIDTH + 0.08, 0.2), Color(0.12, 0.05, 0.06), 0)
	root.add_child(bg)
	var fg := _bar_quad(Vector2(BAR_WIDTH, 0.12), Color(0.3, 0.9, 0.3), 1)
	fg.position.z = 0.01
	root.add_child(fg)
	var lv := Label3D.new()
	lv.font_size = 48
	lv.outline_size = 12
	lv.pixel_size = 0.005
	lv.modulate = Color(1.0, 0.9, 0.4)
	lv.outline_modulate = Color(0.15, 0.05, 0.0)
	lv.no_depth_test = true
	lv.render_priority = 2
	lv.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	lv.position = Vector3(-BAR_WIDTH * 0.5 - 0.08, 0, 0.02)
	root.add_child(lv)
	var ko := Label3D.new()
	ko.text = "K.O."
	ko.font_size = 64
	ko.outline_size = 16
	ko.pixel_size = 0.006
	ko.modulate = Color(1.0, 0.85, 0.25)
	ko.outline_modulate = Color(0.35, 0.0, 0.05)
	ko.no_depth_test = true
	ko.render_priority = 2
	ko.position = Vector3(0, 0.35, 0.02)
	root.add_child(ko)
	return {"root": root, "fg": fg, "bg": bg, "lv": lv, "ko": ko}


func _bar_quad(size: Vector2, color: Color, priority: int) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = size
	mi.mesh = q
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = color
	m.no_depth_test = true
	m.render_priority = priority
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


func _drop_bar(id: int) -> void:
	var bar: Dictionary = _bars.get(id, {})
	if not bar.is_empty():
		bar["root"].queue_free()
	_bars.erase(id)
	_fought_at.erase(id)
