class_name ScheduleRules
extends RefCounted
## Where somebody is at an in-game hour (architecture.md 7, game-design.md 12.2). Pure: the
## schedule, the place positions, the walking speed and the clock tuning come in as values.
## Walking happens in real time, so travel time is converted to in-game hours through the
## piecewise clock (ClockRules).

const ACTIVITY_WALK: StringName = &"walk"
const ACTIVITY_STAY_HOME: StringName = &"stay_home"
const ACTIVITY_SLEEP: StringName = &"sleep"
const STAY_HOME_FLAG_PREFIX: String = "stay_home_"
const EARLY_SHARE: float = 0.2             # of the cycle: how far before the leg before it a departure still counts as too early


## The flag that keeps this NPC at home, e.g. &"stay_home_npc_baker".
static func stay_home_flag(npc_id: StringName) -> StringName:
	return StringName(STAY_HOME_FLAG_PREFIX + String(npc_id))


## The home place: where the "sleep" entry is, else the first entry; &"" if no entries.
static func home_place(schedule: ScheduleDef) -> StringName:
	if schedule == null or schedule.entries.is_empty():
		return &""
	for e: ScheduleEntry in schedule.entries:
		if e.activity == ACTIVITY_SLEEP:
			return e.place_id
	return _sorted(schedule)[0].place_id


static func _sorted(schedule: ScheduleDef) -> Array[ScheduleEntry]:
	var out: Array[ScheduleEntry] = schedule.entries.duplicate()
	out.sort_custom(func(a: ScheduleEntry, b: ScheduleEntry) -> bool: return a.from_hour < b.from_hour)
	return out


static func _slot(from_place: StringName, to_place: StringName, progress: float, activity: StringName) -> PlaceSlot:
	var s: PlaceSlot = PlaceSlot.new()
	s.from_place = from_place
	s.to_place = to_place
	s.progress = progress
	s.activity = activity
	return s


## One leg of a day: from `from_place` to `to_place`, setting out at `depart_s` (seconds since 05:00) and walking for `travel_s`.
class Leg:
	var from_place: StringName = &""
	var to_place: StringName = &""
	var activity: StringName = &""
	var depart_s: float = 0.0
	var travel_s: float = 0.0


## `places` maps place id to world position; `walk_speed` is in m per real second. `routes` (optional) is the baked VillageRoutes:
## where it knows a pair, the walk takes as long as that path. Flag &"stay_home_<npc id>" keeps the NPC at home all day.
static func where(npc: ActorDef, hour: float, flags: Dictionary[StringName, bool], schedule: ScheduleDef,
		places: Dictionary[StringName, Vector3], walk_speed: float, clock: ClockTuning, routes: Resource = null) -> PlaceSlot:
	if schedule == null or schedule.entries.is_empty():
		return _slot(&"", &"", 0.0, &"")
	if flags.get(stay_home_flag(npc.id), false):
		var home: StringName = home_place(schedule)
		return _slot(home, home, 0.0, ACTIVITY_STAY_HOME)
	return slot_at(legs(schedule, places, walk_speed, clock, routes), ClockRules.seconds_of_hour(hour, clock), clock.cycle_real_s)


## The day as legs, in the order of from_hour. A leg never sets out before the leg before it has arrived.
static func legs(schedule: ScheduleDef, places: Dictionary[StringName, Vector3], walk_speed: float, clock: ClockTuning,
		routes: Resource = null) -> Array[Leg]:
	var out: Array[Leg] = []
	if schedule == null or schedule.entries.is_empty():
		return out
	var entries: Array[ScheduleEntry] = _sorted(schedule)
	var n: int = entries.size()
	for i: int in range(n):
		var e: ScheduleEntry = entries[i]
		var leg: Leg = Leg.new()
		leg.from_place = entries[(i - 1 + n) % n].place_id
		leg.to_place = e.place_id
		leg.activity = e.activity
		if walk_speed > 0.0:
			leg.travel_s = walk_length(leg.from_place, leg.to_place, places, routes) / walk_speed
		leg.depart_s = ClockRules.seconds_of_hour(e.from_hour, clock)
		var village: VillageEntry = e as VillageEntry
		if village == null or not village.leaves:
			leg.depart_s = fposmod(leg.depart_s - leg.travel_s, clock.cycle_real_s)
		out.append(leg)
	if n > 1:
		for i: int in range(n):
			var prev: Leg = out[(i - 1 + n) % n]
			# The gap since the leg before set out; a little below zero = this one would set out even before it.
			var back_s: float = clock.cycle_real_s * EARLY_SHARE
			var gap_s: float = fposmod(out[i].depart_s - prev.depart_s + back_s, clock.cycle_real_s) - back_s
			if gap_s < prev.travel_s:
				out[i].depart_s = fposmod(prev.depart_s + prev.travel_s, clock.cycle_real_s)
	return out


## The slot at `now_s` seconds since 05:00: on the leg that set out most recently, walking it or arrived.
static func slot_at(day: Array[Leg], now_s: float, cycle_s: float) -> PlaceSlot:
	if day.is_empty():
		return _slot(&"", &"", 0.0, &"")
	var best: Leg = null
	var best_since: float = INF
	for leg: Leg in day:
		var since: float = fposmod(now_s - leg.depart_s, cycle_s)
		if since < best_since:
			best_since = since
			best = leg
	if best_since < best.travel_s:
		return _slot(best.from_place, best.to_place, best_since / best.travel_s, ACTIVITY_WALK)
	return _slot(best.to_place, best.to_place, 0.0, best.activity)


## Metres on foot from one place to another: along the baked route where there is one, else in a straight line; 0 when unknown.
static func walk_length(from_id: StringName, to_id: StringName, places: Dictionary[StringName, Vector3], routes: Resource = null) -> float:
	if from_id == to_id:
		return 0.0
	var points: PackedVector3Array = walk_points(from_id, to_id, places, routes)
	var total: float = 0.0
	for i: int in range(1, points.size()):
		total += points[i - 1].distance_to(points[i])
	return total


## The way from one place to another: the baked route, else the two places; empty when a place is unknown.
static func walk_points(from_id: StringName, to_id: StringName, places: Dictionary[StringName, Vector3], routes: Resource = null) -> PackedVector3Array:
	if routes != null and routes.has_method(&"points"):
		var baked: PackedVector3Array = routes.call(&"points", from_id, to_id)
		if baked.size() >= 2:
			return baked
	if not places.has(from_id) or not places.has(to_id):
		return PackedVector3Array()
	return PackedVector3Array([places[from_id], places[to_id]])


## The point `metres` along a way, clamped to its ends.
static func point_along(points: PackedVector3Array, metres: float) -> Vector3:
	if points.is_empty():
		return Vector3.ZERO
	var left: float = maxf(metres, 0.0)
	for i: int in range(1, points.size()):
		var step: float = points[i - 1].distance_to(points[i])
		if left <= step and step > 0.0:
			return points[i - 1].lerp(points[i], left / step)
		left -= step
	return points[points.size() - 1]
