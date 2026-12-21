class_name FpArms
extends Node3D
## The player's forearms and hands (assets/forged/fp_arms/fp_arms.glb, art-direction.md 5.5, P2-F): a labourer's forearms and hands
## (MakeHuman base mesh, CC0) with a wool sleeve ending mid-forearm, skinned to the 65-bone library skeleton, in T-pose. Two-bone IK
## places each arm so that the palm sits on a grip; the fingers curl round the handle.
## All maths run in skeleton space, so the viewmodel scale and the node's own movement cancel out.
## The hand vertices of the file are pre-divided by hand_scale (tools/forge/forge_fp_hands.py): the hand bone is scaled by hand_scale in
## game and the mesh then has exactly its designed shape. Change CombatFeel.hand_scale and the forge's HAND_SCALE together.

const SCENE: String = "res://assets/forged/fp_arms/fp_arms.glb"
const SIDES: Array[StringName] = [&"l", &"r"]
const FINGERS: Array[String] = ["index", "middle", "ring", "pinky"]
const FINGER_WEIGHT: Array[float] = [0.26, 0.40, 0.34]    # P3-G: a relaxed hand: the knuckle bends least, the middle joint most
const THUMB_WEIGHT: Array[float] = [0.10, 0.42, 0.48]     # the thumb's base joint turns the whole thumb: most of the curl is in its two joints, so that the tip wraps and does not stand up
## A little fan and a little difference in curl between the fingers: parallel, equally curled fingers read as a mannequin. Index, middle, ring, little.
const FINGER_SPLAY: Array[float] = [-0.03, 0.0, 0.03, 0.07]       # radians about the palm normal at the knuckle
const FINGER_JITTER: Array[float] = [0.97, 1.02, 1.0, 1.04]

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
	var rest_parent: Transform3D = Transform3D.IDENTITY   # the clavicle
	var upper_len: float = 0.25
	var lower_len: float = 0.25
	var upper_frame_rest: Basis = Basis.IDENTITY          # (axis, apex, hinge) of the rest bones
	var lower_frame_rest: Basis = Basis.IDENTITY
	var hand_frame_rest: Basis = Basis.IDENTITY           # (forearm axis, p, thumb direction)
	var palm_sign: float = 1.0
	# Last solution, skeleton space (tests and captures read these).
	var wrist: Vector3 = Vector3.ZERO
	var elbow: Vector3 = Vector3.ZERO
	var shoulder: Vector3 = Vector3.ZERO
	var clamped: bool = false
	var curl_mult: PackedFloat32Array = PackedFloat32Array([1.0, 1.0, 1.0, 1.0, 1.0])   # P2-J: per chain (index, middle, ring, pinky, thumb) share of the full curl: a hook on a string closes some fingers and tucks the others
	var last_handle: Vector3 = Vector3.ZERO       # the last handle direction that was usable (skeleton space)
	var grip_gap: float = 0.0    # skeleton metres between the palm centre and the grip it was asked for


const SKIN_TINT: Color = Color(1.0, 1.0, 1.0)               # P3-O: the hands are worn leather work gloves: the painted set carries the colour
## The arms are on their own render layer (the 12th): the held flame lights them through its own, capped fill light and not
## through the main light, which at ten centimetres from the hand would blow the skin out (PlayerLantern).
const FOREARM_ROLL_SHARE: float = 0.6                   # P3-K: see aim()
const SKIN_ROUGHNESS: float = 1.0                      # times the painted roughness map (about 0.74): a mean of about 0.55
const LAYER_MASK: int = 1 << 11
const WOOL_GAIN: float = 0.5                           # the cloth texture is dark: a hand-held sleeve in firelight must read
const WOOL_PATH: String = "res://assets/forged/materials/mat_inn_wool.tres"
const WOOL_TINT: Color = Color(0.34, 0.32, 0.31)        # P3-O: dark grey-umber wool (it read orange at night under the lantern), art-direction.md 5.5
const SKIN_DIR: String = "res://assets/forged/fp_arms/"
const SURFACE_SKIN: int = 0
const SURFACE_SLEEVE: int = 1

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
		mesh.set_surface_override_material(SURFACE_SKIN, _skin_material())
		mesh.set_surface_override_material(SURFACE_SLEEVE, _sleeve_material())
	for s: StringName in SIDES:
		sides[s] = _build_side(s)
		sleeves[s] = []
	var l: ArmSide = sides[&"l"]
	var r: ArmSide = sides[&"r"]
	_shoulder_mid_skel = (l.rest_upper.origin + r.rest_upper.origin) * 0.5
	# The model faces +Z; the camera looks along -Z. Turned half round, bone `_l` is on the viewer's left.
	rotation = Vector3(0.0, PI, 0.0)
	scale = Vector3.ONE * feel.arms_scale
	_build_wrap(&"l")
	place()


## Puts the shoulders at feel.shoulder_mid (camera space, this node's parent space).
func place() -> void:
	var rot: Basis = Basis(Vector3.UP, PI)
	position = feel.shoulder_mid - rot * (_shoulder_mid_skel * feel.arms_scale)


## master_skin on the painted skin set of the forge: albedo, normal, roughness, occlusion (forge_fp_hands.py, fp_hands_paint.py).
func _skin_material() -> ShaderMaterial:
	return SkinMaterial.make({
		"tint": SKIN_TINT, "saturation": 1.0, "roughness": SKIN_ROUGHNESS, "sss_strength": 0.0, "specular": 0.2, "normal_scale": 0.8,
		"albedo_tex": load(SKIN_DIR + "fp_skin_albedo.png") as Texture2D,
		"normal_tex": load(SKIN_DIR + "fp_skin_normal.png") as Texture2D,
		"roughness_tex": load(SKIN_DIR + "fp_skin_roughness.png") as Texture2D,
		"ao_tex": load(SKIN_DIR + "fp_skin_ao.png") as Texture2D,
	})


## The sleeve of the mesh wears the project's wool set through its UVs (one tile is 0.09 skeleton metres).
func _sleeve_material() -> ShaderMaterial:
	var m: ShaderMaterial = _wool(WOOL_TINT)
	m.set_shader_parameter(&"use_triplanar", false)
	m.set_shader_parameter(&"triplanar_object_space", false)
	m.set_shader_parameter(&"normal_scale", 1.4)                   # a weave seen from ten centimetres: worn wool with a visible grain
	m.set_shader_parameter(&"macro_variation", 0.3)
	m.set_shader_parameter(&"saturation", 0.45)                      # P3-G: the project wool is a desaturated slate: by day the sleeve read as grey cloth; undyed wool is brown
	m.set_shader_parameter(&"grime_amount", 0.35)
	m.set_shader_parameter(&"specular", 0.0)
	m.set_shader_parameter(&"roughness_min", 1.0)
	return m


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
	var apex: Vector3 = Vector3(0.0, 0.0, -1.0)   # the elbow of a T-posed arm would bend towards -Z
	a.upper_frame_rest = _ortho(a.rest_lower.origin - a.rest_upper.origin, apex)
	a.lower_frame_rest = _ortho(a.rest_hand.origin - a.rest_lower.origin, apex)
	for f: String in FINGERS:
		var chain: PackedInt32Array = PackedInt32Array()
		for k: int in range(1, 4):
			chain.append(_bone("%s_0%d%s" % [f, k, suffix]))
		a.chains.append(chain)
	var thumb: PackedInt32Array = PackedInt32Array()
	for k: int in range(1, 4):
		thumb.append(_bone("thumb_0%d%s" % [k, suffix]))
	a.chains.append(thumb)
	var middle: int = _bone("middle_01" + suffix)
	var thumb1: int = a.chains[a.thumb_chain][0]
	var x_rest: Vector3 = (skeleton.get_bone_global_rest(middle).origin - a.rest_hand.origin).normalized()
	var t_rest: Vector3 = skeleton.get_bone_global_rest(thumb1).origin - a.rest_hand.origin
	var g_rest: Vector3 = (t_rest - x_rest * t_rest.dot(x_rest)).normalized()
	var p_rest: Vector3 = g_rest.cross(x_rest)
	a.hand_frame_rest = Basis(x_rest, p_rest, g_rest)
	# Palm down in the T-pose: curling the fingers turns the forearm axis towards -Y.
	a.palm_sign = 1.0 if Vector3.DOWN.dot(p_rest) > 0.0 else -1.0
	return a


## Puts the hand of arm `s` on a grip. Everything in world space. `grip`: where the palm centre goes. `handle`: the
## direction the thumb points along the handle (towards the tip). `pole`: where the elbow points. `curl`: 0 open, 1 closed.
func aim(s: StringName, grip: Vector3, handle: Vector3, pole: Vector3, curl: float) -> ArmSide:
	var a: ArmSide = sides[s]
	var inv: Transform3D = skeleton.global_transform.affine_inverse()
	var grip_s: Vector3 = inv * grip
	var g_raw: Vector3 = inv.basis * handle
	if g_raw.length() < 0.0001 or not g_raw.is_finite():        # P3-K: a zero or broken handle (the Sisters' wave) would make Basis(axis, angle) fail: keep the last good one
		g_raw = a.last_handle if a.last_handle.length() > 0.5 else a.hand_frame_rest.z
	var g_d: Vector3 = g_raw.normalized()
	a.last_handle = g_d
	var hs: float = feel.hand_scale                  # the library hand is drawn larger than life (0.26 m at the arm scale): this brings it to a real 0.19 m
	var shoulder: Vector3 = a.rest_upper.origin
	var approach: Vector3 = grip_s - shoulder
	var x_d: Vector3 = approach - g_d * approach.dot(g_d)
	if x_d.length() < 0.001:
		x_d = a.hand_frame_rest.x
	x_d = x_d.normalized()
	var p_d: Vector3 = g_d.cross(x_d)
	var ik: TwoBoneIk = null
	var a_u: Vector3 = Vector3.RIGHT
	var a_l: Vector3 = Vector3.RIGHT
	# Two passes: the palm offset depends on the hand frame, which depends on the forearm the first pass found.
	for pass_index: int in range(5):
		var wrist_target: Vector3 = grip_s - x_d * feel.palm_offset * hs + p_d * a.palm_sign * feel.palm_depth * hs
		ik = TwoBoneIk.solve(shoulder, wrist_target, a.upper_len, a.lower_len, inv.basis * pole, feel.reach_margin)
		a_u = (ik.elbow - shoulder).normalized()
		a_l = (ik.wrist - ik.elbow).normalized()
		if pass_index == 4:
			break
		var nx: Vector3 = a_l - g_d * a_l.dot(g_d)
		if nx.length() < 0.2:
			break
		x_d = nx.normalized()
		p_d = g_d.cross(x_d)
	a.shoulder = shoulder
	a.elbow = ik.elbow
	a.wrist = ik.wrist
	a.clamped = ik.clamped
	var c: Vector3 = ik.plane_normal
	var f_up: Basis = Basis(a_u, c.cross(a_u), c)
	var f_low: Basis = Basis(a_l, c.cross(a_l), c)
	var upper_tf: Transform3D = Transform3D((f_up * a.upper_frame_rest.inverse()) * a.rest_upper.basis, shoulder)
	var lower_tf: Transform3D = Transform3D((f_low * a.lower_frame_rest.inverse()) * a.rest_lower.basis, ik.elbow)
	var hand_basis: Basis = Basis(x_d, p_d, g_d) * a.hand_frame_rest.inverse() * a.rest_hand.basis
	# P3-K: a hand closed on a haft is rolled a long way about the forearm axis against the forearm bone (up to 150 degrees): the skin between them
	# was twisted into spikes. The forearm takes FOREARM_ROLL_SHARE of that roll (it turns about its own axis: the elbow does not move), the
	# skin's twist ramp at the wrist (forge_fp_hands.py) takes the rest.
	var roll_world: Basis = (hand_basis * a.rest_hand.basis.inverse()) * (lower_tf.basis * a.rest_lower.basis.inverse()).inverse()
	var q_roll: Quaternion = roll_world.get_rotation_quaternion()
	var twist: float = 2.0 * atan2(Vector3(q_roll.x, q_roll.y, q_roll.z).dot(a_l), q_roll.w)
	if twist > PI:
		twist -= TAU
	elif twist < -PI:
		twist += TAU
	lower_tf = Transform3D(Basis(a_l, twist * FOREARM_ROLL_SHARE) * lower_tf.basis, lower_tf.origin)
	var hand_tf: Transform3D = Transform3D(hand_basis, ik.wrist)
	a.grip_gap = (hand_tf.origin + x_d * feel.palm_offset * hs - p_d * a.palm_sign * feel.palm_depth * hs - grip_s).length()
	_set_global(a.upper, a.rest_parent, upper_tf)
	_set_global(a.lower, upper_tf, lower_tf)
	_set_global(a.hand, lower_tf, hand_tf)
	skeleton.set_bone_pose_scale(a.hand, Vector3.ONE * hs)
	if s == &"l":
		_follow_wrap()       # the fingers are children: the whole hand shrinks about the wrist
	var hand_delta: Transform3D = hand_tf * a.rest_hand.affine_inverse()
	for ci: int in range(a.chains.size()):
		var chain: PackedInt32Array = a.chains[ci]
		var total: float = (feel.thumb_curl_rad if ci == a.thumb_chain else feel.finger_curl_rad * feel.finger_curl_mult[ci]) * a.curl_mult[ci]
		var parent_new: Transform3D = hand_tf
		var delta: Transform3D = hand_delta
		for k: int in range(chain.size()):
			var bone: int = chain[k]
			var rest: Transform3D = skeleton.get_bone_global_rest(bone)
			var follow: Transform3D = delta * rest
			var angle: float = -a.palm_sign * total * curl * (THUMB_WEIGHT[k] if ci == a.thumb_chain else FINGER_WEIGHT[k] * FINGER_JITTER[ci])
			var swing: Basis = Basis.IDENTITY
			if ci == a.thumb_chain and k == 0:
				swing = Basis(p_d, -a.palm_sign * feel.thumb_swing_rad * curl)     # across the palm first, then round the handle
			elif ci != a.thumb_chain and k == 0:
				swing = Basis(p_d, -a.palm_sign * FINGER_SPLAY[ci] * curl)
			var curl_axis: Vector3 = g_d
			if ci == a.thumb_chain and feel.thumb_axis_mix > 0.0:
				var mixed: Vector3 = g_d.lerp(x_d, feel.thumb_axis_mix)
				if mixed.length() > 0.001:
					curl_axis = mixed.normalized()
			var now: Transform3D = Transform3D(Basis(curl_axis, angle) * swing * follow.basis, follow.origin)
			_set_global(bone, parent_new, now)
			delta = now * rest.affine_inverse()
			parent_new = now
	return a


func _set_global(bone: int, parent_global: Transform3D, global_tf: Transform3D) -> void:
	var local: Transform3D = parent_global.affine_inverse() * global_tf
	skeleton.set_bone_pose_position(bone, local.origin)
	skeleton.set_bone_pose_rotation(bone, local.basis.get_rotation_quaternion())


## Palm-centre of an arm in world space after the last aim().
func palm_world(s: StringName) -> Vector3:
	var a: ArmSide = sides[s]
	var x: Vector3 = (a.wrist - a.elbow).normalized()
	return skeleton.global_transform * (a.wrist + x * feel.palm_offset * feel.hand_scale)


func wrist_world(s: StringName) -> Vector3:
	return skeleton.global_transform * sides[s].wrist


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
