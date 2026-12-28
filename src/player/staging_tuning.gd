class_name StagingTuning
extends Resource
## Numbers of the staged moments (content/rules/staging.tres): the camera and the key light of a talk, and the player's death.

const PATH: String = "res://content/rules/staging.tres"

@export_group("Talk camera")
@export var talk_fov_factor: float = 0.74          # of Settings.fov, at the end of the push-in
@export var talk_in_s: float = 1.6
@export var talk_out_s: float = 0.5

@export_group("Talk key light")
@export var key_energy: float = 0.4
@export var key_range_m: float = 1.6
@export var key_distance_m: float = 0.85           # from the middle of the head
@export var key_cone_deg: float = 34.0             # spot angle: head and shoulders
@export var key_off_axis_min_deg: float = 35.0     # off the line from the face to the eye: never frontal
@export var key_off_axis_max_deg: float = 60.0
@export var key_clock_max_deg: float = 100.0       # round that line, 0 = from above: never from below
@export var key_lamp_near_m: float = 6.0
@export var key_lamp_min_energy: float = 0.05
@export var key_moon_color: Color = Color(0.55, 0.66, 0.85)
@export var key_moon_off_axis_deg: float = 55.0
@export var key_moon_clock_deg: float = 45.0       # high and to one side
@export var key_indoor_day_share: float = 0.5      # of the night's energy, under a roof by day (outdoors by day: none)

@export_group("Death")
@export var death_sink_delay_s: float = 0.25       # after the death, while the fall lands
@export var death_sink_s: float = 1.6
@export var death_eye_m: float = 0.28              # above the floor
@export var death_roll_deg: float = 38.0
@export var death_turn_s: float = 1.8
@export var death_turn_max_deg: float = 100.0
@export var death_pitch_max_deg: float = 60.0
@export var death_killer_range_m: float = 8.0
@export var death_hands_s: float = 0.6             # the weapon sinks out of the view
@export var death_light_at: Vector3 = Vector3(-0.65, -0.45, -0.25)     # where the light leaves the hand (camera space): beside the head, clear of the killer
@export var death_light_speed: float = 0.2
