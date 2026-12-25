class_name FpArms
extends Node3D
## The player's forearms and hands (assets/forged/fp_arms/fp_arms.glb, art-direction.md 5.5, P3-R): an artist's model (fingerless aged leather gloves,
## bare fingers, a long creased wool sleeve; "First Person arms" by DJMaesen, CC BY 4.0, see CREDITS.md) rescaled and re-bone-named by
## tools/forge/forge_fp_arms_artist.py. Its rest pose is the artist's own (a relaxed hand, arms forward).
## P3-U: the fingers are never curled by code. Every grip is an AUTHORED pose (FpPoseTable: the rotation of each finger joint, fitted in Blender round a test
## cylinder of the handle's size and looked at), with a SOCKET: the handle's frame in the hand bone's space. The hand bone sits at (the weapon's grip frame) x
## (socket)^-1, the finger joints take the authored rotations as they are, and two-bone IK only places the elbow for that wrist. A change of pose blends
## over BLEND_S, joint by joint (slerp). All maths run in skeleton space, so the viewmodel scale and the node's own movement cancel out.

const SCENE: String = "res://assets/forged/fp_arms/fp_arms.glb"
const SIDES: Array[StringName] = [&"l", &"r"]
const FINGERS: Array[String] = ["index", "middle", "ring", "pinky"]
## Where the pad of a fingertip is on the last segment of a chain, as a share of the way from the last joint to its `_04_leaf` bone (the leaf stands past the end of the skin).
## The same number as tools/forge/fp_arms_poses.py uses for the pads it writes.
const FINGER_PAD: float = 0.69
const BLEND_S: float = 0.12                    # a pose change takes this long (0.1 to 0.15 s)
const SWIVEL_RATE_DEG: float = 6.0      # P3-V: per tick
const SAME_PLACE_M: float = 0.0005      # P3-V: inputs of wrist_pole() this close (skeleton metres; unit vectors) are the same input
const SAME_TURN: float = 0.002
const POSE_REST: StringName = &"relaxed"

## One arm: bone indices, rest data and the last solution.
class ArmSide:
	var name: StringName = &"l"
	var upper: int = -1
	var lower: int = -1
	var hand: int = -1
	var chains: Array[PackedInt32Array] = []      # four fingers, then the thumb; three joints each
	var thumb_chain: int = 4
	var rest_upper: Transform3D = Transform3D.IDENTITY
	var rest_lower: Transform3D = Transform3D.IDENTITY
	var rest_hand: Transform3D = Transform3D.IDENTITY
	var rest_chain: Array[Transform3D] = []       # the 15 finger joints' global rest transforms, chain-major
	var rest_parent: Transform3D = Transform3D.IDENTITY   # the clavicle
	var upper_len: float = 0.25
	var lower_len: float = 0.25
	var upper_frame_rest: Basis = Basis.IDENTITY          # (axis, apex, hinge) of the rest bones
	var lower_frame_rest: Basis = Basis.IDENTITY
	# Last solution, skeleton space (tests and captures read these).
	var wrist: Vector3 = Vector3.ZERO
	var swivel: float = 0.0                          # P3-V: the elbow's swing off the authored pole that keeps the wrist in range (radians) ...
	var has_swivel: bool = false                     # ... which moves by SWIVEL_RATE at the most per tick once it has started
	var searched: bool = false                       # the last search for the swing (`found`) and what it was asked for (skeleton space)
	var found: float = 0.0
	var seen_shoulder: Vector3 = Vector3.ZERO
	var seen_wrist: Vector3 = Vector3.ZERO
	var seen_pole: Vector3 = Vector3.ZERO
	var seen_basis: Basis = Basis.IDENTITY
	var shoulder_offset: Vector3 = Vector3.ZERO       # P3-V: the shoulder moved from its rest place (skeleton space): the bow's string arm
	var elbow: Vector3 = Vector3.ZERO
	var shoulder: Vector3 = Vector3.ZERO
	var clamped: bool = false
	var grip_gap: float = 0.0    # skeleton metres between the wrist the grip asked for and the wrist the arm could reach
	var last_twist: float = 0.0
	var has_twist: bool = false
	var hand_tf: Transform3D = Transform3D.IDENTITY       # the hand bone's global transform of the last solution, skeleton space
	var grip_skel: Transform3D = Transform3D.IDENTITY     # the handle frame it was asked for, skeleton space
	# The pose: the one it blends from, the one it goes to, how far it has got.
	var pose: StringName = &""                   # the pose it goes to
	var pose_from: StringName = &""
	var blend: float = 1.0
	var target: FpPoseTable.PoseData = null
	var from_deltas: Array[Quaternion] = []
	var from_socket: Transform3D = Transform3D.IDENTITY
	var deltas: Array[Quaternion] = []           # the joint rotations now (blended)
	var socket: Transform3D = Transform3D.IDENTITY   # the handle frame in the hand bone's rest space now (blended)
	var sockets: Dictionary[StringName, Transform3D] = {}   # per pose: frame in the hand bone's rest space


const SKIN_TINT: Color = Color(1.0, 1.0, 1.0)                  # the graded map set carries the colour: aged leather, wool, working skin (forge_fp_arms_artist.py)
## The arms are on their own render layer (the 12th): the held flame lights them through its own, capped fill light and not
## through the main light, which at ten centimetres from the hand would blow the skin out (PlayerLantern).
const HIDDEN_SCALE: float = 0.0001
const FOREARM_ROLL_SHARE: float = 0.6                   # P3-K: see aim_frame()
const SKIN_ROUGHNESS: float = 1.0                      # times the graded roughness map: leather and wool 0.86 and up, skin 0.62 to 0.86 (nothing shines)
const LAYER_MASK: int = 1 << 11
const WOOL_GAIN: float = 0.5                           # the cloth texture is dark: a hand-held sleeve in firelight must read
const WOOL_PATH: String = "res://assets/forged/materials/mat_inn_wool.tres"
const SKIN_DIR: String = "res://assets/forged/fp_arms/"
## P3-45: the graded colour of gloves, bare fingers and sleeve from night to day (fp_arms_grade.py, paint_hour): by day the grade takes the colour of
## anything as dim as the hands were, so there they carry more light and more brown; the sleeve is the same in all four.
const ALBEDO_MAPS: Array[String] = ["fp_skin_albedo.png", "fp_skin_albedo_dusk2.png", "fp_skin_albedo_dusk1.png", "fp_skin_albedo_day.png"]
const SURFACE: int = 0                                  # the artist's mesh is one surface: gloves, skin and sleeve share one UV sheet

var skeleton: Skeleton3D
var mesh: MeshInstance3D
var sleeves: Dictionary = {}     # side -> Array of sleeve MeshInstance3D: empty, the sleeves are part of the skinned mesh (kept for capture tools)
var feel: CombatFeel
var sides: Dictionary[StringName, ArmSide] = {}
var _shoulder_mid_skel: Vector3 = Vector3.ZERO
var bandage_wrap: Node3D             # P3-O: the bandage winding round the left forearm: a pivot at the wrist whose z scale is the progress
var _wrap_mesh: MeshInstance3D
var _wrap_bone: int = -1
var _wrap_local: Transform3D = Transform3D.IDENTITY
var _wrap_ratio: float = 0.01
var _albedos: Array[Texture2D] = []
var _day_step: int = -1
var freeze_sleeves: bool = false   # set while the rig re-aims the hands between two physics ticks: the sleeves are nodes the engine interpolates itself


func setup(c: CombatFeel) -> void:
	feel = c
	var packed: PackedScene = load(SCENE) as PackedScene
	var model: Node = packed.instantiate()
	add_child(model)
	skeleton = _find_skeleton(model)
	mesh = _find_mesh(model)
	if mesh != null:
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mesh.layers = LAYER_MASK
		mesh.extra_cull_margin = 4.0
		mesh.set_surface_override_material(SURFACE, _skin_material())
	for s: StringName in SIDES:
		sides[s] = _build_side(s)
		sleeves[s] = []
		set_pose(s, POSE_REST)
	var l: ArmSide = sides[&"l"]
	var r: ArmSide = sides[&"r"]
	_shoulder_mid_skel = (l.rest_upper.origin + r.rest_upper.origin) * 0.5
	# The model faces +Z; the camera looks along -Z. Turned half round, bone `_l` is on the viewer's left.
	rotation = Vector3(0.0, PI, 0.0)
	scale = Vector3.ONE * feel.arms_scale
	_build_wrap(&"l")
	place()


func _process(_delta: float) -> void:
	var env: WorldEnvironmentController = WorldEnvironmentController.current()
	show_hour(env.hour() if env != null else Clock.now_hours())


## P3-45: which of ALBEDO_MAPS an hour shows. Inside the hours of people_day_factor (master_skin): in the dim ends of the day the warm fill of the
## arms layer is most of their light, and the day's colours glowed orange in it.
static func day_step(hour: float) -> int:
	var day: float = smoothstep(6.5, 8.5, hour) * (1.0 - smoothstep(16.5, 18.2, hour))
	return roundi(day * float(ALBEDO_MAPS.size() - 1))


func show_hour(hour: float) -> void:
	var step: int = day_step(hour)
	if step == _day_step or mesh == null:
		return
	_day_step = step
	(mesh.get_surface_override_material(SURFACE) as ShaderMaterial).set_shader_parameter(&"albedo_tex", _albedos[step])


## Blood on the hands and sleeves (PlayerBlood): `amount` 0..1 of the skin shader's cover, `dry` 0 fresh to 1 dried.
func show_blood(amount: float, dry: float) -> void:
	if mesh == null:
		return
	mesh.set_instance_shader_parameter(BloodFx.STAIN_UNIFORM_AMOUNT, amount)
	mesh.set_instance_shader_parameter(BloodFx.STAIN_UNIFORM_DRY, dry)


## Puts the shoulders at feel.shoulder_mid (camera space, this node's parent space).
func place() -> void:
	var rot: Basis = Basis(Vector3.UP, PI)
	position = feel.shoulder_mid - rot * (_shoulder_mid_skel * feel.arms_scale)


## master_skin on the graded map set of the forge: albedo, normal, roughness, occlusion (forge_fp_arms_artist.py, fp_arms_grade.py).
func _skin_material() -> ShaderMaterial:
	for map: String in ALBEDO_MAPS:              # all at once: loading one at dusk would hitch
		_albedos.append(load(SKIN_DIR + map) as Texture2D)
	return SkinMaterial.make({
		"tint": SKIN_TINT, "saturation": 1.0, "roughness": SKIN_ROUGHNESS, "sss_strength": 0.0, "specular": 0.05, "normal_scale": 0.8,
		"albedo_tex": _albedos[0],
		"normal_tex": load(SKIN_DIR + "fp_skin_normal.png") as Texture2D,
		"roughness_tex": load(SKIN_DIR + "fp_skin_roughness.png") as Texture2D,
		"ao_tex": load(SKIN_DIR + "fp_skin_ao.png") as Texture2D,
	})


## P3-O: undyed linen of the bandage (the wrap and the roll): the project's wool, light, with a low gain so that it reads dim at night.
static func linen() -> ShaderMaterial:
	var m: ShaderMaterial = _wool(WRAP_COLOUR)
	m.set_shader_parameter(&"saturation", 0.7)
	m.set_shader_parameter(&"specular", 0.0)
	m.set_shader_parameter(&"roughness_min", 1.0)
	m.set_shader_parameter(&"value_gain", 1.7)
	m.set_shader_parameter(&"normal_scale", 1.2)
	m.set_shader_parameter(&"tile_metres", 0.5)
	return m


## The project's wool on master_world.
static func _wool(tint: Color) -> ShaderMaterial:
	var m: ShaderMaterial = (load(WOOL_PATH) as ShaderMaterial).duplicate() as ShaderMaterial
	m.set_shader_parameter(&"tint", tint)
	m.set_shader_parameter(&"triplanar_object_space", true)
	m.set_shader_parameter(&"tile_metres", 3.0)
	m.set_shader_parameter(&"normal_scale", 0.45)
	m.set_shader_parameter(&"grime_amount", 0.3)
	m.set_shader_parameter(&"soot_amount", 0.0)
	m.set_shader_parameter(&"value_gain", WOOL_GAIN)
	return m


func _find_skeleton(n: Node) -> Skeleton3D:
	var sk: Skeleton3D = n as Skeleton3D
	if sk != null:
		return sk
	for c: Node in n.get_children():
		var found: Skeleton3D = _find_skeleton(c)
		if found != null:
			return found
	return null


func _find_mesh(n: Node) -> MeshInstance3D:
	var mi: MeshInstance3D = n as MeshInstance3D
	if mi != null:
		return mi
	for c: Node in n.get_children():
		var found: MeshInstance3D = _find_mesh(c)
		if found != null:
			return found
	return null


func _bone(bone_name: String) -> int:
	return skeleton.find_bone(bone_name)


static func _ortho(axis: Vector3, hint: Vector3) -> Basis:
	## Frame (axis, apex, hinge) with the apex the part of `hint` that is perpendicular to the axis.
	var a: Vector3 = axis.normalized()
	var b: Vector3 = (hint - a * hint.dot(a)).normalized()
	return Basis(a, b, a.cross(b))



func _build_side(s: StringName) -> ArmSide:
	var a: ArmSide = ArmSide.new()
	a.name = s
	var suffix: String = "_" + String(s)
	a.upper = _bone("upperarm" + suffix)
	a.lower = _bone("lowerarm" + suffix)
	a.hand = _bone("hand" + suffix)
	var clav: int = skeleton.get_bone_parent(a.upper)
	a.rest_parent = skeleton.get_bone_global_rest(clav)
	a.rest_upper = skeleton.get_bone_global_rest(a.upper)
	a.rest_lower = skeleton.get_bone_global_rest(a.lower)
	a.rest_hand = skeleton.get_bone_global_rest(a.hand)
	a.upper_len = (a.rest_lower.origin - a.rest_upper.origin).length()
	a.lower_len = (a.rest_hand.origin - a.rest_lower.origin).length()
	var apex: Vector3 = Vector3.DOWN   # the artist's arms point forward and down in the rest pose: the elbow's point lies below the line shoulder-wrist
	a.upper_frame_rest = _ortho(a.rest_lower.origin - a.rest_upper.origin, apex)
	a.lower_frame_rest = _ortho(a.rest_hand.origin - a.rest_lower.origin, apex)
	for chain_name: String in FpPoseTable.CHAINS:
		var chain: PackedInt32Array = PackedInt32Array()
		for k: int in range(1, 4):
			var bi: int = _bone("%s_0%d%s" % [chain_name, k, suffix])
			chain.append(bi)
			a.rest_chain.append(skeleton.get_bone_global_rest(bi))
		a.chains.append(chain)
	return a


## Puts the arm of side `s` on a grip frame. `grip`: the handle's frame in world space (origin on the handle's axis, Y along it towards the thumb, Z out of the
## back of the hand's side: where the knuckles face). `pole`: where the elbow points (world). The pose is the one set by set_pose (blending over BLEND_S).
func aim_frame(s: StringName, grip: Transform3D, pole: Vector3) -> ArmSide:
	var a: ArmSide = sides[s]
	var inv: Transform3D = skeleton.global_transform.affine_inverse()
	var grip_s: Transform3D = Transform3D(inv.basis.orthonormalized() * grip.basis.orthonormalized(), inv * grip.origin)
	a.grip_skel = grip_s
	var hand_want: Transform3D = grip_s * a.socket.affine_inverse()
	var shoulder: Vector3 = a.rest_upper.origin + a.shoulder_offset
	var ik: TwoBoneIk = TwoBoneIk.solve(shoulder, hand_want.origin, a.upper_len, a.lower_len, inv.basis * pole, feel.reach_margin)
	var a_u: Vector3 = (ik.elbow - shoulder).normalized()
	var a_l: Vector3 = (ik.wrist - ik.elbow).normalized()
	a.shoulder = shoulder
	a.elbow = ik.elbow
	a.wrist = ik.wrist
	a.clamped = ik.clamped
	a.grip_gap = (ik.wrist - hand_want.origin).length()
	var c: Vector3 = ik.plane_normal
	var f_up: Basis = Basis(a_u, c.cross(a_u), c)
	var f_low: Basis = Basis(a_l, c.cross(a_l), c)
	var upper_tf: Transform3D = Transform3D((f_up * a.upper_frame_rest.inverse()) * a.rest_upper.basis, shoulder)
	var lower_tf: Transform3D = Transform3D((f_low * a.lower_frame_rest.inverse()) * a.rest_lower.basis, ik.elbow)
	var hand_tf: Transform3D = Transform3D(hand_want.basis.orthonormalized(), ik.wrist)
	# P3-K: a hand closed on a haft is rolled a long way about the forearm axis against the forearm bone: the skin between them would be twisted into spikes.
	# The forearm takes FOREARM_ROLL_SHARE of that roll (it turns about its own axis: the elbow does not move), the skin's twist ramp at the wrist takes the rest.
	var roll_world: Basis = (hand_tf.basis * a.rest_hand.basis.inverse()) * (lower_tf.basis * a.rest_lower.basis.inverse()).inverse()
	var q_roll: Quaternion = roll_world.get_rotation_quaternion()
	var twist: float = 2.0 * atan2(Vector3(q_roll.x, q_roll.y, q_roll.z).dot(a_l), q_roll.w)
	if twist > PI:
		twist -= TAU
	elif twist < -PI:
		twist += TAU
	# P3-T: the roll is only known modulo a full turn; the turn nearest to the one of the last pose keeps the forearm from flipping 216 degrees in a frame.
	if a.has_twist:
		while twist - a.last_twist > PI:
			twist -= TAU
		while twist - a.last_twist < -PI:
			twist += TAU
	a.last_twist = twist
	a.has_twist = true
	lower_tf = Transform3D(Basis(a_l, twist * FOREARM_ROLL_SHARE) * lower_tf.basis, lower_tf.origin)
	a.hand_tf = hand_tf
	_set_global(a.upper, a.rest_parent, upper_tf)
	_set_global(a.lower, upper_tf, lower_tf)
	_set_global(a.hand, lower_tf, hand_tf)
	skeleton.set_bone_pose_scale(a.hand, Vector3.ONE * feel.hand_scale)
	if s == &"l":
		_follow_wrap()
	_pose_fingers(a, hand_tf)
	return a


## `pole` (world) with the elbow swung so that the wrist of hand `s` on the handle frame `grip` (world) stays in its range (FpWrist.best_swivel); unchanged when it is.
## The swing is searched once for an input: asked again for the same hand on the same place (in reach of the range or not), the last answer stands.
## `search` false (a hand that is not seen): the elbow stays as it was.
func wrist_pole(s: StringName, grip: Transform3D, pole: Vector3, search: bool = true) -> Vector3:
	var a: ArmSide = sides[s]
	var inv: Transform3D = skeleton.global_transform.affine_inverse()
	var want: Transform3D = Transform3D(inv.basis.orthonormalized() * grip.basis.orthonormalized(), inv * grip.origin) * a.socket.affine_inverse()
	var local: Vector3 = inv.basis * pole
	var up: Vector3 = (inv.basis * global_transform.basis.y).normalized()
	var shoulder: Vector3 = a.rest_upper.origin + a.shoulder_offset
	var angle: float = a.swivel
	if search:
		var same: bool = a.searched and shoulder.distance_to(a.seen_shoulder) < SAME_PLACE_M and want.origin.distance_to(a.seen_wrist) < SAME_PLACE_M \
				and local.distance_to(a.seen_pole) < SAME_TURN and _same_turn(want.basis, a.seen_basis)
		if not same:
			a.found = FpWrist.best_swivel(shoulder, want.origin, a.upper_len, a.lower_len, local, feel.reach_margin, want.basis, FpWrist.hand_axes(a), up)
			a.searched = true
			a.seen_shoulder = shoulder
			a.seen_wrist = want.origin
			a.seen_pole = local
			a.seen_basis = want.basis
		angle = a.found
	# the best swing can jump from one side to the other between two ticks: the elbow gets there, it does not teleport
	a.swivel = move_toward(a.swivel, angle, deg_to_rad(SWIVEL_RATE_DEG)) if a.has_swivel else angle
	a.has_swivel = true
	if a.swivel == 0.0:
		return pole
	return skeleton.global_transform.basis * FpWrist.swung(shoulder, want.origin, local, a.swivel)


static func _same_turn(a: Basis, b: Basis) -> bool:
	return a.x.distance_to(b.x) < SAME_TURN and a.y.distance_to(b.y) < SAME_TURN


## The finger joints at the authored rotations (blended), carried by the hand: bone global = (hand move from its rest) x (rest rotated by the joint's delta).
func _pose_fingers(a: ArmSide, hand_tf: Transform3D) -> void:
	var move: Transform3D = hand_tf * a.rest_hand.affine_inverse()
	var move_b: Basis = move.basis
	for ci: int in range(a.chains.size()):
		var chain: PackedInt32Array = a.chains[ci]
		var parent_new: Transform3D = hand_tf
		var prev_origin: Vector3 = Vector3.ZERO
		var prev_rot: Basis = Basis.IDENTITY
		for kb: int in range(chain.size()):
			var at: int = ci * 3 + kb
			var rest: Transform3D = a.rest_chain[at]
			var rot: Basis = move_b * Basis(a.deltas[at])
			var origin: Vector3 = move * rest.origin
			if kb > 0:
				origin = prev_origin + prev_rot * (a.rest_chain[at].origin - a.rest_chain[at - 1].origin)
			var tf: Transform3D = Transform3D(rot * rest.basis, origin)
			_set_global(chain[kb], parent_new, tf)
			parent_new = tf
			prev_origin = origin
			prev_rot = rot


## Hides or shows the whole arm of side `s` (the skinned mesh is one: its collar bone and all below it shrink to a point at the shoulder).
func set_arm_shown(s: StringName, shown: bool) -> void:
	var collar: int = skeleton.get_bone_parent(sides[s].upper)
	skeleton.set_bone_pose_scale(collar, Vector3.ONE if shown else Vector3.ONE * HIDDEN_SCALE)


## Sets the pose of hand `s`. A new pose is reached by a blend of BLEND_S from the one the hand has now (the first one is taken at once).
func set_pose(s: StringName, pose: StringName) -> void:
	var a: ArmSide = sides[s]
	if pose == a.pose:
		return
	var data: FpPoseTable.PoseData = FpPoseTable.get_pose(pose, s)
	if data == null:
		push_error("FpArms: no pose %s for hand %s" % [pose, s])
		return
	if a.pose == &"":
		a.pose = pose
		a.pose_from = pose
		a.target = data
		a.blend = 1.0
		a.deltas = data.deltas.duplicate()
		a.socket = _socket_of(a, pose, data)
		return
	a.pose_from = a.pose
	a.from_deltas = a.deltas.duplicate()
	a.from_socket = a.socket
	a.pose = pose
	a.target = data
	a.blend = 0.0
	_blend_pose(a)


## Moves the blends of both hands on by `delta` seconds (called once per physics tick by FpRig).
func advance(delta: float) -> void:
	for s: StringName in SIDES:
		var a: ArmSide = sides[s]
		if a.blend < 1.0:
			a.blend = minf(a.blend + delta / BLEND_S, 1.0)
			_blend_pose(a)


## P3-V: hand `s` a share `w` of the way from pose `from` to pose `to`, fingers and socket by the same weight (for a hand whose travel is driven by
## the action, not by the clock: the bow raised to the aim). Coming from another pose it first blends into `from` as usual.
func mix_pose(s: StringName, from: StringName, to: StringName, w: float, mid_radius: float = 0.0, mid_open: PackedFloat32Array = PackedFloat32Array()) -> void:
	var a: ArmSide = sides[s]
	if a.pose != from and a.pose != to or (w <= 0.0 and a.blend < 1.0):
		set_pose(s, from)
		return
	var first: FpPoseTable.PoseData = FpPoseTable.get_pose(from, s)
	var last: FpPoseTable.PoseData = FpPoseTable.get_pose(to, s)
	var k: float = clampf(w, 0.0, 1.0)
	a.pose = from if k < 0.5 else to
	a.target = first if k < 0.5 else last
	a.blend = 1.0
	for i: int in range(FpPoseTable.JOINTS):
		a.deltas[i] = first.deltas[i].slerp(last.deltas[i], k)
	if not mid_open.is_empty():          # half way, each finger eases a little open (or, negative, closer): clear of what turns inside the fist
		var loose: FpPoseTable.PoseData = FpPoseTable.get_pose(&"relaxed", s)
		for i: int in range(FpPoseTable.JOINTS):
			a.deltas[i] = a.deltas[i].slerp(loose.deltas[i], mid_open[floori(i / 3.0)] * sin(PI * k))
	var sf: Transform3D = _socket_of(a, from, first)
	var st: Transform3D = _socket_of(a, to, last)
	# the hand goes round the grip, not across it: its place is blended as height, distance and angle about the handle, its turn by the shorter arc
	var hf: Transform3D = sf.affine_inverse()
	var ht: Transform3D = st.affine_inverse()
	var turn: Basis = Basis(hf.basis.get_rotation_quaternion().slerp(ht.basis.get_rotation_quaternion(), k))
	var rf: float = Vector2(hf.origin.x, hf.origin.z).length()
	var rt: float = Vector2(ht.origin.x, ht.origin.z).length()
	var angle: float = lerp_angle(atan2(hf.origin.z, hf.origin.x), atan2(ht.origin.z, ht.origin.x), k)
	var radius: float = lerpf(rf, rt, k) + mid_radius * sin(PI * k)
	a.socket = Transform3D(turn, Vector3(cos(angle) * radius, lerpf(hf.origin.y, ht.origin.y, k), sin(angle) * radius)).affine_inverse()


func _blend_pose(a: ArmSide) -> void:
	var t: float = smoothstep(0.0, 1.0, a.blend)
	var to_s: Transform3D = _socket_of(a, a.pose, a.target)
	if a.blend >= 1.0:
		a.deltas = a.target.deltas.duplicate()
		a.socket = to_s
		return
	for i: int in range(FpPoseTable.JOINTS):
		a.deltas[i] = a.from_deltas[i].slerp(a.target.deltas[i], t)
	var qf: Quaternion = a.from_socket.basis.get_rotation_quaternion()
	var qt: Quaternion = to_s.basis.get_rotation_quaternion()
	a.socket = Transform3D(Basis(qf.slerp(qt, t)), a.from_socket.origin.lerp(to_s.origin, t))


## P3-Z: hand `s` posed by an authored track this tick: fingers a share `w` of the way from pose `from` to pose `to`, and the socket given (a handle frame in
## the hand bone's rest space, as in the pose table) or, with `socket` null, the one of `from`. Returns the pose name to aim with.
func pose_tracked(s: StringName, from: StringName, to: StringName, w: float, socket: Variant = null) -> StringName:
	var a: ArmSide = sides[s]
	var first: FpPoseTable.PoseData = FpPoseTable.get_pose(from, s)
	var last: FpPoseTable.PoseData = FpPoseTable.get_pose(to, s)
	if first == null or last == null:
		push_error("FpArms: no pose %s or %s for hand %s" % [from, to, s])
		return a.pose
	a.pose = from if w < 0.5 else to
	a.target = first if w < 0.5 else last
	a.blend = 1.0
	a.deltas.resize(FpPoseTable.JOINTS)
	for i: int in range(FpPoseTable.JOINTS):
		a.deltas[i] = first.deltas[i].slerp(last.deltas[i], w)
	if socket != null:
		var frame: Transform3D = socket
		a.socket = a.rest_hand.affine_inverse() * frame
		a.socket.basis = a.socket.basis.orthonormalized()
	else:
		a.socket = _socket_of(a, from, first)
	return a.pose


## The socket hand `s` will have once it is in `pose` (skeleton space).
func socket_for(s: StringName, pose: StringName) -> Transform3D:
	var a: ArmSide = sides[s]
	return _socket_of(a, pose, FpPoseTable.get_pose(pose, s))


## The handle frame of `data` in the rest space of the hand bone of arm `a` (made once per pose).
func _socket_of(a: ArmSide, pose: StringName, data: FpPoseTable.PoseData) -> Transform3D:
	if not a.sockets.has(pose):
		var tf: Transform3D = a.rest_hand.affine_inverse() * data.frame
		tf.basis = tf.basis.orthonormalized()
		a.sockets[pose] = tf
	return a.sockets[pose]


func _set_global(bone: int, parent_global: Transform3D, global_tf: Transform3D) -> void:
	var local: Transform3D = parent_global.affine_inverse() * global_tf
	skeleton.set_bone_pose_position(bone, local.origin)
	skeleton.set_bone_pose_rotation(bone, local.basis.get_rotation_quaternion())


## Palm-centre of an arm in world space after the last aim.
func palm_world(s: StringName) -> Vector3:
	var a: ArmSide = sides[s]
	var x: Vector3 = (a.wrist - a.elbow).normalized()
	return skeleton.global_transform * (a.wrist + x * feel.palm_offset * feel.hand_scale)


func wrist_world(s: StringName) -> Vector3:
	return skeleton.global_transform * sides[s].wrist


## World position of a bone's origin as posed now.
func bone_world(s: StringName, bone_name: String) -> Vector3:
	return skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone("%s_%s" % [bone_name, String(s)])).origin


## World position of the pad of a fingertip as posed now (`chain` is index, middle, ring, pinky or thumb).
func pad_world(s: StringName, chain: String) -> Vector3:
	var last: Vector3 = bone_world(s, chain + "_03")
	return last.lerp(bone_world(s, chain + "_04_leaf"), FINGER_PAD)




# --- the bandage wrap (P3-O) ---------------------------------------------------------------------------------------

const WRAP_RINGS: int = 36
const WRAP_SEGMENTS: int = 16
const WRAP_FROM: float = 0.92        # share of the forearm from the elbow where the wrap starts (behind the wrist)
const WRAP_TO: float = 0.34          # ... and where it ends: the last turn, over the sleeve
const WRAP_LIFT_M: float = 0.012    # the cloth lies this far over whatever is under it (skeleton metres)
const WRAP_BAND_M: float = 0.0042    # one turn of the strip advances this far along the arm
const WRAP_COLOUR: Color = Color(0.64, 0.58, 0.46)


## A tube of linen strips on a bone attachment of the forearm: its z scale grows with the bandaging (set_bandage_wrap), so the wrap grows from the wrist
## towards the elbow. Its radius follows the outermost vertex of the arm mesh (cuff, sleeve, bracer) along the forearm.
func _build_wrap(s: StringName) -> void:
	var a: ArmSide = sides[s]
	var e: Vector3 = a.rest_lower.origin
	var axis: Vector3 = (a.rest_hand.origin - e).normalized()
	var length: float = a.lower_len
	var hint: Vector3 = Vector3.UP if absf(axis.dot(Vector3.UP)) < 0.9 else Vector3.FORWARD
	var u: Vector3 = (hint - axis * hint.dot(axis)).normalized()
	var v: Vector3 = axis.cross(u)
	var radius: PackedFloat32Array = PackedFloat32Array()
	radius.resize(WRAP_RINGS)
	for k: int in range(WRAP_RINGS):
		radius[k] = 0.0
	if mesh != null:
		for si: int in range(mesh.mesh.get_surface_count()):
			var verts: PackedVector3Array = mesh.mesh.surface_get_arrays(si)[Mesh.ARRAY_VERTEX]
			for p: Vector3 in verts:
				var rel: Vector3 = p - e
				var along: float = rel.dot(axis) / length
				var rad: float = (rel - axis * rel.dot(axis)).length()
				if along < WRAP_TO - 0.05 or along > WRAP_FROM + 0.02 or rad > 0.12:
					continue
				var f: float = (WRAP_FROM - along) / (WRAP_FROM - WRAP_TO)
				var k: int = clampi(roundi(f * float(WRAP_RINGS - 1)), 0, WRAP_RINGS - 1)
				radius[k] = maxf(radius[k], rad)
	for k: int in range(WRAP_RINGS):                   # holes: take the neighbour, then smooth
		if radius[k] <= 0.0:
			radius[k] = radius[k - 1] if k > 0 else 0.04
	for pass_index: int in range(3):
		for k: int in range(1, WRAP_RINGS - 1):
			radius[k] = (radius[k - 1] + 2.0 * radius[k] + radius[k + 1]) * 0.25
	var depth: float = length * (WRAP_FROM - WRAP_TO)
	var pts: PackedVector3Array = PackedVector3Array()
	var cols: PackedColorArray = PackedColorArray()
	var idx: PackedInt32Array = PackedInt32Array()
	for k: int in range(WRAP_RINGS):
		var z: float = depth * float(k) / float(WRAP_RINGS - 1)
		var edge: float = minf(1.0, minf(float(k), float(WRAP_RINGS - 1 - k)) / 2.0)
		for j: int in range(WRAP_SEGMENTS):
			var ang: float = TAU * float(j) / float(WRAP_SEGMENTS)
			var phase: float = ang + TAU * z / WRAP_BAND_M
			var ridge: float = 0.5 + 0.5 * cos(phase)           # slanted strips: each turn overlaps the last
			var r: float = radius[k] + WRAP_LIFT_M * (0.35 + 0.65 * edge) + 0.0022 * ridge
			pts.append(Vector3(cos(ang) * r, sin(ang) * r, z))
			var shade: float = 0.72 + 0.28 * ridge
			cols.append(Color(shade, shade * 0.97, shade * 0.90))
	for k: int in range(WRAP_RINGS - 1):
		for j: int in range(WRAP_SEGMENTS):
			var j2: int = (j + 1) % WRAP_SEGMENTS
			var a0: int = k * WRAP_SEGMENTS + j
			var a1: int = k * WRAP_SEGMENTS + j2
			var b0: int = (k + 1) * WRAP_SEGMENTS + j
			var b1: int = (k + 1) * WRAP_SEGMENTS + j2
			idx.append_array(PackedInt32Array([a0, a1, b0, a1, b1, b0]))
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = pts
	arrays[Mesh.ARRAY_COLOR] = cols
	arrays[Mesh.ARRAY_INDEX] = idx
	var am: ArrayMesh = ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var st: SurfaceTool = SurfaceTool.new()
	st.create_from(am, 0)
	st.generate_normals()
	am = st.commit()
	_wrap_mesh = MeshInstance3D.new()
	_wrap_mesh.name = "BandageWrapMesh"
	_wrap_mesh.mesh = am
	_wrap_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_wrap_mesh.layers = LAYER_MASK
	_wrap_mesh.extra_cull_margin = 4.0
	_wrap_mesh.material_override = linen()
	# pivot: at the start point on the forearm axis, z running back towards the elbow, in the bone's own space
	var start_skel: Vector3 = e + axis * length * WRAP_FROM
	var bone_inv: Transform3D = a.rest_lower.affine_inverse()
	var basis_local: Basis = Basis(bone_inv.basis * v, bone_inv.basis * u, bone_inv.basis * (-axis))      # right-handed: a mirrored basis would turn the faces inside out
	_wrap_bone = a.lower
	_wrap_local = Transform3D(basis_local.orthonormalized(), bone_inv * start_skel)
	bandage_wrap = Node3D.new()
	bandage_wrap.name = "BandageWrap"
	skeleton.add_child(bandage_wrap)
	_follow_wrap()
	bandage_wrap.add_child(_wrap_mesh)
	bandage_wrap.visible = false


## The wrap rides the forearm bone: its transform is the bone's current pose (skeleton space) times the fixed offset, and the progress scales its depth.
func _follow_wrap() -> void:
	if bandage_wrap == null:
		return
	var tf: Transform3D = skeleton.get_bone_global_pose(_wrap_bone) * _wrap_local
	tf.basis = tf.basis * Basis.from_scale(Vector3(1.0, 1.0, _wrap_ratio))
	bandage_wrap.transform = tf


## 0 hides the wrap; up to 1 it covers the forearm from the wrist back to the elbow.
func set_bandage_wrap(ratio: float) -> void:
	if bandage_wrap == null:
		return
	bandage_wrap.visible = ratio > 0.01
	_wrap_ratio = maxf(ratio, 0.01)
	_follow_wrap()
