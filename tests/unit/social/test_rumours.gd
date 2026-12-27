extends TestCase
## Rumours and the village's name (studio/talk/plan.md step 5) without a scene: what starts one, the bells, the name, the
## tracing, the prices, the save and what the builder refuses. The words are those as committed.

var _voice_of: Rumours = null
var _tuning: RumourTuning
var _hear: float = 0.0


func before_each() -> void:
	Game.new_game(1)
	_tuning = Rumours.tuning()
	_hear = _tuning.hear_chance


func after_each() -> void:
	_tuning.hear_chance = _hear
	if _voice_of != null:
		_voice_of.free()
		_voice_of = null
	Game.new_game(1)


## Game time goes on; no bell rings unless asked for.
func _later(hours: float) -> void:
	var at: float = Clock.absolute_hours() + hours
	Game.state.time.day = floori(at / 24.0)
	Game.state.time.hour = fposmod(at - floorf(at / 24.0) * 24.0 + Clock.tuning.day_start_hour, 24.0)


func _bell(after_hours: float = 2.0, bell: Enums.Bell = Enums.Bell.SEXT) -> void:
	_later(after_hours)
	Rumours.on_bell(bell)


func _stage(id: StringName) -> int:
	return RumourRules.stage_of(Game.state.run.rumours[id]) if Game.state.run.rumours.has(id) else -1


func _deed(id: StringName, witnesses: int, subject: StringName = &"amb_01") -> void:
	Soul.commit_deed(id, Vector3.ZERO, witnesses, subject)


## Told, and grown to the last stage.
func _grown(id: StringName, told: bool = true) -> void:
	if told:
		Rumours.tell(id)
	else:
		Rumours.start(id, false)
	_bell()
	_bell()
	assert_eq(_stage(id), 2, String(id))


func test_the_content_is_there() -> void:
	var ids: Array[StringName] = []
	for d: RumourDef in Rumours.defs():
		ids.append(d.id)
		assert_eq(d.tell_keys.size(), 3, String(d.id))
		for key: StringName in d.tell_keys + d.greet_keys:
			assert_ne(tr(key), String(key))
			assert_true(RumourRules.is_rumour(key))
		assert_eq(d.name_key != &"", d.about == RumourDef.PLAYER, String(d.id))
	assert_eq(ids.size(), 12)


func test_a_seen_deed_starts_one_and_an_unseen_one_does_not() -> void:
	_voice_of = Rumours.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(_voice_of)
	_deed(&"deed_violence", 0)
	assert_true(Game.state.run.rumours.is_empty(), "nobody saw it")
	_deed(&"deed_violence", 1, &"amb_02")
	assert_eq(Game.state.run.rumours.keys(), [&"rum_fist"] as Array[StringName])
	assert_eq(_stage(&"rum_fist"), 0)
	assert_eq(Game.state.run.rumours[&"rum_fist"]["told_by_player"], false)
	Soul.speak_truth(&"tru_names", &"npc_priest")
	assert_true(Rumours.is_running(&"rum_asker"), "the elder is the witness")


func test_the_bells_move_it_on_and_then_it_is_gone() -> void:
	Rumours.start(&"rum_fist", false)
	_bell(1.0)
	assert_eq(_stage(&"rum_fist"), 0, "it has not stood long enough")
	_bell(2.0, Enums.Bell.MIDNIGHT)
	assert_eq(_stage(&"rum_fist"), 0, "Midnight moves nothing")
	_bell(0.0)
	assert_eq(_stage(&"rum_fist"), 1)
	Rumours.start(&"rum_fist", false)
	assert_eq(_stage(&"rum_fist"), 1, "done again, the stage stays")
	_bell(1.0)
	assert_eq(_stage(&"rum_fist"), 1, "but it stands anew")
	_bell(1.0)
	_bell()
	assert_eq(_stage(&"rum_fist"), 2, "never more than two")
	_later(45.0)
	assert_true(Rumours.is_running(&"rum_fist"))
	_later(1.0)
	assert_false(Rumours.is_running(&"rum_fist"))
	Rumours.settle()
	assert_true(Game.state.run.rumours.is_empty())


func test_a_clock_that_is_set_moves_nothing() -> void:
	_voice_of = Rumours.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(_voice_of)
	Clock.set_hour(9.0)
	Rumours.start(&"rum_fist", false)
	Clock.set_hour(20.0)
	assert_eq(_stage(&"rum_fist"), 0)
	Clock.advance(900.0)
	assert_eq(_stage(&"rum_fist"), 1, "a bell that rings does")


func test_told_once_a_day_and_ended() -> void:
	assert_true(Rumours.may_tell())
	Rumours.tell(&"rum_smith")
	assert_false(Rumours.may_tell())
	assert_eq(Game.state.run.rumours[&"rum_smith"]["told_by_player"], true)
	assert_false(TalkFacts.gather(&"npc_baker").may_tell_rumour)
	_later(24.0)
	assert_true(Rumours.may_tell())
	Rumours.end(&"rum_smith")
	assert_false(Rumours.is_running(&"rum_smith"))


func test_a_rumour_about_the_dead_is_over() -> void:
	Rumours.tell(&"rum_smith")
	Game.kill_npc(&"npc_blacksmith", &"", 0)
	assert_false(Rumours.is_running(&"rum_smith"))
	Rumours.settle()
	assert_true(Game.state.run.rumours.is_empty())
	Rumours.start(&"rum_smith", true)
	assert_true(Game.state.run.rumours.is_empty(), "and none starts")


func test_the_name_is_the_heaviest_and_a_tie_keeps_it() -> void:
	Rumours.start(&"rum_fist", false)
	Rumours.on_day(1)
	assert_eq(Game.state.run.known_as, &"", "only at the last stage")
	_bell()
	_bell()
	Rumours.on_day(1)
	assert_eq(Game.state.run.known_as, &"rum_fist")
	_grown(&"rum_fingers", false)                        # the same weight
	Rumours.on_day(2)
	assert_eq(Game.state.run.known_as, &"rum_fist", "a tie keeps the name there is")
	_grown(&"rum_butcher", false)
	Rumours.on_day(3)
	assert_eq(Game.state.run.known_as, &"rum_butcher")
	_later(100.0)
	Rumours.on_day(7)
	assert_eq(Game.state.run.known_as, &"rum_butcher", "the name stays when the rumour is gone")
	_grown(&"rum_bishop", false)
	Rumours.on_day(8)
	assert_eq(Game.state.run.known_as, &"rum_bishop", "until another takes it")


func test_a_told_rumour_is_traced_six_hours_after_the_last_stage() -> void:
	_grown(&"rum_smith")
	_later(5.0)
	assert_false(Rumours.is_traced(&"rum_smith"))
	assert_false(Rumours.snubs(&"npc_blacksmith"))
	_later(1.0)
	assert_true(Rumours.is_traced(&"rum_smith"))
	assert_true(Rumours.snubs(&"npc_blacksmith"), "no greeting before it is said")
	assert_false(Rumours.snubs(&"npc_herbalist"))
	Rumours.settle()
	Game.kill_npc(&"npc_baker", &"", 0)
	assert_true(Rumours.is_traced(&"rum_smith"), "traced for good")
	var t: Talk = Talk.new(Content.get_def(&"dlg_blacksmith") as DialogueDef)
	t.begin()
	assert_eq(t.line.text_key, &"DLG_BLACKSMITH_TRACED")
	assert_false(Rumours.snubs(&"npc_blacksmith"))
	t.close(&"left")
	var again: Talk = Talk.new(Content.get_def(&"dlg_blacksmith") as DialogueDef)
	again.begin()
	assert_ne(again.line.text_key, &"DLG_BLACKSMITH_TRACED", "once")


func test_taking_it_back_ends_it() -> void:
	_grown(&"rum_witch")
	_later(6.0)
	var standing: int = Game.state.run.standing_hundredths
	var t: Talk = Talk.new(Content.get_def(&"dlg_herbalist") as DialogueDef)
	t.begin()
	t.choose(0)
	assert_false(Game.state.run.rumours.has(&"rum_witch"))
	assert_eq(Game.state.run.standing_hundredths, standing - 10)


func test_no_tracing_without_the_baker_or_a_teller() -> void:
	_grown(&"rum_smith")
	Game.kill_npc(&"npc_baker", &"", 0)
	_later(10.0)
	assert_false(Rumours.is_traced(&"rum_smith"))
	Game.new_game(1)
	_grown(&"rum_smith", false)
	_later(10.0)
	assert_false(Rumours.is_traced(&"rum_smith"), "nobody told it")


func test_prices_give_way_from_the_second_stage_on() -> void:
	var smith: ShopDef = Shop.def(&"shop_blacksmith")
	var crossbow: ShopOffer = Shop.offer_of(smith, &"wpn_crossbow")
	Rumours.tell(&"rum_smith")
	assert_eq(Shop.price_today(crossbow, smith.npc_id), 30)
	_bell()
	assert_eq(Shop.price_today(crossbow, smith.npc_id), 24)
	assert_eq(Shop.price_today(crossbow, &"npc_innkeeper"), 30, "his alone")
	_bell()
	assert_eq(Shop.price_today(crossbow, smith.npc_id), 24)
	Rumours.end(&"rum_smith")
	assert_eq(Shop.price_today(crossbow, smith.npc_id), 30)


func test_what_is_heard() -> void:
	var folk: Array[StringName] = [&"folk", &"man"]
	_tuning.hear_chance = 1.0
	assert_eq(Rumours.tell_line(folk), &"", "nothing runs")
	Rumours.start(&"rum_fist", false)
	assert_eq(Rumours.tell_line([&"watch"] as Array[StringName]), &"")
	assert_eq(Rumours.tell_line([&"child"] as Array[StringName]), &"")
	assert_eq(Rumours.tell_line([&"npc_baker"] as Array[StringName]), &"")
	assert_eq(Rumours.tell_line(folk), &"RUM_FIST_TELL1")
	assert_eq(Rumours.tell_line(folk), &"", "not to their face twice")
	Rumours.start(&"rum_smith", false)
	assert_eq(Rumours.tell_line([&"youth"] as Array[StringName]), &"RUM_SMITH_TELL1")
	assert_eq(Rumours.tell_line(folk), &"RUM_SMITH_TELL1", "about somebody else it is said again")
	_bell()
	assert_eq(Rumours.tell_line(folk), &"RUM_FIST_TELL2", "a new stage is new")
	assert_eq(Game.state.run.rumours[&"rum_fist"]["heard"], 1)
	_tuning.hear_chance = 0.0
	assert_eq(Rumours.tell_line(folk), &"")


func test_the_name_greets() -> void:
	var folk: Array[StringName] = [&"folk"]
	assert_eq(Rumours.greet_line(folk), &"")
	Game.state.run.known_as = &"rum_fist"
	var named: int = 0
	for i: int in range(600):
		var key: StringName = Rumours.greet_line(folk)
		if key != &"":
			named += 1
			assert_true(String(key).begins_with("RUM_FIST_GREET"))
	assert_true(named > 360 and named < 440, "two in three: %d of 600" % named)
	assert_eq(Rumours.greet_line([&"watch"] as Array[StringName]), &"")


func test_the_state_is_saved_and_left_out_while_empty() -> void:
	var empty: Dictionary = Game.state.run.to_dict()
	for key: String in ["rumours", "known_as", "rumour_told_day"]:
		assert_false(empty.has(key), key)
	_grown(&"rum_smith")
	Game.state.run.known_as = &"rum_fist"
	var before: Dictionary[StringName, Dictionary] = Game.state.run.rumours.duplicate(true)
	var text: Dictionary = JSON.parse_string(JSON.stringify(Game.state.run.to_dict()))
	var back: RunState = RunState.from_dict(text)
	assert_eq(back.rumours.keys(), before.keys())
	for key: String in before[&"rum_smith"]:
		assert_eq(back.rumours[&"rum_smith"][key], before[&"rum_smith"][key], key)
	assert_eq([back.known_as, back.rumour_told_day], [&"rum_fist", Game.state.run.rumour_told_day])


func test_conditions() -> void:
	var facts: TalkFacts = TalkFacts.new()
	var running: CondRumour = CondRumour.new()
	running.rumour_id = &"rum_smith"
	var known: CondKnownAs = CondKnownAs.new()
	known.rumour_id = &"rum_fist"
	assert_false(DialogueRules.holds(running, facts) or DialogueRules.holds(known, facts))
	assert_true(DialogueRules.holds(CondMayTellRumour.new(), facts))
	facts.rumours.append(&"rum_smith")
	facts.known_as = &"rum_fist"
	assert_true(DialogueRules.holds(running, facts) and DialogueRules.holds(known, facts))
	running.traced = true
	assert_false(DialogueRules.holds(running, facts))
	facts.traced.append(&"rum_smith")
	assert_true(DialogueRules.holds(running, facts))


func test_the_builder_refuses() -> void:
	var good: String = FileAccess.get_file_as_string("res://content_src/rumours.json")
	var talk: String = "{\"id\":\"dlg_a\",\"npc\":\"npc_a\",\"start\":\"a\",%s\"nodes\":[{\"id\":\"a\",\"say\":\"x\",%s}]}"
	var out: String = "\"enough\":\"e\",\"shut\":\"h\",\"last\":[{\"say\":\"k\"}],"
	var npc_one: String = "{\"rumours\":[{\"id\":\"rum_a\",\"about\":\"npc_baker\",\"ask\":\"a\",\"baker\":\"b\",\"tells\":[\"1\",\"2\",\"3\"]}]}"
	var cases: Array = [
		[talk % [out, "\"do\":[{\"rumour\":\"rum_no\"}]"], good, "no such rumour"],
		[talk % [out, "\"do\":[{\"end_rumour\":\"rum_no\"}]"], good, "no such rumour"],
		[talk % [out, "\"choices\":[{\"say\":\"y\",\"if\":[{\"known_as\":\"rum_bed\"}]}]"], good, "about the player"],
		[talk % ["\"dream\":true,", "\"do\":[{\"rumour\":\"rum_bed\"}]"], good, "dream"],
		[talk % ["\"dream\":true,", "\"choices\":[{\"say\":\"y\",\"if\":[{\"may_tell_rumour\":true}]}]"], good, "dream"],
		[talk % [out, "\"to\":\"a\""], npc_one.replace(",\"3\"", ""), "3 `tells`"],
		[talk % [out, "\"to\":\"a\""], npc_one.replace("\"ask\":\"a\",", ""), "needs `ask`"],
		[talk % [out, "\"to\":\"a\""], npc_one.replace("npc_baker", "player"), "needs `name`"],
	]
	for case: Array in cases:
		var build: DialogueBuild = DialogueBuild.new()
		var sources: Dictionary[String, String] = {"a.json": case[0]}
		var rumours: String = case[1]
		build.build(sources, "", "", rumours)
		var want: String = case[2]
		assert_true("; ".join(build.errors).contains(want), "%s: %s" % [want, str(build.errors)])
