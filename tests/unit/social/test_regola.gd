class_name TestRegola
extends TestCase
## The rules of the Regola (studio/talk/plan.md step 7) and its words as built from content_src/regola.json.


func before_each() -> void:
	Game.new_game(1)


func after_each() -> void:
	Game.new_game(1)


func _def() -> RegolaDef:
	return Regola.def()


func _t() -> RegolaTuning:
	return Regola.tuning()


func _facts(status: int = 0) -> TalkFacts:
	var f: TalkFacts = TalkFacts.gather(&"")
	f.status = status
	return f


func _everybody() -> Dictionary[StringName, bool]:
	var out: Dictionary[StringName, bool] = {}
	for s: RegolaStatement in _def().statements:
		out[s.who] = true
	return out


func _ids(list: Array[RegolaStatement]) -> Array[StringName]:
	var out: Array[StringName] = []
	for s: RegolaStatement in list:
		out.append(s.id)
	return out


## Facts in which every condition of this statement holds.
func _world_of(s: RegolaStatement) -> TalkFacts:
	var f: TalkFacts = _facts()
	for c: Cond in s.conditions:
		if c.negate:
			continue
		if c is CondFlag:
			f.flags[(c as CondFlag).flag] = maxi((c as CondFlag).min_value, 1)
		elif c is CondStatus:
			f.status = (c as CondStatus).min_status
		elif c is CondRumour:
			f.rumours.append((c as CondRumour).rumour_id)
			f.traced.append((c as CondRumour).rumour_id)
		elif c is CondSeenDeed:
			f.seen_deeds.append((c as CondSeenDeed).deed_id)
		elif c is CondSins:
			f.sins = [(c as CondSins).min_total, 0, 0, 0]
		elif c is CondKnownAs:
			f.known_as = &"rum_bed"
	return f


func test_the_day_and_the_evening_before() -> void:
	for day: int in [0, 1, 2, 3, 5, 9]:
		assert_false(RegolaRules.is_day(day, _t()), "not on day %d" % day)
	assert_true(RegolaRules.is_day(4, _t()), "the fourth day")
	assert_false(RegolaRules.eve_due(3, 17.0, 12.0, 5.0, _t()), "before Vespers")
	assert_true(RegolaRules.eve_due(3, 18.5, 12.0, 5.0, _t()), "from Vespers")
	assert_true(RegolaRules.eve_due(3, 1.0, 12.0, 5.0, _t()), "that night")
	assert_true(RegolaRules.eve_due(4, 9.0, 12.0, 5.0, _t()), "that morning")
	assert_false(RegolaRules.eve_due(4, 12.5, 12.0, 5.0, _t()), "the bell has rung")
	assert_false(RegolaRules.eve_due(2, 19.0, 12.0, 5.0, _t()), "too early")


func test_why_it_is_not_held() -> void:
	var none: Array[StringName] = []
	assert_eq(RegolaRules.reason(none, false, false, false, 1, _t()), &"")
	assert_eq(RegolaRules.reason([&"deed_mass"] as Array[StringName], false, false, false, 3, _t()), &"")
	assert_eq(RegolaRules.reason([_t().murder_deeds[0]] as Array[StringName], false, false, false, 1, _t()), RegolaRules.MURDER)
	assert_eq(RegolaRules.reason(none, true, false, false, 1, _t()), RegolaRules.MUSTER)
	assert_eq(RegolaRules.reason(none, false, true, false, 1, _t()), RegolaRules.FIGHT)
	assert_eq(RegolaRules.reason(none, false, false, true, 1, _t()), RegolaRules.PILLORY)
	assert_eq(RegolaRules.reason(none, false, false, false, 4, _t()), RegolaRules.SHADOW)
	for deed: StringName in _t().murder_deeds:
		assert_true(Content.has_def(deed), "a deed: %s" % deed)


## A fresh run: nothing is said that did not happen. What a met person says waits for having met them, except two plain lines
## about a stranger who pays, which the content gives without that condition.
func test_a_fresh_run_says_only_what_is_so() -> void:
	var picked: Array[StringName] = _ids(RegolaRules.pick(_def().statements, _facts(), _everybody(), _t()))
	assert_eq(picked.size(), _t().few, str(picked))
	var open: Array[StringName] = []
	for s: RegolaStatement in _def().statements:
		if DialogueRules.all_hold(s.conditions, _facts()):
			open.append(s.id)
	assert_eq(open, [&"folk_law", &"folk_empty", &"folk_hands"] as Array[StringName])


func test_one_each_both_sides_heaviest_last_three_to_five() -> void:
	var f: TalkFacts = _facts()
	for flag: StringName in [&"innkeeper_told_of_brother", &"robbed_blacksmith", &"said_please_herbalist", &"priest_confessed",
			&"betrayed_hunter", &"betrayed_housekeeper", &"carter_showed_letter"]:
		f.flags[flag] = 1
	var picked: Array[RegolaStatement] = RegolaRules.pick(_def().statements, f, _everybody(), _t())
	assert_eq(picked.size(), _t().many, str(_ids(picked)))
	var who: Dictionary[StringName, bool] = {}
	var sides: Dictionary[StringName, bool] = {}
	for i: int in range(picked.size()):
		assert_false(who.has(picked[i].who), "one each: %s" % picked[i].who)
		who[picked[i].who] = true
		sides[picked[i].side] = true
		assert_true(i == 0 or picked[i].weight >= picked[i - 1].weight, "lightest first")
	assert_eq(sides.size(), 2, "both sides")
	var absent: Dictionary[StringName, bool] = _everybody()
	absent[&"npc_housekeeper"] = false
	assert_false(_ids(RegolaRules.pick(_def().statements, f, absent, _t())).has(&"housekeeper_betrayed"), "not who is away")
	# both sides even when the other side has only something light
	var lopsided: TalkFacts = _facts(-1)
	lopsided.flags[&"robbed_blacksmith"] = 1
	lopsided.flags[&"betrayed_hunter"] = 1
	lopsided.flags[&"betrayed_housekeeper"] = 1
	var sides_2: Array[StringName] = []
	for s: RegolaStatement in RegolaRules.pick(_def().statements, lopsided, _everybody(), _t()):
		sides_2.append(s.side)
	assert_true(sides_2.has(RegolaRules.FOR) and sides_2.has(RegolaRules.AGAINST), str(sides_2))


func test_every_statement_can_be_said_in_some_world() -> void:
	for s: RegolaStatement in _def().statements:
		var alone: Dictionary[StringName, bool] = {s.who: true}
		assert_true(_ids(RegolaRules.pick(_def().statements, _world_of(s), alone, _t())).size() == 1
				and DialogueRules.all_hold(s.conditions, _world_of(s)), "%s" % s.id)


func test_the_hands_go_by_the_status() -> void:
	var last: int = -1
	for status: int in [-2, -1, 0, 1, 2]:
		var n: int = RegolaRules.hands(40, status, _t())
		assert_true(n > last, "more with more Status: %d at %d" % [n, status])
		last = n
		assert_eq(n * 2 > 40, status >= 0, "consent is more than half at %d: %d" % [status, n])
		assert_eq(RegolaRules.consents(status), status >= 0)
	assert_eq(RegolaRules.hands(40, -2, _t()), 0)
	assert_true(RegolaRules.hands(40, 2, _t()) >= 36, "nearly all")
	assert_true(RegolaRules.hands(3, 0, _t()) >= 2, "a majority of few")
	assert_eq(RegolaRules.hands(0, 2, _t()), 0)


func test_the_exchange_and_the_sins() -> void:
	var answered: RegolaStatement = null
	var plain: RegolaStatement = null
	for s: RegolaStatement in _def().statements:
		if s.line_key != &"" and answered == null:
			answered = s
		elif s.line_key == &"" and plain == null:
			plain = s
	var d: DialogueDef = RegolaRules.talk_for(_def(), answered, &"npc_innkeeper", -1, Enums.Sin.PRIDE, true)
	var node: DialogueNode = DialogueRules.node_of(d, d.start_id)
	assert_true(d.assembly)
	assert_eq(node.text_key, answered.line_key)
	assert_eq(node.choices.size(), 3, "true, deny, the red one")
	assert_eq(node.choices[0].text_key, answered.true_key)
	assert_eq(node.choices[1].text_key, answered.deny_key)
	assert_eq(node.choices[2].cede_sin, Enums.Sin.PRIDE)
	assert_ne(node.silence_id, &"")
	for sin_id: int in [Enums.Sin.PRIDE, Enums.Sin.IRE, Enums.Sin.AVARICE, Enums.Sin.LUST]:
		assert_eq(node.choices[1].by_sin.get(sin_id), _def().sin_keys[sin_id], "the player's own mouth on the deny row")
		assert_not_null(DialogueRules.node_of(d, node.choices[1].by_sin_next[sin_id]), "and its reply")
		var own: DialogueDef = RegolaRules.talk_for(_def(), plain, &"npc_baker", sin_id, Enums.Sin.PRIDE, true)
		var rows: Array[DialogueChoice] = DialogueRules.node_of(own, own.start_id).choices
		assert_eq(rows.size(), 2, "a row of its own and the red one")
		assert_eq(rows[0].text_key, _def().sin_keys[sin_id])
		assert_eq(DialogueRules.node_of(own, own.start_id).text_key, plain.text_key, "the statement again")
	var barred: DialogueDef = RegolaRules.talk_for(_def(), answered, &"npc_innkeeper", -1, Enums.Sin.PRIDE, false)
	assert_false(DialogueRules.node_of(barred, barred.start_id).choices[1].by_sin.has(Enums.Sin.LUST), "no Lust where barred")
	var bare: DialogueDef = RegolaRules.talk_for(_def(), plain, &"npc_baker", -1, Enums.Sin.PRIDE, true)
	assert_eq(DialogueRules.node_of(bare, bare.start_id).choices.size(), 1)
	assert_eq(RegolaRules.cede_sin([0, 30, 0, 10], true), Enums.Sin.LUST)
	assert_eq(RegolaRules.cede_sin([0, 30, 0, 10], false), Enums.Sin.PRIDE)
	assert_eq(RegolaRules.cede_sin([0, 0, 0, 0], true), Enums.Sin.PRIDE)


func test_every_word_is_there_and_only_grown_people_speak() -> void:
	var keys: Array[StringName] = [_def().eve_key, _def().hands_key, _def().prompt_key, _def().cede_key, _def().cede_reply_key,
			_def().cede_after_key, _def().silence_key, _def().why_innkeeper_key, _def().gone_key, _def().eve_folk_key,
			_def().why_folk_key]
	keys.append_array(_def().none_keys)
	keys.append_array(_def().murmur_keys)
	for list: Array in [_def().open, _def().consent, _def().refusal]:
		for l: RegolaLine in list:
			keys.append(l.text_key)
	for s: RegolaStatement in _def().statements:
		keys.append(s.text_key)
		for key: StringName in [s.line_key, s.true_key, s.true_reply_key, s.deny_key, s.deny_reply_key]:
			if key != &"":
				keys.append(key)
		if not RegolaRules.is_class_who(s.who):
			assert_ne(Content.actor(s.who).age_group, Enums.AgeGroup.CHILD, "%s" % s.who)
	for key: StringName in keys:
		assert_ne(tr(key), String(key), "a text for %s" % key)
	for caller: StringName in _def().callers:
		var line: RegolaLine = RegolaRules.line_for(_def().open, caller, _facts())
		assert_not_null(line, "an opening for %s" % caller)


func test_the_small_talk_it_brings_waits_for_its_flags() -> void:
	var flags: Dictionary[StringName, bool] = {}
	for line: SmallTalkLine in (Content.get_def(SmallTalkDef.ID) as SmallTalkDef).lines:
		for c: Cond in line.conditions:
			if c is CondFlag and String((c as CondFlag).flag).begins_with("regola_"):
				flags[(c as CondFlag).flag] = true
	for flag: StringName in [Regola.FLAG_EVE, Regola.FLAG_NONE, Regola.FLAG_GUEST, Regola.FLAG_STRANGER, Regola.FLAG_WHY, Regola.FLAG_GONE]:
		assert_true(flags.has(flag), "%s" % flag)


func test_seen_deed_and_any_name() -> void:
	var seen: CondSeenDeed = CondSeenDeed.new()
	seen.deed_id = &"deed_theft"
	var any: CondKnownAs = CondKnownAs.new()
	any.rumour_id = CondKnownAs.ANY
	assert_false(DialogueRules.holds(seen, TalkFacts.gather(&"")))
	assert_false(DialogueRules.holds(any, TalkFacts.gather(&"")))
	Soul.commit_deed(&"deed_theft", Vector3.ZERO, 0, &"a")
	assert_false(DialogueRules.holds(seen, TalkFacts.gather(&"")), "nobody saw it")
	Soul.commit_deed(&"deed_theft", Vector3.ZERO, 1, &"b")
	Game.state.run.known_as = &"rum_bed"
	assert_true(DialogueRules.holds(seen, TalkFacts.gather(&"")))
	assert_true(DialogueRules.holds(any, TalkFacts.gather(&"")))


func test_saved_with_the_run_and_left_out_while_empty() -> void:
	var empty: Dictionary = Game.state.run.to_dict()
	assert_false(empty.has("seen_deeds") or empty.has("regola"), "old saves stay as they were")
	Game.state.run.seen_deeds.append(&"deed_theft")
	Game.state.run.regola = {"state": "on", "ids": ["folk_law"], "who": ["amb_01"], "caller": "npc_baker", "at": 2}
	var stored: Dictionary = JSON.parse_string(JSON.stringify(Game.state.run.to_dict()))
	var back: RunState = RunState.from_dict(stored)
	assert_eq(back.seen_deeds, [&"deed_theft"] as Array[StringName])
	assert_eq(int(float(str(back.regola["at"]))), 2)
	assert_eq(back.regola["caller"], "npc_baker")


func test_places_to_stand() -> void:
	var first: float = RegolaRules.first_row(60, _t())
	var spots: PackedVector3Array = RegolaRules.ring_spots(Vector3.ZERO, Vector3.BACK, first, _t().rows, _t())
	assert_true(spots.size() >= 75, "room for everybody and to spare: %d" % spots.size())
	var nearest: float = INF
	for i: int in range(spots.size()):
		assert_true(spots[i].length() >= first - 0.01, "not on the caller")
		for k: int in range(i + 1, spots.size()):
			nearest = minf(nearest, spots[i].distance_to(spots[k]))
	assert_true(nearest >= 0.8, "apart: %.2f" % nearest)
