# The map in the player's journal

A frightened outsider draws the valley in a pocket book: quill, iron-gall ink, the manner of the woodcut maps of his time (hills in side
view, trees as tufts, houses as small elevations, water as combed lines). M3-17; game-design.md 3 and 14, art-direction.md 12.

    python3 -I tools/forge/journal/map/build.py  [--sheet <folder>]     the map, about 20 s
    python3 -I tools/forge/journal/map/marks.py  [--sheet <picture>]    the small pictures of the other pages, 5 s

Needs numpy and Pillow, no Blender and no Godot. The same input gives the same bytes. Everything goes to `assets/forged/journal/`; the game
draws it with `src/ui/journal_map.gd` (`JournalMap`).

| File | What it holds |
|---|---|
| `quill.py` | the pen: every pull is a chain of strokes whose width follows the nib's angle, the pressure and what ink is left; it runs dry and is dipped again, pools where it stops, blots. A sheet keeps for every pixel its ink, its stroke and when in the stroke it was laid down |
| `drawings.py` | what the hand knows by heart: hills, firs, bare trees, water, roads, thatch, chimneys, crosses |
| `places.py` | one drawing for each place (`SEEN`), and what he makes of hearsay (`TOLD`: thin, broken lines) |
| `stones.py` | the named stones, traced from their models in `assets/forged/props/named_stones` |
| `valley.py` | the land: reads heights, roads, streams, woods, places and stones of the game and puts them on the page |
| `layout.json` | what the hand decides: page size, how the page is stretched, nudges, where the names stand, his mistakes and blots |
| `build.py` | puts it together and writes the pictures and `map.json` |
| `marks.py` | six black suns, cross, divider, cave, and a picture for each of the five Truths |

**The page is not to scale and must not be.** `x_knots` and `z_knots` stretch the village to about four times the size of the woods around it;
both are monotone, so what lies west or north of something else in the world does so on the page. After moving a place, a stone, a road or a
stream in `content_src/world/`, run `build.py` again: `tests/unit/ui/test_journal_map.gd` says when that was forgotten.

**How it fills in.** Every stroke of the land belongs to one region, and `map.json` says which places show a region: `any` (one of them is
enough) or `all` (hatching and hills between two places wait for both). `map_land_reveal.png` holds the region in its red channel and in alpha the
moment at which the stroke is drawn, so the shader can draw it in from its beginning to its end. No region cuts through a hill or a tree: the
frontier is where he stopped drawing. Both pictures with moments are imported lossless, without mipmaps and without a fixed alpha border;
other settings mix up the numbers.

**Ways without a road.** The world has no road yet to the hunter, Mestema, the cave, the manor, the barracks and the crypt. `paths` in `layout.json`
invents broken lines for them after game-design.md 3; take one out when `roads.json` gets the real one.

Words are never in a picture. The names come from the keys that `tools/validate/journal_build.gd` makes of `places` in `content_src/journal.json`
(`JOURNAL_PLACE_INN`, `JOURNAL_PLACE_ARRIVAL_SHORT`) and from `JOURNAL_PLACE_STONE_MANAROT` and its like for the stones; where a key has no translation, the
name in the data stands there. To look at new drawings, use `--sheet` and see them at 1000 x 700 pixels:
that is their size on a 1080p screen.
