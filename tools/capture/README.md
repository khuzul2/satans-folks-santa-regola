# tools/capture

Windowed render captures (real GPU, never `--headless`). Run only through `tools/gd.py`, which holds the `capture` lock and passes `--out=<abs dir>`.

Common args: `--out=DIR` `--size=WxH` (default 1920x1080; rendered in a SubViewport of exactly that size) `--frames-warmup=N` (default 12) `--hour=H` `--fog=0` `--env=0` (no environment: the subject brings its own) `--msaa=0` `--weather=clear|fog|rain|storm` `--shadow=1..3` (Shadow grade). Light is the real WorldEnvironmentController, Clock held at `--hour`.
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

`mist_posts` (P3-P): how far the player really sees in the thick ambush mist, measured in the rendered image. A dark man-sized post at 3, 5, 6, 8, 10, 13 m (15 degrees right of ahead) and a dark ground slab beside it, mist at full strength, lantern lit; per distance the Weber contrast of the post against the fog beside it (`--strict=1` fails outside the bands of the script: clear at 6 m, faint at 8, gone by 10). `python tools/gd.py capture mist_posts --out <dir> --size=1280x720 [--lantern=0] [--mist_density=..]`; numbers in the log (`[MIST]`) and report.json (`mist_posts`). `ambush_staging_capture --mode=darkstrip --amounts=0.5,0.8,1` the Red Eyes veil at set amounts; `--mode=wave --type=revived` the rise strip from the player's eyes.
