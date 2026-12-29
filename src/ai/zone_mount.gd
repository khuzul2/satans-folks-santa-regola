class_name ZoneMount
extends BoneAttachment3D
## A bone attachment that carries one hit zone and hands it the bone's pose without its skew (P3-N): an animation or a
## forged rest pose may scale a bone a few percent on one axis, and Jolt refuses a non-uniform scale on a body (it logs an
## error on every physics step and stalls the frame). The zone is top level; each tick it takes the bone's position and
## rotation and the mean of the bone's scale, so the shape sizes are what the zone builder baked and the scale is uniform.

var zone: Node3D
var gaze: Gaze = null                 # what turns this bone after the clip (CombatActor), or null


func _physics_process(_delta: float) -> void:
	sync_zone()


func sync_zone() -> void:
	if zone == null or not is_instance_valid(zone) or not is_inside_tree():
		return
	var xf: Transform3D = gaze.unturned(bone_idx, global_transform) if is_instance_valid(gaze) else global_transform
	var det: float = absf(xf.basis.determinant())
	var uniform: float = pow(det, 1.0 / 3.0) if det > 0.000001 else 1.0
	zone.global_transform = Transform3D(xf.basis.orthonormalized().scaled(Vector3.ONE * uniform), xf.origin)
