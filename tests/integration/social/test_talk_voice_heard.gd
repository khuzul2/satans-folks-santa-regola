extends AiTestBase
## The baker's own talk with TalkVoice beside the service, as in the game: his first line is heard from his head, the player's
## answer comes before his next one, and nothing goes on after harm.

const SPEAKER: StringName = &"npc_baker"

var talks: TalkService
var voice: TalkVoice
var speaker: CombatActor


func _set_up() -> void:
	await make_world()
	talks = TalkService.new()
	root.add_child(talks)
	voice = TalkVoice.new()
	root.add_child(voice)
	voice.watch(talks)
	var def: ActorDef = Content.actor(SPEAKER).duplicate() as ActorDef
	speaker = def.scene.instantiate() as CombatActor
	speaker.fixed_id = SPEAKER
	speaker.civil = true
	speaker.actor_def = def
	speaker.archetype = (Content.get_def(&"arch_villager") as ArchetypeDef).duplicate() as ArchetypeDef
	speaker.variant = 0
	var brain: VillagerBrain = VillagerBrain.new()
	speaker.brain_maker = func() -> Brain: return brain
	arena.add_child(speaker)
	speaker.global_position = Vector3(0.0, 0.05, -1.8)
	await frames(5)


func after_each() -> void:
	super.after_each()
	await (Engine.get_main_loop() as SceneTree).physics_frame
	Clock.set_dialogue(false)
	Game.new_game(1)


func test_who_is_killed_in_the_middle_does_not_finish() -> void:
	await _set_up()
	Bus.line_said.emit(SPEAKER, &"DLG_BAKER_NEWS_SMITH")
	await frames(20)
	assert_not_null(voice.speaking, "said outside a talk")
	assert_true(voice._placed.global_position.distance_to(talks.face_of(speaker)) < 0.1, "from his head")
	assert_eq(voice.speaker(), speaker, "his mouth moves")
	speaker.die(hit_info(500.0, 0.0, Enums.BodyPart.TORSO))
	await frames(3)
	assert_null(voice.speaking, "cut short")
	assert_null(voice.speaker())


func test_the_baker_is_heard() -> void:
	await _set_up()
	var talk: Talk = talks.open(TalkService.dialogue_for(SPEAKER), speaker)
	assert_not_null(talk, "opened")
	await frames(20)
	assert_not_null(voice.speaking, "his first line is being said")
	assert_eq(voice.speaking.voice, SPEAKER)
	assert_true(voice._placed.playing)
	assert_true(voice._placed.global_position.distance_to(talks.speaker_face()) < 0.1, "from where his head is")
	assert_eq(voice.speaker(), speaker, "in a talk too")
	assert_true(voice.heard_s() > 0.0, "%.2f s in" % voice.heard_s())
	assert_true(voice._placed.global_position.y > 1.0, "at %.2f m" % voice._placed.global_position.y)
	talk.choose(0)
	await frames(20)
	assert_eq(voice.speaking.voice, TalkVoice.player_voice(), "the answer first")
	assert_null(voice.speaker(), "nobody's mouth moves for the player")
	assert_true(voice._flat.playing)
	assert_eq(voice._queue[0].voice, SPEAKER, "then his next line")
	talks.close(&"harm")
	await frames(2)
	assert_null(voice.speaking)
	assert_false(voice._flat.playing or voice._placed.playing)
