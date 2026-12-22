class_name FpPoseTable
extends RefCounted
## P3-U: the authored hand poses (assets/forged/fp_arms/fp_arms_poses.json, written by tools/forge/fp_arms_poses.py from the forge's test-cylinder fits).
## A pose is the cumulative rotation of each finger joint in the frame of the skeleton (a bone's new orientation = delta x its rest orientation), the
## handle frame it closes on (origin on the handle's axis, Y along it towards the thumb, Z out of the back of the hand, X = Y x Z, in the skeleton's space
## with the hand at rest) and where the pad of each fingertip is. FpArms turns the frame into the hand bone's `socket`.

const PATH: String = "res://assets/forged/fp_arms/fp_arms_poses.json"
## P3-V: the carried pose of the whole arm, authored per weapon in front of the game's camera (tools/forge/fp_arms_carried.py). Its hand pose is in this
## table under carried_name(weapon id), right hand, with the socket of the weapon's own frame.
const CARRIED_PATH: String = "res://assets/forged/fp_arms/fp_arms_carried.json"
const CHAINS: Array[String] = ["index", "middle", "ring", "pinky", "thumb"]
const JOINTS: int = 15           # five chains of three joints

static var _cache: Dictionary[String, PoseData] = {}       # "pose|side"
static var _names: Array[StringName] = []
static var _loaded: bool = false
static var _carried: Dictionary[StringName, CarriedData] = {}       # weapon id
static var _bow: Array[BowState] = []                              # by draw share, lowest first


## P3-V: one authored state of the raised bow (fp_arms_carried.json "states"): the bow arm, and the string hand where the string is at `draw`.
class BowState:
	extends RefCounted
	var draw: float = 0.0
	var nock: Vector3 = Vector3.ZERO                     # the point of the string between the fingers, in the bow's frame (metres)
	var bow: CarriedData = null                          # the bow hand
	var string: CarriedData = null                       # the string hand
	var shoulder_offset: Vector3 = Vector3.ZERO          # camera space: the string arm's shoulder is moved by this


static func bow_states() -> Array[BowState]:
	_load()
	return _bow


## What the game needs of a weapon's carried arm besides its hand pose.
class CarriedData:
	extends RefCounted
	var weapon_id: StringName = &""
	var hand: StringName = &"r"                                   # the hand this entry is for
	var pose: StringName = &""                                    # its hand pose (get_pose with `hand`)
	var second: CarriedData = null                                # the other hand of a two-handed weapon
	var idle_pose: PackedFloat32Array = PackedFloat32Array()     # WeaponDef.idle_pose: [x, y, z, pitch, yaw, roll] of the weapon's grip frame, camera space
	var pole_camera: Vector3 = Vector3.ZERO                      # where the elbow points (camera space), in place of CombatFeel.pole_right
	var screen: Dictionary[String, Vector2] = {}                 # where each joint appears in the authored picture, 0..1 from the top left


class PoseData:
	extends RefCounted
	var name: StringName = &""
	var side: StringName = &"r"
	var deltas: Array[Quaternion] = []        # chain-major: index 1..3, middle 1..3, ring 1..3, pinky 1..3, thumb 1..3
	var frame: Transform3D = Transform3D.IDENTITY
	var pads: Dictionary[String, Vector3] = {}
	var radius: float = 0.0                    # model metres (the cylinder the pose was fitted to); 0 for a pose without a handle


static func carried_name(weapon_id: StringName) -> StringName:
	return StringName("carried_%s" % weapon_id)


static func second_name(weapon_id: StringName) -> StringName:
	return StringName("carried2_%s" % weapon_id)


## The carried arm of a weapon; null when none is authored.
static func carried(weapon_id: StringName) -> CarriedData:
	_load()
	if not _carried.has(weapon_id):
		return null
	return _carried[weapon_id]


static func carried_ids() -> Array[StringName]:
	_load()
	var out: Array[StringName] = []
	out.assign(_carried.keys())
	return out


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
	_load_carried()


static func _load_carried() -> void:
	var res: JSON = load(CARRIED_PATH) as JSON
	if res == null:
		push_error("FpPoseTable: %s is missing" % CARRIED_PATH)
		return
	var root: Dictionary = res.data
	var weapons: Dictionary = root["weapons"]
	for id: String in weapons.keys():
		var j: Dictionary = weapons[id]
		var c: CarriedData = _parse_hand(StringName(id), carried_name(StringName(id)), j)
		var idle: Array = j["idle_pose"]
		for v: Variant in idle:
			c.idle_pose.append(_num(v))
		if j.has("second"):
			var other: Dictionary = j["second"]
			c.second = _parse_hand(StringName(id), second_name(StringName(id)), other)
			c.second.idle_pose = c.idle_pose
		_carried[StringName(id)] = c
		if j.has("states"):
			var states: Dictionary = j["states"]
			for sname: String in states.keys():
				var state: Dictionary = states[sname]
				_bow.append(_parse_state(StringName(id), sname, state))
	_bow.sort_custom(func(a: BowState, b: BowState) -> bool: return a.draw < b.draw)


static func _parse_state(id: StringName, sname: String, j: Dictionary) -> BowState:
	var st: BowState = BowState.new()
	st.draw = _num(j["draw"])
	st.nock = _vec(j["nock"])
	st.bow = _parse_hand(id, StringName("bow_%s" % sname), j)
	var idle: Array = j["idle_pose"]
	for v: Variant in idle:
		st.bow.idle_pose.append(_num(v))
	var other: Dictionary = j["second"]
	st.string = _parse_hand(id, StringName("bow2_%s" % sname), other)
	st.shoulder_offset = _vec(other["shoulder_offset"])
	return st


static func _parse_hand(id: StringName, pname: StringName, j: Dictionary) -> CarriedData:
	var side: String = j.get("hand", "r")
	_cache["%s|%s" % [pname, side]] = _parse(pname, StringName(side), j)
	var c: CarriedData = CarriedData.new()
	c.weapon_id = id
	c.pose = pname
	c.hand = StringName(side)
	c.pole_camera = _vec(j["pole_camera"])
	var screen: Dictionary = j["screen"]
	for joint: String in screen.keys():
		var at: Array = screen[joint]
		c.screen[joint] = Vector2(_num(at[0]), _num(at[1]))
	return c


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
