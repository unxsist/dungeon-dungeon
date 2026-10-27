class_name RoomFloors
extends RefCounted
## Room floor materials: one procedural look per room type (shaders/room_floor_style.gdshader)
## with a trim along the room outline. TerrainView asks for these.

## room -> [style, color_a, color_b, trim, glow]
const SPECS := {
	Defs.Room.TREASURY: [0, Color(0.96, 0.7, 0.2), Color(0.62, 0.2, 0.1), Color(0.36, 0.08, 0.06), Color(1.0, 0.8, 0.3)],
	Defs.Room.LAIR: [1, Color(0.4, 0.18, 0.58), Color(0.62, 0.38, 0.82), Color(0.22, 0.1, 0.3), Color(0.8, 0.5, 1.0)],
	Defs.Room.BREAK_ROOM: [2, Color(0.92, 0.9, 0.82), Color(0.15, 0.6, 0.55), Color(0.1, 0.32, 0.3), Color(0.3, 1.0, 0.85)],
	Defs.Room.LIBRARY: [3, Color(0.6, 0.35, 0.17), Color(0.36, 0.19, 0.09), Color(0.13, 0.17, 0.4), Color(0.55, 0.7, 1.0)],
	Defs.Room.WORKSHOP: [4, Color(0.6, 0.6, 0.62), Color(0.44, 0.42, 0.44), Color(1.0, 0.75, 0.1), Color(1.0, 0.55, 0.15)],
}
## The Training Room (another part adds it to Defs.Room): blue and grey foam mats.
const TRAINING_SPEC := [5, Color(0.2, 0.38, 0.75), Color(0.32, 0.34, 0.42), Color(0.75, 0.12, 0.1), Color(1.0, 0.4, 0.3)]

## The rooms part's rooms: pink office carpet tiles (HR), green epoxy (Recycling), hotel
## conference carpet (Conference) and a raised access floor with glowing seams (Server).
const OFFICE_SPECS := {
	Defs.Room.HR_OFFICE: [6, Color(0.9, 0.55, 0.68), Color(0.55, 0.25, 0.42), Color(0.3, 0.1, 0.24), Color(1.0, 0.55, 0.8)],
	Defs.Room.RECYCLING: [7, Color(0.36, 0.55, 0.3), Color(0.85, 0.9, 0.75), Color(0.95, 0.75, 0.1), Color(0.6, 1.0, 0.3)],
	Defs.Room.CONFERENCE: [8, Color(0.55, 0.22, 0.2), Color(0.18, 0.32, 0.36), Color(0.25, 0.14, 0.08), Color(0.95, 0.75, 0.4)],
	Defs.Room.SERVER: [9, Color(0.5, 0.53, 0.58), Color(0.38, 0.4, 0.45), Color(0.08, 0.12, 0.16), Color(0.3, 0.9, 1.0)],
}

static var _cache: Dictionary = {}


static func spec(room: int) -> Array:
	if SPECS.has(room):
		return SPECS[room]
	if room == Defs.Room.get("TRAINING", -1):
		return TRAINING_SPEC
	if OFFICE_SPECS.has(room):
		return OFFICE_SPECS[room]
	return SPECS[Defs.Room.TREASURY]


static func material(room: int) -> ShaderMaterial:
	var s := spec(room)
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/room_floor_style.gdshader")
	m.set_shader_parameter("style", s[0])
	m.set_shader_parameter("color_a", s[1])
	m.set_shader_parameter("color_b", s[2])
	m.set_shader_parameter("trim_color", s[3])
	m.set_shader_parameter("glow_color", s[4])
	return m
