class_name FpArms
extends Node3D
## The player's forearms and hands (assets/forged/fp_arms/fp_arms.glb, art-direction.md 5.5): the skinned library
## cut, in T-pose. Two-bone IK places each arm so that the palm sits on a grip; the fingers curl round the handle.
## All maths run in skeleton space, so the viewmodel scale and the node's own movement cancel out.

const SCENE: String = "res://assets/forged/fp_arms/fp_arms.glb"
const SIDES: Array[StringName] = [&"l", &"r"]
const FINGERS: Array[String] = ["index", "middle", "ring", "pinky"]
const FINGER_WEIGHT: Array[float] = [0.42, 0.34, 0.24]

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


const SLEEVE_RADIUS: float = 0.036          # model metres, a little wider than the arm
const SLEEVE_FOREARM_FRAC: float = 0.58     # the cuff ends this far along the forearm
const SLEEVE_BEHIND_M: float = 0.10         # the sleeve runs this far behind the shoulder: the open cut of the mesh is hidden
const SKIN_TINT: Color = Color(0.58, 0.40, 0.31)
const SLEEVE_TINT: Color = Color(0.52, 0.42, 0.32)
const CLOTH_PATH: String = "res://assets/forged/materials/mat_cloth.tres"

var skeleton: Skeleton3D
var mesh: MeshInstance3D
var sleeves: Dictionary = {}     # side -> [upper MeshInstance3D, lower MeshInstance3D]
var feel: CombatFeel
var sides: Dictionary[StringName, ArmSide] = {}
var _shoulder_mid_skel: Vector3 = Vector3.ZERO


func setup(c: CombatFeel) -> void:
	feel = c
	var packed: PackedScene = load(SCENE) as PackedScene
	var model: Node = packed.instantiate()
	add_child(model)
	skeleton = _find_skeleton(model)
	mesh = _find_mesh(model)
	if mesh != null:
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mesh.extra_cull_margin = 4.0
		mesh.material_override = SkinMaterial.make({"tint": SKIN_TINT, "saturation": 0.75, "roughness": 0.78, "sss_strength": 0.08})
	for s: StringName in SIDES:
		sides[s] = _build_side(s)
	for s: StringName in SIDES:
		sleeves[s] = _build_sleeves()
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


## Two cloth cylinders per arm, in skeleton space: shoulder to elbow and elbow to the cuff. They hide the open cut of the cut
## library mesh and give the forearm a sleeve (art-direction.md 5.5).
func _build_sleeves() -> Array[MeshInstance3D]:
	var cloth: ShaderMaterial = (load(CLOTH_PATH) as ShaderMaterial).duplicate() as ShaderMaterial
	cloth.set_shader_parameter(&"tint", SLEEVE_TINT)
	var out: Array[MeshInstance3D] = []
	for k: int in range(2):
		var cyl: CylinderMesh = CylinderMesh.new()
		cyl.top_radius = 1.0
		cyl.bottom_radius = 1.0
		cyl.height = 1.0
		cyl.radial_segments = 14
		cyl.rings = 1
		var mi: MeshInstance3D = MeshInstance3D.new()
		mi.mesh = cyl
		mi.material_override = cloth
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.extra_cull_margin = 4.0
		skeleton.add_child(mi)
		out.append(mi)
	return out


func _place_sleeves(s: StringName, a: ArmSide) -> void:
	var parts: Array[MeshInstance3D] = []
	var raw: Array = sleeves[s]
	parts.assign(raw)
	var upper_dir: Vector3 = (a.elbow - a.shoulder).normalized()
	var start: Vector3 = a.shoulder - upper_dir * SLEEVE_BEHIND_M
	var cuff: Vector3 = a.elbow.lerp(a.wrist, SLEEVE_FOREARM_FRAC)
	_cylinder(parts[0], start, a.elbow, SLEEVE_RADIUS * 1.12)
	_cylinder(parts[1], a.elbow, cuff, SLEEVE_RADIUS)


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
		var wrist_target: Vector3 = grip_s - x_d * feel.palm_offset - p_d * a.palm_sign * feel.palm_depth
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
	a.grip_gap = (hand_tf.origin + x_d * feel.palm_offset + p_d * a.palm_sign * feel.palm_depth - grip_s).length()
	_set_global(a.upper, a.rest_parent, upper_tf)
	_set_global(a.lower, upper_tf, lower_tf)
	_set_global(a.hand, lower_tf, hand_tf)
	var hand_delta: Transform3D = hand_tf * a.rest_hand.affine_inverse()
	for ci: int in range(a.chains.size()):
		var chain: PackedInt32Array = a.chains[ci]
		var total: float = feel.thumb_curl_rad if ci == a.thumb_chain else feel.finger_curl_rad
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
	return skeleton.global_transform * (a.wrist + x * feel.palm_offset)


func wrist_world(s: StringName) -> Vector3:
	return skeleton.global_transform * sides[s].wrist
