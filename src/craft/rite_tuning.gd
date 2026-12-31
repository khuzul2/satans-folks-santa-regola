class_name RiteTuning
extends Resource
## Numbers of the rituals (studio/craft/plan.md 1, game-design.md 9.2, 9.3): content/rules/rites.tres.

const PATH: String = "res://content/rules/rites.tres"

@export_group("Hours")
@export var hours_from: float                    # the mandrake, the circle and the rite: from this hour of the evening...
@export var hours_to: float                      # ...to this hour of the night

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
@export var withered_height: float               # the plant by day, as a share of its height
@export var mandrake_touch_m: float              # radius of what the hand finds; wider than the plant's own body
@export var mandrake_touch_y_m: float

@export_group("Circle")
@export var circle_offset: Vector2               # metres from the middle of the crossroads (x, z)
@export var scratch_s: float
@export var heart_touch_m: float
@export var heart_touch_y_m: float
@export var seat_touch_m: float
@export var seat_touch_y_m: float
@export var seat_offsets: Array[Vector2] = []    # where each thing of the lay order lies; the forged circle's Seat1 and Seat2 take their place

@export_group("Chant")
@export var turn_in_s: float                     # the chanter is turned to the candle as the chant begins
@export var turn_in_pitch_deg: float
@export var turn_max_deg: float
@export var turn_max_s: float
@export var pause_max_s: float                   # all pauses together
@export var moment_shares: Array[Vector2] = []   # a window (share of the chant) for each disturbance, in order
@export var wind_count: int                      # how many of them are gusts; the rest is the one behind
@export var wind_window_s: float
@export var wind_window_single_s: float          # with the single-press setting
@export var misses_to_botch: int
@export var behind_m: float                      # how far behind the chanter the step is heard

@export_group("Flame")
@export var flame_size: Vector2
@export var flame_lean_gust: float
@export var flame_stretch_gust: float
@export var flame_stretch_gutter: float
@export var flame_stretch_done: float
@export var flame_energy: float
@export var flame_range_m: float
@export var flame_color: Color
@export var flame_blue: Color
@export var blue_burn_s: float                   # the done rite's flame is seen this long

@export_group("What follows")
@export var botch_keeps_things: bool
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
@export var gust_cue: StringName
@export var out_cue: StringName
@export var step_cue: StringName
@export var whisper_cue: StringName
