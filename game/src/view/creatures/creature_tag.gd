class_name CreatureTag
extends Node3D
## The paper tag floating over a creature (DK-style): a rosette badge in the keeper's colour
## with the level on it, an HP bar beside it, a crossed-swords bubble while fighting, "K.O."
## while knocked out and a NEW HIRE contract while being headhunted.
##
## CreatureLayer owns one per creature (made on first need, reused after despawns) and turns
## it towards the camera; setters only touch nodes when a value changes.

const BADGE_TEX := "res://assets/fx/overlay/badge.png"
const BAR_TEX := "res://assets/fx/overlay/bar.png"
const FIGHT_TEX := "res://assets/fx/overlay/fight.png"
const CONTRACT_TEX := "res://assets/fx/overlay/contract.png"
## World sizes of the pieces (at the reference zoom).
const BADGE_H := 0.8
const BAR_W := 1.5
## bar.png is a thin strip: stretch it vertically so the fill reads at a glance.
const BAR_STRETCH := 1.9
const FIGHT_H := 0.95
const CONTRACT_H := 1.35
## The dark trough inside bar.png, as fractions of the texture (left, right, top, bottom).
const TROUGH := Rect2(0.09, 0.217, 0.818, 0.383)

static var _white: ImageTexture

var badge: Sprite3D
var level: Label3D
var frame: Sprite3D
var fill: Sprite3D
var fight: Sprite3D
var ko: Label3D
var contract: Node3D

var _level := -1
## Opacity (crowds fade the higher tags of a pile; set every frame after the other setters).
var _fade := 1.0
var _frac := -1.0
var _bar_on := true
var _badge_on := true
var _bar_h := 0.0


func _init() -> void:
	if not _white:
		var img := Image.create(4, 4, false, Image.FORMAT_RGBA8)
		img.fill(Color.WHITE)
		_white = ImageTexture.create_from_image(img)
	var tex: Texture2D = PaperPuppet.texture(BADGE_TEX)
	badge = _sprite(tex, BADGE_H / tex.get_height(), 3)
	level = Label3D.new()
	level.font = UiTheme.font("title")
	level.font_size = 64
	level.outline_size = 18
	level.pixel_size = BADGE_H * 0.62 / 64.0
	level.modulate = Color(1, 1, 1)
	level.outline_modulate = Color(0.16, 0.06, 0.06)
	level.no_depth_test = true
	level.render_priority = 4
	level.position = Vector3(0, BADGE_H * 0.08, 0.01)
	badge.add_child(level)
	var bar_tex: Texture2D = PaperPuppet.texture(BAR_TEX)
	var px := BAR_W / bar_tex.get_width()
	_bar_h = bar_tex.get_height() * px
	frame = _sprite(bar_tex, px, 1)
	frame.scale.y = BAR_STRETCH
	fill = _sprite(_white, 1.0, 2, frame)
	fill.scale = Vector3(0.001, 0.001, 1.0)
	fill.position = Vector3(0, (0.5 - TROUGH.position.y - TROUGH.size.y * 0.5) * _bar_h, 0.005)
	var ftex: Texture2D = PaperPuppet.texture(FIGHT_TEX)
	fight = _sprite(ftex, FIGHT_H / ftex.get_height(), 5)
	fight.visible = false
	ko = Label3D.new()
	ko.text = "K.O."
	ko.font = UiTheme.font("title")
	ko.font_size = 64
	ko.outline_size = 16
	ko.pixel_size = 0.0062
	ko.modulate = Color(1.0, 0.85, 0.25)
	ko.outline_modulate = Color(0.35, 0.0, 0.05)
	ko.no_depth_test = true
	ko.render_priority = 5
	ko.visible = false
	add_child(ko)
	set_bar(false, 1.0, Color.GREEN)
	set_badge(false, 1, Color.WHITE)


func _sprite(tex: Texture2D, px: float, priority: int, parent: Node3D = self) -> Sprite3D:
	var s := Sprite3D.new()
	s.texture = tex
	s.pixel_size = px
	s.shaded = false
	s.double_sided = true
	s.no_depth_test = true
	s.render_priority = priority
	s.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(s)
	return s


func set_badge(on: bool, lv: int, color: Color) -> void:
	if on != _badge_on:
		_badge_on = on
		badge.visible = on
		_layout()
	if not on:
		return
	badge.modulate = color
	if lv != _level:
		_level = lv
		level.text = str(lv)


## HP bar: frac of max HP, fill colour.
func set_bar(on: bool, frac: float, color: Color) -> void:
	if on != _bar_on:
		_bar_on = on
		frame.visible = on
		_layout()
	if not on:
		return
	fill.modulate = color
	if not is_equal_approx(frac, _frac):
		_frac = frac
		var w := TROUGH.size.x * BAR_W
		var h := TROUGH.size.y * _bar_h
		# The white texture is 4 px: scale it to the filled part of the trough, left-aligned.
		fill.scale = Vector3(w * maxf(frac, 0.001) / 4.0, h / 4.0, 1.0)
		fill.visible = frac > 0.0
		fill.position.x = (TROUGH.position.x - 0.5) * BAR_W + w * frac * 0.5


## What the tag covers, in its own (unscaled) units: x left to right, y bottom to top. The fight
## bubble, K.O. and the contract sit on top. CreatureLayer stacks overlapping tags with it.
func extent() -> Rect2:
	var left := -BADGE_H * 0.5
	var right := BADGE_H * 0.5
	if _bar_on:
		left = (-BAR_W * 0.5 - BADGE_H * 0.18 - BADGE_H * 0.45) if _badge_on else -BAR_W * 0.5
		right = BAR_W * 0.5 + (BADGE_H * 0.12 if _badge_on else 0.0)
	var top := BADGE_H * 0.5
	if fight.visible:
		top += FIGHT_H * 1.12  # it bobs and pulses
		left = minf(left, fight.position.x - FIGHT_H * 0.6)
		right = maxf(right, fight.position.x + FIGHT_H * 0.6)
	if ko.visible:
		top += 0.45
	if contract and contract.visible:
		top += CONTRACT_H * 1.4
	return Rect2(left, -BADGE_H * 0.5, right - left, top + BADGE_H * 0.5)


## Opacity of the whole tag (1 = solid). The other setters write full-alpha colours each frame,
## so a faded tag gets its alpha again every frame.
func set_fade(a: float) -> void:
	if a >= 1.0 and _fade >= 1.0:
		return
	_fade = a
	for n: Node3D in [badge, level, frame, fill, fight]:
		_alpha(n, a)
	if ko.visible:
		ko.modulate.a = minf(ko.modulate.a, a)
	if contract:
		for n in contract.get_children():
			_alpha(n as Node3D, a)


static func _alpha(n: Node3D, a: float) -> void:
	if n is SpriteBase3D:
		(n as SpriteBase3D).modulate.a = a
	elif n is Label3D:
		(n as Label3D).modulate.a = a
		(n as Label3D).outline_modulate.a = a


## Badge on the left end of the bar, or centred on its own.
func _layout() -> void:
	badge.position = Vector3(-BAR_W * 0.5 - BADGE_H * 0.18 if _bar_on else 0.0, 0, 0.01)
	frame.position = Vector3(BADGE_H * 0.12 if _badge_on else 0.0, 0, 0)


func set_fighting(on: bool, t: float) -> void:
	fight.visible = on
	if on:
		var x := badge.position.x if _badge_on else 0.0
		fight.position = Vector3(x, BADGE_H * 0.5 + FIGHT_H * 0.5 + absf(sin(t * 7.0)) * 0.08, 0.02)
		var s := 1.0 + 0.08 * sin(t * 14.0)
		fight.scale = Vector3(s, s, 1.0)


func set_ko(on: bool, t: float) -> void:
	ko.visible = on
	if on:
		ko.position = Vector3(0, BADGE_H * 0.5 + 0.25, 0.02)
		ko.modulate.a = 0.65 + 0.35 * sin(t * 6.0)


## The NEW HIRE contract over a headhunted creature (rocking gently).
func set_contract(on: bool, t: float) -> void:
	if on and not contract:
		contract = Node3D.new()
		add_child(contract)
		var tex: Texture2D = PaperPuppet.texture(CONTRACT_TEX)
		_sprite(tex, CONTRACT_H / tex.get_height(), 6, contract)
		var l := Label3D.new()
		l.text = "onboarding..."
		l.font = UiTheme.font(600)
		l.font_size = 48
		l.outline_size = 12
		l.pixel_size = 0.0045
		l.modulate = Color(1.0, 0.95, 0.85)
		l.outline_modulate = Color(0.3, 0.05, 0.05)
		l.no_depth_test = true
		l.render_priority = 7
		l.position = Vector3(0, -CONTRACT_H * 0.55, 0.01)
		contract.add_child(l)
	if contract:
		contract.visible = on
		if on:
			contract.position = Vector3(0, BADGE_H * 0.5 + CONTRACT_H + sin(t * 2.0) * 0.06, 0.03)
			contract.rotation.z = sin(t * 1.6) * 0.08
