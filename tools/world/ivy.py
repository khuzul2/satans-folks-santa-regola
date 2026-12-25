"""Keeps the vines of dressing.json off panes, doors and arches: the last step of author_dressing.py, without any random number.

The openings are read from the authored buildings (content_src/buildings/*.tscn), the inn's wall tables (build_inn.gd) and the bell
tower's report; vines and openings are measured by the triangles of their models. A vine that crosses an opening moves along its wall,
a flat one also up, to the nearest free place on the wall; if there is none it is left out.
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
MARGIN = 0.04            # between a leaf and an opening
IN_FRONT = 1.3           # leaves further out than this hang before no pane
MOST = 4.0               # metres a vine may move along its wall
STEP = 0.05
OVER_WALL = 0.32         # as far as a flat vine may reach over the top of its wall: under the eave
ON_WALL = 0.96           # share of the leaves that must have the wall behind them
FLAT_DEEP = 0.5          # a model deeper than this bends over an eave: it stays at its height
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
        self.wood = []           # window frames, shutters, lanterns: a vine that moves goes round them where it can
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
        raise SystemExit("ivy: the inn's wall tables were not found")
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


def _seen_from(frame, tri):
    """A triangle in the frame of an opening or a wall (its basis is a turn, perhaps scaled)."""
    out = []
    for p in tri:
        d = [p[r] - frame[r][3] for r in range(3)]
        out.append(tuple(sum(frame[r][c] * d[r] for r in range(3)) / sum(frame[r][c] ** 2 for r in range(3)) for c in range(3)))
    return out


def _meets(tri, rect):
    """Whether a triangle and a rectangle overlap in the plane."""
    x0, y0, x1, y1 = rect
    xs, ys = [p[0] for p in tri], [p[1] for p in tri]
    if max(xs) <= x0 or min(xs) >= x1 or max(ys) <= y0 or min(ys) >= y1:
        return False
    for i in range(3):
        a, b = tri[i], tri[(i + 1) % 3]
        nx, ny = a[1] - b[1], b[0] - a[0]
        t = [nx * p[0] + ny * p[1] for p in tri]
        r = [nx * x + ny * y for x in (x0, x1) for y in (y0, y1)]
        if max(t) <= min(r) or min(t) >= max(r):
            return False
    return True


class Vine:
    """The leaves of one vine as every opening and wall of its house sees them, for quick trials at other places."""

    def __init__(self, item, path, house, y):
        self.item = item
        self.y = y
        depths = [p[2] for _n, tri in shape(path) for p in tri]
        self.flat = max(depths) - min(depths) < FLAT_DEEP
        frame = _turned(item[4], (item[1], y, item[2]))
        self.frame = [[v * item[5] for v in row[:3]] + row[3:] for row in frame]
        self.leaves = [tuple(_on(self.frame, p) for p in tri) for _name, tri in shape(path)]
        self.box = [f(p[k] for tri in self.leaves for p in tri) for k in range(3) for f in (min, max)]
        self.openings = [self._view(o) for o in house.openings]
        self.wood = [self._view(o) for o in house.wood]
        middles = [(tuple(sum(p[r] for p in tri) / 3.0 for r in range(3)),) for tri in self.leaves]
        self.walls = [(wall, rect, [_seen_from(wall, m)[0] for m in middles]) for wall, rect, plane in house.walls if self._faces(wall, plane)]

    @staticmethod
    def _axes(frame):
        return [[frame[r][c] / sum(frame[q][c] ** 2 for q in range(3)) for r in range(3)] for c in range(3)]

    def _faces(self, wall, plane):
        """Whether the wall lies behind (or before) this vine, near enough to carry it."""
        facing = sum(wall[r][2] * self.frame[r][2] for r in range(3)) / self.item[5]
        off = sum((self.frame[r][3] - wall[r][3]) * wall[r][2] for r in range(3)) - plane
        return abs(facing) > 0.99 and -0.05 < off < IN_FRONT

    def _view(self, place):
        frame, rect, plane = place
        tris = [_seen_from(frame, tri) for tri in self.leaves]
        return self._axes(frame), rect, plane, tris, [f(p[k] for t in tris for p in t) for k in range(3) for f in (min, max)]

    @staticmethod
    def _hits(views, move, margin):
        for axes, (x0, y0, x1, y1), plane, tris, box in views:
            u, v, d = (sum(axes[c][r] * move[r] for r in range(3)) for c in range(3))
            rect = (x0 - margin - u, y0 - margin - v, x1 + margin - u, y1 + margin - v)
            near, far = plane - 0.02 - d, plane + IN_FRONT - d
            if box[0] >= rect[2] or box[1] <= rect[0] or box[2] >= rect[3] or box[3] <= rect[1] or box[5] <= near or box[4] >= far:
                continue
            for tri in tris:
                if max(p[2] for p in tri) > near and min(p[2] for p in tri) < far and _meets(tri, rect):
                    return True
        return False

    def crosses(self, move=(0.0, 0.0, 0.0)):
        return self._hits(self.openings, move, MARGIN)

    def through_wood(self, move):
        return self._hits(self.wood, move, 0.0)

    def on_wall(self, move=(0.0, 0.0, 0.0)):
        """Share of the leaves with the wall behind them; under an eave only the ends of the wall count."""
        held = set()
        for wall, (x0, y0, x1, y1), middles in self.walls:
            axes = self._axes(wall)
            u, v = (sum(axes[c][r] * move[r] for r in range(3)) for c in range(2))
            for i, m in enumerate(middles):
                if x0 - 0.01 <= m[0] + u <= x1 + 0.01 and (not self.flat or y0 <= m[1] + v <= y1 + OVER_WALL):
                    held.add(i)
        return len(held) / len(self.leaves)

    def meets(self, boxes, move):
        own = [self.box[2 * k + e] + move[k] for k in range(3) for e in range(2)]
        return any(all(own[2 * k] < b[2 * k + 1] and b[2 * k] < own[2 * k + 1] for k in range(3)) for b in boxes)


def keep_off_openings(groups, meshes, rise, tell=print):
    """Moves or drops the vines among the items of `groups`. `rise` tells how much higher the ground is at a spot than at the place itself.
    Returns how many were dropped."""
    dropped = 0
    for poi, items in groups.items():
        listed = [i for i, it in enumerate(items) if "prop-vine" in meshes[it[0]]["path"]]
        if not listed:
            continue
        house = building(poi)
        if not house.openings or not house.walls:
            raise SystemExit("ivy: no openings found at " + poi)
        vines = {i: Vine(items[i], os.path.join(ROOT, meshes[items[i][0]]["path"].replace("res://", "")), house,
                         items[i][3] + rise(poi, items[i][1], items[i][2])) for i in listed}
        stay = [i for i in listed if not vines[i].crosses() and vines[i].on_wall() > 0.5]
        taken = [vines[i].box for i in stay]
        gone = set()
        for i in listed:
            if i in stay:
                continue
            it, vine = items[i], vines[i]
            c, s = math.cos(math.radians(it[4])), -math.sin(math.radians(it[4]))
            reach = int(MOST / STEP)
            ways = sorted((abs(a) * STEP + 3.0 * k * STEP, a * STEP, 2 * k * STEP) for a in range(-reach, reach + 1) for k in range(40 if vine.flat else 1))
            found = None
            for round_wood in (True, False):
                for _far, aside, up in ways:
                    there = [round(it[1] + c * aside, 2), round(it[2] + s * aside, 2), round(it[3] + up, 3)]
                    move = (there[0] - it[1], there[2] + rise(poi, there[0], there[1]) - vine.y, there[1] - it[2])
                    if vine.crosses(move) or (round_wood and vine.through_wood(move)) or vine.meets(taken, move) or vine.on_wall(move) < ON_WALL:
                        continue
                    found = there
                    break
                if found:
                    break
            name = meshes[it[0]]["path"].split("_")[-2]
            if found:
                taken.append([vine.box[2 * k + e] + move[k] for k in range(3) for e in range(2)])
                items[i] = it[:1] + found + it[4:]
                tell("ivy %s %s: %s -> %s" % (poi, name, it[1:4], found))
            else:
                gone.add(i)
                tell("ivy %s %s: %s left out (wall %.2f)" % (poi, name, it[1:4], vine.on_wall()))
        items[:] = [it for i, it in enumerate(items) if i not in gone]
        dropped += len(gone)
        tell("ivy %s: %d vines, %d stay, %d moved, %d left out" % (poi, len(listed), len(stay), len(listed) - len(stay) - len(gone), len(gone)))
    return dropped
