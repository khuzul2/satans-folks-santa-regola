"""Writes the L2 before/after camera list (absolute world coordinates) for tools/capture camera_tour."""
import json, math, array, os
here = os.path.dirname(os.path.abspath(__file__))
root = os.path.abspath(os.path.join(here, "..", "..", ".."))
hf = array.array("f")
hf.frombytes(open(os.path.join(root, "content_src/world/out/height.r32"), "rb").read())
def gh(x, z):
    return hf[round(z + 512) * 1025 + round(x + 512)]
def loc(poi, lx, lz, yaw):
    t = math.radians(yaw)
    return (poi[0] + lx * math.cos(t) + lz * math.sin(t), poi[1] - lx * math.sin(t) + lz * math.cos(t))
cams = []
def cam(name, hour, x, z, dy, lx, lz, ly, fov=70, abs_look=True):
    cams.append({"name": name, "hour": hour, "fov": fov, "position": [x, gh(x, z) + dy, z], "look_at": [lx, gh(lx, lz) + ly, lz]})
for h in (7,):
    cam("square_%02d" % h, h, 0, 14, 1.7, -1, -20, 3)
cam("square_east_12", 12, -14, 8, 1.7, 10, -5, 1.5)
cam("lane_house4_12", 12, 0, 62, 1.7, -12, 56, 1.8, 65)
cam("smithy_12", 12, 31, 24, 1.7, 46, 22, 1.5)
cam("herbalist_12", 12, -62, 43, 1.7, -72, 50, 1.5)
cam("church_yard_12", 12, 0, -16, 1.7, 0, -38, 3, 75)
inn = (18, 92); iy = gh(18, 92)
cam("inn_yard_12", 12, 10.3, 98.4, 1.7, 18, 92, 2, 70)
for z, hr in ((400, 12), (400, 20), (250, 12), (250, 20)):
    cam("road_z%d_%02d" % (z, hr), hr, 0, z, 1.7, 0, z - 50, 2.5, 70)
cam("crossroads_12", 12, 0, 214, 1.7, 0, 196, 2.5, 70)
cam("gate_12", 12, 0, 136, 1.7, 0, 118, 3, 70)
def inner(name, hour, c, l, fov=75):
    cx, cz = loc(inn, c[0], c[1], -50); lx, lz = loc(inn, l[0], l[1], -50)
    cams.append({"name": name, "hour": hour, "fov": fov, "position": [cx, iy + c[2], cz], "look_at": [lx, iy + l[2], lz]})
inner("inn_room_21", 21, (1.0, -1.0, 4.6), (2.75, -4.45, 3.5))
inner("inn_room_b_21", 21, (3.5, -1.0, 4.6), (1.0, -5.0, 3.6))
inner("inn_taproom_21", 21, (-3.0, -0.9, 1.7), (2.0, -5.5, 1.2))
inner("inn_taproom_b_21", 21, (3.2, -6.5, 1.7), (-2.5, -2.0, 1.2))
inner("inn_stair_21", 21, (-3.2, -1.2, 1.8), (-5.0, -5.0, 2.8))
json.dump(cams, open(os.path.join(here, "dressing_cams.json"), "w"), indent=1)
print(len(cams))
