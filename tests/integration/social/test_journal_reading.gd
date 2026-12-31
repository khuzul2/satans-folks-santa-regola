extends AiTestBase
## The journal read in the world (JournalReader, StateRead), on the arena floor: every way in and out, and the hands given back.

var reader: JournalReader


func _set_up(off_hand: bool = true) -> void:
	await make_world()
	Clock.set_hour(12.0)
	if off_hand:
		player.set_lantern_lit(true)
	reader = JournalReader.new()
	root.add_child(reader)
	Journal.sync()
	await frames(5)


func after_each() -> void:
	Saves.service.end()
	super.after_each()
	await (Engine.get_main_loop() as SceneTree).physics_frame
	Game.new_game(1)


func _press(action: StringName, held: bool = false) -> void:
	var holds: Array[StringName] = []
	if held:
		holds.append(action)
	player.feed(PlayerCommand.make(Vector2.ZERO, holds, [action] as Array[StringName]))
	await frames(2)


## What the hands hold: [weapon, weapon in the rig, off hand kind, hands put aside, lantern lit, lantern in the hand].
func _hands() -> Array:
	return [player.combat.weapon.id if player.combat.weapon != null else &"", player.combat.rig.weapon != null, player.off_hand.kind,
			player.off_hand.put_by, player.carries_lit_light(), player.lantern.held]


func _open(action: StringName = InputActions.JOURNAL) -> void:
	await _press(action)
	assert_eq(player.state_id, PlayerFsm.Id.READ, "reading")
	assert_true(reader.is_out())
	assert_true(await wait_for(func() -> bool: return reader.book.is_open(), 120) >= 0, "the book lies open")
	assert_null(player.combat.rig.weapon, "no weapon in the hands")
	assert_false(player.lantern.held, "no lantern in the hand")
	assert_true(reader.book.lamp.visible, "it hangs at the shoulder and lights the page")


func _assert_back(before: Array, what: String) -> void:
	assert_true(await wait_for(func() -> bool: return not reader.is_out(), 90) >= 0, what + ": the book is away")
	await frames(3)
	assert_eq(_hands(), before, what + ": the hands hold what they held")
	assert_false(player.combat.book_in_hands, what)
	assert_eq(reader.get_child_count(), 0, what + ": no picture of a page is kept")


func test_the_key_opens_and_closes_and_the_hands_come_back() -> void:
	await _set_up()
	var before: Array = _hands()
	var drawn: bool = before[1]
	var weapon_id: StringName = before[0]
	assert_true(weapon_id != &"" and drawn, "the yard player holds a weapon")
	await _open()
	await _press(InputActions.JOURNAL)
	await _assert_back(before, "J again")
	assert_eq(player.state_id, PlayerFsm.Id.FREE)
	assert_false(reader.book.visible)


func test_attack_and_block_only_shut_the_book() -> void:
	await _set_up()
	var before: Array = _hands()
	await _open()
	var stamina: float = player.stamina.value
	await _press(InputActions.ATTACK)
	await _assert_back(before, "attack")
	await frames(20)
	assert_eq(player.state_id, PlayerFsm.Id.FREE)
	assert_eq(player.combat.phase, PlayerCombat.Phase.NONE, "no blow came of that press")
	assert_eq(player.stamina.value, stamina)
	await _open()
	await _press(InputActions.BLOCK, true)
	await _assert_back(before, "block")
	await frames(20)
	assert_eq(player.state_id, PlayerFsm.Id.FREE, "the held key does not guard")
	player.feed(PlayerCommand.new())
	await frames(2)
	await _press(InputActions.BLOCK, true)
	assert_eq(player.state_id, PlayerFsm.Id.BLOCK, "a fresh press does")


func test_the_player_walks_slowly_and_neither_dodges_nor_strikes() -> void:
	await _set_up()
	await _open()
	player.feed(PlayerCommand.make(Vector2(0.0, 1.0), [InputActions.SPRINT] as Array[StringName], [InputActions.DODGE] as Array[StringName]))
	await frames(40)
	var speed: float = Vector2(player.velocity.x, player.velocity.z).length()
	assert_almost(speed, Journal.tuning().read_walk_mps, 0.1)
	assert_eq(player.state_id, PlayerFsm.Id.READ)


func test_a_blow_a_stagger_a_talk_and_death_take_the_book_away() -> void:
	await _set_up()
	var before: Array = _hands()
	await _open()
	player.struck.emit(null, null)
	await frames(2)
	assert_eq(player.state_id, PlayerFsm.Id.FREE, "a hit")
	await _assert_back(before, "a hit")
	await _open()
	player.request_state(PlayerFsm.Id.STAGGER)
	assert_false(player.request_state(PlayerFsm.Id.ATTACK), "no blow while the book is still on its way out of the hands")
	await _assert_back(before, "a stagger")
	await frames(90)
	await _open()
	assert_true(player.request_state(PlayerFsm.Id.DIALOGUE), "a talk may start")
	await _assert_back(before, "a talk")
	await frames(10)
	await _open()
	player.wounds.dead = true
	assert_true(player.request_state(PlayerFsm.Id.DOWN))
	assert_false(reader.is_out(), "the hands of the dying are free at once")
	assert_false(player.off_hand.put_by)


func test_a_fall_drops_it_and_abort_gives_back_at_once() -> void:
	await _set_up()
	var before: Array = _hands()
	await _open()
	player.global_position.y += 8.0
	player.velocity = Vector3.ZERO
	await frames(40)
	assert_ne(player.state_id, PlayerFsm.Id.READ, "a fall")
	await _assert_back(before, "a fall")
	await frames(90)
	await _open()
	reader.abort()
	assert_false(reader.is_out())
	await frames(2)
	assert_eq(player.state_id, PlayerFsm.Id.FREE)
	assert_eq(_hands(), before, "abort")


func test_saved_while_reading_the_hands_are_what_they_held() -> void:
	await _set_up()
	SaveSession.capture_hands(player)
	var held: Dictionary = Game.state.player.equipped.duplicate()
	await _open()
	SaveSession.capture_hands(player)
	assert_eq(Game.state.player.equipped, held)
	assert_true(Game.state.player.lantern_lit)


func test_leaves_turn_and_the_map_key_goes_to_the_map() -> void:
	await _set_up()
	Game.set_flag(&"met_baker")
	Journal.see_place(Vector3(0.0, 0.0, 0.0))
	Journal.sync()
	await _open()
	assert_eq(reader.spread, 0)
	await _press(InputActions.JOURNAL_NEXT)
	assert_true(await wait_for(func() -> bool: return reader.spread == 1 and reader.book.is_open(), 90) >= 0, "a leaf on")
	await _press(InputActions.JOURNAL_PREV)
	assert_true(await wait_for(func() -> bool: return reader.spread == 0 and reader.book.is_open(), 90) >= 0, "and back")
	await _press(InputActions.MAP)
	assert_true(await wait_for(func() -> bool: return reader.shows_map() and reader.book.is_open(), 90) >= 0, "M turns to the map")
	assert_true(Game.state.run.flags.has(StringName(JournalReader.INKED_FLAG % &"poi_square")), "the new place was drawn")
	await _press(InputActions.MAP)
	assert_true(await wait_for(func() -> bool: return not reader.is_out(), 90) >= 0, "M on the map shuts the book")
	await frames(3)                          # the player's state leaves the book a tick after it is away
	await _open()
	assert_true(reader.shows_map(), "where it was left")
	await _press(InputActions.JOURNAL)
	assert_true(await wait_for(func() -> bool: return not reader.is_out(), 90) >= 0)
	await frames(3)
	Game.state.run.flags.erase(JournalReader.SPREAD_FLAG)
	await _open(InputActions.MAP)
	assert_true(reader.shows_map(), "M opens straight at the map")


func test_refused_when_it_should_be() -> void:
	await _set_up()
	var talks: TalkService = TalkService.new()
	root.add_child(talks)
	player.wounds.dead = true
	assert_false(reader.can_open(), "dead")
	player.wounds.dead = false
	player.dreaming = true
	assert_false(reader.can_open(), "in a dream")
	player.dreaming = false
	player.boxed = true
	assert_false(reader.can_open(), "in the box")
	player.boxed = false
	Game.state.run.flags[NextRun.RUN_OVER] = 1
	assert_false(reader.can_open(), "the run is over")
	await _press(InputActions.JOURNAL)
	assert_eq(player.state_id, PlayerFsm.Id.FREE)
	Game.state.run.flags.erase(NextRun.RUN_OVER)
	assert_true(reader.can_open())


func test_the_quill_shows_briefly_once_in_ten_seconds_and_never_in_a_fight() -> void:
	await _set_up()
	var notice: JournalNotice = JournalNotice.new()
	notice.reader = reader
	root.add_child(notice)
	notice.something_new(Journal.PEOPLE)
	assert_true(notice.is_showing())
	await frames(3)
	notice._process(JournalNotice.SHOWN_S)
	assert_false(notice.is_showing())
	notice.something_new(Journal.PEOPLE)
	assert_false(notice.is_showing(), "not again so soon")
	notice._process(JournalNotice.REST_S)
	player.wounds.note_combat()
	notice.something_new(Journal.PEOPLE)
	assert_false(notice.is_showing(), "never in a fight")
