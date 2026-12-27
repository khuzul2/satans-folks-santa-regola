class_name SmallTalkTuning
extends Resource
## Numbers of small talk and greetings (content/rules/small_talk.tres; studio/talk/plan.md).

const PATH: String = "res://content/rules/small_talk.tres"

@export var again_s: float = 0.0              # one person can be spoken to again after this
@export var heed_s: float = 0.0               # spoken to, they stand and face the player this long
@export var recent_lines: int = 0             # lines said lately in the valley that are left out
@export var conditional_weight: int = 1       # a line with conditions, against one without
# greetings
@export var greet_m: float = 0.0
@export var greet_again_hours: float = 0.0    # the same person, in game hours
@export var greet_village_s: float = 0.0      # anybody at all, in real seconds
@export var greet_walk_mps: float = 0.0       # the player passes when at least this fast
@export var greet_look_every_s: float = 0.0
@export var fight_near_m: float = 0.0         # no greeting with a hostile this near
@export var mass_from_hour: float = 0.0       # who prays between these hours is at Mass
@export var mass_to_hour: float = 0.0
