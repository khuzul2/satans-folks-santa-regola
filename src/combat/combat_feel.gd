class_name CombatFeel
extends Resource
## Feel numbers of the player's melee and of the first-person rig (game-design.md 8.1, architecture.md 6.2).
## Lives in content/moves/combat_feel.tres. Nothing here is a damage number: those are WeaponDef and MoveDef.

const BOW_HAND_BACK_S: float = 0.12       # P3-V: the string hand from a full draw back to the nock

@export_group("Attack")
@export var heavy_hold_s: float = 0.18            # attack held this long (from the press) draws the weapon back for the heavy
@export var heavy_full_s: float = 0.5             # ... and from this long after the press the charge is full; the release strikes
@export var charge_tremble_m: float = 0.006       # the drawn weapon trembles this far at full charge
@export var charge_tug: Vector3 = Vector3(0.0, 0.008, 0.024)   # ... and as it becomes full it is pulled this much further back (camera space, drawn only)
@export var charge_tug_s: float = 0.08            # ... over this long
@export var light_ease_s: float = 0.05            # a press held longer than this and let go as a click strikes no sooner than this after the release
@export var charge_full_kick: Vector3 = Vector3(1.2, 0.0, 0.0)   # camera pitch, yaw, roll (deg) as the charge becomes full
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
@export var hit_stop_heavy_mult: float = 1.6
@export var kick_swing_frac: float = 0.3          # share of MoveDef.camera_kick at the start of the swing
@export var kick_hit_frac: float = 1.0
@export var parried_recoil: float = 2.0           # the weapon bounces off a parry (HitOutcome.PARRIED on the player's blow)
@export var blocked_recoil: float = 1.2
@export var blocked_hit_stop_frac: float = 0.5    # share of the move's hit-stop when the blow is blocked
@export var blocked_kick_frac: float = 0.5
@export var kick_stiffness: float = 220.0
@export var kick_damping: float = 20.0
@export var kick_max_deg: float = 6.0
@export var recoil_back_m: float = 0.045          # weapon pushed back by a landed blow
@export var recoil_pitch_deg: float = 7.0
@export var recoil_stiffness: float = 260.0
@export var recoil_damping: float = 22.0

@export_group("Weight")
@export var weight_ref_damage: float = 24.0       # damage dealt that counts as weight 1: hit-stop, camera kick, recoil and stagger time scale with it
@export var weight_min: float = 0.45
@export var weight_max: float = 2.2
@export var heavy_layer_weight: float = 1.4       # from this weight a second thud is layered under the hit cue
@export var hit_stop_max_s: float = 0.26
@export var stagger_time_max_mult: float = 1.8    # most a weighty blow lengthens a staggered target's time down

@export_group("Solid")
@export var wall_stagger_hard_s: float = 0.4      # stone, iron: the arms are thrown off for this long (no attack, no chain)
@export var wall_stagger_soft_s: float = 0.18     # wood
@export var wall_recoil: float = 2.4
@export var wall_kick_frac: float = 0.9
@export var wall_bounce_s: float = 0.16           # the weapon eases from where it struck back into the recovery
@export var wall_back_frac: float = 0.55          # the recovery resumes at this share of its length
@export var attack_pitch_comp: float = 0.08         # a blow with the view tipped down is turned back up by this share of the pitch (it reaches a belly, not the floor)
@export var wall_depth_max_m: float = 0.5          # the weapon is brought out of the wall by how deep its blade went, at the most this
@export var wall_back_m: float = 0.04             # the bounce starts this far back from the contact
@export var wall_pull_max_m: float = 0.4          # most the weapon is drawn back toward the body when pressed to a wall
@export var crossbow_wall_sink_m: float = 1.2     # P3-Z3: nose to a wall the crossbow is not tipped up to the eye but lowered by this much: it and its hands leave the picture
@export var crossbow_wall_dip_deg: float = 60.0   # P3-Z4: ... and its nose dips by this much, or the carried front end stood alone at the bottom edge
@export var wall_pull_pitch_deg: float = 80.0     # and the tip raised by this much at the most
@export var wall_pull_long_len_m: float = 1.0      # P2-J: a weapon longer than this (the pitchfork) is not tipped up against a wall: the shaft slides back through the hands ...
@export var wall_pull_long_slide_m: float = 0.9    # ... by this much at the most (the hands take it nearer the tines, the butt goes behind the body), and ...
@export var wall_pull_long_dir: Vector3 = Vector3(-0.3, 0.6, -0.8)   # ... is laid toward this direction (camera space: left, a little up, forward), so that the tines stay in view and short of the wall
@export var wall_pull_long_clear_m: float = 0.25  # the tines stop this far short of the wall
@export var wall_pull_margin_m: float = 0.04
@export var wall_pull_drawn_margin_m: float = 0.05   # P3-V: the clearance the DRAWN carried weapon keeps (the hit path keeps wall_pull_margin_m)
@export var wall_pull_near_margin_m: float = 0.03  # P3-V: a drawn carried weapon is never brought nearer the eye than its pose has it, less this
@export var wall_pull_blow_margin_m: float = 0.02  # P3-V: the same margin while a blow runs: its recoil off the wall has already brought the pose nearer
@export var wall_turn_dir: Vector3 = Vector3(-0.12, 1.0, 0.02)   # P3-V: a melee weapon before a wall turns its axis toward this (camera space: up, a little across) ...
@export var wall_turn_long_dir: Vector3 = Vector3(0.3, 1.0, -0.1)     # ... a long shaft leans outward, so that it passes beside the eye ...
@export var wall_turn_shift: Vector3 = Vector3.ZERO   # ... and the fist moves by this much at the full turn
@export var wall_turn_long_off_shoulder: Vector3 = Vector3(0.1, -0.12, 0.0)   # ... the upper hand's shoulder gives way (camera space), so that its arm stays below the view
@export var wall_turn_rate: float = 8.0             # turns per second of the whole way, in and out
@export var off_hand_dip: Vector3 = Vector3(-0.05, -0.02, 0.05)   # P3-V: the free hand, lantern or buckler gets out of the way of a one-handed blow (camera space) ...
@export var off_hand_dip_rate: float = 7.0          # ... and back, in this many ways per second
@export var string_travel_arc: Vector3 = Vector3(0.06, -0.02, 0.05)   # P3-V: the free hand's way to the bow string bows out by this (camera space), round the limb
@export var bow_blend_radius_m: float = -0.0023      # P3-V: between carrying and aiming the bow the hand comes this much nearer the grip half way (negative) ...
@export var bow_blend_open: PackedFloat32Array = PackedFloat32Array([0.42, 0.07, 0.83, -0.32, 0.02])   # ... and each finger (index to thumb) eases this far open
@export var wall_pull_on_hit: float = 1.0         # the share of the pull the weapon is put at the moment it strikes a wall
@export var wall_pull_in_rate: float = 30.0
@export var wall_pull_out_rate: float = 9.0
# P3-V: the pull is off while a blade strikes; coming back on in one tick it threw a carried weapon 0.4 m past the eye at the start of the recovery
@export var prop_impulse: float = 3.0             # impulse of a swing of weight 1 on a physics prop
@export var held_yaw_deg: Dictionary[StringName, float] = {&"wpn_handaxe": 90.0}   # the held model turned about its shaft, so that the edge leads the swing

@export_group("Arms")
@export var vm_fov_deg: float = 58.0          # P3-G: the arms and what they hold are drawn by a narrower camera (vertical degrees; 0 = the world camera): see shaders/inc/viewmodel.gdshaderinc
@export var vm_ref_depth_m: float = 0.7         # the distance at which the viewmodel keeps the size the world camera would give it
@export var vm_scale: float = 0.9                # the picture of the viewmodel is drawn this much smaller than the world camera would draw it at the reference depth
@export var vm_squash: float = 0.9               # how far the viewmodel's depth is pulled to the front of the world (0 = real depth, 1 = always in front)
@export var arms_scale: float = 1.25              # viewmodel scale of the forged arms
@export var shoulder_mid: Vector3 = Vector3(0.0, -0.20, 0.03)   # midpoint of the shoulders in camera space
@export var hand_scale: float = 1.0               # P3-R: the artist's hand is forged at its final size (forge_fp_arms_artist.py HAND_K); this is only a tuning multiplier on the hand bone (was 0.82 with pre-divided vertices)
@export var palm_offset: float = 0.076            # wrist to palm centre along the forearm, in model metres
## P3-Y: how far a blow's HIT path is carried past the arm's reach clamp (metres, level with the ground: y up, -z forward): the body goes with a short blade.
## By move id, or "<move id>|<direction>" for one direction of it (forward, right, left, back). The drawn weapon does not move.
## The knife: without this its light blows landed only to about 0.70 m (weapon reach 0.9). A right blow is rolled low and, seen from above, near the
## player, so it needs more; light_2 and light_3 to the right need 0.36 and 0.33 m to land at 0.88 m
## (measured on the slightest of the mob's bodies: the women's are about 5 cm slimmer than the men's). The heavy to the
## right, left and back passed a body at 0.62 m by; their shifts also carry that blow's far limit about 0.1 m further in those three directions, which
## closes its misses at 0.65 to 0.70 m.
@export var hit_shift_m: Dictionary[StringName, Vector3] = {
	&"mv_knife_light_1": Vector3(0.0, 0.0, -0.15),
	&"mv_knife_light_2": Vector3(0.0, 0.0, -0.15),
	&"mv_knife_light_3": Vector3(0.0, 0.0, -0.15),
	&"mv_knife_light_1|right": Vector3(0.0, 0.15, -0.24),
	&"mv_knife_light_1|left": Vector3(0.0, 0.0, -0.24),
	&"mv_knife_light_1|back": Vector3(0.0, 0.10, -0.15),
	&"mv_knife_light_2|right": Vector3(0.0, 0.15, -0.36),
	&"mv_knife_light_3|right": Vector3(0.0, 0.15, -0.33),
	&"mv_knife_heavy|right": Vector3(0.0, 0.0, -0.10),
	&"mv_knife_heavy|left": Vector3(0.0, 0.0, -0.08),
	&"mv_knife_heavy|back": Vector3(0.0, 0.0, -0.10),
}
## A blow aimed at a head that first meets another part of that body counts on the head, if the blade touches the head in that swing
## (PlayerCombat._aimed_contact). Off: the first contact decides.
@export var head_aim_on: bool = true
## P3-83: such a blow is dealt when the hit path gets to the head, unless the drawn weapon's middle line would go deeper than this into the body
## on the way (0: always at once). Points inside the head are not counted.
@export var head_wait_depth_m: float = 0.10
@export var reach_margin: float = 0.985           # most of the straight arm length the wrist may use
@export var pole_left: Vector3 = Vector3(-0.30, -0.92, 0.25)    # elbow points there (camera space)
@export var pole_right: Vector3 = Vector3(0.30, -0.92, 0.25)
@export var overhand_knuckles: Vector3 = Vector3(0.25, 0.55, 1.0)   # P3-U: the way the back of the hand faces in the carried pose (camera space, right hand; mirrored for the left): towards the eye, a little up and out
@export var overhand_flip: bool = false     # P3-U: the thumb towards the butt and the fingers pointing inward, the forearm coming in from outside (the references)
@export var rest_hand_dir: Vector3 = Vector3(0.25, -0.35, -1.0)   # P3-U: the way the fingers of the empty left hand point (camera space; mirrored for the right)
@export var rest_hand_roll_deg: float = 0.0       # ... turned about that by this much
@export var off_item_roll_deg: float = 0.0        # P3-U: the fist on a shield, ward or bandage roll, turned about the handle
@export var lantern_roll_deg: float = 180.0         # the fist on the lantern's bail, turned about it
@export var lantern_lower_roll_deg: float = 30.0   # P3-V: the fist turns this far about the bar as the lantern is lowered (0 at rest)
@export var torch_roll_deg: float = 47.0       # the fist turned round the stave until the wrist is in its range (at 0 it was bent by 90 degrees)
@export var rest_hand_left: Vector3 = Vector3(-0.27, -0.46, -0.30)
@export var rest_hand_right: Vector3 = Vector3(0.27, -0.46, -0.30)
@export var lantern_grip: Vector3 = Vector3(0.0, 0.07, 0.0)   # where the off hand takes the lantern, from its origin (camera space)
@export var torch_grip: Vector3 = Vector3(0.002, -0.055, 0.0049)    # where the off hand takes the torch, from its origin (the torch node's space): the middle of the leaning stave
@export var torch_handle_dir: Vector3 = Vector3(0.0, 0.9957, 0.0922)   # a torch is held up, the fist round its shaft (which leans back by 6 cm over 65: tools/forge/weapons/offhand.py `lean`)
@export var two_hand_span_m: float = 0.22         # the left hand holds the shaft this far forward of the right (a pitchfork is held wide)
@export var held_slide_m: Dictionary[StringName, float] = {&"wpn_pitchfork": 0.56, &"wpn_handaxe": 0.17, &"wpn_knife": 0.05}   # the hand takes the shaft this far nearer the butt than the model's origin, so that the weapon reaches its table reach (game-design.md 8.5)
@export var held_grip_at: Dictionary[StringName, Vector3] = {&"wpn_crossbow": Vector3(0.01, -0.125, -0.30)}   # P2-J: where the main hand takes the piece, in the model's own space, when it is not the forged grip marker (the crossbow's marker floats behind the butt: the fist closes on the thin of the stock)
@export var held_scale: Dictionary[StringName, float] = {&"wpn_pitchfork": 1.25}   # a held piece drawn larger than life: the forged pitchfork is 1.7 m and the arms reach 0.5 m, game-design.md 8.5 says 2.2 m
@export var held_metallic_mult: float = 0.55      # held metal is less mirror-like, so that a lantern lights it
@export var lantern_handle_dir: Vector3 = Vector3(-1.0, 0.0, 0.0)   # the bail of the lantern runs across the view: the fist closes round it from above
@export var weapon_fill_energy: float = 0.3     # warm fill on the held weapon while a flame burns in the left hand; P3-X3: near the one on the arms, so that hands and weapon are lit alike
@export var weapon_fill_color: Color = Color(0.95, 0.72, 0.5)
@export var weapon_fill_range: float = 2.2
@export var weapon_fill_pos: Vector3 = Vector3(0.05, 0.12, 0.2)   # behind and left of the eye, camera space
@export var arms_fill_energy: float = 0.22       # P3-A: a faint, always-on fill on the arms layer only, so that hands and sleeves read in the dark and without a flame
@export var arms_fill_color: Color = Color(0.95, 0.72, 0.5)
@export var arms_fill_range: float = 1.4
@export var arms_fill_pos: Vector3 = Vector3(0.05, 0.12, 0.15)   # above and behind the eye, camera space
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

@export_group("Defence")
@export var block_move_factor: float = 0.5        # walking speed while guarding or shoving
@export var guard_raise_s: float = 0.09           # the weapon comes up into the guard
@export var guard_from_swing_s: float = 0.18      # P3-V: ... and out of a swing that the block cuts short (the drawn blade is far from the guard)
@export var guard_pos: Vector3 = Vector3(0.10, -0.16, -0.42)    # grip frame, camera space (right hand)
@export var guard_pos_two_hand: Vector3 = Vector3(0.0, -0.20, -0.40)
@export var guard_roll_deg: float = 32.0          # the tip leans across the body
@export var guard_roll_two_hand_deg: float = 80.0
@export var guard_pitch_deg: float = -16.0
@export var block_kick: Vector3 = Vector3(0.7, 0.0, -0.9)
@export var parry_kick: Vector3 = Vector3(1.2, 0.5, -1.6)
@export var parry_flash_energy: float = 9.0
@export var parry_flash_s: float = 0.14
@export var parry_flash_range: float = 3.5
@export var shove_windup_s: float = 0.10
@export var shove_active_s: float = 0.10
@export var shove_recover_s: float = 0.24
@export var shove_reach_m: float = 0.85
@export var shove_radius_m: float = 0.55
@export var shove_push_m: float = 1.2
@export var shove_wall_m: float = 0.9
@export var shove_edge_m: float = 0.9
@export var shove_edge_drop_m: float = 1.3
@export var shove_hand_travel: Vector3 = Vector3(0.0, 0.06, -0.34)   # how far the off-hand thrusts (camera space)

@export_group("Blood")
@export var blood_damage_full: float = 60.0       # damage that counts as a full-severity wound
@export var blood_severity_min: float = 0.15
@export var blood_stain_mult: float = 0.45        # stain on the weapon per unit of severity
