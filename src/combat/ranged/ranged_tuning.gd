class_name RangedTuning
extends Resource
## Numbers of the ranged weapons and of projectile flight (game-design.md 8.2, 8.5). Lives in content/rules/ranged.tres.
## Damage, armour pierce and ammo are the WeaponDef's; what is here is how the shots fly and how the hands move.

@export_group("Flight")
@export var gravity: float = 9.8                  # m/s^2, scaled per projectile by ProjectileSpec.gravity_scale
@export var max_flight_s: float = 6.0             # a shot still flying after this is gone
@export var kill_floor_y: float = -60.0           # below this it fell out of the world
@export var max_ray_hops: int = 8                 # shooter's own zones and dodged bodies skipped per tick
@export var head_height_m: float = 1.45           # a shot at the player above this over the feet is a head shot
@export var zero_range_m: float = 25.0            # the arrow is aimed to cross the crosshair at the target's range, up to this
@export var zero_range_min_m: float = 6.0
@export var aim_ray_m: float = 120.0              # the ray from the eye that finds the aim point

@export_group("Sticking")
@export var stuck_cap: int = 48                   # at most this many stay in the world; the oldest is taken out
@export var break_chance: float = 0.3             # pulled out again: 70 percent survive (game-design.md 8.5)
@export var pickup_radius_m: float = 0.16
@export var hit_noise_m: float = 8.0              # an arrow sticking is heard this far (silent for knives: spec noise 0)
@export var drop_probe_m: float = 6.0             # a projectile whose body went away falls to the ground within this

@export_group("Bow")
@export var bow_nock_s: float = 0.30              # raising the bow and laying the arrow on the string
@export var bow_draw_s: float = 0.85              # from the first pull to the full draw
@export var bow_min_draw: float = 0.22            # share of the draw below which letting go only relaxes the string
@export var bow_speed_min: float = 16.0           # m/s of a barely drawn arrow (a lob that drops within a few metres)
@export var bow_speed_max: float = 62.0           # m/s fully drawn (flat and far)
@export var bow_speed_curve: float = 1.3          # draw share raised to this gives the speed share (above 1: a short draw is slow)
@export var bow_damage_curve: float = 1.9         # the same for damage: a short draw hits well under half of a full one
@export var bow_zero_min_m: float = 6.0           # a barely drawn arrow is aimed to cross the crosshair no further than this
@export var bow_hold_free_s: float = 1.0          # the draw is free for this long, then it drains (game-design.md 8.2)
@export var bow_drain_per_s: float = 6.0
@export var bow_release_s: float = 0.32           # the string comes home, the hand relaxes
@export var bow_draw_len_m: float = 0.17          # how far the string is pulled (P3-K: was 0.42, which put the string hand at the camera: it was drawn as a huge claw; the string hand stays 0.3 m or more from the eye)
@export var bow_draw_side_m: float = 0.07         # P3-K: the string hand also draws out to the right (the bow's own x), so that it is not at the camera
@export var bow_noise_m: float = 5.0              # "Quiet"
@export var bow_stagger: float = 25.0
@export var bow_severity: int = 2
@export var shot_severity: int = 2                # wound severity of any thrown or shot blow (HitInfo.severity)

@export_group("Crossbow")
@export var crank_s: float = 3.0                  # one press winds the whole crank; the player can only move meanwhile
@export var crank_noise_m: float = 18.0           # game-design.md 7
@export var crossbow_speed: float = 78.0
@export var crossbow_release_s: float = 0.55
@export var crossbow_noise_m: float = 25.0        # a shot is a combat noise
@export var crossbow_hip_spread: float = 2.6      # sway multiplier when firing without steadying (block held)
@export var crossbow_stagger_mult: float = 1.0

@export_group("Throwing")
@export var throw_windup_s: float = 0.14
@export var knife_aim_share: float = 0.105         # how far towards the cocked arm an aimed knife is held (of the wind-up)
@export var throw_recover_s: float = 0.30
@export var knife_speed: float = 24.0
@export var knife_stagger: float = 25.0

@export_group("Stab")
## A ranged weapon pressed with an enemy this close stabs with what is in the hand instead of shooting (arrow, bolt, knife).
@export var stab_reach_m: float = 1.8             # an enemy hurt zone within this of the eye, ahead, turns the attack into a stab
@export var stab_radius_m: float = 0.4            # radius of the probe sphere
@export var stab_s: float = 0.5                   # the whole stab
@export var stab_hit_frac: float = 0.5            # share of it at which the point lands
@export var stab_damage_bow: float = 5.0          # arrow in hand (a knife's light blow is 9)
@export var stab_damage_crossbow: float = 6.0     # bolt in hand
@export var stab_damage_knife: float = 8.0       # the throwing knife in hand
@export var stab_stagger: float = 12.0
@export var stab_severity: int = 1
@export var stab_point_m: float = 0.40            # how far the point of the held arrow or bolt stands out of the fist

@export_group("Aim")
@export var aim_linger_s: float = 0.45            # the weapon is lowered this long after the last aim input
@export var aim_move_factor: float = 0.5          # walking speed factor while aiming or drawing
@export var aim_fov_factor: float = 0.9           # field of view factor when steadied (block held)
@export var aim_blend_per_s: float = 9.0
@export var sway_base_deg: float = 0.30
@export var sway_hold_deg_per_s: float = 0.55     # grows with the time at full draw
@export var sway_max_deg: float = 3.0
@export var sway_steady_mult: float = 0.35
@export var sway_crouch_mult: float = 0.7
@export var sway_move_mult: float = 2.2
@export var sway_winded_mult: float = 2.5
@export var sway_hz: float = 1.3
@export var kick_bow: Vector3 = Vector3(0.7, 0.0, 0.2)
@export var kick_crossbow: Vector3 = Vector3(2.4, 0.0, 0.6)
@export var kick_throw: Vector3 = Vector3(0.8, -0.3, 0.0)
@export var hit_kick: Vector3 = Vector3(0.5, 0.0, 0.0)
@export var kick_stab: Vector3 = Vector3(0.9, 0.0, -0.2)

@export_group("Poses")
## Grip frame in camera space: [x, y, z, pitch_deg, yaw_deg, roll_deg]. Right hand holds the weapon.
@export var bow_carried: PackedFloat32Array = PackedFloat32Array([0.24, -0.42, -0.70, 8.0, -6.0, -14.0])
@export var bow_aim: PackedFloat32Array = PackedFloat32Array([0.12, -0.23, -0.95, 0.0, 0.0, 0.0])
@export var crossbow_carried: PackedFloat32Array = PackedFloat32Array([0.17, -0.20, -0.34, -8.0, 4.0, -6.0])
@export var crossbow_aim: PackedFloat32Array = PackedFloat32Array([0.05, -0.15, -0.30, 0.0, 0.0, 0.0])
@export var crossbow_crank: PackedFloat32Array = PackedFloat32Array([0.05, -0.15, -0.14, 10.0, 0.0, 0.0])
@export var knife_carried: PackedFloat32Array = PackedFloat32Array([0.22, -0.30, -0.42, -38.0, 0.0, 10.0])
@export var knife_cock: PackedFloat32Array = PackedFloat32Array([0.30, -0.02, -0.16, 34.0, 0.0, 18.0])
@export var knife_throw_pose: PackedFloat32Array = PackedFloat32Array([0.10, -0.18, -0.80, -86.0, 0.0, 0.0])
@export var stab_wind: PackedFloat32Array = PackedFloat32Array([0.20, -0.17, -0.20, -58.0, 6.0, 14.0])      # hand drawn back
@export var stab_thrust: PackedFloat32Array = PackedFloat32Array([0.07, -0.15, -0.62, -86.0, -2.0, 0.0])    # point driven forward
@export var stab_off_hand: Vector3 = Vector3(-0.26, -0.16, -0.06)         # where the left hand waits during a stab, in the grip frame's own axes (x right, y back along the point, z up)
@export var crank_hand_centre: Vector3 = Vector3(-0.125, 0.125, 0.10)   # the winding handle's axle at the stock (weapon frame)
@export var crank_hand_radius: float = 0.045                        # the left hand's circle round it, in metres
@export var crank_turns_per_s: float = 1.6
@export var crossbow_off_hand: Vector3 = Vector3(-0.055, -0.06, -0.52)   # the fore-end the left hand cradles (model space)
@export var crossbow_bolt_rest: Vector3 = Vector3(0.0, 0.0405, -0.655)    # where the loaded bolt lies (model space, tip direction -Z)
@export var crossbow_muzzle: Vector3 = Vector3(0.0, 0.04, -0.60)       # where a bolt leaves (model space), wherever the loaded one is drawn
