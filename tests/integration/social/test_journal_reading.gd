extends AiTestBase
## The journal read in the world (JournalReader, StateRead), on the arena floor: every way in and out, and the hands given back.

var reader: JournalReader
var _withdrawn: int = 0


func _set_up(off_hand: bool = true) -> void:
	await make_world()
	Clock.set_hour(12.0)
	if off_hand:
		player.set_lantern_lit(true)
	root.add_child(Journal.new())
	reader = JournalReader.new()
	root.add_child(reader)
	Journal.sync()
	await frames(5)


func after_each() -> void:
	if Bus.cede_withdrawn.is_connected(_on_withdrawn):
		Bus.cede_withdrawn.disconnect(_on_withdrawn)
	Soul.withdraw_cede()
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
	var lit: bool = player.carries_lit_light()
	await _press(action)
	assert_eq(player.state_id, PlayerFsm.Id.READ, "reading")
	assert_true(reader.is_out())
	assert_true(await wait_for(func() -> bool: return reader.book.is_open(), 120) >= 0, "the book lies open")
	assert_null(player.combat.rig.weapon, "no weapon in the hands")
	assert_false(player.lantern.held, "no lantern in the hand")
	assert_eq(reader.book.lamp.visible, player.carries_lit_light() or lit, "it hangs at the shoulder and lights the page")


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


## Takes the book out and shuts it again.
func _read_once() -> void:
	await _open()
	await _press(InputActions.JOURNAL)
	assert_true(await wait_for(func() -> bool: return not reader.is_out(), 90) >= 0, "the book is away")
	await frames(5)


func _ammo(w: WeaponDef) -> int:
	return Game.state.player.items.get(w.ammo_item, 0) if w.ammo_item != &"" else 0


func _on_shot(_spec: StringName, _speed: float, _damage: float) -> void:
	_shots.append(player.ranged.last_projectile.global_position.distance_to(player.camera.global_position))


## Whether the weapon in the rig is whole: the model, and what a ranged weapon carries on it.
func _assert_whole(w: WeaponDef, what: String) -> void:
	var rig: FpRig = player.combat.rig
	assert_eq(rig.weapon, w, what + ": the weapon")
	assert_true(rig.model != null and rig.model.is_inside_tree(), what + ": the model")
	var r: PlayerRanged = player.ranged
	var carried: Array = []
	if r.kind == PlayerRanged.Kind.BOW:
		carried = [r.string_a, r.string_b, r.arrow_vis]
	elif r.kind == PlayerRanged.Kind.CROSSBOW:
		carried = [r.bolt_vis]
	for part: Variant in carried:
		assert_true(is_instance_valid(part), what + ": the string or bolt is there")
		if is_instance_valid(part):
			var node: Node = part
			assert_eq(node.get_parent(), rig.model, what + ": on the weapon in hand")
	if r.kind == PlayerRanged.Kind.CROSSBOW and is_instance_valid(r.bolt_vis):
		assert_eq(r.bolt_vis.visible, r.loaded, what + ": the bolt shows when one is laid")


## One press or draw that looses a shot with what is in hand.
func _shoot() -> void:
	var holds: Array[StringName] = [InputActions.ATTACK]
	player.feed(PlayerCommand.make(Vector2.ZERO, holds, holds))
	if player.ranged.kind == PlayerRanged.Kind.BOW:
		await frames(100)
	else:
		await frames(2)
	player.feed(PlayerCommand.new())
	await frames(40)


var _shots: Array[float] = []


func test_every_weapon_is_whole_after_reading_and_shoots_from_the_player() -> void:
	for off: OffHand.Kind in [OffHand.Kind.LANTERN, OffHand.Kind.SHIELD]:
		for id: StringName in Arsenal.ORDER:
			await _set_up(off == OffHand.Kind.LANTERN)
			if off == OffHand.Kind.SHIELD:
				player.off_hand.grant(off)
				player.off_hand.select(off)
			var w: WeaponDef = Content.weapon(id)
			if w.ammo_item != &"":
				Game.add_item(w.ammo_item, 10)
			player.combat.set_loadout([w] as Array[WeaponDef])
			await frames(20)
			var what: String = "%s, off hand %d" % [id, off]
			var crossbow: bool = player.ranged.kind == PlayerRanged.Kind.CROSSBOW
			if crossbow:
				player.ranged.loaded = true
				await frames(2)
			var before: Array = _hands()
			var ammo: int = _ammo(w)
			var fov: float = player.camera.fov
			await _open()
			var cues: int = player.ranged.cue_log.size()
			assert_null(player.ranged.arrow_vis, what + ": no arrow while the book is held")
			assert_null(player.ranged.bolt_vis, what + ": no bolt while the book is held")
			assert_almost(player.camera.fov, fov, 0.01, what)
			await frames(5)
			assert_eq(player.ranged.cue_log.size(), cues, what)
			await _press(InputActions.JOURNAL)
			await _assert_back(before, what)
			await frames(20)
			_assert_whole(w, what)
			assert_eq(_ammo(w), ammo, what + ": no arrow lost")
			assert_eq(player.ranged.loaded, crossbow, what + ": as loaded as before")
			if player.ranged.kind == PlayerRanged.Kind.NONE:
				continue
			_shots.clear()
			player.ranged.shot.connect(_on_shot)
			await _shoot()
			assert_eq(_shots.size(), 1, what + ": a shot")
			if not _shots.is_empty():
				assert_true(_shots[0] < 2.0, "%s: it leaves at the player (%.1f m)" % [what, _shots[0]])
			# and an empty crossbow comes back empty
			if crossbow:
				await frames(60)
				assert_false(player.ranged.loaded)
				await _read_once()
				assert_false(player.ranged.loaded, what + ": no free reload")
				_assert_whole(w, what + ", spent")


func test_new_writing_leaves_the_reader_where_they_are() -> void:
	await _set_up()
	for id: StringName in [&"met_priest", &"met_baker", &"met_hunter"]:
		Game.set_flag(id)
	Journal.sync()
	await _open()
	await _press(InputActions.MAP)
	assert_true(await wait_for(func() -> bool: return reader.shows_map() and reader.book.is_open(), 120) >= 0)
	var was: int = reader.spread
	for flag: StringName in [&"heard_of_silver", &"heard_of_the_chains", &"heard_of_the_altar", &"heard_to_speak", &"heard_bed_for_nobody",
			&"heard_three_hammered", &"heard_cloth_folded", &"heard_she_reads", &"heard_robe_warm", &"heard_page_swept", &"heard_of_the_jug",
			&"heard_of_the_boot", &"heard_wax_foot", &"heard_carter_reads"]:
		Game.set_flag(flag)
	Soul.find_truth(&"tru_names")
	Journal.current().look()
	await frames(10)
	assert_true(reader.shows_map(), "still at the map")
	assert_ne(reader.spread, was, "though pages came before it")


func test_the_block_and_the_weapon_keys_wait_for_the_hands() -> void:
	await _set_up()
	var list: Array[WeaponDef] = [Content.weapon(&"wpn_sword"), Content.weapon(&"wpn_club")]
	player.combat.set_loadout(list)
	await frames(10)
	await _open()
	player.struck.emit(null, null)
	await frames(1)
	assert_true(player.combat.book_in_hands, "the book is still on its way out")
	var hold: Array[StringName] = [InputActions.BLOCK]
	var cmd: PlayerCommand = PlayerCommand.make(Vector2.ZERO, hold, hold)
	cmd.slot = 2
	player.feed(cmd)
	await frames(2)
	assert_true(player.combat.book_in_hands)
	assert_ne(player.state_id, PlayerFsm.Id.BLOCK, "no guard with no weapon to be seen")
	assert_eq(player.combat.weapon.id, &"wpn_sword", "no switch yet")
	assert_false(player.request_state(PlayerFsm.Id.ATTACK))
	assert_false(player.request_state(PlayerFsm.Id.SHOVE))
	assert_true(await wait_for(func() -> bool: return not player.combat.book_in_hands, 90) >= 0)
	await frames(3)
	assert_eq(player.state_id, PlayerFsm.Id.BLOCK, "the held key comes up by itself")
	assert_eq(player.combat.weapon.id, &"wpn_club", "and the key pressed meanwhile is done")
	assert_not_null(player.combat.rig.weapon)
	player.feed(PlayerCommand.new())
	await frames(20)
	await _open()
	player.struck.emit(null, null)
	await frames(1)
	cmd = PlayerCommand.new()
	cmd.cycle = 1
	player.feed(cmd)
	await frames(2)
	assert_eq(player.combat.weapon.id, &"wpn_club")
	assert_true(await wait_for(func() -> bool: return not player.combat.book_in_hands, 90) >= 0)
	await frames(3)
	assert_eq(player.combat.weapon.id, &"wpn_sword", "the wheel too")


func test_a_crouch_let_go_over_the_book_is_let_go() -> void:
	await _set_up()
	var crouch: Array[StringName] = [InputActions.CROUCH]
	player.feed(PlayerCommand.make(Vector2.ZERO, crouch, crouch))
	await frames(5)
	var both: Array[StringName] = [InputActions.CROUCH]
	player.feed(PlayerCommand.make(Vector2.ZERO, both, [InputActions.JOURNAL] as Array[StringName]))
	await frames(5)
	assert_eq(player.state_id, PlayerFsm.Id.READ)
	assert_true(player.crouched)
	player.feed(PlayerCommand.new())
	await frames(5)
	assert_false(player.crouched, "stood up while reading")
	player.feed(PlayerCommand.make(Vector2.ZERO, crouch))
	await frames(5)
	assert_true(player.crouched, "and down again")


func _armed(t: DetectionTuning, village: VillageTuning) -> bool:
	return (VillageGuilt.flags(player, 3.0, 1.0, false, t, village) & DetectionRules.G_DRAWN_WEAPON_NIGHT) != 0


func test_nobody_takes_the_reader_for_somebody_with_a_weapon_drawn() -> void:
	await _set_up()
	Clock.set_hour(23.0)
	player.combat.set_loadout([Content.weapon(&"wpn_knife")] as Array[WeaponDef])
	var foe: CombatActor = spawn(&"en_brigand", Vector3(0.0, 0.0, -1.0))
	await frames(10)
	var t: DetectionTuning = load("res://content/rules/detection.tres") as DetectionTuning
	var village: VillageTuning = load("res://content/rules/village.tres") as VillageTuning
	assert_true(_armed(t, village), "a knife drawn at night")
	assert_true(foe._reel_room_m() < foe.archetype.stagger_step_m, "a knife reaches little further")
	await _open()
	assert_null(player.combat.drawn_weapon())
	assert_false(_armed(t, village), "reading is not a drawn weapon")
	assert_eq(foe._reel_room_m(), foe.archetype.stagger_step_m, "nor does anyone keep within its reach")
	await _press(InputActions.JOURNAL)
	assert_true(await wait_for(func() -> bool: return not player.combat.book_in_hands, 90) >= 0)
	assert_eq(player.combat.drawn_weapon().id, &"wpn_knife")
	assert_true(_armed(t, village))


func _read_flags() -> Array:
	return Game.state.run.flags.keys().filter(func(k: StringName) -> bool: return String(k).begins_with("journal_read_"))


func test_the_read_marks_of_what_is_gone_are_dropped() -> void:
	await _set_up()
	Game.state.run.flags[&"journal_read_12345"] = 1
	await _read_once()
	assert_false(Game.state.run.flags.has(&"journal_read_12345"))
	assert_false(_read_flags().is_empty(), "what was seen is remembered")
	var first: Array = _read_flags()
	await _read_once()
	assert_eq(_read_flags(), first)


func test_the_pages_are_kept_and_laid_out_ahead() -> void:
	await _set_up()
	await _read_once()
	var sheet: JournalSheet = reader.sheet
	assert_not_null(sheet, "kept while the book is away")
	await _read_once()
	assert_eq(reader.sheet, sheet, "nothing new: not laid out again")
	Game.set_flag(&"met_priest")
	Journal.current().look()
	await frames(5)
	assert_ne(reader.sheet, sheet, "new writing is laid out while the book is away")
	sheet = reader.sheet
	await _open()
	assert_eq(reader.sheet, sheet)
	assert_true(sheet.spread_of(Journal.PEOPLE) >= 0)


func _on_withdrawn() -> void:
	_withdrawn += 1


func _valuable() -> void:
	var thing: Node3D = Node3D.new()
	thing.add_to_group(PlayerAvarice.VALUABLE)
	arena.add_child(thing)
	thing.global_position = player.global_position + Vector3(0.0, 0.0, -2.0)


## Q held from now on, for three times as long as the longer hold needs.
func _hold_q() -> void:
	player.feed(PlayerCommand.make(Vector2.ZERO, [InputActions.CEDE, InputActions.JOURNAL_PREV] as Array[StringName]))
	await frames(ceili(maxf(Soul.sin_tuning.hold_s, player.ire.tuning.ire_cede_hold_s) * 3.0 * 60.0))


func _let_go() -> void:
	player.feed(PlayerCommand.new())
	await frames(3)


func test_the_avarice_plate_goes_when_the_book_comes_out() -> void:
	await _set_up()
	_valuable()
	await frames(5)
	assert_true(player.avarice.offered and Soul._offered, "Avarice on offer")
	_withdrawn = 0
	Bus.cede_withdrawn.connect(_on_withdrawn)
	await _open()
	assert_eq(_withdrawn, 1, "the plate is taken down")
	assert_false(player.avarice.offered)
	assert_false(Soul._offered, "nothing on offer over the book")
	await _hold_q()
	assert_eq(Soul.sin_value(Enums.Sin.AVARICE), 0, "Q over the book cedes nothing")
	await _let_go()
	await _press(InputActions.JOURNAL)
	assert_true(await wait_for(func() -> bool: return not reader.is_out(), 90) >= 0, "the book is away")
	await frames(5)
	assert_true(player.avarice.offered and Soul._offered, "on offer again")


func test_a_q_held_since_the_book_does_not_cede_avarice() -> void:
	await _set_up()
	_valuable()
	await frames(5)
	await _open()
	await _hold_q()
	player.struck.emit(null, null)
	await _hold_q()
	assert_eq(player.state_id, PlayerFsm.Id.FREE)
	assert_true(player.avarice.offered, "on offer again")
	assert_eq(Soul.sin_value(Enums.Sin.AVARICE), 0, "the key has to come up first")
	await _let_go()
	await _hold_q()
	assert_eq(Soul.sin_value(Enums.Sin.AVARICE), 1, "a fresh hold does")


func test_a_q_held_since_the_book_does_not_cede_ire() -> void:
	await _set_up()
	await _open()
	await _hold_q()
	Game.state.player.wound_points = player.wounds.tuning.ire_offer_from_points
	player.wounds.since_combat_s = 0.0
	player.struck.emit(null, null)
	await _hold_q()
	assert_eq(player.state_id, PlayerFsm.Id.FREE)
	assert_true(player.ire.offered, "Ire on offer")
	assert_eq(Soul.sin_value(Enums.Sin.IRE), 0, "the key has to come up first")
	await _let_go()
	await _hold_q()
	assert_eq(Soul.sin_value(Enums.Sin.IRE), 1, "a fresh hold does")


func test_prewarming_leaves_nothing_behind() -> void:
	await _set_up()
	var tree: SceneTree = root.get_tree()
	var nodes: int = tree.get_node_count()
	var flags: Dictionary = Game.state.run.flags.duplicate()
	await JournalReader.prewarm(root)
	await frames(2)
	assert_eq(tree.get_node_count(), nodes, "its book, its pages and its viewports are gone")
	assert_eq(Game.state.run.flags, flags, "nothing counts as read or drawn")
	assert_false(reader.is_out())
