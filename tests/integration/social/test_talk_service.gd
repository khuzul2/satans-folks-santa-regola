extends AiTestBase
## TalkService with a real body and a real player in the arena (studio/talk/plan.md): what a talk takes and gives back.

const SPEAKER: StringName = &"npc_baker"
const AT: Vector3 = Vector3(0.0, 0.05, -1.8)

var talks: TalkService
var speaker: CombatActor
var reasons: Array[StringName] = []


func _set_up() -> void:
	reasons.clear()
	assert_eq(TalkFixture.load_all(), [] as Array[String])
	await make_world()
	_add_service()
	speaker = await _villager()


func after_each() -> void:
	super.after_each()
	await (Engine.get_main_loop() as SceneTree).physics_frame
	Clock.set_dialogue(false)
	TalkFixture.unload()
	Game.new_game(1)


func _add_service() -> void:
	talks = TalkService.new()
	talks.ended.connect(func(_n: StringName, r: StringName) -> void: reasons.append(r))
	root.add_child(talks)


func _villager() -> CombatActor:
	var def: ActorDef = Content.actor(SPEAKER).duplicate() as ActorDef
	var a: CombatActor = def.scene.instantiate() as CombatActor
	a.fixed_id = SPEAKER
	a.civil = true
	a.actor_def = def
	a.archetype = (Content.get_def(&"arch_villager") as ArchetypeDef).duplicate() as ArchetypeDef
	a.variant = 0
	var brain: VillagerBrain = VillagerBrain.new()
	a.brain_maker = func() -> Brain: return brain
	arena.add_child(a)
	a.global_position = AT
	await frames(5)
	return a


func _open() -> Talk:
	var t: Talk = talks.open(&"dlg_test", speaker)
	assert_not_null(t, "opened")
	await frames(2)
	return t


func _press(actions: Array[StringName], slot: int = 0) -> void:
	var cmd: PlayerCommand = PlayerCommand.make(Vector2.ZERO, [], actions)
	cmd.slot = slot
	player.feed(cmd)
	await frames(2)
	player.feed(PlayerCommand.new())
	await frames(1)


## In-game hours that 60 real seconds make now.
func _rate() -> float:
	var h: float = Clock.absolute_hours()
	Clock.advance(60.0)
	return Clock.absolute_hours() - h


func _assert_given_back(t: String, free: float) -> void:
	assert_null(talks.talk, t + ": no talk")
	assert_almost(_rate(), free, 0.001, t + ": the clock at full speed")
	assert_false((speaker.brain as VillagerBrain).talking, t + ": the speaker let go")
	assert_eq(Game.state.dialogue.npc_id, &"", t + ": nothing saved")


func _assert_moves_and_fights(t: String) -> void:
	assert_eq(player.state_id, PlayerFsm.Id.FREE, t + ": free")
	var from: Vector3 = player.global_position
	player.feed(PlayerCommand.make(Vector2(0.0, -1.0)))
	await frames(30)
	assert_true(player.global_position.distance_to(from) > 0.5, t + ": walks")
	player.feed(PlayerCommand.new())
	await frames(20)
	if player.combat.weapon == null:
		player.combat.equip_slot(0)
	await frames(30)
	player.feed(PlayerCommand.make(Vector2.ZERO, [], [InputActions.ATTACK]))
	await frames(2)
	assert_eq(player.state_id, PlayerFsm.Id.ATTACK, t + ": strikes")
	player.feed(PlayerCommand.new())
	await frames(120)


func _again() -> void:
	player.global_position = Vector3(0.0, 0.05, 0.0)
	player.velocity = Vector3.ZERO
	Game.state.run.flags.erase(&"test_met")
	player.wounds.since_combat_s = 999.0
	await frames(5)


func test_opening_takes_the_clock_the_hand_and_the_speaker_and_the_end_gives_them_back() -> void:
	await _set_up()
	var free: float = _rate()
	player.combat.equip_slot(0)
	await frames(30)
	assert_true(talks.can_open(SPEAKER))
	var started: Array[StringName] = []
	var on_start: Callable = func(n: StringName) -> void: started.append(n)
	Bus.dialogue_started.connect(on_start)
	var t: Talk = await _open()
	Bus.dialogue_started.disconnect(on_start)
	assert_eq(started, [SPEAKER] as Array[StringName])
	assert_eq(player.state_id, PlayerFsm.Id.DIALOGUE)
	assert_null(player.combat.weapon, "put away")
	assert_almost(_rate(), free * 0.25, 0.001, "the clock at a quarter")
	assert_true((speaker.brain as VillagerBrain).routine_paused)
	assert_false(talks.can_open(SPEAKER), "one talk at a time")
	assert_null(talks.open(&"dlg_test", speaker))
	await frames(40)
	var to: Vector3 = speaker.global_position - player.global_position
	assert_true((-player.camera.global_basis.z).dot(to.normalized()) > 0.8, "looks at the face")
	assert_true(speaker.forward().dot(-to.normalized()) > 0.95, "the speaker faces the player")
	t.close(&"end")
	_assert_given_back("end", free)
	assert_false((speaker.brain as VillagerBrain).routine_paused)
	await _assert_moves_and_fights("end")


func test_no_key_leaks_through_and_the_answers_are_taken_by_command() -> void:
	await _set_up()
	var lit: bool = Game.state.player.lantern_lit
	var t: Talk = talks.open(&"dlg_test", speaker)
	player.feed(PlayerCommand.make(Vector2.ZERO, [], [InputActions.INTERACT]))     # the very press that opened it
	await frames(3)
	assert_eq(t.line.text_key, &"DLG_TEST_FIRST", "does not answer")
	var cmd: PlayerCommand = PlayerCommand.make(Vector2.ZERO, [], [InputActions.BANDAGE, InputActions.DROP_LIGHT,
			InputActions.TOGGLE_LIGHT, OffHand.ACTION_CYCLE, InputActions.DODGE, InputActions.JUMP_MANTLE, InputActions.SHOVE])
	cmd.slot = 2
	cmd.from_pad = true
	player.feed(cmd)
	await frames(3)
	assert_eq(t.line.text_key, &"DLG_TEST_FIRST", "a d-pad side is no number")
	assert_eq(player.state_id, PlayerFsm.Id.DIALOGUE)
	assert_null(player.combat.weapon)
	assert_eq(Game.state.player.lantern_lit, lit)
	assert_false(player.bandage_wanted)
	var nav: PlayerCommand = PlayerCommand.new()
	nav.nav = 1
	player.feed(nav)
	await frames(2)
	assert_eq(t.selected, 1, "pad down")
	var wheel: PlayerCommand = PlayerCommand.new()
	wheel.cycle = -1
	player.feed(wheel)
	await frames(2)
	assert_eq(t.selected, 0, "wheel up")
	assert_null(player.combat.weapon, "the wheel draws nothing")
	await _press([], 2)
	assert_eq(t.line.text_key, &"DLG_TEST_SECOND", "number 2")
	await _press([InputActions.ATTACK])
	assert_eq(t.line.text_key, &"DLG_TEST_THIRD", "attack goes on")
	await _press([InputActions.INTERACT])
	assert_null(talks.talk)
	assert_eq(reasons, [&"end"] as Array[StringName])
	await frames(10)
	assert_eq(player.state_id, PlayerFsm.Id.FREE)
	assert_eq(Game.state.player.lantern_lit, lit)


func test_the_cede_needs_a_fresh_hold() -> void:
	await _set_up()
	var held: Array[StringName] = [InputActions.CEDE]
	player.feed(PlayerCommand.make(Vector2.ZERO, held))
	await frames(2)
	var t: Talk = talks.open(&"dlg_test", speaker)
	await frames(60)
	assert_eq(Soul.sin_value(Enums.Sin.PRIDE), 0, "a key held from before does nothing")
	assert_eq(talks.cede_fraction(), 0.0)
	player.feed(PlayerCommand.new())
	await frames(2)
	player.feed(PlayerCommand.make(Vector2.ZERO, held))
	await frames(12)
	assert_true(talks.cede_fraction() > 0.2 and talks.cede_fraction() < 0.8, "the bar fills: %s" % talks.cede_fraction())
	assert_eq(Soul.sin_value(Enums.Sin.PRIDE), 0)
	await frames(20)
	assert_eq(Soul.sin_value(Enums.Sin.PRIDE), 1)
	assert_eq(t.line.text_key, &"DLG_TEST_FORCED")


func test_walking_is_slow_and_too_far_ends_it() -> void:
	await _set_up()
	var free: float = _rate()
	await _open()
	await frames(40)
	player.set_look(0.0, 0.0)
	player.feed(PlayerCommand.make(Vector2(0.0, -1.0), [InputActions.SPRINT]))
	await frames(30)
	assert_true(player.velocity.length() <= talks.tuning.walk_mps + 0.05, "slow: %s" % player.velocity.length())
	assert_not_null(talks.talk)
	await frames(90)
	assert_eq(reasons, [&"left"] as Array[StringName])
	player.feed(PlayerCommand.new())
	await frames(5)
	_assert_given_back("left", free)
	await _again()
	await _assert_moves_and_fights("left")


func test_a_wound_the_speaker_hurt_or_dead_and_going_down_end_it() -> void:
	await _set_up()
	var free: float = _rate()
	await _open()
	player.wounds.hurt(1)
	await frames(3)
	assert_eq(reasons, [&"harm"] as Array[StringName], "wounded")
	_assert_given_back("wounded", free)
	await _assert_moves_and_fights("wounded")

	await _again()
	reasons.clear()
	await _open()
	player.wounds.note_combat()
	await frames(3)
	assert_eq(reasons, [&"harm"] as Array[StringName], "set upon")

	await _again()
	reasons.clear()
	await _open()
	assert_true(player.request_state(PlayerFsm.Id.DOWN))
	assert_eq(reasons, [&"harm"] as Array[StringName], "down")
	_assert_given_back("down", free)
	player.request_state(PlayerFsm.Id.FREE)

	await _again()
	reasons.clear()
	await _open()
	speaker.health -= 1.0
	await frames(3)
	assert_eq(reasons, [&"harm"] as Array[StringName], "the speaker hurt")
	_assert_given_back("hurt", free)

	await _again()
	reasons.clear()
	await _open()
	speaker.die(hit_info(500.0, 0.0, Enums.BodyPart.TORSO))
	await frames(3)
	assert_eq(reasons, [&"harm"] as Array[StringName], "the speaker dead")
	_assert_given_back("dead", free)
	assert_false(talks.can_open(SPEAKER))
	await _assert_moves_and_fights("dead")


func test_the_run_ending_and_the_speaker_gone_end_it() -> void:
	await _set_up()
	var free: float = _rate()
	await _open()
	Bus.run_ended.emit(Enums.RunEnd.DEATH)
	assert_eq(reasons, [&"forced"] as Array[StringName])
	_assert_given_back("run over", free)
	await _again()
	reasons.clear()
	await _open()
	speaker.get_parent().remove_child(speaker)
	await frames(2)
	assert_eq(reasons, [&"forced"] as Array[StringName], "gone")
	assert_eq(player.state_id, PlayerFsm.Id.FREE)
	speaker.free()


func test_ten_talks_leave_nothing_connected() -> void:
	await _set_up()
	var count: Callable = func() -> Array[int]:
		return [Bus.player_wounded.get_connections().size(), Bus.run_ended.get_connections().size(),
				Bus.dialogue_ended.get_connections().size(), speaker.damaged.get_connections().size(),
				speaker.died.get_connections().size()]
	var before: Array[int] = count.call()
	var last: Talk = null
	for i: int in range(10):
		var t: Talk = talks.open(&"dlg_test", speaker)
		assert_not_null(t, "talk %d" % i)
		await frames(2)
		t.close(&"end")
		last = t
		await frames(2)
	assert_eq(count.call(), before)
	assert_eq(last.line_shown.get_connections().size(), 0)
	assert_eq(last.closed.get_connections().size(), 0)


func test_a_load_in_the_middle_takes_up_the_same_line() -> void:
	await _set_up()
	await _open()
	await _press([], 2)
	var text: String = JSON.stringify(Game.state.to_dict())
	var pennies: int = Game.state.player.pennies
	root.queue_free()                        # the game is left: the talk is dropped, not ended
	root = null
	await frames(3)
	assert_eq(Game.state.dialogue.node_id, &"second")
	await make_world()
	var saved: Dictionary = JSON.parse_string(text)
	Game.state = GameState.from_dict(saved)
	_add_service()
	assert_null(talks.talk)
	await frames(20)
	assert_null(talks.talk, "nobody to talk to yet")
	speaker = await _villager()
	await frames(5)
	assert_not_null(talks.talk)
	if talks.talk != null:
		assert_eq(talks.talk.line.text_key, &"DLG_TEST_SECOND")
	assert_eq(Game.state.player.pennies, pennies, "nothing done twice")


func test_a_saved_talk_with_no_speaker_is_let_go() -> void:
	await _set_up()
	speaker.queue_free()
	Game.state.dialogue.npc_id = SPEAKER
	Game.state.dialogue.node_id = &"second"
	await frames(int(talks.tuning.resume_wait_s * 60.0) + 20)
	assert_eq(Game.state.dialogue.npc_id, &"")
	assert_null(talks.talk)


func test_the_pad_moves_with_up_and_down_and_its_sides_are_no_numbers() -> void:
	await _set_up()
	for case: Array in [[JOY_BUTTON_DPAD_UP, -1], [JOY_BUTTON_DPAD_DOWN, 1], [JOY_BUTTON_DPAD_LEFT, 0]]:
		var button: InputEventJoypadButton = InputEventJoypadButton.new()
		button.button_index = case[0]
		button.pressed = true
		player.input._unhandled_input(button)
		var cmd: PlayerCommand = player.input.poll(DT)
		assert_eq(cmd.nav, case[1])
		assert_true(cmd.from_pad)
	assert_false(player.input.poll(DT).from_pad, "once")


const PRIEST: StringName = &"npc_priest"

var heard: Array[StringName] = []
var _listen: Callable


func _listen_to_lines() -> void:
	heard.clear()
	_listen = func(_n: StringName, key: StringName) -> void: heard.append(key)
	Bus.line_said.connect(_listen)


## Somebody with the made-up talk of silences, in place of the arena's villager.
func _priest() -> CombatActor:
	speaker.queue_free()
	await frames(2)
	var def: ActorDef = Content.actor(PRIEST).duplicate() as ActorDef
	var a: CombatActor = (Content.actor(SPEAKER).scene.instantiate()) as CombatActor
	a.fixed_id = PRIEST
	a.civil = true
	a.actor_def = def
	a.archetype = (Content.get_def(&"arch_villager") as ArchetypeDef).duplicate() as ArchetypeDef
	a.variant = 0
	var brain: VillagerBrain = VillagerBrain.new()
	a.brain_maker = func() -> Brain: return brain
	arena.add_child(a)
	a.global_position = AT
	await frames(5)
	return a


func _add_last_words() -> void:
	var words: LastWords = LastWords.new()
	root.add_child(words)


func test_a_silence_takes_no_input_and_the_shut_words_come_four_seconds_apart() -> void:
	await _set_up()
	Clock.set_hour(9.0)
	speaker = await _priest()
	var t: Talk = talks.open(&"dlg_test_silence", speaker)
	await frames(2)
	await _press([], 3)
	assert_true(t.line.paused, "number 3 is \"Say nothing...\"")
	player.feed(PlayerCommand.make(Vector2.ZERO, [InputActions.CEDE]))
	await frames(2)
	await _press([InputActions.INTERACT])
	await _press([], 4)
	player.feed(PlayerCommand.make(Vector2.ZERO, [InputActions.CEDE]))
	await frames(40)
	assert_eq(Soul.sin_value(Enums.Sin.PRIDE), 0)
	assert_eq(talks.cede_fraction(), 0.0)
	assert_true(talks.talk == t, "\"Leave...\" did not count either")
	player.feed(PlayerCommand.new())
	await frames(60)
	assert_eq(t.line.text_key, &"DLG_TEST_SILENCE__ENOUGH")
	await _press([InputActions.INTERACT])
	assert_eq(reasons, [&"enough"] as Array[StringName])
	await frames(10)
	_listen_to_lines()
	assert_false(talks.can_open(PRIEST))
	assert_true(talks.can_address(PRIEST), "the prompt stays")
	assert_null(talks.open(&"dlg_test_silence", speaker))
	var spot: TalkSpot = TalkSpot.fit(speaker)
	assert_true(spot.is_available(player))
	spot.interacted.emit(player)
	spot.interacted.emit(player)
	await frames(int(3.8 * 60.0))
	spot.interacted.emit(player)
	assert_eq(heard, [&"DLG_TEST_SILENCE__SHUT"] as Array[StringName], "once in four seconds")
	await frames(20)
	spot.interacted.emit(player)
	assert_eq(heard.size(), 2)
	Bus.line_said.disconnect(_listen)
	assert_null(talks.talk)
	Clock.set_hour(12.0)
	assert_true(talks.can_open(PRIEST), "after the bell")


func _dies(by: StringName, far: float = 0.0, part: Enums.BodyPart = Enums.BodyPart.TORSO, tags: int = Enums.TAG_SLASH) -> void:
	Game.new_game(1)
	heard.clear()
	speaker = await _priest()
	speaker.global_position = AT + Vector3(0.0, 0.0, -far)
	await frames(3)
	var info: HitInfo = hit_info(500.0, 0.0, part)
	info.attacker_id = by
	info.tags = tags
	var result: HitResult = HitResult.new()
	result.part = part
	result.killed = true
	speaker.last_info = info
	speaker.last_result = result
	speaker.die(info)


func test_last_words_by_condition_and_hand_near_and_whole_and_once() -> void:
	await _set_up()
	_add_last_words()
	_listen_to_lines()
	await _dies(&"player")
	await frames(30)
	assert_true(heard.is_empty(), "not before a moment has passed")
	await frames(10)
	assert_eq(heard, [&"DLG_TEST_SILENCE_LAST_1"] as Array[StringName], "by the player's hand")
	Bus.actor_died.emit(PRIEST, &"player", 0)
	await frames(60)
	assert_eq(heard.size(), 1, "once")
	await _dies(&"en_wolf#1")
	await frames(60)
	assert_eq(heard, [&"DLG_TEST_SILENCE_LAST_3"] as Array[StringName], "another's hand: the plain ones")
	await _dies(&"en_wolf#1", 5.0)
	Game.set_flag(&"test_cold")
	await frames(60)
	assert_eq(heard, [&"DLG_TEST_SILENCE_LAST_2"] as Array[StringName], "the first that holds, within 8 m")
	await _dies(&"player", 9.0)
	await frames(60)
	assert_true(heard.is_empty(), "too far")
	await _dies(&"player", 0.0, Enums.BodyPart.HEAD, Enums.TAG_BLUNT)
	await frames(60)
	assert_true(heard.is_empty(), "a smashed head says nothing")
	await _dies(&"player", 0.0, Enums.BodyPart.HEAD, Enums.TAG_SLASH)
	await frames(60)
	assert_eq(heard.size(), 1, "a gash leaves the head on")
	await _dies(&"player")
	var cutter: Dismemberment = speaker.get_node("Dismemberment") as Dismemberment
	cutter.severed_mask |= DismemberRules.bit(DismemberRules.HEAD)
	await frames(60)
	assert_true(heard.is_empty(), "no head")
	await _dies(&"player")
	assert_true(player.request_state(PlayerFsm.Id.DOWN))
	await frames(60)
	assert_true(heard.is_empty(), "the player is not conscious")
	Bus.line_said.disconnect(_listen)
