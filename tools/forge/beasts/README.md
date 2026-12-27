# Animals at film quality

Builds a detailed animal over the skeleton and the clips of an old, simple one. Needs numpy, scipy, scikit-image, Pillow; no Blender.

    python3 tools/forge/beasts/animal.py wolf            # mesh, paint, glb: about 45 s
    python3 tools/forge/beasts/animal.py wolf paint glb  # only the later steps
    python3 tools/forge/beasts/wolf.py head out.png      # a quick look at the form alone, a few seconds
    python3 tools/forge/beasts/hookup.py wolf            # material, import settings, manifest, scene; then import, once more, import

| File | What it does |
|---|---|
| `field.py` | the body as a distance field: chains, eggs and bars that melt into each other, cut-outs, marching cubes |
| `coat.py` | painted strands that follow the lie of the coat, and fur cards rooted on the body |
| `animal.py` | reduces the mesh, unwraps, paints, reads the old .glb and writes the new one with its skeleton and clips |
| `wolf.py` | the wolf: form, lie and colours of the coat, eyes and teeth, weights, jaw and lips per clip |
| `hookup.py` | puts the finished files into the game |

What to know before changing it:

- The jaw stands open in the model (`GAPE`), so that lips and palate get their own places on the texture; the base shape closes it.
  `open` and `snarl` are blend shapes, keyed per clip in `BITE`.
- The paws of the old rig hang on bones that stay with the ground (`IKFrontLeg`, `IKBackLeg`): new places take the weights of the
  nearest old ones, and that is enough, as long as nothing above the paws is given to them.
- Fur cards take their tone at random between the two nearest ones. One tone per region, or dark roots, read as shingles.
- Colours are darker than they look right on a screen: the lantern and the night grade lift them.
