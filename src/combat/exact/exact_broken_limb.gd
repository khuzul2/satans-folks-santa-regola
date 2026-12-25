class_name ExactBrokenLimb
extends SkeletonModifier3D
## A bone broken by a club (trial "exact cuts"), for looks only: the joint past the break, and with it everything below, is
## turned about the break, which rides on the struck bone. The skin of the struck bone beyond the break is bent in the mesh
## (ExactDent.bent). It runs after every other modifier, so that it holds in the ragdoll too.

var bone: int = -1                     # the struck bone
var child: int = -1                    # the next joint, turned with everything below it
var point: Vector3 = Vector3.ZERO      # the break, in the struck bone's space
var turn: Basis = Basis.IDENTITY       # ... and the turn, in that space


## What the turn does to a pose (skeleton space) of `child` or of anything below it, with the struck bone at `struck`.
func moved(struck: Transform3D) -> Transform3D:
	var at: Vector3 = struck * point
	var basis: Basis = struck.basis.orthonormalized()
	var about: Basis = basis * turn * basis.inverse()
	return Transform3D(about, at - about * at)


## Whether this break turns the skeleton's bone `index`.
func turns(index: int) -> bool:
	var skeleton: Skeleton3D = get_skeleton()
	var at: int = index
	while at >= 0 and skeleton != null:
		if at == child:
			return true
		at = skeleton.get_bone_parent(at)
	return false


func _process_modification() -> void:
	var skeleton: Skeleton3D = get_skeleton()
	if skeleton == null or bone < 0 or child < 0:
		return
	skeleton.set_bone_global_pose(child, moved(skeleton.get_bone_global_pose(bone)) * skeleton.get_bone_global_pose(child))


func _physics_process(_delta: float) -> void:
	# a ragdoll's simulator is added at death, after this: it must still run before
	var skeleton: Skeleton3D = get_skeleton()
	if skeleton == null or get_index() == skeleton.get_child_count() - 1:
		return
	for i: int in range(get_index() + 1, skeleton.get_child_count()):
		if skeleton.get_child(i) is SkeletonModifier3D and not skeleton.get_child(i) is ExactBrokenLimb:
			skeleton.move_child(self, -1)
			return
