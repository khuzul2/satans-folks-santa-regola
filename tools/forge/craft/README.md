# The things of the potions and the first rite (CR-4)

Everything the player sees while brewing and while making the Candle of Small Hours: scenes in `scenes/props/craft/` (names, sizes and child nodes:
`studio/craft/plan.md` 4), the mandrake of the crossroads (`scenes/props/forged/mandrake.tscn`), the hands that hold them. Nothing from a library: every
shape is built and every sheet drawn by these scripts, the same each time. Needs `numpy`, `scipy`, `Pillow` and `bpy` (only for its mesh tools).

| Script | Makes | Time |
|---|---|---|
| `craft.py [mortar fire vessels page candle hand]` | the bench's things and the candle; `hand`: what the hands bring (`wax_cake`, `honeycomb`, `ring_stick`, `candle_spill`): `assets/forged/craft/*.glb` with a report each, sheets of 2048 (candle 1024) | 1 min |
| `herb_sheet.py`, then `herbs.py [hemlock yarrow dew_herb]` | the drawn sheet of leaves, umbels and stalks; the three herbs of early October, each `Whole` and `Cut` | 30 s |
| `root.py [plant]` | the pulled mandrake (a body of distances, meshed, unwrapped, painted) and the one that grows at the crossroads: `Whole` by night, `Withered` by day, `Dug`. `plant`: with the man of the last run | 6 min |
| `scenes.py` | the special materials (`mat_craft_*.tres`) and all scenes; keeps their uids | 1 s |
| `grips.py [pose ...] [--look DIR]` | the hand poses `pestle pan_handle vial_hold pinch cup_flame dig pull mortar_hold` in `fp_arms_poses.json`, fitted to the meshes above; `--look`: grey pictures, skin inside a thing red | 3 min |

After any of them: `--import`, `tests/unit/forge/test_craft_things.gd`, `test_craft_hands.gd`. After `craft.py` or `root.py` changed a handle: `grips.py` too.

**For who uses them**

- What changes at run time wears a `ShaderMaterial` of its own as `material_override` (local to the scene): `Grist`, `Coals`, `Liquid`, `Fill`, `Ring`. The liquids stay
  level when the vessel tips; `fill` 0.70 is the line scratched in the vial.
- `Pestle` rests leaning on the rim. For the work stand it up along its own +Y; `Pestle/Grip` is where the fist closes, `Hold` where the other hand lies.
- The handle of `brew_pan` comes out to the right hand (60 degrees from +Z towards +X) and its lip looks to -X: straight towards the player no wrist
  can hold it. Turn the pan about its `Lip` to pour; the vial then stands about at (0, 0, 0.12) from the bench's middle, or the arm must cross the picture.
- `Cork` lies beside the vial; in the neck its transform is that of `Mouth`. `LidOn` of the paste pot is the lid tied on (hidden), `Lid` lies beside it.
- `mandrake_root` lies on his back, feet to +Z. `Grip` is on the stalks over his head: he hangs from the fist.
- `CorpseCandle`: `light_up(at_once)`, `snuff()`, `wind` (world), `gutter` 0..1, `blue` 0..1; `prewarm()` once out of sight. It has its own light: put no second flame on `Wick`.
- `ring_stick` has its point at the origin and stands up along +Y; `candle_spill` burns at `Tip`.
- `rite_circle` is a box that draws on whatever ground is under it (`craft_ring`): it reads the depth picture.

**The hands in motion** (code, `src/craft/`): `CraftHands` are the arms (`FpArms`) reaching for grip frames, each by a `Glide`, which never jumps when its target changes;
`BrewMotion` is the choreography of the bench, `RiteWork` that of the rite (body, eyes and hands), `UseGesture` the two seconds of a potion, `HandsAside` puts weapon and light
by and gives them back. Look at them with `hands_film.tscn`: the real player in the real places, a strip of small pictures or every frame of a film (runs and options at the
top of `hands_film.gd`; without a graphics card about 1 min per run and 4 s per picture):
`godot --fixed-fps 60 --path . res://tools/forge/craft/hands_film.tscn -- --out=DIR --size=640x360 --run=brew --place=inn --every=0.5`, or
`--fixed-fps 30 ... --film=1` for `frame_####.jpg`.
**Look at the wrists in numbers first**: `godot --headless --fixed-fps 60 ... --say=10 --from=1000 --to=1000` prints ten times a second how far each hand is from what it should
hold and how many degrees its wrist is past its range (`FpWrist`); a picture hides a broken wrist, the number does not. A round thing (stick, vial, pot, arrow) is held by
`CraftHands.round_hold`, which turns the hand round it to where the forearm comes from; what is left over the hand eases off by the `loose_deg` of `take`.

**Pictures**: `godot --path . res://tools/forge/craft/pictures.tscn -- --out=DIR --size=1280x720 --frames-warmup=30 --shots=bench,...` (list at the top of `pictures.gd`).
