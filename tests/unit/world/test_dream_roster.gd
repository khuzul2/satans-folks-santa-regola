extends TestCase
## DreamRoster: the whole grown village is in the dream village's list once, with something to say, read with its faults
## told, and dressed the same way every time.


func test_everybody_grown_is_in_it_once() -> void:
	var listed: Dictionary[StringName, bool] = {}
	for e: DreamRoster.Entry in DreamRoster.load_default():
		assert_false(listed.has(e.who), "%s twice" % e.who)
		listed[e.who] = true
	var want: Array[StringName] = []
	for res: Resource in Content.all_of(ActorDef):
		var def: ActorDef = res as ActorDef
		var id: String = String(def.id)
		if (id.begins_with("amb_") or id.begins_with("npc_")) and def.age_group != Enums.AgeGroup.CHILD \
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
	var list: Array[DreamRoster.Entry] = DreamRoster.parse({"sleepers": [good, good, {"who": "amb_02"}, 7]}, errors)
	assert_eq(list.size(), 1)
	assert_eq(errors.size(), 3, str(errors))
	assert_eq(list[0].act, DreamSleeperPose.Act.PRAY)
	assert_eq(list[0].at, Vector2(1.0, 2.0))
	errors.clear()
	assert_eq(DreamRoster.parse(null, errors).size(), 0)
	assert_eq(errors.size(), 1)


func test_dressed_by_sex_and_the_same_every_time() -> void:
	var men: Callable = func(_who: StringName) -> int: return 0
	var a: Array[DreamRoster.Entry] = DreamRoster.load_default()
	var b: Array[DreamRoster.Entry] = DreamRoster.load_default()
	DreamRoster.dress(a, men)
	DreamRoster.dress(b, men)
	for i: int in range(a.size()):
		assert_eq(a[i].bodies, b[i].bodies, String(a[i].who))
		var body: String = a[i].bodies[0]
		if a[i].body != "":
			assert_eq(body, a[i].body, String(a[i].who))
		elif body != DreamRoster.WATCH_BODY:
			assert_true(DreamRoster.MEN.has(body), "%s wears %s" % [a[i].who, body])
		assert_ne(DreamSleeper.body_of(a[i].bodies), "", String(a[i].who))


func test_the_stand_ins_wear_every_body() -> void:
	var list: Array[DreamRoster.Entry] = DreamRoster.load_default()
	var bodies: Dictionary[String, bool] = {}
	var acts: Dictionary[int, bool] = {}
	for e: DreamRoster.Entry in DreamRoster.samples(list):
		bodies[e.bodies[0]] = true
		acts[e.act] = true
	for body: String in DreamRoster.MEN + DreamRoster.WOMEN:
		assert_true(bodies.has(body), body)
	for e: DreamRoster.Entry in list:
		assert_true(acts.has(e.act), "act %d" % e.act)
	assert_true(bodies.size() < 24, "few: %d" % bodies.size())
