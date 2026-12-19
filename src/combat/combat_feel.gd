class_name CombatFeel
extends Resource
## Feel numbers of the player's melee and of the first-person rig (game-design.md 8.1, architecture.md 6.2).
## Lives in content/moves/combat_feel.tres. Nothing here is a damage number: those are WeaponDef and MoveDef.

@export_group("Attack")
@export var heavy_hold_s: float = 0.35            # attack held this long (from the press) makes the heavy
@export var chain_open_frac: float = 0.45         # share of recover after which the next light may start
@export var chain_reset_s: float = 0.45           # the chain starts over this long after a move ends
@export var blend_s: float = 0.09                 # the weapon eases from the pose it is in into a new move
@export var attack_move_factor: float = 0.45      # walking speed while swinging
@export var dir_threshold: float = 0.5            # move axis needed to count as a direction
@export var dir_roll_right_deg: float = -38.0     # swing path turned about the view axis: move right
@export var dir_roll_left_deg: float = 150.0      # move left (a rising backhand)
@export var dir_roll_back_deg: float = 80.0       # move back (a chop)
@export var hit_noise_radius: float = 9.0         # m, heard by the AI when a blow lands
@export var return_idle_s: float = 0.22           # blend back to the guard after the last recover

@export_group("Sweep")
@export var sweep_gap_m: float = 0.03             # a sub-step moves no point of the blade further than this
@export var sweep_max_steps: int = 80
@export var sweep_min_thickness: float = 0.06     # thin blades are swept with at least this box thickness (m)
@export var sweep_grow: float = 0.02              # the box is this much larger on every side (m)

@export_group("Hit feel")
@export var hit_stop_head_mult: float = 1.5       # head hits freeze a little longer
@export var hit_stop_heavy_mult: float = 1.6
@export var kick_swing_frac: float = 0.3          # share of MoveDef.camera_kick at the start of the swing
@export var kick_hit_frac: float = 1.0
@export var kick_stiffness: float = 220.0
@export var kick_damping: float = 20.0
@export var kick_max_deg: float = 6.0
@export var recoil_back_m: float = 0.045          # weapon pushed back by a landed blow
@export var recoil_pitch_deg: float = 7.0
@export var recoil_stiffness: float = 260.0
@export var recoil_damping: float = 22.0

@export_group("Arms")
@export var arms_scale: float = 1.25              # viewmodel scale of the forged arms
@export var shoulder_mid: Vector3 = Vector3(0.0, -0.20, 0.03)   # midpoint of the shoulders in camera space
@export var palm_offset: float = 0.06             # wrist to palm centre along the forearm, in model metres
@export var palm_depth: float = 0.035            # the handle lies this far into the palm from its centre, in model metres
@export var reach_margin: float = 0.985           # most of the straight arm length the wrist may use
@export var pole_left: Vector3 = Vector3(-0.30, -0.92, 0.25)    # elbow points there (camera space)
@export var pole_right: Vector3 = Vector3(0.30, -0.92, 0.25)
@export var finger_curl_rad: float = 2.5         # total curl of the four fingers round a handle
@export var thumb_curl_rad: float = 0.9
@export var rest_hand_left: Vector3 = Vector3(-0.27, -0.46, -0.30)
@export var rest_hand_right: Vector3 = Vector3(0.27, -0.46, -0.30)
@export var lantern_grip: Vector3 = Vector3(0.0, 0.11, 0.0)   # where the off hand takes the lantern, from its origin (camera space)
@export var draw_s: float = 0.32                  # raising a drawn weapon
@export var draw_drop_m: float = 0.55

@export_group("Sway")
@export var sway_look_m_per_rad: float = 0.035    # the weapon trails the view when it turns
@export var sway_look_max_m: float = 0.05
@export var sway_look_roll_deg_per_rad: float = 2.0
@export var sway_vel_m_per_ms: float = 0.006      # the weapon drifts against the walking velocity
@export var sway_follow: float = 9.0
@export var bob_y_m: float = 0.010                # per footfall
@export var bob_x_m: float = 0.006
@export var bob_roll_deg: float = 0.6
@export var bob_hz_per_ms: float = 0.55           # footfalls per second per m/s of ground speed
@export var breathe_m: float = 0.002
@export var breathe_hz: float = 0.23
