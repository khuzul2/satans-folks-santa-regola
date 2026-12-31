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
const COCK: float = 0.35                         # share of a reach's length the hand swings out over it at the most

class Hand:
	var glide: Glide = Glide.new()
	var pose: StringName = OPEN
	var pole: Vector3 = Vector3.DOWN              # where the elbow points, the shoulders' frame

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
## `pole`: where the elbow points, in the shoulders' frame.
func take(delta: float, side: StringName, key: StringName, grip: Transform3D, pose: StringName, seconds: float, lift: float, pole: Vector3) -> void:
	var hand: Hand = _hands[side]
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
		var side: FpArms.ArmSide = arms.aim_frame(s, hand.glide.at, arms.wrist_pole(s, hand.glide.at, pole))
		worst_gap = maxf(worst_gap, side.grip_gap)
	_show_soil()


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


func arrived(side: StringName) -> bool:
	return _hands[side].glide.arrived()


## A grip frame: origin on the handle, `along` it towards the thumb, `back` out of the back of the hand.
static func frame(at: Vector3, along: Vector3, back: Vector3) -> Transform3D:
	var y: Vector3 = along.normalized()
	var z: Vector3 = (back - y * back.dot(y)).normalized()
	return Transform3D(Basis(y.cross(z), y, z), at)
