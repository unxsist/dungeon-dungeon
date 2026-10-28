class_name CombatFeel
extends Node3D
## View-only juice for fights (COMBAT), driven by FX events and the client mirror; it never touches
## the simulation's timing. A child of FxLayer, which forwards it the FX events that pass the fog.
##
##  - Hits: a hit-stop (the puppets' poses freeze for a few frames, PaperPuppet.hitstop; never
##    Engine.time_scale), a knockback lean on the victim, impact sparks and paper scraps, a pooled
##    damage number (only for hits involving your staff or near the camera) and, for heavy blows
##    near the camera, a camera kick. Heavy hitters wind up first (FX "windup" -> PaperPuppet.wind_up)
##    and every blow lands in time (PaperPuppet.blow).
##  - Fight zones: a soft ring on the floor around each melee cluster, split in the sides' colours
##    by their share of the cluster's HP (a tug-of-war you can read from afar). find_fights() is
##    also what FightReadout shows over the fight.
##  - Knock-outs pop a "K.O.!" sticker; fleeing and retreating creatures carry a white flag;
##    Team Building marks the boosted; drops onto enemies and the battle spells get their own bursts.

const NUM_POOL := 28
const NUM_LIFE := 0.8
## Damage numbers for fights that don't involve your staff only within this distance of the
## camera's focus (world units).
const NEAR_CAMERA := 30.0
## Per weight class (Defs.weight): hit-stop seconds, knockback strength, damage number size.
const HITSTOP := [0.0, 0.05, 0.09]
const KNOCK := [0.35, 0.6, 1.0]
const NUM_SCALE := [0.85, 1.0, 1.3]
## Fight zones: refreshed this often (seconds); creatures this close (tiles) join one cluster.
const ZONE_EVERY := 0.25
const ZONE_LINK := 3
## QA: a fight this big shows tags only for your own hurt staff, the hovered or selected one and K.O.s.
const CROWD_FIGHT := 4
const ZONE_POOL := 8
const SPARK_POOL := 6
const SCRAP_POOL := 6

const ZONE_SHADER := """
shader_type spatial;
render_mode unshaded, depth_draw_never, cull_disabled, blend_mix, shadows_disabled;
uniform vec4 col_a : source_color = vec4(1.0, 0.3, 0.2, 1.0);
uniform vec4 col_b : source_color = vec4(1.0, 0.9, 0.5, 1.0);
uniform float share = 0.5;
uniform float fade = 1.0;
uniform float turn = 0.0;
// Band width as a share of the radius (CombatFeel keeps it about half a tile wide in the world).
uniform float band = 0.08;
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float soft = 0.02;
	float ring = smoothstep(1.0 - band - soft, 1.0 - band, r) * (1.0 - smoothstep(1.0 - soft, 1.0, r));
	float glow = smoothstep(0.35, 1.0 - band, r) * (1.0 - smoothstep(1.0 - band - soft, 1.0 - band, r)) * 0.12;
	float a = fract(atan(p.y, p.x) / 6.2831853 + 0.5 + turn);
	float edge = 0.01;
	float in_a = smoothstep(-edge, edge, share - a) * smoothstep(-edge, edge, a);
	vec4 c = mix(col_b, col_a, in_a);
	// Dashes, like tape on the floor.
	float dash = smoothstep(0.08, 0.18, fract(a * 28.0)) * (1.0 - smoothstep(0.72, 0.82, fract(a * 28.0)));
	ALBEDO = c.rgb;
	ALPHA = (ring * mix(0.25, 1.0, dash) * 0.7 + glow * 0.8) * fade;
}
"""

var client: Client
var creatures: CreatureLayer
var rig: CameraRig
var _nums: Array[Label3D] = []
var _num_i := 0
var _impacts: Array[Sprite3D] = []
var _impact_i := 0
var _sparks: Array[CPUParticles3D] = []
var _spark_i := 0
var _scraps: Array[CPUParticles3D] = []
var _scrap_i := 0
## Fight zones: [{node: MeshInstance3D, mat: ShaderMaterial, key: int, at: Vector3, r: float, live: bool}]
var _zones: Array[Dictionary] = []
var _zone_t := 0.0
var _shader: Shader
## creature id -> Sprite3D: the white flag over fleeing creatures, the fist over Team Building.
var _flags: Dictionary = {}
var _fists: Dictionary = {}
var _t := 0.0
var _ko_tex: Texture2D
var _flee_tex: Texture2D
var _fist_tex: Texture2D
var _impact_tex: Texture2D
## The fights found last refresh (find_fights), for FightReadout and tests.
var fights: Array[Dictionary] = []


func setup(c: Client, creature_layer: CreatureLayer, camera_rig: CameraRig) -> void:
	client = c
	creatures = creature_layer
	rig = camera_rig
	add_to_group("combat_feel")
	_ko_tex = _tex("res://assets/fx/combat/ko.png")
	_flee_tex = _tex("res://assets/fx/combat/flee.png")
	_fist_tex = _tex("res://assets/ui/icons/spell_team_building.png")
	_impact_tex = _tex("res://assets/fx/overlay/impact.png")
	if _nums.is_empty():
		_build_pools()


static func _tex(path: String) -> Texture2D:
	return load(path) if ResourceLoader.exists(path) else null


func _build_pools() -> void:
	for n in NUM_POOL:
		var l := Label3D.new()
		l.font_size = 46
		l.outline_size = 14
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		l.no_depth_test = true
		l.render_priority = 7
		l.outline_render_priority = 6
		l.visible = false
		add_child(l)
		_nums.append(l)
	for n in 10:
		var s := Sprite3D.new()
		s.texture = _impact_tex
		s.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		s.shaded = false
		s.no_depth_test = true
		s.render_priority = 5
		s.visible = false
		add_child(s)
		_impacts.append(s)
	for n in SPARK_POOL:
		_sparks.append(_emitter(null, Color(1.0, 0.85, 0.45), 10, 0.09, 0.35))
	var scraps: Array[Texture2D] = []
	for k in range(1, 4):
		var t := _tex("res://assets/fx/combat/scrap_%d.png" % k)
		if t:
			scraps.append(t)
	for n in SCRAP_POOL:
		_scraps.append(_emitter(scraps[n % scraps.size()] if not scraps.is_empty() else null, Color(0.97, 0.94, 0.86), 4, 0.26, 0.8))
	_shader = Shader.new()
	_shader.code = ZONE_SHADER


func _emitter(tex: Texture2D, color: Color, amount: int, size: float, life: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.emitting = false
	p.explosiveness = 0.95
	p.amount = amount
	p.lifetime = life
	p.direction = Vector3.UP
	p.spread = 75.0
	p.initial_velocity_min = 2.0
	p.initial_velocity_max = 4.5
	p.gravity = Vector3(0, -11.0, 0)
	p.angular_velocity_min = -360.0
	p.angular_velocity_max = 360.0
	p.scale_amount_min = 0.7
	p.scale_amount_max = 1.2
	var mesh := QuadMesh.new()
	mesh.size = Vector2(size, size)
	var mat := StandardMaterial3D.new()
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.no_depth_test = true
	mat.render_priority = 4
	if tex:
		mat.albedo_texture = tex
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	else:
		mat.albedo_color = color
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_energy_multiplier = 2.5
	mesh.material = mat
	p.mesh = mesh
	p.local_coords = false
	add_child(p)
	return p


# --- Events --------------------------------------------------------------------------------

## FxLayer forwards every FX event that is not hidden by the fog. True when it handled it fully
## (FxLayer adds nothing of its own then).
func on_event(ev: Dictionary) -> bool:
	match String(ev["fx"]):
		"strike":
			_strike(ev)
			return true
		"windup":
			var p := creatures.get_puppet(int(ev.get("id", -1)))
			if p:
				p.wind_up(float(ev.get("ticks", Defs.WINDUP_TICKS)) / Defs.TICK_RATE)
			return true
		"shot":
			var p := creatures.get_puppet(int(ev.get("id", -1)))
			if p:
				p.blow()
		"down":
			_knock_out(ev)
		"drop_splash":
			_drop_splash(ev)
			return true
	return false


func _mine(c: Creature) -> bool:
	return c != null and c.faction == client.faction


func _near_camera(pos: Vector3) -> bool:
	return rig == null or Vector2(pos.x - rig.position.x, pos.z - rig.position.z).length() <= NEAR_CAMERA


func _strike(ev: Dictionary) -> void:
	var st := client.state
	var a := st.get_creature(int(ev.get("id", -1)))
	var v := st.get_creature(int(ev.get("victim", -1)))
	var vp := creatures.get_puppet(int(ev.get("victim", -1)))
	var ap := creatures.get_puppet(int(ev.get("id", -1)))
	var g := st.grid
	var p: Vector2i = ev.get("p", Vector2i(-1, -1))
	var pos := vp.global_position if vp else (TerrainMesher.tile_center(g, p) if g.in_bounds(p) else Vector3.ZERO)
	var ranged := bool(ev.get("ranged", false))
	var w := Defs.weight(a.kind) if a else 1
	var close := _near_camera(pos)
	var involved := _mine(a) or _mine(v)
	if ap and not ranged:
		ap.blow()
	if vp and vp.visible and (close or involved):
		var cam := get_viewport().get_camera_3d()
		var right := cam.global_transform.basis.x if cam else Vector3.RIGHT
		var dir := (pos - ap.global_position).dot(right) if ap else 1.0
		vp.knockback(dir, KNOCK[w] * (1.3 if bool(ev.get("flank", false)) else 1.0))
		vp.hitstop = maxf(vp.hitstop, HITSTOP[w])
		if ap and not ranged:
			ap.hitstop = maxf(ap.hitstop, HITSTOP[w] * 0.8)
	if not (close or involved):
		return
	var hit_at := pos + Vector3(0, 1.2, 0)
	if ap and not ranged:
		hit_at = pos.lerp(ap.global_position, 0.3) + Vector3(0, 1.25, 0)
	_impact(hit_at + Vector3(randf_range(-0.2, 0.2), randf_range(-0.15, 0.15), 0), 0.0028 + 0.0008 * w)
	_fire(_sparks, _spark_i, hit_at)
	_spark_i += 1
	if w >= 1 or randf() < 0.5:
		_fire(_scraps, _scrap_i, hit_at)
		_scrap_i += 1
	var dmg := int(ev.get("dmg", 0))
	var flank := bool(ev.get("flank", false))
	var col := Color(1.0, 0.97, 0.85)
	if _mine(v):
		col = Color(1.0, 0.42, 0.32)
	elif not _mine(a):
		col = Color(0.85, 0.85, 0.9)
	var text := ("-%d!" if flank else "-%d") % dmg
	_number(pos + Vector3(randf_range(-0.35, 0.35), (vp.top() if vp else 1.8) + 0.25, 0), text, col,
		NUM_SCALE[w] * (1.2 if flank else 1.0))
	if w >= 2 and rig and close:
		rig.shake(0.07, pos)


## Show a pooled damage number: pops in, rises, fades.
func _number(at: Vector3, text: String, color: Color, k: float) -> void:
	var l := _nums[_num_i % _nums.size()]
	_num_i += 1
	if l.has_meta("tw"):
		var old: Tween = l.get_meta("tw")
		if old and old.is_valid():
			old.kill()
	l.text = text
	l.modulate = color
	l.outline_modulate = Color(0.16, 0.03, 0.05)
	l.pixel_size = 0.0062 * k
	l.position = at
	l.scale = Vector3.ONE * 1.5
	l.visible = true
	var tw := create_tween()
	tw.tween_property(l, "scale", Vector3.ONE, 0.1).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(l, "position:y", at.y + 0.9, NUM_LIFE).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(l, "modulate:a", 0.0, NUM_LIFE * 0.4).set_delay(NUM_LIFE * 0.6)
	tw.parallel().tween_property(l, "outline_modulate:a", 0.0, NUM_LIFE * 0.4).set_delay(NUM_LIFE * 0.6)
	tw.tween_callback(func() -> void: l.visible = false)
	l.set_meta("tw", tw)


func _impact(at: Vector3, pixel: float) -> void:
	var s := _impacts[_impact_i % _impacts.size()]
	_impact_i += 1
	if s.has_meta("tw"):
		var old: Tween = s.get_meta("tw")
		if old and old.is_valid():
			old.kill()
	s.pixel_size = pixel
	s.position = at
	s.modulate = Color.WHITE
	s.scale = Vector3.ONE * 0.3
	s.rotation.z = randf_range(-0.5, 0.5)
	s.visible = true
	var tw := create_tween()
	tw.tween_property(s, "scale", Vector3.ONE * 1.15, 0.08).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(s, "modulate:a", 0.0, 0.16)
	tw.tween_callback(func() -> void: s.visible = false)
	s.set_meta("tw", tw)


func _fire(pool: Array[CPUParticles3D], i: int, at: Vector3) -> void:
	if pool.is_empty():
		return
	var p := pool[i % pool.size()]
	p.global_position = at
	p.restart()


## K.O.: a sticker slams in over the victim, a puff and a little camera kick nearby.
func _knock_out(ev: Dictionary) -> void:
	var vp := creatures.get_puppet(int(ev.get("id", -1)))
	var g := client.state.grid
	var p: Vector2i = ev.get("p", Vector2i(-1, -1))
	var pos := vp.global_position if vp else (TerrainMesher.tile_center(g, p) if g.in_bounds(p) else Vector3.ZERO)
	if vp:
		vp.knockback(1.0 if randf() < 0.5 else -1.0, 1.0)
		vp.hitstop = 0.12
	if _ko_tex:
		_sticker(_ko_tex, pos + Vector3(0, (vp.top() if vp else 1.8) + 0.9, 0), 0.0036, 1.1)


## A sticker that slams down from big, wobbles and fades.
func _sticker(tex: Texture2D, at: Vector3, pixel: float, life: float) -> void:
	var s := Sprite3D.new()
	s.texture = tex
	s.pixel_size = pixel
	s.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	s.shaded = false
	s.no_depth_test = true
	s.render_priority = 8
	s.position = at
	s.scale = Vector3.ONE * 2.2
	s.modulate.a = 0.0
	add_child(s)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(s, "scale", Vector3.ONE, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_property(s, "modulate:a", 1.0, 0.1)
	tw.chain().tween_property(s, "scale", Vector3.ONE * 1.1, 0.07)
	tw.chain().tween_property(s, "scale", Vector3.ONE, 0.08)
	tw.chain().tween_interval(life)
	tw.chain().tween_property(s, "modulate:a", 0.0, 0.35)
	tw.chain().tween_callback(s.queue_free)


## A fighter dropped onto enemies: the stunned ones are knocked back, a shockwave in its keeper's
## colour, and the slogan.
func _drop_splash(ev: Dictionary) -> void:
	var g := client.state.grid
	var p: Vector2i = ev.get("p", Vector2i(-1, -1))
	if not g.in_bounds(p):
		return
	var at := TerrainMesher.tile_center(g, p)
	var w := int(ev.get("w", 1))
	var col := GameSettings.keeper_color(int(ev.get("f", 0)), client.state)
	for c: Creature in client.state.creatures.values():
		if c.faction != int(ev.get("f", -1)) and CreatureAI.cheb(c.tile, p) <= Defs.DROP_SPLASH_RADIUS:
			var vp := creatures.get_puppet(c.id)
			if vp:
				var cam := get_viewport().get_camera_3d()
				var right := cam.global_transform.basis.x if cam else Vector3.RIGHT
				vp.knockback((vp.global_position - at).dot(right), 1.0)
	var fx := get_parent() as FxLayer
	if fx:
		fx._ground_ring(at, Defs.TILE_SIZE * (1.4 + 0.3 * w), col.lightened(0.25), 0.55)
		fx._burst(at + Vector3(0, 0.3, 0), Color(0.62, 0.5, 0.4), 26 + 10 * w, 0.24, 5.0, 0.7)
		fx._float_text(at + Vector3(0, 5.6, 0), "SURPRISE REORG!", col.lightened(0.45), Color(0.18, 0.02, 0.04), 2.0, 1.6)
	for n in 2:
		_fire(_scraps, _scrap_i, at + Vector3(0, 0.8, 0))
		_scrap_i += 1


# --- Per frame: fight zones, flags over the fleeing, fists over the boosted ---------------------

func _process(delta: float) -> void:
	if not client or not client.is_ready():
		return
	_t += delta
	_zone_t -= delta
	if _zone_t <= 0.0:
		_zone_t = ZONE_EVERY
		fights = find_fights(client.state, creatures.fog if creatures else null)
		_sync_zones()
		if creatures:
			creatures.crowded = crowded_ids(fights)
	_animate_zones(delta)
	_update_marks()


## Melee clusters with at least two sides in them: creatures fighting (CState.FIGHT) or dazed,
## linked when within ZONE_LINK tiles of each other. Each fight:
## {key (lowest creature id), at: Vector2 (tile centre of mass), r: radius in tiles, ids,
## sides: {faction: {n, hp, max}}}. Fog: only creatures the local keeper can see (fog may be null).
static func find_fights(st: GameState, fog: FogSight) -> Array[Dictionary]:
	var fighters: Array[Creature] = []
	for c: Creature in st.creatures.values():
		# (Dazed ones too: a side stunned by a drop or Mandatory Fun is still in the fight.)
		if (c.state == Defs.CState.FIGHT or c.state == Defs.CState.DAZED) and (fog == null or fog.shows(c)):
			fighters.append(c)
	fighters.sort_custom(func(x: Creature, y: Creature) -> bool: return x.id < y.id)
	var groups: Array = []
	for c in fighters:
		var into := -1
		for gi in groups.size():
			for o: Creature in groups[gi]:
				if CreatureAI.cheb(c.tile, o.tile) <= ZONE_LINK:
					into = gi
					break
			if into >= 0:
				break
		if into < 0:
			groups.append([c])
		else:
			groups[into].append(c)
	# Merge groups that grew into each other.
	var merged := true
	while merged:
		merged = false
		for i in groups.size():
			for j in range(i + 1, groups.size()):
				if _touch(groups[i], groups[j]):
					groups[i].append_array(groups[j])
					groups.remove_at(j)
					merged = true
					break
			if merged:
				break
	var out: Array[Dictionary] = []
	for gr: Array in groups:
		var sides := {}
		var sum := Vector2.ZERO
		var ids: Array[int] = []
		for c: Creature in gr:
			ids.append(c.id)
			sum += Vector2(c.tile)
			var s: Dictionary = sides.get(c.faction, {"n": 0, "hp": 0, "max": 0})
			s["n"] += 1
			s["hp"] += maxi(0, c.hp)
			s["max"] += Defs.max_hp(c.kind, c.level)
			sides[c.faction] = s
		if sides.size() < 2:
			continue
		var at := sum / gr.size()
		var r := 1.0
		for c: Creature in gr:
			r = maxf(r, (Vector2(c.tile) - at).length())
		ids.sort()
		out.append({"key": ids[0], "at": at, "r": minf(r + 0.9, 7.0), "ids": ids, "sides": sides})
	return out


## QA: creatures in fights of CROWD_FIGHT or more (id -> true). Their tags thin out
## (CreatureLayer.crowded); the zone and the FightReadout carry the totals.
static func crowded_ids(found: Array[Dictionary]) -> Dictionary:
	var out := {}
	for fight in found:
		var ids: Array = fight["ids"]
		if ids.size() >= CROWD_FIGHT:
			for id: int in ids:
				out[id] = true
	return out


static func _touch(a: Array, b: Array) -> bool:
	for x: Creature in a:
		for y: Creature in b:
			if CreatureAI.cheb(x.tile, y.tile) <= ZONE_LINK:
				return true
	return false


## The colour of a side (a keeper, the heroes, neutrals) as players see it.
static func side_color(side: int, st: GameState) -> Color:
	if side >= 0 and side < st.factions.size():
		return GameSettings.keeper_color(side, st)
	if side == Defs.NEUTRAL:
		return Color(0.75, 0.72, 0.68)
	return Defs.HERO_COLOR


## The two sides a fight is drawn with: yours first when you are in it, else the two biggest.
static func two_sides(fight: Dictionary, me: int) -> Array[int]:
	var keys: Array = (fight["sides"] as Dictionary).keys()
	keys.sort_custom(func(a: int, b: int) -> bool:
		if (a == me) != (b == me):
			return a == me
		var sa: Dictionary = fight["sides"][a]
		var sb: Dictionary = fight["sides"][b]
		return int(sa["hp"]) > int(sb["hp"]) or (int(sa["hp"]) == int(sb["hp"]) and a < b))
	var out: Array[int] = [int(keys[0]), int(keys[1])]
	return out


func _sync_zones() -> void:
	var st := client.state
	var g := st.grid
	for z in _zones:
		z["live"] = false
	for fight in fights:
		var z := _zone_for(fight)
		if z.is_empty():
			break
		z["live"] = true
		z["key"] = fight["key"]
		var at: Vector2 = fight["at"]
		var tile := Vector2i(roundi(at.x), roundi(at.y))
		var ground := TerrainMesher.tile_center(g, tile) if g.in_bounds(tile) else Vector3.ZERO
		z["at"] = Vector3(at.x * Defs.TILE_SIZE + Defs.TILE_SIZE * 0.5, ground.y + 0.07, at.y * Defs.TILE_SIZE + Defs.TILE_SIZE * 0.5)
		z["r"] = float(fight["r"]) * Defs.TILE_SIZE
		var two := two_sides(fight, client.faction)
		var sa: Dictionary = fight["sides"][two[0]]
		var sb: Dictionary = fight["sides"][two[1]]
		var mat: ShaderMaterial = z["mat"]
		mat.set_shader_parameter("col_a", side_color(two[0], st))
		mat.set_shader_parameter("col_b", side_color(two[1], st))
		var total := maxf(1.0, float(sa["hp"]) + float(sb["hp"]))
		z["share"] = clampf(float(sa["hp"]) / total, 0.04, 0.96)


func _zone_for(fight: Dictionary) -> Dictionary:
	for z in _zones:
		if not z["live"] and int(z["key"]) == int(fight["key"]):
			return z
	# The nearest free one (fights drift; their lowest id can change), else a new one.
	var at: Vector2 = fight["at"]
	var best: Dictionary = {}
	var best_d := 4.0 * Defs.TILE_SIZE
	for z in _zones:
		var zat: Vector3 = z["at"]
		if z["live"] or float(z["fade"]) <= 0.01:
			continue
		var d := Vector2(zat.x / Defs.TILE_SIZE - 0.5, zat.z / Defs.TILE_SIZE - 0.5).distance_to(at) * Defs.TILE_SIZE
		if d < best_d:
			best_d = d
			best = z
	if not best.is_empty():
		return best
	for z in _zones:
		if not z["live"] and float(z["fade"]) <= 0.01:
			z["new"] = true
			return z
	if _zones.size() >= ZONE_POOL:
		return {}
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(2, 2)
	q.orientation = PlaneMesh.FACE_Y
	mi.mesh = q
	var mat := ShaderMaterial.new()
	mat.shader = _shader
	mat.render_priority = 1
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visible = false
	add_child(mi)
	var z := {"node": mi, "mat": mat, "key": -1, "at": Vector3.ZERO, "r": 4.0, "live": false, "fade": 0.0,
		"share": 0.5, "shown_share": 0.5, "shown_r": 1.0, "new": true}
	_zones.append(z)
	return z


func _animate_zones(delta: float) -> void:
	for z in _zones:
		var mi: MeshInstance3D = z["node"]
		var target_fade := 1.0 if z["live"] else 0.0
		z["fade"] = move_toward(float(z["fade"]), target_fade, delta * (3.0 if z["live"] else 1.5))
		mi.visible = float(z["fade"]) > 0.01
		if not mi.visible:
			continue
		var at: Vector3 = z["at"]
		if z.get("new", false):
			mi.position = at
			z["shown_r"] = float(z["r"]) * 0.6
			z["new"] = false
		mi.position = mi.position.lerp(at, clampf(delta * 6.0, 0.0, 1.0))
		z["shown_r"] = lerpf(float(z["shown_r"]), float(z["r"]), clampf(delta * 5.0, 0.0, 1.0))
		z["shown_share"] = lerpf(float(z["shown_share"]), float(z["share"]), clampf(delta * 4.0, 0.0, 1.0))
		var r := float(z["shown_r"]) * (1.0 + 0.03 * sin(_t * 5.0))
		mi.scale = Vector3(r, 1.0, r)
		var mat: ShaderMaterial = z["mat"]
		mat.set_shader_parameter("band", clampf(0.55 * Defs.TILE_SIZE / maxf(1.0, r) * 0.5, 0.03, 0.2))
		mat.set_shader_parameter("fade", float(z["fade"]))
		mat.set_shader_parameter("share", float(z["shown_share"]))
		mat.set_shader_parameter("turn", _t * 0.03)


## A white flag over creatures running for it (effect "flee"/"retreat"), a fist over Team Building.
func _update_marks() -> void:
	var a := client.state.arsenal
	var tick := client.state.tick
	_sync_marks(_flags, func(id: int) -> bool: return a.has_effect(id, "flee", tick) or a.has_effect(id, "retreat", tick),
		_flee_tex, 0.0062)
	_sync_marks(_fists, func(id: int) -> bool: return a.has_effect(id, "team", tick), _fist_tex, 0.0016)
	for id: int in _flags:
		var p := creatures.get_puppet(id)
		var s: Sprite3D = _flags[id]
		s.visible = p.visible
		s.position = p.global_position + Vector3(0.25, p.top() + 0.75 + absf(sin(_t * 7.0 + id)) * 0.15, 0)
		s.rotation.z = sin(_t * 9.0 + id) * 0.15
	for id: int in _fists:
		var p := creatures.get_puppet(id)
		var s: Sprite3D = _fists[id]
		s.visible = p.visible
		var beat := 1.0 + 0.12 * absf(sin(_t * 6.0 + id))
		s.scale = Vector3.ONE * beat
		s.position = p.global_position + Vector3(-0.3, p.top() + 0.7, 0)


func _sync_marks(marks: Dictionary, has: Callable, tex: Texture2D, pixel: float) -> void:
	for id: int in marks.keys():
		if not has.call(id) or not creatures.get_puppet(id):
			(marks[id] as Node).queue_free()
			marks.erase(id)
	if not tex:
		return
	for id: int in client.state.arsenal.effects:
		if marks.has(id) or not has.call(id) or not creatures.get_puppet(id):
			continue
		var s := Sprite3D.new()
		s.texture = tex
		s.pixel_size = pixel
		s.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		s.shaded = false
		s.no_depth_test = true
		s.render_priority = 6
		add_child(s)
		marks[id] = s
