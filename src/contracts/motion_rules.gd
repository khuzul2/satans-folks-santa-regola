class_name MotionRules
extends Resource
## The numbers of the motion rules (art-direction.md 5.6, architecture.md 6.5). One instance:
## content/moves/motion_rules.tres. Read by the motion lint (tools/validate/content_check.gd), the motion tests
## (tests/integration/player/test_motion_*.gd) and the animation code (crossfades, hit lean).
## Motion tags (MoveDef.motion_tags, AttackDef.motion_tags): &"thrust" = a straight path on purpose (no arc rule),
## &"hold" = a flat stretch of the timing curve on purpose (no flat rule).

const TAG_THRUST: StringName = &"thrust"
const TAG_HOLD: StringName = &"hold"

@export_group("Anticipation")
@export var player_light_active_max_s: float = 0.25     # input to the active window of a light move, blend included
@export var player_heavy_active_max_s: float = 0.40     # end of the heavy's hold to its active window, blend included
@export var enemy_windup_min_s: float = 0.5             # AttackDef.windup_s
@export var fodder_windup_min_s: float = 0.45           # AttackDef.windup_s of ambush fodder
@export var enemy_hand_travel_min_m: float = 0.25       # the weapon hand moves at least this far during the windup
@export var enemy_hold_min_s: float = 0.1               # held pose at the top of an enemy windup (AN-6)
@export var enemy_hold_share: float = 0.2               # the hold is at least this share of windup_s
@export var enemy_ease_in_min_s: float = 0.15           # the clip eases into the apex over at least this long
@export var enemy_strike_max_s: float = 0.15            # apex to the hit window lasts at most this long (the blow is fast)
@export var enemy_ease_speed_max: float = 4.0           # peak clip speed of the ease-in (a longer windup or a shorter clip raise)
@export var enemy_ease_speed_min: float = 0.35          # mean clip speed of the ease-in (a clip raise too short for the windup floats)

@export_group("Slow in and slow out")
@export var flat_max_s: float = 0.06                    # longest flat stretch of a timing curve outside a `hold` tag
@export var flat_slope_eps: float = 0.05                # a stretch is flat where the curve's slope is below this share of its mean slope (1 / duration)
@export var curve_end_eps: float = 0.01                 # timing curves start at 0 and end at 1 within this

@export_group("Arcs and timing")
@export var arc_bow_min: float = 0.15                   # sagitta of the tip path / its chord, swings only
@export var chain_pos_max_m: float = 0.05               # a chain move ends this close to the next move's start or the guard
@export var chain_rot_max_deg: float = 10.0

@export_group("Fluidity")
@export var sample_hz: float = 60.0
## A pop is a frame where the velocity of a point (or the angular velocity of a bone) changes by more than the limit of its class between two
## 60 Hz frames (length of the change of the velocity vector, so a teleport counts: a one-frame excursion of d metres costs 2 d sample_hz at the
## way back). 4.7 m/s catches a 3.9 cm excursion (architecture.md 6.5: 4 cm). Classes: camera, hands (hand and arm bones, held light),
## weapon tip, body bones, finger and leaf bones, foot and ball bones. Calibrated by tests/integration/player/test_motion_no_pops.gd.
@export var pop_camera_mps: float = 4.5
@export var pop_camera_dps: float = 300.0
@export var pop_hand_mps: float = 4.7
@export var pop_hand_dps: float = 1500.0
@export var pop_tip_mps: float = 11.0
@export var pop_tip_dps: float = 1500.0
@export var pop_bone_mps: float = 4.5
@export var pop_bone_dps: float = 1500.0
@export var pop_leaf_mps: float = 6.0
@export var pop_leaf_dps: float = 3000.0
@export var pop_foot_mps: float = 8.5                # foot and ball bones: a planted foot legitimately changes speed fast (8 cm tolerance, architecture.md 6.5)
@export var pop_foot_dps: float = 1500.0

@export_group("Crossfades")
@export var fade_hit_s: float = 0.05                    # into an additive hit reaction (the flinch layer rises over it)
@export var fade_poise_break_s: float = 0.25            # into a full-body stagger or knock-down (a poise break)
@export var fade_locomotion_s: float = 0.30             # into idle, walk, run and the stances (block, cower, kneel), from any clip
@export var fade_default_s: float = 0.15                # every other clip change
@export var fade_ragdoll_s: float = 0.15                # animation to ragdoll at death
@export var crowd_phase_min_s: float = 0.1              # two actors of one archetype never play one clip closer in phase
@export var crowd_speed_jitter: float = 0.08            # one-shots play at 1 +- this in crowds

@export_group("Hit reactions")
@export var hit_lean_max_deg: float = 26.0              # spine and pelvis lean away from HitInfo.direction, full weight
@export var hit_lean_spring_hz: float = 2.5
@export var hit_lean_hold_s: float = 0.10                # how long a blow pulls the lean spring (a pulse: the speed starts at 0 and grows)
@export var hit_lean_damping: float = 0.30              # damping ratio of the lean spring
@export var hit_flinch_weight: float = 1.0              # additive upper-body flinch blend amount

@export_group("Camera")
@export var camera_kick_max_deg: float = 6.0            # largest camera kick of any move or hit
@export var camera_aimed_rot_max_deg: float = 0.0       # camera rotation added while a bow or crossbow is aimed

@export_group("Lint tolerances")
@export var curve_back_eps: float = 0.0005              # a timing curve may step back by this much (sampling noise) before it counts as going backwards
@export var enemy_peak_eps_s: float = 0.03              # the blow's speed peak lies at least this far inside the active window (an edge peak is a windup peak)
@export var enemy_blow_over_windup: float = 0.9          # the played windup may reach at most this share of the blow's own peak speed
@export var enemy_peak_speed_min_mps: float = 6.0       # the weapon hand's peak speed in an attack clip (a weaker blow is no strike)
@export var enemy_apex_min_clip_s: float = 0.1          # a clip whose apex is earlier than this starts at the top: the ease is the crossfade, no crawl rule
