class_name ColdBreathTuning
extends Resource
## content/light/cold_breath_tuning.tres: the numbers of the breath seen in the cold air (cold_breath.gd). Looks only.

const PATH: String = "res://content/light/cold_breath_tuning.tres"

@export_group("Who breathes")
@export var reach_m: float = 9.0                 # from the camera
@export var behind_dot: float = -0.1             # and not further behind it than this
@export var people_max: int = 8                  # the nearest
@export var look_s: float = 0.25                 # how often they are looked up
@export var pool: int = 48                       # puffs; a new one takes the oldest slot

@export_group("Rhythm")
@export var period_rest_s: float = 3.8
@export var period_child_s: float = 2.8
@export var period_wolf_s: float = 1.6
@export var period_hard_s: float = 1.5           # fighting or running
@export var period_jitter: float = 0.15          # each breath is this much longer or shorter
@export_range(0.05, 0.95) var out_share: float = 0.35     # of the period: breathing out
@export var puffs_least: int = 3                 # one breath lets go of this many...
@export var puffs_most: int = 5                  # ...to this many, one after the other

@export_group("Mouth (in the head bone's frame: across, up or along, forward or up)")
@export var mouth_person: Vector3 = Vector3(0.0, 0.02, 0.09)     # the rig's head: y up, z out of the face
@export var mouth_wolf: Vector3 = Vector3(0.0, 0.2, -0.04)       # the wolf's head: y along the muzzle, z up
@export var player_down_m: float = 0.14          # the player's own: below the camera...
@export var player_ahead_m: float = 0.22         # ...and ahead of it, in the direction of view

@export_group("A puff")
@export var speed_mps: float = 0.45              # out of the mouth
@export var carry: float = 0.5                   # share of the breather's own velocity it takes along
@export var player_carry: float = 0.5            # ...of the player's
@export var drag_per_s: float = 2.5
@export var rise_mps: float = 0.10
@export var wobble_mps: float = 0.04             # sideways turbulence
@export var wobble_hz: float = 0.9
@export var spread: float = 0.12                 # how far the way out scatters (share of the speed)
@export var radius_start_m: float = 0.03
@export var radius_end_m: float = 0.17
@export var life_s: float = 1.5
@export_range(0.01, 0.9) var rise_in: float = 0.12        # share of the life in which it comes up to full

@export_group("Strength")
@export_range(0.0, 1.0) var opacity: float = 0.26                  # of one puff, at full cold
@export_range(0.0, 1.0) var player_rest_opacity: float = 0.05
@export_range(0.0, 1.0) var player_hard_opacity: float = 0.13
@export var night_until_h: float = 7.0           # full cold until here...
@export var day_from_h: float = 10.0             # ...down to `day_share` by here...
@export var day_until_h: float = 15.0            # ...held until here...
@export var night_from_h: float = 19.0           # ...and full again from here
@export_range(0.0, 1.0) var day_share: float = 0.35
@export_range(0.0, 1.0) var rain_factor: float = 0.7
@export_range(0.0, 1.0) var indoors_above: float = 0.5            # inside_weight above this: no breath

@export_group("Look (shaders/cold_breath.gdshader)")
@export var color: Color = Color(0.72, 0.75, 0.78, 1.0)
@export var light_base: float = 0.35             # how much of a light shows in the breath from any side...
@export var light_through: float = 1.2           # ...and how much more when it shines through toward the eye
@export var noise_cells: float = 3.0             # blotches across one puff
@export var noise_drift: float = 0.6             # ...how fast they move, cells a second
@export var soft_depth_m: float = 0.12           # fades into what stands behind it over this
@export var near_from_m: float = 0.12            # gone this near the camera...
@export var near_full_m: float = 0.45            # ...whole from here
