# shaders/

One opaque world surface family (art-direction.md 3, architecture.md 11). Includes live in `inc/`.

| File | What |
|---|---|
| `master_world.gdshader` | PBR + woodcut + wetness + grime; UV or triplanar (world or object space). The body is `inc/master_world.gdshaderinc` |
| `master_ground.gdshader` | the same body with `GROUND` defined: the four-layer **splat** terrain mode. Only the terrain and its copies (`GroundMaterials`) wear it; walls do not pay for its layers |
| `inc/woodcut.gdshaderinc` | hatch uniforms, stroke selection, `woodcut_light()` (replaces the default light model: Lambert + GGX + hatching) |
| `inc/house_age.gdshaderinc` | `house_age()`: stains, damp, soot and moss of the village houses, and the wear of thatch (MOOD-7). Ages only vertices that carry the UV2 mark written by `tools/world/bake_buildings.gd`, and what stands outside `age_box` (the inn) |
| `inc/autumn.gdshaderinc` | LORE-5: stubble fields (`au_field`, const list of patches), fallen leaves (`au_leaves`), white frost (`au_frost`, global `g_frost`). Used by master_world (splat mode), grass and grass_cover; leaves under trees and the frost weight come from B and A of `GrassField`'s mask (`AutumnGround`) |
| `inc/noise.gdshaderinc` | procedural value noise (`nz_value`, `nz_fbm2`) |
| `master_skin.gdshader` | characters and creatures: PBR skin/cloth + woodcut + dismemberment (`severed_mask`, `keep_only`, UV2 segment ids and stump caps, architecture.md 6.4) + wear mask + blood |
| `inc/blood.gdshaderinc` | `blood_apply()`: instance uniforms `blood_amount`, `blood_dry`; used by master_skin and master_world (held weapons) |
| `raw_hide.gdshader` | the flayed skins in the square (`mat_hide` only, MOOD-8): the UV-mapped part of master_world, but it takes less of a lamp's light and amber (`lamp_share`, `lamp_neutral`) and does not pale with the Shadow; `value_gain` 0.68 is the strength of its red, chosen by the owner |
| `lantern_far.gdshader` | the far point of the iron lanterns: additive, engine fog off, dims itself by the fog `LanternFar` hands it (VIS-24) |
| `blood_decal.gdshader` | pooled blood decal quads (one MultiMesh, per-instance custom data dry / wash / seed / wall); driven by `BloodFx` |
| `film.gdshader` | the film pass (`FilmPass`): soft edges, the wide glow (`glow`, `glow_lo`, `glow_hi`, `glow_spread`; mips 2 to 6; `fire_warm` and `fire_not_red` tell firelight from grey light (`grey_glow`) and blood), dark corners, grain |
| `water.gdshader` | dark rippled water; `pool_black` = the Dream's black pool |
| `flame.gdshader` | additive amber flame card, upright billboard; instance uniform `flame_phase` |
| `fur.gdshader` | hides with their hair on (`tools/forge/furs`, `mat_fur`): a draped sheet of under-fur and locks as cards from one picture (`tex_fur`), light wrapped round the hair, a faint sheen across it; takes the room's bounced light |
| `cold_breath.gdshader` | one puff of breath in cold air (`ColdBreath`, one MultiMesh for all): a soft card torn by noise, lit by the lamps near it, fading at surfaces and close to the eye |
| `held_page.gdshader` | a written page of the journal in the hands (`HeldBook`): the ink picture of `JournalSheet` or `JournalMap` laid into rag paper; the leaf in the air shows the other side through |
| `journal_map_land.gdshader` | the land on the journal's map (`JournalMap`): shows each stroke of `map_land_ink.png` whose region (`map_land_reveal.png`) is drawn, `shown[region]` from 0 to 1.3 (drawn, then dry) |
| `journal_map_marks.gdshader` | places and stones on that map, stroke by stroke; the vertex colour carries how far (r) and how strong (g) |
| `journal_hand.gdshader` | words in the player's hand: paper tooth at the edges, ink that runs thin; for any `Label` on a page of the journal |
| `inc/journal_ink.gdshaderinc` | the ink of those: fresh ink is pale and darkens as it dries; brown-black, never red |
| `craft_grist.gdshader` | what is ground in the mortar (`tools/forge/craft`): lumps, crumbs, then powder by `fineness`, coloured by `tint` |
| `craft_coals.gdshader` | the coals under the brewing pan: `glow` 0 dead and grey .. 1 blown bright; the red lies where the lumps shut each other in (vertex green) |
| `craft_liquid.gdshader` | what stands in the pan, the vial and the pot: `fill`, `simmer`, `tint`, `paste`; keeps level when the vessel tips and meets the wall by its `profile` |
| `craft_glass.gdshader` | the vial: greenish, seeded, smeared, with the line scratched at `line_y` |
| `craft_tallow.gdshader` | the corpse candle: tallow that shines through near the flame (`lit`, `warmth`), soot, dirt |
| `craft_plant.gdshader` | herbs and the mandrake's leaves: alpha cut, light through the leaf, sway by vertex colour, each piece its own tone; `craft_dew.gdshader`: the drops on them |
| `craft_earth.gdshader` | the earth round the mandrake of the crossroads, heaved up or thrown out: the ground's mud at two sizes from three sides, its edge crumbling away by vertex green; `value` |
| `craft_ring.gdshader` | the ring of the rite and its two marks scratched into the ground: a box laid on the depth picture; `drawn` 0..1 is how far the hand has come round |
| `billboard_tree.gdshader` | far-LOD tree impostor, alpha scissor, turns around Y, procedural conifer if no texture |

Global shader parameters read: `g_wetness` (0..1), `g_shadow_level` (1..6, desaturates from 4), `g_frost` (0..1, the autumn ground). Written only by `WorldEnvironmentController`.

**Never write `POSITION`** in a shader of a surface a lamp lights, not even in an untaken branch: Godot 4.7 then drops the dual-paraboloid warp of omni shadow passes and every lamp shadow of that surface is wrong (VIS-10). Move clip space through `PROJECTION_MATRIX`, as `viewmodel_projection()` in `inc/viewmodel_projection.gdshaderinc` does for the held things; `tests/unit/render/test_shader_position.gd` checks it.

## master_world uniforms

**Base** `albedo_tex`, `normal_tex` (OpenGL), `roughness_tex`, `ao_tex`, `metallic_tex` (all optional, default white: a material with none is a flat colour = `tint`), `tint`, `saturation` (0.55; painted sets are already desaturated, terrain uses 1.0), `value_gain`, `roughness` and `metallic` (multiply the maps; set `metallic` 1.0 for iron), `specular`, `normal_scale`, `ao_strength`, `uv_scale`/`uv_offset`, `macro_variation` (slow brightness drift against tiling).
**Triplanar** `use_triplanar`, `triplanar_object_space` (true for anything that moves), `tile_metres`, `blend_sharpness`.
**Woodcut** (in the include) `hatch_strength` 0.30, `hatch_scale` (metres per `tex_hatch` tile), `ink_crevice` 0.25, `ink_fade_start` 6, `ink_fade_end` 18, `ink_color`, `hatch_fill` (how much of the key light the sky fill in shadows is worth; sets how dark strokes get), `hatch_ambient` (hue of that fill, set it to the fog blue), `hatch_light_ref`, `tex_hatch` (assign `assets/forged/textures/tex_hatch/hatch.webp`).
**Wetness** `porosity` (0..1, scales `g_wetness`), `puddle_amount`. Where water stands (noise scale and threshold) is `inc/puddle.gdshaderinc`, shared with the rain rings. Standing water (master_world): `puddle_edge`, `puddle_body`, `puddle_body_night`, `puddle_roughness`, and the mirrored sky by view angle `puddle_sky_day`, `puddle_sky_low` (dawn and dusk), `puddle_sky_underfoot`, `puddle_sky_power`, `puddle_treeline` and `puddle_treeline_start` (far puddles mirror the dark surroundings), `puddle_sky_evening` (dims the sky from 17 h), `puddle_line`, `puddle_line_width` and `puddle_line_metres` (lit water line), `puddle_line_probe` (no line on a sliver that barely holds water), `puddle_ripple`, `puddle_ripple_scale`, `puddle_ripple_drift`; no sky at night. While screen-space reflections are on (global `g_puddle_mirror` 1, set by `WorldEnvironmentController`), puddles are real mirrors by night (`puddle_mirror_night`, `puddle_mirror_roughness`, `puddle_mirror_from`); by day they keep the painted sky.
**Grime** `mud_line_height` (0 = off), `mud_line_noise`, `mud_color`, `soot_amount`, `soot_color`, and the **instance uniform** `ground_y` (world height of the ground at this object; the mud line starts there).
**Worn** (PM1-L1) `stochastic` (hex-tiled albedo on ground layers and triplanar surfaces), `grime_amount` (stains, vertical streaks, soot on undersides, crevice dirt, scuffed floors, per-object hue/value), `rough_floor` (nothing indoors shines), `ground_grunge` (terrain mud/litter/gravel/damp patches, dirt and moss in cobbles, ragged road edge). Glass and ember must keep default grime: at 0 they turn into mirrors.
**Splat** (master_ground only) `splat_map` (R mud, G forest floor, B rock, A cobble), `splat_origin`, `splat_size`, `splat_tile` (metres per tile per layer), `layer_gain` (brightness per layer), `splat_warp`, `splat_height_contrast`, `tex_<layer>_{albedo,normal,roughness,ao}` for mud, forest_floor, rock, cobble. Rock also takes over on steep faces.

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

Up to 7 m the living (`day_warmth` above 0) have pores, a little oil, and soot and dirt on bare skin, and wet eyes: `skin_sheen` (0 = off), `sheen_fade_m`, `pore_*`, `oil_per_m`, `grime_per_m`, `skin_grime*`, `skin_rough*`, `skin_spec`, `eye_*`; `exact_skin` carries the same block, and its wounds take none.
Mesh contract (values inside Godot): `UV2.x = (segment + 0.5) / 16`; `UV2.y` 0..0.9 = wear and blood mask, `1.0 + (partner + 0.5) / 16` = stump cap facing `partner`. **Instance uniforms** (`MeshInstance3D.set_instance_shader_parameter`): `severed_mask: int` (bit n = segment n hidden), `keep_only: int` (0 = off, else only these bits stay: a severed limb), `blood_amount` 0..1, `blood_dry` 0..1. A hidden vertex collapses to the origin; a cap shows only while its partner is hidden. Parameters: base maps like master_world, `sss_*` (light wrapped round the terminator), `wear_*`, `stump_color`, `porosity` (rain), the woodcut group (object-space hatching, `hatch_scale` 0.35 via `SkinMaterial.make()`).
`SkinTestBody.build()` is a procedural segmented test body; `SkinTestBody.is_hidden()` mirrors the vertex rule for tests. Blood API: `src/render/blood_fx.gd` (see its header). Proof: `python tools/gd.py capture skin_capture` and `capture blood_capture`.
