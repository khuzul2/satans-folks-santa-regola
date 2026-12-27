class_name TalkTuning
extends Resource
## Numbers of a conversation (content/rules/talk.tres; studio/talk/plan.md).

const PATH: String = "res://content/rules/talk.tres"

@export var reach_m: float = 3.5             # further from the speaker than this ends the talk
@export var cede_hold_s: float = 0.4         # the Cede key is held this long
@export var turn_s: float = 0.5              # the player's look eases to the speaker's face in this time
@export var walk_mps: float = 1.6            # walking while talking
@export var resume_wait_s: float = 5.0       # after a load: how long the speaker is waited for
@export var face_height_m: float = 1.6       # where the face is, when the body has no head bone
