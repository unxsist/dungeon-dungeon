class_name SaveCodec
extends RefCounted
## Generic save/load of host-only simulation objects (CreatureAI, HeroAI, KeeperAI, ...).
##
## dump() reads every script variable of an object into a var_to_bytes-safe tree; restore()
## writes it back into a freshly built object of the same class. New fields added later are
## saved automatically, so hidden state cannot be forgotten. Rules:
##  - Creature references become {"__creature": id} and are looked up again on restore (a
##    creature that is gone comes back as null);
##  - a RandomNumberGenerator keeps its seed and state;
##  - any other object (back references such as sim, state, ai) is skipped: the owner wires
##    those up when it is constructed;
##  - typed arrays and dictionaries stay typed (except arrays of objects); dictionaries keep
##    their insertion order, which the simulation's iteration order depends on.

const CREATURE := "__creature"
const RNG := "__rng"


## Every script variable of obj except the names in skip and object back references.
static func dump(obj: Object, skip: Array = []) -> Dictionary:
	var out := {}
	for p: Dictionary in obj.get_script().get_script_property_list():
		if not (int(p["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE):
			continue
		var n: String = p["name"]
		if n in skip:
			continue
		var v: Variant = obj.get(n)
		if v is Object and not _codable(v):
			continue
		out[n] = encode(v)
	return out


## Write a dump() back. Fields missing from the save (older files) keep their constructed
## values; typed arrays are refilled in place so they keep their element type.
static func restore(obj: Object, d: Dictionary, state: GameState, skip: Array = []) -> void:
	var names := {}
	for p: Dictionary in obj.get_script().get_script_property_list():
		if int(p["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE:
			names[p["name"]] = true
	for n: String in d:
		if n in skip or not names.has(n):
			continue
		var v: Variant = decode(d[n], state)
		var cur: Variant = obj.get(n)
		if cur is Array and v is Array and (cur as Array).is_typed():
			(cur as Array).assign(v)
		elif cur is Dictionary and v is Dictionary and (cur as Dictionary).is_typed():
			(cur as Dictionary).assign(v)
		elif cur is RandomNumberGenerator and v is RandomNumberGenerator:
			(cur as RandomNumberGenerator).seed = (v as RandomNumberGenerator).seed
			(cur as RandomNumberGenerator).state = (v as RandomNumberGenerator).state
		else:
			obj.set(n, v)


static func _codable(v: Object) -> bool:
	return v == null or v is Creature or v is RandomNumberGenerator


static func encode(v: Variant) -> Variant:
	match typeof(v):
		TYPE_OBJECT:
			if v == null:
				return null
			if v is Creature:
				return {CREATURE: (v as Creature).id}
			if v is RandomNumberGenerator:
				return {RNG: [(v as RandomNumberGenerator).seed, (v as RandomNumberGenerator).state]}
			push_error("SaveCodec: can't save a %s" % (v as Object).get_class())
			return null
		TYPE_ARRAY:
			var a: Array = v
			var out := _same_array_type(a)
			for e: Variant in a:
				out.append(encode(e))
			return out
		TYPE_DICTIONARY:
			var d: Dictionary = v
			var out := _same_dict_type(d)
			for k: Variant in d:
				out[encode(k)] = encode(d[k])
			return out
		TYPE_PACKED_BYTE_ARRAY, TYPE_PACKED_INT32_ARRAY, TYPE_PACKED_INT64_ARRAY, TYPE_PACKED_FLOAT32_ARRAY, \
				TYPE_PACKED_FLOAT64_ARRAY, TYPE_PACKED_STRING_ARRAY, TYPE_PACKED_VECTOR2_ARRAY, \
				TYPE_PACKED_VECTOR3_ARRAY, TYPE_PACKED_COLOR_ARRAY, TYPE_PACKED_VECTOR4_ARRAY:
			return v.duplicate()
	return v


static func decode(v: Variant, state: GameState) -> Variant:
	match typeof(v):
		TYPE_ARRAY:
			var a: Array = v
			var out := _same_array_type(a)
			for e: Variant in a:
				out.append(decode(e, state))
			return out
		TYPE_DICTIONARY:
			var d: Dictionary = v
			if d.size() == 1 and not d.is_typed():
				if d.has(CREATURE):
					return state.creatures.get(int(d[CREATURE])) if state else null
				if d.has(RNG):
					var r := RandomNumberGenerator.new()
					r.seed = int(d[RNG][0])
					r.state = int(d[RNG][1])
					return r
			var out := _same_dict_type(d)
			for k: Variant in d:
				out[decode(k, state)] = decode(d[k], state)
			return out
	return v


## An empty array with a's element type (untyped for arrays of objects: they hold markers).
static func _same_array_type(a: Array) -> Array:
	if not a.is_typed() or a.get_typed_builtin() == TYPE_OBJECT:
		return []
	return Array([], a.get_typed_builtin(), &"", null)


static func _same_dict_type(d: Dictionary) -> Dictionary:
	if not d.is_typed() or d.get_typed_key_builtin() == TYPE_OBJECT or d.get_typed_value_builtin() == TYPE_OBJECT:
		return {}
	return Dictionary({}, d.get_typed_key_builtin(), &"", null, d.get_typed_value_builtin(), &"", null)
