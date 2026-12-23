class_name ClockTuning
extends Resource
## The clock (game-design.md 2). Values live in content/rules/clock.tres.

@export var cycle_real_s: float = 0.0
@export var day_start_hour: float = 0.0
@export var dawn_start_hour: float = 0.0
@export var day_phase_start_hour: float = 0.0
@export var dusk_start_hour: float = 0.0
@export var night_start_hour: float = 0.0
@export var dawn_real_s: float = 0.0
@export var day_real_s: float = 0.0
@export var dusk_real_s: float = 0.0
@export var night_real_s: float = 0.0
@export var dialogue_time_scale: float = 0.0
@export var bell_hours: Array[float] = []            # order of Enums.Bell
@export var weather_min_real_s: float = 0.0
@export var weather_max_real_s: float = 0.0
## Share of each spell, by Enums.Weather (any scale; all spells last alike, so this is also the share of the time). Day and
## night alike: the rotation has no split.
@export var weather_weights: Array[int] = []
@export var rain_light_range_multiplier: float = 0.0
@export var start_day: int = 0
@export var start_hour: float = 0.0
## The first dawn (game-design.md 16 beat 3, "continuous light, waking village") is never a storm: on `scripted_clear_day`
## the weather is clear until `scripted_clear_until_hour`. -1 turns the override off.
@export var scripted_clear_day: int = -1
@export var scripted_clear_until_hour: float = 0.0
