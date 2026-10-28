class_name MutatorPicker
extends VBoxContainer
## The Skirmish setup's second column: the site layout (MapGen.LAYOUTS or Random, with a live
## preview of the map) and the mutators (Mutators.LIST) as toggle chips, mixable (clashing ones
## switch each other off). Edits the setup dialog's settings dictionary in place ("layout",
## "mutators"), so MainMenu remembers them in GameSettings.last_match with the rest. Layouts are
## lacquer plates, mutators paper tiles with their icon large (the picked ones in the gold frame),
## the preview sits in a brass well and the small print on an index card.
## Dev (screenshots): --menu-layout=ID and --menu-mutators=a,b preset the choices; --menu-seed=N types a seed.

## A mutator was switched on or off (MainMenu locks the Audits box for Audit Season).
signal changed

const CHIP_COLUMNS := 3
const PREVIEW_PX := 196
const PREVIEW_SEED := 7

var cfg: Dictionary = {}
var _layout_btns: Dictionary = {}
var _chips: Dictionary = {}
var _preview: TextureRect
var _info_title: Label
var _info: Label
var _preview_key := ""
var _preview_note: Label
## The setup dialog's seed field (MainMenu sets it): the preview draws the seed typed in.
var seed_edit: LineEdit


## Put the picker to the right of the setup dialog's settings grid (anchor) and bind it to the
## dialog's settings dictionary.
static func mount(anchor: Control, settings: Dictionary) -> MutatorPicker:
	var parent := anchor.get_parent()
	var row := HBoxContainer.new()
	row.name = "SetupColumns"
	row.add_theme_constant_override("separation", 30)
	row.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	parent.add_child(row)
	parent.move_child(row, anchor.get_index())
	anchor.reparent(row)
	anchor.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	var sep := VSeparator.new()
	row.add_child(sep)
	var p := MutatorPicker.new()
	p.name = "MutatorPicker"
	p.cfg = settings
	row.add_child(p)
	return p


func _ready() -> void:
	add_theme_constant_override("separation", 10)
	custom_minimum_size = Vector2(760, 0)
	if not cfg.has("layout"):
		cfg["layout"] = MapGen.CLASSIC
	if not cfg.has("mutators"):
		cfg["mutators"] = []
	var s := get_tree().root.get_node_or_null("Session")
	var args: Dictionary = s.call("parse_args") if s else {}
	if args.has("menu-layout"):
		cfg["layout"] = String(args["menu-layout"])
	if args.has("menu-mutators"):
		cfg["mutators"] = Mutators.normalized(Array(String(args["menu-mutators"]).split(",")))

	add_child(ChallengeCard.label("Site layout", "Title", 28))
	var lrow := HBoxContainer.new()
	lrow.add_theme_constant_override("separation", 14)
	add_child(lrow)
	var lgrid := GridContainer.new()
	lgrid.columns = 2
	lgrid.add_theme_constant_override("h_separation", 8)
	lgrid.add_theme_constant_override("v_separation", 8)
	lrow.add_child(lgrid)
	var group := ButtonGroup.new()
	var ids: Array = MapGen.LAYOUTS.keys()
	ids.append("random")
	for lid: String in ids:
		var b := Button.new()
		b.name = "Layout_" + lid
		b.text = MapGen.layout_title(lid)
		b.toggle_mode = true
		b.button_group = group
		b.focus_mode = Control.FOCUS_NONE
		b.theme_type_variation = "NavButton"
		b.add_theme_font_size_override("font_size", 18)
		b.custom_minimum_size = Vector2(186, 52)
		b.pressed.connect(func() -> void:
			cfg["layout"] = lid
			_show_layout(lid))
		b.mouse_entered.connect(func() -> void: _show_layout(lid))
		b.mouse_exited.connect(func() -> void: _show_layout(String(cfg["layout"])))
		lgrid.add_child(b)
		_layout_btns[lid] = b
	var pcol := VBoxContainer.new()
	pcol.add_theme_constant_override("separation", 2)
	lrow.add_child(pcol)
	var frame := PanelContainer.new()
	frame.theme_type_variation = "Well"
	pcol.add_child(frame)
	_preview = TextureRect.new()
	_preview.name = "Preview"
	_preview.custom_minimum_size = Vector2(PREVIEW_PX, PREVIEW_PX)
	_preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_preview.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	frame.add_child(_preview)
	_preview_note = ChallengeCard.label("", "Small")
	_preview_note.name = "PreviewNote"
	_preview_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pcol.add_child(_preview_note)

	var head := HBoxContainer.new()
	add_child(head)
	head.add_child(ChallengeCard.label("Mutators", "Title", 28))
	var hint := ChallengeCard.label("  mix freely; Head Office takes no responsibility", "Small", 16)
	hint.size_flags_vertical = Control.SIZE_SHRINK_END
	head.add_child(hint)
	var grid := GridContainer.new()
	grid.columns = CHIP_COLUMNS
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	add_child(grid)
	for mid: String in Mutators.LIST:
		var chip := Button.new()
		chip.name = "Mut_" + mid
		chip.text = Mutators.title(mid)
		chip.icon = UiTheme.icon(Mutators.icon_name(mid))
		chip.expand_icon = true
		chip.toggle_mode = true
		chip.focus_mode = Control.FOCUS_NONE
		chip.alignment = HORIZONTAL_ALIGNMENT_LEFT
		chip.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		chip.custom_minimum_size = Vector2(248, 64)
		chip.add_theme_font_size_override("font_size", 17)
		chip.add_theme_constant_override("icon_max_width", 46)
		chip.add_theme_constant_override("h_separation", 10)
		# A paper tile; switched on, the gold frame and its ember glow.
		var tp := Vector4(12, 8, 12, 8)
		chip.add_theme_stylebox_override("normal", UiTheme.paint("tile", tp))
		chip.add_theme_stylebox_override("hover", UiTheme.paint("tile_hover", tp))
		chip.add_theme_stylebox_override("pressed", UiTheme.paint("tile_on", tp))
		chip.add_theme_stylebox_override("hover_pressed", UiTheme.paint("tile_on_hover", tp))
		chip.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		chip.add_theme_font_override("font", UiTheme.font(800))
		for c in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
			chip.add_theme_color_override(c, UiTheme.INK)
		chip.pressed.connect(func() -> void: toggle(mid))
		chip.mouse_entered.connect(func() -> void: _show_mutator(mid))
		chip.mouse_exited.connect(_show_summary)
		grid.add_child(chip)
		_chips[mid] = chip

	var info := PanelContainer.new()
	info.add_theme_stylebox_override("panel", UiTheme.paint("tooltip", Vector4(20, 14, 20, 16)))
	info.custom_minimum_size = Vector2(760, 96)
	UiTheme.paper(info)
	add_child(info)
	var ivb := VBoxContainer.new()
	ivb.add_theme_constant_override("separation", 2)
	info.add_child(ivb)
	_info_title = HellosDoc.label("", "DocTitle", 22)
	ivb.add_child(_info_title)
	_info = HellosDoc.paragraph("", 720, 17)
	ivb.add_child(_info)
	sync()


## Refresh the toggles from the settings (the dialog may have been opened with other ones).
func sync() -> void:
	cfg["mutators"] = Mutators.normalized(cfg.get("mutators", []))
	var lid := String(cfg.get("layout", MapGen.CLASSIC))
	if not _layout_btns.has(lid):
		lid = MapGen.CLASSIC
	(_layout_btns[lid] as Button).set_pressed_no_signal(true)
	for mid: String in _chips:
		(_chips[mid] as Button).set_pressed_no_signal(mid in cfg["mutators"])
	_show_layout(lid)
	_show_summary()


func toggle(mid: String) -> void:
	cfg["mutators"] = Mutators.toggled(cfg.get("mutators", []), mid)
	for m: String in _chips:
		(_chips[m] as Button).set_pressed_no_signal(m in cfg["mutators"])
	_show_mutator(mid)
	changed.emit()
	_preview_key = ""
	_show_layout(String(cfg["layout"]))


func _show_mutator(mid: String) -> void:
	var on: bool = mid in cfg.get("mutators", [])
	_info_title.text = "%s%s" % [Mutators.title(mid), "  (on)" if on else ""]
	var clash := Mutators.clashes(mid)
	var extra := ""
	if not clash.is_empty():
		extra = "  Can't mix with %s." % Mutators.names(clash)
	_info.text = "%s  \"%s\"%s" % [Mutators.text(mid), Mutators.quip(mid), extra]


func _show_summary() -> void:
	var list: Array = cfg.get("mutators", [])
	var lid := String(cfg.get("layout", MapGen.CLASSIC))
	_info_title.text = "%s site%s" % [MapGen.layout_title(lid), "" if list.is_empty() else ", with " + Mutators.names(list)]
	_info.text = "Every match plays by the standard rules." if list.is_empty() else "Hover a mutator to read the small print."
	if lid != "random":
		_info.text = String(MapGen.LAYOUTS[lid]["text"]) + "  " + _info.text
	else:
		_info.text = "Head Office picks one of the layouts from the seed.  " + _info.text


## A small picture of the layout (the example seed, or the seed typed in), redrawn when the
## layout, size, keepers or a map-changing mutator change.
func _show_layout(lid: String) -> void:
	# QA: a typed seed draws the map that seed builds (and resolves Random to its layout).
	var typed := seed_edit != null and seed_edit.text.is_valid_int()
	var map_seed := int(seed_edit.text) if typed else PREVIEW_SEED
	var shown := lid if lid != "random" else (MapGen.pick_layout(lid, map_seed) if typed else MapGen.CLASSIC)
	var key := "%s|%s|%s|%s|%d" % [shown, cfg.get("size", "medium"), cfg.get("keepers", 2), cfg.get("mutators", []), map_seed]
	if key == _preview_key:
		return
	_preview_key = key
	var c := cfg.duplicate()
	c["layout"] = shown
	c["fog"] = false
	c["seed"] = map_seed
	var s := MatchConfig.generate(Mutators.adjust_config(c), map_seed)
	_preview.texture = ImageTexture.create_from_image(map_image(s))
	_preview.modulate.a = 0.45 if lid == "random" and not typed else 1.0
	if typed:
		_preview_note.text = "Seed %d%s" % [map_seed, ": " + MapGen.layout_title(shown) if lid == "random" else ""]
	else:
		_preview_note.text = "Example map"


func _process(_delta: float) -> void:
	# The size and keeper toggles live in the dialog: follow them.
	if is_visible_in_tree() and Engine.get_process_frames() % 15 == 0:
		_show_layout(String(cfg.get("layout", MapGen.CLASSIC)))


## The map as a picture, one pixel per tile (terrain, territory in keeper colours, points of interest).
static func map_image(s: GameState) -> Image:
	var g := s.grid
	var img := Image.create(g.width, g.height, false, Image.FORMAT_RGB8)
	for i in g.kind.size():
		var c := UiTheme.TAN.darkened(0.35)
		match g.kind[i]:
			Defs.Tile.ROCK:
				c = UiTheme.INK
			Defs.Tile.GOLD:
				c = UiTheme.GOLD
			Defs.Tile.GEM:
				c = UiTheme.SOUL
			Defs.Tile.LAVA:
				c = UiTheme.RED
			Defs.Tile.FLOOR, Defs.Tile.VENT:
				c = UiTheme.PAPER_DARK
			Defs.Tile.PORTAL, Defs.Tile.GATE, Defs.Tile.CRATE, Defs.Tile.OUTPOST:
				c = UiTheme.CREAM
		if g.kind[i] == Defs.Tile.EARTH:
			c = c.darkened(0.08 * (Defs.MAX_ELEVATION - g.elev[i]))
		if g.owner[i] > 0 and not Defs.is_solid(g.kind[i]):
			c = GameSettings.keeper_color(g.owner[i] - 1, s)
		img.set_pixelv(g.pos(i), c)
	return img
