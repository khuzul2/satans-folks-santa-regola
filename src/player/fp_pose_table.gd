class_name FpPoseTable
extends RefCounted
## P3-U: the authored hand poses (assets/forged/fp_arms/fp_arms_poses.json, written by tools/forge/fp_arms_poses.py from the forge's test-cylinder fits).
## A pose is the cumulative rotation of each finger joint in the frame of the skeleton (a bone's new orientation = delta x its rest orientation), the
## handle frame it closes on (origin on the handle's axis, Y along it towards the thumb, Z out of the back of the hand, X = Y x Z, in the skeleton's space
## with the hand at rest) and where the pad of each fingertip is. FpArms turns the frame into the hand bone's `socket`.

const PATH: String = "res://assets/forged/fp_arms/fp_arms_poses.json"
const CHAINS: Array[String] = ["index", "middle", "ring", "pinky", "thumb"]
const JOINTS: int = 15           # five chains of three joints

static var _cache: Dictionary[String, PoseData] = {}       # "pose|side"
static var _names: Array[StringName] = []
static var _loaded: bool = false


class PoseData:
	extends RefCounted
	var name: StringName = &""
	var side: StringName = &"r"
	var deltas: Array[Quaternion] = []        # chain-major: index 1..3, middle 1..3, ring 1..3, pinky 1..3, thumb 1..3
	var frame: Transform3D = Transform3D.IDENTITY
	var pads: Dictionary[String, Vector3] = {}
	var radius: float = 0.0                    # model metres (the cylinder the pose was fitted to); 0 for a pose without a handle


static func names() -> Array[StringName]:
	_load()
	return _names


static func has_pose(pose: StringName) -> bool:
	_load()
	return _names.has(pose)


## The pose `pose` of hand `side` (&"l" or &"r"); null when there is none.
static func get_pose(pose: StringName, side: StringName) -> PoseData:
	_load()
	var key: String = "%s|%s" % [pose, side]
	if not _cache.has(key):
		return null
	return _cache[key]


static func _load() -> void:
	if _loaded:
		return
	_loaded = true
	var res: JSON = load(PATH) as JSON
	if res == null:
		push_error("FpPoseTable: %s is missing" % PATH)
		return
	var root: Dictionary = res.data
	var poses: Dictionary = root["poses"]
	for pname: String in poses.keys():
		var per_side: Dictionary = poses[pname]
		_names.append(StringName(pname))
		for side: String in per_side.keys():
			var j: Dictionary = per_side[side]
			_cache["%s|%s" % [pname, side]] = _parse(StringName(pname), StringName(side), j)


static func _num(v: Variant) -> float:
	var f: float = v
	return f


static func _vec(v: Variant) -> Vector3:
	var a: Array = v
	return Vector3(_num(a[0]), _num(a[1]), _num(a[2]))


static func _parse(pname: StringName, side: StringName, j: Dictionary) -> PoseData:
	var p: PoseData = PoseData.new()
	p.name = pname
	p.side = side
	var bones: Dictionary = j["bones"]
	for chain: String in CHAINS:
		for k: int in range(1, 4):
			var q: Array = bones["%s_0%d_%s" % [chain, k, String(side)]]
			p.deltas.append(Quaternion(_num(q[0]), _num(q[1]), _num(q[2]), _num(q[3])).normalized())
	var pads: Dictionary = j.get("pads", {})
	for chain: String in pads.keys():
		p.pads[chain] = _vec(pads[chain])
	if j.has("socket"):
		var s: Dictionary = j["socket"]
		var b: Array = s["basis"]          # three columns: X, Y, Z
		p.frame = Transform3D(Basis(_vec(b[0]), _vec(b[1]), _vec(b[2])), _vec(s["origin"]))
	p.radius = _num(j.get("radius", 0.0))
	return p
