class_name Keybinds
extends RefCounted
## Rebindable keys: InputMap actions with defaults (ACTIONS), the player's bindings saved in
## user://keybinds.cfg. Settings > Controls edits them.
##
## Older input code matches physical keycodes (HandController, Hud, CameraRig). Rather than
## rewrite it, translate() turns a key press into the press of its action's *default* key, and
## swallows a default key that was bound elsewhere; held() is the same for polled keys. So
## code that checks KEY_3 for the Lair keeps working when the player moves the Lair to L.
## Esc (cancel / coffee break) is not rebindable.
##
## A key may carry Shift (physical keycode | KEY_MASK_SHIFT, see code_of()): the office rooms
## build on Shift+2..5. Translated events keep their Shift state for the default they stand for.

## [action, title, group, default physical keys]
const ACTIONS := [
	["cam_forward", "Camera forward", "Camera", [KEY_W, KEY_UP]],
	["cam_back", "Camera back", "Camera", [KEY_S, KEY_DOWN]],
	["cam_left", "Camera left", "Camera", [KEY_A, KEY_LEFT]],
	["cam_right", "Camera right", "Camera", [KEY_D, KEY_RIGHT]],
	["cam_rotate_left", "Rotate left", "Camera", [KEY_Q]],
	["cam_rotate_right", "Rotate right", "Camera", [KEY_E]],
	["cam_home", "Back to the Boss", "Camera", [KEY_SPACE]],
	["tool_summon", "Summon Imp", "Tools", [KEY_1]],
	["build_treasury", "Build Treasury", "Tools", [KEY_2]],
	["build_lair", "Build Lair", "Tools", [KEY_3]],
	["build_break_room", "Build Break Room", "Tools", [KEY_4]],
	["build_library", "Build Library", "Tools", [KEY_5]],
	["build_workshop", "Build Workshop", "Tools", [KEY_6]],
	["tool_sell", "Sell rooms", "Tools", [KEY_7]],
	["build_training", "Build Training Room", "Tools", [KEY_8]],
	# POLISH: the four office rooms, upstairs from the classic ones.
	["build_hr_office", "Build HR Office", "Tools", [KEY_2 | KEY_MASK_SHIFT]],
	["build_recycling", "Build Shredding & Recycling", "Tools", [KEY_3 | KEY_MASK_SHIFT]],
	["build_conference", "Build Conference Room", "Tools", [KEY_4 | KEY_MASK_SHIFT]],
	["build_server", "Build Server Room", "Tools", [KEY_5 | KEY_MASK_SHIFT]],
	["next_tab", "Next command tab", "Interface", [KEY_TAB]],
	["handbook", "Employee handbook", "Interface", [KEY_F1]],
	["debug", "Debug overlay", "Interface", [KEY_F3]],
	# POLISH: tags (level, HP) show only when they matter; hold this to see every one.
	["show_tags", "Show every creature tag (hold)", "Interface", [KEY_ALT]],
	["speed_pause", "Pause / resume time", "Time", [KEY_P]],
	["speed_down", "Slower", "Time", [KEY_MINUS, KEY_KP_SUBTRACT]],
	["speed_up", "Faster", "Time", [KEY_EQUAL, KEY_KP_ADD]],
	["quick_save", "Quick save", "Files", [KEY_F5]],
	["quick_load", "Quick load", "Files", [KEY_F9]],
]
## Keys nobody can bind (they are hard-wired).
const RESERVED := [KEY_ESCAPE]

static var PATH := "user://test_keybinds.cfg" if GameSettings.under_test() else "user://keybinds.cfg"
static var _ready := false
## Bumped whenever a binding changes (hotkey badges refresh on it).
static var revision := 0
## default physical key -> action (for translate / held)
static var _legacy: Dictionary = {}


## Register the actions (once) and load the player's bindings.
static func ensure() -> void:
	if _ready:
		return
	_ready = true
	for a: Array in ACTIONS:
		var action: StringName = a[0]
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		for k: int in a[3]:
			_legacy[k] = action
	reset(false)
	load_settings()


static func info(action: StringName) -> Array:
	for a: Array in ACTIONS:
		if a[0] == action:
			return a
	return []


static func title(action: StringName) -> String:
	var a := info(action)
	return String(a[1]) if not a.is_empty() else String(action)


static func defaults(action: StringName) -> Array:
	var a := info(action)
	return a[3] if not a.is_empty() else []


## Physical keys bound to an action (at most two: primary and alternate).
static func keys(action: StringName) -> Array[int]:
	ensure()
	var out: Array[int] = []
	for e in InputMap.action_get_events(action):
		if e is InputEventKey:
			out.append(code_of(e as InputEventKey))
	return out


## A key event as a key code: its physical key, plus KEY_MASK_SHIFT while Shift is held.
static func code_of(e: InputEventKey) -> int:
	return int(e.physical_keycode) | (KEY_MASK_SHIFT if e.shift_pressed else 0)


## Keys that only modify others (never bound on their own).
static func is_modifier(k: int) -> bool:
	return (k & KEY_CODE_MASK) in [KEY_SHIFT, KEY_CTRL, KEY_ALT, KEY_META]


## The key's name on this keyboard layout ("W", "Space", "F5").
static func key_name(k: int) -> String:
	if k == KEY_NONE:
		return "—"
	if k & KEY_MASK_SHIFT:
		return "Shift+" + key_name(k & KEY_CODE_MASK)
	var shown := DisplayServer.keyboard_get_keycode_from_physical(k) if DisplayServer.get_name() != "headless" else k
	var s := OS.get_keycode_string(shown if shown != KEY_NONE else k)
	return s if s != "" else OS.get_keycode_string(k)


## "W / Up" for the help memo and tooltips.
static func label(action: StringName) -> String:
	var names: Array[String] = []
	for k in keys(action):
		names.append(key_name(k))
	return " / ".join(names) if not names.is_empty() else "unbound"


## Bind slot (0: primary, 1: alternate) of an action to a physical key (KEY_NONE clears it).
static func bind(action: StringName, slot: int, k: int) -> void:
	ensure()
	var ks := keys(action)
	while ks.size() <= slot:
		ks.append(KEY_NONE)
	ks[slot] = k
	_set_keys(action, ks)


static func _set_keys(action: StringName, ks: Array) -> void:
	revision += 1
	InputMap.action_erase_events(action)
	for k: int in ks:
		if k == KEY_NONE:
			continue
		var e := InputEventKey.new()
		e.physical_keycode = (k & KEY_CODE_MASK) as Key
		e.shift_pressed = (k & KEY_MASK_SHIFT) != 0
		InputMap.action_add_event(action, e)


## Other actions using the key: [[action, slot], ...].
static func conflicts(k: int, except: StringName = &"") -> Array:
	var out := []
	if k == KEY_NONE:
		return out
	for a: Array in ACTIONS:
		if a[0] == except:
			continue
		var ks := keys(a[0])
		for i in ks.size():
			if ks[i] == k:
				out.append([a[0], i])
	return out


## Every key bound to more than one action: {key: [actions]}.
static func all_conflicts() -> Dictionary:
	var by_key := {}
	for a: Array in ACTIONS:
		for k in keys(a[0]):
			if not by_key.has(k):
				by_key[k] = []
			by_key[k].append(a[0])
	var out := {}
	for k: int in by_key:
		if by_key[k].size() > 1:
			out[k] = by_key[k]
	return out


static func is_reserved(k: int) -> bool:
	return k in RESERVED


static func reset(save := true) -> void:
	for a: Array in ACTIONS:
		_set_keys(a[0], a[3])
	if save:
		save_settings()


static func load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(PATH) != OK:
		return
	for a: Array in ACTIONS:
		if not cfg.has_section_key("keys", String(a[0])):
			continue  # POLISH: an action newer than the file keeps its default
		var v: Variant = cfg.get_value("keys", String(a[0]), null)
		if v is Array:
			_set_keys(a[0], v)


static func save_settings() -> void:
	var cfg := ConfigFile.new()
	for a: Array in ACTIONS:
		cfg.set_value("keys", String(a[0]), keys(a[0]))
	cfg.save(PATH)


## A key event as the old keycode-matching code should see it: the default key of the action
## it is bound to, or KEY_NONE for a default key that now belongs to something else. Anything
## else (mouse, Esc, keys no action knows) passes through unchanged.
static func translate(event: InputEvent) -> InputEvent:
	if not event is InputEventKey:
		return event
	ensure()
	var key := event as InputEventKey
	if key.physical_keycode in RESERVED:
		return event
	# Shift+key first; when nothing uses that, Shift+key acts as the plain key.
	var codes: Array[int] = [code_of(key)]
	if key.shift_pressed:
		codes.append(int(key.physical_keycode))
	for k in codes:
		for a: Array in ACTIONS:
			var ks := keys(a[0])
			var i := ks.find(k)
			if i < 0:
				continue
			var d: Array = a[3]
			var want: int = d[mini(i, d.size() - 1)] if not d.is_empty() else k
			if want == code_of(key):
				return event
			var out := key.duplicate() as InputEventKey
			out.physical_keycode = (want & KEY_CODE_MASK) as Key
			out.keycode = (want & KEY_CODE_MASK) as Key
			out.shift_pressed = (want & KEY_MASK_SHIFT) != 0
			return out
		if _legacy.has(k):
			var out := key.duplicate() as InputEventKey
			out.physical_keycode = KEY_NONE
			out.keycode = KEY_NONE
			return out
	return event


## Polled keys: is the action a default key stands for held? (Unknown keys: the key itself.)
static func held(default_key: int) -> bool:
	ensure()
	if _legacy.has(default_key):
		return Input.is_action_pressed(_legacy[default_key])
	return Input.is_physical_key_pressed(default_key as Key)


## Was this event a press of the action (not an echo)?
static func pressed(event: InputEvent, action: StringName) -> bool:
	ensure()
	return event is InputEventKey and event.is_pressed() and not (event as InputEventKey).echo \
		and InputMap.event_is_action(event, action, true)
