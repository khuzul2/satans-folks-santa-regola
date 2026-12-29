# Sky light of the village

Under a grey sky, what stands below eaves and stalls, between houses or at the foot of a wall gets less of the sky's flat
light. A grid over the village holds that share per place and direction: baked once, read by the materials
(`shaders/inc/sky_share.gdshaderinc`) and handed to them by `src/render/sky_share.gd`, which `PlaceLoader` hangs in.
The box, the cells and the other numbers of all three steps are in `village.json`.

1. `godot --headless --path . res://tools/forge/sky/village_geometry.tscn -- --out=<folder>` writes the village's triangles
   and the ground's heights.
2. `nice python3 -I tools/forge/sky/bake_share.py <folder>` (needs numpy, scipy and `pip install embreex`, about 3 minutes;
   `--rays=12` for a rough look).
3. `godot --path . res://tools/forge/sky/pack_share.tscn -- <folder>` writes `content/light/sky_share.tres` and its
   two textures. Not with `--headless`: the grid would be saved empty.

Bake again after a building, a stall or another large solid thing has moved or changed; `tools/world/bake_village.sh` does
not do it.

Also here: `clouds.py` makes the day's cloud cover and `moon.py` the moon's face, each from a public source.
