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


## A change asked for in the middle of another one, with another length: the running one goes on its own way until the mix switches. (It took the new
## length one tick early: the hips leapt 5 cm, and that false speed was carried into the blow.)
func test_a_blow_that_begins_in_the_middle_of_a_change_is_smooth() -> void:
	await make_world(63)
	var a: CombatActor = await _fighter(&"en_elite_struck")
	var sk: Skeleton3D = a.skeleton
	var hips: int = sk.find_bone(&"pelvis")
	a.animator.play(a.clip_of(&"walk"))
	for i: int in range(14):
		await _step(a)
	a.animator.play(a.clip_of(&"run"))
	for i: int in range(8):
		await _step(a)
	var at: Vector3 = sk.get_bone_pose_position(hips)
	var v: Vector3 = Vector3.ZERO
	var worst: float = 0.0
	for i: int in range(20):
		a.animator.tick(DT)
		if i == 1:                                      # the brain strikes after the animator's tick, before the pose is written
			a.animator.play(a.archetype.attacks[0].clip, 1.0, true)
		await tree.process_frame
		var now: Vector3 = sk.get_bone_pose_position(hips)
		if i > 0:
			worst = maxf(worst, ((now - at) / DT - v).length())
		v = (now - at) / DT
		at = now
	assert_true(worst < 1.0, "the hips' speed changed by %.2f m/s in one tick" % worst)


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


## In the middle of a blow a body moves as a fighter also when it loses sight of who it fights: its clips do not go back to crossfades half way.
func test_a_blow_is_always_a_fight() -> void:
	await make_world(68)
	var a: CombatActor = spawn(&"en_brigand", Vector3(0.0, 0.05, -4.0))
	await frames(3)
	for s: int in [Brain.S.WINDUP, Brain.S.ACTIVE, Brain.S.RECOVER]:
		a.brain.state = s
		assert_true(a._in_fight(), "state %d" % s)
	a.brain.state = Brain.S.IDLE
	assert_false(a._in_fight(), "calm again")


## A blow that lands on the raised weapon is seen on the body: the parry gives way and the weapon comes up again, and the guard holds.
func test_a_parry_gives_way_under_the_blow() -> void:
	await make_world(69)
	for id: StringName in [&"en_brigand", &"en_elite_brigand", &"en_zealot", &"en_watchman", &"en_elite_revived", &"en_elite_struck"]:
		var a: CombatActor = spawn(id, Vector3(0.0, 0.05, -4.0))
		await frames(3)
		a.set_physics_process(false)
		a.animator.set_fighting(true)
		a.blocking = true
		a.play(&"block")
		for i: int in range(20):
			await _step(a)
		var hand: int = a.skeleton.find_bone(&"hand_r")
		var held: Vector3 = a.skeleton.get_bone_global_pose(hand).origin
		a.block_age_s = 0.6
		var r: HitResult = blow(a, hit_info(10.0, 0.0, Enums.BodyPart.TORSO))
		assert_eq(r.outcome, Enums.HitOutcome.BLOCKED, "%s blocks" % id)
		assert_eq(a.animator.current, a.clip_of(&"block_hit"), "%s: the parry gives way" % id)
		var gave: float = 0.0
		for i: int in range(20):
			await _step(a)
			gave = maxf(gave, a.skeleton.get_bone_global_pose(hand).origin.distance_to(held))
		assert_true(gave > 0.03, "%s: the weapon hand was driven back %.3f m" % [id, gave])
		a.queue_free()
		await frames(2)


## Demons, shades and the undead die by a clip and lie there: no breath, no sway and no cost in the dead (nor in a Revived that plays dead).
func test_the_dead_lie_still() -> void:
	await make_world(66)
	for id: StringName in [&"en_demon", &"en_revived"]:
		var a: CombatActor = spawn(id, Vector3(0.0, 0.05, -4.0))
		await frames(3)
		a.perception.alert_to(player.global_position)
		await frames(30)
		assert_true(a.animator.inertia.is_on(), "%s does not fight" % id)
		if id == &"en_revived":
			a._go_down()
			a.body_left_s = 100.0                        # it stays down for as long as this looks
		else:
			a.die(HitInfo.new())
		await frames(240)
		var head: int = a.skeleton.find_bone(&"Head")
		var hand: int = a.skeleton.find_bone(&"hand_l")
		var at: Array[Vector3] = [a.skeleton.get_bone_global_pose(head).origin, a.skeleton.get_bone_global_pose(hand).origin]
		var moved: float = 0.0
		for i: int in range(60):
			await frames(1)
			moved = maxf(moved, maxf(at[0].distance_to(a.skeleton.get_bone_global_pose(head).origin), at[1].distance_to(a.skeleton.get_bone_global_pose(hand).origin)))
		assert_true(moved < 0.001, "%s: head or hand still moves %.1f cm" % [id, moved * 100.0])
		assert_true(not a.animator.inertia.is_on(), "%s: the fight's motion still runs in the dead" % id)
		a.queue_free()
		await frames(2)
