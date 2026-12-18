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


## `places` maps place id to world position; `walk_speed` is in m per real second.
## Flag &"stay_home_<npc id>" keeps the NPC at home all day.
static func where(npc: ActorDef, hour: float, flags: Dictionary[StringName, bool], schedule: ScheduleDef,
		places: Dictionary[StringName, Vector3], walk_speed: float, clock: ClockTuning) -> PlaceSlot:
	if schedule == null or schedule.entries.is_empty():
		return _slot(&"", &"", 0.0, &"")
	if flags.get(stay_home_flag(npc.id), false):
		var home: StringName = home_place(schedule)
		return _slot(home, home, 0.0, ACTIVITY_STAY_HOME)
	var entries: Array[ScheduleEntry] = _sorted(schedule)
	var n: int = entries.size()
	var now_s: float = ClockRules.seconds_of_hour(hour, clock)

	# Walking: the entry whose arrival is soonest, if we are inside its travel window.
	var best_i: int = -1
	var best_wait: float = INF
	var best_travel: float = 0.0
	for i: int in range(n):
		if n < 2:
			break
		var prev: ScheduleEntry = entries[(i - 1 + n) % n]
		var travel_s: float = _travel_s(prev.place_id, entries[i].place_id, places, walk_speed)
		if travel_s <= 0.0:
			continue
		var wait: float = fposmod(ClockRules.seconds_of_hour(entries[i].from_hour, clock) - now_s, clock.cycle_real_s)
		if wait > 0.0 and wait < travel_s and wait < best_wait:
			best_i = i
			best_wait = wait
			best_travel = travel_s
	if best_i >= 0:
		var from_e: ScheduleEntry = entries[(best_i - 1 + n) % n]
		return _slot(from_e.place_id, entries[best_i].place_id, 1.0 - best_wait / best_travel, ACTIVITY_WALK)

	# Standing: the entry that started most recently.
	var cur: int = 0
	var since_best: float = INF
	for i: int in range(n):
		var since: float = fposmod(now_s - ClockRules.seconds_of_hour(entries[i].from_hour, clock), clock.cycle_real_s)
		if since < since_best:
			since_best = since
			cur = i
	return _slot(entries[cur].place_id, entries[cur].place_id, 0.0, entries[cur].activity)


static func _travel_s(from_id: StringName, to_id: StringName, places: Dictionary[StringName, Vector3], walk_speed: float) -> float:
	if from_id == to_id or walk_speed <= 0.0 or not places.has(from_id) or not places.has(to_id):
		return 0.0
	return places[from_id].distance_to(places[to_id]) / walk_speed
