class_name DreamSkyWolf
extends Node3D
## The grey wolf on the underside of the village overhead (DreamTownShadow): upside down, far larger than any wolf, a
## dark shape walking slowly round, without a sound. The model is the haunting's (MicletTuning.body_scene), its body
## swaying with its own "Step" clip; that clip treads on the spot, so the four legs are set here: a planted paw stays
## where it is while the body walks over it.

const CLIP: StringName = &"Step"
## Upper, lower and paw of each leg: left hind, left fore, right hind, right fore.
const LEGS: PackedStringArray = ["UpperLeg.L", "LowerLeg.L", "Foot.L", "UpperArm.L", "LowerArm.L", "Hand.L",
		"UpperLeg.R", "LowerLeg.R", "Foot.R", "UpperArm.R", "LowerArm.R", "Hand.R"]
## When in the cycle each paw lifts.
const PHASES: PackedFloat32Array = [0.0, 0.25, 0.5, 0.75]

static var _dark: StandardMaterial3D = null

var tuning: DreamShadowTuning = null
var skeleton: Skeleton3D = null
var time: float = 0.0
var _anim: AnimationPlayer = null
var _from_skeleton: Transform3D = Transform3D.IDENTITY     # the skeleton's place in this node
var _down: Array[bool] = [false, false, false, false]
var _pin: PackedVector3Array = [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]     # where each planted paw stays (the parent's space)
var _lifted: PackedVector3Array = [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]     # where it left the ground (skeleton)
var _begun: bool = false
var _bones: Array[PackedInt32Array] = []
var _ceiling_y: float = 0.0


## `ceiling_y`: the underside its paws stand on.
func build(p_tuning: DreamShadowTuning, ceiling_y: float) -> void:
	name = "SkyWolf"
	tuning = p_tuning
	_ceiling_y = ceiling_y
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var model: Node3D = tuning.wolf_scene.instantiate() as Node3D
	add_child(model)
	if _dark == null:
		_dark = StandardMaterial3D.new()      # one, kept: freed, its shader would compile again
	var dark: StandardMaterial3D = _dark
	dark.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dark.albedo_color = tuning.wolf_colour
	for found: Node in model.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = found as MeshInstance3D
		mi.material_override = dark
		mi.layers = DreamPlace.VILLAGE_LAYER
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	skeleton = model.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var up: Node3D = skeleton
	while up != self:
		_from_skeleton = up.transform * _from_skeleton
		up = up.get_parent() as Node3D
	_anim = model.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
	_anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	_anim.get_animation(CLIP).loop_mode = Animation.LOOP_LINEAR
	_anim.play(CLIP)
	for i: int in range(0, LEGS.size(), 3):
		_bones.append(PackedInt32Array([skeleton.find_bone(LEGS[i]), skeleton.find_bone(LEGS[i + 1]),
				skeleton.find_bone(LEGS[i + 2])]))
	walk(0.0)


## Metres a second over the underside.
func speed() -> float:
	return tuning.wolf_stride / (tuning.wolf_duty * tuning.wolf_cycle_s) * tuning.wolf_scale


## Whether paw `leg` (of LEGS) is down now.
func planted(leg: int) -> bool:
	return fposmod(time / tuning.wolf_cycle_s - PHASES[leg], 1.0) >= 1.0 - tuning.wolf_duty


## Where paw `leg` is (world).
func paw(leg: int) -> Vector3:
	return skeleton.global_transform * skeleton.get_bone_global_pose(_bones[leg][2]).origin


func _process(delta: float) -> void:
	walk(delta)


## On round the loop by `delta`.
func walk(delta: float) -> void:
	time += delta
	var angle: float = deg_to_rad(tuning.wolf_start_deg) + time * speed() / tuning.wolf_loop_m
	var out: Vector3 = Vector3(sin(angle), 0.0, -cos(angle))
	var ahead: Vector3 = Vector3(cos(angle), 0.0, sin(angle))
	# the model faces -z and stands on +y: turned so that it faces `ahead` with its back downward
	var frame: Basis = Basis(Vector3.DOWN.cross(-ahead), Vector3.DOWN, -ahead)
	position = Vector3(tuning.wolf_loop_at.x, _ceiling_y, tuning.wolf_loop_at.y) + out * tuning.wolf_loop_m
	basis = frame.scaled(Vector3.ONE * tuning.wolf_scale)
	_anim.advance(delta / tuning.wolf_cycle_s * _anim.get_animation(CLIP).length)
	for i: int in range(_bones.size()):
		_set_leg(i)
	_begun = true


## Where paw `i` belongs now (skeleton space). Down, it stays on the spot of the underside where it was set, while the
## body walks over it and turns; up, it comes over and forward (-z) to its next spot.
func _paw_place(i: int, rest: Vector3) -> Vector3:
	var k: float = fposmod(time / tuning.wolf_cycle_s - PHASES[i], 1.0)
	var swing: float = 1.0 - tuning.wolf_duty
	var front: Vector3 = rest + Vector3(0.0, 0.0, -0.5 * tuning.wolf_stride)
	var frame: Transform3D = transform * _from_skeleton
	if k >= swing:
		if not _down[i]:
			# at the very start a paw may be found part of the way through its time on the ground
			var gone: float = 0.0 if _begun else (k - swing) / tuning.wolf_duty
			_pin[i] = frame * (front + Vector3(0.0, 0.0, gone * tuning.wolf_stride))
			_down[i] = true
		var at: Vector3 = frame.affine_inverse() * _pin[i]
		_lifted[i] = at
		return at
	_down[i] = false
	var from: Vector3 = _lifted[i] if _begun else rest + Vector3(0.0, 0.0, 0.5 * tuning.wolf_stride)
	var u: float = k / swing
	return from.lerp(front, smoothstep(0.0, 1.0, u)) + Vector3(0.0, sin(u * PI) * tuning.wolf_lift, 0.0)


func _set_leg(i: int) -> void:
	var upper: int = _bones[i][0]
	var lower: int = _bones[i][1]
	var end: int = _bones[i][2]
	var rest_a: Vector3 = skeleton.get_bone_global_rest(upper).origin
	var rest_b: Vector3 = skeleton.get_bone_global_rest(lower).origin
	var rest_c: Vector3 = skeleton.get_bone_global_rest(end).origin
	var at: Vector3 = _paw_place(i, rest_c)
	for bone: int in [upper, lower, end]:
		skeleton.reset_bone_pose(bone)
	var from: Vector3 = skeleton.get_bone_global_pose(upper).origin
	var first: float = rest_a.distance_to(rest_b)
	var second: float = rest_b.distance_to(rest_c)
	var way: Vector3 = at - from
	var far: float = clampf(way.length(), absf(first - second) + 0.001, first + second - 0.001)
	var dir: Vector3 = way.normalized()
	# the joint bends the way it bends at rest
	var line: Vector3 = (rest_c - rest_a).normalized()
	var bend: Vector3 = (rest_b - rest_a) - line * (rest_b - rest_a).dot(line)
	bend = (bend - dir * bend.dot(dir)).normalized()
	var along: float = (first * first - second * second + far * far) / (2.0 * far)
	var joint: Vector3 = from + dir * along + bend * sqrt(maxf(first * first - along * along, 0.0))
	_aim(upper, lower, joint)
	_aim(lower, end, from + dir * far)
	_turn(end, skeleton.get_bone_global_rest(end).basis)


## Turns `bone` so that its child `tip` comes to lie toward `to` (skeleton space).
func _aim(bone: int, tip: int, to: Vector3) -> void:
	var from: Vector3 = skeleton.get_bone_global_pose(bone).origin
	var now: Vector3 = (skeleton.get_bone_global_pose(tip).origin - from).normalized()
	var turn: Quaternion = Quaternion(now, (to - from).normalized())
	_turn(bone, Basis(turn) * skeleton.get_bone_global_pose(bone).basis.orthonormalized())


func _turn(bone: int, global: Basis) -> void:
	var parent: Basis = skeleton.get_bone_global_pose(skeleton.get_bone_parent(bone)).basis.orthonormalized()
	skeleton.set_bone_pose_rotation(bone, (parent.inverse() * global).orthonormalized().get_rotation_quaternion())
