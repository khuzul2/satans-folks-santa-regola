class_name TwoBoneIk
extends RefCounted
## Two-bone limb solver (architecture.md 6.2, art-direction.md 5.5): shoulder, elbow, wrist. Pure maths.
## The wrist is clamped to what the straight arm can reach, so the bones never stretch.

static var solves: int = 0             # P3-V: solves so far (tests count the work of a tick; a time would depend on the PC)

var elbow: Vector3 = Vector3.ZERO
var wrist: Vector3 = Vector3.ZERO
var clamped: bool = false
var plane_normal: Vector3 = Vector3.UP   # the elbow hinge axis: shoulder to elbow x elbow to wrist (never zero)


## `pole`: the direction the elbow points to (need not be perpendicular to the arm). `margin`: the share of the
## full length that may be used (1.0 = a straight arm).
static func solve(shoulder: Vector3, target: Vector3, upper: float, lower: float, pole: Vector3, margin: float) -> TwoBoneIk:
	solves += 1
	var r: TwoBoneIk = TwoBoneIk.new()
	var d: Vector3 = target - shoulder
	var dist: float = d.length()
	var longest: float = (upper + lower) * margin
	var shortest: float = absf(upper - lower) + 0.02
	var dir: Vector3 = d / dist if dist > 0.0001 else Vector3.FORWARD
	var use: float = clampf(dist, shortest, longest)
	r.clamped = dist > longest + 0.0001 or dist < shortest - 0.0001
	var along: float = (upper * upper - lower * lower + use * use) / (2.0 * use)
	var h: float = sqrt(maxf(upper * upper - along * along, 0.0))
	var side: Vector3 = pole - dir * pole.dot(dir)
	if side.length() < 0.001:
		side = Vector3.DOWN - dir * Vector3.DOWN.dot(dir)
		if side.length() < 0.001:
			side = Vector3.RIGHT - dir * Vector3.RIGHT.dot(dir)
	side = side.normalized()
	r.wrist = shoulder + dir * use
	r.elbow = shoulder + dir * along + side * h
	r.plane_normal = dir.cross(side).normalized()
	return r
