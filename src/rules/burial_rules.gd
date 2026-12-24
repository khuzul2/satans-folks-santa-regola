class_name BurialRules
extends RefCounted
## LOOK-5: a burial in the churchyard the morning after the player has killed a person. Pure rules: which deaths count, when
## the burial is, who stands where and in which pose (the same for the same save and morning), how many crosses stand, and
## how far a mourner turns the head.

enum Kind { NONE, OTHER, VILLAGER }

const START_HOUR: float = 6.5
const END_HOUR: float = 9.5
const MAX_CROSSES: int = 6

const VILLAGER_ID: StringName = &"en_villager"
## Living people who are not villagers. The undead, demons, the straw, the shades and the animals are not here.
const OTHER_IDS: Array[StringName] = [&"en_watchman", &"en_brigand", &"en_elite_brigand", &"en_zealot", &"en_penitent",
		&"en_cross_bearer"]

## Villager bodies by index (YardFights.VILLAGER_BODIES): two men in dark clothes and one in pale linen, a woman in dark
## clothes and one in pale linen.
const BODY_COUNT: int = 5
const PALE_BODIES: Array[int] = [2, 4]
const MEN: Array[int] = [0, 1, 2]
const POSES_ALL: Array[StringName] = [&"Mourn", &"Mourn_B"]
const POSE_MEN: StringName = &"Mourn_C"

## The grave in the churchyard's own coordinates (x, z); the church path is east of it (+X).
const GRAVE_CENTRE: Vector2 = Vector2(-10.0, 3.0)
const GRAVE_HALF: Vector2 = Vector2(0.5, 1.1)            # the pit; the head lies to -Z
const HEAP: Rect2 = Rect2(0.5, -1.8, 1.75, 3.6)          # the spoil heap and spade, from the pit's middle: nobody stands there
const BODY_M: float = 0.3
const RING_MIN_M: float = 1.3
const RING_MAX_M: float = 2.2
const OPEN_HALF_DEG: float = 55.0         # nobody stands within this of the direction of the path
const MIN_APART_M: float = 0.8
const WEST_LIMIT_X: float = -12.45        # the fence is at -13

const TURN_NEAR_M: float = 5.0
const TURN_FAR_M: float = 6.0             # the player has gone beyond this
const TURN_STAY_S: float = 2.0
const TURN_SPREAD_S: float = 3.0
const TURN_ONE_S: float = 0.8
const TURN_MAX_DEG: float = 60.0
const BACK_DEG: float = 110.0             # the player further round than this is behind the mourner

## -1: by the game, 0: never, 1: now (console, captures, tests).
static var forced: int = -1


class Mourner:
	var body: int = 0
	var spot: Vector2 = Vector2.ZERO      # churchyard coordinates
	var pose: StringName = &"Mourn"
	var turn_order: int = 0               # 0 turns first


static func kind_of(actor_id: StringName) -> Kind:
	var base: StringName = StringName(String(actor_id).get_slice("#", 0))
	if base == VILLAGER_ID:
		return Kind.VILLAGER
	return Kind.OTHER if OTHER_IDS.has(base) else Kind.NONE


## Books a death the player caused. `deaths` maps the day (as text) to the highest Kind that died on it.
static func record(deaths: Dictionary[StringName, int], day: int, kind: Kind) -> void:
	if kind == Kind.NONE:
		return
	var key: StringName = StringName(str(day))
	var had: int = deaths[key] if deaths.has(key) else Kind.NONE
	deaths[key] = maxi(had, kind)


## Whom the burial of the morning of `day` is for: the day and night before (the day begins at 05:00).
static func kind_for(deaths: Dictionary[StringName, int], day: int) -> Kind:
	var key: StringName = StringName(str(day - 1))
	return (deaths[key] as Kind) if deaths.has(key) else Kind.NONE


static func is_time(deaths: Dictionary[StringName, int], day: int, hour: float) -> bool:
	return kind_for(deaths, day) != Kind.NONE and hour >= START_HOUR and hour < END_HOUR


## Burials that are over at this time, one cross each. Night hours (before 05:00) belong to the day that began before.
static func crosses(deaths: Dictionary[StringName, int], day: int, hour: float, day_start_hour: float = 5.0) -> int:
	var done: int = 0
	for key: StringName in deaths:
		var buried_on: int = String(key).to_int() + 1
		if buried_on < day or (buried_on == day and (hour >= END_HOUR or hour < day_start_hour)):
			done += 1
	return mini(done, MAX_CROSSES)


static func plan(world_seed: int, day: int, kind: Kind) -> Array[Mourner]:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = hash("burial|%d|%d" % [world_seed, day])
	var count: int = rng.randi_range(7, 9) if kind == Kind.VILLAGER else rng.randi_range(4, 5)
	var spots: Array[Vector2] = _ring(rng, count)
	var bodies: Array[int] = []
	var first: int = rng.randi_range(0, BODY_COUNT - 1)
	for i: int in range(count):
		bodies.append((first + i) % BODY_COUNT)
	_shuffle(rng, bodies)
	if not bodies.any(func(b: int) -> bool: return PALE_BODIES.has(b)):
		bodies[0] = PALE_BODIES[rng.randi_range(0, PALE_BODIES.size() - 1)]
	var order: Array[int] = []
	for i: int in range(count):
		order.append(i)
	_shuffle(rng, order)
	var out: Array[Mourner] = []
	for i: int in range(count):
		var m: Mourner = Mourner.new()
		m.body = bodies[i]
		m.spot = spots[i]
		var poses: Array[StringName] = POSES_ALL.duplicate()
		if MEN.has(m.body):
			poses.append(POSE_MEN)
		m.pose = poses[rng.randi_range(0, poses.size() - 1)]
		m.turn_order = order[i]
		out.append(m)
	return out


## Whether a body standing at `p` (churchyard coordinates) would be in the spoil heap.
static func on_heap(p: Vector2) -> bool:
	return HEAP.grow(BODY_M).has_point(p - GRAVE_CENTRE)


## Distance from a churchyard point to the grave's edge.
static func edge_distance(p: Vector2) -> float:
	var d: Vector2 = (p - GRAVE_CENTRE).abs() - GRAVE_HALF
	return Vector2(maxf(d.x, 0.0), maxf(d.y, 0.0)).length()


## The point `gap` metres out from the grave's edge in direction `angle` (0 = toward the path, +X).
static func _at(angle: float, gap: float) -> Vector2:
	var dir: Vector2 = Vector2.from_angle(angle)
	var reach: float = minf(GRAVE_HALF.x / maxf(absf(dir.x), 0.001), GRAVE_HALF.y / maxf(absf(dir.y), 0.001))
	var p: Vector2 = GRAVE_CENTRE + dir * (reach + gap)
	var step: int = 0
	while edge_distance(p) < gap and step < 40:          # past a corner the edge is nearer than along the ray
		p += dir * 0.05
		step += 1
	return p


## An uneven ring open toward the path: most stand near, one or two half behind another.
static func _ring(rng: RandomNumberGenerator, count: int) -> Array[Vector2]:
	var behind: int = 1 if count < 7 else 2
	var front: int = count - behind
	var from: float = deg_to_rad(OPEN_HALF_DEG + 8.0)
	var span: float = TAU - from * 2.0
	for attempt: int in range(200):
		var out: Array[Vector2] = []
		var angles: Array[float] = []
		var gaps: Array[float] = []
		for i: int in range(front):
			var a: float = from + span * (float(i) + 0.5 + rng.randf_range(-0.32, 0.32)) / float(front)
			var g: float = rng.randf_range(RING_MIN_M + 0.02, 1.65)
			angles.append(a)
			gaps.append(g)
			out.append(_at(a, g))
		var taken: int = rng.randi_range(0, front - 1)
		for j: int in range(behind):
			var k: int = (taken + j * maxi(front / 2, 1)) % front
			var side: float = 1.0 if rng.randf() < 0.5 else -1.0
			var a2: float = clampf(angles[k] + side * rng.randf_range(0.14, 0.24), from, from + span)
			out.append(_at(a2, clampf(gaps[k] + rng.randf_range(0.5, 0.65), RING_MIN_M, RING_MAX_M - 0.05)))
		if _fits(out):
			return out
	push_warning("BurialRules: no ring found, spacing evenly")
	var even: Array[Vector2] = []
	for i: int in range(count):
		even.append(_at(from + span * (float(i) + 0.5) / float(count), 1.6 if i % 2 == 0 else 2.0))
	return even


static func _fits(spots: Array[Vector2]) -> bool:
	for i: int in range(spots.size()):
		var gap: float = edge_distance(spots[i])
		if gap < RING_MIN_M or gap > RING_MAX_M or spots[i].x < WEST_LIMIT_X or on_heap(spots[i]):
			return false
		for j: int in range(i):
			if spots[i].distance_to(spots[j]) < MIN_APART_M:
				return false
	return true


static func _shuffle(rng: RandomNumberGenerator, list: Array[int]) -> void:
	for i: int in range(list.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var keep: int = list[i]
		list[i] = list[j]
		list[j] = keep


## The yaw a mourner's head turns toward a player at `angle_deg` from straight ahead: none if the player is behind.
static func head_yaw_deg(angle_deg: float) -> float:
	if absf(angle_deg) > BACK_DEG:
		return 0.0
	return clampf(angle_deg, -TURN_MAX_DEG, TURN_MAX_DEG)


static func turns_at_all(angle_deg: float) -> bool:
	return absf(angle_deg) <= BACK_DEG


## Seconds after the player has stayed long enough at which the mourner of `order` starts to turn.
static func turn_delay_s(order: int, count: int) -> float:
	return (TURN_SPREAD_S - TURN_ONE_S) * float(order) / float(maxi(count - 1, 1))
