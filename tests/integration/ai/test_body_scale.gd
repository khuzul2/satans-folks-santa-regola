extends AiTestBase
## P3-N: no physics body or hit zone of any enemy ever has a non-uniform global scale (Jolt refuses it and logs an error on every
## physics step): every variant of every actor, through its rise, a hit and its death.

const ACTORS: Array[StringName] = [&"en_revived", &"en_struck", &"en_elite_revived", &"en_elite_struck", &"en_straw_man", &"en_penitent",
		&"en_cross_bearer", &"en_villager", &"en_zealot", &"en_thrall", &"en_sister", &"en_brigand", &"en_elite_brigand", &"en_watchman",
		&"en_shade", &"en_demon", &"en_wolf", &"en_fodder_proto", &"en_elite_proto"]
const TOLERANCE: float = 0.001


func _worst_skew(a: CombatActor) -> float:
	var worst: float = 0.0
	var stack: Array[Node] = [a]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c: Node in n.get_children():
			stack.append(c)
		if n is CollisionObject3D:
			var b: Basis = (n as Node3D).global_transform.basis
			var sx: float = b.x.length()
			var sy: float = b.y.length()
			var sz: float = b.z.length()
			worst = maxf(worst, maxf(absf(sx - sy), maxf(absf(sy - sz), absf(sx - sz))))
	return worst


func _variants_of(a: CombatActor) -> int:
	var forged: Array[PackedScene] = a._forged_bodies()
	return maxi(1, forged.size() if not forged.is_empty() else a.archetype.models.size())


func test_every_variant_keeps_uniform_body_scale_through_rise_hit_and_death() -> void:
	await make_world(91)
	var bad: Array[String] = []
	for id: StringName in ACTORS:
		var probe: CombatActor = spawn(id, Vector3(30.0, 0.05, 30.0))
		if probe == null:
			continue
		var n: int = _variants_of(probe)
		probe.queue_free()
		for v: int in range(n):
			var a: CombatActor = EnemySpawner.spawn(arena, id, Vector3(0.0, 0.05, -6.0), false, player.global_position, v)
			a.begin_rise(1.2, true, 0.0)
			var worst: float = 0.0
			for i: int in range(90):
				await tree.physics_frame
				worst = maxf(worst, _worst_skew(a))
			var info: HitInfo = hit_info(5.0, 20.0, Enums.BodyPart.TORSO)
			blow(a, info)
			for i: int in range(40):
				await tree.physics_frame
				worst = maxf(worst, _worst_skew(a))
			a.die(null)
			for i: int in range(60):
				await tree.physics_frame
				if is_instance_valid(a):
					worst = maxf(worst, _worst_skew(a))
			if worst > TOLERANCE:
				bad.append("%s v%d skew %.4f" % [id, v, worst])
			if is_instance_valid(a):
				a.queue_free()
	assert_true(bad.is_empty(), "non-uniform body scale: %s" % str(bad))
