class_name FarLandTuning
extends Resource
## Numbers of the far hills (content/light/far_land_tuning.tres): where the far trees stand, how the far hills are
## fogged, and how bright they may be against the sky.

@export_group("Trees on the slice")
@export var slice_step: float = 6.5                  # hash grid spacing, metres
@export var slice_cell: float = 64.0                 # one MultiMesh per cell
@export var village_radius: float = 70.0             # no far tree this near the well ...
@export var village_ramp: float = 60.0               # ... and full density this much farther out
@export var village_rect: Rect2 = Rect2(-100.0, -75.0, 205.0, 200.0)   # the village shelf stays bare of them
@export var road_clear: float = 12.0                 # half width kept free along the south road
@export var road_clear_from_z: float = 100.0
@export var road_clear_to_z: float = 476.0           # past the road's end the trees close over its line
@export var grow_begin: float = 125.0                # a slice tree rises from the ground between these camera
@export var grow_end: float = 165.0                  # distances (the near forest covers what is closer)

@export_group("Trees behind the arrival")
# P3-86: looking back from the arrival road the south end of the valley was bare. The near forest ends with the road and
# the slice's far trees only rise 125 m away, so these cards stand full size from near by. No collision.
@export var south_step: float = 4.0                  # hash grid spacing, metres
@export var south_from_z: float = 492.0              # across the whole floor from here on ...
@export var south_walls_x: float = 28.0              # ... and on the walls, this far from the road's end line ...
@export var south_walls_from_z: float = 474.0            # ... from here on: behind the last real trees, or a card would cover their trunks
@export var south_ragged_m: float = 6.0              # both edges wander by this much
@export var south_grow_begin: float = 10.0           # they sink away for a camera this close (no flat card in the face)
@export var south_grow_end: float = 22.0

@export_group("Trees on the backdrop")
@export var ring_reach: float = 420.0                # metres beyond the slice that carry trees
@export var ring_step: float = 6.2
@export var ring_cell: float = 128.0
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
@export var fog_sky_gain_dim: float = 0.76       # the same outside clear daylight (fog weather, dawn, dusk)

@export_group("Foot mist")
@export var mist_by_weather: PackedFloat32Array = PackedFloat32Array([0.15, 1.0, 1.0, 1.0, 1.0])  # by Enums.Weather: clear, fog, rain, storm, drizzle
@export var mist_dawn_in_from: float = 4.5           # dawn has the full mist in any weather: it comes in between these hours ...
@export var mist_dawn_in_to: float = 5.5
@export var mist_dawn_out_from: float = 8.0          # ... and is gone between these
@export var mist_dawn_out_to: float = 9.5
@export var mist_max: float = 0.8                    # the most the mist hides a far surface
@export var mist_near_m: float = 110.0               # metres from the camera: the mist begins (where the trees become billboards) ...
@export var mist_far_m: float = 180.0                # ... and is full
@export var mist_floor_y: float = -6.0               # the valley floor (world y)
@export var mist_none_m: float = 65.0                # ... none above
@export var mist_drift_m: float = 60.0               # how far the noise drifts over a day (there and back)
# Rain and storm: a far opening is all mist, and at the gain above it stood paler than the sky over the hills.
@export var mist_gain_by_weather: PackedFloat32Array = PackedFloat32Array([1.12, 1.12, 0.88, 0.88, 1.12])   # by Enums.Weather: the mist's brightness against the sky horizon
@export var mist_full_by_weather: PackedFloat32Array = PackedFloat32Array([14.0, 14.0, 22.0, 22.0, 14.0])   # metres over the floor: full mist below
@export var mist_noise_size_by_weather: PackedFloat32Array = PackedFloat32Array([90.0, 90.0, 55.0, 55.0, 90.0])   # metres: the size of the soft noise on the top edge
@export var mist_noise_height_by_weather: PackedFloat32Array = PackedFloat32Array([12.0, 12.0, 18.0, 18.0, 12.0])   # metres the noise moves the top edge
@export var moon_mist_max: float = 0.9               # the most the mist of a moonlit night hides (LOOK-6) ...
@export var moon_mist_color: Color = Color(0.12, 0.132, 0.16)  # ... its cold grey, linear light ...
@export var moon_mist_full_m: float = 0.0           # ... and it stands taller up the wood than the day's: full below ...
@export var moon_mist_none_m: float = 300.0          # ... none above
@export var moon_mist_high: float = 0.28             # ... a share of it still lies above, up to the ridge ...
@export var moon_mist_noise_size_m: float = 170.0    # ... its edge more uneven than the day's: the noise's size ...
@export var moon_mist_noise_height_m: float = 90.0   # ... and how far it lifts and lowers it
@export var moon_sky_color: Color = Color(0.205, 0.228, 0.27)   # the faint glow at the foot of a moonlit sky ...
@export var moon_sky_full_y: float = 0.45            # ... full up to this height of the view's direction (0 horizon, 1 up) ...
@export var moon_sky_none_y: float = 0.62            # ... and gone above this
@export var moon_radius_deg: float = 0.92           # the moon's disc in the sky, nearly four times life ...
@export var moon_disc: float = 90.0                 # ... its brightness: far over white, the night's grade holds pale things down ...
@export var moon_light_color: Color = Color(0.42, 0.47, 0.56)   # ... its light ...
@export var moon_halo: float = 0.6                  # ... on the clouds round it ...
@export var moon_reach_deg: float = 12.6            # ... this far ...
@export var moon_torn: float = 2.6                  # ... how hard their edges stand out ...
@export var moon_thin_max: float = 7.0              # ... and even the widest gap counts as less thin than this (1 = the cover's mean)
@export var moon_cover: float = 0.55                # the part of the cloud cover the moon stands before when due south, whole turns ...
@export var moon_follow: float = 0.75               # ... and the share of its way that the clouds go with it: it crosses their torn part in a night
@export var mist_tint: Color = Color(1.0, 1.0, 1.02) # linear tint of the mist against the sky horizon
