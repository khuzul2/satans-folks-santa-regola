class_name HearthSmokeTuning
extends Resource
## content/rules/hearth_smoke.tres: the numbers of the smoke over the village's roofs (hearth_smoke.gd). Looks only.

const PATH: String = "res://content/rules/hearth_smoke.tres"

@export_group("Puffs")
@export var puffs_chimney: int = 16              # alive over one chimney
@export var puffs_thatch: int = 12               # ...over one thatched ridge
@export var life_s: float = 14.0                 # of a chimney's puff
@export var life_thatch_s: float = 11.0

@export_group("Way")
@export var rise_m: float = 11.0                 # height reached at the end of life, fast first and slowing
@export var rise_thatch_m: float = 4.5
@export var radius_from_m: float = 0.28          # at the mouth
@export var radius_to_m: float = 2.3             # at the end
@export var thatch_radius_from_m: float = 0.5
@export var thatch_radius_to_m: float = 1.7
@export var wind_carry: float = 14.0             # metres a wind of 1.0 carries a puff over a whole life
@export var meander_m: float = 0.7               # how far a puff strays sideways by the end

@export_group("Strength")
@export_range(0.0, 1.0) var opacity: float = 0.5              # of one puff, at a full fire
@export_range(0.0, 1.0) var thatch_opacity: float = 0.26

@export_group("Look (shaders/hearth_smoke.gdshader)")
@export var color: Color = Color(0.60, 0.61, 0.62, 1.0)
@export var thatch_color: Color = Color(0.59, 0.56, 0.52, 1.0)    # browner: it has come through the straw
@export var light_base: float = 0.45             # how much of a light shows in the smoke from any side...
@export var light_through: float = 0.8           # ...and how much more when it shines through toward the eye
@export var noise_cells: float = 2.2             # blotches across one puff
@export var noise_drift: float = 0.12            # ...how fast they move, cells a second
@export var soft_depth_m: float = 0.6            # fades into what stands behind it over this
@export var near_m: float = 2.0                  # thins out when the camera is nearer than this
@export_range(0.0, 1.0) var shade_under: float = 0.5   # a puff's underside takes this much of the light its top takes
@export_range(0.0, 1.0) var before_sky: float = 0.42   # by day, high up before the bright sky, smoke is a shadow: this much of its tone is left
@export_range(0.0, 0.9) var puffs_differ: float = 0.25

@export_group("Cost")
@export var range_m: float = 260.0               # drawn no further than this
@export var refresh_s: float = 1.0               # how often the fires' strengths are read from the hour
