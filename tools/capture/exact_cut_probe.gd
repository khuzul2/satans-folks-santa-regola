class_name ExactCutProbe
extends RefCounted
## Hand-made wounds and blows of the exact-cuts trial, for its capture and frame-time scenes.


## A wound through the surface points that lie behind `line` (x, y in rest space), seen along `dir`; null when none do.
static func wound(body: MeshInstance3D, arrays: Array, line: PackedVector2Array, dir: Vector3, half_width: float,
		depth: float, age_s: float) -> ExactWound:
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var w: ExactWound = ExactWound.new()
	w.half_width_m = half_width
	w.depth = depth
	w.age_s = age_s
	var mid_vertex: int = -1
	for i: int in range(line.size()):
		var from: Vector3 = Vector3(line[i].x, line[i].y, 0.0) - dir
		var best: float = 1e9
		var best_point: Vector3 = Vector3.ZERO
		var best_normal: Vector3 = -dir
		var best_vertex: int = 0
		for t: int in range(0, index.size(), 3):
			var hit: Variant = Geometry3D.ray_intersects_triangle(from, dir, verts[index[t]], verts[index[t + 1]], verts[index[t + 2]])
			if hit == null:
				continue
			var at: Vector3 = hit
			var d: float = from.distance_to(at)
			if d < best:
				best = d
				best_point = at
				best_normal = (normals[index[t]] + normals[index[t + 1]] + normals[index[t + 2]]).normalized()
				best_vertex = index[t]
		if best > 1e8:
			continue
		w.points.append(best_point)
		w.normals.append(best_normal)
		if i == floori(float(line.size()) / 2.0) or mid_vertex < 0:
			mid_vertex = best_vertex
	if w.points.is_empty():
		return null
	w.bone = _main_bone(body, arrays, mid_vertex)
	return w


static func _main_bone(body: MeshInstance3D, arrays: Array, vertex: int) -> int:
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var stride: int = floori(float(bones.size()) / float(verts.size()))
	var best: int = 0
	for j: int in range(1, stride):
		if weights[vertex * stride + j] > weights[vertex * stride + best]:
			best = j
	var bind: int = bones[vertex * stride + best]
	var skin: Skin = body.skin
	var sk: Skeleton3D = body.get_parent() as Skeleton3D
	var bone_name: StringName = skin.get_bind_name(bind)
	return sk.find_bone(bone_name) if bone_name != &"" else skin.get_bind_bone(bind)


## Takes the brigand's right upper arm off with a flat blow, as a killing blow in Ire would, seen from `eye`.
static func sever_right_arm(foe: CombatActor, exact_body: ExactBody, eye: Vector3) -> void:
	var sk: Skeleton3D = foe.skeleton
	var line: PackedVector3Array = ExactBody.bone_line(sk, DismemberRules.ARM_UP_R)
	var middle: Vector3 = sk.global_transform * line[0].lerp(line[1], 0.5)
	var axis: Vector3 = (sk.global_transform.basis * (line[1] - line[0])).normalized()
	var blow: BladePlane.Blow = BladePlane.Blow.new()
	blow.plane = Plane((axis + Vector3(0.0, 0.25, 0.2)).normalized(), middle)
	blow.along = axis.cross(Vector3.BACK).normalized()
	blow.eye = eye
	blow.contact = middle
	blow.wound = ExactCuts.tuning().class_for(&"wpn_sword", Content.weapon(&"wpn_sword").tags)
	blow.may_sever = true
	var info: HitInfo = HitInfo.new()
	info.kind = Enums.MoveKind.HEAVY
	info.damage = 42.0
	info.tags = Content.weapon(&"wpn_sword").tags
	info.is_ire = true
	info.direction = -axis
	var result: HitResult = HitResult.new()
	result.outcome = Enums.HitOutcome.HIT
	result.part = Enums.BodyPart.ARM_R
	result.killed = true
	result.wants_sever = true
	result.damage_dealt = 40.0
	foe.disarm(Vector3.LEFT)
	exact_body.on_hit(blow, info, result)
