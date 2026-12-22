class_name SwingTrack
extends RefCounted
## P3-V: the DRAWN path of a melee swing, authored as whole arms (tools/forge/fp_arms_swings.py writes assets/forged/fp_arms/fp_arms_swings.json). The written path of
## the move (content/moves) stays the hit path: it alone decides who is struck, when, and how far. A move without an entry is drawn as it is written.

const PATH: String = "res://assets/forged/fp_arms/fp_arms_swings.json"
const DIRECTIONS: Array[String] = ["forward", "right", "left", "back"]      # moves.<move id>.<direction>, PlayerCombat.Dir

static var _tracks: Dictionary[String, SwingTrack] = {}      # "move id|direction"
static var _by_move: Dictionary[StringName, Array] = {}      # move id -> its tracks in DIRECTIONS order (null where none): no string is made at a blow
static var _loaded: bool = false
static var loads: int = 0                                     # how often the file was read: once, during loading

var u: PackedFloat32Array = PackedFloat32Array()              # time / (windup + active + recover), rising
var frames: Array[Transform3D] = []                           # the weapon's grip frame, camera space
var turns: Array[Quaternion] = []                             # the rotations of `frames`
var poles: Array[Vector3] = []                                # where the elbow of the weapon hand points
var poles_off: Array[Vector3] = []                            # the same for the second hand on a two-handed haft; empty when not said
var shoulders: Array[Vector3] = []                            # added to the shoulder, camera space
var _scratch: Sample = Sample.new()


## The pose of one moment of a track.
class Sample:
	extends RefCounted
	var frame: Transform3D = Transform3D.IDENTITY
	var pole: Vector3 = Vector3.ZERO
	var shoulder_offset: Vector3 = Vector3.ZERO
	var pole_off: Vector3 = Vector3.ZERO      # zero: not said


## The track of `move_id` for `direction` ("forward" ...), null when none is authored.
static func find(move_id: StringName, direction: String) -> SwingTrack:
	preload_tracks()
	var at: int = DIRECTIONS.find(direction)
	if at < 0 or not _by_move.has(move_id):
		return null
	return _by_move[move_id][at]


## Reads the swings file, once. Called during loading (PlayerCombat), so that no blow waits for it.
static func preload_tracks() -> void:
	if _loaded:
		return
	_loaded = true
	if not ResourceLoader.exists(PATH):
		return
	loads += 1
	var res: JSON = load(PATH) as JSON
	var data: Dictionary = res.data
	_use(data)


## P3-V: draw from another swings file (tools/validate/contact_check: a file is judged before it goes in). False when it does not read.
static func use_file(path: String) -> bool:
	var read: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not read is Dictionary:
		return false
	_loaded = true
	var data: Dictionary = read
	_use(data)
	return true


static func _use(data: Dictionary) -> void:
	_by_move.clear()
	_tracks = from_data(data)
	for key: String in _tracks:
		var parts: PackedStringArray = key.split("|")
		var id: StringName = StringName("mv_" + parts[0])
		if not _by_move.has(id):
			_by_move[id] = [null, null, null, null]
		_by_move[id][DIRECTIONS.find(parts[1])] = _tracks[key]


## The pose at `at`. The object returned belongs to the track and is written over by the next call.
func sample(at: float) -> Sample:
	var n: int = u.size()
	var i: int = clampi(u.bsearch(at) - 1, 0, maxi(n - 2, 0))
	var j: int = mini(i + 1, n - 1)
	var k: float = clampf((at - u[i]) / maxf(u[j] - u[i], 1.0e-6), 0.0, 1.0)
	_scratch.frame = Transform3D(Basis(turns[i].slerp(turns[j], k)), frames[i].origin.lerp(frames[j].origin, k))
	_scratch.pole = poles[i].lerp(poles[j], k)
	_scratch.shoulder_offset = shoulders[i].lerp(shoulders[j], k)
	_scratch.pole_off = Vector3.ZERO if poles_off.is_empty() else poles_off[i].lerp(poles_off[j], k)
	return _scratch


## The tracks of a file's text (the tests).
static func parse(text: String) -> Dictionary[String, SwingTrack]:
	return from_data(JSON.parse_string(text))


## The tracks of the file's data, keyed "move id|direction" (the move id without "mv_"). Entries without a track are left out; an entry whose
## arrays are not of one length is left out with an error that names it.
static func from_data(read: Variant) -> Dictionary[String, SwingTrack]:
	var out: Dictionary[String, SwingTrack] = {}
	if not read is Dictionary:
		push_error("SwingTrack: the swings file is not a JSON object")
		return out
	var root: Dictionary = read
	var moves: Dictionary = root.get("moves", {})
	for name: String in moves.keys():
		var entry: Dictionary = moves[name]
		for direction: String in DIRECTIONS:
			if not entry.has(direction):
				continue
			var j: Dictionary = entry[direction]
			if not j.has("track"):
				continue
			var t: SwingTrack = SwingTrack.new()
			var track: Dictionary = j["track"]
			var times: Array = track.get("u", [])
			var origins: Array = track.get("origin", [])
			var rotations: Array = track.get("rotation", [])
			var elbows: Array = track.get("pole_camera", [])
			var offsets: Array = track.get("shoulder_offset", [])
			var elbows_off: Array = track.get("pole_camera_off", [])
			var count: int = times.size()
			if origins.size() != count or rotations.size() != count or elbows.size() != count or offsets.size() != count \
					or (not elbows_off.is_empty() and elbows_off.size() != count):
				push_error("SwingTrack: the track %s %s has arrays of different lengths (u %d, origin %d, rotation %d, pole %d, shoulder %d, pole_off %d)"
						% [name, direction, count, origins.size(), rotations.size(), elbows.size(), offsets.size(), elbows_off.size()])
				continue
			for i: int in range(count):
				var q: Array = rotations[i]
				var at: float = times[i]
				var turn: Quaternion = Quaternion(_n(q[0]), _n(q[1]), _n(q[2]), _n(q[3])).normalized()
				t.u.append(at)
				t.turns.append(turn)
				t.frames.append(Transform3D(Basis(turn), _v(origins[i])))
				t.poles.append(_v(elbows[i]))
				t.shoulders.append(_v(offsets[i]))
				if not elbows_off.is_empty():
					t.poles_off.append(_v(elbows_off[i]))
			if count > 1:
				out["%s|%s" % [name.trim_prefix("mv_"), direction]] = t
	return out


static func _n(x: Variant) -> float:
	var out: float = x
	return out


static func _v(x: Variant) -> Vector3:
	var a: Array = x
	return Vector3(_n(a[0]), _n(a[1]), _n(a[2]))
