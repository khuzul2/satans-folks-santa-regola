class_name FarLandTuning
extends Resource
## Numbers of the far hills (content/light/far_land_tuning.tres): where the far trees stand, how the far hills are
## fogged, and how bright they may be against the sky.

@export_group("Trees on the slice")
@export var slice_step: float = 6.5                  # hash grid spacing, metres
@export var slice_cell: float = 96.0                 # one MultiMesh per cell
@export var village_radius: float = 70.0             # no far tree this near the well ...
@export var village_ramp: float = 60.0               # ... and full density this much farther out
@export var village_rect: Rect2 = Rect2(-100.0, -75.0, 205.0, 200.0)   # the village shelf stays bare of them
@export var road_clear: float = 12.0                 # half width kept free along the south road
@export var road_clear_from_z: float = 100.0
@export var grow_begin: float = 125.0                # a slice tree rises from the ground between these camera
@export var grow_end: float = 165.0                  # distances (the near forest covers what is closer)

@export_group("Trees on the backdrop")
@export var ring_reach: float = 420.0                # metres beyond the slice that carry trees
@export var ring_step: float = 6.2
@export var ring_cell: float = 192.0
@export var min_slope_deg: float = 12.0              # flatter ground is the valley floor
@export var max_slope_deg: float = 66.0              # steeper ground is bare rock
@export var steep_fill_from: float = 1.3         # a second tree per grid cell with chance 1/normal.y minus this (steep faces)
@export var tree_line: float = 380.0                 # metres above the well ...
@export var tree_line_jitter: float = 90.0           # ... ragged by this much
@export var view_end: float = 1400.0                 # far trees are not drawn beyond this

@export_group("Far fog")
@export var ridge_fog_near: float = 0.50             # clear daylight: the most the fog hides a ridge at ridge_near_m ...
@export var ridge_fog_far: float = 0.82              # ... and at ridge_far_m, so ridges recede in paler layers
@export var ridge_near_m: float = 350.0
@export var ridge_far_m: float = 1700.0
@export var day_sky_lo: float = 0.08                 # linear sky luminance: below this it is night, the plain fog stays
@export var day_sky_hi: float = 0.20
@export var clear_end_lo: float = 230.0              # depth fog end distance: below this it is thick weather or dusk,
@export var clear_end_hi: float = 440.0              # and the plain fog stays
@export var sky_elevation_mix: float = 0.6           # for the day/night test: 0 = sky horizon colour, 1 = top colour
@export var fog_sky_gain: float = 0.92               # the fog on a far hill is at most this bright against the sky
@export var fog_sky_gain_dim: float = 0.8        # the same outside clear daylight (fog weather, dawn, dusk)
