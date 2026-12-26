class_name RagdollTuning
extends Resource
## The numbers of the death ragdoll (architecture.md 6.5, art-direction.md 5.6). One instance: content/rules/ragdoll.tres.

const PATH: String = "res://content/rules/ragdoll.tres"
const CLUB_HEAD: StringName = &"club_head"
const CLUB_BODY: StringName = &"club_body"
const CLUB_LEG: StringName = &"club_leg"
const CUT: StringName = &"cut"
const THRUST: StringName = &"thrust"
const MISSILE: StringName = &"missile"
const NONE: StringName = &"none"                # no blow: fire, bleeding

static var _cached: RagdollTuning

@export var joints: Array[RagdollJoint] = []
@export var falls: Dictionary[StringName, RagdollFall] = {}
@export var thrust_move_prefixes: PackedStringArray = PackedStringArray()   # moves of piercing weapons that stab rather than slash

@export_group("Variation")
@export var muscle_time_vary: float = 0.25      # +- share, per joint
@export var push_vary: float = 0.12             # +- share of the push
@export var yaw_vary_deg: float = 9.0           # +- of the push's heading
@export var knee_side_ns: float = 2.0           # up to this, to a side of the knees

@export_group("How a blow is spread")
@export var lever_max_m: float = 0.2            # the push is applied no further than this from the middle of the part struck
@export var leg_push_shin_share: float = 0.65   # of a leg taken away (RagdollFall.leg_push_ns), on the shin; the thigh gets the rest
@export var counter_head_share: float = 0.25    # of the counter push on the chest (RagdollFall.counter_ns), on the head as well
@export var swing_side_least: float = 0.2       # a swing this much across the body decides the side it keels to (RagdollFall.side_from_swing)
@export var topple_side_weight: float = 0.7     # the second push goes this much to the side, against 1 along the blow
@export var twist_least_share: float = 0.4      # a swing that would twist the trunk less than this share of the fall's twist...
@export var twist_straight_share: float = 0.6   # ...turns it by this share towards the side it goes down on
@export var pelvis_keel_share: float = 0.5      # the hips keel over at this share of the trunk's rate

@export_group("Carried motion")
@export var speed_max_mps: float = 5.0
@export var walk_share: float = 0.75            # of the level speed: the legs that carried it stop driving
@export var fall_speed_max_mps: float = 20.0    # a body killed while falling keeps its speed down, up to this
@export var fold_until_mps: float = 1.5        # a folding leg whose knee or hip end goes down faster than this is let go (RagdollFall.fold_s)
@export var spin_max_rad_s: float = 10.0
@export var body_dv_max_mps: float = 3.5        # one push never speeds a body up more than this

@export_group("Arms")
@export var arm_sink_gravity: float = 1.8       # a falling body's arms fall with it and stay raised: for this long they are pulled down harder
@export var arm_sink_vary: float = 0.3          # +- share, left and right drawn apart
@export var arm_sink_s: float = 0.3
@export var arm_sink_mps: float = 0.5           # the speed down the forearms start with
@export var arm_angular_damp: float = 3.0       # the arms turn against more than the rest: one that strikes the ground does not whip round

@export_group("Long skirts")            # cloth to the ankles is weighted to the legs and cannot sag: folded legs carry it up into a dome over the body
@export var long_skirt_models: PackedStringArray = PackedStringArray()     # file names of the bodies (assets/forged/characters)
@export var skirt_hip_flex_max_deg: float = 40.0
@export var skirt_knee_flex_max_deg: float = 45.0
@export var skirt_hip_side_deg: float = 12.0
@export var skirt_topple_at_s: float = 0.15     # legs that barely fold leave it standing stooped: it is pushed over (RagdollFall.topple_ns)
@export var skirt_topple_ns: float = 22.0

@export_group("Skirt settle")        # the dead skirt sags onto the legs and the floor (shaders/inc/skirt_settle, SkirtSettle)
@export var settle_cap_m: float = 0.24          # cloth past the waist comes down towards this height over the ground...
@export var settle_knee_m: float = 0.1          # ... and below this height is left as it is
@export var settle_ramp_from_m: float = -0.08   # along the legs, metres past the hips: none of it up to here...
@export var settle_ramp_to_m: float = 0.22      # ... all of it from here
@export var settle_widen: float = 0.2           # sideways, per metre from the legs' line, of the share of its height lost
@export var settle_hips_near_m: float = 0.45    # it starts once the hips are this near the ground
@export var settle_ease_s: float = 0.5
@export var settle_cull_margin_m: float = 0.3   # the widened cloth stays inside the culling box

@export_group("Broken limbs")            # a club's break: the joints next to it hold nothing
@export var limp_back_deg: float = 10.0         # a knee or an elbow there gives this much the wrong way
@export var limp_skirt_knee_flex_max_deg: float = 80.0     # ... and under a long skirt bends this far (a sound one: skirt_knee_flex_max_deg)
@export var limp_gap_m: float = 0.01            # a part further from its joint than this is put back

@export_group("Body")
@export var linear_damp: float = 0.1
@export var angular_damp: float = 1.2
@export var friction: float = 0.9
@export var self_gap_m: float = 0.012           # parts that start inside each other collide once they are this far apart

@export_group("Rest")
@export var settle_after_s: float = 1.6         # from here the damping rises, so a body never goes on shaking...
@export var settle_s: float = 1.5               # ...to these, over this long
@export var settle_fall_mps: float = 1.5        # a body going down faster than this is still falling: no damping, no sleep
@export var settle_linear_damp: float = 5.0
@export var settle_angular_damp: float = 12.0
@export var sleep_after_s: float = 5.0          # and whatever still moves slowly is put to sleep
@export var sleep_below_mps: float = 0.4


static func load_default() -> RagdollTuning:
	if _cached == null:
		_cached = load(PATH) as RagdollTuning
	return _cached


## Which fall the killing blow `info` gives when it lands on `part`.
func kind_of(info: HitInfo, part: Enums.BodyPart) -> StringName:
	if info == null:
		return NONE
	if info.kind == Enums.MoveKind.SHOT or info.kind == Enums.MoveKind.THROW:
		return MISSILE
	if (info.tags & Enums.TAG_BLUNT) != 0:
		if part == Enums.BodyPart.HEAD:
			return CLUB_HEAD
		return CLUB_LEG if part == Enums.BodyPart.LEG_L or part == Enums.BodyPart.LEG_R else CLUB_BODY
	for prefix: String in thrust_move_prefixes:
		if String(info.move_id).begins_with(prefix):
			return THRUST
	if (info.tags & Enums.TAG_PIERCE) != 0 and (info.tags & Enums.TAG_SLASH) == 0:
		return THRUST
	return CUT if (info.tags & Enums.TAG_SLASH) != 0 else NONE


func fall_of(kind: StringName) -> RagdollFall:
	return falls[kind] if falls.has(kind) else falls[NONE]
