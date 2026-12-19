"""PM1-R2-V: lists dressing items and authored trees whose ground is steep under them on the current terrain
(a 2 m panel or a bed on a riser floats at one end and is buried at the other). Run after terrain changes."""
import json, math, array, os, sys
root = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
hf = array.array("f")
hf.frombytes(open(os.path.join(root, "content_src/world/out/height.r32"), "rb").read())
N = int(math.sqrt(len(hf)))
HALF = N / 2.0


def gh(x, z):
    fx, fz = x + HALF, z + HALF
    ix, iz = max(0, min(N - 2, int(fx))), max(0, min(N - 2, int(fz)))
    tx, tz = fx - ix, fz - iz
    a = hf[iz * N + ix]; b = hf[iz * N + ix + 1]; c = hf[(iz + 1) * N + ix]; d = hf[(iz + 1) * N + ix + 1]
    return (a * (1 - tx) + b * tx) * (1 - tz) + (c * (1 - tx) + d * tx) * tz


limit = float(sys.argv[1]) if len(sys.argv) > 1 else 0.45
dres = json.load(open(os.path.join(root, "content_src/world/out/dressing.json")))
pois = {p["id"]: p for p in json.load(open(os.path.join(root, "content_src/world/pois.json")))["pois"]}
bad = []
for g in dres["groups"]:
    p = pois.get(g["poi"], {"x": 0, "z": 0, "yaw": 0})
    t = math.radians(p.get("yaw", 0))
    for it in g["items"]:
        name = dres["meshes"][it[0]]["path"].split("/")[-1]
        if not any(k in name for k in ("hurdle", "low_wall", "garden_bed", "cabbage", "bean_poles", "hen_coop", "woodshed", "firewood", "dirt_path", "midden")):
            continue
        wx = p["x"] + it[1] * math.cos(t) + it[2] * math.sin(t)
        wz = p["z"] - it[1] * math.sin(t) + it[2] * math.cos(t)
        yaw = math.radians(it[4]) if len(it) > 4 else 0.0
        hs = [gh(wx + dx * math.cos(yaw) * 1.0, wz - dx * math.sin(yaw) * 1.0) for dx in (-1, 0, 1)]
        dev = max(hs) - min(hs)
        if dev > limit:
            bad.append((round(dev, 2), name[:18], round(wx, 1), round(wz, 1)))
bad.sort(reverse=True)
print("steep items:", len(bad))
for b in bad[:40]:
    print(b)
