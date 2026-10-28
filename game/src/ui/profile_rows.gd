class_name ProfileRows
extends HBoxContainer
## DRAMA: the personnel file on the CreatureCard. Mounted under the card's head (mount()), it puts
## the creature's name in the card's title and its job title in the subtitle, and shows one row of
## chips: each trait (icon, name and its effect; with two traits the short version) and the career
## status (Employee of the Month, a resignation letter on the desk, a sick day). Hovering a chip
## gives the whole story in the HUD's tooltip. Static helpers word names for the info line and the
## Staff tab. Theme variations only (Bold, Small, Chip), so the HUD's restyle applies.

const ICON_PX := 22.0

var _title: Label
var _sub: Label
var _sig := ""
var _id := -1


## Add the rows to a CreatureCard's column under its head; title and sub are the card's labels.
static func mount(column: VBoxContainer, title: Label, sub: Label) -> ProfileRows:
	var rows := ProfileRows.new()
	rows._title = title
	rows._sub = sub
	column.add_child(rows)
	column.move_child(rows, 1)
	return rows


func _ready() -> void:
	add_theme_constant_override("separation", 14)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	visible = false


## The card shows c (after it filled in its own labels).
func show_creature(c: Creature) -> void:
	if c.pname != "":
		_title.text = c.pname
		var parts: Array[String] = ["Lv %d" % c.level, c.ptitle if c.ptitle != "" else Defs.creature_title(c.kind)]
		var side := side_of(c)
		if side != "":
			parts.append(side)
		_sub.text = "  ·  ".join(parts)
	var cl := session_client()
	var tick := cl.state.tick if cl else 0
	var sig := "%d|%s|%s|%d" % [c.id, str(c.traits), str(c.career), _letter_secs(c, tick)]
	if sig == _sig:
		return
	_sig = sig
	_id = c.id
	for ch in get_children():
		ch.queue_free()
	# One chip alone gets the whole effect; with company, the short version.
	var status := int(c.career.get("eotm", 0) > 0) + int(int(c.career.get("letter", 0)) > 0) \
		+ int(int(c.career.get("sick", 0)) > tick) + int(c.career.has("intern"))
	var two := c.traits.size() + status > 1
	for t: String in c.traits:
		if not Defs.TRAIT_PROPS.has(t):
			continue
		var p: Dictionary = Defs.TRAIT_PROPS[t]
		# paint-float: with company, names only (no cut-off effects); the tooltip tells the rest.
		var effect := "" if two else String(p["text"])
		_chip(String(p["icon"]), String(p["name"]), effect, _trait_tip.bind(t))
	var eotm := int(c.career.get("eotm", 0))
	if eotm > 0:
		_chip("drama_eotm", "Employee of the Month" if eotm == 1 else "Employee of the Month x%d" % eotm, "",
			func() -> Dictionary: return {"title": "Employee of the Month", "icon": UiTheme.icon("drama_eotm"),
				"body": "Named after payday for the most time at work. A mood boost for them, envy for everyone else."})
	if int(c.career.get("letter", 0)) > 0:
		_chip("drama_letter", "Resigning", "in %d s" % _letter_secs(c, tick), func() -> Dictionary:
			return {"title": "Resignation letter", "icon": UiTheme.icon("drama_letter"),
				"body": "They're about to walk out. One chance to fix it: slap them, pay what they're owed, or drop them on their work room, the Break Room or the Lair."})
	if int(c.career.get("sick", 0)) > tick:
		_chip("drama_burnout", "Burned out", "sick day", func() -> Dictionary:
			return {"title": "Sick day", "icon": UiTheme.icon("drama_burnout"),
				"body": "Too much work without sleep. They sleep it off and won't work until the day is over."})
	if c.career.has("intern"):
		_chip("drama_request", "The nephew", "keep him happy", func() -> Dictionary:
			return {"title": "The Regional Manager's nephew", "icon": UiTheme.icon("drama_request"),
				"body": "A Head Office request: keep him on staff and in one piece until it's over."})
	visible = get_child_count() > 0


## The local client (the Session autoload's; looked up at run time, so headless test scripts that
## load the HUD's classes without autoloads still compile).
static func session_client() -> Client:
	var tree := Engine.get_main_loop() as SceneTree
	var s: Node = tree.root.get_node_or_null("Session") if tree else null
	return s.get("client") as Client if s else null


## Whose side c is on, when it isn't yours ("" for your own).
static func side_of(c: Creature) -> String:
	if c.faction == Defs.NEUTRAL:
		return "Heavenly field office" if Defs.is_hero(c.kind) else "Unaffiliated"
	if Defs.is_hero(c.kind):
		return "Heaven"
	var cl := session_client()
	if cl and c.faction != cl.faction and c.faction >= 0 and c.faction < cl.state.factions.size():
		return cl.state.factions[c.faction].display_name
	return ""


static func _letter_secs(c: Creature, tick: int) -> int:
	var at := int(c.career.get("letter", 0))
	return maxi(0, (at - tick) / Defs.TICK_RATE) if at > 0 else -1


func _chip(icon_name: String, label: String, effect: String, tip: Callable) -> void:
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 4)
	hb.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(hb)
	var pic := TextureRect.new()
	pic.texture = UiTheme.icon(icon_name)
	pic.custom_minimum_size = Vector2(ICON_PX, ICON_PX)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(pic)
	var name_l := Label.new()
	name_l.theme_type_variation = "Bold"
	name_l.add_theme_font_size_override("font_size", 16)
	name_l.text = label
	name_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(name_l)
	if effect != "":
		var eff := Label.new()
		eff.theme_type_variation = "Small"
		eff.add_theme_font_size_override("font_size", 15)
		eff.text = effect
		# (The effect gives way first on a narrow card: the tooltip has it whole.)
		eff.clip_text = true
		eff.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		eff.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		eff.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hb.add_child(eff)
	var tip_layer := _tooltip()
	if tip_layer:
		tip_layer.attach(hb, tip)


func _trait_tip(t: String) -> Dictionary:
	var p: Dictionary = Defs.TRAIT_PROPS[t]
	return {"title": String(p["name"]), "icon": UiTheme.icon(String(p["icon"])), "body": String(p["text"]),
		"hint": "A personality trait. Every hire has one or two."}


## The HUD's tooltip (the first ancestor with one; no Hud type here, so scripts loaded without the
## Session autoload still compile).
func _tooltip() -> UiTooltip:
	var n := get_parent()
	while n:
		var t: Variant = n.get("tooltip")
		if t is UiTooltip:
			return t
		n = n.get_parent()
	return null


# --- Names elsewhere in the HUD ------------------------------------------------------------------

## The name to show for c: its own, or its kind's title before it has a file.
static func display_name(c: Creature) -> String:
	return c.pname if c.pname != "" else Defs.creature_title(c.kind)


## The info line's part for c: "Senior Bean Counter", plus the traits ("Workaholic, Gossip").
static func info_part(c: Creature) -> String:
	if c.pname == "":
		return ""
	var names: Array[String] = []
	for t: String in c.traits:
		if Defs.TRAIT_PROPS.has(t):
			names.append(String(Defs.TRAIT_PROPS[t]["name"]))
	if int(c.career.get("letter", 0)) > 0:
		names.append("Resigning!")
	return c.ptitle + (" (%s)" % ", ".join(names) if not names.is_empty() else "")


## Tooltip lines for the Staff tab's row of a kind: who they are (a few names with their traits).
static func roster_lines(client: Client, kind: int) -> Array:
	var out: Array = []
	var shown := 0
	var more := 0
	var ids := client.state.creatures.keys()
	ids.sort()
	for id: int in ids:
		var c: Creature = client.state.creatures[id]
		if c.faction != client.faction or c.kind != kind or c.pname == "":
			continue
		if shown >= 4:
			more += 1
			continue
		shown += 1
		var traits: Array[String] = []
		for t: String in c.traits:
			if Defs.TRAIT_PROPS.has(t):
				traits.append(String(Defs.TRAIT_PROPS[t]["name"]))
		var icon := String(Defs.TRAIT_PROPS[c.traits[0]]["icon"]) if not c.traits.is_empty() and Defs.TRAIT_PROPS.has(c.traits[0]) else "staff"
		if int(c.career.get("letter", 0)) > 0:
			icon = "drama_letter"
		var line := "%s, Lv %d" % [c.pname, c.level]
		if not traits.is_empty():
			line += " (%s)" % ", ".join(traits)
		out.append([icon, line])
	if more > 0:
		out.append(["staff", "...and %d more" % more])
	return out
