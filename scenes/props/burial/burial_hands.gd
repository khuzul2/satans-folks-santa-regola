class_name BurialHands
extends SkeletonModifier3D
## Puts the hands of a villager where what they hold is, over whatever clip plays: a spade's shaft, a dead one's linen, a rope. The elbows stay on
## the side the clip has them. Where an arm is too short the back bends after it, and `raised` lifts the hips over feet that stay. A child of the
## skeleton; `ask` is called first, once a frame, and says where to with `want`. `feet` moves the feet from where the clip has them: what stands
## on the ground stays there though the body is not of the clip's size (BurialTracks.stays).

enum Hand { LEFT, RIGHT }

const ARMS: Array[Array] = [[&"upperarm_l", &"lowerarm_l", &"hand_l"], [&"upperarm_r", &"lowerarm_r", &"hand_r"]]
const LEGS: Array[Array] = [[&"thigh_l", &"calf_l", &"foot_l"], [&"thigh_r", &"calf_r", &"foot_r"]]
const SPINE: Array[StringName] = [&"spine_01", &"spine_02", &"spine_03"]
const REACH: float = 0.985                               # of an arm's length: never quite straight
const BEND_MAX: float = 0.6                              # radians the back gives

var ask: Callable
var raised: float = 0.0                                  # metres, in the skeleton's space
var feet: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]  # the same: left, right

var _to: Array[Transform3D] = [Transform3D.IDENTITY, Transform3D.IDENTITY]
var _firm: Array[float] = [0.0, 0.0]
var _bones: Dictionary[StringName, int] = {}


## `hand`: where the hand's bone is to be in the skeleton's space, its turn against the T-pose. `firm` 0 leaves the hand to the clip.
func want(side: Hand, hand: Transform3D, firm: float) -> void:
	_to[side] = hand
	_firm[side] = clampf(firm, 0.0, 1.0)


func _process_modification_with_delta(delta: float) -> void:
	var sk: Skeleton3D = get_skeleton()
	if sk == null or not ask.is_valid():
		return
	if _bones.is_empty():
		for names: Array in ARMS + LEGS + [SPINE, [&"pelvis"]]:
			for bone: StringName in names:
				_bones[bone] = sk.find_bone(bone)
	_firm = [0.0, 0.0]
	raised = 0.0
	feet = [Vector3.ZERO, Vector3.ZERO]
	ask.call(delta)
	if absf(raised) > 0.001:
		_raise(sk)
	for side: int in range(2):
		if feet[side].length_squared() > 0.0000001:
			_limb(sk, LEGS[side], turn_of(sk, _bones[LEGS[side][2]]).translated(feet[side]), 1.0)
	for turn: int in range(2):
		_reach(sk)
	for side: int in range(2):
		if _firm[side] > 0.0:
			_limb(sk, ARMS[side], _to[side], _firm[side])


## Bone's place and its turn against the T-pose.
func turn_of(sk: Skeleton3D, bone: int) -> Transform3D:
	var now: Transform3D = sk.get_bone_global_pose(bone)
	return Transform3D(now.basis.orthonormalized() * sk.get_bone_global_rest(bone).basis.orthonormalized().inverse(), now.origin)


func _raise(sk: Skeleton3D) -> void:
	var stand: Array[Transform3D] = []
	for names: Array in LEGS:
		stand.append(turn_of(sk, _bones[names[2]]))
	var pelvis: int = _bones[&"pelvis"]
	var up: Transform3D = sk.get_bone_global_pose(sk.get_bone_parent(pelvis))
	sk.set_bone_pose_position(pelvis, sk.get_bone_pose_position(pelvis) + up.basis.inverse() * Vector3(0.0, raised, 0.0))
	for side: int in range(2):
		_limb(sk, LEGS[side], stand[side], 1.0)


## The back bends to where the arms fall short.
func _reach(sk: Skeleton3D) -> void:
	var pull: Vector3 = Vector3.ZERO
	var shoulders: Vector3 = Vector3.ZERO
	var worst: float = 0.0
	for side: int in range(2):
		var a: Vector3 = sk.get_bone_global_pose(_bones[ARMS[side][0]]).origin
		shoulders += a * 0.5
		if _firm[side] <= 0.0:
			continue
		var off: Vector3 = _to[side].origin - a
		var over: float = off.length() - _long(sk, ARMS[side]) * REACH
		if over > 0.0:
			pull += off.normalized() * over * _firm[side]
			worst = maxf(worst, over * _firm[side])
	if worst <= 0.0005:
		return
	var low: Vector3 = sk.get_bone_global_pose(_bones[SPINE[0]]).origin
	var arm: Vector3 = shoulders - low
	var axis: Vector3 = arm.cross(pull)
	if axis.length() < 0.0001:
		return
	var angle: float = minf(worst / arm.length() * 1.3, BEND_MAX) / 3.0
	for bone: StringName in SPINE:
		var now: Basis = sk.get_bone_global_pose(_bones[bone]).basis.orthonormalized()
		_turn(sk, _bones[bone], Basis(axis.normalized(), angle) * now)


func _long(sk: Skeleton3D, names: Array) -> float:
	var a: Vector3 = sk.get_bone_global_pose(_bones[names[0]]).origin
	var b: Vector3 = sk.get_bone_global_pose(_bones[names[1]]).origin
	return a.distance_to(b) + b.distance_to(sk.get_bone_global_pose(_bones[names[2]]).origin)


## Two bones to a goal, the joint between them in the plane it is in.
func _limb(sk: Skeleton3D, names: Array, goal: Transform3D, firm: float) -> void:
	var top: int = _bones[names[0]]
	var mid: int = _bones[names[1]]
	var end: int = _bones[names[2]]
	var a: Vector3 = sk.get_bone_global_pose(top).origin
	var b: Vector3 = sk.get_bone_global_pose(mid).origin
	var c: Vector3 = sk.get_bone_global_pose(end).origin
	var turn_now: Transform3D = turn_of(sk, end)
	var to: Vector3 = c.lerp(goal.origin, firm)
	var turn: Quaternion = turn_now.basis.get_rotation_quaternion().slerp(goal.basis.get_rotation_quaternion(), firm)
	var l1: float = a.distance_to(b)
	var l2: float = b.distance_to(c)
	var far: float = clampf(a.distance_to(to), absf(l1 - l2) + 0.001, (l1 + l2) * 0.9995)
	var way: Vector3 = (to - a).normalized()
	var side: Vector3 = (b - a) - way * way.dot(b - a)
	if side.length() < 0.0001:
		side = Vector3.UP.cross(way)
	side = side.normalized()
	var x: float = (l1 * l1 + far * far - l2 * l2) / (2.0 * far)
	var joint: Vector3 = a + way * x + side * sqrt(maxf(l1 * l1 - x * x, 0.0))
	var tip: Vector3 = a + way * far
	var plane_was: Vector3 = (b - a).cross(c - b)
	var plane: Vector3 = (joint - a).cross(tip - joint)
	if plane_was.length() < 0.00001 or plane.length() < 0.00001:
		plane_was = side.cross(way)
		plane = plane_was
	var top_now: Basis = sk.get_bone_global_pose(top).basis.orthonormalized()
	var mid_now: Basis = sk.get_bone_global_pose(mid).basis.orthonormalized()
	_turn(sk, top, _frame(joint - a, plane) * _frame(b - a, plane_was).inverse() * top_now)
	_turn(sk, mid, _frame(tip - joint, plane) * _frame(c - b, plane_was).inverse() * mid_now)
	_turn(sk, end, Basis(turn) * sk.get_bone_global_rest(end).basis.orthonormalized())


static func _frame(way: Vector3, plane: Vector3) -> Basis:
	var x: Vector3 = way.normalized()
	var z: Vector3 = (plane - x * x.dot(plane)).normalized()
	return Basis(x, z.cross(x), z)


func _turn(sk: Skeleton3D, bone: int, global: Basis) -> void:
	var up: Basis = sk.get_bone_global_pose(sk.get_bone_parent(bone)).basis.orthonormalized()
	sk.set_bone_pose_rotation(bone, (up.inverse() * global).get_rotation_quaternion())
