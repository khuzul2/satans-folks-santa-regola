class_name BladePlane
extends RefCounted
## The cut plane and line of one blow, taken from the DRAWN weapon (trial "exact cuts"). The held weapon is drawn by a
## narrower camera (shaders/inc/viewmodel.gdshaderinc), so what the player sees is not at its world position: blade base
## and tip are first moved to the place that the world camera shows at the same spot of the screen, at the same depth.

const NEAR_BASE_M: float = 0.12          # the cutting part of the blade starts past the guard
const MOTION_AT: float = 0.7             # the point of the blade whose motion turns the plane (share of base to tip)


class Blow extends RefCounted:
	var plane: Plane = Plane()           # world
	var along: Vector3 = Vector3.RIGHT   # the direction of the line in the plane, across the view (world)
	var eye: Vector3 = Vector3.ZERO
	var seen_at: Vector3 = Vector3.ZERO  # the point of the drawn blade the plane was taken through (world; zero: none)
	var contact: Vector3 = Vector3.ZERO  # the sweep's contact, on the contact capsule's axis (world)
	var stab: bool = false
	var up: Vector3 = Vector3.UP         # the camera's up (world)
	var sweep: Vector3 = Vector3.ZERO    # how the drawn blade moved across the picture (world; zero: unknown)
	var drawn: Array[PackedVector3Array] = []   # [base, tip] as seen on each tick of this blow so far (world), newest last
	var wound: ExactWoundClass = null    # what this weapon leaves (ExactCuts.class_for); null: no wound
	var may_sever: bool = false          # a weapon that cuts limbs off along its plane
	var may_part: bool = true            # ... and may part a torso with it (in Ire)
	var thrust: bool = false             # the move is a thrust: an edge leaves a puncture, not a gash
	var ray: bool = false                # a point in flight or held still: it meets the skin along eye -> along, nothing is aimed
	var tines: PackedVector3Array = PackedVector3Array()   # where the other points are, from the middle one (world, drawn way)
	var struck_at: Vector3 = Vector3.ZERO     # set by ExactBody: the point of the skin that was wounded (world; zero: none)
	var aimed: Vector3 = Vector3.ZERO    # a blow moved to the head it was aimed at (PlayerCombat._aimed_contact): that point of
	                                     # the head (world); the drawn blade may still be at the arm or shoulder. Zero: none
	var flat: Vector3 = Vector3.ZERO     # across the drawn blade, in its flat (world; zero: unknown)


## A point along a straight line: an arrow, a bolt, a thrown knife, a stab with what is in the hand.
static func point(from: Vector3, dir: Vector3, hit_at: Vector3, wound_class: ExactWoundClass) -> Blow:
	var out: Blow = Blow.new()
	out.ray = true
	out.stab = true
	out.eye = from
	out.along = dir.normalized()
	out.contact = hit_at
	out.plane = Plane(out.along.cross(Vector3.UP).normalized() if absf(out.along.y) < 0.99 else Vector3.RIGHT, hit_at)
	out.wound = wound_class
	return out


const TIP_SLICE_M: float = 0.03          # vertices this near the far end of a model are its points
const TINE_APART_M: float = 0.04         # points farther apart than this are separate tines

static var _tines: Dictionary[int, PackedVector3Array] = {}
static var _held_flat: Vector3 = Vector3.ZERO     # of the weapon last seen by `blade` (the held models are flat in X)
static var _frames: Array[Transform3D] = []       # ... its frame in the camera's space on the last ticks, newest last
static var _cameras: Array[Transform3D] = []      # ... and the camera and the drawing of each of those ticks: a kick or a
static var _fovs: PackedFloat32Array = PackedFloat32Array()   # turn after a tick must not move where the weapon was drawn then
static var _vms: PackedVector4Array = PackedVector4Array()
static var _tips: PackedVector3Array = PackedVector3Array()   # of the last model asked for its points: in frame space
static var _tips_of: Dictionary[int, PackedVector3Array] = {}
const SHAFT_M: float = 0.8
const FRAMES_KEPT: int = 24                       # a strike's ticks and the few after its blow (ExactCuts.tine_wait_ticks)


## The points of a drawn weapon's model (the tines of a fork), each as an offset from their middle, in the space of
## `frame` (the drawn weapon's own, +Y along it). Empty: one point. Read once per model.
static func tines(model: Node3D, frame: Transform3D) -> PackedVector3Array:
	if model == null:
		return PackedVector3Array()
	var key: int = model.get_instance_id()
	if _tines.has(key):
		_tips = _tips_of[key]
		return _tines[key]
	var verts: PackedVector3Array = _verts(model, frame)
	var top: float = -INF
	for p: Vector3 in verts:
		top = maxf(top, p.y)
	var sums: Array[Vector3] = []
	var counts: PackedInt32Array = PackedInt32Array()
	for p: Vector3 in verts:
		if p.y < top - TIP_SLICE_M:
			continue
		var into: int = -1
		for i: int in range(sums.size()):
			var at: Vector3 = sums[i] / float(counts[i])
			if Vector2(at.x - p.x, at.z - p.z).length() < TINE_APART_M:
				into = i
		if into < 0:
			sums.append(p)
			counts.append(1)
		else:
			sums[into] += p
			counts[into] += 1
	var middle: Vector3 = Vector3.ZERO
	for i: int in range(sums.size()):
		sums[i] /= float(counts[i])
		middle += sums[i] / float(sums.size())
	var out: PackedVector3Array = PackedVector3Array()
	if sums.size() > 1:
		for at: Vector3 in sums:
			out.append(at - middle)
	_tines[key] = out
	_tips_of[key] = PackedVector3Array(sums) if sums.size() > 1 else PackedVector3Array()
	_tips = _tips_of[key]
	return out


## A blow is let fly: where the weapon was drawn before (a windup, a held charge) is no part of its path.
static func start_strike() -> void:
	_frames.clear()
	_cameras.clear()
	_fovs.clear()
	_vms.clear()


## Where each tine of the last fork asked about was drawn on the last ticks (world, newest first), from the held model's
## own tips: per tick a point SHAFT_M down the shaft and then the tip. Empty when no fork has been drawn.
static func tine_paths() -> Array[PackedVector3Array]:
	var out: Array[PackedVector3Array] = []
	for tip: Vector3 in _tips:
		var path: PackedVector3Array = PackedVector3Array()
		for i: int in range(_frames.size() - 1, -1, -1):
			path.append(_cameras[i] * apparent(Transform3D.IDENTITY, _fovs[i], _vms[i], _frames[i] * (tip + Vector3.DOWN * SHAFT_M)))
			path.append(_cameras[i] * apparent(Transform3D.IDENTITY, _fovs[i], _vms[i], _frames[i] * tip))
		if not path.is_empty():
			out.append(path)
	return out


static var _edges: Dictionary[int, PackedVector3Array] = {}


## The vertices of a drawn weapon's model in the space of `frame`.
static func _verts(model: Node3D, frame: Transform3D) -> PackedVector3Array:
	var verts: PackedVector3Array = PackedVector3Array()
	var to_frame: Transform3D = frame.affine_inverse()
	var meshes: Array[Node] = model.find_children("*", "MeshInstance3D", true, false)
	if model is MeshInstance3D:
		meshes.append(model)
	for node: Node in meshes:
		var mi: MeshInstance3D = node as MeshInstance3D
		if mi.mesh == null:
			continue
		for s: int in range(mi.mesh.get_surface_count()):
			var found: PackedVector3Array = mi.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]
			for p: Vector3 in found:
				verts.append(to_frame * (mi.global_transform * p))
	return verts


## The cutting edge of a chopping weapon (an axe): [lower, upper] end, in the space of `frame` (+Y along the haft). The
## vertices within `deep_m` of the one farthest from the haft, on its side. Empty: no model. Read once per model.
static func edge(model: Node3D, frame: Transform3D, deep_m: float) -> PackedVector3Array:
	if model == null:
		return PackedVector3Array()
	var key: int = model.get_instance_id()
	if _edges.has(key):
		return _edges[key]
	var verts: PackedVector3Array = _verts(model, frame)
	var side: Vector3 = Vector3.ZERO
	var reach: float = 0.0
	for p: Vector3 in verts:
		var off: float = Vector2(p.x, p.z).length()
		if off > reach:
			reach = off
			side = Vector3(p.x, 0.0, p.z) / off
	var low: float = INF
	var high: float = -INF
	var out_sum: float = 0.0
	var count: int = 0
	for p: Vector3 in verts:
		if p.dot(side) < reach - deep_m:
			continue
		low = minf(low, p.y)
		high = maxf(high, p.y)
		out_sum += p.dot(side)
		count += 1
	var found: PackedVector3Array = PackedVector3Array()
	if count > 0 and high - low > 0.01:
		var out: Vector3 = side * (out_sum / float(count))
		found = PackedVector3Array([out + Vector3.UP * low, out + Vector3.UP * high])
	_edges[key] = found
	return found


## Where the world camera shows `point`, given that it is drawn with `vm` = (viewmodel fov, ref depth, squash, scale).
static func apparent(camera: Transform3D, camera_fov_deg: float, vm: Vector4, point: Vector3) -> Vector3:
	if vm.x <= 0.0:
		return point
	var view: Vector3 = camera.affine_inverse() * point
	var depth: float = -view.z
	var f: float = maxf(tan(deg_to_rad(camera_fov_deg * 0.5)) / tan(deg_to_rad(clampf(vm.x, 10.0, 120.0) * 0.5)), 1.0)
	var push: float = vm.y * (f - 1.0)
	if depth + push <= 0.0001:
		return point
	var scale: float = f * vm.w * depth / (depth + push)
	view.x *= scale
	view.y *= scale
	return camera * view


## Blade base and tip as seen (world): `frame` is the drawn weapon's frame, `base_y` / `tip_y` along its blade. With
## `note` the frame is kept as where the weapon was drawn this tick (the flat of the blade, the tines' paths).
static func blade(camera: Camera3D, vm: Vector4, frame: Transform3D, base_y: float, tip_y: float, note: bool = true) -> PackedVector3Array:
	var xf: Transform3D = camera.global_transform
	if not note:
		return PackedVector3Array([
			apparent(xf, camera.fov, vm, frame * Vector3(0.0, maxf(base_y, NEAR_BASE_M), 0.0)),
			apparent(xf, camera.fov, vm, frame * Vector3(0.0, tip_y, 0.0))])
	_held_flat = frame.basis.x.normalized()
	_frames.append(xf.affine_inverse() * frame)
	_cameras.append(xf)
	_fovs.append(camera.fov)
	_vms.append(vm)
	if _frames.size() > FRAMES_KEPT:
		_frames.pop_front()
		_cameras.pop_front()
		_fovs.remove_at(0)
		_vms.remove_at(0)
	return PackedVector3Array([
		apparent(xf, camera.fov, vm, frame * Vector3(0.0, maxf(base_y, NEAR_BASE_M), 0.0)),
		apparent(xf, camera.fov, vm, frame * Vector3(0.0, tip_y, 0.0))])


## The plane through the blade and its motion from `before` to `now` (each [base, tip] as seen). A motion mostly along
## the blade is a stab: a short puncture along the blade.
static func make(before: PackedVector3Array, now: PackedVector3Array, eye: Vector3, up: Vector3) -> Blow:
	var out: Blow = Blow.new()
	out.flat = _held_flat
	out.eye = eye
	out.up = up
	out.drawn = [now]
	var axis: Vector3 = (now[1] - now[0]).normalized()
	var at: Vector3 = now[0].lerp(now[1], MOTION_AT)
	var motion: Vector3 = at - before[0].lerp(before[1], MOTION_AT)
	var normal: Vector3 = Vector3.ZERO
	var view: Vector3 = (at - eye).normalized()
	var across: Vector3 = motion - view * motion.dot(view)
	out.sweep = across.normalized() if across.length() > 0.005 else Vector3.ZERO
	if motion.length() > 0.005:
		out.stab = absf(axis.dot(motion.normalized())) > ExactCuts.tuning().stab_dot
		if not out.stab:
			normal = axis.cross(motion.normalized())
	else:
		out.stab = true
	if normal.length() < 0.05:
		normal = axis.cross(axis.cross(view))
		if normal.length() < 0.05:
			normal = up
	normal = normal.normalized()
	out.plane = Plane(normal, at)
	var along: Vector3 = normal.cross(view)
	out.along = along.normalized() if along.length() > 0.001 else axis
	out.contact = at
	out.seen_at = at
	return out
