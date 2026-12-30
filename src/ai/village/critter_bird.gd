class_name CritterBird
extends Node3D
## One bird's body (VillageRavens, VillageHens): the model, its clips stepped by hand at the rate its owner sets, and the head
## turned over whatever the clip does. The node's origin is between the feet; it faces -Z.

var clip: StringName = &""
var clip_left_s: float = 0.0             # of a clip that does not loop
var held_s: float = 0.0                  # clip time not yet given to the skeleton
var look: Vector2 = Vector2.ZERO         # the head, off the body: yaw, pitch (rad)
var anim_steps: int = 0
var posed_tick: int = -1000              # the owner's tick its skeleton was last posed
var watching: bool = false               # the head is held over the clip's own looking about

var _anim: AnimationPlayer
var _skeleton: Skeleton3D
var _head: int = -1
var _neck: int = -1
var _clip_pose: Quaternion = Quaternion.IDENTITY


func _init(scene: PackedScene, loops: Array[StringName]) -> void:
	var model: Node3D = scene.instantiate() as Node3D
	add_child(model)
	RainCover.leave_out(model)
	var players: Array[Node] = model.find_children("*", "AnimationPlayer", true, false)
	if not players.is_empty():
		_anim = players[0] as AnimationPlayer
		_anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		for n: StringName in loops:
			if _anim.has_animation(n):
				_anim.get_animation(n).loop_mode = Animation.LOOP_LINEAR
	var skeletons: Array[Node] = model.find_children("*", "Skeleton3D", true, false)
	if not skeletons.is_empty():
		_skeleton = skeletons[0] as Skeleton3D
		_head = _skeleton.find_bone("Head")
		if _head >= 0:
			_neck = _skeleton.get_bone_parent(_head)
			_clip_pose = _skeleton.get_bone_pose_rotation(_head)


func length_of(n: StringName) -> float:
	return _anim.get_animation(n).length if _anim != null and _anim.has_animation(n) else 0.0


## Plays `n` at `speed` (below 0: backwards). A looped clip already going only changes its speed.
func play(n: StringName, speed: float = 1.0, blend_s: float = 0.15) -> void:
	if _anim == null or not _anim.has_animation(n):
		return
	_anim.speed_scale = speed
	if n == clip and _anim.get_animation(n).loop_mode != Animation.LOOP_NONE:
		return
	clip = n
	clip_left_s = _anim.get_animation(n).length / maxf(absf(speed), 0.01)
	held_s = 0.0
	_anim.play(n, blend_s)
	_anim.seek(_anim.get_animation(n).length if speed < 0.0 else 0.0, false)


## Jumps into the clip in hand, so that no two birds move in step.
func offset(seconds: float) -> void:
	held_s += seconds


## `delta` passes; the skeleton is posed only when `pose` says so.
func tick(delta: float, pose: bool) -> void:
	clip_left_s -= delta
	held_s += delta
	if not pose or _anim == null:
		return
	_anim.advance(held_s)
	held_s = 0.0
	anim_steps += 1
	if _head >= 0:
		_clip_pose = _skeleton.get_bone_pose_rotation(_head)
		_turn_head()


func turn_head(to: Vector2, watch: bool) -> void:
	if to == look and watch == watching:
		return
	look = to
	watching = watch
	_turn_head()


func _turn_head() -> void:
	if _head < 0:
		return
	if not watching:
		_skeleton.set_bone_pose_rotation(_head, _clip_pose)
		return
	var parent: Quaternion = _skeleton.get_bone_global_pose(_neck).basis.get_rotation_quaternion() if _neck >= 0 else Quaternion.IDENTITY
	var turn: Quaternion = Quaternion(Vector3.UP, look.x) * Quaternion(Vector3.RIGHT, look.y)
	_skeleton.set_bone_pose_rotation(_head, parent.inverse() * turn * parent * _skeleton.get_bone_rest(_head).basis.get_rotation_quaternion())


## The head's bone in the body's frame.
func head_position() -> Vector3:
	if _head < 0:
		return Vector3.UP * 0.3
	return _skeleton.get_bone_global_pose(_head).origin


func head_forward() -> Vector3:
	if _head < 0:
		return Vector3.FORWARD
	var turned: Basis = _skeleton.get_bone_global_pose(_head).basis * _skeleton.get_bone_global_rest(_head).basis.inverse()
	return turned * Vector3.FORWARD


func bone_position(bone: String) -> Vector3:
	var i: int = _skeleton.find_bone(bone)
	return _skeleton.get_bone_global_pose(i).origin if i >= 0 else Vector3.INF
