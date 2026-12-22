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
	var up: int = await wait_for(func() -> bool: return a.body == CombatActor.Body.LIVE, _revive_frames())
	await frames(30)
	var stands: float = _pelvis_height(a, 0.05)
	assert_true(up >= 0 and stands > PELVIS_LOW_M, "it gets up again (body %d, pelvis %.2f m)" % [a.body, stands])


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


func _block(at: Vector3, size: Vector3) -> StaticBody3D:
	var block: StaticBody3D = StaticBody3D.new()
	block.collision_layer = Layers.WORLD
	var shape: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = size
	shape.shape = box
	block.add_child(shape)
	root.add_child(block)
	block.global_position = at
	return block


func test_a_corpse_at_a_ledge_is_not_carried_into_the_air() -> void:
	await make_world()
	_block(Vector3(0.0, 0.5, 0.55), Vector3(3.0, 1.0, 3.0))          # a ledge 1 m up that ends 0.95 m in front of the player
	player.global_position = Vector3(0.0, 1.02, 0.0)
	var a: CombatActor = spawn(&"en_shade", Vector3(0.0, 1.02, -0.64))
	await frames(10)
	_kill(a, true)
	await frames(LIE_WITHIN_FRAMES)
	var q: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(a.global_position + Vector3.UP * 0.3, a.global_position + Vector3.DOWN * 0.4, Layers.WORLD)
	print("[CORPSE] ledge: body at %s" % a.global_position)
	assert_true(not a.get_world_3d().direct_space_state.intersect_ray(q).is_empty(), "it has ground under it (at %s)" % a.global_position)


## Frames from down to up again, and a few over.
func _revive_frames() -> int:
	var tun: AmbushTuning = AmbushTuning.load_default()
	return ceili((tun.revive_s + tun.rise_s) * 60.0) + 60


func test_a_revived_burned_while_the_earth_takes_it_lies_on_the_ground() -> void:
	await make_world()
	var tun: AmbushTuning = AmbushTuning.load_default()
	var a: CombatActor = spawn(&"en_revived", Vector3(0.0, 0.05, -4.0))
	await frames(10)
	var rest: float = a.model_root.position.y
	_kill(a, false)
	await wait_for(func() -> bool: return a.body_left_s < tun.rise_sink_s * 0.3, _revive_frames())
	assert_true(a.body == CombatActor.Body.DOWNED and a.model_root.position.y < rest - 0.3, "it is half under (model at %.2f)" % a.model_root.position.y)
	_kill(a, true)
	await frames(90)
	assert_eq(a.body, CombatActor.Body.DEAD)
	assert_true(absf(a.model_root.position.y - rest) < 0.01, "the corpse is on the ground, not in it (model at %.2f)" % a.model_root.position.y)
