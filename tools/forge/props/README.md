# The village's forged things

Barrels, crates, sacks, wood stacks, stalls, carts, sheaves and the well, in place of the crude pieces of the library kits and
of `tools/world/make_dressing_props.gd`. Where they stand and what stops a walker stay as the kit's piece has them:
`VillageProps` (src/world/dressing/village_props.gd) only says which mesh is shown instead.

1. `python3 tools/forge/props/scans.py` fetches the Poly Haven scans (CC0) into `$PROPS_CACHE`.
2. `python3 tools/forge/props/pieces.py` makes the pieces (light versions of the scans; boards, posts, logs, stones, sacks, cloth
   and straw of their own shapes) and bakes them all onto one sheet, `tex_village_props` (about 2 minutes; bpy, numpy, Pillow).
3. `python3 tools/forge/props/props.py [name ...]` puts the things together from the pieces and writes
   `assets/forged/props/village/*.glb` (seconds).
4. `godot --headless --import --path .`, then `godot --headless --path . res://tools/world/bake_buildings.tscn`: the village's
   fixed things lie in the baked meshes of its places.

One sheet and one material (`mat_village_props`) mean one draw call for all things of a place. The vertex colour carries the
tone of each board or stone (0.5 = as the sheet is), so no two look alike. Every thing takes its chance from its place in `THINGS`
(new ones go to the end): made again it is the same. A thing that the village sets at another size than 1 is written that much smaller (`UNIT` in props.py).
