class_name ExactPiece
extends RefCounted
## The part an exact cut takes off (trial "exact cuts"): a limb or a head becomes a SeveredLimb (rigid body) carrying the
## sliced mesh; the upper half of a parted torso becomes a second skeleton that falls limp under its own ActorRagdoll,
## while the body's own ragdoll loses the bones that went with it.

const INFLUENCE_SHARE: float = 0.02      # a bone with less of a piece's skin than this is not simulated for it


static func make_limb(cutter: Dismemberment, result: MeshSlicer.Result, pose: Array[Transform3D], segment: int, bits: int,
		skin_material: Material, cut_material: Material, direction: Vector3, damage: float) -> SeveredLimb:
	var mesh: ArrayMesh = MeshSlicer.build(result.off, skin_material, cut_material)
	var tuning: DismemberTuning = cutter.tuning
	var rng: RandomNumberGenerator = Rng.stream(tuning.rng_stream)
	var rig: Skeleton3D = cutter.copy_rig(mesh)
	var mi: MeshInstance3D = rig.get_child(0) as MeshInstance3D
	_dress(mi, mesh, skin_material, cut_material)
	DismemberGuard.apply_mask(mi, cutter.physical_mask())
	var breaks: Array[ExactBrokenLimb] = _carry_breaks(cutter.get_parent(), rig)
	var skeleton: Skeleton3D = cutter.skeleton()
	# the box of the piece's own vertices as they are posed now, square to its bone
	var frame: Transform3D = skeleton.global_transform
	var bone: int = skeleton.find_bone(cutter.segment_map().bind_names[maxi(result.cap_bind, 0)])
	if bone >= 0:
		frame = frame * skeleton.get_bone_global_pose(bone)
	var basis: Basis = frame.basis.orthonormalized()
	var inverse: Basis = basis.inverse()
	var lo: Vector3 = Vector3(INF, INF, INF)
	var hi: Vector3 = Vector3(-INF, -INF, -INF)
	var skin: Dictionary = result.off[0]
	var shown: Array[Transform3D] = pose.duplicate()         # with a broken limb bent, as it is drawn
	var bind_names: PackedStringArray = cutter.segment_map().bind_names
	for broken: ExactBrokenLimb in breaks:
		var turned: Transform3D = broken.moved(skeleton.get_bone_global_pose(broken.bone))
		for i: int in range(shown.size()):
			var at: int = skeleton.find_bone(bind_names[i])
			while at >= 0 and at != broken.child:
				at = skeleton.get_bone_parent(at)
			if at >= 0:
				shown[i] = turned * shown[i]
	for p: Vector3 in _posed(skin, shown):
		var local: Vector3 = inverse * (skeleton.global_transform * p)
		lo = lo.min(local)
		hi = hi.max(local)
	var middle: Vector3 = (lo + hi) * 0.5
	var body_xf: Transform3D = Transform3D(basis, basis * middle)
	var mass_kg: float = 0.0
	for s: int in range(DismemberRules.SEGMENTS):
		if ((bits >> s) & 1) == 1 and s < tuning.segment_mass_kg.size():
			mass_kg += tuning.segment_mass_kg[s]
	var limb: SeveredLimb = SeveredLimb.new()
	limb.reduced_gore = DismemberGuard.reduced_gore
	limb.setup(segment, bits, rig, mi, hi - lo, mass_kg * 0.7, tuning)
	cutter.limb_parent().add_child(limb)
	limb.global_transform = body_xf
	rig.transform = body_xf.affine_inverse() * skeleton.global_transform
	limb.linear_velocity = DismemberRules.launch_velocity(direction, damage, rng, tuning)
	limb.angular_velocity = DismemberRules.launch_spin(rng, tuning)
	cutter.limbs_made += 1
	DismemberGuard.register(limb)
	return limb


## The upper half of a torso: returns the node holding it. `ragdoll` is the body's own (may be null).
static func make_torso(cutter: Dismemberment, result: MeshSlicer.Result, skin_material: Material, cut_material: Material,
		ragdoll: ActorRagdoll, push: Vector3) -> Node3D:
	var skeleton: Skeleton3D = cutter.skeleton()
	var names: PackedStringArray = cutter.segment_map().bind_names
	var upper: PackedStringArray = _simulated(skeleton, names, result.off_weight)
	_remap(result.off, skeleton, names, upper)
	var mesh: ArrayMesh = MeshSlicer.build(result.off, skin_material, cut_material)
	var rig: Skeleton3D = cutter.copy_rig(mesh)
	var mi: MeshInstance3D = rig.get_child(0) as MeshInstance3D
	_dress(mi, mesh, skin_material, cut_material)
	DismemberGuard.apply_mask(mi, cutter.physical_mask())
	var breaks: Array[ExactBrokenLimb] = _carry_breaks(cutter.get_parent(), rig)
	var holder: Node3D = Node3D.new()
	holder.name = "TorsoPiece"
	cutter.limb_parent().add_child(holder)
	holder.global_transform = skeleton.global_transform
	holder.add_child(rig)
	cutter.get_parent().tree_exiting.connect(holder.queue_free)      # the upper half goes when the corpse goes
	if ragdoll != null:
		ragdoll.write_pose(rig)
	var own: ActorRagdoll = ActorRagdoll.new()
	own.breaks = breaks
	own.start_piece(rig, push, upper)
	holder.set_meta(&"ragdoll", own)
	holder.set_meta(&"mesh", mi)
	# the body keeps only the bones that still carry it
	if ragdoll != null:
		ragdoll.hand_on_speed(own)
		var lower: PackedStringArray = _simulated(skeleton, names, result.keep_weight)
		_remap(result.keep, skeleton, names, lower)
		ragdoll.trim(lower)
	ExactPile.of(cutter).add_ragdoll(own)                # after the lower half is trimmed: the halves part from their overlap
	return holder


## The breaks of the body's limbs, carried onto `rig` (a copy of its skeleton): a piece keeps its broken limb.
static func _carry_breaks(actor: Node, rig: Skeleton3D) -> Array[ExactBrokenLimb]:
	var out: Array[ExactBrokenLimb] = []
	var held: Dictionary = actor.get_meta(ExactBody.BROKEN_META, {})
	for limb: ExactBrokenLimb in held.values():
		if not is_instance_valid(limb):
			continue
		var copy: ExactBrokenLimb = ExactBrokenLimb.new()
		copy.bone = limb.bone
		copy.child = limb.child
		copy.point = limb.point
		copy.turn = limb.turn
		rig.add_child(copy)
		out.append(copy)
	return out


static func _dress(mi: MeshInstance3D, mesh: ArrayMesh, skin_material: Material, cut_material: Material) -> void:
	mi.material_override = null
	for s: int in range(mesh.get_surface_count()):
		mi.set_surface_override_material(s, skin_material if s == 0 else cut_material)


## The ragdoll bones of one half: those whose own skin (with that of the unsimulated bones below) is enough of it.
static func _simulated(skeleton: Skeleton3D, bind_names: PackedStringArray, weight: PackedFloat32Array) -> PackedStringArray:
	var planned: PackedStringArray = PackedStringArray()
	for entry: ActorRagdoll.Spec in ActorRagdoll.plan():
		planned.append(entry.bone)
	var share: Dictionary[String, float] = {}
	var total: float = 0.0
	for bind: int in range(weight.size()):
		var bone: int = skeleton.find_bone(bind_names[bind])
		while bone >= 0 and not planned.has(skeleton.get_bone_name(bone)):
			bone = skeleton.get_bone_parent(bone)
		if bone >= 0:
			var key: String = skeleton.get_bone_name(bone)
			share[key] = share.get(key, 0.0) + weight[bind]
			total += weight[bind]
	var out: PackedStringArray = PackedStringArray()
	for key: String in share:
		if share[key] > total * INFLUENCE_SHARE:
			out.append(key)
	return out


## Skin left on a bone that is not simulated for this half is moved to the nearest simulated one (else it would stay
## hanging in the air where the bone was).
static func _remap(surfaces: Array, skeleton: Skeleton3D, bind_names: PackedStringArray, simulated: PackedStringArray) -> void:
	if simulated.is_empty():
		return
	var planned: PackedStringArray = PackedStringArray()
	for entry: ActorRagdoll.Spec in ActorRagdoll.plan():
		planned.append(entry.bone)
	var fallback: int = 0
	for i: int in range(bind_names.size()):
		if simulated.has(bind_names[i]):
			fallback = i
			break
	var to: PackedInt32Array = PackedInt32Array()
	for bind: int in range(bind_names.size()):
		var bone: int = skeleton.find_bone(bind_names[bind])
		while bone >= 0 and not planned.has(skeleton.get_bone_name(bone)):
			bone = skeleton.get_bone_parent(bone)
		to.append(bind if bone >= 0 and simulated.has(skeleton.get_bone_name(bone)) else fallback)
	for surface: Dictionary in surfaces:
		var bones: PackedInt32Array = surface["b"]
		for i: int in range(bones.size()):
			bones[i] = to[bones[i]]
		surface["b"] = bones


static func _posed(surface: Dictionary, pose: Array[Transform3D]) -> PackedVector3Array:
	var src: MeshSlicer.Source = MeshSlicer.Source.new()
	src.verts = surface["v"]
	src.bones = surface["b"]
	src.weights = surface["w"]
	src.stride = floori(float(src.bones.size()) / float(maxi(src.verts.size(), 1)))
	return MeshSlicer.skin(src, pose)
