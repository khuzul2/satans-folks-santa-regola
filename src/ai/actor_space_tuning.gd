class_name ActorSpaceTuning
extends Resource
## P3-W: the numbers of how much room a body takes beside the player: solidity, the standoff and the clearing of the camera.
## Lives in content/rules/actor_space.tres.

const PATH: String = "res://content/rules/actor_space.tres"

@export var standoff_skin_m: float = 0.02      # the centres stay this much further apart than the two capsules touching
@export var standoff_slack_m: float = 0.005    # only this much inside its standoff makes a body step out
@export var overlap_m: float = 0.01            # this far inside a capsule counts as standing inside it: not solid until out

@export var fallen_floor_drop_m: float = 0.4    # a clip-death body is not carried where the ground is this much lower


static func load_default() -> ActorSpaceTuning:
	return load(PATH) as ActorSpaceTuning
