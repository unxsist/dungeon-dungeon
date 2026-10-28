class_name PaperPuppet
extends Node3D
## A Paper Mario-style cut-out puppet: flat paper parts on pivots, animated in code.
##
## The rig is data (see rig_for()): every part has a texture, the pivot pixel inside
## that texture, where the pivot sits in puppet space and a draw layer. Coordinates
## are SVG viewBox units, y up, origin between the feet. Textures are rasterized
## at 2x, so sprite pixel_size is half the world size per unit.
##
## style picks the animation set: "biped" (imp and future humanoids) or "quad".

const UNIT := 0.0078        ## world units per viewBox unit
const RASTER_SCALE := 2.0
const LAYER_GAP := 0.012
## Paper silhouettes (one continuous white border around the whole puppet) sit behind all parts.
const SIL_LAYER := -1.5
const PAPER_WHITE := Color(1.0, 0.98, 0.94)
## Seen from behind, these parts move to these layers. The art is a three-quarter view facing
## right, so the near limbs (arm_front, leg_front) hang on the screen-left; from behind, the
## screen-right limbs (arm_back, leg_back) are the near ones: the tool arm goes behind the torso,
## the other arm and leg come forward, tail and wings come to the front.
const BACK_LAYERS := {"arm_front": 2.6, "tool": 2.55, "arm_back": 3.3, "leg_back": 2.2, "tail": 4.6,
	"wings": 3.6, "wing_far": 3.55, "sack": 3.4}
## Limbs whose shading (far = darker) swaps with the back view.
const BACK_SWAP := ["arm_front", "arm_back", "leg_front", "leg_back"]
const FAR_MODULATE := Color(0.86, 0.8, 0.8)
## Lean the paper back towards the camera by this fraction of the camera pitch.
const CAMERA_LEAN := 0.3
## Overlay art (art_pipeline.py overlays).
const STAR_TEX := "res://assets/fx/overlay/star.png"
const BIRD_TEX := "res://assets/fx/overlay/bird.png"
const TIE_TEX := "res://assets/fx/overlay/tie.png"
## Carried over an imp's shoulder (the SIM's Defs.CState.CARRIED; -1 until it exists).
static var CARRIED: int = Defs.CState.get("CARRIED", -1)

const STAFF_SHADOWS := {Defs.Creature.MINOTAUR: 1.6, Defs.Creature.ARCHANGEL: 2.0, Defs.Creature.GREMLIN: 0.8,
	Defs.Creature.VAMPIRE: 1.1, Defs.Creature.SERAPH: 1.2}
## Rigs are built once by rig_for(); see _biped() for the shared humanoid layout.
static var _rigs: Dictionary = {}


static func rig_for(kind: int) -> Dictionary:
	if _rigs.is_empty():
		_build_rigs()
	return _rigs[kind]


## Generated art (art/tools/art_pipeline.py) ships a rig.json next to its PNG parts;
## it replaces the hand-made SVG rig for that creature.
static func _load_json_rig(dir: String) -> Dictionary:
	var path := dir + "rig.json"
	if not FileAccess.file_exists(path):
		return {}
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	var parts := []
	for p: Dictionary in d["parts"]:
		parts.append([p["name"], p["tex"], Vector2(p["pivot"][0], p["pivot"][1]), Vector2(p["pos"][0], p["pos"][1]),
			float(p["layer"]), p["parent"], p["back"]])
	var biped: bool = d["style"] == "biped"
	return {
		"dir": dir,
		"ext": ".png",
		"style": d["style"],
		"scale": 1.0,
		"shadow": Vector2(1.3, 0.8) if biped else Vector2(2.6, 1.0),
		"height": float(d["height"]),
		"bob": ["head", "arm_front", "arm_back", "sack", "tail", "wings", "wing_far"] if biped else ["head", "tail"],
		"parts": parts,
	}


static func _build_rigs() -> void:
	_rigs[Defs.Creature.IMP] = _biped("res://assets/puppets/imp/", 1.0, "pickaxe", Vector2(75, 118), true, [
		["sack", "sack", Vector2(55, 60), Vector2(-46, 128), 2.5, "", false],
	])
	_rigs[Defs.Creature.SUCCUBUS] = _biped("res://assets/puppets/succubus/", 1.3, "tool", Vector2(50, 104), true, [
		["wings", "wings", Vector2(156, 70), Vector2(-8, 140), 0.2, "", true],
	])
	_rigs[Defs.Creature.TROLL] = _biped("res://assets/puppets/troll/", 1.75, "tool", Vector2(50, 128), false, [
		["sign", "sign", Vector2(65, 160), Vector2(0, -84), 4.3, "arm_front", false],
	])
	_rigs[Defs.Creature.GOBLIN] = _biped("res://assets/puppets/goblin/", 0.95, "tool", Vector2(50, 90), false, [])
	_rigs[Defs.Creature.HELLHOUND] = {
		"dir": "res://assets/puppets/hellhound/",
		"style": "quad",
		"scale": 1.0,
		"shadow": Vector2(2.6, 1.0),
		"height": 300.0,
		"bob": ["head", "tail"],
		"parts": [
			["leg_ff", "leg", Vector2(35, 12), Vector2(78, 106), 0, "", true],
			["leg_hf", "leg", Vector2(35, 12), Vector2(-62, 106), 0.5, "", true],
			["tail", "tail", Vector2(130, 110), Vector2(-112, 150), 1, "", false],
			["body", "body", Vector2(166, 106), Vector2(0, 128), 2, "", false],
			["leg_fn", "leg", Vector2(35, 12), Vector2(62, 104), 3, "", false],
			["leg_hn", "leg", Vector2(35, 12), Vector2(-80, 104), 3.5, "", false],
			["head", "head", Vector2(62, 150), Vector2(98, 165), 4, "", false],
		],
	}
	var dirs := {
		Defs.Creature.IMP: "imp", Defs.Creature.HELLHOUND: "hellhound", Defs.Creature.SUCCUBUS: "succubus",
		Defs.Creature.TROLL: "troll", Defs.Creature.GOBLIN: "goblin",
		Defs.Creature.ANGEL: "angel", Defs.Creature.PALADIN: "paladin", Defs.Creature.CHERUB: "cherub",
		# STAFF part
		Defs.Creature.VAMPIRE: "vampire", Defs.Creature.MINOTAUR: "minotaur", Defs.Creature.GREMLIN: "gremlin",
		Defs.Creature.SKELETON: "skeleton", Defs.Creature.SERAPH: "seraph", Defs.Creature.ARCHANGEL: "archangel",
	}
	for kind: int in dirs:
		var generated := _load_json_rig("res://assets/puppets/%s/" % dirs[kind])
		if not generated.is_empty():
			# Creature scale is baked into generated rigs; keep relative size via "height".
			generated["shadow"] = generated["shadow"] * float(_rigs[kind]["scale"] if _rigs.has(kind) else 1.0)
			_rigs[kind] = generated
		elif not _rigs.has(kind):
			# No art yet: borrow a stand-in so the creature still shows up.
			_rigs[kind] = _rigs[Defs.Creature.ANGEL if Defs.is_hero(kind) else Defs.Creature.GOBLIN]
	# STAFF: shadow sizes of the new creatures.
	for kind: int in STAFF_SHADOWS:
		_rigs[kind] = _rigs[kind].duplicate()
		_rigs[kind]["shadow"] = _rigs[kind]["shadow"] * float(STAFF_SHADOWS[kind])


## Humanoid layout shared by all bipeds (same canvas sizes and pivots as the imp's parts):
## head 220x210, body 140x150, arm 60x115, leg 70x90, plus a tool held in the front hand.
static func _biped(dir: String, scale: float, tool_tex: String, tool_pivot: Vector2, tail: bool, extras: Array) -> Dictionary:
	var parts := []
	if tail:
		parts.append(["tail", "tail", Vector2(14, 82), Vector2(-34, 95), 0, "", true])
	parts.append_array([
		# name, texture, pivot in texture, position (relative to parent pivot), layer, parent, back
		# Three-quarter view facing right: the near (front) limbs hang on the screen-left.
		["leg_back", "leg", Vector2(33, 10), Vector2(10, 72), 1, "", true],
		["arm_back", "arm", Vector2(30, 12), Vector2(26, 148), 2, "", true],
		["body", "body", Vector2(70, 118), Vector2(0, 72), 3, "", false],
		["leg_front", "leg", Vector2(33, 10), Vector2(-10, 72), 4, "", false],
		["tool", tool_tex, tool_pivot, Vector2(0, -84), 4.2, "arm_front", false],
		["arm_front", "arm", Vector2(30, 12), Vector2(-24, 150), 4.5, "", false],
		["head", "head", Vector2(112, 172), Vector2(4, 160), 5, "", false],
	])
	parts.append_array(extras)
	return {
		"dir": dir,
		"style": "biped",
		"scale": scale,
		"shadow": Vector2(1.3, 0.8) * scale,
		"height": 330.0,
		"bob": ["head", "arm_front", "arm_back", "sack", "tail", "wings"],
		"parts": parts,
	}


## Paper puppets are unlit (like Paper Mario); this tints them slightly warm.
const PAPER_TINT := Color(1.0, 0.94, 0.9)

static var _tex_cache: Dictionary = {}
static var _mat_cache: Dictionary = {}

var kind := Defs.Creature.IMP
var anim_state := Defs.CState.IDLE
var carrying := false
var slapped := false
var highlighted := false
## Additional vertical offset (hops), world units
var hop := 0.0
## Lying on a bed: hides the ground shadow (the bed is the shadow).
var lying_on_furniture := false
## Facing of the imp carrying this creature (CARRIED): slung across its shoulders.
var carried_facing := 1.0
## POLISH, set by CreatureLayer every frame:
## seconds left of holding a big load overhead (arms up; an imp hoisting a troll),
var hoist := 0.0
## in a Conference Room meeting (listening, the odd raised hand or doze),
var meeting := false
## Casual Friday: the tie is off.
var casual := false
## Carried overhead (too big for the shoulders): stiff as a plank instead of dangling.
var hoisted := false
## POLISH: level of detail, set by CreatureLayer: 0 full, 1 far away (animates every other
## frame), 2 off screen (no animation at all until it is back).
var lod := 0
var _lod_delta := 0.0
## The sprite tint as last applied ([flash, hit flash, highlight, K.O., back view]): unchanged
## tints are not written again.
var _tint_key: Array = []

var _rig: Dictionary
## World units per viewBox unit for this creature (UNIT * rig scale)
var _unit := UNIT
## "", "angry" or "unpaid": shown as a small sign above the head
var mood_icon := ""
var _icon: Label3D
var _lean: Node3D
var _flip: Node3D
var _body_root: Node3D
var _pivots: Dictionary = {}
var _base_pos: Dictionary = {}
## Highest point of the assembled parts above the feet (world units), see top().
var _top := 0.0
var _sprites: Array[Sprite3D] = []
## part name -> {sprite, sil, front_tex, back_tex, layer}
var _parts: Dictionary = {}
var _back := false
## Seconds until the next blink, and how long the current blink still lasts.
var _blink_in := 2.0
var _blink_left := 0.0
var _shadow: MeshInstance3D
var _stars: Node3D
var _birds: Array[Sprite3D] = []
var _tie: Sprite3D
var _zzz: Label3D
var _t := 0.0
var _facing := 1.0
var _dig_phase := 0.0
var _squash := 0.0
var _flash := 0.0
## White "hit" flash (taking a blow), next to the red slap flash.
var _hit_flash := 0.0
var _lie := 0.0
## Per puppet offset for the meeting's hand-raising and dozing (so they don't all do it at once).
var _quirk := randf()


func _init(creature_kind: int = Defs.Creature.IMP) -> void:
	kind = creature_kind


func _ready() -> void:
	_rig = rig_for(kind)
	_unit = UNIT * float(_rig["scale"])
	_t = randf() * 10.0
	_shadow = _make_shadow(_rig["shadow"])
	add_child(_shadow)
	_lean = Node3D.new()
	add_child(_lean)
	_flip = Node3D.new()
	_lean.add_child(_flip)
	_body_root = Node3D.new()
	_flip.add_child(_body_root)

	# Children (e.g. the pickaxe on the arm) need their parent built first.
	var pending: Array = _rig["parts"].duplicate()
	var guard := 0
	while not pending.is_empty() and guard < 100:
		guard += 1
		var part: Array = pending.pop_front()
		var parent_name: String = part[5]
		if parent_name != "" and not _pivots.has(parent_name):
			pending.push_back(part)
			continue
		_make_part(_rig["dir"], part)
	for hidden in ["sack", "sign"]:
		if _pivots.has(hidden):
			_pivots[hidden].visible = false
	var top: float = _rig["height"] * _unit
	_stars = _make_stars(top + 0.1)
	_flip.add_child(_stars)
	_zzz = Label3D.new()
	_zzz.text = "z Z z"
	_zzz.font_size = 64
	_zzz.outline_size = 14
	_zzz.modulate = Color(0.85, 0.9, 1.0)
	_zzz.outline_modulate = Color(0.1, 0.05, 0.2)
	_zzz.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_zzz.pixel_size = 0.006
	_zzz.position = Vector3(0, top * 0.75, 0)
	_zzz.visible = false
	add_child(_zzz)
	_icon = Label3D.new()
	_icon.font_size = 72
	_icon.outline_size = 16
	_icon.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_icon.pixel_size = 0.013
	_icon.no_depth_test = true
	_icon.position = Vector3(0, top + 0.35, 0)
	_icon.visible = false
	add_child(_icon)


func _make_part(dir: String, part: Array) -> void:
	var name_: String = part[0]
	var pivot_px: Vector2 = part[2]
	var pos: Vector2 = part[3]
	var layer: float = part[4]
	var parent_name: String = part[5]
	var back: bool = part[6]
	var ext := String(_rig.get("ext", ".svg"))
	var tex := _texture(dir + part[1] + ext)
	var pivot := Node3D.new()
	pivot.name = name_
	var parent: Node3D = _pivots[parent_name] if parent_name != "" else _body_root
	var parent_layer := 0.0
	if parent_name != "":
		parent_layer = parent.get_meta("layer", 0.0)
	pivot.position = Vector3(pos.x * _unit, pos.y * _unit, (layer - parent_layer) * LAYER_GAP)
	pivot.set_meta("parent_layer", parent_layer)
	pivot.set_meta("layer", layer)
	parent.add_child(pivot)
	_base_pos[name_] = pivot.position
	var abs_y: float = pivot.position.y + (float(parent.get_meta("abs_y", 0.0)) if parent_name != "" else 0.0)
	pivot.set_meta("abs_y", abs_y)
	if parent_name == "" and name_ != "wings" and name_ != "wing_far":
		_top = maxf(_top, abs_y + pivot_px.y * _unit)

	var s := Sprite3D.new()
	s.texture = tex
	s.pixel_size = _unit / RASTER_SCALE
	s.centered = true
	var size := tex.get_size() / RASTER_SCALE
	s.offset = Vector2(size.x * 0.5 - pivot_px.x, pivot_px.y - size.y * 0.5) * RASTER_SCALE
	s.material_override = paper_material(tex)
	s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if back:
		s.modulate = FAR_MODULATE
	s.set_meta("base_modulate", s.modulate)
	pivot.add_child(s)
	_pivots[name_] = pivot
	_sprites.append(s)
	var info := {"sprite": s, "sil": null, "front_tex": tex, "back_tex": null, "front_sil": null,
		"back_sil": null, "layer": layer, "variants": {}, "shown": "", "back": back}
	# Generated rigs ship a white silhouette per part: draw it far behind every part.
	var sil_path: String = dir + part[1] + "_sil" + ext
	if ext == ".png" and ResourceLoader.exists(sil_path):
		var sil := Sprite3D.new()
		var sil_tex := _texture(sil_path)
		sil.texture = sil_tex
		sil.pixel_size = s.pixel_size
		sil.offset = s.offset
		sil.material_override = silhouette_material(sil_tex)
		sil.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		sil.position.z = (SIL_LAYER - layer) * LAYER_GAP
		pivot.add_child(sil)
		info["sil"] = sil
		info["front_sil"] = sil_tex
	var back_path: String = dir + part[1] + "_back" + ext
	if ext == ".png" and ResourceLoader.exists(back_path):
		info["back_tex"] = _texture(back_path)
		var back_sil: String = dir + part[1] + "_back_sil" + ext
		if ResourceLoader.exists(back_sil):
			info["back_sil"] = _texture(back_sil)
	# Expression variants (head_angry, head_sleep) with their silhouettes.
	if ext == ".png":
		for v in ["angry", "sleep"]:
			var vp: String = dir + part[1] + "_" + v + ext
			if ResourceLoader.exists(vp):
				var vs: String = dir + part[1] + "_" + v + "_sil" + ext
				info["variants"][v] = [_texture(vp), _texture(vs) if ResourceLoader.exists(vs) else null]
	_parts[name_] = info


## Show the puppet from behind (walking or working away from the camera): parts with back
## art swap texture, and arms/tool/tail/wings change layer.
func set_back_view(on: bool) -> void:
	if on == _back:
		return
	var has_back := false
	for info: Dictionary in _parts.values():
		if info["back_tex"]:
			has_back = true
	if on and not has_back:
		return
	_back = on
	for name_: String in _parts:
		var info: Dictionary = _parts[name_]
		var layer: float = BACK_LAYERS.get(name_, info["layer"]) if on else info["layer"]
		var pivot: Node3D = _pivots[name_]
		var z: float = (layer - float(pivot.get_meta("parent_layer", 0.0))) * LAYER_GAP
		pivot.position.z = z
		_base_pos[name_] = Vector3(_base_pos[name_].x, _base_pos[name_].y, z)
		if info["sil"]:
			(info["sil"] as Sprite3D).position.z = (SIL_LAYER - layer) * LAYER_GAP
		if name_ in BACK_SWAP:
			var far: bool = info["back"] != on
			(info["sprite"] as Sprite3D).set_meta("base_modulate", FAR_MODULATE if far else Color.WHITE)


## Pick each part's texture: back view > sleeping face > angry face > normal.
func _apply_textures() -> void:
	var mood := ""
	if anim_state == Defs.CState.SLEEP or (_blink_left > 0.0 and mood_icon != "angry"):
		mood = "sleep"
	elif mood_icon == "angry" or anim_state == Defs.CState.FIGHT or anim_state == Defs.CState.STRIKE:
		mood = "angry"
	for info: Dictionary in _parts.values():
		var want := "front"
		if _back and info["back_tex"]:
			want = "back"
		elif mood != "" and info["variants"].has(mood):
			want = mood
		if want == info["shown"]:
			continue
		info["shown"] = want
		var tex: Texture2D = info["front_tex"]
		var sil_tex: Texture2D = info["front_sil"]
		if want == "back":
			tex = info["back_tex"]
			sil_tex = info["back_sil"] if info["back_sil"] else sil_tex
		elif want != "front":
			tex = info["variants"][want][0]
			if info["variants"][want][1]:
				sil_tex = info["variants"][want][1]
		var s: Sprite3D = info["sprite"]
		s.texture = tex
		s.material_override = paper_material(tex)
		if info["sil"] and sil_tex:
			var sil: Sprite3D = info["sil"]
			sil.texture = sil_tex
			sil.material_override = silhouette_material(sil_tex)


static func silhouette_material(tex: Texture2D) -> StandardMaterial3D:
	var key := "sil:%d" % tex.get_instance_id()
	if _mat_cache.has(key):
		return _mat_cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_texture = tex
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	m.alpha_scissor_threshold = 0.5
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = PAPER_WHITE
	# The sprite's modulate tints the paper border (faction colour), see set_paper_color().
	m.vertex_color_use_as_albedo = true
	_mat_cache[key] = m
	return m


## Unlit alpha-scissor paper material, shared per texture (also used by room props).
static func paper_material(tex: Texture2D) -> StandardMaterial3D:
	if _mat_cache.has(tex):
		return _mat_cache[tex]
	var m := StandardMaterial3D.new()
	m.albedo_texture = tex
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	m.alpha_scissor_threshold = 0.5
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = PAPER_TINT
	_mat_cache[tex] = m
	return m


static func texture(path: String) -> Texture2D:
	return _texture(path)


static func _texture(path: String) -> Texture2D:
	if not _tex_cache.has(path):
		_tex_cache[path] = load(path)
	return _tex_cache[path]


static func _make_shadow(size: Vector2) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = size
	quad.orientation = PlaneMesh.FACE_Y
	mi.mesh = quad
	var grad := Gradient.new()
	grad.set_color(0, Color(0, 0, 0, 0.55))
	grad.set_color(1, Color(0, 0, 0, 0.0))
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
	mi.material_override = mat
	mi.position.y = 0.04
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


## Dizzy stars and birds circling the head (dazed, knocked out).
func _make_stars(y: float) -> Node3D:
	var n := Node3D.new()
	n.position = Vector3(0, y, 0.1)
	for i in 5:
		var bird := i >= 3
		var s := Sprite3D.new()
		s.texture = _texture(BIRD_TEX if bird else STAR_TEX)
		s.pixel_size = 0.0034 if bird else 0.0028
		s.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
		s.shaded = false
		s.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		n.add_child(s)
		if bird:
			_birds.append(s)
	n.visible = false
	return n


## Tint the paper border around the whole puppet (white = own staff, keeper colour = rivals).
func set_paper_color(c: Color) -> void:
	for info: Dictionary in _parts.values():
		if info["sil"]:
			(info["sil"] as Sprite3D).modulate = c


## A necktie in the keeper's colour on the chest (bipeds only; hidden from behind).
func set_tie(on: bool, c: Color = Color.WHITE) -> void:
	if not on or _rig["style"] != "biped" or not _pivots.has("body") or not _pivots.has("head"):
		if _tie:
			_tie.visible = false
		return
	if not _tie:
		var body: Node3D = _pivots["body"]
		var body_tex: Texture2D = _parts["body"]["front_tex"]
		var body_h := body_tex.get_height() / RASTER_SCALE
		var tex := _texture(TIE_TEX)
		_tie = Sprite3D.new()
		_tie.texture = tex
		_tie.pixel_size = body_h * 0.4 * _unit / tex.get_height()
		_tie.centered = true
		_tie.offset = Vector2(0, -tex.get_height() * 0.5)
		_tie.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
		_tie.shaded = false
		_tie.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# Hang it from the collar, a little towards the facing side (three-quarter view).
		var neck: Vector3 = _base_pos["head"] - _base_pos["body"]
		_tie.position = Vector3(neck.x + body_h * 0.06 * _unit, neck.y - body_h * 0.04 * _unit, 0.6 * LAYER_GAP)
		body.add_child(_tie)
	_tie.modulate = c
	_tie.visible = not _back


func facing() -> float:
	return _facing


## Height of the puppet's head top above its feet, world units (measured on the parts).
func top() -> float:
	return _top if _top > 0.0 else float(_rig["height"]) * _unit


## Face right (+1) or left (-1) relative to the screen. Turning is a paper flip.
func set_facing(dir: float) -> void:
	if absf(dir) > 0.01:
		_facing = signf(dir)


## Sync the pickaxe swing to an actual hit from the simulation.
func play_hit() -> void:
	_dig_phase = 0.3
	_squash = 0.5


func land() -> void:
	_squash = 1.0


func play_slap() -> void:
	_flash = 1.0
	_squash = 0.9


## Took a blow in a fight: a white flash and a jolt.
func play_hurt() -> void:
	_hit_flash = 1.0
	_squash = maxf(_squash, 0.6)


func _process(delta: float) -> void:
	# POLISH: off screen nothing animates; far away every other frame (with both frames' time).
	_lod_delta += delta
	if lod >= 2 or (lod == 1 and (Engine.get_process_frames() + get_instance_id()) % 2 == 0):
		return
	delta = minf(_lod_delta, 0.25)
	_lod_delta = 0.0
	var speed := 1.6 if slapped else 1.0
	# COMBAT: a hit-stop freezes the pose for a few frames (CombatFeel); everything else carries on.
	var anim_delta := delta
	if hitstop > 0.0:
		hitstop -= delta
		anim_delta = 0.0
	_t += anim_delta * speed
	_squash = move_toward(_squash, 0.0, delta * 4.0)
	_flash = move_toward(_flash, 0.0, delta * 2.5)
	_hit_flash = move_toward(_hit_flash, 0.0, delta * 6.0)

	# Face the camera (yaw), lean back a bit so the paper reads from above.
	var cam := get_viewport().get_camera_3d()
	if cam:
		var cam_basis := cam.global_transform.basis
		var yaw := atan2(cam_basis.z.x, cam_basis.z.z)
		var pitch := -cam.global_rotation.x
		_lean.global_rotation = Vector3(-pitch * CAMERA_LEAN, yaw, 0.0)
		_shadow.global_rotation = Vector3(0, yaw, 0)

	# Paper flip
	var sx := move_toward(_flip.scale.x, _facing, delta * 9.0)
	_flip.scale.x = sx if absf(sx) > 0.02 else 0.02 * signf(_facing)

	if _pivots.has("sack"):
		_pivots["sack"].visible = carrying
	if _pivots.has("sign"):
		_pivots["sign"].visible = anim_state == Defs.CState.STRIKE
		# Lettering must stay readable when the paper flips.
		_pivots["sign"].scale.x = signf(_flip.scale.x)
		_pivots["tool"].visible = anim_state != Defs.CState.STRIKE
	_stars.visible = anim_state == Defs.CState.DAZED or anim_state == Defs.CState.DOWN or anim_state == CARRIED
	if _tie:
		_tie.visible = not _back and not casual and anim_state != Defs.CState.STRIKE
	# Blink now and then (the sleeping face doubles as closed eyes).
	_blink_left = maxf(0.0, _blink_left - delta)
	_blink_in -= delta
	if _blink_in <= 0.0:
		_blink_in = randf_range(2.5, 6.0)
		_blink_left = 0.13
	_apply_textures()
	_icon.visible = mood_icon != "" and anim_state != Defs.CState.SLEEP
	if _icon.visible:
		_icon.text = "$?" if mood_icon == "unpaid" else "!!"
		_icon.modulate = Color(1.0, 0.85, 0.2) if mood_icon == "unpaid" else Color(1.0, 0.25, 0.2)
		_icon.outline_modulate = Color(0.2, 0.05, 0.05)
		_icon.position.y = _rig["height"] * _unit + 0.35 + absf(sin(_t * 4.0)) * 0.12
	var sleeping := anim_state == Defs.CState.SLEEP
	_zzz.visible = sleeping
	if sleeping:
		_zzz.position.y = _rig["height"] * _unit * 0.75 + sin(_t * 2.0) * 0.12
		_zzz.modulate.a = 0.6 + 0.4 * sin(_t * 3.0)
	_lie = move_toward(_lie, 1.0 if sleeping else 0.0, delta * 3.0)
	_shadow.visible = not lying_on_furniture

	for p in _pivots:
		_pivots[p].position = _base_pos[p]
	if _rig["style"] == "quad":
		_animate_quad(anim_delta * speed)
	else:
		_animate_biped(anim_delta * speed)
	_combat_pose(delta)  # COMBAT

	var sq := sin(_squash * PI) * 0.25
	_body_root.scale = Vector3(1.0 + sq, 1.0 - sq, 1.0)
	_body_root.position.y = hop
	hoist = maxf(0.0, hoist - delta)

	var tint := Color(1.6, 0.6, 0.6) if _flash > 0.0 else Color.WHITE
	var hi := 1.35 if highlighted else 1.0
	# Knocked out: washed-out grey paper.
	var ko := anim_state == Defs.CState.DOWN
	var key := [_flash, _hit_flash, highlighted, ko, _back]
	if key != _tint_key:
		_tint_key = key
		_apply_tint(tint, hi, ko)


func _apply_tint(tint: Color, hi: float, ko: bool) -> void:
	for s in _sprites:
		var base: Color = s.get_meta("base_modulate")
		var c := base.lerp(base * tint, _flash) * hi
		if ko:
			c = c.lerp(Color(0.62, 0.6, 0.66), 0.45)
		if _hit_flash > 0.0:
			# Settings > Accessibility "Reduce flashes" keeps the hit flash a soft glow.
			c = c.lerp(Color(3.0, 3.0, 3.0), _hit_flash * (0.25 if GameSettings.reduce_flashes else 0.8))
		c.a = 1.0
		s.modulate = c


func _rot(part: String, deg: float) -> void:
	if _pivots.has(part):
		_pivots[part].rotation.z = deg_to_rad(deg)


## Move the torso and everything that bobs with it up by y (viewBox units).
func _bob(y: float) -> void:
	for part in ["body"] + Array(_rig["bob"]):
		if _pivots.has(part):
			_pivots[part].position.y = _base_pos[part].y + y * _unit


func _animate_biped(delta: float) -> void:
	var t := _t
	var body_y := 0.0
	var body_rot := 0.0
	match anim_state:
		Defs.CState.WALK:
			var w := t * 14.0
			_rot("leg_front", sin(w) * 30.0)
			_rot("leg_back", -sin(w) * 30.0)
			_rot("arm_front", -sin(w) * 28.0 + 8.0)
			_rot("arm_back", sin(w) * 28.0)
			_rot("head", sin(w * 2.0) * 3.0)
			_rot("tail", sin(w) * 16.0)
			_rot("tool", 20.0)
			body_y = absf(sin(w)) * 6.0
			body_rot = -6.0
		Defs.CState.DIG, Defs.CState.REINFORCE:
			_dig_phase = fmod(_dig_phase + delta * 2.0, 1.0)  # one swing per HIT_TICKS (0.5 s)
			var a := 0.0
			if _dig_phase < 0.25:
				a = lerpf(60.0, 165.0, _ease(_dig_phase / 0.25))
			elif _dig_phase < 0.35:
				a = lerpf(165.0, 15.0, (_dig_phase - 0.25) / 0.1)
			else:
				a = lerpf(15.0, 60.0, _ease((_dig_phase - 0.35) / 0.65))
			_rot("arm_front", a)
			_rot("tool", -10.0)
			_rot("arm_back", a * 0.4)
			_rot("leg_front", -6.0)
			_rot("leg_back", 8.0)
			_rot("head", -a * 0.04)
			_rot("tail", sin(t * 6.0) * 10.0)
			body_rot = lerpf(6.0, -12.0, a / 165.0)
		Defs.CState.WORK:
			var w := sin(t * 8.0)
			_rot("arm_front", 55.0 + w * 28.0)
			_rot("arm_back", 35.0 - w * 15.0)
			_rot("tool", -20.0)
			_rot("head", -8.0 + sin(t * 2.0) * 3.0)
			_rot("leg_front", 0.0)
			_rot("leg_back", 0.0)
			_rot("tail", sin(t * 5.0) * 12.0)
			body_y = absf(w) * 3.0
			body_rot = -4.0
		Defs.CState.FIGHT:
			var f := fmod(t * 3.2, 1.0)
			var a := lerpf(150.0, -10.0, _ease(clampf(f * 3.0, 0.0, 1.0))) if f < 0.5 else lerpf(-10.0, 150.0, (f - 0.5) * 2.0)
			_rot("arm_front", a)
			_rot("arm_back", 120.0 - a * 0.5)
			_rot("leg_front", 20.0)
			_rot("leg_back", -18.0)
			_rot("head", sin(t * 14.0) * 6.0)
			_rot("tail", sin(t * 16.0) * 30.0)
			body_rot = -14.0 + sin(t * 20.0) * 3.0
			body_y = absf(sin(t * 10.0)) * 6.0
		Defs.CState.STRIKE:
			var m := t * 6.0
			_rot("arm_front", 165.0 + sin(m) * 6.0)
			_rot("arm_back", 20.0 + sin(m) * 10.0)
			_rot("leg_front", sin(m) * 22.0)
			_rot("leg_back", -sin(m) * 22.0)
			_rot("head", sin(m * 0.5) * 12.0)
			body_y = absf(sin(m)) * 6.0
		Defs.CState.CLAIM:
			_rot("arm_front", 150.0 + sin(t * 12.0) * 22.0)
			_rot("arm_back", 150.0 - sin(t * 12.0) * 22.0)
			_rot("leg_front", sin(t * 12.0) * 8.0)
			_rot("leg_back", -sin(t * 12.0) * 8.0)
			_rot("head", sin(t * 6.0) * 8.0)
			_rot("tail", sin(t * 10.0) * 25.0)
			_rot("tool", 0.0)
			body_y = absf(sin(t * 6.0)) * 10.0
			body_rot = sin(t * 6.0) * 5.0
		Defs.CState.TRAIN:
			# Shadow boxing: quick jabs, bouncing on the toes.
			var jab := fmod(t * 2.6, 1.0)
			var punch := sin(clampf(jab * 2.0, 0.0, 1.0) * PI)
			var left := fmod(t * 1.3, 1.0) < 0.5
			_rot("arm_front", 75.0 + (punch * 30.0 if left else -10.0))
			_rot("arm_back", 70.0 + (punch * 30.0 if not left else -10.0))
			_rot("tool", -70.0)
			_rot("leg_front", 12.0 + sin(t * 9.0) * 6.0)
			_rot("leg_back", -12.0 - sin(t * 9.0) * 6.0)
			_rot("head", -6.0 + punch * 4.0)
			_rot("tail", sin(t * 9.0) * 20.0)
			body_y = absf(sin(t * 9.0)) * 8.0
			body_rot = -8.0 - punch * 6.0
		Defs.CState.DOWN:
			# Knocked out flat on the back, limbs splayed, stars circling.
			_rot("leg_front", 20.0)
			_rot("leg_back", -14.0)
			_rot("arm_front", 120.0 + sin(t * 2.0) * 6.0)
			_rot("arm_back", 150.0)
			_rot("head", 14.0 + sin(t * 1.5) * 4.0)
			_rot("tail", -40.0)
			_rot("tool", 40.0)
			body_rot = 76.0 + sin(t * 1.5) * 2.0
		Defs.CState.HELD:
			_rot("leg_front", sin(t * 18.0) * 40.0)
			_rot("leg_back", -sin(t * 18.0) * 40.0)
			_rot("arm_front", 160.0 + sin(t * 9.0) * 18.0)
			_rot("arm_back", 160.0 - sin(t * 9.0) * 18.0)
			_rot("head", sin(t * 4.0) * 10.0)
			_rot("tail", sin(t * 14.0) * 30.0)
			body_rot = sin(t * 3.0) * 12.0
		Defs.CState.DAZED:
			_rot("leg_front", 4.0)
			_rot("leg_back", -4.0)
			_rot("arm_front", 15.0 + sin(t * 3.0) * 10.0)
			_rot("arm_back", -10.0)
			_rot("head", sin(t * 5.0) * 14.0)
			_rot("tail", -20.0)
			body_rot = sin(t * 5.0) * 8.0
		Defs.CState.IDLE when meeting:
			_meeting_pose(t)
		_:
			_rot("leg_front", 0.0)
			_rot("leg_back", 0.0)
			_rot("arm_front", 6.0 + sin(t * 2.0) * 4.0)
			_rot("arm_back", -4.0 - sin(t * 2.0) * 4.0)
			_rot("head", sin(t * 1.5) * 4.0)
			_rot("tail", sin(t * 4.0) * 14.0)
			_rot("tool", 10.0)
			body_y = sin(t * 3.0) * 2.0
	if anim_state == CARRIED and hoisted:
		# Held up overhead like a rolled-up carpet: arms past the head, legs out straight.
		_rot("arm_front", 172.0 + sin(t * 9.0) * 6.0)
		_rot("arm_back", 166.0 - sin(t * 9.0) * 6.0)
		_rot("leg_front", 6.0 + sin(t * 7.0) * 5.0)
		_rot("leg_back", -4.0 - sin(t * 7.0) * 5.0)
		_rot("head", -8.0 + sin(t * 4.5) * 5.0)
		_rot("tail", sin(t * 9.0) * 20.0)
		_rot("tool", 60.0)
		_carried_pose(t)
		_spin_stars(t, Vector2(top() * 0.45, 0.3))
		return
	if anim_state == CARRIED:
		# Slung across the carrier's shoulders, belly down, limbs dangling.
		_rot("arm_front", 90.0 + sin(t * 9.0) * 14.0)
		_rot("arm_back", 80.0 - sin(t * 9.0) * 14.0)
		_rot("leg_front", 90.0 + sin(t * 9.0 + 1.0) * 10.0)
		_rot("leg_back", 85.0 - sin(t * 9.0 + 1.0) * 10.0)
		_rot("head", 30.0 + sin(t * 4.5) * 6.0)
		_rot("tail", sin(t * 9.0) * 20.0)
		_rot("tool", 60.0)
		_carried_pose(t)
		_spin_stars(t, Vector2(top() * 0.45, 0.3))
		return
	if hoist > 0.0:
		# Something big held up overhead with both hands, wobbling: the arms spread up in a V
		# and come in front of the head (a chibi head would hide them otherwise).
		_rot("arm_front", -150.0 + sin(t * 9.0) * 5.0)
		_rot("arm_back", 150.0 - sin(t * 9.0) * 5.0)
		_rot("tool", -40.0)
		_rot("head", -6.0 + sin(t * 4.5) * 3.0)
		for arm in ["arm_front", "arm_back"]:
			if _pivots.has(arm) and _pivots.has("head"):
				var lift := float(_pivots["head"].get_meta("layer", 5.0)) - float(_pivots[arm].get_meta("layer", 0.0)) + 0.3
				_pivots[arm].position.z = _base_pos[arm].z + lift * LAYER_GAP
		body_y *= 0.5
	_bob(body_y)
	# Lying down (sleep) tips the whole puppet onto its back.
	_body_root.rotation.z = deg_to_rad(lerpf(body_rot, 80.0, _lie))
	_body_root.position.x = 0.0
	if anim_state == Defs.CState.DOWN:
		# Stars and birds over the head, which lies on the floor behind the puppet.
		_spin_stars(t, Vector2(0, top() * 0.8).rotated(deg_to_rad(body_rot)) + Vector2(0, 0.35))
	elif anim_state == Defs.CState.DAZED:
		_spin_stars(t, Vector2(0, top() + 0.1))


func _animate_quad(delta: float) -> void:
	var t := _t
	var body_y := 0.0
	var body_rot := 0.0
	var legs := 0.0
	match anim_state:
		Defs.CState.WALK:
			var w := t * 13.0
			# Diagonal pairs move together (trot).
			_rot("leg_fn", sin(w) * 32.0)
			_rot("leg_hf", sin(w) * 32.0)
			_rot("leg_ff", -sin(w) * 32.0)
			_rot("leg_hn", -sin(w) * 32.0)
			_rot("head", sin(w * 2.0) * 4.0)
			_rot("tail", 10.0 + sin(w * 2.0) * 18.0)
			body_y = absf(sin(w)) * 7.0
		Defs.CState.EAT:
			var chew := sin(t * 10.0)
			_rot("head", -28.0 + chew * 8.0)
			_rot("tail", sin(t * 8.0) * 25.0)
			_rot("leg_fn", -8.0)
			_rot("leg_ff", -8.0)
			body_rot = -5.0
			body_y = -4.0
		Defs.CState.FIGHT:
			var bite := sin(t * 14.0)
			_rot("head", -10.0 + bite * 18.0)
			_rot("leg_fn", -25.0 + bite * 10.0)
			_rot("leg_ff", -25.0 - bite * 10.0)
			_rot("leg_hn", 15.0)
			_rot("leg_hf", 15.0)
			_rot("tail", 30.0 + sin(t * 20.0) * 20.0)
			body_rot = -6.0 + bite * 3.0
			body_y = absf(bite) * 6.0
		Defs.CState.TRAIN:
			# Tug-of-war with a chew toy: braced front legs, head yanking side to side.
			var yank := sin(t * 7.0)
			_rot("head", -12.0 + yank * 16.0)
			_rot("leg_fn", -22.0)
			_rot("leg_ff", -18.0)
			_rot("leg_hn", 14.0 + yank * 4.0)
			_rot("leg_hf", 14.0 - yank * 4.0)
			_rot("tail", 25.0 + sin(t * 14.0) * 25.0)
			body_rot = -8.0 + yank * 3.0
			body_y = absf(yank) * 4.0
		Defs.CState.DOWN:
			# Splat: belly on the floor, legs splayed out, chin down.
			_rot("leg_fn", 82.0)
			_rot("leg_ff", 70.0)
			_rot("leg_hn", -82.0)
			_rot("leg_hf", -70.0)
			_rot("head", -26.0 + sin(t * 1.5) * 3.0)
			_rot("tail", -40.0)
			body_y = -50.0
			_spin_stars(t, Vector2(float(_rig["height"]) * 0.3 * _unit, top() * 0.55))
		Defs.CState.HELD:
			_rot("leg_fn", sin(t * 16.0) * 40.0)
			_rot("leg_ff", -sin(t * 16.0) * 40.0)
			_rot("leg_hn", -sin(t * 16.0) * 40.0)
			_rot("leg_hf", sin(t * 16.0) * 40.0)
			_rot("head", 15.0 + sin(t * 5.0) * 10.0)
			_rot("tail", -30.0 + sin(t * 12.0) * 20.0)
			body_rot = sin(t * 3.0) * 14.0
		Defs.CState.DAZED:
			_rot("head", sin(t * 5.0) * 16.0)
			_rot("tail", -25.0)
			body_rot = sin(t * 5.0) * 6.0
			_spin_stars(t, Vector2(float(_rig["height"]) * 0.3 * _unit, top() + 0.1))
		_:
			_rot("head", sin(t * 1.3) * 5.0)
			_rot("tail", 15.0 + sin(t * 5.0) * 20.0)
			_rot("leg_fn", 0.0)
			_rot("leg_ff", 0.0)
			_rot("leg_hn", 0.0)
			_rot("leg_hf", 0.0)
			body_y = sin(t * 2.6) * 2.5
	# Sleeping: legs fold, body sinks, head rests on the ground.
	if _lie > 0.0:
		legs = 75.0 * _lie
		for leg in ["leg_fn", "leg_ff"]:
			_rot(leg, legs)
		for leg in ["leg_hn", "leg_hf"]:
			_rot(leg, -legs)
		_rot("head", lerpf(0.0, -18.0, _lie) + sin(t * 1.5) * 2.0)
		_rot("tail", lerpf(15.0, -40.0, _lie))
		body_y = lerpf(body_y, -55.0 + sin(t * 1.5) * 3.0, _lie)
	if anim_state == CARRIED:
		for leg in ["leg_fn", "leg_ff", "leg_hn", "leg_hf"]:
			_rot(leg, sin(t * 9.0 + leg.length()) * 14.0)
		_rot("head", -30.0 + sin(t * 4.5) * 6.0)
		_rot("tail", -50.0)
		_carried_pose(t)
		return
	_bob(body_y)
	if _lie > 0.0:
		for leg in ["leg_fn", "leg_ff", "leg_hn", "leg_hf"]:
			if _pivots.has(leg):
				_pivots[leg].position.y = _base_pos[leg].y - 40.0 * _unit * _lie
	_body_root.rotation.z = deg_to_rad(body_rot)
	_body_root.position.x = 0.0


## Held horizontal, centred over the carrier's shoulders (the puppet's origin; CreatureLayer
## places it). Bipeds lie belly down with the head forward; quads lie across.
## In a meeting: a hand at the chin, nodding along. Now and then a hand goes up ("quick
## question...") or the head droops (it's a long one). (Seated read badly: the chair backs hid
## everyone.)
func _meeting_pose(t: float) -> void:
	var phase := fmod(t * 0.07 + _quirk, 1.0)
	var asking := phase < 0.08
	var dozing := phase > 0.55 and phase < 0.68
	_rot("leg_front", 2.0)
	_rot("leg_back", -2.0)
	_rot("tail", sin(t * 2.0) * 8.0)
	_rot("tool", -30.0)
	if asking:
		_rot("arm_back", 170.0 + sin(t * 10.0) * 8.0)
		_rot("arm_front", 30.0)
		_rot("head", -10.0)
	elif dozing:
		_rot("arm_front", 20.0)
		_rot("arm_back", 10.0)
		_rot("head", 16.0 + sin(t * 1.2) * 3.0)
	else:
		_rot("arm_front", 128.0 + sin(t * 1.4) * 4.0)  # chin in hand
		_rot("arm_back", 25.0)
		_rot("head", -4.0 + sin(t * 1.7) * 5.0)  # nodding along
	_zzz.visible = dozing
	if dozing:
		_zzz.position.y = top() * 0.8 + sin(t * 2.0) * 0.08
		_zzz.modulate.a = 0.5 + 0.3 * sin(t * 3.0)


func _carried_pose(_t: float) -> void:
	_lie = 0.0
	_bob(0.0)
	_facing = carried_facing
	var biped: bool = _rig["style"] == "biped"
	_body_root.rotation.z = deg_to_rad(-90.0 if biped else 0.0)
	_body_root.position.x = -top() * 0.5 if biped else 0.0


## Stars (and birds) circling a point given in paper space (x along the facing, y up).
func _spin_stars(t: float, at: Vector2 = Vector2.ZERO) -> void:
	_stars.position = Vector3(at.x, at.y, 0.1)
	var n := _stars.get_child_count()
	var i := 0
	for s: Sprite3D in _stars.get_children():
		var ang := t * (3.2 if i >= 3 else 4.0) + i * TAU / n
		s.position = Vector3(cos(ang) * 0.42, sin(t * 6.0 + i) * 0.06, sin(ang) * 0.42)
		if i >= 3:
			# Birds fly round the circle: face the way they move (the sprite looks right).
			s.flip_h = (-sin(ang) * signf(_flip.scale.x)) < 0.0
		i += 1


static func _ease(x: float) -> float:
	return x * x * (3.0 - 2.0 * x)


# --- COMBAT: hit-stop, knockback, wind-ups and blows in time with the simulation ----------------
# CombatFeel drives these from FX events (view only: the simulation's timing never changes).

## Seconds the pose stays frozen (a hit-stop on a heavy blow).
var hitstop := 0.0
## Knockback: lean away from a blow (1 = full), decaying; the side it came from (+1: from the right).
var _knock := 0.0
var _knock_dir := 1.0
## A heavy blow being wound up: seconds left of the wind-up, and its length.
var _windup := 0.0
var _windup_len := 0.4
## Seconds since the last blow this puppet dealt (drives the swing; large: guard stance).
var _since_blow := 9.0
## Hurled back by a drop splash or a big hit: a little hop.
var _bump := 0.0


## Took a blow from the side dir (+1 right, -1 left on screen), strength 0..1.
func knockback(dir: float, strength: float) -> void:
	_knock = maxf(_knock, clampf(strength, 0.0, 1.0))
	_knock_dir = signf(dir) if absf(dir) > 0.01 else -_facing
	_bump = maxf(_bump, strength * 0.6)


## Raise the weapon for a heavy blow landing in secs.
func wind_up(secs: float) -> void:
	_windup = maxf(0.05, secs)
	_windup_len = _windup


## Dealt a blow just now: the swing comes down.
func blow() -> void:
	_windup = 0.0
	_since_blow = 0.0


func _combat_pose(delta: float) -> void:
	_knock = move_toward(_knock, 0.0, delta * 3.2)
	_bump = move_toward(_bump, 0.0, delta * 2.5)
	_windup = maxf(0.0, _windup - delta)
	_since_blow += delta if hitstop <= 0.0 else 0.0
	if anim_state == Defs.CState.FIGHT and _lie <= 0.0:
		_fight_beats()
	if _knock > 0.0:
		# Leaning away from the blow, the paper bending back.
		var lean := _knock * _knock * 16.0 * (_knock_dir * -_facing)
		_body_root.rotation.z += deg_to_rad(lean)
		_body_root.position.x += _knock * 0.12 * _knock_dir * _facing
	if _bump > 0.0:
		_body_root.position.y += sin(_bump * PI) * 0.18


## In a fight the swing follows the actual blows: a guard stance between them, the weapon raised
## (and the body leaning back) through a wind-up, a fast swing down on the blow, then recovery.
func _fight_beats() -> void:
	var biped: bool = _rig["style"] != "quad"
	var arm := 110.0 + sin(_t * 6.0) * 6.0  # guard
	var lean := -8.0
	if _windup > 0.0:
		var k := 1.0 - _windup / _windup_len
		arm = lerpf(120.0, 172.0, _ease(clampf(k * 1.6, 0.0, 1.0))) + sin(_t * 40.0) * 2.0 * k
		lean = lerpf(-8.0, 12.0, _ease(clampf(k * 1.4, 0.0, 1.0)))
	elif _since_blow < 0.42:
		var k := _since_blow / 0.42
		if k < 0.2:
			arm = lerpf(165.0, -20.0, _ease(k / 0.2))
			lean = lerpf(10.0, -22.0, k / 0.2)
		else:
			arm = lerpf(-20.0, 110.0, _ease((k - 0.2) / 0.8))
			lean = lerpf(-22.0, -8.0, (k - 0.2) / 0.8)
	if biped:
		_rot("arm_front", arm)
		_rot("arm_back", 100.0 - (arm - 110.0) * 0.4)
		_rot("leg_front", 22.0)
		_rot("leg_back", -16.0)
		_body_root.rotation.z = deg_to_rad(lean)
	else:
		# Hounds lunge: head back on the wind-up, snapping forward on the bite.
		var head := -10.0 + (arm - 110.0) * -0.25
		_rot("head", head)
		_body_root.rotation.z = deg_to_rad(lean * 0.5)
