extends TestCase
## The sin that words an answer, `said`, and Satan over a line of a talk or through a mouth, without a scene
## (studio/talk/plan.md step 2). The talks and sentences are made here; the committed words are not used.

const OUT: String = "user://satan_fixture"
const OUTSIDE: String = "\"enough\":\"e\",\"shut\":\"h\",\"last\":[{\"say\":\"k\"}],"
const ALL_SINS: String = "\"as\":{\"ire\":\"i\",\"lust\":\"l\",\"avarice\":\"a\",\"pride\":\"p\"}"

var _voice: SatanVoice
var _said: Array[StringName] = []


func before_each() -> void:
	Game.new_game(1)
	Clock.set_hour(10.0)
	_said.clear()
	assert_eq(_load({"worded.json": _worded_talk(), "child.json": _child_talk()}), [] as Array[String])
	_voice = SatanVoice.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(_voice)


func after_each() -> void:
	if Bus.line_said.is_connected(_on_line):
		Bus.line_said.disconnect(_on_line)
	_voice.free()
	TalkFixture.unload()
	Game.new_game(1)


func _on_line(_id: StringName, key: StringName) -> void:
	_said.append(key)


static func _file(id: String, npc: String, nodes: String) -> String:
	return "{\"id\":\"%s\",\"npc\":\"%s\",\"start\":\"a\",%s\"nodes\":[%s]}" % [id, npc, OUTSIDE, nodes]


static func _worded_talk() -> String:
	return _file("dlg_vt", "npc_baker", ",".join([
		"{\"id\":\"a\",\"say\":\"A\",\"silence\":\"a2\",\"choices\":["
		+ "{\"say\":\"plain\",\"to\":\"b\"},"
		+ "{\"say\":\"asked\",\"to\":\"b\",\"do\":[{\"flag\":\"vt_asked\"}],\"as\":{\"pride\":\"Tell me.\",\"ire\":\"Now.\","
		+ "\"lust\":\"For me?\",\"avarice\":\"How much?\"},\"as_to\":{\"pride\":\"c\"}},"
		+ "{\"say\":\"third\",\"to\":\"b\"," + ALL_SINS + "},"
		+ "{\"cede\":\"pride\",\"whisper\":\"w\",\"say\":\"forced\",\"to\":\"b\"}]}",
		"{\"id\":\"a2\",\"say\":\"Q\",\"answers_of\":\"a\"}",
		"{\"id\":\"b\",\"say\":\"B\",\"voice\":[{\"kind\":\"ear\",\"say\":\"ear one\",\"if\":[{\"flag\":\"vt_ear\"}]},"
		+ "{\"kind\":\"memory\",\"say\":\"you chose\",\"if\":[{\"said\":\"worded/a/2\"}]},"
		+ "{\"kind\":\"memory\",\"say\":\"you passed\",\"if\":[{\"unsaid\":\"worded/a/2\"}]}],\"to\":\"d\"}",
		"{\"id\":\"c\",\"say\":\"C\",\"to\":\"b\"}",
		"{\"id\":\"d\",\"say\":\"D\",\"voice\":[{\"kind\":\"ear\",\"say\":\"ear two\"}],\"choices\":["
		+ "{\"say\":\"on\",\"to\":\"e\"},{\"cede\":\"pride\",\"whisper\":\"w\",\"say\":\"forced\",\"to\":\"e\"}]}",
		"{\"id\":\"e\",\"say\":\"E\",\"voice\":[{\"kind\":\"memory\",\"say\":\"m\"}]}",
	]))


static func _child_talk() -> String:
	return _file("dlg_vt_child", "amb_56",
			"{\"id\":\"a\",\"say\":\"A\",\"choices\":[{\"say\":\"asked\"," + ALL_SINS + "}]}")


func _load(sources: Dictionary) -> Array[String]:
	var typed: Dictionary[String, String] = {}
	for k: String in sources:
		typed[k] = sources[k]
	var build: DialogueBuild = DialogueBuild.new()
	if not build.build(typed):
		return build.errors
	DirAccess.make_dir_recursive_absolute(OUT)
	for f: String in DirAccess.get_files_at(OUT):
		DirAccess.remove_absolute(OUT.path_join(f))
	for f: String in build.files:
		FileAccess.open(OUT.path_join(f), FileAccess.WRITE).store_string(build.files[f])
	Content.load_dir(OUT, false)
	return []


func _talk(id: StringName = &"dlg_vt", at: StringName = &"") -> Talk:
	var t: Talk = Talk.new(Content.get_def(id) as DialogueDef)
	t.begin(at)
	return t


func _sin(sin_id: Enums.Sin, value: int) -> void:
	Game.state.run.sins[int(sin_id)] = value


func _keys(t: Talk) -> Array[StringName]:
	return t.line.choice_keys.slice(0, t.line.choice_keys.size() - t.line.standing)


func _plain(numbers: Array) -> Array[StringName]:
	var out: Array[StringName] = []
	for n: Variant in numbers:
		out.append(StringName("DLG_VT_A_C%s" % n))
	return out


# --- the sin words an answer ---

func test_one_answer_is_worded_and_the_others_are_as_they_were() -> void:
	_sin(Enums.Sin.AVARICE, 2)
	assert_eq(_keys(_talk()), _plain([1, 2, 3]), "not below three")
	_sin(Enums.Sin.AVARICE, 3)
	assert_eq(_keys(_talk()), _plain([1, "2_AVARICE", 3]), "the first that has words, no other")
	_sin(Enums.Sin.IRE, 4)
	var t: Talk = _talk()
	assert_eq(_keys(t), _plain([1, "2_IRE", 3]))
	assert_eq(tr(&"TALK_SILENCE"), "Say nothing...")
	assert_eq(t.line.standing, 2)


func test_the_wording_keeps_the_effects_and_may_lead_elsewhere() -> void:
	_sin(Enums.Sin.PRIDE, 3)
	var t: Talk = _talk()
	t.choose(1)
	assert_eq(t.line.text_key, &"DLG_VT_C", "as_to")
	assert_true(Game.flag(&"vt_asked"), "the same effects")
	var entry: Dictionary = Game.state.run.said[0]
	assert_eq(entry["key"], "DLG_VT_A_C2_PRIDE", "what was on screen")
	assert_eq(entry["left"], ["DLG_VT_A_C1", "DLG_VT_A_C3"] as Array[String])
	_sin(Enums.Sin.PRIDE, 0)
	_sin(Enums.Sin.IRE, 3)
	t = _talk()
	t.choose(1)
	assert_eq(t.line.text_key, &"DLG_VT_B", "no as_to for this sin")
	t = _talk()
	t.choose(2)
	assert_eq(Game.state.run.said.back()["left"], ["DLG_VT_A_C1", "DLG_VT_A_C2_IRE"] as Array[String])
	assert_eq(Game.state.run.said.back()["key"], "DLG_VT_A_C3", "the decent ones stay")


func test_lust_words_only_what_may_be_said() -> void:
	_sin(Enums.Sin.LUST, 3)
	var speaker: ActorDef = Content.actor(&"npc_baker")
	var could: bool = speaker.can_lust
	speaker.can_lust = false                    # words only: they go to every grown person, ceding does not
	assert_eq(_keys(_talk()), _plain([1, "2_LUST", 3]))
	speaker.can_lust = true
	assert_eq(_keys(_talk()), _plain([1, "2_LUST", 3]))
	speaker.age_years = 16
	assert_eq(_keys(_talk()), _plain([1, 2, 3]), "under 17 never")
	speaker.age_years = 0
	speaker.can_lust = could
	var child: ActorDef = Content.actor(&"amb_56")
	child.can_lust = true                       # even wrongly flagged
	var t: Talk = _talk(&"dlg_vt_child")
	assert_eq(t.line.choice_keys[0], &"DLG_VT_CHILD_A_C1")
	child.can_lust = false


# --- said and unsaid ---

func _cond(ref: String, unsaid: bool = false) -> Cond:
	var json: String = "{\"id\":\"dlg_probe\",\"npc\":\"npc_baker\",\"start\":\"a\",%s\"nodes\":[{\"id\":\"a\",\"fork\":[{\"to\":\"b\",\"if\":[{\"%s\":\"%s\"}]},{\"to\":\"b\"}]},{\"id\":\"b\",\"say\":\"x\"}]}" % [OUTSIDE, "unsaid" if unsaid else "said", ref]
	var build: DialogueBuild = DialogueBuild.new()
	var sources: Dictionary[String, String] = {"worded.json": _worded_talk(), "probe.json": json}
	assert_true(build.build(sources), str(build.errors))
	FileAccess.open(OUT.path_join("probe.res.tres"), FileAccess.WRITE).store_string(build.files["dlg_probe.tres"])
	var def: DialogueDef = ResourceLoader.load(OUT.path_join("probe.res.tres"), "", ResourceLoader.CACHE_MODE_IGNORE) as DialogueDef
	DirAccess.remove_absolute(OUT.path_join("probe.res.tres"))
	return def.nodes[0].choices[0].conditions[0]


func _holds(cond: Cond) -> bool:
	return DialogueRules.holds(cond, TalkFacts.gather(&"npc_baker"))


func test_said_and_unsaid_count_every_wording() -> void:
	var two: Cond = _cond("worded/a/2")
	var passed: Cond = _cond("worded/a/2", true)
	var cede: Cond = _cond("worded/a/cede")
	var silence: Cond = _cond("worded/a/silence")
	assert_false(_holds(two) or _holds(passed) or _holds(cede) or _holds(silence))
	var t: Talk = _talk()
	t.choose(0)
	assert_false(_holds(two))
	assert_true(_holds(passed), "it was on screen and was left there")
	_sin(Enums.Sin.IRE, 3)
	t = _talk()
	t.choose(1)
	assert_true(_holds(two), "a sin's wording is the answer")
	assert_false(_holds(passed), "given since")
	assert_false(_holds(cede) or _holds(silence))
	t = _talk()
	t.cede()
	assert_true(_holds(cede))
	t = _talk()
	t.choose(t.line.choice_keys.find(Talk.SILENCE_KEY))
	t.tick(2.0)
	assert_true(_holds(silence))
	two.negate = true
	assert_false(_holds(two))


func test_said_works_in_small_talk_too() -> void:
	var build: DialogueBuild = DialogueBuild.new()
	var sources: Dictionary[String, String] = {"worded.json": _worded_talk()}
	var small: String = "{\"lines\":[{\"who\":[\"folk\"],\"say\":\"x\"},{\"who\":[\"folk\"],\"say\":\"y\",\"if\":[{\"said\":\"worded/a/1\"}]}]}"
	assert_true(build.build(sources, small), str(build.errors))
	assert_true(build.files["small_talk.tres"].contains("cond_said"))


func test_what_the_builder_refuses() -> void:
	var line: String = "{\"id\":\"a\",\"say\":\"x\",\"choices\":[{\"say\":\"y\"%s}]}"
	var cases: Array = [
		[line % ",\"as\":{\"sloth\":\"z\"}", "unknown key"],
		[line % ",\"as_to\":{\"ire\":\"a\"}", "without `as`"],
		[line % ",\"as\":{\"ire\":\"z\"},\"as_to\":{\"pride\":\"a\"}", "does not"],
		[line % ",\"as\":{\"ire\":\"z\"},\"as_to\":{\"ire\":\"q\"}", "no node"],
		[line % ",\"as\":{\"ire\":\"z\"},\"cede\":\"pride\",\"whisper\":\"w\"", "plain answer"],
		[line % ",\"if\":[{\"said\":\"x/a/9\"}]", "names no answer"],
		[line % ",\"if\":[{\"said\":\"x/a/cede\"}]", "names no answer"],
		[line % ",\"if\":[{\"said\":\"x/q/1\"}]", "no line"],
		[line % ",\"if\":[{\"said\":\"other/a/1\"}]", "a talk there is"],
		[line % ",\"if\":[{\"unsaid\":\"x/a/silence\"}]", "numbered"],
		["{\"id\":\"a\",\"say\":\"x\",\"voice\":[{\"kind\":\"loud\",\"say\":\"y\"}]}", "`ear` or `memory`"],
		["{\"id\":\"a\",\"say\":\"x\",\"voice\":[{\"kind\":\"ear\"}]}", "no words"],
	]
	for c: Array in cases:
		var build: DialogueBuild = DialogueBuild.new()
		var sources: Dictionary[String, String] = {"x.json": _file("dlg_x", "npc_baker", str(c[0]))}
		assert_false(build.build(sources), str(c[0]))
		assert_true("; ".join(build.errors).contains(str(c[1])), "%s: %s" % [c[1], str(build.errors)])
	for c: String in ["\"as\":{\"ire\":\"z\"}", "\"if\":[{\"flag\":\"f\"}]"]:
		var dream: DialogueBuild = DialogueBuild.new()
		var json: String = "{\"id\":\"dlg_x\",\"npc\":\"npc_baker\",\"start\":\"a\",\"dream\":true,\"nodes\":[%s]}" % (line % ("," + c))
		var sources: Dictionary[String, String] = {"x.json": json}
		assert_eq(dream.build(sources), c.begins_with("\"if"), "%s %s" % [c, str(dream.errors)])
	var voice: DialogueBuild = DialogueBuild.new()
	var good: String = "{\"who\":[\"folk\"],\"before\":\"b\",\"say\":\"s\",\"after\":\"a\"}"
	var none: Dictionary[String, String] = {}
	assert_true(voice.build(none, "", "{\"lines\":[%s]}" % good), str(voice.errors))
	assert_true(voice.files.has("voice.tres") and voice.voice_csv.contains(",s\n"))
	for bad: Array in [[good.replace(",\"after\":\"a\"", ""), "no words"], [good.replace("}", ",\"cede\":\"pride\"}"), "unknown key"],
			[good.replace("}", ",\"do\":[]}"), "unknown key"], [good.replace("\"folk\"", "\"folk\",\"child\""), "children and by grown"]]:
		assert_false(voice.build(none, "", "{\"lines\":[%s]}" % bad[0]), str(bad[0]))
		assert_true("; ".join(voice.errors).contains(str(bad[1])), str(voice.errors))


func test_a_dream_talk_is_never_worded() -> void:
	var def: DialogueDef = (Content.get_def(&"dlg_vt") as DialogueDef).duplicate() as DialogueDef
	def.dream = true
	_sin(Enums.Sin.IRE, 5)
	var t: Talk = Talk.new(def)
	t.begin()
	assert_eq(t.line.choice_keys.slice(0, -t.line.standing), _plain([1, 2, 3]))


# --- over a line: in the ear and from memory ---

func test_the_voice_stands_where_the_whisper_does_once_a_run_and_on_a_budget() -> void:
	Game.set_flag(&"vt_ear")
	var t: Talk = _talk(&"dlg_vt", &"b")
	assert_eq(t.line.whisper_key, &"DLG_VT_B_V1", "the first that holds")
	assert_eq(t.line.cede_sin, -1)
	assert_eq([Game.state.run.voice_count, Game.state.run.voice_ear], [1, true])
	assert_eq(_talk(&"dlg_vt", &"d").line.cede_sin, int(Enums.Sin.PRIDE))
	assert_eq(_talk(&"dlg_vt", &"d").line.whisper_key, &"DLG_VT_D_W2", "the red prompt goes first")
	assert_eq(Game.state.run.voice_count, 1)
	assert_eq(_talk(&"dlg_vt", &"e").line.whisper_key, &"", "not within a minute")
	_voice._physics_process(61.0)
	assert_eq(_talk(&"dlg_vt", &"b").line.whisper_key, &"", "each sentence once a run; nothing else holds here")
	assert_eq(_talk(&"dlg_vt", &"e").line.whisper_key, &"DLG_VT_E_V1")
	Game.state.run.voice_said.clear()
	_voice._physics_process(61.0)
	Game.state.run.voice_count = 0
	Game.set_flag(&"vt_ear")
	assert_eq(_talk(&"dlg_vt", &"b").line.whisper_key, &"", "one in the ear a day")
	Game.state.time.day += 1
	assert_eq(_talk(&"dlg_vt", &"b").line.whisper_key, &"DLG_VT_B_V1", "a new day")


func test_three_a_day_and_memory_speaks_of_what_was_chosen() -> void:
	var t: Talk = _talk()
	t.choose(1)
	assert_eq(t.line.whisper_key, &"DLG_VT_B_V2", "you chose")
	Game.state.run.said.clear()
	_voice._physics_process(61.0)
	t = _talk()
	t.choose(0)
	assert_eq(t.line.whisper_key, &"DLG_VT_B_V3", "you passed it over")
	_voice._physics_process(61.0)
	assert_eq(_talk(&"dlg_vt", &"e").line.whisper_key, &"DLG_VT_E_V1")
	_voice._physics_process(61.0)
	Game.set_flag(&"vt_ear")
	assert_eq(_talk(&"dlg_vt", &"b").line.whisper_key, &"", "three in a day")


func test_a_line_taken_up_again_has_the_same_voice_and_pays_once() -> void:
	Game.set_flag(&"vt_ear")
	var t: Talk = _talk(&"dlg_vt", &"b")
	assert_eq(t.line.whisper_key, &"DLG_VT_B_V1")
	var saved: Dictionary = JSON.parse_string(JSON.stringify(Game.state.to_dict()))
	Game.state = GameState.from_dict(saved)
	assert_eq(Game.state.dialogue.voice_key, &"DLG_VT_B_V1")
	assert_eq(Game.state.run.voice_said, [&"DLG_VT_B_V1"] as Array[StringName])
	assert_eq([Game.state.run.voice_count, Game.state.run.voice_ear], [1, true])
	var back: Talk = _talk(&"dlg_vt", Game.state.dialogue.node_id)
	assert_eq(back.line.whisper_key, &"DLG_VT_B_V1")
	assert_eq(Game.state.run.voice_count, 1)


func test_old_saves_have_an_unspent_budget() -> void:
	var old: GameState = GameState.from_json(FileAccess.get_file_as_string("res://tests/golden/saves/valley_v1.json"))
	assert_eq([old.run.voice_day, old.run.voice_count, old.run.voice_ear, old.run.voice_said.size()], [0, 0, false, 0])
	assert_eq(old.dialogue.voice_key, &"")
	var fresh: Dictionary = RunState.new().to_dict()
	assert_false(fresh.has("voice_day") or fresh.has("voice_said"), "saves stay as they were")


# --- through a mouth ---

func _mouths(count: int) -> Array[VoiceMouthLine]:
	var out: Array[VoiceMouthLine] = []
	for i: int in range(count):
		var line: VoiceMouthLine = VoiceMouthLine.new()
		line.who = [&"folk"] as Array[StringName]
		line.before_key = StringName("VOICE_%d_B" % i)
		line.say_key = StringName("VOICE_%d_S" % i)
		line.after_key = StringName("VOICE_%d_A" % i)
		out.append(line)
	return out


func test_from_shadow_four_one_time_in_four() -> void:
	var def: VoiceDef = Content.get_def(VoiceDef.ID) as VoiceDef
	var kept: Array[VoiceMouthLine] = def.lines
	def.lines = _mouths(400)
	Bus.line_said.connect(_on_line)
	var folk: Array[StringName] = [&"folk"]
	var who: CombatActor = CombatActor.new()
	who.actor_id = &"amb_01"
	Soul.debug_set_shadow(3)
	for i: int in range(40):
		assert_eq(_voice.through(who, folk), 0.0, "not below Shadow four")
	Soul.debug_set_shadow(4)
	var got: int = 0
	for i: int in range(400):
		Game.state.run.voice_count = 0
		_voice._since_s = INF
		_voice._mouths.clear()
		if _voice.through(who, folk) > 0.0:
			got += 1
		_voice._npc = &""
	assert_true(got > 70 and got < 130, "about one in four: %d of 400" % got)
	assert_eq(Game.state.run.voice_said.size(), got, "each once")
	assert_eq(_said.size(), got, "what they say before it comes at once")
	who.free()
	def.lines = kept
