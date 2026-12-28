class_name CarterMareTuning
extends Resource
## The carter's mare (CarterMare). Values live in content/rules/carter_mare.tres. Metres, real seconds, degrees.

const PATH: String = "res://content/rules/carter_mare.tres"

@export var present: bool = true                # off: the carter has no horse

@export_group("Who and where")
@export var owner_id: StringName = &""
@export var yard_place: StringName = &""        # while the owner's day has them here she stands on her spot
@export var spot_poi: StringName = &""
@export var spot_local: Vector2 = Vector2.ZERO  # in the poi's own space (x, z)
@export var spot_yaw_deg: float = 0.0           # ...and her heading there
@export var scene: PackedScene
@export var hay_scene: PackedScene
@export var hay_forward_m: float = 0.0          # from her spot to where her mouth meets the ground in Eat
@export var hay_scale: float = 1.0

@export_group("Standing")
@export var idle_s: Vector2 = Vector2.ZERO
@export var look_s: Vector2 = Vector2.ZERO
@export var eat_s: Vector2 = Vector2.ZERO
@export var look_chance: float = 0.0            # after an Idle
@export var eat_chance: float = 0.0             # ...on her spot only
@export var snort_chance: float = 0.0
@export var blend_s: float = 0.0
@export var near_m: float = 0.0                 # the player this near: she lifts her head...
@export var near_again_s: float = 0.0           # ...and not again for this long

@export_group("Led")
@export var gap_m: float = 0.0                  # she walks this far behind the owner, along the way they walked
@export var start_m: float = 0.0                # the rope is this much longer before she sets off
@export var near_owner_m: float = 0.0           # never closer than this to them in front of her
@export var step_m: float = 0.0                 # the owner's way is remembered in points this far apart
@export var lookahead_m: float = 0.0            # she heads for the point of it this far ahead
@export var lost_m: float = 0.0                 # this far behind and unseen: set down behind the owner
@export var break_m: float = 0.0                # the owner moved this far at once: the way remembered is void
@export var walk_clip_mps: float = 0.0          # the ground speed Walk is made for (en_mare.clips.json)
@export var max_mps: float = 0.0
@export var speed_per_m: float = 0.0            # wanted speed for every metre still to go
@export var min_mps: float = 0.0
@export var turn_creep_mps: float = 0.0         # while the way lies behind her she walks a tight arc this fast
@export var accel_mps2: float = 0.0
@export var turn_rate_deg: float = 0.0
@export var arrive_m: float = 0.0               # this near her spot is on it
@export var approach_m: float = 0.0             # farther from her spot than this she comes back along the owner's way
@export var entry_m: float = 0.0                # she comes onto her spot from this far behind it
@export var turn_arm_m: float = 0.0             # turning on the spot, the hooves step this far from her middle
@export var player_stop_m: float = 0.0          # the player this near in front of her: she waits

@export_group("Fright")
@export var blood_min: float = 0.0              # the player this bloody (as the carter's own line: dlg_carter)
@export var blood_m: float = 0.0                # ...and this near
@export var violence_m: float = 0.0
@export var violent_deeds: Array[StringName] = []
@export var wary_s: float = 0.0                 # head up after a fright
@export var alarm_again_s: float = 0.0
@export var snort_cue: StringName = &""
@export var snort_up_m: float = 0.0

@export_group("Body")
@export var appear_m: float = 0.0               # with the owner dead: the player this near shows her...
@export var drop_m: float = 0.0                 # ...and beyond this she is put away
@export var fresh_s: float = 0.0                # after a load or a set clock she may appear in view (behind the fade)
@export var chest_size: Vector3 = Vector3.ZERO  # what the player walks into: the barrel...
@export var chest_at: Vector3 = Vector3.ZERO
@export var neck_size: Vector3 = Vector3.ZERO   # ...and the neck
@export var neck_at: Vector3 = Vector3.ZERO
@export var torso_radius: float = 0.0           # hit zones
@export var torso_length: float = 0.0
@export var torso_at: Vector3 = Vector3.ZERO
@export var leg_radius: float = 0.0
@export var leg_length: float = 0.0
@export var front_legs_at: Vector3 = Vector3.ZERO
@export var hind_legs_at: Vector3 = Vector3.ZERO
@export var head_radius: float = 0.0
@export var head_at: Vector3 = Vector3.ZERO     # standing, at rest; goes with the Head bone
@export var head_bone: StringName = &""
@export var health: float = 0.0                 # what a blow is reckoned against; she loses none
@export var tilt_span_m: float = 0.0            # the ground's slope is taken over this length
@export var tilt_most_deg: float = 0.0

@export_group("Crowd")
@export var spine_from_z: float = 0.0           # people go round this line of her...
@export var spine_to_z: float = 0.0
@export var round_m: float = 0.0                # ...keeping this far off
@export var round_mps_per_m: float = 0.0
@export var round_side: float = 0.0             # share of the push that goes along her, so nobody is held head on
