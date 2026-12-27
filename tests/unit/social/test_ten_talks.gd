extends TestCase
## The ten talks of the waking world (studio/talk/plan.md step 3): every line is walked by presses in worlds that open the
## different ways, the four Truths are spoken to the four elders, and the leads can be had from a second person.

const TALKERS: Array[StringName] = [&"npc_innkeeper", &"npc_blacksmith", &"npc_herbalist", &"npc_housekeeper", &"npc_priest",
		&"npc_sacristan", &"npc_baker", &"npc_hunter", &"npc_captain", &"npc_carter"]
const ELDERS: Array[StringName] = [&"npc_priest", &"npc_blacksmith", &"npc_herbalist", &"npc_innkeeper"]
const TRUTHS: Array[StringName] = [&"tru_chain", &"tru_dose", &"tru_letters", &"tru_names"]
const HEAR_ROW: String = "There is something you should hear."
## Only Ire tempts on the way to these, and Ire has nothing to do in a talk yet (CedeRules.primary_effect).
const BEHIND_IRE: Array[String] = ["DLG_BAKER_TELLS", "DLG_BAKER_TELLS_2"]
## What has been told or shown: each talk has other lines from then on.
const TOLD: Array[StringName] = [&"innkeeper_told_of_brother", &"priest_told_of_ledger", &"sacristan_told_his_wish",
		&"baker_told_of_loaves", &"captain_showed_the_paper", &"carter_showed_letter"]

var _shown: Dictionary[String, bool] = {}


func before_each() -> void:
	Game.new_game(1)


func after_each() -> void:
	Game.new_game(1)


func _def(npc_id: StringName) -> DialogueDef:
	return Content.get_def(TalkService.dialogue_for(npc_id)) as DialogueDef


func _talk(npc_id: StringName) -> Talk:
	var t: Talk = Talk.new(_def(npc_id))
	t.begin()
	return t


func _met() -> void:
	for id: StringName in TALKERS:
		Game.set_flag(StringName("met_" + String(id).trim_prefix("npc_")))


func _find(truths: Array[StringName]) -> void:
	for id: StringName in truths:
		Soul.find_truth(id)


## A world by name: fresh, then what sets it apart.
func _world(world: String) -> void:
	Game.new_game(1)
	Game.state.player.pennies = 100
	Soul.debug_set_shadow(2)
	for id: StringName in TALKERS:
		Game.set_flag(StringName("dream_heard_" + String(id)))
	match world:
		"fresh":
			Game.state.player.pennies = 12
		"met":
			_met()
		"told":
			_met()
			for flag: StringName in TOLD:
				Game.set_flag(flag)
		"dead":
			_met()
			_find(TRUTHS)
			for id: StringName in [&"npc_blacksmith", &"npc_madman", &"npc_priest", &"npc_housekeeper"] as Array[StringName]:
				Game.state.valley.dead_npcs[id] = 0
		"manners":                           # she remembers a please when Pride words the answer
			_met()
			Game.set_flag(&"said_please_herbalist")
			Soul.debug_set_sin(Enums.Sin.PRIDE, 3)
		"broke":                             # too dear, and enough for half
			_met()
			Game.state.player.pennies = 3
		"hated":
			Game.state.run.standing_hundredths = -200
		"bloody":
			Game.state.player.blood = 1.0
		"ire", "lust", "avarice", "pride":
			_met()
			Soul.debug_set_sin(DialogueBuild.SINS[world] as Enums.Sin, 3)
		_:                                   # one Truth found
			_met()
			_find([StringName(world)] as Array[StringName])


## One press. -1 = go on, -2 = give in, else the row.
func _press(t: Talk, action: int) -> void:
	var spoken: Array[StringName] = Game.state.run.truths_spoken.duplicate()
	if action == -2:
		assert_true(t.cede().ok, "offered, so it can be taken")
	elif action == -1:
		t.confirm()
	else:
		t.choose(action)
	for i: int in range(3):
		if t.is_open() and (t.line.paused or t.healing_left_s > 0.0):
			t.tick(100.0)
	for id: StringName in Game.state.run.truths_spoken:
		if not spoken.has(id):
			assert_true(Game.state.run.truths_found.has(id), "%s was spoken and never found" % id)
	if t.is_open() and String(t.line.text_key).contains("_HEAR_"):
		var truth: StringName = StringName("tru_" + String(t.line.text_key).get_slice("_HEAR_", 1).to_lower())
		assert_true(not spoken.has(truth) and Game.state.run.truths_spoken.has(truth), "%s is the wrong line" % t.line.text_key)


## Every line that presses reach: each line that looks different is pressed every way once, by playing its path again.
func _walk(npc_id: StringName, world: String) -> void:
	var seen: Dictionary[String, bool] = {}
	var todo: Array[Array] = [[]]
	while not todo.is_empty():
		var path: Array = todo.pop_back()
		_world(world)
		var t: Talk = _talk(npc_id)
		for action: int in path:
			_press(t, action)
		if not t.is_open():
			continue
		_shown[String(t.line.text_key)] = true
		var look: String = "%s %s %d" % [t.line.text_key, str(t.line.choice_keys), t.line.cede_sin]
		if seen.has(look):
			continue
		seen[look] = true
		assert_true(path.size() < 40, "%s %s goes on and on" % [npc_id, world])
		var actions: Array[int] = []
		if t.line.choice_keys.is_empty():
			actions.append(-1)
		for i: int in range(t.line.choice_keys.size()):
			actions.append(i)
		if t.line.cede_sin >= 0:
			actions.append(-2)
		for action: int in actions:
			todo.append(path + [action])


func test_every_line_of_the_ten_talks_is_reached_and_none_is_a_dead_end() -> void:
	var worlds: Array[String] = ["fresh", "met", "told", "dead", "manners", "broke", "hated", "bloody", "ire", "lust", "avarice", "pride"]
	for truth: StringName in TRUTHS:
		worlds.append(String(truth))
	for npc_id: StringName in TALKERS:
		_shown.clear()
		for world: String in worlds:
			_walk(npc_id, world)
		var missed: Array[String] = []
		for node: DialogueNode in _def(npc_id).nodes:
			if node.text_key != &"" and not _shown.has(String(node.text_key)):
				missed.append(String(node.text_key))
		missed.sort()
		assert_eq(missed, _out_of_reach(npc_id), String(npc_id))


## Behind an Ire temptation, or behind Lust's wording of an answer to somebody Lust may not be used on (a line no press reaches).
func _out_of_reach(npc_id: StringName) -> Array[String]:
	var def: DialogueDef = _def(npc_id)
	var out: Array[String] = []
	for key: String in BEHIND_IRE:
		if key.begins_with(String(def.id).to_upper() + "_"):
			out.append(key)
	if not CedeRules.lust_target_allowed(Content.actor(npc_id)):
		for node: DialogueNode in def.nodes:
			for c: DialogueChoice in node.choices:
				var to: StringName = c.by_sin_next.get(Enums.Sin.LUST, &"")
				var key: String = String(DialogueRules.node_of(def, to).text_key) if to != &"" else ""
				if key != "" and not out.has(key):
					out.append(key)
	out.sort()
	return out


func _row(t: Talk, words: String) -> int:
	for i: int in range(t.line.choice_keys.size()):
		if tr(t.line.choice_keys[i]) == words:
			return i
	return -1


func test_each_truth_is_spoken_to_each_elder_and_books_once() -> void:
	for elder: StringName in ELDERS:
		for truth: StringName in TRUTHS:
			Game.new_game(1)
			_met()
			_find([truth] as Array[StringName])
			var t: Talk = _talk(elder)
			var row: int = _row(t, HEAR_ROW)
			assert_true(row >= 0, "%s offers to hear %s" % [elder, truth])
			t.choose(row)
			assert_eq(String(t.line.text_key).get_slice("_HEAR_", 1), String(truth).trim_prefix("tru_").to_upper(), String(elder))
			assert_eq(Game.state.run.truths_spoken, [truth] as Array[StringName])
			assert_eq(Game.state.run.deed_counts.get("deed_truth:" + String(truth), 0), 1)
			t.close(&"left")
			for other: StringName in ELDERS:
				var again: Talk = _talk(other)
				assert_eq(_row(again, HEAR_ROW), -1, "%s after %s: nothing left to say" % [other, truth])
				again.close(&"left")


func test_all_four_truths_one_after_the_other() -> void:
	_met()
	_find(TRUTHS)
	for elder: StringName in ELDERS:
		var t: Talk = _talk(elder)
		t.choose(_row(t, HEAR_ROW))
		t.close(&"left")
	assert_eq(Game.state.run.truths_spoken.size(), 4)
	for truth: StringName in TRUTHS:
		assert_eq(Game.state.run.deed_counts.get("deed_truth:" + String(truth), 0), 1, String(truth))
	var last: Talk = _talk(&"npc_priest")
	assert_eq(_row(last, HEAR_ROW), -1)


## Takes the answer whose English words start like this, then presses on to the end of what is said.
func _ask(npc_id: StringName, start: String) -> void:
	var t: Talk = _talk(npc_id)
	for i: int in range(t.line.choice_keys.size()):
		if tr(t.line.choice_keys[i]).begins_with(start):
			t.choose(i)
			while t.is_open() and t.line.choice_keys.is_empty():
				t.confirm()
			return
	fail("%s has no answer '%s' on %s" % [npc_id, start, t.line.text_key])


func test_the_leads_are_had_from_a_second_person() -> void:
	# silver or fire: the smith, or the hunter when the smith is dead
	_met()
	Soul.debug_set_shadow(2)
	_ask(&"npc_blacksmith", "What kills")
	assert_true(Game.state.run.flags.has(&"heard_of_silver"), "from the smith")
	Game.new_game(1)
	_met()
	Game.state.valley.dead_npcs[&"npc_blacksmith"] = 0
	_ask(&"npc_hunter", "What kills")
	assert_true(Game.state.run.flags.has(&"heard_of_silver"), "from the hunter")
	# how a Truth is spoken: the housekeeper, or the herbalist when the housekeeper is dead
	Game.new_game(1)
	_met()
	Soul.find_truth(&"tru_names")
	_ask(&"npc_housekeeper", "I know something")
	assert_true(Game.state.run.flags.has(&"heard_to_speak"), "from the housekeeper")
	Game.new_game(1)
	_met()
	Soul.find_truth(&"tru_dose")
	Game.state.valley.dead_npcs[&"npc_housekeeper"] = 0
	_ask(&"npc_herbalist", "I know something")
	assert_true(Game.state.run.flags.has(&"heard_to_speak"), "from the herbalist")
	# the altar: the sacristan when the madman is dead (alive, the madman says it in passing and no flag is set)
	Game.new_game(1)
	_met()
	Game.state.valley.dead_npcs[&"npc_madman"] = 0
	_ask(&"npc_sacristan", "What lies under")
	assert_true(Game.state.run.flags.has(&"heard_of_the_altar"), "from the sacristan")


func test_the_hunters_letter_is_the_fifth_truth() -> void:
	var truth: TruthDef = Content.truth(&"tru_letters")
	assert_eq([truth.witness_id, truth.second_source_id], [&"npc_hunter", &"poi_manor"])
	assert_ne(tr(truth.journal_key), String(truth.journal_key))
	_met()
	Game.set_flag(&"dream_heard_npc_hunter")
	var t: Talk = _talk(&"npc_hunter")
	for start: String in ["What is up", "Somebody told me", "I can read"]:
		for i: int in range(t.line.choice_keys.size()):
			if tr(t.line.choice_keys[i]).begins_with(start):
				t.choose(i)
				break
	while t.is_open() and t.line.choice_keys.is_empty():
		t.confirm()
	assert_true(Game.state.run.truths_found.has(&"tru_letters"))


func test_all_ten_have_last_words() -> void:
	for npc_id: StringName in TALKERS:
		var words: DialogueChoice = DialogueRules.last_words(_def(npc_id), TalkFacts.gather(npc_id))
		assert_true(words != null and tr(words.text_key) != String(words.text_key), String(npc_id))


func test_any_truth() -> void:
	var cond: CondTruth = CondTruth.new()
	cond.any = true
	var facts: TalkFacts = TalkFacts.new()
	assert_false(DialogueRules.holds(cond, facts))
	facts.truths_found.append(&"tru_names")
	assert_true(DialogueRules.holds(cond, facts))
	cond.among.append(&"tru_dose")
	assert_false(DialogueRules.holds(cond, facts), "not one this talk speaks")
	cond.among.append(&"tru_names")
	assert_true(DialogueRules.holds(cond, facts))
	facts.truths_spoken.append(&"tru_names")
	assert_false(DialogueRules.holds(cond, facts))
	cond.negate = true
	assert_true(DialogueRules.holds(cond, facts))
