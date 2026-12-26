extends AiTestBase
## PoseInertia: a fighting body changes clips without a jump, comes to the clip's own pose afterwards, a calm villager costs nothing, and the
## left hand of a two-handed stance stays where the clip has it on the weapon.

const ARM: Array[StringName] = [&"upperarm_r", &"lowerarm_r", &"upperarm_l", &"lowerarm_l"]
const JUMP_DEG: float = 25.0        # per tick; a cut between these clips would be several times this

var _seen: Dictionary[StringName, Quaternion] = {}


## A body that fights without a brain: the clips are chosen by the test.
func _fighter(id: StringName) -> CombatActor:
	var a: CombatActor = spawn(id, Vector3(0.0, 0.05, -4.0))
	await frames(3)
	a.set_physics_process(false)
	a.animator.set_fighting(true)
	a.animator.inertia.loose = 0.0
	var sk: Skeleton3D = a.skeleton
	sk.skeleton_updated.connect(func() -> void:
		for n: StringName in ARM:
			_seen[n] = sk.get_bone_global_pose(sk.find_bone(n)).basis.get_rotation_quaternion())
	return a


func _step(a: CombatActor) -> void:
	a.animator.tick(DT)
	await tree.process_frame


func test_a_fade_cut_off_does_not_jump() -> void:
	await make_world(61)
	var a: CombatActor = await _fighter(&"en_brigand")
	a.animator.play(a.clip_of(&"guard"))
	for i: int in range(30):
		await _step(a)
	var last: Dictionary[StringName, Quaternion] = _seen.duplicate()
	var worst: float = 0.0
	for i: int in range(30):
		if i == 0:
			a.animator.play(a.clip_of(&"run"))
		elif i == 4:
			a.animator.play(a.clip_of(&"block"), 1.0, true)     # in the middle of the change before
		elif i == 7:
			a.animator.play(a.clip_of(&"guard"))
		await _step(a)
		for n: StringName in ARM:
			worst = maxf(worst, rad_to_deg(last[n].angle_to(_seen[n])))
		last = _seen.duplicate()
	assert_true(worst < JUMP_DEG, "the arms turned at most %.1f degrees in a tick" % worst)


func test_the_offset_decays_to_the_clip_itself() -> void:
	await make_world(62)
	var a: CombatActor = await _fighter(&"en_brigand")
	var sk: Skeleton3D = a.skeleton
	var bone: int = sk.find_bone(&"upperarm_r")          # the spine moves it in global space only: its own rotation is the clip's
	a.animator.play(a.clip_of(&"guard"))
	for i: int in range(10):
		await _step(a)
	a.animator.play(a.clip_of(&"block"), 0.0, true)
	for i: int in range(90):
		await _step(a)
	var anim: Animation = a.animator.animation_of(a.clip_of(&"block"))
	var want: Quaternion = sk.get_bone_pose_rotation(bone)
	for t: int in range(anim.get_track_count()):
		if anim.track_get_type(t) == Animation.TYPE_ROTATION_3D and String(anim.track_get_path(t).get_concatenated_subnames()) == "upperarm_r":
			want = anim.rotation_track_interpolate(t, a.animator.playhead())
	var off: float = rad_to_deg(want.angle_to(sk.get_bone_pose_rotation(bone)))
	assert_true(off < 0.5, "%.2f degrees left of the change" % off)


func test_the_pose_on_the_bones_is_the_pose_that_is_seen() -> void:
	await make_world(65)
	var a: CombatActor = await _fighter(&"en_brigand")
	var sk: Skeleton3D = a.skeleton
	var bone: int = sk.find_bone(&"lowerarm_l")
	var seen: Array[Transform3D] = [Transform3D.IDENTITY]
	sk.skeleton_updated.connect(func() -> void: seen[0] = sk.get_bone_global_pose(bone))
	a.animator.play(a.clip_of(&"guard"))
	for i: int in range(20):
		await _step(a)
	a.animator.play(a.clip_of(&"run"))
	for i: int in range(3):
		await _step(a)                                     # in the middle of the change
	var raw: Transform3D = sk.get_bone_global_pose(bone)
	assert_true(raw.origin.distance_to(seen[0].origin) < 0.001, "%.4f m between the bone and what is drawn" % raw.origin.distance_to(seen[0].origin))


func test_advanced_by_hand_by_nothing_no_time_passes() -> void:
	await make_world(67)
	var a: CombatActor = await _fighter(&"en_brigand")
	var sk: Skeleton3D = a.skeleton
	var bone: int = sk.find_bone(&"lowerarm_l")
	a.animator.tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	a.animator.play(a.clip_of(&"guard"))
	var by_hand: Callable = func(n: int) -> void:
		for i: int in range(n):
			a.animator.tick(DT)
			a.animator.tree.advance(DT)
	by_hand.call(20)
	a.animator.play(a.clip_of(&"run"))
	by_hand.call(3)
	var before: Quaternion = sk.get_bone_pose_rotation(bone)
	for i: int in range(3):
		a.animator.tree.advance(0.0)
	var off: float = rad_to_deg(before.angle_to(sk.get_bone_pose_rotation(bone)))
	assert_true(off < 0.1, "%.2f degrees: no time passed and nothing is added twice" % off)


func test_a_wound_made_in_a_fade_lies_on_the_seen_body() -> void:
	await make_world(66)
	var a: CombatActor = await _fighter(&"en_brigand")
	var sk: Skeleton3D = a.skeleton
	var bone: int = sk.find_bone(&"lowerarm_r")
	var mount: BoneAttachment3D = BoneAttachment3D.new()    # a wound hangs on its bone like this
	mount.bone_name = &"lowerarm_r"
	sk.add_child(mount)
	a.animator.play(a.clip_of(&"guard"))
	for i: int in range(20):
		await _step(a)
	a.animator.play(a.clip_of(&"run"))
	for i: int in range(3):
		await _step(a)
	var at: Vector3 = (sk.global_transform * sk.get_bone_global_pose(bone)).origin      # where code places it, between updates
	var drawn: Vector3 = mount.global_position
	assert_true(at.distance_to(drawn) < 0.001, "%.3f m off the arm that is drawn" % at.distance_to(drawn))


func test_a_calm_villager_has_none_of_it() -> void:
	await make_world(63)
	var a: CombatActor = spawn(&"en_villager", Vector3(0.0, 0.05, -30.0))
	a.staged = true
	await frames(20)
	assert_false(a.animator.inertia.is_on(), "not connected: it costs nothing")


func test_the_two_handed_left_hand_stays_on_the_shaft() -> void:
	await make_world(64)
	var a: CombatActor = await _fighter(&"en_watchman")
	assert_eq(a.archetype.loose_arm_l, 0.0)
	var sk: Skeleton3D = a.skeleton
	var l: int = sk.find_bone(&"hand_l")
	var r: int = sk.find_bone(&"hand_r")
	var gap: Array[float] = [0.0]
	sk.skeleton_updated.connect(func() -> void: gap[0] = sk.get_bone_global_pose(l).origin.distance_to(sk.get_bone_global_pose(r).origin))
	a.animator.play(a.clip_of(&"guard"), 0.0)
	for i: int in range(90):
		await _step(a)                                     # the change from idle dies away
	for i: int in range(60):
		await _step(a)
		var own: float = sk.get_bone_global_pose(l).origin.distance_to(sk.get_bone_global_pose(r).origin)
		assert_true(absf(gap[0] - own) < 0.01, "the hands are %.3f m apart, the clip has %.3f" % [gap[0], own])
