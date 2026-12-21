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
@export var pop_speed_jump_mps: float = 3.0             # weapon tip, hands and bones: change of speed between two 60 Hz frames
@export var pop_rot_jump_dps: float = 600.0             # bones and weapon: change of angular speed between two 60 Hz frames

@export_group("Crossfades")
@export var fade_hit_s: float = 0.05                    # into an additive hit reaction
@export var fade_locomotion_s: float = 0.25             # between locomotion clips
@export var fade_default_s: float = 0.15                # every other clip change
@export var fade_ragdoll_s: float = 0.15                # animation to ragdoll at death
@export var crowd_phase_min_s: float = 0.1              # two actors of one archetype never play one clip closer in phase
@export var crowd_speed_jitter: float = 0.08            # one-shots play at 1 +- this in crowds

@export_group("Hit reactions")
@export var hit_lean_max_deg: float = 12.0              # spine and pelvis lean away from HitInfo.direction, full weight
@export var hit_lean_spring_hz: float = 5.0
@export var hit_lean_damping: float = 0.45              # damping ratio of the lean spring
@export var hit_flinch_weight: float = 0.8              # additive upper-body flinch blend amount

@export_group("Camera")
@export var camera_kick_max_deg: float = 6.0            # largest camera kick of any move or hit
@export var camera_aimed_rot_max_deg: float = 0.0       # camera rotation added while a bow or crossbow is aimed

@export_group("Lint tolerances")
@export var curve_back_eps: float = 0.0005              # a timing curve may step back by this much (sampling noise) before it counts as going backwards
@export var clip_timing_eps_s: float = 0.03             # an attack clip's blow may land this far from windup_s (Brain.WIND_SPEED_MIN/MAX clamp the clip speed)
