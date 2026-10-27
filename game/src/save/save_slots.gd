class_name SaveSlots
extends RefCounted
## Save files in user://saves/: per slot a compressed save (<slot>.hsave), its metadata
## (<slot>.meta, read by the load screen without opening the save) and a thumbnail (<slot>.png).
## Slots: "auto" (autosave), "quick" (F5 / F9) and "1".."MANUAL" (the filing cabinet).
## Files are written to a temporary name first and then renamed, so a crash mid-save never
## leaves half a file behind. Tests keep their own folder.

const MANUAL := 8
const AUTO := "auto"
const QUICK := "quick"
const THUMB_SIZE := Vector2i(384, 216)

static var DIR := "user://test_saves/" if GameSettings.under_test() else "user://saves/"


static func path(slot: String) -> String:
	return DIR + slot + ".hsave"


static func meta_path(slot: String) -> String:
	return DIR + slot + ".meta"


static func thumb_path(slot: String) -> String:
	return DIR + slot + ".png"


## Every slot in display order.
static func all_slots() -> Array[String]:
	var out: Array[String] = [AUTO, QUICK]
	for i in MANUAL:
		out.append(str(i + 1))
	return out


static func title(slot: String) -> String:
	match slot:
		AUTO:
			return "Autosave"
		QUICK:
			return "Quick save"
	return "Drawer %s" % slot


static func write(slot: String, data: Dictionary, thumb: Image = null) -> Error:
	DirAccess.make_dir_recursive_absolute(DIR)
	var tmp := path(slot) + ".tmp"
	var f := FileAccess.open_compressed(tmp, FileAccess.WRITE, FileAccess.COMPRESSION_ZSTD)
	if not f:
		return FileAccess.get_open_error()
	f.store_var(data)
	f.close()
	var meta: Dictionary = (data.get("meta", {}) as Dictionary).duplicate()
	meta["slot"] = slot
	var m := FileAccess.open(meta_path(slot) + ".tmp", FileAccess.WRITE)
	if not m:
		return FileAccess.get_open_error()
	m.store_var(meta)
	m.close()
	var err := DirAccess.rename_absolute(tmp, path(slot))
	if err != OK:
		return err
	err = DirAccess.rename_absolute(meta_path(slot) + ".tmp", meta_path(slot))
	if thumb and not thumb.is_empty():
		var t := thumb.duplicate() as Image
		if t.get_size() != THUMB_SIZE:
			t.resize(THUMB_SIZE.x, THUMB_SIZE.y, Image.INTERPOLATE_LANCZOS)
		t.save_png(thumb_path(slot))
	elif FileAccess.file_exists(thumb_path(slot)):
		DirAccess.remove_absolute(thumb_path(slot))
	return err


## The save in a slot, migrated to the current version; {} if it is missing or unreadable
## (SaveGame.check() tells why a readable one can't be loaded).
static func read(slot: String) -> Dictionary:
	if not FileAccess.file_exists(path(slot)):
		return {}
	var f := FileAccess.open_compressed(path(slot), FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
	if not f:
		return {}
	var v: Variant = f.get_var()
	f.close()
	if not v is Dictionary:
		return {}
	return SaveGame.migrate(v)


## Metadata of a slot ({} when empty).
static func meta(slot: String) -> Dictionary:
	if not FileAccess.file_exists(meta_path(slot)) or not FileAccess.file_exists(path(slot)):
		return {}
	var f := FileAccess.open(meta_path(slot), FileAccess.READ)
	if not f:
		return {}
	var v: Variant = f.get_var()
	return v if v is Dictionary else {}


## Metadata of every filled slot, newest first.
static func list() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for s in all_slots():
		var m := meta(s)
		if not m.is_empty():
			m["slot"] = s
			out.append(m)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.get("saved", 0)) > float(b.get("saved", 0)))
	return out


## The newest slot ("" when there are no saves): the main menu's Continue.
static func latest() -> String:
	var l := list()
	return String(l[0]["slot"]) if not l.is_empty() else ""


static func thumbnail(slot: String) -> Texture2D:
	if not FileAccess.file_exists(thumb_path(slot)):
		return null
	var img := Image.load_from_file(ProjectSettings.globalize_path(thumb_path(slot)))
	return ImageTexture.create_from_image(img) if img and not img.is_empty() else null


static func delete(slot: String) -> void:
	for p in [path(slot), meta_path(slot), thumb_path(slot)]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)


## Remove every save (tests only).
static func wipe() -> void:
	for s in all_slots():
		delete(s)


## "Tuesday 14:05" for today and this week, else "26 Oct 2026 14:05".
static func date_text(unix: int) -> String:
	var d := Time.get_datetime_dict_from_unix_time(unix + _tz_offset())
	var now := int(Time.get_unix_time_from_system())
	var days := ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"]
	var months := ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
	var hm := "%02d:%02d" % [d["hour"], d["minute"]]
	if now - unix < 20 * 3600:
		return "Today %s" % hm
	if now - unix < 6 * 86400:
		return "%s %s" % [days[int(d["weekday"])], hm]
	return "%d %s %d %s" % [d["day"], months[int(d["month"]) - 1], d["year"], hm]


static func _tz_offset() -> int:
	return int(Time.get_time_zone_from_system().get("bias", 0)) * 60
