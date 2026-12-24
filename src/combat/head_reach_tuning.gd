class_name HeadReachTuning
extends Resource
## Numbers of HeadReach (content/moves/head_reach.tres): how a swing aimed at a head may be turned so that the blade meets it.

const PATH: String = "res://content/moves/head_reach.tres"

## By weapon id: the turns a swing may take, smallest first: x = yaw (deg, about the shoulders), y = pitch up (deg, about the shoulders),
## z = lift (m, level with the ground). A weapon without an entry swings as written.
@export var turns: Dictionary[StringName, PackedVector3Array] = {}
@export var sight_m: float = 3.0              # how far the view looks for a head
@export var ramp_active_frac: float = 0.4     # the turn is complete this far into the active part ...
@export var ramp_active_by: Dictionary[StringName, float] = {}   # ... or this far, by weapon id (the knife strikes on the first tick: 0)
@export var return_recover_frac: float = 0.6  # ... and is taken off over this share of the recovery
@export var view_moved_deg: float = 1.0       # the view turned by more than this in the windup: solved again as the blow starts
@export var margin_deg: float = 2.0           # pitch added to the turn found, when the blade still meets the head with it
## By weapon id: the turn starts no sooner than this share of the windup is over (0, or no entry: at once). The club's heavy is held upright,
## the forearm with it: turned there, the wrist left its range, so its turn comes only with the blow.
@export var ramp_from_windup: Dictionary[StringName, float] = {}
## By weapon id: where the blow as written lands anyway, the turned one must still meet the head with the body this much farther (the knife,
## whose grazes the body's own movement can take away).
@export var slack_m: Dictionary[StringName, float] = {}
