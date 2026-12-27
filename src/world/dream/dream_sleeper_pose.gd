class_name DreamSleeperPose
extends SkeletonModifier3D
## What a sleeper's arms, back and head do, laid over their idle or sitting clip: the slow work of their day without
## a sound, the left hand holding a candle, the head bowed and turning a little after the player. Directions are in the
## skeleton's frame (the body faces +Z, its left is +X).

enum Act { SIT, HAMMER, SWEEP, SMOOTH, PRAY, GATHER, KNEAD }

const TURN_MAX: float = 0.75
const BOW: float = 0.26

var act: Act = Act.SIT
var time: float = 0.0
var turn: float = 0.0               # where the head is turned (radians, left positive)
var lift: float = 0.0               # ...and how far it comes up out of the bow
# Where the hands and the right elbow ended up (skeleton frame): a modifier's pose is gone again once the skin is
# drawn, so what the hands hold must be told here.
var hand_l: Vector3 = Vector3.ZERO
var hand_r: Vector3 = Vector3.ZERO
var elbow_r: Vector3 = Vector3.ZERO


func _process_modification() -> void:
	var sk: Skeleton3D = get_skeleton()
	if sk == null:
		return
	if act == Act.SIT:                  # his clips do the rest
		for bone: String in ["neck_01", "Head"]:
			_turn_bone(sk, bone, Basis(Vector3.UP, turn * 0.5))
		return
	var t: float = time
	var slow: float = sin(t * 0.9)
	var lean: float = 0.04
	var twist: float = 0.0
	match act:
		Act.HAMMER:
			# up slowly, down fast, and it stays a moment
			var k: float = fposmod(t, 2.6) / 2.6
			var high: float = smoothstep(0.1, 0.7, k) * (1.0 - smoothstep(0.76, 0.84, k))
			_arm(sk, "r", Vector3(-0.3, -0.75, 0.45).lerp(Vector3(-0.55, -0.1, 0.2), high),
					Vector3(0.15, -0.35, 0.95).lerp(Vector3(0.05, 0.95, 0.3), high))
			lean = 0.26 - 0.14 * high
		Act.SWEEP:
			_arm(sk, "r", Vector3(-0.15, -0.9, 0.3 + 0.15 * slow), Vector3(0.45 + 0.35 * slow, -0.55, 0.65))
			lean = 0.3
			twist = 0.22 * slow
		Act.SMOOTH:
			_arm(sk, "r", Vector3(-0.2, -0.75, 0.6), Vector3(0.15 - 0.45 * slow, -0.45, 0.85))
			lean = 0.34
			twist = 0.1 * slow
		Act.GATHER:
			var reach: float = 0.5 + 0.5 * sin(t * 0.55)
			_arm(sk, "r", Vector3(-0.15, -0.85, 0.5), Vector3(0.1, -0.9, 0.35).lerp(Vector3(0.1, -0.35, 0.9), 1.0 - reach))
			lean = 0.22 + 0.32 * reach
		Act.KNEAD:
			var push: float = sin(t * 2.1)
			_arm(sk, "r", Vector3(-0.22, -0.8, 0.4 + 0.22 * push), Vector3(0.18, -0.42 - 0.12 * push, 0.88))
			lean = 0.26 + 0.07 * push
		Act.PRAY:
			_arm(sk, "r", Vector3(-0.22, -0.9, 0.3), Vector3(0.55, 0.22, 0.75))
			lean = 0.06
	if act == Act.PRAY:
		_arm(sk, "l", Vector3(0.22, -0.9, 0.3), Vector3(-0.55, 0.22, 0.75))
	else:
		_arm(sk, "l", Vector3(0.28, -0.93, 0.18), Vector3(-0.12, 0.06, 1.0))
	_turn_bone(sk, "spine_01", Basis(Vector3.RIGHT, lean * 0.5) * Basis(Vector3.UP, twist * 0.5))
	_turn_bone(sk, "spine_03", Basis(Vector3.RIGHT, lean * 0.5) * Basis(Vector3.UP, twist * 0.5))
	var bow: float = BOW - 0.14 * lift - (lean * 0.5 if act != Act.PRAY else 0.0)
	for bone: String in ["neck_01", "Head"]:
		_turn_bone(sk, bone, Basis(Vector3.UP, turn * 0.5) * Basis(Vector3.RIGHT, bow * 0.5))
	hand_l = _origin(sk, "hand_l")
	hand_r = _origin(sk, "hand_r")
	elbow_r = _origin(sk, "lowerarm_r")


func _origin(sk: Skeleton3D, bone: String) -> Vector3:
	var b: int = sk.find_bone(bone)
	return sk.get_bone_global_pose(b).origin if b >= 0 else Vector3.ZERO


func _arm(sk: Skeleton3D, side: String, upper: Vector3, lower: Vector3) -> void:
	_aim(sk, "upperarm_" + side, "lowerarm_" + side, upper)
	_aim(sk, "lowerarm_" + side, "hand_" + side, lower)


## Swings `bone` (with all below it) until its child lies along `dir`.
func _aim(sk: Skeleton3D, bone: String, child: String, dir: Vector3) -> void:
	var b: int = sk.find_bone(bone)
	var c: int = sk.find_bone(child)
	if b < 0 or c < 0:
		return
	var at: Transform3D = sk.get_bone_global_pose(b)
	var now: Vector3 = (sk.get_bone_global_pose(c).origin - at.origin).normalized()
	var swing: Quaternion = Quaternion(now, dir.normalized())
	sk.set_bone_global_pose(b, Transform3D(Basis(swing) * at.basis, at.origin))


func _turn_bone(sk: Skeleton3D, bone: String, by: Basis) -> void:
	var b: int = sk.find_bone(bone)
	if b < 0:
		return
	var at: Transform3D = sk.get_bone_global_pose(b)
	sk.set_bone_global_pose(b, Transform3D(by * at.basis, at.origin))
