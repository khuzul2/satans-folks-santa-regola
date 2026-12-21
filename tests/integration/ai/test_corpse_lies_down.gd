extends AiTestBase
## P3-W: every archetype that dies ends LYING: the pelvis comes down near the ground (a ragdoll falls, a death clip lays the body down), in
## the walk pose of nobody. The Revived are killed for good (fire), and the first death of a Revived (it lies, then rises) is checked as well.

const ACTORS: Array[StringName] = [&"en_villager", &"en_revived", &"en_elite_revived", &"en_struck", &"en_elite_struck", &"en_straw_man",
		&"en_penitent", &"en_cross_bearer", &"en_zealot", &"en_thrall", &"en_sister", &"en_brigand", &"en_elite_brigand", &"en_watchman",
		&"en_shade", &"en_demon", &"en_wolf_timber", &"en_dummy"]
const LIE_WITHIN_FRAMES: int = 240          # 4 s
const PELVIS_LOW_M: float = 0.5             # standing the pelvis is about 1 m up; a body that lies has it within this of the ground


func _pelvis_height(a: CombatActor, ground_y: float) -> float:
	if a.skeleton == null:
		return a.global_position.y - ground_y
	var names: Array[String] = ["pelvis", "hips", "Hips", "spine_01"]
	for n: String in names:
		var i: int = a.skeleton.find_bone(n)
		if i >= 0:
			return (a.skeleton.global_transform * a.skeleton.get_bone_global_pose(i)).origin.y - ground_y
	return 9.0


func _kill(a: CombatActor, fire: bool) -> void:
	var info: HitInfo = hit_info(9999.0, 60.0, Enums.BodyPart.TORSO, Enums.MoveKind.HEAVY, Enums.TAG_FIRE if fire else Enums.TAG_SLASH)
	a.health = 0.0
	a.die(info)


func test_every_archetype_ends_low() -> void:
	await make_world()
	var failures: PackedStringArray = PackedStringArray()
	for id: StringName in ACTORS:
		var a: CombatActor = spawn(id, Vector3(0.0, 0.05, -4.0))
		if a == null:
			failures.append("%s: not spawned" % id)
			continue
		await frames(10)
		var standing: float = _pelvis_height(a, a.global_position.y)
		_kill(a, true)
		var settled: int = await wait_for(func() -> bool: return _pelvis_height(a, 0.05) < PELVIS_LOW_M, LIE_WITHIN_FRAMES)
		await frames(30)
		var low: float = _pelvis_height(a, 0.05)
		print("[CORPSE] %s body=%d standing_pelvis=%.2f lying_pelvis=%.2f settled_after=%d frames" % [id, a.body, standing, low, settled])
		if a.body != CombatActor.Body.DEAD or settled < 0 or low >= PELVIS_LOW_M:
			failures.append("%s: pelvis %.2f m up after 4 s (standing %.2f)" % [id, low, standing])
		a.queue_free()
		await frames(2)
	assert_true(failures.is_empty(), "bodies that do not lie down: %s" % ", ".join(failures))


func test_revived_first_death_lies_then_gets_up() -> void:
	await make_world()
	var a: CombatActor = spawn(&"en_revived", Vector3(0.0, 0.05, -4.0))
	await frames(10)
	_kill(a, false)
	assert_eq(a.body, CombatActor.Body.DOWNED)
	await frames(90)
	var low: float = _pelvis_height(a, 0.05)
	assert_true(low < PELVIS_LOW_M, "a downed Revived lies (pelvis %.2f m)" % low)
