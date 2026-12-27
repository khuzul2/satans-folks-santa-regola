extends TestCase
## Satan's budget, the sign's shape and the sin that words an answer (studio/talk/plan.md step 2). Pure.

var _tuning: VoiceTuning = load(VoiceTuning.PATH) as VoiceTuning


func _facts(ire: int, lust: int, avarice: int, pride: int, last: Array[float] = [-1.0, -1.0, -1.0, -1.0]) -> TalkFacts:
	var f: TalkFacts = TalkFacts.new()
	f.sins = [ire, lust, avarice, pride] as Array[int]
	f.last_ceded = last
	f.mouth_level = 3
	return f


func test_the_highest_sin_speaks_from_level_three() -> void:
	assert_eq(DialogueRules.speaking_sin(_facts(2, 2, 2, 2)), -1)
	assert_eq(DialogueRules.speaking_sin(_facts(0, 0, 3, 0)), int(Enums.Sin.AVARICE))
	assert_eq(DialogueRules.speaking_sin(_facts(3, 0, 0, 5)), int(Enums.Sin.PRIDE))
	assert_eq(DialogueRules.speaking_sin(_facts(2, 4, 3, 0)), int(Enums.Sin.LUST))


func test_a_tie_goes_to_the_one_ceded_last() -> void:
	assert_eq(DialogueRules.speaking_sin(_facts(3, 0, 0, 3, [10.0, -1.0, -1.0, 20.0])), int(Enums.Sin.PRIDE))
	assert_eq(DialogueRules.speaking_sin(_facts(3, 0, 0, 3, [30.0, -1.0, -1.0, 20.0])), int(Enums.Sin.IRE))
	assert_eq(DialogueRules.speaking_sin(_facts(4, 0, 0, 3, [1.0, -1.0, -1.0, 20.0])), int(Enums.Sin.IRE), "no tie")


func test_the_budget() -> void:
	assert_true(VoiceRules.allows(VoiceLine.EAR, 0, false, INF, _tuning))
	assert_false(VoiceRules.allows(VoiceLine.EAR, 1, true, INF, _tuning), "once a day in the ear")
	assert_true(VoiceRules.allows(VoiceLine.MEMORY, 2, true, INF, _tuning))
	assert_true(VoiceRules.allows(VoiceRules.MOUTH, 2, true, 60.0, _tuning))
	assert_false(VoiceRules.allows(VoiceRules.MOUTH, 3, false, INF, _tuning), "three a day")
	assert_false(VoiceRules.allows(VoiceLine.MEMORY, 0, false, 59.9, _tuning), "not within a minute")


func test_the_sign_comes_and_goes_in_time() -> void:
	assert_eq(VoiceRules.eye_level(0.0, _tuning), 0.0)
	assert_almost(VoiceRules.eye_level(0.05, _tuning), 0.5, 0.01)
	assert_eq(VoiceRules.eye_level(0.1, _tuning), 1.0, "up in a tenth")
	assert_eq(VoiceRules.eye_level(0.3, _tuning), 1.0)
	assert_eq(VoiceRules.eye_level(0.5, _tuning), 0.0, "gone after half a second in all")
	assert_eq(VoiceRules.flame_weight(0.0, 2.8, _tuning), 0.0)
	assert_almost(VoiceRules.flame_weight(0.2, 2.8, _tuning), 0.5, 0.01)
	assert_eq(VoiceRules.flame_weight(0.4, 2.8, _tuning), 1.0)
	assert_eq(VoiceRules.flame_weight(2.4, 2.8, _tuning), 1.0)
	assert_almost(VoiceRules.flame_weight(2.6, 2.8, _tuning), 0.5, 0.01)
	assert_eq(VoiceRules.flame_weight(2.8, 2.8, _tuning), 0.0, "with the sentence")


func test_the_parts_of_a_mouth() -> void:
	assert_true(VoiceRules.is_voice(&"VOICE_1_S"))
	assert_false(VoiceRules.is_voice(&"ST_1"))
	assert_eq(VoiceRules.part_seconds(&"VOICE_1_B", _tuning), 1.6)
	assert_eq(VoiceRules.part_seconds(&"VOICE_1_S", _tuning), 2.8)
	assert_eq(VoiceRules.part_seconds(&"VOICE_1_A", _tuning), 2.2)


func _mouth(who: StringName, say: StringName) -> VoiceMouthLine:
	var line: VoiceMouthLine = VoiceMouthLine.new()
	line.who = [who] as Array[StringName]
	line.say_key = say
	return line


func test_a_child_only_has_a_childs_sentence_and_each_is_heard_once() -> void:
	var lines: Array[VoiceMouthLine] = [_mouth(&"folk", &"VOICE_1_S"), _mouth(&"child", &"VOICE_2_S")]
	var said: Array[StringName] = []
	var facts: TalkFacts = TalkFacts.new()
	assert_eq(VoiceRules.mouth_lines(lines, [&"child"] as Array[StringName], facts, said), [lines[1]] as Array[VoiceMouthLine])
	assert_eq(VoiceRules.mouth_lines(lines, [&"folk", &"man"] as Array[StringName], facts, said), [lines[0]] as Array[VoiceMouthLine])
	assert_true(VoiceRules.mouth_lines(lines, [&"small"] as Array[StringName], facts, said).is_empty())
	said.append(&"VOICE_1_S")
	assert_true(VoiceRules.mouth_lines(lines, [&"folk"] as Array[StringName], facts, said).is_empty())
	var cold: CondFlag = CondFlag.new()
	cold.flag = &"test_cold"
	cold.min_value = 1
	lines[1].conditions = [cold] as Array[Cond]
	assert_true(VoiceRules.mouth_lines(lines, [&"child"] as Array[StringName], facts, said).is_empty(), "its conditions")
