class_name CreatureLayer
extends Node3D
## Presents creatures from the client mirror as paper puppets. Positions are
## interpolated from the replicated step data (from_tile -> tile over t0..t1).

const STEP_HOP := 0.12
const DIG_OFFSET := 0.1     ## fraction of a tile towards the wall being dug
const CROWD_JITTER := 0.14  ## fraction of a tile
const TAG_GAP := 0.06       ## between stacked tags in a crowd (tag units)

var client: Client
## Room furniture, for where creatures stand (or lie) while using a room tile.
var decor: RoomDecor
## Screen/world position of the keeper's hand, set by the HandController.
var hand_world := Vector3.ZERO
var hand_visible := false

var _puppets: Dictionary = {}   # id -> PaperPuppet
var _hovered := -1
## The creature the HUD has selected (its card is open): its tag shows the HP bar.
var selected_id := -1
## Level/HP tags over creatures (off: none are shown; for perf comparisons and clean shots).
var show_tags := true
## POLISH: tags show only when they matter (hurt, fighting, K.O., carried, hovered, selected,
## being onboarded); every tag shows while the "show_tags" key (Alt) is held, or with this on
## (--tags-all).
var show_all_tags := false
## QA: creatures in a big fight (CombatFeel.crowded_ids, id -> true): only your own hurt ones, the
## hovered or selected one and knock-outs keep a tag there; the fight zone and readout say the rest.
var crowded: Dictionary = {}
## Tags piled over each other in a crowd: beyond this many the rest are left out, and the
## higher ones in a pile fade.
const MAX_STACK := 4
const STACK_FADE := [1.0, 0.85, 0.7, 0.55]
var _all_tags := false
## Height of a tag's centre above a head (badge half height at the current tag scale).
var _tag_lift := 0.42
## Tags over creatures (CreatureTag): id -> tag, plus spares from despawned creatures;
## id -> render time (seconds) of the creature's last hit given or taken.
var _tags: Dictionary = {}
## Tags placed this frame (for _declutter_tags), and how much each matters (higher first).
var _tag_frame: Array[CreatureTag] = []
var _tag_rank: Array[float] = []
## Casual Friday was on last frame (its start flings everyone's tie off).
var _casual_was := false
var _spare_tags: Array[CreatureTag] = []
var _fought_at: Dictionary = {}
var _clock := 0.0
const BAR_SHOW_SEC := 5.0
## Tags are drawn at their CreatureTag size at this camera distance and keep about the same
## size on screen when zooming out (they shrink a little when zooming in).
const TAG_REF_DIST := 22.0
## id -> faction the puppet is dressed for (paper border, tie, ring); re-dressed on a change.
var _dressed: Dictionary = {}
const CARRIED_SCALE := 0.7
## Big staff (much taller than their carrier) are hoisted overhead instead, a bit smaller still.
const HOIST_SCALE := 0.62
const HOIST_RATIO := 1.3
## Carried creature id -> id of the imp carrying it (rescue_pickup / rescue_drop FX).
var _carrier: Dictionary = {}
## Creatures being onboarded by a rival keeper (headhunt_start until headhunted).
var _onboarding: Dictionary = {}


## Ring materials per keeper colour.
var _ring_mats: Dictionary = {}
## Fog of war: rivals, heroes and neutrals only show inside the local keeper's sight (Explore).
var fog: FogSight

func setup(c: Client) -> void:
	client = c
	fog = FogSight.new(c)
	show_all_tags = show_all_tags or "--tags-all" in OS.get_cmdline_user_args()
	for p in _puppets.values():
		p.queue_free()
	_puppets.clear()
	for id in _tags.keys():
		_drop_tag(id)
	_dressed.clear()
	_carrier.clear()
	_onboarding.clear()
	# POLISH: a loaded save or a late join brings everyone at once (a big match: 150+ puppets,
	# each a dozen sprites): they are made over the next frames, nearest the camera first.
	_pending.clear()
	for cr: Creature in client.state.creatures.values():
		_pending[cr.id] = true


func on_event(ev: Dictionary) -> void:
	match ev["t"]:
		GameState.Ev.SPAWN:
			var cr := client.state.get_creature(ev["c"]["id"])
			if cr:
				_add(cr)
		GameState.Ev.DESPAWN:
			_pending.erase(ev["id"])
			var p: PaperPuppet = _puppets.get(ev["id"])
			if p:
				p.queue_free()
				_puppets.erase(ev["id"])
			_drop_tag(ev["id"])
			_dressed.erase(ev["id"])
			_carrier.erase(ev["id"])
			_onboarding.erase(ev["id"])
		GameState.Ev.FX:
			match String(ev["fx"]):
				"strike":
					_fought_at[ev.get("id", -1)] = _clock
					_fought_at[ev.get("victim", -1)] = _clock
					var v: PaperPuppet = _puppets.get(ev.get("victim", -1))
					if v:
						v.play_hurt()
				"rescue_pickup":
					_carrier[int(ev.get("v", -1))] = int(ev.get("id", -1))
				"rescue_drop":
					_carrier.erase(int(ev.get("v", -1)))
					var dropped: PaperPuppet = _puppets.get(int(ev.get("v", -1)))
					if dropped:
						dropped.land()
				"headhunt_start":
					_onboarding[int(ev.get("id", -1))] = true
				"headhunted":
					_onboarding.erase(int(ev.get("id", -1)))
					var hired: PaperPuppet = _puppets.get(int(ev.get("id", -1)))
					if hired:
						hired.play_hurt()
						hired.land()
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
	if _pending.has(id):
		_make_pending(id)
	return _puppets.get(id)


## Puppets setup() has yet to make (LoadingCard waits for them).
func pending() -> int:
	return _pending.size()


## POLISH: creatures whose puppets setup() has yet to make (id -> true), and how long a frame
## may spend making them.
var _pending: Dictionary = {}
const PENDING_BUDGET_MS := 6.0


func _make_pending(id: int) -> void:
	_pending.erase(id)
	var cr := client.state.get_creature(id)
	if cr:
		_add(cr)


## Make waiting puppets, nearest the camera's focus first, within the frame's budget.
func _fill_pending(cam: Camera3D) -> void:
	var ids: Array = _pending.keys()
	if cam:
		var at: Vector3 = (cam.get_parent() as Node3D).global_position if cam.get_parent() is Node3D else cam.global_position
		var dist := {}
		for id: int in ids:
			var cr := client.state.get_creature(id)
			dist[id] = TerrainMesher.tile_center(client.state.grid, cr.tile).distance_squared_to(at) if cr and client.state.grid.in_bounds(cr.tile) else INF
		ids.sort_custom(func(a: int, b: int) -> bool: return dist[a] < dist[b])
	var t0 := Time.get_ticks_usec()
	for id: int in ids:
		_make_pending(id)
		if Time.get_ticks_usec() - t0 > PENDING_BUDGET_MS * 1000.0:
			break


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
	_dress(cr, p)


## Who a creature works for, at a glance: rival keepers' staff get a paper border and a ring in
## their keeper's colour; every keeper's staff wear a tie in it (yours: plain white border).
## Heroes keep their own heavenly look.
func _dress(cr: Creature, p: PaperPuppet) -> void:
	_dressed[cr.id] = cr.faction
	var old := p.get_node_or_null("TeamRing")
	if old:
		p.remove_child(old)
		old.queue_free()
	var staff := not Defs.is_hero(cr.kind) and cr.faction >= 0 and cr.faction < client.state.factions.size()
	if not staff:
		p.set_paper_color(Color.WHITE)
		p.set_tie(false)
		return
	var col: Color = GameSettings.keeper_color(cr.faction, client.state)
	var rival := cr.faction != client.faction
	p.set_paper_color(col.lerp(Color.WHITE, 0.12) * 1.15 if rival else Color.WHITE)
	p.set_tie(true, col)
	if rival:
		p.add_child(_team_ring(cr))


## A rival keeper's creature stands in a ring of its keeper's colour.
func _team_ring(cr: Creature) -> MeshInstance3D:
	var col: Color = GameSettings.keeper_color(cr.faction, client.state)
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
	if fog:
		fog.update(_delta)
	var g := client.state.grid
	var rt := client.render_tick()
	var cam := get_viewport().get_camera_3d()
	if not _pending.is_empty():
		_fill_pending(cam)
	var cam_right := cam.global_transform.basis.x if cam else Vector3.RIGHT
	# Ground-plane direction pointing away from the camera: moving along it shows the back.
	var cam_away := -cam.global_transform.basis.z if cam else Vector3.FORWARD
	cam_away.y = 0.0
	cam_away = cam_away.normalized()
	var my_hand: Array[int] = []
	var me := client.my_faction()
	if me:
		my_hand = me.hand
	# Tags face the camera and follow the puppets' lean towards it (one basis for all), and
	# keep a readable size when zoomed out.
	var tag_basis := Basis.IDENTITY
	var lean := Basis.IDENTITY
	var tag_scale := 1.0
	if cam:
		var cb := cam.global_transform.basis
		lean = Basis.from_euler(Vector3(cam.global_rotation.x * PaperPuppet.CAMERA_LEAN, atan2(cb.z.x, cb.z.z), 0.0))
		var ground := cam.global_position.y / maxf(0.2, cb.z.y) if cb.z.y > 0.05 else TAG_REF_DIST
		tag_scale = clampf(ground / TAG_REF_DIST, 0.8, 2.6)
		tag_basis = cb.scaled(Vector3.ONE * tag_scale)
	_tag_lift = 0.1 + CreatureTag.BADGE_H * 0.5 * tag_scale
	_tag_frame.clear()
	_tag_rank.clear()
	_all_tags = show_all_tags or Keybinds.held(KEY_ALT)
	var st := client.state
	var casual := st.corp_event == "casual_friday" and st.tick >= st.corp_start and st.tick < st.corp_until
	var meeting_on := RoomRules.meeting_on(st.tick)
	var vis := get_viewport().get_visible_rect()
	vis = vis.grow_individual(vis.size.x * LOD_MARGIN, vis.size.y * LOD_MARGIN, vis.size.x * LOD_MARGIN, vis.size.y * LOD_MARGIN * 2.0)

	for id in _puppets:
		var p: PaperPuppet = _puppets[id]
		var cr := client.state.get_creature(id)
		if not cr:
			continue
		p.lod = 0
		# POLISH: off screen nobody sees where exactly it stands: no update at all (the creature in
		# your hand is always on screen).
		if cr.state != Defs.CState.HELD and g.in_bounds(cr.tile) and _lod_of(cam, TerrainMesher.tile_center(g, cr.tile), vis) >= 2:
			p.lod = 2
			p.visible = not fog or fog.shows(cr)
			_hide_tag(id)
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
		if _dressed.get(id, -99) != cr.faction:
			_dress(cr, p)
		if casual and not _casual_was and p.visible and p._tie and p._tie.visible:
			_fling_tie(p)
		p.casual = casual
		p.meeting = meeting_on and cr.state == Defs.CState.IDLE and rt >= cr.t1 and g.get_room(cr.tile) == Defs.Room.CONFERENCE

		if cr.state == PaperPuppet.CARRIED:
			_place_carried(id, cr, p, cam_away)
			_update_tag(id, cr, p, tag_basis, lean)
			continue
		p.scale = Vector3.ONE
		p.hoisted = false
		if cr.state == Defs.CState.HELD:
			var slot := my_hand.find(id)
			p.visible = slot >= 0 and hand_visible
			if p.visible:
				var offs := Vector3((slot - (my_hand.size() - 1) * 0.5) * 0.7, 2.2 + slot * 0.15, 0)
				p.position = p.position.lerp(hand_world + cam_right * offs.x + Vector3(0, offs.y, 0), 0.35)
				p.hop = 0.0
			_hide_tag(id)
			continue
		p.visible = not fog or fog.shows(cr)
		if not p.visible:
			_hide_tag(id)
			continue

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
		_coffin(id, cr, p, cam)
		# POLISH: off screen, no animation and no tag; far away, half-rate animation.
		p.lod = _lod_of(cam, pos, vis)
		if p.lod >= 2:
			_hide_tag(id)
			continue
		_update_tag(id, cr, p, tag_basis, lean)
	_casual_was = casual
	_drop_coffins()
	if cam:
		_declutter_tags(cam, tag_scale)


## POLISH: PaperPuppet.lod for a creature standing at pos: 2 off screen (beyond a margin), 1 far
## from the camera, else 0.
const LOD_MARGIN := 0.15
const LOD_FAR := 62.0


func _lod_of(cam: Camera3D, pos: Vector3, vis: Rect2) -> int:
	if not cam:
		return 0
	var at := pos + Vector3(0, 1.0, 0)
	if cam.is_position_behind(at) or not vis.has_point(cam.unproject_position(at)):
		return 2
	return 1 if cam.global_position.distance_squared_to(at) > LOD_FAR * LOD_FAR else 0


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


# --- Carrying ------------------------------------------------------------------------

## A KO'd creature carried by an imp lies across the imp's shoulders, facing its way.
func _place_carried(id: int, cr: Creature, p: PaperPuppet, cam_away: Vector3) -> void:
	p.visible = true
	p.lying_on_furniture = true  # no ground shadow
	var imp: PaperPuppet = _puppets.get(_carrier.get(id, -1))
	if not imp:
		imp = _find_carrier(cr)
	var base := imp.position if imp else _tile_pos(cr.tile, id)
	p.hop = 0.0
	p.carried_facing = imp.facing() if imp else 1.0
	p.hoisted = imp != null and p.top() > imp.top() * HOIST_RATIO
	if p.hoisted:
		# A troll on an imp's back reads like a backpack: big staff are hoisted overhead, flat,
		# the imp's arms up under the load.
		imp.hoist = 0.15
		p.scale = Vector3.ONE * HOIST_SCALE
		var thick := p.top() * 0.2 * HOIST_SCALE  # half the lying body's depth
		p.position = base + Vector3(0, imp.top() * 0.95 + imp.hop + thick, 0) + cam_away * 0.05
		return
	var shoulder := (imp.top() if imp else 2.3) * 0.74 + (imp.hop if imp else 0.0)
	if p.kind == Defs.Creature.HELLHOUND:
		shoulder -= p.top() * 0.35
	# Just behind the carrier, so its head stays in front of the load.
	p.position = base + Vector3(0, shoulder, 0) + cam_away * 0.3
	# Whatever an imp lugs around is drawn a bit smaller.
	p.scale = Vector3.ONE * CARRIED_SCALE


## Casual Friday: the tie comes off and sails away, spinning.
func _fling_tie(p: PaperPuppet) -> void:
	var holder := Node3D.new()  # faces the camera; the tie spins inside it
	add_child(holder)
	var cam := get_viewport().get_camera_3d()
	if cam:
		holder.basis = cam.global_transform.basis.orthonormalized()
	var tie := Sprite3D.new()
	tie.texture = p._tie.texture
	tie.pixel_size = p._tie.pixel_size * 1.6
	tie.modulate = p._tie.modulate
	tie.shaded = false
	tie.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	tie.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(tie)
	var from := p.position + Vector3(0, p.top() * 0.62, 0)
	holder.position = from
	var side := randf_range(-1.0, 1.0)
	var tw := holder.create_tween().set_parallel()
	tw.tween_property(holder, "position", from + Vector3(side * 1.2, 1.6 + randf() * 0.6, randf_range(-0.4, 0.4)), 1.1) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(tie, "rotation:z", side * TAU * 1.5, 1.1)
	tw.tween_property(tie, "modulate:a", 0.0, 0.5).set_delay(0.8)
	tw.chain().tween_callback(holder.queue_free)


## Without the pickup FX (e.g. joined late): an imp on the same tile.
func _find_carrier(cr: Creature) -> PaperPuppet:
	for c: Creature in client.state.creatures.values():
		if c.kind == Defs.Creature.IMP and c.tile == cr.tile and c.id != cr.id:
			_carrier[cr.id] = c.id
			return _puppets.get(c.id)
	return null


# --- Tags: level badge, HP bar, fighting, K.O., onboarding ----------------------------

func _update_tag(id: int, cr: Creature, p: PaperPuppet, basis: Basis, lean: Basis) -> void:
	var max_hp := Defs.max_hp(cr.kind, cr.level)
	var down := cr.state == Defs.CState.DOWN
	var carried := cr.state == PaperPuppet.CARRIED
	var fighting := cr.state == Defs.CState.FIGHT
	var hurt := cr.hp < max_hp
	var focus := id == _hovered or id == selected_id
	var recent := _clock - float(_fought_at.get(id, -100.0)) < BAR_SHOW_SEC
	var onboarding: bool = _onboarding.has(id) and show_tags
	# Only when it matters: hurt, in (or just out of) a fight, knocked out or carried off,
	# hovered or selected; everyone while the show-tags key is held. A creature being
	# onboarded shows its contract either way.
	var shown := show_tags and (hurt or fighting or recent or down or carried or focus or _all_tags)
	if shown and not _all_tags and crowded.has(id) and not (focus or down or carried or (hurt and cr.faction == client.faction)):
		shown = false  # QA: a big fight
	var tag: CreatureTag = _tags.get(id)
	if not (shown or onboarding):
		if tag:
			tag.visible = false
		return
	if not tag:
		tag = _spare_tags.pop_back() if not _spare_tags.is_empty() else null
		if not tag:
			tag = CreatureTag.new()
			add_child(tag)
		_tags[id] = tag
	tag.visible = true
	var lying := down or carried or cr.state == Defs.CState.SLEEP
	var up := Vector3(0, (1.0 if lying else p.top() + _tag_lift) + p.hop, 0)
	tag.position = p.position + lean * up
	tag.basis = basis
	var frac := clampf(float(cr.hp) / float(max_hp), 0.0, 1.0)
	var hero := Defs.is_hero(cr.kind)
	var side: Color = Defs.HERO_COLOR if hero or cr.faction < 0 or cr.faction >= client.state.factions.size() \
		else GameSettings.keeper_color(cr.faction, client.state)
	tag.set_badge(shown, cr.level, side)
	var col := Color(0.35, 0.85, 1.0) if hero else Color(0.3, 0.9, 0.3).lerp(Color(1.0, 0.25, 0.15), 1.0 - frac)
	tag.set_bar(shown, frac, col)
	tag.set_fighting(fighting, _clock)
	tag.set_ko(down or carried, _clock)
	tag.set_contract(onboarding, _clock)
	_tag_frame.append(tag)
	# Who keeps the low places in a crowd: hovered/selected, then K.O. and fights, then the worst hurt.
	_tag_rank.append((4.0 if focus else 0.0) + (2.0 if down or carried or fighting or recent else 0.0) + (1.0 - frac))


## Crowded fights: tags that would overlap on screen stack upwards instead, in the camera plane,
## so every badge and bar stays readable. The most important tags keep their places (see
## _tag_rank); a pile grows at most MAX_STACK high, its higher tags fading.
func _declutter_tags(cam: Camera3D, k: float) -> void:
	if _tag_frame.size() < 2:
		if _tag_frame.size() == 1:
			_tag_frame[0].set_fade(1.0)
		return
	var right := cam.global_transform.basis.x
	var up := cam.global_transform.basis.y
	var items: Array = []
	for i in _tag_frame.size():
		var tag := _tag_frame[i]
		var e := tag.extent()
		var at := Vector2(tag.position.dot(right), tag.position.dot(up))
		items.append({"tag": tag, "x0": at.x + e.position.x * k, "x1": at.x + e.end.x * k,
			"b": at.y + e.position.y * k, "h": e.size.y * k, "y": at.y, "rank": _tag_rank[i]})
	items.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a["rank"] > b["rank"] or (a["rank"] == b["rank"] and a["b"] < b["b"]))
	var placed: Array = []
	var gap := TAG_GAP * k
	for it: Dictionary in items:
		var b: float = it["b"]
		# In a crowd only the first tag keeps its crossed swords: a pile of them says nothing more.
		var tag0: CreatureTag = it["tag"]
		if tag0.fight.visible:
			for o: Dictionary in placed:
				if it["x0"] < o["x1"] and it["x1"] > o["x0"] and b < o["b"] + o["h"] + gap and b + it["h"] > o["b"]:
					tag0.fight.visible = false
					var e := tag0.extent()
					var at := Vector2(tag0.position.dot(right), tag0.position.dot(up))
					it["x0"] = at.x + e.position.x * k
					it["x1"] = at.x + e.end.x * k
					it["h"] = e.size.y * k
					break
		var moved := true
		var guard := 0
		var depth := 0
		while moved and guard < 12:
			moved = false
			guard += 1
			for o: Dictionary in placed:
				if it["x0"] < o["x1"] and it["x1"] > o["x0"] and b < o["b"] + o["h"] + gap and b + it["h"] > o["b"]:
					b = o["b"] + o["h"] + gap
					depth = maxi(depth, int(o["depth"]) + 1)
					moved = true
		var tag: CreatureTag = it["tag"]
		if depth >= MAX_STACK:
			tag.visible = false
			continue
		var lift := b - float(it["b"])
		if lift > 0.0:
			tag.position += up * lift
		tag.set_fade(STACK_FADE[depth])
		it["b"] = b
		it["depth"] = depth
		placed.append(it)


func _hide_tag(id: int) -> void:
	var tag: CreatureTag = _tags.get(id)
	if tag:
		tag.visible = false


func _drop_tag(id: int) -> void:
	var tag: CreatureTag = _tags.get(id)
	if tag:
		tag.visible = false
		tag.set_contract(false, 0.0)
		_spare_tags.append(tag)
	_tags.erase(id)
	_fought_at.erase(id)


# --- STAFF part: Legal Counsel sleeps in a coffin ----------------------------------------

## Vampire id -> coffin model (art/blender/staff_props.py), shown while it sleeps.
var _coffins: Dictionary = {}


func _coffin(id: int, cr: Creature, p: PaperPuppet, cam: Camera3D) -> void:
	if cr.kind != Defs.Creature.VAMPIRE or cr.state != Defs.CState.SLEEP or cr.is_moving(client.render_tick()):
		return
	var c: Node3D = _coffins.get(id)
	if not c:
		c = Models.instance("coffin")
		if not c:
			return
		add_child(c)
		_coffins[id] = c
	var ground := TerrainMesher.tile_center(client.state.grid, cr.tile)
	# The puppet lies down pivoting on its feet: its head ends up half its height to the side it
	# faces away from, where the coffin's pillow goes.
	var side := Vector3.RIGHT
	if cam:
		var cb := cam.global_transform.basis
		c.rotation.y = atan2(cb.z.x, cb.z.z) + (PI if p.facing() > 0.0 else 0.0)
		side = cb.x
	c.scale = Vector3.ONE * 1.3
	var mid := p.position - side * p.top() * 0.4 * signf(p.facing())
	c.position = Vector3(mid.x, ground.y, mid.z)
	# Tucked in on the velvet, below the rim.
	p.position.y = ground.y + 0.55
	p.lying_on_furniture = true
	c.set_meta("seen", Engine.get_process_frames())


func _drop_coffins() -> void:
	var now := Engine.get_process_frames()
	for id: int in _coffins.keys():
		var c: Node3D = _coffins[id]
		if int(c.get_meta("seen", -1)) != now:
			c.queue_free()
			_coffins.erase(id)
