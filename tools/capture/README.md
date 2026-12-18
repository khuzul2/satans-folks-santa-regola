# tools/capture

Windowed render captures (real GPU, never `--headless`). Run only through `tools/gd.py`, which holds the `capture` lock and passes `--out=<abs dir>`.

Common args: `--out=DIR` `--size=WxH` (default 1920x1080; rendered in a SubViewport of exactly that size) `--frames-warmup=N` (default 12) `--hour=H` `--fog=0` `--env=0` (no placeholder light/environment: the subject brings its own) `--msaa=0`.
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
Lighting is a placeholder (`capture_light.gd`); the real WorldEnvironmentController (M1-02) replaces it.
