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


## Blade base and tip as seen (world): `frame` is the drawn weapon's frame, `base_y` / `tip_y` along its blade.
static func blade(camera: Camera3D, vm: Vector4, frame: Transform3D, base_y: float, tip_y: float) -> PackedVector3Array:
	var xf: Transform3D = camera.global_transform
	return PackedVector3Array([
		apparent(xf, camera.fov, vm, frame * Vector3(0.0, maxf(base_y, NEAR_BASE_M), 0.0)),
		apparent(xf, camera.fov, vm, frame * Vector3(0.0, tip_y, 0.0))])


## The plane through the blade and its motion from `before` to `now` (each [base, tip] as seen). A motion mostly along
## the blade is a stab: a short puncture along the blade.
static func make(before: PackedVector3Array, now: PackedVector3Array, eye: Vector3, up: Vector3) -> Blow:
	var out: Blow = Blow.new()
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
