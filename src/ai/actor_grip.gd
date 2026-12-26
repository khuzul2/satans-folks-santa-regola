class_name ActorGrip
extends SkeletonModifier3D
## The hand of an actor closed round something it carries in every clip (P3-44: the torch). After the animation has set the pose, the finger
## joints get the authored fist of a HandGripDef, whatever the clip does with them, and the elbow (then the forearm and the wrist, for the
## rest) is bent so that the shaft stands: the clips were made for an empty hand that hangs or swings. The simulation of a ragdoll runs
## after it: the arm is then the body's, the fist stays closed. P3-50: the weapon hand is closed by the same node with `raises_arm` off:
## fingers and a small fixed turn of the wrist, until `let_go`.

var def: HandGripDef
var holding: bool = true                    # false: the arm is left to the clip (a fallen body); the fist stays closed
var moved: Transform3D = Transform3D.IDENTITY    # what the last update did to the forearm, in skeleton space
var mount: BoneAttachment3D                 # the carried torch (see hold_torch): its mount on the hand,
var mesh: Node3D                            # ...the shaft with its flame particles,
var flame: HeldFlame                        # ...and the light in the flame

var _carrier: Node3D
var _upper: int = -1
var _fore: int = -1
var _hand: int = -1
var _head: int = -1
var _fingers: PackedInt32Array = PackedInt32Array()
var _closed: Array[Quaternion] = []
var _joints: PackedVector3Array = PackedVector3Array()      # where the finger bones sit in a closed hand with a hand_shift; empty without one
var _below: Dictionary[int, bool] = {}      # the forearm and every bone after it
var _side: float = 1.0                      # 1 a left hand, -1 a right one
var _bend: float = 0.0                      # radians the elbow is turned by now
var _open: float = 0.0                      # ...and swung out, away from the face
var _open_v: float = 0.0                    # ...radians per second
var _twist: float = 0.0                     # ...and the palm turned
var _wrist: Quaternion = Quaternion.IDENTITY
var _hold: float = 1.0
var _gone: bool = false                     # let_go: the hand is empty
var _fist: float = 1.0                      # 1 closed, 0 the clip's fingers
var _tilt: Quaternion = Quaternion.IDENTITY # def.wrist_deg
var _tilt_from: Quaternion = Quaternion.IDENTITY   # the wrist the last tilt found...
var _tilt_left: Quaternion = Quaternion.IDENTITY   # ...and what it made of it
var _fresh: bool = true

const HOLD_FADE_S: float = 0.25
const TWIST_FORE: float = 0.5
const OPEN_STEPS: int = 8
const OPEN_OMEGA: float = 30.0              # rad/s of the critically damped spring the swing out follows
const OPEN_SIDE_KEEP: float = 0.15          # share of the forearm's length: nearer the turning point, the swing keeps its side
const MIN_FLAT: float = 0.1                 # below this the shaft lies along the elbow's own axis and bending does nothing


## Finds the bones of `sk` named by `grip`; false when the hand is missing. `carrier` faces along its -Z.
func setup(sk: Skeleton3D, grip: HandGripDef, carrier: Node3D) -> bool:
	def = grip
	_carrier = carrier
	_upper = sk.find_bone(grip.upper_bone)
	_fore = sk.find_bone(grip.fore_bone)
	_hand = sk.find_bone(grip.hand_bone)
	_head = sk.find_bone(CombatActor.HEAD_BONE)
	if _hand < 0:
		return false
	_side = -1.0 if String(grip.hand_bone).ends_with("_r") else 1.0
	for bone: StringName in grip.finger_deg:
		var i: int = sk.find_bone(bone)
		if i < 0:
			continue
		var d: Vector3 = grip.finger_deg[bone]
		_fingers.append(i)
		_closed.append(sk.get_bone_rest(i).basis.get_rotation_quaternion() * _turn(d))
	if grip.hand_shift != Vector3.ZERO:
		_shift_joints(sk)
	_tilt = _turn(grip.wrist_deg)
	var root: int = _fore if grip.raises_arm else _hand
	if root >= 0 and (grip.raises_arm or not _tilt.is_equal_approx(Quaternion.IDENTITY)):
		_below[root] = true
		for i: int in range(root + 1, sk.get_bone_count()):       # parents come before their children
			if _below.has(sk.get_bone_parent(i)):
				_below[i] = true
	return true


## The fingers of a body whose skinned hand lies `hand_shift` off its bones turn about the knuckles that are seen, not about the joints: a bone
## that turns by R about a point `s` off its joint moves by s - R s.
func _shift_joints(sk: Skeleton3D) -> void:
	var s: Vector3 = sk.get_bone_global_rest(_hand).basis.orthonormalized() * def.hand_shift       # in the rest frame of the skeleton
	for i: int in range(_fingers.size()):
		var bone: int = _fingers[i]
		var parent: int = sk.get_bone_parent(bone)
		var before: Vector3 = sk.get_bone_global_rest(parent).basis.orthonormalized().inverse() * s
		var own: Vector3 = sk.get_bone_global_rest(bone).basis.orthonormalized().inverse() * s
		_joints.append(sk.get_bone_rest(bone).origin + before - _closed[i] * own)


## Closes the weapon hand of `sk` round what is mounted on it (P3-50); null when the skeleton has no such hand.
static func hold_weapon(sk: Skeleton3D, grip: HandGripDef, carrier: Node3D) -> ActorGrip:
	if grip == null or sk == null or sk.find_bone(grip.hand_bone) < 0:
		return null
	var out: ActorGrip = ActorGrip.new()
	out.name = "WeaponGrip"
	out.setup(sk, grip, carrier)
	sk.add_child(out)
	return out


## Where an archetype's weapon sits in the frame of its hand bone: by its grip, or without one by the archetype's own offset and rotation.
static func weapon_place(arch: ArchetypeDef) -> Transform3D:
	if arch.weapon_grip != null:
		return place(arch.weapon_grip)
	return Transform3D(Basis(_turn(arch.hand_rotation_deg)), arch.hand_offset)


## The same in the frame of the clip's hand bone, before the grip has turned the wrist: for whoever samples the clip alone.
static func weapon_place_in_clip(arch: ArchetypeDef) -> Transform3D:
	var at: Transform3D = weapon_place(arch)
	return at if arch.weapon_grip == null else Transform3D(Basis(_turn(arch.weapon_grip.wrist_deg)), Vector3.ZERO) * at


static func _turn(deg: Vector3) -> Quaternion:
	return Quaternion.from_euler(Vector3(deg_to_rad(deg.x), deg_to_rad(deg.y), deg_to_rad(deg.z)))


## Puts the forged torch of the held scene (mesh and flame light) into the closed hand of `sk` (P3-44): adds the grip and the mount to the
## skeleton and returns the grip, or null when the skeleton has no such hand. The light is no lamp (no shade or shadow budget minds it).
static func hold_torch(sk: Skeleton3D, grip: HandGripDef, carrier: Node3D, range_m: float, energy: float) -> ActorGrip:
	if grip == null or sk == null or sk.find_bone(grip.hand_bone) < 0:
		return null
	var src: Node = (load(PlayerLantern.TORCH_SCENE) as PackedScene).instantiate()
	var torch: Node3D = src.get_node("Mesh") as Node3D
	var light: HeldFlame = src.get_node("Light") as HeldFlame
	var flame_at: Vector3 = light.position
	src.remove_child(torch)
	src.remove_child(light)
	src.free()
	var out: ActorGrip = ActorGrip.new()
	out.name = "TorchGrip"
	out.setup(sk, grip, carrier)
	sk.add_child(out)                                  # after the hit lean: it sees the pose the lean leaves
	out.mount = BoneAttachment3D.new()
	out.mount.name = "TorchMount"
	out.mount.bone_name = grip.hand_bone
	sk.add_child(out.mount)
	torch.transform = place(grip)
	out.mount.add_child(torch)
	light.remove_from_group(GroupNames.LAMP)
	light.omni_range = range_m
	light.base_energy = energy
	light.flicker_depth = 0.35
	light.shadow_enabled = false
	out.mount.add_child(light)
	light.position = torch.transform * flame_at         # in the flame
	out.mesh = torch
	out.flame = light
	return out


## Where the held thing sits in the frame of the hand bone.
static func place(grip: HandGripDef) -> Transform3D:
	return Transform3D(Basis(_turn(grip.rotation_deg)).scaled(Vector3.ONE * grip.scale), grip.offset)


## The hand is empty (the weapon is gone): fingers and wrist go back to the clip over HOLD_FADE_S.
func let_go() -> void:
	_gone = true


## The arm as it is seen is written onto the bones and left alone from then on: a ragdoll starts from it (the fist stays closed).
func hand_over() -> void:
	apply(0.0)
	holding = false
	_hold = 0.0


## True for a bone that this node carries along with the forearm (or the turned wrist): outside the skeleton's update its pose is still the clip's (see `moved`).
func moves(bone: int) -> bool:
	return _below.has(bone)


## The next update takes the arm straight to where it belongs instead of following (a body put somewhere, a pose looked at).
func settle() -> void:
	_fresh = true


func _process_modification_with_delta(delta: float) -> void:
	apply(delta)


## Poses the hand and the arm. Called by the skeleton after the animation; called by hand (delta 0) it leaves the pose on the bones until the
## animation writes them again, for whoever copies the pose between two updates (a limb cut off).
func apply(delta: float) -> void:
	var sk: Skeleton3D = get_skeleton()
	if sk == null or _hand < 0:
		return
	_fist = move_toward(_fist, 0.0 if _gone else 1.0, delta / HOLD_FADE_S)
	for i: int in range(_fingers.size()):
		sk.set_bone_pose_rotation(_fingers[i], _closed[i] if _fist >= 1.0 else sk.get_bone_pose_rotation(_fingers[i]).slerp(_closed[i], _fist))
	for i: int in range(_joints.size()):
		sk.set_bone_pose_position(_fingers[i], sk.get_bone_rest(_fingers[i]).origin.lerp(_joints[i], _fist))
	if not def.raises_arm:
		_turn_wrist(sk)
		return
	var to: float = 1.0 if holding else 0.0
	_hold = to if _fresh else move_toward(_hold, to, delta / HOLD_FADE_S)
	moved = Transform3D.IDENTITY
	if _hold > 0.0 and _fore >= 0 and _upper >= 0:
		_raise(sk, delta)
	_fresh = false


## The fixed turn of the wrist, from the clip's pose: a pose that this node itself left on the bone (nothing animates it) is not turned twice.
func _turn_wrist(sk: Skeleton3D) -> void:
	moved = Transform3D.IDENTITY
	if _tilt.is_equal_approx(Quaternion.IDENTITY):
		return
	var from: Quaternion = sk.get_bone_pose_rotation(_hand)
	if from.is_equal_approx(_tilt_left):
		from = _tilt_from
	var was: Transform3D = sk.get_bone_global_pose(_hand)
	_tilt_from = from
	_tilt_left = from * Quaternion.IDENTITY.slerp(_tilt, _fist)
	sk.set_bone_pose_rotation(_hand, _tilt_left)
	moved = sk.get_bone_global_pose(_hand) * was.affine_inverse()


func _raise(sk: Skeleton3D, delta: float) -> void:
	var step: float = deg_to_rad(def.turn_rate_deg) * delta
	var upper: Basis = sk.get_bone_global_pose(_upper).basis.orthonormalized()
	var fore: Transform3D = sk.get_bone_global_pose(_fore)
	var fore_b: Basis = fore.basis.orthonormalized()
	var hand_xf: Transform3D = sk.get_bone_global_pose(_hand)
	var hand: Basis = hand_xf.basis.orthonormalized()
	var to_skel: Basis = sk.global_transform.basis.orthonormalized().inverse()
	var stand: Basis = _carrier.global_transform.basis.orthonormalized()
	var want: Vector3 = (to_skel * (Vector3.UP - stand.z * tan(deg_to_rad(def.lean_deg)) - stand.x * tan(deg_to_rad(def.lean_out_deg)) * _side)).normalized()
	var hinge: Vector3 = upper.x
	var bent: float = upper.y.signed_angle_to(fore_b.y, hinge)
	var shaft: Vector3 = hand * def.shaft_axis
	var from: Vector3 = shaft - hinge * shaft.dot(hinge)
	var onto: Vector3 = want - hinge * want.dot(hinge)
	var bend: float = 0.0
	if from.length() > MIN_FLAT and onto.length() > MIN_FLAT:
		bend = clampf(from.signed_angle_to(onto, hinge), deg_to_rad(def.elbow_min_deg) - bent, deg_to_rad(def.elbow_max_deg) - bent)
	_bend = bend if _fresh else move_toward(_bend, bend, step)
	var turn: Quaternion = Quaternion(hinge, _bend * _hold)
	var opened: float = _open_for(sk, fore.origin, fore.origin + turn * (hand_xf.origin - fore.origin), want, upper.y, to_skel * -stand.x * _side)
	_swing_open(opened, delta)
	turn = Quaternion(upper.y, _open * _hold) * turn
	var fore_now: Basis = Basis(turn) * fore_b
	moved = Transform3D(Basis(turn), fore.origin - turn * fore.origin)
	var hand_now: Basis = Basis(turn) * hand
	want = _off_the_face(sk, moved * hand_xf.origin, want)
	var along: Vector3 = fore_now.y
	shaft = hand_now * def.shaft_axis
	from = shaft - along * shaft.dot(along)
	onto = want - along * want.dot(along)
	if from.length() > MIN_FLAT and onto.length() > MIN_FLAT:
		var most: float = deg_to_rad(def.twist_max_deg)
		var turned: float = clampf(from.signed_angle_to(onto, along), -most, most)
		_twist = turned if _fresh else move_toward(_twist, turned, step)
	var twist: float = _twist * _hold
	hand_now = Basis(Quaternion(along, twist)) * hand_now
	fore_now = Basis(Quaternion(along, twist * TWIST_FORE)) * fore_now       # the forearm takes its share, so the wrist is not wrung
	sk.set_bone_pose_rotation(_fore, (upper.inverse() * fore_now).get_rotation_quaternion())
	shaft = hand_now * def.shaft_axis
	var axis: Vector3 = shaft.cross(want)
	var tip: Quaternion = Quaternion.IDENTITY                                 # of the wrist, in the frame of the hand
	if axis.length() > 0.001:
		tip = Quaternion((hand_now.inverse() * axis).normalized(), minf(shaft.angle_to(want), deg_to_rad(def.wrist_max_deg)))
	var way: float = _wrist.angle_to(tip)
	_wrist = tip if _fresh or way <= step else _wrist.slerp(tip, step / way)
	hand_now = hand_now * Basis(Quaternion.IDENTITY.slerp(_wrist, _hold))
	sk.set_bone_pose_rotation(_hand, (fore_now.inverse() * hand_now).get_rotation_quaternion())


## The swing out follows `to` with a speed that has no step, and no faster than the arm turns.
func _swing_open(to: float, delta: float) -> void:
	if _fresh:
		_open = to
		_open_v = 0.0
		return
	var x: float = _open - to
	var j: float = _open_v + x * OPEN_OMEGA
	var decay: float = exp(-OPEN_OMEGA * delta)
	var most: float = deg_to_rad(def.turn_rate_deg)
	var next: float = to + (x + j * delta) * decay
	_open_v = clampf((_open_v - j * OPEN_OMEGA * delta) * decay, -most, most)
	_open = move_toward(_open, next, most * delta)


## `want` for a hand at `at`, turned away from the head where the flame would come nearer to it than face_clear_m.
func _off_the_face(sk: Skeleton3D, at: Vector3, want: Vector3) -> Vector3:
	if _head < 0:
		return want
	var head: Vector3 = sk.get_bone_global_pose(_head).origin
	var off: Vector3 = at + want * def.flame_m - head
	if off.length() >= def.face_clear_m or off.length() < 0.001:
		return want
	return (head + off.normalized() * def.face_clear_m - at).normalized()


## Radians to swing the forearm about the upper arm's own axis (the shoulder turns out) so that the flame of a hand at `at` clears the head;
## 0 where it does. `outward`: to the side of this hand.
func _open_for(sk: Skeleton3D, elbow: Vector3, at: Vector3, want: Vector3, along: Vector3, outward: Vector3) -> float:
	if _head < 0:
		return 0.0
	var head: Vector3 = sk.get_bone_global_pose(_head).origin
	var arm: Vector3 = at - elbow
	var side: float = along.cross(arm).dot(outward)
	if absf(side) < OPEN_SIDE_KEEP * arm.length() and absf(_open) > 0.02:
		side = _open                               # or the target would jump from one side to the other as the arm passes
	var limit: float = deg_to_rad(def.open_max_deg) * (1.0 if side > 0.0 else -1.0)
	var before: float = (at + want * def.flame_m).distance_to(head)
	if before >= def.face_clear_m:
		return 0.0
	for i: int in range(1, OPEN_STEPS + 1):
		var a: float = limit * float(i) / float(OPEN_STEPS)
		var after: float = (elbow + Quaternion(along, a) * arm + want * def.flame_m).distance_to(head)
		if after >= def.face_clear_m:
			return a - limit / float(OPEN_STEPS) * (after - def.face_clear_m) / maxf(after - before, 0.0001)
		before = after
	return limit
