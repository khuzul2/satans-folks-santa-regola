"""Where the panes, doors and arches of the village's houses are, for tools that must keep something off them (tools/forge/build_ivy.py).

They are read from the authored buildings (content_src/buildings/*.tscn), the inn's wall tables (build_inn.gd) and the bell tower's
report, and measured by the triangles of their models.
"""
import glob
import json
import math
import os
import re
import struct

import glb_bbox

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
BUILDINGS = os.path.join(ROOT, "content_src", "buildings")
_shapes = {}


def _matrix(node):
    if "matrix" in node:
        m = node["matrix"]
        return [[m[c * 4 + r] for c in range(4)] for r in range(3)]
    x, y, z, w = node.get("rotation", (0, 0, 0, 1))
    s = node.get("scale", (1, 1, 1))
    t = node.get("translation", (0, 0, 0))
    rot = [[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)], [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
           [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]]
    return [[rot[r][c] * s[c] for c in range(3)] + [t[r]] for r in range(3)]


def _times(a, b):
    return [[sum(a[r][k] * b[k][c] for k in range(3)) + (a[r][3] if c == 3 else 0.0) for c in range(4)] for r in range(3)]


def _on(m, p):
    return tuple(m[r][0] * p[0] + m[r][1] * p[1] + m[r][2] * p[2] + m[r][3] for r in range(3))


def shape(path):
    """[(material name, triangle)] of a .glb in its own frame."""
    if path in _shapes:
        return _shapes[path]
    raw = open(path, "rb").read()
    size = struct.unpack("<I", raw[12:16])[0]
    j = json.loads(raw[20:20 + size])
    data = raw[28 + size:]

    def read(index):
        a = j["accessors"][index]
        v = j["bufferViews"][a["bufferView"]]
        kind = {5126: "f", 5123: "H", 5125: "I", 5121: "B"}[a["componentType"]]
        fmt = "<%d%s" % ({"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}[a["type"]], kind)
        step = v.get("byteStride") or struct.calcsize(fmt)
        at = v.get("byteOffset", 0) + a.get("byteOffset", 0)
        return [struct.unpack_from(fmt, data, at + step * i) for i in range(a["count"])]
    out = []

    def walk(index, above):
        node = j["nodes"][index]
        m = _times(above, _matrix(node))
        if "mesh" in node:
            for part in j["meshes"][node["mesh"]]["primitives"]:
                points = [_on(m, p) for p in read(part["attributes"]["POSITION"])]
                order = [i[0] for i in read(part["indices"])]
                name = j["materials"][part["material"]]["name"] if "material" in part else ""
                out.extend((name, (points[order[k]], points[order[k + 1]], points[order[k + 2]])) for k in range(0, len(order), 3))
        for child in node.get("children", ()):
            walk(child, m)
    for index in j["scenes"][j.get("scene", 0)]["nodes"]:
        walk(index, [[1, 0, 0, 0], [0, 1, 0, 0], [0, 0, 1, 0]])
    _shapes[path] = out
    return out


def _face(path, material=None):
    """(x0, y0, x1, y1) of a model seen from its front, or of one material of it."""
    points = [p for name, tri in shape(path) for p in tri if material is None or name == material]
    return (min(p[0] for p in points), min(p[1] for p in points), max(p[0] for p in points), max(p[1] for p in points)) if points else None


def _turned(yaw, at):
    c, s = math.cos(math.radians(yaw)), math.sin(math.radians(yaw))
    return [[c, 0.0, s, at[0]], [0.0, 1.0, 0.0, at[1]], [-s, 0.0, c, at[2]]]


class Building:
    def __init__(self):
        self.openings = []       # (frame, rectangle, depth of its plane)
        self.wood = []           # window frames, shutters, lanterns
        self.walls = []

    def piece(self, path, frame):
        name = os.path.basename(path)
        if "shutters" in name or "lantern-wall" in name:
            self.wood.append((frame, _face(path), 0.0))
        elif "_window-" in name:
            self.openings.append((frame, _face(path, "MI_WindowGlass"), 0.0))
            self.wood.append((frame, _face(path), 0.0))
        elif "_door-frame-" in name or "_doors-" in name:
            self.openings.append((frame, _face(path), 0.0))
        elif "_wall-" in name or name.endswith("_wall_unrigged.glb"):
            self.walls.append((frame, _face(path), 0.0))
        elif name == "bell_tower.glb":
            self.tower(path, frame)

    def tower(self, path, frame):
        p = json.load(open(path + ".json" if os.path.exists(path + ".json") else path[:-4] + ".json"))["params"]
        half = p["half"]
        for side in range(4):
            face = _times(frame, _turned(90.0 * side, (0.0, 0.0, 0.0)))
            self.walls.append((face, (-half, 0.0, half, p["sill"]), half))
            wide = p["pair"] + p["arch"]
            self.openings.append((face, (-wide, p["sill"], wide, p["spring"] + p["arch"]), half - 0.3))
        for side, x, y in p["slits"]:
            low, high = SLIT
            self.openings.append((_times(frame, _turned(90.0 * side, (0.0, 0.0, 0.0))), (x - low, y, x + low, y + high), half - 0.3))


SLIT = (0.12, 1.16)      # half the width and the height of a slit window of the tower (forge_bell_tower.py)


def _scene(path, into):
    text = open(path, encoding="utf-8").read()
    files = {m[1]: m[0] for m in re.findall(r'\[ext_resource [^\]]*path="res://([^"]+)" id="([^"]+)"\]', text)}
    panes = {}
    for m in re.finditer(r'\[sub_resource type="ArrayMesh" id="([^"]+)"\](.*?)(?=\n\[)', text, re.S):
        box = re.search(r'"aabb": AABB\(([^)]*)\)', m[2])
        if box:
            panes[m[1]] = [float(v) for v in box[1].split(",")]
    for m in re.finditer(r'\[node name="([^"]+)"([^\]]*)\]\n([^\[]*)', text):
        if 'parent="."' not in m[2]:
            continue
        frame = [[1, 0, 0, 0], [0, 1, 0, 0], [0, 0, 1, 0]]
        at = re.search(r"^transform = Transform3D\(([^)]*)\)", m[3], re.M)
        if at:
            v = [float(n) for n in at[1].split(",")]
            frame = [v[0:3] + [v[9]], v[3:6] + [v[10]], v[6:9] + [v[11]]]
        model = re.search(r'instance=ExtResource\("([^"]+)"\)', m[2])
        if model and files[model[1]].endswith(".glb"):
            into.piece(os.path.join(ROOT, files[model[1]]), frame)
        mesh = re.search(r'^mesh = SubResource\("([^"]+)"\)', m[3], re.M)
        if m[1].startswith("glow_") and mesh and mesh[1] in panes:
            b = panes[mesh[1]]
            into.openings.append((frame, (b[0], b[1], b[0] + b[3], b[1] + b[4]), b[2]))


def _inn(into):
    """The inn is built by script: its walls stand in tables of kind and place."""
    text = open(os.path.join(HERE, "build_inn.gd"), encoding="utf-8").read()
    upper = float(re.search(r"const UY: float = ([\d.]+)", text)[1])
    rows = re.findall(r"_wall_row\(\[(\[.*?\])\], ([-\d.]+), ([-\d.]+), (true|false), (UY|[\d.]+), (true|false)\)", text)
    if len(rows) < 8:
        raise SystemExit("openings: the inn's wall tables were not found")
    for entries, fixed, yaw, along_x, y, brick in rows:
        for place, kind in re.findall(r'\[(-?\d+), "([\w-]+)"\]', entries):
            at = (float(place), upper if y == "UY" else float(y), float(fixed))
            frame = _turned(float(yaw), at if along_x == "true" else (at[2], at[1], at[0]))
            names = ["wall-%s-%s" % ("uneven-brick" if brick == "true" else "plaster", kind)]
            if kind.startswith("window"):
                names += [kind + "1", kind.replace("window", "window-shutters") + "-open"]
            elif kind.startswith("door"):
                names.append("door-frame-flat-wood-dark")
            for name in names:
                into.piece(glb_bbox.path_of("mk/" + name), frame)


def building(poi):
    out = Building()
    for path in sorted(glob.glob(os.path.join(BUILDINGS, poi + ".tscn")) + glob.glob(os.path.join(BUILDINGS, poi + "__*.tscn"))):
        _scene(path, out)
    if poi == "poi_inn":
        _inn(out)
    return out
