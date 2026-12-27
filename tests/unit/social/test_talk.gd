extends TestCase
## One conversation without a scene (src/social/talk.gd): effects, the Cede, taking up a saved line, the dream.

var _reasons: Array[StringName] = []


func before_each() -> void:
	Game.new_game(1)
	_reasons.clear()
	assert_eq(TalkFixture.load_all(), [] as Array[String])


func after_each() -> void:
	TalkFixture.unload()
	Game.new_game(1)


func _talk(id: StringName = &"dlg_test") -> Talk:
	var t: Talk = Talk.new(TalkFixture.def(id))
	t.closed.connect(func(r: StringName) -> void: _reasons.append(r))
	return t


func test_lines_answers_and_every_effect() -> void:
	var standing: int = Game.state.run.standing_hundredths
	var pennies: int = Game.state.player.pennies
	var t: Talk = _talk()
	t.begin()
	assert_eq(t.line.text_key, &"DLG_TEST_FIRST")
	assert_eq(t.line.name_key, Content.actor(&"npc_baker").name_key)
	assert_eq(t.line.choice_keys.size(), 3)
	assert_eq(Game.state.dialogue.npc_id, &"npc_baker")
	assert_eq(Game.state.dialogue.node_id, &"first")
	assert_true(Game.flag(&"test_met"))
	assert_eq(Game.state.run.flags[&"test_count"], 3)
	assert_eq(Game.state.player.items[&"itm_arrow"], 4)
	assert_eq(Game.state.player.pennies, pennies + 5)
	assert_eq(Game.state.run.standing_hundredths, standing + 7)
	assert_true(Game.state.run.truths_found.has(&"tru_test"))
	t.select(-1)
	assert_eq(t.selected, 2, "round from the top to the bottom")
	t.select(1)
	assert_eq(t.selected, 0)
	t.choose(7)
	assert_eq(t.line.text_key, &"DLG_TEST_FIRST", "no such answer")
	t.confirm()
	assert_eq(t.line.text_key, &"DLG_TEST_SECOND")
	assert_eq(Game.state.player.items[&"itm_arrow"], 3)
	assert_eq(Game.state.player.pennies, pennies + 4, "5 - 2 + 1")
	assert_eq(Game.state.run.deed_counts["deed_errand:npc_baker"], 1)
	assert_true(Game.state.run.truths_spoken.has(&"tru_test"))
	assert_false(Game.state.run.flags.has(&"test_count"), "set to 0 is gone")
	assert_true(TalkFacts.gather(&"npc_baker").deeds.has(&"deed_errand"))
	assert_true(t.line.choice_keys.is_empty())
	t.confirm()
	assert_eq(t.line.text_key, &"DLG_TEST_THIRD")
	t.confirm()
	assert_eq(_reasons, [&"end"] as Array[StringName])
	assert_null(t.line)
	assert_false(t.is_open())
	assert_eq(Game.state.dialogue.npc_id, &"")
	t.close(&"forced")
	t.confirm()
	assert_eq(_reasons.size(), 1, "closing twice is harmless")


func test_the_facts_read_the_dead_without_making_people() -> void:
	Game.kill_npc(&"npc_priest", &"en_wolf#1", 0)
	Game.npc(&"npc_baker").obsessed_stage = 2
	var people: int = Game.state.npcs.size()
	var f: TalkFacts = TalkFacts.gather(&"npc_baker")
	assert_true(f.dead.has(&"npc_priest"))
	assert_eq(f.obsessed_stage, 2)
	TalkFacts.gather(&"npc_hunter")
	assert_eq(Game.state.npcs.size(), people)


func test_the_forced_answer_counts_and_uses_up_its_window() -> void:
	var t: Talk = _talk()
	t.begin()
	assert_eq(t.line.cede_sin, int(Enums.Sin.PRIDE))
	assert_eq(t.line.whisper_key, &"DLG_TEST_FIRST_W4")
	var before: int = Soul.sin_value(Enums.Sin.PRIDE)
	var r: CedeResult = t.cede()
	assert_true(r.ok)
	assert_eq(Soul.sin_value(Enums.Sin.PRIDE), before + 1)
	assert_eq(r.effect_id, CedeRules.PRIDE_INTIMIDATION)
	assert_false(Soul.is_effect_active(CedeRules.PRIDE_INTIMIDATION), "the one intimidation was this answer")
	assert_true(Soul.is_effect_active(CedeRules.PRIDE_NOTICE), "the church still notices")
	assert_true(Game.flag(&"test_forced"))
	assert_eq(t.line.text_key, &"DLG_TEST_FORCED")
	assert_false(t.cede().ok, "no temptation on this line")


## Whatever the sin and the settings: a talk with somebody under age never tempts (game-design.md 12.3).
func test_nobody_under_age_is_ever_part_of_a_temptation() -> void:
	var who: ActorDef = ActorDef.new()
	assert_true(CedeRules.talk_target_allowed(who))
	who.age_years = 16
	assert_false(CedeRules.talk_target_allowed(who))
	who.age_years = 0
	who.age_group = Enums.AgeGroup.CHILD
	assert_false(CedeRules.talk_target_allowed(who))
	var speaker: ActorDef = Content.actor(TalkFixture.def(&"dlg_test").npc_id)
	speaker.age_group = Enums.AgeGroup.CHILD
	var t: Talk = _talk()
	t.begin()
	var shown: int = t.line.cede_sin
	var r: CedeResult = t.cede()
	speaker.age_group = Enums.AgeGroup.ADULT
	assert_eq(shown, -1)
	assert_false(r.ok)


func test_there_is_no_temptation_when_soul_refuses() -> void:
	Game.state.run.ending = int(Enums.Ending.RENUNCIATION)
	var t: Talk = _talk()
	t.begin()
	assert_eq(t.line.cede_sin, -1)
	assert_eq(t.line.whisper_key, &"")
	assert_null(t.cede_context())
	assert_false(t.cede().ok)
	assert_eq(Soul.sin_value(Enums.Sin.PRIDE), 0)


func test_at_the_brink_the_forced_answer_is_surrender() -> void:
	Soul.debug_set_sin(Enums.Sin.PRIDE, 6)
	var t: Talk = _talk()
	t.begin()
	var r: CedeResult = t.cede()
	assert_true(r.surrendered)
	assert_eq(_reasons, [&"surrender"] as Array[StringName])
	assert_false(Game.flag(&"test_forced"), "nothing is said after that")


func test_a_saved_line_is_taken_up_without_doing_it_again() -> void:
	var t: Talk = _talk()
	t.begin()
	t.confirm()
	var text: Dictionary = JSON.parse_string(JSON.stringify(Game.state.to_dict()))
	var saved: GameState = GameState.from_dict(text)
	Game.state = saved
	assert_eq(Game.state.dialogue.node_id, &"second")
	var pennies: int = Game.state.player.pennies
	var deeds: int = Game.state.run.deed_counts["deed_errand:npc_baker"]
	var back: Talk = _talk()
	back.begin(Game.state.dialogue.node_id)
	assert_eq(back.line.text_key, &"DLG_TEST_SECOND")
	assert_eq(Game.state.player.pennies, pennies)
	assert_eq(Game.state.run.deed_counts["deed_errand:npc_baker"], deeds)
	back.confirm()
	assert_eq(back.line.text_key, &"DLG_TEST_THIRD")


func test_a_second_talk_takes_the_other_branch_and_a_loop_ends_it() -> void:
	Game.set_flag(&"test_met")
	var t: Talk = _talk()
	t.begin()
	assert_eq(t.line.text_key, &"DLG_TEST_AGAIN")
	t.choose(0)
	assert_eq(_reasons, [&"end"] as Array[StringName])


func test_a_dream_talk_offers_no_sin_and_writes_nothing() -> void:
	Clock.set_hour(12.0)
	var t: Talk = _talk(&"dlg_test_dream")
	t.begin()
	assert_eq(t.line.cede_sin, -1)
	assert_eq(t.line.choice_keys.size(), 2)
	assert_eq(Game.state.dialogue.npc_id, &"")
	assert_true(Game.flag(&"test_dreamt"))
