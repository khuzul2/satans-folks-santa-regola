# Bounced light of a room

A room with one strong light (the inn's taproom, the church, the smithy) carries the light that its walls and floor
throw back: worked out once with Blender's Cycles, read by the materials (`shaders/inc/room_bounce.gdshaderinc`) and
driven by what the room's lamps give in this frame (`src/render/room_bounce.gd`), so it flickers with the fire.
Rooms without such a light gain nothing from it: the inn's upper floor was tried and left out.

1. `godot --headless --path . res://tools/forge/rooms/room_geometry.tscn -- --scene=<the recipe's scene> --out=<folder>`
   writes the building's triangles and lamps.
2. `python3 tools/forge/rooms/bake_room.py tools/forge/rooms/recipes/<name>.json <folder> <out.bin>`
   (needs `pip install bpy`, about 15 seconds a room).
3. `godot --path . --script res://tools/forge/rooms/pack_room.gd -- <name> <out.bin>` writes `content/light/bounce_<name>.tres`
   and its texture. Not with `--headless`: the texture would be saved empty.

A new room also needs its `RoomBounce` node: `b.bounce("<name>")` in the village's recipes, or by hand in its scene.

Recipe: `box` stays inside the walls, from 0.1 m above the floor to 0.1 m below the ceiling; cells of `grid` about half a
metre apart; `hearth` is the lamp that flickers most and `lamps` the others, whose bounce follows their mean energy;
`ground` (a height) lays dark earth under a building whose floor is loose slabs, so that no daylight comes in from below, and `box` then starts above the slabs;
`fire`, `sky` and `ambient` weigh the lamps' bounce, the daylight and the flat light that stays against `content/light/room_bounce.tres`.
Bake again after walls, windows or the main lamp have moved. What a wall gives back is set in `ALBEDO` in bake_room.py.

## The village's homes

`python3 tools/forge/rooms/home_recipes.py` writes the recipes `home_<id>.json` of all 18 homes from the baked houses; steps 1 to 3 then
run as above, and `tools/world/village_houses.gd` hangs the `RoomBounce` into each house when it is authored. Two storeys share one grid.
`yields` (metres) lets a home give way to the inn, the church and the smithy for whoever stands outside, and `skip` leaves out what stands open by day (the door's leaf of a house whose
shutters are closed). While a room has its baked light, `HouseRoom` turns its flat daylight down and lets candle or hearth cast shadows; casters
are only the `RoomShadow` pieces on the layer of small things, which sun and moon leave out.
After a change of a room's furniture: author and bake the houses, then steps 1 to 3, then `tools/world/bake_village.sh`.
