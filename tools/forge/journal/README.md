# tools/forge/journal: the player's journal and the hands that hold it (M3-17)

A small thick book as a village binder made it about 1560: two boards under dark calf, four raised bands, rag paper sewn in gatherings, two leather ties, one torn off.
Everything is made here: no third-party geometry or pictures. Python 3.13 with `bpy` 5.3 (`pip install bpy`), numpy, scipy, Pillow; no Blender window.

```
python tools/forge/journal/journal.py      # mesh, leather sheet, cover material, report (10 s; keeps the bare arrays in /tmp/journal/book.npz for the next two)
python tools/forge/journal/paper.py        # the four papers: albedo, normal, surface (1 min)
python tools/forge/journal/moves.py check  # fits the hands (3 to 10 min, kept in /tmp/journal), lays down the moves, bakes the hands' shade on the pages; `check` prints how deep any skin goes in
```

| File | What |
|---|---|
| `book.py` | the shape: how the leaves lie open, how they stand when it is shut, boards, spine, ties, the loose leaf on 2 x 10 joints; metres, x right, y out of the page, z down the page |
| `leather.py`, `journal.py`, `glb.py` | the painted sheet of the binding; the skinned glb with one blend shape (`shut`) |
| `paper.py` | rag paper from a wire mould: chain and laid lines, cockles, damp, foxing, soot, creases. Red of `surface` is roughness, green the light it lets through, blue its thirst for ink |
| `rig.py` | the game's arms in numpy, moved as `FpArms` moves them (two-bone IK, forearm roll, `FpWrist`'s angles) |
| `solid.py` | the book in any state as a grid of distances |
| `hands.py` | fits a hand to the book by least squares: pads touch, nothing goes in, wrists stay in range |
| `leaf.py` | the leaf in flight, and the pinch that carries it, fitted in every frame it holds |
| `moves.py` | open 0.9 s, turn 0.55 s, close 0.6 s, close_quick 0.25 s at 60 rows a second -> `assets/forged/fp_arms/fp_arms_journal.json`, played by `scenes/props/held/held_book.gd` |
| `shade.py` | what the two hands take from the light of the page while they hold it (held things cast no shadows) |

**Page**: 140 x 200 mm, width by height 0.70; each of `page_left`, `page_right`, `leaf_front`, `leaf_back` is a surface of its own with UVs 0..1 as it is read (u from left to
right, v from the head down). The game puts a picture of the ink (1120 x 1600, transparent) on them through `shaders/held_page.gdshader`.

**Change a pose**: `HOLD` in `hands.py` says where thumbs, wrists and palms want to be; `moves()` in `moves.py` holds the keys. Look at it in the engine:
`python tools/gd.py capture journal_book_capture --shots=sheet --size=640x360 --out <dir>`. Look at one frame at 1920x1080 too: faults of the sheet do not show in a small picture.
