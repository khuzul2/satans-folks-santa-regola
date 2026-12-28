class_name ClothSway
extends Node
## Cloaks, shawls, veils, braids and long gowns with the blend shapes sway_back, sway_fore, sway_left and sway_right: a damped
## pendulum drives the four, so that the cloth trails when the body walks, swings on when it stops, lags when it turns or strikes
## and moves in the wind where there is no building around. The swing is kept in world space and turned into the body's own frame
## (+Z ahead, +X its left, in skeleton space). Looks only. A child of the actor, made only for such a body. It reads on
## `skeleton_updated`, as SkirtBend does; once the body wears a mesh without the shapes it stops for good.

const NODE_NAME: StringName = &"ClothSway"
const NAMES: Array[StringName] = [&"sway_back", &"sway_fore", &"sway_left", &"sway_right"]
const PHASES: int = 4                      # bodies farther off are read on different frames
const LEAST: float = 0.02                  # a weight under this is off
const STEP: float = 0.005                  # a smaller change is not sent to the renderer
const SUBSTEP_S: float = 1.0 / 60.0        # the longest step of the pendulum
const MOST_LEAN: float = 1.5               # of the pendulum itself; what is shown is eased to under 1 already
const FLAT: float = 0.1                    # a left axis flatter than this (squared) says nothing of where the body faces
const TIME_WRAP_S: float = TAU * 100.0     # the breeze's clock: its rates are whole hundredths, so it wraps without a step

static var _made: int = 0

var tuning: ClothSwayTuning
var _host: Node3D
var _body: MeshInstance3D
var _skeleton: Skeleton3D
var _mesh: Mesh                            # the one whose shape indices `_shapes` holds
var _shapes: PackedInt32Array = [-1, -1, -1, -1]
var _sent: PackedFloat32Array = [0.0, 0.0, 0.0, 0.0]
var _want: PackedFloat32Array = [0.0, 0.0, 0.0, 0.0]
var _pelvis: int = -1
var _chest: int = -1
var _pelvis_rest: Basis                    # inverted
var _chest_rest: Basis                     # inverted
var _swing: Vector2 = Vector2.ZERO         # world x and z, in weights
var _speed: Vector2 = Vector2.ZERO
var _velocity: Vector2 = Vector2.ZERO      # of the anchor, smoothed
var _anchor: Vector3
var _left: Vector2 = Vector2.RIGHT         # the body's left, flat in world space (x, z)
var _fade: float = 1.0                     # 0 lying, 1 upright
var _near: float = 1.0                     # 0 beyond the last ring
var _open: float = 1.0                     # 0 in a building: no wind
var _under_roof: bool = false
var _roof_wait_s: float = 0.0
var _fresh: bool = true                    # the next update puts it at rest
var _moving: bool = false                  # `_velocity` is known: a change of it throws the cloth
var _time: float = 0.0
var _elapsed: float = 0.0                  # since the last update
var _frame: int = 0                        # of the last update
var _phase: int = 0


## Null for a body whose mesh lacks any of the four shapes: it costs nothing.
static func mount(host: Node3D, model: Node) -> ClothSway:
	if model == null:
		return null
	for node: Node in model.find_children("*", "MeshInstance3D", true, false):
		var body: MeshInstance3D = node as MeshInstance3D
		if body.skin == null or body.find_blend_shape_by_name(NAMES[0]) < 0:
			continue
		var skeleton: Skeleton3D = body.get_node_or_null(body.skeleton) as Skeleton3D
		if skeleton == null:
			continue
		var out: ClothSway = ClothSway.new()
		if out._bind(host, body, skeleton):
			host.add_child(out)
			return out
		out.free()
	return null


func _bind(host: Node3D, body: MeshInstance3D, skeleton: Skeleton3D) -> bool:
	_pelvis = skeleton.find_bone("pelvis")
	_chest = skeleton.find_bone("spine_03")
	_host = host
	_body = body
	if _pelvis < 0 or _chest < 0 or not _take_mesh():
		return false
	name = NODE_NAME
	tuning = ClothSwayTuning.load_default()
	_skeleton = skeleton
	_pelvis_rest = skeleton.get_bone_global_rest(_pelvis).basis.orthonormalized().transposed()
	_chest_rest = skeleton.get_bone_global_rest(_chest).basis.orthonormalized().transposed()
	_phase = _made % PHASES
	_time = fposmod(float(_made) * 7.31, TIME_WRAP_S)     # no two breezes in step
	_made += 1
	skeleton.skeleton_updated.connect(_on_skeleton_updated)
	return true


## True once the body wears a mesh without the shapes (or is gone): nothing is read or written any more.
func is_stopped() -> bool:
	return _skeleton == null


func _process(delta: float) -> void:
	_elapsed += delta


func _on_skeleton_updated() -> void:
	var frame: int = Engine.get_process_frames()
	var since: int = frame - _frame
	if not _fresh and since <= 0:
		return
	if not is_instance_valid(_body):
		_stop()
		return
	if not _body.is_inside_tree() or not _body.is_visible_in_tree():
		return
	var every: int = 1
	var camera: Camera3D = _body.get_viewport().get_camera_3d()
	if camera != null:
		every = frames_between(camera.global_position.distance_to(_host.global_position))
		if every == 0:
			fade_out(_elapsed)
			_elapsed = 0.0
			_frame = frame
			return
	# on its own frame of every `every`; a skeleton posed only now and then does not wait for it
	if not _fresh and (since < every or (since == every and (frame + _phase) % every != 0)):
		return
	_frame = frame
	var controller: WorldEnvironmentController = WorldEnvironmentController.current()
	step(_elapsed, controller.wind() if controller != null else Vector3.ZERO)
	_elapsed = 0.0


## Every how many frames a body `distance_m` from the camera is read; 0: not at all.
func frames_between(distance_m: float) -> int:
	if distance_m < tuning.full_under_m:
		return 1
	if distance_m < tuning.half_under_m:
		return 2
	return 4 if distance_m < tuning.quarter_under_m else 0


## Beyond the last ring, `delta` after the last time: the weights go to 0, and then nothing is done until the body is near again.
func fade_out(delta: float) -> void:
	if _skeleton == null or not _worn():
		return
	if _near <= 0.0:
		return
	_near = maxf(_near - delta / maxf(tuning.far_fade_s, 0.001), 0.0)
	_show()
	if _near <= 0.0:
		_fresh = true


## Moves the pendulum on by `delta` seconds in the world's `wind` and sets the weights.
func step(delta: float, wind: Vector3) -> void:
	if _skeleton == null or not _worn():
		return
	var to_world: Transform3D = _skeleton.global_transform
	var chest: Transform3D = _skeleton.get_bone_global_pose(_chest)
	var chest_turn: Basis = to_world.basis * (chest.basis * _chest_rest)
	var left: Vector3 = chest_turn.x
	var flat: Vector2 = Vector2(left.x, left.z)
	if flat.length_squared() > FLAT * left.length_squared():
		_left = flat.normalized()
	var up: float = minf(chest_turn.y.normalized().y,
			(to_world.basis * (_skeleton.get_bone_global_pose(_pelvis).basis * _pelvis_rest)).y.normalized().y)
	_fade = clampf((up - tuning.lying_dot) / (tuning.upright_dot - tuning.lying_dot), 0.0, 1.0)
	var anchor: Vector3 = to_world * chest.origin
	anchor.x += _left.y * tuning.behind_m          # behind: the body faces (-left.z, left.x)
	anchor.z -= _left.x * tuning.behind_m
	_near = 1.0
	if _fresh or delta > tuning.gap_s or anchor.distance_squared_to(_anchor) > tuning.teleport_m * tuning.teleport_m:
		_rest(anchor)
		return
	if delta <= 0.0:
		return
	var moved: Vector2 = Vector2(anchor.x - _anchor.x, anchor.z - _anchor.z)
	_anchor = anchor
	var velocity: Vector2 = (moved / delta).limit_length(tuning.most_speed_mps)
	var omega2: float = tuning.omega_rad_s * tuning.omega_rad_s
	if _moving:
		velocity = _velocity.lerp(velocity, 1.0 - exp(-delta / maxf(tuning.velocity_smooth_s, 0.001)))
		# the acceleration over the whole step: the same throw whatever the frame rate
		_speed -= (velocity - _velocity) * (omega2 * tuning.inertia)
	_moving = true
	_velocity = velocity
	_roof_wait_s -= delta
	if _roof_wait_s <= 0.0:
		_roof_wait_s = tuning.roof_check_s
		_under_roof = _in_a_building(anchor)
	_open = move_toward(_open, 0.0 if _under_roof else 1.0, delta / maxf(tuning.roof_fade_s, 0.001))
	_time = fposmod(_time + delta, TIME_WRAP_S)
	var air: Vector2 = Vector2(wind.x, wind.z) * _open
	var lean: Vector2 = (air * tuning.wind_share - velocity) * tuning.drag_per_mps
	if air != Vector2.ZERO:
		var gust: float = 0.6 * sin(_time * 1.31) + 0.4 * sin(_time * 2.77)
		var across: float = 0.6 * sin(_time * 1.93) + 0.4 * sin(_time * 0.71)
		lean += (air * gust + air.orthogonal() * across) * tuning.breeze_per_wind
	lean = lean.limit_length(MOST_LEAN)
	var steps: int = ceili(delta / SUBSTEP_S - 0.001)
	var h: float = delta / float(maxi(steps, 1))
	var damp: float = 2.0 * tuning.zeta * tuning.omega_rad_s
	for i: int in range(maxi(steps, 1)):
		_speed += ((lean - _swing) * omega2 - _speed * damp) * h
		_swing += _speed * h
	if _swing.length_squared() > MOST_LEAN * MOST_LEAN:
		var out: Vector2 = _swing.normalized()
		_swing = out * MOST_LEAN
		_speed -= out * maxf(_speed.dot(out), 0.0)
	if _fade <= 0.0:
		_swing = Vector2.ZERO
		_speed = Vector2.ZERO
	_show()


## At rest at `anchor`, with nothing known of how the body moves: no kick from a teleport or a long gap.
func _rest(anchor: Vector3) -> void:
	_fresh = false
	_moving = false
	_anchor = anchor
	_swing = Vector2.ZERO
	_speed = Vector2.ZERO
	_velocity = Vector2.ZERO
	_under_roof = _in_a_building(anchor)
	_roof_wait_s = tuning.roof_check_s * float(_phase + 1) / float(PHASES)
	_open = 0.0 if _under_roof else 1.0
	_show()


## Inside the walls of a building (InsideVolume, one per house): the wind does not get there.
func _in_a_building(point: Vector3) -> bool:
	if not _skeleton.is_inside_tree():
		return false
	for node: Node in _skeleton.get_tree().get_nodes_in_group(InsideVolume.GROUP):
		var volume: InsideVolume = node as InsideVolume
		if volume != null and volume.depth(point) > 0.0:
			return true
	return false


## The swing turned into the body's frame, eased to under 1, as four weights of which at most two are on.
func _show() -> void:
	var x: float = _swing.dot(_left)
	var z: float = _swing.y * _left.x - _swing.x * _left.y
	var share: float = _fade * _near
	var length: float = sqrt(x * x + z * z)
	var from: float = tuning.limit_from
	if length > from:
		share *= (from + (1.0 - from) * (1.0 - exp((from - length) / (1.0 - from)))) / length
	x *= share
	z *= share
	_want[0] = -z
	_want[1] = z
	_want[2] = x
	_want[3] = -x
	for j: int in range(4):
		var w: float = _want[j] if _want[j] >= LEAST else 0.0
		# going off is always sent, however small the step
		if absf(w - _sent[j]) > STEP or (w == 0.0 and _sent[j] != 0.0):
			_sent[j] = w
			_body.set_blend_shape_value(_shapes[j], w)


## False, and stopped, once the body is gone or wears a mesh without the shapes; a swapped mesh is taken over.
func _worn() -> bool:
	if is_instance_valid(_body) and (_body.mesh == _mesh or _take_mesh()):
		return true
	_stop()
	return false


## The shape indices of the mesh worn now (the light mesh may order them otherwise), with the weights carried over; false if it
## lacks any of them.
func _take_mesh() -> bool:
	_mesh = _body.mesh
	for j: int in range(4):
		_shapes[j] = _body.find_blend_shape_by_name(NAMES[j])
		if _shapes[j] < 0:
			return false
	for j: int in range(4):
		_body.set_blend_shape_value(_shapes[j], _sent[j])
	return true


func _stop() -> void:
	if is_instance_valid(_skeleton) and _skeleton.skeleton_updated.is_connected(_on_skeleton_updated):
		_skeleton.skeleton_updated.disconnect(_on_skeleton_updated)
	_skeleton = null
	set_process(false)
