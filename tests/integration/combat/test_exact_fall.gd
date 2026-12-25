extends AiTestBase
## Exact cuts meet the death ragdoll (architecture.md 6.5): a limb broken by a club hangs and bends at its break, a parted
## body and a severed limb keep it, and no body killed with the cuts on has a joint a person could not have.

const BODIES: Array[StringName] = [&"en_brigand", &"en_elite_brigand", &"en_villager", &"en_watchman", &"en_penitent",
		&"en_cross_bearer", &"en_zealot", &"en_thrall", &"en_struck", &"en_elite_struck", &"en_sister"]

var _was_enabled: bool = false
var _was_wait: int = 0


func before_each() -> void:
	_was_enabled = ExactCuts.enabled
	_was_wait = ExactCuts.tuning().wait_ticks_max
	ExactCuts.tuning().wait_ticks_max = 100000
	ExactCuts.enabled = true


func after_each() -> void:
	ExactCuts.enabled = _was_enabled
	ExactCuts.tuning().wait_ticks_max = _was_wait
	DismemberGuard.clear()
	if tree != null:
		var holder: Node = tree.current_scene if tree.current_scene != null else tree.root
		var pile: Node = holder.get_node_or_null(ExactPile.NAME)
		if pile != null:
			pile.free()
	super.after_each()


func _still(id: StringName, at: Vector3) -> CombatActor:
	var a: CombatActor = spawn(id, at)
	a.staged = true
	await frames(10)
	return a


func _die(a: CombatActor) -> void:
	var info: HitInfo = hit_info(9999.0, 50.0, Enums.BodyPart.TORSO, Enums.MoveKind.HEAVY)
	info.move_id = &"mv_sword_light_1"
	info.direction = (a.global_position - player.global_position).normalized()
	info.point = a.global_position + Vector3.UP * 1.2
	var result: HitResult = HitResult.new()
	result.part = info.part
	result.killed = true
	a.health = 0.0
	a.die(info, result)


## Breaks a limb as a club's blow does, halfway along the segment.
func _break(a: CombatActor, segment: int) -> ExactBrokenLimb:
	var e: ExactBody = ExactBody.of(a)
	var src: MeshSlicer.Source = MeshSlicer.read(e._body.mesh as ArrayMesh)
	var map: SegmentMap = e._cutter.segment_map()
	var from_bone: String = ExactBody.BONE_OF[segment][0]
	var bone: int = a.skeleton.find_bone(from_bone)
	var bind: int = -1
	for i: int in range(map.bind_names.size()):
		if map.bind_names[i] == from_bone:
			bind = i
	var line: PackedVector3Array = ExactBody.bone_line(a.skeleton, segment)
	var middle: Vector3 = (a.skeleton.get_bone_global_pose(bone) * map.bind_pose(bind)).affine_inverse() * line[0].lerp(line[1], 0.5)
	var made: MeshSlicer.Source = e._break(src, segment, middle, Vector3(0.0, 0.0, -1.0))
	assert_true(e.broken.size() > 0 and e.broken[e.broken.size() - 1].bone == bone, "broken")
	e._wear(made)
	return e.broken[e.broken.size() - 1]


func _end(pb: PhysicalBone3D) -> Vector3:
	return pb.global_transform * ((pb.get_child(0) as CollisionShape3D).transform.origin * 2.0)


## Knees and elbows bend only their own way and no joint has come apart (the breaks bend the skin, never a joint). `rag`
## may be half a body: what it lacks is not looked at.
func _sound(rag: ActorRagdoll, sk: Skeleton3D, tag: String, broken: Array[StringName] = []) -> void:
	for pb: PhysicalBone3D in rag.bones:
		assert_true(pb.global_position.is_finite() and pb.global_position.y > -0.08, "%s %s at %s" % [tag, pb.name, pb.global_position])
	for j: ActorRagdoll.Joint in rag.joints:
		assert_true(rag.bones.has(j.parent) and rag.bones.has(j.child), "%s: the joint of %s has both its bodies" % [tag, j.spec.bone])
		var gap: float = (j.parent.global_transform.orthonormalized() * j.anchor).distance_to(j.child.global_position)
		assert_true(gap < 0.05, "%s %s pulled apart by %.3f m" % [tag, j.spec.bone, gap])
		var label: String = j.spec.bone
		if not j.spec.hinge or broken.has(j.spec.parent):          # the end of a broken bone is its break, not this joint
			continue
		var p: Vector3 = (j.child.global_position - j.parent.global_position).normalized()
		var c: Vector3
		if j.child.has_meta(&"capsule_to"):
			continue
		c = (_end(j.child) - j.child.global_position).normalized()
		var rest: Basis = sk.get_bone_global_rest(sk.find_bone(j.spec.parent)).basis.orthonormalized()
		var bend: Vector3 = j.parent.global_transform.basis.orthonormalized() * (rest.inverse() * ActorRagdoll.model_forward(sk)) \
				* (-1.0 if label.begins_with("calf") else 1.0)
		bend = (bend - p * bend.dot(p)).normalized()
		var flex: float = rad_to_deg(atan2(c.dot(bend), c.dot(p)))
		var side: float = rad_to_deg(asin(clampf(c.dot(p.cross(bend).normalized()), -1.0, 1.0)))
		assert_true(absf(flex) + absf(side) < 25.0 or (flex > -12.0 and flex < 155.0 and absf(side) < 25.0),
				"%s %s flex %.0f side %.0f" % [tag, label, flex, side])


func test_a_broken_limb_hangs_and_bends_at_its_break() -> void:
	await make_world(3)
	var a: CombatActor = await _still(&"en_brigand", Vector3(0.0, 0.05, -3.0))
	var arm: ExactBrokenLimb = _break(a, DismemberRules.ARM_UP_L)
	_break(a, DismemberRules.LEG_LO_R)
	var drawn: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]           # elbow and wrist as the skin has them
	var forearm: int = a.skeleton.find_bone(&"lowerarm_l")
	var hand: int = a.skeleton.find_bone(&"hand_l")
	a.skeleton.skeleton_updated.connect(func() -> void:
		drawn[0] = a.skeleton.global_transform * a.skeleton.get_bone_global_pose(forearm).origin
		drawn[1] = a.skeleton.global_transform * a.skeleton.get_bone_global_pose(hand).origin)
	_die(a)
	await frames(20)
	var rag: ActorRagdoll = a.ragdoll
	for j: ActorRagdoll.Joint in rag.joints:
		var hurt: bool = j.spec.bone == &"upperarm_l" or j.spec.bone == &"lowerarm_l" or j.spec.bone == &"calf_r"
		assert_eq(j.limp, hurt, "%s limp" % j.spec.bone)
		if hurt:
			assert_eq(j.strength, j.spec.slack_nm, "%s holds nothing" % j.spec.bone)
			assert_eq(j.fold, 0.0, "%s is not folded" % j.spec.bone)
	for bone: StringName in [&"upperarm_l", &"calf_r"]:
		assert_eq(rag.body_of(bone).get_child_count(), 2, "%s: in two pieces that meet at the break" % bone)
	var lower: PhysicalBone3D = rag.body_of(&"lowerarm_l")
	for i: int in range(3):
		await frames(30)
		var ends: PackedVector3Array = ActorRagdoll._capsule_ends(lower)
		var from: Vector3 = ends[0]
		var to: Vector3 = ends[1]
		var off: float = from.distance_to(drawn[0])
		assert_true(off < 0.09, "the forearm collides where it is drawn: elbow %.3f m off" % off)
		assert_true(to.distance_to(drawn[1]) < 0.12, "and its end: %.3f m off" % to.distance_to(drawn[1]))
		assert_true(drawn[0].distance_to(lower.global_position) > 0.03, "the elbow is drawn past the break, not at its joint")
	assert_true(arm.get_index() == a.skeleton.get_child_count() - 1 or a.skeleton.get_child(a.skeleton.get_child_count() - 1) is ExactBrokenLimb,
			"the break is applied after the ragdoll")
	await frames(330)
	_sound(rag, a.skeleton, "broken", [&"upperarm_l", &"calf_r"])
	assert_true(drawn[0].y > -0.08 and drawn[1].y > -0.1, "the broken arm lies on the floor: %.2f %.2f" % [drawn[0].y, drawn[1].y])


func test_no_joint_is_impossible_with_the_cuts_on() -> void:
	await make_world(9)
	for i: int in range(BODIES.size()):
		var a: CombatActor = await _still(BODIES[i], Vector3(-1.0 + 0.5 * float(i % 3), 0.05, -4.0))     # on one spot: they pile up
		if i % 2 == 0:
			_break(a, DismemberRules.ARM_LO_R if i % 4 == 0 else DismemberRules.LEG_UP_L)
		_die(a)
		await frames(240)
		assert_true(a.ragdoll != null, "%s falls" % BODIES[i])
		var broken: Array[StringName] = []
		for limb: ExactBrokenLimb in a.ragdoll.breaks:
			broken.append(StringName(a.skeleton.get_bone_name(limb.bone)))
		_sound(a.ragdoll, a.skeleton, String(BODIES[i]), broken)


## A thigh broken by the club: the shin hangs past the break, away from its own joint, and the ground levers at it. These
## falls, one at a time on bare ground, pulled the knee apart by 0.05 to 0.13 m. Every tick is looked at, not only the end.
func test_the_knee_of_a_broken_thigh_holds_through_the_fall() -> void:
	for id: StringName in [&"en_sister", &"en_thrall", &"en_brigand"]:
		for turn: int in [0, 1, 2, 3, 4, 8]:
			after_each()
			before_each()
			await make_world(9)
			seed(turn)                                  # (the falls vary by chance)
			var a: CombatActor = await _still(id, Vector3(-1.0 + 0.3 * float(turn), 0.05, -4.0 + 0.1 * float(turn)))
			a.rotation.y += 0.63 * float(turn)
			await frames(5)
			_break(a, DismemberRules.LEG_UP_L)
			_die(a)
			var peak: float = 0.0
			for f: int in range(150):
				await frames(1)
				if a.ragdoll == null:
					continue
				for j: ActorRagdoll.Joint in a.ragdoll.joints:
					if j.limp:
						peak = maxf(peak, (j.parent.global_transform.orthonormalized() * j.anchor).distance_to(j.child.global_position))
			assert_true(a.ragdoll != null and a.ragdoll.breaks.size() == 1, "%s falls with its break" % id)
			assert_true(peak < 0.05, "%s turned %.2f: pulled apart by %.3f m" % [id, 0.63 * float(turn), peak])


## Parts `a` at the trunk as a killing blow in Ire does; the holder of the upper half, or null.
func _part(a: CombatActor) -> Node3D:
	var e: ExactBody = ExactBody.of(a)
	var line: PackedVector3Array = ExactBody.bone_line(a.skeleton, DismemberRules.TORSO)
	var at: Vector3 = a.skeleton.global_transform * line[0].lerp(line[1], 0.3)
	var blow: BladePlane.Blow = BladePlane.Blow.new()
	blow.wound = ExactCuts.tuning().class_for(&"wpn_sword", Enums.TAG_SLASH)
	blow.may_sever = true
	blow.eye = player.camera.global_position
	blow.plane = Plane(Vector3.UP, at)
	blow.along = Vector3.RIGHT
	blow.contact = at
	blow.drawn = [PackedVector3Array([at - blow.along * 0.3, at + blow.along * 0.3])]
	var info: HitInfo = hit_info(42.0, 50.0, Enums.BodyPart.TORSO, Enums.MoveKind.HEAVY, Enums.TAG_SLASH, true)
	info.direction = Vector3(0.9, 0.0, -0.4).normalized()
	var result: HitResult = HitResult.new()
	result.outcome = Enums.HitOutcome.HIT
	result.part = Enums.BodyPart.TORSO
	result.killed = true
	result.damage_dealt = 40.0
	_die(a)
	assert_true(e.on_hit(blow, info, result), "hit")
	e.flush()
	return e.last_piece


func test_a_parted_body_falls_in_two_sound_halves() -> void:
	await make_world(4)
	for id: StringName in [&"en_brigand", &"en_sister"]:             # the sister: a skirt to the ankles, legs that barely fold
		var a: CombatActor = await _still(id, Vector3(0.0, 0.05, -2.5))
		_break(a, DismemberRules.ARM_UP_L)
		var piece: Node3D = _part(a)
		assert_not_null(piece, "%s: parted" % id)
		if piece == null:
			continue
		var upper: ActorRagdoll = piece.get_meta(&"ragdoll")
		assert_true(a.ragdoll.simulating and upper.simulating, "%s: both halves fall from the same moment" % id)
		assert_eq(upper.breaks.size(), 1, "%s: the upper half keeps its broken arm" % id)
		var mesh: MeshInstance3D = piece.get_meta(&"mesh")
		var rig: Skeleton3D = mesh.get_parent() as Skeleton3D
		assert_true(upper.breaks.size() == 1 and upper.breaks[0].get_parent() == rig, "%s: on its own skeleton" % id)
		assert_eq(upper.body_of(&"upperarm_l").get_child_count(), 2)
		for pb: PhysicalBone3D in upper.bones:
			for other: PhysicalBone3D in a.ragdoll.bones:
				assert_eq(pb.collision_layer & other.collision_mask & ~(ExactPile.LAYER), 0, "%s: the halves meet on the pile's layer only" % id)
		await frames(360)
		_sound(a.ragdoll, a.skeleton, "%s lower" % id, [&"upperarm_l"])
		_sound(upper, rig, "%s upper" % id, [&"upperarm_l"])
		var top: PhysicalBone3D = a.ragdoll.body_of(&"spine_03")
		if top == null:
			top = a.ragdoll.body_of(&"spine_01") if a.ragdoll.body_of(&"spine_01") != null else a.ragdoll.body_of(&"pelvis")
		assert_true(_end(top).y < 0.6, "%s: the lower half does not stand on: %.2f m" % [id, _end(top).y])
		a.queue_free()
		await frames(3)


func test_a_severed_broken_limb_keeps_its_break() -> void:
	await make_world(5)
	var a: CombatActor = await _still(&"en_brigand", Vector3(0.0, 0.05, -2.5))
	_break(a, DismemberRules.ARM_UP_L)
	var e: ExactBody = ExactBody.of(a)
	var piece: SeveredLimb = null
	var line: PackedVector3Array = ExactBody.bone_line(a.skeleton, DismemberRules.ARM_UP_L)
	var at: Vector3 = a.skeleton.global_transform * line[0].lerp(line[1], 0.15)
	var blow: BladePlane.Blow = BladePlane.Blow.new()
	blow.wound = ExactCuts.tuning().class_for(&"wpn_sword", Enums.TAG_SLASH)
	blow.may_sever = true
	blow.eye = player.camera.global_position
	blow.plane = Plane((a.skeleton.global_transform.basis * (line[1] - line[0])).normalized(), at)
	blow.along = Vector3.UP
	blow.contact = at
	blow.drawn = [PackedVector3Array([at - Vector3(0.0, 0.2, 0.0), at + Vector3(0.0, 0.2, 0.0)])]
	var info: HitInfo = hit_info(42.0, 50.0, Enums.BodyPart.ARM_L, Enums.MoveKind.HEAVY, Enums.TAG_SLASH, true)
	var result: HitResult = HitResult.new()
	result.outcome = Enums.HitOutcome.HIT
	result.part = Enums.BodyPart.ARM_L
	result.killed = true
	result.wants_sever = true
	result.damage_dealt = 40.0
	assert_true(e.on_hit(blow, info, result))
	e.flush()
	piece = e.last_piece as SeveredLimb
	assert_not_null(piece, "cut off")
	if piece == null:
		return
	var held: int = 0
	for child: Node in piece.mesh_instance().get_parent().get_children():
		held += 1 if child is ExactBrokenLimb else 0
	assert_eq(held, 1, "the arm on the floor is still broken")


## A club's blow is worked out off the main thread, so its break can be shown after the body has started to fall.
func test_a_break_shown_after_the_death_still_hangs() -> void:
	await make_world(7)
	var a: CombatActor = await _still(&"en_brigand", Vector3(0.0, 0.05, -2.5))
	_die(a)
	await frames(20)
	assert_true(a.ragdoll.simulating)
	_break(a, DismemberRules.ARM_UP_L)
	assert_eq(a.ragdoll.breaks.size(), 1)
	assert_eq(a.ragdoll.body_of(&"upperarm_l").get_child_count(), 2)
	for j: ActorRagdoll.Joint in a.ragdoll.joints:
		if j.spec.bone == &"upperarm_l" or j.spec.bone == &"lowerarm_l":
			assert_true(j.limp and j.fold == 0.0, "%s limp" % j.spec.bone)
	await frames(360)
	_sound(a.ragdoll, a.skeleton, "late break", [&"upperarm_l"])
