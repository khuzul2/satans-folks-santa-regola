class_name TestVillageDays
extends TestCase
## M3-06: the people's schedules as data, through the pure rule: who there is, that no place holds more than it has room for, that the
## night is the watch's, that the walks fit between the hours.

const STEP_H: float = 0.02
const SPEED_SPREAD: float = 0.94             # the slowest the director makes anybody
const LATE_S: float = 30.0                   # a leg may set out this much later than written, no more

var clock: ClockTuning = load("res://content/rules/clock.tres") as ClockTuning
var places: Dictionary[StringName, PlaceDef]
var at: Dictionary[StringName, Vector3] = {}
var people: Array[ActorDef] = []
var days: Dictionary[StringName, Array] = {}


func before_each() -> void:
	places = VillageFixture.places()
	at.clear()
	people.clear()
	days.clear()
	for id: StringName in places:
		at[id] = places[id].outside if places[id].indoors else places[id].position
	for res: Resource in Content.all_of(ActorDef):
		var def: ActorDef = res as ActorDef
		if (String(def.id).begins_with("amb_") or String(def.id).begins_with("npc_")) and def.schedule_id != &"":
			people.append(def)
			var walk: float = (Content.get_def(&"arch_watchman" if def.combat_profile == &"en_watchman" else &"arch_villager") as ArchetypeDef).walk_speed
			days[def.id] = ScheduleRules.legs(Content.schedule(def.schedule_id), at, walk * SPEED_SPREAD, clock)


func _slot(id: StringName, hour: float) -> PlaceSlot:
	var day: Array[ScheduleRules.Leg] = []
	day.assign(days[id])
	return ScheduleRules.slot_at(day, ClockRules.seconds_of_hour(hour, clock), clock.cycle_real_s)


func test_the_roster() -> void:
	var by_kind: Dictionary[String, int] = {}
	for def: ActorDef in people:
		var kind: String = "npc" if String(def.id).begins_with("npc_") else String(def.combat_profile)
		by_kind[kind] = by_kind.get(kind, 0) + 1
		assert_eq(def.age_group, Enums.AgeGroup.ADULT, String(def.id))
		assert_true(Content.has_def(def.combat_profile), String(def.id))
		var home: StringName = ScheduleRules.home_place(Content.schedule(def.schedule_id))
		assert_true(places.has(home), "%s home %s" % [def.id, home])
		for e: ScheduleEntry in Content.schedule(def.schedule_id).entries:
			assert_true(places.has(e.place_id), "%s goes to %s" % [def.id, e.place_id])
	assert_eq(by_kind.get("npc", 0), 6)
	assert_eq(by_kind.get("en_villager", 0), 14)
	assert_eq(by_kind.get("en_watchman", 0), 4)


func test_no_place_holds_more_than_it_has_room_for() -> void:
	var over: Dictionary[String, String] = {}
	var h: float = 0.0
	while h < 24.0:
		var count: Dictionary[StringName, int] = {}
		for def: ActorDef in people:
			var s: PlaceSlot = _slot(def.id, h)
			if s.from_place == s.to_place:
				count[s.to_place] = count.get(s.to_place, 0) + 1
		for id: StringName in count:
			if count[id] > places[id].room_for and not over.has(String(id)):
				over[String(id)] = "%d at %.2f" % [count[id], h]
		h += STEP_H
	assert_true(over.is_empty(), str(over))


func test_nobody_is_late_for_want_of_time() -> void:
	var late: Array[String] = []
	for def: ActorDef in people:
		var walk: float = (Content.get_def(&"arch_watchman" if def.combat_profile == &"en_watchman" else &"arch_villager") as ArchetypeDef).walk_speed
		var entries: Array[ScheduleEntry] = Content.schedule(def.schedule_id).entries.duplicate()
		entries.sort_custom(func(a: ScheduleEntry, b: ScheduleEntry) -> bool: return a.from_hour < b.from_hour)
		var day: Array[ScheduleRules.Leg] = []
		day.assign(days[def.id])
		for i: int in range(entries.size()):
			var written: float = ClockRules.seconds_of_hour(entries[i].from_hour, clock)
			var v: VillageEntry = entries[i] as VillageEntry
			if v == null or not v.leaves:
				written = fposmod(written - ScheduleRules.walk_length(day[i].from_place, day[i].to_place, at) / (walk * SPEED_SPREAD), clock.cycle_real_s)
			var pushed: float = fposmod(day[i].depart_s - written, clock.cycle_real_s)
			if pushed > LATE_S and pushed < clock.cycle_real_s - 1.0:
				late.append("%s %s>%s %.0f s" % [def.id, day[i].from_place, day[i].to_place, pushed])
	assert_true(late.is_empty(), str(late))


func test_after_vespers_home_and_at_night_only_the_watch() -> void:
	for def: ActorDef in people:
		var watch: bool = def.combat_profile == &"en_watchman"
		for h: float in [23.75, 1.0, 3.0, 4.4]:
			var s: PlaceSlot = _slot(def.id, h)
			if not watch and def.id != &"npc_innkeeper":
				assert_true(s.from_place == s.to_place and places[s.to_place].indoors, "%s at %.2f is at %s>%s" % [def.id, h, s.from_place, s.to_place])
		for h: float in [20.5, 21.5]:
			var s: PlaceSlot = _slot(def.id, h)
			var ok: bool = watch or String(s.to_place).begins_with("plc_inn_") or places[s.to_place].indoors
			assert_true(ok, "%s at %.2f: %s" % [def.id, h, s.to_place])
	var on_duty: int = 0
	for h: float in [19.5, 22.0, 0.0, 2.0, 4.0]:
		on_duty = 0
		for def: ActorDef in people:
			if def.combat_profile == &"en_watchman" and _slot(def.id, h).activity != &"sleep" and _slot(def.id, h).activity != &"rest":
				on_duty += 1
		assert_eq(on_duty, 2, "watch at %.1f" % h)


func test_never_more_than_24_out_of_doors_within_40_m() -> void:
	var h: float = 0.0
	while h < 24.0:
		var out: Array[Vector3] = []
		for def: ActorDef in people:
			var s: PlaceSlot = _slot(def.id, h)
			if s.from_place != s.to_place:
				out.append(ScheduleRules.point_along(ScheduleRules.walk_points(s.from_place, s.to_place, at), s.progress * ScheduleRules.walk_length(s.from_place, s.to_place, at)))
			elif not places[s.to_place].indoors:
				out.append(places[s.to_place].position)
		for a: Vector3 in out:
			var near: int = 0
			for b: Vector3 in out:
				near += 1 if a.distance_to(b) <= 40.0 else 0
			assert_true(near <= 24, "%d near %s at %.2f" % [near, a, h])
		h += 0.25


func test_a_day_has_what_the_village_does() -> void:
	var seen: Dictionary[StringName, bool] = {}
	for def: ActorDef in people:
		for e: ScheduleEntry in Content.schedule(def.schedule_id).entries:
			seen[e.activity] = true
	for a: StringName in [&"draw", &"market", &"talk", &"eat", &"field", &"rest", &"sleep", &"drink", &"watch", &"pray", &"forge", &"bake", &"garden"]:
		assert_true(seen.has(a), String(a))


func test_baked_route_length_sets_the_walk() -> void:
	var s: ScheduleDef = ScheduleDef.new()
	for row: Array in [[6.0, &"plc_a", &"work"], [12.0, &"plc_b", &"eat"]]:
		var e: VillageEntry = VillageEntry.new()
		e.from_hour = row[0]
		e.place_id = row[1]
		e.activity = row[2]
		e.leaves = true
		s.entries.append(e)
	var two: Dictionary[StringName, Vector3] = {&"plc_a": Vector3.ZERO, &"plc_b": Vector3(10.0, 0.0, 0.0)}
	var day: Array[ScheduleRules.Leg] = ScheduleRules.legs(s, two, 1.0, clock)
	assert_almost(day[1].travel_s, 10.0, 0.001)
	var half: PlaceSlot = ScheduleRules.slot_at(day, ClockRules.seconds_of_hour(12.0, clock) + 5.0, clock.cycle_real_s)
	assert_eq(half.from_place, &"plc_a")
	assert_almost(half.progress, 0.5, 0.001)
	var way: PackedVector3Array = PackedVector3Array([Vector3.ZERO, Vector3(0.0, 0.0, 6.0), Vector3(10.0, 0.0, 6.0)])
	assert_eq(ScheduleRules.point_along(way, 8.0), Vector3(2.0, 0.0, 6.0))
	assert_eq(ScheduleRules.point_along(way, 99.0), Vector3(10.0, 0.0, 6.0))
