# shaders/

One opaque world surface family (art-direction.md 3, architecture.md 11). Includes live in `inc/`.

| File | What |
|---|---|
| `master_world.gdshader` | PBR + woodcut + wetness + grime; UV, triplanar (world or object space) or four-layer **splat** terrain mode |
| `inc/woodcut.gdshaderinc` | hatch uniforms, stroke selection, `woodcut_light()` (replaces the default light model: Lambert + GGX + hatching) |
| `inc/house_age.gdshaderinc` | `house_age()`: stains, damp, soot and moss of the village houses, and the wear of thatch (MOOD-7). Ages only vertices that carry the UV2 mark written by `tools/world/bake_buildings.gd`, and what stands outside `age_box` (the inn) |
| `inc/noise.gdshaderinc` | procedural value noise (`nz_value`, `nz_fbm2`) |
| `master_skin.gdshader` | characters and creatures: PBR skin/cloth + woodcut + dismemberment (`severed_mask`, `keep_only`, UV2 segment ids and stump caps, architecture.md 6.4) + wear mask + blood |
| `inc/blood.gdshaderinc` | `blood_apply()`: instance uniforms `blood_amount`, `blood_dry`; used by master_skin and master_world (held weapons) |
| `raw_hide.gdshader` | the flayed skins in the square (`mat_hide` only, MOOD-8): the UV-mapped part of master_world, but it takes less of a lamp's light and amber (`lamp_share`, `lamp_neutral`) and does not pale with the Shadow; `value_gain` 0.68 is the strength of its red, chosen by the owner |
| `lantern_far.gdshader` | the far point of the iron lanterns: additive, engine fog off, dims itself by the fog `LanternFar` hands it (VIS-24) |
| `blood_decal.gdshader` | pooled blood decal quads (one MultiMesh, per-instance custom data dry / wash / seed / wall); driven by `BloodFx` |
| `water.gdshader` | dark rippled water; `pool_black` = the Dream's black pool |
| `flame.gdshader` | additive amber flame card, upright billboard; instance uniform `flame_phase` |
| `billboard_tree.gdshader` | far-LOD tree impostor, alpha scissor, turns around Y, procedural conifer if no texture |

Global shader parameters read: `g_wetness` (0..1), `g_shadow_level` (1..6, desaturates from 4). Written only by `WorldEnvironmentController`.

**Never write `POSITION`** in a shader of a surface a lamp lights, not even in an untaken branch: Godot 4.7 then drops the dual-paraboloid warp of omni shadow passes and every lamp shadow of that surface is wrong (VIS-10). Move clip space through `PROJECTION_MATRIX`, as `viewmodel_projection()` in `inc/viewmodel_projection.gdshaderinc` does for the held things; `tests/unit/render/test_shader_position.gd` checks it.

## master_world uniforms

**Base** `albedo_tex`, `normal_tex` (OpenGL), `roughness_tex`, `ao_tex`, `metallic_tex` (all optional, default white: a material with none is a flat colour = `tint`), `tint`, `saturation` (0.55; painted sets are already desaturated, terrain uses 1.0), `value_gain`, `roughness` and `metallic` (multiply the maps; set `metallic` 1.0 for iron), `specular`, `normal_scale`, `ao_strength`, `uv_scale`/`uv_offset`, `macro_variation` (slow brightness drift against tiling).
**Triplanar** `use_triplanar`, `triplanar_object_space` (true for anything that moves), `tile_metres`, `blend_sharpness`.
**Woodcut** (in the include) `hatch_strength` 1.0, `hatch_scale` 1.4 (metres per `tex_hatch` tile close up; bodies 0.35, creatures 0.3), `hatch_min_px` 600 (smallest tile on screen in pixels of a 900 line picture: the tile doubles with distance, `woodcut_level()`, mirrored by `src/render/woodcut_rules.gd`), `hatch_deep` 0.35 (weight of the two densest layers), `ink_crevice` 0.65, `ink_fade_start` 26, `ink_fade_end` 65, `ink_color`, `hatch_fill` 0.45, `hatch_fill_cap` 0.9. `hatch_fill` is how much of the key light the sky fill in shadows is worth; it sets how dark the strokes get; `hatch_ambient` (hue of that fill, set it to the fog blue), `hatch_light_ref`, `tex_hatch` (assign `assets/forged/textures/tex_hatch/hatch.png`).
**Wetness** `porosity` (0..1, scales `g_wetness`), `puddle_amount`. Where water stands (noise scale and threshold) is `inc/puddle.gdshaderinc`, shared with the rain rings. Standing water (master_world): `puddle_edge`, `puddle_body`, `puddle_body_night`, `puddle_roughness`, and the mirrored sky by view angle `puddle_sky_day`, `puddle_sky_low` (dawn and dusk), `puddle_sky_underfoot`, `puddle_sky_power`, `puddle_treeline` and `puddle_treeline_start` (far puddles mirror the dark surroundings), `puddle_sky_evening` (dims the sky from 17 h), `puddle_line`, `puddle_line_width` and `puddle_line_metres` (lit water line), `puddle_line_probe` (no line on a sliver that barely holds water), `puddle_ripple`, `puddle_ripple_scale`, `puddle_ripple_drift`; no sky at night.
**Grime** `mud_line_height` (0 = off), `mud_line_noise`, `mud_color`, `soot_amount`, `soot_color`, and the **instance uniform** `ground_y` (world height of the ground at this object; the mud line starts there).
**Worn** (PM1-L1) `stochastic` (hex-tiled albedo on ground layers and triplanar surfaces), `grime_amount` (stains, vertical streaks, soot on undersides, crevice dirt, scuffed floors, per-object hue/value), `rough_floor` (nothing indoors shines), `ground_grunge` (terrain mud/litter/gravel/damp patches, dirt and moss in cobbles, ragged road edge). Glass and ember must keep default grime: at 0 they turn into mirrors.
**Splat** `splat_mode`, `splat_map` (R mud, G forest floor, B rock, A cobble), `splat_origin`, `splat_size`, `splat_tile` (metres per tile per layer), `layer_gain` (brightness per layer), `splat_warp`, `splat_height_contrast`, `tex_<layer>_{albedo,normal,roughness,ao}` for mud, forest_floor, rock, cobble. Rock also takes over on steep faces.

A shader that includes the woodcut writes `v_hatch` (already weighted: 0 where no lines belong) and `v_hatch_plain` (1 = the faint look from before VIS-8: the viewmodel pass, every skinned body and the tree cards) and passes both to `woodcut_light()`, with the share of the sky's ambient light the surface keeps. No lines on turf, standing water, blood, glowing pixels, faces and eyes (`mat_glass`, `mat_grass` and the creature eyes set `hatch_strength` 0).

Hatching: strokes show only where a light's `shadow x N.L x energy` is below 0.35, in world (or object) space so they stay glued to the surface, fading out with the ink distances. Directional lights are hatched with a sky-hue fill, local lights thin their own weak light.

## Making a material

```
python tools/gd.py tool tools/import/make_world_material.tscn -- --set=tex_cobble --out=res://x/cobble.tres --triplanar=1 --tile=2
python tools/gd.py tool tools/import/make_world_material.tscn -- --terrain=1 --out=res://scenes/world/terrain_master.tres
```
In code: `MakeWorldMaterial.make("tex_cobble", {"use_triplanar": true})`.

## Proof

`python tools/gd.py capture look_dev --scene=res://tools/capture/subjects/master_world_board.tscn --hours=12,23 --hatch=0.3 --wet=0 --cam=1.5,1.6,5.2 --look=-0.3,0.9,0 --fov=50`
(`--std=1` draws the same board with StandardMaterial3D). Terrain: `capture camera_tour --fog=0 --scene=res://tools/capture/subjects/terrain_master_proof.tscn --cameras=res://tools/capture/subjects/terrain_cams.json`. Water, flame, trees: `tools/capture/subjects/effects_board.tscn`.

## Known limits

Puddles and wet gloss need something to reflect (sky or a ReflectionProbe from M1-02); with a flat background they read as smooth patches. Hatching strength scales with the key light, so at night only lantern-lit penumbrae show strokes. Splat rock layer uses 4 triplanar maps; keep the terrain on one material.

## master_skin and blood (M1-18, M2-11)

Mesh contract (values inside Godot): `UV2.x = (segment + 0.5) / 16`; `UV2.y` 0..0.9 = wear and blood mask, `1.0 + (partner + 0.5) / 16` = stump cap facing `partner`. **Instance uniforms** (`MeshInstance3D.set_instance_shader_parameter`): `severed_mask: int` (bit n = segment n hidden), `keep_only: int` (0 = off, else only these bits stay: a severed limb), `blood_amount` 0..1, `blood_dry` 0..1. A hidden vertex collapses to the origin; a cap shows only while its partner is hidden. Parameters: base maps like master_world, `sss_*` (light wrapped round the terminator), `wear_*`, `stump_color`, `porosity` (rain), the woodcut group (object-space hatching; `hatch_scale` 0.35).
`SkinTestBody.build()` is a procedural segmented test body; `SkinTestBody.is_hidden()` mirrors the vertex rule for tests. Blood API: `src/render/blood_fx.gd` (see its header). Proof: `python tools/gd.py capture skin_capture` and `capture blood_capture`.
