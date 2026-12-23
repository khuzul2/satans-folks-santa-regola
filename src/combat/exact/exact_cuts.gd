class_name ExactCuts
extends Resource
## Trial "exact cuts": the one switch and the numbers. With `enabled` false (the default) the game behaves as before.
## On: the player's arming sword leaves its gash along the line the drawn blade cut on an en_brigand, and killing blows
## sever along that plane. Switch: project setting `sfsr/trial/exact_cuts`, or the user argument `--exact-cuts`.

const SETTING: String = "sfsr/trial/exact_cuts"
const ARG: String = "--exact-cuts"

static var enabled: bool = _read_switch()
static var _tuning: ExactCuts = null

@export var weapon_id: StringName = &"wpn_sword"
@export var actor_ids: Array[StringName] = [&"en_brigand"]

@export var sever_min_damage: float = 27.0      # outside Ire a killing blow severs from this damage up (the finisher, or heavier)
@export var stab_dot: float = 0.8               # motion this much along the blade is a thrust
# The gash is centred on the struck part where the drawn blade crossed it: on the middle of its bone, between these shares
# (torso: of hips to neck, so that a torso blow never marks the neck)
@export var anchor_torso: Vector3 = Vector3(0.3, 0.72, 0.55)   # lowest, highest, preferred
@export var anchor_limb: Vector3 = Vector3(0.2, 0.8, 0.5)
@export var gash_torso_top: float = 0.84        # no torso gash above this share of hips to neck
@export var gash_limb_min_deg: float = 45.0     # across a limb the gash makes at least this angle with its bone, as seen
@export var max_tilt_deg: float = 55.0          # a severing plane is turned at most this far from square across the bone
# ... and crosses the bone between these shares of it, per segment 0..12 (the thigh's own skin starts 40% down it)
@export var cut_along_min: PackedFloat32Array = PackedFloat32Array([0.2, 0.3, 0.2, 0.3, 0.18, 0.2, 0.3, 0.18, 0.2, 0.5, 0.18, 0.5, 0.18])
@export var cut_along_max: PackedFloat32Array = PackedFloat32Array([0.8, 0.6, 0.8, 0.82, 0.82, 0.8, 0.82, 0.82, 0.8, 0.85, 0.82, 0.85, 0.82])
@export var joint_radius_m: float = 0.18        # neighbouring segments are cut too this near the cut
@export var neck_radius_m: float = 0.22
@export var torso_tilt_min_deg: float = 25.0    # a torso parts diagonally: its plane's normal this far from upright ...
@export var torso_tilt_max_deg: float = 60.0    # ... and no farther
@export var part_push: float = 18.0             # impulse on the upper half of a parted torso: with the blow ...
@export var part_lift: float = 22.0             # ... and off along the cut's normal

@export var gash_min_m: float = 0.14
@export var gash_max_m: float = 0.30
@export var stab_length_m: float = 0.035
@export var half_width_min_m: float = 0.005
@export var half_width_max_m: float = 0.016
@export var gash_damage_full: float = 42.0      # damage at which a gash is longest and deepest
@export var wait_ticks_max: int = 8             # a slice not ready this many ticks after the blow is given up (joint cut)


static func tuning() -> ExactCuts:
	if _tuning == null:
		_tuning = ExactCuts.new()
	return _tuning


static func _read_switch() -> bool:
	if OS.get_cmdline_user_args().has(ARG):
		return true
	var raw: Variant = ProjectSettings.get_setting(SETTING, false)
	return raw == true
