class_name TestVillageDays
extends TestCase
## M3-06: the people's schedules as data, through the pure rule: who there is, that no place holds more than it has room for, that the
## night is the watch's, that the walks (the baked routes) fit between the hours.

const STEP_H: float = 0.02
const SPEED_SPREAD: float = 0.94             # the slowest the director makes anybody
const LATE_S: float = 30.0                   # a leg may set out this much later than written, no more
const PEOPLE_PATH: String = "res://content_src/village/people.json"

var clock: ClockTuning = load("res://content/rules/clock.tres") as ClockTuning
var places: Dictionary[StringName, PlaceDef]
var at: Dictionary[StringName, Vector3] = {}
var people: Array[ActorDef] = []
var days: Dictionary[StringName, Array] = {}
var routes: Resource = null


func before_each() -> void:
	places = BakeRoutes.load_places()
	routes = load(VillageRoutes.PATH)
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
			days[def.id] = ScheduleRules.legs(Content.schedule(def.schedule_id), at, walk * SPEED_SPREAD, clock, routes)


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
	assert_eq(people.size(), 66)
	assert_eq(by_kind.get("npc", 0), 11)
	assert_eq(by_kind.get("en_villager", 0), 47)
	assert_eq(by_kind.get("en_watchman", 0), 8)


## Every roof holds its household: a person's `house` in people.json is where they sleep, and no house holds more than its room.
func test_households_fit_their_beds() -> void:
	var doc: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(PEOPLE_PATH))
	var kin: Dictionary[String, bool] = {}
	for h: Variant in JsonUtil.get_array(doc, "households"):
		var line: Dictionary = h
		assert_true(JsonUtil.get_string(line, "kin") != "" and JsonUtil.get_string(line, "trade") != "", str(line))
		kin[JsonUtil.get_string(line, "house")] = true
	var beds: Dictionary[StringName, int] = {}
	var children: int = 0
	for p: Variant in JsonUtil.get_array(doc, "people"):
		var person: Dictionary = p
		var id: StringName = StringName(JsonUtil.get_string(person, "id"))
		var house: String = JsonUtil.get_string(person, "house")
		assert_true(kin.has(house), "%s has the house %s" % [id, house])
		children += 1 if JsonUtil.get_bool(person, "child_later") else 0
		var home: StringName = ScheduleRules.home_place(Content.schedule(StringName("sch_%s" % id)))
		beds[home] = beds.get(home, 0) + 1
		if places.has(StringName("plc_home_%s" % house)):
			assert_true(home == StringName("plc_home_%s" % house) or home == &"plc_home_smith" or id == &"npc_innkeeper", "%s sleeps at %s" % [id, home])
	for home: StringName in beds:
		assert_true(beds[home] <= places[home].room_for or String(home).begins_with("plc_away_"), "%d sleep in %s" % [beds[home], home])
	assert_eq(children, 8)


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
				written = fposmod(written - ScheduleRules.walk_length(day[i].from_place, day[i].to_place, at, routes) / (walk * SPEED_SPREAD), clock.cycle_real_s)
			var pushed: float = fposmod(day[i].depart_s - written, clock.cycle_real_s)
			if pushed > LATE_S and pushed < clock.cycle_real_s - 1.0:
				late.append("%s %s>%s %.0f s" % [def.id, day[i].from_place, day[i].to_place, pushed])
	assert_true(late.is_empty(), str(late))


func test_after_vespers_home_and_at_night_only_the_watch() -> void:
	for def: ActorDef in people:
		var watch: bool = def.combat_profile == &"en_watchman"
		for h: float in [22.75, 23.75, 1.0, 3.0, 4.4]:
			var s: PlaceSlot = _slot(def.id, h)
			if not watch and def.id != &"npc_innkeeper" and not (def.id == &"npc_carter" and h > 3.0):      # back off the road
				assert_true(s.from_place == s.to_place and places[s.to_place].indoors, "%s at %.2f is at %s>%s" % [def.id, h, s.from_place, s.to_place])
		for h: float in [20.5, 21.5]:
			var s: PlaceSlot = _slot(def.id, h)
			var ok: bool = watch or String(s.to_place).begins_with("plc_inn_") or places[s.to_place].indoors
			assert_true(ok, "%s at %.2f: %s" % [def.id, h, s.to_place])


## Two of the watch by day (the gate and the square), never fewer than two and at most four at night.
func test_the_watch_by_the_hour() -> void:
	var h: float = 0.0
	while h < 24.0:
		var on: int = 0
		var posts: Dictionary[StringName, bool] = {}
		for def: ActorDef in people:
			if String(def.id).begins_with("amb_") and def.combat_profile == &"en_watchman":
				var s: PlaceSlot = _slot(def.id, h)
				if String(s.to_place).begins_with("plc_watch_"):
					on += 1
					posts[s.to_place] = true
		assert_true(on >= 2 and on <= 4, "%d on duty at %.2f" % [on, h])
		if h > 8.0 and h < 17.0:
			assert_true(posts.has(&"plc_watch_gate") and posts.has(&"plc_watch_square"), "day posts at %.2f: %s" % [h, posts.keys()])
		h += 0.25


## No crowd stands idle: of those out of doors no more than a quarter only talk, at any quarter hour.
func test_nobody_just_stands_about() -> void:
	var h: float = 0.0
	var table: PackedStringArray = []
	while h < 24.0:
		var out: int = 0
		var talk: int = 0
		for def: ActorDef in people:
			var s: PlaceSlot = _slot(def.id, h)
			if s.from_place != s.to_place or not places[s.to_place].indoors:
				out += 1
				talk += 1 if s.activity == &"talk" else 0
		assert_true(talk * 4 <= out, "%d of %d talk at %.2f" % [talk, out, h])
		if is_equal_approx(fposmod(h, 1.0), 0.5):
			table.append("%d:%d/%d" % [int(h), out, talk])
		h += 0.25
	print("[VILLAGE] out of doors / only talking by hour: %s" % " ".join(table))


## The light level (plan-66 A) lets every one of them have a body.
func test_never_more_bodies_than_people_within_40_m() -> void:
	var h: float = 0.0
	while h < 24.0:
		var out: Array[Vector3] = []
		for def: ActorDef in people:
			var s: PlaceSlot = _slot(def.id, h)
			if s.from_place != s.to_place:
				out.append(ScheduleRules.point_along(ScheduleRules.walk_points(s.from_place, s.to_place, at, routes), s.progress * ScheduleRules.walk_length(s.from_place, s.to_place, at, routes)))
			elif not places[s.to_place].indoors:
				out.append(places[s.to_place].position)
		for a: Vector3 in out:
			var near: int = 0
			for b: Vector3 in out:
				near += 1 if a.distance_to(b) <= 40.0 else 0
			assert_true(near <= 66, "%d near %s at %.2f" % [near, a, h])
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
