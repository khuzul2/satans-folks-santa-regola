class_name GreyWolf
extends Node3D
## The grey wolf of the haunting (game-design.md 8.7, art-direction.md 6): the timber wolf's mesh and clips with no body to
## hit and no brain, made bigger than a wolf, heavy in the shoulder, its head carried low. It forms out of the mist, stands side
## on, turns its head to the player, its eyes catch the light, and it goes by turning away and sinking into the mist. MicletDirector moves it and calls pose().

const SCENE: PackedScene = preload("res://scenes/props/creatures/en_wolf.tscn")
const BODY_SHADER: Shader = preload("res://src/fauna/grey_wolf_body.gdshader")
const HEAD_BONES: Dictionary[StringName, float] = {&"Neck1": 0.2, &"Neck3": 0.3, &"Head": 0.5}   # share of the head's turn
const HUMP_BONE: StringName = &"Torso2"      # scaled up; the legs and neck under it are scaled back
const HUMP_HELD: Array[StringName] = [&"FrontShoulder.L", &"FrontShoulder.R"]
const NECK_BONE: StringName = &"Neck1"
const FORE_BONES: Array[StringName] = [&"Torso", &"Torso2"]     # what swings round before the hips
const FORE_PAWS: Array[StringName] = [&"IKFrontLeg.L", &"IKFrontLeg.R"]   # hang off the root: carried round too
const CLIP_STAND: StringName = &"Idle"
const CLIP_WALK: StringName = &"Walk"

static var _kept: Array[Material] = []     # held so their generated shader stays: a new one costs milliseconds

var tuning: MicletTuning
var noticed: bool = false
var head_yaw: float = 0.0               # radians from the body's heading

var _model: Node3D
var _anim: AnimationPlayer
var _skeleton: Skeleton3D
var _meshes: Array[GeometryInstance3D] = []
var _eyes: Array[MeshInstance3D] = []
var _eye_local: Array[Vector3] = []     # in the head bone's space
var _head: int = -1
var _glint: StandardMaterial3D
var _shape: ShaderMaterial
var _leave_s: float = -1.0
var _age_s: float = 0.0
var _from_yaw: float = 0.0
var _turn_rad: float = 0.0             # from the heading it left to the way out
var _fore_lead: float = 0.0            # how far the shoulders are ahead of the hips
var _head_lead: float = 0.0            # how far the head is ahead of the shoulders
var _look_from: float = 0.0            # the head's turn to the player when it chose to go
var _pace: float = 1.0
var _clip: StringName = &""


static func make(p_tuning: MicletTuning) -> GreyWolf:
	var w: GreyWolf = GreyWolf.new()
	w.name = "GreyWolf"
	w.tuning = p_tuning
	w._build()
	return w


func _build() -> void:
	_model = SCENE.instantiate() as Node3D
	add_child(_model)
	_shape = ShaderMaterial.new()       # no moon, lamp, lantern or fog models it
	_shape.shader = BODY_SHADER
	_shape.set_shader_parameter(&"body_color", tuning.body_color)
	for n: Node in _model.find_children("*", "GeometryInstance3D", true, false):
		var mesh: GeometryInstance3D = n as GeometryInstance3D
		mesh.material_override = _shape
		_meshes.append(mesh)
	_anim = _model.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
	_anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	_skeleton = _model.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	_head = _skeleton.find_bone("Head")
	_glint = StandardMaterial3D.new()
	_glint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_glint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_glint.disable_fog = true           # a point of light carries through the mist the body is lost in
	_glint.albedo_color = Color(tuning.glint_color, 0.0)
	if _kept.is_empty():
		_kept.append(_glint)
	var ball: SphereMesh = SphereMesh.new()
	ball.radius = 1.0
	ball.height = 2.0
	ball.radial_segments = 8
	ball.rings = 4
	ball.material = _glint
	var to_skeleton: Transform3D = _relative(_skeleton).affine_inverse()
	for side: float in [-1.0, 1.0]:
		var eye: MeshInstance3D = MeshInstance3D.new()
		eye.mesh = ball
		eye.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		eye.visible = false
		add_child(eye)
		_eyes.append(eye)
		var at: Vector3 = tuning.eye_offset * Vector3(side, 1.0, 1.0)
		_eye_local.append(_skeleton.get_bone_global_rest(_head).affine_inverse() * (to_skeleton * at))
	_model.scale = Vector3.ONE * tuning.body_scale
	_play(CLIP_STAND)


func _relative(node: Node3D) -> Transform3D:
	var t: Transform3D = Transform3D.IDENTITY
	var current: Node3D = node
	while current != null and current != self:
		t = current.transform * t
		current = current.get_parent() as Node3D
	return t


## As new, for the next sighting: the director keeps one body and stands it again (building one costs milliseconds).
func reset() -> void:
	noticed = false
	head_yaw = 0.0
	_leave_s = -1.0
	_age_s = 0.0
	_fore_lead = 0.0
	_head_lead = 0.0
	_pace = 1.0
	_clip = &""
	visible = true
	_anim.stop()
	_play(CLIP_STAND)


func is_leaving() -> bool:
	return _leave_s >= 0.0


func left_s() -> float:
	return maxf(_leave_s, 0.0)


## It turns its head to the player.
func notice() -> void:
	if noticed or is_leaving():
		return
	noticed = true


## It goes, turning to `away_yaw`: the head first, then the shoulders, then the hips. `pace` above 1 hurries it.
func leave(away_yaw: float, pace: float = 1.0) -> void:
	if is_leaving():
		return
	_leave_s = 0.0
	_pace = pace
	_from_yaw = rotation.y
	_turn_rad = wrapf(away_yaw - rotation.y, -PI, PI)
	_look_from = head_yaw


## How far the head, the shoulders and the hips have come round (radians from where they stood).
func turned() -> Vector3:
	var hips: float = wrapf(rotation.y - _from_yaw, -PI, PI) if is_leaving() else 0.0
	return Vector3(hips + _fore_lead + _head_lead, hips + _fore_lead, hips)


## 0 solid, 1 not there: still forming in the mist, or gone into it.
func faded() -> float:
	var forming: float = 1.0 - smoothstep(0.0, 1.0, (_age_s - tuning.emerge_delay_s) / maxf(tuning.emerge_s, 0.01))
	return maxf(forming, smoothstep(0.0, 1.0, (left_s() - tuning.turn_s) / maxf(tuning.fade_s, 0.01)))


func glint_level() -> float:
	return _glint.albedo_color.a if not _eyes.is_empty() and _eyes[0].visible else 0.0


## Advances the clip, the head, the fade and the eyes by `delta`.
func pose(delta: float, view: MicletView) -> void:
	_age_s += delta
	if _leave_s >= 0.0:
		_leave_s += delta * _pace
		var u: float = clampf(_leave_s / maxf(tuning.turn_s, 0.01), 0.0, 1.0)
		var head: float = smoothstep(0.0, 0.5, u)
		var fore: float = smoothstep(0.15, 0.75, u)
		var hips: float = smoothstep(0.35, 1.0, u)
		rotation.y = _from_yaw + _turn_rad * hips
		_fore_lead = _turn_rad * (fore - hips)
		_head_lead = _turn_rad * (head - fore)
		head_yaw = _look_from * (1.0 - head)
	_play(CLIP_WALK if left_s() > 0.05 else CLIP_STAND)         # the feet step round as it turns
	_anim.advance(delta)
	var to: Vector3 = view.eye.origin - global_position
	var to_player: float = wrapf(atan2(-to.x, -to.z) - rotation.y, -PI, PI)
	var limit: float = deg_to_rad(tuning.head_turn_deg)
	if not is_leaving():
		var want: float = clampf(to_player, -limit, limit) if noticed else 0.0
		head_yaw = move_toward(head_yaw, want, deg_to_rad(tuning.head_turn_speed_deg) * delta)
	_carry_low()
	_turn_head()
	var fade: float = faded()
	_shape.set_shader_parameter(&"fade", fade)
	_model.position.y = -tuning.sink_m * fade
	_place_eyes(view, absf(wrapf(to_player - head_yaw - _fore_lead - _head_lead, -PI, PI)), fade)


func _play(clip: StringName) -> void:
	if clip == _clip:
		return
	_clip = clip
	var animation: Animation = _anim.get_animation(clip)
	animation.loop_mode = Animation.LOOP_LINEAR
	_anim.play(clip, 0.25)


## Over the clip's pose: the fore body heavier, the neck down, the face still level.
func _carry_low() -> void:
	var hump: int = _skeleton.find_bone(HUMP_BONE)
	_skeleton.set_bone_pose_scale(hump, Vector3.ONE * tuning.hump_scale)
	for bone_name: StringName in HUMP_HELD:
		_skeleton.set_bone_pose_scale(_skeleton.find_bone(bone_name), Vector3.ONE / tuning.hump_scale)
	var right: Vector3 = (_relative(_skeleton).basis.inverse() * Vector3.RIGHT).normalized()
	_tip(_skeleton.find_bone(NECK_BONE), right, -deg_to_rad(tuning.head_low_deg))
	_tip(_head, right, deg_to_rad(tuning.head_low_deg) * 0.7)


## Turns `bone` by `angle` about `axis` (both in the skeleton's space).
func _tip(bone: int, axis: Vector3, angle: float) -> void:
	var turned: Basis = Basis(axis, angle) * _skeleton.get_bone_global_pose(bone).basis.orthonormalized()
	var parent: Basis = _skeleton.get_bone_global_pose(_skeleton.get_bone_parent(bone)).basis.orthonormalized()
	_skeleton.set_bone_pose_rotation(bone, (parent.inverse() * turned).orthonormalized().get_rotation_quaternion())


func _turn_head() -> void:
	var up: Vector3 = (_relative(_skeleton).basis.inverse() * Vector3.UP).normalized()
	if not is_zero_approx(_fore_lead):
		for bone_name: StringName in FORE_BONES:
			_tip(_skeleton.find_bone(bone_name), up, _fore_lead / FORE_BONES.size())
		_step_round(up)
	var yaw: float = head_yaw + _head_lead
	for bone_name: StringName in HEAD_BONES:
		var bone: int = _skeleton.find_bone(bone_name)
		if bone < 0 or is_zero_approx(yaw):
			continue
		_tip(bone, up, yaw * HEAD_BONES[bone_name])


## The front paws go where the shoulders have gone: turned about the upright through the torso.
func _step_round(up: Vector3) -> void:
	var pivot: Vector3 = _skeleton.get_bone_global_pose(_skeleton.find_bone(FORE_BONES[0])).origin
	var turn: Basis = Basis(up, _fore_lead)
	var about: Transform3D = Transform3D(turn, pivot - turn * pivot)
	for bone_name: StringName in FORE_PAWS:
		var bone: int = _skeleton.find_bone(bone_name)
		var parent: int = _skeleton.get_bone_parent(bone)
		var base: Transform3D = _skeleton.get_bone_global_pose(parent) if parent >= 0 else Transform3D.IDENTITY
		_skeleton.set_bone_pose(bone, base.affine_inverse() * (about * _skeleton.get_bone_global_pose(bone)))


## The eyes ride the head bone. They show only while the head looks at the player, brighter when a light is up.
func _place_eyes(view: MicletView, off_rad: float, fade: float) -> void:
	var face: float = 1.0 - smoothstep(deg_to_rad(tuning.glint_full_deg), deg_to_rad(tuning.glint_gone_deg), off_rad)
	var level: float = (tuning.glint_lit if view.lantern_lit else tuning.glint_dim) * face * (1.0 - fade) if noticed else 0.0
	_glint.albedo_color = Color(tuning.glint_color, level)
	var head: Transform3D = _relative(_skeleton) * _skeleton.get_bone_global_pose(_head)
	var metres_per_px: float = 2.0 * view.tan_v * view.eye.origin.distance_to(global_position) / maxf(view.screen_h_px, 1.0)
	var radius: float = maxf(tuning.glint_radius_m, metres_per_px * tuning.glint_min_px * 0.5)
	for i: int in range(_eyes.size()):
		var at: Vector3 = head * _eye_local[i] + Vector3(0.0, _model.position.y, 0.0)
		# drawn a touch proud of the skull, or the head hides half of each
		at += (global_transform.affine_inverse() * view.eye.origin - at).normalized() * (radius + 0.02)
		_eyes[i].position = at
		_eyes[i].scale = Vector3.ONE * radius
		_eyes[i].visible = level > 0.01
