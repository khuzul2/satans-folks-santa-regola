extends AiTestBase
## P3-W: every archetype that dies ends LYING: the pelvis of the VISIBLE skeleton comes down near the ground (a ragdoll falls, a death clip
## lays the body down). Godot puts the bone poses back after the modifiers (the ragdoll is one) have run and the skin has them, so the pose
## is read in `skeleton_updated`: `get_bone_global_pose` outside it still says "standing" for a ragdoll that lies.
## The Revived are killed for good (fire); the first death of a Revived (it lies, then rises) and a downed one finished off are checked too.

const ACTORS: Array[StringName] = [&"en_villager", &"en_revived", &"en_elite_revived", &"en_struck", &"en_elite_struck", &"en_straw_man",
		&"en_penitent", &"en_cross_bearer", &"en_zealot", &"en_thrall", &"en_sister", &"en_brigand", &"en_elite_brigand", &"en_watchman",
		&"en_shade", &"en_demon", &"en_wolf_timber"]        # en_dummy is immortal: it leaves no corpse
const LIE_WITHIN_FRAMES: int = 240          # 4 s
const PELVIS_LOW_M: float = 0.5             # standing the pelvis is about 1 m up; a body that lies has it within this of the ground
const HEAD_LOW_M: float = 0.6              # ...and the head too: hips on the floor under an upright chest is a body sunk to the waist, not a corpse
const PELVIS_DROP: float = 0.6              # ...and under this share of its standing height (a wolf stands low)

var _seen: Dictionary[int, float] = {}      # instance id -> world height of the pelvis as last drawn
var _seen_head: Dictionary[int, float] = {}


func _watch(a: CombatActor) -> void:
	var sk: Skeleton3D = a.skeleton
	var i: int = _pelvis_bone(sk)
	var key: int = a.get_instance_id()
	assert_true(i >= 0, "%s has a pelvis bone" % a.actor_id)
	var head: int = sk.find_bone("Head")
	sk.skeleton_updated.connect(func() -> void:
		_seen[key] = (sk.global_transform * sk.get_bone_global_pose(i)).origin.y
		if head >= 0:
			_seen_head[key] = (sk.global_transform * sk.get_bone_global_pose(head)).origin.y)


func _pelvis_bone(sk: Skeleton3D) -> int:
	for n: String in ["pelvis", "hips", "Hips", "spine_01", "Torso", "Body"]:
		var i: int = sk.find_bone(n)
		if i >= 0:
			return i
	return -1


func _pelvis_height(a: CombatActor, ground_y: float) -> float:
	return _seen[a.get_instance_id()] - ground_y if _seen.has(a.get_instance_id()) else 9.0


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
		_watch(a)
		await frames(10)
		var standing: float = _pelvis_height(a, a.global_position.y)
		_kill(a, true)
		var settled: int = await wait_for(func() -> bool: return _pelvis_height(a, 0.05) < minf(PELVIS_LOW_M, standing * PELVIS_DROP), LIE_WITHIN_FRAMES)
		await frames(30)
		var low: float = _pelvis_height(a, 0.05)
		await frames(90)
		var head_up: float = _seen_head[a.get_instance_id()] if _seen_head.has(a.get_instance_id()) else 0.0
		print("[CORPSE] %s head %.2f" % [id, head_up])
		if head_up >= HEAD_LOW_M:
			failures.append("%s: head still %.2f m up" % [id, head_up])
		print("[CORPSE] %s body=%d standing_pelvis=%.2f lying_pelvis=%.2f settled_after=%d frames" % [id, a.body, standing, low, settled])
		if a.body != CombatActor.Body.DEAD or settled < 0 or low >= minf(PELVIS_LOW_M, standing * PELVIS_DROP):
			failures.append("%s: pelvis %.2f m up after 4 s (standing %.2f)" % [id, low, standing])
		a.queue_free()
		await frames(2)
	assert_true(failures.is_empty(), "bodies that do not lie down: %s" % ", ".join(failures))


func test_revived_first_death_lies_then_gets_up() -> void:
	await make_world()
	var a: CombatActor = spawn(&"en_revived", Vector3(0.0, 0.05, -4.0))
	_watch(a)
	await frames(10)
	_kill(a, false)
	assert_eq(a.body, CombatActor.Body.DOWNED)
	await frames(90)
	var low: float = _pelvis_height(a, 0.05)
	assert_true(low < PELVIS_LOW_M, "a downed Revived lies (pelvis %.2f m)" % low)


func test_a_downed_revived_finished_off_does_not_stand_up_again() -> void:
	await make_world()
	var a: CombatActor = spawn(&"en_revived", Vector3(0.0, 0.05, -4.0))
	_watch(a)
	await frames(10)
	_kill(a, false)
	await frames(90)
	_kill(a, true)
	assert_eq(a.body, CombatActor.Body.DEAD)
	var highest: float = 0.0
	for k: int in range(60):
		await frames(1)
		highest = maxf(highest, _pelvis_height(a, 0.05))
	assert_true(highest < PELVIS_LOW_M, "it stays down (pelvis rose to %.2f m)" % highest)
