class_name GreyWolf
extends Node3D
## The grey wolf of the haunting (game-design.md 8.7, art-direction.md 6): the timber wolf's mesh and clips with no body to
## hit and no brain, made bigger than a wolf, heavy in the shoulder, its head carried low. It forms out of the mist, stands side
## on, turns its head to the player, its eyes catch the light, and it goes by turning away and sinking into the mist. MicletDirector moves it and calls pose().

const SCENE: String = "res://scenes/props/creatures/en_wolf.tscn"
const HEAD_BONES: Dictionary[StringName, float] = {&"Neck1": 0.2, &"Neck3": 0.3, &"Head": 0.5}   # share of the head's turn
const HUMP_BONE: StringName = &"Torso2"      # scaled up; the legs and neck under it are scaled back
const HUMP_HELD: Array[StringName] = [&"FrontShoulder.L", &"FrontShoulder.R"]
const NECK_BONE: StringName = &"Neck1"
const CLIP_STAND: StringName = &"Idle"
const CLIP_WALK: StringName = &"Walk"

var tuning: MicletTuning
var noticed: bool = false
var head_yaw: float = 0.0               # radians from the body's heading
var breaths: int = 0

var _model: Node3D
var _anim: AnimationPlayer
var _skeleton: Skeleton3D
var _meshes: Array[GeometryInstance3D] = []
var _eyes: Array[MeshInstance3D] = []
var _eye_local: Array[Vector3] = []     # in the head bone's space
var _head: int = -1
var _glint: StandardMaterial3D
var _shape: StandardMaterial3D
var _breath: CPUParticles3D
var _leave_s: float = -1.0
var _age_s: float = 0.0
var _away_yaw: float = 0.0
var _clip: StringName = &""


static func make(p_tuning: MicletTuning) -> GreyWolf:
	var w: GreyWolf = GreyWolf.new()
	w.name = "GreyWolf"
	w.tuning = p_tuning
	w._build()
	return w


func _build() -> void:
	_model = (load(SCENE) as PackedScene).instantiate() as Node3D
	add_child(_model)
	_shape = StandardMaterial3D.new()
	_shape.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED         # no moon, lamp or lantern models it
	_shape.disable_fog = true           # the fog would wash it into the mist behind: its tone follows the distance instead
	_shape.albedo_color = tuning.body_color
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


func is_leaving() -> bool:
	return _leave_s >= 0.0


func left_s() -> float:
	return maxf(_leave_s, 0.0)


## It turns its head to the player and lets out one breath.
func notice() -> void:
	if noticed or is_leaving():
		return
	noticed = true
	_puff()


func leave(away_yaw: float) -> void:
	if is_leaving():
		return
	_leave_s = 0.0
	_away_yaw = away_yaw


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
		_leave_s += delta
		rotation.y = rotate_toward(rotation.y, _away_yaw, PI / maxf(tuning.turn_s, 0.01) * delta)
	_play(CLIP_WALK if left_s() > tuning.turn_s else CLIP_STAND)
	_anim.advance(delta)
	var to: Vector3 = view.eye.origin - global_position
	var to_player: float = wrapf(atan2(-to.x, -to.z) - rotation.y, -PI, PI)
	var limit: float = deg_to_rad(tuning.head_turn_deg)
	var want: float = clampf(to_player, -limit, limit) if noticed and not is_leaving() else 0.0
	head_yaw = move_toward(head_yaw, want, deg_to_rad(tuning.head_turn_speed_deg) * delta)
	_carry_low()
	_turn_head()
	var fade: float = faded()
	for m: GeometryInstance3D in _meshes:
		m.transparency = fade
	_model.position.y = -tuning.sink_m * fade
	_place_eyes(view, absf(wrapf(to_player - head_yaw, -PI, PI)), fade)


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
	for bone_name: StringName in HEAD_BONES:
		var bone: int = _skeleton.find_bone(bone_name)
		if bone < 0 or is_zero_approx(head_yaw):
			continue
		_tip(bone, up, head_yaw * HEAD_BONES[bone_name])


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


## One short breath cloud at the muzzle.
func _puff() -> void:
	breaths += 1
	_breath = CPUParticles3D.new()
	_breath.one_shot = true
	_breath.emitting = false
	_breath.amount = 22
	_breath.lifetime = 2.0
	_breath.explosiveness = 0.55
	_breath.local_coords = false
	_breath.direction = Vector3(0.0, 0.25, -1.0)
	_breath.spread = 22.0
	_breath.initial_velocity_min = 0.15
	_breath.initial_velocity_max = 0.45
	_breath.damping_min = 0.2
	_breath.damping_max = 0.35
	_breath.gravity = Vector3(0.0, 0.08, 0.0)
	_breath.scale_amount_min = 0.8
	_breath.scale_amount_max = 1.5
	var grow: Curve = Curve.new()
	grow.add_point(Vector2(0.0, 0.3))
	grow.add_point(Vector2(1.0, 1.0))
	_breath.scale_amount_curve = grow
	var fade: Gradient = Gradient.new()
	fade.set_color(0, Color(1.0, 1.0, 1.0, 0.9))
	fade.set_color(1, Color(1.0, 1.0, 1.0, 0.0))
	_breath.color_ramp = fade
	var quad: QuadMesh = QuadMesh.new()
	quad.size = Vector2(0.42, 0.42)
	var soft: GradientTexture2D = GradientTexture2D.new()
	var dot: Gradient = Gradient.new()
	dot.set_color(0, Color(1.0, 1.0, 1.0, 1.0))
	dot.set_color(1, Color(1.0, 1.0, 1.0, 0.0))
	soft.gradient = dot
	soft.fill = GradientTexture2D.FILL_RADIAL
	soft.fill_from = Vector2(0.5, 0.5)
	soft.fill_to = Vector2(0.5, 0.0)
	soft.width = 32
	soft.height = 32
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.billboard_keep_scale = true
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = soft
	mat.disable_fog = true
	mat.albedo_color = Color(0.42, 0.42, 0.42, 0.4)
	quad.material = mat
	_breath.mesh = quad
	_breath.position = _eyes[0].position.lerp(_eyes[1].position, 0.5) + Vector3(0.0, -0.12, -0.3).rotated(Vector3.UP, head_yaw)
	add_child(_breath)
	_breath.emitting = true
