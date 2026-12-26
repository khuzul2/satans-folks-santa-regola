# Film-quality villager (trial, task L1 of the graphics plan)

Builds `assets/forged/characters/en_villager_film/` without a graphics card: `pip install bpy==5.3.1 scipy pillow numpy`.
The body is the MakeHuman base mesh with its targets and `game_engine` weights (CC0). Unpack
https://github.com/makehumancommunity/mpfb2 and set `MPFB_DATA` to its `src/mpfb/data`; none of its code is used.

Work files go to `/tmp/film`: copy `rec.json`, `lib.json` and `lm.json` there and run each step from that directory
(`cd /tmp/film && python3 <repo>/tools/forge/film/<step>.py`):

1. `tunic.py 55`, `gi.py`, `gugel.py 65 tunic.npz`: the clothes are simulated in a relaxed pose and taken back to the T-pose.
2. `geo.py`, `uv.py`, then `bake.py 4096 <normal|pos|id|nrm|ao>` for each pass.
3. `paint.py <part>` for body, tunic, gugel, "wrap_l,wrap_r" and "belt,tail,shoe_l,shoe_r"; `merge.py`; `strips.py`; `texout.py`.
4. `hair.py`, then `export.py` (UV2 segments, stump caps, one surface, the library's 65 bones).
   `export.py light` writes `<id>_light.glb` beside it: 15,000 triangles, the body that is wounded and cut (ExactBody.cut_mesh).
5. `make_shaders.py` after a change of `master_skin` or `exact_skin`.

`view.py` and `sheet.py` make Cycles previews. An all-zero class mask means "eyeball" to `master_skin`: scalp and hair need a class.
