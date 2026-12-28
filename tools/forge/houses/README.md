# The houses' forged outsides

`poi_*` houses are laid out from the kit (`content_src/buildings/*.tscn`, `VillageHouses`). This folder forges the
outside anew for the same layout: rubble walls bent after the relief of a photographed wall, dressed stones at the
corners and round the openings, uneven plaster between hewn beams with patches fallen from its laths, chimneys, shutters
and doors of single boards with iron straps. Rooms, roofs, panes, lamps, collision and the doors' places stay the kit's.

1. `python3 tools/forge/houses/build.py <house id> ...` reads the layout and writes `content_src/houses/<id>.shell`
   (about 5 seconds a house; needs numpy, scipy, shapely and Pillow).
2. `godot --headless --path . res://tools/world/bake_buildings.tscn -- --only=<id>` bakes the house. Where a shell
   exists, `HouseShell` (tools/world/house_shell.gd) says which of the kit's pieces and triangles give way to it.

The church has its inside forged too: `build.py poi_church_nave` writes `poi_church_nave.shell` and `nave_things.json` (the
wicks and what stops the player). `author_village.tscn -- --only=poi_church` builds the solids from it, the bake hangs the shell
into the church as its "Room", drawn from nearby only, and a coarse part of it ("shadow") casts its shadows. After a change,
bring the church's wicks in `content/light/living_flames.tres` to those of `nave_things.json`, then run
`bake_candle_wax.tscn` and the bounced light (`tools/forge/rooms`).

The two door leaves: `build.py door_flat door_round`, then `godot --headless --path . res://tools/world/house_doors.tscn`.
The surfaces: `surfaces.py` fetches the scans from Poly Haven (CC0) and the height picture that bends the rubble.

| File | What it does |
|---|---|
| `layout.py` | the kit house as walls, storeys, openings and chimneys |
| `masonry.py` | how the dressed stones lie at corners, arches and jambs |
| `mesh.py` | the shapes, each with its levels of detail |
| `roof.py` | split shingles, purlins and gables of the better houses |
| `church.py` | the church's nave: stone gables, round windows, buttresses, the great door |
| `nave.py` | the church's inside: limewashed walls with deep window splays, floor slabs, the open roof |
| `nave_things.py` | altar with its cloth and candles, candle wheel, votive lights, benches, holy water stoup |
| `rood.py` | the carved Christ in his robe over the altar |
| `market_cross.py` | the cross in the square on its steps |
| `build.py` | puts a house together and writes the shell |

A shell's surface carries the tone of its stone or board in the vertex colour (0.5 = as the texture is;
`tone_from_color` in the material), the houses' age mark in UV2 (`shaders/inc/house_age.gdshaderinc`) and three levels of
detail. How far those may stray from the photograph's relief is `STRAYS` in build.py: it decides the triangles.
Every house takes its chance from its name, so forging it again gives the same house.
