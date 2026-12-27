class_name VoiceTuning
extends Resource
## Numbers of Satan as company (content/rules/voice.tres; studio/talk/plan.md step 2).

const PATH: String = "res://content/rules/voice.tres"

@export var per_day: int = 3                  # sentences of his in a day, in all
@export var ear_per_day: int = 1              # of which in the player's ear
@export var gap_s: float = 60.0               # real time between two
@export var mouth_shadow: int = 4             # from this Shadow he speaks through a mouth
@export var mouth_chance: float = 0.25        # when somebody is spoken to and the budget allows
@export var before_s: float = 1.6             # the three subtitles
@export var say_s: float = 2.8
@export var after_s: float = 2.2
@export var repeat_s: float = 30.0            # asked again this soon, they say what they think they said
@export var hold_s: float = 0.5               # a part stays this much longer, so that nothing slips in before the next
# the sign: the eyes
@export var eye_rise_s: float = 0.1
@export var eye_fall_s: float = 0.15
@export var eye_total_s: float = 0.5
@export var eye_radius_m: float = 0.0032
@export var eye_forward_m: float = 0.0015     # in front of the pupil
@export var eye_colour: Color = Color(0.42, 0.035, 0.02)
@export var eye_facing_cos: float = 0.35      # a face turned further from the eye than this shows none
## Bodies without the pupil mark in their texture (the older forged ones): body id -> [left, right] in the model's space,
## the front of the eyeballs that tools/forge/face_forms.py set.
@export var eyes: Dictionary[StringName, PackedVector3Array] = {}
# the sign: the flames
@export var flame_radius_m: float = 8.0
@export var flame_ease_s: float = 0.4
@export var flame_lean: float = 0.9           # tip's lean towards the speaker, share of the flame's height
@export var flame_move_m: float = 0.06        # ...and the light goes this far with it
