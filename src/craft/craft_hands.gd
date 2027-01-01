class_name CraftHands
extends Node3D
## The two hands at work on things in the world (the bench, the rite, digging, the use of a potion): FpArms with its own shoulders, each hand reaching for the
## grip it is asked for by a Glide and holding on to it there. Asked anew every frame (`take`), it closes its fingers as it arrives and opens them as it
## leaves. Frames are the grip frames of the poses, world space (FpArms.aim_frame).

const R: StringName = &"r"
const L: StringName = &"l"
const OPEN: StringName = &"relaxed"
const POSE_S: float = 0.2                        # fingers open or close in this time: slower than on a weapon
const CLOSE_FROM: float = 0.62                   # share of the way after which the fingers close
const SOIL_SHADER: String = "res://shaders/craft_soil.gdshader"
const SOIL_BONE: String = "middle_01"            # from the wrist to here the fingers go
const HOLD_SLACK_DEG: float = 12.0               # so far off its grip a hand may turn on what it holds to spare the wrist: a fist is no clamp
const FLIGHT_SLACK_DEG: float = 150.0            # an empty hand on its way: as far as the wrist wants
const FLIGHT_FROM: float = 0.18                  # shares of the way between which it is on its way
const FLIGHT_TO: float = 0.88
const EASE_RATE: float = 26.0                    # how fast the turn comes and goes (per second, eased)
const ROUND_STEPS: int = 8                       # round_hold tries so many places of the elbow on either side...
const ROUND_STEP_DEG: float = 10.0               # ...so far from one another
const ROUND_COST: float = 0.14                    # degrees of a bent wrist that one degree of a lifted elbow is worth
const COCK: float = 0.35                         # share of a reach's length the hand swings out over it at the most

class Hand:
	var glide: Glide = Glide.new()
	var pose: StringName = OPEN
	var pole: Vector3 = Vector3.DOWN              # where the elbow points, the shoulders' frame
	var loose_deg: float = HOLD_SLACK_DEG         # how far it may turn off this hold for the wrist's sake
	var round_deg: float = 0.0                    # round_hold: how far the elbow is swung off its place...
	var round_pole: Vector3 = Vector3.DOWN        # ...and where it is then
	var eased: Quaternion = Quaternion.IDENTITY   # the turn it takes now, skeleton space

var arms: FpArms
var worst_gap: float = 0.0                       # skeleton metres the wrist was short of its grip at the worst (captures read it)
var soil: float = 0.0                            # earth on the fingers, 0..1
var _soil: ShaderMaterial
var _hands: Dictionary[StringName, Hand] = {}
var _size: float = 1.0


func _init() -> void:
	name = "CraftHands"
	top_level = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF        # hands and things move in the same frame


func _exit_tree() -> void:
	if _soil != null and is_instance_valid(arms.mesh):
		arms.mesh.material_overlay = null
	_soil = null


func setup(size: float = 1.0) -> void:
	arms = FpArms.new()
	arms.name = "Arms"
	add_child(arms)
	var feel: CombatFeel = load(FpRig.FEEL_PATH) as CombatFeel
	arms.setup(feel)
	_size = feel.arms_scale * size
	for s: StringName in FpArms.SIDES:
		_hands[s] = Hand.new()


## The shoulders of whoever looks out of `eye` (world) with the eye `below` them: they turn with the body, not with the nod of the head.
static func shoulders_of(eye: Transform3D, below: Vector3) -> Transform3D:
	var yaw: Basis = Basis(Vector3.UP, eye.basis.get_euler().y)
	return Transform3D(yaw, eye.origin + yaw * below)


## The middle between the shoulders, world: -Z to where the hands reach.
func stand(shoulders: Transform3D) -> void:
	var turn: Basis = shoulders.basis * Basis(Vector3.UP, PI)
	arms.global_transform = Transform3D(turn.scaled(Vector3.ONE * _size), shoulders.origin - turn * (arms.shoulder_mid_skel() * _size))


## Hand `side` is there at once (it comes in from outside the picture).
func place(side: StringName, grip: Transform3D, pose: StringName = OPEN) -> void:
	_hands[side].glide.place(grip)
	_hands[side].glide.key = &""
	_hands[side].pose = pose
	arms.set_pose(side, pose)


## Hand `side` holds, or goes to hold, `grip` in `pose`. `key` names the hold: a new one is a new reach of `seconds`, swinging `lift` metres up on the way.
## `pole`: where the elbow points, in the shoulders' frame. `loose_deg`: how far it may turn off the grip where a wrist cannot follow it (a pinch: far).
func take(delta: float, side: StringName, key: StringName, grip: Transform3D, pose: StringName, seconds: float, lift: float, pole: Vector3,
		loose_deg: float = HOLD_SLACK_DEG) -> void:
	var hand: Hand = _hands[side]
	hand.loose_deg = loose_deg
	var glide: Glide = hand.glide
	var fresh: bool = glide.key != key
	var over: Vector3 = Vector3.UP * minf(lift, COCK * glide.at.origin.distance_to(grip.origin)) if fresh else Vector3.ZERO
	glide.follow(delta, key, grip, seconds, over)
	if fresh and hand.pose != pose:
		hand.pose = OPEN
	if glide.share >= CLOSE_FROM or (fresh and seconds <= POSE_S):
		hand.pose = pose
	arms.set_pose(side, hand.pose)
	hand.pole = hand.pole.lerp(pole, 1.0 - exp(-8.0 * delta)) if hand.pole != Vector3.DOWN else pole


## After both hands were told: the arms follow.
func pose_arms(delta: float) -> void:
	arms.advance(delta * FpArms.BLEND_S / POSE_S)
	for s: StringName in FpArms.SIDES:
		var hand: Hand = _hands[s]
		var pole: Vector3 = arms.global_transform.basis.orthonormalized() * Basis(Vector3.UP, PI) * hand.pole
		pole = arms.wrist_pole(s, hand.glide.at, pole)
		var side: FpArms.ArmSide = arms.aim_frame(s, _eased_grip(delta, s, hand, pole), pole)
		worst_gap = maxf(worst_gap, side.grip_gap)
	_show_soil()


## The grip as the wrist can bear it (FpWrist's range): on its way the hand turns freely, on a hold by its slack; it turns round the grip, so the fingers stay
## on the thing. What the elbow's swing (wrist_pole) could not spare the wrist, this does.
func _eased_grip(delta: float, s: StringName, hand: Hand, pole: Vector3) -> Transform3D:
	var a: FpArms.ArmSide = arms.sides[s]
	var skeleton: Transform3D = arms.skeleton.global_transform
	var turn: Basis = skeleton.basis.orthonormalized()
	var inv: Transform3D = skeleton.affine_inverse()
	var grip: Transform3D = Transform3D(turn.inverse() * hand.glide.at.basis.orthonormalized(), inv * hand.glide.at.origin)
	var up: Vector3 = (inv.basis * arms.global_transform.basis.y).normalized()
	var axes: PackedVector3Array = FpWrist.hand_axes(a)
	var shoulder: Vector3 = a.rest_upper.origin + a.shoulder_offset
	var own: Transform3D = a.socket.affine_inverse()
	var wish: Quaternion = Quaternion.IDENTITY
	for i: int in range(4):                                                    # the wrist moves as the hand turns round the grip: again from there
		var held: Transform3D = Transform3D(Basis(wish) * grip.basis, grip.origin) * own
		var ik: TwoBoneIk = TwoBoneIk.solve(shoulder, held.origin, a.upper_len, a.lower_len, inv.basis * pole, arms.feel.reach_margin)
		var forearm: Vector3 = (ik.wrist - ik.elbow).normalized()
		var b: Basis = (grip * own).basis.orthonormalized()
		var bend: Vector3 = FpWrist.measure_dir(b * axes[0], b * axes[1], b * axes[2], forearm, up)
		if FpWrist.excess(bend) <= 0.0:
			wish = Quaternion.IDENTITY
			break
		var borne: Vector3 = Vector3(clampf(bend.x, -FpWrist.LIMIT_EXT_DEG, FpWrist.LIMIT_FLEX_DEG), clampf(bend.y, -FpWrist.LIMIT_ULNAR_DEG, FpWrist.LIMIT_RADIAL_DEG),
				clampf(bend.z, -FpWrist.LIMIT_TWIST_DEG, FpWrist.LIMIT_TWIST_DEG))
		var better: Quaternion = (FpWrist.hand_basis(borne, forearm, up, axes) * b.inverse()).orthonormalized().get_rotation_quaternion()
		wish = better if i == 0 else wish.slerp(better, 0.6)
	var way: float = hand.glide.share
	var flight: float = smoothstep(0.0, FLIGHT_FROM, way) * (1.0 - smoothstep(FLIGHT_FROM, FLIGHT_TO, way))
	var free: float = deg_to_rad(lerpf(hand.loose_deg, maxf(FLIGHT_SLACK_DEG, hand.loose_deg), flight))
	var angle: float = wish.get_angle() if wish.w >= 0.0 else TAU - wish.get_angle()
	if angle > free:
		wish = Quaternion.IDENTITY.slerp(wish, free / angle)
	hand.eased = hand.eased.slerp(wish, 1.0 - exp(-EASE_RATE * delta)).normalized()
	return Transform3D(turn * Basis(hand.eased) * grip.basis, hand.glide.at.origin)


func _show_soil() -> void:
	if soil <= 0.0 or arms.mesh == null:
		return
	if _soil == null:
		_soil = soil_material()
		arms.mesh.material_overlay = _soil
	_soil.set_shader_parameter(&"amount", soil)
	for s: StringName in FpArms.SIDES:
		var wrist: Vector3 = arms.wrist_world(s)
		_soil.set_shader_parameter(StringName("wrist_" + s), wrist)
		_soil.set_shader_parameter(StringName("fingers_" + s), (arms.bone_world(s, SOIL_BONE) - wrist).normalized())


static func soil_material() -> ShaderMaterial:
	var m: ShaderMaterial = ShaderMaterial.new()
	m.shader = load(SOIL_SHADER) as Shader
	return m


func grip_of(side: StringName) -> Transform3D:
	return _hands[side].glide.at


## The hold it was last asked for.
func key_of(side: StringName) -> StringName:
	return _hands[side].glide.key


## How a wrist is bent now: flexion, deviation, twist (FpWrist.measure, degrees).
func bend_of(side: StringName) -> Vector3:
	return FpWrist.measure(arms.sides[side], (arms.skeleton.global_transform.basis.inverse() * arms.global_transform.basis.y).normalized())


func arrived(side: StringName) -> bool:
	return _hands[side].glide.arrived()


## The grip of a round thing (a stick, a vial, a pot of `radius` metres) at `centre`, its axis `along` towards the thumb, world: of all the ways round it, and
## of all the places the elbow can be in (`pole_of` has it afterwards, `pole` is where it would like to be), the one in which the wrist is straightest.
func round_hold(side: StringName, centre: Vector3, along: Vector3, pole: Vector3, radius: float = 0.0) -> Transform3D:
	var a: FpArms.ArmSide = arms.sides[side]
	var skeleton: Transform3D = arms.skeleton.global_transform
	var inv: Transform3D = skeleton.affine_inverse()
	var turn: Basis = skeleton.basis.orthonormalized()
	var body: Basis = arms.global_transform.basis.orthonormalized() * Basis(Vector3.UP, PI)
	var axes: PackedVector3Array = FpWrist.hand_axes(a)
	var shoulder: Vector3 = a.rest_upper.origin + a.shoulder_offset
	var own: Transform3D = a.socket.affine_inverse()
	var up: Vector3 = turn.inverse() * body.y
	var ahead: Vector3 = turn.inverse() * -body.z
	var at: Vector3 = inv * centre
	var y: Vector3 = turn.inverse() * along.normalized()
	var wish: Vector3 = turn.inverse() * (body * pole)
	var hand: Hand = _hands[side]
	var best: Transform3D = Transform3D.IDENTITY
	var least: float = INF
	var swing: float = 0.0
	for k: int in range(-ROUND_STEPS, ROUND_STEPS + 1):
		var deg: float = float(k) * ROUND_STEP_DEG
		var elbow: Vector3 = FpWrist.swung(shoulder, at, wish, deg_to_rad(deg))
		var way: Vector3 = (at - shoulder).normalized()
		for i: int in range(2):                                                # the wrist is a palm's length short of what the hand holds
			var ik: TwoBoneIk = TwoBoneIk.solve(shoulder, at - way * a.socket.origin.length(), a.upper_len, a.lower_len, elbow, arms.feel.reach_margin)
			way = (ik.wrist - ik.elbow).normalized()
		var fingers: Vector3 = way + ahead * 0.25                                # straight down on it there is no way that is the forearm's
		fingers = (fingers - y * y.dot(fingers)).normalized()
		var grip: Transform3D = frame(at, y, fingers.cross(y) * (1.0 if side == R else -1.0))
		var b: Basis = (grip * own).basis.orthonormalized()
		var bend: Vector3 = FpWrist.measure_dir(b * axes[0], b * axes[1], b * axes[2], way, up)
		var cost: float = FpWrist.excess(bend) + ROUND_COST * absf(deg) + 0.10 * absf(deg - hand.round_deg)
		if cost < least:
			least = cost
			best = grip
			swing = deg
	hand.round_deg = swing
	hand.round_pole = body.inverse() * (turn * FpWrist.swung(shoulder, at, wish, deg_to_rad(swing)))
	var basis_: Basis = turn * best.basis
	return Transform3D(basis_, centre + basis_.z * radius)


## Where the elbow is best for the last `round_hold` of `side`, the shoulders' frame.
func pole_of(side: StringName) -> Vector3:
	return _hands[side].round_pole


## A grip frame: origin on the handle, `along` it towards the thumb, `back` out of the back of the hand.
static func frame(at: Vector3, along: Vector3, back: Vector3) -> Transform3D:
	var y: Vector3 = along.normalized()
	var z: Vector3 = (back - y * back.dot(y)).normalized()
	return Transform3D(Basis(y.cross(z), y, z), at)
