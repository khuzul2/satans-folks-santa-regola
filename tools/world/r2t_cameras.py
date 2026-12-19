"""Camera list for the PM1-R2-T relief review (capture/camera_tour format).
Usage: python tools/world/r2t_cameras.py <height.r32> <out.json>   (eye heights follow the given terrain)"""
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


def cam(name, pos, look, hour, fov=70, eye=1.7, up=0.0, abs_look=False):
    x, z = pos
    lx, lz, lh = look
    ly = lh if abs_look else gy(lx, lz) + lh
    return {"name": name, "position": [x, gy(x, z) + eye + up, z], "look_at": [lx, ly, lz], "hour": hour, "fov": fov}


cams = [
    cam("sq_south_1200", (0, -6), (0, 100, 6), 12.0),
    cam("sq_south_0700", (0, -6), (0, 100, 6), 7.0),
    cam("sq_north_1200", (0, 8), (0, -60, 12), 12.0),
    cam("sq_north_0700", (0, 8), (0, -60, 12), 7.0),
    cam("sq_east_1200", (-6, 4), (110, 18, 14), 12.0),
    cam("village_high_1200", (0, 150), (0, -20, 0), 12.0, up=60.0),
    cam("south_road_1200", (0, 185), (0, 100, 1), 12.0, fov=75),
    cam("backdrop_north_1200", (0, 60), (0, -300, 150), 12.0, fov=80, up=20.0),
    cam("backdrop_north_dusk", (0, 60), (0, -300, 150), 18.5, fov=80, up=20.0),
    cam("backdrop_east_1200", (0, 150), (900, 150, 220), 12.0, fov=80, up=10.0, abs_look=True),
    cam("backdrop_east_dusk", (0, 150), (900, 150, 220), 18.5, fov=80, up=10.0, abs_look=True),
]
json.dump(cams, open(sys.argv[2], "w"), indent=1)
