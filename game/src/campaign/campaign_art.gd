class_name CampaignArt
extends RefCounted
## The campaign's art (res://assets/ui/campaign/: generated, plus
## the HQ tower's floor photos from TowerPhotos) and a few shared bits of its look: the grade
## stamp, stars, the polaroid.

const DIR := "res://assets/ui/campaign/"
const STAMP_RED := Color("c8281e")


## A texture by name (png, else jpg), or null.
static func tex(name: String) -> Texture2D:
	for ext in [".png", ".jpg"]:
		var p: String = DIR + name + ext
		if ResourceLoader.exists(p):
			return UiTheme.texture(p)
	return null


## The vignette of mission n: its painting (Campaign.MISSIONS "art": m1..m12), else a photo of its
## floor of the HQ tower (floor_<theme>.jpg, made by TowerPhotos).
static func vignette(n: int) -> Texture2D:
	var t: Texture2D = null
	if n >= 1 and n <= Campaign.count():
		t = tex(String(Campaign.MISSIONS[n - 1].get("art", "m%d" % n)))
		if t == null:
			t = tex("floor_" + TowerView.theme_of(n))
	else:
		t = tex("m%d" % n)
	return t


static func rank_badge(completed: int) -> Texture2D:
	return tex(String(Campaign.RANKS[Campaign.rank_index(completed)][2]))


## A red rubber-stamp grade ("A", "B", ...): the ink ring with the letter in it, tilted.
static func grade_stamp(grade: String, size: float) -> Control:
	var box := Control.new()
	box.custom_minimum_size = Vector2(size, size)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.pivot_offset = Vector2(size, size) / 2.0
	var ring := TextureRect.new()
	ring.texture = tex("stamp")
	ring.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ring.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ring.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(ring)
	var l := Label.new()
	l.text = grade
	l.add_theme_font_override("font", UiTheme.font("title"))
	l.add_theme_font_size_override("font_size", int(size * 0.62))
	l.add_theme_color_override("font_color", STAMP_RED if grade != "F" else UiTheme.OXBLOOD)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	l.position.y -= size * 0.02
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(l)
	box.rotation = deg_to_rad(-12.0)
	return box


## A row of n-of-3 stars.
static func stars(n: int, size: float, total := 3) -> HBoxContainer:
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", int(size * 0.05))
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for i in total:
		var t := TextureRect.new()
		t.texture = tex("star" if i < n else "star_empty")
		t.custom_minimum_size = Vector2(size, size)
		t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		t.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hb.add_child(t)
	return hb


static func label(text: String, variation: String, font_size: int, color: Variant = null) -> Label:
	var l := Label.new()
	l.text = text
	l.theme_type_variation = variation
	l.add_theme_font_size_override("font_size", font_size)
	if color != null:
		l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


static func picture(t: Texture2D, size: Vector2) -> TextureRect:
	var r := TextureRect.new()
	r.texture = t
	r.custom_minimum_size = size
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


## The vignette in a white paper frame with a soft shadow, slightly tilted.
static func polaroid(n: int, side: float, tilt_deg: float) -> Control:
	var frame := PanelContainer.new()
	var sb := UiTheme.flat(Color.WHITE, Color(UiTheme.INK, 0.5), 2, 6, Vector4(10, 10, 10, 10))
	sb.shadow_color = Color(0, 0, 0, 0.35)
	sb.shadow_size = 8
	sb.shadow_offset = Vector2(4, 6)
	frame.add_theme_stylebox_override("panel", sb)
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(picture(vignette(n), Vector2(side, side)))
	frame.pivot_offset = Vector2(side, side) / 2.0 + Vector2(10, 10)
	frame.rotation = deg_to_rad(tilt_deg)
	return frame


## The unlock icon of a grant name (as written in level files), or null.
static func grant_icon(cat: String, name: String) -> Texture2D:
	var n := name.to_lower()
	match cat:
		"rooms":
			return UiTheme.icon("room_" + n)
		"spells":
			var map := {"meeting": "spell_rally", "coffee": "spell_coffee_break", "review": "spell_review",
				"overtime": "spell_overtime", "sick_day": "spell_sick_day"}
			return UiTheme.icon(String(map.get(n, "spell_" + n)))
		"traps":
			var tmap := {"wood_door": "door_wood", "steel_door": "door_reinforced"}
			return UiTheme.icon(String(tmap.get(n, "trap_" + n)))
		"creatures":
			var k := LevelLoader.creature_id(name)
			return UiTheme.portrait(k) if k >= 0 else null
	return null


## What mission n introduces, as a strip of chips on a highlighted paper slip: a heading (in
## the stamp red) and one chip per thing: icon, name and a caption (the category, or for a
## mechanic its one-line explanation). Empty when the mission introduces nothing.
static func new_strip(n: int, heading: String, width: float, compact := false) -> Control:
	var items := Campaign.new_items(n)
	if items.is_empty():
		return null
	var box := PanelContainer.new()
	box.name = "NewStrip"
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_stylebox_override("panel", UiTheme.flat(Color(UiTheme.GOLD, 0.16), Color(UiTheme.GOLD, 0.85), 2, 10, Vector4(14, 8, 14, 10)))
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	box.add_child(vb)
	vb.add_child(label(heading, "Title", 20 if compact else 22, UiTheme.DEEP_RED))
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 18)
	flow.add_theme_constant_override("v_separation", 8)
	flow.custom_minimum_size = Vector2(width, 0)
	vb.add_child(flow)
	var chip_w := 228.0 if not compact else 200.0
	for item in items:
		var chip := HBoxContainer.new()
		chip.add_theme_constant_override("separation", 8)
		chip.custom_minimum_size = Vector2(chip_w, 0)
		var tex: Texture2D = item["icon"]
		if tex:
			var pic := picture(tex, Vector2(40, 40) if not compact else Vector2(34, 34))
			pic.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
			chip.add_child(pic)
		var text := VBoxContainer.new()
		text.add_theme_constant_override("separation", -2)
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		chip.add_child(text)
		text.add_child(label(String(item["name"]), "Bold", 17 if not compact else 16))
		var cap: String = String(item["blurb"]) if String(item["blurb"]) != "" else CATEGORY_CAPTION.get(String(item["cat"]), "")
		if cap != "" and not (compact and String(item["cat"]) == "mechanics"):
			var c := label(cap, "Small", 14, UiTheme.MUTED)
			c.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			c.custom_minimum_size = Vector2(chip_w - 50, 0)
			text.add_child(c)
		flow.add_child(chip)
	return box


const CATEGORY_CAPTION := {"rooms": "Room", "creatures": "Staff", "spells": "Spell", "traps": "Trap / door",
	"heroes": "Joins Heaven's audits"}
