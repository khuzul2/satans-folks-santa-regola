class_name CritterRules
extends RefCounted
## The pure rules of the village's birds (VillageRavens, VillageHens): hours, room, head turning, flights. Metres, seconds, radians.


## Whether `hour` lies in the span from `from_h` to `till_h`, round midnight.
static func between(hour: float, from_h: float, till_h: float) -> bool:
	return fposmod(hour - from_h, 24.0) < fposmod(till_h - from_h, 24.0)


## Whether nobody of `claims` but number `but` is within `min_m` of `at`. An unused claim is Vector3.INF.
static func has_room(at: Vector3, claims: PackedVector3Array, but: int, min_m: float) -> bool:
	var near: float = min_m * min_m
	for i: int in range(claims.size()):
		if i != but and claims[i].distance_squared_to(at) < near:
			return false
	return true


## The heading (yaw, 0 = -Z) from `from` towards `to`.
static func yaw_to(from: Vector3, to: Vector3) -> float:
	return atan2(from.x - to.x, from.z - to.z)


static func forward(yaw: float) -> Vector3:
	return Vector3(-sin(yaw), 0.0, -cos(yaw))


## Where a head at `eye` of a body heading `body_yaw` must turn to see `target`: x yaw off the body (left is positive),
## y pitch (up is positive).
static func look_angles(eye: Vector3, body_yaw: float, target: Vector3) -> Vector2:
	var to: Vector3 = target - eye
	return Vector2(angle_difference(body_yaw, yaw_to(eye, target)), atan2(to.y, Vector2(to.x, to.z).length()))


## ...held to what a neck can do: `side` either way, `down` below, `up` above (all positive).
static func clamp_look(look: Vector2, side: float, down: float, up: float) -> Vector2:
	return Vector2(clampf(look.x, -side, side), clampf(look.y, -down, up))


## A scare passes on: the tick at which the next one goes up, not the same tick as any in `taken` (-1: none), at least
## `from` ticks after `now`.
static func scare_tick(now: int, from: int, taken: PackedInt32Array) -> int:
	var tick: int = now + from
	while taken.has(tick):
		tick += 1
	return tick


## Heights along a way, sampled every `step` metres: from `start_y` it climbs, keeps to `cruise` and comes down to `end_y`,
## never below `need`, without corners over `window` samples either side. `out` gets need.size() values.
static func flight_heights(need: PackedFloat32Array, start_y: float, end_y: float, step: float, cruise: float, climb: float,
		sink: float, window: int, ramp_m: float, out: PackedFloat32Array) -> void:
	var n: int = need.size()
	out.resize(n)
	if n < 2:
		return
	var length: float = step * float(n - 1)
	var raw: PackedFloat32Array = PackedFloat32Array()
	raw.resize(n)
	for i: int in range(n):
		var s: float = step * float(i)
		raw[i] = maxf(need[i], minf(cruise, minf(start_y + climb * s, end_y + sink * (length - s))))
	var wide: PackedFloat32Array = PackedFloat32Array()
	wide.resize(n)
	for i: int in range(n):
		var most: float = raw[i]
		for k: int in range(maxi(i - window, 0), mini(i + window + 1, n)):
			most = maxf(most, raw[k])
		wide[i] = most
	for i: int in range(n):
		var sum: float = 0.0
		var from: int = maxi(i - window, 0)
		var to: int = mini(i + window + 1, n)
		for k: int in range(from, to):
			sum += wide[k]
		var y: float = sum / float(to - from)
		var s: float = step * float(i)
		y = lerpf(start_y, y, smoothstep(0.0, ramp_m, s))
		y = lerpf(end_y, y, smoothstep(0.0, ramp_m, length - s))
		out[i] = maxf(y, need[i])
	out[0] = start_y
	out[n - 1] = end_y


## The way flown while coming in to land: the metres still to go `t` seconds into the landing, feet meeting the perch at
## `touch_s`, `from_m` away at the start.
static func landing_left(t: float, touch_s: float, from_m: float) -> float:
	var share: float = 1.0 - clampf(t / touch_s, 0.0, 1.0)
	return from_m * share * share


## How far a body leans into a turn of `yaw_rate` rad/s at `speed` m/s, at most `most`.
static func bank(speed: float, yaw_rate: float, most: float) -> float:
	return clampf(atan(speed * yaw_rate / 9.8), -most, most)
