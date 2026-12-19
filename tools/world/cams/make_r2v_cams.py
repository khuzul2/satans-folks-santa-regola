"""Writes the PM1-R2-V before/after camera list (absolute world coordinates) for tools/capture camera_tour / tools/world/layer_perf.
Heights come from content_src/world/out/height.r32, so run it again after the terrain changes."""
import json, math, array, os
here = os.path.dirname(os.path.abspath(__file__))
root = os.path.abspath(os.path.join(here, "..", "..", ".."))
hf = array.array("f")
hf.frombytes(open(os.path.join(root, "content_src/world/out/height.r32"), "rb").read())
POIS = {p["id"]: p for p in json.load(open(os.path.join(root, "content_src/world/pois.json")))["pois"]}


def gh(x, z):
    u, v = x + 512.0, z + 512.0
    i, j = int(u), int(v)
    fu, fv = u - i, v - j
    a = hf[j * 1025 + i] * (1 - fu) + hf[j * 1025 + i + 1] * fu
    b = hf[(j + 1) * 1025 + i] * (1 - fu) + hf[(j + 1) * 1025 + i + 1] * fu
    return a * (1 - fv) + b * fv


def loc(poi, lx, lz):
    p = POIS[poi]
    t = math.radians(p.get("yaw", 0.0) or 0.0)
    return (p["x"] + lx * math.cos(t) + lz * math.sin(t), p["z"] - lx * math.sin(t) + lz * math.cos(t))


cams = []


def cam(name, hour, x, z, dy, lx, lz, ly, fov=70):
    cams.append({"name": name, "hour": hour, "fov": fov, "position": [x, gh(x, z) + dy, z], "look_at": [lx, gh(lx, lz) + ly, lz]})


cam("square_1200", 12, 0, 14, 1.7, -1, -20, 3)
cam("square_0700", 7, 0, 14, 1.7, -1, -20, 3)
cam("village_high_60m", 12, 0, 150, 60.0, 0, -20, 0, 70)
for pid, tag in (("poi_house_4", "a"), ("poi_house_7", "b")):
    cx, cz = loc(pid, 7.5, 9.0)
    lx, lz = loc(pid, 0.0, -9.0)
    cam("plot_%s_1200" % tag, 12, cx, cz, 1.7, lx, lz, 1.2, 70)
    cx, cz = loc(pid, 9.0, 4.0)
    cam("plot_%s_high_1200" % tag, 12, cx, cz, 8.0, lx, lz, 0.0, 70)
cam("south_road_1010", 10.17, 0, 140, 1.7, 0, 60, 2.5, 70)
cam("ruts_1200", 12, 0, 206, 1.7, 0, 192, 0.3, 75)
cam("verge_3m_1200", 12, 9.0, 280, 1.7, 7.0, 283.0, 0.0, 70)
cam("verge_village_3m_1200", 12, 22.0, 70, 1.7, 20.0, 73.0, 0.0, 70)
cam("forest_road_330_1945", 19.75, 3.2, 331.8, 1.7, 0, 250, 2.5, 75)
cam("forest_road_330_back", 12, 3.2, 331.8, 1.7, 0, 400, 2.5, 75)
ix, iz = loc("poi_inn", -3.0, -0.9)
lx, lz = loc("poi_inn", 2.0, -5.5)
cams.append({"name": "inn_taproom_2100", "hour": 21.0, "fov": 75, "position": [ix, gh(18, 92) + 0.06 + 1.7, iz], "look_at": [lx, gh(18, 92) + 1.2, lz]})
ix, iz = loc("poi_inn", -1.4, 6.0)
lx, lz = loc("poi_inn", -1.4, -3.0)
cams.append({"name": "inn_door_out_1900", "hour": 19.0, "fov": 75, "position": [ix, gh(18, 92) + 1.7, iz], "look_at": [lx, gh(18, 92) + 1.5, lz]})
json.dump(cams, open(os.path.join(here, "r2v_cams.json"), "w"), indent=1)
print(len(cams))
