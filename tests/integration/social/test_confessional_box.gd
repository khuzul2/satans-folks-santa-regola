extends AiTestBase
## The box with a real player in the arena (studio/talk/plan.md step 6): in, the wait, the talk, out; thrown out; saved inside.

const AT: Vector3 = Vector3(0.0, 0.0, -3.0)
const SCENE: String = "res://scenes/props/forged/confessional.tscn"

var talks: TalkService
var box: Confessional
var _waits: Array[float] = []


func _set_up(hour: float = 12.0) -> void:
	await make_world()
	Clock.set_hour(hour)
	talks = TalkService.new()
	root.add_child(talks)
	box = _place_box()
	var t: ConfessionalTuning = Confessions.tuning()
	_waits = [t.priest_wait_s, t.guest_wait_s, t.unholy_wait_s, t.curtain_slow_s]
	t.priest_wait_s = 0.2
	t.guest_wait_s = 0.2
	t.unholy_wait_s = 0.2
	t.curtain_slow_s = 0.2
	await frames(3)


func after_each() -> void:
	var t: ConfessionalTuning = Confessions.tuning()
	if not _waits.is_empty():
		t.priest_wait_s = _waits[0]
		t.guest_wait_s = _waits[1]
		t.unholy_wait_s = _waits[2]
		t.curtain_slow_s = _waits[3]
	super.after_each()
	await (Engine.get_main_loop() as SceneTree).physics_frame
	Clock.set_dialogue(false)
	Game.new_game(1)


func _place_box() -> Confessional:
	var b: Confessional = (load(SCENE) as PackedScene).instantiate() as Confessional
	b.position = AT
	arena.add_child(b)
	return b


func _use() -> void:
	player.feed(PlayerCommand.make(Vector2.ZERO, [], [InputActions.INTERACT] as Array[StringName]))
	await frames(2)
	player.feed(PlayerCommand.new())
	await frames(1)


func _marker(marker: String) -> Vector3:
	return (box.find_child(marker, true, false) as Node3D).global_position


func _enter() -> void:
	assert_true(box.may_enter(player))
	assert_true(box.enter(player))


func test_the_scene_has_the_models_names() -> void:
	await _set_up()
	for part: String in ["Body", "CurtainOpen", "CurtainShut", "ShutterOpen", "ShutterShut", "Seat", "Speaker", "Exit"]:
		assert_not_null(box.find_child(part, true, false), part)
	assert_eq(box.spot.prompt_key, &"PROMPT_CONFESS")
	assert_ne(tr(box.spot.prompt_key), String(box.spot.prompt_key))


func test_in_wait_talk_out() -> void:
	await _set_up()
	_enter()
	await frames(2)
	assert_eq(player.state_id, PlayerFsm.Id.CONFESS)
	assert_true(player.boxed)
	assert_true(player.global_position.distance_to(_marker("Seat")) < 0.3)
	assert_true((box.find_child("CurtainShut", true, false) as Node3D).visible)
	player.feed(PlayerCommand.make(Vector2(0.0, 1.0)))
	await frames(10)
	player.feed(PlayerCommand.new())
	assert_true(player.global_position.distance_to(_marker("Seat")) < 0.3, "no walking")
	assert_true(await wait_for(func() -> bool: return talks.talk != null, 60) >= 0, "the priest comes")
	assert_eq(player.state_id, PlayerFsm.Id.DIALOGUE)
	assert_eq(talks.talk.line.text_key, &"DLG_BOX_PRIEST_FIRST")
	assert_eq(Game.state.run.box_had.get(&"priest", -1), Clock.day())
	await frames(20)
	assert_eq(player.framing.push, 0.0, "no push-in and no light on the one behind the lattice")
	talks.close(&"left")
	await frames(2)
	assert_eq(player.state_id, PlayerFsm.Id.CONFESS, "still in the box")
	await frames(60)
	assert_null(talks.talk, "once a day")
	await _use()
	assert_eq(player.state_id, PlayerFsm.Id.FREE)
	assert_false(player.boxed)
	assert_false(box.occupied)
	assert_true(player.global_position.distance_to(_marker("Exit")) < 0.3)


func test_the_avarice_plate_goes_in_the_box() -> void:
	await _set_up(8.5)
	var thing: Node3D = Node3D.new()
	thing.add_to_group(PlayerAvarice.VALUABLE)
	arena.add_child(thing)
	thing.global_position = player.global_position + Vector3(0.0, 0.0, -2.0)
	await frames(5)
	assert_true(player.avarice.offered and Soul._offered, "Avarice on offer")
	_enter()
	await frames(3)
	assert_eq(player.state_id, PlayerFsm.Id.CONFESS)
	assert_false(player.avarice.offered)
	assert_false(Soul._offered, "nothing on offer in the box")


func test_nobody_at_mass_and_nothing_is_said() -> void:
	await _set_up(8.5)
	_enter()
	await frames(60)
	assert_null(talks.talk)
	assert_eq(box.due, &"")
	assert_eq(player.state_id, PlayerFsm.Id.CONFESS)


func test_refused_in_a_fight_and_bleeding_and_a_blow_throws_out() -> void:
	await _set_up()
	player.wounds.note_combat()
	assert_false(box.may_enter(player), "in a fight")
	player.wounds.since_combat_s = 999.0
	Game.state.player.bleed_out_left_s = 10.0
	assert_false(box.may_enter(player), "bleeding")
	Game.state.player.bleed_out_left_s = 0.0
	_enter()
	await frames(2)
	assert_true(await wait_for(func() -> bool: return talks.talk != null, 60) >= 0)
	player.struck.emit(hit_info(1.0, 0.0, Enums.BodyPart.TORSO), HitResult.new())
	await frames(2)
	assert_null(talks.talk)
	assert_false(box.occupied)
	assert_eq(player.state_id, PlayerFsm.Id.FREE)
	assert_true(player.global_position.distance_to(_marker("Exit")) < 0.3)


func test_a_hostile_near_throws_out() -> void:
	await _set_up(8.5)
	_enter()
	await frames(2)
	var foe: CombatActor = spawn(&"en_villager", AT + Vector3(0.0, 0.05, 2.5))
	await frames(2)
	foe.add_to_group(GroupNames.HOSTILE)
	await frames(3)
	assert_false(box.occupied)
	assert_false(box.may_enter(player))


func test_saved_in_the_wait_and_in_the_talk() -> void:
	await _set_up(12.0)
	_enter()
	await frames(2)
	assert_true(Game.state.run.box_inside)
	var saved: Dictionary = JSON.parse_string(JSON.stringify(Game.state.run.to_dict()))
	assert_true(saved.has("box_inside"))
	assert_false(saved.has("box_had"), "in the wait nothing is had")
	assert_true(await wait_for(func() -> bool: return talks.talk != null, 60) >= 0)
	assert_eq(Game.state.dialogue.npc_id, &"", "no talk to take up")
	saved = JSON.parse_string(JSON.stringify(Game.state.run.to_dict()))
	talks.close(&"forced")
	box.leave()
	# as after a load: another box, the run as it was written
	box.queue_free()
	await frames(2)
	Game.state.run = RunState.from_dict(saved)
	player.global_position = AT + Vector3(-0.55, 0.0, 0.55)
	box = _place_box()
	await frames(5)
	assert_true(player.global_position.distance_to(_marker("Exit")) < 0.3)
	assert_false(Game.state.run.box_inside)
	assert_eq(player.state_id, PlayerFsm.Id.FREE)
	assert_true(Game.state.run.box_had.has(&"priest"), "it counts as had")


func test_the_unholy_shows_two_points_and_the_curtain_is_slow() -> void:
	await _set_up(23.0)
	_enter()
	assert_true(await wait_for(func() -> bool: return talks.talk != null, 60) >= 0)
	assert_eq(talks.talk.line.text_key, &"DLG_BOX_UNHOLY_FIRST")
	assert_not_null(box.sign_shown)
	assert_eq(box.sign_shown.dots.size(), 2)
	var open_part: Node3D = box.find_child("ShutterOpen", true, false) as Node3D
	assert_true(open_part.visible, "the shutter stands open while somebody speaks")
	assert_true(player.off_hand.put_by and not player.lantern.held, "no lantern in the box")
	await frames(4)
	assert_true(box.sign_shown.eye_level > 0.0)
	assert_true(box.sign_shown.dots[0].visible, "the player looks at them")
	await frames(45)
	assert_true(not is_instance_valid(box.sign_shown) or box.sign_shown.eye_level == 0.0, "half a second")
	talks.close(&"left")
	await frames(2)
	await _use()
	assert_true(box.occupied, "the curtain takes its time")
	await frames(20)
	assert_false(box.occupied)
	assert_eq(player.state_id, PlayerFsm.Id.FREE)
	assert_false(player.off_hand.put_by, "the off hand has its thing again")


func test_who_sits_in_the_box_is_not_seen() -> void:
	await _set_up(8.5)
	var watcher: CombatActor = spawn(&"en_watchman", AT + Vector3(-0.55, 0.05, 8.0))
	watcher.look_at(Vector3(AT.x - 0.55, watcher.global_position.y, AT.z), Vector3.UP)
	await frames(2)
	player.boxed = true
	await frames(30)
	assert_false(watcher.perception.sees_target)
	player.boxed = false
	player.global_position = AT + Vector3(-0.55, 0.05, 3.0)
	await frames(30)
	assert_true(watcher.perception.sees_target, "outside, the same eyes see")
