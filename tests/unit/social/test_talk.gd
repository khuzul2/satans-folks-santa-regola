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
	assert_eq(t.line.choice_keys.size(), 5, "three answers and the two standing rows")
	assert_eq(t.line.standing, 2)
	assert_eq(Game.state.dialogue.npc_id, &"npc_baker")
	assert_eq(Game.state.dialogue.node_id, &"first")
	assert_true(Game.flag(&"test_met"))
	assert_eq(Game.state.run.flags[&"test_count"], 3)
	assert_eq(Game.state.player.items[&"itm_arrow"], 4)
	assert_eq(Game.state.player.pennies, pennies + 5)
	assert_eq(Game.state.run.standing_hundredths, standing + 7)
	assert_true(Game.state.run.truths_found.has(&"tru_test"))
	t.select(-1)
	assert_eq(t.selected, 4, "round from the top to the bottom")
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
	assert_eq(t.line.choice_keys.size(), 4)
	assert_eq(t.line.standing, 2, "the standing rows are there in the dream too")
	assert_eq(Game.state.dialogue.npc_id, &"")
	assert_true(Game.flag(&"test_dreamt"))


const SILENCE_S: float = 1.6


func _silent() -> Talk:
	var t: Talk = _talk(&"dlg_test_silence")
	t.begin()
	return t


## Takes "Say nothing..." and lets the pause run out.
func _say_nothing(t: Talk) -> void:
	t.choose(t.line.choice_keys.find(Talk.SILENCE_KEY))
	assert_true(t.line.paused)
	t.tick(SILENCE_S + 0.01)


func test_the_standing_rows_come_under_every_answered_line() -> void:
	var t: Talk = _silent()
	assert_eq(t.line.choice_keys, [&"DLG_TEST_SILENCE_A_C1", &"DLG_TEST_SILENCE_A_C2", &"TALK_SILENCE",
			&"TALK_LEAVE"] as Array[StringName])
	assert_eq(t.selected, 0, "an answer is highlighted, never a standing row")
	assert_eq([tr(&"TALK_SILENCE"), tr(&"TALK_LEAVE")], ["Say nothing...", "Leave..."])
	t.choose(1)
	assert_eq(t.line.choice_keys, [&"TALK_SILENCE", &"TALK_LEAVE"] as Array[StringName], "no answer holds: still a way out")
	assert_eq(t.line.standing, 2)
	Game.set_flag(&"test_met")
	var plain: Talk = _talk()
	plain.begin(&"second")
	assert_eq([plain.line.standing, plain.line.choice_keys.size()], [0, 0], "a line that only goes on has none")


func test_no_standing_rows_at_a_counter_or_while_healed() -> void:
	Game.state.player.wound_points = 4
	var t: Talk = _talk(&"dlg_test_herbalist")
	t.begin()
	assert_eq(t.line.standing, 0)
	assert_false(t.line.choice_keys.has(Talk.SILENCE_KEY) or t.line.choice_keys.has(Talk.WALK_KEY))
	t.choose(t.line.choice_keys.find(&"SHOP_HEALING"))
	assert_eq([t.line.standing, t.line.choice_keys], [0, [Talk.STOP_KEY] as Array[StringName]])


func test_leaving_costs_nothing_and_says_nothing() -> void:
	var t: Talk = _silent()
	t.choose(3)
	assert_eq(_reasons, [&"left"] as Array[StringName])
	assert_false(TalkService.is_shut(&"npc_priest"))
	assert_true(Game.state.run.said.is_empty(), "leaving is not remembered")


func test_in_a_silence_nothing_counts_and_it_is_as_long_whatever_comes() -> void:
	for node: StringName in [&"b", &"a"] as Array[StringName]:      # one with a `silence` to go to, one without
		var t: Talk = _talk(&"dlg_test_silence")
		t.begin(node)
		var line: TalkLine = t.line
		assert_eq(line.cede_sin, int(Enums.Sin.PRIDE))
		t.choose(t.line.choice_keys.find(Talk.SILENCE_KEY))
		t.confirm()
		t.choose(0)
		t.select(1)
		assert_false(t.cede().ok, "no temptation in a silence")
		assert_null(t.cede_context())
		t.tick(SILENCE_S - 0.1)
		assert_true(t.line == line and line.paused, "the line stays, %s" % node)
		assert_true(Game.state.run.said.is_empty(), "nothing has happened yet")
		assert_eq(Game.state.dialogue.node_id, node, "a save now takes up this line")
		t.tick(0.11)
		assert_false(t.line == line, "over, %s" % node)
		assert_eq(Game.state.run.said.size(), 1)
		Game.state.run.said.clear()
		t.close(&"forced")
	assert_eq(Soul.sin_value(Enums.Sin.PRIDE), 0)


func test_silence_leads_on_through_forks_and_effects_and_in_the_end_is_enough() -> void:
	Clock.set_hour(9.0)
	var t: Talk = _talk(&"dlg_test_silence")
	t.begin(&"b")
	_say_nothing(t)
	assert_eq(t.line.text_key, &"DLG_TEST_SILENCE_C", "the fork was followed")
	assert_eq(Game.state.run.flags[&"test_silent"], 2, "and the node's effects done")
	_say_nothing(t)
	assert_eq(t.line.text_key, &"DLG_TEST_SILENCE_D", "chained")
	assert_false(TalkService.is_shut(&"npc_priest"))
	_say_nothing(t)
	assert_eq(t.line.text_key, &"DLG_TEST_SILENCE__ENOUGH")
	assert_true(t.line.choice_keys.is_empty(), "press to go on")
	assert_true(TalkService.is_shut(&"npc_priest"), "shut already: walking off changes nothing")
	assert_eq(Game.state.dialogue.npc_id, &"", "nothing to take up after a load")
	assert_true(_reasons.is_empty())
	t.confirm()
	assert_eq(_reasons, [&"enough"] as Array[StringName])


func test_shut_until_the_next_bell_also_over_a_save() -> void:
	Clock.set_hour(9.0)
	var from: float = Clock.absolute_hours()
	var t: Talk = _silent()
	_say_nothing(t)
	assert_almost(Game.npc(&"npc_priest").shut_until, from + 3.0, 0.001, "the bell of noon")
	var saved: Dictionary = JSON.parse_string(JSON.stringify(Game.state.to_dict()))
	Game.state = GameState.from_dict(saved)
	assert_true(TalkService.is_shut(&"npc_priest"), "after a load")
	Clock.set_hour(11.9)
	assert_true(TalkService.is_shut(&"npc_priest"))
	Clock.set_hour(12.0)
	assert_false(TalkService.is_shut(&"npc_priest"), "open with the bell")


func test_old_saves_have_nobody_shut_and_nothing_said() -> void:
	var old: GameState = GameState.from_json(FileAccess.get_file_as_string("res://tests/golden/saves/valley_v1.json"))
	assert_true(old.run.said.is_empty())
	for id: StringName in old.npcs:
		assert_eq(old.npcs[id].shut_until, -1.0)
	assert_eq(NpcState.from_dict({}).shut_until, -1.0)
	assert_false(NpcState.new().to_dict().has("shut_until"), "saves stay as they were")


func test_what_was_said_is_remembered_with_what_was_not() -> void:
	Clock.set_hour(9.0)
	var t: Talk = _silent()
	t.choose(0)
	t.cede()
	assert_eq(Game.state.run.said.size(), 2)
	var first: Dictionary = Game.state.run.said[0]
	assert_eq([first["npc"], first["node"], first["key"]], ["npc_priest", "a", "DLG_TEST_SILENCE_A_C1"])
	assert_eq(first["left"], ["DLG_TEST_SILENCE_A_C2"] as Array[String], "neither the hidden, the forced nor the standing")
	var at: float = first["at"]
	assert_almost(at, Clock.absolute_hours(), 0.01)
	var forced: Dictionary = Game.state.run.said[1]
	assert_eq([forced["node"], forced["key"]], ["b", "DLG_TEST_SILENCE_A_C4"], "answers_of keeps the keys")
	assert_eq(forced["left"], ["DLG_TEST_SILENCE_A_C1", "DLG_TEST_SILENCE_A_C2"] as Array[String])
	var saved: Dictionary = JSON.parse_string(JSON.stringify(Game.state.to_dict()))
	Game.state = GameState.from_dict(saved)
	assert_eq(Game.state.run.said.size(), 2)
	assert_eq(Game.state.run.said[1]["key"], "DLG_TEST_SILENCE_A_C4")
	Game.state.run.said.clear()
	for i: int in range(Talk.SAID_KEPT + 5):
		var again: Talk = _talk(&"dlg_test_silence")
		again.begin(&"a")
		again.choose(i % 2)
		again.close(&"forced")
	assert_eq(Game.state.run.said.size(), Talk.SAID_KEPT, "the newest stay")


func test_the_dream_and_counters_leave_no_trace_of_what_was_said() -> void:
	Game.state.player.pennies = 100
	var dream: Talk = _talk(&"dlg_test_dream")
	dream.begin()
	dream.choose(0)
	dream = _talk(&"dlg_test_dream")
	dream.begin()
	dream.choose(2)
	dream.tick(SILENCE_S + 0.1)
	assert_eq(dream.line.text_key, &"DLG_TEST_DREAM_B", "its line for a silence")
	assert_true(Game.npc(&"npc_baker").shut_until <= 0.0, "nobody is shut out by a dream")
	var shop: Talk = _talk(&"dlg_test_smith")
	shop.begin()
	shop.choose(0)
	assert_true(Game.state.run.said.is_empty())


func test_answers_of_is_the_same_answers() -> void:
	var def: DialogueDef = TalkFixture.def(&"dlg_test_silence")
	var a: DialogueNode = DialogueRules.node_of(def, &"a")
	var b: DialogueNode = DialogueRules.node_of(def, &"b")
	assert_eq(b.choices.size(), a.choices.size())
	for i: int in range(a.choices.size()):
		assert_eq([b.choices[i].text_key, b.choices[i].next_id, b.choices[i].cede_sin, b.choices[i].conditions.size()],
				[a.choices[i].text_key, a.choices[i].next_id, a.choices[i].cede_sin, a.choices[i].conditions.size()])
	assert_eq([a.silence_id, b.silence_id], [&"", &"turn"], "its own silence")


func test_a_dream_line_without_a_silence_ends_the_talk_and_shuts_nobody_out() -> void:
	var def: DialogueDef = TalkFixture.def(&"dlg_test_dream").duplicate_deep() as DialogueDef
	for n: DialogueNode in def.nodes:
		n.silence_id = &""
	var t: Talk = Talk.new(def)
	var reasons: Array[StringName] = []
	t.closed.connect(func(reason: StringName) -> void: reasons.append(reason))
	t.begin()
	t.choose(t.line.choice_keys.size() - 2)
	t.tick(SILENCE_S + 0.1)
	assert_eq(reasons, [&"enough"] as Array[StringName])
	assert_true(Game.npc(def.npc_id).shut_until <= 0.0)


func test_what_is_answered_is_told_as_it_stood_on_screen() -> void:
	var keys: Array[StringName] = []
	var t: Talk = _talk()
	t.answered.connect(func(k: StringName) -> void: keys.append(k))
	t.begin()
	var first: StringName = t.line.choice_keys[0]
	t.choose(0)
	assert_eq(keys, [first] as Array[StringName])
	t.choose(t.line.choice_keys.size() - 1)
	assert_eq(keys.size(), 1, "going away is no answer")
