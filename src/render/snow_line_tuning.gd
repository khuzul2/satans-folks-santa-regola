class_name SnowLineTuning
extends Resource
## Numbers of the snow line on the valley walls (game-design.md 3), content/light/snow_line_tuning.tres.
## The heights are chosen from what the village and the south road really see of the backdrop.

## World y of the line at Shadow 1 to 6. Level 1 dusts only the highest visible ridges, level 6 stands just above
## the treetops of the valley floor.
@export var heights: PackedFloat32Array = PackedFloat32Array([660.0, 520.0, 390.0, 270.0, 170.0, 75.0])

@export_group("The edge")
@export var wander_m: float = 34.0                   # the line wanders up and down by this much
@export var gully_m: float = 45.0                    # it reaches this much further down in gullies
@export var aspect_m: float = 22.0                   # lower on north faces, higher on south faces
@export var feather_m: float = 85.0                  # from the first thin patches to closed snow
@export var lowest_m: float = 45.0                   # the edge never reaches below this world y
@export var fade_m: float = 130.0                    # the snow fades out over this distance toward the slice's border
@export var colour: Color = Color(0.585, 0.615, 0.66) # cold grey-white (sRGB as the backdrop's colours)
@export var rock_share: float = 0.3                  # how much of the steepest rock's face keeps snow (ledges keep all)
@export var dust_share: float = 0.55                 # how far a tree crown is whitened

@export_group("Out of sight")
@export var check_s: float = 0.5                     # seconds between two looks for sectors that may step
@export var margin_m: float = 40.0                   # the frustum is grown by this ...
@export var margin_ratio: float = 0.12               # ... and by this much per metre of distance
