extends TestCase
## The confessional and Mass (studio/talk/plan.md step 6) without a scene: who comes, the new conditions and effects, the walk
## through every line of the three talks in the box, what is true by morning and Mass. The words are those as committed.

const VOICES: Array[StringName] = [&"priest", &"unholy", &"guest"]

var _mass: Mass = null


func before_each() -> void:
	Game.new_game(1)


func after_each() -> void:
	if _mass != null:
		_mass.free()
		_mass = null
	Game.new_game(1)


func _tuning() -> ConfessionalTuning:
	return Confessions.tuning()


## The clock to an hour of `day`, without a bell.
func _at(day: int, hour: float) -> void:
	Game.state.time.day = day
	Game.state.time.hour = hour


func _deed(id: StringName, witnesses: int = 1, subject: StringName = &"amb_01") -> void:
	Soul.commit_deed(id, Vector3(5.0, 0.0, 5.0), witnesses, subject)


func _def(voice: StringName) -> DialogueDef:
	return Content.get_def(Confessional.TALKS[voice]) as DialogueDef


func _talk(voice: StringName) -> Talk:
	var t: Talk = Talk.new(_def(voice))
	t.begin()
	return t


func _body(subject: StringName) -> Evidence:
	var e: Evidence = Evidence.new()
	e.kind = Enums.EvidenceKind.BODY
	e.subject_id = subject
	Game.add_evidence(e)
	return e


# --- who comes ---------------------------------------------------------------------------------------------------------

func _who(hour: float, here: bool = true, fit: bool = true, had: Array[StringName] = [], more: bool = true) -> StringName:
	return ConfessionalRules.who(hour, here, fit, had, more, _tuning())


func test_who_comes_at_which_hour() -> void:
	for hour: float in [5.0, 7.9, 9.25, 14.0, 19.9]:
		assert_eq(_who(hour), &"priest", str(hour))
		assert_eq(_who(hour, false), &"guest", str(hour))
	for hour: float in [8.0, 9.0, 9.2]:
		assert_eq(_who(hour), &"", "Mass: %s" % hour)
		assert_eq(_who(hour, false), &"", "Mass without him: %s" % hour)
	for hour: float in [20.0, 23.0, 0.0, 4.9]:
		assert_eq(_who(hour), &"unholy", str(hour))
		assert_eq(_who(hour, false, false), &"unholy", str(hour))


func test_each_once_and_not_the_priest_when_he_is_not_fit() -> void:
	assert_eq(_who(12.0, true, true, [&"priest"] as Array[StringName]), &"", "no guest beside a living priest")
	assert_eq(_who(12.0, true, false), &"", "not fit: nobody, not a guest")
	assert_eq(_who(12.0, false, true, [&"guest"] as Array[StringName]), &"")
	assert_eq(_who(12.0, false, true, [] as Array[StringName], false), &"", "the four are heard")
	assert_eq(_who(23.0, true, true, [&"unholy"] as Array[StringName]), &"")


func test_a_night_runs_from_noon_to_noon() -> void:
	# absolute hours run from 05:00: 22:00 of day 0 is 17, 02:00 the same night is 21, noon the next day 31
	assert_eq(ConfessionalRules.night_of(17.0), ConfessionalRules.night_of(21.0))
	assert_eq(ConfessionalRules.night_of(17.0), ConfessionalRules.night_of(30.9))
	assert_ne(ConfessionalRules.night_of(17.0), ConfessionalRules.night_of(31.0))


# --- kinds, conditions, effects ----------------------------------------------------------------------------------------

func test_guilt_is_what_was_done_and_not_told() -> void:
	assert_eq(Confessions.guilt(), [] as Array[StringName])
	_deed(&"deed_murder")
	_deed(&"deed_theft")
	assert_eq(Confessions.guilt(), [&"blood", &"taken"] as Array[StringName])
	Confessions.confess(&"blood")
	assert_eq(Confessions.guilt(), [&"taken"] as Array[StringName])
	_deed(&"deed_murder", 1, &"amb_02")
	assert_eq(Confessions.guilt(), [&"blood", &"taken"] as Array[StringName], "done again")


func test_a_rumour_is_of_the_kind_of_its_deeds() -> void:
	var kinds: Dictionary[StringName, StringName] = {&"rum_butcher": &"blood", &"rum_red": &"blood", &"rum_fist": &"hand",
			&"rum_fingers": &"taken", &"rum_draught": &"taken", &"rum_flour": &"", &"rum_asker": &"", &"rum_bishop": &""}
	for id: StringName in kinds:
		assert_eq(ConfessionalRules.rumour_kind(Rumours.def_of(id), _tuning()), kinds[id], String(id))


func test_stains_are_rumours_or_a_body_nobody_found() -> void:
	assert_eq(Confessions.stains(), [] as Array[StringName])
	Rumours.start(&"rum_fist", false)
	assert_eq(Confessions.stains(), [&"hand"] as Array[StringName])
	_body(&"amb_03")
	assert_eq(Confessions.stains(), [&"hand"] as Array[StringName], "somebody else's work")
	_deed(&"deed_murder", 0, &"amb_03")
	assert_eq(Confessions.stains(), [&"blood", &"hand"] as Array[StringName])


func test_the_new_conditions() -> void:
	var facts: TalkFacts = TalkFacts.new()
	facts.sins = [2, 1, 3, 0] as Array[int]
	facts.guilt = [&"night"] as Array[StringName]
	var guilt: CondGuilt = CondGuilt.new()
	guilt.kind = &"any"
	assert_true(DialogueRules.holds(guilt, facts))
	guilt.kind = &"blood"
	assert_false(DialogueRules.holds(guilt, facts))
	var stain: CondStain = CondStain.new()
	stain.kind = &"any"
	assert_false(DialogueRules.holds(stain, facts))
	facts.stains = [&"hand"] as Array[StringName]
	assert_true(DialogueRules.holds(stain, facts))
	var sins: CondSins = CondSins.new()
	sins.min_total = 6
	assert_true(DialogueRules.holds(sins, facts))
	sins.min_total = 7
	assert_false(DialogueRules.holds(sins, facts))
	assert_false(DialogueRules.holds(CondBrink.new(), facts))
	assert_false(DialogueRules.holds(CondPenance.new(), facts))
	facts.penance = 1
	assert_true(DialogueRules.holds(CondPenance.new(), facts))
	Soul.debug_set_sin(Enums.Sin.LUST, Soul.sin_tuning.brink_at)
	assert_true(TalkFacts.gather(&"npc_priest").brink)


func test_penance_is_the_greater_and_is_saved_with_the_rest() -> void:
	Confessions.owe(3)
	Confessions.owe(1)
	assert_eq(Game.state.run.penance, 3)
	Confessions.grant_grace()
	Confessions.by_morning(&"smith")
	Game.state.run.unburdens.append(&"hand")
	Game.state.run.confessed[&"blood"] = 2
	Game.state.run.box_had[&"unholy"] = 1
	Game.state.run.box_inside = true
	Game.state.run.crime = {"x": 1.0, "y": 0.0, "z": 2.0, "at": 30.0}
	Game.state.run.mass_day = 2
	Game.state.run.mass_heard_h = 0.5
	var saved: Dictionary = JSON.parse_string(JSON.stringify(Game.state.run.to_dict()))
	var back: RunState = RunState.from_dict(saved)
	assert_eq(JSON.stringify(back.to_dict()), JSON.stringify(Game.state.run.to_dict()))
	assert_eq([back.penance, back.grace_day, back.lies, back.unburdens, back.box_inside],
			[3, Clock.day(), [&"smith"] as Array[StringName], [&"hand"] as Array[StringName], true])
	var fresh: Dictionary = RunState.new().to_dict()
	for key: String in ["confessed", "penance", "grace_day", "unburdens", "lies", "box_had", "box_inside", "crime", "mass_day"]:
		assert_false(fresh.has(key), key)


func test_grace_holds_until_the_dawn() -> void:
	Soul.debug_set_shadow(3)
	Soul.debug_set_sin(Enums.Sin.IRE, 3)
	var ctx: CedeContext = CedeContext.new()
	ctx.situation = Enums.CedeSituation.EXPLORE
	_at(1, 23.0)
	Confessions.grant_grace()
	assert_false(Soul.begin_temptation(Enums.Sin.IRE, ctx))
	_at(1, 3.0)
	assert_false(Soul.begin_temptation(Enums.Sin.IRE, ctx), "still the same night")
	assert_eq(Soul.can_cede(Enums.Sin.IRE, _combat()), Enums.CedeRefusal.NONE, "a Cede of one's own will stays")
	_at(2, 5.1)
	assert_true(Soul.begin_temptation(Enums.Sin.IRE, ctx))
	Soul.cancel_temptation()


func _combat() -> CedeContext:
	var ctx: CedeContext = CedeContext.new()
	ctx.situation = Enums.CedeSituation.COMBAT
	return ctx


# --- by morning --------------------------------------------------------------------------------------------------------

func test_unburdening_raises_the_sin_now_and_takes_the_heaviest_rumour_and_the_name_at_dawn() -> void:
	Rumours.start(&"rum_butcher", false)
	Rumours.start(&"rum_red", false)
	Game.state.run.known_as = &"rum_butcher"
	var ire: int = Soul.sin_value(Enums.Sin.IRE)
	Confessions.unburden(&"blood")
	assert_eq(Soul.sin_value(Enums.Sin.IRE), ire + 1)
	assert_true(Rumours.is_running(&"rum_butcher"), "not before morning")
	Confessions.on_day(1)
	assert_false(Rumours.is_running(&"rum_butcher"))
	assert_true(Rumours.is_running(&"rum_red"))
	assert_eq(Game.state.run.known_as, &"")
	Confessions.unburden(&"taken")
	assert_eq(Soul.sin_value(Enums.Sin.AVARICE), 1)
	Game.state.run.known_as = &"rum_red"
	Rumours.start(&"rum_fingers", false)
	Confessions.on_day(2)
	assert_false(Rumours.is_running(&"rum_fingers"))
	assert_eq(Game.state.run.known_as, &"rum_red", "another kind's name stays")


func test_blood_that_nobody_talks_of_takes_one_body() -> void:
	_deed(&"deed_murder", 0, &"amb_03")
	_deed(&"deed_murder", 0, &"amb_04")
	Game.state.run.rumours.clear()
	_body(&"amb_03")
	_body(&"amb_04")
	Confessions.unburden(&"blood")
	Confessions.on_day(1)
	assert_eq(Game.state.world.evidence.size(), 1)
	assert_eq(Game.state.world.evidence[0].subject_id, &"amb_04")


func test_the_flour_burns_for_one_day() -> void:
	Confessions.by_morning(&"flour")
	var standing: int = Game.state.run.standing_hundredths
	assert_false(Game.flag(&"flour_burned"))
	Confessions.on_day(1)
	assert_true(Game.flag(&"flour_burned") and Game.flag(&"lie_came_true"))
	assert_true(Rumours.is_running(&"rum_flour"))
	assert_eq(Game.state.run.standing_hundredths, standing - 25)
	var t: Talk = Talk.new(Content.get_def(TalkService.dialogue_for(&"npc_baker")) as DialogueDef)
	t.begin()
	assert_eq(t.line.text_key, &"DLG_BAKER_BURNT")
	assert_eq(t.line.choice_keys.size(), 0, "he sells and tells nothing")
	t.close(&"left")
	Confessions.on_day(2)
	assert_false(Game.flag(&"flour_burned"))


func test_the_smith_is_robbed() -> void:
	var pennies: int = Game.state.player.pennies
	Confessions.by_morning(&"smith")
	Confessions.on_day(1)
	assert_eq(Game.state.player.pennies, pennies + 6)
	assert_true(Game.flag(&"robbed_blacksmith") and Game.flag(&"lie_came_true"))
	assert_eq(Game.state.run.deed_counts.get("deed_theft:npc_blacksmith", 0), 1)


func test_a_man_dies_and_never_a_child_or_one_of_the_cast() -> void:
	var people: Dictionary[StringName, Dictionary] = Confessions.people()
	var may: Array[StringName] = ConfessionalRules.may_die(people)
	assert_true(may.size() >= 3, str(may))
	var houses: Array[String] = []
	for id: StringName in people:
		if people[id]["child"]:
			houses.append(str(people[id]["house"]))
	assert_true(houses.size() >= 18, "the children and their roofs are read")
	for id: StringName in may:
		var def: ActorDef = Content.actor(id)
		assert_false(ChildRules.is_child(def), String(id))
		assert_true(def.age_years == 0 or def.age_years >= ChildRules.ADULT_AGE, String(id))
		assert_true(String(id).begins_with("amb_"), "%s has a role" % id)
		assert_ne(def.combat_profile, VillageRules.WATCH_PROFILE, String(id))
		assert_eq(people[id]["sex"], "m", String(id))
		if people[id]["stage"] != "young":
			assert_false(houses.has(str(people[id]["house"])), "%s may be a father" % id)
	var died: Dictionary[StringName, bool] = {}
	for seed_value: int in range(1, 25):
		Game.new_game(seed_value)
		Confessions.by_morning(&"man")
		Confessions.on_day(1)
		assert_eq(Game.state.valley.dead_npcs.size(), 1)
		var who: StringName = Game.state.valley.dead_npcs.keys()[0]
		died[who] = true
		assert_true(may.has(who), String(who))
		assert_eq(Game.state.run.deed_counts.get("deed_murder:" + String(who), 0), 1, "as killed by the player")
		assert_true(Game.flag(&"lie_came_true"))
		assert_eq(Game.state.valley.burial_days.size(), 1)
	assert_true(died.size() > 1, "the stream chooses")


# --- the talks in the box ----------------------------------------------------------------------------------------------

func _world(world: String) -> void:
	Game.new_game(1)
	Soul.debug_set_shadow(2)
	match world:
		"fresh", "guest_fresh":
			pass
		"met":
			Game.set_flag(&"met_box_priest")
			Game.set_flag(&"met_box_unholy")
		"turned":
			Game.set_flag(&"met_box_priest")
			Game.set_flag(&"priest_confessed")
		"owes":
			Game.set_flag(&"met_box_priest")
			Confessions.owe(1)
		"blood":
			Game.set_flag(&"met_box_priest")
			Game.set_flag(&"met_box_unholy")
			for id: StringName in [&"deed_murder", &"deed_violence", &"deed_theft", &"deed_offering"] as Array[StringName]:
				_deed(id)
		"hand":
			Game.set_flag(&"met_box_priest")
			Game.set_flag(&"met_box_unholy")
			for id: StringName in [&"deed_violence", &"deed_theft", &"deed_offering"] as Array[StringName]:
				_deed(id)
		"stained":                         # what the valley already says of the player
			Game.set_flag(&"met_box_unholy")
			for id: StringName in [&"rum_butcher", &"rum_fist", &"rum_fingers"] as Array[StringName]:
				Rumours.start(id, false)
		"sinful":
			Game.set_flag(&"met_box_priest")
			Soul.debug_set_sin(Enums.Sin.PRIDE, 3)
			Soul.debug_set_sin(Enums.Sin.IRE, 3)
		"some_sin":
			Game.set_flag(&"met_box_priest")
			Soul.debug_set_sin(Enums.Sin.PRIDE, 1)
		"knows":
			Game.set_flag(&"met_box_priest")
			Game.set_flag(&"met_box_unholy")
			Game.set_flag(&"heard_he_reads")
			Game.add_item(&"itm_baron_letter", 1)
		"posted":
			Game.set_flag(&"met_box_unholy")
			Game.set_flag(&"heard_he_reads")
			Game.set_flag(&"heard_posted_once")
		"dead":
			Game.set_flag(&"met_box_unholy")
			Game.state.valley.dead_npcs[&"npc_priest"] = 0
		"believed":
			Game.set_flag(&"met_box_unholy")
			Game.set_flag(&"lie_came_true")
		"brink":
			Soul.debug_set_sin(Enums.Sin.IRE, Soul.sin_tuning.brink_at)
		"guest_bed":
			Game.set_flag(&"box_heard_stone")
		"guest_gate":
			Game.set_flag(&"box_heard_stone")
			Game.set_flag(&"box_heard_bed")
		"guest_hand":
			Game.set_flag(&"box_heard_stone")
			Game.set_flag(&"box_heard_bed")
			Game.set_flag(&"box_heard_gate")
	Game.state.player.pennies = 20


func _press(t: Talk, action: int) -> void:
	if action == -1:
		t.confirm()
	else:
		t.choose(action)
	if t.is_open() and t.line.paused:
		t.tick(100.0)


func test_every_line_of_the_three_talks_is_reached_and_none_is_a_dead_end() -> void:
	var worlds: Array[String] = ["fresh", "met", "turned", "owes", "blood", "hand", "sinful", "some_sin", "knows", "posted", "dead",
			"believed", "brink", "stained", "guest_bed", "guest_gate", "guest_hand"]
	for voice: StringName in VOICES:
		var shown: Dictionary[String, bool] = {}
		for world: String in worlds:
			var seen: Dictionary[String, bool] = {}
			var todo: Array[Array] = [[]]
			while not todo.is_empty():
				var path: Array = todo.pop_back()
				_world(world)
				var t: Talk = _talk(voice)
				for action: int in path:
					_press(t, action)
				if not t.is_open():
					continue
				shown[String(t.line.text_key)] = true
				assert_eq(t.line.cede_sin, -1)
				assert_eq(Game.state.dialogue.npc_id, &"", "a talk in the box is not taken up after a load")
				var look: String = "%s %s" % [t.line.text_key, str(t.line.choice_keys)]
				if seen.has(look):
					continue
				seen[look] = true
				assert_true(path.size() < 30, "%s %s goes on and on" % [voice, world])
				if t.line.choice_keys.is_empty():
					todo.append(path + [-1])
				for i: int in range(t.line.choice_keys.size()):
					todo.append(path + [i])
		var missed: Array[String] = []
		for node: DialogueNode in _def(voice).nodes:
			if node.text_key != &"" and not shown.has(String(node.text_key)):
				missed.append(String(node.text_key))
		assert_eq(missed, [] as Array[String], String(voice))


func test_the_box_talks_are_nobodys_talk_of_the_day_and_have_their_own_names() -> void:
	for voice: StringName in VOICES:
		assert_eq(_def(voice).box, voice)
		assert_eq(_def(voice).enough_key, &"")
		assert_eq(_def(voice).last.size(), 0)
		assert_ne(tr(_talk(voice).line.name_key), String(_talk(voice).line.name_key))
	assert_eq(TalkService.dialogue_for(&"npc_priest"), &"dlg_priest")
	assert_eq(TalkService.dialogue_for(&"npc_unholy"), &"")
	assert_eq(tr(_talk(&"unholy").line.name_key), "The Unholy")


func test_a_silence_without_a_node_ends_it_and_shuts_nobody() -> void:
	_world("knows")
	var t: Talk = _talk(&"priest")
	while t.line.choice_keys.is_empty():
		t.confirm()
	for i: int in range(3):                                # ask, waits, then the line without answers
		if t.is_open() and not t.line.choice_keys.is_empty():
			_press(t, t.line.choice_keys.find(Talk.SILENCE_KEY))
	while t.is_open():
		t.confirm()
	assert_true(Game.flag(&"heard_he_reads"))
	_world("met")
	var u: Talk = _talk(&"guest")
	while u.line.choice_keys.is_empty():
		u.confirm()
	_press(u, u.line.choice_keys.find(Talk.SILENCE_KEY))
	assert_true(u.is_open(), "this line has a way on")
	assert_false(TalkService.is_shut(&"npc_box_guest"))


## Takes the answer whose English words start like this; lines without answers are pressed on.
func _ask(t: Talk, start: String) -> void:
	while t.is_open() and t.line.choice_keys.is_empty():
		t.confirm()
	for i: int in range(t.line.choice_keys.size()):
		if tr(t.line.choice_keys[i]).begins_with(start):
			t.choose(i)
			return
	fail("no answer '%s' on %s" % [start, t.line.text_key])


func _through(t: Talk) -> void:
	while t.is_open() and t.line.choice_keys.is_empty():
		t.confirm()


func test_what_the_answers_do() -> void:
	# a killing told to the priest
	_world("blood")
	var t: Talk = _talk(&"priest")
	_ask(t, "I have something")
	_ask(t, "I have killed")
	_through(t)
	assert_false(Confessions.guilt().has(&"blood"))
	assert_eq([Game.state.run.penance, Game.state.run.grace_day], [3, Clock.day()])
	# the letter and Truth 7
	_world("knows")
	t = _talk(&"priest")
	_ask(t, "Push the Baron")
	while t.is_open() and t.line.choice_keys.is_empty():
		t.confirm()
	assert_true(Game.state.run.truths_found.has(&"tru_voices"))
	assert_true(Game.flag(&"priest_confessed") and not Game.flag(&"betrayed_hunter"))
	assert_false(Game.has_item(&"itm_baron_letter"))
	# nothing, said by one who has done nothing people know of
	_world("some_sin")
	t = _talk(&"priest")
	_ask(t, "Nothing, Father")
	_through(t)
	assert_true(Rumours.is_running(&"rum_bishop"))
	assert_eq(Game.state.run.rumour_told_day, -1, "not the player's telling")
	assert_eq(Game.state.run.rumours[&"rum_bishop"]["told_by_player"], false)
	# the Unholy takes a rumour, and gives a lie
	_world("met")
	Rumours.start(&"rum_fist", false)
	t = _talk(&"unholy")
	_ask(t, "I'll tell you")
	_ask(t, "Take the blows")
	_through(t)
	assert_eq(Game.state.run.unburdens, [&"hand"] as Array[StringName])
	assert_eq(Soul.sin_value(Enums.Sin.IRE), 1)
	_world("met")
	t = _talk(&"unholy")
	_ask(t, "I killed a man")
	_ask(t, "Nobody anybody")
	_through(t)
	assert_eq(Game.state.run.lies, [&"man"] as Array[StringName])


# --- Mass --------------------------------------------------------------------------------------------------------------

## Game time goes from `from` to `to` (hours of day 1) in steps, with the player there or not.
func _hours(from: float, to: float, there: bool) -> void:
	var hour: float = from
	while hour < to - 0.0001:
		hour = minf(hour + 0.05, to)
		_at(1, hour)
		_mass.tick(there)


func _mass_day(from: float = 7.9) -> void:
	Game.new_game(1)
	if _mass == null:
		_mass = Mass.new()
	_at(1, from)
	_mass.tick(false)


func _masses() -> int:
	return Game.state.run.deed_counts.get("deed_mass:", 0)


func test_mass_heard_whole_or_nearly() -> void:
	_mass_day()
	_hours(7.9, 9.2, true)
	assert_eq(_masses(), 1)
	_mass_day()
	_hours(7.9, 8.15, false)
	_hours(8.15, 9.2, true)
	assert_eq(_masses(), 1, "late, with most of it left")


func test_mass_not_heard() -> void:
	_mass_day()
	_hours(7.9, 8.4, false)
	_hours(8.4, 9.2, true)
	assert_eq(_masses(), 0, "too late")
	_mass_day()
	_hours(7.9, 8.95, true)
	_hours(8.95, 9.2, false)
	assert_eq(_masses(), 0, "gone before the end")
	_mass_day()
	_at(1, 9.1)                                            # the clock is set over the hour
	_mass.tick(true)
	assert_eq(_masses(), 0, "a jump is absence")
	_mass_day()
	Game.state.valley.dead_npcs[&"npc_priest"] = 0
	_hours(7.9, 9.2, true)
	assert_eq(_masses(), 0, "no priest, no Mass")


func test_a_mass_heard_pays_the_penance_and_the_last_one_does_good() -> void:
	_mass_day()
	Confessions.owe(1)
	var standing: int = Game.state.run.standing_hundredths
	_hours(7.9, 9.2, true)
	assert_eq(Game.state.run.penance, 0)
	assert_eq(Game.state.run.standing_hundredths, standing + 10, "nobody stood by to see the deed")
	_mass_day()
	Confessions.owe(3)
	_hours(7.9, 9.2, true)
	assert_eq(Game.state.run.penance, 2)
	assert_eq(Game.state.run.standing_hundredths, 0)
