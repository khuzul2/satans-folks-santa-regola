extends AiTestBase
## AN-5 (art-direction.md 5.6, architecture.md 6.5): a blow makes an NPC lean away from it (spring on spine and pelvis), a flinch is an additive
## layer over what the body is doing, and only a poise break plays the full-body stagger.

const SETTLE_FRAMES: int = 30


func _manual(a: CombatActor) -> void:
	a.set_physics_process(false)
	a.animator.tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	a.play(&"idle", 1.0, true)
	_step(a, SETTLE_FRAMES)


func _step(a: CombatActor, n: int) -> void:
	for i: int in range(n):
		a.animator.tick(DT)
		a.animator.tree.advance(DT)
		if a.animator.lean != null:
			a.animator.lean.apply_lean()


## Head position in the actor's frame minus the pelvis': leaning shows as a shift of it.
func _head_offset(a: CombatActor) -> Vector3:
	var sk: Skeleton3D = a.skeleton
	var head: Vector3 = a.to_local(sk.global_transform * sk.get_bone_global_pose(sk.find_bone(&"Head")).origin)
	var pelvis: Vector3 = a.to_local(sk.global_transform * sk.get_bone_global_pose(sk.find_bone(&"pelvis")).origin)
	return head - pelvis


## The largest shift of the head from the unhit pose along `axis` (the actor's frame) within half a second of a blow that travels `local_dir` (the actor's frame: +X its right, -Z ahead).
func _lean_of(local_dir: Vector3, axis: Vector3, part: Enums.BodyPart = Enums.BodyPart.TORSO) -> float:
	await make_world(1)
	var a: CombatActor = spawn(&"en_watchman", Vector3(0.0, 0.05, -4.0))
	await frames(3)
	_manual(a)
	var rest: Vector3 = _head_offset(a)
	var info: HitInfo = hit_info(3.0, 2.0, part)
	info.direction = a.global_basis * local_dir
	blow(a, info)
	var best: float = 0.0
	for i: int in range(30):
		_step(a, 1)
		var s: float = (_head_offset(a) - rest).dot(axis)
		if absf(s) > absf(best):
			best = s
	assert_eq(a.body, CombatActor.Body.LIVE, "a light blow is a flinch, not a poise break")
	return best


func test_a_blow_from_the_left_leans_the_body_to_its_right() -> void:
	# a blow from its left travels towards its right
	var s: float = await _lean_of(Vector3.RIGHT, Vector3.RIGHT)
	assert_true(s > 0.02, "leans to its right: head shift %.3f m" % s)


func test_a_blow_from_the_right_leans_the_body_to_its_left() -> void:
	var s: float = await _lean_of(Vector3.LEFT, Vector3.RIGHT)
	assert_true(s < -0.02, "leans to its left: head shift %.3f m" % s)


func test_a_blow_from_the_front_leans_the_body_back() -> void:
	# a blow from the front travels backwards along the actor's +Z
	var s: float = await _lean_of(Vector3.BACK, Vector3.BACK)
	assert_true(s > 0.02, "leans back: head shift %.3f m" % s)


func _head_basis(a: CombatActor) -> Basis:
	var sk: Skeleton3D = a.skeleton
	return sk.get_bone_global_pose(sk.find_bone(&"Head")).basis.orthonormalized()


## The largest turn of the head bone away from its unhit orientation (degrees) after the lean alone.
func _snap_of(part: Enums.BodyPart) -> float:
	await make_world(1)
	var a: CombatActor = spawn(&"en_watchman", Vector3(0.0, 0.05, -4.0))
	await frames(3)
	_manual(a)
	var rest: Basis = _head_basis(a)
	a.animator.hit(a.global_basis * Vector3.BACK, 0.8, part, false)       # the lean alone: a head shot would break the poise through CombatRules
	var best: float = 0.0
	for i: int in range(30):
		_step(a, 1)
		best = maxf(best, rad_to_deg((rest.inverse() * _head_basis(a)).get_rotation_quaternion().get_angle()))
	return best


func test_the_head_snaps_more_than_the_torso() -> void:
	var torso: float = await _snap_of(Enums.BodyPart.TORSO)
	var head: float = await _snap_of(Enums.BodyPart.HEAD)
	assert_true(head > torso * 1.2, "head shot turns the head %.1f deg vs torso shot %.1f deg" % [head, torso])


func test_a_heavier_blow_leans_further() -> void:
	await make_world(1)
	var a: CombatActor = spawn(&"en_watchman", Vector3(0.0, 0.05, -4.0))
	await frames(3)
	_manual(a)
	var rest: Vector3 = _head_offset(a)
	var peaks: Array[float] = []
	for dmg: float in [2.0, 30.0]:
		var info: HitInfo = hit_info(dmg, dmg, Enums.BodyPart.TORSO)
		info.direction = a.global_basis * Vector3.BACK
		blow(a, info)
		var best: float = 0.0
		for i: int in range(30):
			_step(a, 1)
			best = maxf(best, (_head_offset(a) - rest).dot(Vector3.BACK))
		peaks.append(best)
		a.poise = a.poise_max
		a.body_left_s = 0.0
		a.body = CombatActor.Body.LIVE
		_step(a, 60)
	assert_true(peaks[1] > peaks[0] * 1.3, "heavy %.3f m vs light %.3f m" % [peaks[1], peaks[0]])


func test_a_flinch_does_not_cancel_an_attack_in_progress() -> void:
	await make_world(3)
	var a: CombatActor = spawn(&"en_watchman", Vector3(0.0, 0.05, -4.0), true)
	var t_wind: int = await wait_for(func() -> bool: return a.brain.state == Brain.S.WINDUP, 60 * 8)
	assert_true(t_wind >= 0, "it winds up")
	var clip: StringName = a.animator.current
	await frames(10)
	var r: HitResult = blow(a, hit_info(4.0, 5.0, Enums.BodyPart.TORSO))
	assert_eq(r.reaction, Enums.Reaction.FLINCH, "a light blow only flinches")
	assert_eq(a.body, CombatActor.Body.LIVE)
	assert_eq(a.brain.state, Brain.S.WINDUP, "the attack goes on")
	assert_eq(a.animator.current, clip, "the attack clip is still the clip that plays")
	var t_act: int = await wait_for(func() -> bool: return a.brain.state == Brain.S.ACTIVE, 120)
	assert_true(t_act >= 0, "the windup ends in the active window")
	var t_hit: int = await wait_for(func() -> bool: return Game.state.player.wound_points > 0, 60 * 10)
	assert_true(t_hit >= 0, "the blow still lands on the player")


func test_a_poise_break_plays_the_full_body_stagger() -> void:
	await make_world(1)
	var a: CombatActor = spawn(&"en_watchman", Vector3(0.0, 0.05, -4.0))
	await frames(3)
	var r: HitResult = blow(a, hit_info(10.0, 150.0, Enums.BodyPart.TORSO, Enums.MoveKind.HEAVY))
	assert_eq(r.reaction, Enums.Reaction.STAGGER)
	assert_eq(a.body, CombatActor.Body.STAGGER)
	assert_eq(a.animator.current, a.clip_of(&"stagger"), "the full-body stagger clip plays")
	assert_true(a.animator._fl_t < 0.0, "no additive flinch on top of a stagger")


func test_a_second_blow_blends_instead_of_cutting() -> void:
	await make_world(1)
	var a: CombatActor = spawn(&"en_watchman", Vector3(0.0, 0.05, -4.0))
	await frames(3)
	_manual(a)
	var info: HitInfo = hit_info(8.0, 5.0, Enums.BodyPart.TORSO)
	info.direction = a.global_basis * Vector3.BACK
	blow(a, info)
	_step(a, 6)
	var w_before: float = a.animator._fl_w
	blow(a, info)
	_step(a, 1)
	assert_true(a.animator._fl_w < w_before, "the layer eases out before it restarts (%.2f -> %.2f), no jump" % [w_before, a.animator._fl_w])
	_step(a, 10)
	assert_true(a.animator._fl_w > 0.1, "and then plays again")


## The in-game path: real frames, the skeleton runs ActorHitLean itself (no manual modifier mode, no hand-stepped tree). The pose is read in
## `skeleton_updated`, after the modifiers, which is what is skinned and drawn.
func test_the_lean_shows_in_real_frames() -> void:
	await make_world(1)
	var a: CombatActor = spawn(&"en_watchman", Vector3(0.0, 0.05, -4.0))
	await frames(30)
	var rest: Vector3 = _head_offset(a)
	var seen: Array[float] = [0.0]
	a.skeleton.skeleton_updated.connect(func() -> void: seen[0] = maxf(seen[0], (_head_offset(a) - rest).dot(Vector3.RIGHT)))
	var info: HitInfo = hit_info(3.0, 2.0, Enums.BodyPart.TORSO)
	info.direction = a.global_basis * Vector3.RIGHT
	blow(a, info)
	await frames(45)
	assert_true(seen[0] > 0.03, "the head leans to the actor's right in real frames: %.3f m" % seen[0])
