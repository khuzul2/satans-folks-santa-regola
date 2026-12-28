"""The poor man's crosses of the churchyard, each one hewn by itself: two split beams, a cross under a small roof of boards, two branches bound with withy,
a board on a stake, one that has lost an arm. A cross stands with its foot at the origin of its frame and faces along its `out`.
    python3 tools/forge/houses/grave_crosses.py [a b ...]   writes the wood of the six that burials carry in, grave_cross_<letter>.glb"""
import json
import os
import struct
import sys

import numpy as np

from mesh import Frame, Surface, beam, noise

UP = np.array([0.0, 1.0, 0.0])
OUT = np.array([0.0, 0.0, 1.0])
# height, how it is made: the heights and kinds of content_src/models/graves.json
KINDS = {"a": (1.15, "beam"), "b": (0.95, "beam"), "c": (1.35, "roof"), "d": (1.20, "branch"), "e": (1.05, "board"), "f": (1.45, "broken")}
FOOT = -0.3


def pole(surface, frame, path, radii, sides, rng, mark, tone=1.0, knots=0.10, tile=0.8, caps=True, every=(1, 2, 0)):
    """A round stick along `path` (points), its thickness uneven; `every`: how many of its rings each level of detail keeps, 0 leaves it out."""
    path, radii = np.asarray(path, float), np.asarray(radii, float)
    count = len(path)
    along = np.gradient(path, axis=0)
    along /= np.linalg.norm(along, axis=1, keepdims=True)
    first = np.cross(along[0], OUT if abs(along[0] @ OUT) < 0.9 else UP)
    a = np.arange(sides + 1) * 2 * np.pi / sides
    at = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(path, axis=0), axis=1))])
    seed, shift = int(rng.integers(1 << 28)), rng.uniform(0, 1, 2)
    pts, nor, uvs, tan = [], [], [], []
    for i in range(count):
        side = first - along[i] * (first @ along[i])
        side /= np.linalg.norm(side)
        other = np.cross(along[i], side)
        way = np.cos(a)[:, None] * side + np.sin(a)[:, None] * other
        r = radii[i] * (1 + knots * noise(np.cos(a) * 1.7 + 5, np.sin(a) * 1.7 + at[i] * 9.0, seed))
        pts.append(path[i] + way * r[:, None])
        nor.append(way)
        uvs.append(np.column_stack([shift[0] + a * radii[i] / tile, np.full(sides + 1, shift[1] + at[i] / tile)]))
        tan.append(np.cross(way, along[i]))
    w = sides + 1
    q = np.arange(sides)

    def rows(ys):
        return np.concatenate([np.concatenate([np.stack([i * w + q, i * w + q + 1, j * w + q + 1], 1), np.stack([i * w + q, j * w + q + 1, j * w + q], 1)]) for i, j in zip(ys[:-1], ys[1:])])
    levels = [rows(np.unique(np.append(np.arange(0, count, e), count - 1))) if e else np.zeros((0, 3), int) for e in every]
    if caps:
        for end, way in ((0, -along[0]), (count - 1, along[-1])):
            base = sum(len(p) for p in pts)
            pts.append(pts[end][:-1] + way * 0.0)
            nor.append(np.tile(way, (sides, 1)))
            uvs.append(uvs[end][:-1])
            tan.append(tan[end][:-1])
            fan = np.stack([np.full(sides - 2, base), base + np.arange(1, sides - 1), base + np.arange(2, sides)], 1)
            levels = [np.concatenate([t, fan]) if len(t) else t for t in levels]
    surface.add(frame, np.concatenate(pts), np.concatenate(nor), tone, mark, levels, np.concatenate(uvs), np.concatenate(tan))


def leaning(frame, rng, most=(0.12, 0.08)):
    """The same place, but what stands there has sunk to a side."""
    a, b = np.clip(rng.normal(0, 0.6, 2), -1.3, 1.3) * most
    x, y, z = frame.m
    y2 = y + np.tan(a) * x / np.linalg.norm(x) * np.linalg.norm(y) + np.tan(b) * z / np.linalg.norm(z) * np.linalg.norm(y)
    size = np.linalg.norm(y)
    y2 = y2 / np.linalg.norm(y2)
    x2 = x - y2 * (x @ y2)
    x2 = x2 / np.linalg.norm(x2)
    return Frame(frame.o, x2 * size, np.cross(x2, y2) * size, up=y2 * size)


def withy(surface, frame, at, half, rng, mark, turns=2):
    """A twisted willow twig wound crosswise round the two sticks."""
    for way in (1, -1):
        for k in range(turns):
            off = (k - 0.5 * (turns - 1)) * 0.017 + rng.normal(0, 0.003)
            a = np.linspace(0, 2 * np.pi, 9)
            wide, deep = half * 1.45, half * 1.05 + 0.028
            line = np.stack([np.cos(a) * wide * 0.72, way * np.cos(a) * wide * 0.72 + off, np.sin(a) * deep], 1)
            pole(surface, frame, line + at, np.full(9, 0.0075), 4, rng, mark, tone=0.85, knots=0.2, caps=False, every=(1, 0, 0))


def cross(wood, iron, frame, kind, h, rng, mark):
    """One cross, `h` high. Its arms are 0.28 of that long and sit at 0.7 of it."""
    frame = leaning(frame, rng)
    up, half = h * 0.70, h * 0.28
    tone = float(rng.uniform(0.80, 1.12))
    slant = rng.normal(0, 0.035)
    how = dict(rough=0.0045, bow=0.010, seg=0.3, caps=True, whole=True)
    if kind == "branch":
        n = 7
        t = np.linspace(0, 1, n)
        bend = rng.uniform(-0.03, 0.03, 2)
        trunk = np.stack([bend[0] * np.sin(t * 5), FOOT + (h - FOOT) * t, bend[1] * np.sin(t * 4)], 1)
        pole(wood, frame, trunk, 0.050 - 0.017 * t, 7, rng, mark, tone=tone * 0.85, knots=0.22)
        t = np.linspace(-1, 1, 5)
        arm = np.stack([t * half * 1.08, up + slant * t * 2 + 0.018 * t * t, 0.066 + 0.010 * np.cos(t * 4)], 1)
        pole(wood, frame, arm, 0.034 - 0.006 * t, 6, rng, mark, tone=tone * 0.95, knots=0.22)
        pole(wood, frame, [(0.03, h * 0.43, 0.0), (0.10, h * 0.49, 0.015), (0.145, h * 0.55, 0.01)], [0.018, 0.014, 0.008], 5, rng, mark, tone=tone, every=(1, 0, 0))
        withy(wood, frame, np.array([0, up, 0.032]), 0.05, rng, mark)
        return
    wide, deep = (0.108, 0.070) if kind != "board" else (0.078, 0.060)
    beam(wood, frame, (0, FOOT, 0), (rng.normal(0, 0.01), h, 0), wide, deep, OUT, rng, mark, chamfer=0.013, tone=tone, taper=-0.12, tip=rng.uniform(-0.5, 0.5), **how)
    front = 0.5 * deep
    arm_wide, arm_deep = (0.150, 0.026) if kind == "board" else (0.092, 0.046)
    z = front + 0.5 * arm_deep - (0.004 if kind == "board" else 0.024)          # the beams are let into one another
    d = np.array([1.0, slant * 1.6, 0.0])
    middle = np.array([rng.normal(0, 0.008), up, z])
    left = middle - d * half * rng.uniform(0.92, 1.05)
    right = middle + d * half * rng.uniform(0.92, 1.05)
    if kind == "broken":                                                        # one arm split off along the grain, a splinter is left
        right = middle + d * 0.105
        beam(wood, frame, middle + (0.09, 0.020, 0), middle + d * 0.19 + (0, 0.030, 0), 0.034, 0.030, OUT, rng, mark, chamfer=0.006, tone=tone * 1.25, taper=-1.5, tip=1.2, **how)
    beam(wood, frame, left, right, arm_wide, arm_deep, OUT, rng, mark, chamfer=0.004 if kind == "board" else 0.011, tone=tone * rng.uniform(0.88, 1.1), tip=rng.uniform(-0.4, 0.4), **how)
    for u, v in ((-0.018, 0.016), (0.020, -0.015)):                              # two nails
        at = middle + (u, v, 0.5 * arm_deep)
        beam(iron, frame, at - UP * 0.008, at + UP * 0.008, 0.016, 0.016, OUT, rng, mark, chamfer=0.004, seg=1, rough=0, bow=0, caps=True, near=True)
    if kind == "roof":                                                          # two boards keep the rain off
        for way in (-1, 1):
            low = np.array([way * (half * 1.02), h - 0.105, 0.012])
            high = np.array([-way * 0.012, h + 0.085 + 0.006 * way, 0.012])
            out = np.array([way * 0.40, 0.91, 0.0])
            beam(wood, frame, low, high, 0.185, 0.020, out, rng, mark, chamfer=0.003, tone=tone * rng.uniform(0.75, 1.0), tip=rng.uniform(-0.15, 0.15), **how)


# ---------------------------------------------------------------------------------------------------------------- the crosses that are carried in

PROPS = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../../assets/forged/props")
OLD_WOOD, WOOD = "mood_timber", "grave_wood"
SEEDS = {"a": 5, "b": 6, "c": 7, "d": 8, "e": 9, "f": 10}


def report(path, doc):
    """Brings the file's own report (.json beside it) up to date."""
    name = path[:-4] + ".json"
    with open(name, encoding="utf-8") as file:
        about = json.load(file)
    parts = doc["meshes"][0]["primitives"]
    spans = [doc["accessors"][part["attributes"]["POSITION"]] for part in parts]
    low, high = np.min([span["min"] for span in spans], axis=0), np.max([span["max"] for span in spans], axis=0)
    about["bounds"] = {key: [round(float(v), 4) for v in value] for key, value in (("max", high), ("min", low), ("size", high - low))}
    about["bytes"] = os.path.getsize(path)
    about["length_m"] = round(float((high - low).max()), 4)
    about["materials"] = sorted(material["name"] for material in doc["materials"])
    about["triangles"] = sum(doc["accessors"][part["indices"]]["count"] // 3 for part in parts)
    with open(name, "w", encoding="utf-8") as file:
        json.dump(about, file, indent=2)
        file.write("\n")


def one_way(p, tri):
    """The same triangles, every closed shell facing outward as a whole: `Surface.add` turns each triangle by its own normals, and on the
    uneven end of a beam a sliver of the fan can then look the other way than its neighbours."""
    _, corner = np.unique(np.round(p / 1e-4).astype(np.int64), axis=0, return_inverse=True)
    corner = corner.reshape(-1)[tri]
    sides = {}
    for i, c in enumerate(corner):
        for k in range(3):
            u, v = int(c[k]), int(c[(k + 1) % 3])
            sides.setdefault((min(u, v), max(u, v)), []).append((i, u < v))
    beside = [[] for _ in tri]
    for users in sides.values():
        if len(users) == 2:
            (i, a), (j, b) = users
            beside[i].append((j, a == b))
            beside[j].append((i, a == b))
    turned, tri = np.full(len(tri), -1), tri.copy()
    for start in range(len(tri)):
        if turned[start] >= 0:
            continue
        turned[start], shell, todo = 0, [start], [start]
        while todo:
            i = todo.pop()
            for j, against in beside[i]:
                if turned[j] < 0:
                    turned[j] = turned[i] ^ int(against)
                    shell.append(j)
                    todo.append(j)
        shell = np.array(shell)
        flip = shell[turned[shell] == 1]
        tri[flip] = tri[flip][:, ::-1]
        a, b, c = (p[tri[shell, k]] - p[tri[start, 0]] for k in range(3))
        if np.einsum("ij,ij->i", a, np.cross(b, c)).sum() < 0:
            tri[shell] = tri[shell][:, ::-1]
    return tri


def carried(letter):
    """Writes the wood of assets/forged/props/grave_cross_<letter>.glb anew and leaves the earth round its foot (tools/forge/forge_mood.py) as it is."""
    height, kind = KINDS[letter]
    wood = Surface("mat_house_wood", grain=True)
    cross(wood, wood, Frame((0, 0, 0), (1, 0, 0), (0, 0, 1)), kind, height, np.random.default_rng(SEEDS[letter]), (0.0, 0.0))
    p, n, tone, _, uv, t, levels = wood.arrays()
    tri = one_way(p, levels[0])
    used, index = np.unique(tri.ravel(), return_inverse=True)
    tone = np.clip(tone[used] * 0.5, 0, 1)
    arrays = {"POSITION": (p[used], "VEC3"), "NORMAL": (n[used], "VEC3"), "TANGENT": (np.column_stack([t[used] / np.linalg.norm(t[used], axis=1, keepdims=True), np.ones(len(used))]), "VEC4"),
              "TEXCOORD_0": (uv[used], "VEC2"), "COLOR_0": (np.column_stack([tone, tone, tone, np.ones(len(used))]), "VEC4")}
    path = os.path.join(PROPS, "grave_cross_%s.glb" % letter)
    with open(path, "rb") as file:
        raw = file.read()
    head = struct.unpack("<I", raw[12:16])[0]
    doc, old = json.loads(raw[20:20 + head]), raw[28 + head:]
    slot = next(i for i, m in enumerate(doc["materials"]) if m["name"] in (OLD_WOOD, WOOD))
    doc["materials"][slot]["name"] = WOOD
    accessors, views, blob = [], [], bytearray()

    def put(data, about, target):
        blob.extend(b"\0" * (-len(blob) % 4))
        views.append({"buffer": 0, "byteOffset": len(blob), "byteLength": len(data), "target": target})
        accessors.append({**about, "bufferView": len(views) - 1})
        blob.extend(data)
        return len(accessors) - 1
    for part in doc["meshes"][0]["primitives"]:
        if part["material"] == slot:
            part["attributes"] = {}
            for name, (data, kind) in arrays.items():
                data = data.astype("<f4")
                about = {"componentType": 5126, "count": len(data), "type": kind}
                if name == "POSITION":
                    about.update(min=data.min(0).tolist(), max=data.max(0).tolist())
                part["attributes"][name] = put(data.tobytes(), about, 34962)
            part["indices"] = put(index.reshape(-1).astype("<u2").tobytes(), {"componentType": 5123, "count": len(index.reshape(-1)), "type": "SCALAR"}, 34963)
            continue
        for place, key, target in [(part["attributes"], k, 34962) for k in part["attributes"]] + [(part, "indices", 34963)]:
            about = doc["accessors"][place[key]]
            view = doc["bufferViews"][about["bufferView"]]
            start = view.get("byteOffset", 0)
            place[key] = put(old[start:start + view["byteLength"]], {k: v for k, v in about.items() if k != "bufferView"}, target)
    blob.extend(b"\0" * (-len(blob) % 4))
    doc.update(accessors=accessors, bufferViews=views, buffers=[{"byteLength": len(blob)}])
    text = json.dumps(doc, separators=(",", ":")).encode()
    text += b" " * (-len(text) % 4)
    with open(path, "wb") as file:
        file.write(struct.pack("<III", 0x46546C67, 2, 28 + len(text) + len(blob)) + struct.pack("<II", len(text), 0x4E4F534A) + text + struct.pack("<II", len(blob), 0x004E4942) + bytes(blob))
    report(path, doc)
    print("grave_cross_%s: %d triangles of wood, %.2f to %.2f m" % (letter, len(tri), p[used, 1].min(), p[used, 1].max()))


if __name__ == "__main__":
    for each in sys.argv[1:] or KINDS:
        carried(each)
