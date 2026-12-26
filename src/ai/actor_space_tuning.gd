class_name ActorSpaceTuning
extends Resource
## P3-W: the numbers of how much room a body takes beside the player: solidity, the standoff and the clearing of the camera.
## Lives in content/rules/actor_space.tres.

const PATH: String = "res://content/rules/actor_space.tres"

@export var standoff_skin_m: float = 0.02      # the centres stay this much further apart than the two capsules touching
@export var standoff_slack_m: float = 0.005    # only this much inside its standoff makes a body step out
@export var overlap_m: float = 0.01            # this far inside a capsule counts as standing inside it: not solid until out

@export var fallen_floor_drop_m: float = 0.4    # a clip-death body is not carried where the ground is this much lower
@export var standoff_push_mps: float = 2.5      # the fastest a body steps back out of the player, a plausible step
@export var standoff_push_accel_mps2: float = 30.0
@export_group("Step back from the camera")
@export var player_melee_weapons: Array[StringName] = [&"wpn_knife", &"wpn_club", &"wpn_sword"]
@export var limb_brake_s: float = 0.1             # beginning a blow, a body walks on no faster than would take its nearest limb to the clearance in this time...
@export var limb_brake_mps2: float = 30.0         # ...and gives up the speed it has at this rate
@export var step_back_past_reach_m: float = 0.25  # a swinging body steps back no further than the shortest of those reaches plus this
@export_group("Fallen bodies")
@export var fallen_margin_m: float = 0.12        # kept this far beyond the camera clearance, as the fall goes on after the look
@export var fallen_clear_mps: float = 2.5        # how fast a falling or lying body is carried off the camera
@export var fallen_accel_mps2: float = 30.0
@export var fallen_reach_m: float = 2.6          # bodies further from the player than this are not looked at
@export var fallen_mesh_m: float = 0.08          # the mesh stands this far out of a ragdoll capsule

@export var corpse_surface_mps: float = 2.0      # a body finished off while the earth was taking it comes back up at this speed


## The furthest a body steps back from the player while it swings: never out of the reach of his shortest blade or club.
func step_back_limit_m() -> float:
	var shortest: float = INF
	for id: StringName in player_melee_weapons:
		shortest = minf(shortest, Content.weapon(id).reach)
	return shortest + step_back_past_reach_m


static func load_default() -> ActorSpaceTuning:
	return load(PATH) as ActorSpaceTuning
