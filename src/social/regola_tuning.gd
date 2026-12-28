class_name RegolaTuning
extends Resource
## Numbers of the Regola (studio/talk/plan.md step 7). content/rules/regola.tres.

const PATH: String = "res://content/rules/regola.tres"

@export var day: int = 4                          # of the character: the arrival evening is day 0
@export var eve_from_hour: float = 18.0           # the day before: Vespers
@export var afternoon_end_hour: float = 18.0      # until then "it did not need to meet" is said
@export var shadow_limit: int = 4                 # from this Shadow on it is not held
@export var murder_deeds: Array[StringName] = []

# who is picked
@export var heavy_weight: int = 30                # with nothing above this, only `few` speak
@export var few: int = 3
@export var many: int = 5

# on the square
@export var hub_place: StringName = &"plc_well"   # the caller stands from it by `caller_offset`, the crowd beyond
@export var caller_offset: Vector3 = Vector3.ZERO
@export var toward_crowd: Vector3 = Vector3.BACK  # from the caller to the listeners
@export var first_row_m: float = 3.0
@export var row_gap_m: float = 1.1
@export var rows: int = 3
@export var spacing_m: float = 0.95
@export var half_angle_deg: float = 95.0
@export var needed: int = 12                      # who must stand there besides the caller...
@export var wait_s: float = 60.0                  # ...or this long after the bell
@export var release_gap_s: float = 0.25           # afterwards they go one after another

# how it runs
@export var letter_s: float = 0.06
@export var min_line_s: float = 2.5
@export var gap_s: float = 0.8
@export var hear_m: float = 20.0
@export var answer_s: float = 5.0
@export var answer_m: float = 10.0
@export var look_deg: float = 35.0
@export var murmur_chance: float = 0.35
@export var hands_s: float = 4.0
@export var arm_rise_s: float = 0.9
@export var hand_shares: Dictionary[int, float] = {}     # Status -> share of the voters who raise a hand
@export var fight_m: float = 30.0                 # an enemy this near the square: a fight in the village
@export var corpse_m: float = 40.0                # a body found this near breaks it off
