class_name InfantArmsPose
extends SkeletonModifier3D
## The upper body of a woman with an infant in her arms, over whatever her legs do. After the animation has posed her, trunk, neck, head, arms
## and fingers take the pose of the Hold_Infant clips; pelvis and legs stay the body clip's. The step's give is in time with the feet (their
## `footstep_l` marker), and where the body clip leans or turns the hips another way (a bench, a kneeling prayer) the trunk stands upright on
## them all the same. When she comes to a stand, walks on or looks down, the pose goes over in FADE_S and never jumps. A child of the skeleton,
## made by InfantInArms.

const STAND: StringName = &"Hold_Infant"
const WALK: StringName = &"Hold_Infant_Walk"
const LOOK: StringName = &"Hold_Infant_Look"
const STEP: StringName = &"footstep_l"
const PELVIS: StringName = &"pelvis"
const TRUNK: StringName = &"spine_01"                    # the first bone that is the layer's
const LEGS: Array[String] = ["root", "pelvis", "thigh", "calf", "foot", "ball"]
const FADE_S: float = 0.4
const DRIFT_S: float = 0.1                              # farther from the body's own playhead than this: taken from it at once
const DRIFT_GAIN: float = 3.0                           # ...else drawn to it by this share a second

var animator: ActorAnimator
var clip: StringName = &""                              # what the layer plays now...
var at_s: float = 0.0                                   # ...and where in it

var _bones: Dictionary[StringName, PackedInt32Array] = {}     # clip -> the skeleton's bones, track by track (-1: not the layer's)
var _pelvis: int = -1
var _trunk: int = -1
var _hips: Dictionary[StringName, int] = {}             # clip -> its track of the pelvis
var _shown: Dictionary[int, Quaternion] = {}            # the pose last made
var _from: Dictionary[int, Quaternion] = {}             # ...and the one the fade began with
var _fade_s: float = FADE_S
var _look_asked: bool = false


func setup(sk: Skeleton3D, p_animator: ActorAnimator) -> bool:
	animator = p_animator
	_pelvis = sk.find_bone(PELVIS)
	_trunk = sk.find_bone(TRUNK)
	for name: StringName in [STAND, WALK, LOOK]:
		var animation: Animation = animator.animation_of(name)
		if animation == null or _pelvis < 0 or _trunk < 0:
			return false
		var bones: PackedInt32Array = PackedInt32Array()
		_hips[name] = -1
		for i: int in range(animation.get_track_count()):
			var bone: String = String(animation.track_get_path(i).get_concatenated_subnames())
			var turns: bool = animation.track_get_type(i) == Animation.TYPE_ROTATION_3D
			if turns and bone == String(PELVIS):
				_hips[name] = i
			bones.append(sk.find_bone(bone) if turns and not LEGS.any(func(leg: String) -> bool: return bone.begins_with(leg)) else -1)
		_bones[name] = bones
	return true


## She looks down at the child once, as soon as she stands.
func look() -> void:
	_look_asked = true


func is_looking() -> bool:
	return clip == LOOK


func _process_modification_with_delta(delta: float) -> void:
	var sk: Skeleton3D = get_skeleton()
	if sk == null or animator == null or _bones.is_empty():
		return
	_choose(delta)
	_pose(sk, delta)


## The clip and the time in it: the body's own when that is a hold clip, in step with a gait, else standing.
func _choose(delta: float) -> void:
	var body: Animation = animator.animation_of(animator.current)
	var to: StringName = STAND
	var theirs: float = -1.0                             # the time the body clip gives, if it does
	if _bones.has(animator.current):
		to = animator.current
		theirs = animator.playhead()
	elif body != null and body.has_marker(STEP):
		to = WALK
		var walk: Animation = animator.animation_of(WALK)
		theirs = walk.get_marker_time(STEP) + (animator.playhead() - body.get_marker_time(STEP)) / body.length * walk.length
	elif _look_asked or (clip == LOOK and at_s < animator.length_of(LOOK)):
		to = LOOK
	_look_asked = _look_asked and to != LOOK
	var length: float = animator.length_of(to)
	if to != clip:
		_from = _shown.duplicate()
		_fade_s = 0.0
		at_s = 0.0                                       # Look begins and ends as Hold_Infant begins
		clip = to
	else:
		var rate: float = 1.0
		if theirs >= 0.0:
			rate = animator.speed * length / maxf(body.length, 0.01)
		at_s += delta * rate
	if theirs >= 0.0:
		theirs = fposmod(theirs, length) if to != LOOK else minf(theirs, length)
		var off: float = theirs - at_s
		if to != LOOK:
			off = wrapf(off, -length * 0.5, length * 0.5)
		at_s += off if absf(off) > DRIFT_S or _fade_s == 0.0 else off * minf(delta * DRIFT_GAIN, 1.0)
	at_s = fposmod(at_s, length) if to != LOOK else clampf(at_s, 0.0, length)


func _pose(sk: Skeleton3D, delta: float) -> void:
	var animation: Animation = animator.animation_of(clip)
	var bones: PackedInt32Array = _bones[clip]
	_fade_s += delta
	var share: float = 1.0 if _from.is_empty() else smoothstep(0.0, 1.0, _fade_s / FADE_S)
	for i: int in range(bones.size()):
		var bone: int = bones[i]
		if bone < 0:
			continue
		var turn: Quaternion = animation.rotation_track_interpolate(i, at_s)
		if bone == _trunk:
			turn = _upright(sk, animation) * turn
		if share < 1.0 and _from.has(bone):
			turn = _from[bone].slerp(turn, share)
		_shown[bone] = turn
		sk.set_bone_pose_rotation(bone, turn)


## What the first bone of the trunk is turned by on hips that are not the hold clip's: of the difference only the turn about the upright stays.
func _upright(sk: Skeleton3D, animation: Animation) -> Quaternion:
	if _hips[clip] < 0:
		return Quaternion.IDENTITY
	var under: Quaternion = sk.get_bone_global_pose(sk.get_bone_parent(_pelvis)).basis.get_rotation_quaternion()
	var theirs: Quaternion = under * animation.rotation_track_interpolate(_hips[clip], at_s)
	var now: Quaternion = sk.get_bone_global_pose(_pelvis).basis.get_rotation_quaternion()
	var off: Quaternion = now * theirs.inverse()
	var up: Vector3 = (sk.global_transform.basis.orthonormalized().inverse() * Vector3.UP).normalized()
	var about: Vector3 = up * Vector3(off.x, off.y, off.z).dot(up)
	var yaw: Quaternion = Quaternion(about.x, about.y, about.z, off.w)
	if yaw.length_squared() < 0.0001:
		return Quaternion.IDENTITY
	return now.inverse() * yaw.normalized() * theirs
