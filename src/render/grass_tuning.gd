class_name GrassTuning
extends Resource
## Numbers of the ground-cover field (GrassField, shaders/grass.gdshader). content/light/grass_tuning.tres.
## Three levels of detail, index 0 near .. 2 far. Fade ranges are metres of horizontal distance from the camera:
## a level thins out (clump by clump, no dithering holes) between `*_fade_in` and is gone past `*_fade_out`.

@export var lod_patch_m: PackedFloat32Array = PackedFloat32Array([4.0, 8.0, 16.0])          # side of the baked patch mesh
@export var lod_cell_m: PackedFloat32Array = PackedFloat32Array([8.0, 24.0, 48.0])         # side of one MultiMesh (3 x 3 patches)
@export var lod_clumps_per_m2: PackedFloat32Array = PackedFloat32Array([22.0, 4.6, 1.0])
@export var lod_blades: PackedInt32Array = PackedInt32Array([9, 5, 3])
@export var lod_segments: PackedInt32Array = PackedInt32Array([2, 2, 2])
@export var lod_width_scale: PackedFloat32Array = PackedFloat32Array([1.0, 1.9, 3.6])     # blade width and clump spread multiplier
@export var lod_heads: PackedInt32Array = PackedInt32Array([2, 1, 0])                       # seed-head strips per clump
@export var lod_flowers: PackedInt32Array = PackedInt32Array([1, 1, 0])
@export var lod_fade_in: PackedVector2Array = PackedVector2Array([Vector2(0.0, 0.0), Vector2(8.0, 12.0), Vector2(34.0, 42.0)])
@export var lod_fade_out: PackedVector2Array = PackedVector2Array([Vector2(10.0, 15.0), Vector2(38.0, 46.0), Vector2(78.0, 98.0)])
@export var mesh_variants: int = 2
@export var blade_half_width_m: float = 0.0125
@export var clump_radius_m: float = 0.085
## Cells are created within this distance of the camera plus the cell size, freed beyond `free_beyond_m` more.
@export var free_beyond_m: float = 90.0
@export var update_interval_s: float = 0.2
@export var cells_per_frame: int = 3
## Player push: blades within this radius bend away.
@export var player_push_radius_m: float = 0.85
## Sparse cover where there is little ground to hold it (yards, cobbles' edges, wall bases).
@export var tuft_density: float = 0.16
@export var wall_ring_density: float = 0.22
