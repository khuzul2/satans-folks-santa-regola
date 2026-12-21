class_name ActorHitLean
extends SkeletonModifier3D
## The spring lean of an NPC that is hit (AN-5): after the animation has set the pose, spine and pelvis are tipped by `lean_vec`
## (`lean_vec`), the head by
## `head_mult` of it, and a hit leg buckles at the knee. The spring itself runs in ActorAnimator.tick (so it follows the frame the
## animation follows); this node only applies what it is given. Rotations are made in skeleton space and turned into bone-local ones.

var lean_vec: Vector3 = Vector3.ZERO        # skeleton space, perpendicular to `up_dir`: its direction is where the top of the body goes, its length the angle in degrees
var pelvis_mult: float = 1.0
var spine_mult: float = 1.0
var head_mult: float = 0.4
var buckle: float = 0.0                     # 0..1 of the knee bend of `buckle_leg`
var buckle_deg: float = 0.0
var buckle_leg_left: bool = true
var up_dir: Vector3 = Vector3.UP            # world up in skeleton space
var forward_dir: Vector3 = Vector3.FORWARD  # actor forward in skeleton space

var _pelvis: int = -1
var _spines: Array[int] = []
var _head: Array[int] = []
var _legs: Dictionary[bool, Array] = {}     # left? -> [thigh, calf]
var _share_pelvis: float = 0.1
var _share_spine: float = 0.9
var calf_ratio: float = 1.8


## Finds the bones of `sk`; false when it has no spine (then the node does nothing).
func setup(sk: Skeleton3D, share_pelvis: float, share_spine: float) -> bool:
	_share_pelvis = share_pelvis
	_share_spine = share_spine
	for i: int in range(sk.get_bone_count()):
		var n: String = sk.get_bone_name(i).to_lower()
		if n == "pelvis" or n == "hips":
			_pelvis = i
		elif n.begins_with("spine"):
			_spines.append(i)
		elif n.begins_with("neck") or n == "head":
			_head.append(i)
	_legs[true] = [sk.find_bone(&"thigh_l"), sk.find_bone(&"calf_l")]
	_legs[false] = [sk.find_bone(&"thigh_r"), sk.find_bone(&"calf_r")]
	return not _spines.is_empty()


func is_at_rest() -> bool:
	return lean_vec.length_squared() < 0.0004 and absf(buckle) < 0.002


func _process_modification_with_delta(_delta: float) -> void:
	apply_lean()


## Tips the bones by the current lean. Run by the skeleton every frame after the animation; tests that step the AnimationTree by hand call it
## themselves (Skeleton3D.advance does not reach it there).


func apply_lean() -> void:
	var sk: Skeleton3D = get_skeleton()
	if sk == null or is_at_rest():
		return
	var d: Vector3 = lean_vec
	var deg: float = d.length()
	if deg > 0.01:
		var axis: Vector3 = up_dir.cross(d.normalized()).normalized()
		var rad: float = deg_to_rad(deg)
		if _pelvis >= 0:
			_tip(sk, _pelvis, axis, rad * _share_pelvis * pelvis_mult)
		var each: float = _share_spine / float(_spines.size())
		for i: int in _spines:
			_tip(sk, i, axis, rad * each * spine_mult)
		var heads: float = float(_head.size())
		for i: int in _head:
			_tip(sk, i, axis, rad * head_mult / maxf(heads, 1.0))
	if absf(buckle) > 0.002 and buckle_deg > 0.0:
		var leg: Array = _legs[buckle_leg_left]
		var thigh: int = leg[0]
		var calf: int = leg[1]
		if thigh >= 0 and calf >= 0:
			var side: Vector3 = up_dir.cross(forward_dir).normalized()        # rotating `up` about it tips the top forward
			var a: float = deg_to_rad(buckle_deg) * buckle
			_tip(sk, thigh, side, -a)                                           # knee forward
			_tip(sk, calf, side, a * calf_ratio)                                       # shin back


## Turns bone `idx` by `rad` about `axis` (skeleton space), keeping its position.
func _tip(sk: Skeleton3D, idx: int, axis: Vector3, rad: float) -> void:
	if absf(rad) < 0.00001 or axis.length_squared() < 0.5:
		return
	var parent: int = sk.get_bone_parent(idx)
	var g: Basis = sk.get_bone_global_pose(idx).basis.orthonormalized()
	var pg: Basis = sk.get_bone_global_pose(parent).basis.orthonormalized() if parent >= 0 else Basis.IDENTITY
	var turned: Basis = Basis(Quaternion(axis, rad)) * g
	sk.set_bone_pose_rotation(idx, (pg.inverse() * turned).get_rotation_quaternion())
