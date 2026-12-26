extends AiTestBase
## P3-71: a dead body in a long skirt is told where the ground and its legs are, so that its shaders let the cloth sag
## (SkirtSettle, shaders/inc/skirt_settle). The living and the bodies without such a skirt never are.

const SKIRTED_VARIANT: int = 3          # en_villager_b
const FALLEN_FRAMES: int = 240


## The first villager variant whose body is in RagdollTuning.long_skirt_models, or not in it.
func _villager(skirted: bool, at: Vector3) -> CombatActor:
	for v: int in range(8):
		var a: CombatActor = YardFights.spawn_one(arena, &"en_villager", at, player.global_position, v)
		await frames(2)
		if RagdollTuning.load_default().long_skirt_models.has(ActorRagdoll.model_name(a.skeleton)) == skirted:
			a.staged = true
			await frames(10)
			return a
		a.queue_free()
		await frames(2)
	assert_true(false, "no villager with skirted %s" % skirted)
	return null


func _kill(a: CombatActor) -> void:
	var info: HitInfo = hit_info(9999.0, 50.0, Enums.BodyPart.TORSO)
	info.move_id = &"mv_sword_light_1"
	info.direction = (a.global_position - player.global_position).normalized()
	info.point = a.global_position + Vector3.UP * 1.2
	var result: HitResult = HitResult.new()
	result.part = info.part
	result.killed = true
	a.health = 0.0
	a.die(info, result)


func _settle_of(a: CombatActor) -> SkirtSettle:
	return a.get_node_or_null(NodePath(SkirtSettle.NODE_NAME)) as SkirtSettle


func _mesh_of(a: CombatActor) -> MeshInstance3D:
	for node: Node in a.skeleton.find_children("*", "MeshInstance3D", true, false):
		if (node as MeshInstance3D).skin != null:
			return node as MeshInstance3D
	return null


## The w of settle_hip on the body: 0 when it was never set.
func _amount(a: CombatActor) -> float:
	var v: Variant = _mesh_of(a).get_instance_shader_parameter(SkirtSettle.HIP)
	if v == null:
		return 0.0
	var hip: Vector4 = v
	return hip.w


func _assert_settled(a: CombatActor, floor_y: float, tag: String) -> void:
	assert_true(is_equal_approx(_amount(a), 1.0), "%s: amount %.2f" % [tag, _amount(a)])
	var mi: MeshInstance3D = _mesh_of(a)
	var plane: Vector4 = mi.get_instance_shader_parameter(SkirtSettle.PLANE)
	var hip: Vector4 = mi.get_instance_shader_parameter(SkirtSettle.HIP)
	var leg: Vector4 = mi.get_instance_shader_parameter(SkirtSettle.LEG)
	var up: Vector3 = Vector3(plane.x, plane.y, plane.z)
	var along: Vector3 = Vector3(leg.x, leg.y, leg.z)
	assert_true(absf(up.length() - 1.0) < 0.001 and absf(along.length() - 1.0) < 0.001, "%s: unit vectors" % tag)
	assert_true(absf(up.dot(along)) < 0.01, "%s: the legs' line lies along the ground" % tag)
	assert_true(absf(plane.w / up.y - floor_y) < 0.1, "%s: the ground at %.2f, floor at %.2f" % [tag, plane.w / up.y, floor_y])
	var high: float = up.dot(Vector3(hip.x, hip.y, hip.z)) - plane.w
	assert_true(high > 0.0 and high < 0.6, "%s: hips %.2f over it" % [tag, high])
	assert_true(mi.extra_cull_margin >= RagdollTuning.load_default().settle_cull_margin_m - 0.001, "%s: culling" % tag)


func test_a_skirted_body_settles_after_its_fall_and_follows_it() -> void:
	await make_world()
	var a: CombatActor = await _villager(true, Vector3(0.0, 0.05, -3.0))
	var floor_y: float = a.global_position.y - 0.05
	await frames(30)
	assert_true(_settle_of(a) == null and _amount(a) == 0.0, "the living are left alone")
	_kill(a)
	await frames(2)
	assert_true(_settle_of(a) != null)
	assert_eq(_amount(a), 0.0, "still standing: nothing yet")
	await frames(FALLEN_FRAMES)
	_assert_settled(a, floor_y, "fallen")
	await frames(240)                                   # asleep by now
	_assert_settled(a, floor_y, "asleep")
	var before: Vector4 = _mesh_of(a).get_instance_shader_parameter(SkirtSettle.HIP)
	for pb: PhysicalBone3D in a.ragdoll.bones:          # carried 1 m aside
		var at: Transform3D = PhysicsServer3D.body_get_state(pb.get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM)
		at.origin.x += 1.0
		PhysicsServer3D.body_set_state(pb.get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, at)
	await frames(10)
	var after: Vector4 = _mesh_of(a).get_instance_shader_parameter(SkirtSettle.HIP)
	assert_true(absf(after.x - before.x - 1.0) < 0.1, "it follows: %.2f to %.2f" % [before.x, after.x])


func test_an_unskirted_body_never_settles() -> void:
	await make_world()
	var a: CombatActor = await _villager(false, Vector3(0.0, 0.05, -3.0))
	_kill(a)
	await frames(FALLEN_FRAMES)
	assert_true(_settle_of(a) == null)
	assert_eq(_amount(a), 0.0)


func test_a_corpse_laid_out_again_is_settled_at_once() -> void:
	await make_world()
	var a: CombatActor = await _villager(true, Vector3(0.0, 0.05, -3.0))
	var floor_y: float = a.global_position.y - 0.05
	a.lie_dead()
	await frames(3)
	_assert_settled(a, floor_y, "laid out")
	var b: CombatActor = await _villager(false, Vector3(2.0, 0.05, -3.0))
	b.lie_dead()
	await frames(3)
	assert_true(_settle_of(b) == null and _amount(b) == 0.0)


func test_on_a_slope_the_plane_is_the_slope() -> void:
	await make_world()
	var tilt: float = deg_to_rad(15.0)
	var ramp: StaticBody3D = StaticBody3D.new()
	ramp.collision_layer = Layers.WORLD
	var shape: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = Vector3(5.0, 0.4, 5.0)
	shape.shape = box
	ramp.add_child(shape)
	root.add_child(ramp)
	ramp.global_position = Vector3(0.0, 5.0, -3.0)
	ramp.rotation.x = tilt
	var a: CombatActor = await _villager(true, Vector3(0.0, 0.05, -3.0))
	a.set_physics_process(false)
	a.velocity = Vector3.ZERO
	a.global_position = Vector3(0.0, 5.3, -3.0)          # it has walked off while it stood
	a.lie_dead()
	await frames(3)
	var plane: Vector4 = _mesh_of(a).get_instance_shader_parameter(SkirtSettle.PLANE)
	var up: Vector3 = Vector3(plane.x, plane.y, plane.z)
	assert_true(up.angle_to(ramp.global_transform.basis.y) < 0.02, "plane %s" % up)
