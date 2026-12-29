class_name OwnBodyTuning
extends Resource
## The numbers of OwnBody, the player's own legs and shadow. Lives in content/moves/own_body.tres.

const PATH: String = "res://content/moves/own_body.tres"

@export_group("Body")
@export_file("*.glb") var seen_scene: String = "res://assets/forged/characters/en_player/en_player.glb"
@export_file("*.glb") var shade_scene: String = "res://assets/forged/characters/en_player/en_player_light.glb"
@export var eye_above_head_m: float = 0.07       # the model's eyes over its Head bone (rest): the body is scaled so that they are at the player's eye height
@export var back_m: float = 0.22                 # the body stands this far behind the eye
@export var neck_behind_m: float = 0.23          # the base of the neck is kept at least this far behind the eye (the spine leans back for it) ...
@export var neck_below_m: float = 0.12           # ... and this far under it (the hips sink and the knees bend for it)

@export_group("Clips")
@export_file("*.res") var libraries: Array[String] = ["res://assets/forged/characters/humanoid_animations.res",
		"res://assets/forged/characters/clips/villager_clips.res"]
@export var idle: StringName = &"Idle"
@export var walk: StringName = &"Villager_Walk_Rec"
@export var run: StringName = &"Villager_Run_Rec"
@export var crouch_idle: StringName = &"Crouch_Idle"
@export var crouch_walk: StringName = &"Crouch_Fwd"
@export var air: StringName = &"Jump"
@export var air_at_s: float = 0.0                # the still pose in the air

@export_group("Gait")
@export var walk_only_m_s: float = 1.6           # up to here the walk clip alone ...
@export var run_only_m_s: float = 3.2            # ... from here the run clip alone
@export var move_from_m_s: float = 0.2           # slower than this the body stands
@export var move_full_m_s: float = 1.0
@export var follow_s: float = 0.12               # the clips' weights follow the movement
@export var stride_limit: float = 1.6           # the thighs' swing is scaled by the ratio of step lengths, by no more than this either way
@export var samples: int = 96                    # poses read per clip, once, to find its footfalls
@export var contact_m: float = 0.045             # a sole this near its lowest point can be down
@export var settle_m: float = 0.012              # and is down once this near the middle height of its stand
@export var stand_share_min: float = 0.1         # shorter stands (shares of the clip) are no step
@export var toe_share: float = 0.2               # walking backwards, a foot lands this share of its stand before it lifts off forwards
@export var ground_snap_m: float = 0.16          # the body moves up or down by this at the most to put the lower sole on the floor

@export_group("Turning")
@export var turn_deg: float = 40.0               # standing, the hips catch up past this ...
@export var turn_s: float = 0.35                 # ... in this long, one foot after the other
@export var settle_s: float = 0.8                # after standing this long with more than ...
@export var settle_deg: float = 10.0             # ... this left over, it steps round too
@export var max_twist_deg: float = 90.0          # the spine never twists farther than this
@export var step_lift_m: float = 0.05
@export var moving_turn_deg_s: float = 480.0     # walking off, the hips come round to the way at this rate
@export var aside_deg: float = 55.0              # walking sideways, they turn this far off the view at the most

@export_group("Shadow")
@export var elbow_pole: Vector3 = Vector3(0.5, -0.6, -0.6)   # where the left elbow points, model space (+x left, +z forward); mirrored for the right
@export var reach_margin: float = 0.999

@export_group("Lantern")
@export var lantern_lights_body: bool = true
@export var lantern_casts_body: bool = true
