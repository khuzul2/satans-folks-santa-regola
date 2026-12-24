extends AiTestBase
## The death ragdoll (architecture.md 6.5): a dead body keeps human limits, never goes into itself, falls the way of the blow, comes to
## rest and sleeps, and is the same for the same seed.

const BODIES: Array[StringName] = [&"en_brigand", &"en_elite_brigand", &"en_villager", &"en_watchman", &"en_penitent", &"en_cross_bearer",
		&"en_zealot", &"en_thrall", &"en_struck", &"en_elite_struck", &"en_straw_man", &"en_sister"]
const REST_FRAMES: int = 390          # RagdollTuning.sleep_after_s and a little over


func _info_of(kind: StringName, a: CombatActor, from: Vector3) -> HitInfo:
	var h: HitInfo = hit_info(9999.0, 50.0, Enums.BodyPart.TORSO)
	h.move_id = &"mv_sword_light_1"
	match kind:
		RagdollTuning.CLUB_HEAD, RagdollTuning.CLUB_BODY, RagdollTuning.CLUB_LEG:
			h.tags = Enums.TAG_BLUNT
			h.move_id = &"mv_club_light_1"
		RagdollTuning.THRUST:
			h.tags = Enums.TAG_PIERCE
			h.move_id = &"mv_pitchfork_light_1"
		RagdollTuning.MISSILE:
			h.tags = Enums.TAG_PIERCE
			h.kind = Enums.MoveKind.SHOT
	if kind == RagdollTuning.CLUB_HEAD:
		h.part = Enums.BodyPart.HEAD
	elif kind == RagdollTuning.CLUB_LEG:
		h.part = Enums.BodyPart.LEG_L
	h.direction = (a.global_position - from).normalized()
	h.point = a.global_position + Vector3.UP * 1.2
	return h


func _kill(a: CombatActor, kind: StringName) -> void:
	var info: HitInfo = _info_of(kind, a, player.global_position)
	var result: HitResult = HitResult.new()
	result.part = info.part
	result.killed = true
	a.health = 0.0
	a.die(info, result)


func _end(pb: PhysicalBone3D) -> Vector3:
	return pb.global_transform * ((pb.get_child(0) as CollisionShape3D).transform.origin * 2.0)


## Flexion (deg, positive the natural way) and sideways bend of a knee or an elbow, against the rest pose.
func _hinge(a: CombatActor, parent: StringName, child: StringName, way: float) -> Vector2:
	var sk: Skeleton3D = a.skeleton
	var pp: PhysicalBone3D = a.ragdoll.body_of(parent)
	var pc: PhysicalBone3D = a.ragdoll.body_of(child)
	var p: Vector3 = (pc.global_position - pp.global_position).normalized()
	var c: Vector3 = (_end(pc) - pc.global_position).normalized()
	var rest: Basis = sk.get_bone_global_rest(sk.find_bone(parent)).basis.orthonormalized()
	var bend: Vector3 = pp.global_transform.basis.orthonormalized() * (rest.inverse() * ActorRagdoll.model_forward(sk)) * way
	bend = (bend - p * bend.dot(p)).normalized()
	var side: Vector3 = p.cross(bend).normalized()
	return Vector2(rad_to_deg(atan2(c.dot(bend), c.dot(p))), rad_to_deg(asin(clampf(c.dot(side), -1.0, 1.0))))


func _check_body(a: CombatActor, tag: String) -> void:
	for s: String in ["l", "r"]:
		var knee: Vector2 = _hinge(a, StringName("thigh_" + s), StringName("calf_" + s), -1.0)
		var elbow: Vector2 = _hinge(a, StringName("upperarm_" + s), StringName("lowerarm_" + s), 1.0)
		for j: Vector2 in [knee, elbow]:
			var bent: float = absf(j.x) + absf(j.y)
			assert_true(bent < 25.0 or (j.x > -12.0 and j.x < 155.0 and absf(j.y) < 25.0), "%s %s knee/elbow flex %.0f side %.0f" % [tag, s, j.x, j.y])
	var head: PhysicalBone3D = a.ragdoll.body_of(&"Head")
	var chest: PhysicalBone3D = a.ragdoll.body_of(&"spine_03")
	var sk: Skeleton3D = a.skeleton
	var rest_rel: Basis = sk.get_bone_global_rest(sk.find_bone(&"spine_03")).basis.orthonormalized().inverse() * sk.get_bone_global_rest(sk.find_bone(&"Head")).basis.orthonormalized()
	var now_rel: Basis = chest.global_transform.basis.orthonormalized().inverse() * head.global_transform.basis.orthonormalized()
	var swing: float = rad_to_deg(((rest_rel.inverse() * now_rel) * Vector3.UP).angle_to(Vector3.UP))
	assert_true(swing < 75.0, "%s neck %.0f deg" % [tag, swing])
	for pb: PhysicalBone3D in a.ragdoll.bones:
		assert_true(pb.global_position.is_finite() and pb.global_position.y > -0.05 and _end(pb).y > -0.08, "%s %s at %s, its end at %s" % [tag, pb.name, pb.global_position, _end(pb)])
	for j: ActorRagdoll.Joint in a.ragdoll.joints:
		var gap: float = (j.parent.global_transform.orthonormalized() * j.anchor).distance_to(j.child.global_position)
		assert_true(gap < 0.05, "%s %s pulled apart by %.3f m" % [tag, j.spec.bone, gap])
	for limb: StringName in [&"lowerarm_l", &"lowerarm_r", &"calf_l", &"calf_r", &"upperarm_l", &"upperarm_r"]:
		for trunk: StringName in [&"pelvis", &"spine_03"]:
			if String(limb).begins_with("upperarm") or (String(limb).begins_with("calf") and trunk == &"pelvis"):
				continue
			var depth: float = -ActorRagdoll.gap(a.ragdoll.body_of(limb), a.ragdoll.body_of(trunk))
			assert_true(depth < 0.05, "%s %s is %.3f m inside %s" % [tag, limb, depth, trunk])


func _asleep(a: CombatActor) -> bool:
	for pb: PhysicalBone3D in a.ragdoll.bones:
		if not PhysicsServer3D.body_get_state(pb.get_rid(), PhysicsServer3D.BODY_STATE_SLEEPING):
			return false
	return true


func _spawn_still(id: StringName, at: Vector3) -> CombatActor:
	var a: CombatActor = spawn(id, at)
	await frames(10)
	return a


func test_every_body_lies_with_human_joints_and_sleeps() -> void:
	await make_world()
	var kinds: Array[StringName] = [RagdollTuning.CLUB_HEAD, RagdollTuning.CLUB_BODY, RagdollTuning.CLUB_LEG, RagdollTuning.CUT,
			RagdollTuning.THRUST, RagdollTuning.MISSILE]
	var bodies: Array[CombatActor] = []
	for i: int in range(BODIES.size()):               # twelve at once, every archetype that falls
		bodies.append(spawn(BODIES[i], Vector3(-6.0 + 2.4 * float(i % 6), 0.05, -4.0 - 3.0 * float(floori(float(i) / 6.0)))))
	await frames(10)
	for i: int in range(bodies.size()):
		_kill(bodies[i], kinds[i % kinds.size()])
		assert_true(bodies[i].ragdoll != null and bodies[i].ragdoll.handing_over(), "%s: the blow is seen first" % BODIES[i])
	await frames(12)
	var kept: Array[int] = []                         # the oldest corpses are cleared away (CombatActor.CORPSE_LIMIT)
	for i: int in range(bodies.size()):
		if is_instance_valid(bodies[i]) and not bodies[i].is_queued_for_deletion():
			kept.append(i)
	assert_eq(kept.size(), mini(bodies.size(), CombatActor.CORPSE_LIMIT))
	for i: int in kept:
		var a: CombatActor = bodies[i]
		assert_false(a.ragdoll.handing_over(), "the bodies have taken over after 0.2 s")
		assert_eq(a.ragdoll.joints.size(), 11)
	await frames(REST_FRAMES)
	for i: int in kept:
		assert_true(_asleep(bodies[i]), "%s sleeps" % BODIES[i])
		_check_body(bodies[i], String(BODIES[i]))


func test_every_archetype_has_sound_joints() -> void:
	await make_world(9)
	for id: StringName in BODIES.slice(0, 4):          # the four the crowd above has cleared away
		var a: CombatActor = await _spawn_still(id, Vector3(0.0, 0.05, -5.0))
		_kill(a, RagdollTuning.CUT)
		await frames(REST_FRAMES)
		assert_true(_asleep(a), "%s sleeps" % id)
		_check_body(a, String(id))
		a.queue_free()
		await frames(2)


func _fall_angle(kind: StringName, turn: float) -> float:
	var a: CombatActor = spawn(&"en_brigand", Vector3(0.0, 0.05, -3.0))
	a.staged = true
	await frames(10)
	a.rotation.y = turn
	await frames(10)
	var feet: Vector3 = a.global_position
	_kill(a, kind)
	await frames(150)
	var fell: Vector3 = a.ragdoll.body_of(&"spine_03").global_position - feet
	var blow_way: Vector3 = feet - player.global_position
	a.queue_free()
	await frames(2)
	return rad_to_deg(Vector2(fell.x, fell.z).angle_to(Vector2(blow_way.x, blow_way.z)))


func test_bodies_fall_the_way_of_the_blow() -> void:
	await make_world(3)
	for turn: float in [PI, 0.0]:                     # facing the player, then showing him the back
		for kind: StringName in [RagdollTuning.CUT, RagdollTuning.CLUB_BODY]:
			var off: float = absf(await _fall_angle(kind, turn))
			assert_true(off < 60.0, "%s turned %.1f: %.0f deg off the blow" % [kind, turn, off])
	var forward: float = absf(await _fall_angle(RagdollTuning.THRUST, 0.0))
	assert_true(forward < 60.0, "run through from behind it goes on its face (%.0f deg)" % forward)


func _die_with(seed_value: int) -> Array:
	await make_world(seed_value)
	var a: CombatActor = spawn(&"en_brigand", Vector3(0.0, 0.05, -3.0))
	a.staged = true
	a.set_physics_process(false)
	await frames(3)
	var other: int = Rng.stream(&"ai_drop").state
	_kill(a, RagdollTuning.CUT)
	assert_eq(Rng.stream(&"ai_drop").state, other, "no other stream is drawn from")
	await frames(20)
	return [a.ragdoll.variation.duplicate(), a.ragdoll.body_of(&"Head").global_position]


func test_the_same_seed_gives_the_same_death() -> void:
	var one: Array = await _die_with(11)
	var two: Array = await _die_with(11)
	var three: Array = await _die_with(12)
	var first: PackedFloat32Array = one[0]
	var again: PackedFloat32Array = two[0]
	var other: PackedFloat32Array = three[0]
	assert_eq(first, again)
	assert_true(first != other, "another seed, another death")
	var a: Vector3 = one[1]
	var b: Vector3 = two[1]
	assert_true(a.distance_to(b) < 0.3, "the head ends up %.2f m apart" % a.distance_to(b))


func _block(at: Vector3, size: Vector3, tilt_deg: float = 0.0) -> void:
	var block: StaticBody3D = StaticBody3D.new()
	block.collision_layer = Layers.WORLD
	var shape: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = size
	shape.shape = box
	block.add_child(shape)
	root.add_child(block)
	block.global_position = at
	block.rotation.x = deg_to_rad(tilt_deg)


func test_against_a_wall_on_a_slope_and_on_steps() -> void:
	await make_world(5)
	_block(Vector3(-4.0, 1.0, -4.0), Vector3(2.0, 2.0, 0.3))                   # a wall behind the first
	_block(Vector3(0.0, 0.3, -4.0), Vector3(2.0, 0.3, 4.0), 14.0)              # a ramp under the second
	for i: int in range(4):                                                    # steps under the third
		_block(Vector3(4.0, 0.09 * float(i + 1), -3.4 - 0.35 * float(i)), Vector3(2.0, 0.18 * float(i + 1), 0.35))
	var spots: Array[Vector3] = [Vector3(-4.0, 0.05, -3.5), Vector3(0.0, 0.9, -3.6), Vector3(4.0, 0.45, -3.75)]
	var bodies: Array[CombatActor] = []
	for at: Vector3 in spots:
		var a: CombatActor = spawn(&"en_brigand", at)
		a.staged = true
		bodies.append(a)
	await frames(20)
	for a: CombatActor in bodies:
		_kill(a, RagdollTuning.CLUB_BODY)
	await frames(REST_FRAMES)
	for a: CombatActor in bodies:
		assert_true(_asleep(a), "it sleeps")
		_check_body(a, "at %s" % a.global_position)
	for pb: PhysicalBone3D in bodies[0].ragdoll.bones:
		assert_true(pb.global_position.z > -4.15, "%s went through the wall (%s)" % [pb.name, pb.global_position])


func test_a_walking_body_carries_its_speed_into_the_fall() -> void:
	await make_world(6)
	var a: CombatActor = spawn(&"en_brigand", Vector3(0.0, 0.05, -9.0), true)
	var moving: int = await wait_for(func() -> bool: return a.horizontal_speed() > 1.0, 600)
	assert_true(moving >= 0, "it comes")
	var heading: Vector3 = a.velocity.normalized()
	var was: Vector3 = a.global_position
	a.health = 0.0
	a.die(null)
	await frames(12)
	var v: Vector3 = a.ragdoll.body_of(&"pelvis").linear_velocity
	assert_true(Vector3(v.x, 0.0, v.z).dot(heading) > 0.3, "it goes on (%.2f m/s)" % v.dot(heading))
	assert_true((a.global_position - was).dot(heading) > 0.05, "the step is finished")


## A woman in a gown to the ankles: her legs stay nearly straight, so the cloth lies along her and does not stand up over folded legs.
func test_a_long_skirt_keeps_its_legs_straight() -> void:
	await make_world(4)
	for kind: StringName in [RagdollTuning.CLUB_HEAD, RagdollTuning.CUT]:
		var a: CombatActor = await _spawn_still(&"en_sister", Vector3(0.0, 0.05, -4.0))
		assert_eq(ActorRagdoll.model_name(a.skeleton), "en_sister")
		_kill(a, kind)
		await frames(REST_FRAMES)
		for s: String in ["l", "r"]:
			var knee: Vector2 = _hinge(a, StringName("thigh_" + s), StringName("calf_" + s), -1.0)
			assert_true(knee.x < 60.0, "%s: knee %s bent %.0f deg" % [kind, s, knee.x])
		var head: Vector3 = a.ragdoll.body_of(&"Head").global_position
		var feet: Vector3 = (_end(a.ragdoll.body_of(&"calf_l")) + _end(a.ragdoll.body_of(&"calf_r"))) * 0.5
		assert_true(Vector2(head.x - feet.x, head.z - feet.z).length() > 1.0, "%s: it lies long, not in a heap" % kind)
		a.queue_free()
		await frames(2)


## No body leans back over bent knees (the limbo): the thigh never goes far behind the line of the trunk while the knee is bent.
func test_no_body_bends_back_over_its_knees() -> void:
	await make_world(3)
	for kind: StringName in [RagdollTuning.CLUB_HEAD, RagdollTuning.CLUB_BODY, RagdollTuning.CUT, RagdollTuning.MISSILE]:
		var a: CombatActor = await _spawn_still(&"en_brigand", Vector3(0.0, 0.05, -3.0))
		_kill(a, kind)
		var worst: float = 0.0
		for i: int in range(90):
			await frames(1)
			var pelvis: PhysicalBone3D = a.ragdoll.body_of(&"pelvis")
			if a.ragdoll.handing_over() or pelvis.global_position.y < 0.35:
				continue
			var sk: Skeleton3D = a.skeleton
			var up: Vector3 = (_end(a.ragdoll.body_of(&"spine_03")) - pelvis.global_position).normalized()
			var rest: Basis = sk.get_bone_global_rest(sk.find_bone(&"pelvis")).basis.orthonormalized()
			var ahead: Vector3 = pelvis.global_transform.basis.orthonormalized() * (rest.inverse() * ActorRagdoll.model_forward(sk))
			ahead = (ahead - up * ahead.dot(up)).normalized()
			for s: String in ["l", "r"]:
				var thigh: PhysicalBone3D = a.ragdoll.body_of(StringName("thigh_" + s))
				var shin: PhysicalBone3D = a.ragdoll.body_of(StringName("calf_" + s))
				var d: Vector3 = (shin.global_position - thigh.global_position).normalized()
				if d.angle_to((_end(shin) - shin.global_position).normalized()) > deg_to_rad(50.0):
					var back: float = rad_to_deg(atan2(-d.dot(ahead), -d.dot(up)))
					worst = maxf(worst, back if back < 90.0 else 0.0)
		assert_true(worst < 30.0, "%s: the hips bent back %.0f deg" % [kind, worst])
		a.queue_free()
		await frames(2)
