class_name TowerPhotos
extends Node
## Dev tool: photographs every level theme of HQ, lit and up close (under a stand-in ceiling), into
## res://assets/ui/campaign/floor_<theme>.jpg. CampaignArt.vignette() falls back to these for
## missions without a painted vignette (m<n>), so a new mission's briefing shows its level.
##   godot --path . -- --campaign --campaign-photos[=furnace,lava]
## (Needs a renderer: run it windowed, not --headless. Re-import afterwards.) Each level is lit as
## warm as it is in the map (TowerView.setup_photo).

const SIZE := Vector2i(720, 720)
const OUT := "res://assets/ui/campaign/"


func _ready() -> void:
	_shoot.call_deferred()


func _shoot() -> void:
	var only := String(CampaignRuntime.cmd_args().get("campaign-photos", ""))
	var themes: Array = TowerView.THEMES + ["office"]
	if only != "" and only != "true":
		themes = Array(only.split(","))
	for theme: String in themes:
		var vp := SubViewport.new()
		vp.own_world_3d = true
		vp.size = SIZE
		vp.msaa_3d = Viewport.MSAA_4X
		vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		add_child(vp)
		var tower := TowerView.new()
		vp.add_child(tower)
		tower.setup_photo(theme)
		for i in 12:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var img := vp.get_texture().get_image()
		img.convert(Image.FORMAT_RGB8)
		var path := ProjectSettings.globalize_path(OUT + "floor_%s.jpg" % theme)
		img.save_jpg(path, 0.88)
		print("Saved ", path)
		vp.queue_free()
	get_tree().quit()
