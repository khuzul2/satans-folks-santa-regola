class_name DayWindowTuning
extends Resource
## MOOD-12: one room lit by one small window by day (content/light/day_window.tres, DayWindow).

const PATH: String = "res://content/light/day_window.tres"

@export var ambient_share: float = 0.22       # of the sky's ambient light that the room's own surfaces keep at noon
@export var ambient_share_dim: float = 0.4     # ... and under a low sky (morning, early evening)
@export var weather_share: PackedFloat32Array = PackedFloat32Array([1.0, 0.75, 0.65, 0.5, 0.8])    # by Enums.Weather: clear, fog, rain, storm, drizzle
@export var door_ambient_share: float = 0.6    # the room's door keeps more: its other side is the corridor's
@export var sky_at_full: float = 0.77         # a sky this bright (linear) gives the window its full light
@export var sky_floor: float = 0.6            # ... and a dim one (dawn, dusk, storm) never less than this share
@export var light_energy: float = 4.0
@export var light_color: Color = Color(0.84, 0.88, 0.95)
@export var light_range_m: float = 8.0
@export var light_angle_deg: float = 38.0
@export var light_softness: float = 1.4       # spot angle attenuation: the cone has no rim
@export var light_falloff: float = 0.5
@export var shaft_alpha: float = 0.025
@export var dust_alpha: float = 0.13
@export var scan_s: float = 0.4               # how often the people in the room are looked for
