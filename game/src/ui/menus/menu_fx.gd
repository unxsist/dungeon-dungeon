class_name MenuFx
extends RefCounted
## Shared motion and sound for the menus: paper cards that flutter in, buttons that slide in one
## after the other, and UI sounds through the scene's AudioDirector (if there is one).

static var _director: WeakRef


## Play a SoundBank sound on the UI bus, if an AudioDirector is around.
static func sfx(from: Node, id: String) -> void:
	var d := _find_director(from)
	if d:
		d.play_2d(id)


static func _find_director(from: Node) -> AudioDirector:
	var d: Object = _director.get_ref() if _director else null
	if d and is_instance_valid(d) and (d as Node).is_inside_tree():
		return d as AudioDirector
	if not from or not from.is_inside_tree():
		return null
	var found := from.get_tree().root.find_children("*", "AudioDirector", true, false)
	if found.is_empty():
		return null
	_director = weakref(found[0])
	return found[0] as AudioDirector


## A paper card arriving: drops in from a little above with a wobble, fading up.
static func flutter_in(c: Control, delay := 0.0) -> void:
	c.pivot_offset = c.size * 0.5
	c.modulate.a = 0.0
	c.scale = Vector2(0.92, 0.92)
	c.rotation = deg_to_rad(-2.5)
	var tw := c.create_tween().set_parallel(true).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(c, "modulate:a", 1.0, 0.18).set_delay(delay)
	tw.tween_property(c, "scale", Vector2.ONE, 0.32).set_delay(delay)
	tw.tween_property(c, "rotation", 0.0, 0.4).set_delay(delay)


## Fit a window that sits in a centring container (whose own parent is no container) into the
## screen space `area`: when the window is bigger than the area (minus a margin), the container is
## scaled down to fit it (the setup forms and the binder at UI scale 1.25). A container would undo a
## scale on the window itself the next time it sorts.
static func fit(c: Control, area: Vector2, margin := 20.0) -> void:
	var box := c.get_parent() as Control
	if not box:
		return
	var need := c.get_combined_minimum_size()
	var k := 1.0
	if need.x > 0.0 and need.y > 0.0:
		k = minf(1.0, minf((area.x - margin * 2.0) / need.x, (area.y - margin * 2.0) / need.y))
	box.set_anchors_preset(Control.PRESET_TOP_LEFT)
	box.scale = Vector2(k, k)
	box.position = Vector2.ZERO
	box.size = area / k


## Buttons of a column sliding in from the left, one after the other.
static func cascade(column: Control, from_x := -60.0, step := 0.045) -> void:
	var i := 0
	for ch in column.get_children():
		if not ch is Control or not (ch as Control).visible:
			continue
		var c := ch as Control
		c.modulate.a = 0.0
		var tw := c.create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tw.tween_property(c, "modulate:a", 1.0, 0.22).set_delay(i * step)
		# Containers own the position; slide a child offset instead (the label/icon drawn inside).
		c.set_meta("slide", from_x)
		tw.tween_method(func(v: float) -> void: _slide(c, v), from_x, 0.0, 0.32).set_delay(i * step)
		i += 1


static func _slide(c: Control, v: float) -> void:
	if is_instance_valid(c):
		c.position.x = v


## The press of a paper button: a quick squash.
static func squash(c: Control) -> void:
	c.pivot_offset = c.size * 0.5
	var tw := c.create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(c, "scale", Vector2(0.96, 0.94), 0.05)
	tw.tween_property(c, "scale", Vector2.ONE, 0.18)
