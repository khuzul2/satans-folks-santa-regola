class_name SecondHand
extends RefCounted
## The left hand of a fighter whose stance holds the weapon in both hands (the villager's pitchfork, the watchman's sword). Joints turned from one
## clip to the next, and recorded steps under a held weapon, carry the two arms on ways of their own: the left hand would float beside the shaft.
## PoseInertia runs this last, on the pose it made: the left arm is bent (two bones) so that the hand is where the clip has it on the shaft, seen
## from the right hand that carries the weapon. The steps of the stance hold as the stance does. A clip that lets the shaft go (a reel, a thrust
## with one hand) lets it go here too: the clip's own pose says so, no list. From one place on the shaft to another the hand slides.

const LEFT: Array[StringName] = [&"clavicle_l", &"upperarm_l", &"lowerarm_l", &"hand_l"]
const RIGHT: Array[StringName] = [&"clavicle_r", &"upperarm_r", &"lowerarm_r", &"hand_r"]
const KNUCKLES: Array[StringName] = [&"index_01_l", &"middle_01_l", &"ring_01_l", &"pinky_01_l"]
const THUMB: StringName = &"thumb_01_l"
const PALM_SHARE: float = 0.85           # a held shaft lies this far from the wrist to the knuckles...
const PALM_UNDER_M: float = 0.03         # ...and this far under them (Body._palm_l in tools/forge/enemy_blows.py)
const ON_M: float = 0.03                 # a palm this near the shaft holds it...
const OFF_M: float = 0.07                # ...until it is this far off
const GRIP_M: float = 0.4                # the hand holds within this of the stance's place: a palm beside the blade holds nothing
const BUILD_M: float = 0.12              # a body of another build than the clips were made for (the village woman) is off by up to this in its stance
const CHANGE_S: float = 0.4              # the arm goes over from the clip's to the shaft and back in this time
const GRAB_S: float = 0.35               # a slide along the shaft that no change of clip gives a time
const FIST_S: float = 0.2                # the fingers close and open over this
const REACH: float = 0.95                # of the arm's length: farther off, the hand slides along the shaft toward the shoulder
const LOST: float = 1.12                 # a shaft that is this far off altogether is let go, and taken again within the arm's length
const APART_M: float = 0.085             # ...but no nearer to the right hand than this
const SOFT_APART_M: float = 0.1
const SOFT_CHORD: float = 0.3            # how early the slide begins, as shares of the reach
const SOFT_SLIDE: float = 0.5            # (less, and a pole that swings past makes the hand dart)
const BENT: float = 0.93                 # an arm longer than this nears its full length softly: the elbow never snaps straight...
const LONGEST: float = 0.99              # ...and never is
const EASY_DEG: float = 25.0             # a wrist bent farther than this...
const ASKEW_DEG: float = 22.0            # ...lets the hand lie askew on the shaft by up to this
const MIN_BEND_M: float = 0.02           # an arm this straight has no plane of its own: it takes the clip's

var free: bool = false                   # nothing is held (disarmed), or the body is not its own

var _weapon: Transform3D                 # its place on the right hand of a clip; +Y along the shaft
var _palm: Vector3                       # in the frame of the left hand...
var _knuckles: Vector3                   # ...and the way the hand points
var _l: PackedInt32Array = PackedInt32Array()
var _r: PackedInt32Array = PackedInt32Array()
var _build_m: float = 0.0                # how far the palm is off the shaft in the stance's clip, by this body's build
var _stance_at: Vector3                  # the palm in the frame of the right hand, in the stance...
var _stance_turn: Quaternion             # ...and how the left hand is turned there
var _steps: Array[Animation] = []        # the clips that hold as the stance does
var _fist: Dictionary[int, Quaternion] = {}     # finger bone -> its turn in the stance
var _clip: Animation                     # the clip looked at last
var _on: bool = false                    # it holds...
var _held: bool = false                  # ...and the arm reaches it
var _goal_at: Vector3
var _goal_turn: Quaternion
var _bend: Vector3                       # where the clip's elbow points
var _grip: float = 0.0                   # how far the fingers are closed
var _seen: Array[Quaternion] = []        # upper arm, forearm and hand as they were seen last...
var _seen_before: Array[Quaternion] = [] # ...and the tick before
var _seen_dt: float = 1.0 / 60.0
var _off: PackedVector3Array = PackedVector3Array([Vector3.ZERO, Vector3.ZERO, Vector3.ZERO])     # an arm that goes over: how far it was off...
var _off_v: PackedVector3Array = PackedVector3Array([Vector3.ZERO, Vector3.ZERO, Vector3.ZERO])   # ...and its speed
var _over_s: float = CHANGE_S            # since it began to
var _first: bool = false                 # that was in the last tick
var _at: Vector3                         # what was made last...
var _turn: Quaternion = Quaternion.IDENTITY
var _from_at: Vector3                    # ...and where the slide began
var _from_turn: Quaternion = Quaternion.IDENTITY
var _since_s: float = 0.0
var _slide_s: float = GRAB_S


## The hand of a body with the fighting stance `stance`; null when the stance holds the weapon in one hand. `weapon` as ActorGrip.weapon_place_in_clip.
static func of(sk: Skeleton3D, stance: Animation, weapon: Transform3D, steps: Array[Animation]) -> SecondHand:
	if sk == null or stance == null:
		return null
	var out: SecondHand = SecondHand.new()
	for i: int in range(LEFT.size()):
		out._l.append(sk.find_bone(LEFT[i]))
		out._r.append(sk.find_bone(RIGHT[i]))
	if out._l.has(-1) or out._r.has(-1) or sk.find_bone(THUMB) < 0 or sk.get_bone_parent(out._l[0]) != sk.get_bone_parent(out._r[0]):
		return null
	out._weapon = Transform3D(weapon.basis.orthonormalized(), weapon.origin)
	out._palm = _palm_of(sk)
	out._knuckles = sk.get_bone_rest(sk.find_bone(KNUCKLES[1])).origin.normalized()
	var turns: Dictionary[int, Quaternion] = {}
	for i: int in range(stance.get_track_count()):
		if stance.track_get_type(i) == Animation.TYPE_ROTATION_3D:
			turns[sk.find_bone(String(stance.track_get_path(i).get_concatenated_subnames()))] = stance.rotation_track_interpolate(i, 0.0)
	var chains: Array[Transform3D] = []
	for chain: PackedInt32Array in [out._l, out._r]:
		var x: Transform3D = Transform3D.IDENTITY
		for bone: int in chain:
			var turn: Quaternion = turns.get(bone, sk.get_bone_rest(bone).basis.get_rotation_quaternion())
			x *= Transform3D(Basis(turn), sk.get_bone_rest(bone).origin)
		chains.append(x)
	var seen: Transform3D = chains[1].affine_inverse() * chains[0]
	out._stance_at = seen * out._palm
	out._stance_turn = seen.basis.get_rotation_quaternion()
	out._build_m = out._off_shaft(out._stance_at)
	if out._build_m > BUILD_M:
		return null
	out._stance_at = out._onto_shaft(out._stance_at)
	out._steps = steps
	for bone: int in turns:
		if bone >= 0 and _under(sk, bone, out._l[3]):
			out._fist[bone] = turns[bone]
	return out


static func _under(sk: Skeleton3D, bone: int, above: int) -> bool:
	var at: int = sk.get_bone_parent(bone)
	while at >= 0 and at != above:
		at = sk.get_bone_parent(at)
	return at == above


static func _palm_of(sk: Skeleton3D) -> Vector3:
	var mid: Vector3 = Vector3.ZERO
	for n: StringName in KNUCKLES:
		mid += sk.get_bone_rest(sk.find_bone(n)).origin * 0.25
	var across: Vector3 = (sk.get_bone_rest(sk.find_bone(KNUCKLES[0])).origin - sk.get_bone_rest(sk.find_bone(KNUCKLES[3])).origin).normalized()
	var thumb: Vector3 = sk.get_bone_rest(sk.find_bone(THUMB)).origin
	thumb -= mid * (thumb.dot(mid) / mid.length_squared())
	return mid * PALM_SHARE + (thumb - across * thumb.dot(across)).normalized() * PALM_UNDER_M


func _onto_shaft(palm: Vector3) -> Vector3:
	return _weapon.origin + _weapon.basis.y * _place(palm)


func _off_shaft(palm: Vector3) -> float:
	return palm.distance_to(_onto_shaft(palm))


## On the part of the shaft where the second hand belongs: on its own side of the right hand, no farther from the stance's place than GRIP_M.
func _on_grip(palm: Vector3) -> bool:
	var at: float = _place(palm)
	var own: float = _place(_stance_at)
	return at * own > 0.0 and absf(at - own) < GRIP_M


## How far along the shaft, from the right hand.
func _place(palm: Vector3) -> float:
	return (palm - _weapon.origin).dot(_weapon.basis.y)


func reset() -> void:
	_grip = 0.0
	_on = false
	_held = false
	_over_s = CHANGE_S
	_seen.clear()
	_clip = null


## The clip has changed; the body is all the new one's after `settle_s`.
func cut(settle_s: float) -> void:
	_from_at = _at
	_from_turn = _turn
	_since_s = 0.0
	_slide_s = maxf(settle_s, 0.02)


func _chain(sk: Skeleton3D, bones: PackedInt32Array) -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	var x: Transform3D = Transform3D.IDENTITY
	for bone: int in bones:
		x *= Transform3D(Basis(sk.get_bone_pose_rotation(bone)), sk.get_bone_pose_position(bone))
		out.append(x)
	return out


## Reads how the clip holds the weapon: the bones have its own pose now.
func look(sk: Skeleton3D, clip: Animation) -> void:
	var l: Array[Transform3D] = _chain(sk, _l)
	_bend = _off_line(l[1].origin, l[2].origin, l[3].origin)
	var was: bool = _on
	if clip != _clip:                        # (where no cut comes from PoseInertia, as in a crossfade once the fight is over, the hand still slides)
		_clip = clip
		cut(GRAB_S)
	if _steps.has(clip):
		_on = true
		_goal_at = _stance_at
		_goal_turn = _stance_turn
	else:
		var seen: Transform3D = _chain(sk, _r)[3].affine_inverse() * l[3]
		var palm: Vector3 = seen * _palm
		_on = _off_shaft(palm) < _build_m + (OFF_M if was else ON_M) and _on_grip(palm)
		if _on:
			_goal_at = _onto_shaft(palm)
			_goal_turn = seen.basis.get_rotation_quaternion()
	if free:
		_on = false


static func _off_line(from: Vector3, mid: Vector3, to: Vector3) -> Vector3:
	var along: Vector3 = (to - from).normalized()
	return (mid - from) - along * (mid - from).dot(along)


## Bends the left arm of the finished pose: `amount` 0..1 of it. Taking hold and letting go, the arm goes over from one to the other as a body does
## from clip to clip in PoseInertia: with the speed it has, on the path of least jerk.
func hold(sk: Skeleton3D, delta: float, amount: float) -> void:
	var own: Array[Quaternion] = _turns(sk)
	var l: Array[Transform3D] = _chain(sk, _l)
	var r: Transform3D = _chain(sk, _r)[3]
	var shaft: Vector3 = (r.basis * _weapon.basis.y).normalized()
	var held: bool = _on and _away(l, r, shaft) < (LOST if _held else 1.0)
	if held != _held and delta > 0.0:
		if held:
			_at = _goal_at
			_turn = _goal_turn
			cut(GRAB_S)
		_held = held
		_over_s = 0.0 if not _seen.is_empty() else CHANGE_S
	_grip = move_toward(_grip, 1.0 if _held else 0.0, delta / FIST_S)
	_since_s += delta
	var to: Array[Quaternion] = own
	if _held:
		var s: float = minf(_since_s / _slide_s, 1.0)
		var e: float = s * s * s * (10.0 - s * (15.0 - 6.0 * s))
		_at = _from_at.lerp(_goal_at, e)
		_turn = _from_turn.slerp(_goal_turn, e)
		to = _bent(l, r, shaft)
	var out: Array[Quaternion] = _carried(to, delta)
	for i: int in range(3):
		sk.set_bone_pose_rotation(_l[i + 1], own[i].slerp(out[i], amount))
	for bone: int in _fist:
		sk.set_bone_pose_rotation(bone, sk.get_bone_pose_rotation(bone).slerp(_fist[bone], smoothstep(0.0, 1.0, _grip) * amount))
	if delta > 0.0:
		_seen_before = _seen if not _seen.is_empty() else out
		_seen = out
		_seen_dt = delta


func _turns(sk: Skeleton3D) -> Array[Quaternion]:
	return [sk.get_bone_pose_rotation(_l[1]), sk.get_bone_pose_rotation(_l[2]), sk.get_bone_pose_rotation(_l[3])]


## `to`, and what is left of the way there since the hand took hold or let go.
func _carried(to: Array[Quaternion], delta: float) -> Array[Quaternion]:
	if _over_s >= CHANGE_S:
		return to
	var ahead: float = minf(delta, PoseInertia.AHEAD_S)
	var part: Vector2 = PoseInertia.left_of(_over_s, CHANGE_S)
	var out: Array[Quaternion] = []
	for i: int in range(3):
		if _over_s <= 0.0 and delta > 0.0:                       # the first tick of it: one more at the speed seen...
			_off_v[i] = PoseInertia.turn_of(_seen[i] * _seen_before[i].inverse()) / _seen_dt
			_off[i] = PoseInertia.turn_of(PoseInertia.quat_of(_off_v[i] * ahead) * _seen[i] * to[i].inverse())
		elif _first and part.y > 0.0001 and delta > 0.0:         # ...and the second: what of that speed is not that of `to` itself
			_off_v[i] = (PoseInertia.turn_of(PoseInertia.quat_of(_off_v[i] * ahead) * _seen[i] * to[i].inverse()) - _off[i] * part.x) / part.y
		out.append((PoseInertia.quat_of(_off[i] * part.x + _off_v[i] * part.y) * to[i]).normalized())
	if delta > 0.0:
		_first = _over_s <= 0.0
	_over_s += delta
	return out


## The three joints of the arm `l` that holds the shaft of the right hand `r`.
func _bent(l: Array[Transform3D], r: Transform3D, shaft: Vector3) -> Array[Quaternion]:
	var turn: Quaternion = (r.basis.get_rotation_quaternion() * _turn).normalized()
	var joints: PackedVector3Array = _arm_to(l, r * _at - turn * _palm, shaft)
	turn = _least_bend(turn, shaft, joints[1] - joints[0]) * turn                 # the hand is free to turn round the shaft...
	turn = _ease_wrist(turn, joints[1] - joints[0]) * turn                        # ...a little askew on it where the wrist would bend too far...
	joints = _arm_to(l, r * _at - turn * _palm, shaft)                            # ...and the wrist goes with it
	var upper: Quaternion = Quaternion((l[2].origin - l[1].origin).normalized(), (joints[0] - l[1].origin).normalized()) * l[1].basis.get_rotation_quaternion()
	var fore: Quaternion = Quaternion((l[3].origin - l[2].origin).normalized(), (joints[1] - joints[0]).normalized()) * l[2].basis.get_rotation_quaternion()
	return [(l[0].basis.get_rotation_quaternion().inverse() * upper).normalized(), (upper.inverse() * fore).normalized(), (fore.inverse() * turn).normalized()]


## Elbow and wrist of the arm `l` when its wrist goes to `wrist` (or along the shaft to where the arm reaches).
func _arm_to(l: Array[Transform3D], wrist: Vector3, shaft: Vector3) -> PackedVector3Array:
	var shoulder: Vector3 = l[1].origin
	var upper: float = (l[2].origin - shoulder).length()
	var fore: float = (l[3].origin - l[2].origin).length()
	var place: float = _place(_at)                # along the shaft from the right hand, which the left one never runs into
	var slide: float = (_within(wrist, shaft, shoulder, (upper + fore) * REACH) - wrist).dot(shaft)
	var room: float = maxf(absf(place) - APART_M, 0.0)
	slide = _soft_min(slide, room, SOFT_APART_M) if place < 0.0 else -_soft_min(-slide, room, SOFT_APART_M)
	var way: Vector3 = wrist + shaft * slide - shoulder
	var share: float = way.length() / (upper + fore)
	if share > BENT:
		share = BENT + (LONGEST - BENT) * (1.0 - exp(-(share - BENT) / (LONGEST - BENT)))
	var far: float = maxf(share * (upper + fore), absf(upper - fore) + 0.02)
	way = way.normalized()
	var bend: Vector3 = _off_line(shoulder, l[2].origin, l[3].origin)
	bend = bend.lerp(_bend, smoothstep(MIN_BEND_M * 2.0, MIN_BEND_M, bend.length()))
	bend = Quaternion((l[3].origin - shoulder).normalized(), way) * bend
	bend = (bend - way * bend.dot(way)).normalized()
	var x: float = (upper * upper - fore * fore + far * far) / (2.0 * far)
	return PackedVector3Array([shoulder + way * x + bend * sqrt(maxf(upper * upper - x * x, 0.0)), shoulder + way * far])


## The turn round `shaft` that brings the hand into line with the forearm, as far as a turn round it can.
func _least_bend(turn: Quaternion, shaft: Vector3, fore: Vector3) -> Quaternion:
	var hand: Vector3 = turn * _knuckles
	hand -= shaft * hand.dot(shaft)
	var arm: Vector3 = fore.normalized()
	arm -= shaft * arm.dot(shaft)
	return Quaternion(shaft, hand.signed_angle_to(arm, shaft) * smoothstep(0.1, 0.4, arm.length()))


## The turn that takes from a bent wrist what is over EASY_DEG, as far as a grip can lie askew.
func _ease_wrist(turn: Quaternion, fore: Vector3) -> Quaternion:
	var hand: Vector3 = turn * _knuckles
	var axis: Vector3 = hand.cross(fore)
	var over: float = rad_to_deg(hand.angle_to(fore)) - EASY_DEG
	if over <= 0.0 or axis.length() < 0.0001:
		return Quaternion.IDENTITY
	return Quaternion(axis.normalized(), deg_to_rad(ASKEW_DEG * (1.0 - exp(-over / ASKEW_DEG))))


## Where a hand that wants to be at `at` can hold a shaft of the direction `shaft`: `at` itself, or nearer to the shoulder along the shaft when
## that is farther off than `reach`. Soft at the limit, so that a shaft that moves past it never makes the hand dart.
static func _within(at: Vector3, shaft: Vector3, shoulder: Vector3, reach: float) -> Vector3:
	var along: float = (at - shoulder).dot(shaft)
	var foot: Vector3 = at - shaft * along
	var left: float = reach * reach - (foot - shoulder).length_squared()
	var soft: float = pow(reach * SOFT_CHORD, 2.0)
	var most: float = sqrt(0.5 * (left + sqrt(left * left + soft * soft)))
	return foot + shaft * signf(along) * maxf(_soft_min(absf(along), most, reach * SOFT_SLIDE), 0.0)


## The smaller of two, rounded where they are less than `k` apart.
static func _soft_min(a: float, b: float, k: float) -> float:
	var near: float = maxf(k - absf(a - b), 0.0) / k
	return minf(a, b) - near * near * k * 0.25


## How far the shaft is from the shoulder at its nearest, as a share of the arm's length.
func _away(l: Array[Transform3D], r: Transform3D, shaft: Vector3) -> float:
	var from: Vector3 = r * _goal_at - (r.basis.get_rotation_quaternion() * _goal_turn).normalized() * _palm - l[1].origin
	return (from - shaft * from.dot(shaft)).length() / (l[1].origin.distance_to(l[2].origin) + l[2].origin.distance_to(l[3].origin))
