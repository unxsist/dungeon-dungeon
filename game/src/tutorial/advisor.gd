class_name Advisor
extends Node
## "What now?" for normal matches: reads the client mirror once a second and fills an
## ObjectivesPanel with the one to three most useful things to do next (threats first, then
## the economy, then growth). Rows with a place on the map jump the camera there when clicked.

const UPDATE_SEC := 1.0
const MAX_ITEMS := 3
## Warn about an audit or payday this many seconds ahead.
const SOON_SEC := 60

var client: Client
var panel: ObjectivesPanel
var rig: CameraRig
var _timer := 0.0


func setup(c: Client, objectives: ObjectivesPanel, camera_rig: CameraRig) -> void:
	client = c
	panel = objectives
	rig = camera_rig
	panel.set_header("What now?", ObjectivesPanel.art("advisor"))
	panel.set_actions([])
	panel.jump.connect(func(at: int) -> void:
		if rig and client.is_ready():
			rig.focus(TerrainMesher.tile_center(client.state.grid, client.state.grid.pos(at))))


func _process(delta: float) -> void:
	if not client or not client.is_ready() or client.faction < 0:
		return
	if not wanted(client.state):
		panel.visible = false  # QA: a challenge has its own checklist; generic advice is off-topic
		return
	_timer -= delta
	if _timer > 0.0:
		return
	_timer = UPDATE_SEC
	var items := suggest(client.state, client.faction)
	if items.is_empty():
		items = [{"text": "All quiet. Grow the branch", "hint": "More gold, bigger rooms, more staff"}]
	panel.set_items(items)


## Whether a match gets the advisor at all: not in challenges (their checklist is the advice).
static func wanted(st: GameState) -> bool:
	return not st.mission.has("challenge")


## The best few suggestions for keeper f: [{text, hint, at (tile index or -1)}], most urgent first.
static func suggest(st: GameState, f: int) -> Array:
	var me := st.factions[f]
	if not me.alive:
		return []
	var g := st.grid
	var out: Array = []
	var add := func(text: String, hint: String, p: Vector2i = Vector2i(-1, -1)) -> void:
		out.append({"text": text, "hint": hint, "at": g.idx(p) if g.in_bounds(p) else -1})
	var recruits := 0
	var fighters := 0
	var owed := 0
	var unhappy := 0
	var wages := 0
	var down: Creature = null
	var boss_threat: Creature = null
	var intruder: Creature = null
	var imps := 0
	for c: Creature in st.creatures.values():
		if c.faction == f:
			if Defs.creature_prop(c.kind, "worker"):
				imps += 1
				continue
			recruits += 1
			wages += Mutators.wage_of(st, c) + c.owed  # QA: mutators and traits
			if c.owed > 0:
				owed += 1
			if c.mood < Defs.MOOD_COMPLAIN:
				unhappy += 1
			if c.state == Defs.CState.DOWN:
				down = c
			elif Tutorial.is_fighter(c):
				fighters += 1
		elif c.state != Defs.CState.DOWN and not Defs.creature_prop(c.kind, "worker"):
			if maxi(absi(c.tile.x - me.heart.x), absi(c.tile.y - me.heart.y)) <= 3:
				boss_threat = c
			elif g.is_owned_by(c.tile, f) and intruder == null:
				intruder = c
	# Threats.
	if boss_threat:
		add.call("Defend the Boss!", "Drop fighters right next to his office", me.heart)
	if intruder:
		add.call("Intruders in your branch", "Pick up fighters and drop them on top of them", intruder.tile)
	var audit_in := (st.next_wave - st.tick) / Defs.TICK_RATE
	if st.next_wave >= 0 and audit_in <= SOON_SEC:
		add.call("Audit in %d s: guard the Boss" % maxi(audit_in, 0), "Keep fighters near him; heroes come through the Pearly Gate",
			me.gate if g.in_bounds(me.gate) else me.heart)
	if down:
		add.call("Your %s is out cold" % Defs.creature_title(down.kind), "Carry it to the Lair before it is finished off", down.tile)
	# The economy.
	var rooms := {}
	var snacks := 0
	for i in g.room.size():
		if g.owner[i] == f + 1 and g.room[i] != Defs.Room.NONE:
			rooms[g.room[i]] = int(rooms.get(g.room[i], 0)) + 1
			if g.room[i] == Defs.Room.BREAK_ROOM:
				snacks += g.room_val[i]
	var pay_in := Simulation.ticks_to_payday(st.tick) / Defs.TICK_RATE
	if wages > me.gold and pay_in <= SOON_SEC and recruits > 0:
		add.call("Payday in %d s: %d gold short" % [pay_in, wages - me.gold], "Mark gold for your imps to dig")
	if owed > 0:
		add.call(("1 employee is owed wages" if owed == 1 else "%d staff are owed wages" % owed), "Unpaid staff strike, then quit")
	elif unhappy > 0:
		add.call(("1 employee is unhappy" if unhappy == 1 else "%d staff are unhappy" % unhappy), "Pay them, feed them, give them beds, slap less")
	if not rooms.has(Defs.Room.TREASURY):
		add.call("Build a Treasury", "Your Boss's desk only holds %d gold" % Defs.HEART_GOLD_CAPACITY)
	if not rooms.has(Defs.Room.LAIR):
		add.call("Build a Lair", "Nobody joins a branch without beds")
	elif int(rooms[Defs.Room.LAIR]) < recruits:
		add.call("The Lair is full", "Make it bigger: one bed per tile")
	if not rooms.has(Defs.Room.BREAK_ROOM):
		add.call("Build a Break Room", "Hungry staff are unhappy staff")
	elif snacks == 0 and recruits > 0:
		add.call("The Break Room is out of snacks", "Make it bigger: more vending machines")
	var portal := _nearest_portal(st, f)
	if portal.x >= 0:
		add.call("Claim a portal", "Dig a tunnel to it; recruits arrive there", portal)
	if imps > 0 and not _has_marks(g, f):
		add.call("Your imps need work", "Drag over gold or earth to mark it for digging")
	# Campaign hook: only rooms the mission offers.
	if recruits >= 2 and not rooms.has(Defs.Room.LIBRARY) and Objectives.allows(st, "rooms", Defs.Room.LIBRARY):
		add.call("Build a Library", "Research unlocks spells")
	# Growth: a content, idle strike force could go to work on a rival.
	if fighters >= 4 and owed == 0 and unhappy == 0 and boss_threat == null and intruder == null and st.arsenal.rally_of(f).x < 0 \
			and Objectives.allows(st, "spells", Defs.Spell.MEETING):
		for fac in st.factions:
			if fac.id != f and fac.alive:
				add.call("Your fighters are idle", "Plant the Rally Flag on a rival's ground, or drop them near it")
				break
	return out.slice(0, MAX_ITEMS)


static func _has_marks(g: Grid, f: int) -> bool:
	var bit := 1 << f
	for m in g.marks:
		if m & bit:
			return true
	return false


## The unclaimed portal closest to the keeper's Boss, or (-1, -1) if it has one already.
static func _nearest_portal(st: GameState, f: int) -> Vector2i:
	var g := st.grid
	var h := st.factions[f].heart
	var best := Vector2i(-1, -1)
	var bd := 1 << 30
	for i in g.kind.size():
		if g.kind[i] == Defs.Tile.PORTAL and g.owner[i] == f + 1:
			return Vector2i(-1, -1)
		if g.kind[i] == Defs.Tile.PORTAL and g.owner[i] == 0:
			var p := g.pos(i)
			var d := maxi(absi(p.x - h.x), absi(p.y - h.y))
			if d < bd:
				bd = d
				best = p
	return best
