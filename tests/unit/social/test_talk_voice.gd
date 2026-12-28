extends TestCase
## TalkVoice: what is said aloud, in which order, and what cuts it short. The recordings are found by their words.

const NPC: StringName = &"npc_priest"
const MICE: StringName = &"T_TV_MICE"          # words that are recorded
const ODD: StringName = &"T_TV_ODD"            # words that nobody has recorded
const WOMAN: StringName = &"T_TV_WHO"          # an answer of the player
const EAR: StringName = &"T_TV_EAR"            # Satan's
const WORDS: Dictionary[StringName, String] = {
	MICE: "Mice.", ODD: "Nobody has ever recorded this.", WOMAN: "Who told you that?",
	EAR: "She reads. She taught herself from gravestones.",
}

var _voice: TalkVoice
var _talk: Talk
var _words: Translation
var _was: int = 0


func before_each() -> void:
	_was = Settings.player_voice
	Settings.player_voice = 0
	_words = Translation.new()
	_words.locale = TranslationServer.get_locale()
	for key: StringName in WORDS:
		_words.add_message(key, WORDS[key])
	TranslationServer.add_translation(_words)
	_voice = TalkVoice.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(_voice)
	_talk = Talk.new(DialogueDef.new())
	_voice._on_opened(_talk)


func after_each() -> void:
	_voice.free()
	TranslationServer.remove_translation(_words)
	Settings.player_voice = _was


func _line(key: StringName, whisper: StringName = &"") -> TalkLine:
	var line: TalkLine = TalkLine.new()
	line.npc_id = NPC
	line.text_key = key
	line.whisper_key = whisper
	return line


func _voices() -> Array[StringName]:
	var out: Array[StringName] = []
	for said: TalkVoice.Said in _voice._queue:
		out.append(said.voice)
	return out


func test_a_recording_is_named_after_its_words() -> void:
	assert_eq(TalkVoice.path_of(NPC, "Mice."), "res://assets/audio/talk/npc_priest/%s.ogg" % "Mice.".md5_text().left(12))
	assert_true(ResourceLoader.exists(TalkVoice.path_of(NPC, "Mice.")), "the tool and the game name it alike")


func test_everybody_who_can_speak_has_a_voice_that_is_there() -> void:
	var looks: VillageLooks = VillageLooks.load_default()
	var heard: Dictionary[StringName, int] = {}
	for id: String in looks.people:
		var voice: StringName = TalkVoice.voice_of(StringName(id))
		assert_true(DirAccess.dir_exists_absolute("%s/%s" % [TalkVoice.DIR, voice]) and voice != &"", "%s speaks as '%s'" % [id, voice])
		assert_eq(TalkVoice.voice_of(StringName(id)), voice)
		heard[voice] = heard.get(voice, 0) + 1
	assert_eq(heard.keys().filter(func(v: StringName) -> bool: return not String(v).begins_with("npc_")).size(), 12, "every voice is used")
	var young: Dictionary[StringName, int] = {}
	for id: String in looks.child_sex:
		var voice: StringName = TalkVoice.voice_of(StringName(id))
		if Content.actor(StringName(id)).infant:
			assert_eq(voice, &"", "%s can't speak yet" % id)
			continue
		assert_true(DirAccess.dir_exists_absolute("%s/%s" % [TalkVoice.DIR, voice]) and voice != &"", "%s speaks as '%s'" % [id, voice])
		assert_true(String(voice).ends_with("_%s_1" % looks.child_sex[id]), "%s: a boy's or a girl's" % id)
		young[voice] = young.get(voice, 0) + 1
	assert_eq(young.size(), 6, "a boy's and a girl's voice for each of the three ages")


func test_a_villager_with_a_number_behind_the_name_keeps_the_voice() -> void:
	assert_eq(TalkVoice.voice_of(&"amb_01#2"), TalkVoice.voice_of(&"amb_01"))
	assert_true(String(TalkVoice.voice_of(&"amb_01")).begins_with("folk_m_"))


func test_the_subtitle_stands_as_long_as_the_voice() -> void:
	assert_true(TalkVoice.seconds_of(NPC, MICE) > 0.1)
	assert_eq(TalkVoice.seconds_of(NPC, ODD), 0.0)


func test_the_answer_then_the_line_then_satan() -> void:
	_talk.answered.emit(WOMAN)
	_talk.line_shown.emit(_line(MICE, EAR))
	assert_eq(_voices(), [&"player_man", NPC, &"satan"] as Array[StringName])


func test_the_player_is_a_man_or_a_woman() -> void:
	Settings.player_voice = 1
	_talk.answered.emit(WOMAN)
	_talk.line_shown.emit(_line(MICE))
	assert_eq(_voices(), [&"player_woman", NPC] as Array[StringName])


func test_a_new_line_cuts_the_old_one_short() -> void:
	_talk.line_shown.emit(_line(MICE, EAR))
	_voice._process(0.1)
	assert_not_null(_voice.speaking)
	_talk.line_shown.emit(_line(ODD))
	assert_null(_voice.speaking)
	assert_eq(_voices(), [] as Array[StringName], "words without a recording are silent")


func test_a_line_shown_again_is_not_said_again() -> void:
	_talk.line_shown.emit(_line(MICE))
	_voice.hush()
	_talk.line_shown.emit(_line(MICE))
	assert_eq(_voices(), [] as Array[StringName])
	_talk.answered.emit(WOMAN)
	_talk.line_shown.emit(_line(MICE))
	assert_eq(_voices(), [&"player_man", NPC] as Array[StringName], "but after an answer it is")


func test_the_last_words_of_the_player_are_finished_unless_the_talk_was_broken_off() -> void:
	_talk.line_shown.emit(_line(MICE))
	_talk.answered.emit(WOMAN)
	_talk.closed.emit(&"end")
	assert_eq(_voices(), [&"player_man"] as Array[StringName])
	var second: Talk = Talk.new(DialogueDef.new())
	_voice._on_opened(second)
	second.line_shown.emit(_line(MICE))
	second.answered.emit(WOMAN)
	second.closed.emit(&"harm")
	assert_eq(_voices(), [] as Array[StringName])
	assert_null(_voice.speaking)
