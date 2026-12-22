extends AiTestBase
## P3-W: the turn that keeps a swinging body off the camera (ActorArmClear) starts and ends without a pop, and is nothing when nothing is near.

func _arm_bones(a: CombatActor) -> Array[int]:
	var out: Array[int] = []
	for n: String in ["upperarm_l", "lowerarm_l", "hand_l", "upperarm_r", "lowerarm_r", "hand_r", "neck_01", "Head"]:
		var i: int = a.skeleton.find_bone(n)
		if i >= 0:
			out.append(i)
	return out


## One posed body, the eye put into its right hand and taken away again: the turned joints move with no jump over the pop limits.
func test_the_turn_comes_and_goes_without_a_pop() -> void:
	await make_world(7)
	var a: CombatActor = spawn(&"en_villager", Vector3(0.0, 0.05, -6.0))
	await frames(10)
	a.set_physics_process(false)
	a.animator.tree.active = false
	var clear: ActorArmClear = ActorArmClear.new(a.skeleton, PackedInt32Array([a.skeleton.find_bone(&"hand_r")]), [AABB(Vector3(-0.08, -0.08, -0.08), Vector3(0.16, 0.16, 0.16))] as Array[AABB])
	var bones: Array[int] = _arm_bones(a)
	var eye: Vector3 = a.skeleton.get_bone_global_pose(a.skeleton.find_bone(&"hand_r")).origin + Vector3(0.0, 0.0, 0.05)
	var det: MotionPopDetector = MotionPopDetector.new()
	var most: float = 0.0
	for f: int in range(120):
		clear.apply(eye, 0.45 if f < 60 else 0.0, Vector3.DOWN, DT)
		most = maxf(most, clear.turned_deg())
		for i: int in bones:
			det.sample("hand_%s" % a.skeleton.get_bone_name(i), a.skeleton.get_bone_global_pose(i))
	var pops: Array[MotionPopDetector.Pop] = det.scan()
	assert_true(most > 20.0, "the arm was turned (%.0f deg)" % most)
	assert_true(pops.is_empty(), "pops: %s" % (pops[0].describe() if not pops.is_empty() else ""))
	assert_true(clear.turned_deg() < 0.5, "and comes back (%.1f deg left)" % clear.turned_deg())


## A body whose eye is beyond the reach of anything it has is left exactly as the animation posed it.
func test_nothing_is_turned_beyond_arm_s_length() -> void:
	await make_world(7)
	var a: CombatActor = spawn(&"en_villager", Vector3(0.0, 0.05, -6.0))
	await frames(10)
	a.set_physics_process(false)
	a.animator.tree.active = false
	var clear: ActorArmClear = ActorArmClear.new(a.skeleton, PackedInt32Array([a.skeleton.find_bone(&"hand_r")]), [AABB(Vector3(-0.08, -0.08, -0.08), Vector3(0.16, 0.16, 0.16))] as Array[AABB])
	var bones: Array[int] = _arm_bones(a)
	var before: Array[Quaternion] = []
	for i: int in bones:
		before.append(a.skeleton.get_bone_pose_rotation(i))
	for f: int in range(30):
		clear.apply(Vector3(0.0, 1.6, 2.5), 0.45, Vector3.DOWN, DT)
	assert_eq(clear.turned_deg(), 0.0)
	for k: int in range(bones.size()):
		assert_true(a.skeleton.get_bone_pose_rotation(bones[k]).is_equal_approx(before[k]), "bone %d untouched" % bones[k])
