class_name GripSpec
extends RefCounted
## P3-U: how one hand takes one handle. The hand is posed by an authored pose (FpPoseTable) and set on the weapon by its socket (FpArms): this is only the pose's
## name and where the handle's frame sits on the weapon. Authored per weapon in WeaponDef.grip (tools/player/build_combat_content.gd) as
## [pose, slide, roll_deg, shift_x, shift_z, axis], a second group of six for the off hand of a two-handed weapon.
##   pose    index into POSES: which authored hand pose closes on the handle
##   slide   the handle's frame moved along the handle, towards the tip (+), world metres
##   roll    the hand turned about the handle, degrees: 0 puts the knuckles where the weapon's +Z points (the blade's flat, the edge, the string: see AXES)
##   shift_x, shift_z   the frame moved across the handle (the weapon's own x and z), world metres
##   axis    which of the weapon's axes the handle runs along: 0 = its Y (a blade or a haft), 1 = its -Z (the stock of a crossbow, which runs along the bolt), 2 = its X (a winding handle)
const STRIDE: int = 6
const AXIS_Y: int = 0
const AXIS_NEG_Z: int = 1
const AXIS_X: int = 2
## The authored poses by index (tools/forge/fp_arms_poses.py POSE_NAMES; the index is what WeaponDef.grip stores).
const POSES: Array[StringName] = [&"fist_23", &"fist_30", &"fist_38", &"fist_52", &"pole_38", &"pole_60", &"bow_grip", &"string_pinch", &"lantern_bail", &"relaxed", &"carried"]

## P3-V: the pose index of a weapon whose carried arm is authored (FpPoseTable.carried): the handle frame is the weapon's own frame, with no slide, shift, roll or
## automatic overhand roll, and the hand pose and socket are the weapon's own.
const CARRIED: StringName = &"carried"

var pose: StringName = &"relaxed"
var slide: float = 0.0
var roll_deg: float = 0.0
var shift_x: float = 0.0
var shift_z: float = 0.0
var axis: int = AXIS_Y
var auto_flip: bool = false         # set by FpRig: the hand takes the handle with the thumb towards the butt, the fingers pointing inward (CombatFeel.overhand_flip)
var auto_roll_deg: float = 0.0     # set by FpRig when the weapon is drawn: turns the fist overhand in the carried pose (see overhand_roll); roll_deg comes on top


static func pose_index(pose_name: StringName) -> int:
	return POSES.find(pose_name)


## The `group`-th group of a WeaponDef.grip array; null when the array has no such group.
static func from_array(arr: PackedFloat32Array, group: int) -> GripSpec:
	var at: int = group * STRIDE
	if arr.size() < at + STRIDE:
		return null
	var index: int = roundi(arr[at])
	if index < 0 or index >= POSES.size():
		return null
	var g: GripSpec = GripSpec.new()
	g.pose = POSES[index]
	g.slide = arr[at + 1]
	g.roll_deg = arr[at + 2]
	g.shift_x = arr[at + 3]
	g.shift_z = arr[at + 4]
	g.axis = roundi(arr[at + 5])
	return g


## The handle's frame for a weapon whose own frame is `base` (world): origin on the handle's axis, Y along it, Z where the knuckles face.
func frame(base: Transform3D) -> Transform3D:
	return frame_axis(base, axis, true)


## The roll (degrees) about the handle that puts the knuckle direction of the frame (its Z) as near as it can to `knuckles` (a direction in the space of `idle`, the
## carried pose of the weapon's frame): an overhand grip, the back of the hand towards the camera. The same for any weapon, whichever way its model is turned.
func overhand_roll(idle: Basis, knuckles: Vector3) -> float:
	var b: Basis = idle.orthonormalized()
	var f0: Basis = _base_basis(b, axis)
	var k: Vector3 = knuckles.normalized()
	return rad_to_deg(atan2(k.dot(f0.x), k.dot(f0.z)))


static func _base_basis(b: Basis, along: int) -> Basis:
	match along:
		AXIS_NEG_Z:
			return Basis(b.x, -b.z, b.y)
		AXIS_X:
			return Basis(b.z, b.x, b.y)
	return b


func frame_axis(base: Transform3D, along: int, auto: bool = false) -> Transform3D:
	var b: Basis = base.basis.orthonormalized()
	var x: Vector3 = b.x
	var y: Vector3 = b.y
	var z: Vector3 = b.z
	var f: Basis = Basis(x, y, z)
	match along:
		AXIS_NEG_Z:
			f = Basis(x, -z, y)           # the stock runs along -Z; the knuckles face up (the weapon's Y)
		AXIS_X:
			f = Basis(z, x, y)
	f = f * Basis(Vector3.UP, deg_to_rad(roll_deg + (auto_roll_deg if auto else 0.0)))
	var origin: Vector3 = base.origin + f * Vector3(shift_x, slide, shift_z)
	if auto and auto_flip:
		f = f * Basis(Vector3.BACK, PI)          # a half turn about the knuckle direction: Y and X reversed, Z kept
	return Transform3D(f, origin)


func key() -> String:
	return "%s,%.5f,%.3f,%.5f,%.5f,%d,%.2f,%s" % [pose, slide, roll_deg, shift_x, shift_z, axis, auto_roll_deg, str(auto_flip)]
