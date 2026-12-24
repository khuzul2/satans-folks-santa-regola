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
## MOOD-6: the share of each weather in percent; the five add up to 100. All spells last alike, so a share of the spells
## is that share of the time. Day and night alike: the rotation has no split. These are working values, not yet settled.
## Before MOOD-6 (main) they were clear 25, fog 25, rain 25, storm 25, drizzle 0: those numbers give main's rotation back.
## Rain and storm wash; drizzle does not. See Clock._draw_weather for how a seed keeps its spells when shares change.
@export var share_clear: int = 0       # plain overcast
@export var share_fog: int = 0
@export var share_rain: int = 0
@export var share_storm: int = 0
@export var share_drizzle: int = 0
@export var rain_light_range_multiplier: float = 0.0
@export var start_day: int = 0
@export var start_hour: float = 0.0
## The first dawn (game-design.md 16 beat 3, "continuous light, waking village") is never a storm: on `scripted_clear_day`
## the weather is clear until `scripted_clear_until_hour`. -1 turns the override off.
@export var scripted_clear_day: int = -1
@export var scripted_clear_until_hour: float = 0.0
