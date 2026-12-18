class_name JsonUtil
extends RefCounted
## Typed readers and writers for the JSON-safe save dictionaries (architecture.md 9).
## JSON.parse_string turns every number into a float, so ints are rounded back here.
## 64-bit values (seeds, random-stream states) do not fit a float: they are stored as strings.

static func get_int(d: Dictionary, key: String, def: int = 0) -> int:
	var v: Variant = d.get(key, def)
	if v is int:
		var i: int = v
		return i
	if v is float:
		var f: float = v
		return roundi(f)
	return def


static func get_float(d: Dictionary, key: String, def: float = 0.0) -> float:
	var v: Variant = d.get(key, def)
	if v is float:
		var f: float = v
		return f
	if v is int:
		var i: int = v
		return float(i)
	return def


static func get_bool(d: Dictionary, key: String, def: bool = false) -> bool:
	var v: Variant = d.get(key, def)
	if v is bool:
		var b: bool = v
		return b
	return def


static func get_string(d: Dictionary, key: String, def: String = "") -> String:
	var v: Variant = d.get(key, def)
	if v is String or v is StringName:
		return str(v)
	return def


static func get_sname(d: Dictionary, key: String) -> StringName:
	return StringName(get_string(d, key))


static func get_dict(d: Dictionary, key: String) -> Dictionary:
	var v: Variant = d.get(key, {})
	if v is Dictionary:
		var out: Dictionary = v
		return out
	return {}


static func get_array(d: Dictionary, key: String) -> Array:
	var v: Variant = d.get(key, [])
	if v is Array:
		var out: Array = v
		return out
	return []


static func get_vec3(d: Dictionary, key: String) -> Vector3:
	return to_vec3(d.get(key, []))


static func to_vec3(v: Variant) -> Vector3:
	if v is Array:
		var a: Array = v
		if a.size() == 3:
			return Vector3(to_float(a[0]), to_float(a[1]), to_float(a[2]))
	return Vector3.ZERO


static func from_vec3(v: Vector3) -> Array:
	return [v.x, v.y, v.z]


static func to_float(v: Variant) -> float:
	if v is float:
		var f: float = v
		return f
	if v is int:
		var i: int = v
		return float(i)
	return 0.0


static func to_int(v: Variant) -> int:
	if v is int:
		var i: int = v
		return i
	if v is float:
		var f: float = v
		return roundi(f)
	return 0


## 64-bit integer stored as a decimal string.
static func big_to_json(v: int) -> String:
	return str(v)


static func big_from_json(v: Variant, def: int = 0) -> int:
	if v is String:
		var s: String = v
		if s.is_valid_int():
			return s.to_int()
	elif v is int or v is float:
		return to_int(v)
	return def


static func names_to_array(a: Array[StringName]) -> Array:
	var out: Array = []
	for n: StringName in a:
		out.append(String(n))
	return out


static func names_from_array(a: Array) -> Array[StringName]:
	var out: Array[StringName] = []
	for v: Variant in a:
		out.append(StringName(str(v)))
	return out


static func int_dict_to_json(d: Dictionary[StringName, int]) -> Dictionary:
	var out: Dictionary = {}
	for k: StringName in d:
		out[String(k)] = d[k]
	return out


static func int_dict_from_json(d: Dictionary) -> Dictionary[StringName, int]:
	var out: Dictionary[StringName, int] = {}
	for k: Variant in d:
		out[StringName(str(k))] = to_int(d[k])
	return out
