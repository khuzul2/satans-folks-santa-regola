class_name RangedArms
extends RefCounted
## P3-Z: the DRAWN arms of the ranged weapons in motion (crossbow raise, shot and crank, bow raise, knife throw), authored by tools/forge/fp_arms_ranged.py in
## assets/forged/fp_arms/fp_arms_ranged.json (its header says what the columns mean). They change what is drawn only: a shot leaves from the frame the code always
## wrote (PlayerRanged). Read once, during loading.

const PATH: String = "res://assets/forged/fp_arms/fp_arms_ranged.json"
const POSE_PREFIX: String = "rng_"           # the file's own poses in FpPoseTable, apart from the hand-pose table's names
const SIDES: Array[StringName] = [&"r", &"l"]

static var _states: Dictionary[StringName, State] = {}
static var _loaded: bool = false
static var loads: int = 0


class Fingers:
	var poses: Array[StringName] = []
	var w: PackedFloat32Array = PackedFloat32Array()


class State:
	var seconds: float = 1.0
	var loop: bool = false
	var main: StringName = &"r"
	var off: StringName = &""                  # empty: the other hand does what it does without a weapon in it
	var u: PackedFloat32Array = PackedFloat32Array()
	var frames: Array[Transform3D] = []        # the weapon's grip frame, camera space
	var pole: PackedVector3Array = PackedVector3Array()
	var shoulder: PackedVector3Array = PackedVector3Array()
	var pole_off: PackedVector3Array = PackedVector3Array()
	var shoulder_off: PackedVector3Array = PackedVector3Array()
	var socket_main: Array[Transform3D] = []   # the weapon frame seen from the hand (skeleton rest space); empty: the pose's own
	var socket_off: Array[Transform3D] = []
	var crank_turn: PackedFloat32Array = PackedFloat32Array()
	var fingers: Dictionary[StringName, Fingers] = {}
	var scratch: Sample = Sample.new()

	## The arms at `at` (0..1 of the state). The object returned belongs to the state and is written over by the next call.
	func sample(at: float) -> Sample:
		var n: int = u.size()
		var i: int = clampi(u.bsearch(at) - 1, 0, maxi(n - 2, 0))
		var j: int = mini(i + 1, n - 1)
		var k: float = clampf((at - u[i]) / maxf(u[j] - u[i], 1.0e-6), 0.0, 1.0)
		var s: Sample = scratch
		s.state = self
		s.frame = _mix(frames[i], frames[j], k)
		s.pole = pole[i].lerp(pole[j], k)
		s.shoulder = shoulder[i].lerp(shoulder[j], k)
		if off != &"" and not pole_off.is_empty():
			s.pole_off = pole_off[i].lerp(pole_off[j], k)
			s.shoulder_off = shoulder_off[i].lerp(shoulder_off[j], k)
		if not socket_main.is_empty():
			s.socket_main = _mix(socket_main[i], socket_main[j], k)
		if not socket_off.is_empty():
			s.socket_off = _mix(socket_off[i], socket_off[j], k)
		s.crank_turn = 0.0
		if not crank_turn.is_empty():
			s.crank_turn = lerpf(crank_turn[i], crank_turn[i] + wrapf(crank_turn[j] - crank_turn[i], -0.5, 0.5), k)
		for side: StringName in fingers:
			var f: Fingers = fingers[side]
			var place: float = lerpf(f.w[i], f.w[j], k)
			var a: int = clampi(floori(place), 0, f.poses.size() - 1)
			var b: int = mini(a + 1, f.poses.size() - 1)
			s.finger_from[side] = f.poses[a]
			s.finger_to[side] = f.poses[b]
			s.finger_w[side] = clampf(place - float(a), 0.0, 1.0)
		return s

	static func _mix(a: Transform3D, b: Transform3D, k: float) -> Transform3D:
		return Transform3D(Basis(a.basis.get_rotation_quaternion().slerp(b.basis.get_rotation_quaternion(), k)), a.origin.lerp(b.origin, k))


class Sample:
	var state: State
	var frame: Transform3D = Transform3D.IDENTITY
	var pole: Vector3 = Vector3.ZERO
	var shoulder: Vector3 = Vector3.ZERO
	var pole_off: Vector3 = Vector3.ZERO
	var shoulder_off: Vector3 = Vector3.ZERO
	var socket_main: Transform3D = Transform3D.IDENTITY
	var socket_off: Transform3D = Transform3D.IDENTITY
	var crank_turn: float = 0.0
	var finger_from: Dictionary[StringName, StringName] = {}
	var finger_to: Dictionary[StringName, StringName] = {}
	var finger_w: Dictionary[StringName, float] = {}


static func state(id: StringName) -> State:
	preload_data()
	return _states.get(id)


static func preload_data() -> void:
	if _loaded:
		return
	_loaded = true
	var res: JSON = load(PATH) as JSON
	if res == null:
		push_error("RangedArms: %s is missing" % PATH)
		return
	loads += 1
	var root: Dictionary = res.data
	var poses: Dictionary = root["poses"]
	for name: String in poses.keys():
		var per_side: Dictionary = poses[name]
		for side: String in per_side.keys():
			var j: Dictionary = per_side[side]
			FpPoseTable.add_pose(StringName(POSE_PREFIX + name), StringName(side), j)
	var moves: Dictionary = root["moves"]
	for name: String in moves.keys():
		var entry: Dictionary = moves[name]
		var forward: Dictionary = entry["forward"]
		var read: State = _parse(name, forward, poses)
		if read != null:
			_states[StringName(name)] = read


static func _parse(name: String, j: Dictionary, own: Dictionary) -> State:
	var s: State = State.new()
	s.seconds = _n(j["seconds"])
	s.loop = j.get("loop", false)
	var hands: Dictionary = j["hands"]
	var main: String = hands["main"]
	var off: String = hands.get("off", "")
	s.main = StringName(main)
	s.off = StringName(off)
	var track: Dictionary = j["track"]
	var times: Array = track["u"]
	var count: int = times.size()
	for column: String in ["origin", "rotation", "pole_camera", "shoulder_offset", "pole_camera_off", "shoulder_offset_off", "crank_turn"]:
		if track.has(column) and _rows(track[column]).size() != count:
			push_error("RangedArms: %s: column %s has %d rows, u has %d" % [name, column, _rows(track[column]).size(), count])
			return null
	var origins: Array = track["origin"]
	var turns: Array = track["rotation"]
	var poles: Array = track["pole_camera"]
	var shoulders: Array = track["shoulder_offset"]
	for i: int in range(count):
		s.u.append(_n(times[i]))
		s.frames.append(_frame(origins[i], turns[i]))
		s.pole.append(_v(poles[i]))
		s.shoulder.append(_v(shoulders[i]))
		if track.has("pole_camera_off"):
			s.pole_off.append(_v(_rows(track["pole_camera_off"])[i]))
			s.shoulder_off.append(_v(_rows(track["shoulder_offset_off"])[i]))
		if track.has("crank_turn"):
			s.crank_turn.append(_n(_rows(track["crank_turn"])[i]))
	for column: String in ["socket_main", "socket_off"]:
		if not track.has(column):
			continue
		var socket: Dictionary = track[column]
		var at: Array = socket["origin"]
		var rot: Array = socket["rotation"]
		if at.size() != count or rot.size() != count:
			push_error("RangedArms: %s: column %s has %d rows, u has %d" % [name, column, at.size(), count])
			return null
		var into: Array[Transform3D] = s.socket_main if column == "socket_main" else s.socket_off
		for i: int in range(count):
			into.append(_frame(at[i], rot[i]))
	var fingers: Dictionary = j["fingers"]
	for side: String in fingers.keys():
		var entry: Dictionary = fingers[side]
		var f: Fingers = Fingers.new()
		for pose: String in _rows(entry["poses"]):
			f.poses.append(StringName(POSE_PREFIX + pose if own.has(pose) else pose))
		for w: Variant in _rows(entry["w"]):
			f.w.append(_n(w))
		if f.w.size() != count:
			push_error("RangedArms: %s: fingers %s has %d rows, u has %d" % [name, side, f.w.size(), count])
			return null
		s.fingers[StringName(side)] = f
	return s


static func _frame(origin: Variant, rotation: Variant) -> Transform3D:
	var q: Array = rotation
	return Transform3D(Basis(Quaternion(_n(q[0]), _n(q[1]), _n(q[2]), _n(q[3])).normalized()), _v(origin))


static func _rows(x: Variant) -> Array:
	var out: Array = x
	return out


static func _n(x: Variant) -> float:
	var out: float = x
	return out


static func _v(x: Variant) -> Vector3:
	var a: Array = x
	return Vector3(_n(a[0]), _n(a[1]), _n(a[2]))
