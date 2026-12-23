class_name DayWindowTuning
extends Resource
## MOOD-12 (trial): one small window lights the rented room by day (content/light/day_window.tres).

const PATH: String = "res://content/light/day_window.tres"

@export var room_ambient: Color = Color(0.20, 0.22, 0.24)    # the room's ambient light under a clear noon sky
@export var room_ambient_energy: float = 0.60
@export var sky_at_full: float = 0.77              # the sky's brightness (linear, times its energy) that gives the values here
@export var patch_energy: float = 16.0
@export var patch_color: Color = Color(0.86, 0.90, 0.95)
@export var patch_range_m: float = 3.2
@export var patch_angle_deg: float = 26.0
@export var patch_softness: float = 0.8            # spot_angle_attenuation: higher is a harder rim
@export var dust_alpha: float = 0.13
