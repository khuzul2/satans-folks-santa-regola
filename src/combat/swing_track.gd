class_name SwingTrack
extends RefCounted
## P3-V: the DRAWN path of a melee swing, authored as whole arms (tools/forge/fp_arms_swings.py writes assets/forged/fp_arms/fp_arms_swings.json). The written path of
## the move (content/moves) stays the hit path: it alone decides who is struck, when, and how far. A move without an entry is drawn as it is written.

const PATH: String = "res://assets/forged/fp_arms/fp_arms_swings.json"
const DIRECTIONS: Array[String] = ["forward", "right", "left", "back"]      # moves.<move id>.<direction>, PlayerCombat.Dir

static var _tracks: Dictionary[String, SwingTrack] = {}      # "move id|direction"
static var _loaded: bool = false

var u: PackedFloat32Array = PackedFloat32Array()              # time / (windup + active + recover), rising
var frames: Array[Transform3D] = []                           # the weapon's grip frame, camera space
var poles: Array[Vector3] = []                                # where the elbow of the weapon hand points
var poles_off: Array[Vector3] = []                            # the same for the second hand on a two-handed haft; empty when not said
var shoulders: Array[Vector3] = []                            # added to the shoulder, camera space
var reverse_hit_path: bool = false                            # the drawn blade crosses the other way: the hit path runs backwards inside its window


## The pose of one moment of a track.
class Sample:
	extends RefCounted
	var frame: Transform3D = Transform3D.IDENTITY
	var pole: Vector3 = Vector3.ZERO
	var shoulder_offset: Vector3 = Vector3.ZERO
	var pole_off: Vector3 = Vector3.ZERO      # zero: not said


## The track of `move_id` for `direction` ("forward" ...), null when none is authored.
static func find(move_id: StringName, direction: String) -> SwingTrack:
	_load()
	var key: String = "%s|%s" % [String(move_id).trim_prefix("mv_"), direction]
	return _tracks[key] if _tracks.has(key) else null


func sample(at: float) -> Sample:
	var out: Sample = Sample.new()
	var n: int = u.size()
	var i: int = clampi(u.bsearch(at) - 1, 0, maxi(n - 2, 0))
	var j: int = mini(i + 1, n - 1)
	var k: float = clampf((at - u[i]) / maxf(u[j] - u[i], 1.0e-6), 0.0, 1.0)
	var turn: Quaternion = frames[i].basis.get_rotation_quaternion().slerp(frames[j].basis.get_rotation_quaternion(), k)
	out.frame = Transform3D(Basis(turn), frames[i].origin.lerp(frames[j].origin, k))
	out.pole = poles[i].lerp(poles[j], k)
	out.shoulder_offset = shoulders[i].lerp(shoulders[j], k)
	if not poles_off.is_empty():
		out.pole_off = poles_off[i].lerp(poles_off[j], k)
	return out


## The tracks of a file's text, keyed "move id|direction" (the move id without "mv_"). Entries without a track are left out.
static func parse(text: String) -> Dictionary[String, SwingTrack]:
	var out: Dictionary[String, SwingTrack] = {}
	var read: Variant = JSON.parse_string(text)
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
			t.reverse_hit_path = j.get("reverse_hit_path", false)
			var track: Dictionary = j["track"]
			var times: Array = track["u"]
			var origins: Array = track["origin"]
			var turns: Array = track["rotation"]
			var elbows: Array = track["pole_camera"]
			var offsets: Array = track["shoulder_offset"]
			var elbows_off: Array = track.get("pole_camera_off", [])
			for i: int in range(times.size()):
				var q: Array = turns[i]
				var at: float = times[i]
				t.u.append(at)
				t.frames.append(Transform3D(Basis(Quaternion(_n(q[0]), _n(q[1]), _n(q[2]), _n(q[3])).normalized()), _v(origins[i])))
				t.poles.append(_v(elbows[i]))
				t.shoulders.append(_v(offsets[i]))
				if i < elbows_off.size():
					t.poles_off.append(_v(elbows_off[i]))
			if t.u.size() > 1:
				out["%s|%s" % [name.trim_prefix("mv_"), direction]] = t
	return out


static func _load() -> void:
	if _loaded:
		return
	_loaded = true
	if ResourceLoader.exists(PATH):
		var res: JSON = load(PATH) as JSON
		_tracks = parse(JSON.stringify(res.data))


static func _n(x: Variant) -> float:
	var out: float = x
	return out


static func _v(x: Variant) -> Vector3:
	var a: Array = x
	return Vector3(_n(a[0]), _n(a[1]), _n(a[2]))
