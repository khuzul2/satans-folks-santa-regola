class_name FightMotionTuning
extends Resource
## The numbers of how a fighting body moves on top of its clips (PoseInertia, art-direction.md 5.6): one instance, content/rules/fight_motion.tres.

const PATH: String = "res://content/rules/fight_motion.tres"

@export_group("Inertialization")
@export var settle_per_fade: float = 2.2          # how long a change of clip takes, as a multiple of the crossfade it replaces...
@export var settle_per_hit: float = 1.5           # ...and into the reaction to a blow, which comes faster
@export_group("Free left arm (follow-through)")
@export var arm_hz: Vector4 = Vector4(5.5, 5.5, 4.5, 3.5)        # clavicle, upper arm, forearm, hand
@export var arm_cap_deg: Vector4 = Vector4(6.0, 14.0, 18.0, 22.0)
@export var arm_damping: float = 0.65
@export var head_hz: float = 5.0
@export var head_cap_deg: float = 5.0
@export var accel_gain: float = 0.35              # how much the root's acceleration swings the hanging limb
@export var accel_max_mps2: float = 15.0
@export_group("Living trunk")
@export var sway_hz: float = 0.55                 # weight shift: yaw and roll of the spine, the neck turns back so the head stays level
@export var sway_deg: float = 2.3
@export var breath_hz: float = 0.3
@export var breath_deg: float = 1.2
@export var shoulder_hz: float = 0.75
@export var shoulder_deg: float = 2.0             # clavicle_l (the right one gets a quarter: it holds the weapon)
@export var wrist_hz: float = 0.8
@export var wrist_deg: float = 2.0                # the free hand
@export var fade_s: float = 0.4                   # the layers come and go over this
@export_group("Body")
@export var walk_accel_mps2: float = 10.0         # walking, circling and backing in a fight speed up no harder
@export var gait_dwell_s: float = 0.35           # a gait is kept at least this long while the body keeps moving

static var _default: FightMotionTuning


static func load_default() -> FightMotionTuning:
	if _default == null:
		_default = load(PATH) as FightMotionTuning
	return _default
