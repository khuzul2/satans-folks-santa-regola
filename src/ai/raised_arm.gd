class_name RaisedArm
extends SkeletonModifier3D
## A hand raised over the head, for the vote of the Regola: no clip of the library reads as one, so the right arm is turned
## by its bones after the standing clip has set them. Rig-independent: each bone is swung from where it points to where it
## should, as far as `weight` says, which rises by itself over `rise_s` (and falls again after `lower`).

const BONES: Array[StringName] = [&"upperarm_r", &"lowerarm_r", &"hand_r"]
# where the upper arm and the forearm point, in the body's own frame: its right is +X, its front -Z
const UPPER_TO: Vector3 = Vector3(0.35, 0.85, -0.3)
const LOWER_TO: Vector3 = Vector3(0.02, 1.0, -0.08)

var actor: Node3D
var weight: float = 0.0
var rise_s: float = 0.9

var _bones: Array[int] = []
var _fingers: Array[int] = []                # everything below the hand: open, or it reads as a threat
var _up: bool = true


## On this body, rising; null when it has no such arm.
static func raise(who: Node3D, p_rise_s: float) -> RaisedArm:
	var held: Variant = who.get(&"skeleton")
	if not held is Skeleton3D:
		return null
	var sk: Skeleton3D = held
	var arm: RaisedArm = RaisedArm.new()
	arm.name = "RaisedArm"
	arm.actor = who
	arm.rise_s = maxf(p_rise_s, 0.01)
	for bone: StringName in BONES:
		arm._bones.append(sk.find_bone(bone))
	if arm._bones.has(-1):
		arm.free()
		return null
	var below: Array[int] = [arm._bones[2]]
	while not below.is_empty():
		var bone_id: int = below.pop_back()
		for child: int in sk.get_bone_children(bone_id):
			arm._fingers.append(child)
			below.append(child)
	sk.add_child(arm)
	return arm


func lower() -> void:
	_up = false


func _process_modification_with_delta(delta: float) -> void:
	weight = move_toward(weight, 1.0 if _up else 0.0, delta / rise_s)
	apply_raise()
	if not _up and weight <= 0.0:
		queue_free()


func apply_raise() -> void:
	var sk: Skeleton3D = get_skeleton()
	if sk == null or not is_instance_valid(actor) or weight <= 0.001:
		return
	var to_skeleton: Basis = sk.global_transform.basis.orthonormalized().inverse() * actor.global_transform.basis.orthonormalized()
	var k: float = smoothstep(0.0, 1.0, weight)
	_swing(sk, _bones[0], _bones[1], (to_skeleton * UPPER_TO).normalized(), k)
	_swing(sk, _bones[1], _bones[2], (to_skeleton * LOWER_TO).normalized(), k)
	for finger: int in _fingers:
		var open: Quaternion = sk.get_bone_rest(finger).basis.get_rotation_quaternion()
		sk.set_bone_pose_rotation(finger, sk.get_bone_pose_rotation(finger).slerp(open, k))


## Turns `bone` so that the line to its `child` points towards `to` (skeleton space), `k` of the way there.
func _swing(sk: Skeleton3D, bone: int, child: int, to: Vector3, k: float) -> void:
	var now: Transform3D = sk.get_bone_global_pose(bone)
	var from: Vector3 = (sk.get_bone_global_pose(child).origin - now.origin).normalized()
	if from.is_zero_approx() or from.dot(to) < -0.999:
		return
	var turn: Basis = Basis(Quaternion.IDENTITY.slerp(Quaternion(from, to), k))
	var parent_basis: Basis = sk.get_bone_global_pose(sk.get_bone_parent(bone)).basis.orthonormalized()
	sk.set_bone_pose_rotation(bone, (parent_basis.inverse() * (turn * now.basis.orthonormalized())).get_rotation_quaternion())
