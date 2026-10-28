class_name DramaView
extends Node3D
## DRAMA: office drama in the world (a child of WorldView): the Arsonist's office fires
## (GameState.office_fires, the rack_fire model), a resignation letter floating over the head of any
## of your staff who handed one in, and comic text and sounds for the career FX (promotions,
## Employee of the Month, burnout, firings, pockets emptied, breakthroughs) and Head Office's
## requests. Only your own branch's drama shows.

const SYNC_SEC := 0.25
const LETTER_PX := 0.0024
## FX -> [text (%d: amount), colour, outline, life, scale, sound]
const FLOATS := {
	"drama_promoted": ["PROMOTED!", Color(1.0, 0.85, 0.3), Color(0.3, 0.12, 0.0), 2.4, 1.2, ""],
	"drama_eotm": ["EMPLOYEE OF THE MONTH!", Color(1.0, 0.86, 0.35), Color(0.35, 0.05, 0.05), 3.2, 1.3, "party_horn"],
	"drama_letter": ["Resignation letter!", Color(1.0, 0.95, 0.85), Color(0.35, 0.05, 0.05), 2.6, 1.0, "corp_memo"],
	"drama_letter_torn": ["Fine. I'll stay.", Color(0.75, 1.0, 0.7), Color(0.05, 0.2, 0.05), 2.2, 1.0, "ui_stamp"],
	"drama_burnout": ["BURNED OUT", Color(0.8, 0.8, 0.85), Color(0.15, 0.15, 0.2), 2.6, 1.1, "power_down"],
	"drama_fired": ["YOU'RE FIRED!", Color(1.0, 0.45, 0.35), Color(0.25, 0.0, 0.0), 2.6, 1.3, "quit"],
	"drama_pocket": ["*jingle*", Color(1.0, 0.85, 0.4), Color(0.25, 0.15, 0.0), 1.4, 0.7, "coin"],
	"drama_coughs_up": ["+%d gold", Color(1.0, 0.85, 0.3), Color(0.25, 0.12, 0.0), 2.0, 1.0, "coins"],
	"drama_eureka": ["EUREKA! +%d", Color(0.7, 0.85, 1.0), Color(0.05, 0.1, 0.3), 2.2, 1.1, "spell_unlocked"],
}
## Head Office FX -> 2D sound when it's your request.
const HO_SOUNDS := {"ho_request": "phone_ring", "ho_won": "cash_register", "ho_failed": "payday_unpaid"}

var client: Client
## burning tile index -> Node3D
var _fires: Dictionary = {}
## creature id -> Sprite3D (the letter over its head)
var _letters: Dictionary = {}
var _sync := 0.0
var _t := 0.0


func _world() -> WorldView:
	return get_parent() as WorldView


func _process(delta: float) -> void:
	var wv := _world()
	if not client:
		if wv and wv.client and wv.client.is_ready():
			client = wv.client
			client.events_applied.connect(_on_events)
		return
	_t += delta
	_sync -= delta
	if _sync <= 0.0:
		_sync = SYNC_SEC
		_sync_fires()
		_sync_letters()
	_place_letters()


func _sync_fires() -> void:
	var st := client.state
	for i: int in _fires.keys():
		if not st.office_fires.has(i):
			(_fires[i] as Node3D).queue_free()
			_fires.erase(i)
	for i: int in st.office_fires:
		if _fires.has(i) or not Explore.known(st, client.faction, i):
			continue
		var node := Models.instance("rack_fire")
		node.position = TerrainMesher.tile_center(st.grid, st.grid.pos(i)) + Vector3(0, 0.05, 0)
		add_child(node)
		_fires[i] = node
		var decor := _world().room_decor
		if decor and decor.life:
			decor.life.add(node, "rack_fire", [i])


func _sync_letters() -> void:
	var st := client.state
	for id: int in _letters.keys():
		var c := st.get_creature(id)
		if not c or int(c.career.get("letter", 0)) == 0:
			(_letters[id] as Node3D).queue_free()
			_letters.erase(id)
	for c: Creature in st.creatures.values():
		if c.faction != client.faction or _letters.has(c.id) or int(c.career.get("letter", 0)) == 0:
			continue
		var s := Sprite3D.new()
		s.texture = UiTheme.icon("drama_letter")
		s.pixel_size = LETTER_PX
		s.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		s.no_depth_test = true
		s.render_priority = 2
		add_child(s)
		_letters[c.id] = s


func _place_letters() -> void:
	var wv := _world()
	for id: int in _letters:
		var s: Sprite3D = _letters[id]
		var pup := wv.creatures.get_puppet(id) if wv.creatures else null
		s.visible = pup != null and pup.visible
		if pup:
			var c := client.state.get_creature(id)
			var big := c != null and int(Defs.creature_prop(c.kind, "hp")) >= 150
			s.position = pup.global_position + Vector3(0, (5.4 if big else 4.7) + 0.12 * sin(_t * 3.0 + id), 0)
			s.rotation.z = 0.12 * sin(_t * 2.0 + id)


func _on_events(events: Array) -> void:
	for ev: Dictionary in events:
		if ev["t"] != GameState.Ev.FX:
			continue
		var fx := String(ev["fx"])
		if HO_SOUNDS.has(fx):
			if int(ev.get("f", -1)) == client.faction:
				_sound_2d(HO_SOUNDS[fx])
			continue
		if not FLOATS.has(fx):
			continue
		var c := client.state.get_creature(int(ev.get("id", -1)))
		var g := client.state.grid
		var p: Vector2i = ev.get("p", Vector2i(-1, -1))
		# Your own branch's drama only (a firing despawns the creature: go by the tile's owner).
		var mine := (c and c.faction == client.faction) or (int(ev.get("f", -2)) == client.faction)
		if not mine or not g.in_bounds(p):
			continue
		var spec: Array = FLOATS[fx]
		var text := String(spec[0])
		if text.contains("%d"):
			text = text % int(ev.get("amount", 0))
		var wv := _world()
		var pup := wv.creatures.get_puppet(c.id) if c and wv.creatures else null
		var at := (pup.global_position if pup else TerrainMesher.tile_center(g, p)) + Vector3(0, 3.0, 0)
		_float_text(at, text, spec[1], spec[2], float(spec[3]), float(spec[4]))
		if String(spec[5]) != "":
			_sound(String(spec[5]), at)


func _audio() -> AudioDirector:
	for ch in _world().get_children():
		if ch is AudioDirector:
			return ch
	return null


func _sound(id: String, at: Vector3) -> void:
	var a := _audio()
	if a:
		a.play_at(id, at)


func _sound_2d(id: String) -> void:
	var a := _audio()
	if a:
		a.play_2d(id)


## Floating comic text that rises and fades (as RoomsView's).
func _float_text(at: Vector3, text: String, color: Color, outline: Color, life: float, scale: float) -> void:
	var l := Label3D.new()
	l.text = text
	l.font_size = 64
	l.outline_size = 18
	l.modulate = color
	l.outline_modulate = outline
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.pixel_size = 0.006 * scale
	l.position = at
	add_child(l)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(l, "position:y", at.y + 1.2, life)
	tw.tween_property(l, "modulate:a", 0.0, life * 0.4).set_delay(life * 0.6)
	tw.tween_property(l, "outline_modulate:a", 0.0, life * 0.4).set_delay(life * 0.6)
	tw.chain().tween_callback(l.queue_free)
