class_name MotionPopDetector
extends RefCounted
## Finds pops in sampled motion (art-direction.md 5.6 Fluidity, architecture.md 6.5). A pop is a frame where the velocity changes by more
## than `MotionRules.pop_speed_jump_mps` (the length of the velocity vector's change: a teleport and a reversal count, a plain change of
## speed too) or the angular velocity by more than `pop_rot_jump_dps` between two consecutive samples. Pure: feed it samples taken at
## `MotionRules.sample_hz`, read the verdict.
## A one-frame excursion of d metres costs d hz at the way out and 2 d hz at the way back (4 cm at 60 Hz: 4.8 m/s): the smallest
## excursion a limit L catches is L / (2 hz). A lasting step costs d hz once.

const RULES_PATH: String = "res://content/moves/motion_rules.tres"


class Pop extends RefCounted:
	var track: String = ""
	var frame: int = 0          # index of the sample after which the speed has jumped
	var kind: String = ""       # "speed" (m/s) or "rot" (deg/s)
	var jump: float = 0.0
	var limit: float = 0.0

	func describe() -> String:
		return "%s frame %d %s jump %.2f (limit %.2f)" % [track, frame, kind, jump, limit]


class Track extends RefCounted:
	var name: String = ""
	var positions: PackedVector3Array = PackedVector3Array()
	var rotations: Array[Quaternion] = []


## A track named "tip" is the end of a lever 1 to 2 m long swung at 20 rad/s: its speed changes that much more than a hand's for the same motion.
## Its limit is the rule times this (measured in AN-3; to become a MotionRules field when the contract is next opened).
const TIP_LIMIT_FACTOR: float = 2.5

var rules: MotionRules
var tracks: Dictionary[String, Track] = {}
var speed_jump_values: PackedFloat32Array = PackedFloat32Array()    # every jump of the last scan(), for percentiles
var rot_jump_values: PackedFloat32Array = PackedFloat32Array()


func _init(motion_rules: MotionRules = null) -> void:
	rules = motion_rules if motion_rules != null else (load(RULES_PATH) as MotionRules)


## Adds one sample to the named track.
func sample(track_name: String, tf: Transform3D) -> void:
	var t: Track = tracks.get(track_name)
	if t == null:
		t = Track.new()
		t.name = track_name
		tracks[track_name] = t
	t.positions.append(tf.origin)
	t.rotations.append(tf.basis.get_rotation_quaternion())


## Per-frame jumps of the linear velocity (m/s, length of the change), one entry per sample from the third on (index i of the result is sample i + 2).
func speed_jumps(positions: PackedVector3Array) -> PackedFloat32Array:
	var out: PackedFloat32Array = PackedFloat32Array()
	var hz: float = rules.sample_hz
	for i: int in range(2, positions.size()):
		var v1: Vector3 = (positions[i - 1] - positions[i - 2]) * hz
		var v2: Vector3 = (positions[i] - positions[i - 1]) * hz
		out.append(v2.distance_to(v1))
	return out


## The rotation vector of the step from `a` to `b` (radians, axis times angle), the short way.
static func _spin(a: Quaternion, b: Quaternion) -> Vector3:
	var d: Quaternion = b * a.inverse()
	if d.w < 0.0:
		d = Quaternion(-d.x, -d.y, -d.z, -d.w)
	var angle: float = 2.0 * acos(clampf(d.w, -1.0, 1.0))
	var s: float = sqrt(maxf(1.0 - d.w * d.w, 0.0))
	if s < 0.00001:
		return Vector3.ZERO
	return Vector3(d.x, d.y, d.z) / s * angle


## Per-frame jumps of the angular velocity (deg/s, length of the change), same indexing as `speed_jumps`.
func rot_jumps(rotations: Array[Quaternion]) -> PackedFloat32Array:
	var out: PackedFloat32Array = PackedFloat32Array()
	var hz: float = rules.sample_hz
	for i: int in range(2, rotations.size()):
		var w1: Vector3 = _spin(rotations[i - 2], rotations[i - 1]) * hz
		var w2: Vector3 = _spin(rotations[i - 1], rotations[i]) * hz
		out.append(rad_to_deg(w2.distance_to(w1)))
	return out


func limit_scale(track_name: String) -> float:
	return TIP_LIMIT_FACTOR if track_name == "tip" else 1.0


func scan_track(t: Track) -> Array[Pop]:
	var pops: Array[Pop] = []
	var k: float = limit_scale(t.name)
	var sj: PackedFloat32Array = speed_jumps(t.positions)
	speed_jump_values.append_array(sj)
	for i: int in range(sj.size()):
		if sj[i] > rules.pop_speed_jump_mps * k:
			pops.append(_pop(t.name, i + 2, "speed", sj[i], rules.pop_speed_jump_mps * k))
	var rj: PackedFloat32Array = rot_jumps(t.rotations)
	rot_jump_values.append_array(rj)
	for i: int in range(rj.size()):
		if rj[i] > rules.pop_rot_jump_dps * k:
			pops.append(_pop(t.name, i + 2, "rot", rj[i], rules.pop_rot_jump_dps * k))
	return pops


## Every pop of every track, tracks in name order.
func scan() -> Array[Pop]:
	var pops: Array[Pop] = []
	speed_jump_values = PackedFloat32Array()
	rot_jump_values = PackedFloat32Array()
	var names: Array[String] = tracks.keys()
	names.sort()
	for n: String in names:
		pops.append_array(scan_track(tracks[n]))
	return pops


func clear() -> void:
	tracks.clear()


## The value below which `q` (0..1) of `values` lie.
static func percentile(values: PackedFloat32Array, q: float) -> float:
	if values.is_empty():
		return 0.0
	var sorted: PackedFloat32Array = values.duplicate()
	sorted.sort()
	return sorted[clampi(ceili(q * float(sorted.size())) - 1, 0, sorted.size() - 1)]


func _pop(track_name: String, frame: int, kind: String, jump: float, limit: float) -> Pop:
	var p: Pop = Pop.new()
	p.track = track_name
	p.frame = frame
	p.kind = kind
	p.jump = jump
	p.limit = limit
	return p
