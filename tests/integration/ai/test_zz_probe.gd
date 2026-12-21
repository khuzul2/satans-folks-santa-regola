extends AiTestBase

func _p(a: CombatActor, tag: String) -> void:
	var pi: int = a.skeleton.find_bone("pelvis")
	print("[PROBE] %s pose=%s" % [tag, str((a.skeleton.global_transform * a.skeleton.get_bone_global_pose(pi)).origin)])

func _variant(v: int) -> void:
	await make_world()
	var a: CombatActor = spawn(&"en_villager", Vector3(0.0, 0.05, -4.0))
	await frames(10)
	a.brain.on_death()
	a.collision_layer = 0
	a.ragdoll = ActorRagdoll.new()
	if v == 0:
		a.animator.stop()
		a.ragdoll.start(a.skeleton, Vector3.UP)
	elif v == 1:
		a.ragdoll.start(a.skeleton, Vector3.UP)
	elif v == 2:
		a.animator.stop()
		a.ragdoll.start(a.skeleton, Vector3.UP, "spine_03", 0.15, Callable())
	await frames(60)
	_p(a, "variant %d" % v)

func test_probe() -> void:
	await _variant(0)
	await _variant(1)
	await _variant(2)
