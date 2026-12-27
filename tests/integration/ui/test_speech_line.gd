extends TestCase
## SpeechLine (studio/talk/plan.md step 5): small talk never piles up, the lines of the bell still queue.

var _tree: SceneTree
var _view: SpeechLine
var _subtitles: bool


func before_each() -> void:
	_tree = Engine.get_main_loop() as SceneTree
	_subtitles = Settings.subtitles
	Settings.subtitles = true
	_view = SpeechLine.new()
	_tree.root.add_child(_view)


func after_each() -> void:
	_view.queue_free()
	Settings.subtitles = _subtitles
	await _tree.process_frame


func _waiting() -> Array[String]:
	var out: Array[String] = []
	for said: SpeechLine.Said in _view.waiting:
		out.append(said.words.get_slice(":  ", 1))
	return out


func test_small_talk_answers_at_once_and_never_piles_up() -> void:
	Bus.line_said.emit(&"amb_01", &"ST_one")
	_view._process(0.0)
	assert_true(_view.label.text.ends_with("ST_one"))
	Bus.line_said.emit(&"amb_02", &"ST_two")
	Bus.line_said.emit(&"amb_03", &"ST_three")
	assert_eq(_waiting(), ["ST_three"] as Array[String], "one waits")
	_view._process(0.0)
	assert_true(_view.label.text.ends_with("ST_three"), "the new line takes the old one's place")
	assert_eq(_waiting(), [] as Array[String])


func test_without_subtitles_small_talk_still_shows() -> void:
	Settings.subtitles = false
	Bus.line_said.emit(&"amb_01", &"A")
	Bus.line_said.emit(&"amb_02", &"ST_x")
	assert_eq(_waiting(), ["ST_x"] as Array[String])


func test_the_lines_of_the_bell_keep_their_queue() -> void:
	Bus.line_said.emit(&"amb_01", &"A")
	_view._process(0.0)
	Bus.line_said.emit(&"amb_02", &"B")
	Bus.line_said.emit(&"amb_03", &"ST_x")
	Bus.line_said.emit(&"amb_04", &"C")
	Bus.line_said.emit(&"amb_05", &"ST_y")
	assert_eq(_waiting(), ["B", "C", "ST_y"] as Array[String])


func test_last_words_and_shut_words_show_without_subtitles() -> void:
	Settings.subtitles = false
	Bus.line_said.emit(&"amb_01", &"DLG_X_F_PRIDE")
	assert_eq(_waiting(), [] as Array[String], "the bell's lines stay off")
	Bus.line_said.emit(&"amb_02", &"DLG_X__SHUT")
	_view._process(0.0)
	assert_true(_view.label.text.ends_with("DLG_X__SHUT"))
	Bus.line_said.emit(&"amb_03", &"DLG_X_LAST_1")
	_view._process(0.0)
	assert_true(_view.label.text.ends_with("DLG_X_LAST_1"), "at once")


func test_last_words_cut_in_and_small_talk_does_not_drop_them() -> void:
	Bus.line_said.emit(&"amb_01", &"A")
	_view._process(0.0)
	Bus.line_said.emit(&"amb_02", &"B")
	Bus.line_said.emit(&"amb_03", &"DLG_X_LAST_1")
	_view._process(0.0)
	assert_true(_view.label.text.ends_with("DLG_X_LAST_1"), "not after the line of the bell")
	Bus.line_said.emit(&"amb_04", &"ST_x")
	_view._process(0.0)
	assert_true(_view.label.text.ends_with("DLG_X_LAST_1"), "they are heard out")
	assert_eq(_waiting(), ["B", "ST_x"] as Array[String])


func test_a_mouths_three_stand_for_their_times_and_only_last_words_cut_in() -> void:
	Settings.subtitles = false
	Bus.line_said.emit(&"amb_01", &"VOICE_1_B")
	_view._process(0.0)
	assert_true(_view.label.text.ends_with("VOICE_1_B"), "whatever the setting")
	Bus.line_said.emit(&"amb_02", &"ST_x")
	Bus.line_said.emit(&"amb_03", &"DLG_X__SHUT")
	_view._process(1.6)
	assert_true(_view.label.text.ends_with("VOICE_1_B"), "nothing slips in before the next part")
	Bus.line_said.emit(&"amb_01", &"VOICE_1_S")
	_view._process(0.0)
	assert_true(_view.label.text.ends_with("VOICE_1_S"))
	assert_almost(_view.left_s, 2.8 + 0.5, 0.01)
	_view._process(2.8)
	Bus.line_said.emit(&"amb_01", &"VOICE_1_A")
	_view._process(0.0)
	assert_true(_view.label.text.ends_with("VOICE_1_A"))
	assert_almost(_view.left_s, 2.2, 0.01)
	_view._process(2.1)
	assert_true(_view.label.text.ends_with("VOICE_1_A"))
	_view._process(0.2)
	assert_true(_view.label.text.ends_with("DLG_X__SHUT"), "then what waited")


func test_last_words_cut_into_a_mouth() -> void:
	Bus.line_said.emit(&"amb_01", &"VOICE_1_B")
	_view._process(0.0)
	Bus.line_said.emit(&"amb_02", &"DLG_X_LAST_1")
	_view._process(0.0)
	assert_true(_view.label.text.ends_with("DLG_X_LAST_1"))
	Bus.line_said.emit(&"amb_01", &"VOICE_1_S")
	_view._process(0.0)
	assert_true(_view.label.text.ends_with("DLG_X_LAST_1"), "they are heard out")
	assert_eq(_waiting(), ["VOICE_1_S"] as Array[String])
