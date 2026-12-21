extends AiTestBase

func _hand(a: CombatActor) -> Vector3:
	var sk: Skeleton3D = a.skeleton
	return sk.global_transform * sk.get_bone_global_pose(sk.find_bone(&"hand_r")).origin

func test_probe() -> void:
	await make_world(1)
	var a: CombatActor = EnemySpawner.spawn(arena, &"en_watchman", Vector3(0.0, 0.05, -4.0), false, player.global_position, 0)
	await frames(2)
	a.set_physics_process(false)
	a.animator.tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	print("PROBE flinch clip ", a.clip_of(&"flinch"), " idle ", a.clip_of(&"idle"), " len ", a.animator.length_of(a.clip_of(&"flinch")))
	a.play(&"idle", 1.0, true)
	for i: int in range(30):
		a.animator.tick(DT)
		a.animator.tree.advance(DT)
	print("PROBE idle hand ", _hand(a))
	a.animator.play(a.clip_of(&"flinch"), 1.0, true)
	for i: int in range(40):
		a.animator.tick(DT)
		a.animator.tree.advance(DT)
		print("PROBE full-flinch t=%d hand %s" % [i, _hand(a)])
	assert_true(true, "ok")
