extends TestCase
## Mestema's talk in the dream (content/dialogue/dlg_dream_mestema), walked without a scene: a visit clears the run flag
## of the one answer, the errands may be done or not, their people may die, the Shadow rises. Every order of choosing
## them is walked: every talk ends, every node can be reached, and nothing keeps the questions from running out.

const ID: StringName = &"dlg_dream_mestema"
const ANSWERED: StringName = &"mestema_answered"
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
			assert_eq(tr(t.line.choice_keys[t.line.choice_keys.size() - 1]), "Not now.", "a way out")
			t.choose(mini(pick, t.line.choice_keys.size() - 1))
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


func test_not_now_costs_no_answer() -> void:
	_visit(3)
	assert_false(Game.flag(ANSWERED))
	assert_true(_talk(0).has(&"DLG_DREAM_MESTEMA_CAVE_1"), "asked after all")


## What lasts from one night to the next that the talk asks about: the flags and who has died.
func _state_key(flags: Dictionary, dead: Array) -> String:
	var names: PackedStringArray = []
	for f: Variant in flags:
		if str(f) != String(ANSWERED):
			names.append(str(f))
	names.sort()
	return "%s|%s" % [",".join(names), str(dead)]


func _answers() -> int:
	var n: int = 0
	for f: StringName in Game.state.run.flags:
		n += 1 if String(f).begins_with("mestema_said_") else 0
	return n


func test_every_order_of_visits_reaches_every_line_and_runs_dry() -> void:
	# each night: the errand done (garlic in the pocket, the questions asked, hands clean), left alone, or its people dead
	var todo: Array = [[{}, [] as Array[StringName]]]
	var known: Dictionary[String, bool] = {}
	var most: int = 0
	while not todo.is_empty():
		var entry: Array = todo.pop_back()
		var flags: Dictionary = entry[0]
		var were_dead: Array = entry[1]
		for night: String in ["done", "left", "dead"]:
			for pick: int in range(4):
				for shadow: int in ([1, 3, 4, 5] if flags.size() == 4 else [1]):
					Game.state.run.flags.assign(flags.duplicate())
					Game.state.run.shadow_start = shadow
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
					else:
						dead = PEOPLE.duplicate()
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
