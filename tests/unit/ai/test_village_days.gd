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
var people: Array[ActorDef] = []          # the grown: the 66
var kids: Array[ActorDef] = []            # the eighteen children, infants among them
var days: Dictionary[StringName, Array] = {}
var routes: Resource = null


func before_each() -> void:
	places = BakeRoutes.load_places()
	routes = load(VillageRoutes.PATH)
	at.clear()
	people.clear()
	kids.clear()
	days.clear()
	for id: StringName in places:
		at[id] = places[id].outside if places[id].indoors else places[id].position
	for res: Resource in Content.all_of(ActorDef):
		var def: ActorDef = res as ActorDef
		if (String(def.id).begins_with("amb_") or String(def.id).begins_with("npc_")) and def.schedule_id != &"":
			if def.age_group == Enums.AgeGroup.CHILD:
				kids.append(def)
				continue
			people.append(def)
			var day: Array[ScheduleRules.Leg] = ScheduleRules.legs(Content.schedule(def.schedule_id), at, _slowest(def), clock, routes)
			var brisk: float = (Content.get_def(&"arch_watchman" if def.combat_profile == &"en_watchman" else &"arch_villager") as ArchetypeDef).walk_speed
			VillageDirector.hurry_home(day, ScheduleRules.home_place(Content.schedule(def.schedule_id)), brisk * SPEED_SPREAD,
					(load(VillageTuning.PATH) as VillageTuning).hurry_from_hour, at, routes)     # as the director does
			days[def.id] = day


## The slowest the director makes whoever gets this day: the days are dealt out by the valley's seed among those of one roof (the grown
## among themselves, the youngest among themselves, watchmen among watchmen), so the shortest legs of the group, the old's pace and the spread.
func _slowest(def: ActorDef) -> float:
	var walk: float = (Content.get_def(&"arch_watchman" if def.combat_profile == &"en_watchman" else &"arch_villager") as ArchetypeDef).walk_speed
	var least: float = INF
	for res: Resource in Content.all_of(ActorDef):
		var other: ActorDef = res as ActorDef
		if other.id == def.id or (String(def.id).begins_with("amb_") and String(other.id).begins_with("amb_") and other.age_group == def.age_group \
				and other.schedule_id != &"" and _group(other) == _group(def)):
			least = minf(least, _pace_of(other.id))
	return walk * least * SPEED_SPREAD


func _group(def: ActorDef) -> String:
	var schedule: ScheduleDef = Content.schedule(def.schedule_id)
	var younger: bool = false
	for e: ScheduleEntry in schedule.entries:
		var v: VillageEntry = e as VillageEntry
		younger = younger or (v != null and v.younger)
	return "%s|%s|%s" % [ScheduleRules.home_place(schedule), def.combat_profile, younger]


## The share of the archetype's walk this person's body can have at least.
func _pace_of(id: StringName) -> float:
	var looks: VillageLooks = VillageLooks.load_default()
	var stride: float = INF
	for look: VillageLooks.Look in looks.looks_for(id):
		stride = minf(stride, VillageLooks.size_of(look.body).x)
	return stride * ((load(VillageTuning.PATH) as VillageTuning).old_pace if looks.family_of(id).ends_with("_old") else 1.0)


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
	var younger: int = 0
	for p: Variant in JsonUtil.get_array(doc, "people"):
		var person: Dictionary = p
		var id: StringName = StringName(JsonUtil.get_string(person, "id"))
		var house: String = JsonUtil.get_string(person, "house")
		assert_true(kin.has(house), "%s has the house %s" % [id, house])
		younger += 1 if JsonUtil.get_bool(person, "younger") else 0
		assert_false(person.has("child_later"), String(id))
		var home: StringName = ScheduleRules.home_place(Content.schedule(StringName("sch_%s" % id)))
		beds[home] = beds.get(home, 0) + 1
		if places.has(StringName("plc_home_%s" % house)):
			assert_true(home == StringName("plc_home_%s" % house) or home == &"plc_home_smith" or id == &"npc_innkeeper", "%s sleeps at %s" % [id, home])
	for home: StringName in beds:
		assert_true(beds[home] <= places[home].room_for or String(home).begins_with("plc_away_"), "%d sleep in %s" % [beds[home], home])
	assert_eq(younger, 8)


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
		var walk: float = _slowest(def)
		var entries: Array[ScheduleEntry] = Content.schedule(def.schedule_id).entries.duplicate()
		entries.sort_custom(func(a: ScheduleEntry, b: ScheduleEntry) -> bool: return a.from_hour < b.from_hour)
		var day: Array[ScheduleRules.Leg] = []
		day.assign(days[def.id])
		for i: int in range(entries.size()):
			var written: float = ClockRules.seconds_of_hour(entries[i].from_hour, clock)
			var v: VillageEntry = entries[i] as VillageEntry
			if v == null or not v.leaves:
				written = fposmod(written - ScheduleRules.walk_length(day[i].from_place, day[i].to_place, at, routes) / walk, clock.cycle_real_s)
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


## game-design.md 12.2: the common room is open until 22:00 and is where the evening is. The last walk home, so the room thins
## from about 21:30.
func test_the_inn_s_evening() -> void:
	for h: float in [18.6, 19.0, 20.0, 20.75, 21.4, 21.5]:
		var guests: int = 0
		for def: ActorDef in people:
			var s: PlaceSlot = _slot(def.id, h)
			guests += 1 if s.to_place == &"plc_inn_common" and s.from_place == s.to_place else 0
		assert_true(guests >= 6 and guests <= 8, "%d guests at %.2f" % [guests, h])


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


## plan-children: the eighteen by house and age; children only, never anything for lust or loot; who is under three has no body.
func test_the_children_of_the_households() -> void:
	var want: Dictionary[String, Array] = {"house_1": [8, 14], "house_2": [11], "house_3": [0, 5], "house_5": [0, 4],
			"house_6": [3, 7], "house_7": [6], "house_8": [9, 13], "square_row_1": [4, 10], "square_row_3": [0, 8],
			"square_row_4": [15], "baker": [16]}
	var got: Dictionary[String, Array] = {}
	var infants: int = 0
	for def: ActorDef in kids:
		var home: StringName = ScheduleRules.home_place(Content.schedule(def.schedule_id))
		var house: String = VillageChildren.house_of(home)
		var ages: Array = got.get(house, [])
		ages.append(def.age_years)
		ages.sort()
		got[house] = ages
		infants += 1 if def.infant else 0
		assert_false(def.can_lust, String(def.id))
		assert_true(def.loot.is_empty(), String(def.id))
		assert_eq(def.infant, def.age_years < 3, String(def.id))
		assert_eq(def.name_key, &"AMB_INFANT_NAME" if def.infant else &"AMB_CHILD_NAME", String(def.id))
	assert_eq(kids.size(), 18)
	assert_eq(infants, 3)
	assert_eq(got, want)
	for home: StringName in places:
		if not String(home).begins_with("plc_home_"):
			continue
		var sleep: int = 0
		for def: ActorDef in people + kids:
			sleep += 1 if ScheduleRules.home_place(Content.schedule(def.schedule_id)) == home else 0
		assert_true(sleep <= places[home].room_for, "%d sleep in %s" % [sleep, home])


## Every household with a child names kin that can take it in.
func test_kin_households() -> void:
	var tuning: VillageTuning = load(VillageTuning.PATH) as VillageTuning
	assert_true(tuning.children_present, "the children have their bodies: on")
	var homes: Dictionary[String, bool] = {}
	for def: ActorDef in people:
		homes[VillageChildren.house_of(ScheduleRules.home_place(Content.schedule(def.schedule_id)))] = true
	for def: ActorDef in kids:
		var house: String = VillageChildren.house_of(ScheduleRules.home_place(Content.schedule(def.schedule_id)))
		var kin: String = VillageChildren.kin_of(tuning, house)
		assert_true(kin != "" and kin != house and homes.has(kin), "%s: kin of %s is '%s'" % [def.id, house, kin])
