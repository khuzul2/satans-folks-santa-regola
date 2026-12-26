class_name SkyHuntTuning
extends Resource
## Numbers of the hunt in the sky (content/audio/sky_hunt_tuning.tres; game-design.md 8.7). Hours are clock hours.

const PATH: String = "res://content/audio/sky_hunt_tuning.tres"

@export_group("Which nights, and when")
@export var min_shadow: int = 2
@export var night_chance: float = 0.25
@export var hour_from: float = 23.0                 # the seeded hour lies in the deep night
@export var hour_to: float = 3.0
@export var latest_hour: float = 4.4                # blocked until past this: dropped (it must end before the day turns at 05:00)
@export var length_min_s: float = 15.0
@export var length_max_s: float = 25.0

@export_group("Keeping clear")
@export var calm_s: float = 30.0                    # not begun until this long after the last thing that bars it
@export var abort_fade_s: float = 1.8               # something begins while it passes: gone within 2 s
@export var check_s: float = 0.25

@export_group("The way across the sky")
@export var reach_m: float = 260.0                  # it starts this far downwind and ends this far upwind
@export var height_m: float = 70.0
@export var side_max_m: float = 40.0                # how far off straight overhead the line may run
@export var fade_in_s: float = 4.0
@export var fade_out_s: float = 5.0

@export_group("Filtering")
@export var cutoff_far_hz: float = 900.0
@export var cutoff_near_hz: float = 3200.0
@export var indoor_cutoff_hz: float = 700.0

@export_group("The village")
@export var shutter_radius_m: float = 110.0         # windows this near the player go dark
@export var shutter_delay_s: float = 4.0            # one house after another, within this
@export var shutter_dark: float = 0.85              # share of the window glow taken away
@export var subtitle_s: float = 4.0
