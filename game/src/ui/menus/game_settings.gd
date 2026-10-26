class_name GameSettings
extends RefCounted
## Player settings, saved to user://settings.cfg. Static so any UI can read them.

const PATH := "user://settings.cfg"

static var master_volume := 0.8
static var fullscreen := false
static var ui_scale := 1.0
static var edge_pan := true
## The last New Game / Host LAN settings (MatchConfig keys), offered again next time.
static var last_match: Dictionary = {}


static func load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(PATH) != OK:
		return
	master_volume = float(cfg.get_value("audio", "master_volume", master_volume))
	fullscreen = bool(cfg.get_value("video", "fullscreen", fullscreen))
	ui_scale = clampf(float(cfg.get_value("video", "ui_scale", ui_scale)), 0.75, 1.25)
	edge_pan = bool(cfg.get_value("controls", "edge_pan", edge_pan))
	var m: Variant = cfg.get_value("game", "last_match", {})
	last_match = m if m is Dictionary else {}


static func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("audio", "master_volume", master_volume)
	cfg.set_value("video", "fullscreen", fullscreen)
	cfg.set_value("video", "ui_scale", ui_scale)
	cfg.set_value("controls", "edge_pan", edge_pan)
	cfg.set_value("game", "last_match", last_match)
	cfg.save(PATH)


## Apply audio and (unless rendering offscreen) the window mode.
static func apply(window := true) -> void:
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(master_volume, 0.0001)))
	AudioServer.set_bus_mute(0, master_volume <= 0.001)
	if window and DisplayServer.get_name() != "headless":
		var want := DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED
		if DisplayServer.window_get_mode() != want:
			DisplayServer.window_set_mode(want)
