class_name ExactSmashLook
extends RefCounted
## What makes a club's blow read from where one fights (trial "exact cuts"), worked out with the blow on its worker thread.
## A blow to the head is put where it is seen, on the brow; one that kills caves in the crown above one eye, which is lost
## under the blood (ExactWound.way: that eye, ExactWound.cave: the way the bone goes in, ExactWound.face: what stays whole). A limb broken by a killing blow
## bends far at its break, and the sleeve or the leg is torn open round it (`tear`).

const DRENCH: float = 2.0                  # ExactWound.stretch of a crush that runs over an eye (read by the shader) ...
const BEATEN_GEAR: float = 3.0             # ... and of one that only met gear
const GEAR_HALF_WIDTH_M: float = 0.066
const CROWN_UP_M: float = 0.150            # above the head bone: where the skull of a killing blow caves in ...
const BROW_UP_M: float = 0.118             # ... and where any other blow to the head shows
const EYE_UP_M: float = 0.072
const FACE_UP_M: float = 0.100             # above the head bone: below this the face is left whole by a caved crown
const CROWN_AHEAD: float = 1.3             # x the way down: a hidden crown is found from in front and above, under any brim
const OFF_MIDDLE_M: float = 0.042          # to the side that was struck
const CAVE_DOWN: float = 1.0               # x the way down, beside the way in: the top of the head is what goes
const SKULL_HALF_WIDTH_M: float = 0.064
const SKULL_DENT_M: float = 0.062
const SKULL_DENT_RADIUS_M: float = 0.115
const SKULL_OVER_M: float = 0.085          # hair and a hood go in with the bone
const SKULL_OVER_END_M: float = 0.135
const TEAR_HALF_WIDTH_M: float = 0.010
const TEAR_POINTS: int = 8
const TEAR_GAP_RAD: float = 4.0            # under half of the way round: the rest of the sleeve and skin holds, unbroken
const TEAR_REACH_M: float = 0.13           # nothing farther from the bone than this is the limb's own
const TEAR_RAGGED_M: float = 0.007         # a zigzag, never a ring: a ring reads as a sawn stump


## Moves a crush on the head to where it shows. `body` is the planner of the blow (its pose snapshot), `segment_map` and the
## rest as ExactBody._crush has them. Changes `made` and the first of `body.last_posed`.
static func place_head(body: ExactBody, made: ExactWound, src: MeshSlicer.Source, posed: PackedVector3Array,
		to_skel: Transform3D, blow: BladePlane.Blow, killed: bool, heavy: bool) -> void:
	var bone: int = body._bone_id("Head")
	if bone < 0 or (heavy and not killed):
		return
	var head: Vector3 = body._bone_pose(bone).origin
	var eye: Vector3 = to_skel * blow.eye
	var forward: Vector3 = head - eye
	forward.y = 0.0
	var right: Vector3 = forward.normalized().cross(Vector3.UP)
	var side: float = signf((body.last_posed[0] - head).dot(right))
	if side == 0.0:
		side = 1.0
	var up_m: float = CROWN_UP_M if killed else BROW_UP_M
	var spot: ExactBody.Spot = _seen(body, src, posed, eye, head + Vector3.UP * up_m + right * side * OFF_MIDDLE_M)
	if spot == null and killed:                       # (a hat or a helm hides the crown from the eyes: under it, from in front)
		spot = _on_crown(body, src, posed, head + Vector3.UP * CROWN_UP_M + right * side * OFF_MIDDLE_M,
				(Vector3.UP - forward.normalized() * CROWN_AHEAD).normalized())
	if spot == null and killed:
		spot = _seen(body, src, posed, eye, head + Vector3.UP * BROW_UP_M + right * side * OFF_MIDDLE_M)
	if spot == null:
		return
	made.points = PackedVector3Array([spot.rest])
	made.normals = PackedVector3Array([spot.normal])
	made.bone = bone
	body.last_posed[0] = spot.posed
	if not killed:
		made.mark = true                              # even a tap splits a brow, and it runs
		return
	var eye_spot: ExactBody.Spot = _seen(body, src, posed, eye, head + Vector3.UP * EYE_UP_M + right * side * OFF_MIDDLE_M)
	if eye_spot != null:
		made.way = eye_spot.rest
		made.stretch = DRENCH
	made.half_width_m = SKULL_HALF_WIDTH_M
	made.mark = true
	made.force = 1.0
	made.on_gear = true                               # the hood, the hair and the eye are drenched with the rest
	var up: Vector3 = ExactBody._rest_dir(src, posed, spot.tri, Vector3.UP)
	made.cave = (spot.normal + up * CAVE_DOWN).normalized() if up != Vector3.ZERO else spot.normal
	made.face = _face_level(body, bone)


## The level under which a killing blow leaves the face as it is (rest space of the worn mesh); none without the head's bind.
static func _face_level(body: ExactBody, bone: int) -> Plane:
	var map: SegmentMap = body._segment_map()
	for i: int in range(map.bind_names.size()):
		if body._bone_id(map.bind_names[i]) == bone:
			var up: Vector3 = (body._bone_pose(bone).basis * map.bind_pose(i).basis).orthonormalized().inverse() * Vector3.UP
			return Plane(up, map.bind_pose(i).affine_inverse().origin + up * FACE_UP_M)
	return Plane()


## The skin, hair or hood of the head met coming down on `at` from `from_way`, under whatever gear lies over it.
static func _on_crown(body: ExactBody, src: MeshSlicer.Source, posed: PackedVector3Array, at: Vector3, from_way: Vector3) -> ExactBody.Spot:
	var from: Vector3 = at + from_way * 0.4
	var best: float = INF
	var best_t: int = -1
	var found: Vector3 = Vector3.ZERO
	body._all_posed()
	for t: int in range(src.tri_seg.size()):
		if src.tri_seg[t] != DismemberRules.HEAD or src.tri_cap[t] >= 0 or src.colors[src.indices[t * 3]].a < 0.5:
			continue
		var a: Vector3 = posed[src.indices[t * 3]]
		var b: Vector3 = posed[src.indices[t * 3 + 1]]
		var c: Vector3 = posed[src.indices[t * 3 + 2]]
		if (c - a).cross(b - a).dot(from_way) <= 0.0:
			continue
		var hit: Variant = Geometry3D.ray_intersects_triangle(from, -from_way, a, b, c)
		if hit != null:
			var p: Vector3 = hit
			if from.distance_to(p) < best:
				best = from.distance_to(p)
				best_t = t
				found = p
	return body._spot(src, posed, best_t, found) if best_t >= 0 else null


static func _seen(body: ExactBody, src: MeshSlicer.Source, posed: PackedVector3Array, eye: Vector3, at: Vector3) -> ExactBody.Spot:
	return body._meet(src, posed, eye, (at - eye).normalized(), 0.05)


## The dent of a skull caved in: deeper and wider than any other, flat at the bottom, and what lies on the head goes with it.
static func dent_skull(made: ExactWound, dent: ExactDent.Dent) -> void:
	if made.cave == Vector3.ZERO:
		return
	dent.out = made.cave
	dent.face = made.face
	dent.depth = SKULL_DENT_M
	dent.radius = SKULL_DENT_RADIUS_M
	dent.over = SKULL_OVER_M
	dent.over_end = SKULL_OVER_END_M
	dent.flat = true


## What a blow on gear that takes no wound leaves on it: a smear over the dent, the blood coming from under its edge.
static func on_gear(at: ExactWound) -> ExactWound:
	at.kind = ExactWound.Kind.CRUSH
	at.half_width_m = GEAR_HALF_WIDTH_M
	at.depth = 0.5
	at.on_gear = true
	at.stretch = BEATEN_GEAR
	return at


## Where a club meets gear that stands well clear of the flesh (a pauldron), seen from the eyes; null when it meets none.
static func met_gear(body: ExactBody, src: MeshSlicer.Source, posed: PackedVector3Array, to_skel: Transform3D, blow: BladePlane.Blow,
		target: Vector3, info: HitInfo) -> ExactWound:
	var eye: Vector3 = to_skel * blow.eye
	var dir: Vector3 = (to_skel * target - eye).normalized()
	var best: float = INF
	var best_t: int = -1
	var at: Vector3 = Vector3.ZERO
	body._all_posed()
	for t: int in src.gear():
		var a: Vector3 = posed[src.indices[t * 3]]
		var b: Vector3 = posed[src.indices[t * 3 + 1]]
		var c: Vector3 = posed[src.indices[t * 3 + 2]]
		var hit: Variant = Geometry3D.ray_intersects_triangle(eye, dir, a, b, c)
		if hit != null and (c - a).cross(b - a).dot(-dir) > 0.0:
			var p: Vector3 = hit
			if eye.distance_to(p) < best:
				best = eye.distance_to(p)
				best_t = t
				at = p
	if best_t < 0:
		return null
	var spot: ExactBody.Spot = body._spot(src, posed, best_t, at)
	var wound: ExactWound = ExactWound.new()
	wound.points = PackedVector3Array([spot.rest])
	wound.normals = PackedVector3Array([spot.normal])
	wound.bone = body._main_bone(src, spot.vertex)
	wound.force = ExactCuts.tuning().crush_force.y if info.kind == Enums.MoveKind.HEAVY else ExactCuts.tuning().crush_force.x
	body.last_posed = PackedVector3Array([spot.posed])
	return wound


## The sleeve or the leg torn open over a break: a jagged opening in the skin and cloth between the side of `front` (rest
## space) and the point of the kink, the rest whole, so that what lies past the break is seen to hang on. `bone` is the
## struck bone. Null when the mesh has too little round there.
static func tear(src: MeshSlicer.Source, bend: ExactDent.Bend, front: Vector3, bone: int) -> ExactWound:
	var along: Vector3 = bend.along
	var ahead: Vector3 = (front - along * front.dot(along)).normalized()
	# toward the point of the kink, where the skin is stretched till it gives: from in front it opens from that side, and the
	# sleeve shows whole beside it
	var apex: Vector3 = along - bend.turn * along
	apex = (apex - along * apex.dot(along)).normalized()
	ahead = (ahead + apex).normalized() if (ahead + apex).length() > 0.3 else ahead
	if ahead.length() < 0.5:
		return null
	var side: Vector3 = along.cross(ahead)
	var near: PackedInt32Array = PackedInt32Array()
	for t: int in range(src.tri_seg.size()):
		var v: int = src.indices[t * 3]
		if ExactBody._rest(src, v).distance_squared_to(bend.point) < TEAR_REACH_M * TEAR_REACH_M * 4.0 and _follows(src, v, bend.binds):
			near.append(t)
	var wound: ExactWound = ExactWound.new()
	var arc: float = TAU - TEAR_GAP_RAD
	for k: int in range(TEAR_POINTS):
		var turn: float = arc * ((float(k) + 0.5) / float(TEAR_POINTS) - 0.5)
		var out: Vector3 = ahead * cos(turn) + side * sin(turn)
		# the outermost surface (the cloth over the flesh) met by a ray in toward the bone, ragged: up and down by turns
		var from: Vector3 = bend.point + along * (TEAR_RAGGED_M if k % 2 == 0 else -TEAR_RAGGED_M) + out * TEAR_REACH_M
		var best: float = INF
		for t: int in near:
			var hit: Variant = Geometry3D.ray_intersects_triangle(from, -out, ExactBody._rest(src, src.indices[t * 3]),
					ExactBody._rest(src, src.indices[t * 3 + 1]), ExactBody._rest(src, src.indices[t * 3 + 2]))
			if hit != null:
				var at: Vector3 = hit
				best = minf(best, from.distance_to(at))
		if best < TEAR_REACH_M:
			wound.points.append(from - out * best)
			wound.normals.append(out)
	if wound.points.size() < 3:
		return null
	wound.kind = ExactWound.Kind.GASH
	wound.half_width_m = TEAR_HALF_WIDTH_M
	wound.depth = 0.93                      # to the bone: a splinter of it shows
	wound.soak_scale = 0.6          # (a wide soaked margin makes a red ball of it, the break not to be seen)
	wound.bone = bone
	wound.on_gear = true
	return wound


## A broken head bleeds out on the ground where it lies, whichever way it fell.
static func pool_under_skull(from: ExactWounds, tuning: ExactCuts) -> void:
	for w: ExactWound in from.wounds():
		if w.kind == ExactWound.Kind.CRUSH and w.way != Vector3.ZERO:
			BloodFx.feed_pool(from.to_world(w.bone, w.points[0]), tuning.feed_radius_m.y * 0.8, tuning.feed_grow_s * 0.5)


static func _follows(src: MeshSlicer.Source, v: int, binds: PackedInt32Array) -> bool:
	var share: float = 0.0
	for j: int in range(src.stride):
		if binds.has(src.bones[v * src.stride + j]):
			share += src.weights[v * src.stride + j]
	return share > 0.5
