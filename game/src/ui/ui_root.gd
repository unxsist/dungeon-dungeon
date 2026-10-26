class_name UiRoot
extends Control
## Base for full-screen UI (HUD, menus). Lays itself out in a 1920x1080 design space and
## scales to the viewport, times the player's UI scale setting. In the window the project's
## canvas_items stretch already maps to 1920x1080; offscreen screenshot viewports (any
## --shot-size) get the same layout, just sharper.

const DESIGN := Vector2(1920, 1080)


func _enter_tree() -> void:
	theme = UiTheme.get_theme()
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	set_process_internal(true)
	_fit()


func _fit() -> void:
	var vp := get_viewport()
	if not vp:
		return
	var vs := vp.get_visible_rect().size
	var k := minf(vs.x / DESIGN.x, vs.y / DESIGN.y) * GameSettings.ui_scale
	k = maxf(k, 0.25)
	scale = Vector2(k, k)
	position = Vector2.ZERO
	size = vs / k


func _notification(what: int) -> void:
	if what == NOTIFICATION_INTERNAL_PROCESS:
		_fit()
