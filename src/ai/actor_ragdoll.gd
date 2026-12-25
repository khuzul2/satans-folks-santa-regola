class_name ActorRagdoll
extends RefCounted
## Death into a ragdoll (M2-08, architecture.md 6.5): PhysicalBone3D capsules on the main bones of the 65-bone library rig under a
## PhysicalBoneSimulator3D, built when the actor dies. A live actor pays only for a note of where those bones are each tick (Recorder: no
## allocation, its plan and bone indices kept). The killing blow is seen first: the animation and
## the hit reaction run on for RagdollFall.handover_s, then the bodies take over from the pose that is seen, with the speed each part had,
## and the push of the blow. The joints are made on the PhysicsServer3D from the REST pose (PhysicalBone3D's own take the pose at death
## as zero), so a knee only bends the way a knee does. Muscles (joint motors) give way over a fraction of a second.

class Spec:
	var bone: String
	var child: String
	var radius: float
	var mass: float

	func _init(b: String, c: String, r: float, m: float) -> void:
		bone = b
		child = c
		radius = r
		mass = m


## The pose of the ragdoll's bones at one physics tick, in the world (see `sample`).
class Sample:
	var bones: Array[Transform3D] = []
	var tick: int = -1000          # never taken: too old to count


## The last two poses of a living body, so that its death can carry its motion on. The bones are looked up once and the two samples are
## written over and over: nothing is allocated from tick to tick.
class Recorder extends RefCounted:
	var _skeleton: Skeleton3D
	var _ids: PackedInt32Array
	var _older: Sample
	var _newer: Sample

	func _init(skeleton: Skeleton3D) -> void:
		_skeleton = skeleton
		_ids = ActorRagdoll.bone_ids(skeleton)
		_older = Sample.new()
		_newer = Sample.new()

	func record() -> void:
		var spare: Sample = _older
		_older = _newer
		_newer = spare
		ActorRagdoll.read(_skeleton, _ids, _newer)

	## Oldest first.
	func history() -> Array[Sample]:
		var out: Array[Sample] = [_older, _newer]
		return out


## One joint that was made.
class Joint:
	var rid: RID
	var spec: RagdollJoint
	var strength: float
	var seconds: float
	var parent: PhysicalBone3D
	var child: PhysicalBone3D
	var anchor: Vector3                    # the joint in the parent body's frame
	var fold: float = 0.0                  # rad/s it is turned into its bend with while the fall folds the legs (0: not)
	var limp: bool = false                 # of a broken limb: it holds nothing and is not folded


## The part past a broken limb's break (trial "exact cuts"). It is drawn turned about the break as the STRUCK bone lies, so
## where it lies in its own body's space changes as the loose joint between them moves: its capsule is laid again.
class Hung:
	var limb: ExactBrokenLimb
	var struck: PhysicalBone3D
	var body: PhysicalBone3D
	var tail: Vector3               # the far end, in the hanging bone's space


## Runs under the simulator: waits out the hand-over, starts the bodies, gives the push in slices, lets the muscles give way and the body
## come to rest. It frees the joints with the ragdoll.
class Driver extends Node:
	var rag: ActorRagdoll
	var t: float = 0.0

	func _physics_process(delta: float) -> void:
		if not rag._tick(delta):
			set_physics_process(false)

	func _exit_tree() -> void:
		rag._free_joints()


const SELF_BIT_FIRST: int = 8          # physics layers 9 to 24: a body's parts collide with each other, never with another body's
const SELF_BITS: int = 16
const HZ: float = 60.0
const LAY_AGAIN_M: float = 0.012        # a hanging part's capsule is laid again when an end of it has moved this far
const WALL_UP: float = 0.6              # a surface whose normal rises less than this is a wall

static var _next_bit: int = 0
static var _plan: Array[Spec] = []

var bones: Array[PhysicalBone3D] = []
var simulator: PhysicalBoneSimulator3D
var active: bool = false
var simulating: bool = false            # false while the hit reaction still plays
var joints: Array[Joint] = []
var blow: RagdollBlow
var fall: RagdollFall
var breaks: Array[ExactBrokenLimb] = []  # limbs broken before death (trial "exact cuts"); set before `start`
var on_simulating: Callable               # called when the bodies and joints are live (trial "exact cuts"); set before `start`
var variation: PackedFloat32Array = PackedFloat32Array()   # the seeded draws of this death
var tuning: RagdollTuning

var _by: Dictionary[StringName, PhysicalBone3D] = {}
var _skeleton: Skeleton3D
var _driver: Driver
var _samples: Array[Sample] = []
var _pushes: Dictionary[PhysicalBone3D, Vector3] = {}
var _offsets: Dictionary[PhysicalBone3D, Vector3] = {}
var _side_way: float = 1.0              # +1 goes down over its right side, -1 over its left
var _topple: Vector3 = Vector3.ZERO     # the whole second push
var _toppled: float = 0.0
var _topple_at_s: float = 0.0
var _apart: Array[Array] = []           # pairs [a, b] that start inside each other
var _through: Array[PhysicalBone3D] = []    # parts that the animation left behind a wall
var _skirted: bool = false              # a body with a skirt to the ankles: its legs stay nearly straight (RagdollTuning)
var _given: float = 0.0
var _rest_t: float = 0.0                # the clock of settling and sleeping: it does not run past settle_after_s while the body still falls
var _damped: float = 0.0                # how far the settling damping has been turned up (0..1)
var _wait_s: float = 0.0
var _on_release: Callable
var _topple_share: float = 1.0          # of the going-over: less for what is left of a body cut in two
var _piece_push: Vector3 = Vector3.ZERO  # a cut-off upper half: its whole push (see `start_piece`)
var _piece: bool = false
var _hung: Array[Hung] = []


static func plan() -> Array[Spec]:
	if not _plan.is_empty():
		return _plan
	_plan = [
		Spec.new("pelvis", "spine_01", 0.15, 9.0),
		Spec.new("spine_01", "spine_03", 0.16, 8.0),
		Spec.new("spine_03", "neck_01", 0.17, 8.0),
		Spec.new("Head", "", 0.12, 4.0),
		Spec.new("upperarm_l", "lowerarm_l", 0.055, 2.0),
		Spec.new("lowerarm_l", "hand_l", 0.045, 1.5),
		Spec.new("upperarm_r", "lowerarm_r", 0.055, 2.0),
		Spec.new("lowerarm_r", "hand_r", 0.045, 1.5),
		Spec.new("thigh_l", "calf_l", 0.08, 5.0),
		Spec.new("calf_l", "foot_l", 0.06, 3.0),
		Spec.new("thigh_r", "calf_r", 0.08, 5.0),
		Spec.new("calf_r", "foot_r", 0.06, 3.0),
	]
	return _plan


## The skeleton's index of each bone of `plan` (-1: it has none).
static func bone_ids(skeleton: Skeleton3D) -> PackedInt32Array:
	var out: PackedInt32Array = PackedInt32Array()
	for entry: Spec in plan():
		out.append(skeleton.find_bone(entry.bone))
	return out


## Writes the ragdoll's bones as they are now into `out`, in the world.
static func read(skeleton: Skeleton3D, ids: PackedInt32Array, out: Sample) -> void:
	out.tick = Engine.get_physics_frames()
	out.bones.resize(ids.size())
	var world: Transform3D = skeleton.global_transform
	for i: int in range(ids.size()):
		out.bones[i] = Transform3D.IDENTITY if ids[i] < 0 else world * skeleton.get_bone_global_pose(ids[i])


static func sample(skeleton: Skeleton3D) -> Sample:
	var out: Sample = Sample.new()
	read(skeleton, bone_ids(skeleton), out)
	return out


## Builds the bodies. `history`: samples of the last ticks, oldest first. `handover_s` < 0: the fall's own. `on_release` is called when
## the bodies take over (the caller stops its animation there, and may first pose what the skeleton should start from).
func start(skeleton: Skeleton3D, killing: RagdollBlow, history: Array[Sample] = [], handover_s: float = -1.0, on_release: Callable = Callable()) -> void:
	if active:
		return
	_skeleton = skeleton
	blow = killing
	tuning = RagdollTuning.load_default()
	fall = tuning.fall_of(blow.kind)
	_samples = history.duplicate()
	_on_release = on_release
	_skirted = tuning.long_skirt_models.has(model_name(skeleton))
	var rng: RandomNumberGenerator = Rng.stream(&"ai_ragdoll")
	for i: int in range(tuning.joints.size() + 4):
		variation.append(rng.randf_range(-1.0, 1.0))
	_build(PackedStringArray())
	_wait_s = fall.handover_s if handover_s < 0.0 else handover_s
	if _wait_s <= 0.0:
		_release()


## The upper half of a parted body (ExactPiece): the bones named in `only` (none named: all), limp at once, `push` (N s)
## to the chest and a quarter of it to each other part. No fall of its own, and nothing is drawn from the seeded stream.
func start_piece(skeleton: Skeleton3D, push: Vector3, only: PackedStringArray) -> void:
	if active:
		return
	_skeleton = skeleton
	_piece = true
	_piece_push = push
	tuning = RagdollTuning.load_default()
	fall = tuning.fall_of(RagdollTuning.NONE)
	blow = RagdollBlow.make(null, RagdollTuning.NONE, Enums.BodyPart.TORSO, Vector3.ZERO, Vector3.ZERO, Vector3.BACK)
	variation.resize(tuning.joints.size() + 4)
	variation.fill(0.0)
	_build(only)
	_release()


## One body for each bone of the plan (only those in `only`, when any are named), and the driver.
func _build(only: PackedStringArray) -> void:
	simulator = PhysicalBoneSimulator3D.new()
	simulator.name = "Ragdoll"
	_skeleton.add_child(simulator)
	var self_layer: int = 1 << (SELF_BIT_FIRST + _next_bit)
	_next_bit = (_next_bit + 1) % SELF_BITS
	for entry: Spec in plan():
		var idx: int = _skeleton.find_bone(entry.bone)
		if idx < 0 or (not only.is_empty() and not only.has(entry.bone)):
			continue
		var pb: PhysicalBone3D = PhysicalBone3D.new()
		pb.name = "Physical Bone %s" % entry.bone
		simulator.add_child(pb)
		pb.set(&"bone_name", entry.bone)
		pb.mass = entry.mass
		pb.collision_layer = Layers.DEBRIS | self_layer
		pb.collision_mask = Layers.WORLD | self_layer
		pb.friction = tuning.friction
		pb.linear_damp = tuning.linear_damp
		pb.angular_damp = tuning.angular_damp
		var length: float = 0.0
		var axis: Vector3 = Vector3.UP
		if entry.child != "":
			var child: int = _skeleton.find_bone(entry.child)
			if child >= 0:
				var offset: Vector3 = (_skeleton.get_bone_global_rest(idx).affine_inverse() * _skeleton.get_bone_global_rest(child)).origin
				length = offset.length()
				if length > 0.001:
					axis = offset / length
		var cap: CapsuleShape3D = CapsuleShape3D.new()
		cap.radius = entry.radius
		cap.height = maxf(length + entry.radius * 2.0, entry.radius * 2.0 + 0.001)
		var shape: CollisionShape3D = CollisionShape3D.new()
		shape.shape = cap
		var rot: Basis = Basis(Quaternion(Vector3.UP, axis)) if axis.distance_to(Vector3.UP) > 0.001 else Basis.IDENTITY
		shape.transform = Transform3D(rot, axis * length * 0.5)
		pb.add_child(shape)
		bones.append(pb)
		_by[StringName(entry.bone)] = pb
	active = true
	_driver = Driver.new()
	_driver.name = "RagdollDriver"
	_driver.rag = self
	_driver.process_physics_priority = -1    # before the actor's tick: in the tick the bodies take over, the root has stopped carrying them
	simulator.add_child(_driver)


## True while the animation still moves the body (the hit reaction on the killing blow).
func handing_over() -> bool:
	return active and not simulating


func body_of(bone: StringName) -> PhysicalBone3D:
	return _by[bone] if _by.has(bone) else null


## One physics tick of the driver. False when there is nothing left to do.
func _tick(delta: float) -> bool:
	if not simulating:
		_wait_s -= delta
		if _wait_s > 0.0001:
			_samples.append(sample(_skeleton))
			return true
		_release()
		return true
	_driver.t += delta
	var t: float = _driver.t
	_give_push(minf(t / maxf(fall.push_s, delta), 1.0))
	var falling: bool = _fall_speed() > tuning.settle_fall_mps
	_rest_t = minf(_rest_t + delta, tuning.settle_after_s) if falling else _rest_t + delta
	var busy: bool = _rest_t < tuning.sleep_after_s
	for j: Joint in joints:
		# a leg that is already dropping is driven no further: the motor would beat its knee into the ground
		var ended: bool = j.fold != 0.0 and (t >= fall.fold_s or j.child.linear_velocity.y < -tuning.fold_until_mps)
		if ended:
			j.fold = 0.0
			_turn(j, 0.0)
		var folding: bool = j.fold != 0.0
		if t - delta >= j.seconds and not folding and not ended:
			continue          # no more writes: a written joint keeps its bodies awake
		var torque: float = lerpf(j.spec.slack_nm, j.strength, 1.0 - smoothstep(0.0, 1.0, t / j.seconds))
		_motor(j, maxf(torque, fall.fold_nm) if folding else torque)
	_go_over(t)
	_sink_arms(t, delta)
	if not _hung.is_empty():
		_hold_together()
	for hung: Hung in _hung:
		_lay(hung)
	for i: int in range(_apart.size() - 1, -1, -1):
		var a: PhysicalBone3D = _apart[i][0]
		var b: PhysicalBone3D = _apart[i][1]
		if gap(a, b) > tuning.self_gap_m:
			a.remove_collision_exception_with(b)
			b.remove_collision_exception_with(a)
			_apart.remove_at(i)
	for i: int in range(_through.size() - 1, -1, -1):
		if not _walled_off(_through[i]):
			_through[i].collision_mask |= Layers.WORLD
			_through.remove_at(i)
	_settle(clampf((_rest_t - tuning.settle_after_s) / maxf(tuning.settle_s, 0.01), 0.0, 1.0))
	if not busy:
		_sleep()
	return busy


## How fast the body as a whole is going down (m/s, by mass).
func _fall_speed() -> float:
	var down: float = 0.0
	var mass: float = 0.0
	for pb: PhysicalBone3D in bones:
		down -= pb.linear_velocity.y * pb.mass
		mass += pb.mass
	return down / maxf(mass, 0.001)


## Turns the damping to `k` (0 the falling body's own, 1 the settling one). Written only when it changes.
func _settle(k: float) -> void:
	if is_equal_approx(k, _damped):
		return
	_damped = k
	for pb: PhysicalBone3D in bones:
		pb.linear_damp = lerpf(tuning.linear_damp, tuning.settle_linear_damp, k)
		var label: String = pb.get(&"bone_name")
		var own: float = tuning.arm_angular_damp if label.contains("arm_") else tuning.angular_damp
		pb.angular_damp = lerpf(own, tuning.settle_angular_damp, k)


## A held arm can reach into a wall or through it. Such a part does not touch the world until it has come back to the trunk's side:
## the engine would otherwise push it out on the far side and pull the joint apart.
func _find_through_walls() -> void:
	for pb: PhysicalBone3D in bones:
		if _walled_off(pb):
			pb.collision_mask &= ~Layers.WORLD
			_through.append(pb)


## A wall (not the floor) lies between the chest and the far end of `pb`, an arm or the head.
func _walled_off(pb: PhysicalBone3D) -> bool:
	var chest: PhysicalBone3D = body_of(&"spine_03")
	var label: String = pb.get(&"bone_name")
	if chest == null or not pb.is_inside_tree() or not (label.ends_with("arm_l") or label.ends_with("arm_r") or label == "Head"):
		return false
	var shape: CollisionShape3D = pb.get_child(0) as CollisionShape3D
	var from: Vector3 = (chest.get_child(0) as CollisionShape3D).global_position
	var tip: Vector3 = pb.global_transform * (shape.transform.origin * 2.0)
	var q: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(from, tip, Layers.WORLD)
	var hit: Dictionary = pb.get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return false
	var normal: Vector3 = hit["normal"]
	return normal.y < WALL_UP


## Puts a body that barely moves to sleep, all parts at once.
func _sleep() -> void:
	for pb: PhysicalBone3D in bones:
		if pb.linear_velocity.length() > tuning.sleep_below_mps:
			return
	for pb: PhysicalBone3D in bones:
		PhysicsServer3D.body_set_state(pb.get_rid(), PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY, Vector3.ZERO)
		PhysicsServer3D.body_set_state(pb.get_rid(), PhysicsServer3D.BODY_STATE_ANGULAR_VELOCITY, Vector3.ZERO)
		PhysicsServer3D.body_set_state(pb.get_rid(), PhysicsServer3D.BODY_STATE_SLEEPING, true)


## The bodies take over from the pose that is seen.
func _release() -> void:
	simulating = true
	var now: Sample = sample(_skeleton)          # before `on_release` poses the lean: compared with samples of the same kind, or the lean reads as a jump
	if _on_release.is_valid():
		_on_release.call()
	simulator.physical_bones_start_simulation()
	_make_joints()
	_apply_breaks()
	_self_exceptions()
	_find_through_walls()
	if _piece:
		for pb: PhysicalBone3D in bones:
			var label: String = pb.get(&"bone_name")
			pb.apply_central_impulse(_piece_push if label == "spine_03" else _piece_push * 0.25)
	else:
		_carry_motion(now)
		_plan_push()
		_start_arms()
		_weigh_legs()
	if on_simulating.is_valid():
		on_simulating.call()


## A break that is shown after the death (a club's blow is worked out off the main thread).
func add_break(limb: ExactBrokenLimb) -> void:
	breaks.append(limb)
	if simulating:
		var one: Array[ExactBrokenLimb] = [limb]
		_apply_breaks(one)
		for j: Joint in joints:
			if j.limp:
				j.fold = 0.0


## A limb broken before death hangs: the joints of the struck bone and of the next one hold nothing, and the bodies collide
## where the limb is drawn (ExactBrokenLimb turns it after the simulation): the struck bone's in two pieces that meet at the
## break, the next one turned about it.
func _apply_breaks(limbs: Array[ExactBrokenLimb] = breaks) -> void:
	for limb: ExactBrokenLimb in limbs:
		var bone: StringName = StringName(_skeleton.get_bone_name(limb.bone))
		var next: StringName = StringName(_skeleton.get_bone_name(limb.child))
		for j: Joint in joints:
			if j.spec.bone == bone or j.spec.bone == next:
				j.limp = true
				j.strength = j.spec.slack_nm
				_motor(j, j.strength)
				_loosen(j)
		var struck: PhysicalBone3D = body_of(bone)
		if struck == null:
			continue
		var world: Transform3D = _skeleton.global_transform
		var at: Vector3 = struck.body_offset.affine_inverse() * limb.point
		var end: Vector3 = struck.body_offset.affine_inverse() * ((world * _skeleton.get_bone_global_pose(limb.bone)).affine_inverse()
				* (world * _skeleton.get_bone_global_pose(limb.child)).origin)
		var shape: CollisionShape3D = struck.get_child(0) as CollisionShape3D
		var radius: float = (shape.shape as CapsuleShape3D).radius
		var turned: Basis = struck.body_offset.basis.inverse() * limb.turn * struck.body_offset.basis
		var tip: Vector3 = at + turned * (end - at)
		_set_capsule(shape, Vector3.ZERO, at, radius)
		var beyond: CollisionShape3D = CollisionShape3D.new()
		beyond.shape = CapsuleShape3D.new()
		struck.add_child(beyond)
		_set_capsule(beyond, at, tip, radius)
		var hanging: PhysicalBone3D = body_of(next)
		if hanging == null:
			continue
		var own: CollisionShape3D = hanging.get_child(0) as CollisionShape3D
		var hung: Hung = Hung.new()
		hung.limb = limb
		hung.struck = struck
		hung.body = hanging
		hung.tail = hanging.body_offset * (own.transform.origin * 2.0)
		_hung.append(hung)
		_lay(hung)


## A knee or an elbow on a broken limb gives further than a sound one. What hangs past a break meets the ground beside its
## own body, with a long lever: against a stiff joint that pulled the knee apart by up to 0.2 m.
func _loosen(j: Joint) -> void:
	if not j.spec.hinge:
		return
	var most: float = tuning.limp_skirt_knee_flex_max_deg if _skirted and String(j.spec.bone).begins_with("calf") else j.spec.flex_max_deg
	PhysicsServer3D.hinge_joint_set_param(j.rid, PhysicsServer3D.HINGE_JOINT_LIMIT_LOWER, deg_to_rad(-most))
	PhysicsServer3D.hinge_joint_set_param(j.rid, PhysicsServer3D.HINGE_JOINT_LIMIT_UPPER, deg_to_rad(tuning.limp_back_deg))


## The engine's joint gives a little under that lever: a part of a broken limb that has left its place goes back to it.
func _hold_together() -> void:
	for j: Joint in joints:
		if not j.limp:
			continue
		var away: Vector3 = j.parent.global_transform.orthonormalized() * j.anchor - j.child.global_position
		var far: float = away.length()
		if far <= tuning.limp_gap_m:
			continue
		var at: Transform3D = PhysicsServer3D.body_get_state(j.child.get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM)
		at.origin += away * (1.0 - tuning.limp_gap_m / far)
		PhysicsServer3D.body_set_state(j.child.get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, at)


## Puts the hanging part's capsule where the skin past the break is drawn. Written only when it has moved, so that a body
## at rest is left asleep.
func _lay(hung: Hung) -> void:
	var body: PhysicalBone3D = hung.body
	var bone: Transform3D = body.global_transform * body.body_offset.affine_inverse()
	var about: Transform3D = hung.limb.moved(hung.struck.global_transform * hung.struck.body_offset.affine_inverse())
	var into: Transform3D = body.global_transform.affine_inverse() * about
	var from: Vector3 = into * bone.origin
	var to: Vector3 = into * (bone * hung.tail)
	if body.has_meta(&"capsule_to"):
		var had_from: Vector3 = body.get_meta(&"capsule_from")
		var had_to: Vector3 = body.get_meta(&"capsule_to")
		if from.distance_to(had_from) < LAY_AGAIN_M and to.distance_to(had_to) < LAY_AGAIN_M:
			return
	body.set_meta(&"capsule_from", from)
	body.set_meta(&"capsule_to", to)
	var own: CollisionShape3D = body.get_child(0) as CollisionShape3D
	_set_capsule(own, from, to, (own.shape as CapsuleShape3D).radius)


## A capsule of `radius` whose axis runs from `from` to `to` (body space).
static func _set_capsule(shape: CollisionShape3D, from: Vector3, to: Vector3, radius: float) -> void:
	var cap: CapsuleShape3D = shape.shape as CapsuleShape3D
	var along: Vector3 = to - from
	var length: float = along.length()
	cap.radius = radius
	cap.height = maxf(length + radius * 2.0, radius * 2.0 + 0.001)
	var axis: Vector3 = along / length if length > 0.001 else Vector3.UP
	var rot: Basis = Basis(Quaternion(Vector3.UP, axis)) if axis.distance_to(Vector3.UP) > 0.001 else Basis.IDENTITY
	shape.transform = Transform3D(rot, (from + to) * 0.5)


## Takes the bones not named in `keep` out of the fall (the half of a parted body that went away), with their joints. A body
## still handing over lets go now, so that both halves fall from the same moment.
func trim(keep: PackedStringArray) -> void:
	if not active:
		return
	if not simulating:
		_release()
	var before: float = 0.0
	var after: float = 0.0
	for i: int in range(bones.size() - 1, -1, -1):
		var pb: PhysicalBone3D = bones[i]
		var label: String = pb.get(&"bone_name")
		before += pb.mass
		if keep.has(label):
			after += pb.mass
			continue
		for k: int in range(joints.size() - 1, -1, -1):
			if joints[k].parent == pb or joints[k].child == pb:
				PhysicsServer3D.free_rid(joints[k].rid)
				joints.remove_at(k)
		for k: int in range(_apart.size() - 1, -1, -1):
			if _apart[k].has(pb):
				_apart.remove_at(k)
		_through.erase(pb)
		for k: int in range(_hung.size() - 1, -1, -1):
			if _hung[k].body == pb or _hung[k].struck == pb:
				_hung.remove_at(k)
		_pushes.erase(pb)
		_offsets.erase(pb)
		_by.erase(StringName(label))
		bones.remove_at(i)
		pb.collision_layer = 0
		pb.collision_mask = 0
		pb.queue_free()
	_topple_share *= after / maxf(before, 0.001)
	_pushes.clear()                                     # the blade passed through: what stays is not shoved, it gives way


## The pose the bodies hold, written onto `rig` (a copy of this skeleton standing where it stands). Before the bodies take
## over there is nothing to write: the skeleton's own bones say it.
func write_pose(rig: Skeleton3D) -> void:
	if not simulating:
		return
	for entry: Spec in plan():                      # parents come before their children
		var pb: PhysicalBone3D = body_of(StringName(entry.bone))
		var at: int = rig.find_bone(entry.bone)
		if pb != null and at >= 0:
			rig.set_bone_global_pose(at, rig.global_transform.affine_inverse() * pb.global_transform * pb.body_offset.affine_inverse())


## The bodies of `half` (made from a copy of this skeleton) go on with the speed of these.
func hand_on_speed(half: ActorRagdoll) -> void:
	if not simulating:
		return
	for pb: PhysicalBone3D in half.bones:
		var label: String = pb.get(&"bone_name")
		var from: PhysicalBone3D = body_of(StringName(label))
		if from != null:
			pb.linear_velocity += from.linear_velocity
			pb.angular_velocity += from.angular_velocity


## Each body starts with the speed its bone had over the last two poses, the walk included.
func _carry_motion(now: Sample) -> void:
	var was: Sample = null
	for s: Sample in _samples:
		if now.tick - s.tick >= 1 and now.tick - s.tick <= 2:
			was = s
			break
	_samples.clear()
	if was == null:
		return
	var span: float = float(now.tick - was.tick) / HZ
	var specs: Array[Spec] = plan()
	for i: int in range(specs.size()):
		var pb: PhysicalBone3D = body_of(StringName(specs[i].bone))
		if pb == null:
			continue
		var off: Vector3 = (pb.get_child(0) as CollisionShape3D).transform.origin
		var v: Vector3 = (now.bones[i] * off - was.bones[i] * off) / span
		var level: Vector3 = Vector3(v.x * tuning.walk_share, 0.0, v.z * tuning.walk_share).limit_length(tuning.speed_max_mps)
		level.y = clampf(v.y, -tuning.fall_speed_max_mps, tuning.speed_max_mps)     # a fall under way is kept as it is
		pb.linear_velocity = level
		var q: Quaternion = (now.bones[i].basis.orthonormalized() * was.bones[i].basis.orthonormalized().inverse()).get_rotation_quaternion()
		var angle: float = wrapf(q.get_angle(), -PI, PI)
		pb.angular_velocity = Vector3.ZERO if absf(angle) < 0.0001 else (q.get_axis() * angle / span).limit_length(tuning.spin_max_rad_s)


## The file name (no extension) of the imported body `skeleton` belongs to; "" when it is not part of one.
static func model_name(skeleton: Skeleton3D) -> String:
	var n: Node = skeleton
	while n != null:
		if n.scene_file_path.ends_with(".glb"):
			return n.scene_file_path.get_file().get_basename()
		n = n.get_parent()
	return ""


## The way the model faces at rest, in skeleton space.
static func model_forward(skeleton: Skeleton3D) -> Vector3:
	var sum: Vector3 = Vector3.ZERO
	for side: String in ["l", "r"]:
		var foot: int = skeleton.find_bone("foot_" + side)
		var ball: int = skeleton.find_bone("ball_" + side)
		if foot >= 0 and ball >= 0:
			var d: Vector3 = skeleton.get_bone_global_rest(ball).origin - skeleton.get_bone_global_rest(foot).origin
			d.y = 0.0
			sum += d.normalized()
	return sum.normalized() if sum.length() > 0.01 else Vector3.BACK


func _rest_basis(bone: StringName) -> Basis:
	return _skeleton.get_bone_global_rest(_skeleton.find_bone(bone)).basis.orthonormalized()


## The joint frame: X along the bone (twist), Z the axis of flexion, built in the rest pose and carried into each body's own frame.
func _make_joints() -> void:
	var fwd: Vector3 = model_forward(_skeleton)
	for i: int in range(tuning.joints.size()):
		var spec: RagdollJoint = tuning.joints[i]
		var pa: PhysicalBone3D = body_of(spec.parent)
		var pc: PhysicalBone3D = body_of(spec.bone)
		if pa == null or pc == null:
			continue
		var rp: Basis = _rest_basis(spec.parent)
		var rc: Basis = _rest_basis(spec.bone)
		var along: Vector3 = rc * Vector3.UP
		var d: Vector3 = (rp * Vector3.UP) if spec.hinge else along
		var knee: bool = String(spec.bone).begins_with("calf")
		var bend: Vector3 = -fwd if knee else fwd
		bend = (bend - d * bend.dot(d)).normalized()
		var z: Vector3 = d.cross(bend).normalized()
		var frame: Basis = Basis(d, z.cross(d), z)
		var fb: Basis = frame
		if spec.hinge and along.angle_to(d) > 0.001:
			fb = Basis(Quaternion(d, along)) * frame
		var side: Vector2 = Vector2(spec.side_min_deg, spec.side_max_deg)
		var flex_max: float = spec.flex_max_deg
		if _skirted and knee:
			flex_max = minf(flex_max, tuning.skirt_knee_flex_max_deg)
		elif _skirted and String(spec.bone).begins_with("thigh"):
			flex_max = minf(flex_max, tuning.skirt_hip_flex_max_deg)
			side = side.clampf(-tuning.skirt_hip_side_deg, tuning.skirt_hip_side_deg)
		if String(spec.bone).begins_with("upperarm") and bend.cross(d).y < 0.0:
			side = Vector2(-spec.side_max_deg, -spec.side_min_deg)
		var made: Joint = Joint.new()
		made.spec = spec
		made.parent = pa
		made.child = pc
		var leg: float = fall.knee_muscle_mult if knee or String(spec.bone).begins_with("thigh") else 1.0
		made.strength = spec.muscle_nm * fall.muscle_mult * leg
		made.seconds = spec.muscle_s * fall.time_mult * (1.0 + variation[i] * tuning.muscle_time_vary)
		made.anchor = pa.global_transform.orthonormalized().affine_inverse() * pc.global_position
		var a: Transform3D = Transform3D(rp.inverse() * frame, made.anchor)
		var b: Transform3D = Transform3D(rc.inverse() * fb, Vector3.ZERO)
		made.rid = PhysicsServer3D.joint_create()
		if spec.hinge:
			PhysicsServer3D.joint_make_hinge(made.rid, pa.get_rid(), a, pc.get_rid(), b)
			PhysicsServer3D.hinge_joint_set_flag(made.rid, PhysicsServer3D.HINGE_JOINT_FLAG_USE_LIMIT, true)
			# Godot with Jolt turns the body in [-upper, -lower] about the frame axis (measured)
			PhysicsServer3D.hinge_joint_set_param(made.rid, PhysicsServer3D.HINGE_JOINT_LIMIT_LOWER, deg_to_rad(-flex_max))
			PhysicsServer3D.hinge_joint_set_param(made.rid, PhysicsServer3D.HINGE_JOINT_LIMIT_UPPER, deg_to_rad(-spec.flex_min_deg))
			PhysicsServer3D.hinge_joint_set_flag(made.rid, PhysicsServer3D.HINGE_JOINT_FLAG_ENABLE_MOTOR, true)
			PhysicsServer3D.hinge_joint_set_param(made.rid, PhysicsServer3D.HINGE_JOINT_MOTOR_TARGET_VELOCITY, 0.0)
		else:
			PhysicsServer3D.joint_make_generic_6dof(made.rid, pa.get_rid(), a, pc.get_rid(), b)
			var limits: Array[Vector2] = [Vector2(-spec.twist_deg, spec.twist_deg), side, Vector2(spec.flex_min_deg, flex_max)]
			var axes: Array[Vector3.Axis] = [Vector3.AXIS_X, Vector3.AXIS_Y, Vector3.AXIS_Z]
			for k: int in range(3):
				var ax: Vector3.Axis = axes[k]
				# the server's default leaves the linear axes free: lock them or the bones drift apart
				PhysicsServer3D.generic_6dof_joint_set_param(made.rid, ax, PhysicsServer3D.G6DOF_JOINT_LINEAR_LOWER_LIMIT, 0.0)
				PhysicsServer3D.generic_6dof_joint_set_param(made.rid, ax, PhysicsServer3D.G6DOF_JOINT_LINEAR_UPPER_LIMIT, 0.0)
				PhysicsServer3D.generic_6dof_joint_set_flag(made.rid, ax, PhysicsServer3D.G6DOF_JOINT_FLAG_ENABLE_LINEAR_LIMIT, true)
				PhysicsServer3D.generic_6dof_joint_set_param(made.rid, ax, PhysicsServer3D.G6DOF_JOINT_ANGULAR_LOWER_LIMIT, deg_to_rad(-limits[k].y))
				PhysicsServer3D.generic_6dof_joint_set_param(made.rid, ax, PhysicsServer3D.G6DOF_JOINT_ANGULAR_UPPER_LIMIT, deg_to_rad(-limits[k].x))
				PhysicsServer3D.generic_6dof_joint_set_flag(made.rid, ax, PhysicsServer3D.G6DOF_JOINT_FLAG_ENABLE_ANGULAR_LIMIT, true)
				PhysicsServer3D.generic_6dof_joint_set_flag(made.rid, ax, PhysicsServer3D.G6DOF_JOINT_FLAG_ENABLE_MOTOR, true)
				PhysicsServer3D.generic_6dof_joint_set_param(made.rid, ax, PhysicsServer3D.G6DOF_JOINT_ANGULAR_MOTOR_TARGET_VELOCITY, 0.0)
		_motor(made, made.strength)
		joints.append(made)


## The hips and knees a fall folds are turned into their bend (`Joint.fold`); 0 stops them.
func _fold_legs() -> void:
	if fall.fold_s <= 0.0 or _skirted:
		return
	for j: Joint in joints:
		var label: String = j.spec.bone
		var rate: float = fall.knee_fold_rad_s if label.begins_with("calf") else (fall.hip_fold_rad_s if label.begins_with("thigh") else 0.0)
		if j.limp:
			rate = 0.0
		if fall.fold_one_leg and not label.ends_with("_r" if _side_way > 0.0 else "_l"):
			rate = 0.0
		if rate != 0.0:
			j.fold = rate
			_turn(j, rate)


## The motor's target speed about the axis of flexion (positive bends the natural way; the server counts the other way round).
func _turn(j: Joint, rad_s: float) -> void:
	if j.spec.hinge:
		PhysicsServer3D.hinge_joint_set_param(j.rid, PhysicsServer3D.HINGE_JOINT_MOTOR_TARGET_VELOCITY, -rad_s)
	else:
		PhysicsServer3D.generic_6dof_joint_set_param(j.rid, Vector3.AXIS_Z, PhysicsServer3D.G6DOF_JOINT_ANGULAR_MOTOR_TARGET_VELOCITY, -rad_s)


## The arms' extra weight: on at the hand-over, the left and the right drawn apart.
func _start_arms() -> void:
	var n: int = tuning.joints.size()
	for side: int in range(2):
		var mult: float = tuning.arm_sink_gravity * (1.0 + variation[(n + side) % variation.size()] * tuning.arm_sink_vary)
		for part: String in ["upperarm_", "lowerarm_"]:
			var pb: PhysicalBone3D = body_of(StringName(part + ("l" if side == 0 else "r")))
			if pb == null:
				continue
			pb.gravity_scale = maxf(mult, 1.0)
			pb.angular_damp = tuning.arm_angular_damp
			if part == "lowerarm_":
				pb.linear_velocity += Vector3.DOWN * tuning.arm_sink_mps * maxf(1.0 + variation[side] * tuning.arm_sink_vary, 0.0)


func _weigh_legs() -> void:
	for part: StringName in [&"thigh_l", &"calf_l", &"thigh_r", &"calf_r"]:
		var pb: PhysicalBone3D = body_of(part)
		if pb != null:
			pb.gravity_scale = fall.leg_gravity


func _sink_arms(t: float, delta: float) -> void:
	if t >= tuning.arm_sink_s and t - delta < tuning.arm_sink_s:
		for pb: PhysicalBone3D in bones:
			pb.gravity_scale = 1.0


func _go_over(t: float) -> void:
	if _topple == Vector3.ZERO or t < _topple_at_s or _toppled >= 1.0:
		return
	var share: float = minf((t - _topple_at_s) / maxf(fall.topple_s, 1.0 / HZ), 1.0)
	var chest: PhysicalBone3D = body_of(&"spine_03")
	if chest == null:                                # cut in two: the highest part left is pushed over
		chest = body_of(&"spine_01") if body_of(&"spine_01") != null else body_of(&"pelvis")
	if chest != null:
		chest.apply_impulse(_topple * _topple_share * (share - _toppled), Vector3.ZERO)
	_toppled = share


func _motor(j: Joint, torque: float) -> void:
	if j.spec.hinge:
		PhysicsServer3D.hinge_joint_set_param(j.rid, PhysicsServer3D.HINGE_JOINT_MOTOR_MAX_IMPULSE, torque / HZ)
		return
	var axes: Array[Vector3.Axis] = [Vector3.AXIS_X, Vector3.AXIS_Y, Vector3.AXIS_Z]
	for ax: Vector3.Axis in axes:
		PhysicsServer3D.generic_6dof_joint_set_param(j.rid, ax, PhysicsServer3D.G6DOF_JOINT_ANGULAR_MOTOR_FORCE_LIMIT, torque)


func _free_joints() -> void:
	for j: Joint in joints:
		PhysicsServer3D.free_rid(j.rid)
	joints.clear()


## The distance between the skins of two parts' capsules (below 0: inside each other).
static func gap(a: PhysicalBone3D, b: PhysicalBone3D) -> float:
	var sa: CollisionShape3D = a.get_child(0) as CollisionShape3D
	var sb: CollisionShape3D = b.get_child(0) as CollisionShape3D
	var x: PackedVector3Array = _capsule_ends(a)
	var y: PackedVector3Array = _capsule_ends(b)
	var seg: PackedVector3Array = Geometry3D.get_closest_points_between_segments(x[0], x[1], y[0], y[1])
	return seg[0].distance_to(seg[1]) - (sa.shape as CapsuleShape3D).radius - (sb.shape as CapsuleShape3D).radius


## The ends of a part's (first) capsule axis, in the world.
static func _capsule_ends(pb: PhysicalBone3D) -> PackedVector3Array:
	var from: Vector3 = Vector3.ZERO
	var to: Vector3 = (pb.get_child(0) as CollisionShape3D).transform.origin * 2.0
	if pb.has_meta(&"capsule_from"):      # the next part of a broken limb does not start at its body's origin (_apply_breaks)
		from = pb.get_meta(&"capsule_from")
		to = pb.get_meta(&"capsule_to")
	return PackedVector3Array([pb.global_transform * from, pb.global_transform * to])


## Neighbours never collide; parts that start inside each other only after they have come apart (no kick, no jitter).
func _self_exceptions() -> void:
	var near: Array[Array] = [[&"pelvis", &"spine_03"], [&"spine_01", &"thigh_l"], [&"spine_01", &"thigh_r"], [&"spine_01", &"upperarm_l"],
			[&"spine_01", &"upperarm_r"], [&"spine_01", &"Head"]]
	for spec: RagdollJoint in tuning.joints:
		near.append([spec.parent, spec.bone])
	var names: Array = _by.keys()
	for i: int in range(names.size()):
		for k: int in range(i + 1, names.size()):
			var a: PhysicalBone3D = _by[names[i]]
			var b: PhysicalBone3D = _by[names[k]]
			var neighbours: bool = near.has([names[i], names[k]]) or near.has([names[k], names[i]])
			if neighbours or gap(a, b) < 0.004:
				a.add_collision_exception_with(b)
				b.add_collision_exception_with(a)
				if not neighbours:
					_apart.append([a, b])


## The body part hit: of the parts that belong to it, the one nearest the point.
func _struck() -> PhysicalBone3D:
	var names: Array[StringName] = [&"spine_01", &"spine_03", &"pelvis"]
	match blow.part:
		Enums.BodyPart.HEAD:
			names = [&"Head"]
		Enums.BodyPart.ARM_L:
			names = [&"upperarm_l", &"lowerarm_l"]
		Enums.BodyPart.ARM_R:
			names = [&"upperarm_r", &"lowerarm_r"]
		Enums.BodyPart.LEG_L:
			names = [&"calf_l", &"thigh_l"]
		Enums.BodyPart.LEG_R:
			names = [&"calf_r", &"thigh_r"]
	var best: PhysicalBone3D = null
	var nearest: float = INF
	for n: StringName in names:
		var pb: PhysicalBone3D = body_of(n)
		if pb == null:
			continue
		var shape: CollisionShape3D = pb.get_child(0) as CollisionShape3D
		var d: float = 0.0 if blow.point == Vector3.ZERO else shape.global_position.distance_to(blow.point)
		if d < nearest:
			nearest = d
			best = pb
	return best if best != null else bones[0]


func _add_push(pb: PhysicalBone3D, impulse: Vector3) -> void:
	if pb != null:
		var was: Vector3 = _pushes.get(pb, Vector3.ZERO)
		_pushes[pb] = was + impulse


func _spin(bone: StringName, w: Vector3) -> void:
	var pb: PhysicalBone3D = body_of(bone)
	if pb != null:
		pb.angular_velocity += w


## Sorts out the blow: what each body is pushed by (given in slices) and how it starts to turn.
func _plan_push() -> void:
	var n: int = tuning.joints.size()
	var flat: Vector3 = blow.flat.rotated(Vector3.UP, deg_to_rad(variation[n] * tuning.yaw_vary_deg))
	var amount: float = 1.0 + variation[n + 1] * tuning.push_vary
	var dir: Vector3 = flat + Vector3.UP * fall.lift
	var total: Vector3 = dir * fall.push_ns * amount
	var struck: PhysicalBone3D = _struck()
	var rest: float = 1.0 - fall.at_point_share
	_add_push(struck, total * fall.at_point_share)
	_add_push(body_of(&"Head"), total * rest * fall.head_share)
	_add_push(body_of(&"spine_03"), total * rest * fall.chest_share)
	_add_push(body_of(&"spine_01"), total * rest * fall.belly_share)
	_add_push(body_of(&"pelvis"), total * rest * maxf(1.0 - fall.head_share - fall.chest_share - fall.belly_share, 0.0))
	if blow.point != Vector3.ZERO:
		var lever: Vector3 = blow.point - (struck.get_child(0) as CollisionShape3D).global_position
		_offsets[struck] = (struck.get_child(0) as CollisionShape3D).global_position - struck.global_position + lever.limit_length(tuning.lever_max_m)
	if fall.leg_push_ns > 0.0:
		var side: String = "r" if blow.part == Enums.BodyPart.LEG_R else "l"
		_add_push(body_of(StringName("calf_" + side)), flat * fall.leg_push_ns * amount * tuning.leg_push_shin_share)
		_add_push(body_of(StringName("thigh_" + side)), flat * fall.leg_push_ns * amount * (1.0 - tuning.leg_push_shin_share))
	if fall.counter_ns > 0.0:
		_add_push(body_of(&"spine_03"), -flat * fall.counter_ns * amount)
		_add_push(body_of(&"Head"), -flat * fall.counter_ns * amount * tuning.counter_head_share)
	var ahead: Vector3 = _skeleton.global_transform.basis.orthonormalized() * model_forward(_skeleton)
	ahead = Vector3(ahead.x, 0.0, ahead.z).normalized()
	var tip: Vector3 = Vector3.UP.cross(flat)
	var fold: Vector3 = Vector3.UP.cross(ahead)
	var side_way: float = signf(variation[n + 2]) if variation[n + 2] != 0.0 else 1.0
	var right: Vector3 = ahead.cross(Vector3.UP)
	if fall.side_from_swing and absf(blow.across.dot(right)) > tuning.swing_side_least:
		side_way = signf(blow.across.dot(right))
	_side_way = side_way
	_topple_at_s = tuning.skirt_topple_at_s if _skirted else fall.topple_at_s
	var over_ns: float = maxf(fall.topple_ns, tuning.skirt_topple_ns) if _skirted else fall.topple_ns
	_topple = (right * side_way * tuning.topple_side_weight + flat) * over_ns * amount
	_add_push(body_of(&"pelvis"), flat * fall.sit_ns * amount)
	_fold_legs()
	var keel: Vector3 = ahead * side_way
	var twist: Vector3 = (-flat).cross(blow.across) * fall.twist_rad_s
	if twist.length() < fall.twist_rad_s * tuning.twist_least_share:
		twist = Vector3.UP * side_way * fall.twist_rad_s * tuning.twist_straight_share
	for part: StringName in [&"spine_01", &"spine_03"]:
		_spin(part, tip * fall.tip_rad_s + fold * fall.fold_rad_s + keel * fall.side_rad_s)
	_spin(&"pelvis", keel * fall.side_rad_s * tuning.pelvis_keel_share)
	_spin(&"Head", tip * fall.head_snap_rad_s + fold * fall.fold_rad_s)
	_turn_round(twist)
	var knees: Vector3 = ahead * fall.knee_ns + ahead.cross(Vector3.UP) * variation[n + 3] * tuning.knee_side_ns
	if _skirted:
		knees = Vector3.ZERO
	for calf: StringName in [&"calf_l", &"calf_r"]:
		var pb: PhysicalBone3D = body_of(calf)
		if pb != null:
			pb.apply_impulse(knees, Vector3.ZERO)


## Turns the trunk, the head and the arms together about the spine, as one: each gets the spin and the speed of its place in it.
func _turn_round(w: Vector3) -> void:
	var pelvis: PhysicalBone3D = body_of(&"pelvis")
	if pelvis == null or w == Vector3.ZERO:
		return
	var axis_at: Vector3 = (pelvis.get_child(0) as CollisionShape3D).global_position
	for pb: PhysicalBone3D in bones:
		var label: String = pb.get(&"bone_name")
		if label.begins_with("calf") or label.begins_with("thigh"):
			continue
		pb.angular_velocity += w
		pb.linear_velocity += w.cross((pb.get_child(0) as CollisionShape3D).global_position - axis_at)


## Gives the planned push up to `share` (0..1) of it.
func _give_push(share: float) -> void:
	var step: float = share - _given
	if step <= 0.0:
		return
	_given = share
	for pb: PhysicalBone3D in _pushes:
		var impulse: Vector3 = _pushes[pb].limit_length(pb.mass * tuning.body_dv_max_mps) * step
		var at: Vector3 = _offsets.get(pb, (pb.get_child(0) as CollisionShape3D).global_position - pb.global_position)
		pb.apply_impulse(impulse, at)
