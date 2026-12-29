# Birds

`python tools/forge/birds/bird.py en_raven en_hen_film` makes a bird from nothing but its recipe in `content_src/models/creatures/<id>.json`: body, plumage, four texture sheets, skeleton and clips (about 40 seconds each; `pip install bpy numpy scipy numba pillow`). Then import the project, run `python tools/import/bird_scenes.py`, and import again.

| File | What it does |
|---|---|
| `form.py` | The body as a distance field over the standing skeleton, its regions, the lie of its feathers, weights; beak, eyes, comb, legs, toes, claws |
| `pose.py` | The skeleton and `Pose`. Every flight feather has a bone. An open wing is flat; the closed one is laid feather by feather on the `sleeve`, a smooth outline round the back, so that both wings meet over the rump |
| `plumage.py` | Feather cards: flight feathers, their coverts, the small coverts of the limb, shoulder feathers that cover the front of the closed wing, tail, loose feathers |
| `paint.py` | The sheets: feathers laid one over another on the body, the single feathers' outlines and barbs, horn, scales, comb |
| `clips.py`, `hen_clips.py` | How they move, one function of time for each clip |
| `bird.py` | Three levels of detail, and the files |

Lengths are metres. The bird faces +Y in the forge and -Z in the game; its origin is on the ground between the feet.
