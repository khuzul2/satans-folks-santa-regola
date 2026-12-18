class_name DetectionTuning
extends Resource
## Stealth and detection (game-design.md 7). Values live in content/rules/detection.tres.

@export var suspicion_investigate: float = 0.0
@export var suspicion_alerted: float = 0.0
@export var suspicion_max_gain_per_s: float = 0.0
@export var gain_base_per_s: float = 0.0
@export var decay_per_s: float = 0.0
@export var sight_cone_deg: float = 0.0
@export var sight_cone_max_deg: float = 0.0
@export var sight_range_day: float = 0.0
@export var sight_range_night_base: float = 0.0
@export var sight_range_night_light: float = 0.0
@export var sight_range_lantern: float = 0.0
@export var light_floor: float = 0.0
@export var light_floor_near: float = 0.0
@export var light_floor_near_m: float = 0.0
@export var lit_light_min: float = 0.0
@export var beast_smell_m: float = 0.0
@export var stance_stand: float = 0.0
@export var stance_crouch: float = 0.0
@export var stance_sprint: float = 0.0
@export var guilt_high: float = 0.0
@export var guilt_medium: float = 0.0
@export var guilt_low: float = 0.0
@export var guilt_hood: float = 0.0
@export var guilt_cap_suspicion: float = 0.0
@export var zeal_per_sin: float = 0.0
@export var zeal_per_mark: float = 0.0
@export var pride_zeal_multiplier: float = 0.0
@export var hearing_crouch_m: float = 0.0
@export var hearing_walk_m: float = 0.0
@export var hearing_sprint_m: float = 0.0
@export var hearing_combat_m: float = 0.0
@export var hearing_crank_m: float = 0.0
@export var hearing_scream_m: float = 0.0
@export var wall_hearing_factor: float = 0.0
@export var animal_alarm_m: float = 0.0
@export var animal_alarm_noise_m: float = 0.0
@export var patrol_min_suspicion: float = 0.0
