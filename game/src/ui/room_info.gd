class_name RoomInfo
extends RefCounted
## What the room card says about the room, portal or Boss on a tile, computed from the client
## mirror only. describe() returns {} for plain floor and walls, else
##   {title, icon, sub, body, lines: [[icon, text, color?]], bar: [fraction, colour, text],
##    tile: Vector2i, room: int, mine: bool}


## Tiles (indices) of the room on p: the same room type and owner, 4-connected. Portals and the
## Boss's desk count as rooms of their own.
static func region(g: Grid, p: Vector2i) -> Array[int]:
	var out: Array[int] = []
	if not g.in_bounds(p):
		return out
	var i0 := g.idx(p)
	var kind := g.kind[i0]
	var room := g.room[i0]
	var owner := g.owner[i0]
	var same := func(i: int) -> bool:
		if kind == Defs.Tile.PORTAL:
			return g.kind[i] == Defs.Tile.PORTAL
		if room == Defs.Room.NONE:
			return false
		return g.room[i] == room and g.owner[i] == owner
	if not same.call(i0):
		return out
	var seen := {i0: true}
	var todo: Array[int] = [i0]
	while not todo.is_empty() and out.size() < 4096:
		var i: int = todo.pop_back()
		out.append(i)
		var q := g.pos(i)
		for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n := q + d
			if not g.in_bounds(n):
				continue
			var j := g.idx(n)
			if not seen.has(j) and same.call(j):
				seen[j] = true
				todo.append(j)
	return out


## Every tile of a room type owned by faction f.
static func tiles_of(g: Grid, f: int, room: int) -> Array[int]:
	var out: Array[int] = []
	for i in g.room.size():
		if g.room[i] == room and g.owner[i] == f + 1:
			out.append(i)
	return out


static func recruits(st: GameState, f: int) -> Array[Creature]:
	var out: Array[Creature] = []
	for c: Creature in st.creatures.values():
		if c.faction == f and not Defs.creature_prop(c.kind, "worker") and not Defs.is_hero(c.kind):
			out.append(c)
	return out


## How many of faction f's staff the Lair can't give a bed (staff claim a free bed the first
## time they sleep, so only those the free beds can't cover count).
static func bedless(st: GameState, f: int) -> int:
	var free := 0
	for i in tiles_of(st.grid, f, Defs.Room.LAIR):
		if st.grid.room_val[i] == 0:
			free += 1
	return maxi(0, homeless(st, f).size() - free)


## Staff of faction f with no Lair bed of their own (yet).
static func homeless(st: GameState, f: int) -> Array[Creature]:
	var g := st.grid
	var beds := {}
	for i in tiles_of(g, f, Defs.Room.LAIR):
		if g.room_val[i] != 0:
			beds[g.room_val[i]] = true
	var out: Array[Creature] = []
	for c in recruits(st, f):
		if not beds.has(c.id):
			out.append(c)
	return out


static func describe(client: Client, p: Vector2i) -> Dictionary:
	var st := client.state
	var g := st.grid
	if not g.in_bounds(p):
		return {}
	var i := g.idx(p)
	var poi := describe_poi(client, p)
	if not poi.is_empty():
		return poi
	var tiles := region(g, p)
	if tiles.is_empty():
		return {}
	var room := g.room[i]
	var owner := g.owner[i] - 1
	var f := client.faction
	var mine := owner == f
	var d := {"tile": p, "room": room, "mine": mine, "lines": [], "body": "", "sub": "", "bar": []}
	if g.kind[i] == Defs.Tile.PORTAL:
		return _portal(client, d, owner)
	if room == Defs.Room.HEART:
		return _boss(client, d, owner)
	d["title"] = UiCatalog.room_name(room)
	d["icon"] = UiCatalog.room_icon(room)
	d["sub"] = "%d tiles" % tiles.size()
	if not mine:
		d["sub"] += "  ·  " + (st.factions[owner].display_name if owner >= 0 and owner < st.factions.size() else "nobody's")
		d["body"] = UiCatalog.room_blurb(room)
		return d
	var lines: Array = d["lines"]
	var on_tiles := {}
	for t in tiles:
		on_tiles[t] = true
	var here: Array[Creature] = []
	for c: Creature in st.creatures.values():
		if c.faction == f and on_tiles.has(g.idx(c.tile)):
			here.append(c)
	var me := client.my_faction()
	match room:
		Defs.Room.LAIR:
			var used := 0
			for t in tiles:
				if g.room_val[t] != 0:
					used += 1
			d["bar"] = [float(used) / tiles.size(), Color("9b6bf2"), "%d / %d beds taken" % [used, tiles.size()]]
			var all_beds := tiles_of(g, f, Defs.Room.LAIR).size()
			var staff := recruits(st, f).size()
			var no_bed := bedless(st, f)
			if no_bed > 0:
				lines.append(["bed_full", "%d staff have no bed: they sleep on the floor and sulk" % no_bed, UiTheme.BAD])
			var room_left := mini(all_beds, Defs.MAX_RECRUITS) - staff
			if room_left > 0:
				lines.append(["portal", "Room for %d more recruits (1 per Lair tile)" % room_left])
			else:
				lines.append(["portal", "Lair full: no new recruits until you build more Lair tiles", UiTheme.BAD])
			d["body"] = "Every Lair tile is one bed, and one recruit the portal will let in."
		Defs.Room.BREAK_ROOM:
			var snacks := 0
			for t in tiles:
				snacks += g.room_val[t]
			var cap := tiles.size() * Defs.SNACKS_PER_TILE
			d["bar"] = [float(snacks) / maxf(1, cap), Color("2fc7a8"), "%d / %d snacks" % [snacks, cap]]
			var eating := 0
			for c in here:
				if c.state == Defs.CState.EAT:
					eating += 1
			lines.append(["staff", "Snacking now: %d (one per tile)" % eating])
			var hungry := 0
			for c in recruits(st, f):
				if c.food < Defs.FOOD_LOW:
					hungry += 1
			if hungry > 0:
				lines.append(["no_snacks", "%d staff are hungry" % hungry, UiTheme.BAD if snacks == 0 else UiTheme.INK])
			if snacks == 0:
				lines.append(["no_snacks", "Out of snacks! Machines restock 1 per tile every %d s" % (Defs.SNACK_RESTOCK_TICKS / Defs.TICK_RATE), UiTheme.BAD])
			d["body"] = "Each tile is a vending machine with %d snacks; it restocks slowly. Bigger rooms feed more staff." % Defs.SNACKS_PER_TILE
		Defs.Room.TREASURY:
			var cap := Defs.HEART_GOLD_CAPACITY + tiles_of(g, f, Defs.Room.TREASURY).size() * Defs.TREASURY_TILE_CAPACITY
			var gold := me.gold if me else 0
			d["bar"] = [float(gold) / maxf(1, cap), UiTheme.GOLD, "%s / %s gold" % [UiTheme.num(gold), UiTheme.num(cap)]]
			lines.append(["gold", "This room stores %s gold" % UiTheme.num(tiles.size() * Defs.TREASURY_TILE_CAPACITY)])
			if gold >= cap:
				lines.append(["warning", "Full! Imps can't bring more gold home", UiTheme.BAD])
			d["body"] = "Every tile stores %s gold; the Boss's desk holds %s." % [UiTheme.num(Defs.TREASURY_TILE_CAPACITY), UiTheme.num(Defs.HEART_GOLD_CAPACITY)]
		Defs.Room.LIBRARY:
			var research := me.research if me else 0
			var next := -1
			for s: int in Defs.SPELL_PROPS:
				if not st.arsenal.is_unlocked(f, s) and (next < 0 or int(Defs.spell_prop(s, "research")) < int(Defs.spell_prop(next, "research"))):
					next = s
			if next >= 0:
				var need := int(Defs.spell_prop(next, "research"))
				d["bar"] = [float(research) / need, Color("5b8ff0"), "%d / %d research" % [research, need]]
				lines.append(["research", "Next spell: " + UiCatalog.spell_name(next)])
			else:
				lines.append(["research", "Every spell is unlocked (%d research)" % research])
			_workers(lines, here, "researching")
			d["body"] = "Succubi file paperwork here. Research unlocks new spells."
		Defs.Room.WORKSHOP:
			var craft := me.craft if me else 0
			var queue: Array = []
			for q: Vector2i in st.arsenal.traps:
				var rec: Dictionary = st.arsenal.traps[q]
				if int(rec["f"]) == f and int(rec["s"]) == Defs.TrapState.BLUEPRINT:
					queue.append(rec)
			queue.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["n"]) < int(b["n"]))
			if queue.is_empty():
				lines.append(["craft", "Nothing on order: order traps and doors on the Traps tab"])
				lines.append(["craft", "Crafting points banked: %d" % craft])
			else:
				var kind := int(queue[0]["k"])
				var cost := int(Defs.trap_prop(kind, "craft"))
				d["bar"] = [float(craft) / cost, Color("f39a2c"), "%d / %d crafting" % [mini(craft, cost), cost]]
				lines.append([UiCatalog.trap_icon(kind), "Next: " + UiCatalog.trap_name(kind)])
				if queue.size() > 1:
					lines.append(["craft", "%d more on order" % (queue.size() - 1)])
			_workers(lines, here, "crafting")
			if not _has_kind(recruits(st, f), Defs.Creature.TROLL):
				lines.append(["staff", "No Union Rep Troll on staff: nobody crafts", UiTheme.BAD])
			d["body"] = "Trolls turn work into crafting points; each order is built when there are enough."
		Defs.Room.TRAINING:
			var names: Array[String] = []
			for c in here:
				if c.state == Defs.CState.TRAIN:
					names.append("%s Lv %d" % [Defs.creature_prop(c.kind, "name"), c.level])
			if names.is_empty():
				lines.append(["staff", "Nobody is training right now"])
			else:
				lines.append(["staff", "Training: " + ", ".join(names.slice(0, 4)) + (" +%d" % (names.size() - 4) if names.size() > 4 else "")])
			d["body"] = "Staff with free time punch dummies here for experience. Higher levels hit harder and last longer."
		Defs.Room.HR_OFFICE, Defs.Room.RECYCLING, Defs.Room.CONFERENCE, Defs.Room.SERVER:
			_office_room(client, d, room, tiles, here)
	return d


static func _workers(lines: Array, here: Array[Creature], verb: String) -> void:
	var n := 0
	for c in here:
		if c.state == Defs.CState.WORK:
			n += 1
	lines.append(["staff", "%d %s here now" % [n, verb]])


static func _has_kind(list: Array[Creature], kind: int) -> bool:
	for c in list:
		if c.kind == kind:
			return true
	return false


static func _portal(client: Client, d: Dictionary, owner: int) -> Dictionary:
	var st := client.state
	var f := client.faction
	d["title"] = "Portal"
	d["icon"] = UiTheme.icon("portal")
	d["body"] = "Recruits arrive here when your rooms attract them. Every Lair tile is room for one more."
	var lines: Array = d["lines"]
	if owner != f:
		d["sub"] = "Unclaimed" if owner < 0 else st.factions[owner].display_name
		if owner < 0:
			lines.append(["imp", "Dig to it: imps claim it with the floor around it"])
		return d
	d["sub"] = "Recruitment"
	if st.drama:
		lines.append(["drama_fired", "Drop staff here to fire them (HR asks first)"])  # QA
	var why := recruit_block(client)
	if why != "":
		lines.append(["warning", why, UiTheme.BAD])
	else:
		var secs := maxi(0, ceili((next_recruit_tick(client) - st.tick) / float(Defs.TICK_RATE)))
		lines.append(["clock", "Next recruit in %d s" % secs])
	var kinds := attracted(client)
	if not kinds.is_empty():
		var names: Array[String] = []
		for k in kinds:
			names.append(String(Defs.creature_prop(k, "name")))
		lines.append(["staff", "Could come: " + ", ".join(names)])
	var missing := missing_rooms(client)
	if not missing.is_empty():
		lines.append(["room_lair", missing[0]])
	return d


static func _boss(client: Client, d: Dictionary, owner: int) -> Dictionary:
	var st := client.state
	d["title"] = "The Boss"
	d["icon"] = UiTheme.icon("boss")
	if owner < 0 or owner >= st.factions.size():
		return d
	var fac := st.factions[owner]
	d["sub"] = "Your CEO" if owner == client.faction else fac.display_name + "'s CEO"
	var frac := float(fac.heart_hp) / Defs.HEART_HP
	d["bar"] = [frac, Color("e0483b"), "%s / %s HP" % [UiTheme.num(fac.heart_hp), UiTheme.num(Defs.HEART_HP)]]
	var lines: Array = d["lines"]
	if owner == client.faction:
		lines.append(["heart", "Mends %d HP a second after %d s without a hit" % [Defs.HEART_REGEN_PER_SEC, Defs.HEART_REGEN_DELAY_TICKS / Defs.TICK_RATE]])
		lines.append(["gold", "His desk drawers hold %s gold" % UiTheme.num(Defs.HEART_GOLD_CAPACITY)])
		d["body"] = "Asleep at his desk. If heroes or rival staff beat him down to 0, your branch is closed. Keep fighters nearby, and drop them here when he is attacked."
	else:
		d["body"] = "Their CEO. Drop your fighters near this branch to raid it; beat him to 0 HP and the branch closes."
	return d


## When the portal tries next (SIM's Faction.next_recruit_tick when it has one).
static func next_recruit_tick(client: Client) -> int:
	var me := client.my_faction()
	var v: Variant = me.get("next_recruit_tick") if me else null
	if v != null and int(v) >= 0:
		return int(v)
	var t := client.state.tick
	var phase := Defs.PORTAL_INTERVAL_TICKS / 2
	var n := t - t % Defs.PORTAL_INTERVAL_TICKS + phase
	return n if n > t else n + Defs.PORTAL_INTERVAL_TICKS


## Why nobody comes through the portal ("" when someone will). Prefers SIM's own reason.
static func recruit_block(client: Client) -> String:
	var me := client.my_faction()
	if not me:
		return ""
	var v: Variant = me.get("recruit_block")
	if v != null and v is String:
		return v
	var st := client.state
	var lair := tiles_of(st.grid, client.faction, Defs.Room.LAIR).size()
	var staff := recruits(st, client.faction).size()
	if lair == 0:
		return "Nobody joins a branch without a Lair. Build one!"
	if staff >= Defs.MAX_RECRUITS:
		return "Head office caps a branch at %d staff." % Defs.MAX_RECRUITS
	if staff >= lair:
		return "Lair full (%d beds, %d staff): build more Lair tiles." % [lair, staff]
	if attracted(client).is_empty():
		return "Nobody is interested yet: build the rooms they want."
	return ""


## Creature kinds your rooms attract now.
static func attracted(client: Client) -> Array[int]:
	var out: Array[int] = []
	var g := client.state.grid
	for kind: int in Defs.CREATURE_PROPS:
		var attract: Dictionary = Defs.creature_prop(kind, "attract")
		if attract.is_empty() or Defs.is_hero(kind):
			continue
		var ok := true
		for room: int in attract:
			if tiles_of(g, client.faction, room).size() < int(attract[room]):
				ok = false
		if ok:
			out.append(kind)
	return out


## What to build to attract the kinds that don't come yet ("Troll: needs a Workshop").
static func missing_rooms(client: Client) -> Array[String]:
	var out: Array[String] = []
	var g := client.state.grid
	for kind: int in Defs.CREATURE_PROPS:
		var attract: Dictionary = Defs.creature_prop(kind, "attract")
		if attract.is_empty() or Defs.is_hero(kind):
			continue
		var need: Array[String] = []
		for room: int in attract:
			var have := tiles_of(g, client.faction, room).size()
			if have < int(attract[room]):
				need.append(UiCatalog.room_name(room) + ("" if int(attract[room]) <= 1 else " of %d tiles" % attract[room]))
		if not need.is_empty():
			out.append("%s needs a %s" % [Defs.creature_prop(kind, "name"), " and a ".join(need)])
	return out


# --- Rooms part: HR Office, Shredding & Recycling, Conference Room, Server Room ------------

static func _office_room(client: Client, d: Dictionary, room: int, tiles: Array[int], here: Array[Creature]) -> void:
	var st := client.state
	var g := st.grid
	var f := client.faction
	var lines: Array = d["lines"]
	match room:
		Defs.Room.HR_OFFICE:
			var used := 0
			for t in tiles:
				if g.room_val[t] != 0:
					used += 1
			d["bar"] = [float(used) / tiles.size(), Color("ee72b2"), "%d / %d booths occupied" % [used, tiles.size()]]
			var shown := 0
			for t in tiles:
				var v := st.get_creature(g.room_val[t])
				if not v or v.state != Defs.CState.DOWN or g.idx(v.tile) != t or shown >= 4:
					continue
				shown += 1
				if Defs.is_hero(v.kind):
					lines.append(["soul", "%s: exit interview, +%d souls/s" % [Defs.creature_title(v.kind), Defs.hr_interview_souls(v.kind)]])
				else:
					var who := st.factions[v.faction].display_name if v.faction >= 0 and v.faction < st.factions.size() else "?"
					lines.append(["staff", "%s from %s: onboarding" % [Defs.creature_title(v.kind), who]])
			if used == 0:
				lines.append(["imp", "Imps bring knocked-out rivals and auditors here"])
			lines.append(["clock", "Rivals sign in %d s here (Lair: %d s); auditors pay souls for %d s" % [
				Defs.HR_ONBOARD_TICKS / Defs.TICK_RATE, Defs.HEADHUNT_TICKS / Defs.TICK_RATE, Defs.HR_INTERVIEW_TICKS / Defs.TICK_RATE]])
			d["body"] = "One booth per tile. With a free booth, beaten auditors go down instead of vanishing."
		Defs.Room.RECYCLING:
			var waiting := 0
			for id: int in st.remains:
				if int(st.remains[id]["by"]) < 0:
					waiting += 1
			lines.append(["soul", "+%d souls a body (auditors +%d)" % [Defs.RECYCLE_SOULS, Defs.RECYCLE_HERO_SOULS]])
			lines.append(["staff", "Temp Worker chance: %d%% a body (bigger plants: more)" % roundi(100.0 * Defs.recycle_temp_chance(
				tiles_of(g, f, Defs.Room.RECYCLING).size()))])
			lines.append(["imp", "%d remains waiting to be collected" % waiting if waiting != 1 else "1 body waiting to be collected"])
			d["body"] = "Imps haul the remains of the fallen here, friend or foe. Remains crumble after %d s." % [
				Defs.REMAINS_TICKS / Defs.TICK_RATE]
		Defs.Room.CONFERENCE:
			var t := st.tick
			if RoomRules.meeting_on(t):
				var left := Defs.MEETING_EVERY_TICKS - posmod(t, Defs.MEETING_EVERY_TICKS)
				d["bar"] = [float(left) / Defs.CONF_MEETING_TICKS, Color("d9a566"), "Meeting in progress: %d s left" % ceili(left / float(Defs.TICK_RATE))]
			else:
				var wait := RoomRules.ticks_to_meeting(t)
				var gap := Defs.MEETING_EVERY_TICKS - Defs.CONF_MEETING_TICKS
				d["bar"] = [1.0 - float(wait) / gap, Color("8a7a66"), "Next meeting in %d s" % ceili(wait / float(Defs.TICK_RATE))]
			var sitting := 0
			for c in here:
				if c.state == Defs.CState.IDLE and c.target.x >= 0:
					sitting += 1
			lines.append(["staff", "In the meeting: %d (one seat per tile)" % sitting])
			lines.append(["heart", "Staff below %d mood attend: +%.1f mood/s, no work" % [Defs.MEETING_MOOD, Defs.MEETING_MOOD_PER_SEC]])
			lines.append(["spell_rally", "A Rally Flag counts as a meeting: +%d mood for fighters" % int(Defs.RALLY_MEETING_MOOD)])
			d["body"] = "Meetings lift morale. Productivity is not on the agenda."
		Defs.Room.SERVER:
			var racks := tiles_of(g, f, Defs.Room.SERVER)
			var burning := 0
			for t in racks:
				if g.room_val[t] == 1:
					burning += 1
			var cooled := RoomRules.server_cooled(st, f)
			var hot := racks.size() > cooled
			d["bar"] = [minf(1.0, float(racks.size()) / cooled), UiTheme.BAD if hot else Color("4ce6ff"),
				("%d racks, cooling for %d: running hot" if hot else "%d racks, cooling for %d") % [racks.size(), cooled]]
			var per_min := roundi((racks.size() - burning) * Defs.SERVER_OUTPUT * 60.0)
			lines.append(["research", "+%d research and +%d crafting a minute" % [per_min, per_min]])
			if burning > 0:
				lines.append(["warning", "%d rack%s on fire! Imps are on it" % [burning, "s" if burning > 1 else ""], UiTheme.BAD])
			if hot:
				lines.append(["warning", "Overheating: fires break out. Hire IT Support (+%d racks each) or sell racks" % \
					Defs.SERVER_COOLED_PER_IT, UiTheme.BAD])
			d["body"] = "Every rack makes research and crafting points. %d run cool without IT Support." % Defs.SERVER_COOLED
	var kind := Defs.room_recruit(room)
	if kind >= 0:
		lines.append(["portal", "Attracts: " + Defs.creature_title(kind)])


# --- Fog of war and points of interest (Explore.describe as a room card) ----------------------

## Does tile p get a card of its own: uncharted, a point of interest or an abandoned office?
static func has_poi_card(client: Client, p: Vector2i) -> bool:
	var st := client.state
	var g := st.grid
	if not g.in_bounds(p):
		return false
	var i := g.idx(p)
	return not Explore.known(st, client.faction, i) or Explore.is_poi_kind(g.kind[i]) or Explore.is_ruin(g, i)


## The card for an uncharted tile, a point of interest or an abandoned office ({} otherwise).
static func describe_poi(client: Client, p: Vector2i) -> Dictionary:
	if not has_poi_card(client, p):
		return {}
	var st := client.state
	var g := st.grid
	var i := g.idx(p)
	var e := Explore.describe(st, client.faction, p)
	if e.is_empty():
		return {}
	var d := {"tile": p, "room": Defs.Room.NONE, "mine": false, "lines": [], "bar": [], "poi": true,
		"title": e.get("title", ""), "icon": UiTheme.icon(String(e.get("icon", "poi_unknown"))),
		"body": e.get("text", ""), "sub": "Point of interest"}
	var lines: Array = d["lines"]
	if not Explore.known(st, client.faction, i):
		d["sub"] = "Fog of war"
		d["body"] = ""
		lines.append(["poi_unknown", e.get("text", ""), UiTheme.MUTED])
		if Explore.can_dig(st, client.faction, i):
			lines.append(["dig", "Close enough to charted ground: you can still mark it for digging"])
		return d
	match g.kind[i]:
		Defs.Tile.GEM:
			lines.append(["gold", "%d gold per pickaxe hit, forever" % Defs.GEM_GOLD_PER_HIT, UiTheme.GOOD])
		Defs.Tile.VENT:
			var o := g.owner[i] - 1
			if o == client.faction:
				d["sub"] = "Yours"
			lines.append(["soul", "+%.0f soul a second to its owner" % Defs.VENT_SOULS_PER_SEC, UiTheme.GOOD])
		Defs.Tile.OUTPOST:
			d["sub"] = "Heavenly property"
	if Explore.is_ruin(g, i):
		d["sub"] = "%d tiles  ·  nobody's" % region(g, p).size()
	return d


## Do tiles a and b show the same card (the same room, or both in the same uncharted fog)?
static func same_card(client: Client, a: Vector2i, b: Vector2i) -> bool:
	var g := client.state.grid
	if not g.in_bounds(a) or not g.in_bounds(b):
		return false
	if region(g, a).has(g.idx(b)):
		return true
	var da := describe_poi(client, a)
	return not da.is_empty() and da.get("title") == describe_poi(client, b).get("title", "")
