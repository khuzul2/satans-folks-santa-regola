class_name GreyWolf
extends Node3D
## The grey wolf of the haunting (game-design.md 8.7, art-direction.md 6): a mesh and clips named in MicletTuning (today
## the timber wolf's) with no body to hit and no brain, made bigger than a wolf, heavy in the shoulder, its head carried
## low. It forms out of the mist, stands side on, turns its head to the player, its eyes catch the light, and it goes by
## turning away and sinking into the mist. MicletDirector moves it and calls pose().

const BODY_SHADER: Shader = preload("res://src/fauna/grey_wolf_body.gdshader")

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
var _glint_t: float = -1.0             # seconds since the eyes caught the light; -1: not facing
var _clip: StringName = &""


static func make(p_tuning: MicletTuning) -> GreyWolf:
	var w: GreyWolf = GreyWolf.new()
	w.name = "GreyWolf"
	w.tuning = p_tuning
	w._build()
	return w


func _build() -> void:
	_model = tuning.body_scene.instantiate() as Node3D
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
	_head = _skeleton.find_bone(tuning.bone_head)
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
	_play(tuning.clip_stand)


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
	_glint_t = -1.0
	visible = true
	_anim.stop()
	_play(tuning.clip_stand)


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
	_play(tuning.clip_step if left_s() > 0.05 else tuning.clip_stand)     # the feet step round as it turns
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
	_place_eyes(delta, view, absf(wrapf(to_player - head_yaw - _fore_lead - _head_lead, -PI, PI)), fade)


func _play(clip: StringName) -> void:
	if clip == _clip:
		return
	_clip = clip
	var animation: Animation = _anim.get_animation(clip)
	animation.loop_mode = Animation.LOOP_LINEAR
	_anim.play(clip, 0.25)


## Over the clip's pose: the fore body heavier, the neck down, the face still level. Either is off when the body needs none.
func _carry_low() -> void:
	var hump: int = _skeleton.find_bone(tuning.bone_hump)
	if hump >= 0 and not is_equal_approx(tuning.hump_scale, 1.0):
		_skeleton.set_bone_pose_scale(hump, Vector3.ONE * tuning.hump_scale)
		for bone_name: StringName in tuning.bones_hump_held:
			var held: int = _skeleton.find_bone(bone_name)
			if held >= 0:
				_skeleton.set_bone_pose_scale(held, Vector3.ONE / tuning.hump_scale)
	var neck: int = _skeleton.find_bone(tuning.bone_neck)
	if neck < 0 or is_zero_approx(tuning.head_low_deg):
		return
	var right: Vector3 = (_relative(_skeleton).basis.inverse() * Vector3.RIGHT).normalized()
	_tip(neck, right, -deg_to_rad(tuning.head_low_deg))
	_tip(_head, right, deg_to_rad(tuning.head_low_deg) * 0.7)


## Turns `bone` by `angle` about `axis` (both in the skeleton's space).
func _tip(bone: int, axis: Vector3, angle: float) -> void:
	var turned: Basis = Basis(axis, angle) * _skeleton.get_bone_global_pose(bone).basis.orthonormalized()
	var above: int = _skeleton.get_bone_parent(bone)
	var parent: Basis = _skeleton.get_bone_global_pose(above).basis.orthonormalized() if above >= 0 else Basis.IDENTITY
	_skeleton.set_bone_pose_rotation(bone, (parent.inverse() * turned).orthonormalized().get_rotation_quaternion())


func _turn_head() -> void:
	var up: Vector3 = (_relative(_skeleton).basis.inverse() * Vector3.UP).normalized()
	if not is_zero_approx(_fore_lead):
		for bone_name: StringName in tuning.bones_fore:
			var fore: int = _skeleton.find_bone(bone_name)
			if fore >= 0:
				_tip(fore, up, _fore_lead / tuning.bones_fore.size())
		_step_round(up)
	var yaw: float = head_yaw + _head_lead
	for bone_name: StringName in tuning.head_turn_bones:
		var bone: int = _skeleton.find_bone(bone_name)
		if bone < 0 or is_zero_approx(yaw):
			continue
		_tip(bone, up, yaw * tuning.head_turn_bones[bone_name])


## The front paws go where the shoulders have gone: turned about the upright through the torso.
func _step_round(up: Vector3) -> void:
	if tuning.bones_fore_paws.is_empty() or tuning.bones_fore.is_empty():
		return
	var pivot: Vector3 = _skeleton.get_bone_global_pose(_skeleton.find_bone(tuning.bones_fore[0])).origin
	var turn: Basis = Basis(up, _fore_lead)
	var about: Transform3D = Transform3D(turn, pivot - turn * pivot)
	for bone_name: StringName in tuning.bones_fore_paws:
		var bone: int = _skeleton.find_bone(bone_name)
		if bone < 0:
			continue
		var parent: int = _skeleton.get_bone_parent(bone)
		var base: Transform3D = _skeleton.get_bone_global_pose(parent) if parent >= 0 else Transform3D.IDENTITY
		_skeleton.set_bone_pose(bone, base.affine_inverse() * (about * _skeleton.get_bone_global_pose(bone)))


## The eyes ride the head bone. They catch the light once as the head comes round to the player, a short faint glint,
## brighter when a light is up.
func _place_eyes(delta: float, view: MicletView, off_rad: float, fade: float) -> void:
	var face: float = 1.0 - smoothstep(deg_to_rad(tuning.glint_full_deg), deg_to_rad(tuning.glint_gone_deg), off_rad)
	if not noticed or face <= 0.0:
		_glint_t = -1.0
	else:
		_glint_t = 0.0 if _glint_t < 0.0 else _glint_t + delta
	var pulse: float = 0.0
	if _glint_t >= 0.0:
		pulse = smoothstep(0.0, tuning.glint_rise_s, _glint_t) * (1.0 - smoothstep(tuning.glint_hold_s, tuning.glint_gone_s, _glint_t))
	var level: float = (tuning.glint_lit if view.lantern_lit else tuning.glint_dim) * face * pulse * (1.0 - fade)
	_glint.albedo_color = Color(tuning.glint_color, level)
	var head: Transform3D = _relative(_skeleton) * _skeleton.get_bone_global_pose(_head)
	var metres_per_px: float = 2.0 * view.tan_v * view.eye.origin.distance_to(global_position) / maxf(view.screen_h_px, 1.0)
	var radius: float = metres_per_px * tuning.glint_px * 0.5
	for i: int in range(_eyes.size()):
		var at: Vector3 = head * _eye_local[i] + Vector3(0.0, _model.position.y, 0.0)
		# drawn a touch proud of the skull, or the head hides half of each
		at += (global_transform.affine_inverse() * view.eye.origin - at).normalized() * (radius + 0.02)
		_eyes[i].position = at
		_eyes[i].scale = Vector3.ONE * radius
		_eyes[i].visible = level > 0.01
