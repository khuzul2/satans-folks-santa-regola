# Film-quality villagers from a recipe

Builds `assets/forged/characters/<id>/` (`<id>.glb`, `<id>_light.glb`, textures, `.import` files) and the materials
`mat_<id>*_skin.tres`, without a graphics card: `pip install bpy==5.3.1 scipy pillow numpy`. The body is the MakeHuman base mesh with
its targets and `game_engine` weights (CC0). Unpack https://github.com/makehumancommunity/mpfb2 and set `MPFB_DATA` to its
`src/mpfb/data`; none of its code is used. Work files go to `/tmp/people` (`PEOPLE_WORK`).

The textures are saved as `.png` here. Run `python tools/import/lossless_webp.py --apply` afterwards: it stores those that save enough as lossless
`.webp` (the same pixels) and renames every reference.

## Steps

`python3 tools/forge/people/make.py <id> [id ...] [--from=<step>] [--jobs=N]` runs, each with its log in `<work>/<id>/<step>.log`:
`cloth` (the clothes simulated), `bend` (long skirts in the leg poses of `recipes/leg_poses.json`), `geo`, `atlas`, `head`, `shade` (how open
to the light each place is in the poses people are seen in), `paint`, `export`, `face` for recipes with `"moving_face": true`, `lit_eyes`
for `"eyes": {"lit": true}`, `skirts` for tunics and gowns, `drape` for cloaks and shawls, and `sway`.

## A new person

1. Write `recipes/<id>.json`: the body (sex, ages, height, targets), `garments`, `belt`, `hair`, `skin`, `brows`, `eyes`; optional
   `dyes`, `material`, `light`, `caps`; `like` names a recipe it only differs from. What each key does: the docstrings of `base.py`,
   `cloth.py`, `geo.py`, `head.py`, `paint.py` and `export.py`, and the existing recipes.
2. `make.py <id>`, then check it (below).
3. `python3 tools/forge/people/hookup.py <id>`: actor scene, asset manifest, `ExactCuts.gear_tris`. Then import in Godot and run
   `tools/validate/assets.py` and `tests/unit/forge/test_film_bodies.gd`.

Another face for the same clothes: `like` and `face_of` name the wearer's recipe, the rest only changes face, hair, beard, brows and
eyes (`recipes/en_folk_f_b.json`). Only `head`, `export` and `face` run (about 25 s); textures and materials are the wearer's, so the
wearer's own work folder has to be there: one rebuilt from the recipe can lay the map out differently.
Who then shows a bare neck gets `neck.py <id>` after `face`: it gives the two plain patches at its sides real skin, also in the wearer's maps.
The sacristan has it; build him again and it has to run again.
Another colour: `dyes` in the wearer's recipe makes one more material each.

One person's own body: `actor` names who wears it (`own_body` in the scene, `scene` in `content_src/village/people.json`).
`recipes/en_folk_madman.json` also shows what the kit has for him alone: `hides`, `moss` and `fern` on a wrap (`mantle.py`: a mantle of
sewn skins with cards of wool, hair and dry fern on it), `points` of its hem, `free_sleeves` under it; `gear` of the kinds `leg` (a hanging
foreleg), `thong` and `find` (bark, bone, thread knotted into beard or plait); `ear_cut`; `legs.rags`; `extras` `chisel` and `parchment`;
`skin.ink` and `skin.stone`; `belt.cuts`; `sits` (a seat with trunk, arms and stone in
the simulation: `well`, out of the clips of `tools/forge/seat_clips.py`).

The bodies of children have no cuts (`"caps": false`) and are never rendered unclothed.

A bake at 4096 (`atlas`) takes about 9 minutes on 4 cores and up to 5 GB, painting at 4096 about 4 GB: two at once, or one beside the
running game, can run out of memory. Persons with `"atlas": 2048` need a quarter.

## A face that moves

`face.py`, the last step for recipes with `"moving_face": true`, adds the blend shapes fear, pain, scream and blink, teeth, gums and a
tongue to the finished files (a few seconds, no bake); in the game `FaceMoves` plays them. `python3 face.py <id>` alone does it to a body
fresh from `export`, not a second time. Short hair, brows and lashes follow the skin they grow from; the locks of a long beard hang from
the jaw and stay in front of the collar, and a moustache draws up when the mouth opens below it. A collar gives way to the chin; with
`"neckline": "slides"` the front edge of a wide shirt goes down below it instead. The mouth's colours lie in the strip
above the atlas where a blind eye has its place (`strips.MOUTH`), so nobody has both. `tools/capture/face_film` films the faces, `python
tools/capture/face_speed.py` measures their cost on a graphics card.

## Hoods under a turned head

In the game heads turn to whoever they look at (`Gaze`). A hood whose shoulder part follows the neck twists with it and bares the skin it
covered, which is painted black. `under_hood.py <id>`, run by hand on a finished body, tries the turned head in all of the body's own clips
and mends what comes out: the skin under the hood goes up to 12 mm deeper, and if that alone is not enough the part below the jaw takes the
weights of the shoulders it lies on. A person who stands looks the same after it. Then `lit_eyes.py` for who has lit eyes, and `packed.py`. For who has
one eye of each colour (`"eyes": {"odd": true}`), `odd_eyes.py` comes last.
`under_hood.py measure <id>` only counts. What it leaves are raised arms.

The skin under a collar is baked black too, and a turning neck brings it out. `bare_neck.py <id>`, once, gives the skin that nobody can see
while the person stands the tone of the bare skin beside it (albedo and ao only); `bare_neck.py measure <id>` only says how much there is.
Not done: the madman, the demon, the shades, and who shows no bare neck at all.

Two more for bodies finished before 2026-12-29, once each, since the pictures lose a little every time they are saved: `rust_rims.py <id>` gives
rust on iron ragged rims instead of square cells, `scalp.py <id>` draws the roots of the hair on the scalp that shows between the cards of
parted hair. `paint.py` does both itself since.

## Teeth, chips and needles

Draping, folding and painting go wrong in single corners now and then, and a close-up shows it. `make.py` mends that at the end of every body:
`hem_tuck.py <id>` makes the folded edge of a cloth shallower where it would come out through the hood or cowl it lies in (grey teeth),
`crumbs.py <id>` gives scraps of the atlas of up to four triangles, and triangles whose shade was baked wrong, the look of the cloth beside
them (dark chips), and `needles.py <id>` takes back corners that stand out of the cloth alone, at rest or as soon as the body moves, because the
file keeps only four of the bones they follow. All three say with `--dry` what they would do, and leave rags, straw, claws and nails alone.

## Skirts and the legs under them

`bend.py` simulates a skirt once for every leg shape; in the game up to four of them mix, and every shape that is added later changes the
mixture of the older ones, so a knee can come through in the middle of a step. `skirts.py` stands the finished body in every listed pose of
its own clips and lets the skirt out where a leg stands farther out than the cloth (about 60 s a person, no bake). The hem of who sits or
kneels stays. Aprons go with the skirt. Run it again after a new leg shape, on the file from before its last run, and look at pictures of
walking, sitting and kneeling: `--seen` counts legs, not how the cloth hangs. `"skirts": false` leaves a person out: rags, very short tunics and fighters
whose hem hangs clear of the legs gained nothing.

## Cloaks and the legs behind them

`drape.py` stands the finished body in about sixty poses of its own clips, as the game draws it, and lets the cloak go out over every calf,
shoe and piece of skirt that comes through it, hanging straight down from there. The least change of the leg shapes that does this in all the
poses is written into them (about 5 s a person, no bake); for fighters, whose stand has no shape, also into the cloak itself. Kneeling and
sitting keep the shapes of `bend.py`. It works on files fresh from `export`, `face` and `lit_eyes`, and `sway` has to follow it. A second
run changes little. `"drapes": false` leaves a person out (the shade's rags, the demon's pelt, shawls that end above the legs).

## What hangs loose

`sway.py`, the last step, adds the blend shapes `sway_back`, `sway_fore`, `sway_left` and `sway_right` to cloaks, shawls, veils, hoods, long
hair, aprons and floor-length skirts (about 5 s a person, no bake); in the game `ClothSway` swings them by the body's own movement and the
wind. Each shape is worked out in the stance the person mostly has (`"stands"` in the recipe: a clip and a frame, else `Idle`), and stops at
what lies below it. Who wears nothing loose gets no shapes. The files need the `all.blend` of their own work folder (for `face_of`, the
wearer's) and `<work>/poses.json`. Every surface of a mesh gets the same shapes, also burning eyes that never move, or the import splits the
body. `"sways": false` leaves a person out.

## Check

The clip poses come from the game: `godot --headless --path . res://tools/forge/people/clip_poses.tscn` writes `<work>/poses.json`
(moments: `recipes/clip_moments.json`). Then, from this folder:

- `python3 check.py <id> [light]`: per pose the share of leg vertices seen through the skirt, with bones alone and with the shapes.
- `python3 check.py <id> cloak [light]`: per pose the area of leg, shoe and skirt that shows in front of the cloak, seen from behind.
- `python3 check.py <id> look out.png '[["Sitting_Idle", 0, 30]]' [parts] [plain] [light] [columns]`: a quick Cycles picture. Among the parts, `sway_back:0.8` puts a swing on.
- `python3 leg_poses.py` adds poses that are missing in `recipes/leg_poses.json`, `python3 leg_poses.py guard` makes one again after its
  clip has changed; then `bend` and `export` again for every body that has it. A recipe with `"fights": true` gets the fighters' poses,
  `"bends"` names every shape a body gets, also those only for wide strides (`bend.OWN`). `SkirtBendTuning` in the game holds the same angles.
- `"cloak_even"` in a recipe (rounds of smoothing, 14 for fighters) keeps a cloak whole when an arm goes up; under a shoulder cape it then
  follows the cape, so that it does not come through.

**A straw man** (`straw.py`, `recipes/en_straw_film.json`): `skin.sack` turns all skin into sackcloth except where it has torn off the face,
`straw` sets the cards of stalks, `gear` of the kinds `cowl` and `stake`.

**A demon** (`beast.py`): `skin.beast` bends the legs backwards, takes the face away or draws a goat's skull over it and paints burnt hide with
fire in its cracks (kept in the blue channel of the roughness map); `fur` sets hair on legs and neck; `gear` of the kinds `horns`, `spikes` and
`hooves`. `arm_long` and `hand_long` stretch arms and fingers beyond human measure (the shades).
