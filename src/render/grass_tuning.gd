class_name GrassTuning
extends Resource
## Numbers of the ground-cover field (GrassField, shaders/grass.gdshader). content/light/grass_tuning.tres.
## Levels 0 near .. 2 far are tufts; level 3 is the short ground cover. Fade ranges are metres of horizontal distance from the camera:
## a level thins out (clump by clump, no dithering holes) between `*_fade_in` and is gone past `*_fade_out`.

@export var lod_patch_m: PackedFloat32Array = PackedFloat32Array([4.0, 8.0, 16.0, 4.0])          # side of the baked patch mesh
@export var lod_cell_m: PackedFloat32Array = PackedFloat32Array([8.0, 16.0, 32.0, 8.0])         # side of one MultiMesh (3 x 3 patches)
@export var lod_clumps_per_m2: PackedFloat32Array = PackedFloat32Array([6.0, 1.8, 0.35, 22.0])
@export var lod_blades: PackedInt32Array = PackedInt32Array([5, 3, 3, 2])
@export var lod_segments: PackedInt32Array = PackedInt32Array([3, 2, 2, 1])
@export var lod_width_scale: PackedFloat32Array = PackedFloat32Array([1.5, 2.4, 4.0, 3.4])     # blade width and clump spread multiplier
@export var lod_heads: PackedInt32Array = PackedInt32Array([2, 1, 0, 0])                       # seed-head strips per clump
@export var lod_flowers: PackedInt32Array = PackedInt32Array([1, 1, 0, 0])
@export var lod_fade_in: PackedVector2Array = PackedVector2Array([Vector2(0.0, 0.0), Vector2(3.5, 6.0), Vector2(13.0, 18.0), Vector2(0.0, 0.0)])
@export var lod_fade_out: PackedVector2Array = PackedVector2Array([Vector2(5.0, 8.0), Vector2(16.0, 22.0), Vector2(30.0, 42.0), Vector2(9.0, 14.0)])
## 1 for the ground-cover level (index 3): short, dense, desaturated, never discarded by the tuft rules of yards and cobbles.
@export var lod_cover: PackedFloat32Array = PackedFloat32Array([0.0, 0.0, 0.0, 1.0])
@export var mesh_variants: int = 2
@export var blade_half_width_m: float = 0.0105
@export var clump_radius_m: float = 0.10
## Cells are created within this distance of the camera plus the cell size, freed beyond `free_beyond_m` more.
@export var free_beyond_m: float = 90.0
@export var update_interval_s: float = 0.2
@export var cells_per_frame: int = 3
## Player push: blades within this radius bend away.
@export var player_push_radius_m: float = 0.85
## Sparse cover where there is little ground to hold it (yards, cobbles' edges, wall bases).
@export var tuft_density: float = 0.16
@export var wall_ring_density: float = 0.22
## Ground-cover cards (level with lod_cover 1): side of one card in metres, before the per-species scale.
@export var cover_card_m: float = 0.40
## Share of cover clumps that also carry one big flat turf card (the sward underlay: no bare soil between the rosettes).
@export var cover_sward_share: float = 0.22
## VIS-36, the sward's ragged outline (grass_cover.gdshader): how fast thin ground fills, the size of the patch shapes and
## of the clumping in the edge zone, that clumping's weight, the warp, the noise margin of the edge zone, the lift of the
## outer blades' value, and the share of single tufts just outside.
@export var sward_gain: float = 4.0
@export var sward_bias: float = 0.12
@export var sward_edge_big_m: float = 1.5
@export var sward_edge_small_m: float = 0.3
@export var sward_edge_small_share: float = 0.45
@export var sward_edge_warp_m: float = 0.3
@export var sward_edge_band: float = 0.65
@export var sward_edge_lift: float = 0.15
@export var sward_stray_share: float = 0.22
@export var sward_turf_day_lift: float = 1.08     # the turf's albedo by day against the approved night value
@export var sward_rim_bite: float = 0.35          # by day: how far the card rim is bitten in (card sides)
@export var sward_road_fade: float = 1.2          # by day: how far the outline margin drops on a road
@export var sward_ground_value: float = 0.95      # ground albedo where turf stands, by day, near the eye (1 = no tint)
@export var sward_ground_value_far: float = 0.55  # and from 30 m out
@export var sward_ground_matte: float = 0.95      # and the gloss that ground loses
@export var sward_ground_green: float = 0.9       # leaf hue of that ground
## Ferns: arching fronds from one crown (the vegetation recipe's own scale 1.2 .. 2.2 is applied on top).
@export var fern_fronds: int = 14
@export var fern_segments: int = 8
@export var fern_radius_m: float = 1.7
@export var fern_frond_half_width_m: float = 0.10
## Scrub bushes (PM1-R5-F, replace the kit bush models): leaf-cluster cards over a dome, metres.
@export var bush_cards: int = 80
@export var bush_radius_m: float = 0.78
@export var bush_height_m: float = 1.0
@export var bush_card_m: float = 0.5
## Broad-leaved weeds (replace the kit plant-1 models): leaves per rosette, reach and crown height in metres.
@export var weed_leaves: int = 9
@export var weed_radius_m: float = 0.85
@export var weed_height_m: float = 0.4
