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
	var h: Vector3 = hb * v[0]
	var r: Vector3 = hb * v[1]
	var p: Vector3 = hb * v[2]
	var f: Vector3 = (a.wrist - a.elbow).normalized()
	var swing: Vector3 = f.cross(h)
	var angle: float = f.angle_to(h)
	var flex: float = 0.0
	var dev: float = 0.0
	if swing.length() > 0.00001:
		var sa: Vector3 = swing.normalized()
		var p_f: Vector3 = (p - f * p.dot(f)).normalized()           # the palm normal and the radial direction as seen from the forearm
		var r_f: Vector3 = (r - f * r.dot(f)).normalized()
		flex = rad_to_deg(angle) * sa.dot(f.cross(p_f))            # the hand's axis swung toward the palm: flexion
		dev = rad_to_deg(angle) * sa.dot(f.cross(r_f))             # swung toward the thumb: radial deviation
	# un-swing the hand's radial vector onto the forearm axis, then the angle from thumb-up about it
	var unswing: Quaternion = Quaternion(h, f) if absf(h.dot(f)) < 0.99999 else Quaternion.IDENTITY
	var r0: Vector3 = unswing * r
	var neutral: Vector3 = up - f * up.dot(f)
	var twist: float = 0.0
	if neutral.length() > 0.001:
		neutral = neutral.normalized()
		twist = rad_to_deg(atan2(neutral.cross(r0).dot(f), neutral.dot(r0)))
	return Vector3(flex, dev, twist)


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
