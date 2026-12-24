class_name RagdollFall
extends Resource
## How one kind of killing blow drops a body (content/rules/ragdoll.tres): the hit reaction that is seen first, the push and how it is
## spread, the twist, the fold, and what the muscles do. Directions come from the blow (RagdollBlow); these are the amounts.

@export_group("Seen first")
@export var handover_s: float = 0.1             # the animation and the exaggerated flinch run on this long, then the bodies take over
@export var lean_forward: bool = false           # bends towards the face (over a wound, over a leg that goes), not away from the blow
@export var lean_mult: float = 1.6              # times the strength of the living hit reaction (HitReactionRules)

@export_group("Push")
@export var push_ns: float = 40.0               # along the blow (flat), N s
@export var lift: float = 0.0                   # vertical part of the push, as a share of it (negative: down)
@export var push_s: float = 0.08                # given over this long
@export var at_point_share: float = 0.3         # of the push, on the body hit at the point hit
@export var head_share: float = 0.08            # the rest, on these bodies (the pelvis takes what is left)
@export var chest_share: float = 0.4
@export var belly_share: float = 0.25
@export var leg_push_ns: float = 0.0            # on the struck leg alone: it is taken away from under him
@export var counter_ns: float = 0.0             # ...and the chest goes the other way, so that he falls over it

@export_group("Turning (rad/s)")
@export var tip_rad_s: float = 2.0              # the torso's top goes the way of the blow
@export var head_snap_rad_s: float = 2.0        # ...the head more
@export var twist_rad_s: float = 0.0            # the torso turns about its own axis, the way the cut runs
@export var fold_rad_s: float = 0.0             # the torso folds forward over the wound, whatever way the blow came
@export var side_rad_s: float = 0.0             # ...and keels over to a side

@export_group("Legs and muscles")
@export var knee_ns: float = 3.0                # each knee is tipped forward
@export var knee_muscle_mult: float = 1.0       # knees and hips
@export var muscle_mult: float = 1.0            # strength of all muscles
@export var time_mult: float = 1.0              # time they take to give way

@export_group("Legs that fold (driven, after the hand-over)")
@export var fold_s: float = 0.0                 # for this long the hips and knees are turned into their bend...
@export var hip_fold_rad_s: float = 0.0         # ...at this rate, so that the hips break instead of the whole body leaning back over the knees
@export var knee_fold_rad_s: float = 0.0
@export var fold_nm: float = 0.0                # the least strength they are turned with, however slack the body is
@export var fold_one_leg: bool = false          # only the leg on the side he goes down on: he topples over that hip
@export var sit_ns: float = 0.0                 # on the pelvis alone, along the blow: the hips travel, he sits down backwards

@export var leg_gravity: float = 1.0            # the legs are pulled down this much harder at first (as the arms are): a body going over stiff kicks no leg up

@export_group("Going over")
@export var side_from_swing: bool = false       # keels over to the side the swing carries him, not to a drawn one
@export var topple_at_s: float = 0.0            # a second push, on the chest, to the side: a body that has sunk does not stay kneeling
@export var topple_s: float = 0.3
@export var topple_ns: float = 0.0
