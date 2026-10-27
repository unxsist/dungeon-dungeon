class_name MutatorPills
extends HBoxContainer
## The running match's mutators (GameState.mutators) as a row of small icon pills in the HUD's top
## bar, next to the branch plate; hovering one shows what it changes. A layout other than Classic
## leads the row as a named pill (so a Random pick says what it picked). Hidden when there's neither.
## Built from UiTheme variations only (Chip), so the HellOS reskin applies.

const ICON_PX := 30

var client: Client
var tooltip: UiTooltip
var _shown := false


## Add the pill row after `after` (the branch plate) in its container.
static func mount(after: Control, c: Client, tip: UiTooltip) -> MutatorPills:
	var p := MutatorPills.new()
	p.name = "MutatorPills"
	p.client = c
	p.tooltip = tip
	after.get_parent().add_child(p)
	after.get_parent().move_child(p, after.get_index() + 1)
	return p


func _ready() -> void:
	add_theme_constant_override("separation", 4)
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	visible = false


func _process(_delta: float) -> void:
	if _shown or client == null or not client.is_ready():
		return
	_shown = true
	var list := Mutators.normalized(client.state.mutators)
	var layout := client.state.layout
	if MapGen.LAYOUTS.has(layout) and layout != MapGen.CLASSIC:
		var site := PanelContainer.new()
		site.name = "Layout"
		site.theme_type_variation = "Chip"
		site.mouse_filter = Control.MOUSE_FILTER_STOP
		add_child(site)
		site.add_child(ChallengeCard.label(MapGen.layout_title(layout), "Bold", 15))
		if tooltip:
			tooltip.attach(site, func() -> Dictionary:
				return {"title": "%s site" % MapGen.layout_title(layout), "body": String(MapGen.LAYOUTS[layout]["text"])})
	for mid: String in list:
		var pill := PanelContainer.new()
		pill.name = mid
		pill.theme_type_variation = "Chip"
		pill.mouse_filter = Control.MOUSE_FILTER_STOP
		add_child(pill)
		pill.add_child(ChallengeCard.icon_rect(UiTheme.icon(Mutators.icon_name(mid)), ICON_PX))
		if tooltip:
			tooltip.attach(pill, func() -> Dictionary:
				return {"title": Mutators.title(mid), "icon": UiTheme.icon(Mutators.icon_name(mid)),
					"body": Mutators.text(mid), "hint": "Mutator: \"%s\"" % Mutators.quip(mid)})
	visible = get_child_count() > 0
	set_process(false)
