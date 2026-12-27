class_name FalloutTuning
extends Resource
## Numbers of what follows a Cede in the world (game-design.md 4; studio/talk/plan.md). Values live in content/rules/fallout.tres.

const PATH: String = "res://content/rules/fallout.tres"

@export var valuable_prompt_m: float = 0.0       # Avarice: the prompt comes only this near to a thing of value
@export var valuable_reach_m: float = 0.0        # Avarice: things of value glow within this
# provocations (GD 4)
@export var obsessed_near_m: float = 0.0         # Lust: this near somebody Obsessed
@export var valuable_near_m: float = 0.0         # Avarice: this near a thing of value...
@export var guard_m: float = 0.0                 # ...with nobody this near to it
@export var look_every_s: float = 0.0
# lines of the bell
@export var hear_m: float = 0.0
@export var line_s: float = 0.0
# the Obsessed: following by day
@export var day_from_hour: float = 0.0
@export var day_to_hour: float = 0.0
@export var notice_m: float = 0.0                # they take up the walk when the player comes this near
@export var follow_stop_m: float = 0.0
@export var follow_s: float = 0.0
@export var follow_lose_m: float = 0.0
# the Obsessed: at the door by night
@export var night_from_hour: float = 0.0
@export var night_to_hour: float = 0.0
@export var door_place: StringName = &""         # the place whose doorstep is the player's (the inn)
@export var door_call_m: float = 0.0             # the player this near the door: they come
@export var door_stand_s: float = 0.0
