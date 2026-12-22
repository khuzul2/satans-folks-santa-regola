# Mood plan (reference: the 2026 film Werwulf)

Decided 2026-12-22. The aim is the film's look and feel in our medieval valley. This is the build brief.
`refs/` holds our own mock-ups: the target, not game captures. The film's stills are copyrighted: never copy
them into the repository, documents or captures. `studio/mood/` stays on this branch; merge results to main, not this folder.

## Accepted (comments quoted word for word)

| Row | Proposal | Comment | Built by |
|---|---|---|---|
| MOOD-1 | Black and white, except blood and fire | "pick B" | PC |
| MOOD-2 | Moonlit nights you can read | "approved but make sure the night is still dark enough to be scary" | PC |
| MOOD-3 | One flame per room | "approved" | PC |
| MOOD-4 | Film texture | "pick this option" (C, strong, as in the film) | PC |
| MOOD-5 | Pale empty sky, dark wet ground | "approved" | PC |
| MOOD-6 | Rain and mud as the normal day | "approved" | PC |
| MOOD-7 | Low thatched roofs | "proceed with B, still darken and age the houses" | models in the cloud, rest PC |
| MOOD-8 | Stone cross and hanging hides | "approved" | models in the cloud, rest PC |
| MOOD-9 | Churchyard with a burial | "approved" | models in the cloud, rest PC |
| MOOD-10 | Tall bare trunks, root-covered cave | "approved" | models in the cloud, rest PC |
| MOOD-11 | Matted hair, coarse wool, dirt | "approved" | models in the cloud, rest PC |
| MOOD-12 | One small window by day | "approved" | PC, one inn room first |
| MOOD-14 | Hide the beast | "approved" | PC |

No comment, so do not build: 13 framing for key scenes, 15 music.

## Order

1. Finish what is running: VIS-4 blood, VIS-11 faces, VIS-10 lamp shadows, VIS-7 far hills.
2. Trial of MOOD-1 + 4 + 5 together, square and forest road, before and after captures, then merge.
3. VIS-9 lamp shine together with MOOD-2 and MOOD-3, so lamps are retuned once.
4. MOOD-12 trial room, MOOD-6, MOOD-14.
5. VIS-8 woodcut lines last of the look work, judged under the new colours and grain.
6. MOOD-7 to 11 are wired in as each model recipe arrives on this branch.

VIS-7, VIS-8 and VIS-9 still go ahead; only the order changes. Judge the hill colours again after step 2.

## What done looks like

**MOOD-1.** 80% strength, not tied to Shadow. One pass after the tonemap; a 3D table in `Environment.adjustment_color_correction` should cost least.
- Grey from linear light: `0.04 R + 0.56 G + 0.40 B` (almost blind to red), tint `(0.94, 1.02, 1.00)`, at night `(0.80, 0.98, 1.10)`.
- Red stays: hue below 17 or above 340 degrees, saturation fading in 0.50 to 0.68, value 0.05 to 0.12.
- Fire stays amber: hue 14 to 55 degrees, saturation 0.32 to 0.62, value 0.05 to 0.20. Faces are grey by day; beside a flame they may be amber.
- `g_shadow_level` grades, Ire red and the dream still work. The interface is not graded.
- Mean saturation of a day frame 0.08 to 0.14 (measured on film stills). Enemies, pick-ups and the Cede red stay easy to tell apart.

**MOOD-2.** A low pale glow behind the mist; the ground stays almost black. "Dark enough to be scary" wins every conflict.
- Median brightness of a night road frame at most 0.08, and at most a third above today's.
- The glow is behind things, not on them: silhouettes read at 15 to 35 m, no face or detail reads beyond lantern light. Do not raise the ambient light.
- Hiding rules give the same results as before (test).

**MOOD-3.** One main flame per room, other lamps out, ceilings and corners black, slow flicker. Median of a night room 0.05 to 0.12. Things to use stay findable through the prompt. Same hiding test.

**MOOD-4.** Strong, on a 0 to 1 scale:
- moving grey grain, amplitude 0.030, about 1.5 px, strongest in mid greys, changing 24 times a second;
- corners 50% darker from 35% of the way out; edges about 2 px soft at 720 lines, centre sharp; faint glow (0.12) around the brightest areas.
- Setting "Film grain": Off, Fine (0.014, 28%, 1 px, 0.05), Strong. Default Strong.
- Under the interface, never over text. Ire's red edge replaces the dark corners while up; they never add up. Low health and Cede signals stay readable.
- Aim for 0.4 ms or less at 1440p.

**MOOD-5.** No sun disc or sun patches. Brightest part of a day frame 0.62 to 0.72 (today 0.53), median 0.14 to 0.23 (today 0.25). Houses and trees never brighter than the sky behind them (VIS-2).

**MOOD-6.** Daytime weather share: drizzle or rain 45%, fog 30%, plain overcast 25%, storm as rare as today.
- New light drizzle wets surfaces but does not wash blood or scent. Washing rain is not more frequent than today.
- Mud, ruts and puddles over most of the square and lanes; cobbles show near the inn. Weather stays seeded, old saves load.

**MOOD-7.** Thatch: `poi_house_1` to `_8`, `poi_square_row_1` to `_5`, herbalist, housekeeper. Tile and timber stay on the inn, baker, smith, rectory, priest's house and manor, darkened and aged (timber, stained plaster, moss, soot). Doors, collision, interiors and navigation do not move. The ageing can start before the models arrive.

**MOOD-8.** Worn cross on steps; hides on X frames, the only strong red in the square: two at Shadow 0, one more per level, at most seven.

**MOOD-9.** Lower, heavier square tower without the pointed roof, wooden crosses in mud. Bells, tower access and the VIS-6 lantern still work. The burial scene after a villager's death, and graves that add up, are a separate later step.

**MOOD-10.** Bare trunks like pillars, mist behind, no pink-flowered bushes, roots over the cave mouth. No more triangles or draws than today.

**MOOD-11.** Clumped hair, coifs, hoods with shoulder capes, undyed coarse wool, dirt in the skin; heavy clean wool only on the wealthy. The approved VIS-11 faces stay.

**MOOD-12.** Trial in one inn room: one small opening, a soft grey patch on the floor, dust in the air, the rest near black. Baked or probe light, no realtime global light. Measure before going further.

**MOOD-14.** Follow game-design 8.7: seen at 35 m or more at Shadow 1 and 2, never approaches. New: only a dark shape in mist with eyes that catch light, gone when the player walks toward it. Tracks and breath as signs. The Baron himself is never shown fully lit before he fights.

## For all of it

- Targets at 1440p: 60 fps Low on an RTX 3050, 120 fps High on a 3080 Ti, 60 fps High on a laptop 3070. Report frame time before and after steps 2, 3 and 4.
- Merge the newest main, then `gd.py check`. The penitents sim failure is fixed on main since 6e9b6ad: a failure there is ours now.
- Leave the files Game build is changing alone (first-person arms, held lantern, combat actor, actor animator, player, weapon and move files, revived and shade archetypes) until its bodies and hands work is on main.
- Update `art-direction.md` in the same merge as each change.

## Models ready to wire (first delivery)

Forge on the PC, nothing binary is on this branch:

    python tools/forge/paint_mood_textures.py
    python tools/gd.py forge tools/forge/forge_mood.py content_src/models/mood.json

Slots carry no textures. Map them to kit materials: `mood_thatch` to a new mat_thatch (tex_thatch, with the mesh UVs, not triplanar, two-sided),
`mood_hide` to a new mat_hide (tex_hide, mesh UVs, two-sided, roughness as painted), `mood_stone` to mat_church_stone, `mood_timber` to mat_timber,
`mood_rope` to mat_hay or mat_cloth, `mood_soil` to mat_ground_mud, `mood_pit` to mat_black.

- **Roofs** `thatch_roof_<span>x<length>` replace `mk/roof-round-tiles-<span>x<length>` in `VillageHouses._roof`: same origin and turn. Leave out the gable pieces and
  the door awning on thatched houses (the roof is hipped, eaves 2.35 m above the ground). `_roof` returns the ridge height: top + 0.596 + rise (3.3, 3.95, 4.7 for span 4, 6, 8).
  A new `Spec` flag, on for the houses listed under MOOD-7. Thatched two-storey houses (house_2, rows 1, 3, 5) read best with one storey: try it, keep two where something depends on the height.
- **Market cross** `market_cross` replaces the two boxes and `gy/cross-column` at (-4.2, 0, -3.0) in `_square`. About 3.6 m wide, so check the lane to the well and the navigation.
- **Hides** `hide_frame_a`, `_b`, `_c`: 1.5 to 2.1 m wide, the skin faces Godot +Z. The skin must keep its red under MOOD-1: move the red mask or the skin colour until it does.
- **Graves** `grave_cross_a`, `_b` (with a mound), `_c` (cross alone), `open_grave` (needs no hole in the ground; the pit is a dark face 3 cm up). Simple collision only on crosses and heap.

## Do not judge held weapons yet

`shaders/inc/viewmodel.gdshaderinc` on main draws the far side of hands and held weapons over the near side. The fix comes with the hands work. Until then do not edit that file,
and do not judge or tune held weapons in any capture, the black-and-white and grain ones included. The held wood and leather look almost black; Game build is checking why.

## Models ready to wire (second delivery)

Same forge command as above. `mood_timber` on `tower_cap` is the low roof behind the battlements; `Bark_NormalTree` and `Leaves_Pine` are the names the import remap already knows.

- **Tall pines** `tall-pine-1`, `-2`, `-3` (13 to 17.5 m, 770 to 980 triangles, at LOD1 about 540, at LOD2 about 270). They are in `content_src/models/trees.json`, atlas cells 20 to 25: run forge_mood first, then the tree build. Then make the scenes like `pine-1.tscn`, scale 0.85 to 1.15,
  spacing about 3 m, trunk collision only. They replace most `pine-*` in the deep forest; keep some old pines and dead trees at the edges and as undergrowth. Remove `bush-common-flowers` and the flower groups from the recipes. Check that fewer low branches do not change what hides the player: hiding rules must not depend on the look.
- **Church tower** `tower_cap` replaces `mk/roof-tower-round-tiles`; its origin is the top of the belfry walls (by + 3.06), so the dormer on the old roof and its lamp go. Three storeys instead of four under the belfry. `tower_buttress` (7.4 m) stands against the corners,
  back at the wall, leaning out to Godot +Z; keep the tower door, the nave side and the VIS-6 lantern post free. The tower must still read at night: the lit belfry stays.
- **Cave roots** `cave_roots`: 5 m wide, 2.9 m long, origin at the middle of the upper lip. For the Plague Cave when it is built, and for any overhang on the cave path until then. No collision.

## Models ready to wire (third delivery, MOOD-11): approved 22 December 14:53

Goes in right after the new faces (VIS-11), because both change the same models.

- New `tools/forge/hair_forms.py`: hair and beards in clumps, coif, hood with shoulder cape. `enemy_specs.DRESS` holds what each of the 20 people gets; `make_enemy_recipes.py`
  writes it as the `dress` block of the recipe, and forge and bake lay it over the recipe. Faces (`freak`, `gaze`) are unchanged.
- Texture settings `coarse` (homespun) and `grime` (dirt in the skin); tunic setting `hang` (the skirt falls straight instead of turning in under the hips).
- The struck are grey with a breath of green. `en_struck_c` keeps its bandages across the face (Alessandro, 14:54: "keep the bandages on the face!"); only the open crown is closed.
- Then: `python tools/forge/build_enemies.py <the 20 ids in DRESS>`, import, `skin_materials.py`, import. All stay under 4,000 triangles.
- Check in the game: cut-off heads with hair and hoods, long hair and capes in the walk and the fall, and a held lantern on the pale coif and wimple.
