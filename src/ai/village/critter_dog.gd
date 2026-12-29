class_name CritterDog
extends CritterBird
## A dog's body (VillageDogs): as CritterBird, but the turn of the head is shared out over the neck, so that head and neck turn
## together over whatever the clip does.

const CHAIN: Array[String] = ["Neck1", "Neck2", "Neck3", "Head"]
const SHARE: Array[float] = [0.2, 0.2, 0.25, 0.35]

var _bones: PackedInt32Array = PackedInt32Array()
var _poses_of: Array[Quaternion] = []
var _up: Vector3 = Vector3.UP                 # the dog's up in the skeleton's own frame
var _turned: bool = false


func _init(scene: PackedScene, loops: Array[StringName]) -> void:
	super(scene, loops)
	if _skeleton == null:
		return
	for bone: String in CHAIN:
		var i: int = _skeleton.find_bone(bone)
		if i < 0:
			_bones.clear()
			return
		_bones.append(i)
		_poses_of.append(_skeleton.get_bone_pose_rotation(i))
	var to_dog: Basis = Basis.IDENTITY
	var n: Node = _skeleton
	while n != self:
		to_dog = (n as Node3D).transform.basis * to_dog
		n = n.get_parent()
	_up = (to_dog.orthonormalized().inverse() * Vector3.UP).normalized()


## Jumps to a clip at once, without a blend: for a dog that is set down.
func snap(n: StringName) -> void:
	clip = &""
	play(n, 1.0, 0.0)
	tick(0.0, true)


func tick(delta: float, pose: bool) -> void:
	clip_left_s -= delta
	held_s += delta
	if not pose or _anim == null:
		return
	_anim.advance(held_s)
	held_s = 0.0
	anim_steps += 1
	for k: int in range(_bones.size()):
		_poses_of[k] = _skeleton.get_bone_pose_rotation(_bones[k])
	_turned = false
	_turn_head()


func _turn_head() -> void:
	if _bones.is_empty():
		return
	if not watching or absf(look.x) < 0.001:
		if _turned:
			for k: int in range(_bones.size()):
				_skeleton.set_bone_pose_rotation(_bones[k], _poses_of[k])
			_turned = false
		return
	_turned = true
	for k: int in range(_bones.size()):
		var parent_i: int = _skeleton.get_bone_parent(_bones[k])
		var parent: Quaternion = _skeleton.get_bone_global_pose(parent_i).basis.get_rotation_quaternion() if parent_i >= 0 else Quaternion.IDENTITY
		var turn: Quaternion = Quaternion(_up, look.x * SHARE[k])
		_skeleton.set_bone_pose_rotation(_bones[k], parent.inverse() * turn * parent * _poses_of[k])
