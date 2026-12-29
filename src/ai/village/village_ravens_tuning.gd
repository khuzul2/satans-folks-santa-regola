class_name VillageRavensTuning
extends Resource
## The village's ravens (VillageRavens). Values live in content/rules/village_ravens.tres. Metres, seconds, degrees.

const PATH: String = "res://content/rules/village_ravens.tres"

@export var present: bool = true                # off: no ravens

@export_group("How many")
@export var scene: PackedScene
@export var count: int = 0
@export var extra: int = 0                      # ...more of them from this Shadow level on, and they keep near the player
@export var extra_shadow: int = 0

@export_group("Places")
@export var room_m: float = 0.0                 # never two nearer
@export var stay_s: Vector2 = Vector2.ZERO
@export var roof_weight: float = 0.0
@export var ground_weight: float = 0.0
@export var frame_weight: float = 0.0
@export var square_ring_m: Vector2 = Vector2.ZERO   # the edge of the square
@export var area_spread_m: float = 0.0          # round a carcass frame, a midden
@export var clear_of_roof_m: float = 0.0        # a place on the ground has no roof this near
@export var clear_of_people_m: float = 0.0
@export var near_player_m: Vector2 = Vector2.ZERO   # under the gathering Shadow: ground this near

@export_group("At a place")
@export var idle_s: Vector2 = Vector2.ZERO
@export var walk_m: Vector2 = Vector2.ZERO
@export var walk_mps: float = 0.0
@export var walk_clip_mps: float = 0.0          # the ground speed Walk is made for (tools/forge/birds/clips.py)
@export var turn_deg_s: float = 0.0
@export var hop_m: float = 0.0                  # on the ground
@export var hop_air: Vector2 = Vector2.ZERO     # seconds into Hop: the feet are off the ground between these
@export var same_at_once: int = 0               # this many at most preen or ruffle together

@export_group("The head")
@export var look_m: float = 0.0                 # the player this near is watched
@export var look_side_deg: float = 0.0
@export var look_down_deg: float = 0.0
@export var look_up_deg: float = 0.0
@export var look_rest_s: Vector2 = Vector2.ZERO
@export var look_deg_s: float = 0.0             # the jerk

@export_group("Shy")
@export var shy_m: float = 0.0
@export var shy_crouched_m: float = 0.0
@export var shy_running_m: float = 0.0
@export var run_mps: float = 0.0                # the player this fast runs
@export var shy_walker_m: float = 0.0
@export var follow_m: float = 0.0               # the others this near go up too...
@export var follow_s: Vector2 = Vector2.ZERO    # ...this much later
@export var violence_m: float = 0.0
@export var loud_m: float = 0.0                 # a noise heard this far is a shot or a cry
@export var violent_deeds: Array[StringName] = []
@export var circle_m: float = 0.0
@export var circle_turns: Vector2 = Vector2.ZERO
@export var circle_up_m: float = 0.0

@export_group("The dead")
@export var corpse_after_s: Vector2 = Vector2.ZERO
@export var corpse_ravens: Vector2i = Vector2i.ZERO
@export var corpse_ring_m: Vector2 = Vector2.ZERO   # they stand this far from the body's middle
@export var corpse_back_s: Vector2 = Vector2.ZERO   # driven off, they come again after this
@export var children_left_alone: bool = true        # no bird goes to a dead child

@export_group("Night")
@export var roost_from_h: float = 0.0
@export var roost_till_h: float = 0.0
@export var go_over_s: float = 0.0              # at dusk they go one after the other within this...
@export var leave_over_s: float = 0.0           # ...and at first light within this
@export var row_m: float = 0.0                  # between two in the row

@export_group("Flight")
@export var fly_mps: Vector2 = Vector2.ZERO
@export var takeoff_accel: float = 0.0
@export var leap_s: float = 0.0                 # seconds into TakeOff the feet leave
@export var land_m: float = 0.0                 # Land begins this far out...
@export var touch_s: float = 0.0                # ...and the feet meet the perch this far into it
@export var over_m: float = 0.0                 # above the highest ridge on the way
@export var bank_most_deg: float = 0.0
@export var pitch_most_deg: float = 0.0
@export var glide_s: Vector2 = Vector2.ZERO
@export var flap_s: Vector2 = Vector2.ZERO

@export_group("Voice")
@export var call_cue: StringName = &""
@export var call_every_s: Vector2 = Vector2.ZERO    # one call in the whole village
