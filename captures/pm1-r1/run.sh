#!/bin/bash
# usage: run.sh <label>  -> captures/pm1-r1/<label>/{world,street}_{clear,rain}
L=$1
for w in clear rain; do
 python tools/gd.py capture camera_tour --out captures/pm1-r1/$L/world_$w --scene=res://scenes/world/slice_world_static.tscn --cameras=captures/pm1-r1/cams_world.json --weather=$w --size=1280x720
 python tools/gd.py capture camera_tour --out captures/pm1-r1/$L/street_$w --scene=res://scenes/arenas/test_street.tscn --cameras=captures/pm1-r1/cams_street.json --weather=$w --size=1280x720
done
