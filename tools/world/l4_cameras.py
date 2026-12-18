"""Writes a camera list (capture/camera_tour format) for the L4 terrain review.
Usage: python tools/world/l4_cameras.py <height.r32> <out.json>   (eye heights follow the given terrain)"""
import json
import sys
import numpy as np

h = np.fromfile(sys.argv[1], "<f4").reshape(1025, 1025)


def gy(x, z):
    u, v = x + 512.0, z + 512.0
    i, j = int(u), int(v)
    fu, fv = u - i, v - j
    a = h[j, i] * (1 - fu) + h[j, i + 1] * fu
    b = h[j + 1, i] * (1 - fu) + h[j + 1, i + 1] * fu
    return float(a * (1 - fv) + b * fv)


def cam(name, pos, look, hour, fov=70, eye=1.7, up=0.0):
    x, z = pos
    lx, lz, lh = look
    return {"name": name, "position": [x, gy(x, z) + eye + up, z], "look_at": [lx, gy(lx, lz) + lh, lz], "hour": hour, "fov": fov}


cams = [
    cam("sq_north_0700", (0, 8), (0, -60, 12), 7.0),
    cam("sq_south_0700", (0, -6), (0, 100, 6), 7.0),
    cam("sq_north_1200", (0, 8), (0, -60, 12), 12.0),
    cam("sq_south_1200", (0, -6), (0, 100, 6), 12.0),
    cam("sq_west_1200", (6, 4), (-100, 4, 14), 12.0),
    cam("sq_east_1200", (-6, 4), (110, 18, 14), 12.0),
    cam("road450_1830", (0, 450), (0, 100, 0), 18.5, fov=75),
    cam("road380_1830", (0, 380), (0, 100, 0), 18.5, fov=75),
    cam("church_steps", (0, -26), (0, 60, -4), 12.0, fov=75),
    cam("high_60m", (0, 150), (0, -20, 0), 12.0, fov=70, up=60.0),
    cam("crossroads_1200", (0, 196), (0, 100, 0), 12.0, fov=75),
    cam("crossroads_south", (0, 196), (0, 300, 6), 12.0, fov=75),
    cam("road_mid_1040", (0, 280), (0, 200, 2), 10.67, fov=75),
    cam("gate_1200", (0, 135), (0, 60, 2), 12.0, fov=75),
    cam("lane_herbalist", (-40, 30), (-72, 50, 4), 12.0, fov=75),
    cam("backdrop_north_high", (0, 60), (0, -300, 150), 12.0, fov=80, up=20.0),
]
json.dump(cams, open(sys.argv[2], "w"), indent=1)
