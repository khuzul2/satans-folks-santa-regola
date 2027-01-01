class_name ArchetypeDef
extends Resource
## How one kind of enemy moves, perceives, fights and reacts: the numbers of a brain (game-design.md 8.6; architecture.md 7).
## Health, armour, severity, poise and weapon live in the ActorDef (`en_*`); this file holds the behaviour.

enum BrainKind { DUMMY, HUMANOID, WOLF, FODDER, SHADE, BRIGAND, STRAW, PENITENT }

@export var id: StringName
@export var brain: BrainKind = BrainKind.HUMANOID
@export var models: Array[PackedScene] = []           # bodies to pick from by seed
@export var model_candidates: Array[String] = []      # res:// paths of forged bodies tried first; the ones that exist replace `models` (the forge delivers them later)
@export var clips: Dictionary[StringName, StringName] = {}   # logical name -> clip of the library
@export var clip_library: String = ""                # res:// path of this creature's own clip set (tools/import/enemy_clip_libraries.gd); its clips are added to the humanoid library for this actor
@export var attacks: Array[AttackDef] = []
@export var manners: Array[FightManner] = []     # ways of fighting (8.6): each body of a fight is dealt one; empty = none
@export var gait_speeds: Dictionary[StringName, float] = {}   # logical clip name (or clip name) -> m/s at playback rate 1, for the side and back steps
@export var hand_bone: StringName = &"hand_r"
@export var hand_offset: Vector3 = Vector3.ZERO
@export var hand_rotation_deg: Vector3 = Vector3(0.0, 0.0, 0.0)
@export var weapon_grip: HandGripDef                            # P3-50: the hand closed round the weapon; it then places the weapon too (its offset and rotation instead of the two above)
@export_range(0.0, 1.0) var loose_arm_l: float = 0.0    # how freely the left arm swings in a fight (PoseInertia): 0 where it holds the weapon too
@export_range(0.0, 0.4) var hold_drift: float = 0.12    # clip speed at which a windup drifts on while it is held (WindupProfile): more where the clips wind up to the very end (enemy_blows.py)
# Movement
@export var walk_speed: float = 1.4
@export var run_speed: float = 3.6
@export var flee_speed: float = 4.2
@export var accel: float = 14.0
@export var turn_rate_deg: float = 420.0
@export var gravity: float = 24.0
# Behaviour ranges (metres between bodies)
@export var engage_range: float = 22.0               # an alerted actor goes for the target from here
@export var lose_range: float = 40.0
@export var approach_stop: float = 1.2               # stops moving in when this close
@export var circle_radius: float = 3.2               # waits at this distance when it has no token
@export var circle_speed: float = 1.8
@export var circle_flip_s: float = 3.5               # seconds between changes of circling direction
@export var token_retry_s: float = 0.6
@export var attack_cooldown_s: float = 1.1           # after a blow, before the next token request
@export var cooldown_jitter_s: float = 0.5
# Defence
@export_range(0.0, 1.0) var block_chance: float = 0.0
@export var block_react_min_s: float = 0.12          # time between seeing a blow start and the guard going up
@export var block_react_max_s: float = 0.4
@export var block_hold_s: float = 0.9
@export var block_cooldown_s: float = 1.4
@export var block_budget: float = 3.0                # blocked blows before the guard breaks (heavy counts 2)
@export var parry_window_s: float = 0.18
@export var guard: float = 0.0                       # a shield's guard value; 0 = none
# Morale
@export_range(0.0, 1.0) var flee_health_frac: float = 0.0     # flees below this share of health (villager 0.5)
@export var flee_on_ally_death: bool = false
@export var flee_min_s: float = 4.0
@export var flee_cower_s: float = 2.5                # after getting away: cowers for this long
@export var retreat_after_hits: int = 0              # wolf: bites before it backs off
@export var retreat_s: float = 2.0
@export var pack_aggression_on_blood: float = 0.5
# Reactions
@export var immortal: bool = false                   # the dummy: health refills when it would die
@export var not_flesh: bool = false                  # shades, demons, straw and the dead: no poison takes hold (hemlock)
@export var ragdoll: bool = true
@export var knockdown_s: float = 2.2
@export var stagger_clip_by_part: bool = true
@export var perception_beast: bool = false           # smells within 18 m (DetectionRules.effective_light)
@export var sight_cone_deg: float = 110.0
@export var eye_height: float = 1.6
@export var body_radius: float = 0.32
@export var standoff_m: float = 0.62                 ## P3-Q: nearest this body's centre comes to the player's (a lunge, a push, a crowd never carry it nearer)
@export_range(0.0, 1.0) var clear_from_windup: float = 0.0     ## P3-Q: the share of the wind-up after which the mesh is held off the camera (the arm is raised and aimed late)
@export var held_reach_slack_m: float = 0.15         ## P3-Q: a body the clearance holds out at some distance may begin and land its blow from that far (plus this)
@export var camera_clear_m: float = 0.45           ## P3-Q: no vertex of the body comes nearer than this to the player's camera (via the joints and the reach of the mesh round them)
@export var blow_keep_m: float = 0.0                  ## P3-W3: centre to centre, in a blow it walks no nearer than this (0: no such stop); for long bodies
@export var body_height: float = 1.8
@export var breathes: bool = false                    # seen breathing in the cold (ColdBreath): the dead, shades, straw and demons have no breath, which a careful player can notice
@export var death_tip_deg: float = 0.0               ## P3-W: the death clip is tipped over at the hips by this as it plays (forward; negative: onto the back), for a clip that ends with the body still up
@export var cue_pain: StringName = &""
@export var cue_death: StringName = &""
@export var cue_flee: StringName = &""
@export var cue_alert: StringName = &""
@export var cue_attack: StringName = &""
@export var hit_flesh_cue: StringName = &"hit_flesh_blunt"
@export var unarmed_attack: AttackDef                 # what a disarmed humanoid does
@export var flee_on_disarm: bool = false
@export var torch_hold_m: float = 0.0                 # beasts: a lit torch or lantern holds them at this distance...
@export var torch_hold_s: float = 0.0                 # ...for this long
@export var spacing_m: float = 0.0                    # swordsmen: hold this distance (just outside the player's reach), 0 = circle_radius
@export var guard_range_m: float = 0.0                # swordsmen: inside this range the guard goes up on its own...
@export var guard_roll_s: float = 0.6                 # ...rolled this often against block_chance
@export var guard_hold_s: float = 0.7                 # ...and held this long
@export var combo_chance: float = 0.0                 # after a blow the next follows at once (once) with this chance
@export var shove_speed_per_m: float = 4.0            # a shove of 1 m adds this much speed
@export var shove_knockdown_m: float = 2.5            # a shove this long puts it on the ground
@export var trail_follow_m: float = 0.0               # beasts: follow the player's blood trail from this far
@export var pack_flank: bool = false                  # circle on a slot of the ring around the target
@export var lunge_from_m: float = 2.6
@export var lunge_max_at_once: int = 0                ## packs: at most this many of the pack in a windup or lunge together (0 = the tokens decide)
@export var lit_lunge_max_at_once: int = 0            ## ...and at most this many lunge together (0 = same as lunge_max_at_once)
@export var lunge_gap_s: float = 0.0                ## packs: nobody starts a crouch until this long after the last lunge of the pack ended
@export var lone_aggression: float = 0.0             ## beasts: extra eagerness (cooldowns shorter) of the last of a pack
@export var lit_ring_bonus_m: float = 0.0             ## beasts: the pack circles this much wider while the player carries a lit light
@export var lit_cooldown_mult: float = 1.0            ## beasts: ...and waits this many times longer between lunges
@export var max_speed_mps: float = 16.0               # no push (shove, lunge, ragdoll impulse) makes the body faster than this
@export var fall_limit_m: float = 3.0                 # below its last floor by this much it was lost: put back where it last stood
@export var slowed_speed_mult: float = 0.6            # a ruined or severed leg: speed multiplier
@export var feeler_steering: bool = false             # no navigation mesh: feel for walls ahead and follow them round (the horde, M2-18)
@export var call_for_help_m: float = 18.0             # struck by the player: everybody this near is alerted
@export var ally_death_hear_m: float = 14.0           # an ally dying this near is noticed (morale)
@export var block_budget_regen_per_s: float = 0.5     # blocked-blow budget regained per second
@export var flee_safe_m: float = 10.0                 # a fleeing body that is this far away (after flee_min_s) cowers
@export var flee_max_s: float = 14.0                  # ...and always after this long
@export_group("Stance (bodies whose clips name `guard`)")
@export var guard_from_m: float = 7.0                  # a fighting body this near the target stands and walks in its stance
@export var step_in_m: float = 0.0                     # a windup may begin this much beyond the engage range and steps in as it strikes
@export var leave_chance_add: float = 0.0              # added to its manner's leave_chance: steps back out after a blow
@export var stagger_step_m: float = 0.0                # a staggering blow with no knock-back drives it back this far
@export_group("Strike aim")
@export_range(0.0, 1.0) var strike_torso_frac: float = 0.7   # share of enemy blows that go to the torso
@export_range(0.0, 1.0) var strike_arm_frac: float = 0.1     # ...to the arm; legs the same, the rest to the head
@export_range(0.0, 1.0) var strike_leg_frac: float = 0.1
@export_group("Fodder (8.8)")
@export var skin_tint: Color = Color(1.0, 1.0, 1.0, 1.0)       # white = the body as forged; fodder is greyed through master_skin
@export var skin_saturation: float = -1.0                       # < 0 = leave the material's own
@export var skin_value_gain: float = -1.0
@export var skin_sss_strength: float = -1.0                     # < 0 = leave the material's own (the warm wrap of light that reads as living flesh)
@export var skin_wear_amount: float = -1.0                      # dark blotches in the zones the forge painted (knees, elbows, hems)
@export var skin_wear_color: Color = Color(0.035, 0.028, 0.022, 1.0)
@export var lurch_chance: float = 0.5                           # at each lurch roll, the chance to lurch
@export var lurch_every_s: float = 2.2                          # seconds between rolls
@export var lurch_s: float = 0.45
@export var lurch_speed_mult: float = 1.9
@export var sprint_m: float = 0.0                                # from this close, the body runs at sprint_speed (0 = never): the rush of the horde
@export var sprint_speed: float = 0.0
@export var flank_min_deg: float = 80.0                         # the angle from the player's facing a fodder body likes to strike from
@export var flank_max_deg: float = 170.0
@export var flank_close_m: float = 7.0                          # from here in, the walk bends round to that angle
@export var flank_tangent_gain: float = 0.9
@export var windup_track_frac: float = 0.6                       # the share of the windup in which the body still turns toward the player
@export var windup_track_rate: float = 0.3                       # ...and how fast, as a share of turn_rate_deg
@export_group("Pale detail (LOOK-9, src/render/pale_detail.gd)")
@export var pale_strength: float = 0.0                          # 0 = none: how bright the detail is, times the shared pale tone (pale_detail_tuning.tres)
@export var pale_segments: int = 0                              # body segments that take it, bit n = segment n (master_skin's UV2.x)
@export var pale_bone: StringName = &""                         # where a segment is too large: a sphere about this bone...
@export var pale_offset: Vector3 = Vector3.ZERO                 # ...centred here in the bone's space
@export var pale_radius_m: float = 0.0
@export var pale_outside: bool = false                          # true: only what lies outside the sphere (horns on a head)
@export var pale_body_dim: float = 0.0                          # the rest of the body darkens by this share while the detail shows
@export_group("Night ambush kinds (8.8)")
@export var fodder_tier: bool = false                           # counts as fodder of the ambush (its own token pool, hit by cleave) whatever its brain
@export var revives: bool = false                               # the Revived: killed, it lies and gets up again unless beheaded, burned or struck down by a strong blow to the head
@export var eye_glow: Color = Color(0.0, 0.0, 0.0, 0.0)         # alpha > 0: a pair of glowing eyes on the head (the shades)
@export var eye_size_m: float = 0.07
@export var avoids_light: bool = false                          # shades: never enters a lamp's light nor a ring round the player's held flame
@export var blink_self_every_s: float = 0.0                     # the lesser demon: now and then it blinks to the dark near the player (0 = never)
@export var carries_torch: bool = false                         # the brigands: a lit torch in the left hand
@export var torch_grip: HandGripDef                             # ...how the hand holds it: the closed fingers, the torch in the palm, the arm that keeps it upright
@export var torch_range_m: float = 6.0
@export var torch_energy: float = 1.6
@export var torch_fallen_burn_s: float = 30.0                     # P3-46: a torch that fell with a cut hand burns this long on the ground
@export_group("Waves of P3-F (8.8)")
@export var seen_range_m: float = 40.0                          # straw men: seen when inside the player's view and this near
@export var fire_touch_m: float = 1.1                           # straw men: a held flame this close ends one
@export var flail_s: float = 0.0                                # penitents: whip themselves this long (or until struck) before they notice the player
@export var notice_m: float = 9.0                               # ...or until the player comes this near
@export var rage_health_frac: float = 0.5                       # penitents: below this share of health they hit harder and faster
@export var rage_damage_mult: float = 1.4
@export var rage_tempo_mult: float = 1.35
@export var kneel_range_m: float = 11.0                         # a raised relic reaches this far...
@export var kneel_weak_frac: float = 0.5                        # ...and brings to their knees those at or under this share of health
@export var kneel_s: float = 5.0
