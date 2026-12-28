class_name DreamSleeperPose
extends SkeletonModifier3D
## What a sleeper's arms, back and head do: the slow work of their day without a sound, the left hand holding a candle,
## the head bowed and turning a little after the player. Directions are in the skeleton's frame (the body faces +Z, its
## left is +X).
##
## Up to KNEAD the arms, back and head are laid over the idle or sitting clip. From HAUL on the whole body is posed from
## its bind pose: DreamSleeperWork says where hips, feet and hands are, here they are solved for this body's bones, so
## the clip only has a say in the fingers (DreamSleeperTools closes them and stops it).

enum Act { SIT, HAMMER, SWEEP, SMOOTH, PRAY, GATHER, KNEAD, HAUL, DIG, CHOP, WASH, SPIN, STIR, SCRAPE, SOW, OFFER, KNOCK,
		RING, WATCH, AWAKE }

enum Bone { ROOT, PELVIS, SPINE_1, SPINE_2, SPINE_3, NECK, HEAD, CLAVICLE_L, UPPER_L, LOWER_L, HAND_L, CLAVICLE_R, UPPER_R,
		LOWER_R, HAND_R, THIGH_L, CALF_L, FOOT_L, THIGH_R, CALF_R, FOOT_R }

const BONES: PackedStringArray = ["root", "pelvis", "spine_01", "spine_02", "spine_03", "neck_01", "Head", "clavicle_l",
		"upperarm_l", "lowerarm_l", "hand_l", "clavicle_r", "upperarm_r", "lowerarm_r", "hand_r", "thigh_l", "calf_l", "foot_l",
		"thigh_r", "calf_r", "foot_r"]
## Whose child each of them is.
const PARENTS: PackedInt32Array = [0, 0, 1, 2, 3, 4, 5, 4, 7, 8, 9, 4, 11, 12, 13, 1, 15, 16, 1, 18, 19]
const TURN_MAX: float = 0.75
const TURN_MAX_AWAKE: float = 1.2
const HELP_LOW: float = 0.08                # AWAKE: what loins and chest turn along with the head, of its turn
const HELP_HIGH: float = 0.16
const HANGING: float = 0.975                # ...and how straight the arms hang, of their length
const BOW: float = 0.26
## The middle of the closed fist in the right hand's bone (the left's is its mirror image), and how far a shaft may lie
## aslant in it (sine).
const FIST: Vector3 = Vector3(-0.032, 0.088, 0.01)
const ASLANT: float = 0.5
const REACH: float = 0.992                 # an arm is never quite straight
const REACH_LEG: float = 0.9985
const EASY_REACH: float = 0.95            # of the arm's length: beyond it the body goes along
const STEP_IN: float = 0.09
const HEAD_ON_CHEST: float = 1.2           # the furthest the head turns on the chest

var act: Act = Act.SIT
var bare: bool = false              # WATCH with nothing to lean on: the right arm hangs (DreamTownShadow)
var time: float = 0.0
var turn: float = 0.0               # where the head is turned (radians, left positive)
var lift: float = 0.0               # ...and how far it comes up out of the bow
## No two at the same work move in step: where in it they are (seconds) and how fast they go (DreamSleeperTools.vary).
var phase: float = 0.0
var pace: float = 1.0
var size: float = 1.0               # metres to one unit of the skeleton
# Where the hands and the right elbow ended up (skeleton frame): a modifier's pose is gone again once the skin is
# drawn, so what the hands hold must be told here.
var hand_l: Vector3 = Vector3.ZERO
var hand_r: Vector3 = Vector3.ZERO
var elbow_r: Vector3 = Vector3.ZERO
# From HAUL on also: the held thing, what hangs from the belt and what is tucked under the arm (from the bind pose to now).
var tool: Transform3D = Transform3D.IDENTITY
var belt: Transform3D = Transform3D.IDENTITY
var chest: Transform3D = Transform3D.IDENTITY
var work: DreamSleeperWork = null
var strain: float = 0.0             # how much of its length the longest stretched arm would have needed (over 1: too far)

var _skeleton: Skeleton3D = null
var _bones: PackedInt32Array = []
# The bind pose, in the skeleton's frame: how each bone stands, the way to it from its parent and how far that is.
var _rest: Array[Basis] = []
var _way: PackedVector3Array = []
var _length: PackedFloat32Array = []
var _root: Transform3D = Transform3D.IDENTITY      # from the skeleton's frame into the root bone's
var _from_belt: Vector3 = Vector3.ZERO             # where hips and loins are in the bind pose
var _from_chest: Vector3 = Vector3.ZERO
var _ankle: float = 0.0
var _elbow: Vector3 = Vector3.ZERO  # results of _reach
var _wrist: Vector3 = Vector3.ZERO
var _hinge: Vector3 = Vector3.ZERO


## How far this one's head may turn after the player.
static func turn_max(for_act: Act) -> float:
	return TURN_MAX_AWAKE if for_act == Act.AWAKE else TURN_MAX


## Whether the whole body is posed here, not only arms, back and head over a clip.
static func is_whole(for_act: Act) -> bool:
	return for_act >= Act.HAUL


func _process_modification() -> void:
	var sk: Skeleton3D = get_skeleton()
	if sk == null:
		return
	if sk != _skeleton:
		_bind(sk)
	if is_whole(act):
		_pose_whole(sk)
		return
	if act == Act.SIT:                  # his clips do the rest
		for bone: Bone in [Bone.NECK, Bone.HEAD]:
			_turn_bone(sk, bone, Basis(Vector3.UP, turn * 0.5))
		return
	var t: float = time
	var slow: float = sin(t * 0.9)
	var lean: float = 0.04
	var twist: float = 0.0
	match act:
		Act.HAMMER:
			# up slowly, down fast, and it stays a moment
			var k: float = fposmod(t, 2.6) / 2.6
			var high: float = smoothstep(0.1, 0.7, k) * (1.0 - smoothstep(0.76, 0.84, k))
			_arm(sk, Bone.UPPER_R, Vector3(-0.3, -0.75, 0.45).lerp(Vector3(-0.55, -0.1, 0.2), high),
					Vector3(0.15, -0.35, 0.95).lerp(Vector3(0.05, 0.95, 0.3), high))
			lean = 0.26 - 0.14 * high
		Act.SWEEP:
			_arm(sk, Bone.UPPER_R, Vector3(-0.15, -0.9, 0.3 + 0.15 * slow), Vector3(0.45 + 0.35 * slow, -0.55, 0.65))
			lean = 0.3
			twist = 0.22 * slow
		Act.SMOOTH:
			_arm(sk, Bone.UPPER_R, Vector3(-0.2, -0.75, 0.6), Vector3(0.15 - 0.45 * slow, -0.45, 0.85))
			lean = 0.34
			twist = 0.1 * slow
		Act.GATHER:
			var reach: float = 0.5 + 0.5 * sin(t * 0.55)
			_arm(sk, Bone.UPPER_R, Vector3(-0.15, -0.85, 0.5),
					Vector3(0.1, -0.9, 0.35).lerp(Vector3(0.1, -0.35, 0.9), 1.0 - reach))
			lean = 0.22 + 0.32 * reach
		Act.KNEAD:
			var push: float = sin(t * 2.1)
			_arm(sk, Bone.UPPER_R, Vector3(-0.22, -0.8, 0.4 + 0.22 * push), Vector3(0.18, -0.42 - 0.12 * push, 0.88))
			lean = 0.26 + 0.07 * push
		Act.PRAY:
			_arm(sk, Bone.UPPER_R, Vector3(-0.22, -0.9, 0.3), Vector3(0.55, 0.22, 0.75))
			lean = 0.06
	if act == Act.PRAY:
		_arm(sk, Bone.UPPER_L, Vector3(0.22, -0.9, 0.3), Vector3(-0.55, 0.22, 0.75))
	else:
		_arm(sk, Bone.UPPER_L, Vector3(0.28, -0.93, 0.18), Vector3(-0.12, 0.06, 1.0))
	_turn_bone(sk, Bone.SPINE_1, Basis(Vector3.RIGHT, lean * 0.5) * Basis(Vector3.UP, twist * 0.5))
	_turn_bone(sk, Bone.SPINE_3, Basis(Vector3.RIGHT, lean * 0.5) * Basis(Vector3.UP, twist * 0.5))
	var bow: float = BOW - 0.14 * lift - (lean * 0.5 if act != Act.PRAY else 0.0)
	for bone: Bone in [Bone.NECK, Bone.HEAD]:
		_turn_bone(sk, bone, Basis(Vector3.UP, turn * 0.5) * Basis(Vector3.RIGHT, bow * 0.5))
	hand_l = _origin(sk, Bone.HAND_L)
	hand_r = _origin(sk, Bone.HAND_R)
	elbow_r = _origin(sk, Bone.LOWER_R)


## The bones and the bind pose, looked up once.
func _bind(sk: Skeleton3D) -> void:
	_skeleton = sk
	_bones.clear()
	_rest.clear()
	_way.clear()
	_length.clear()
	var at: PackedVector3Array = []
	for i: int in range(BONES.size()):
		var b: int = sk.find_bone(BONES[i])
		var stands: Transform3D = sk.get_bone_global_rest(b) if b >= 0 else Transform3D.IDENTITY
		at.append(stands.origin)
		_bones.append(b)
		_rest.append(stands.basis)
		_way.append(at[i] - at[PARENTS[i]])
		_length.append(_way[i].length())
		if i == Bone.ROOT:
			_root = stands.affine_inverse()
	_from_belt = at[Bone.PELVIS]
	_from_chest = at[Bone.SPINE_2]
	_ankle = at[Bone.FOOT_L].y


# --- over a clip ------------------------------------------------------------------------------------

func _origin(sk: Skeleton3D, bone: Bone) -> Vector3:
	return sk.get_bone_global_pose(_bones[bone]).origin if _bones[bone] >= 0 else Vector3.ZERO


## `upper` arm bone and the two after it: the arm's two halves along these directions.
func _arm(sk: Skeleton3D, bone: Bone, upper: Vector3, lower: Vector3) -> void:
	_aim(sk, _bones[bone], _bones[bone + 1], upper)
	_aim(sk, _bones[bone + 1], _bones[bone + 2], lower)


## Swings bone `b` (with all below it) until its child `c` lies along `dir`.
func _aim(sk: Skeleton3D, b: int, c: int, dir: Vector3) -> void:
	if b < 0 or c < 0:
		return
	var at: Transform3D = sk.get_bone_global_pose(b)
	var now: Vector3 = (sk.get_bone_global_pose(c).origin - at.origin).normalized()
	var swing: Quaternion = Quaternion(now, dir.normalized())
	sk.set_bone_global_pose(b, Transform3D(Basis(swing) * at.basis, at.origin))


func _turn_bone(sk: Skeleton3D, bone: Bone, by: Basis) -> void:
	var b: int = _bones[bone]
	if b < 0:
		return
	var at: Transform3D = sk.get_bone_global_pose(b)
	sk.set_bone_global_pose(b, Transform3D(by * at.basis, at.origin))


# --- the whole body ---------------------------------------------------------------------------------

## A turn: to the left, then forward, then leaning to the right.
static func _turned(v: Vector3) -> Basis:
	return Basis(Vector3.UP, v.y) * Basis(Vector3.RIGHT, v.x) * Basis(Vector3.BACK, v.z)


## Every bone here is carried by a turn away from the bind pose (`t_...`), its parent's times its own.
func _pose_whole(sk: Skeleton3D) -> void:
	if work == null:
		work = DreamSleeperWork.new()
	var w: DreamSleeperWork = work
	w.set_to(act, phase + time * pace, lift)
	var hanging: bool = bare and act == Act.WATCH
	if hanging:
		w.flat = true
		w.hand = Vector3(-0.045, -0.088, 0.03)
		w.fingers = Vector3(0.03, -1.0, 0.1)
		w.axis = Vector3(1.0, 0.0, -0.25)
		w.elbow = Vector3(-0.35, 0.0, -1.0)
		w.gaze.x = 0.0
	var awake: bool = act == Act.AWAKE
	# the back
	var t_hips: Basis = _turned(w.tilt)
	var t_1: Basis = t_hips * _turned(w.low * 0.6 + Vector3(0.0, HELP_LOW * turn if awake else 0.0, 0.0))
	var t_2: Basis = t_1 * _turned(w.low * 0.4 + w.high * 0.35)
	var t_3: Basis = t_2 * _turned(w.high * 0.65 + Vector3(0.0, HELP_HIGH * turn if awake else 0.0, 0.0))
	var at_1: Vector3 = w.hips + t_hips * _way[Bone.SPINE_1]
	var at_2: Vector3 = at_1 + t_1 * _way[Bone.SPINE_2]
	var at_3: Vector3 = at_2 + t_2 * _way[Bone.SPINE_3]
	var t_right: Basis = t_3 * Basis(Vector3.BACK, -w.shrug)
	var shoulder: Vector3 = at_3 + t_3 * _way[Bone.CLAVICLE_R] + t_right * _way[Bone.UPPER_R]
	# whose arm is too short for it goes nearer with the whole body
	var nearer: Vector3 = Vector3.ZERO if awake or hanging else _nearer(shoulder, w)
	var hips: Vector3 = w.hips + nearer
	shoulder += nearer
	at_2 += nearer
	at_3 += nearer
	sk.set_bone_pose_position(_bones[Bone.PELVIS], _root * hips)
	_put(sk, Bone.PELVIS, _rest[Bone.ROOT], t_hips * _rest[Bone.PELVIS])
	_carry(sk, Bone.SPINE_1, Bone.PELVIS, t_hips, t_1)
	_carry(sk, Bone.SPINE_2, Bone.SPINE_1, t_1, t_2)
	_carry(sk, Bone.SPINE_3, Bone.SPINE_2, t_2, t_3)
	# the head goes where it looks, whatever the back does; who is looked at gets the face, shut eyes and all
	var chest_yaw: float = atan2(t_3.z.x, t_3.z.z)
	var yaw: float = clampf(w.gaze.y + turn - chest_yaw, -HEAD_ON_CHEST, HEAD_ON_CHEST) + chest_yaw
	var pitch: float = w.gaze.x if awake else lerpf(w.gaze.x, minf(w.gaze.x * 0.6, 0.5), lift)
	var t_head: Basis = _turned(Vector3(pitch, yaw, w.gaze.z))
	var t_neck: Basis = Basis(Quaternion(t_3).slerp(Quaternion(t_head), 0.45))
	_carry(sk, Bone.NECK, Bone.SPINE_3, t_3, t_neck)
	_carry(sk, Bone.HEAD, Bone.NECK, t_neck, t_head)
	# the arms
	strain = 0.0
	_carry(sk, Bone.CLAVICLE_R, Bone.SPINE_3, t_3, t_right)
	if awake or hanging:
		w.hand += shoulder + Vector3.DOWN * (_length[Bone.LOWER_R] + _length[Bone.HAND_R]) * HANGING
	var held: Vector3 = _hand(sk, Bone.UPPER_R, t_right, shoulder, w.hand, w.axis, w.fingers, w.flat, w.elbow, FIST)
	hand_r = _wrist
	elbow_r = _elbow
	shoulder = at_3 + t_3 * (_way[Bone.CLAVICLE_L] + _way[Bone.UPPER_L])
	_carry(sk, Bone.CLAVICLE_L, Bone.SPINE_3, t_3, t_3)
	if awake:
		w.left += shoulder + Vector3.DOWN * (_length[Bone.LOWER_L] + _length[Bone.HAND_L]) * HANGING
	var candle: Vector3 = _hand(sk, Bone.UPPER_L, t_3, shoulder, w.left, Vector3(-w.axis.x, w.axis.y, w.axis.z) if awake
			else Vector3.UP, Vector3(-w.fingers.x, w.fingers.y, w.fingers.z), awake, w.elbow_l, Vector3(-FIST.x, FIST.y, FIST.z))
	# DreamSleeper stands the candle a little above and before the hand's bone: from there it must come out in the fist
	hand_l = candle - Vector3(0.0, 0.05, 0.05) / size
	# the legs
	_leg(sk, Bone.THIGH_L, t_hips, hips, w.foot_l)
	_leg(sk, Bone.THIGH_R, t_hips, hips, w.foot_r)
	tool = Transform3D(w.tool.basis, w.tool.origin + held - w.hand)
	belt = Transform3D(t_hips, hips - t_hips * _from_belt)
	chest = Transform3D(t_2, at_2 - t_2 * _from_chest)


## What is missing to the right hand's place with the arm bent a little (at most STEP_IN), as a way to go.
func _nearer(shoulder: Vector3, w: DreamSleeperWork) -> Vector3:
	var way: Vector3 = w.hand - (w.fingers.normalized() * FIST.y if w.flat else Vector3.ZERO) - shoulder
	var far: float = way.length()
	var arm: float = _length[Bone.LOWER_R] + _length[Bone.HAND_R]
	var over: float = far - (0.0 if w.flat else FIST.y) - arm * EASY_REACH
	over = (over + sqrt(over * over + 0.0004)) * 0.5         # sets in softly
	return way / maxf(far, 0.001) * minf(over, STEP_IN)


func _carry(sk: Skeleton3D, bone: Bone, parent: Bone, t_parent: Basis, t: Basis) -> void:
	_put(sk, bone, t_parent * _rest[parent], t * _rest[bone])


func _put(sk: Skeleton3D, bone: Bone, parent: Basis, basis_: Basis) -> void:
	sk.set_bone_pose_rotation(_bones[bone], Quaternion(parent.transposed() * basis_))


## Two bones of these lengths from `from` to `to`, bending toward `pole`: fills _elbow, _wrist (short of `to` when that
## is too far) and _hinge, the axis about which they bend.
func _reach(from: Vector3, to: Vector3, upper: float, lower: float, pole: Vector3, most: float = REACH) -> void:
	var way: Vector3 = to - from
	var far: float = way.length()
	var dir: Vector3 = way / maxf(far, 0.001)
	strain = maxf(strain, far / (upper + lower))
	far = clampf(far, absf(upper - lower) + 0.04, (upper + lower) * most)
	var side: Vector3 = (pole - dir * pole.dot(dir)).normalized()
	var along: float = (upper * upper - lower * lower + far * far) / (2.0 * far)
	_elbow = from + dir * along + side * sqrt(maxf(upper * upper - along * along, 0.0))
	_wrist = from + dir * far
	_hinge = side.cross(dir)


## The arm from `bone` (its upper arm) on, so that its fist (or palm) is at `at`. Gives back where that ended up.
func _hand(sk: Skeleton3D, bone: Bone, t_parent: Basis, shoulder: Vector3, at: Vector3, axis: Vector3, fingers: Vector3,
		flat: bool, pole: Vector3, fist: Vector3) -> Vector3:
	var upper: float = _length[bone + 1]
	var lower: float = _length[bone + 2]
	var x: Vector3
	var y: Vector3
	var z: Vector3
	if flat:
		y = fingers.normalized()
		x = axis * (1.0 if fist.x > 0.0 else -1.0)
		x = (x - y * x.dot(y)).normalized()
		z = x.cross(y)
	else:
		# the fist closes round the shaft; the hand goes on in the forearm's direction as far as the grip allows
		var before: float = strain
		_reach(shoulder, at - (at - shoulder).normalized() * fist.y, upper, lower, pole)
		strain = before
		var along: Vector3 = (at - _elbow).normalized()
		var grip: Vector3 = axis.normalized()
		var off: float = along.dot(grip)
		var square: Vector3 = (along - grip * off).normalized()
		off = clampf(off, -ASLANT, ASLANT)
		y = square * sqrt(1.0 - off * off) + grip * off
		z = (grip - y * grip.dot(y)).normalized()
		x = y.cross(z)
	var hand: Basis = Basis(x, y, z)
	_reach(shoulder, at - hand * fist, upper, lower, pole)
	var u: Vector3 = (_elbow - shoulder).normalized()
	var l: Vector3 = (_wrist - _elbow).normalized()
	var b_upper: Basis = Basis(_hinge, u, _hinge.cross(u))
	var b_lower: Basis = Basis(_hinge, l, _hinge.cross(l))
	# the forearm takes half of the hand's roll, or the wrist is wrung like a cloth
	var roll: float = b_lower.z.signed_angle_to(hand.z - l * hand.z.dot(l), l)
	b_lower = Basis(l, roll * 0.5) * b_lower
	_put(sk, bone, t_parent * _rest[bone - 1], b_upper)
	_put(sk, (bone + 1) as Bone, b_upper, b_lower)
	_put(sk, (bone + 2) as Bone, b_lower, hand)
	return _wrist + hand * fist


## The leg from `bone` (its thigh) on: the foot stays where it stands (`foot`: x, how far turned to the left, z).
func _leg(sk: Skeleton3D, bone: Bone, t_hips: Basis, hips: Vector3, foot: Vector3) -> void:
	var t_foot: Basis = Basis(Vector3.UP, foot.y)
	var hip: Vector3 = hips + t_hips * _way[bone]
	var before: float = strain
	_reach(hip, Vector3(foot.x, _ankle, foot.z), _length[bone + 1], _length[bone + 2], t_foot.z, REACH_LEG)
	strain = before
	var u: Vector3 = (_elbow - hip).normalized()
	var l: Vector3 = (_wrist - _elbow).normalized()
	var b_upper: Basis = Basis(_hinge, u, _hinge.cross(u))
	var b_lower: Basis = Basis(_hinge, l, _hinge.cross(l))
	_put(sk, bone, t_hips * _rest[Bone.PELVIS], b_upper)
	_put(sk, (bone + 1) as Bone, b_upper, b_lower)
	_put(sk, (bone + 2) as Bone, b_lower, t_foot * _rest[bone + 2])
