class_name OwnBody
extends Node3D
## The player's own body: legs to see when looking down, and a shadow. A child of the Player, placed in the world (top_level) each drawn
## frame. Two copies of one body on two skeletons: `seen`, without a shadow and with head and arms shrunk away (the first-person arms are
## the arms), and `shade`, the light mesh, whole, that only throws the shadow. The pose is read from clips at the player's footsteps
## (HeadMotion.phase: one unit is one footfall, left at even numbers, right at odd), at the fraction between two physics ticks, so that a
## planted foot does not saw against the body that is drawn between them. Standing, the feet stay while the player turns, then step round.
## It is hidden whenever the camera is not simply the player's eye. Numbers: OwnBodyTuning.

const LAYER: int = 1 << 1                # render layer 2: `seen`
const SHADE_LAYER: int = 1 << 2          # render layer 3: `shade`
const HIDDEN_SCALE: float = 0.0001
const STILL_RAD: float = 0.002           # a view that turns less than this in a frame is still
const BONES: Array[String] = ["pelvis", "spine_01", "spine_02", "spine_03", "neck_01", "Head",
		"clavicle_l", "upperarm_l", "lowerarm_l", "hand_l", "clavicle_r", "upperarm_r", "lowerarm_r", "hand_r",
		"thigh_l", "calf_l", "foot_l", "ball_l", "thigh_r", "calf_r", "foot_r", "ball_r"]
const PELVIS: int = 0
const SPINE_1: int = 1
const SPINE_2: int = 2
const SPINE_3: int = 3
const NECK: int = 4
const HEAD: int = 5
const UPPERARM: Array[int] = [7, 11]     # left, right
const THIGH: Array[int] = [14, 18]
const SIDES: Array[StringName] = [&"l", &"r"]

enum C { IDLE, WALK, RUN, CROUCH_IDLE, CROUCH_WALK, AIR, COUNT }


## One clip as this body reads it.
class Clip extends RefCounted:
	var anim: Animation
	var rotations: PackedInt32Array = []       # a track per bone of BONES, -1 without one
	var pelvis: int = -1                       # position track
	var steps: bool = false                    # it walks: read at the footfalls
	# Shares of the clip at which a foot comes down, left and right in turn, the left one first (an even number, going up, the first in 0..1).
	var downs: PackedFloat32Array = [0.0, 0.5]
	# The same for the clip run backwards, where a foot comes down as it lifted off (going down).
	var ups: PackedFloat32Array = [0.25, -0.25]
	var step_m: float = 0.0                    # how far the planted foot goes back per step (model metres)
	var thigh_mean: Array[Quaternion] = [Quaternion.IDENTITY, Quaternion.IDENTITY]


var tuning: OwnBodyTuning
var player: Player
var seen: MeshInstance3D
var shade: MeshInstance3D
var skeleton: Skeleton3D                   # of `seen`
var shade_skeleton: Skeleton3D
var clips: Array[Clip] = []
var weights: PackedFloat32Array = []       # per C, followed
var hips_yaw: float = 0.0                  # where the hips face, world
var stepping: float = -1.0                 # 0..1 through a step round; -1: none
var body_scale: float = 1.0

var _bones: PackedInt32Array = []
var _rest_pos: PackedVector3Array = []
var _ankle_rest_y: float = 0.0
var _ball_rest_y: float = 0.0
var _up_of_pelvis: Vector3 = Vector3.UP    # the upright, as the thighs' parent has it at rest
var _step_from: float = 0.0
var _step_to: float = 0.0
var _still_s: float = 0.0                  # since the player last walked, stepped round or looked elsewhere
var _look: float = 0.0
var _aside: float = 0.0                    # how far the hips are turned off the view, toward where the legs go
var _swing: float = 0.0                    # what is missing from there to the way walked: the thighs swing that much aside
var _backwards: bool = false
var _idle_s: float = 0.0
var _air: float = 0.0
var _fresh: bool = true
var _pose: Array[Quaternion] = []
var _used: PackedFloat32Array = []


func setup(p_player: Player) -> void:
	player = p_player
	tuning = load(OwnBodyTuning.PATH) as OwnBodyTuning
	top_level = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	skeleton = _add_body(tuning.seen_scene)
	seen = _mesh_of(skeleton)
	shade_skeleton = _add_body(tuning.shade_scene)
	shade = _mesh_of(shade_skeleton)
	seen.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	seen.layers = LAYER
	shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	shade.layers = SHADE_LAYER
	for name_of: String in BONES:
		var bone: int = skeleton.find_bone(name_of)
		_bones.append(bone)
		_rest_pos.append(skeleton.get_bone_rest(bone).origin)
	for bone: int in [_bones[NECK], _bones[UPPERARM[0]], _bones[UPPERARM[1]]]:
		skeleton.set_bone_pose_scale(bone, Vector3.ONE * HIDDEN_SCALE)
	_pose.resize(BONES.size())
	_used.resize(C.COUNT)
	weights.resize(C.COUNT)
	_ankle_rest_y = skeleton.get_bone_global_rest(_bones[THIGH[0] + 2]).origin.y
	_ball_rest_y = skeleton.get_bone_global_rest(_bones[THIGH[0] + 3]).origin.y
	_up_of_pelvis = skeleton.get_bone_global_rest(_bones[PELVIS]).basis.get_rotation_quaternion().inverse() * Vector3.UP
	body_scale = player.tuning.eye_height_standing / (skeleton.get_bone_global_rest(_bones[HEAD]).origin.y + tuning.eye_above_head_m)
	_read_clips()
	SkirtBend.mount(self, skeleton.get_parent())


func _process(delta: float) -> void:
	tick(delta)


## One drawn frame.
func tick(delta: float) -> void:
	if player == null:
		return
	_light_masks()
	if is_hidden_now():
		visible = false
		_fresh = true
		return
	visible = true
	var drawn: Transform3D = player.get_global_transform_interpolated()
	var look: float = drawn.basis.get_euler().y
	var velocity: Vector3 = Vector3(player.velocity.x, 0.0, player.velocity.z)
	var speed: float = velocity.length()
	if _fresh:
		hips_yaw = look
		_look = look
		stepping = -1.0
		_still_s = 0.0
	_choose_way(delta, look, velocity, speed)
	_turn(delta, look, speed)
	_weigh(delta, speed)
	var motion: HeadMotion = player.head_motion
	var phase: float = lerpf(motion.phase_prev, motion.phase, clampf(Engine.get_physics_interpolation_fraction(), 0.0, 1.0))
	_idle_s += delta
	_read_pose(phase, speed)
	_write(skeleton)
	var lag: float = player.step_lag()
	var at: Vector3 = drawn.origin + Basis(Vector3.UP, hips_yaw - _aside) * Vector3(0.0, 0.0, tuning.back_m) + Vector3(0.0, lag, 0.0)
	var low: float = minf(_sole(0), _sole(1)) * body_scale
	at.y -= clampf(low, -tuning.ground_snap_m, tuning.ground_snap_m) * (1.0 - _air)
	global_transform = _root_at(hips_yaw, at)
	var eye_y: float = drawn.origin.y + player.eye_rest_y() + lag
	_keep_neck_back((tuning.back_m - tuning.neck_behind_m) / body_scale)
	_fit_under_eye((eye_y - at.y - tuning.neck_below_m) / body_scale)
	_step_feet(drawn.origin, at)
	_twist(angle_difference(hips_yaw, look))
	_bob(player.head.get_global_transform_interpolated().origin.y - drawn.origin.y - player.view_drop - player.eye_rest_y() - lag)
	_pose_shade()
	_fresh = false


## True while the camera is not simply the player's eye: down or dead, a tilted or sunken view, a mantle, a dark picture in a dream,
## or another camera looking.
func is_hidden_now() -> bool:
	return player.state_id == PlayerFsm.Id.DOWN or (player.wounds != null and player.wounds.dead) or player.view_drop != 0.0 \
			or player.view_roll != 0.0 or player.is_mantling() or player.held_still or not player.camera.current


## The ankle of side 0 (left) or 1 in the world.
func foot_world(side: int) -> Vector3:
	return skeleton.global_transform * _at(THIGH[side] + 2)


## How high the lower of ankle and ball of side `side` is over where it rests on the floor (world metres over the body's own floor).
func sole_world_y(side: int) -> float:
	return global_position.y + _sole(side) * body_scale


func bone_world(bone_name: String, of_shade: bool = false) -> Vector3:
	var s: Skeleton3D = shade_skeleton if of_shade else skeleton
	return s.global_transform * s.get_bone_global_pose(s.find_bone(bone_name)).origin


# --- setting up ----------------------------------------------------------------------------------

func _add_body(path: String) -> Skeleton3D:
	var model: Node = (load(path) as PackedScene).instantiate()
	add_child(model)
	for n: Node in model.find_children("*", "AnimationPlayer", true, false):
		n.free()
	return model.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D


func _mesh_of(s: Skeleton3D) -> MeshInstance3D:
	return s.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D


func _read_clips() -> void:
	var libraries: Array[AnimationLibrary] = []
	for path: String in tuning.libraries:
		libraries.append(load(path) as AnimationLibrary)
	var names: Array[StringName] = [tuning.idle, tuning.walk, tuning.run, tuning.crouch_idle, tuning.crouch_walk, tuning.air]
	for i: int in range(C.COUNT):
		var clip: Clip = Clip.new()
		for library: AnimationLibrary in libraries:
			if library.has_animation(names[i]):
				clip.anim = library.get_animation(names[i])
		var base: String = "Armature/Skeleton3D:"
		for b: String in BONES:
			clip.rotations.append(clip.anim.find_track(NodePath(base + b), Animation.TYPE_ROTATION_3D))
		clip.pelvis = clip.anim.find_track(NodePath(base + BONES[PELVIS]), Animation.TYPE_POSITION_3D)
		clips.append(clip)
	_hold_fingers()
	for i: int in [C.WALK, C.RUN, C.CROUCH_WALK]:
		_find_footfalls(clips[i])


## The bones no clip is asked for keep the idle clip's first pose (the shadow's fingers).
func _hold_fingers() -> void:
	var idle: Animation = clips[C.IDLE].anim
	for t: int in range(idle.get_track_count()):
		if idle.track_get_type(t) != Animation.TYPE_ROTATION_3D:
			continue
		var bone_name: String = idle.track_get_path(t).get_concatenated_subnames()
		for s: Skeleton3D in [skeleton, shade_skeleton]:
			var bone: int = s.find_bone(bone_name)
			if bone >= 0:
				s.set_bone_pose_rotation(bone, idle.rotation_track_interpolate(t, 0.0))


## Poses the clip through once and notes when each foot comes down, how far the planted one goes back, and the thighs' mean.
func _find_footfalls(clip: Clip) -> void:
	clip.steps = true
	var n: int = tuning.samples
	var feet: Array[PackedVector3Array] = [PackedVector3Array(), PackedVector3Array()]
	var soles: Array[PackedFloat32Array] = [PackedFloat32Array(), PackedFloat32Array()]
	var sums: Array[Vector4] = [Vector4.ZERO, Vector4.ZERO]
	var firsts: Array[Quaternion] = [Quaternion.IDENTITY, Quaternion.IDENTITY]
	for i: int in range(n):
		var t: float = clip.anim.length * float(i) / float(n)
		for k: int in range(BONES.size()):
			if clip.rotations[k] >= 0:
				skeleton.set_bone_pose_rotation(_bones[k], clip.anim.rotation_track_interpolate(clip.rotations[k], t))
		if clip.pelvis >= 0:
			skeleton.set_bone_pose_position(_bones[PELVIS], clip.anim.position_track_interpolate(clip.pelvis, t))
		for side: int in range(2):
			feet[side].append(_at(THIGH[side] + 2))
			soles[side].append(_sole(side))
			var q: Quaternion = skeleton.get_bone_pose_rotation(_bones[THIGH[side]])
			if i == 0:
				firsts[side] = q
			var v: Vector4 = Vector4(q.x, q.y, q.z, q.w)
			sums[side] += v if q.dot(firsts[side]) >= 0.0 else -v
	var plants: Array[Vector3] = []           # x the share a foot comes down at, y how long it stays, z which foot
	var back_sum: float = 0.0
	var back_share: float = 0.0
	for side: int in range(2):
		var m: Vector4 = sums[side].normalized()
		clip.thigh_mean[side] = Quaternion(m.x, m.y, m.z, m.w)
		for run: Vector2i in _planted(feet[side], soles[side]):
			back_sum -= feet[side][(run.x + run.y) % n].z - feet[side][run.x].z
			back_share += float(run.y) / float(n)
			plants.append(Vector3(float(run.x) / float(n), float(run.y) / float(n), float(side)))
	plants.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.x < b.x)
	# left and right take turns: of two plants of one foot in a row the shorter one goes
	var k_at: int = 0
	while plants.size() > 1 and k_at < plants.size():
		var next: int = (k_at + 1) % plants.size()
		if is_equal_approx(plants[k_at].z, plants[next].z):
			plants.remove_at(next if plants[next].y < plants[k_at].y else k_at)
			k_at = 0
		else:
			k_at += 1
	if plants.size() < 2:
		push_warning("own_body: no footfalls in %s" % clip.anim.resource_name)
		return
	if plants[0].z > 0.5:
		plants.append(plants[0] + Vector3(1.0, 0.0, 0.0))
		plants.remove_at(0)
	clip.downs = PackedFloat32Array()
	clip.ups = PackedFloat32Array()
	for plant: Vector3 in plants:
		clip.downs.append(plant.x)
	var most: float = 1.0 - tuning.toe_share       # the toe's last push, with the heel high, is no place to land on
	clip.ups.append(plants[0].x + plants[0].y * most)
	for k: int in range(plants.size() - 1, 0, -1):
		clip.ups.append(plants[k].x + plants[k].y * most - 1.0)
	clip.step_m = back_sum / maxf(back_share, 0.01) / float(plants.size())


## The times one foot stands: runs of samples (first, how many) in which its sole is near its floor and goes back under the body.
func _planted(foot: PackedVector3Array, sole: PackedFloat32Array) -> Array[Vector2i]:
	var n: int = sole.size()
	var low: float = INF
	for y: float in sole:
		low = minf(low, y)
	var stands: Array[bool] = []
	for i: int in range(n):
		stands.append(sole[i] - low <= tuning.contact_m and foot[(i + 1) % n].z < foot[i].z)
	var runs: Array[Vector2i] = []
	for i: int in range(n):
		if not stands[i] or stands[(i + n - 1) % n]:
			continue
		var count: int = 0
		while count < n and stands[(i + count) % n]:
			count += 1
		# the heel's touch and the toe's push are cut off: it is down where it is about as low as in the middle of its stand
		var heights: Array[float] = []
		for j: int in range(count):
			heights.append(sole[(i + j) % n])
		var kept: Array[float] = heights.duplicate()
		kept.sort()
		var level: float = kept[count / 2] + tuning.settle_m
		var from: int = 0
		var to: int = count
		while from < to and heights[from] > kept[0] + tuning.settle_m:
			from += 1
		while to > from and heights[to - 1] > level:
			to -= 1
		if to - from >= roundi(tuning.stand_share_min * float(n)):
			runs.append(Vector2i((i + from) % n, to - from))
	return runs


# --- a frame -------------------------------------------------------------------------------------

func _root_at(yaw: float, at: Vector3) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, yaw + PI).scaled(Vector3.ONE * body_scale), at)


## Sideways nobody walks 1.5 m a step: the hips turn toward the way walked, or, walking backwards, away from it, and the chest stays
## with the view.
func _choose_way(delta: float, look: float, velocity: Vector3, speed: float) -> void:
	var want: float = 0.0
	var way: float = 0.0
	if speed > tuning.move_from_m_s:
		way = angle_difference(look, atan2(-velocity.x, -velocity.z))
		if absf(way) > deg_to_rad(110.0):
			_backwards = true
		elif absf(way) < deg_to_rad(80.0):
			_backwards = false
		if _backwards:
			way -= signf(way) * PI
		var most: float = deg_to_rad(tuning.aside_deg)
		want = clampf(way, -most, most)
	var share: float = 1.0 if _fresh else 1.0 - exp(-delta / maxf(tuning.follow_s, 0.001))
	_aside = lerpf(_aside, want, share)
	_swing = lerpf(_swing, clampf(way - want, -PI * 0.25, PI * 0.25), share)


func _turn(delta: float, look: float, speed: float) -> void:
	var off: float = angle_difference(hips_yaw, look + _aside)
	if speed > tuning.move_from_m_s or _air > 0.5:
		stepping = -1.0
		_still_s = 0.0
		hips_yaw += signf(off) * minf(absf(off), deg_to_rad(tuning.moving_turn_deg_s) * delta)
		return
	_still_s = _still_s + delta if absf(angle_difference(_look, look)) < STILL_RAD else 0.0
	_look = look
	if stepping >= 0.0:
		stepping += delta / maxf(tuning.turn_s, 0.01)
		hips_yaw = lerp_angle(_step_from, _step_to, smoothstep(0.0, 1.0, minf(stepping, 1.0)))
		if stepping >= 1.0:
			stepping = -1.0
			_still_s = 0.0
	elif absf(off) > deg_to_rad(tuning.turn_deg) or (_still_s > tuning.settle_s and absf(off) > deg_to_rad(tuning.settle_deg)):
		stepping = 0.0
		_step_from = hips_yaw
		_step_to = hips_yaw + angle_difference(hips_yaw, look)
	var most: float = deg_to_rad(tuning.max_twist_deg)
	off = angle_difference(hips_yaw, look)
	if absf(off) > most:                         # turned faster than any step: the hips are dragged round
		hips_yaw = look - signf(off) * most
		stepping = -1.0


func _weigh(delta: float, speed: float) -> void:
	var t: PlayerTuning = player.tuning
	var crouch: float = clampf((t.eye_height_standing - player.eye_rest_y()) / (t.eye_height_standing - t.eye_height_crouched), 0.0, 1.0)
	var share: float = 1.0 if _fresh else 1.0 - exp(-delta / maxf(tuning.follow_s, 0.001))
	var in_air: bool = not player.is_on_floor() and player.time_since_grounded > t.bob_coyote_s
	_air = lerpf(_air, 1.0 if in_air else 0.0, share)
	var move: float = smoothstep(tuning.move_from_m_s, tuning.move_full_m_s, speed)
	var fast: float = clampf((speed - tuning.walk_only_m_s) / maxf(tuning.run_only_m_s - tuning.walk_only_m_s, 0.01), 0.0, 1.0)
	var want: PackedFloat32Array = [
		(1.0 - move) * (1.0 - crouch),
		move * (1.0 - fast) * (1.0 - crouch),
		move * fast * (1.0 - crouch),
		(1.0 - move) * crouch,
		move * crouch,
		0.0]
	for i: int in range(C.COUNT):
		var goal: float = _air if i == C.AIR else want[i] * (1.0 - _air)
		weights[i] = lerpf(weights[i], goal, share)


## The blend of the three heaviest clips at `phase` into `_pose` and the pelvis' place, at once in the skeleton.
func _read_pose(phase: float, speed: float) -> void:
	# what the fourth has is taken from all: a clip comes into the three and leaves them at nothing
	var most: PackedFloat32Array = weights.duplicate()
	most.sort()
	var cut: float = most[C.COUNT - 4]
	var total: float = 0.0
	for i: int in range(C.COUNT):
		_used[i] = maxf(weights[i] - cut, 0.0)
		total += _used[i]
	if total <= 0.0:
		_used[C.IDLE] = 1.0
		total = 1.0
	var sums: Array[Vector4] = []
	sums.resize(BONES.size())
	sums.fill(Vector4.ZERO)
	var pelvis: Vector3 = Vector3.ZERO
	var step: float = player.head_motion.step_length(speed)
	var aside: Quaternion = Quaternion(_up_of_pelvis, _swing)
	for i: int in range(C.COUNT):
		var w: float = _used[i] / total
		if w <= 0.0:
			continue
		var clip: Clip = clips[i]
		var t: float = fposmod(_idle_s, clip.anim.length)
		var stride: float = 1.0
		if i == C.AIR:
			t = tuning.air_at_s
		elif clip.steps:
			t = clip_share(i, phase, _backwards) * clip.anim.length
			stride = stride_factor(i, step)
		for k: int in range(BONES.size()):
			var track: int = clip.rotations[k]
			var q: Quaternion = clip.anim.rotation_track_interpolate(track, t) if track >= 0 \
					else skeleton.get_bone_rest(_bones[k]).basis.get_rotation_quaternion()
			if clip.steps and (k == THIGH[0] or k == THIGH[1]):
				var mean: Quaternion = clip.thigh_mean[0 if k == THIGH[0] else 1]
				var swing: Quaternion = q * mean.inverse()
				if swing.w < 0.0:
					swing = -swing
				if swing.get_angle() > 0.001:
					q = Quaternion((aside * swing.get_axis()).normalized(), swing.get_angle() * stride) * mean
			var v: Vector4 = Vector4(q.x, q.y, q.z, q.w)
			sums[k] += v * w if v.dot(sums[k]) >= 0.0 else -v * w
		pelvis += (clip.anim.position_track_interpolate(clip.pelvis, t) if clip.pelvis >= 0 else _rest_pos[PELVIS]) * w
	for k: int in range(BONES.size()):
		var n: Vector4 = sums[k].normalized()
		_pose[k] = Quaternion(n.x, n.y, n.z, n.w)
	skeleton.set_bone_pose_position(_bones[PELVIS], pelvis)


## The share of clip `i` shown at `phase`: a left footfall at every even number, a right one at every odd, in step between. Run
## `backwards`, a foot comes down where the clip lifts it.
func clip_share(i: int, phase: float, backwards: bool = false) -> float:
	var marks: PackedFloat32Array = clips[i].ups if backwards else clips[i].downs
	var u: float = fposmod(phase, float(marks.size()))
	var k: int = mini(int(u), marks.size() - 1)
	var next: float = marks[k + 1] if k + 1 < marks.size() else marks[0] + (-1.0 if backwards else 1.0)
	return fposmod(lerpf(marks[k], next, u - float(k)), 1.0)


## What the thighs' swing of clip `i` is scaled by for steps of `step_m` metres.
func stride_factor(i: int, step_m: float) -> float:
	var own: float = clips[i].step_m * body_scale
	return clampf(step_m / own, 1.0 / tuning.stride_limit, tuning.stride_limit) if own > 0.01 else 1.0


func _write(s: Skeleton3D) -> void:
	for k: int in range(BONES.size()):
		s.set_bone_pose_rotation(_bones[k], _pose[k])
	s.set_bone_pose_position(_bones[SPINE_2], _rest_pos[SPINE_2])          # the bob of the last frame is taken out


## Origin of bone `k` of BONES in the skeleton of `seen` (model space).
func _at(k: int) -> Vector3:
	return skeleton.get_bone_global_pose(_bones[k]).origin


func _sole(side: int) -> float:
	return minf(_at(THIGH[side] + 2).y - _ankle_rest_y, _at(THIGH[side] + 3).y - _ball_rest_y)


## Turns a bone by `turn` in model space, its origin staying.
func _rotate_bone(s: Skeleton3D, bone: int, turn: Quaternion) -> void:
	var parent: Quaternion = s.get_bone_global_pose(s.get_bone_parent(bone)).basis.get_rotation_quaternion()
	s.set_bone_pose_rotation(bone, parent.inverse() * turn * parent * s.get_bone_pose_rotation(bone))


## Two-bone IK: the end of the limb that starts at bone `upper` (of BONES; its two children follow in the list) goes to `target` (model
## space), the middle joint toward `pole`.
func _reach(s: Skeleton3D, upper: int, target: Vector3, pole: Vector3) -> void:
	var a: Vector3 = s.get_bone_global_pose(_bones[upper]).origin
	var b: Vector3 = s.get_bone_global_pose(_bones[upper + 1]).origin
	var c: Vector3 = s.get_bone_global_pose(_bones[upper + 2]).origin
	var ik: TwoBoneIk = TwoBoneIk.solve(a, target, a.distance_to(b), b.distance_to(c), pole, tuning.reach_margin)
	_rotate_bone(s, _bones[upper], Quaternion((b - a).normalized(), (ik.elbow - a).normalized()))
	b = s.get_bone_global_pose(_bones[upper + 1]).origin
	c = s.get_bone_global_pose(_bones[upper + 2]).origin
	_rotate_bone(s, _bones[upper + 1], Quaternion((c - b).normalized(), (ik.wrist - b).normalized()))


## Moves the ankle of `side` to `target` and leaves the foot turned as it was, then turns it by `yaw` about the upright.
func _place_foot(side: int, target: Vector3, yaw: float) -> void:
	var foot: int = _bones[THIGH[side] + 2]
	var was: Quaternion = skeleton.get_bone_global_pose(foot).basis.get_rotation_quaternion()
	_reach(skeleton, THIGH[side], target, Vector3.BACK)
	var calf: Quaternion = skeleton.get_bone_global_pose(_bones[THIGH[side] + 1]).basis.get_rotation_quaternion()
	skeleton.set_bone_pose_rotation(foot, calf.inverse() * Quaternion(Vector3.UP, yaw) * was)


## Crouched, the clip's head would be where the camera is: the hips sink until the neck is under `neck_y`, the feet stay.
func _fit_under_eye(neck_y: float) -> void:
	var over: float = _at(NECK).y - neck_y
	if over <= 0.0:
		return
	var ankles: Array[Vector3] = [_at(THIGH[0] + 2), _at(THIGH[1] + 2)]
	var parent: Basis = skeleton.get_bone_global_pose(skeleton.get_bone_parent(_bones[PELVIS])).basis
	skeleton.set_bone_pose_position(_bones[PELVIS], skeleton.get_bone_pose_position(_bones[PELVIS]) - parent.inverse() * Vector3(0.0, over, 0.0))
	for side: int in range(2):
		_place_foot(side, ankles[side], 0.0)


## A step round: the left foot goes to its new place in the first half, the right in the second; the other one stands where it was.
func _step_feet(origin: Vector3, at: Vector3) -> void:
	if stepping < 0.0:
		return
	var back: Vector3 = Vector3(0.0, 0.0, tuning.back_m)
	var here: Vector3 = at - Basis(Vector3.UP, hips_yaw) * back
	var from: Transform3D = _root_at(_step_from, here + Basis(Vector3.UP, _step_from) * back)
	var to: Transform3D = _root_at(_step_to, here + Basis(Vector3.UP, _step_to) * back)
	var into: Transform3D = global_transform.affine_inverse()
	var ankles: Array[Vector3] = [_at(THIGH[0] + 2), _at(THIGH[1] + 2)]
	for side: int in range(2):
		var k: float = smoothstep(0.0, 1.0, clampf(stepping * 2.0 - float(side), 0.0, 1.0))
		var world: Vector3 = (from * ankles[side]).lerp(to * ankles[side], k) + Vector3(0.0, tuning.step_lift_m * sin(PI * k), 0.0)
		var yaw: float = lerp_angle(_step_from, _step_to, k)
		_place_foot(side, into * world, angle_difference(hips_yaw, yaw))


## The three spine bones share what the view is turned off the hips.
func _twist(off: float) -> void:
	var most: float = deg_to_rad(tuning.max_twist_deg)
	var each: Quaternion = Quaternion(Vector3.UP, clampf(off, -most, most) / 3.0)
	for k: int in [SPINE_1, SPINE_2, SPINE_3]:
		_rotate_bone(skeleton, _bones[k], each)


## A clip that leans far forward would bring the collar before the eye: the spine leans back until the neck is at `neck_z` or behind.
func _keep_neck_back(neck_z: float) -> void:
	var over: float = _at(NECK).z - neck_z
	var height: float = _at(NECK).y - _at(SPINE_1).y
	if over > 0.0 and height > 0.05:
		_rotate_bone(skeleton, _bones[SPINE_1], Quaternion(Vector3.RIGHT, -asin(minf(over / height, 1.0))))


## The head bob goes into the body from the chest up.
func _bob(height: float) -> void:
	var parent: Basis = skeleton.get_bone_global_pose(_bones[SPINE_1]).basis
	skeleton.set_bone_pose_position(_bones[SPINE_2], _rest_pos[SPINE_2] + parent.inverse() * Vector3(0.0, height / body_scale, 0.0))


## The shadow has the same pose, with the head following the view and the arms reaching where the first-person hands are.
func _pose_shade() -> void:
	for k: int in range(BONES.size()):
		shade_skeleton.set_bone_pose_rotation(_bones[k], skeleton.get_bone_pose_rotation(_bones[k]))
	for k: int in [PELVIS, SPINE_2]:
		shade_skeleton.set_bone_pose_position(_bones[k], skeleton.get_bone_pose_position(_bones[k]))
	var nod: Quaternion = Quaternion(Vector3.RIGHT, -player.head.rotation.x * 0.5)
	_rotate_bone(shade_skeleton, _bones[NECK], nod)
	_rotate_bone(shade_skeleton, _bones[HEAD], nod)
	var arms: FpArms = player.combat.rig.arms if player.combat != null and player.combat.rig != null else null
	if arms == null or not arms.is_visible_in_tree():
		return
	# the hands stand where the last tick put them in the world: moved on with the body that is drawn now
	var ahead: Vector3 = player.get_global_transform_interpolated().origin - player.global_position
	var into: Transform3D = global_transform.affine_inverse()
	for side: int in range(2):
		var collar: int = arms.skeleton.get_bone_parent(arms.sides[SIDES[side]].upper)
		if arms.skeleton.get_bone_pose_scale(collar).x < 0.5:
			continue
		var pole: Vector3 = tuning.elbow_pole * Vector3(1.0 if side == 0 else -1.0, 1.0, 1.0)
		_reach(shade_skeleton, UPPERARM[side], into * (arms.wrist_world(SIDES[side]) + ahead), pole)


## The two switches of the held flame: whether it lights the body and whether the body shades it.
func _light_masks() -> void:
	var held: PlayerLantern = player.off_hand.held_light() if player.off_hand != null else null
	if held == null or held.flame == null:
		return
	var lit: int = held.flame.light_cull_mask | LAYER if tuning.lantern_lights_body else held.flame.light_cull_mask & ~LAYER
	if lit != held.flame.light_cull_mask:
		held.flame.light_cull_mask = lit
	var cast: int = held.flame.shadow_caster_mask | SHADE_LAYER if tuning.lantern_casts_body else held.flame.shadow_caster_mask & ~SHADE_LAYER
	if cast != held.flame.shadow_caster_mask:
		held.flame.shadow_caster_mask = cast
