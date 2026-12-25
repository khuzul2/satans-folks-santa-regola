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


## Six wounds by real blows through ExactBody on any human body, as `foe` faces: gashes across the chest, both upper arms
## and a thigh, a stab in the belly, a crushed patch on the breast. Returns how many landed.
static func six(foe: CombatActor) -> int:
	var exact: ExactBody = ExactBody.of(foe)
	var front: Vector3 = foe.forward()
	var side: Vector3 = front.cross(Vector3.UP).normalized()
	var trunk: PackedVector3Array = line(foe.skeleton, DismemberRules.TORSO)
	var chest: Vector3 = trunk[0].lerp(trunk[1], 0.6)
	var eye: Vector3 = chest + front * 1.25 + Vector3(0.0, 0.3, 0.0)
	var flat: Vector3 = (side - Vector3.UP * 0.45).normalized()
	var landed: int = 0
	landed += int(cut(exact, eye, chest, front.cross(flat).normalized(), flat, Enums.BodyPart.TORSO))
	for limb: Array in [[DismemberRules.ARM_UP_L, Enums.BodyPart.ARM_L], [DismemberRules.ARM_UP_R, Enums.BodyPart.ARM_R],
			[DismemberRules.LEG_UP_L, Enums.BodyPart.LEG_L]]:
		var segment: int = limb[0]
		var part: Enums.BodyPart = limb[1]
		var bone: PackedVector3Array = line(foe.skeleton, segment)
		var mid: Vector3 = bone[0].lerp(bone[1], 0.55)
		var axis: Vector3 = (bone[1] - bone[0]).normalized()
		landed += int(cut(exact, mid + front * 1.2 + Vector3(0.0, 0.2, 0.0), mid, axis, axis.cross(front).normalized(), part))
	landed += int(poke(exact, eye, trunk[0].lerp(trunk[1], 0.15) + side * 0.07, ExactCuts.tuning().class_for(&"wpn_bow", Enums.TAG_PIERCE), Enums.BodyPart.TORSO))
	landed += int(poke(exact, eye, trunk[0].lerp(trunk[1], 0.72) - side * 0.11, ExactCuts.tuning().class_for(&"wpn_club", Enums.TAG_BLUNT), Enums.BodyPart.TORSO))
	exact.wounds.tick(0.0)
	return landed


static func line(sk: Skeleton3D, segment: int) -> PackedVector3Array:
	var ends: PackedVector3Array = ExactBody.bone_line(sk, segment)
	return PackedVector3Array([sk.global_transform * ends[0], sk.global_transform * ends[1]])


## A light sword blow whose blade, seen from `eye`, lies along `lie` over `at` and cuts along `sweep`.
static func cut(exact: ExactBody, eye: Vector3, at: Vector3, lie: Vector3, sweep: Vector3, part: Enums.BodyPart) -> bool:
	var near: Vector3 = at + (eye - at).normalized() * 0.18
	var lean: Vector3 = lie.normalized()
	var now: PackedVector3Array = PackedVector3Array([near - lean * 0.3, near + lean * 0.3])
	var before: PackedVector3Array = PackedVector3Array([now[0] - sweep * 0.15, now[1] - sweep * 0.15])
	var blow: BladePlane.Blow = BladePlane.make(before, now, eye, Vector3.UP)
	blow.contact = at
	blow.wound = ExactCuts.tuning().class_for(&"wpn_sword", Enums.TAG_SLASH)
	return land(exact, blow, part, Enums.TAG_SLASH)


## A point driven in at `at`, seen from `eye`.
static func poke(exact: ExactBody, eye: Vector3, at: Vector3, wound_class: ExactWoundClass, part: Enums.BodyPart) -> bool:
	return land(exact, BladePlane.point(eye, at - eye, at, wound_class), part, wound_class.tags)


static func land(exact: ExactBody, blow: BladePlane.Blow, part: Enums.BodyPart, tags: int) -> bool:
	var info: HitInfo = HitInfo.new()
	info.attacker_id = &"player"
	info.kind = Enums.MoveKind.LIGHT
	info.damage = 24.0
	info.tags = tags
	info.point = blow.contact
	info.direction = blow.contact - blow.eye
	var result: HitResult = HitResult.new()
	result.outcome = Enums.HitOutcome.HIT
	result.part = part
	result.damage_dealt = 24.0
	return exact.on_hit(blow, info, result)
