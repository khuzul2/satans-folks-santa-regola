class_name ActorArmClear
extends RefCounted
## P3-W: the arms of a body that swings close are turned past the camera. After the animation has posed the frame, an arm whose mesh (the boxes
## of BodyReach, and whatever the hand holds) would come within the clearance is turned about its shoulder, the elbow bent if that is not enough,
## so that it passes beside or below the eye. The body does not move and blows are unchanged (they are judged by distance and arc). The turn
## starts and ends with limited speed and acceleration, and is nothing when nothing is near.

const MARGIN_M: float = 0.14                  # turned away from this far beyond the clearance: the arm is still coming while the turn catches up
const SHOULDER_CAP_DEG: float = 100.0
const ELBOW_CAP_DEG: float = 80.0
const SEARCH_STEP_DEG: float = 5.0
const SPEED_DPS: float = 720.0               # a hand 0.7 m out moves 9 m/s at most: a quick pull of the arm, not a jump
const ACCEL_DPS2: float = 18000.0            # the turning speed changes by 300 deg/s a frame at 60 Hz (the pop limit is 1500)
const KEEP_SIDE_DEG: float = 15.0            # a way out is kept until another is this much shorter


## One arm: shoulder, elbow, the joints of each half with the box of mesh round them, and the turn it has now.
class Arm extends RefCounted:
	var upper: int = -1
	var lower: int = -1
	var outward: Vector3 = Vector3.ZERO               # skeleton space, away from the middle of the body
	var bones: PackedInt32Array = PackedInt32Array()
	var boxes: Array[AABB] = []
	var fore: Array[bool] = []                        # beyond the elbow
	var shoulder: Vector3 = Vector3.ZERO              # the turn now, as axis * radians in skeleton space
	var elbow: Vector3 = Vector3.ZERO
	var shoulder_vel: Vector3 = Vector3.ZERO
	var elbow_vel: Vector3 = Vector3.ZERO
	var way: int = 0
	var written: Dictionary[int, Quaternion] = {}     # bone -> what was written over its pose, and
	var under: Dictionary[int, Quaternion] = {}       # ...what stood there before (a bone the clip does not move must not be turned twice)


## The joints of one chain at one moment: now, or where the running clip will have them.
class Moment extends RefCounted:
	var poses: Array[Transform3D] = []
	var shoulder: Vector3 = Vector3.ZERO
	var elbow: Vector3 = Vector3.ZERO


var coming: Animation                          # the clip of the running blow, and
var coming_at: PackedFloat32Array = PackedFloat32Array()    # ...the clip times it is looked ahead at: a turn starts before the pose that needs it
var _tracks: Dictionary[int, Vector2i] = {}    # bone -> its (position, rotation) tracks in `_tracks_of`
var _tracks_of: Animation
var arms: Array[Arm] = []
var _skeleton: Skeleton3D


func _init(skeleton: Skeleton3D, reach_bones: PackedInt32Array, reach_boxes: Array[AABB]) -> void:
	_skeleton = skeleton
	for side: String in ["l", "r"]:
		var arm: Arm = Arm.new()
		arm.upper = skeleton.find_bone("upperarm_" + side)
		arm.lower = skeleton.find_bone("lowerarm_" + side)
		if arm.upper < 0 or arm.lower < 0:
			continue
		var at: Vector3 = skeleton.get_bone_global_rest(arm.upper).origin
		arm.outward = Vector3(at.x, 0.0, 0.0).normalized()
		for i: int in range(reach_bones.size()):
			var bone: int = reach_bones[i]
			if _under(bone, arm.upper):
				arm.bones.append(bone)
				arm.boxes.append(reach_boxes[i])
				arm.fore.append(_under(bone, arm.lower))
		arms.append(arm)


func _under(bone: int, root: int) -> bool:
	var i: int = bone
	while i >= 0:
		if i == root:
			return true
		i = _skeleton.get_bone_parent(i)
	return false


## Something held in the hand `hand`: `box` in that bone's space counts as part of the arm.
func add_held(hand: int, box: AABB) -> void:
	for arm: Arm in arms:
		if hand >= 0 and _under(hand, arm.lower):
			arm.bones.append(hand)
			arm.boxes.append(box)
			arm.fore.append(true)


## The pose of `bone` (skeleton space) at `at` seconds of the coming clip; a bone the clip does not move stands as it does now.
func _at(bone: int, at: float, done: Dictionary[int, Transform3D]) -> Transform3D:
	if done.has(bone):
		return done[bone]
	var local: Transform3D = _skeleton.get_bone_pose(bone)
	if _tracks.has(bone):
		var t: Vector2i = _tracks[bone]
		var origin: Vector3 = coming.position_track_interpolate(t.x, at) if t.x >= 0 else local.origin
		var basis: Basis = Basis(coming.rotation_track_interpolate(t.y, at)).scaled_local(local.basis.get_scale()) if t.y >= 0 else local.basis
		local = Transform3D(basis, origin)
	var parent: int = _skeleton.get_bone_parent(bone)
	var out: Transform3D = _at(parent, at, done) * local if parent >= 0 else local
	done[bone] = out
	return out


func _read_tracks() -> void:
	if _tracks_of == coming:
		return
	_tracks_of = coming
	_tracks.clear()
	if coming == null:
		return
	for i: int in range(coming.get_track_count()):
		var bone: int = _skeleton.find_bone(StringName(coming.track_get_path(i).get_concatenated_subnames()))
		if bone < 0 or coming.track_get_key_count(i) == 0:
			continue
		var t: Vector2i = _tracks[bone] if _tracks.has(bone) else Vector2i(-1, -1)
		if coming.track_get_type(i) == Animation.TYPE_POSITION_3D:
			t.x = i
		elif coming.track_get_type(i) == Animation.TYPE_ROTATION_3D:
			t.y = i
		_tracks[bone] = t


func _moments(arm: Arm) -> Array[Moment]:
	var now: Moment = Moment.new()
	for bone: int in arm.bones:
		now.poses.append(_skeleton.get_bone_global_pose(bone))
	now.shoulder = _skeleton.get_bone_global_pose(arm.upper).origin
	now.elbow = _skeleton.get_bone_global_pose(arm.lower).origin
	var out: Array[Moment] = [now]
	if coming == null:
		return out
	for at: float in coming_at:
		var done: Dictionary[int, Transform3D] = {}
		var m: Moment = Moment.new()
		for bone: int in arm.bones:
			m.poses.append(_at(bone, at, done))
		m.shoulder = _at(arm.upper, at, done).origin
		m.elbow = _at(arm.lower, at, done).origin
		out.append(m)
	return out


## The largest turn any arm has now, degrees (0: the pose is the animation's own).
func turned_deg() -> float:
	var most: float = 0.0
	for arm: Arm in arms:
		most = maxf(most, rad_to_deg(maxf(arm.shoulder.length(), arm.elbow.length())))
	return most


## Called once a frame, after the animation has written the pose. `eye`: the camera in skeleton space; `clear`: the clearance, or 0 when this body
## is not to be turned (the arms then come back). `down`: world down in skeleton space.
func apply(eye: Vector3, clear: float, down: Vector3, delta: float) -> void:
	for arm: Arm in arms:
		_restore(arm)
	_read_tracks()
	for arm: Arm in arms:
		var want_s: Vector3 = Vector3.ZERO
		var want_e: Vector3 = Vector3.ZERO
		if clear > 0.0:
			var sol: Array[Vector3] = _solve(arm, eye, clear + MARGIN_M, down)
			want_s = sol[0]
			want_e = sol[1]
		arm.shoulder_vel = _speed(arm.shoulder, want_s, arm.shoulder_vel, delta)
		arm.elbow_vel = _speed(arm.elbow, want_e, arm.elbow_vel, delta)
		arm.shoulder += arm.shoulder_vel * delta
		arm.elbow += arm.elbow_vel * delta
		if arm.shoulder.length_squared() > 0.000001 or arm.elbow.length_squared() > 0.000001:
			_write(arm)


func _speed(now: Vector3, want: Vector3, vel: Vector3, delta: float) -> Vector3:
	if delta <= 0.0:
		return vel
	var to: Vector3 = want - now
	var dist: float = to.length()
	var accel: float = deg_to_rad(ACCEL_DPS2)
	var top: float = minf(deg_to_rad(SPEED_DPS), sqrt(2.0 * accel * dist))       # slowing in time to stop on it
	top = minf(top, dist / delta)
	return vel.move_toward(to / maxf(dist, 0.000001) * top, accel * delta)


## Puts back the animation's own rotation on the bones turned last frame, where the animation has not written them again.
func _restore(arm: Arm) -> void:
	for bone: int in arm.written:
		if _skeleton.get_bone_pose_rotation(bone).is_equal_approx(arm.written[bone]):
			_skeleton.set_bone_pose_rotation(bone, arm.under[bone])
	arm.written.clear()
	arm.under.clear()


static func _turn(v: Vector3) -> Quaternion:
	var a: float = v.length()
	return Quaternion(v / a, a) if a > 0.0001 else Quaternion.IDENTITY


func _write(arm: Arm) -> void:
	var qs: Quaternion = _turn(arm.shoulder)
	var qe: Quaternion = _turn(arm.elbow)
	var upper_g: Quaternion = _skeleton.get_bone_global_pose(arm.upper).basis.get_rotation_quaternion()
	var lower_g: Quaternion = _skeleton.get_bone_global_pose(arm.lower).basis.get_rotation_quaternion()
	var parent: int = _skeleton.get_bone_parent(arm.upper)
	var parent_g: Quaternion = _skeleton.get_bone_global_pose(parent).basis.get_rotation_quaternion() if parent >= 0 else Quaternion.IDENTITY
	var lower_parent: int = _skeleton.get_bone_parent(arm.lower)
	var lower_parent_g: Quaternion = _skeleton.get_bone_global_pose(lower_parent).basis.get_rotation_quaternion()
	_pose(arm, arm.upper, parent_g.inverse() * qs * upper_g)
	_pose(arm, arm.lower, (qs * lower_parent_g).inverse() * (qs * qe * lower_g))


func _pose(arm: Arm, bone: int, rot: Quaternion) -> void:
	arm.under[bone] = _skeleton.get_bone_pose_rotation(bone)
	var q: Quaternion = rot.normalized()
	_skeleton.set_bone_pose_rotation(bone, q)
	arm.written[bone] = _skeleton.get_bone_pose_rotation(bone)


## The turns of shoulder and elbow that would take the arm, as it is posed, `need` from `eye`: the shortest of three ways out (down, outward,
## both); the elbow helps only when the shoulder at its cap is not enough.
func _solve(arm: Arm, eye: Vector3, need: float, down: Vector3) -> Array[Vector3]:
	var none: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
	var moments: Array[Moment] = _moments(arm)
	var s: Vector3 = Vector3.ZERO
	var e: Vector3 = Vector3.ZERO
	var point: Vector3 = Vector3.ZERO
	var gap: float = need
	for m: Moment in moments:                       # the worst of now and what is coming sets the way out
		for i: int in range(m.poses.size()):
			var inside: Vector3 = m.poses[i].affine_inverse() * eye
			var g: float = BodyReach.distance_to_box(inside, arm.boxes[i])
			if g < gap:
				gap = g
				s = m.shoulder
				e = m.elbow
				point = m.poses[i] * inside.clamp(arm.boxes[i].position, arm.boxes[i].end)
				if point.distance_squared_to(s) < 0.01:
					point = m.poses[i].origin
	if gap >= need:
		return none
	var ways: Array[Vector3] = [down, arm.outward, (down + arm.outward).normalized()]
	var best_way: int = -1
	var best_cost: float = INF
	var best: Array[Vector3] = none
	for w: int in range(ways.size()):
		var axis: Vector3 = (point - s).cross(ways[w])
		var fore_axis: Vector3 = (point - e).cross(ways[w])
		if axis.length_squared() < 0.000001:
			continue
		axis = axis.normalized()
		fore_axis = fore_axis.normalized() if fore_axis.length_squared() > 0.000001 else axis
		var shoulder: Vector3 = Vector3.ZERO
		var elbow: Vector3 = Vector3.ZERO
		var reached: float = -INF
		var cost: float = SHOULDER_CAP_DEG + ELBOW_CAP_DEG
		var got: float = -INF
		var turn: float = SEARCH_STEP_DEG
		while turn <= SHOULDER_CAP_DEG + ELBOW_CAP_DEG:
			var sd: float = minf(turn, SHOULDER_CAP_DEG)
			var ed: float = maxf(turn - SHOULDER_CAP_DEG, 0.0)
			var sv: Vector3 = axis * deg_to_rad(sd)
			var ev: Vector3 = fore_axis * deg_to_rad(ed)
			got = _gap(arm, moments, eye, sv, ev)
			if got > reached + 0.001:
				reached = got
				shoulder = sv
				elbow = ev
				cost = turn
			if got >= need:
				break
			turn += SEARCH_STEP_DEG
		# the same with half the turn taken by the elbow: a bent arm is often much shorter than a swung one
		turn = SEARCH_STEP_DEG
		while turn <= ELBOW_CAP_DEG and (reached < need or turn * 1.5 < cost):
			var sv: Vector3 = axis * deg_to_rad(turn * 0.5)
			var ev: Vector3 = fore_axis * deg_to_rad(turn)
			got = _gap(arm, moments, eye, sv, ev)
			if got >= need or got > reached + 0.001:
				reached = got
				shoulder = sv
				elbow = ev
				cost = turn * 1.5
			if got >= need:
				break
			turn += SEARCH_STEP_DEG
		if reached < need:
			cost += 1000.0 * (need - reached)
		if w == arm.way:
			cost -= KEEP_SIDE_DEG
		if cost < best_cost:
			best_cost = cost
			best_way = w
			best = [shoulder, elbow]
	if best_way >= 0:
		arm.way = best_way
	return best


func _gap(arm: Arm, moments: Array[Moment], eye: Vector3, shoulder: Vector3, elbow: Vector3) -> float:
	var back_s: Quaternion = _turn(shoulder).inverse()
	var back_e: Quaternion = _turn(elbow).inverse()
	var nearest: float = INF
	for m: Moment in moments:
		var upper_eye: Vector3 = m.shoulder + back_s * (eye - m.shoulder)       # turning the arm one way is turning the eye the other
		var fore_eye: Vector3 = m.elbow + back_e * (upper_eye - m.elbow)
		for i: int in range(m.poses.size()):
			nearest = minf(nearest, BodyReach.distance_to_box(m.poses[i].affine_inverse() * (fore_eye if arm.fore[i] else upper_eye), arm.boxes[i]))
	return nearest
