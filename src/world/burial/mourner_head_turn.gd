class_name MournerHeadTurn
extends SkeletonModifier3D
## LOOK-5: turns a mourner toward the player after the pose clip has set them: neck and head by `yaw_deg`, the upper spine by
## `spine_deg` (positive to the mourner's left), as far as `weight` says. The head lifts a little from its bow.

const LIFT_DEG: float = 16.0
const LIFT_HOODED_DEG: float = 7.0
const NECK_SHARE: float = 0.45

var yaw_deg: float = 0.0
var spine_deg: float = 0.0
var lift_deg: float = LIFT_DEG
var weight: float = 0.0
var actor: Node3D

var _bones: Array[int] = []


func setup(a: Node3D, sk: Skeleton3D) -> bool:
	actor = a
	_bones = [sk.find_bone(&"spine_03"), sk.find_bone(&"neck_01"), sk.find_bone(&"Head")]
	return not _bones.has(-1)


func _process_modification_with_delta(_delta: float) -> void:
	apply_turn()


func apply_turn() -> void:
	var sk: Skeleton3D = get_skeleton()
	if sk == null or actor == null or weight <= 0.001:
		return
	var to_skeleton: Basis = sk.global_transform.basis.orthonormalized().inverse()
	var up: Vector3 = (to_skeleton * Vector3.UP).normalized()
	var right: Vector3 = (to_skeleton * actor.global_transform.basis.x).normalized()
	var yaws: Array[float] = [spine_deg, yaw_deg * NECK_SHARE, yaw_deg * (1.0 - NECK_SHARE)]
	var lifts: Array[float] = [0.0, lift_deg * NECK_SHARE, lift_deg * (1.0 - NECK_SHARE)]
	for i: int in range(_bones.size()):
		var turn: Basis = Basis(up, deg_to_rad(yaws[i] * weight)) * Basis(right, deg_to_rad(lifts[i] * weight))
		var bone: int = _bones[i]
		var parent: int = sk.get_bone_parent(bone)
		var parent_basis: Basis = sk.get_bone_global_pose(parent).basis.orthonormalized()
		var now: Basis = sk.get_bone_global_pose(bone).basis.orthonormalized()
		sk.set_bone_pose_rotation(bone, (parent_basis.inverse() * (turn * now)).get_rotation_quaternion())
