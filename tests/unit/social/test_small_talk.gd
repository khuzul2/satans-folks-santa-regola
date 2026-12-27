extends TestCase
## Small talk (studio/talk/plan.md step 5): who has which lines (SmallTalkRules), over every person of the village, the words as
## committed, and what the builder refuses.


func before_each() -> void:
	Game.new_game(1)


func after_each() -> void:
	Game.new_game(1)


func _line(key: String, who: Array[StringName], conds: Array[Cond] = [], first: bool = false, greet: bool = false) -> SmallTalkLine:
	var l: SmallTalkLine = SmallTalkLine.new()
	l.text_key = StringName(key)
	l.who = who
	l.conditions = conds
	l.first = first
	l.greet = greet
	return l


func _blood() -> Array[Cond]:
	var c: CondBlood = CondBlood.new()
	c.min_amount = 0.05
	return [c]


func _pick(lines: Array[SmallTalkLine], facts: TalkFacts, roll: float, recent: Array[StringName] = [],
		greet: bool = false) -> StringName:
	var classes: Array[StringName] = [&"folk"]
	var got: SmallTalkLine = SmallTalkRules.pick(lines, classes, facts, greet, recent, roll)
	return &"" if got == null else got.text_key


func _keys(lines: Array[SmallTalkLine], facts: TalkFacts, recent: Array[StringName] = []) -> Dictionary[StringName, int]:
	var out: Dictionary[StringName, int] = {}
	for i: int in range(400):
		var key: StringName = _pick(lines, facts, i / 400.0, recent)
		out[key] = out.get(key, 0) + 1
	return out


func test_first_beats_the_rest_and_a_line_with_conditions_weighs_three() -> void:
	var lines: Array[SmallTalkLine] = [_line("plain", [&"folk"]), _line("blood", [&"folk"], _blood(), true),
			_line("status", [&"folk"], [CondStatus.new()]), _line("watch", [&"watch"]), _line("hail", [&"folk"], [], false, true)]
	var facts: TalkFacts = TalkFacts.new()
	var clean: Dictionary[StringName, int] = _keys(lines, facts)
	assert_eq(clean.size(), 2, str(clean))
	assert_eq(clean.get(&"status", 0), 300)
	assert_eq(clean.get(&"plain", 0), 100)
	facts.blood = 0.5
	assert_eq(_keys(lines, facts).keys(), [&"blood"], "blood goes before everything")
	assert_eq(_keys(lines, facts, [&"blood"]).keys(), [&"blood"], "said again when there is no other")
	assert_eq(_pick(lines, facts, 0.0, [], true), &"hail", "a greeting only from greetings")


func test_lines_said_lately_are_left_out_while_there_are_others() -> void:
	var lines: Array[SmallTalkLine] = [_line("a", [&"folk"]), _line("b", [&"folk"]), _line("c", [&"folk"])]
	var facts: TalkFacts = TalkFacts.new()
	assert_eq(_keys(lines, facts, [&"a", &"b"]).keys(), [&"c"])
	var all_said: Dictionary[StringName, int] = _keys(lines, facts, [&"a", &"b", &"c"])
	assert_eq(all_said.size(), 2, "all said: only this person's last stays out")
	assert_false(all_said.has(&"c"))


func test_weather_and_hours() -> void:
	var rain: CondWeather = CondWeather.new()
	rain.weathers = [Enums.Weather.RAIN, Enums.Weather.STORM]
	var facts: TalkFacts = TalkFacts.new()
	assert_false(DialogueRules.holds(rain, facts))
	facts.weather = Enums.Weather.STORM
	assert_true(DialogueRules.holds(rain, facts))
	rain.negate = true
	assert_false(DialogueRules.holds(rain, facts))
	Game.state.time.weather = Enums.Weather.FOG
	assert_eq(TalkFacts.gather(&"amb_01").weather, int(Enums.Weather.FOG))


func _person(age: int, group: Enums.AgeGroup = Enums.AgeGroup.ADULT) -> ActorDef:
	var def: ActorDef = ActorDef.new()
	def.id = &"amb_x"
	def.age_group = group
	def.age_years = age
	return def


func test_the_classes() -> void:
	var child: Enums.AgeGroup = Enums.AgeGroup.CHILD
	assert_eq(SmallTalkRules.classes_of(_person(3, child), &"", &"f"), [&"small"] as Array[StringName])
	assert_eq(SmallTalkRules.classes_of(_person(6, child), &"", &"m"), [&"small"] as Array[StringName])
	assert_eq(SmallTalkRules.classes_of(_person(7, child), &"", &"m"), [&"child"] as Array[StringName])
	assert_eq(SmallTalkRules.classes_of(_person(12, child), &"", &"m"), [&"child"] as Array[StringName])
	assert_eq(SmallTalkRules.classes_of(_person(13, child), &"", &"f"), [&"youth"] as Array[StringName])
	assert_eq(SmallTalkRules.classes_of(_person(16, child), &"", &"f"), [&"youth"] as Array[StringName])
	assert_eq(SmallTalkRules.classes_of(_person(0, child), &"old", &"f"), [] as Array[StringName], "no age, no word")
	assert_eq(SmallTalkRules.classes_of(_person(16), &"grown", &"m"), [&"youth"] as Array[StringName], "the years count")
	assert_eq(SmallTalkRules.classes_of(_person(0), &"old", &"f"), [&"folk", &"old", &"woman"] as Array[StringName])
	assert_eq(SmallTalkRules.classes_of(_person(0), &"grown", &"m"), [&"folk", &"man"] as Array[StringName])
	assert_eq(SmallTalkRules.classes_of(Content.actor(&"npc_captain"), &"grown", &"m"), [&"npc_captain"] as Array[StringName])
	var watch: ActorDef = _person(0)
	watch.combat_profile = &"en_watchman"
	assert_eq(SmallTalkRules.classes_of(watch, &"grown", &"m"), [&"watch"] as Array[StringName])


func _lines() -> Array[SmallTalkLine]:
	return (Content.get_def(SmallTalkDef.ID) as SmallTalkDef).lines


## Many states of the world, so that every condition of the words holds in some of them.
func _worlds() -> Array[TalkFacts]:
	var out: Array[TalkFacts] = []
	for status: int in range(-2, 3):
		for shadow: int in range(1, 7):
			for hour: float in [2.0, 6.0, 8.0, 10.0, 17.0, 18.0, 22.0]:
				var f: TalkFacts = TalkFacts.new()
				f.status = status
				f.shadow = shadow
				f.hour = hour
				f.weather = (out.size() % 5)
				f.blood = 0.5 if out.size() % 4 == 0 else 0.0
				if out.size() % 3 == 0:
					f.flags[&"dream_met_mestema"] = 1
					f.deeds[&"deed_body_found"] = true
					f.dead[&"npc_blacksmith"] = true
				out.append(f)
	return out


## GD 12.3: nobody under 17 gets a grown person's line, nobody grown a child's; infants say nothing.
func test_every_person_of_the_village_keeps_to_their_own_lines() -> void:
	var looks: VillageLooks = VillageLooks.load_default()
	var worlds: Array[TalkFacts] = _worlds()
	var children: int = 0
	var grown: int = 0
	for res: Resource in Content.all_of(ActorDef):
		var def: ActorDef = res as ActorDef
		var id: String = String(def.id)
		if not (id.begins_with("amb_") or id.begins_with("npc_")):
			continue
		var young: bool = not CedeRules.talk_target_allowed(def)
		var row: Dictionary = looks.people.get(id, {})
		var classes: Array[StringName] = SmallTalkRules.classes_of(def, StringName(str(row.get("stage", ""))),
				StringName(str(row.get("sex", looks.child_sex.get(id, "")))))
		children += 1 if young else 0
		grown += 0 if young else 1
		if def.infant:
			assert_eq(classes, [] as Array[StringName], id + " is an infant")
		elif young:
			assert_eq(classes.size(), 1, id)
			assert_true(SmallTalkRules.CHILD_CLASSES.has(classes[0]), id)
			assert_true(SmallTalkRules.has_lines(_lines(), classes, false), id + " has something to say")
		for greet: bool in [false, true]:
			for i: int in range(worlds.size()):
				var line: SmallTalkLine = SmallTalkRules.pick(_lines(), classes, worlds[i], greet, [], fposmod(i * 0.37, 1.0))
				if line == null:
					continue
				for who: StringName in line.who:
					assert_eq(SmallTalkRules.CHILD_CLASSES.has(who), young, "%s got %s" % [id, line.text_key])
	assert_true(children >= 18, "the children were there: %d" % children)
	assert_true(grown >= 60, "the grown were there: %d" % grown)


func test_the_words_have_a_plain_line_for_every_class() -> void:
	for who: StringName in SmallTalkRules.GROWN_CLASSES + SmallTalkRules.CHILD_CLASSES:
		assert_true(_lines().any(func(l: SmallTalkLine) -> bool:
			return l.who.has(who) and not l.greet and l.conditions.is_empty()), str(who))
	for line: SmallTalkLine in _lines():
		assert_ne(tr(line.text_key), String(line.text_key), "the words are loaded")


func _errors(lines: String) -> String:
	var build: DialogueBuild = DialogueBuild.new()
	build.build({} as Dictionary[String, String], "{\"lines\":[%s]}" % lines)
	return "; ".join(build.errors)


func test_what_the_builder_refuses() -> void:
	var fine: String = "{\"who\":[\"folk\"],\"say\":\"x\"}"
	assert_eq(_errors(fine), "")
	assert_true(_errors("{\"who\":[\"pope\"],\"say\":\"x\"}").contains("nobody is"))
	assert_true(_errors("{\"who\":[\"npc_nobody\"],\"say\":\"x\"}").contains("nobody is"))
	assert_true(_errors("{\"who\":[],\"say\":\"x\"}").contains("`who`"))
	assert_true(_errors("{\"who\":[\"folk\"],\"say\":\" \"}").contains("no words"))
	assert_true(_errors(fine + ",{\"who\":[\"old\",\"folk\"],\"say\":\"x\"}").contains("twice"))
	assert_eq(_errors(fine + ",{\"who\":[\"watch\"],\"say\":\"x\"}"), "", "the same words for others")
	assert_true(_errors("{\"who\":[\"folk\"],\"say\":\"x\",\"if\":[{\"blood\":0.1}]}").contains("no line without conditions"))
	assert_eq(_errors("{\"who\":[\"folk\"],\"greet\":true,\"say\":\"x\",\"if\":[{\"blood\":0.1}]},{\"who\":[\"folk\"],\"say\":\"y\"}"), "")
	assert_true(_errors("{\"who\":[\"folk\"],\"say\":\"x\",\"do\":[{\"flag\":\"a\"}]}").contains("unknown key"))
	assert_true(_errors("{\"who\":[\"folk\",\"child\"],\"say\":\"x\"}").contains("children and by grown"))
	assert_true(_errors("{\"who\":[\"folk\"],\"say\":\"x\",\"if\":[{\"weather\":[\"snow\"]}]}").contains("no such weather"))


func test_a_key_stands_for_the_words_not_the_place() -> void:
	var one: DialogueBuild = DialogueBuild.new()
	var two: DialogueBuild = DialogueBuild.new()
	one.build({} as Dictionary[String, String], "{\"lines\":[{\"who\":[\"folk\"],\"say\":\"x\"}]}")
	two.build({} as Dictionary[String, String], "{\"lines\":[{\"who\":[\"folk\"],\"say\":\"new\"},{\"who\":[\"folk\"],\"say\":\"x\"}]}")
	assert_true(two.small_csv.contains(one.small_csv.get_slice("\n", 1)), one.small_csv)
