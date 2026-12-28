class_name TalkTuning
extends Resource
## Numbers of a conversation (content/rules/talk.tres; studio/talk/plan.md).

const PATH: String = "res://content/rules/talk.tres"

@export var reach_m: float = 3.5             # further from the speaker than this ends the talk
@export var cede_hold_s: float = 0.4         # the Cede key is held this long
@export var turn_s: float = 0.5              # the player's look eases to the speaker's face in this time
@export var face_at: float = 0.33            # and rests so that the face stands at this share of the screen from the top, clear of the plate
@export var walk_mps: float = 1.6            # walking while talking
@export var resume_wait_s: float = 5.0       # after a load: how long the speaker is waited for
@export var face_height_m: float = 1.6       # where the face is, when the body has no head bone
@export var silence_s: float = 1.6           # the pause after "Say nothing...", the same whatever comes
@export var shut_again_s: float = 4.0        # who has had enough says so again this long after at the earliest
@export var last_words_m: float = 8.0        # last words are heard from no further than this
@export var last_words_after_s: float = 0.6  # and come this long after the death
@export var own_mouth_level: int = 3         # from this much of a sin it words an answer
