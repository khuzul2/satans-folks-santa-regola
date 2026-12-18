class_name SinTuning
extends Resource
## Cede to Sin numbers (game-design.md 4). Values live in content/rules/sin.tres.

@export var sin_max: int = 0
@export var hold_s: float = 0.0
@export var ire_duration_s: float = 0.0
@export var ire_exhausted_s: float = 0.0
@export var ire_slow_regen_s: float = 0.0
@export var ire_trail_s: float = 0.0
@export var avarice_duration_s: float = 0.0
@export var pride_duration_s: float = 0.0
@export var pride_notice_s: float = 0.0
@export var murder_ire: int = 0
@export var child_murder_ire: int = 0
@export var trait_stage1_at: int = 0
@export var trait_stage2_at: int = 0
@export var temptation_min_sin: int = 0
@export var temptation_min_shadow: int = 0
@export var temptation_duration_s: float = 0.0
@export var band_base: float = 0.0
@export var band_per_sin: float = 0.0
@export var band_per_shadow: float = 0.0
@export var fail_after_s: float = 0.0
@export var temptation_cooldown_s: float = 0.0
@export var temptations_per_day: int = 0
@export var obsessed_gossip_standing_hundredths: int = 0
# Added in M0-06 (fields only)
@export var brink_at: int = 0
@export var temptation_max_shadow: int = 0           # no checks above this Shadow
@export var murder_ire_cycles_per_stain: int = 0     # a villager murder stains once per cycle
