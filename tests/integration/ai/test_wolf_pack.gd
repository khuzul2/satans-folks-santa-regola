extends AiTestBase
## M2-Y: the wolf pack is survivable for a human (game-design.md 8, en_wolf). A readable crouch before the lunge, a recovery in
## which the wolf can be hit, one lunge at a time while the player carries a light, a wider ring round a light, and wolf
## bodies the sword can find at wolf height.


func test_the_tell_and_the_recovery_are_readable() -> void:
	var arch: ArchetypeDef = Content.get_def(&"arch_wolf") as ArchetypeDef
	var bite: AttackDef = arch.attacks[0]
	assert_true(bite.windup_s >= 0.5 and bite.windup_s <= 0.7, "a 0.5 to 0.7 s crouch and growl before the lunge (%.2f)" % bite.windup_s)
	assert_true(bite.recover_floor_s >= 0.6, "a recovery after the lunge in which the wolf can be hit (%.2f)" % bite.recover_floor_s)
	assert_eq(arch.lit_lunge_max_at_once, 1, "one lunge at a time round a light")
	assert_true(arch.lit_ring_bonus_m > 0.0, "a wider ring round a light")


func test_one_lunger_at_a_time_while_the_player_carries_a_light() -> void:
	await make_world()
	player.set_lantern_lit(true)
	for i: int in range(3):
		spawn(&"en_wolf", Vector3(-4.0 + 4.0 * float(i), 0.05, -9.0), true)
	var peak: int = 0
	var lunges: int = 0
	var was: int = 0
	for f: int in range(60 * 30):
		await tree.physics_frame
		if f % 60 == 0:
			Game.set_wounds(0, 0.0)
		var now: int = 0
		for n: Node in tree.get_nodes_in_group(&"combat_actor"):
			var a: CombatActor = n as CombatActor
			if a != null and a.is_alive() and a.brain != null and (a.brain.state == Brain.S.WINDUP or a.brain.state == Brain.S.ACTIVE):
				now += 1
		peak = maxi(peak, now)
		if now > 0 and was == 0:
			lunges += 1
		was = now
	assert_true(lunges >= 1, "the pack did attack (%d lunges)" % lunges)
	assert_true(peak <= 1, "never two in a crouch or lunge together (%d)" % peak)


func test_a_sword_swing_at_wolf_height_finds_the_wolf() -> void:
	await make_world()
	var w: CombatActor = spawn(&"en_wolf", Vector3(0.0, 0.05, -1.0), false)
	w.set_physics_process(false)
	w.health = 9999.0
	await frames(3)
	var chest: Vector3 = w.chest()
	assert_true(chest.y - w.global_position.y < 0.9, "a wolf's chest is at wolf height (%.2f)" % (chest.y - w.global_position.y))
	player.combat.equip_slot(4)
	var d: float = player.global_position.distance_to(Vector3(w.global_position.x, player.global_position.y, w.global_position.z))
	player.set_look(0.0, -atan2(player.camera.global_position.y - chest.y, maxf(d, 0.3)))
	var hit: Array[bool] = [false]
	player.hit_landed.connect(func(_i: HitInfo, _r: HitResult, _p: Vector3) -> void: hit[0] = true)
	player.feed(PlayerCommand.make(Vector2.ZERO, [] as Array[StringName], [InputActions.ATTACK] as Array[StringName]))
	await frames(2)
	player.feed(PlayerCommand.new())
	await frames(50)
	assert_true(hit[0], "the sword hit a wolf 1 m away at wolf height")
