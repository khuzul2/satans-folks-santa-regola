"""What a house of the village is made of, read from its authored scene (content_src/buildings/<id>.tscn): walls with their
openings, shutters, corners, the chimney and the plinth. Everything stays where the kit's pieces put it: the forged shell only
replaces what one sees of them from outside, so doors, panes, collision and the rooms behind the glass need no change."""
import re
from dataclasses import dataclass, field

import numpy as np

MODULE_M = 2.0
STOREY_M = 3.0
AGE_WINDOW, AGE_DOOR, AGE_PLAIN, AGE_CHIMNEY = 10.0, 14.0, 20.0, 30.0   # the marks of shaders/inc/house_age.gdshaderinc
WINDOW_HEAD, DOOR_HEAD = 2.55, 2.35

# Half outlines of the kit's openings (x, height), from the sill's middle round to the head's middle.
OUTLINE = {
    "wide-round": [(0, 1.05), (0.594, 1.05), (0.594, 2.314), (0.446, 2.508), (0.297, 2.61), (0.148, 2.669), (0, 2.70)],
    "thin-round": [(0, 1.05), (0.316, 1.05), (0.316, 2.316), (0.237, 2.423), (0.158, 2.48), (0.079, 2.51), (0, 2.519)],
    "wide-flat": [(0, 1.05), (0.596, 1.05), (0.596, 2.312), (0, 2.312)],
    # a door's outline runs along the outside of its frame
    "door-round": [(0, 0), (0.70, 0), (0.70, 2.19), (0.54, 2.37), (0.36, 2.48), (0.18, 2.535), (0, 2.555)],
    "door-flat": [(0, 0), (0.72, 0), (0.72, 2.30), (0, 2.30)],
}


@dataclass
class Opening:
    kind: str
    u: float                 # its middle along the wall
    storey: int
    shutters: str = ""       # "", "open" or "closed"

    @property
    def door(self):
        return self.kind.startswith("door")

    @property
    def round(self):
        return self.kind.endswith("round") or "gothic" in self.kind

    def outline(self, grow=0.0):
        """The whole outline as a closed ring (u, v), counter-clockwise from the lower left corner."""
        half = np.array(OUTLINE[self.kind], float)
        right = half[1:]
        left = right[::-1][1:] if abs(right[-1][0]) < 1e-6 else right[::-1]
        ring = np.vstack([right, left * [-1, 1]])
        if grow:
            sill = ring[:, 1].min()
            top = ring[:, 1].max()
            mid = np.array([0, min(top - 0.6, 0.5 * (sill + top))])
            step = ring - mid
            size = np.abs(step).max(0)
            ring = mid + step * (1 + grow / size)
        return ring + [self.u, self.storey * STOREY_M]


@dataclass
class Wall:
    origin: np.ndarray       # the lower corner at its left end, seen from outside
    along: np.ndarray
    out: np.ndarray
    width: float
    styles: list = field(default_factory=list)      # per storey: per module "stone" | "plaster" | "grid"
    openings: list = field(default_factory=list)


@dataclass
class Roof:
    """The kit's roof over the house, its ridge along Z: the middle of its foot, how broad and how long the walls below it are."""
    at: np.ndarray
    span: int
    length: float


@dataclass
class House:
    id: str
    walls: list
    storeys: int
    chimneys: list           # (origin, width, depth, height, turned)
    chimney_top: float
    plinth: tuple            # centre x, z, size x, z, top
    seed: int
    roof: Roof = None        # None under thatch
    pents: list = field(default_factory=list)      # the x at which a small roof hangs over the door


def parse(path):
    """The nodes of a text scene with the file they are instances of and their transform (three rows, then the origin)."""
    ext, nodes, subs, cur = {}, [], {}, None
    for line in open(path, encoding="utf-8"):
        m = re.match(r"\[ext_resource (.*)\]", line)
        if m:
            a = dict(re.findall(r'(\w+)="([^"]*)"', m[1]))
            ext[a["id"]] = a["path"]
            cur = None
            continue
        m = re.match(r'\[sub_resource type="(\w+)" id="([^"]*)"', line)
        if m:
            cur = subs.setdefault(m[2], {"type": m[1]})
            continue
        m = re.match(r"\[node (.*)\]", line)
        if m:
            a = dict(re.findall(r'(\w+)="([^"]*)"', m[1]))
            i = re.search(r'instance=ExtResource\("([^"]*)"\)', m[1])
            cur = {"name": a.get("name", ""), "parent": a.get("parent"), "src": ext.get(i[1], "") if i else "",
                   "xf": np.array([1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0], float)}
            nodes.append(cur)
            continue
        m = re.match(r"(\S+) = (.*)", line)
        if m and cur is not None:
            if m[1] == "transform":
                cur["xf"] = np.array([float(x) for x in m[2][len("Transform3D("):-1].split(",")])
            else:
                cur[m[1]] = re.sub(r'ExtResource\("([^"]*)"\)', lambda q: "@" + ext.get(q[1], "?"), m[2])
    return nodes, subs


def _piece(node):
    m = re.search(r"village-megakit_([a-z0-9-]+)_unrigged", node["src"])
    return m[1] if m else ""


def read(path, house_id):
    nodes, subs = parse(path)
    top = [n for n in nodes if n["parent"] == "."]
    shutters = {}
    for n in top:
        m = re.match(r"window-shutters-(\S+)-(open|closed)$", _piece(n))
        if m:
            shutters[tuple(np.round(n["xf"][9:], 2)) + tuple(np.round(n["xf"][[2, 8]]))] = m[2]
    sides, storeys = {}, 1
    for n in top:
        piece = _piece(n)
        if not piece.startswith("wall-"):
            continue
        xf = n["xf"]
        out = np.round(np.array([xf[2], xf[5], xf[8]])) + 0.0
        along = np.round(np.array([xf[0], xf[3], xf[6]])) + 0.0
        at = xf[9:]
        storey = int(round(at[1] / STOREY_M))
        storeys = max(storeys, storey + 1)
        style = "stone" if "uneven-brick" in piece else ("grid" if "wood-grid" in piece else "plaster")
        m = re.search(r"-(door|window)-(?:(wide|thin)-)?(round|flat)", piece)
        kind = ""
        if m:
            kind = ("door" if m[1] == "door" else m[2]) + "-" + m[3]
        shut = shutters.get(tuple(np.round(at, 2)) + (out[0], out[2]), "")
        sides.setdefault((tuple(along), tuple(out), round(float(at @ out), 2)), []).append((float(at @ along), storey, style, kind, shut))
    walls = []
    for (along, out, off), pieces in sides.items():
        along, out = np.array(along), np.array(out)
        lo = min(p[0] for p in pieces) - 0.5 * MODULE_M
        hi = max(p[0] for p in pieces) + 0.5 * MODULE_M
        wall = Wall(along * lo + out * off, along, out, hi - lo)
        count = int(round((hi - lo) / MODULE_M))
        wall.styles = [["plaster"] * count for _ in range(storeys)]
        for at, storey, style, kind, shut in pieces:
            i = int(round((at - lo) / MODULE_M - 0.5))
            wall.styles[storey][i] = style
            if kind:
                wall.openings.append(Opening(kind, (i + 0.5) * MODULE_M, storey, shut))
        walls.append(wall)
    walls.sort(key=lambda w: [(0, 1), (1, 0), (0, -1), (-1, 0)].index((int(w.out[0]), int(w.out[2]))))      # round the house: each one's right end meets the next
    chimneys, chimney_top, stacks = [], 0.0, {}
    for n in top:
        if not _piece(n).startswith("prop-chimney"):
            continue
        xf = n["xf"]
        scale = np.array([np.hypot(xf[0], xf[6]), xf[4]])
        chimney_top = max(chimney_top, xf[10] + 3.0 * scale[1])
        key = (round(xf[9], 2), round(xf[11], 2), round(scale[0], 2))
        lo, hi = stacks.get(key, (xf[10], xf[10]))
        stacks[key] = (min(lo, xf[10]), max(hi, xf[10] + 3.0 * scale[1]))
    for (x, z, s), (lo, hi) in stacks.items():
        chimneys.append((np.array([x, lo, z]), 0.96 * s, 1.0 * s, hi - lo))
    base = next(n for n in nodes if n["name"] == "box_1")
    size = re.search(r'SubResource\("([^"]*)"\)', next(n for n in nodes if n["parent"] == "box_1" and n["name"] == "Mesh")["mesh"])[1]
    sx, sy, sz = [float(x) for x in subs[size]["size"][len("Vector3("):-1].split(",")]
    at = base["xf"][9:]
    seed = sum(ord(c) * (i + 7) * 31 for i, c in enumerate(house_id))
    roof, pents = None, []
    for n in top:
        m = re.match(r"roof-round-tiles-(\d+)x(\d+)$", _piece(n))
        if m:
            roof = Roof(n["xf"][9:], int(m[1]), float(m[2]))
        if _piece(n).startswith("overhang-roof"):
            pents.append(float(n["xf"][9]))
    return House(house_id, walls, storeys, chimneys, chimney_top, (at[0], at[2], sx, sz, at[1] + 0.5 * sy), seed, roof, pents)
