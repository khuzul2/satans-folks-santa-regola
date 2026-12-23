extends AiTestBase
## P3-V: every way out of a swing takes off what the swing set on the first-person rig (the drawn track, its elbows and shoulder, the off hand's
## dip): an execution, a stagger, a knock-down, a death and a block, each begun in the middle of a drawn blow.

const SWORD_SLOT: int = 4


func _mid_swing() -> void:
	await make_world(93)
	player.combat.equip_slot(SWORD_SLOT)
	await frames(40)
	player.feed(PlayerCommand.make(Vector2.ZERO, [], [InputActions.ATTACK]))
	await frames(1)
	player.feed(PlayerCommand.new())
	var at: int = await wait_for(func() -> bool: return player.combat.phase == PlayerCombat.Phase.ACTIVE, 90)
	assert_true(at >= 0 and player.combat.rig.drawn_keys, "in the middle of a drawn blow")


## At once the track, the dip and the held-back wall turn are off; the elbows and shoulder travel back with the weapon's blend and are at rest after it.
func _assert_clean(how: String) -> void:
	var rig: FpRig = player.combat.rig
	assert_false(rig.drawn_keys, "%s: the drawn track is left" % how)
	assert_false(rig.dip_on, "%s: the off hand is not dipped" % how)
	assert_false(rig.blow_on, "%s: the eye margin of a blow is left" % how)
	assert_true(rig.wall_pull_on, "%s: a wall turns the weapon again" % how)
	await frames(60)
	assert_true(rig.move_pole == Vector3.ZERO and rig.move_pole_off == Vector3.ZERO, "%s: the swing's elbows are left" % how)
	assert_true(rig.move_shoulder == Vector3.ZERO, "%s: the swing's shoulder is left" % how)


func test_an_execution_in_the_middle_of_a_swing() -> void:
	await _mid_swing()
	player.combat.begin_scripted_pose()
	player.combat.cancel()
	player.combat.set_scripted_pose(player.combat.rig.final_pose)
	await frames(2)
	await _assert_clean("execution")


func test_a_stagger_in_the_middle_of_a_swing() -> void:
	await _mid_swing()
	player.request_state(PlayerFsm.Id.STAGGER)
	await frames(2)
	assert_eq(player.state_id, PlayerFsm.Id.STAGGER)
	await _assert_clean("stagger")


func test_a_knock_down_in_the_middle_of_a_swing() -> void:
	await _mid_swing()
	player.request_state(PlayerFsm.Id.DOWN)
	await frames(2)
	assert_eq(player.state_id, PlayerFsm.Id.DOWN)
	await _assert_clean("down")


func test_a_death_in_the_middle_of_a_swing() -> void:
	await _mid_swing()
	player.wounds.dead = true
	player.request_state(PlayerFsm.Id.DOWN)
	await frames(2)
	await _assert_clean("death")


func test_a_block_in_the_middle_of_a_recovery() -> void:
	await _mid_swing()
	await wait_for(func() -> bool: return player.combat.phase == PlayerCombat.Phase.RECOVER, 90)
	player.feed(PlayerCommand.make(Vector2.ZERO, [InputActions.BLOCK], [InputActions.BLOCK]))
	await frames(3)
	player.feed(PlayerCommand.make(Vector2.ZERO, [InputActions.BLOCK], []))
	assert_eq(player.state_id, PlayerFsm.Id.BLOCK)
	var raise: float = maxf(player.combat.feel.guard_raise_s, player.combat.feel.guard_from_swing_s)
	assert_eq(player.combat._blend_len, raise, "the guard is raised from a drawn swing at the swing's pace")
	await _assert_clean("block")


func test_no_blow_reads_the_swings_file() -> void:
	await make_world(94)
	player.combat.equip_slot(SWORD_SLOT)
	await frames(40)
	var before: int = SwingTrack.loads
	assert_eq(before, 1, "read once, with the player")
	player.feed(PlayerCommand.make(Vector2.ZERO, [], [InputActions.ATTACK]))
	await frames(40)
	assert_eq(SwingTrack.loads, before, "the first blow reads nothing")
