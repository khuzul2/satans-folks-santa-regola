extends TestCase
## DialogueRules (studio/talk/plan.md): every condition, negation, forks, loops, which answers show.


func _facts() -> TalkFacts:
	var f: TalkFacts = TalkFacts.new()
	f.flags[&"a"] = 2
	f.items[&"itm_x"] = 3
	f.status = 1
	f.shadow = 3
	f.truths_found = [&"tru_a", &"tru_b"]
	f.truths_spoken = [&"tru_b"]
	f.pennies = 10
	f.blood = 0.5
	f.hour = 23.0
	f.dead[&"npc_x"] = true
	f.obsessed_stage = 2
	f.deeds[&"deed_x"] = true
	return f


func _cond(c: Cond, values: Dictionary) -> Cond:
	for k: String in values:
		c.set(k, values[k])
	return c


func test_every_condition_holds_and_fails() -> void:
	var f: TalkFacts = _facts()
	var cases: Array = [
		[CondFlag.new(), {"flag": &"a", "min_value": 2}, {"flag": &"a", "min_value": 3}],
		[CondItem.new(), {"item_id": &"itm_x", "count": 3}, {"item_id": &"itm_x", "count": 4}],
		[CondStatus.new(), {"min_status": 1, "max_status": 2}, {"min_status": -2, "max_status": 0}],
		[CondShadow.new(), {"min_level": 3, "max_level": 3}, {"min_level": 4, "max_level": 6}],
		[CondTruth.new(), {"truth_id": &"tru_a"}, {"truth_id": &"tru_a", "spoken": true}],
		[CondPennies.new(), {"amount": 10}, {"amount": 11}],
		[CondBlood.new(), {"min_amount": 0.5}, {"min_amount": 0.6}],
		[CondHours.new(), {"from_hour": 22.0, "to_hour": 4.0}, {"from_hour": 4.0, "to_hour": 22.0}],
		[CondNpcDead.new(), {"npc_id": &"npc_x"}, {"npc_id": &"npc_y"}],
		[CondObsessed.new(), {"min_stage": 2}, {"min_stage": 3}],
		[CondDeed.new(), {"deed_id": &"deed_x"}, {"deed_id": &"deed_y"}],
	]
	for case: Array in cases:
		var proto: Cond = case[0]
		var holding: Dictionary = case[1]
		var failing: Dictionary = case[2]
		var yes: Cond = _cond(proto.duplicate() as Cond, holding)
		var no: Cond = _cond(proto.duplicate() as Cond, failing)
		var name: String = str(case[1])
		assert_true(DialogueRules.holds(yes, f), "holds " + name)
		assert_false(DialogueRules.holds(no, f), "fails " + str(case[2]))
		no.negate = true
		assert_true(DialogueRules.holds(no, f), "negated " + str(case[2]))
	f.hour = 3.0
	assert_true(DialogueRules.holds(_cond(CondHours.new(), {"from_hour": 22.0, "to_hour": 4.0}), f), "past midnight")
	f.hour = 4.0
	assert_false(DialogueRules.holds(_cond(CondHours.new(), {"from_hour": 22.0, "to_hour": 4.0}), f), "the end is not in")


func _built(name: String) -> DialogueDef:
	assert_eq(TalkFixture.load_all(), [] as Array[String])
	var d: DialogueDef = TalkFixture.def(StringName(name))
	TalkFixture.unload()
	return d


func test_forks_choose_by_the_first_branch_that_holds_and_a_loop_ends() -> void:
	var d: DialogueDef = _built("dlg_test")
	var f: TalkFacts = TalkFacts.new()
	assert_eq(DialogueRules.resolve(d, &"in", f).id, &"first")
	f.flags[&"test_met"] = 1
	assert_eq(DialogueRules.resolve(d, &"in", f).id, &"again")
	assert_null(DialogueRules.resolve(d, &"loop", f), "forks round in a circle end the talk")
	assert_null(DialogueRules.resolve(d, &"nowhere", f))


func test_hidden_answers_are_not_shown_and_the_forced_one_is_never_in_the_list() -> void:
	var d: DialogueDef = _built("dlg_test")
	var node: DialogueNode = DialogueRules.node_of(d, &"first")
	var f: TalkFacts = TalkFacts.new()
	var keys: Array[StringName] = []
	for c: DialogueChoice in DialogueRules.visible_choices(node, f):
		keys.append(c.text_key)
	assert_eq(keys, [&"DLG_TEST_FIRST_C1", &"DLG_TEST_FIRST_C3", &"DLG_TEST_FIRST_C5"] as Array[StringName])
	f.flags[&"test_hidden"] = 1
	assert_eq(DialogueRules.visible_choices(node, f).size(), 4)
	assert_eq(DialogueRules.cede_choice(node, f).whisper_key, &"DLG_TEST_FIRST_W4")
	assert_null(DialogueRules.cede_choice(DialogueRules.node_of(d, &"again"), f))


func test_by_hand_the_next_bell_and_the_keys_of_words_outside_a_talk() -> void:
	var f: TalkFacts = _facts()
	assert_false(DialogueRules.holds(CondByHand.new(), f), "false unless last words set it")
	f.by_hand = true
	assert_true(DialogueRules.holds(CondByHand.new(), f))
	var clock: ClockTuning = Clock.tuning                # bells at 7, 8, 12, 18, 20 and midnight
	for case: Array in [[9.0, 3.0], [12.0, 6.0], [20.0, 4.0], [23.5, 0.5], [0.0, 7.0], [6.99, 0.01]]:
		var hour: float = case[0]
		var ahead: float = case[1]
		assert_almost(DialogueRules.next_bell(100.0, hour, clock), 100.0 + ahead, 0.0005, "from %.2f" % hour)
	assert_true(DialogueRules.is_shut_words(&"DLG_X__SHUT"))
	assert_false(DialogueRules.is_shut_words(&"DLG_X_SHUT"), "a node called shut is not")
	assert_true(DialogueRules.is_last_words(&"DLG_X_LAST_2"))
	assert_false(DialogueRules.is_last_words(&"DLG_X_FIRST"))
