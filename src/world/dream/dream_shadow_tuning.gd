class_name DreamShadowTuning
extends Resource
## How the drowned village changes with Satan's Shadow (DreamTownShadow, game-design.md 12.5). Lives in
## content/rules/dream_shadow.tres. Metres; town xz, the well is the origin. Arrays go from Shadow 1 to 5; 6 is as 5.

const PATH: String = "res://content/rules/dream_shadow.tres"

@export_group("Levels")
## Share of the free candles and of the small lamps along the lines that burn.
@export var candle_share: PackedFloat32Array = PackedFloat32Array([1.0, 1.0, 0.6, 0.45, 0.3])
@export var heads_from: int = 3
@export var wolf_from: int = 3
@export var crosses_from: int = 4
@export var vigilio_from: int = 4
@export var wake_from: int = 5                    # eyes open, work stopped, all face the cave
@export var notice_m: float = 14.0                # from `heads_from`: a head turns this near, looked at or not
@export var cave_at: Vector2 = Vector2(28.0, -432.0)
@export var wake_lines: int = 4                   # DREAM_TOWN_FIVE_<n>_1

@export_group("Wolf")
@export var wolf_scene: PackedScene = null
@export var wolf_scale: float = 12.0
@export var wolf_colour: Color = Color(0.008, 0.009, 0.012)
@export var wolf_loop_at: Vector2 = Vector2(0.0, 0.0)     # the middle of its round
@export var wolf_loop_m: float = 66.0              # beyond the hanging church, so that it is seen side on                     # ...and its radius
@export var wolf_start_deg: float = 14.0                  # where on its round it is at first: just right of the church
@export var wolf_lane_m: float = 23.0                     # no house hangs this near its way
@export var wolf_cycle_s: float = 3.8                     # one round of the four paws
@export var wolf_stride: float = 0.56                     # what a planted paw goes back under the body (model metres)
@export var wolf_duty: float = 0.7                        # share of the cycle a paw is down
@export var wolf_lift: float = 0.14                       # how high a paw comes on its way forward (model metres)

@export_group("Crosses")
@export var cross_every: int = 3                  # one door in so many
@export var cross_reach_m: float = 68.0           # doors farther from the well are left to the haze
@export var cross_size: Vector2 = Vector2(0.46, 0.62)
@export var cross_up_m: float = 1.12              # its middle over the doorstep, higher where the water stands...
@export var cross_top_up_m: float = 1.65          # ...but no higher than this
@export var cross_colour: Color = Color(0.53, 0.61, 0.72)

@export_group("Vigilio")
@export var vigilio_at: Vector2 = Vector2(-5.5, -23.0)
@export var vigilio_back_to: Vector2 = Vector2(-5.6, -38.0)       # the church: he faces away from here
@export var vigilio_cloth: Color = Color(0.045, 0.043, 0.05)
@export var vigilio_lines: int = 3


static func load_default() -> DreamShadowTuning:
	return load(PATH) as DreamShadowTuning
