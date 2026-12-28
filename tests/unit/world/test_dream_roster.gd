extends TestCase
## DreamRoster: the whole grown village is in the dream village's list once, with something to say, read with its faults
## told, and dressed the same way every time.


func test_everybody_grown_is_in_it_once() -> void:
	var listed: Dictionary[StringName, bool] = {}
	for e: DreamRoster.Entry in DreamRoster.load_default():
		assert_false(listed.has(e.who), "%s twice" % e.who)
		listed[e.who] = true
	var want: Array[StringName] = []
	for res: Resource in Content.all_of(ActorDef):          # npc_fix_: people of test_soul.gd, still there when it ran before in this process
		var def: ActorDef = res as ActorDef
		var id: String = String(def.id)
		if (id.begins_with("amb_") or id.begins_with("npc_") and not id.begins_with("npc_fix_")) and def.age_group != Enums.AgeGroup.CHILD \
				and not [&"npc_madman", &"npc_miclet", &"npc_inquisitor"].has(def.id):
			want.append(def.id)
	assert_eq(want.size(), 65)
	assert_eq(listed.size(), want.size())
	for id: StringName in want:
		assert_true(listed.has(id), "%s is missing" % id)


func test_everybody_has_a_line() -> void:
	for e: DreamRoster.Entry in DreamRoster.load_default():
		assert_true(DreamRoster.lines_of(e.says) >= 1, String(e.says))
	assert_eq(DreamRoster.lines_of(&"TOWN_SMITH"), 3)
	assert_eq(DreamRoster.lines_of(&"TOWN_NOBODY"), 0)


func test_faults_are_told_and_left_out() -> void:
	var errors: Array[String] = []
	var good: Dictionary = {"who": "amb_01", "says": "X", "act": "pray", "at": [1, 2], "turn": 0.5}
	var list: Array[DreamRoster.Entry] = DreamRoster.parse({"sleepers": [good, good, {"who": "amb_02"}, {"who": "amb_03", "says": "X", "act": "fly", "at": [1, 2]}, 7]}, errors)
	assert_eq(list.size(), 1)
	assert_eq(errors.size(), 4, str(errors))
	assert_eq(list[0].act, DreamSleeperPose.Act.PRAY)
	assert_eq(list[0].at, Vector2(1.0, 2.0))
	errors.clear()
	assert_eq(DreamRoster.parse(null, errors).size(), 0)
	assert_eq(errors.size(), 1)


func test_dressed_as_by_day_and_the_same_every_time() -> void:
	var smith: VillageLooks.Look = VillageLooks.load_default().looks_for(&"npc_blacksmith")[0]
	var worn: Array[DreamRoster.Entry] = DreamRoster.load_default()
	DreamRoster.dress(worn, func(who: StringName) -> VillageLooks.Look: return smith if who == &"amb_01" else null)
	var again: Array[DreamRoster.Entry] = DreamRoster.load_default()
	DreamRoster.dress(again)
	for i: int in range(worn.size()):
		if worn[i].who == &"amb_01":
			assert_eq(worn[i].wear.body, smith.body, "what the village gave them")
		else:
			assert_eq(worn[i].wear.key(), again[i].wear.key(), String(worn[i].who))
			assert_true(VillageLooks.load_default().looks_for(worn[i].who).any(
					func(l: VillageLooks.Look) -> bool: return l.key() == worn[i].wear.key()), String(worn[i].who))


func test_the_stand_ins_wear_every_body() -> void:
	var list: Array[DreamRoster.Entry] = DreamRoster.load_default()
	var bodies: Dictionary[StringName, bool] = {}
	var acts: Dictionary[int, bool] = {}
	for e: DreamRoster.Entry in DreamRoster.samples(list):
		bodies[e.wear.body] = true
		acts[e.act] = true
	var village: Dictionary[StringName, bool] = {}
	for look: VillageLooks.Look in VillageLooks.load_default().all_looks():
		assert_true(bodies.has(look.body), look.body)
		village[look.body] = true
	for e: DreamRoster.Entry in list:
		assert_true(acts.has(e.act), "act %d" % e.act)
	assert_eq(DreamRoster.samples(list).size(), maxi(village.size(), acts.size()), "few: one stand-in a body, none a second time")
	assert_true(village.size() * 2 < list.size(), "%d bodies for %d sleepers" % [village.size(), list.size()])


func test_the_loud_houses_are_read_and_their_faults_told() -> void:
	var sleepers: Array[DreamRoster.Entry] = DreamRoster.load_default()
	var list: Array[DreamRoster.Loud] = DreamRoster.load_loud(sleepers)
	assert_eq(list.size(), 10)
	for l: DreamRoster.Loud in list:
		assert_true(DreamRoster.lines_of(l.says) >= 2, String(l.says))
	var errors: Array[String] = []
	var good: Dictionary = {"house": "poi_smith", "who": "npc_blacksmith", "says": "TOWN_LOUD_SMITH"}
	var faulty: Array = [good,
			{"house": "poi_smith", "who": "npc_baker", "says": "TOWN_LOUD_BAKER"},
			{"house": "poi_baker", "who": "npc_blacksmith", "says": "TOWN_LOUD_BAKER"},
			{"house": "poi_inn", "who": "npc_nobody", "says": "TOWN_LOUD_INNKEEPER"},
			{"house": "poi_inn", "who": "npc_innkeeper", "says": "TOWN_LOUD_NOBODY"}, 7]
	assert_eq(DreamRoster.parse_loud({"loud": faulty}, sleepers, errors).size(), 1)
	assert_eq(errors.size(), 5, str(errors))


func _whose(world_seed: int, day: int, dead: Array[StringName] = [], away: Array[StringName] = []) -> StringName:
	var list: Array[DreamRoster.Loud] = DreamRoster.load_loud(DreamRoster.load_default())
	return DreamRoster.loud_of(list, world_seed, day, func(w: StringName) -> bool: return dead.has(w),
			func(w: StringName) -> bool: return away.has(w)).who


func test_one_loud_house_a_night_everybody_in_turn() -> void:
	var nights: Array[StringName] = []
	for day: int in range(30):
		nights.append(_whose(7, day))
		assert_eq(_whose(7, day), nights[day], "the same from seed and day")
	for round_: int in range(3):
		var ten: Dictionary[StringName, bool] = {}
		for day: int in range(10):
			ten[nights[round_ * 10 + day]] = true
		assert_eq(ten.size(), 10, "nobody twice before all had their turn")
	for day: int in range(10, 30):
		assert_eq(nights[day], nights[day - 10])
	var orders: Dictionary[String, bool] = {}
	for world_seed: int in range(1, 6):
		var order: String = ""
		for day: int in range(10):
			order += String(_whose(world_seed, day)) + " "
		orders[order] = true
	assert_true(orders.size() >= 4, "the valley's seed shuffles")


func test_the_dead_and_the_watch_are_passed_over() -> void:
	var gone: StringName = _whose(7, 3)
	var next: StringName = _whose(7, 4)
	assert_eq(_whose(7, 3, [], [gone]), next, "on watch: the next one, for that night")
	var nine: Dictionary[StringName, bool] = {}
	for day: int in range(9):
		var who: StringName = _whose(7, day, [gone])
		assert_ne(who, gone, "never the dead")
		nine[who] = true
	assert_eq(nine.size(), 9, "the living still take turns")
	var all: Array[StringName] = []
	for l: DreamRoster.Loud in DreamRoster.load_loud(DreamRoster.load_default()):
		all.append(l.who)
	assert_null(DreamRoster.loud_of(DreamRoster.load_loud(DreamRoster.load_default()), 7, 0,
			func(w: StringName) -> bool: return all.has(w)), "nobody left")
