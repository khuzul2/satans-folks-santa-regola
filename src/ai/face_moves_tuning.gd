class_name FaceMovesTuning
extends Resource
## The numbers of FaceMoves: when a face blinks, cries out and calms down. Lives in content/rules/face_moves.tres.

const PATH: String = "res://content/rules/face_moves.tres"

@export var seen_under_m: float = 12.0          # farther from the camera than this the face is still
@export var rise_s: float = 0.06                # time constants of a face that tightens ...
@export var fall_s: float = 0.28                # ... and lets go
@export var blink_every_min_s: float = 1.6
@export var blink_every_max_s: float = 5.5
@export var blink_close_s: float = 0.07
@export var blink_open_s: float = 0.16
@export var pain_s: float = 0.9
@export var cry_s: float = 1.1
@export var grim_min: float = 0.15              # of the snarl that stays between two blows
@export var grim_max: float = 0.5
@export var snarl_as_pain: float = 0.6          # share of the pain that a face without a snarl shows for it
@export var cry_every_min_s: float = 2.0        # on the run
@export var cry_every_max_s: float = 4.5
@export var last_cry_s: float = 0.5
@export var dead_mouth: float = 0.22            # share of the scream that stays on a dead face
@export var dead_lids: float = 0.45
@export var lips_ahead_s: float = 0.05          # the mouth is there before its sound

@export_group("Resting looks")
## What a villager's face shows while nothing happens: shares of the shapes, in the order fear, pain, blink, say_open, say_wide, say_round.
## Fear lifts the brows, pain knits them, less than no blink opens the lids; the lips of both are held shut by less than no speech.
@export var looks: Dictionary[StringName, PackedFloat32Array] = {}
@export var look_of: Dictionary[StringName, StringName] = {}      # by person; the rest draw one of `looks`, always the same
@export var look_ebb: Vector2 = Vector2(0.55, 1.0)                # a look is now weaker, now stronger ...
@export var look_every_s: Vector2 = Vector2(5.0, 16.0)            # ... for so long
@export var look_turn_s: float = 1.1                              # time constant of the change
@export var look_in_talk: float = 0.25                            # share of it that the lips keep while they speak
@export var child_look: float = 0.6                               # share of it on a child's face


static func load_default() -> FaceMovesTuning:
	return load(PATH) as FaceMovesTuning
