class_name PlayerTuning
extends Resource
## Movement, stamina and feel numbers of the player (game-design.md 3, 7, 8.1 to 8.3).
## Lives in content/moves/player_tuning.tres until M2 consolidates it with content/rules/.

@export_group("Body")
@export var height_standing: float = 1.8
@export var height_crouched: float = 1.1
@export var radius: float = 0.3
@export var eye_height_standing: float = 1.62
@export var eye_height_crouched: float = 0.95
@export var eye_lerp_speed: float = 10.0
@export var step_height: float = 0.35
@export var step_margin: float = 0.02
@export var floor_max_angle_deg: float = 45.0
@export var floor_snap: float = 0.4

@export_group("Speed")
@export var walk_speed: float = 3.2
@export var sprint_speed: float = 5.4
@export var crouch_speed: float = 1.6
@export var ground_accel: float = 45.0
@export var ground_decel: float = 55.0
@export var air_accel: float = 8.0
@export var gravity: float = 20.0
@export var jump_velocity: float = 6.0
@export var coyote_time: float = 0.12
@export var input_buffer_s: float = 0.15

@export_group("Mantle")
@export var mantle_max_height: float = 1.2
@export var mantle_min_height: float = 0.5
@export var mantle_tolerance: float = 0.02
@export var mantle_reach: float = 0.6
@export var mantle_probe_radius: float = 0.25
@export var mantle_duration: float = 0.45
@export var mantle_flat_normal_y: float = 0.9

@export_group("Wounds")   # indexed by Enums.WoundTier: UNHURT, GLANCING, MINOR, MAJOR, GRIEVOUS, DEAD
@export var wound_speed_factor: Array[float] = [1.0, 1.0, 1.0, 0.9, 0.5, 0.0]
@export var wound_regen_factor: Array[float] = [1.0, 1.0, 0.9, 0.9, 0.9, 0.0]
@export var wound_max_stamina_factor: Array[float] = [1.0, 1.0, 1.0, 0.75, 0.75, 0.0]
@export var wound_can_sprint: Array[bool] = [true, true, true, true, false, false]
@export var bandage_walk_speed: float = 1.0

@export_group("Stamina")
@export var stamina_max: float = 100.0
@export var stamina_regen_per_s: float = 22.0
@export var stamina_regen_delay_s: float = 0.8
@export var winded_s: float = 1.5
@export var dodge_cost: float = 15.0

@export_group("Dodge")
@export var dodge_distance: float = 2.5
@export var dodge_duration: float = 0.3
@export var dodge_immunity_s: float = 0.2

@export_group("Noise")
@export var noise_radius_crouch: float = 2.0
@export var noise_radius_walk: float = 6.0
@export var noise_radius_sprint: float = 14.0
@export var stride_crouch: float = 1.0
@export var stride_walk: float = 1.5
@export var stride_sprint: float = 2.1

@export_group("Look and feel")
@export var mouse_radians_per_pixel: float = 0.0022
@export var pad_look_rad_per_s: float = 3.0
@export var pitch_limit_deg: float = 85.0
@export var bob_amplitude: float = 0.04
@export var bob_sway: float = 0.02
@export var bob_frequency: float = 1.9     # cycles per metre
@export var landing_dip_per_speed: float = 0.012
@export var landing_dip_max: float = 0.18
@export var landing_min_speed: float = 4.0
@export var landing_recover_speed: float = 1.2

@export_group("Hand lantern")
@export var lantern_energy: float = 6.0          # the held light must read on a dark road; the forged scene's 1.0 is for display
@export var lantern_range: float = 10.0          # m; useful reach on the road at 20:00 is about 8 m
@export var lantern_scale: float = 0.72          # viewmodel size against the forged mesh (0.33 m)
@export var lantern_raised_pos: Vector3 = Vector3(0.36, -0.27, -0.66)    # hangs low on the right of the view
@export var lantern_lowered_pos: Vector3 = Vector3(0.30, -0.70, -0.50)
@export var lantern_glow_energy: float = 0.75    # emission of the flame/horn surface: warm, never a white-out by day
