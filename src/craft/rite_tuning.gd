class_name RiteTuning
extends Resource
## Numbers of the rituals (studio/craft/plan.md 1, game-design.md 9.2, 9.3): content/rules/rites.tres.

const PATH: String = "res://content/rules/rites.tres"

@export_group("Hours")
@export var hours_from: float                    # the mandrake, the circle and the rite: from this hour of the evening...
@export var hours_to: float                      # ...to this hour of the night
@export var hush_s: float                        # real seconds the dark holds off once the rite has taken hold, at the most

@export_group("Waking")
@export var gift_item: StringName                # held on waking from the Dream, with the formula of `gift_rite`
@export var gift_rite: StringName

@export_group("Mandrake")
@export var mandrake_item: StringName
@export var dig_s: float
@export var dig_noise_m: float
@export var dig_noise_every_s: float
@export var pull_s: float
@export var scream_noise_m: float
@export var mandrake_touch_m: float              # radius of what the hand finds; wider than the plant's own body
@export var mandrake_touch_y_m: float

@export_group("Circle")
@export var circle_offset: Vector2               # metres from the middle of the crossroads (x, z)
@export var scratch_s: float
@export var heart_touch_m: float
@export var heart_touch_drawn_m: float           # with the things beside it
@export var heart_touch_y_m: float
@export var seat_touch_m: float
@export var seat_touch_y_m: float
@export var seat_offsets: Array[Vector2] = []    # where each thing of the lay order lies; the forged circle's Seat1 and Seat2 take their place

@export_group("Chant")
@export var turn_in_s: float                     # the chanter is turned to the candle as the chant begins
@export var turn_max_deg: float
@export var turn_max_s: float
@export var pause_max_s: float                   # all pauses together
@export var chant_grace_s: float                 # letting go before so much is sung only stops: no botch, and it can be begun again
@export var shelter_line_s: float                # the line that names the key, at the first gust
@export var moment_shares: Array[Vector2] = []   # a window (share of the chant) for each disturbance, in order
@export var wind_count: int                      # how many of them are gusts; the rest is the one behind
@export var wind_window_s: float
@export var wind_window_single_s: float          # with the single-press setting
@export var misses_to_botch: int
@export var behind_m: float                      # how far behind the chanter the step is heard

@export_group("Flame")
@export var gust_lean: float                     # how far the wind lays it over: CorpseCandle.wind
@export var cupped_lean: float                   # ...behind the hand
@export var gutter_missed: float                 # CorpseCandle.gutter after a gust that nobody cupped
@export var gutter_silent: float                 # ...while the song pauses
@export var candle_energy: float                 # its light over the ring and what lies in it
@export var candle_range_m: float
@export var candle_lift_m: float                 # how far over the flame its light comes from: the root lies three hands away on flat ground
@export var blue_burn_s: float                   # the done rite's flame is seen this long

@export_group("Body and hands")
@export var arm_scale: float
@export var shoulders_below: Vector3             # from the eyes, metres, upright...
@export var shoulders_lean: Vector3              # ...and bent over the work on the ground
@export var pole_right: Vector3                  # where the right elbow points; the left is its mirror
@export var step_mps: float                      # the feet on their way to the work, at the most
@export var step_gain: float
@export var far_m: float                         # taken further from the work than this it is over
@export var eye_stiff: float                     # of the springs that lower the eyes and lead them
@export var look_stiff: float
@export var leave_s: float                       # the hands go...
@export var return_s: float                      # ...and the eyes come up again
@export var near_light: float                    # of the light in his hand when he kneels with it
@export var light_beside: Vector3                # where the light stands while both hands dig
@export var kneel_m: float
@export var dig_eye_m: float
@export var scoop_s: float                       # one handful of earth
@export var linger_s: float                      # the hands stay at the hole for the pull
@export var crown_at: Vector3                    # where the fist takes the root
@export var jerk_s: float
@export var held_s: float                        # it hangs before the eyes and screams
@export var held_least_s: float
@export var held_at: Vector3                     # the fist, from the eyes
@export var held_eye_m: float
@export var scratch_lead_s: float                # he steps into the middle before the stick is down
@export var scratch_eye_m: float
@export var scratch_heart_m: float               # what he holds on to goes before his eyes
@export var scratch_walk_m: float                # his feet's round
@export var marks_back_m: float                  # he steps back to here for the marks
@export var scratch_way: PackedVector2Array      # share of the hold -> share of the drawing
@export var scratch_lift_mps: float              # the point goes from one stroke to the next so fast
@export var stick_grip_m: float                  # from the point
@export var stick_hand_m: float                  # how far before him the hand is...
@export var stick_side_m: float                  # ...and to his right
@export var lay_back_m: float
@export var lay_eye_m: float
@export var root_yaw_deg: float                  # how the root lies in the ring, its crown to the hand that lays it
@export var rise_back_m: float                   # after it he stands so far from it, and sees it
@export var rise_s: float
@export var lay_wait_s: float
@export var lay_s: float
@export var take_reach_s: float
@export var candle_grip_m: float
@export var spill_grip_m: float                  # the fingers to the burning end
@export var spill_held_m: float                  # ...and to the other
@export var spill_energy: float
@export var chant_at: Vector2                    # where he kneels: along the two things, and before them
@export var chant_eye_m: float
@export var chant_look_share: float              # between the things (0) and the candle (1)
@export var cup_s: float                         # the hand stays at the flame
@export var cup_reach_s: float

@export_group("What follows")
@export var botch_keeps_things: bool
@export var refresh_near_m: float                # the mandrake and the circle look after themselves every tick within this...
@export var refresh_far_s: float                 # ...and beyond it so often
@export var demon_from_shadow: int
@export var demon_actor: StringName
@export var demon_distance_m: float
@export var witness_eye_m: float
@export var miclet_max_shadow: int
@export var miclet_ask_s: float
@export var miclet_near_weight: float            # how strongly the wolf's place is drawn to the crossroads, per metre
@export var dog_howl_m: float
@export var dog_howl_cue: StringName

@export_group("Sound")
@export var chant_stream: String
@export var chant_db: float
@export var chant_fade_s: float
@export var dig_cue: StringName
@export var dig_sound_every_s: float
@export var scream_cue: StringName
@export var scratch_cue: StringName
@export var scratch_sound_every_s: float
@export var gust_cue: StringName
@export var out_cue: StringName
@export var step_cue: StringName
@export var whisper_cue: StringName
