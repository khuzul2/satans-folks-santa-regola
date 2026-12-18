class_name LightBlend
extends RefCounted
## Pure helpers of the light system (no nodes): sampling the day's keys and blending LightKeys.
## Keys hold a plateau (hour +- hold) and blend with smoothstep between plateaus, so the light has
## no jump anywhere and no slope change at the plateau edges.

const DAY: float = 24.0

# Properties that are never blended (identity of the key).
const SKIP: Array[StringName] = [&"id", &"hour", &"hold"]

static var _props: Array[Dictionary] = []


static func _blend_props() -> Array[Dictionary]:
	if _props.is_empty():
		for p: Dictionary in LightKey.new().get_property_list():
			var usage: int = p["usage"]
			var pname: StringName = p["name"]
			if (usage & PROPERTY_USAGE_SCRIPT_VARIABLE) == 0 or SKIP.has(pname):
				continue
			_props.append(p)
	return _props


## a * (1 - t) + b * t for every float and Color field.
static func lerp_keys(a: LightKey, b: LightKey, t: float) -> LightKey:
	var out: LightKey = LightKey.new()
	for p: Dictionary in _blend_props():
		var pname: StringName = p["name"]
		var va: Variant = a.get(pname)
		var vb: Variant = b.get(pname)
		if va is float:
			var fa: float = va
			var fb: float = vb
			out.set(pname, lerpf(fa, fb, t))
		elif va is Color:
			var ca: Color = va
			var cb: Color = vb
			out.set(pname, ca.lerp(cb, t))
		else:
			out.set(pname, va)
	return out


## Keys must be sorted by hour. Returns the blended key at `hour` (0-24).
static func sample(keys: Array[LightKey], hour: float) -> LightKey:
	var n: int = keys.size()
	var h: float = fposmod(hour, DAY)
	if n == 1:
		return keys[0]
	# Inside a plateau (also the one that wraps past midnight, hence the +-24 copies).
	for i: int in range(n):
		var k: LightKey = keys[i]
		for shift: float in [-DAY, 0.0, DAY]:
			if absf(h - (k.hour + shift)) <= k.hold:
				return k
	# Between the end of a plateau and the start of the next.
	for i: int in range(n):
		var a: LightKey = keys[i]
		var b: LightKey = keys[(i + 1) % n]
		var a_end: float = a.hour + a.hold
		var b_start: float = b.hour - b.hold + (DAY if i == n - 1 else 0.0)
		for shift: float in [0.0, DAY]:
			var hs: float = h + shift
			if hs >= a_end and hs <= b_start:
				var span: float = maxf(b_start - a_end, 0.0001)
				var u: float = clampf((hs - a_end) / span, 0.0, 1.0)
				return lerp_keys(a, b, u * u * (3.0 - 2.0 * u))
	return keys[0]


static func sort_keys(keys: Array[LightKey]) -> void:
	keys.sort_custom(func(x: LightKey, y: LightKey) -> bool: return x.hour < y.hour)


## Sun/moon direction towards the body for a path from rise to set (hours may run past 24 for the moon).
## Returns Vector3 (azimuth_deg, elevation_deg, 0).
static func path_angles(hour: float, rise: float, set_hour: float, az_rise: float, az_set: float,
		el_max: float, el_min: float) -> Vector2:
	var h: float = hour
	if h < rise - 12.0:
		h += DAY
	var u: float = clampf((h - rise) / maxf(set_hour - rise, 0.0001), 0.0, 1.0)
	var el: float = maxf(el_max * sin(PI * u), el_min)
	return Vector2(lerpf(az_rise, az_set, u), el)


## Unit vector from the ground towards a body at compass azimuth (0 = north = -Z) and elevation.
static func direction(az_deg: float, el_deg: float) -> Vector3:
	var az: float = deg_to_rad(az_deg)
	var el: float = deg_to_rad(el_deg)
	return Vector3(sin(az) * cos(el), sin(el), -cos(az) * cos(el))
