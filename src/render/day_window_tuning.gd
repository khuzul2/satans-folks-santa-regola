class_name DayWindowTuning
extends Resource
## MOOD-12: a room lit by one small window by day (content/light/day_window.tres, DayWindow). What all such rooms share;
## what is one room's own is in its DayWindowRoom.

const PATH: String = "res://content/light/day_window.tres"

@export var ambient_share: float = 0.22       # of the sky's ambient light that the room's own surfaces keep at noon
@export var ambient_share_dim: float = 0.4     # ... and under a low sky (morning, early evening)
@export var weather_share: PackedFloat32Array = PackedFloat32Array([1.0, 0.8, 0.8, 0.6, 0.85])    # by Enums.Weather: clear, fog, rain, storm, drizzle
@export var sky_at_full: float = 0.77         # a sky this bright (linear) gives the window its full light
@export var sky_floor: float = 0.6            # ... and a dim one (dawn, dusk, storm) never less than this share
@export var light_energy: float = 4.0
@export var light_color: Color = Color(0.84, 0.88, 0.95)
@export var light_range_m: float = 8.0
@export var light_angle_deg: float = 38.0
@export var light_softness: float = 1.4       # spot angle attenuation: the cone has no rim
@export var light_falloff: float = 0.5
## The door lies outside the window's cone, and the room's lamps are a faint point by day: a weak grey fill from inside
## keeps its outline findable. Shadowless, on the door's layer only; where it hangs is the room's (DayWindowRoom).
@export var door_fill_energy: float = 0.25
@export var door_fill_range_m: float = 2.4
@export var door_fill_angle_deg: float = 30.0
@export var shaft_alpha: float = 0.025
@export var dust_alpha: float = 0.13
@export var switch_s: float = 0.8             # how softly a window comes and goes with the eye going up or down the stair
@export var scan_s: float = 0.4               # how often the people in the room are looked for
