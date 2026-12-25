class_name FpSeen
extends RefCounted
## P3-V: how many skin vertices of one arm the player sees: CPU skinning, then shaders/inc/viewmodel.gdshaderinc for a 16:9 picture.

const ASPECT: float = 16.0 / 9.0


static func count(p: Player, side: StringName) -> int:
	return depths(p, side).size()


## The depth the view-model projection gives each skin vertex of the arm that is seen: the smaller, the bigger it is drawn.
static func depths(p: Player, side: StringName) -> PackedFloat32Array:
	var arms: FpArms = p.combat.rig.arms
	var sk: Skeleton3D = arms.skeleton
	var arrays: Array = arms.mesh.mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var per: int = int(bones.size() / float(verts.size()))
	var skin: Skin = arms.mesh.skin
	var xf: Array[Transform3D] = []
	var mine: Array[bool] = []
	for si: int in range(skin.get_bind_count()):
		var bi: int = skin.get_bind_bone(si)
		if bi < 0:
			bi = sk.find_bone(skin.get_bind_name(si))
		mine.append(sk.get_bone_name(bi).ends_with("_" + side))
		xf.append(sk.get_bone_global_pose(bi) * skin.get_bind_pose(si))
	var cam: Transform3D = p.camera.global_transform.affine_inverse() * sk.global_transform
	var feel: CombatFeel = p.combat.rig.feel
	var tw: float = tan(deg_to_rad(p.camera.fov * 0.5))
	var f: float = maxf(tw / tan(deg_to_rad(feel.vm_fov_deg * 0.5)), 1.0)
	var out: PackedFloat32Array = PackedFloat32Array()
	for vi: int in range(verts.size()):
		var pos: Vector3 = Vector3.ZERO
		var own: float = 0.0
		var total: float = 0.0
		for k: int in range(per):
			var w: float = weights[vi * per + k]
			if w <= 0.0:
				continue
			var slot: int = bones[vi * per + k]
			pos += (xf[slot] * verts[vi]) * w
			total += w
			if mine[slot]:
				own += w
		if total <= 0.0 or own < 0.5 * total:
			continue
		var at: Vector3 = cam * (pos / total)
		var depth: float = feel.vm_ref_depth_m * (f - 1.0) - at.z
		if depth <= 0.0:
			continue
		var k2: float = f * feel.vm_scale / (depth * tw)
		if absf(at.x * k2 / ASPECT) <= 1.0 and absf(at.y * k2) <= 1.0:
			out.append(depth)
	return out
