extends TestCase
## Mestema's talk in the dream (content/dialogue/dlg_dream_mestema), walked without a scene: a visit clears the run flag
## of the one answer, the errands may be done or not, their people may die, the Shadow rises. Every order of choosing
## them is walked: every talk ends, every node can be reached, and nothing keeps the questions from running out.

const ID: StringName = &"dlg_dream_mestema"
const ANSWERED: StringName = &"mestema_answered"
const QUIET: StringName = &"mestema_quiet"
const LEAVE: int = -1                         # picks: the two standing rows
const SILENCE: int = -2
const ERRANDS: PackedStringArray = ["garlic", "bed", "dose", "chain", "hands"]
const PEOPLE: Array[StringName] = [&"npc_innkeeper", &"npc_herbalist", &"npc_blacksmith"]
const ASKED: Array[StringName] = [&"asked_innkeeper_bed", &"asked_herbalist_dose", &"asked_blacksmith_chain"]
const STEPS_MAX: int = 30

var _seen: Dictionary[StringName, bool] = {}


func before_each() -> void:
	Game.new_game(1)
	_seen.clear()


func after_each() -> void:
	Game.new_game(1)


func _def() -> DialogueDef:
	return Content.get_def(ID) as DialogueDef


## One visit: `pick` of the answers on screen at the first choice. The keys of the lines said.
func _visit(pick: int) -> Array[StringName]:
	Game.set_flag(ANSWERED, false)
	Game.set_flag(QUIET, false)
	return _talk(pick)


func _talk(pick: int) -> Array[StringName]:
	var out: Array[StringName] = []
	var t: Talk = Talk.new(_def())
	t.line_shown.connect(func(l: TalkLine) -> void:
		out.append(l.text_key)
		_seen[StringName(String(l.text_key).trim_prefix("DLG_DREAM_MESTEMA_").to_lower())] = true)
	t.begin()
	for i: int in range(STEPS_MAX):
		if not t.is_open():
			break
		if t.line.choice_keys.is_empty():
			t.confirm()
		else:
			var rows: int = t.line.choice_keys.size()
			assert_eq(t.line.choice_keys.slice(rows - 2), [Talk.SILENCE_KEY, Talk.WALK_KEY] as Array[StringName])
			t.choose(rows + pick if pick < 0 else mini(pick, rows - 1))
			t.tick(5.0)
	assert_false(t.is_open(), "the talk ends: %s" % str(out))
	assert_eq(Game.state.dialogue.npc_id, &"", "nothing of it is saved")
	return out


func test_twelve_visits_and_more_until_he_has_nothing_left() -> void:
	var first: Array[StringName] = _visit(0)
	assert_eq(first[0], &"DLG_DREAM_MESTEMA_STORY_1")
	assert_true(first.has(&"DLG_DREAM_MESTEMA_CAVE_2"), "one question answered")
	assert_eq(_talk(0), [&"DLG_DREAM_MESTEMA_CANDLE"] as Array[StringName], "the same visit")
	var answers: int = 1
	var visits: int = 1
	while visits < 20:
		var said: Array[StringName] = _visit(0)
		visits += 1
		if said.has(&"DLG_DREAM_MESTEMA_EMPTY"):
			break
		assert_true(said.any(func(k: StringName) -> bool: return String(k).contains("_ASK_")), "a question: %s" % str(said))
		answers += 1
	assert_eq(answers, 9, "nine questions")
	assert_eq(visits, 10)
	for i: int in range(2):
		assert_true(_visit(0).has(&"DLG_DREAM_MESTEMA_EMPTY"), "and he still sits there to be sat with")


func test_two_silences_end_the_visit_and_cost_no_question() -> void:
	var said: Array[StringName] = _visit(SILENCE)
	assert_eq(said.slice(-3), [&"DLG_DREAM_MESTEMA_ASK_1", &"DLG_DREAM_MESTEMA_HUSH_1", &"DLG_DREAM_MESTEMA_QUIET"] as Array[StringName])
	assert_eq(_talk(0), [&"DLG_DREAM_MESTEMA_STILL"] as Array[StringName], "not another word in this visit")
	assert_eq(Game.npc(&"npc_madman").shut_until, -1.0, "by day he knows nothing of it")
	assert_eq(_answers(), 0)
	assert_true(_visit(0).has(&"DLG_DREAM_MESTEMA_CAVE_2"), "the question is still there the next night")


func test_a_question_can_be_asked_after_one_silence() -> void:
	Game.set_flag(&"dream_met_mestema")
	var t: Talk = Talk.new(_def())
	t.begin()
	t.confirm()
	var asked: Array[StringName] = t.line.choice_keys.duplicate()
	t.choose(asked.size() + SILENCE)
	t.tick(5.0)
	assert_eq(t.line.text_key, &"DLG_DREAM_MESTEMA_HUSH_1")
	assert_eq(t.line.choice_keys.size(), asked.size(), "the same answers")
	t.choose(0)
	assert_eq(t.line.text_key, &"DLG_DREAM_MESTEMA_CAVE_1")


func test_leaving_costs_no_answer() -> void:
	_visit(LEAVE)
	assert_false(Game.flag(ANSWERED))
	assert_true(_talk(0).has(&"DLG_DREAM_MESTEMA_CAVE_1"), "asked after all")


## What lasts from one night to the next that the talk asks about: the flags and who has died.
func _state_key(flags: Dictionary, dead: Array) -> String:
	var names: PackedStringArray = []
	for f: Variant in flags:
		if str(f) != String(ANSWERED) and str(f) != String(QUIET):
			names.append(str(f))
	names.sort()
	return "%s|%s" % [",".join(names), str(dead)]


func _answers() -> int:
	var n: int = 0
	for f: StringName in Game.state.run.flags:
		n += 1 if String(f).begins_with("mestema_said_") else 0
	return n


func test_every_order_of_visits_reaches_every_line_and_runs_dry() -> void:
	# each night: the errand done (garlic in the pocket, the questions asked, hands clean), left alone, its people dead
	# before or after they were asked, their secret out already, or their doors shut to the player
	var todo: Array = [[{}, [] as Array[StringName]]]
	var known: Dictionary[String, bool] = {}
	var most: int = 0
	while not todo.is_empty():
		var entry: Array = todo.pop_back()
		var flags: Dictionary = entry[0]
		var were_dead: Array = entry[1]
		for night: String in ["done", "left", "dead", "known", "shut", "late"]:
			for pick: int in [SILENCE, LEAVE, 0, 1, 2] as Array[int]:
				for shadow: int in ([1, 3, 4, 5] if flags.size() == 4 else [1]):
					Game.state.run.flags.assign(flags.duplicate())
					Game.state.run.shadow_start = shadow
					Game.state.run.truths_found.clear()
					Game.state.run.standing_hundredths = 0
					Game.state.run.flags.erase(&"innkeeper_told_of_brother")
					Game.state.player.items.clear()
					Game.state.player.blood = 0.0
					Game.state.valley.dead_npcs.clear()
					var dead: Array[StringName] = []
					dead.assign(were_dead)
					if night == "done":
						Game.add_item(&"itm_garlic", 1)
						for a: StringName in ASKED:
							Game.set_flag(a)
					elif night == "left":
						Game.state.player.blood = 0.5
					elif night == "known":
						_learn_all()
					elif night == "shut":
						Soul.add_standing(-1000)
					else:
						dead = PEOPLE.duplicate()
						if night == "late":
							for a: StringName in ASKED:
								Game.set_flag(a)
					for who: StringName in dead:
						Game.state.valley.dead_npcs[who] = 0
					var before: int = _answers()
					var said: Array[StringName] = _visit(pick)
					var after: int = _answers()
					most = maxi(most, after)
					assert_eq(said.has(&"DLG_DREAM_MESTEMA_EMPTY"), before == 9, "empty only once all is asked: %s" % str(said))
					if pick == 0 and before < 9:
						assert_eq(after, before + 1, "%s: the first answer on screen is a question: %s" % [night, str(said)])
					if after > before:
						assert_eq(_talk(0), [&"DLG_DREAM_MESTEMA_CANDLE"] as Array[StringName])
					elif Game.flag(QUIET):
						assert_eq(_talk(0), [&"DLG_DREAM_MESTEMA_STILL"] as Array[StringName])
					var key: String = _state_key(Game.state.run.flags, dead)
					if not known.has(key):
						known[key] = true
						todo.append([Game.state.run.flags.duplicate(), dead])
	assert_eq(most, 9)
	assert_true(known.size() > 100, "states walked: %d" % known.size())
	var never: Array[StringName] = []
	for n: DialogueNode in _def().nodes:
		if n.text_key != &"" and not _seen.has(n.id):
			never.append(n.id)
	assert_eq(never, [] as Array[StringName], "every line of his can be heard")


## Their secrets are out by day: nobody can be asked for them again.
func _learn_all() -> void:
	Game.set_flag(&"innkeeper_told_of_brother")
	for t: StringName in [&"tru_dose", &"tru_chain"]:
		if not Game.state.run.truths_found.has(t):
			Game.state.run.truths_found.append(t)


## The conversation of the waking day, taken to `node` by its own answers; false when they no longer lead there.
func _by_day(dialogue: StringName, node: StringName) -> bool:
	var def: DialogueDef = Content.get_def(dialogue) as DialogueDef
	for i: int in range(6):
		var t: Talk = Talk.new(def)
		t.begin()
		if not t.is_open() or i >= t.line.choice_keys.size():
			t.close(&"left")
			continue
		t.choose(i)
		var there: bool = t.is_open() and t.line.text_key == def.nodes.filter(func(n: DialogueNode) -> bool: return n.id == node)[0].text_key
		t.close(&"left")
		if there:
			return true
	return false


func test_the_errands_are_done_by_the_real_talks_of_the_day() -> void:
	for step: Array in [[&"garlic", &"", &""], [&"bed", &"dlg_innkeeper", &"guest"], [&"dose", &"dlg_herbalist", &"asks"],
			[&"chain", &"dlg_blacksmith", &"chain"]]:
		var what: String = str(step[0])
		var said: Array[StringName] = _visit(0)
		assert_true(said.has(StringName("DLG_DREAM_MESTEMA_WANT_" + what.to_upper())), "%s is asked for: %s" % [what, str(said)])
		if what == "garlic":
			Game.add_item(&"itm_garlic", 1)
			continue
		var asked: StringName = ASKED[["bed", "dose", "chain"].find(what)]
		assert_false(Game.flag(asked), "not done beforehand")
		# the first meeting may not offer the question yet
		var dialogue: StringName = StringName(str(step[1]))
		var node: StringName = StringName(str(step[2]))
		if not _by_day(dialogue, node):
			assert_true(_by_day(dialogue, node), "%s can be asked by day" % what)
		assert_true(Game.flag(asked), "%s: the day's talk counts" % what)
	assert_true(_visit(0).has(&"DLG_DREAM_MESTEMA_CHAIN_YES"))


func test_what_is_known_already_is_never_an_errand() -> void:
	_learn_all()
	_visit(0)
	Game.add_item(&"itm_garlic", 1)
	var said: Array[StringName] = _visit(0)
	assert_true(said.has(&"DLG_DREAM_MESTEMA_WANT_HANDS"), "nothing else is left to ask for: %s" % str(said))


func test_an_answer_broken_off_can_be_asked_again() -> void:
	Game.set_flag(&"dream_met_mestema")
	Game.set_flag(ANSWERED, false)
	var t: Talk = Talk.new(_def())
	t.begin()
	for i: int in range(STEPS_MAX):
		if t.line.text_key == &"DLG_DREAM_MESTEMA_CAVE_1":
			break
		if t.line.choice_keys.is_empty():
			t.confirm()
		else:
			t.choose(0)
	assert_eq(t.line.text_key, &"DLG_DREAM_MESTEMA_CAVE_1")
	t.close(&"left")
	assert_eq(_talk(0), [&"DLG_DREAM_MESTEMA_CANDLE"] as Array[StringName], "one answer a night all the same")
	assert_true(_visit(0).has(&"DLG_DREAM_MESTEMA_CAVE_2"), "the whole of it the next night")
