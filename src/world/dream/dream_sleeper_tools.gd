class_name DreamSleeperTools
extends Node3D
## What the sleepers of the drowned village work with (DreamSleeper): the thing in the right hand, moved after every
## pose, and what stands before them in the water. Made once, of a few hundred triangles each and in the game's own
## materials, and shared by all at the same work. Also what else sets one at a work apart from the next: fingers, pace.
##
## Up to KNEAD the things stand in metres. From HAUL on all is in the skeleton's frame, where DreamSleeperWork has its
## measures: a small woman's trough is as much lower as she is smaller.

const Act = DreamSleeperPose.Act
const MAT: String = "res://assets/forged/materials/%s.tres"
const AXE: String = "res://assets/forged/held/handaxe.glb"
const SEED: int = 5170
const ROPE_R: float = 0.0125
const KNOTS_M: float = 0.56                # between two knots of the rope: what one pull brings in
const TAIL_PARTS: int = 5
const WOOL: Vector3 = Vector3(0.215, 1.66, 0.2)       # SPIN: where the thread leaves the distaff (bind pose)
const GRAINS_FALL_M: float = 1.25
## How far each joint of a finger bends (degrees), first to last; the little finger a little more than the first.
const GRASPS: Dictionary[StringName, Vector3] = {
	&"fist": Vector3(58.0, 84.0, 42.0), &"knock": Vector3(80.0, 100.0, 62.0), &"pinch": Vector3(48.0, 44.0, 22.0),
	&"rub": Vector3(30.0, 42.0, 26.0), &"flat": Vector3(6.0, 12.0, 8.0), &"loose": Vector3(16.0, 26.0, 16.0),
}

static var _meshes: Dictionary[StringName, Mesh] = {}
static var _mats: Dictionary[String, Material] = {}

var pose: DreamSleeperPose = null
var _skeleton: Skeleton3D = null
var _held: Node3D = null
var _worn: Node3D = null                   # moves with the belt or the chest
var _parts: Array[Node3D] = []             # rope, thread, seed: laid anew each time


## Gives `sleeper` (its pose and skeleton there already) the things of its work, a hand that fits them and a pace.
static func equip(sleeper: DreamSleeper) -> DreamSleeperTools:
	var out: DreamSleeperTools = DreamSleeperTools.new()
	out.name = "Tools"
	out.pose = sleeper.pose
	out._skeleton = sleeper.skeleton
	out.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF     # it stays in a hand that is drawn as it is
	sleeper.add_child(out)
	vary(sleeper.pose, sleeper.actor_id)
	if DreamSleeperPose.is_whole(sleeper.pose.act):
		out.transform = sleeper.global_transform.affine_inverse() * sleeper.skeleton.global_transform
		sleeper.pose.size = out.scale.y
		for found: Node in sleeper.find_children("*", "AnimationPlayer", true, false):
			(found as AnimationPlayer).active = false      # the pose does everything but the fingers, and they are still
		out._close_hands(DreamSleeperPose.Act.AWAKE if sleeper.pose.bare else sleeper.pose.act)
		if sleeper.pose.bare:
			out._close_hand("l", &"fist")          # the candle
	if not sleeper.pose.bare:
		out._build(sleeper.pose.act)
	return out


## No two at the same work in step: each has their own place in it and their own pace.
static func vary(p_pose: DreamSleeperPose, who: StringName) -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = hash(String(who)) * 7919 + SEED        # neighbours' names have neighbouring hashes
	p_pose.phase = rng.randf_range(0.0, 97.0)
	p_pose.pace = 1.0 + DreamSleeperWork.PACE_SPREAD * rng.randf_range(-1.0, 1.0)


## After every pose: the things follow the hand.
func follow() -> void:
	if pose.bare:
		return
	match pose.act:
		Act.SIT, Act.SMOOTH, Act.PRAY, Act.GATHER, Act.KNEAD, Act.KNOCK, Act.AWAKE:
			pass
		Act.HAMMER, Act.SWEEP:
			_follow_hand()
		Act.HAUL:
			_lay_rope()
		Act.SPIN:
			_worn.transform = pose.chest
			var pinch: Vector3 = pose.tool.origin
			_lay(_parts[0], pose.chest * WOOL, pinch)
			_lay(_parts[1], pinch + Vector3(0.0, -pose.work.amount, 0.0), pinch)
			_held.transform = Transform3D(Basis(Vector3.UP, pose.work.spin), pinch + Vector3(0.0, -pose.work.amount, 0.0))
		Act.SOW:
			_worn.transform = pose.belt
			var fallen: float = pose.work.amount
			_held.visible = fallen > 0.0 and fallen < 1.0
			if _held.visible:
				var spread: float = 0.35 + 1.3 * fallen
				_held.transform = Transform3D(Basis.IDENTITY.scaled(Vector3(spread, 0.6 + fallen, spread)),
						Vector3(-0.42 - 0.3 * fallen, 1.2 - GRAINS_FALL_M * fallen * fallen, 0.55 + 0.55 * fallen))
		_:
			_held.transform = pose.tool


func _follow_hand() -> void:
	var frame: Transform3D = _skeleton.global_transform
	var right: Vector3 = frame * pose.hand_r
	if pose.act == Act.SWEEP:
		var head_at: Vector3 = global_position + global_basis * Vector3(0.45 * sin(pose.time * 0.9), 0.12, 0.62)
		_held.global_transform = Transform3D(Basis(Quaternion(Vector3.UP, (right - head_at).normalized())), head_at)
	else:
		var fore: Vector3 = (right - frame * pose.elbow_r).normalized()
		_held.global_transform = Transform3D(Basis(Quaternion(Vector3.UP, fore.cross(global_basis.x).normalized())), right)


## Out of the water to the stake (that part only has its knots moving), to the hand, and down into the water again.
func _lay_rope() -> void:
	var fist: Vector3 = pose.tool.origin
	var stake: Vector3 = DreamSleeperWork.STAKE
	_lay(_parts[0], fist, stake)
	var sag: Vector3 = Vector3(fist.x - 0.07, fist.y * 0.12, lerpf(fist.z, DreamSleeperWork.TAIL.z, 0.55))
	var from: Vector3 = fist
	for i: int in range(TAIL_PARTS):
		var u: float = float(i + 1) / float(TAIL_PARTS)
		var to: Vector3 = fist.lerp(sag, u).lerp(sag.lerp(DreamSleeperWork.TAIL, u), u)
		_lay(_parts[1 + i], from, to)
		from = to
	var home: Vector3 = fist - stake
	var out: Vector3 = _rope_end() - stake
	var come: float = pose.work.spin - floorf(pose.work.spin)
	for j: int in range(3):
		var knot: Node3D = _parts[1 + TAIL_PARTS + j]
		var along: float = (float(j) - 2.0 + come) * KNOTS_M
		knot.visible = along < home.length() - 0.06
		knot.position = stake + (home if along > 0.0 else out).normalized() * absf(along)


static func _rope_end() -> Vector3:
	return Vector3(DreamSleeperWork.STAKE.x + 0.14, -0.1, DreamSleeperWork.STAKE.z + 1.25)


## A thing one unit long along Y, laid from `a` to `b`.
static func _lay(node: Node3D, a: Vector3, b: Vector3) -> void:
	var way: Vector3 = b - a
	var y: Vector3 = way.normalized()
	var x: Vector3 = y.cross(Vector3.BACK if absf(y.z) < 0.9 else Vector3.RIGHT).normalized()
	node.transform = Transform3D(Basis(x, way, x.cross(y)), a)


# --- the hands --------------------------------------------------------------------------------------

func _close_hands(act: DreamSleeperPose.Act) -> void:
	var right: StringName = &"fist"
	match act:
		Act.KNOCK: right = &"knock"
		Act.SPIN, Act.SOW: right = &"pinch"
		Act.WASH: right = &"rub"
		Act.OFFER: right = &"flat"
		Act.AWAKE: right = &"loose"
	_close_hand("r", right)
	_close_hand("l", &"loose" if act == Act.AWAKE else &"fist")


## The fingers of one hand bent as in `grasp`. A fist keeps the clip's thumb, an open hand has the thumb of the bind pose.
func _close_hand(side: String, grasp: StringName) -> void:
	var bend: Vector3 = GRASPS[grasp]
	var hand: Basis = _skeleton.get_bone_global_rest(_skeleton.find_bone("hand_" + side)).basis
	var to_palm: float = 1.0 if side == "r" else -1.0
	var fingers: PackedStringArray = ["index", "middle", "ring", "pinky"]
	for f: int in range(4):
		for joint: int in range(3):
			var b: int = _skeleton.find_bone("%s_0%d_%s" % [fingers[f], joint + 1, side])
			if b < 0:
				continue
			var about: Vector3 = (_skeleton.get_bone_global_rest(b).basis.inverse() * hand.z).normalized()
			var angle: float = deg_to_rad(bend[joint] * (0.94 + 0.05 * f)) * to_palm
			_skeleton.set_bone_pose_rotation(b, _skeleton.get_bone_rest(b).basis.get_rotation_quaternion() * Quaternion(about, angle))
	if grasp in [&"flat", &"loose"]:
		for joint: int in range(3):
			var b: int = _skeleton.find_bone("thumb_0%d_%s" % [joint + 1, side])
			if b >= 0:
				_skeleton.set_bone_pose_rotation(b, _skeleton.get_bone_rest(b).basis.get_rotation_quaternion())
	elif grasp == &"knock":
		_lay_thumb(side)


## An empty fist: the thumb across the fingers.
func _lay_thumb(side: String) -> void:
	var on: Vector3 = _skeleton.get_bone_global_pose(_skeleton.find_bone("index_03_" + side)).origin \
			.lerp(_skeleton.get_bone_global_pose(_skeleton.find_bone("middle_03_" + side)).origin, 0.8)
	var most: PackedFloat32Array = [0.4, 0.75, 0.9]
	for joint: int in range(3):
		var b: int = _skeleton.find_bone("thumb_0%d_%s" % [joint + 1, side])
		if b < 0:
			return
		_skeleton.set_bone_pose_rotation(b, _skeleton.get_bone_rest(b).basis.get_rotation_quaternion())
		var at: Transform3D = _skeleton.get_bone_global_pose(b)
		var way: Vector3 = at.basis.y.normalized()
		var there: Vector3 = (on - at.origin).normalized()
		var turned: Basis = Basis(way.cross(there).normalized(), minf(way.angle_to(there), most[joint])) * at.basis
		var parent: Basis = _skeleton.get_bone_global_pose(_skeleton.get_bone_parent(b)).basis
		_skeleton.set_bone_pose_rotation(b, (parent.inverse() * turned).get_rotation_quaternion())


# --- building ---------------------------------------------------------------------------------------

func _build(act: DreamSleeperPose.Act) -> void:
	match act:
		Act.HAMMER, Act.SWEEP, Act.KNEAD:
			_build_first(act)
		Act.HAUL:
			_stand(&"stake", _stake)
			_parts.append(_part(&"rope", _rope.bind(0.7), true))
			for i: int in range(TAIL_PARTS):
				_parts.append(_part(&"rope_tail", _rope.bind(0.2), true))
			for i: int in range(3):
				_parts.append(_part(&"knot", _knot, true))
		Act.DIG:
			_held = _part(&"hoe", _hoe)
			_stand(&"clods", _clods)
		Act.CHOP:
			_held = _part(&"axe", _axe)
			_stand(&"block", _block)
		Act.WASH:
			_held = _part(&"wash_cloth", _wash_cloth)
			_stand(&"trough", _trough)
		Act.SPIN:
			_worn = _part(&"distaff", _distaff)
			_held = _part(&"spindle", _spindle)
			for i: int in range(2):
				_parts.append(_part(&"thread", _thread, true))
		Act.STIR:
			_held = _part(&"paddle", _paddle)
			_stand(&"pot", _pot)
		Act.SCRAPE:
			_held = _part(&"scraper", _scraper)
			_stand(&"beam", _beam)
		Act.SOW:
			_worn = _part(&"seed_bag", _seed_bag)
			_held = _part(&"grains", _grains, true)
			_held.visible = false
		Act.OFFER:
			_held = _part(&"gift", _gift)
		Act.RING:
			_held = _part(&"bell_rope", _bell_rope)
		Act.WATCH:
			_held = _part(&"spear", _spear)


## A thing that moves; `thin`: too thin to be worth a shadow.
func _part(id: StringName, make: Callable, thin: bool = false) -> MeshInstance3D:
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.name = String(id).to_pascal_case()
	mi.mesh = _mesh(id, make)
	mi.layers = DreamPlace.RENDER_LAYER
	if thin:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi, true)
	return mi


## A thing that stands.
func _stand(id: StringName, make: Callable) -> void:
	_part(id, make)


static func _mesh(id: StringName, make: Callable) -> Mesh:
	if not _meshes.has(id):
		var made: Mesh = make.call()
		_meshes[id] = made
	return _meshes[id]


## A material of the game.
static func _mat(id: String) -> Material:
	if not _mats.has(id):
		_mats[id] = load(MAT % id) as Material
	return _mats[id]


## The game's cloth in another dye and weave (metres to one repeat), its pattern going with the thing it is on.
static func _cloth(id: String, dye: Color, weave_m: float) -> Material:
	if not _mats.has(id):
		var mat: ShaderMaterial = _mat("mat_cloth").duplicate() as ShaderMaterial
		mat.set_shader_parameter(&"triplanar_object_space", true)
		mat.set_shader_parameter(&"tint", dye)
		mat.set_shader_parameter(&"tile_metres", weave_m)
		_mats[id] = mat
	return _mats[id]


## A material of the game with most of its colour gone out of it, as everything has down here.
static func _dulled(id: String, tint: Color, saturation: float) -> Material:
	var own: String = id + "_dulled"
	if not _mats.has(own):
		var mat: ShaderMaterial = _mat(id).duplicate() as ShaderMaterial
		mat.set_shader_parameter(&"tint", tint)
		mat.set_shader_parameter(&"saturation", saturation)
		_mats[own] = mat
	return _mats[own]


## The three with things of the first six: hammer and anvil, broom, trough of dough.
func _build_first(act: DreamSleeperPose.Act) -> void:
	var wood: Material = _mat("mat_timber")
	var iron: Material = _mat("mat_iron")
	if act == Act.HAMMER:
		_held = Node3D.new()
		add_child(_held)
		_add(_held, _box(Vector3(0.035, 0.34, 0.035)), wood, Vector3(0.0, 0.11, 0.0))
		_add(_held, _box(Vector3(0.07, 0.08, 0.17)), iron, Vector3(0.0, 0.29, 0.0))
		_add(self, _box(Vector3(0.36, 0.55, 0.3)), wood, Vector3(-0.1, 0.27, 0.62))
		_add(self, _box(Vector3(0.4, 0.13, 0.2)), iron, Vector3(-0.06, 0.62, 0.62))
		var horn: CylinderMesh = CylinderMesh.new()
		horn.top_radius = 0.005
		horn.bottom_radius = 0.065
		horn.height = 0.26
		_add(self, horn, iron, Vector3(-0.39, 0.62, 0.62)).rotation.z = PI * 0.5
	elif act == Act.SWEEP:
		_held = Node3D.new()
		add_child(_held)
		_add(_held, _box(Vector3(0.035, 1.25, 0.035)), wood, Vector3(0.0, 0.62, 0.0))
		var straw: CylinderMesh = CylinderMesh.new()
		straw.top_radius = 0.035
		straw.bottom_radius = 0.13
		straw.height = 0.34
		_add(_held, straw, _mat("mat_hay"), Vector3(0.0, 0.06, 0.0))
	elif act == Act.KNEAD:
		_add(self, _box(Vector3(0.85, 0.2, 0.42)), wood, Vector3(-0.1, 0.78, 0.55))
		for x: float in [-0.45, 0.25]:
			_add(self, _box(Vector3(0.07, 0.75, 0.3)), wood, Vector3(x, 0.34, 0.55))
		var dough: SphereMesh = SphereMesh.new()
		dough.radius = 0.16
		dough.height = 0.15
		_add(self, dough, _mat("mat_plaster"), Vector3(-0.12, 0.9, 0.55))


func _box(size: Vector3) -> BoxMesh:
	var mesh: BoxMesh = BoxMesh.new()
	mesh.size = size
	return mesh


func _add(parent: Node3D, mesh: Mesh, mat: Material, at: Vector3) -> MeshInstance3D:
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = at
	mi.layers = DreamPlace.RENDER_LAYER
	parent.add_child(mi)
	return mi


# --- the things -------------------------------------------------------------------------------------

## A crooked stake with a fork, and the part of the rope that comes to it out of the water.
static func _stake() -> Mesh:
	var f: Form = Form.new(1)
	var at: Vector3 = DreamSleeperWork.STAKE
	var wood: Material = _mat("mat_timber_worn")
	f.tube(wood, [at + Vector3(0.05, -1.05, 0.02), at + Vector3(0.045, -0.8, 0.028), at + Vector3(0.022, -0.6, 0.03), at + Vector3(0.018, -0.55, 0.027),
			at + Vector3(-0.012, -0.36, 0.004), at + Vector3(-0.02, -0.22, -0.004), at + Vector3(0.0, -0.06, 0.0)], [0.052, 0.045, 0.053, 0.044, 0.041, 0.048, 0.044], 9, 0.13, true)
	# the fork, its arms broken off
	f.tube(wood, [at + Vector3(0.0, -0.1, 0.0), at + Vector3(-0.045, -0.02, 0.004), at + Vector3(-0.058, 0.05, 0.012), at + Vector3(-0.078, 0.1, 0.018), at + Vector3(-0.084, 0.114, 0.018)],
			[0.036, 0.029, 0.025, 0.023, 0.017], 7, 0.14, true)
	f.tube(wood, [at + Vector3(0.005, -0.1, 0.0), at + Vector3(0.044, -0.03, -0.006), at + Vector3(0.06, 0.05, -0.012), at + Vector3(0.09, 0.13, -0.014), at + Vector3(0.097, 0.147, -0.013)],
			[0.036, 0.031, 0.027, 0.026, 0.018], 7, 0.14, true)
	f.tube(wood, [at + Vector3(0.0, -0.4, 0.0), at + Vector3(-0.05, -0.36, 0.015), at + Vector3(-0.075, -0.33, 0.012)], [0.02, 0.013, 0.005], 6, 0.15)
	var end: Vector3 = _rope_end()
	f.twine(_rope_mat(), [at, at.lerp(end, 0.33) + Vector3(0.0, -0.035, 0.0), at.lerp(end, 0.66) + Vector3(0.0, -0.035, 0.0), end],
			[ROPE_R, ROPE_R, ROPE_R, ROPE_R])
	return f.done()


static func _rope_mat() -> Material:
	return _cloth("rope", Color(0.62, 0.52, 0.38), 0.16)


static func _rope(length: float) -> Mesh:
	var f: Form = Form.new(2)
	f.twine(_rope_mat(), [Vector3.ZERO, Vector3(0.0, 1.0, 0.0)], [ROPE_R, ROPE_R], length)
	return f.done()


static func _knot() -> Mesh:
	var f: Form = Form.new(3)
	f.tube(_rope_mat(), [Vector3(-0.03, 0.0, 0.0), Vector3(-0.015, 0.0, 0.0), Vector3(0.012, 0.002, 0.0), Vector3(0.03, 0.0, 0.002)],
			[0.012, 0.026, 0.027, 0.011], 7, 0.18)
	f.tube(_rope_mat(), [Vector3(0.005, 0.0, 0.01), Vector3(0.0, -0.03, 0.03), Vector3(-0.012, -0.085, 0.034)], [0.009, 0.008, 0.005], 5, 0.1)
	return f.done()


## Along +Y to the iron, whose blade looks along +X.
static func _hoe() -> Mesh:
	var f: Form = Form.new(4)
	var head: float = DreamSleeperWork.HOE_HEAD
	f.tube(_mat("held/mat_held_ash"), [Vector3(0.005, -0.2, 0.0), Vector3(-0.004, 0.1, 0.003), Vector3(0.0, 0.42, 0.0), Vector3(0.003, head + 0.035, 0.0)],
			[0.0165, 0.0175, 0.0165, 0.02], 8, 0.05)
	var iron: Material = _mat("held/mat_held_rust")
	f.tube(iron, [Vector3(0.0, head - 0.034, 0.0), Vector3(0.0, head - 0.028, 0.0), Vector3(0.0, head + 0.026, 0.0), Vector3(0.0, head + 0.03, 0.0)],
			[0.024, 0.031, 0.031, 0.025], 9, 0.05)
	# the blade: narrow and thick at the eye, broad and worn round at the edge, bent a little to the haft
	var far: float = DreamSleeperWork.HOE_BLADE
	var rows: Array[PackedVector3Array] = []
	for step: Vector4 in [Vector4(0.018, 0.026, 0.011, 0.0), Vector4(0.06, 0.05, 0.007, 0.004), Vector4(0.12, 0.074, 0.005, 0.0),
			Vector4(far - 0.02, 0.083, 0.004, -0.012), Vector4(far, 0.066, 0.0015, -0.018)]:
		rows.append(PackedVector3Array([Vector3(step.x, head + step.w - step.z, -step.y), Vector3(step.x + 0.006, head + step.w - step.z, 0.0),
				Vector3(step.x - 0.004, head + step.w - step.z, step.y), Vector3(step.x - 0.004, head + step.w + step.z, step.y),
				Vector3(step.x + 0.006, head + step.w + step.z, 0.0), Vector3(step.x, head + step.w + step.z, -step.y)]))
	f.rings(iron, rows, false)
	return f.done()


## What the hoe has brought up: wet clods beside the furrow, half out of the water.
static func _clods() -> Mesh:
	var f: Form = Form.new(5)
	var soil: Material = _dulled("mat_ground_mud", Color(0.6, 0.57, 0.54), 0.5)
	f.lump(soil, Vector3(-0.52, -0.03, 0.62), Vector3(0.24, 0.13, 0.32), 0.22)
	f.lump(soil, Vector3(-0.42, 0.02, 0.86), Vector3(0.13, 0.08, 0.11), 0.3)
	f.lump(soil, Vector3(-0.6, 0.06, 0.52), Vector3(0.1, 0.08, 0.12), 0.3)
	f.lump(soil, Vector3(-0.3, -0.02, 0.98), Vector3(0.07, 0.05, 0.08), 0.3)
	return f.done()


static func _axe() -> Mesh:
	var scene: Node = (load(AXE) as PackedScene).instantiate()
	var found: Array[Node] = scene.find_children("*", "MeshInstance3D", true, false)
	var mesh: Mesh = (found[0] as MeshInstance3D).mesh if not found.is_empty() else null
	scene.free()
	return mesh


## A chopping block, the billet on it, and what has been split so far.
static func _block() -> Mesh:
	var f: Form = Form.new(6)
	var top: Vector3 = DreamSleeperWork.BLOCK
	var bark: Material = _mat("mat_bark")
	var cut: Material = _mat("mat_timber")
	var y: float = 0.5
	f.tube(bark, [Vector3(top.x, -0.3, top.z), Vector3(top.x, 0.02, top.z), Vector3(top.x + 0.01, 0.3, top.z), Vector3(top.x, y - 0.012, top.z)],
			[0.235, 0.225, 0.2, 0.205], 13, 0.07, false)
	f.lathe(cut, Vector3(top.x, 0.0, top.z), [Vector2(0.203, y - 0.013), Vector2(0.196, y), Vector2(0.1, y - 0.006), Vector2(0.0, y - 0.002)], 13, 0.03)
	# the billet has been opened a hand's breadth already
	for side: float in [-1.0, 1.0]:
		var rows: Array[PackedVector3Array] = []
		for step: Vector3 in [Vector3(y - 0.01, 0.072, 0.004), Vector3(y + 0.13, 0.07, 0.006), Vector3(top.y, 0.069, 0.017)]:
			var row: PackedVector3Array = [Vector3(top.x + side * step.z, step.x, top.z - step.y), Vector3(top.x + side * step.z, step.x, top.z + step.y)]
			for i: int in range(1, 6):
				var a: float = PI * float(i) / 6.0
				row.append(Vector3(top.x + side * (step.z + sin(a) * step.y * 0.96), step.x, top.z + cos(a) * step.y))
			rows.append(row)
		f.rings(cut, rows, true)
	for log_: Array in [[Vector3(-0.52, 0.015, 0.74), 0.6, 0.0], [Vector3(-0.5, 0.02, 0.48), -0.5, 1.9], [Vector3(0.2, 0.01, 0.98), 1.3, 0.7],
			[Vector3(-0.55, 0.075, 0.62), 2.1, 2.6]]:
		var at: Vector3 = log_[0]
		var yaw: float = log_[1]
		var roll: float = log_[2]
		var turn: Basis = Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, roll)
		var ends: Array[PackedVector3Array] = []
		for x: float in [-0.14, 0.0, 0.13]:
			var ring: PackedVector3Array = PackedVector3Array()
			for p: Vector2 in [Vector2(-0.062, 0.0), Vector2(0.06, 0.002), Vector2(0.05, 0.036), Vector2(0.004, 0.06), Vector2(-0.045, 0.04)]:
				ring.append(at + turn * Vector3(x, p.y - 0.02, p.x + 0.006 * x))
			ends.append(ring)
		f.rings(cut, ends, true)
	return f.done()


## A trough hollowed from a trunk, on two cradles, a ribbed board slanting into it, and a sheet drawn over its lower end.
static func _trough() -> Mesh:
	var f: Form = Form.new(7)
	var wood: Material = _mat("mat_timber_worn")
	var mid: Vector3 = Vector3(0.02, 0.66, 0.66)
	var shell: Array[PackedVector3Array] = []
	for x: float in [-0.46, -0.45, -0.2, 0.08, 0.4, 0.47, 0.48]:
		var r: float = 0.225 + f.off(0.007) - (0.012 if absf(x - 0.01) > 0.465 else 0.0)
		var row: PackedVector3Array = PackedVector3Array()
		for i: int in range(9):
			var a: float = PI * float(i) / 8.0
			row.append(mid + Vector3(x, -sin(a) * r * 1.16 + f.off(0.004), cos(a) * r))
		for i: int in range(9):
			var a: float = PI * float(8 - i) / 8.0
			row.append(mid + Vector3(x, -sin(a) * (r - 0.045) * 1.12 + f.off(0.003), cos(a) * (r - 0.034)))
		shell.append(row)
	f.rings(wood, shell, false)
	# its ends are left standing
	for x: float in [-0.44, 0.44]:
		var wall: Array[PackedVector3Array] = []
		for dx: float in [-0.022, 0.022]:
			var row: PackedVector3Array = PackedVector3Array()
			for i: int in range(9):
				var a: float = PI * float(i) / 8.0
				row.append(mid + Vector3(x + dx, -sin(a) * 0.235 - 0.012, cos(a) * 0.205))
			wall.append(row)
		f.rings(wood, wall, true)
	for x: float in [-0.3, 0.32]:
		for side: float in [-1.0, 1.0]:
			f.tube(wood, [mid + Vector3(x + f.off(0.01), -0.98, side * 0.24), mid + Vector3(x, -0.16, -side * 0.02 + side * 0.19)], [0.032, 0.028], 6, 0.08)
		f.tube(wood, [mid + Vector3(x, -0.29, -0.23), mid + Vector3(x, -0.285, 0.24)], [0.026, 0.028], 6, 0.08)
	f.quad(DreamPlaces._water(), mid + Vector3(-0.42, -0.085, -0.165), mid + Vector3(0.42, -0.085, -0.165), mid + Vector3(0.42, -0.085, 0.165),
			mid + Vector3(-0.42, -0.085, 0.165))
	# the board
	var near: Vector3 = DreamSleeperWork.BOARD_NEAR
	var far: Vector3 = DreamSleeperWork.BOARD_FAR
	var slope: Vector3 = (far - near).normalized()
	var out: Vector3 = Vector3(0.0, slope.z, -slope.y)
	var ribs: Array[PackedVector3Array] = []
	var n: int = 19
	for i: int in range(n + 1):
		var at: Vector3 = (near - slope * 0.03).lerp(far + slope * 0.09, float(i) / float(n))
		var up: Vector3 = out * (0.004 if i % 2 == 0 or i < 2 else -0.005)
		var half: float = 0.145 + f.off(0.002)
		ribs.append(PackedVector3Array([at + up + Vector3(-half, 0, 0), at + up + Vector3(half, 0, 0), at - out * 0.022 + Vector3(half, 0, 0), at - out * 0.022 + Vector3(-half, 0, 0)]))
	f.rings(_mat("mat_timber"), ribs, true)
	# ...stands on two legs of its own at the washer's end
	for side: float in [-1.0, 1.0]:
		f.tube(wood, [near + slope * 0.03 - out * 0.02 + Vector3(side * 0.115, 0.0, 0.0), Vector3(near.x + side * 0.15, -0.35, near.z - 0.02)], [0.021, 0.019], 6, 0.08)
	f.tube(wood, [Vector3(near.x - 0.14, 0.34, near.z), Vector3(near.x + 0.14, 0.33, near.z)], [0.014, 0.015], 6, 0.08)
	# the sheet: over the board's left edge and the rim, down into the water
	var sheet: Array[PackedVector3Array] = []
	for j: int in range(8):
		var v: float = float(j) / 7.0
		var row: PackedVector3Array = PackedVector3Array()
		for i: int in range(10):
			var u: float = float(i) / 9.0
			var x: float = near.x - 0.13 + 0.27 * u + 0.012 * sin(v * 7.0 + u * 3.0)
			var at: Vector3 = near + slope * lerpf(0.2, 0.47, v)
			row.append(Vector3(x, at.y, at.z) + out * (0.012 + 0.009 * sin(u * 17.0 + v * 4.0) + 0.006 * sin(v * 15.0 + u * 5.0) + f.off(0.003)))
		sheet.append(row)
	f.sheet(_linen(), sheet)
	var fall: Array[PackedVector3Array] = []
	for j: int in range(9):
		var v: float = float(j) / 8.0
		var row: PackedVector3Array = PackedVector3Array()
		for i: int in range(8):
			var u: float = float(i) / 7.0
			var a: float = clampf((v - 0.2) * 4.0, 0.0, 1.0) * PI * 0.5
			var z: float = mid.z - 0.12 - 0.135 * smoothstep(0.0, 0.42, v) - 0.012 * sin(u * 14.0 + v * 2.0) * v
			var y: float = mid.y - 0.05 + 0.075 * sin(minf(v / 0.42, 1.0) * PI * 0.62) - maxf(v - 0.36, 0.0) * (0.55 + 0.1 * sin(u * 4.0)) - 0.01 * sin(a)
			row.append(Vector3(0.14 + 0.2 * u + 0.015 * sin(v * 5.0) + f.off(0.002), y, z))
		fall.append(row)
	f.sheet(_linen(), fall)
	return f.done()


static func _linen() -> Material:
	return _cloth("linen", Color(0.92, 0.86, 0.75), 0.5)


## The wet bundle under the washing hand; Y out of the board.
static func _wash_cloth() -> Mesh:
	var f: Form = Form.new(8)
	f.lump(_linen(), Vector3(0.0, 0.004, 0.005), Vector3(0.105, 0.034, 0.075), 0.3, 9, 6)
	var tail: Array[PackedVector3Array] = []
	for j: int in range(5):
		var v: float = float(j) / 4.0
		var row: PackedVector3Array = PackedVector3Array()
		for i: int in range(8):
			var u: float = float(i) / 7.0 - 0.5
			row.append(Vector3(u * (0.17 + 0.05 * v), 0.012 * (1.0 - v) - 0.012 + 0.012 * sin(u * 26.0 + v * 2.0), 0.03 + 0.13 * v + f.off(0.008)))
		tail.append(row)
	f.sheet(_linen(), tail)
	return f.done()


## Tucked under the left arm (bind pose): a stick, and the wool tied round its upper end.
static func _distaff() -> Mesh:
	var f: Form = Form.new(9)
	var foot: Vector3 = Vector3(0.15, 0.93, 0.14)
	var head: Vector3 = Vector3(0.235, 1.86, 0.17)
	f.tube(_mat("held/mat_held_ash"), [foot, foot.lerp(head, 0.5) + Vector3(0.006, 0.0, 0.0), head], [0.0115, 0.0105, 0.008], 7, 0.06)
	var wool: Material = _wool()
	var points: Array[Vector3] = []
	var radii: Array[float] = []
	for step: Vector2 in [Vector2(0.695, 0.012), Vector2(0.71, 0.031), Vector2(0.735, 0.043), Vector2(0.765, 0.05), Vector2(0.8, 0.057), Vector2(0.826, 0.053),
			Vector2(0.85, 0.056), Vector2(0.885, 0.05), Vector2(0.92, 0.043), Vector2(0.95, 0.031), Vector2(0.975, 0.019), Vector2(0.985, 0.006)]:
		points.append(foot.lerp(head, step.x) + Vector3(0.006 * sin(step.x * 31.0), 0.0, 0.006 * cos(step.x * 23.0)))
		radii.append(step.y)
	f.tube(wool, points, radii, 13, 0.1)
	# the ribbon round it, and the tuft that is being drawn out
	f.tube(_mat("held/mat_held_strap"), [foot.lerp(head, 0.816), foot.lerp(head, 0.827)], [0.063, 0.063], 13, 0.03)
	f.tube(wool, [foot.lerp(head, 0.8), WOOL + Vector3(-0.002, 0.02, 0.012), WOOL], [0.04, 0.018, 0.003], 7, 0.15)
	return f.done()


static func _wool() -> Material:
	return _cloth("wool", Color(0.85, 0.8, 0.7), 0.22)


static func _thread() -> Mesh:
	var f: Form = Form.new(10)
	f.tube(_wool(), [Vector3.ZERO, Vector3(0.0, 1.0, 0.0)], [0.0021, 0.0021], 4, 0.0)
	return f.done()


## Hangs from its upper end; the thread wound on it makes it thick in the middle, the whorl keeps it turning.
static func _spindle() -> Mesh:
	var f: Form = Form.new(11)
	f.tube(_mat("held/mat_held_wood"), [Vector3(0.0, 0.008, 0.0), Vector3(0.0, -0.1, 0.0), Vector3(0.0, -0.27, 0.0)], [0.004, 0.0065, 0.0035], 6, 0.05)
	f.lathe(_wool(), Vector3.ZERO, [Vector2(0.006, -0.188), Vector2(0.022, -0.17), Vector2(0.024, -0.13), Vector2(0.015, -0.09), Vector2(0.005, -0.055)], 9, 0.06)
	f.lathe(_mat("mat_clay"), Vector3(0.001, 0.0, 0.0), [Vector2(0.004, -0.215), Vector2(0.028, -0.213), Vector2(0.034, -0.203), Vector2(0.03, -0.194), Vector2(0.004, -0.19)], 10, 0.06)
	return f.done()


## A cauldron on three legs, and something thick in it.
static func _pot() -> Mesh:
	var f: Form = Form.new(12)
	var at: Vector3 = Vector3(DreamSleeperWork.POT.x, 0.0, DreamSleeperWork.POT.z)
	var iron: Material = _mat("held/mat_held_rust")
	var rim: float = DreamSleeperWork.POT.y
	f.lathe(iron, at, [Vector2(0.0, rim - 0.4), Vector2(0.12, rim - 0.385), Vector2(0.215, rim - 0.31), Vector2(0.252, rim - 0.2), Vector2(0.244, rim - 0.1),
			Vector2(0.222, rim - 0.035), Vector2(0.236, rim - 0.008), Vector2(0.24, rim + 0.004), Vector2(0.228, rim + 0.006)], 18, 0.02)
	f.lathe(iron, at, [Vector2(0.228, rim + 0.006), Vector2(0.208, rim - 0.035), Vector2(0.226, rim - 0.13)], 18, 0.012)
	f.lathe(_mat("mat_ground_mud"), at, [Vector2(0.224, rim - 0.105), Vector2(0.16, rim - 0.098), Vector2(0.08, rim - 0.106), Vector2(0.0, rim - 0.112)], 14, 0.05)
	for i: int in range(3):
		var a: float = TAU * float(i) / 3.0 + 0.5
		var out: Vector3 = Vector3(cos(a), 0.0, sin(a))
		f.tube(iron, [at + out * 0.17 + Vector3(0.0, rim - 0.34, 0.0), at + out * 0.23 + Vector3(0.0, 0.1, 0.0), at + out * 0.26 + Vector3(0.0, -0.35, 0.0)], [0.03, 0.021, 0.024], 7, 0.06)
	# two ears, and the bail lying on the rim
	var bail: Array[Vector3] = []
	var thick: Array[float] = []
	for i: int in range(9):
		var a: float = PI * float(i) / 8.0
		bail.append(at + Vector3(cos(a) * 0.255, rim - 0.02 - sin(a) * 0.075, sin(a) * 0.262))
		thick.append(0.0075)
	f.tube(iron, bail, thick, 6, 0.04)
	for side: float in [-1.0, 1.0]:
		f.tube(iron, [at + Vector3(side * 0.235, rim - 0.055, -0.022), at + Vector3(side * 0.262, rim - 0.015, -0.012), at + Vector3(side * 0.262, rim - 0.015, 0.014),
				at + Vector3(side * 0.235, rim - 0.055, 0.024)], [0.011, 0.012, 0.012, 0.011], 6, 0.05)
	return f.done()


## Along +Y from the fist down into the pot.
static func _paddle() -> Mesh:
	var f: Form = Form.new(13)
	var wood: Material = _mat("held/mat_held_ash")
	f.tube(wood, [Vector3(0.002, -0.17, 0.0), Vector3(0.0, 0.0, 0.0), Vector3(-0.004, 0.3, 0.0), Vector3(0.0, 0.52, 0.0)], [0.013, 0.0155, 0.0145, 0.016], 8, 0.06)
	var rows: Array[PackedVector3Array] = []
	for step: Vector3 in [Vector3(0.48, 0.017, 0.013), Vector3(0.54, 0.036, 0.01), Vector3(0.64, 0.043, 0.008), Vector3(0.7, 0.03, 0.006)]:
		rows.append(PackedVector3Array([Vector3(-step.z, step.x, -step.y), Vector3(step.z, step.x, -step.y), Vector3(step.z * 1.3, step.x, 0.0),
				Vector3(step.z, step.x, step.y), Vector3(-step.z, step.x, step.y), Vector3(-step.z * 1.3, step.x, 0.0)]))
	f.rings(wood, rows, true)
	return f.done()


## A half trunk on legs sloping away from the worker, and a raw hide thrown over it.
static func _beam() -> Mesh:
	var f: Form = Form.new(14)
	var near: Vector3 = DreamSleeperWork.BEAM_NEAR
	var far: Vector3 = DreamSleeperWork.BEAM_FAR
	var slope: Vector3 = (far - near).normalized()
	var out: Vector3 = Vector3(0.0, slope.z, -slope.y)
	const R: float = 0.15
	var wood: Material = _mat("mat_timber_worn")
	var trunk: Array[PackedVector3Array] = []
	for k: float in [0.0, 0.01, 0.35, 0.7, 0.99, 1.0]:
		var at: Vector3 = near.lerp(far, k) - out * R
		var r: float = R * (0.93 if k < 0.005 or k > 0.995 else 1.0) + f.off(0.003)
		var row: PackedVector3Array = PackedVector3Array()
		for i: int in range(11):
			var a: float = PI * float(i) / 10.0
			row.append(at + Vector3(cos(a) * r, 0.0, 0.0) + out * (sin(a) * r + f.off(0.002)))
		row.append(at - out * 0.03 + Vector3(-r * 0.6, 0.0, 0.0))
		row.append(at - out * 0.03 + Vector3(r * 0.6, 0.0, 0.0))
		trunk.append(row)
	f.rings(wood, trunk, true)
	for side: float in [-1.0, 1.0]:
		var a: Vector3 = near.lerp(far, 0.13) - out * R
		f.tube(wood, [a + Vector3(side * 0.07, 0.0, 0.0), Vector3(near.x + side * 0.27, -0.35, a.z + 0.04)], [0.03, 0.026], 7, 0.08)
		var b: Vector3 = near.lerp(far, 0.87) - out * R
		f.tube(wood, [b + Vector3(side * 0.07, 0.0, 0.0), Vector3(near.x + side * 0.2, -0.35, b.z + 0.07)], [0.028, 0.025], 7, 0.08)
	# the hide: over the ridge, hanging down both sides with its shanks and its torn edge
	var hide: Array[PackedVector3Array] = []
	const ROWS: int = 13
	const ACROSS: int = 16
	for j: int in range(ROWS + 1):
		var v: float = float(j) / float(ROWS)
		var at: Vector3 = near.lerp(far, 0.05 + 0.87 * v) - out * R
		# wide at the shoulders and the haunches, where the legs hang
		var reach: float = 0.36 + 0.09 * exp(-pow((v - 0.16) / 0.09, 2.0)) + 0.11 * exp(-pow((v - 0.84) / 0.08, 2.0)) - 0.12 * smoothstep(0.93, 1.0, v) \
				- 0.1 * (1.0 - smoothstep(0.0, 0.06, v))
		var row: PackedVector3Array = PackedVector3Array()
		for i: int in range(ACROSS + 1):
			var u: float = (float(i) / float(ACROSS) * 2.0 - 1.0)
			var s: float = absf(u) * (reach + 0.035 * sin(v * 19.0 + (2.0 if u > 0.0 else 0.0)))
			var r: float = R + 0.008 + 0.003 * sin(v * 23.0 + u * 9.0)
			var over: float = minf(s / r, PI * 0.5)
			var hang: float = maxf(s - r * PI * 0.5, 0.0)
			var fold: float = hang * (0.14 * sin(v * 26.0 + (1.0 if u > 0.0 else 0.0)) - 0.12)
			row.append(at + Vector3(signf(u) * (sin(over) * r + fold), -hang, 0.0) + out * (cos(over) * r))
		hide.append(row)
	f.sheet(_dulled("mat_hide", Color(0.66, 0.56, 0.52), 0.45), hide, Vector2(1.1, 1.3))
	return f.done()


## A curved blade across the end of a short handle: along +Y to its edge, X out of the hide.
static func _scraper() -> Mesh:
	var f: Form = Form.new(15)
	f.tube(_mat("held/mat_held_wood"), [Vector3(0.0, -0.072, 0.0), Vector3(0.0, -0.05, 0.0), Vector3(0.0, 0.0, 0.0), Vector3(0.0, 0.05, 0.0), Vector3(0.0, 0.062, 0.0)],
			[0.012, 0.0185, 0.0165, 0.0175, 0.012], 9, 0.04)
	var iron: Material = _mat("held/mat_held_forged")
	f.tube(iron, [Vector3(0.0, 0.055, 0.0), Vector3(0.0, 0.105, 0.0)], [0.008, 0.007], 6, 0.03)
	var rows: Array[PackedVector3Array] = []
	for i: int in range(9):
		var u: float = float(i) / 4.0 - 1.0
		var z: float = u * 0.098
		var back: float = 0.098 - 0.03 * u * u
		var edge: float = 0.134 - 0.042 * u * u
		rows.append(PackedVector3Array([Vector3(-0.0028, back, z), Vector3(0.0028, back, z), Vector3(0.0006, edge, z), Vector3(-0.0006, edge, z)]))
	f.rings(iron, rows, true)
	return f.done()


## A sack of seed hooked over the belt, its mouth gaping, its corners sagging (bind pose).
static func _seed_bag() -> Mesh:
	var f: Form = Form.new(16)
	var sack: Material = _cloth("sack", Color(0.72, 0.56, 0.38), 0.55)
	var at: Vector3 = Vector3(0.04, 0.045, 0.262)
	var body: Array[PackedVector3Array] = []
	# height, half width, half depth, how deep the folds are
	for step: Vector4 in [Vector4(0.655, 0.07, 0.01, 0.0), Vector4(0.648, 0.115, 0.035, 0.05), Vector4(0.665, 0.15, 0.066, 0.06), Vector4(0.7, 0.16, 0.08, 0.06),
			Vector4(0.745, 0.156, 0.079, 0.09), Vector4(0.79, 0.146, 0.07, 0.14), Vector4(0.835, 0.139, 0.062, 0.2), Vector4(0.875, 0.137, 0.06, 0.24),
			Vector4(0.91, 0.139, 0.063, 0.24), Vector4(0.928, 0.141, 0.066, 0.2), Vector4(0.932, 0.136, 0.061, 0.2)]:
		body.append(_fold(f, at, step))
	f.rings(sack, body, false, false, true)
	var mouth: Array[PackedVector3Array] = [body[body.size() - 1]]
	for step: Vector4 in [Vector4(0.915, 0.13, 0.055, 0.2), Vector4(0.86, 0.122, 0.048, 0.2)]:
		mouth.append(_fold(f, at, step))
	f.rings(sack, mouth, false, true)
	f.lump(_mat("mat_hay"), at + Vector3(0.0, 0.862, 0.0), Vector3(0.105, 0.02, 0.036), 0.1)
	return f.done()


static func _fold(f: Form, at: Vector3, step: Vector4) -> PackedVector3Array:
	var row: PackedVector3Array = PackedVector3Array()
	for i: int in range(28):
		var a: float = TAU * float(i) / 28.0
		var front: float = 0.5 + 0.5 * sin(a)
		var k: float = 1.0 + step.w * front * (0.6 * sin(a * 7.0 + 0.7 + step.x * 5.0) + 0.4 * sin(a * 11.0 + step.x * 9.0)) + f.off(0.012)
		# the mouth hangs from its back edge and gapes in front; below, the seed sinks into the corners
		var droop: float = (0.055 - 0.1 * front + 0.012 * sin(a * 3.0 + 1.0)) * smoothstep(0.8, 0.93, step.x) \
				- 0.035 * absf(cos(a)) * (1.0 - smoothstep(0.65, 0.76, step.x))
		row.append(at + Vector3(cos(a) * step.y * k, step.x + droop, sin(a) * step.z * k * (1.0 + 0.3 * front * smoothstep(0.86, 0.93, step.x) + 0.5 * (1.0 - front))))
	return row


## One throw of seed, as it leaves the hand.
static func _grains() -> Mesh:
	var f: Form = Form.new(17)
	var grain: Material = _mat("mat_hay")
	for i: int in range(26):
		var at: Vector3 = Vector3(f.off(0.24), f.off(0.09), f.off(0.2))
		var a: Vector3 = Vector3(f.off(0.0055), 0.0045, f.off(0.0055))
		f.tube(grain, [at - a, at, at + a], [0.0012, 0.0045, 0.0012], 4, 0.0, false)
	return f.done()


## A turned dish on the palm and a cloth over what lies on it. Nobody says what that is.
static func _gift() -> Mesh:
	var f: Form = Form.new(18)
	f.lathe(_mat("held/mat_held_wood"), Vector3.ZERO, [Vector2(0.0, -0.004), Vector2(0.05, -0.004), Vector2(0.095, 0.014), Vector2(0.112, 0.03), Vector2(0.108, 0.033)], 14, 0.015)
	const ROUND: int = 56
	var rows: Array[PackedVector3Array] = []
	for step: Vector2 in [Vector2(0.0008, 0.084), Vector2(0.026, 0.083), Vector2(0.05, 0.076), Vector2(0.072, 0.06), Vector2(0.092, 0.043), Vector2(0.112, 0.036),
			Vector2(0.123, 0.026), Vector2(0.13, 0.0), Vector2(0.134, -0.032), Vector2(0.138, -0.066), Vector2(0.142, -0.088), Vector2(0.146, -0.112)]:
		# over the edge of the dish it falls in folds, longest at its four corners
		var out: float = smoothstep(0.106, 0.144, step.x)
		var row: PackedVector3Array = PackedVector3Array()
		for i: int in range(ROUND):
			var a: float = TAU * float(i) / float(ROUND)
			var corner: float = pow(absf(cos(a * 2.0 + 0.35)), 1.6)
			var fold: float = 0.6 * sin(a * 7.0 + 0.6) + 0.4 * sin(a * 12.0 + 2.0)
			var r: float = step.x + fold * (0.0015 + 0.021 * out) + 0.018 * out * corner
			var y: float = step.y if step.y > 0.03 else lerpf(step.y * 0.45, step.y * 1.35, corner)
			# longer one way, and something small stands up at its end
			y += 0.014 * cos(a - 0.8) * (1.0 - out) * minf(step.x / 0.03, 1.0)
			y += 0.013 * exp(-(Vector2(cos(a), sin(a)) * step.x).distance_squared_to(Vector2(0.03, 0.05)) / 0.0007)
			y += 0.0035 * sin(a * 5.0 + step.x * 90.0) * (1.0 - out)
			if step.x < 0.125:
				y = maxf(y, 0.038 if step.x > 0.08 else 0.044)          # it lies on the rim, not under it
			row.append(Vector3(cos(a) * r, y, sin(a) * r))
		row.append(row[0])
		rows.append(row)
	f.sheet(_linen(), rows)
	return f.done()


## From the fist up to where it is lost, and a short way down to its knot.
static func _bell_rope() -> Mesh:
	var f: Form = Form.new(19)
	var near: Array[Vector3] = []
	for y: float in [-0.74, -0.5, -0.2, 0.0, 0.3, 0.8, 1.1]:
		near.append(_hung(y))
	f.twine(_rope_mat(), near, [0.0155, 0.0155, 0.0155, 0.0155, 0.0155, 0.0155, 0.0155])
	var points: Array[Vector3] = []
	var radii: Array[float] = []
	for y: float in [1.1, 1.6, 2.6, 3.8, 5.2, 6.8]:
		points.append(_hung(y))
		radii.append(0.0145 * (1.0 - smoothstep(3.0, 6.8, y)) + 0.0004)
	f.tube(_rope_mat(), points, radii, 6, 0.06)
	f.tube(_rope_mat(), [Vector3(-0.007, -0.7, -0.008), Vector3(-0.006, -0.725, -0.006), Vector3(-0.006, -0.76, -0.004), Vector3(-0.006, -0.785, -0.004)], [0.014, 0.034, 0.033, 0.012], 9, 0.14)
	f.tube(_rope_mat(), [Vector3(-0.006, -0.77, -0.004), Vector3(-0.004, -0.83, -0.002), Vector3(0.0, -0.9, 0.0)], [0.018, 0.021, 0.027], 9, 0.25)
	# a second knot, for the hand that has the candle
	f.tube(_rope_mat(), [_hung(0.42), _hung(0.44), _hung(0.475), _hung(0.495)], [0.014, 0.031, 0.029, 0.014], 9, 0.14)
	return f.done()


static func _hung(y: float) -> Vector3:
	return Vector3(0.006 * sin(y * 2.3), y, 0.006 * cos(y * 1.7) - 0.006)


## Along +Y to its point, held a good way up.
static func _spear() -> Mesh:
	var f: Form = Form.new(20)
	const LOW: float = -1.27
	const HIGH: float = 0.83
	f.tube(_mat("held/mat_held_shaft"), [Vector3(0.0, LOW, 0.0), Vector3(0.004, -0.6, 0.0), Vector3(-0.002, 0.1, 0.003), Vector3(0.0, HIGH, 0.0)], [0.0165, 0.0175, 0.0165, 0.0135], 8, 0.035)
	var iron: Material = _mat("held/mat_held_steel")
	f.lathe(iron, Vector3.ZERO, [Vector2(0.0162, HIGH - 0.085), Vector2(0.0172, HIGH - 0.08), Vector2(0.0145, HIGH), Vector2(0.0095, HIGH + 0.05)], 9, 0.02)
	var blade: Array[PackedVector3Array] = []
	for step: Vector2 in [Vector2(0.035, 0.009), Vector2(0.06, 0.02), Vector2(0.095, 0.0265), Vector2(0.15, 0.023), Vector2(0.22, 0.013), Vector2(0.275, 0.0015)]:
		var thick: float = minf(0.0068, step.y * 0.7)
		blade.append(PackedVector3Array([Vector3(-step.y, HIGH + step.x, 0.0), Vector3(0.0, HIGH + step.x, -thick), Vector3(step.y, HIGH + step.x, 0.0), Vector3(0.0, HIGH + step.x, thick)]))
	f.rings(iron, blade, true)
	f.lathe(iron, Vector3.ZERO, [Vector2(0.003, LOW - 0.05), Vector2(0.0145, LOW - 0.01), Vector2(0.0185, LOW + 0.05), Vector2(0.0165, LOW + 0.055)], 8, 0.02)
	return f.done()


## A mesh in the making: tubes, turned shapes, lumps and sheets, each a little uneven, one surface to a material.
class Form extends RefCounted:
	var _surfaces: Dictionary[Material, SurfaceTool] = {}
	var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
	var _group: int = 0

	func _init(salt: int) -> void:
		_rng.seed = SEED + salt

	## Somewhere between -by and by.
	func off(by: float) -> float:
		return _rng.randf_range(-by, by)

	func _surface(mat: Material) -> SurfaceTool:
		if not _surfaces.has(mat):
			var st: SurfaceTool = SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			_surfaces[mat] = st
		return _surfaces[mat]

	## A triangle that faces `away` (Godot's front faces are clockwise); `group`: smooth with its own, -1: flat.
	func _tri(st: SurfaceTool, group: int, a: Vector3, b: Vector3, c: Vector3, away: Vector3, uv: PackedVector2Array = []) -> void:
		var face: Vector3 = (b - a).cross(c - a)
		if face.length_squared() < 1e-14:
			return
		var order: PackedInt32Array = [0, 2, 1] if face.dot(away) > 0.0 else [0, 1, 2]
		var corners: PackedVector3Array = [a, b, c]
		# without any the tangents would be made up, and black where they happen to lie along the normal
		var lie: Vector3.Axis = face.abs().max_axis_index() as Vector3.Axis
		st.set_smooth_group(group)
		for i: int in order:
			var p: Vector3 = corners[i]
			st.set_uv(uv[i] if not uv.is_empty() else Vector2(p.z, p.y) if lie == Vector3.AXIS_X else Vector2(p.x, p.z) if lie == Vector3.AXIS_Y else Vector2(p.x, p.y))
			st.add_vertex(corners[i])

	func quad(mat: Material, a: Vector3, b: Vector3, c: Vector3, d: Vector3, away: Vector3 = Vector3.UP) -> void:
		_tri(_surface(mat), -1, a, b, c, away)
		_tri(_surface(mat), -1, a, c, d, away)

	## Closed rings one after the other, joined and closed at the ends. `hard`: every face for itself (split and hewn
	## things); `inside`: seen from within; `open`: no lid on the last.
	func rings(mat: Material, rows: Array[PackedVector3Array], hard: bool, inside: bool = false, open: bool = false) -> void:
		var st: SurfaceTool = _surface(mat)
		_group += 1
		var group: int = -1 if hard else _group
		var middles: Array[Vector3] = []
		for row: PackedVector3Array in rows:
			var sum: Vector3 = Vector3.ZERO
			for p: Vector3 in row:
				sum += p
			middles.append(sum / float(row.size()))
		for j: int in range(rows.size() - 1):
			var n: int = rows[j].size()
			for i: int in range(n):
				var a: Vector3 = rows[j][i]
				var b: Vector3 = rows[j][(i + 1) % n]
				var c: Vector3 = rows[j + 1][(i + 1) % n]
				var d: Vector3 = rows[j + 1][i]
				var face: Vector3 = (c - a).cross(d - b)
				# which way is out: a ring runs the same way round everywhere, so ask it as a whole
				var away: Vector3 = face * _sense(rows, middles, j) * (-1.0 if inside else 1.0)
				_tri(st, group, a, b, c, away)
				_tri(st, group, a, c, d, away)
		if inside:
			return
		for end: int in ([0] if open else [0, rows.size() - 1]):
			var away: Vector3 = middles[end] - middles[1 if end == 0 else end - 1]
			var row: PackedVector3Array = rows[end]
			var n: int = row.size()
			for i: int in range(n):
				_tri(st, -1, middles[end], row[i], row[(i + 1) % n], away)

	## 1 if the faces between ring j and the next, as wound here, look outward; else -1.
	func _sense(rows: Array[PackedVector3Array], middles: Array[Vector3], j: int) -> float:
		var sum: float = 0.0
		var n: int = rows[j].size()
		for i: int in range(n):
			var a: Vector3 = rows[j][i]
			var b: Vector3 = rows[j][(i + 1) % n]
			var c: Vector3 = rows[j + 1][(i + 1) % n]
			var d: Vector3 = rows[j + 1][i]
			sum += (c - a).cross(d - b).dot((a + b + c + d) * 0.25 - (middles[j] + middles[j + 1]) * 0.5)
		return 1.0 if sum >= 0.0 else -1.0

	## A round thing along `points`, `radii` thick there, `rough` uneven.
	func tube(mat: Material, points: Array[Vector3], radii: Array[float], sides: int, rough: float, hard: bool = false) -> void:
		var rows: Array[PackedVector3Array] = []
		var whole: Vector3 = (points[points.size() - 1] - points[0]).normalized()
		var hint: Vector3 = Vector3.RIGHT if absf(whole.x) < 0.7 else Vector3.UP
		for j: int in range(points.size()):
			var way: Vector3 = (points[mini(j + 1, points.size() - 1)] - points[maxi(j - 1, 0)]).normalized()
			var u: Vector3 = (hint - way * hint.dot(way)).normalized()
			var v: Vector3 = way.cross(u)
			var row: PackedVector3Array = PackedVector3Array()
			for i: int in range(sides):
				var a: float = TAU * float(i) / float(sides)
				row.append(points[j] + (u * cos(a) + v * sin(a)) * radii[j] * (1.0 + off(rough)))
			rows.append(row)
		rings(mat, rows, hard)

	## A rope of three strands along `points`; `length`: how long it will be where it is laid, if that is not its own.
	func twine(mat: Material, points: Array[Vector3], radii: Array[float], length: float = 0.0) -> void:
		var own: float = 0.0
		for j: int in range(points.size() - 1):
			own += points[j].distance_to(points[j + 1])
		var steps: float = (length if length > 0.0 else own) / (radii[0] * 1.45)       # to a sixth of a turn
		var rows: Array[PackedVector3Array] = []
		var turn: float = 0.0
		for j: int in range(points.size() - 1):
			var way: Vector3 = (points[j + 1] - points[j]).normalized()
			var u: Vector3 = ((Vector3.RIGHT if absf(way.x) < 0.7 else Vector3.UP).cross(way)).normalized()
			var v: Vector3 = way.cross(u)
			var parts: int = maxi(roundi(steps * points[j].distance_to(points[j + 1]) / own), 1)
			for k: int in range(parts + (1 if j == points.size() - 2 else 0)):
				var at: Vector3 = points[j].lerp(points[j + 1], float(k) / float(parts))
				var row: PackedVector3Array = PackedVector3Array()
				for i: int in range(6):
					var a: float = TAU * float(i) / 6.0 + turn
					row.append(at + (u * cos(a) + v * sin(a)) * radii[j] * (1.12 if i % 2 == 0 else 0.76))
				rows.append(row)
				turn += TAU / 6.0 * 0.5
		rings(mat, rows, false)

	## Turned about the upright through `at`: `profile` of (radius, height) outward along the underside, up the outside,
	## inward over the top, and down again within a hollow thing.
	func lathe(mat: Material, at: Vector3, profile: Array[Vector2], sides: int, rough: float) -> void:
		var st: SurfaceTool = _surface(mat)
		_group += 1
		var rows: Array[PackedVector3Array] = []
		var uneven: PackedFloat32Array = PackedFloat32Array()
		for i: int in range(sides):
			uneven.append(1.0 + off(rough))
		for p: Vector2 in profile:
			var row: PackedVector3Array = PackedVector3Array()
			for i: int in range(sides):
				var a: float = TAU * float(i) / float(sides)
				row.append(at + Vector3(cos(a) * p.x * uneven[i], p.y, sin(a) * p.x * uneven[i]))
			rows.append(row)
		for j: int in range(rows.size() - 1):
			var along: Vector2 = profile[j + 1] - profile[j]
			for i: int in range(sides):
				var a: float = TAU * (float(i) + 0.5) / float(sides)
				# the way the profile runs, a quarter turned outward
				var away: Vector3 = Vector3(cos(a), 0.0, sin(a)) * along.y - Vector3.UP * along.x
				_tri(st, _group, rows[j][i], rows[j][(i + 1) % sides], rows[j + 1][(i + 1) % sides], away)
				_tri(st, _group, rows[j][i], rows[j + 1][(i + 1) % sides], rows[j + 1][i], away)

	## An uneven clod.
	func lump(mat: Material, at: Vector3, half: Vector3, rough: float, sides: int = 9, rows_: int = 6) -> void:
		var rows: Array[PackedVector3Array] = []
		for j: int in range(rows_ + 1):
			var b: float = PI * (float(j) / float(rows_)) - PI * 0.5
			var row: PackedVector3Array = PackedVector3Array()
			for i: int in range(sides):
				var a: float = TAU * float(i) / float(sides)
				var k: float = 1.0 + off(rough) * cos(b)
				row.append(at + Vector3(cos(a) * maxf(cos(b), 0.02) * half.x * k, sin(b) * half.y * (1.0 + off(rough * 0.5)), sin(a) * maxf(cos(b), 0.02) * half.z * k))
			rows.append(row)
		rings(mat, rows, false)

	## Rows of points, seen from both sides; `uv_m`: the texture's repeats over it.
	func sheet(mat: Material, rows: Array[PackedVector3Array], uv_m: Vector2 = Vector2.ONE) -> void:
		var st: SurfaceTool = _surface(mat)
		var one: int = _group + 1
		_group += 2
		for j: int in range(rows.size() - 1):
			for i: int in range(rows[j].size() - 1):
				var p: Array[Vector3] = [rows[j][i], rows[j][i + 1], rows[j + 1][i + 1], rows[j + 1][i]]
				var uv: Array[Vector2] = []
				for c: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]:
					uv.append(Vector2(float(i + c.x) / float(rows[j].size() - 1), float(j + c.y) / float(rows.size() - 1)) * uv_m)
				var face: Vector3 = (p[2] - p[0]).cross(p[3] - p[1])
				_tri(st, one, p[0], p[1], p[2], face, [uv[0], uv[1], uv[2]])
				_tri(st, one, p[0], p[2], p[3], face, [uv[0], uv[2], uv[3]])
				_tri(st, one + 1, p[0], p[1], p[2], -face, [uv[0], uv[1], uv[2]])
				_tri(st, one + 1, p[0], p[2], p[3], -face, [uv[0], uv[2], uv[3]])

	func done() -> ArrayMesh:
		var mesh: ArrayMesh = null
		for mat: Material in _surfaces:
			var st: SurfaceTool = _surfaces[mat]
			st.generate_normals()
			st.generate_tangents()
			st.index()
			st.set_material(mat)
			mesh = st.commit(mesh)
		return mesh
