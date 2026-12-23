class_name FpWrist
extends RefCounted
## P3-V: how far a wrist is bent. The hand is placed from the weapon, the elbow from two-bone IK, so whatever angle is left between the forearm and the hand lands in the wrist.
## This measures it with anatomical axes (skeleton space, so the viewmodel scale cancels): flexion about the knuckle line (positive toward the palm, negative = extension),
## deviation about the palm normal (positive = radial, toward the thumb; negative = ulnar), and the forearm's twist about its own axis from the handshake position (thumb up).

const LIMIT_FLEX_DEG: float = 50.0
const LIMIT_EXT_DEG: float = 45.0
const LIMIT_RADIAL_DEG: float = 15.0
const LIMIT_ULNAR_DEG: float = 30.0
const LIMIT_TWIST_DEG: float = 85.0
const SWIVEL_MAX_DEG: float = 80.0       # how far the elbow may be swung off its pole round the line shoulder to wrist to spare the wrist
const SWIVEL_STEP_DEG: float = 4.0
const SWIVEL_CLEAR_DEG: float = 0.25      # the swing aims this far inside the range, so that the edge itself is not crossed
const SWIVEL_COST: float = 0.01          # degrees of wrist excess one degree of elbow swing is worth: of two swings as good, the smaller

## Rest vectors of the hand (hand-bone local): finger axis, radial direction (toward the thumb), palm normal.
static var _local: Dictionary[StringName, PackedVector3Array] = {}


static func hand_axes(a: FpArms.ArmSide) -> PackedVector3Array:
	if _local.has(a.name):
		return _local[a.name]
	var knuckles: Vector3 = Vector3.ZERO
	for k: int in range(4):
		knuckles += a.rest_chain[k * 3].origin
	knuckles *= 0.25
	var axis: Vector3 = (knuckles - a.rest_hand.origin).normalized()
	var radial: Vector3 = (a.rest_chain[0].origin - a.rest_chain[9].origin)
	radial = (radial - axis * radial.dot(axis)).normalized()
	var palm: Vector3 = axis.cross(radial).normalized()
	var curl: Vector3 = a.rest_chain[3 + 2].origin - a.rest_chain[3].origin            # the relaxed middle finger curls toward the palm
	if curl.dot(palm) < 0.0:
		palm = -palm
	var inv: Basis = a.rest_hand.basis.inverse()
	var out: PackedVector3Array = PackedVector3Array([inv * axis, inv * radial, inv * palm])
	_local[a.name] = out
	return out


## [flexion, deviation, twist] in degrees: flexion + toward the palm, deviation + radial, twist about the forearm axis from thumb-up (`up`: skeleton-space up).
static func measure(a: FpArms.ArmSide, up: Vector3) -> Vector3:
	var v: PackedVector3Array = hand_axes(a)
	var hb: Basis = a.hand_tf.basis.orthonormalized()
	return measure_dir(hb * v[0], hb * v[1], hb * v[2], (a.wrist - a.elbow).normalized(), up)


## The same from directions: the hand's finger axis `h`, radial `r` and palm `p`, the forearm `f` (elbow to wrist) and `up`. The hand is first un-swung onto the forearm
## (the smallest turn that takes `h` to `f`); flexion and deviation are how far `h` leans toward the un-swung palm and thumb side (the true angles hand against forearm,
## as tools/forge/fp_arms_carried.py measures them), the twist is the un-swung thumb side against thumb-up.
static func measure_dir(h: Vector3, r: Vector3, p: Vector3, f: Vector3, up: Vector3) -> Vector3:
	var unswing: Quaternion = Quaternion.IDENTITY
	if h.cross(f).length() > 0.00001:
		unswing = Quaternion(h.normalized(), f.normalized())
	var r0: Vector3 = unswing * r
	var p0: Vector3 = unswing * p
	var along: float = h.dot(f)
	var flex: float = rad_to_deg(atan2(h.dot(p0), along))
	var dev: float = rad_to_deg(atan2(h.dot(r0), along))
	var neutral: Vector3 = up - f * up.dot(f)
	var twist: float = 0.0
	if neutral.length() > 0.001:
		neutral = neutral.normalized()
		twist = rad_to_deg(atan2(neutral.cross(r0).dot(f), neutral.dot(r0)))
	return Vector3(flex, dev, twist)


## The inverse of measure_dir(): the hand bone's basis whose wrist reads `m` (flexion, deviation, twist) on the forearm `f` (elbow to wrist, unit).
static func hand_basis(m: Vector3, f: Vector3, up: Vector3, axes: PackedVector3Array) -> Basis:
	var neutral: Vector3 = up - f * up.dot(f)
	if neutral.length() < 0.001:
		neutral = f.cross(Vector3.RIGHT)
	var r0: Vector3 = neutral.normalized().rotated(f, deg_to_rad(m.z))
	var p0: Vector3 = f.cross(r0) * signf(axes[0].cross(axes[1]).dot(axes[2]))      # the two hands are mirrored
	var h: Vector3 = (f + p0 * tan(deg_to_rad(m.x)) + r0 * tan(deg_to_rad(m.y))).normalized()
	var swing: Quaternion = Quaternion(f, h)
	return Basis(h, swing * r0, swing * p0) * Basis(axes[0], axes[1], axes[2]).inverse()


## How far (degrees, summed over the three angles) `m` is outside the comfortable range; 0 inside.
## `margin`: the range taken this many degrees narrower (the swing fitter keeps clear of the edge).
static func excess(m: Vector3, margin: float = 0.0) -> float:
	return maxf(m.x - LIMIT_FLEX_DEG + margin, 0.0) + maxf(-LIMIT_EXT_DEG + margin - m.x, 0.0) + maxf(m.y - LIMIT_RADIAL_DEG + margin, 0.0) \
			+ maxf(-LIMIT_ULNAR_DEG + margin - m.y, 0.0) + maxf(absf(m.z) - LIMIT_TWIST_DEG + margin, 0.0)


## The elbow has one freedom left once the hand is on the handle: its swing round the line shoulder to wrist. The swing (radians, on the pole `pole`) that
## keeps the wrist nearest to its range: 0 when the pole itself does. All in skeleton space; `axes` are hand_axes(), `hand` the hand bone's wanted basis.
static func best_swivel(shoulder: Vector3, wrist: Vector3, upper: float, lower: float, pole: Vector3, margin: float, hand: Basis, axes: PackedVector3Array, up: Vector3) -> float:
	var steps: int = roundi(SWIVEL_MAX_DEG / SWIVEL_STEP_DEG)
	var best: float = 0.0
	var best_cost: float = swivel_excess(0.0, shoulder, wrist, upper, lower, pole, margin, hand, axes, up)
	if best_cost <= 0.0:
		return 0.0
	for k: int in range(-steps, steps + 1):
		var deg: float = float(k) * SWIVEL_STEP_DEG
		var cost: float = swivel_excess(deg_to_rad(deg), shoulder, wrist, upper, lower, pole, margin, hand, axes, up) + SWIVEL_COST * absf(deg)
		if cost < best_cost:
			best_cost = cost
			best = deg_to_rad(deg)
	var coarse: float = rad_to_deg(best)          # then to the half degree round the best step
	for k: int in range(-7, 8):
		var deg: float = clampf(coarse + 0.5 * float(k), -SWIVEL_MAX_DEG, SWIVEL_MAX_DEG)
		var cost: float = swivel_excess(deg_to_rad(deg), shoulder, wrist, upper, lower, pole, margin, hand, axes, up) + SWIVEL_COST * absf(deg)
		if cost < best_cost:
			best_cost = cost
			best = deg_to_rad(deg)
	return best


## The pole swung by `angle` (radians) round the line shoulder to wrist.
static func swung(shoulder: Vector3, wrist: Vector3, pole: Vector3, angle: float) -> Vector3:
	var axis: Vector3 = (wrist - shoulder).normalized()
	return pole if axis.length_squared() < 0.5 else Basis(axis, angle) * pole


## excess() of the wrist with the elbow swung by `angle`.
static func swivel_excess(angle: float, shoulder: Vector3, wrist: Vector3, upper: float, lower: float, pole: Vector3, margin: float, hand: Basis,
		axes: PackedVector3Array, up: Vector3) -> float:
	return excess(swivel_measure(angle, shoulder, wrist, upper, lower, pole, margin, hand, axes, up), SWIVEL_CLEAR_DEG)


## measure() of the wrist with the elbow swung by `angle`.
static func swivel_measure(angle: float, shoulder: Vector3, wrist: Vector3, upper: float, lower: float, pole: Vector3, margin: float, hand: Basis,
		axes: PackedVector3Array, up: Vector3) -> Vector3:
	var ik: TwoBoneIk = TwoBoneIk.solve(shoulder, wrist, upper, lower, swung(shoulder, wrist, pole, angle), margin)
	var b: Basis = hand.orthonormalized()
	return measure_dir(b * axes[0], b * axes[1], b * axes[2], (ik.wrist - ik.elbow).normalized(), up)


## Failure text when (flexion, deviation, twist) leaves the comfortable range, "" when inside.
static func problem(m: Vector3) -> String:
	var out: String = ""
	if m.x > LIMIT_FLEX_DEG:
		out += " flexion %.0f > %.0f" % [m.x, LIMIT_FLEX_DEG]
	elif m.x < -LIMIT_EXT_DEG:
		out += " extension %.0f > %.0f" % [-m.x, LIMIT_EXT_DEG]
	if m.y > LIMIT_RADIAL_DEG:
		out += " radial %.0f > %.0f" % [m.y, LIMIT_RADIAL_DEG]
	elif m.y < -LIMIT_ULNAR_DEG:
		out += " ulnar %.0f > %.0f" % [-m.y, LIMIT_ULNAR_DEG]
	if absf(m.z) > LIMIT_TWIST_DEG:
		out += " twist %.0f > %.0f" % [absf(m.z), LIMIT_TWIST_DEG]
	return out


## The measurement of the artist's rest pose of arm `a` (a check of the axes: a relaxed hand is near 0 flexion and deviation).
static func rest_measure(a: FpArms.ArmSide, up: Vector3) -> Vector3:
	var t: FpArms.ArmSide = FpArms.ArmSide.new()
	t.name = a.name
	t.rest_hand = a.rest_hand
	t.rest_chain = a.rest_chain
	t.hand_tf = a.rest_hand
	t.wrist = a.rest_hand.origin
	t.elbow = a.rest_lower.origin
	return measure(t, up)
