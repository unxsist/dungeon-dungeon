class_name GameSettings
extends RefCounted
## Player settings, saved to user://settings.cfg. Static so any UI can read them.
## Settings > Gameplay / Video / Audio / Controls / Accessibility edit them (SettingsPanel);
## apply() and apply_view() put them into effect live. Audio buses other than the master live
## in AudioDirector (user://audio.cfg), keys in Keybinds (user://keybinds.cfg).

## Test scripts (godot -s ...) keep their own file, so they never overwrite the player's choices.
static var PATH := "user://test_settings.cfg" if GameSettings.under_test() else "user://settings.cfg"


static func under_test() -> bool:
	var args := OS.get_cmdline_args()
	return "-s" in args or "--script" in args

static var master_volume := 0.8
## Kept for older code: true when window_mode is "fullscreen".
static var fullscreen := false
static var ui_scale := 1.0
static var edge_pan := true
## The last New Game / Host LAN settings (MatchConfig keys), offered again next time.
static var last_match: Dictionary = {}

# --- Gameplay ---
## Camera pan and rotate speed (multipliers of CameraRig's defaults).
static var pan_speed := 1.0
static var rotate_speed := 1.0
static var invert_zoom := false
## Seconds the pointer rests on a button before its tooltip shows.
static var tooltip_delay := 0.15
## The "What now?" advisor panel in matches (the tutorial always has its checklist).
static var advisor := true
## Minutes of play between autosaves (0: off).
static var autosave_minutes := 5
## Single player: the coffee break opens when the window loses focus.
static var pause_on_focus_loss := true

# --- Video ---
## "windowed", "borderless" (fullscreen window) or "fullscreen" (exclusive).
static var window_mode := "windowed"
## Window size when windowed ((0, 0): leave it to the window manager / project default).
static var resolution := Vector2i.ZERO
static var vsync := true
## Frames per second cap (0: none).
static var fps_cap := 0
## "low", "medium", "high" or "custom" (then the details below are the player's own).
static var quality := "high"
static var shadows := true
## Particle density, 0.25 .. 1.
static var particles := 1.0
static var outlines := true
## 3D MSAA samples: 0, 2 or 4.
static var msaa := 2
## 3D render resolution scale, 0.5 .. 1.
static var render_scale := 1.0

# --- Accessibility ---
## Colourblind-safe keeper colours (from the next match on; the host's choice in LAN games).
static var colorblind := false
## Text size, 1 .. 1.4.
static var text_scale := 1.0
static var reduce_shake := false
static var reduce_flashes := false

const WINDOW_MODES := [["windowed", "Windowed"], ["borderless", "Borderless"], ["fullscreen", "Fullscreen"]]
const RESOLUTIONS := [Vector2i.ZERO, Vector2i(1280, 720), Vector2i(1600, 900), Vector2i(1920, 1080), Vector2i(2560, 1440), Vector2i(3840, 2160)]
const FPS_CAPS := [0, 30, 60, 120, 144]
const AUTOSAVE_CHOICES := [0, 2, 5, 10, 15]
## Quality presets: [shadows, particles, outlines, msaa, render_scale]
const PRESETS := {
	"low": [false, 0.35, true, 0, 0.75],
	"medium": [true, 0.7, true, 0, 1.0],
	"high": [true, 1.0, true, 2, 1.0],
}
const PRESET_TITLES := [["low", "Low"], ["medium", "Medium"], ["high", "High"], ["custom", "Custom"]]
## Okabe-Ito based keeper colours that stay apart with red-green colour blindness.
const COLORBLIND_FACTIONS := [Color("e8762c"), Color("2f7fd6"), Color("f0d23c"), Color("cc79a7")]

## Lights besides the sun whose shadows follow the Shadows setting.
const SHADOW_GROUP := &"setting_shadows"

## Bumped on every save, so running systems (main.gd) can pick changes up.
static var revision := 0
static var _tree_hooked := false
static var _flash_scale := 0.35


static func load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(PATH) != OK:
		return
	master_volume = float(cfg.get_value("audio", "master_volume", master_volume))
	fullscreen = bool(cfg.get_value("video", "fullscreen", fullscreen))
	window_mode = String(cfg.get_value("video", "window_mode", "fullscreen" if fullscreen else window_mode))
	if not window_mode in ["windowed", "borderless", "fullscreen"]:
		window_mode = "windowed"
	fullscreen = window_mode == "fullscreen"
	ui_scale = clampf(float(cfg.get_value("video", "ui_scale", ui_scale)), 0.75, 1.25)
	var r: Variant = cfg.get_value("video", "resolution", resolution)
	resolution = r if r is Vector2i else resolution
	vsync = bool(cfg.get_value("video", "vsync", vsync))
	fps_cap = int(cfg.get_value("video", "fps_cap", fps_cap))
	quality = String(cfg.get_value("video", "quality", quality))
	shadows = bool(cfg.get_value("video", "shadows", shadows))
	particles = clampf(float(cfg.get_value("video", "particles", particles)), 0.25, 1.0)
	outlines = bool(cfg.get_value("video", "outlines", outlines))
	msaa = int(cfg.get_value("video", "msaa", msaa))
	render_scale = clampf(float(cfg.get_value("video", "render_scale", render_scale)), 0.5, 1.0)
	edge_pan = bool(cfg.get_value("controls", "edge_pan", edge_pan))
	pan_speed = clampf(float(cfg.get_value("gameplay", "pan_speed", pan_speed)), 0.25, 3.0)
	rotate_speed = clampf(float(cfg.get_value("gameplay", "rotate_speed", rotate_speed)), 0.25, 3.0)
	invert_zoom = bool(cfg.get_value("gameplay", "invert_zoom", invert_zoom))
	tooltip_delay = clampf(float(cfg.get_value("gameplay", "tooltip_delay", tooltip_delay)), 0.0, 2.0)
	advisor = bool(cfg.get_value("gameplay", "advisor", advisor))
	autosave_minutes = int(cfg.get_value("gameplay", "autosave_minutes", autosave_minutes))
	pause_on_focus_loss = bool(cfg.get_value("gameplay", "pause_on_focus_loss", pause_on_focus_loss))
	colorblind = bool(cfg.get_value("access", "colorblind", colorblind))
	text_scale = clampf(float(cfg.get_value("access", "text_scale", text_scale)), 1.0, 1.4)
	reduce_shake = bool(cfg.get_value("access", "reduce_shake", reduce_shake))
	reduce_flashes = bool(cfg.get_value("access", "reduce_flashes", reduce_flashes))
	var m: Variant = cfg.get_value("game", "last_match", {})
	last_match = m if m is Dictionary else {}


static func save_settings() -> void:
	revision += 1
	var cfg := ConfigFile.new()
	fullscreen = window_mode == "fullscreen"
	cfg.set_value("audio", "master_volume", master_volume)
	cfg.set_value("video", "fullscreen", fullscreen)
	cfg.set_value("video", "window_mode", window_mode)
	cfg.set_value("video", "ui_scale", ui_scale)
	cfg.set_value("video", "resolution", resolution)
	cfg.set_value("video", "vsync", vsync)
	cfg.set_value("video", "fps_cap", fps_cap)
	cfg.set_value("video", "quality", quality)
	cfg.set_value("video", "shadows", shadows)
	cfg.set_value("video", "particles", particles)
	cfg.set_value("video", "outlines", outlines)
	cfg.set_value("video", "msaa", msaa)
	cfg.set_value("video", "render_scale", render_scale)
	cfg.set_value("controls", "edge_pan", edge_pan)
	cfg.set_value("gameplay", "pan_speed", pan_speed)
	cfg.set_value("gameplay", "rotate_speed", rotate_speed)
	cfg.set_value("gameplay", "invert_zoom", invert_zoom)
	cfg.set_value("gameplay", "tooltip_delay", tooltip_delay)
	cfg.set_value("gameplay", "advisor", advisor)
	cfg.set_value("gameplay", "autosave_minutes", autosave_minutes)
	cfg.set_value("gameplay", "pause_on_focus_loss", pause_on_focus_loss)
	cfg.set_value("access", "colorblind", colorblind)
	cfg.set_value("access", "text_scale", text_scale)
	cfg.set_value("access", "reduce_shake", reduce_shake)
	cfg.set_value("access", "reduce_flashes", reduce_flashes)
	cfg.set_value("game", "last_match", last_match)
	cfg.save(PATH)


## Pick a quality preset (its details follow), or "custom".
static func set_quality(q: String) -> void:
	quality = q
	if PRESETS.has(q):
		var p: Array = PRESETS[q]
		shadows = p[0]
		particles = p[1]
		outlines = p[2]
		msaa = p[3]
		render_scale = p[4]


## Apply audio, frame pacing and (unless rendering offscreen) the window.
static func apply(window := true) -> void:
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(master_volume, 0.0001)))
	AudioServer.set_bus_mute(0, master_volume <= 0.001)
	Engine.max_fps = fps_cap
	UiTooltip.delay = tooltip_delay
	if not window or DisplayServer.get_name() == "headless":
		return
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if vsync else DisplayServer.VSYNC_DISABLED)
	var want := DisplayServer.WINDOW_MODE_WINDOWED
	match window_mode:
		"fullscreen":
			want = DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN
		"borderless":
			want = DisplayServer.WINDOW_MODE_FULLSCREEN
	if DisplayServer.window_get_mode() != want:
		DisplayServer.window_set_mode(want)
	if want == DisplayServer.WINDOW_MODE_WINDOWED and resolution.x > 0:
		var screen := DisplayServer.screen_get_usable_rect(DisplayServer.window_get_current_screen())
		var sz := Vector2i(mini(resolution.x, screen.size.x), mini(resolution.y, screen.size.y))
		if DisplayServer.window_get_size() != sz:
			DisplayServer.window_set_size(sz)
			DisplayServer.window_set_position(screen.position + (screen.size - sz) / 2)


## Apply the 3D detail settings to a viewport and the world in it: MSAA, render scale, the
## sun's shadows and the props' ink outlines. Particles and flashes are scaled as they appear
## (watch_tree). A screenshot viewport keeps its own settings.
static func apply_view(vp: Viewport, world: Node) -> void:
	if vp and not vp is SubViewport:
		vp.msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X][clampi(msaa / 2, 0, 2)] as Viewport.MSAA
		vp.scaling_3d_scale = render_scale
	if world:
		var sun := world.find_child("Sun", true, false)
		if sun is DirectionalLight3D:
			(sun as DirectionalLight3D).shadow_enabled = shadows
		if world.is_inside_tree():
			for l in world.get_tree().get_nodes_in_group(SHADOW_GROUP):
				(l as Light3D).shadow_enabled = shadows
	if Models._outline:
		Models._outline.set_shader_parameter("width", 0.035 if outlines else 0.0)
	var tree := world.get_tree() if world and world.is_inside_tree() else null
	_apply_text_scale(tree)
	_apply_particles(tree)


## Particle density, reduced flashes and the text size for nodes added from now on.
static func watch_tree(tree: SceneTree) -> void:
	if _tree_hooked or not tree:
		return
	_tree_hooked = true
	tree.node_added.connect(_on_node_added)


static func _on_node_added(n: Node) -> void:
	if n is CPUParticles3D or n is GPUParticles3D:
		_scale_particles.call_deferred(n)
	elif n is OmniLight3D and reduce_flashes and n.get_parent() is FxLayer:
		(n as OmniLight3D).light_energy *= _flash_scale
	elif text_scale > 1.001 and (n is Label or n is Button or n is RichTextLabel or n is LineEdit):
		_scale_text.call_deferred(n)


static func _scale_particles(n: Node) -> void:
	if not is_instance_valid(n):
		return
	var base: int = n.get_meta("base_amount", n.get("amount"))
	n.set_meta("base_amount", base)
	var want := maxi(1, roundi(base * particles))
	if int(n.get("amount")) != want:
		n.set("amount", want)


## A label's text changed: fit it again (for "fit_width" labels under a larger text size).
static func refit_text(c: Control) -> void:
	if text_scale > 1.001 or c.has_meta("base_font_size"):
		_scale_text(c)


static func _scale_text(n: Node) -> void:
	if not is_instance_valid(n) or not n is Control:
		return
	var c := n as Control
	var prop := "normal_font_size" if c is RichTextLabel else "font_size"
	if not c.has_meta("base_font_size"):
		c.set_meta("base_font_size", c.get_theme_font_size(prop))
	var want := roundi(int(c.get_meta("base_font_size")) * text_scale)
	# Labels on fixed-size cards (meta "fit_width") grow only as far as their text still fits.
	if c.has_meta("fit_width") and c is Label:
		var l := c as Label
		var font := l.get_theme_font("font")
		var base := int(c.get_meta("base_font_size"))
		while want > base and font and font.get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, want).x > float(c.get_meta("fit_width")):
			want -= 1
	c.add_theme_font_size_override(prop, want)


## Particle density for the emitters already running (the setting changed mid-match).
static func _apply_particles(tree: SceneTree) -> void:
	if not tree:
		return
	for n in tree.root.find_children("*", "CPUParticles3D", true, false):
		_scale_particles(n)
	for n in tree.root.find_children("*", "GPUParticles3D", true, false):
		_scale_particles(n)


## Re-scale every text node already in the tree (the setting changed).
static func _apply_text_scale(tree: SceneTree) -> void:
	if not tree:
		return
	for n in tree.root.find_children("*", "Control", true, false):
		if n is Label or n is Button or n is RichTextLabel or n is LineEdit:
			if n.has_meta("base_font_size") or text_scale > 1.001:
				_scale_text(n)


## A keeper's colour as this player sees it: the colourblind-safe set when that is on (read live,
## so it holds on LAN clients too), else the match's own; heroes and unknown sides: Defs.side_color.
## Every view and HUD element that paints a keeper's colour goes through here.
static func keeper_color(f: int, state: GameState = null) -> Color:
	if colorblind and f >= 0 and f < COLORBLIND_FACTIONS.size():
		return COLORBLIND_FACTIONS[f]
	if state and f >= 0 and f < state.factions.size():
		return state.factions[f].color
	return Defs.side_color(f)


## Keeper colours for a new match: the colourblind-safe set when that is on.
static func faction_colors(state: GameState) -> void:
	if not colorblind:
		return
	for f in state.factions:
		if f.id < COLORBLIND_FACTIONS.size():
			f.color = COLORBLIND_FACTIONS[f.id]
