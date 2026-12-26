extends TestCase
## The Dream's voice (DreamSpeech): timing, advancing, replacing, the end signal. No world needed.

var _speech: DreamSpeech
var _label: Label
var _ended: Array[StringName] = []


func before_each() -> void:
	_label = Label.new()
	_speech = DreamSpeech.new()
	_speech.setup(_label)
	_ended.clear()
	_speech.ended.connect(func(id: StringName) -> void: _ended.append(id))


func after_each() -> void:
	_speech.free()
	_label.free()


func _run(seconds: float) -> void:
	var left: float = seconds
	while left > 0.0001:
		_speech.tick(minf(left, 0.05))
		left -= 0.05


func _line_s(key: StringName) -> float:
	return DreamSpeech.FADE_IN_S + DreamSpeech.hold_s(tr(key)) + DreamSpeech.FADE_OUT_S


func test_keys_and_hold_time() -> void:
	var keys: Array[StringName] = DreamSpeech.line_keys(&"BED", 3)
	assert_eq(keys, [&"DREAM_BED_1", &"DREAM_BED_2", &"DREAM_BED_3"] as Array[StringName])
	assert_almost(DreamSpeech.hold_s("short"), 3.5, 0.001)
	assert_almost(DreamSpeech.hold_s("x".repeat(100)), 7.1, 0.001)


func test_lines_follow_each_other_and_the_speech_ends_once() -> void:
	var keys: Array[StringName] = DreamSpeech.line_keys(&"DOOR", 3)
	_speech.say(&"DOOR", keys)
	assert_eq(_label.text, tr(keys[0]))
	assert_almost(_label.modulate.a, 0.0, 0.001, "starts dark")
	_run(DreamSpeech.FADE_IN_S + 0.1)
	assert_almost(_label.modulate.a, 1.0, 0.001, "faded in")
	_run(DreamSpeech.hold_s(tr(keys[0])) - 0.3)
	assert_eq(_label.text, tr(keys[0]), "still held")
	assert_almost(_label.modulate.a, 1.0, 0.001)
	_run(0.2 + DreamSpeech.FADE_OUT_S + 0.2)
	assert_eq(_label.text, tr(keys[1]), "next line")
	_run(_line_s(keys[1]) + _line_s(keys[2]) + 0.3)
	assert_false(_speech.is_speaking())
	assert_eq(_speech.speaking_id(), &"")
	assert_almost(_label.modulate.a, 0.0, 0.001)
	assert_eq(_ended, [&"DOOR"] as Array[StringName])


func test_advance_skips_to_the_next_line_and_closes_the_last() -> void:
	var keys: Array[StringName] = DreamSpeech.line_keys(&"BED", 3)
	_speech.say(&"BED", keys)
	_run(1.0)
	_speech.advance()
	assert_eq(_label.text, tr(keys[1]))
	_speech.advance()
	assert_eq(_label.text, tr(keys[2]))
	_run(1.0)
	_speech.advance()
	_run(DreamSpeech.FADE_OUT_S + 0.1)
	assert_false(_speech.is_speaking(), "the last line faded away")
	assert_eq(_ended, [&"BED"] as Array[StringName])
	_speech.advance()
	assert_eq(_ended.size(), 1, "advancing silence does nothing")


func test_a_new_speech_replaces_the_running_one() -> void:
	_speech.say(&"BED", DreamSpeech.line_keys(&"BED", 3))
	_run(2.0)
	_speech.say(&"WAKE", [&"DREAM_WAKE"] as Array[StringName])
	assert_eq(_speech.speaking_id(), &"WAKE")
	assert_eq(_label.text, tr(&"DREAM_WAKE"))
	assert_ne(_label.text, "DREAM_WAKE", "translated")
	_run(_line_s(&"DREAM_WAKE") + 0.3)
	assert_eq(_ended, [&"WAKE"] as Array[StringName], "the replaced speech never ends")
