class_name MotionPopDetector
extends RefCounted
## Finds pops in sampled motion (art-direction.md 5.6 Fluidity, architecture.md 6.5). A pop is a frame where the velocity changes by more
## than the limit of the track's class (MotionRules.pop_*_mps: the length of the velocity vector's change, so a teleport and a reversal
## count) or the angular velocity by more than pop_*_dps between two consecutive samples. Pure: feed it samples, read the verdict.
## A one-frame excursion of d metres costs d hz at the way out and 2 d hz at the way back: the smallest one a limit L catches is L / (2 hz).
## Classes by track name: foot (foot, ball and toe bones); camera; hands ("hand_*", "arm_*", "lantern", bones named hand/lowerarm/upperarm); tip; leaf (finger and "_leaf" bones); bone.

const RULES_PATH: String = "res://content/moves/motion_rules.tres"


class Pop extends RefCounted:
	var track: String = ""
	var frame: int = 0          # index of the sample after which the speed has jumped
	var kind: String = ""       # "speed" (m/s) or "rot" (deg/s)
	var cls: String = ""
	var jump: float = 0.0
	var limit: float = 0.0

	func describe() -> String:
		return "%s frame %d %s jump %.2f (limit %.2f)" % [track, frame, kind, jump, limit]


class Track extends RefCounted:
	var name: String = ""
	var positions: PackedVector3Array = PackedVector3Array()
	var rotations: Array[Quaternion] = []


const CLASSES: Array[String] = ["camera", "hand", "tip", "bone", "leaf", "foot"]
const FEET: Array[String] = ["foot", "ball", "toe"]
const FINGERS: Array[String] = ["thumb", "index", "middle", "ring", "pinky", "_leaf"]

var rules: MotionRules
var tracks: Dictionary[String, Track] = {}
var hz: float = 0.0                 # sample rate of the samples; 0 = rules.sample_hz. Limits scale by rules.sample_hz / hz (a jump per frame shrinks with the frame)
var speed_jump_values: PackedFloat32Array = PackedFloat32Array()    # every jump of the last scan(), for percentiles
var rot_jump_values: PackedFloat32Array = PackedFloat32Array()
var speed_by_class: Dictionary[String, PackedFloat32Array] = {}
var rot_by_class: Dictionary[String, PackedFloat32Array] = {}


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
	var rate: float = _rate()
	for i: int in range(2, positions.size()):
		var v1: Vector3 = (positions[i - 1] - positions[i - 2]) * rate
		var v2: Vector3 = (positions[i] - positions[i - 1]) * rate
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
	var rate: float = _rate()
	for i: int in range(2, rotations.size()):
		var w1: Vector3 = _spin(rotations[i - 2], rotations[i - 1]) * rate
		var w2: Vector3 = _spin(rotations[i - 1], rotations[i]) * rate
		out.append(rad_to_deg(w2.distance_to(w1)))
	return out


func _rate() -> float:
	return hz if hz > 0.0 else rules.sample_hz


## The class of a track by its name (see the header).
static func class_of(track_name: String) -> String:
	if track_name == "camera":
		return "camera"
	if track_name == "tip":
		return "tip"
	if track_name.begins_with("hand_") or track_name.begins_with("arm_") or track_name == "lantern":
		return "hand"
	var n: String = track_name.to_lower()
	if n.length() > 4 and n[3] == "_":
		n = n.substr(4)                 # "042_middle_04_leaf_r" -> "middle_04_leaf_r"
	if n.begins_with("rd_"):
		n = n.substr(3)
	for ft: String in FEET:
		if n.begins_with(ft):
			return "foot"
	for f: String in FINGERS:
		if n.contains(f):
			return "leaf"
	if n.begins_with("hand") or n.begins_with("lowerarm") or n.begins_with("upperarm"):
		return "hand"
	return "bone"


## Speed limit (m/s) and rotation limit (deg/s) of a class, scaled to the sample rate.
func limits(cls: String) -> Vector2:
	var k: float = rules.sample_hz / _rate()
	var l: Vector2 = Vector2(rules.pop_bone_mps, rules.pop_bone_dps)
	match cls:
		"camera":
			l = Vector2(rules.pop_camera_mps, rules.pop_camera_dps)
		"hand":
			l = Vector2(rules.pop_hand_mps, rules.pop_hand_dps)
		"tip":
			l = Vector2(rules.pop_tip_mps, rules.pop_tip_dps)
		"leaf":
			l = Vector2(rules.pop_leaf_mps, rules.pop_leaf_dps)
		"foot":
			l = Vector2(rules.pop_foot_mps, rules.pop_foot_dps)
	return l * k


func scan_track(t: Track) -> Array[Pop]:
	var pops: Array[Pop] = []
	var cls: String = class_of(t.name)
	var lim: Vector2 = limits(cls)
	var sj: PackedFloat32Array = speed_jumps(t.positions)
	speed_jump_values.append_array(sj)
	var sc: PackedFloat32Array = speed_by_class.get(cls, PackedFloat32Array())
	sc.append_array(sj)
	speed_by_class[cls] = sc
	for i: int in range(sj.size()):
		if sj[i] > lim.x:
			pops.append(_pop(t.name, i + 2, "speed", sj[i], lim.x, cls))
	var rj: PackedFloat32Array = rot_jumps(t.rotations)
	rot_jump_values.append_array(rj)
	var rc: PackedFloat32Array = rot_by_class.get(cls, PackedFloat32Array())
	rc.append_array(rj)
	rot_by_class[cls] = rc
	for i: int in range(rj.size()):
		if rj[i] > lim.y:
			pops.append(_pop(t.name, i + 2, "rot", rj[i], lim.y, cls))
	return pops


## Every pop of every track, tracks in name order.
func scan() -> Array[Pop]:
	var pops: Array[Pop] = []
	speed_jump_values = PackedFloat32Array()
	rot_jump_values = PackedFloat32Array()
	speed_by_class = {}
	rot_by_class = {}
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


func _pop(track_name: String, frame: int, kind: String, jump: float, limit: float, cls: String) -> Pop:
	var p: Pop = Pop.new()
	p.track = track_name
	p.frame = frame
	p.kind = kind
	p.jump = jump
	p.limit = limit
	p.cls = cls
	return p
