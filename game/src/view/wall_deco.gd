class_name WallDeco
extends Node3D
## Wall-mounted decoration that makes claimed territory feel inhabited: torches and braziers
## on raw earth, office touches (banners in the owner's colour, lava lamps, clocks, the
## "days without incident" board) on reinforced walls. Placement is procedural and stable:
## every wall face bordering claimed floor is a candidate, two in five along a wall get a piece.
## Flames are emissive meshes with a flicker shader; only the MAX_LIGHTS flames nearest the
## camera focus get a real (flickering) OmniLight.

const MAX_LIGHTS := 8
const LIGHT_RANGE := 9.0
const REFRESH_SEC := 0.35
const LIGHT_SEC := 0.3
## How far down the wall face (0 = top, 1 = foot) pieces are mounted; 1/3 is a mesh vertex.
const MOUNT_F := 1.0 / 3.0
## The models are built at prop scale; on a 3-high wall they read better a size up.
const SCALE := 1.5
## Rooms whose furniture lines the walls (keep their walls clear).
const BUSY_ROOMS := [Defs.Room.LIBRARY, Defs.Room.BREAK_ROOM, Defs.Room.WORKSHOP]
## [model, weight] per wall kind
const RAW_KINDS := [["torch", 70], ["brazier", 30]]
const OFFICE_KINDS := [["banner", 30], ["torch", 22], ["lava_lamp", 18], ["notice", 15], ["clock", 15]]
## Local offset (model space, +Z out of the wall) of the light for flame pieces.
const LIGHT_OFFSET := {
	"torch": Vector3(0, 0.75, 0.48),
	"brazier": Vector3(0, 0.45, 0.48),
	"lava_lamp": Vector3(0, 0.45, 0.25),
}
const LIGHT_COLOR := {
	"torch": Color(1.0, 0.55, 0.2),
	"brazier": Color(1.0, 0.5, 0.16),
	"lava_lamp": Color(1.0, 0.4, 0.5),
}

var grid: Grid
var factions: Array[Faction] = []
## Fog of war: the local keeper's bit in grid.explored (0: everything shows). Set by TerrainView.
var fog_bit := 0

## "x,y,di" -> {node, kind, owner, light_pos}
var _items: Dictionary = {}
var _dirty := false
## Tiles that changed since the last refresh (only the walls around them are looked at again),
## or _full: the whole map.
var _dirty_tiles: Dictionary = {}
var _full := true
var _refresh_t := 0.0
var _light_t := 0.0
var _lights: Array[OmniLight3D] = []
var _lit: Array = []   # light_pos per pooled light (Vector3), parallel to _lights
var _flame_outer: ShaderMaterial
var _flame_core: ShaderMaterial


func setup(g: Grid, faction_list: Array[Faction]) -> void:
	grid = g
	factions = faction_list
	for it: Dictionary in _items.values():
		(it["node"] as Node3D).queue_free()
	_items.clear()
	if _lights.is_empty():
		for i in MAX_LIGHTS:
			var l := OmniLight3D.new()
			l.omni_range = LIGHT_RANGE
			l.omni_attenuation = 1.4
			l.shadow_enabled = false
			l.visible = false
			add_child(l)
			_lights.append(l)
			_lit.append(Vector3.INF)
	_full = true
	_refresh()
	_assign_lights()


## Tile p changed (no tile: everything may have).
func mark_dirty(p: Vector2i = Vector2i(-1, -1)) -> void:
	_dirty = true
	if p.x < 0:
		_full = true
	else:
		_dirty_tiles[p] = true


func item_count() -> int:
	return _items.size()


func _process(delta: float) -> void:
	if not grid:
		return
	_refresh_t -= delta
	if _dirty and _refresh_t <= 0.0:
		_dirty = false
		_refresh_t = REFRESH_SEC
		_refresh()
	_light_t -= delta
	if _light_t <= 0.0:
		_light_t = LIGHT_SEC
		_assign_lights()
	var t := Time.get_ticks_msec() / 1000.0
	for i in _lights.size():
		var l := _lights[i]
		if l.visible:
			var ph := float(i) * 1.7
			l.light_energy = 2.6 * (0.82 + 0.1 * sin(t * 11.0 + ph) + 0.08 * sin(t * 23.0 + ph * 2.3))


## Bring the placed pieces in line with the grid: add new ones, drop stale ones. Only the walls
## around changed tiles, unless everything may have changed (a scan of the whole map).
func _refresh() -> void:
	if _full or _dirty_tiles.size() > 200:
		_full = false
		_dirty_tiles.clear()
		var want := _desired()
		for key: String in _items.keys():
			_sync_item(key, want.get(key, []))
		for key: String in want:
			_sync_item(key, want[key])
		return
	var walls := {}
	for t: Vector2i in _dirty_tiles:
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				var q := t + Vector2i(dx, dy)
				if grid.in_bounds(q):
					walls[q] = true
	_dirty_tiles.clear()
	for p: Vector2i in walls:
		for di in 4:
			_sync_item("%d,%d,%d" % [p.x, p.y, di], _want_at(p, di))


## Make the piece at key match w ([kind, owner, wall tile, direction index], [] for none).
func _sync_item(key: String, w: Array) -> void:
	var it: Dictionary = _items.get(key, {})
	if not it.is_empty() and (w.is_empty() or w[0] != it["kind"] or w[1] != it["owner"]):
		(it["node"] as Node3D).queue_free()
		_items.erase(key)
	if not w.is_empty() and not _items.has(key):
		_items[key] = _place(w[2], w[3], w[0], w[1])


## key -> [kind, owner, wall tile, direction index]
func _desired() -> Dictionary:
	var out := {}
	var g := grid
	for y in g.height:
		for x in g.width:
			if not Defs.is_solid(g.kind[y * g.width + x]):
				continue
			for di in 4:
				var w := _want_at(Vector2i(x, y), di)
				if not w.is_empty():
					out["%d,%d,%d" % [x, y, di]] = w
	return out


## The piece wanted on the face of wall p towards direction index di: [kind, owner, p, di], or
## [] for none.
func _want_at(p: Vector2i, di: int) -> Array:
	var g := grid
	var i := g.idx(p)
	if not Defs.is_solid(g.kind[i]):
		return []
	var d := Grid.DIRS4[di]
	var q := p + d
	if not g.in_bounds(q):
		return []
	var qi := g.idx(q)
	var qk := g.kind[qi]
	if g.owner[qi] <= 0 or not (qk == Defs.Tile.FLOOR or qk == Defs.Tile.PORTAL):
		return []
	if fog_bit != 0 and not g.explored.is_empty() and (g.explored[qi] & fog_bit) == 0:
		return []  # uncharted: nobody has seen this wall yet
	if g.room[qi] in BUSY_ROOMS:
		return []
	if TerrainMesher.base_y(g, p) - TerrainMesher.base_y(g, q) < Defs.WALL_HEIGHT - 0.5:
		return []
	# Spacing: two faces in five along a wall line (never two side by side).
	var along := p.x if d.y != 0 else p.y
	var line := p.y if d.y != 0 else p.x
	var offset := int(TerrainMesher.tile_seed(Vector2i(line * 4 + di, 977)) * 5.0)
	var slot := posmod(along + offset, 5)
	if slot != 0 and slot != 2:
		return []
	var reinforced := g.kind[i] == Defs.Tile.EARTH and g.owner[i] > 0
	var kinds: Array = OFFICE_KINDS if reinforced else RAW_KINDS
	var kind := _pick(kinds, TerrainMesher.tile_seed(p + Vector2i(di * 101, di * 37)))
	return [kind, g.owner[qi] - 1, p, di]


static func _pick(kinds: Array, r: float) -> String:
	var total := 0
	for k: Array in kinds:
		total += int(k[1])
	var acc := 0.0
	for k: Array in kinds:
		acc += float(k[1]) / total
		if r < acc:
			return k[0]
	return kinds[kinds.size() - 1][0]


func _place(p: Vector2i, di: int, kind: String, owner: int) -> Dictionary:
	var d := Grid.DIRS4[di]
	var node := Models.instance("deco_" + kind)
	var pos := TerrainMesher.face_point(grid, p, di, MOUNT_F) + Vector3(d.x, 0, d.y) * 0.03
	node.position = pos
	node.rotation.y = atan2(float(d.x), float(d.y))
	node.scale = Vector3.ONE * SCALE
	add_child(node)
	if kind == "banner" and owner >= 0 and owner < factions.size():
		Models.tint(node, "faction", GameSettings.keeper_color(owner, null) if GameSettings.colorblind else factions[owner].color)
	_set_flames(node)
	var light_pos := Vector3.INF
	if LIGHT_OFFSET.has(kind):
		light_pos = pos + node.basis * (LIGHT_OFFSET[kind] as Vector3)
	return {"node": node, "kind": kind, "owner": owner, "light_pos": light_pos}


## Swap the flame materials for the animated flicker shader (and drop the ink outline).
func _set_flames(node: Node3D) -> void:
	if not _flame_outer:
		var sh: Shader = load("res://shaders/deco_flame.gdshader")
		_flame_outer = ShaderMaterial.new()
		_flame_outer.shader = sh
		_flame_core = ShaderMaterial.new()
		_flame_core.shader = sh
		_flame_core.set_shader_parameter("base_color", Color(1.0, 0.85, 0.35))
		_flame_core.set_shader_parameter("tip_color", Color(1.0, 0.6, 0.12))
		_flame_core.set_shader_parameter("energy", 1.6)
	for mi: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		for s in mi.mesh.get_surface_count():
			var m := mi.get_active_material(s)
			if not m:
				continue
			if m.resource_name.begins_with("flame_core"):
				mi.set_surface_override_material(s, _flame_core)
			elif m.resource_name.begins_with("flame"):
				mi.set_surface_override_material(s, _flame_outer)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Give the real lights to the flames nearest to where the camera looks.
func _assign_lights() -> void:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if not cam:
		return
	var o := cam.global_position
	var dir := -cam.global_basis.z
	var focus := o
	if dir.y < -0.05:
		focus = o + dir * ((o.y - 2.0) / -dir.y)
	var cands: Array = []
	for it: Dictionary in _items.values():
		var lp: Vector3 = it["light_pos"]
		if lp != Vector3.INF:
			cands.append([lp.distance_squared_to(focus), lp, it["kind"]])
	cands.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for i in _lights.size():
		var l := _lights[i]
		if i < cands.size() and cands[i][0] < 60.0 * 60.0:
			l.visible = true
			l.position = cands[i][1]
			l.light_color = LIGHT_COLOR[cands[i][2]]
		else:
			l.visible = false
