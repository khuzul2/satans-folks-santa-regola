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
@export var step_min_headroom: float = 0.04  # least lift worth trying when a lintel caps the step (m)
@export var step_try_decrement: float = 0.03  # lift is retried this much lower each time the head hits a lintel (m)
@export var step_cam_speed: float = 2.1  # m/s the head eases back to its height after a step (smooth, no pop)
@export var step_cam_max_lag: float = 0.8  # most height the head may owe a run of steps (m)
@export var step_cam_slope: float = 0.0  # rise per metre walked that is a slope, not a step
@export var step_cam_slack: float = 0.002  # a floor drop up to this plus the slope allowance is not a step (m)
@export var floor_max_angle_deg: float = 45.0
@export var floor_snap: float = 0.4

@export_group("Defence")
@export var behind_dot: float = -0.2  # a blow whose origin is behind the view by more than this dot product ignores the guard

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
@export var execute_buffer_s: float = 0.25   # R pressed a moment early (during a shove's recovery) still counts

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
@export var shove_cost: float = 12.0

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
@export var bob_dip_crouch: float = 0.006  # head dip depth per footfall (m); the step length is the stride_* of Noise
@export var bob_dip_walk: float = 0.012
@export var bob_dip_sprint: float = 0.022
@export var bob_sway: float = 0.006        # lateral sway per stride at walk (m)
@export var bob_roll_deg: float = 0.25     # roll with the sway at walk
@export var bob_ease_s: float = 0.25       # intensity eases in and out over this long
@export var bob_min_speed: float = 0.3     # below this the feet are still
@export var bob_settle_speed: float = 2.0  # m/s the unfinished step is completed at after stopping
@export var bob_coyote_s: float = 0.1      # the bob carries on across a brief loss of the floor
@export var landing_dip_per_speed: float = 0.012
@export var landing_dip_max: float = 0.18
@export var landing_min_speed: float = 4.0
@export var landing_spring_hz: float = 4.5   # the landing dip follows a critically damped spring in and out
@export var landing_hold_s: float = 0.1

@export_group("Hand lantern")
@export var lantern_swing_y: float = 0.012       # m: the lantern dips with each footfall, a little deeper than the head, and lags it
@export var lantern_swing_x: float = 0.008       # m per stride
@export var lantern_swing_roll_deg: float = 1.5
@export var lantern_swing_lag: float = 0.12      # steps the lantern trails the footfall by
@export var lantern_pendulum_hz: float = 1.3     # the lantern hangs from the fist and swings: its own frequency,
@export var lantern_pendulum_damping: float = 0.16  # damping ratio
@export var lantern_pendulum_gain: float = 0.35     # radians per second of swing per m/s^2 of body acceleration
@export var lantern_energy: float = 6.0          # the held light must read on a dark road; the forged scene's 1.0 is for display
@export var lantern_day_share: float = 0.2       # P3-60: the held lantern's light by day, as a share of the night's: a face at arm's length is not washed out
@export var hand_fill_energy: float = 1.1        # the flame as the arms see it: capped, so that a hand a few centimetres from it does not blow out
@export var lantern_range: float = 10.0          # m; useful reach on the road at 20:00 is about 8 m
@export var lantern_scale: float = 0.72          # viewmodel size against the forged mesh (0.33 m)
@export var lantern_raised_pos: Vector3 = Vector3(-0.34, -0.22, -0.56)   # hangs low on the left of the view (game-design.md 8.4: the left hand)
@export var lantern_lowered_pos: Vector3 = Vector3(-0.30, -0.70, -0.50)
@export var lantern_glow_energy: float = 0.75    # emission of the flame/horn surface: warm, never a white-out by day

@export_group("Off hand")
@export var torch_raised_pos: Vector3 = Vector3(-0.30, -0.24, -0.44)   # within the arm: at z -0.60 the hand hung 9 cm short of the shaft
@export var torch_lowered_pos: Vector3 = Vector3(-0.30, -0.72, -0.50)
@export var torch_scale: float = 0.8
@export var torch_energy: float = 4.5
@export var torch_range: float = 7.0              # art-direction.md 2.2: torch radius 7 m with flicker
@export var torch_burn_s: float = 300.0           # game-design.md alchemy: the pitch torch burns 5 minutes
@export var ward_pos: Vector3 = Vector3(-0.30, -0.26, -0.50)
@export var bandage_pos: Vector3 = Vector3(-0.17, -0.19, -0.46)         # P3-K: the roll the off hand winds round the wrist while the bandage key is held (camera space)
@export var bandage_circle_m: float = 0.035                             # the roll circles the forearm in a small ring
@export var bandage_turns: float = 5.0                                  # wraps over a whole bandaging
@export var bandage_lantern_drop_m: float = 0.30                        # the lantern is hung low (still lit) while both hands work
@export var bandage_scale: float = 1.6
@export var shield_guard_pos: Vector3 = Vector3(-0.19, -0.17, -0.60)   # raised in a block
@export var shield_scale: float = 0.66
@export var shield_guard_regen_per_s: float = 6.0 # regenerates out of combat (game-design.md 8.5)
@export var drop_forward_m: float = 0.7
@export var drop_speed: float = 1.8
@export var dropped_light_scale: float = 1.0
@export var dropped_energy_mult: float = 0.7
@export var dropped_light_lift_m: float = 0.35      # P3-66: a lying flame lights from at least this high over the ground, or what is under it burns out pale
@export var rain_out_s: float = 6.0               # a light lying in the open in rain goes out after this long
@export var storm_out_s: float = 2.5
@export var trample_min_speed: float = 3.6        # a body running over a dropped light puts it out
@export var trample_radius_m: float = 0.35
@export var pickup_prompt: StringName = &"PROMPT_PICK_UP_LIGHT"
@export var fire_spread_radius_m: float = 1.6
@export var fire_spread_delay_s: float = 1.4
@export var fire_burn_s: float = 8.0              # fire oil burns 8 s (game-design.md 9)
@export var fire_radius_m: float = 0.8
@export var fire_max: int = 6
@export var fire_ignite_radius_m: float = 0.5
