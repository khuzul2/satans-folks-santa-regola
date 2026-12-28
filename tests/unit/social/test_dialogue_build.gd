extends TestCase
## The builder (tools/validate/dialogue_build.gd): the committed files are what the JSON builds; what cannot be built is
## refused; the validator catches what a conversation must not have.


func test_the_committed_files_are_what_the_sources_build() -> void:
	var build: DialogueBuild = DialogueBuild.new()
	assert_true(build.build_dir(DialogueBuild.SOURCE_DIR), str(build.errors))
	var on_disk: Array[String] = []
	for f: String in DirAccess.get_files_at(DialogueBuild.OUT_DIR):
		if f.trim_suffix(".remap").ends_with(".tres"):
			on_disk.append(f.trim_suffix(".remap"))
	on_disk.sort()
	var built: Array[String] = []
	built.assign(build.files.keys())
	built.sort()
	assert_eq(on_disk, built, "one file per source")
	for f: String in build.files:
		assert_eq(FileAccess.get_file_as_string(DialogueBuild.OUT_DIR.path_join(f)), build.files[f],
				f + " (run tools/validate/build_dialogue.tscn)")
	assert_eq(FileAccess.get_file_as_string(DialogueBuild.CSV_PATH), build.csv, "dialogue.csv")
	assert_eq(FileAccess.get_file_as_string(DialogueBuild.VOICE_CSV_PATH), build.voice_csv, "voice.csv")
	assert_eq(FileAccess.get_file_as_string(DialogueBuild.RUMOURS_CSV_PATH), build.rumours_csv, "rumours.csv")
	assert_true(build.files.has("rumours.tres"), "the rumours are built too")
	assert_eq(FileAccess.get_file_as_string(DialogueBuild.REGOLA_CSV_PATH), build.regola_csv, "regola.csv")
	assert_true(build.files.has("regola.tres"), "the Regola is built too")
	assert_true(build.files.has("small_talk.tres"), "small talk is built too")
	assert_eq(FileAccess.get_file_as_string(DialogueBuild.SMALL_CSV_PATH), build.small_csv, "small_talk.csv")
	assert_ne(tr(&"DLG_INNKEEPER_FIRST"), "DLG_INNKEEPER_FIRST", "the words are loaded")
	assert_ne(tr(&"PROMPT_TALK"), "PROMPT_TALK")


func _errors(json: String) -> String:
	var build: DialogueBuild = DialogueBuild.new()
	var sources: Dictionary[String, String] = {"a.json": json}
	build.build(sources)
	return "; ".join(build.errors)


const OUTSIDE: String = "\"enough\":\"e\",\"shut\":\"h\",\"last\":[{\"say\":\"k\"}],"


func _file(nodes: String, extra: String = OUTSIDE) -> String:
	return "{\"id\":\"dlg_a\",\"npc\":\"npc_a\",\"start\":\"a\",%s\"nodes\":[%s]}" % [extra, nodes]


func test_what_cannot_be_built_is_refused() -> void:
	assert_eq(_errors(_file("{\"id\":\"a\",\"say\":\"x\"}")), "")
	assert_true(_errors(_file("{\"id\":\"a\",\"say\":\"x\",\"to\":\"b\"}")).contains("no node"))
	assert_true(_errors(_file("{\"id\":\"a\",\"says\":\"x\"}")).contains("unknown key"))
	assert_true(_errors(_file("{\"id\":\"a\",\"say\":\"x\",\"do\":[{\"flga\":\"y\"}]}")).contains("no known kind"))
	assert_true(_errors(_file("{\"id\":\"a\",\"say\":\"x\",\"do\":[{\"deed\":\"deed_theft\"}]}", "\"dream\":true,")).contains("dream"))
	assert_true(_errors(_file("{\"id\":\"a\",\"say\":\"x\",\"choices\":[{\"say\":\"y\",\"cede\":\"pride\",\"whisper\":\"w\"}]}",
			"\"dream\":true,")).contains("dream"))
	assert_true(_errors("[").contains("JSON"))
	assert_true(_errors(_file("{\"id\":\"a\",\"say\":\"x\"}", "\"name\":\"Mestema\",")).contains("name"))


func test_a_talk_may_give_its_speaker_another_name() -> void:
	var def: DialogueDef = Content.get_def(&"dlg_dream_mestema") as DialogueDef
	assert_eq(def.name_key, &"NPC_MESTEMA_NAME")
	assert_eq(tr(def.name_key), "Mestema")
	var named: Talk = Talk.new(def)
	named.begin()
	assert_eq(named.line.name_key, &"NPC_MESTEMA_NAME")
	var by_day: Talk = Talk.new(Content.get_def(&"dlg_innkeeper") as DialogueDef)
	by_day.begin()
	assert_eq(by_day.line.name_key, Content.actor(&"npc_innkeeper").name_key)
	var check: ContentCheck = ContentCheck.new()
	def = def.duplicate() as DialogueDef
	def.name_key = &"NPC_NOBODY_NAME"
	check._walk(def, "it")
	assert_true(check.failures.any(func(f: String) -> bool: return f.contains("NPC_NOBODY_NAME")), "the key must exist")


func test_the_validator_catches_what_a_talk_must_not_have() -> void:
	var cases: Dictionary[String, String] = {
		"dialogue_fork": "dialogue_fork", "dialogue_dream_silence": "dialogue_dream_silence",
		"dialogue_choice_count": "dialogue_choice_count", "dialogue_two_cedes": "dialogue_two_cedes", "dialogue_dream": "dialogue_dream",
	}
	for folder: String in cases:
		var base: String = "res://tests/fixtures/validate/content".path_join(folder)
		var check: ContentCheck = ContentCheck.new()
		check.run(base.path_join("content"), base.path_join("text"), "", "")
		var fired: Array[String] = []
		for f: String in check.failures:
			fired.append(f.get_slice(" ", 1))
		assert_eq(fired, [cases[folder]] as Array[String], "%s: %s" % [folder, str(check.failures)])


func test_silence_answers_of_and_the_words_outside_a_talk_are_refused_when_wrong() -> void:
	var line: String = "{\"id\":\"a\",\"say\":\"x\",\"choices\":[{\"say\":\"y\"}]}"
	var cases: Array = [
		[_file(line, "\"shut\":\"h\",\"last\":[{\"say\":\"k\"}],"), "`enough`"],
		[_file(line, "\"enough\":\"e\",\"last\":[{\"say\":\"k\"}],"), "`shut`"],
		[_file(line, "\"enough\":\"e\",\"shut\":\"h\","), "`last`"],
		[_file(line, "\"enough\":\"e\",\"shut\":\"h\",\"last\":[{\"say\":\"k\",\"if\":[{\"flag\":\"f\"}]}],"), "no `if`"],
		[_file("{\"id\":\"a\",\"say\":\"x\"}", "\"dream\":true,\"last\":[{\"say\":\"k\"}],"), "dream"],
		[_file("{\"id\":\"a\",\"say\":\"x\",\"silence\":\"a\"}"), "`silence`"],
		[_file("{\"id\":\"a\",\"say\":\"x\",\"silence\":\"z\",\"choices\":[{\"say\":\"y\"}]}"), "no node"],
		[_file(line + ",{\"id\":\"b\",\"say\":\"z\",\"answers_of\":\"c\"}"), "`answers_of`"],
		[_file(line + ",{\"id\":\"b\",\"say\":\"z\",\"answers_of\":\"a\",\"choices\":[{\"say\":\"y\"}]}"), "`answers_of`"],
		[_file("{\"id\":\"a\",\"say\":\"x\",\"choices\":[{\"say\":\"y\",\"if\":[{\"by_hand\":false}]}]}"), "`by_hand`"]]
	for case: Array in cases:
		var source: String = case[0]
		var words: String = case[1]
		assert_true(_errors(source).contains(words), "%s: %s" % [words, _errors(source)])
	assert_eq(_errors(_file(line + ",{\"id\":\"b\",\"say\":\"z\",\"answers_of\":\"a\",\"silence\":\"a\"}")), "")


## "Leave..." is the way out; in a dream a silence must lead to a line, because nobody is shut out there.
func test_the_validator_knows_the_standing_rows() -> void:
	var def: DialogueDef = DialogueDef.new()
	def.id = &"dlg_a"
	def.npc_id = &"npc_a"
	def.start_id = &"a"
	var told: CondFlag = CondFlag.new()
	told.flag = &"x"
	var round_again: DialogueChoice = DialogueChoice.new()
	round_again.next_id = &"a"
	round_again.conditions.append(told)
	var a: DialogueNode = DialogueNode.new()
	a.id = &"a"
	a.text_key = &"FX_OK"
	a.choices.append(round_again)
	def.nodes.append(a)
	var waking: ContentCheck = ContentCheck.new()
	waking._check_dialogue(def)
	assert_eq(waking.failures.size(), 0, str(waking.failures))
	def.dream = true
	var dreaming: ContentCheck = ContentCheck.new()
	dreaming._check_dialogue(def)
	var said: String = "; ".join(dreaming.failures)
	assert_true(not said.contains("dialogue_no_exit") and said.contains("dialogue_dream_silence"), said)
	def.dream = false
	a.silence_id = &"gone"
	var lost: ContentCheck = ContentCheck.new()
	lost._check_dialogue(def)
	assert_true("; ".join(lost.failures).contains("dialogue_dangling"), str(lost.failures))
	a.silence_id = &"b"
	var b: DialogueNode = DialogueNode.new()
	b.id = &"b"
	b.text_key = &"FX_OK"
	def.nodes.append(b)
	var reached: ContentCheck = ContentCheck.new()
	reached._check_dialogue(def)
	assert_eq(reached.failures.size(), 0, "a `silence` target is reachable: %s" % str(reached.failures))


## `truth: any` is written with the truths the talk speaks, and takes no `spoken`.
func test_any_truth_counts_what_the_talk_speaks() -> void:
	var nodes: String = "{\"id\":\"a\",\"say\":\"x\",\"choices\":[{\"say\":\"y\",\"to\":\"b\",\"if\":[{\"truth\":\"any\"%s}]}]},"
	nodes += "{\"id\":\"b\",\"say\":\"z\",\"do\":[{\"speak_truth\":\"tru_names\"}]}"
	var build: DialogueBuild = DialogueBuild.new()
	var sources: Dictionary[String, String] = {"a.json": _file(nodes % "")}
	assert_true(build.build(sources), str(build.errors))
	assert_true(build.files["dlg_a.tres"].contains("any = true\namong = Array[StringName]([&\"tru_names\"])"), build.files["dlg_a.tres"])
	assert_true(_errors(_file(nodes % ",\"spoken\":true")).contains("unknown key"))
