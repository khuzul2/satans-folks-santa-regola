class_name PoseInertia
extends RefCounted
## What a fighting body does on top of its clips. It runs on the AnimationTree's `mixer_applied`, right after the blended pose was written, and
## writes its result back onto the bones: the pose of the skeleton IS the pose that is seen (wounds, cuts, hit zones, the fall into a ragdoll).
## The hit lean and the grips, which are modifiers of the skeleton, act on top of it.
## 1. Inertialization (D. Bollo GDC 2018, D. Holden): a change of clip switches the mix at once; the difference between the pose that was
##    seen and the new clip, with its speed, goes to nothing over a set time on the path of least jerk (T. Flash, N. Hogan 1985), which is how a
##    person moves a limb from one place to another. No jump, no step in speed, and no sudden pull at the start as a spring has.
## 2. Follow-through: the free left arm and the head trail their clip as damped springs in world space, driven by the body's own movement.
## 3. A trunk that is never still: slow breathing and weight shift, seeded per body.
## 4. An empty hand whose clip does not pose the fingers is half closed, and closes further in a windup and a blow.
## 5. The left hand of a stance that holds the weapon in both stays on the shaft (SecondHand).
## Its signal is connected only while the body is in a fight (and while it fades out of one): a calm body costs nothing. Numbers: FightMotionTuning.

const FINGERS: Array[String] = ["index_", "middle_", "ring_", "pinky_", "thumb_", "leaf"]
const ARM: Array[StringName] = [&"clavicle_l", &"upperarm_l", &"lowerarm_l", &"hand_l"]
const SPINE: Array[StringName] = [&"spine_01", &"spine_02", &"spine_03"]
const CARRY: float = 0.55                # the speed a limb had dies away in this share of the change
const MAX_STEP_S: float = 1.0 / 60.0
const AHEAD_S: float = 1.0 / 30.0         # a change of clip carries a speed on for no longer than this in one step: a stutter of the game does not whip an arm
const HARD_CAP: float = 3.0
const CURLED: Array[String] = ["index_", "middle_", "ring_", "pinky_", "thumb_"]
## Degrees of each finger's three joints in the relaxed hand.
const RELAXED: Dictionary[String, Vector3] = {"index_": Vector3(22, 28, 20), "middle_": Vector3(26, 32, 22), "ring_": Vector3(28, 34, 24),
		"pinky_": Vector3(30, 35, 25), "thumb_": Vector3(12, 22, 22)}
const TIGHT_DEG: float = 18.0           # more in a windup and a blow
const BREATHE_DEG: float = 4.0          # the slow play of the fingers
const BREATHE_HZ: float = 0.27
const FINGER_RATE: float = 12.0         # how fast a finger goes to where it belongs
const FINGER_START_S: float = 0.1       # ...and how soon after a change it is that fast...
const FINGER_START: float = 0.2         # ...from this share of it on
const FINGER_EASE_S: float = 0.35       # the fingers of a hand that holds something need this long to be all the new clip's
## Bodies whose wrist mesh lies off the bone: their hands are never turned.
const WRIST_OFF: Array[StringName] = [&"en_demon", &"en_demon_b", &"en_shade", &"en_shade_b", &"en_struck_c", &"en_elite_struck"]

var fighting: bool = false
var loose: float = 0.0                  # ArchetypeDef.loose_arm_l: 0 = the left hand is busy
var carrier: Node3D
var wrist_off: bool = false             # WRIST_OFF
var empty_r: bool = false               # the right hand holds nothing either
var tense: bool = false                 # a windup or a blow: the empty hand closes further
var clip: Animation                     # the clip that runs: a finger it poses is left to it
var second: SecondHand                  # null: the weapon is held in one hand

var _sk: Skeleton3D
var _tree: AnimationTree
var _due_s: float = 0.0                 # time the animator has ticked and a tree advanced by hand has not yet shown
var _frame: int = -1                    # the last frame a tree that runs by itself was counted
var _shown: bool = false                 # the tree has posed the body at least once (before that the bones hold the bind pose)
var _ticked: int = -1                   # the physics frame of the animator's last tick
var _fingers: PackedInt32Array = PackedInt32Array()
var _finger_left: Array[bool] = []
var _relaxed_deg: PackedFloat32Array = PackedFloat32Array()
var _finger_seen: Array[Quaternion] = []
var _finger_names: PackedStringArray = PackedStringArray()
var _finger_posed: PackedByteArray = PackedByteArray()  # 1: the clip _posed_in turns this finger bone
var _posed_in: Animation
var _squeeze: float = 0.0
var _finger_ease_s: float = 0.0         # left of the last change of clip, for the fingers

static var _posed: Dictionary[int, Dictionary] = {}     # clip -> the bones it turns

var _bones: PackedInt32Array = PackedInt32Array()       # the main bones, parents first
var _parent: PackedInt32Array = PackedInt32Array()      # ...the place of each one's parent in _bones, or -1
var _pelvis: int = -1                                   # its place in _bones
var _head: int = -1
var _neck: int = -1
var _clav_r: int = -1
var _arm: PackedInt32Array = PackedInt32Array()
var _spine: PackedInt32Array = PackedInt32Array()
var _layered: PackedInt32Array = PackedInt32Array()     # places in _bones of those the layers turn and all above them
var _g: Array[Quaternion] = []                          # scratch: their rotations in the skeleton's space
var _under: Array[Quaternion] = []                      # the pose the tree left on the bones and fingers...
var _over: Array[Quaternion] = []                       # ...and what was made of it
var _under_pos: Vector3
var _over_pos: Vector3
var _out: Array[Quaternion] = []                        # what the last update made of its input (before the trunk and follow-through layers)
var _prev: Array[Quaternion] = []                       # ...the one before it, and the time between them: the speed, when a change asks
var _out_dt: float = 1.0 / 60.0
var _off: PackedVector3Array = PackedVector3Array()     # the offset at the last change, rotation as axis * angle...
var _off_v: PackedVector3Array = PackedVector3Array()   # ...and the speed it had
var _pos_in: Vector3
var _pos_out: Vector3
var _pos_vel: Vector3
var _pos_off: Vector3
var _pos_off_v: Vector3
var _settle_s: float = 0.3                              # how long the change takes...
var _settle_next: float = 0.3                           # ...and the one asked for: the old one goes on its own way until the mix switches
var _since_s: float = 0.0                               # ...and how long it has been on
var _cut: bool = false                                  # the clip changed since the last update
var _cut_next: bool = false                             # a change asked for since the last tick
var _cut_dest: bool = false                             # ...and the new clip's own speed is still to be taken off
var _live: bool = false                                 # an offset is decaying
var _weight: float = 0.0                                # of the trunk and follow-through layers
var _time: float = 0.0
var _phase: PackedFloat32Array = PackedFloat32Array()
var _spring_q: Array[Quaternion] = []                   # world: the four arm bones and the head
var _spring_w: PackedVector3Array = PackedVector3Array()
var _spring_set: bool = false
var _root_at: Vector3
var _root_v: Vector3


## Finds the main bones and fingers of `sk`.
func setup(sk: Skeleton3D, mixer: AnimationTree, node: Node3D) -> void:
	_sk = sk
	_tree = mixer
	mixer.mixer_applied.connect(func() -> void: _shown = true, CONNECT_ONE_SHOT)
	carrier = node
	var place: Dictionary[int, int] = {}
	for i: int in range(sk.get_bone_count()):
		var n: String = sk.get_bone_name(i)
		var minor: bool = false
		for f: String in FINGERS:
			if n.contains(f):
				minor = true
				break
		if minor:
			for f: String in CURLED:
				if n.begins_with(f) and not n.contains("leaf"):
					_fingers.append(i)
					_finger_names.append(n)
					_finger_left.append(n.ends_with("_l"))
					_relaxed_deg.append(RELAXED[f][clampi(n.get_slice("_", 1).to_int() - 1, 0, 2)])
			continue
		place[i] = _bones.size()
		var up_at: int = place.get(sk.get_bone_parent(i), -1)
		_parent.append(up_at)
		_bones.append(i)
	_pelvis = place.get(sk.find_bone(&"pelvis"), -1)
	_head = place.get(sk.find_bone(&"Head"), -1)
	_neck = place.get(sk.find_bone(&"neck_01"), -1)
	_clav_r = place.get(sk.find_bone(&"clavicle_r"), -1)
	for n: StringName in ARM:
		var at: int = place.get(sk.find_bone(n), -1)
		_arm.append(at)
	for n: StringName in SPINE:
		if place.has(sk.find_bone(n)):
			_spine.append(place[sk.find_bone(n)])
	var need: Dictionary[int, bool] = {}
	for end: int in [_neck, _head, _clav_r] + Array(_arm) + Array(_spine):
		var at: int = end
		while at >= 0:
			need[at] = true
			at = _parent[at]
	for k: int in range(_bones.size()):                       # parents first, as in _bones
		if need.has(k):
			_layered.append(k)
	_g.resize(_bones.size())


## In a fight or out of it. Entering, the history is the pose that is on screen.
func set_fighting(on: bool) -> void:
	if on == fighting or (on and not _shown):
		return
	fighting = on
	if on and not is_on():
		reset()
		_seed()
		_due_s = 0.0
		_time = 0.0
		_seed_phases()
		_tree.mixer_applied.connect(_on_applied)


## Each body its own phases, from where it begins to fight: no random draw, and the same scene gives the same motion.
func _seed_phases() -> void:
	var at: Vector3 = carrier.global_position
	var from: float = fposmod(at.x * 3.137 + at.z * 7.713, 997.0)
	_phase.resize(6)
	for i: int in range(6):
		_phase[i] = fposmod(from * 0.618034 + float(i) * 0.381966, 1.0) * TAU


func is_on() -> bool:
	return _tree.mixer_applied.is_connected(_on_applied)


## Stops at once and leaves the bones as they are (a ragdoll takes them over).
func stop() -> void:
	if is_on():
		_tree.mixer_applied.disconnect(_on_applied)
	_over.clear()
	fighting = false


## The animator's time has moved on by `delta`.
func tick(delta: float) -> void:
	_due_s += delta
	if _cut_next:                       # the mix switches in this same tick: a body that is not ticked keeps what it shows
		_cut_next = false
		_cut = true
	_ticked = Engine.get_physics_frames()


## The clip changes now; the body is all the new clip's after `settle_s` seconds.
func cut(settle_s: float) -> void:
	if is_on():
		_settle_next = maxf(settle_s, 0.02)
		_cut_next = true


## Forgets everything: the next pose is taken as it comes (a body laid out, or put somewhere).
func reset() -> void:
	_cut = false
	_cut_next = false
	_cut_dest = false
	_live = false
	_weight = 0.0
	_spring_set = false
	_out.clear()
	if second != null:
		second.reset()


## The tree has written the pose. Time passes once: a frame's for a tree that runs by itself (none for a body whose animator is not ticked,
## like its crossfades), what was ticked for one advanced by hand
## (advanced by 0 again, the same pose is made of the clip again).
func _on_applied() -> void:
	var delta: float = 0.0
	if _tree.callback_mode_process == AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL:
		delta = _due_s
	elif Engine.get_process_frames() != _frame:
		_frame = Engine.get_process_frames()
		delta = _tree.get_process_delta_time() if Engine.get_physics_frames() - _ticked <= 1 else 0.0
	_due_s = 0.0
	_unwrite()                              # a bone that no track has written since still holds what was made of it last time
	var n: int = _bones.size()
	var all: int = n + _fingers.size()
	_under.resize(all)
	_over.resize(all)
	for k: int in range(all):
		_under[k] = _sk.get_bone_pose_rotation(_bones[k] if k < n else _fingers[k - n])
	_under_pos = _sk.get_bone_pose_position(_bones[_pelvis]) if _pelvis >= 0 else Vector3.ZERO
	if second != null and not _cut_next:    # (a clip asked for and not yet in the mix is not the one that is seen)
		second.look(_sk, clip)
	_modify(_sk, delta)
	for k: int in range(all):
		_over[k] = _sk.get_bone_pose_rotation(_bones[k] if k < n else _fingers[k - n])
	_over_pos = _sk.get_bone_pose_position(_bones[_pelvis]) if _pelvis >= 0 else Vector3.ZERO
	if not fighting and _weight <= 0.0 and not _live and not _cut:
		_unwrite()
		_tree.mixer_applied.disconnect(_on_applied)


## Takes back what was made on bones that nothing has posed since, so that it is not added twice.
func _unwrite() -> void:
	if _over.is_empty():
		return
	var n: int = _bones.size()
	for k: int in range(_over.size()):
		var bone: int = _bones[k] if k < n else _fingers[k - n]
		if _sk.get_bone_pose_rotation(bone).is_equal_approx(_over[k]):
			_sk.set_bone_pose_rotation(bone, _under[k])
	if _pelvis >= 0 and _sk.get_bone_pose_position(_bones[_pelvis]).is_equal_approx(_over_pos):
		_sk.set_bone_pose_position(_bones[_pelvis], _under_pos)
	_over.clear()


func _seed() -> void:
	var sk: Skeleton3D = _sk
	var n: int = _bones.size()
	_out.resize(n)
	_prev.resize(n)
	_off.resize(n)
	_off_v.resize(n)
	_off.fill(Vector3.ZERO)
	_off_v.fill(Vector3.ZERO)
	for k: int in range(n):
		_out[k] = sk.get_bone_pose_rotation(_bones[k])
		_prev[k] = _out[k]
	if _pelvis >= 0:
		_pos_in = sk.get_bone_pose_position(_bones[_pelvis])
		_pos_out = _pos_in
		_pos_vel = Vector3.ZERO
		_pos_off = Vector3.ZERO
		_pos_off_v = Vector3.ZERO
	_finger_seen.clear()
	for bone: int in _fingers:
		_finger_seen.append(sk.get_bone_pose_rotation(bone))


static func turn_of(q: Quaternion) -> Vector3:
	if q.w < 0.0:
		q = -q
	var v: Vector3 = Vector3(q.x, q.y, q.z)
	var s: float = v.length()
	return v * (2.0 * atan2(s, q.w) / s) if s > 0.000001 else v * 2.0


static func quat_of(v: Vector3) -> Quaternion:
	var a: float = v.length()
	return Quaternion(v / a, a) if a > 0.000001 else Quaternion.IDENTITY


## What is left, `since_s` after a change that takes `settle_s`, of the distance there was (x) and, in seconds, of the speed there was (y).
static func left_of(since_s: float, settle_s: float) -> Vector2:
	var s: float = minf(since_s / settle_s, 1.0)
	var u: float = minf(since_s / (settle_s * CARRY), 1.0)
	return Vector2(1.0 - s * s * s * (10.0 - s * (15.0 - 6.0 * s)), (u - u * u * u * (6.0 - u * (8.0 - 3.0 * u))) * settle_s * CARRY)


func _modify(sk: Skeleton3D, delta: float) -> void:
	if _out.size() != _bones.size():
		_seed()
	_inertialize(sk, delta)
	var t: FightMotionTuning = FightMotionTuning.load_default()
	_weight = move_toward(_weight, 1.0 if fighting else 0.0, delta / t.fade_s)
	if _weight > 0.0:
		_layers(sk, t, delta)
	if _weight > 0.0 or _finger_ease_s > 0.0:
		_hands(sk, delta)
	if second != null:
		second.hold(sk, delta, smoothstep(0.0, 1.0, _weight))


func _inertialize(sk: Skeleton3D, delta: float) -> void:
	if _cut and delta <= 0.0:              # no time has passed since the change: the pose that was seen is still the one
		for k: int in range(_bones.size()):
			sk.set_bone_pose_rotation(_bones[k], _out[k])
		if _pelvis >= 0:
			sk.set_bone_pose_position(_bones[_pelvis], _pos_out)
		return
	var ahead: float = minf(delta, AHEAD_S)
	var fresh: bool = _cut
	var dest: bool = _cut_dest and delta > 0.0 and not fresh
	if fresh:
		_live = true
		_since_s = 0.0
		_settle_s = _settle_next
		if second != null:
			second.cut(_settle_s)
	elif _live:
		_since_s += delta
	var part: Vector2 = left_of(_since_s, _settle_s)
	var of_place: float = part.x
	var of_speed: float = part.y
	for k: int in range(_bones.size()):
		var bone: int = _bones[k]
		var now: Quaternion = sk.get_bone_pose_rotation(bone)
		if fresh:
			var v: Vector3 = turn_of(_out[k] * _prev[k].inverse()) / _out_dt
			_off_v[k] = v
			_off[k] = turn_of(quat_of(v * ahead) * _out[k] * now.inverse())
		elif dest:
			var next: Vector3 = turn_of(quat_of(_off_v[k] * ahead) * _out[k] * now.inverse())     # one tick more at the speed seen: the offset then...
			var from: Vector3 = _off[k]
			if from.dot(next) < 0.0 and from.length_squared() + next.length_squared() > PI * PI:
				next -= next.normalized() * TAU                                  # (the same turn the long way round, which is where it came from)
			_off_v[k] = (next - from * of_place) / of_speed if of_speed > 0.0001 else Vector3.ZERO     # ...gives the offset's own speed (large turns do not add up like vectors)
		var out: Quaternion = now
		if _live:
			out = quat_of(_off[k] * of_place + _off_v[k] * of_speed) * now
			sk.set_bone_pose_rotation(bone, out)
		if delta > 0.0:
			_prev[k] = _out[k]
			_out[k] = out
	if _pelvis >= 0:
		var pos: Vector3 = sk.get_bone_pose_position(_bones[_pelvis])
		if fresh:
			_pos_off = _pos_out + _pos_vel * ahead - pos
			_pos_off_v = _pos_vel
		elif dest:
			_pos_off_v -= (pos - _pos_in) / delta
		var seen: Vector3 = pos
		if _live:
			seen += _pos_off * of_place + _pos_off_v * of_speed
			sk.set_bone_pose_position(_bones[_pelvis], seen)
		if delta > 0.0:
			_pos_vel = (seen - _pos_out) / delta
			_pos_in = pos
			_pos_out = seen
	if delta > 0.0:
		_out_dt = delta
	if fresh:
		_cut = false
		_cut_dest = true
		_finger_ease_s = FINGER_EASE_S
	elif dest:
		_cut_dest = false
	if _since_s >= _settle_s:
		_live = false


## The trunk's noise and the springs of the free arm and the head, on the inertialized pose, in one pass from the root out.
func _layers(sk: Skeleton3D, t: FightMotionTuning, delta: float) -> void:
	_time += delta
	var w: float = smoothstep(0.0, 1.0, _weight)
	var frame: Basis = sk.global_transform.basis.orthonormalized()
	var to_world: Quaternion = frame.get_rotation_quaternion()
	var inv: Basis = frame.inverse()
	var up: Vector3 = (inv * Vector3.UP).normalized()
	var fwd: Vector3 = (inv * -carrier.global_transform.basis.z).normalized()
	var side: Vector3 = fwd.cross(up).normalized()
	var sway: float = _time * TAU * t.sway_hz + _phase[0]
	var yaw: float = deg_to_rad(t.sway_deg) * cos(sway) * w
	var roll: float = deg_to_rad(t.sway_deg) * sin(sway) * w
	var pitch: float = deg_to_rad(t.breath_deg) * sin(_time * TAU * t.breath_hz + _phase[1]) * w
	var share: float = 1.0 / maxf(float(_spine.size()), 1.0)
	var each: Quaternion = Quaternion(up, yaw * share) * Quaternion(fwd, roll * share) * Quaternion(side, pitch * share)
	var sh: float = _time * TAU * t.shoulder_hz + _phase[2]
	var sh_a: float = deg_to_rad(t.shoulder_deg) * w
	var shoulder: Quaternion = Quaternion(fwd, sh_a * sin(sh)) * Quaternion(up, sh_a * cos(sh))
	var wr: float = _time * TAU * t.wrist_hz + _phase[3]
	var wr_a: float = deg_to_rad(t.wrist_deg) * w * loose
	var wrist: Quaternion = Quaternion(side, wr_a * sin(wr)) * Quaternion(up, wr_a * cos(wr))
	# the root's acceleration, world
	var accel: Vector3 = Vector3.ZERO
	if delta > 0.0:
		var at: Vector3 = carrier.global_position
		var v: Vector3 = (at - _root_at) / delta if _spring_set else Vector3.ZERO
		if _spring_set:
			accel = ((v - _root_v) / delta).limit_length(t.accel_max_mps2)
		_root_at = at
		_root_v = v
	if _spring_q.size() != 5:
		_spring_q.resize(5)
		_spring_w.resize(5)
	var trunk: Quaternion = Quaternion.IDENTITY          # all the spine's noise together
	for k: int in _layered:
		var p: int = _parent[k]
		var local: Quaternion = sk.get_bone_pose_rotation(_bones[k])
		var above: Quaternion = _g[p] if p >= 0 else Quaternion.IDENTITY
		var q: Quaternion = above * local
		var touched: bool = true
		var slot: int = _arm.find(k)
		if _spine.has(k):
			q = each * q
			trunk = each * trunk
		elif k == _neck:
			q = trunk.inverse() * q
		elif k == _clav_r:
			q = Quaternion.IDENTITY.slerp(shoulder, 0.25) * q
		elif slot == 0:
			q = shoulder * q
		elif slot == 3 and not wrist_off:
			q = wrist * q
		else:
			touched = k == _head
		if slot >= 0 and loose > 0.0 and not (slot == 3 and wrist_off):
			q = _trail(t, slot, to_world, q, accel, delta, t.arm_hz[slot], t.arm_cap_deg[slot], loose * w)
			touched = true
		elif k == _head:
			q = _trail(t, 4, to_world, q, accel, delta, t.head_hz, t.head_cap_deg, w)
		_g[k] = q
		if touched:
			sk.set_bone_pose_rotation(_bones[k], (above.inverse() * q).normalized())
	_spring_set = true


## Fingers only (the wrists are not turned here). In an empty hand a finger that the clip does not pose goes to the relaxed hand. In every hand the
## fingers close and open over a moment when the clip changes: the mix switches at once, and a grip would snap shut within a tick.
func _hands(sk: Skeleton3D, delta: float) -> void:
	_squeeze = move_toward(_squeeze, 1.0 if tense else 0.0, delta / 0.2)
	if clip != _posed_in or _finger_posed.size() != _fingers.size():
		_posed_in = clip
		var posed: Dictionary = _posed_by(clip)
		_finger_posed.resize(_fingers.size())
		for i: int in range(_fingers.size()):
			_finger_posed[i] = 1 if posed.has(_finger_names[i]) else 0
	var hurry: float = clampf((FINGER_EASE_S - _finger_ease_s) / FINGER_START_S, FINGER_START, 1.0)
	_finger_ease_s = maxf(_finger_ease_s - delta, 0.0)
	var w: float = smoothstep(0.0, 1.0, _weight)
	var k: float = 1.0 - exp(-FINGER_RATE * hurry * delta)
	var k_held: float = lerpf(1.0, k, _finger_ease_s / FINGER_EASE_S)        # a hand that holds something is where its clip wants it in the end
	var n: int = _bones.size()
	for i: int in range(_fingers.size()):
		var now: Quaternion = _under[n + i]
		var empty: bool = loose > 0.0 if _finger_left[i] else empty_r
		if not empty and _finger_ease_s <= 0.0:
			_finger_seen[i] = now
			continue
		var to: Quaternion = now
		if empty and _finger_posed[i] == 0:
			var deg: float = _relaxed_deg[i] + TIGHT_DEG * _squeeze + BREATHE_DEG * sin(_time * TAU * BREATHE_HZ + _phase[4] + float(i / 3))
			to = now.slerp(sk.get_bone_rest(_fingers[i]).basis.get_rotation_quaternion() * Quaternion(Vector3.RIGHT, deg_to_rad(deg)), w)
		_finger_seen[i] = _finger_seen[i].slerp(to, k if empty else k_held)
		sk.set_bone_pose_rotation(_fingers[i], _finger_seen[i])


static func _posed_by(anim: Animation) -> Dictionary:
	if anim == null:
		return {}
	var id: int = anim.get_instance_id()
	if not _posed.has(id):
		var out: Dictionary = {}
		for i: int in range(anim.get_track_count()):
			if anim.track_get_type(i) == Animation.TYPE_ROTATION_3D:
				out[String(anim.track_get_path(i).get_concatenated_subnames())] = true
		_posed[id] = out
	return _posed[id]


## One spring: the bone's world rotation follows `target` (skeleton space) late and a little past it, never more than `cap_deg` off.
func _trail(t: FightMotionTuning, i: int, to_world: Quaternion, target: Quaternion, accel: Vector3, delta: float, hz: float, cap_deg: float, amount: float) -> Quaternion:
	var goal: Quaternion = (to_world * target).normalized()
	if not _spring_set:
		_spring_q[i] = goal
		_spring_w[i] = Vector3.ZERO
	var q: Quaternion = _spring_q[i]
	var v: Vector3 = _spring_w[i]
	var wn: float = TAU * hz
	var left: float = minf(delta, 0.1)
	while left > 0.0:
		var h: float = minf(left, MAX_STEP_S)
		left -= h
		var swing: Vector3 = (q * Vector3.UP).cross(-accel) * t.accel_gain / 0.3     # a bone runs along its own +Y; about 0.3 m long
		v += (turn_of(goal * q.inverse()) * wn * wn - v * 2.0 * t.arm_damping * wn + swing) * h
		q = (quat_of(v * h) * q).normalized()
	var off: Vector3 = turn_of(q * goal.inverse())
	var cap: float = deg_to_rad(cap_deg)
	var far: float = off.length()
	if far > cap * HARD_CAP:                             # a blow faster than the spring can follow: the state is held within reach
		q = quat_of(off.limit_length(cap * HARD_CAP)) * goal
		v *= 0.8
		far = cap * HARD_CAP
	_spring_q[i] = q
	_spring_w[i] = v
	if far > 0.000001:
		off *= cap * tanh(far / cap) / far                # what is seen closes on the cap softly, with no step in speed
	return to_world.inverse() * (quat_of(off * amount) * goal)
