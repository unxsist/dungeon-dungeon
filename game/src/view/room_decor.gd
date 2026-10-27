class_name RoomDecor
extends Node3D
## Furnishes rooms with the 3D props from assets/models (built by art/blender/props.py).
##
## Every room type has a kit (KITS) and each room is laid out as a whole, so rooms look
## designed rather than tiled, and scale from 3x3 to huge:
##   - centre features: a "big" piece over a 2x2 block once a room is 4x4 or larger, more
##     of them (and "mid" one-tile pieces) spaced out in big rooms; a 3x3 room gets one mid
##   - wall tiles: tall pieces backed onto the wall, facing in ("low" ones on the south
##     side, which faces the default camera), a small piece tucked into each corner,
##     posters and banners hung on the walls above low pieces
##   - inner tiles: free-standing islands on a checker pattern (walkways in between) and
##     a little clutter; Lairs put a bed on every tile, Treasuries a coin heap
## Room outline edges onto open floor count as walls too, except on the south side.
## use_spot() tells the creature layer where a creature stands (or lies) to use a tile.
## RoomLife (a child) animates whatever is placed here.

const HALF := Defs.TILE_SIZE * 0.5
const WALL_GAP := 0.14           ## props keep this far off a wall (walls are bumpy)
const FILL_UPDATE_SEC := 0.4
const POSTER_SIZE := Vector2(0.95, 1.4)
const POSTER_Y := 2.25
const BANNER_SIZE := Vector2(3.3, 1.1)
const BANNER_Y := 2.38

## Room kits. Pieces are model names (assets/models), posters are assets/textures/posters.
##   wall / low / corner / side / island / clutter: see the class comment
##   big: 2x2-tile centre piece, mid: 1-tile centre piece
##   every: "bed" or "heap": a piece every tile needs (every Lair tile can be a bed,
##          every Treasury tile stores gold)
const KITS := {
	Defs.Room.TREASURY: {
		"wall": ["counting_desk", "money_bags"], "low": ["money_bags"], "corner": ["scales", "money_bags"],
		"big": "gold_mountain", "mid": "vault", "every": "heap", "posters": ["poster_profit"],
	},
	Defs.Room.LAIR: {
		"corner": ["lava_lamp"], "side": ["nightstand"], "big": "lounge", "mid": "lounge_small",
		"every": "bed", "posters": ["poster_hang_in_there"],
	},
	Defs.Room.BREAK_ROOM: {
		"wall": ["vending", "coffee_bar", "fridge", "vending", "kitchenette"], "low": ["kitchenette", "coffee_bar"],
		"corner": ["water_cooler", "plant_sad"], "side": ["plant_sad", "water_cooler"], "island": ["table_cafe"], "big": "ping_pong", "mid": "foosball",
		"posters": ["poster_employee_month"], "banner": "banner_mandatory_fun",
	},
	Defs.Room.LIBRARY: {
		"wall": ["bookshelf", "bookshelf_scrolls", "bookshelf", "filing_cabinet"], "low": ["form_stacks"],
		"corner": ["candelabra"], "side": ["form_stacks", "candelabra"], "island": ["reading_desk", "globe", "reading_desk"], "clutter": ["form_stacks"],
		"big": "orrery", "mid": "lectern", "posters": ["poster_read_fine_print"],
	},
	Defs.Room.WORKSHOP: {
		"wall": ["workbench", "gear_machine", "workbench", "crates"], "low": ["crates", "barrel"],
		"corner": ["barrel", "crates"], "side": ["barrel"], "island": ["anvil", "grindstone"], "sparse": true, "clutter": ["crates", "barrel"],
		"big": "forge", "mid": "forge_small", "posters": ["poster_safety"],
	},
}
## The Training Room comes from another part: looked up by name so this works
## before and after Defs.Room.TRAINING exists.
const TRAINING_KIT := {
	"wall": ["weight_rack", "punching_bag"], "low": ["weight_rack"], "corner": ["punching_bag"],
	"island": ["dummy"], "clutter": ["dummy"], "sparse": true, "big": "boxing_ring", "mid": "sparring_mat", "posters": ["poster_gains", "poster_synergy"],
}
## HR Office, Shredding & Recycling, Conference Room and Server Room (the rooms part).
##   dense: every inner tile gets an island (HR: a booth per tile, one captive each)
const OFFICE_KITS := {
	Defs.Room.HR_OFFICE: {
		"wall": ["interview_booth", "hr_stamp_desk", "interview_booth", "filing_cabinet"], "low": ["hr_waiting_bench"],
		"corner": ["water_cooler", "plant_sad"], "side": ["filing_cabinet", "water_cooler"], "island": ["interview_booth"],
		"dense": true, "big": "hr_reception", "mid": "interview_booth",
		"posters": ["poster_no_i_in_team", "poster_exit_interview"], "banner": "banner_human_resources",
	},
	Defs.Room.RECYCLING: {
		"wall": ["recycling_bins", "conveyor", "paper_bales", "conveyor"], "low": ["recycling_bins"],
		"corner": ["paper_bales", "recycling_bins"], "side": ["paper_bales"], "island": ["compactor", "paper_bales"],
		"sparse": true, "clutter": ["paper_bales"], "big": "shredder_big", "mid": "shredder_small",
		"posters": ["poster_reincarnate"],
	},
	Defs.Room.CONFERENCE: {
		"wall": ["whiteboard", "projector_screen", "credenza"], "low": ["credenza"],
		"corner": ["flip_chart", "plant_sad", "water_cooler"], "side": ["plant_sad", "flip_chart"],
		"island": ["meeting_table_round"], "sparse": true, "big": "conference_table", "mid": "meeting_table_round",
		"posters": ["poster_meetings", "poster_synergy"], "banner": "banner_meeting",
	},
	Defs.Room.SERVER: {
		"wall": ["server_rack", "server_rack", "cooling_unit"], "low": ["ups_box"],
		"corner": ["cactus_sad", "cooling_unit"], "side": ["cactus_sad"], "island": ["server_rack_double"],
		"clutter": ["cable_spool"], "big": "server_core", "mid": "server_rack_double",
		"posters": ["poster_turn_it_off", "poster_cloud"],
	},
}
## Where a user stands (or lies) at a piece, in the piece's local space: [offset, lie].
## Pieces not listed: right in front of them.
const SPOTS := {
	"bed": [Vector3(0, 0.82, 0), true],
	"table_cafe": [Vector3(1.25, 0, 0.45), false],
	"reading_desk": [Vector3(0, 0, 1.15), false],
	"lounge_small": [Vector3(0, 0.22, 1.0), true],
	"sparring_mat": [Vector3(0.0, 0.12, 0.6), false],
	"dummy": [Vector3(0, 0, 1.1), false],
	"bedroll": [Vector3(0, 0.25, 0), true],
	"globe": [Vector3(0.9, 0, 0.6), false],
	"grindstone": [Vector3(0, 0, -0.95), false],
	# Rooms part: a captive lies in its booth; huddles sit at a chair.
	"interview_booth": [Vector3(0, 0, 0.15), false],
	"meeting_table_round": [Vector3(-1.13, 0, 0.65), false],
	"paper_bales": [Vector3(0, 0, 1.2), false],
	"shredder_small": [Vector3(0, 0, 1.55), false],
}
## Big centre pieces: how far from their centre users stand, and how high.
const RING_SPOTS := {
	"gold_mountain": [3.3, 0.0], "lounge": [2.9, 0.22], "ping_pong": [3.3, 0.0], "orrery": [2.75, 0.36],
	"forge": [2.5, 0.07], "boxing_ring": [1.7, 0.6],
	"hr_reception": [2.9, 0.0], "shredder_big": [3.2, 0.0], "conference_table": [2.3, 0.0], "server_core": [3.0, 0.0],
}
## Centre pieces drawn larger than modelled.
const SCALE := {"ping_pong": 1.25, "conference_table": 1.3}
const BLANKETS: Array[Color] = [Color(0.55, 0.25, 0.75), Color(0.15, 0.55, 0.6), Color(0.8, 0.22, 0.2),
	Color(0.95, 0.55, 0.15), Color(0.25, 0.4, 0.8)]

var client: Client
var life: RoomLife
## Remains, rack fires, the meeting sign and the newer rooms' effects (RoomsView).
var office: RoomsView
## room key -> {"root": Node3D, "items": Array, "tiles": PackedInt32Array, "room": int}
var _rooms: Dictionary = {}
var _room_of: Dictionary = {}    ## tile index -> room key
var _spots: Dictionary = {}      ## tile index -> {pos, lie}
var _dirty: Dictionary = {}
var _fill_timer := 0.0
static var _poster_mats: Dictionary = {}


func setup(c: Client) -> void:
	client = c
	if not life:
		life = RoomLife.new()
		life.name = "Life"
		add_child(life)
	life.setup(c)
	if not office:
		office = RoomsView.new()
		office.name = "Office"
		add_child(office)
	office.setup(c)
	for r: Dictionary in _rooms.values():
		r["root"].queue_free()
	_rooms.clear()
	_room_of.clear()
	_spots.clear()
	var g := client.state.grid
	for i in g.room.size():
		if g.room[i] != Defs.Room.NONE:
			_dirty[i] = true


## A room tile changed: its neighbours' layout may change too (edges move).
func refresh_tile(p: Vector2i) -> void:
	var g := client.state.grid
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			var q := p + Vector2i(dx, dy)
			if g.in_bounds(q):
				_dirty[g.idx(q)] = true


func _process(delta: float) -> void:
	if not client or not client.is_ready():
		return
	if not _dirty.is_empty():
		_relayout(_dirty.keys())
		_dirty.clear()
	_fill_timer -= delta
	if _fill_timer <= 0.0:
		_fill_timer = FILL_UPDATE_SEC
		_update_treasuries()
		_update_vending()


## Where a creature using tile p should stand. Returns {pos, lie}.
func use_spot(p: Vector2i) -> Dictionary:
	var g := client.state.grid
	var spot: Dictionary = _spots.get(g.idx(p), {})
	if spot.is_empty():
		return {"pos": TerrainMesher.tile_center(g, p), "lie": false}
	return spot


func _kit(room: int) -> Dictionary:
	if KITS.has(room):
		return KITS[room]
	if room == Defs.Room.get("TRAINING", -1):
		return TRAINING_KIT
	return OFFICE_KITS.get(room, {})


# --- room bookkeeping -----------------------------------------------------------------

## Re-furnish every room touched by the dirty tiles. A room only rebuilds when its shape
## or its walls changed (bed claims and snack stock don't move furniture).
func _relayout(dirty: Array) -> void:
	var g := client.state.grid
	var seen := {}
	var keep := {}
	var build := []
	var stale := {}
	for i: int in dirty:
		if _room_of.has(i):
			stale[_room_of[i]] = true
		if seen.has(i) or g.room[i] == Defs.Room.NONE or g.room[i] == Defs.Room.HEART:
			continue
		var comp := _flood(i)
		for j: int in comp:
			seen[j] = true
		var key := _room_key(comp)
		keep[key] = true
		if not _rooms.has(key):
			build.append([key, comp])
	for key: String in stale:
		if not keep.has(key):
			_clear_room(key)
	for b: Array in build:
		_build_room(b[0], b[1])


func _flood(start: int) -> PackedInt32Array:
	var g := client.state.grid
	var room := g.room[start]
	var owner := g.owner[start]
	var out := PackedInt32Array()
	var seen := {start: true}
	var stack: Array[int] = [start]
	while not stack.is_empty():
		var i: int = stack.pop_back()
		out.append(i)
		var p := g.pos(i)
		for d in Grid.DIRS4:
			var q := p + d
			if not g.in_bounds(q):
				continue
			var j := g.idx(q)
			if not seen.has(j) and g.room[j] == room and g.owner[j] == owner:
				seen[j] = true
				stack.append(j)
	out.sort()
	return out


## Identifies a room by type, owner, tiles and which of its edges are solid walls.
func _room_key(comp: PackedInt32Array) -> String:
	var g := client.state.grid
	var walls := PackedInt32Array()
	for i in comp:
		var p := g.pos(i)
		var m := 0
		for k in 4:
			var q := p + Grid.DIRS4[k]
			if not g.in_bounds(q) or Defs.is_solid(g.get_kind(q)):
				m |= 1 << k
		walls.append(m)
	return "%d/%d/%d/%d" % [g.room[comp[0]], g.owner[comp[0]], hash(comp), hash(walls)]


func _clear_room(key: String) -> void:
	var r: Dictionary = _rooms[key]
	r["root"].queue_free()
	for i: int in r["tiles"]:
		if _room_of.get(i, "") == key:
			_room_of.erase(i)
			_spots.erase(i)
	_rooms.erase(key)


# --- layout ---------------------------------------------------------------------------

func _build_room(key: String, comp: PackedInt32Array) -> void:
	var g := client.state.grid
	var room := g.room[comp[0]]
	var root := Node3D.new()
	root.name = "Room_%d" % comp[0]
	add_child(root)
	var r := {"root": root, "items": [], "tiles": comp, "room": room}
	_rooms[key] = r
	for i in comp:
		_room_of[i] = key
		_spots.erase(i)
	var kit := _kit(room)
	if kit.is_empty():
		return
	var inside := {}
	var centroid := Vector2.ZERO
	for i in comp:
		var p := g.pos(i)
		inside[p] = true
		centroid += Vector2(p) + Vector2(0.5, 0.5)
	centroid /= comp.size()
	var covered := _place_features(r, kit, comp, inside, centroid)
	var poster_tiles := _poster_tiles(kit, comp, inside, covered, centroid)
	for i in comp:
		var p := g.pos(i)
		if covered.has(p):
			continue
		_furnish_tile(r, kit, p, inside, poster_tiles.get(p, ""))


## Centre pieces, biggest first, spaced at least four tiles apart. Returns covered tiles.
func _place_features(r: Dictionary, kit: Dictionary, comp: PackedInt32Array, inside: Dictionary, centroid: Vector2) -> Dictionary:
	var g := client.state.grid
	var covered := {}
	var centres: Array[Vector2] = []
	if kit.has("big"):
		var cands: Array = []
		for i in comp:
			var p := g.pos(i)
			if _block_inside(inside, p - Vector2i.ONE, 4):
				cands.append(p)
		cands.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
			return _closer(Vector2(a) + Vector2.ONE, Vector2(b) + Vector2.ONE, centroid))
		for p: Vector2i in cands:
			var c := Vector2(p) + Vector2.ONE
			if not _spaced(centres, c, 5.0):
				continue
			centres.append(c)
			var block: Array[Vector2i] = [p, p + Vector2i(1, 0), p + Vector2i(0, 1), p + Vector2i(1, 1)]
			for q in block:
				covered[q] = true
			_place_big(r, kit["big"], block)
	if kit.has("mid"):
		var cands: Array = []
		for i in comp:
			var p := g.pos(i)
			if _block_inside(inside, p - Vector2i.ONE, 3) and not _touches(covered, p):
				cands.append(p)
		cands.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
			return _closer(Vector2(a) + Vector2(0.5, 0.5), Vector2(b) + Vector2(0.5, 0.5), centroid))
		for p: Vector2i in cands:
			var c := Vector2(p) + Vector2(0.5, 0.5)
			if not _spaced(centres, c, 4.0):
				continue
			centres.append(c)
			covered[p] = true
			_place_mid(r, kit["mid"], p)
	return covered


static func _closer(a: Vector2, b: Vector2, to: Vector2) -> bool:
	var da := a.distance_squared_to(to)
	var db := b.distance_squared_to(to)
	if absf(da - db) > 0.001:
		return da < db
	return a.y < b.y or (a.y == b.y and a.x < b.x)


static func _spaced(centres: Array[Vector2], c: Vector2, d: float) -> bool:
	for o in centres:
		if o.distance_to(c) < d:
			return false
	return true


static func _block_inside(inside: Dictionary, corner: Vector2i, n: int) -> bool:
	for y in n:
		for x in n:
			if not inside.has(corner + Vector2i(x, y)):
				return false
	return true


static func _touches(covered: Dictionary, p: Vector2i) -> bool:
	for y in range(-1, 2):
		for x in range(-1, 2):
			if covered.has(p + Vector2i(x, y)):
				return true
	return false


func _place_big(r: Dictionary, model: String, block: Array[Vector2i]) -> void:
	var g := client.state.grid
	var idxs: Array = []
	for q in block:
		idxs.append(g.idx(q))
	var a := TerrainMesher.tile_center(g, block[0])
	var b := TerrainMesher.tile_center(g, block[3])
	var center := (a + b) * 0.5
	# Big pieces react to anyone busy in the whole room.
	var it := _put(r, model, center, 0.0, Array(r["tiles"]))
	it["fill_tiles"] = idxs
	var spec: Array = RING_SPOTS.get(model, [2.6, 0.0])
	for q in block:
		var tc := TerrainMesher.tile_center(g, q)
		var dir := Vector3(tc.x - center.x, 0, tc.z - center.z).normalized()
		_spots[g.idx(q)] = {"pos": center + dir * spec[0] + Vector3(0, spec[1], 0), "lie": model == "lounge"}


func _place_mid(r: Dictionary, model: String, p: Vector2i) -> void:
	var g := client.state.grid
	var center := TerrainMesher.tile_center(g, p)
	var it := _put(r, model, center, 0.0, Array(r["tiles"]))
	it["fill_tiles"] = [g.idx(p)]
	_spots[g.idx(p)] = _spot_for(model, center, 0.0)


## Pick which wall tiles carry posters (and the banner): spread out, on visible walls.
## Those tiles get a low piece so the poster stays in view.
func _poster_tiles(kit: Dictionary, comp: PackedInt32Array, inside: Dictionary, covered: Dictionary, centroid: Vector2) -> Dictionary:
	var g := client.state.grid
	var out := {}
	if not kit.has("posters"):
		return out
	var cands: Array[Vector2i] = []
	for i in comp:
		var p := g.pos(i)
		if covered.has(p):
			continue
		var back := _backing(p, inside)
		if back != Vector2i.ZERO and back != Vector2i(0, 1) and _is_solid(p + back) and _corner(p, back, inside) == Vector2i.ZERO:
			cands.append(p)
	if cands.is_empty():
		return out
	# North walls first (they face the camera), nearest the middle first.
	cands.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		var na := _backing(a, inside) == Vector2i(0, -1)
		var nb := _backing(b, inside) == Vector2i(0, -1)
		if na != nb:
			return na
		return _closer(Vector2(a), Vector2(b), centroid))
	var posters: Array = kit["posters"]
	var want := maxi(1, (cands.size() + 1) / 3)
	var k := 0
	for p in cands:
		if out.size() >= want:
			break
		var ok := true
		for q: Vector2i in out:
			if absi(q.x - p.x) + absi(q.y - p.y) < 3:
				ok = false
		if not ok:
			continue
		if k == 0 and kit.has("banner") and _backing(p, inside) == Vector2i(0, -1):
			out[p] = kit["banner"]
		else:
			out[p] = posters[(k + p.x + p.y) % posters.size()]
		k += 1
	return out


## Solid neighbours first (N, W, E, S), else open outline edges except the south one.
func _backing(p: Vector2i, inside: Dictionary) -> Vector2i:
	for d: Vector2i in [Vector2i(0, -1), Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, 1)]:
		if _is_solid(p + d):
			return d
	for d: Vector2i in [Vector2i(0, -1), Vector2i(-1, 0), Vector2i(1, 0)]:
		if not inside.has(p + d):
			return d
	return Vector2i.ZERO


## The second edge of a corner tile (perpendicular to `back`), or ZERO.
func _corner(p: Vector2i, back: Vector2i, inside: Dictionary) -> Vector2i:
	for d: Vector2i in [Vector2i(back.y, back.x), Vector2i(-back.y, -back.x)]:
		if _is_solid(p + d) or (not inside.has(p + d) and d != Vector2i(0, 1)):
			return d
	return Vector2i.ZERO


func _is_solid(q: Vector2i) -> bool:
	var g := client.state.grid
	return not g.in_bounds(q) or Defs.is_solid(g.get_kind(q))


static func _pick(list: Array, p: Vector2i) -> String:
	if list.is_empty():
		return ""
	return list[posmod(p.x * 7 + p.y * 13, list.size())]


static func _hash01(p: Vector2i, salt: int) -> float:
	return float(posmod(hash(p.x * 92821 + p.y * 68917 + salt * 31), 1000)) / 1000.0


## Rotation that turns a piece's front (+Z) away from the edge in direction d.
static func _face_away(d: Vector2i) -> float:
	return atan2(-float(d.x), -float(d.y))


func _furnish_tile(r: Dictionary, kit: Dictionary, p: Vector2i, inside: Dictionary, poster: String) -> void:
	var g := client.state.grid
	var i := g.idx(p)
	var center := TerrainMesher.tile_center(g, p)
	var back := _backing(p, inside)
	var corner := _corner(p, back, inside) if back != Vector2i.ZERO else Vector2i.ZERO
	var every: String = kit.get("every", "")
	var dv := Vector3(back.x, 0, back.y)
	var rot := _face_away(back)
	var along := Vector3(cos(rot), 0, -sin(rot))     # the piece's local +X
	var shift := 0.0                                  # along the wall, away from a corner
	if corner != Vector2i.ZERO:
		shift = -0.5 * signf(along.dot(Vector3(corner.x, 0, corner.y)))
	if every == "bed":
		_place_bed(r, p, back, center, kit)
	elif back != Vector2i.ZERO:
		var list: Array = kit.get("low", []) if (back == Vector2i(0, 1) or poster != "") else kit.get("wall", [])
		var model := _pick(list, p)
		if model != "":
			var box := Models.aabb(model)
			var pos := center + dv * (HALF - WALL_GAP + box.position.z) + along * shift
			_put(r, model, pos, rot, [i])
			if every != "heap":
				_spots[i] = _spot_for(model, pos, rot)
			# Narrow pieces get a small companion beside them (away from any corner).
			var half := maxf(-box.position.x, box.end.x)
			if kit.has("side") and half < 0.9 and _hash01(p, 9) < 0.6:
				var side := _pick(kit["side"], p + Vector2i(3, 1))
				var sbox := Models.aabb(side)
				var sx := half + maxf(-sbox.position.x, sbox.end.x) + 0.2
				var sgn := -1.0 if shift > 0.0 else (1.0 if shift < 0.0 else (1.0 if _hash01(p, 10) < 0.5 else -1.0))
				var spos := center + dv * (HALF - WALL_GAP + sbox.position.z) + along * (shift + sgn * sx)
				_put(r, side, spos, rot, [i])
	elif every != "heap":
		_furnish_inner(r, kit, p, center)
	if every == "heap":
		var inward := -dv * 0.9 if back != Vector2i.ZERO else Vector3.ZERO
		var it := _put(r, "coins_small", center + inward, float(posmod(p.x * 31 + p.y * 17, 7)) * 0.9, [i])
		it["heap"] = true
		it["max_scale"] = 0.75 if back != Vector2i.ZERO else 1.0
		if not _spots.has(i):
			_spots[i] = {"pos": center + inward + Vector3(1.15, 0, 0.9), "lie": false}
	if corner != Vector2i.ZERO and kit.has("corner"):
		var model := _pick(kit["corner"], p + corner)
		var box := Models.aabb(model)
		var diag := Vector3(back.x + corner.x, 0, back.y + corner.y)
		var reach := maxf(maxf(-box.position.x, box.end.x), maxf(-box.position.z, box.end.z))
		var pos := center + diag * (HALF - WALL_GAP - reach * 0.8)
		_put(r, model, pos, _face_away(back + corner), [i])
	if poster != "":
		_hang(r, poster, center, back)


func _furnish_inner(r: Dictionary, kit: Dictionary, p: Vector2i, center: Vector3) -> void:
	var g := client.state.grid
	var i := g.idx(p)
	var even := (p.x + p.y) % 2 == 0
	if kit.get("sparse", false):
		even = p.x % 2 == 0 and p.y % 2 == 0
	elif kit.get("dense", false):
		even = true
	if even and kit.has("island"):
		var model: String = kit["island"][floori(_hash01(p, 8) * kit["island"].size())]
		var rot := (_hash01(p, 1) - 0.5) * 0.4
		_put(r, model, center, rot, [i])
		_spots[i] = _spot_for(model, center, rot)
	elif kit.has("clutter") and _hash01(p, 2) < 0.3:
		var model := _pick(kit["clutter"], p)
		var off := Vector3(_hash01(p, 3) - 0.5, 0, _hash01(p, 4) - 0.5) * 1.6
		_put(r, model, center + off, _hash01(p, 5) * TAU, [i])


## Lairs: a bed on every tile. Against a wall the headboard backs onto it, with a
## nightstand beside it; inner beds stand in rows, headboards north.
func _place_bed(r: Dictionary, p: Vector2i, back: Vector2i, center: Vector3, kit: Dictionary) -> void:
	var g := client.state.grid
	var i := g.idx(p)
	var head := back if back != Vector2i.ZERO else Vector2i(0, -1)
	var hv := Vector3(head.x, 0, head.y)
	# The headboard is the bed's local -X; it points along (-cos, sin) of the rotation.
	var rot := atan2(float(head.y), -float(head.x))
	if back == Vector2i.ZERO and (p.x + p.y) % 2 == 1:
		# Inner tiles alternate beds with bedrolls, so a big Lair isn't a dormitory.
		var brot := (_hash01(p, 7) - 0.5) * 1.2
		_put(r, "bedroll", center, brot, [i])
		_spots[i] = _spot_for("bedroll", center, brot)
		return
	var pos := center + hv * (HALF - WALL_GAP - 1.5) if back != Vector2i.ZERO else center
	var it := _put(r, "bed", pos, rot, [i])
	Models.tint(it["node"], "blanket", BLANKETS[posmod(p.x * 3 + p.y * 5, BLANKETS.size())])
	_spots[i] = _spot_for("bed", pos, rot)
	if back != Vector2i.ZERO and kit.has("side") and _hash01(p, 6) < 0.7:
		var side := Vector3(-head.y, 0, head.x)
		var spos := center + hv * (HALF - WALL_GAP - 0.32) + side * 1.2
		_put(r, _pick(kit["side"], p), spos, _face_away(head), [i])


func _spot_for(model: String, pos: Vector3, rot: float) -> Dictionary:
	if SPOTS.has(model):
		var s: Array = SPOTS[model]
		return {"pos": pos + (s[0] as Vector3).rotated(Vector3.UP, rot), "lie": s[1]}
	var box := Models.aabb(model)
	var front := Vector3(sin(rot), 0, cos(rot))
	return {"pos": pos + front * minf(box.end.z + 0.45, 1.9), "lie": false}


func _put(r: Dictionary, model: String, pos: Vector3, rot: float, tiles: Array) -> Dictionary:
	var node := Models.instance(model)
	node.position = pos
	node.rotation.y = rot
	node.scale = Vector3.ONE * float(SCALE.get(model, 1.0))
	(r["root"] as Node3D).add_child(node)
	var it := {"node": node, "model": model, "pos": pos, "rot": rot, "tiles": tiles}
	r["items"].append(it)
	life.add(node, model, tiles)
	return it


## A framed poster (or a wide banner) on the wall behind tile `center`.
func _hang(r: Dictionary, tex_name: String, center: Vector3, back: Vector2i) -> void:
	var banner := tex_name.begins_with("banner")
	var size := BANNER_SIZE if banner else POSTER_SIZE
	var root := Node3D.new()
	root.position = center + Vector3(back.x, 0, back.y) * (HALF - 0.06) + Vector3(0, BANNER_Y if banner else POSTER_Y, 0)
	root.rotation.y = _face_away(back)
	var frame := MeshInstance3D.new()
	var fm := BoxMesh.new()
	fm.size = Vector3(size.x + 0.12, size.y + 0.12, 0.06)
	frame.mesh = fm
	frame.material_override = _poster_material("_frame")
	frame.position.z = 0.02
	root.add_child(frame)
	var quad := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = size
	quad.mesh = qm
	quad.material_override = _poster_material(tex_name)
	quad.position.z = 0.056
	root.add_child(quad)
	(r["root"] as Node3D).add_child(root)


static func _poster_material(tex_name: String) -> Material:
	if _poster_mats.has(tex_name):
		return _poster_mats[tex_name]
	var m := StandardMaterial3D.new()
	if tex_name == "_frame":
		m.albedo_color = Color(0.22, 0.12, 0.08)
		m.roughness = 0.7
		m.next_pass = _ink()
	else:
		m.albedo_texture = load("res://assets/textures/posters/%s.jpg" % tex_name)
		m.roughness = 0.85
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_poster_mats[tex_name] = m
	return m


static func _ink() -> ShaderMaterial:
	var s := ShaderMaterial.new()
	s.shader = load("res://shaders/ink_outline.gdshader")
	s.set_shader_parameter("width", 0.02)
	return s


# --- live state -----------------------------------------------------------------------

## Gold beyond what the heart holds fills treasury tiles in order; heaps grow with it,
## and a gold mountain grows with the gold on the tiles it stands on.
func _update_treasuries() -> void:
	var g := client.state.grid
	var fill := {}
	for f in client.state.factions:
		var stored := maxi(0, f.gold - Defs.HEART_GOLD_CAPACITY)
		for i in g.room.size():
			if g.room[i] != Defs.Room.TREASURY or g.owner[i] != f.id + 1:
				continue
			fill[i] = clampf(float(stored) / Defs.TREASURY_TILE_CAPACITY, 0.0, 1.0)
			stored = maxi(0, stored - Defs.TREASURY_TILE_CAPACITY)
	for r: Dictionary in _rooms.values():
		if r["room"] != Defs.Room.TREASURY:
			continue
		for it: Dictionary in r["items"]:
			if it.get("heap", false):
				_update_heap(r, it, fill.get(it["tiles"][0], 0.0))
			elif it.has("fill_tiles"):
				var sum := 0.0
				for i: int in it["fill_tiles"]:
					sum += fill.get(i, 0.0)
				var avg: float = sum / it["fill_tiles"].size()
				var pile := (it["node"] as Node3D).find_child("fill_*", true, false) as Node3D
				if pile:
					pile.visible = avg > 0.02
					pile.scale = Vector3.ONE * lerpf(0.4, 1.0, avg)


func _update_heap(r: Dictionary, it: Dictionary, fill: float) -> void:
	var p := client.state.grid.pos(it["tiles"][0])
	var want := "coins_small"
	if fill > 0.6:
		want = "chest" if posmod(p.x * 7 + p.y * 3, 9) == 0 else "coins_large"
	if it["model"] != want:
		(it["node"] as Node3D).queue_free()
		var node := Models.instance(want)
		node.position = it["pos"]
		node.rotation.y = it["rot"]
		(r["root"] as Node3D).add_child(node)
		it["node"] = node
		it["model"] = want
		life.add(node, want, it["tiles"])
	var node: Node3D = it["node"]
	node.visible = fill > 0.02
	node.scale = Vector3.ONE * lerpf(0.75, 1.0, fill) * float(it.get("max_scale", 1.0))


## Vending machines go dark once their Break Room is sold out.
func _update_vending() -> void:
	var g := client.state.grid
	for r: Dictionary in _rooms.values():
		if r["room"] != Defs.Room.BREAK_ROOM:
			continue
		var stock := 0
		for i: int in r["tiles"]:
			stock += g.room_val[i]
		var lit := stock > 0
		for it: Dictionary in r["items"]:
			if it["model"] == "vending" and it.get("lit", true) != lit:
				it["lit"] = lit
				Models.set_glow(it["node"], "snack_window", 1.6 if lit else 0.0)
