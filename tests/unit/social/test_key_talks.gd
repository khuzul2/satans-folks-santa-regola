extends TestCase
## The talks of the key people as the writer left them (content/dialogue): what each temptation and each lead brings.


func before_each() -> void:
	Game.new_game(1)


func after_each() -> void:
	Game.new_game(1)


func _talk(npc_id: StringName) -> Talk:
	var t: Talk = Talk.new(Content.get_def(TalkService.dialogue_for(npc_id)) as DialogueDef)
	t.begin()
	return t


## Takes the answer whose English text starts like this.
func _answer(t: Talk, start: String) -> void:
	for i: int in range(t.line.choice_keys.size()):
		if tr(t.line.choice_keys[i]).begins_with(start):
			t.choose(i)
			return
	fail("no answer '%s' on %s" % [start, t.line.text_key])


func test_the_smith_parts_with_the_crossbow_for_ten() -> void:
	var t: Talk = _talk(&"npc_blacksmith")
	_answer(t, "What do you sell")
	t.choose(t.line.choice_keys.find(&"WPN_CROSSBOW_NAME"))
	assert_eq(t.line.cede_sin, int(Enums.Sin.AVARICE))
	assert_true(t.cede().ok)
	assert_true(Arsenal.is_owned(&"wpn_crossbow"))
	assert_eq(Game.state.player.pennies, 2, "twelve less ten")
	assert_eq(Soul.sin_value(Enums.Sin.AVARICE), 1)


func test_the_housekeeper_tells_under_lust_and_is_obsessed() -> void:
	var t: Talk = _talk(&"npc_housekeeper")
	_answer(t, "There is a page")
	_answer(t, "But you know")
	assert_eq(t.line.cede_sin, int(Enums.Sin.LUST))
	assert_true(t.cede().ok)
	t.confirm()
	assert_true(Game.state.run.truths_found.has(&"tru_names"))
	assert_eq(Game.npc(&"npc_housekeeper").obsessed_stage, 1)
	var she: ActorDef = Content.actor(&"npc_housekeeper")
	assert_true(CedeRules.lust_target_allowed(she) and she.age_group == Enums.AgeGroup.ADULT)


func test_the_herbalist_and_the_smith_open_only_to_who_heard_them_dream() -> void:
	for npc_id: StringName in [&"npc_herbalist", &"npc_blacksmith"] as Array[StringName]:
		_talk(npc_id).close(&"left")                      # met
		var t: Talk = _talk(npc_id)
		_answer(t, "Thirty years ago" if npc_id == &"npc_herbalist" else "Who forged")
		var before: int = t.line.choice_keys.size()
		assert_eq(t.line.cede_sin, -1, "no sin opens this one")
		t.close(&"left")
		Game.set_flag(StringName("dream_heard_" + String(npc_id)))
		t = _talk(npc_id)
		_answer(t, "Thirty years ago" if npc_id == &"npc_herbalist" else "Who forged")
		assert_eq(t.line.choice_keys.size(), before + 1, String(npc_id))
		t.choose(0)
		while t.is_open():
			t.confirm()
	assert_true(Game.state.run.truths_found.has(&"tru_dose"))
	assert_true(Game.state.run.truths_found.has(&"tru_chain"))


func test_who_is_hated_buys_only_at_the_inn() -> void:
	Game.state.run.standing_hundredths = -200
	for npc_id: StringName in [&"npc_blacksmith", &"npc_herbalist"] as Array[StringName]:
		assert_true(_talk(npc_id).line.choice_keys.is_empty(), String(npc_id))
	var t: Talk = _talk(&"npc_innkeeper")
	_answer(t, "What do you sell")
	assert_eq(t.line.choice_keys.size(), 3, "hood, wine and the way out")


func test_everybody_has_words_for_what_was_done_to_them() -> void:
	var expected: Dictionary[StringName, Array] = {
		&"npc_innkeeper": [Enums.Sin.PRIDE, Enums.Sin.AVARICE, DialogueDef.ROBBED],
		&"npc_blacksmith": [Enums.Sin.AVARICE, DialogueDef.ROBBED],
		&"npc_herbalist": [Enums.Sin.AVARICE, DialogueDef.ROBBED],
		&"npc_housekeeper": [Enums.Sin.LUST],
		&"npc_priest": [Enums.Sin.PRIDE],
		&"npc_sacristan": [Enums.Sin.PRIDE],
		&"npc_baker": [Enums.Sin.PRIDE],
		&"npc_hunter": [Enums.Sin.PRIDE],
		&"npc_captain": [Enums.Sin.AVARICE],
		&"npc_carter": [Enums.Sin.AVARICE],
	}
	for npc_id: StringName in expected:
		for what: int in expected[npc_id]:
			var key: StringName = Fallout.line_key(npc_id, what)
			assert_true(key != &"" and tr(key) != String(key), "%s %d" % [npc_id, what])
