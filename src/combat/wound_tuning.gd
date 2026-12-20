class_name WoundTuning
extends Resource
## Numbers of the player's wounds, Ire and executions that are not in CombatTuning (game-design.md 8.2, 8.3, 4).
## Values live in content/rules/wounds.tres. Per-tier arrays are indexed by Enums.WoundTier
## (UNHURT, GLANCING, MINOR, MAJOR, GRIEVOUS, DEAD).

## Camera sway of a wounded body: peak angle (deg) and rate (Hz) per tier, extra roll tilt (deg) per tier.
@export var sway_deg: Array[float] = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
@export var sway_hz: Array[float] = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
@export var tilt_deg: Array[float] = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
## Seconds between blood drops on the ground per tier (0 = none): Minor "leaves blood drops", Major "steady trail".
@export var drip_interval_s: Array[float] = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
@export var drip_radius_m: float = 0.09
## The blood bar of each wound point (P2-C): `blood_per_point` damage empties one bar; the overflow of a heavy blow carries into the
## next bars. A blow with no damage value (a bare severity) is worth `severity x blood_per_point`.
@export var blood_per_point: float = 20.0
## The bandage (P2-C): any wound can be bound; it takes `bandage_light_s` (a Grievous one keeps combat.bandage_s) and cures `bandage_cure_points`.
@export var bandage_light_s: float = 4.0
@export var bandage_cure_points: int = 1
@export var bandage_count_max: int = 3          # what "Arm yourself" and "Rest" give
@export var bandage_hint_s: float = 2.6         # how long the "cannot bandage" line stays
## Stagger and knock-down of the player.
@export var down_s: float = 0.7
@export var get_up_s: float = 0.5
@export var knockdown_severity: int = 3          # a blow of this severity that staggers also knocks the player down
@export var stagger_push_m: float = 0.0
## Ire (game-design.md 4).
@export var ire_offer_from_points: int = 5       # a fight is lost from this many wound points (Major) while in combat
@export var ire_offer_hold_s: float = 6.0        # the prompt stays this long after the last blow
@export var ire_cede_hold_s: float = 0.4        # the Cede key is held this long to cede (game-design.md 4); a tap does nothing
@export var ire_flash_s: float = 0.45           # the red pulse from the screen edges when the surge begins
@export var ire_fade_out_s: float = 1.6         # the red leaves over this long when it ends
@export var ire_exhausted_stamina: float = 0.0   # stamina left when the surge ends
@export var trail_spacing_m: float = 1.4
@export var trail_life_s: float = 60.0
@export var trail_max_points: int = 90
## Executions.
@export var execute_reach_m: float = 2.3
@export var execute_cone_deg: float = 38.0
@export var execute_stand_m: float = 1.25        # the player steps to this distance from the target
@export var execute_total_s: float = 1.15
@export var execute_strike_s: float = 0.58
@export var execute_turn_s: float = 0.28
@export var execute_raise_pitch_deg: float = 62.0
@export var execute_strike_pitch_deg: float = -48.0
@export var execute_raise_lift_m: float = 0.22
@export var execute_raise_roll_deg: float = 24.0     # the blade leans out over the right shoulder at the top of the raise
@export var execute_strike_roll_deg: float = -18.0   # and cuts down across the body
@export var execute_raise_side_m: float = 0.10
@export var execute_strike_side_m: float = -0.09
@export var execute_wind_back_m: float = 0.06        # a short pull back before the raise: the anticipation of a cut
@export var execute_target_height_m: float = 1.45   # where the head of the camera aims (neck of a standing adult)
@export var execute_axe_ids: Array[StringName] = [&"wpn_handaxe"]
@export var execute_blood_severity: float = 1.0
