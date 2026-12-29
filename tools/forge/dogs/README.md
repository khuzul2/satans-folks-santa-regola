# Dogs

`python tools/forge/dogs/dog.py` makes the village dog, a lean, rough-haired herding hound with folded ears, in three coats: dun, dark and pied (about two minutes; `pip install bpy numpy scipy numba pillow`). Then import the project, run `python tools/import/dog_scenes.py`, and import again.

| File | What it does |
|---|---|
| `dog_form.py` | The body as a distance field, in the lengths of the wolf (`SCALE` makes them metres); its head is the wolf's, shortened, with a stop and folded ears |
| `dog_rig.py` | The skeleton with the names of the hoofed animals, `Solver` for its legs (a hind foot can lie flat), weights |
| `dog_coat.py` | The regions of the coat, the lie of the hair, the locks: beard, brows, breeches, flag of the tail |
| `dog_clips.py` | How it moves, one function of time for each clip |
| `dog.py` | The steps, three levels of detail, and the files. `dog.py look Sit:0 Trot:0.2` draws poses in clay without Godot |

The mesh is made light, laid out and painted by the wolf's tools (`tools/forge/beasts`); the leg solver and the writer of the .glb are those of the hoofed animals (`tools/forge/hoofed`), which take another skeleton from a body's `own()`.

The dog faces +Y in the forge and -Z in the game; its origin is on the ground between the feet. Withers: 0.59 m.
