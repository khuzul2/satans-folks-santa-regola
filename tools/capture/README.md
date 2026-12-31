# tools/capture

Windowed render captures (real GPU, never `--headless`). Run only through `tools/gd.py`, which holds the `capture` lock and passes `--out=<abs dir>`.

Common args: `--out=DIR` `--size=WxH` (default 1920x1080; rendered in a SubViewport of exactly that size) `--frames-warmup=N` (default 12) `--hour=H` `--day=N` (run day for the calendar: 29 = 1 November; the churchyard's All Souls candles stand only with it) `--fog=0` `--env=0` (no environment: the subject brings its own) `--msaa=0` `--weather=clear|fog|rain|storm` `--shadow=1..3` (Shadow grade). Light is the real WorldEnvironmentController, Clock held at `--hour`.
Every capture writes `<shot>.png` files and `report.json` (per shot: gpu_ms, cpu_ms, frame_ms, draw_calls, primitives, mean_luma, black/white fractions; plus GPU name, Godot version, timestamp) and prints `[CAPTURE] done shots=N`.

```powershell
python tools/gd.py capture look_dev --out captures/x/look_dev --hours=7,12,19,23
python tools/gd.py capture look_dev --out captures/x/lamp --scene=res://path/subject.tscn
python tools/gd.py capture turntable --out captures/x/tt --scene=res://path/subject.tscn --views=8 --elev=15
python tools/gd.py capture filmstrip --out captures/x/fs --scene=res://path/rig.tscn --anim=swing --frames=12 --tile=480
python tools/gd.py capture camera_tour --out captures/x/tour --scene=res://path/world.tscn --cameras=res://path/cams.json
python tools/capture/contact_sheet.py captures/x/look_dev --cols 2 --thumb 800
```

Without `--scene` each tool uses a built-in primitive subject (totem, animated post-and-blade, hamlet) and a built-in camera list.
`cams.json`: `[{"name": "gate", "position": [0,1.7,10], "look_at": [0,2,0], "hour": 19, "fov": 70}]`.
Light: `capture_light.gd` instances `scenes/world/environment.tscn` (the real controller) and sets the hour through the Clock.
```powershell
python tools/gd.py capture timelapse --out captures/x/tl --step=0.5 [--weather=rain] [--cam=0,330,0,-3]   # 24 h, report.json luma_curve + luma_jump
python tools/gd.py capture timelapse --out captures/x/fog --visibility=1 --hours=6,12,19,23              # fog probe: measured visibility
```

`skin_capture` (M1-18): the 13 segments hidden one by one from 4 sides (`segments_sheet_a/b.png`, row 0 = whole, row n = segment n-1 hidden), stump caps, severed limbs, blood clean / dried / fresh. Args `--tile=320`. `blood_capture` (M2-11): hit particles, decals on cobbles and a wall, drying, rain wash outdoors vs a roofed hut, 0 vs 200 decals perf (report.json `rain_wash`, `perf_decals`).

`move_strip` / `filmstrip` tip onion-skin (AN-4, art-direction 5.6 Evidence and Arcs): the weapon tip is sampled every tick (60 Hz) over the whole move and drawn as one dot per sample: sky blue = windup (small), orange = active (large), reddish purple = recover (small), a white ring every 6th sample (100 ms); wide gaps = fast. Last column = summary tile (the frame at the end of the blow); the frame tiles carry the samples already played as faint dots and a ring at the current tip. `move_strip` also draws the weapon hand (grey) and off hand (teal) wrist every 3rd tick on the summary. Rows: `--views=fp,side`; fp dots are in the eye's frame through the viewmodel projection, side is a true side camera of the body with the viewmodel projection off. `--onion=0` switches it off. Both tools print `[ARC]` lines (active path, chord, bow, peak speed and its phase, flat spots, largest speed jump).
```powershell
python tools/gd.py capture move_strip --out captures/x --weapon=wpn_sword --move=light_1|light_2|light_3|heavy|chain --name=sword_light_1 --tile=400
python tools/gd.py capture filmstrip --out captures/x --actor=en_brigand --attack=Brigand_Overhead --name=brigand_overhead --size=640x720 [--tip=<bone or node path>] [--onion=0]
python tools/gd.py capture filmstrip --out captures/x --scene=res://rig.tscn --anim=swing --tip=hand_r --windup=0.4 --active=0.2   # any AnimationPlayer scene
```
`mist_posts` (P3-P): how far the player really sees in the thick ambush mist, measured in the rendered image. A dark man-sized post at 3, 5, 6, 8, 10, 13 m (15 degrees right of ahead) and a dark ground slab beside it, mist at full strength, lantern lit; per distance the Weber contrast of the post against the fog beside it (`--strict=1` fails outside the bands of the script: clear at 6 m, faint at 8, gone by 10). `python tools/gd.py capture mist_posts --out <dir> --size=1280x720 [--lantern=0] [--mist_density=..]`; numbers in the log (`[MIST]`) and report.json (`mist_posts`). `ambush_staging_capture --mode=darkstrip --amounts=0.5,0.8,1` the Red Eyes veil at set amounts; `--mode=wave --type=revived` the rise strip from the player's eyes.

`ambush_reveal_capture` (LOOK-8): "The reveal" from the player's eyes, on one shade (the trial) or, with `--type=<ambush id>`, in a shipped ambush (the seven with a reveal; stops after `long`, or after `lift` when `--shots` names it: the veil half lifted): darkness down, the shaft fading in, full, a long-lens view, fading out, the shade coming. `python tools/gd.py capture ambush_reveal_capture --out <dir> --size=1280x720 [--type=struck] [--lantern=1] [--seed=81] [--shots=before,in,hold,long,out,fight] [--set=reveal_light_energy:8,..]` (`--set` overrides AmbushTuning numbers for one run). Files are `dark_*` or `lit_*` by the lantern.

`ambush_reveal_bench` (LOOK-8): real-time frame, GPU and CPU render times per phase of a shipped ambush with the reveal (`[BENCH]` lines, `bench.json`); `--met=1` is the comparison without it. `python tools/gd.py capture ambush_reveal_bench --out <dir> --size=2560x1440 --type=struck [--lantern=1] [--met=1]`.

`window_look` (GLASS-1): single houses, the inn, the smithy and the church seen through their windows, near and far, by day and at night, without the rest of the game. Views in `window_look.json`; `--only=row1,baker_peek` keeps the shots whose name starts so.

`face_film`: villagers whose faces move, close up in the combat arena: films (`--shot=calm,hit,flee,death`, with `--fov=18` the face alone) or held expressions (`--shot=stills --moves=rest,scream --yaw=0,40`), for one person or several (`--id=en_folk_priest,en_folk_smith`).

`journal_pages_capture` (M3-17): the playable journal read by the real player at the square: `--shots=first,dark,truths,stories,notes,people,map,days,night`; `--film=1` (with `--fixed-fps 15`) writes frame_####.jpg of opening, reading, turning, the map inking and closing; `--cheap=1 --settle=N` for a software renderer.
