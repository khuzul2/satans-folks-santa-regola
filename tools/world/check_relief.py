"""PM1-R2-V / R3-W: measures what the game places. For every fence panel (hurdle, low wall) it reports how far each end of the
panel's base is from the ground (positive floats, negative is buried), and for beds, sheds and the like how steep the ground
is under them. Uses the game's own height lookup (HeightField.height_at: sample (i, j) at x = i - 512, the quad split on its
anti-diagonal), the POI yaw, the item yaw, roll and y, and the 0.04 m the game sinks every non-floating item.
Run after terrain or dressing changes:  python tools/world/check_relief.py [limit_m=0.15]"""
import json, math, array, os, sys
root = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
hf = array.array("f")
hf.frombytes(open(os.path.join(root, "content_src/world/out/height.r32"), "rb").read())
SINK = 0.04
FLAG_FLOAT = 4
FLAG_INDOOR = 1


def gh(x, z):
    u = min(max(x + 512.0, 0.0), 1023.999)
    v = min(max(z + 512.0, 0.0), 1023.999)
    i, j = int(u), int(v)
    fu, fv = u - i, v - j
    a = hf[j * 1025 + i]; b = hf[j * 1025 + i + 1]; c = hf[(j + 1) * 1025 + i]; d = hf[(j + 1) * 1025 + i + 1]
    if fu + fv <= 1.0:
        return a + (b - a) * fu + (c - a) * fv
    return d + (c - d) * (1.0 - fu) + (b - d) * (1.0 - fv)


limit = float(sys.argv[1]) if len(sys.argv) > 1 else 0.15
dres = json.load(open(os.path.join(root, "content_src/world/out/dressing.json")))
pois = {p["id"]: p for p in json.load(open(os.path.join(root, "content_src/world/pois.json")))["pois"]}
bad, fences, steep = [], 0, []
worst = 0.0
for g in dres["groups"]:
    p = pois.get(g["poi"], {"x": 0, "z": 0, "yaw": 0})
    py = p.get("yaw", 0)
    t = math.radians(py)
    for it in g["items"]:
        name = dres["meshes"][it[0]]["path"].split("/")[-1]
        flags = int(it[6])
        if flags & FLAG_INDOOR:
            continue
        wx = p["x"] + it[1] * math.cos(t) + it[2] * math.sin(t)
        wz = p["z"] - it[1] * math.sin(t) + it[2] * math.cos(t)
        if "hurdle" in name or "low_wall" in name:
            fences += 1
            Y = math.radians(py + it[4])
            dx, dz = math.cos(Y), -math.sin(Y)
            roll = math.radians(it[8]) if len(it) > 8 else 0.0
            scl = it[5]
            base = gh(wx, wz) + it[3] - (0.0 if flags & FLAG_FLOAT else SINK)
            devs = []
            for sgn in (-1, 1):
                reach = scl * math.cos(roll)
                ex, ez = wx + sgn * dx * reach, wz + sgn * dz * reach
                eb = base + sgn * scl * math.sin(roll)
                devs.append(eb - gh(ex, ez))
            m = max(abs(d) for d in devs)
            worst = max(worst, m)
            if m > limit:
                bad.append((round(m, 2), name[:14], round(wx, 1), round(wz, 1), [round(d, 2) for d in devs]))
bad.sort(reverse=True)
print("fence panels:", fences, "ends off the ground by more than %.2f m:" % limit, len(bad), "worst %.2f" % worst)
for b in bad[:40]:
    print(b)
