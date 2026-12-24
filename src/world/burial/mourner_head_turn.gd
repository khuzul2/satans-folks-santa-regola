class_name MournerHeadTurn
extends SkeletonModifier3D
## LOOK-5: turns the neck and head of a mourner toward the player, after the pose clip has set them. The director sets `yaw_deg`
## (positive to the mourner's left) and `weight`; the head lifts from its bow as it turns.

const LIFT_DEG: float = 20.0
const NECK_SHARE: float = 0.45

var yaw_deg: float = 0.0
var weight: float = 0.0
var actor: Node3D

var _bones: Array[int] = []


func setup(a: Node3D, sk: Skeleton3D) -> bool:
	actor = a
	_bones = [sk.find_bone(&"neck_01"), sk.find_bone(&"Head")]
	return _bones[0] >= 0 and _bones[1] >= 0


func _process_modification_with_delta(_delta: float) -> void:
	apply_turn()


func apply_turn() -> void:
	var sk: Skeleton3D = get_skeleton()
	if sk == null or actor == null or weight <= 0.001:
		return
	var to_skeleton: Basis = sk.global_transform.basis.orthonormalized().inverse()
	var up: Vector3 = (to_skeleton * Vector3.UP).normalized()
	var right: Vector3 = (to_skeleton * actor.global_transform.basis.x).normalized()
	var shares: Array[float] = [NECK_SHARE, 1.0 - NECK_SHARE]
	for i: int in range(_bones.size()):
		var turn: Basis = Basis(up, deg_to_rad(yaw_deg * weight * shares[i])) * Basis(right, deg_to_rad(LIFT_DEG * weight * shares[i]))
		var bone: int = _bones[i]
		var parent: int = sk.get_bone_parent(bone)
		var parent_basis: Basis = sk.get_bone_global_pose(parent).basis.orthonormalized()
		var now: Basis = sk.get_bone_global_pose(bone).basis.orthonormalized()
		sk.set_bone_pose_rotation(bone, (parent_basis.inverse() * (turn * now)).get_rotation_quaternion())
