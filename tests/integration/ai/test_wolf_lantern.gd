extends AiTestBase
## M2-V: a lit lantern holds a wolf for 6 s only (game-design.md 8, en_wolf); then it attacks. Before the fix the spent hold
## read as "not armed" and was armed again, so a wolf never bit a player with a lit light.

func test_a_wolf_attacks_a_lit_lantern_after_the_hold() -> void:
	await make_world()
	player.set_lantern_lit(true)
	assert_true(player.carries_lit_light(), "the lantern burns")
	var w: CombatActor = spawn(&"en_wolf", Vector3(0.0, 0.05, -8.0), true)
	var held_for: float = -1.0
	var bitten_at: float = -1.0
	for i: int in range(60 * 25):
		await tree.physics_frame
		if Game.state.player.wound_points > 0 or player.invulnerable_left > 0.0:
			bitten_at = float(i) * DT
			break
	assert_true(bitten_at > 0.0, "the wolf attacked within 25 s (%s)" % bitten_at)
	assert_true(bitten_at > 3.0, "but the light held it first (%.1f s)" % bitten_at)
	assert_true(is_instance_valid(w))
	held_for = bitten_at
	assert_true(held_for < 20.0, "the hold is about 6 s, not endless")
