class_name FpArms
extends Node3D
## The player's forearms and hands (assets/forged/fp_arms/fp_arms.glb, art-direction.md 5.5): the skinned library
## cut, in T-pose. Two-bone IK places each arm so that the palm sits on a grip; the fingers curl round the handle.
## All maths run in skeleton space, so the viewmodel scale and the node's own movement cancel out.

const SCENE: String = "res://assets/forged/fp_arms/fp_arms.glb"
const SIDES: Array[StringName] = [&"l", &"r"]
const FINGERS: Array[String] = ["index", "middle", "ring", "pinky"]
const FINGER_WEIGHT: Array[float] = [0.30, 0.40, 0.30]
## The ring and little finger sit lower on the arch of the knuckles: they close less: the arch of the knuckles brings them nearer the handle.
const FINGER_CURL_MULT: Array[float] = [1.0, 1.0, 0.9, 0.8, 1.0]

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
	var grip_gap: float = 0.0    # skeleton metres between the palm centre and the grip it was asked for


const SLEEVE_RADIUS: float = 0.047          # model metres: a loose wool sleeve, wide enough to take in the flat library forearm
const SLEEVE_FOREARM_FRAC: float = 0.90     # the rolled cuff sits just short of the wrist: the library forearm is a thin wedge, the wool hides it
const SLEEVE_BEHIND_M: float = 0.10         # the sleeve runs this far behind the shoulder: the open cut of the mesh is hidden
const SKIN_TINT: Color = Color(0.58, 0.40, 0.31)
## The arms are on their own render layer (the 12th): the held flame lights them through its own, capped fill light and not
## through the main light, which at ten centimetres from the hand would blow the skin out (PlayerLantern).
const LAYER_MASK: int = 1 << 11
const COLLAPSE_BEHIND_WRIST: float = 0.012            # model metres: the skin this far short of the wrist and beyond is hidden
const WOOL_GAIN: float = 2.6                           # the cloth texture is dark: a hand-held sleeve in firelight must read
const WOOL_PATH: String = "res://assets/forged/materials/mat_inn_wool.tres"
const WOOL_TINT: Color = Color(0.62, 0.51, 0.38)        # dark undyed wool, art-direction.md 5.5
const CUFF_TINT: Color = Color(0.78, 0.68, 0.52)        # the turned-back lining of the cuff: paler
const CUFF_LEN: float = 0.030                           # model metres, the rolled cuff
const CUFF_BULGE: float = 1.20
const KNUCKLE_FRAC: float = 0.26                        # knuckle radius as a share of the first finger bone

var skeleton: Skeleton3D
var mesh: MeshInstance3D
var sleeves: Dictionary = {}     # side -> [upper MeshInstance3D, lower MeshInstance3D]
var feel: CombatFeel
var sides: Dictionary[StringName, ArmSide] = {}
var _shoulder_mid_skel: Vector3 = Vector3.ZERO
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
		mesh.material_override = SkinMaterial.make({"tint": SKIN_TINT, "saturation": 0.75, "roughness": 0.78, "sss_strength": 0.08})
	_repair_library_arms()
	for s: StringName in SIDES:
		sides[s] = _build_side(s)
	for s: StringName in SIDES:
		sleeves[s] = _build_sleeves()
		_build_knuckles(sides[s])
	var l: ArmSide = sides[&"l"]
	var r: ArmSide = sides[&"r"]
	_shoulder_mid_skel = (l.rest_upper.origin + r.rest_upper.origin) * 0.5
	# The model faces +Z; the camera looks along -Z. Turned half round, bone `_l` is on the viewer's left.
	rotation = Vector3(0.0, PI, 0.0)
	scale = Vector3.ONE * feel.arms_scale
	place()


## Puts the shoulders at feel.shoulder_mid (camera space, this node's parent space).
func place() -> void:
	var rot: Basis = Basis(Vector3.UP, PI)
	position = feel.shoulder_mid - rot * (_shoulder_mid_skel * feel.arms_scale)


## Two repairs of the forged library arms, which are a flat cut of the body.
## 1. master_skin reads UV2 as segment and stump-cap flags (architecture.md 6.4) and collapses a "cap" vertex onto the model
##    origin, a metre below the camera. The arms carry caps at their cut ends, so their rim triangles stretched down to the floor in
##    long pale slabs. UV2 is rewritten to plain segment 0 with a little wear: the arms take no dismemberment.
## 2. The forearm of the cut is a wide thin plate that would poke out of a round sleeve: everything behind the wrist is collapsed
##    onto the elbow (all its weight on a lower-arm bind scaled to nothing), so the wool sleeve is the arm and the hand grows out
##    of its cuff.
func _repair_library_arms() -> void:
	if mesh == null or mesh.skin == null or not (mesh.mesh is ArrayMesh):
		return
	var skin: Skin = mesh.skin.duplicate() as Skin
	var lower_bind: Dictionary = {}                 # side suffix -> bind index of the lower arm
	for i: int in range(skin.get_bind_count()):
		var bone: int = skin.get_bind_bone(i)
		if bone < 0:
			bone = skeleton.find_bone(skin.get_bind_name(i))
		if bone < 0:
			continue
		var bone_name: String = skeleton.get_bone_name(bone)
		if bone_name.begins_with("upperarm") or bone_name.begins_with("lowerarm"):
			skin.set_bind_pose(i, Transform3D(Basis.from_scale(Vector3.ONE * 0.0001), Vector3.ZERO))
		if bone_name.begins_with("lowerarm"):
			lower_bind[bone_name.substr(bone_name.length() - 1)] = i
	var src: ArrayMesh = mesh.mesh as ArrayMesh
	var arrays: Array = src.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var uv2: PackedVector2Array = PackedVector2Array()
	uv2.resize(verts.size())
	uv2.fill(Vector2(0.5 / 16.0, 0.2))
	arrays[Mesh.ARRAY_TEX_UV2] = uv2
	if not verts.is_empty() and not bones.is_empty() and lower_bind.has("l") and lower_bind.has("r"):
		var per: int = bones.size() / verts.size()
		var wrist_l: float = skeleton.get_bone_global_rest(skeleton.find_bone("hand_l")).origin.x
		var wrist_r: float = skeleton.get_bone_global_rest(skeleton.find_bone("hand_r")).origin.x
		var bind_l: int = lower_bind["l"]
		var bind_r: int = lower_bind["r"]
		for v: int in range(verts.size()):
			var x: float = verts[v].x
			var side_bind: int = -1
			if x > 0.12 and x < wrist_l - COLLAPSE_BEHIND_WRIST:
				side_bind = bind_l
			elif x < -0.12 and x > wrist_r + COLLAPSE_BEHIND_WRIST:
				side_bind = bind_r
			if side_bind < 0:
				continue
			for k: int in range(per):
				bones[v * per + k] = side_bind if k == 0 else 0
				weights[v * per + k] = 1.0 if k == 0 else 0.0
		arrays[Mesh.ARRAY_BONES] = bones
		arrays[Mesh.ARRAY_WEIGHTS] = weights
	var fixed: ArrayMesh = ArrayMesh.new()
	fixed.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.mesh = fixed
	mesh.skin = skin


## Per arm: wool sleeve from the shoulder to the elbow, a tapering forearm sleeve rolled back to a pale cuff, and a ball that
## closes the elbow joint. They hide the open cut of the library mesh (art-direction.md 5.5). Order: upper, lower, cuff, elbow.
func _build_sleeves() -> Array[MeshInstance3D]:
	var wool: ShaderMaterial = _wool(WOOL_TINT)
	var lining: ShaderMaterial = _wool(CUFF_TINT)
	var out: Array[MeshInstance3D] = []
	for k: int in range(4):
		var mesh: Mesh
		if k == 3:
			var ball: SphereMesh = SphereMesh.new()
			ball.radius = 1.0
			ball.height = 2.0
			ball.radial_segments = 12
			ball.rings = 6
			mesh = ball
		else:
			var cyl: CylinderMesh = CylinderMesh.new()
			cyl.top_radius = 1.0                             # the forearm sleeve opens towards the cuff
			cyl.bottom_radius = 0.82 if k == 1 else 1.0
			cyl.height = 1.0
			cyl.radial_segments = 16
			cyl.rings = 1
			mesh = cyl
		var mi: MeshInstance3D = MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = lining if k == 2 else wool
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.extra_cull_margin = 4.0
		mi.layers = LAYER_MASK
		skeleton.add_child(mi)
		out.append(mi)
	return out


## Wool on master_world, in object space (it moves with the arm; world space would let the weave swim) at the scale of a unit
## cylinder: a weave a few centimetres wide on the real sleeve.
func _wool(tint: Color) -> ShaderMaterial:
	var m: ShaderMaterial = (load(WOOL_PATH) as ShaderMaterial).duplicate() as ShaderMaterial
	m.set_shader_parameter(&"tint", tint)
	m.set_shader_parameter(&"triplanar_object_space", true)
	m.set_shader_parameter(&"tile_metres", 3.0)
	m.set_shader_parameter(&"normal_scale", 0.45)
	m.set_shader_parameter(&"grime_amount", 0.3)
	m.set_shader_parameter(&"soot_amount", 0.0)
	m.set_shader_parameter(&"value_gain", WOOL_GAIN)
	return m


## A small bump on the back of each finger's first joint: the fist shows its knuckles.
func _build_knuckles(a: ArmSide) -> void:
	var skin: Material = mesh.material_override if mesh != null else null
	var back: Vector3 = a.palm_sign * a.hand_frame_rest.y
	for ci: int in range(a.thumb_chain):
		var chain: PackedInt32Array = a.chains[ci]
		var rest0: Transform3D = skeleton.get_bone_global_rest(chain[0])
		var rest1: Transform3D = skeleton.get_bone_global_rest(chain[1])
		var radius: float = (rest1.origin - rest0.origin).length() * KNUCKLE_FRAC
		var att: BoneAttachment3D = BoneAttachment3D.new()
		att.bone_name = skeleton.get_bone_name(chain[0])
		skeleton.add_child(att)
		var ball: SphereMesh = SphereMesh.new()
		ball.radius = radius
		ball.height = radius * 2.0
		ball.radial_segments = 8
		ball.rings = 4
		var mi: MeshInstance3D = MeshInstance3D.new()
		mi.mesh = ball
		mi.material_override = skin
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.layers = LAYER_MASK
		mi.position = rest0.basis.inverse() * back * radius * 0.7
		att.add_child(mi)


func _place_sleeves(s: StringName, a: ArmSide) -> void:
	if freeze_sleeves:
		return
	var parts: Array[MeshInstance3D] = []
	var raw: Array = sleeves[s]
	parts.assign(raw)
	var upper_dir: Vector3 = (a.elbow - a.shoulder).normalized()
	var start: Vector3 = a.shoulder - upper_dir * SLEEVE_BEHIND_M
	var cuff: Vector3 = a.elbow.lerp(a.wrist, SLEEVE_FOREARM_FRAC)
	var fore_dir: Vector3 = (a.wrist - a.elbow).normalized()
	_cylinder(parts[0], start, a.elbow, SLEEVE_RADIUS * 1.12)
	_cylinder(parts[1], a.elbow, cuff - fore_dir * CUFF_LEN * 0.5, SLEEVE_RADIUS)
	_cylinder(parts[2], cuff - fore_dir * CUFF_LEN, cuff + fore_dir * 0.004, SLEEVE_RADIUS * CUFF_BULGE * 0.92)
	parts[3].transform = Transform3D(Basis.from_scale(Vector3.ONE * SLEEVE_RADIUS * 1.12), a.elbow)


static func _cylinder(mi: MeshInstance3D, from: Vector3, to: Vector3, radius: float) -> void:
	var axis: Vector3 = to - from
	var length: float = axis.length()
	if length < 0.001:
		mi.visible = false
		return
	mi.visible = true
	var y: Vector3 = axis / length
	var ref: Vector3 = Vector3.UP if absf(y.y) < 0.9 else Vector3.RIGHT
	var x: Vector3 = y.cross(ref).normalized()
	var z: Vector3 = x.cross(y)
	mi.transform = Transform3D(Basis(x * radius, y * length, z * radius), (from + to) * 0.5)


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
	var g_d: Vector3 = (inv.basis * handle).normalized()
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
	_place_sleeves(s, a)
	var c: Vector3 = ik.plane_normal
	var f_up: Basis = Basis(a_u, c.cross(a_u), c)
	var f_low: Basis = Basis(a_l, c.cross(a_l), c)
	var upper_tf: Transform3D = Transform3D((f_up * a.upper_frame_rest.inverse()) * a.rest_upper.basis, shoulder)
	var lower_tf: Transform3D = Transform3D((f_low * a.lower_frame_rest.inverse()) * a.rest_lower.basis, ik.elbow)
	var hand_basis: Basis = Basis(x_d, p_d, g_d) * a.hand_frame_rest.inverse() * a.rest_hand.basis
	var hand_tf: Transform3D = Transform3D(hand_basis, ik.wrist)
	a.grip_gap = (hand_tf.origin + x_d * feel.palm_offset * hs - p_d * a.palm_sign * feel.palm_depth * hs - grip_s).length()
	_set_global(a.upper, a.rest_parent, upper_tf)
	_set_global(a.lower, upper_tf, lower_tf)
	_set_global(a.hand, lower_tf, hand_tf)
	skeleton.set_bone_pose_scale(a.hand, Vector3.ONE * hs)       # the fingers are children: the whole hand shrinks about the wrist
	var hand_delta: Transform3D = hand_tf * a.rest_hand.affine_inverse()
	for ci: int in range(a.chains.size()):
		var chain: PackedInt32Array = a.chains[ci]
		var total: float = feel.thumb_curl_rad if ci == a.thumb_chain else feel.finger_curl_rad * FINGER_CURL_MULT[ci]
		var parent_new: Transform3D = hand_tf
		var delta: Transform3D = hand_delta
		for k: int in range(chain.size()):
			var bone: int = chain[k]
			var rest: Transform3D = skeleton.get_bone_global_rest(bone)
			var follow: Transform3D = delta * rest
			var angle: float = -a.palm_sign * total * curl * FINGER_WEIGHT[k]
			var now: Transform3D = Transform3D(Basis(g_d, angle) * follow.basis, follow.origin)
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
