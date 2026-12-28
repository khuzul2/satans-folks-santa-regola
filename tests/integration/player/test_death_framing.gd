extends AiTestBase
## The player's death view (DeathFraming): on the ground, turned to the killer, never through the floor; a knock-down unchanged.


func after_each() -> void:
	super.after_each()
	await (Engine.get_main_loop() as SceneTree).physics_frame
	Settings.head_bob = 2
	Game.new_game(1)


func _killer(at: Vector3) -> CombatActor:
	var a: CombatActor = spawn(&"en_shade", at)
	await frames(2)
	a.process_mode = Node.PROCESS_MODE_DISABLED
	return a


func _kill(by: StringName) -> void:
	Game.state.player.wound_points = player.wounds.rules.wound_points_max - 1
	await frames(2)
	var info: HitInfo = hit_info(500.0, 0.0, Enums.BodyPart.TORSO)
	info.attacker_id = by
	info.severity = 3
	player.wounds.hurt_by(info, _result())
	assert_true(player.wounds.dead, "dead")


func _result() -> HitResult:
	var r: HitResult = HitResult.new()
	r.outcome = Enums.HitOutcome.HIT
	r.severity = 3
	return r


## Runs the death and returns the lowest the eye came over the floor.
func _lie() -> float:
	var lowest: float = INF
	for i: int in range(180):
		await tree.physics_frame
		lowest = minf(lowest, player.camera.global_position.y - player.global_position.y)
	return lowest


func _off_yaw(at: Vector3) -> float:
	var to: Vector3 = at - player.global_position
	return rad_to_deg(absf(wrapf(atan2(-to.x, -to.z) - player.rotation.y, -PI, PI)))


func test_death_sinks_to_the_ground_and_turns_to_the_killer() -> void:
	await make_world()
	var a: CombatActor = await _killer(Vector3(-2.0, 0.05, -2.0))
	await _kill(a.actor_id)
	var lowest: float = await _lie()
	var t: StagingTuning = load(StagingTuning.PATH) as StagingTuning
	assert_true(lowest > t.death_eye_m - 0.05, "never through the floor: %.2f" % lowest)
	assert_almost(player.camera.global_position.y - player.global_position.y, t.death_eye_m, 0.05)
	assert_almost(absf(rad_to_deg(player.view_roll)), t.death_roll_deg, 0.1)
	assert_true(_off_yaw(a.global_position) < 2.0, "faces the killer: %.1f" % _off_yaw(a.global_position))
	assert_true(player.head.rotation.x > 0.2, "looks up at the chest")


func test_the_hands_open_and_the_light_burns_on_beside_the_head() -> void:
	await make_world()
	var a: CombatActor = await _killer(Vector3(-2.0, 0.05, -2.0))
	player.set_lantern_lit(true)
	await frames(2)
	assert_true(player.off_hand.carries_lit_light(), "a lit lantern in the hand")
	await _kill(a.actor_id)
	await _lie()
	var fallen: Array[DroppedLight] = []
	for n: Node in player.get_parent().get_children():
		if n is DroppedLight:
			fallen.append(n as DroppedLight)
	assert_eq(fallen.size(), 1)
	assert_true(fallen[0].lit, "it burns on")
	assert_true(fallen[0].global_position.distance_to(player.camera.global_position) < 2.0, "beside the head")
	assert_false(player.lantern.visible, "no longer in the hand")
	assert_almost(player.combat.rig.slump, 1.0, 0.001)
	assert_true(player.off_hand.dropped.is_empty(), "a save knows nothing of it")
	assert_true(player.off_hand.owned.has(OffHand.Kind.LANTERN))


func test_the_turn_is_limited_and_a_crouched_death_stays_over_the_floor() -> void:
	await make_world()
	var a: CombatActor = await _killer(Vector3(0.3, 0.05, 2.0))
	player.set_crouched(true)
	await frames(30)
	await _kill(a.actor_id)
	var lowest: float = await _lie()
	assert_true(lowest > 0.2, "never through the floor: %.2f" % lowest)
	assert_almost(rad_to_deg(absf(player.rotation.y)), 100.0, 0.5)


func test_without_a_killer_near_the_view_stays() -> void:
	await make_world()
	var far: CombatActor = await _killer(Vector3(-12.0, 0.05, 0.0))
	for by: StringName in [&"", far.actor_id]:
		if player.wounds.dead:
			await make_world()
		await _kill(by)
		await _lie()
		assert_almost(player.rotation.y, 0.0, 0.001, "no turn")
		assert_almost(player.head.rotation.x, 0.0, 0.001)
		assert_true(player.camera.global_position.y - player.global_position.y < 0.4, "on the ground")


func test_with_head_bob_off_it_neither_turns_nor_rolls_further() -> void:
	await make_world()
	Settings.head_bob = 0
	var a: CombatActor = await _killer(Vector3(-2.0, 0.05, -2.0))
	await _kill(a.actor_id)
	await _lie()
	assert_almost(player.rotation.y, 0.0, 0.001)
	assert_almost(absf(rad_to_deg(player.view_roll)), StateDown.ROLL_DEG, 0.1)


func test_a_knock_down_is_as_before() -> void:
	await make_world()
	var a: CombatActor = await _killer(Vector3(-2.0, 0.05, -2.0))
	player.wounds.knock_down = true
	player.request_state(PlayerFsm.Id.DOWN)
	await frames(40)
	assert_almost(player.view_drop, -StateDown.DROP_M, 0.001)
	assert_almost(absf(rad_to_deg(player.view_roll)), StateDown.ROLL_DEG, 0.01)
	assert_almost(player.rotation.y, 0.0, 0.001)
	await frames(120)
	assert_eq(player.state_id, PlayerFsm.Id.FREE)
	assert_almost(player.view_drop, 0.0, 0.001)
	assert_true(is_instance_valid(a))
