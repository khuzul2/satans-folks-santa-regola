"""Old ivy that grows up the village's walls, each plant made for the one wall it stands at.

    godot --headless --path . res://tools/world/dump_walls.tscn          the walls as triangles
    python tools/forge/build_ivy.py [<plant> ...]                        grows the plants into captures/ivy/
    godot --headless --path . res://tools/world/bake_ivy.tscn            makes assets/forged/nature/ivy/<plant>.res of them

content_src/world/ivy.json lists the plants: the house, the walls (two neighbours where the plant goes round the corner), where it is rooted,
how high and how wide it reaches, up to where its foot is bare and how much of it still has leaves. A wall is read as a height map of what
stands out of it, stone by stone. The old stems climb from the ground round panes, shutters, doors and lamps; thinner ones reach from them
for the free wall (space colonisation); every stem lies on the stones under it and is as thick as what it carries. Leaves hang on the young
wood with their points down and their faces to the light, and none crosses an opening. From afar sprigs stand for the leaves: each plant is
one mesh with four levels of detail. numpy and scipy; deterministic.
Vertex colour for shaders/ivy.gdshader: red the shade inside the plant, green the leaf's own number, blue how free it hangs (0 = wood; not used now).
In the .bin its alpha is 0 where a picture is mirrored, for the sign of the tangent.
"""
from __future__ import annotations

import json
import math
import struct
import sys
import zlib
from pathlib import Path

import numpy as np
from scipy import ndimage
from scipy.spatial import cKDTree

ROOT = Path(__file__).resolve().parents[2]
sys.path[:0] = [str(ROOT / "tools" / "forge"), str(ROOT / "tools" / "world")]
import author_dressing  # noqa: E402
import ivy_leaves  # noqa: E402
import openings  # noqa: E402
from bare_growth import chains, radii, unit  # noqa: E402

PLANTS = ROOT / "content_src" / "world" / "ivy.json"
WALLS = ROOT / "captures" / "walls"
OUT = ROOT / "captures" / "ivy"
SIDES = {"front": ((1, 0, 0), (0, 0, 1)), "right": ((0, 0, -1), (1, 0, 0)), "back": ((-1, 0, 0), (0, 0, -1)), "left": ((0, 0, 1), (-1, 0, 0))}
ORDER = ["front", "right", "back", "left"]       # each is the right-hand neighbour of the one before, seen from outside
UP = np.array([0.0, 1.0, 0.0])
CELL = 0.0125                                    # metres of a wall's height map
STANDS_OUT = 0.26                                # what stands further out of the wall than this is in the way: eaves, lamps, chimneys
CLEAR = 0.045                                    # between a leaf and an opening
STEP = 0.035
TIP_R, POWER = 0.0016, 2.2                      # radius of a shoot, and how radii add up
WOOD_R = 0.0050                                  # thicker stems have bark and no leaves, thinner ones are shoots
# metres an edge may be off: at 1440p the levels change at about 1250 times that
LOD_EDGE = (0.0110, 0.0240, 0.0560)
CELLS = ivy_leaves.cells()
FOOT, LONG, WIDE = ivy_leaves.FOOT, ivy_leaves.LONG, ivy_leaves.WIDE
OLD, YOUNG, DEAD = ["old_a", "old_b", "old_c", "old_d", "old_e", "long_a"], ["young_a", "young_b"], ["dead_a", "dead_b"]
OLD_SHARE = np.array([0.22, 0.20, 0.18, 0.14, 0.12, 0.14])


def smooth(a: float, b: float, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def triangles(house: str) -> np.ndarray:
    raw = (WALLS / (house + ".bin")).read_bytes()
    size = struct.unpack("<I", raw[:4])[0]
    parts = json.loads(raw[4:4 + size])["parts"]
    v = np.frombuffer(raw[4 + size:], np.float32).reshape(-1, 3, 3).astype(np.float64)
    keep = np.concatenate([np.full(p["count"], p["node"] not in ("Glow", "Room")) for p in parts])
    return v[keep]


class Side:
    """One wall of a house as a height map: how far out its surface lies at (u, v), u along the wall to the right, v up."""

    def __init__(self, house: str, name: str, tris: np.ndarray, plane: float | None, lo: float, hi: float, low: float, high: float) -> None:
        self.along, self.out = (np.array(x, float) for x in SIDES[name])
        self.name = name
        mid = tris.mean(1)
        self.plane = plane if plane is not None else self.find_plane(tris, mid)
        self.lo, self.low = lo, low
        self.shape = (int((high - low) / CELL) + 1, int((hi - lo) / CELL) + 1)
        d, u, v = tris @ self.out, tris @ self.along, tris[..., 1]
        near = (d.max(1) > self.plane - 0.5) & (d.min(1) < self.plane + 1.6) & (u.max(1) > lo) & (u.min(1) < hi) & (v.max(1) > low) & (v.min(1) < high)
        far = np.full(self.shape[0] * self.shape[1], -1e9)
        for part in self.points(np.stack([u, v, d], -1)[near]):
            col, row = ((part[:, 0] - lo) / CELL).astype(int), ((part[:, 1] - low) / CELL).astype(int)
            ok = (col >= 0) & (row >= 0) & (col < self.shape[1]) & (row < self.shape[0]) & (part[:, 2] < self.plane + 1.6)
            np.maximum.at(far, row[ok] * self.shape[1] + col[ok], part[ok, 2])
        far = far.reshape(self.shape)
        hole = far < self.plane - 0.45
        far = np.where(hole, ndimage.maximum_filter(far, 3), far)
        self.far = np.where(far < self.plane - 0.45, self.plane - 0.45, far)
        self.shut = np.zeros(self.shape, bool)                       # panes, doors, shutters, lamps: nothing grows there
        built = openings.building(house)
        for grown, places in ((CLEAR, built.openings), (0.02, built.wood)):
            for frame, (x0, y0, x1, y1), depth in places:
                f = np.array(frame)
                if f[:, 2] @ self.out < 0.99 * np.linalg.norm(f[:, 2]):
                    continue
                corners = np.array([f[:, :3] @ np.array([x, y, depth]) + f[:, 3] for x in (x0, x1) for y in (y0, y1)])
                if abs((corners @ self.out).mean() - self.plane) > 0.7:
                    continue
                a, b = (corners @ self.along).min() - grown, (corners @ self.along).max() + grown
                c, e = corners[:, 1].min() - grown, corners[:, 1].max() + grown
                self.shut[max(int((c - low) / CELL), 0):max(int((e - low) / CELL) + 1, 0), max(int((a - lo) / CELL), 0):max(int((b - lo) / CELL) + 1, 0)] = True

    def find_plane(self, tris: np.ndarray, mid: np.ndarray) -> float:
        """The depth at which most of the wall lies, a man's height above the ground."""
        size = np.linalg.norm(np.cross(tris[:, 1] - tris[:, 0], tris[:, 2] - tris[:, 0]), axis=1)
        faces = (np.cross(tris[:, 1] - tris[:, 0], tris[:, 2] - tris[:, 0]) @ self.out)
        on = (mid[:, 1] > 0.9) & (mid[:, 1] < 2.0) & (np.abs(faces) > 0.8 * size)
        d = mid[on] @ self.out
        bins = np.arange(d.min() - 0.05, d.max() + 0.1, 0.05)
        heights, _ = np.histogram(d, bins, weights=size[on])
        outer = np.nonzero(heights > 0.35 * heights.max())[0][-1]    # the inner face of the wall is as large: take the outermost
        return float(bins[outer] + 0.025)

    @staticmethod
    def points(t: np.ndarray):
        """Points on triangles, close enough to fill every cell."""
        n = np.clip(np.ceil(np.linalg.norm(t - np.roll(t, 1, 1), axis=2).max(1) / (CELL * 0.8)), 1, 1200).astype(int)
        for k in np.unique(n):
            i, j = np.meshgrid(np.arange(k + 1), np.arange(k + 1))
            m = i + j <= k
            w = np.stack([i[m], j[m], k - i[m] - j[m]], 1) / k
            some = t[n == k]
            for s in range(0, len(some), max(1, 1500000 // len(w))):
                yield np.einsum("pk,tkc->tpc", w, some[s:s + max(1, 1500000 // len(w))]).reshape(-1, 3)


class Strip:
    """The walls of one plant unfolded: u runs along the first wall and on round the corner."""

    def __init__(self, plant: dict) -> None:
        house, names = plant["house"], plant["walls"]
        tris = triangles(house)
        planes = plant.get("planes", {})
        main, u, reach = names[0], plant["root"], plant["wide"]
        lo, hi, low, high = u - reach[0] - 0.4, u + reach[1] + 0.4, plant["ground"] - 0.3, plant["high"] + 0.5
        self.lo, self.low = lo, low
        first = Side(house, main, tris, planes.get(main), lo, hi, low, high)
        self.sides, self.corner, self.turn = [first], None, 0
        self.far, self.shut = first.far - first.plane, first.shut.copy()
        if len(names) > 1:
            self.turn = 1 if ORDER[(ORDER.index(main) + 1) % 4] == names[1] else -1
            probe = Side(house, names[1], tris, planes.get(names[1]), -1.0, 1.0, 0.9, 2.0)
            # both walls meet where the first one reaches the plane of the second
            self.corner = probe.plane * self.turn
            shift = first.plane * self.turn + self.corner           # what to take off u to get along the second wall
            second = Side(house, names[1], tris, probe.plane, lo - shift, hi - shift, low, high)
            self.sides.append(second)
            self.shift = shift
            beyond = self.beyond(lo + (np.arange(first.shape[1]) + 0.5) * CELL)
            self.far = np.where(beyond[None], second.far - second.plane, self.far)
            self.shut = np.where(beyond[None], second.shut, self.shut)
        self.shape = self.far.shape
        v = low + (np.arange(self.shape[0]) + 0.5) * CELL
        most = np.where(v < 0.35, 0.45, STANDS_OUT)[:, None]         # the plinth steps out
        blocked = (self.far > most) | (self.far < -0.13) | self.shut
        self.room = ndimage.distance_transform_edt(~blocked) * CELL
        flat = np.clip(self.far, -0.13, 0.45)
        self.skin = ndimage.gaussian_filter(flat, 0.010 / CELL)
        self.bed = ndimage.gaussian_filter(ndimage.maximum_filter(flat, int(0.05 / CELL) | 1), 0.02 / CELL)
        self.brow = ndimage.gaussian_filter(ndimage.maximum_filter(flat, int(0.12 / CELL) | 1), 0.06 / CELL)

    def beyond(self, u):
        return np.zeros(np.shape(u), bool) if self.corner is None else (np.asarray(u) - self.corner) * self.turn > 0

    def look(self, field: np.ndarray, p: np.ndarray, order: int = 1) -> np.ndarray:
        flat = np.atleast_2d(p)
        at = [(flat[..., 1] - self.low) / CELL - 0.5, (flat[..., 0] - self.lo) / CELL - 0.5]
        out = ndimage.map_coordinates(field if field.dtype == np.float64 else field.astype(np.float64), at, order=order, mode="nearest")
        return out if p.ndim > 1 else out[0]

    def axes(self, u: np.ndarray) -> tuple[np.ndarray, np.ndarray]:
        """Along the wall and out of it, at u; round a corner the two walls' directions run into each other."""
        a, n = self.sides[0].along, self.sides[0].out
        if self.corner is None:
            return np.broadcast_to(a, (*np.shape(u), 3)), np.broadcast_to(n, (*np.shape(u), 3))
        t = smooth(-0.09, 0.09, (np.asarray(u) - self.corner) * self.turn)[..., None]
        return unit(a * (1 - t) + self.sides[1].along * t), unit(n * (1 - t) + self.sides[1].out * t)

    def place(self, p: np.ndarray) -> np.ndarray:
        """(u, v, how far out of the wall's plane) as a point of the house."""
        s = self.sides[0]
        u, v, d = p[..., 0:1], p[..., 1:2], p[..., 2:3]
        if self.corner is None:
            return s.along * u + UP * v + s.out * (s.plane + d)
        q = self.sides[1]
        over = self.beyond(p[..., 0])[..., None]
        _, n = self.axes(p[..., 0])
        on = np.where(over, q.along * (u - self.shift) + q.out * q.plane, s.along * u + s.out * s.plane)
        return on + UP * v + n * d

    def lay(self, x: np.ndarray, u: np.ndarray) -> np.ndarray:
        """Points of the house back on the strip of the wall that is at u: (u, v, d)."""
        s = self.sides[0]
        own = np.stack([x @ s.along, x[..., 1], x @ s.out - s.plane], -1)
        if self.corner is None:
            return own
        q = self.sides[1]
        other = np.stack([x @ q.along + self.shift, x[..., 1], x @ q.out - q.plane], -1)
        return np.where(np.broadcast_to(self.beyond(u)[..., None], own.shape), other, own)


def climb(strip: Strip, plant: dict, rng: np.random.Generator) -> tuple[list, list]:
    """The old stems: up from the ground, apart from each other, round what is in the way. Some never got far."""
    many, roots = plant["stems"], plant.get("roots", 3)
    left, right = plant["wide"]
    ground, tall = plant["ground"], plant["high"] - plant["ground"]
    pos, parent = [np.array([plant["root"], ground - 0.10])], [-1]
    foot = [0]
    for k in range(1, roots):                                        # further trunks beside the first; under the ground they are one plant
        pos.append(np.array([plant["root"] + (k // 2 + k % 2) * (1 if k % 2 else -1) * rng.uniform(0.09, 0.17), ground - 0.10]))
        parent.append(0)
        foot.append(k)
    for k in range(many):
        at = foot[k % roots]
        if k >= roots:                                               # the later ones leave an older one on its way
            low = [i for i, p in enumerate(pos) if ground + 0.05 < p[1] < ground + (0.10 + 0.55 * rng.random() ** 2) * tall]
            at = low[rng.integers(len(low))]
        share = ((k * 0.618) % 1.0) + rng.normal() * 0.08
        goal = plant["root"] - left * 0.80 + (left + right) * 0.80 * share
        top = ground + tall * (rng.uniform(0.70, 0.98) if rng.random() < 0.75 else rng.uniform(0.35, 0.7))
        p, lean = pos[at].copy(), rng.normal() * 0.4
        while p[1] < top:
            want = math.atan2(goal - p[0], max(top - p[1], 0.45) * 0.9)
            lean += 0.22 * (want - lean) + rng.normal() * 0.20
            for turn in (0, 0.25, -0.25, 0.5, -0.5, 0.8, -0.8, 1.15, -1.15, 1.5, -1.5):
                a = lean + turn * (1 if want >= 0 else -1)
                q = p + STEP * np.array([math.sin(a), math.cos(a)])
                if abs(a) < 1.75 and (q[1] < ground + 0.05 or strip.look(strip.room, q + 0.03 * np.array([math.sin(a), math.cos(a)])) > 0.035):
                    break
            else:
                break
            lean = a
            pos.append(q)
            parent.append(at)
            at, p = len(pos) - 1, q
    return pos, parent


def spread(strip: Strip, plant: dict, pos: list, parent: list, rng: np.random.Generator) -> tuple[np.ndarray, np.ndarray]:
    """Younger stems from the old ones into the free wall around them, and a few long runners beyond."""
    ground, high = plant["ground"], plant["high"]
    left, right = plant["wide"]
    old = cKDTree(np.array(pos))
    size = (left + right) * (high - ground)
    room = rng.uniform([plant["root"] - left, ground + 0.05], [plant["root"] + right, high], (int(size * 900), 2))
    noise = ndimage.gaussian_filter(rng.normal(size=strip.shape), 0.30 / CELL) * 0.30
    noise += 0.75 * ndimage.gaussian_filter(rng.normal(size=strip.shape), 0.10 / CELL) * 0.10
    noise /= noise.std()
    n = strip.look(noise, room)
    rise = smooth(ground + plant["bare"] * 0.4, ground + plant["bare"] + 0.7, room[:, 1])
    fade = 1.0 - 0.6 * smooth(high - 0.35, high, room[:, 1])
    reach = (0.04 + (plant["reach"] - 0.04) * rise) * fade * np.clip(0.75 + 0.75 * n, 0.06, 2.2)
    keep = (strip.look(strip.room, room) > 0.03) & (old.query(room)[0] < reach)
    room = room[keep]
    cells = np.unique((room / 0.030).astype(int), axis=0, return_index=True)[1]
    room = room[np.sort(cells)]
    d, near = old.query(room)
    full, far_reach = 0.045, 0.40
    alive = d > full
    head = [np.array([0.0, 1.0])] + [unit(np.array(pos[i]) - np.array(pos[parent[i]])) for i in range(1, len(pos))]
    while len(pos) < 12000:
        on = alive & (d < far_reach)
        if not on.any():
            break
        ends, inv = np.unique(near[on], return_inverse=True)
        want = np.zeros((len(ends), 2))
        np.add.at(want, inv, unit(room[on] - np.array(pos)[near[on]]))
        way = unit(unit(want) + 0.45 * np.array(head)[ends] + np.array([0.0, 0.30]) + rng.normal(size=want.shape) * 0.24)
        at = np.array(pos)[ends] + way * STEP
        ok = strip.look(strip.room, at) > 0.012
        first = len(pos)
        pos.extend(at[ok])
        head.extend(way[ok])
        parent.extend(int(e) for e in ends[ok])
        blocked = np.zeros(len(room), bool)
        blocked[np.nonzero(on)[0]] = ~ok[inv]
        closer = np.zeros(len(room), bool)
        if ok.any():
            m = np.linalg.norm(room[:, None] - at[ok][None], axis=2)
            i, best = m.argmin(1), m.min(1)
            closer = best < d
            near[closer], d[closer] = first + i[closer], best[closer]
        alive &= (d > full) & ~blocked & ~(~closer & on & (rng.random(len(room)) < 0.3))
    upper = [i for i, p in enumerate(pos) if p[1] > ground + plant["bare"] * 0.6]
    for _ in range(int(plant.get("runners", 5) * size)):
        at = upper[rng.integers(len(upper))]
        lean = rng.normal() * 1.1
        for _ in range(rng.integers(8, 32)):
            lean = lean * 0.96 + rng.normal() * 0.22
            q = pos[at] + STEP * np.array([math.sin(lean), math.cos(lean)])
            if strip.look(strip.room, q) < 0.02 or q[1] > high + 0.3:
                break
            pos.append(q)
            parent.append(at)
            at = len(pos) - 1
    return np.array(pos), np.array(parent)


class Mesh:
    def __init__(self) -> None:
        self.pos, self.nor, self.tan, self.uv, self.col, self.mirrored = [], [], [], [], [], []
        self.tri = [[], [], [], []]
        self.n = 0

    def add(self, pos, nor, tan, uv, col, faces: np.ndarray, levels: tuple, mirrored: np.ndarray | None = None) -> None:
        """pos and the like (n, 3 ...), faces (m, 3) into them, for these levels of detail; mirrored: whose picture runs the other way."""
        flat = pos.reshape(-1, 3)
        count = len(flat)
        self.pos.append(flat)
        for store, a, w in ((self.nor, nor, 3), (self.tan, tan, 3), (self.uv, uv, 2), (self.col, col, 3)):
            store.append(np.broadcast_to(a, (*pos.shape[:-1], w)).reshape(-1, w))
        self.mirrored.append(np.zeros(count, bool) if mirrored is None else np.repeat(mirrored, count // len(mirrored)))
        for k in levels:
            self.tri[k].append(faces.reshape(-1, 3) + self.n)
        self.n += count


def simplify(line: np.ndarray, off: float) -> np.ndarray:
    """Which points of a line are needed so that it strays no further than `off` (Douglas and Peucker)."""
    keep, todo = {0, len(line) - 1}, [(0, len(line) - 1)]
    while todo:
        a, b = todo.pop()
        if b - a < 2:
            continue
        d = line[b] - line[a]
        t = np.clip((line[a + 1:b] - line[a]) @ d / (d @ d + 1e-12), 0, 1)
        far = np.linalg.norm(line[a + 1:b] - line[a] - t[:, None] * d, axis=1)
        k = int(far.argmax())
        if far[k] > off:
            keep.add(a + 1 + k)
            todo += [(a, a + 1 + k), (a + 1 + k, b)]
    return np.array(sorted(keep))


def wood(mesh: Mesh, line: np.ndarray, out: np.ndarray, r: np.ndarray, sides: int, levels: tuple, tone: np.ndarray, start: float) -> None:
    """A stem: an open half pipe of bark that lies on the wall, or for thin ones a band with the picture of a shoot."""
    way = unit(np.gradient(line, axis=0))
    across = unit(np.cross(way, out))
    lift = np.cross(across, way)
    far = start + np.r_[0.0, np.cumsum(np.linalg.norm(np.diff(line, axis=0), axis=1))]
    size = ivy_leaves.SIZE
    if sides:
        a = np.linspace(-2.05, 2.05, sides)
        x0, x1 = ivy_leaves.BARK[0] + 3, ivy_leaves.BARK[1] - 3
        u = (x0 + (x1 - x0) * (np.arange(sides) / (sides - 1))) / size
        nor = across[:, None] * np.sin(a)[None, :, None] + lift[:, None] * np.cos(a)[None, :, None]
        pos = line[:, None] + nor * r[:, None, None]
        tan = np.broadcast_to(across[:, None] * np.cos(a)[None, :, None] - lift[:, None] * np.sin(a)[None, :, None], pos.shape)
        repeat = 0.9
    else:
        x0, x1 = ivy_leaves.SHOOT
        wide = r / 0.30
        s = np.array([-1.0, 1.0])
        u = np.array([x0 + 1, x1 - 1]) / size
        pos = line[:, None] + across[:, None] * (s[None, :] * wide[:, None])[..., None]
        nor = unit(lift[:, None] + across[:, None] * s[None, :, None] * 0.5)
        tan = np.broadcast_to(across[:, None], pos.shape)
        sides, repeat = 2, 0.55
    n = len(line)
    uv = np.stack(np.broadcast_arrays(u[None], -(far / repeat)[:, None]), -1)
    col = np.stack(np.broadcast_arrays(tone[:, None], 0.5, np.zeros((n, sides))), -1)
    i = np.arange(n - 1)[:, None] * sides + np.arange(sides - 1)[None]
    faces = np.stack([i, i + sides, i + 1, i + 1, i + sides, i + sides + 1], -1)
    mesh.add(pos, nor, tan, uv, col, faces, levels)


HULL = np.array([[0.0, -0.37], [0.66, -0.36], [0.76, 0.54], [0.0, 1.05], [-0.76, 0.54], [-0.66, -0.36]])
HULL_FACES = np.array([[0, 2, 1], [0, 3, 2], [0, 4, 3], [0, 5, 4]])          # clockwise from the front, as the engine wants it: else it turns the normals into the wall
SHEET = np.array([[-0.72, -0.37], [0.72, -0.37], [0.72, 1.02], [-0.72, 1.02]])
SHEET_FACES = np.array([[0, 2, 1], [0, 3, 2]])
CARD = np.array([[-0.5, -0.5], [0.0, -0.5], [0.5, -0.5], [-0.5, 0.5], [0.0, 0.5], [0.5, 0.5]])
CARD_FACES = np.array([[0, 4, 1], [0, 3, 4], [1, 5, 2], [1, 4, 5]])


def cell_uv(kind: np.ndarray, x: np.ndarray, y: np.ndarray) -> np.ndarray:
    """Where a leaf's own (x across, y towards its point) lies in the atlas. `kind`: names of the leaves."""
    box = np.array([CELLS[k] for k in kind], float)
    u = box[:, 0:1] + box[:, 2:3] * np.clip(0.5 + x * LONG / WIDE, 0.004, 0.996)
    v = box[:, 1:2] + box[:, 3:4] * (1.0 - np.clip(FOOT + y * LONG, 0.004, 0.996))
    return np.stack([u, v], -1) / ivy_leaves.SIZE


def leaves(strip: Strip, plant: dict, pos: np.ndarray, r: np.ndarray, runs: list, lines: list, rng: np.random.Generator) -> dict:
    """Where the leaves sit and how they hang."""
    ground = plant["ground"]
    patch = ndimage.gaussian_filter(rng.normal(size=strip.shape), 0.22 / CELL)
    patch /= patch.std()
    foot, way, left, tip = [], [], [], []
    for run, (line, _) in zip(runs, lines):
        own = r[run]
        long = np.r_[0.0, np.cumsum(np.linalg.norm(np.diff(line, axis=0), axis=1))]
        if len(run) < 2:
            continue
        s, side = rng.uniform(0.0, 0.02), rng.choice([-1.0, 1.0])
        while s < long[-1]:
            i = min(np.searchsorted(long, s, "right"), len(long) - 1)
            t = (s - long[i - 1]) / max(long[i] - long[i - 1], 1e-6)
            if own[i] < WOOD_R * 1.25:
                foot.append(line[i - 1] + (line[i] - line[i - 1]) * t)
                way.append(unit(line[i] - line[i - 1]))
                left.append(side)
                tip.append(long[-1] - s)
            side = -side
            s += rng.uniform(0.6, 1.4) / plant["leaves"]
    foot, way, side, tip = np.array(foot), np.array(way), np.array(left), np.array(tip)
    n = len(foot)
    share = smooth(ground + plant["bare"] - 0.35, ground + plant["bare"] + 0.75, foot[:, 1] + 0.22 * strip.look(patch, foot)) * plant["living"]
    share = np.maximum(share * np.clip(1.15 + 0.55 * strip.look(patch, foot), 0.12, 1.0), 0.02)
    keep = rng.random(n) < share
    foot, way, side, tip = foot[keep], way[keep], side[keep], tip[keep]
    n = len(foot)
    young = tip < 0.07
    size = np.where(young, rng.uniform(0.026, 0.044, n) + tip * 0.2, rng.lognormal(math.log(0.062), 0.20, n).clip(0.038, 0.092))
    kind = np.where(young, rng.choice(YOUNG, n), rng.choice(OLD, n, p=OLD_SHARE))
    size = size * plant.get("size", 1.0)
    dead = rng.random(n) < plant.get("withered", 0.03)
    kind = np.where(dead, rng.choice(DEAD, n), kind)
    # the stalk: aside from the stem and a little up
    across = np.stack([way[:, 1], -way[:, 0]], 1) * side[:, None]
    stalk = across * 0.8 + np.array([0.0, 0.25]) + rng.normal(size=(n, 2)) * 0.35
    at = foot + unit(stalk) * (rng.uniform(0.010, 0.045, n) * np.where(young, 0.4, 1.0))[:, None]
    # where many hang close together they lie over each other in layers
    crowd = np.array([len(x) for x in cKDTree(at).query_ball_point(at, 0.07)], float) if n else np.zeros(0)
    layer = rng.random(n) ** 0.7 * np.clip(crowd / 26.0, 0.10, 1.0) * plant.get("thick", 0.10)
    deep = strip.look(strip.bed, at) + 0.010 + layer
    phi = rng.normal(size=n) * 0.55 + side * across[:, 0] * side * 0.35
    hang = np.stack([np.sin(phi), -np.cos(phi)], 1)
    hang = np.where(young[:, None], unit(way + across * 0.5 + np.array([0.0, -0.2])), hang)
    return {"at": at, "deep": deep, "hang": hang, "size": size, "kind": kind, "layer": layer, "young": young, "crowd": crowd, "dead": dead}


def hang(strip: Strip, it: dict, rng: np.random.Generator) -> dict:
    """The blades as points of the house, clear of the stones behind them and of every opening."""
    n = len(it["at"])
    along, out = strip.axes(it["at"][:, 0])
    face = unit(out + UP * rng.uniform(0.10, 0.75, n)[:, None] + along * (rng.normal(size=n) * 0.32)[:, None])
    mid = along * it["hang"][:, 0:1] + UP * it["hang"][:, 1:2]
    mid = unit(mid - face * (mid * face).sum(1, keepdims=True))
    wide = np.cross(mid, face)
    fold, droop = rng.uniform(0.02, 0.30, n), rng.uniform(0.00, 0.22, n)
    centre = strip.place(np.c_[it["at"], it["deep"]])
    x, y = HULL[:, 0], HULL[:, 1]
    z = fold[:, None] * np.abs(x)[None] - droop[:, None] * np.clip(y, 0, None)[None] ** 2
    pts = centre[:, None] + it["size"][:, None, None] * (wide[:, None] * x[None, :, None] + mid[:, None] * y[None, :, None] + face[:, None] * z[..., None])
    probe = np.concatenate([pts, centre[:, None], pts[:, [2, 4]] * 0.5 + centre[:, None] * 0.5, (pts[:, 1:2] + pts[:, 2:3]) / 2, (pts[:, 4:5] + pts[:, 5:6]) / 2, (pts[:, 2:3] + pts[:, 3:4]) / 2, (pts[:, 3:4] + pts[:, 4:5]) / 2], 1)
    on = strip.lay(probe, np.broadcast_to(it["at"][:, 0:1], probe.shape[:2]))
    behind = (strip.look(strip.skin, on[..., :2]) + 0.004 - on[..., 2]).max(1)
    push = np.clip(behind, 0, None)
    ok = (push < 0.10) & (strip.look(strip.shut, on[..., :2]).max(1) < 0.01) & (strip.look(strip.room, on[..., :2]).min(1) > 0.0) & (on[..., 1].min(1) > -0.35)
    pts = pts + (out * push[:, None])[:, None]
    # shade: what hangs before a leaf takes its light
    deep = it["deep"] + push
    tree = cKDTree(it["at"][ok])
    order = np.nonzero(ok)[0]
    cover = np.zeros(n)
    for j, near in zip(order, tree.query_ball_point(it["at"][ok], 0.055)):
        cover[j] = (deep[order[near]] > deep[j] + 0.012).sum()
    return {"pts": pts, "ok": ok, "face": face, "wide": wide, "mid": mid, "fold": fold, "deep": deep, "cover": cover}


def cards(strip: Strip, plant: dict, it: dict, hung: dict, apart: float, size: float, rng: np.random.Generator) -> dict | None:
    """Sprigs that stand for the leaves from afar."""
    ok = hung["ok"]
    at, deep = it["at"][ok], hung["deep"][ok]
    if not len(at):
        return None
    tree = cKDTree(at)
    order, taken, spots = rng.permutation(len(at)), np.zeros(len(at), bool), []
    for i in order:
        if taken[i]:
            continue
        near = tree.query_ball_point(at[i], apart)
        taken[near] = True
        wide = tree.query_ball_point(at[i], size * 0.45)
        # leaves in the card's reach against what a full one has
        full = (it["size"][ok][wide] ** 2).sum() / (size ** 2 * 0.60)
        spots.append((at[wide].mean(0) * 0.6 + at[i] * 0.4, np.percentile(deep[wide], 70), full, hung["cover"][ok][wide].mean(), it["dead"][ok][wide].mean()))
    p = np.array([s[0] for s in spots])
    d, full, cover = (np.array([s[k] for s in spots]) for k in (1, 2, 3))
    n = len(p)
    big = size * np.clip(0.20 + 0.64 * np.sqrt(full), 0.26, 0.88)
    kind = np.where(full > 0.55, rng.choice(["sprig_a", "sprig_b", "sprig_c"], n), "sprig_thin")
    along, out = strip.axes(p[:, 0])
    turn = rng.normal(size=n) * 0.35
    along2 = along * np.cos(turn)[:, None] + UP * np.sin(turn)[:, None]
    face = unit(out + UP * rng.uniform(0.0, 0.25, n)[:, None] + along * (rng.normal(size=n) * 0.12)[:, None])
    wide = unit(along2 - face * (along2 * face).sum(1, keepdims=True))
    mid = np.cross(face, wide)
    good = np.zeros(n, bool)
    pts = np.zeros((n, 6, 3))
    for shrink in (1.0, 0.72, 0.5):
        now = big * shrink
        centre = strip.place(np.c_[p, np.maximum(d, strip.look(strip.bed, p) + 0.02)])
        bow = -0.10 * np.abs(CARD[:, 0]) * 2
        q = centre[:, None] + now[:, None, None] * (wide[:, None] * CARD[None, :, 0:1] + mid[:, None] * CARD[None, :, 1:2] + face[:, None] * bow[None, :, None])
        probe = np.concatenate([q * 0.86 + centre[:, None] * 0.14, centre[:, None]], 1)
        on = strip.lay(probe, np.broadcast_to(p[:, 0:1], probe.shape[:2]))
        behind = np.clip((strip.look(strip.skin, on[..., :2]) + 0.006 - on[..., 2]).max(1), 0, 0.12)
        fits = (strip.look(strip.shut, on[..., :2]).max(1) < 0.01) & ~good
        pts[fits] = (q + (out * behind[:, None])[:, None])[fits]
        good |= fits
    return {"pts": pts[good], "face": face[good], "wide": wide[good], "kind": kind[good], "cover": cover[good], "flip": (rng.random(n) < 0.5)[good]}


def grow(plant: dict) -> dict:
    rng = np.random.default_rng(plant["seed"])
    ground = author_dressing.ground_h
    base = ground(*author_dressing.to_world(plant["house"], 0.0, 0.0))
    side = Side.__new__(Side)
    along, out = (np.array(x, float) for x in SIDES[plant["walls"][0]])
    del side
    tris = triangles(plant["house"])
    probe = Side(plant["house"], plant["walls"][0], tris, plant.get("planes", {}).get(plant["walls"][0]), plant["root"] - 0.2, plant["root"] + 0.2, 0.0, 0.5)
    spot = along * plant["root"] + out * (probe.plane + 0.14)
    plant["ground"] = ground(*author_dressing.to_world(plant["house"], spot[0], spot[2])) - base
    strip = Strip(plant)
    pos, parent = climb(strip, plant, rng)
    old = len(pos)
    pos, parent = spread(strip, plant, pos, parent, rng)
    r = np.minimum(radii(parent, TIP_R, POWER), plant.get("trunk", 0.030))
    runs = chains(parent, r)
    mesh = Mesh()
    lines = []
    for run in runs:                                                 # smooth, and never through what is shut
        line = pos[run]
        soft = line.copy()
        for _ in range(3 if r[run[len(run) // 2]] > WOOD_R else 1):
            soft[1:-1] = (soft[:-2] + 2 * soft[1:-1] + soft[2:]) / 4
        bad = strip.look(strip.room, soft) < 0.01
        lines.append((np.where(bad[:, None], line, soft), run))
    for (line, run) in lines:
        own = r[run].copy()
        if len(run) > 2 and pos[run[0]][1] > plant["ground"]:
            own[0] = own[1]
        thick = own.max() > WOOD_R
        deep = np.where(own > WOOD_R, strip.look(strip.bed, line), strip.look(strip.skin, line)) + own * 0.75 + (0.001 if thick else 0.004)
        if len(run) > 4:
            deep = np.maximum(ndimage.gaussian_filter1d(deep, 1.2, mode="nearest"), strip.look(strip.skin, line) + own * 0.5)
        x = strip.place(np.c_[line, deep])
        _, n = strip.axes(line[:, 0])
        shade = np.full(len(line), 0.85)
        start = rng.uniform(0, 1)
        if thick:
            keep = simplify(x, 0.004)
            wood(mesh, x[keep], n[keep], own[keep], 6, (0,), shade[keep], start)
            keep = simplify(x, 0.012)
            wood(mesh, x[keep], n[keep], own[keep], 4, (1,), shade[keep], start)
            if own.max() > 0.007:
                keep = simplify(x, 0.03)
                wood(mesh, x[keep], n[keep], np.maximum(own[keep], 0.008), 3, (2,), shade[keep], start)
            if own.max() > 0.013:
                keep = simplify(x, 0.08)
                wood(mesh, x[keep], n[keep], np.maximum(own[keep], 0.012), 3, (3,), shade[keep], start)
        elif len(run) > 1:
            keep = simplify(x, 0.006)
            wood(mesh, x[keep], n[keep], own[keep], 0, (0,), shade[keep], start)
            if len(run) > 7:
                keep = simplify(x, 0.018)
                wood(mesh, x[keep], n[keep], np.maximum(own[keep], 0.0024), 0, (1,), shade[keep], start)
    it = leaves(strip, plant, pos, r, runs, lines, rng)
    hung = hang(strip, it, rng)
    ok = np.nonzero(hung["ok"])[0]
    tone = np.exp(-0.34 * hung["cover"]).clip(0.16, 1.0) * rng.uniform(0.86, 1.14, len(it["at"]))
    number = rng.random(len(it["at"]))
    for front in (True, False):
        some = ok[(hung["cover"][ok] < 2.0) == front]
        if not len(some):
            continue
        shape, faces = (HULL, HULL_FACES) if front else (SHEET, SHEET_FACES)
        if front:
            pts = hung["pts"][some]
            bend = -np.sign(shape[:, 0])[None] * hung["fold"][some, None] * 1.4
            nor = unit(hung["face"][some, None] + hung["wide"][some, None] * bend[..., None] + hung["mid"][some, None] * (0.18 * shape[:, 1])[None, :, None])
        else:
            c = hung["pts"][some, 0] - hung["mid"][some] * (it["size"][some] * HULL[0, 1])[:, None]
            pts = c[:, None] + it["size"][some, None, None] * (hung["wide"][some, None] * shape[None, :, 0:1] + hung["mid"][some, None] * shape[None, :, 1:2])
            nor = np.broadcast_to(hung["face"][some, None], pts.shape)
        uv = cell_uv(it["kind"][some], np.broadcast_to(shape[:, 0], pts.shape[:2]), np.broadcast_to(shape[:, 1], pts.shape[:2]))
        col = np.stack(np.broadcast_arrays(tone[some, None], number[some, None], np.clip(0.25 + 0.75 * shape[:, 1], 0.1, 1.0)[None] * np.clip(it["layer"][some, None] / 0.06, 0.2, 1.0)), -1)
        idx = np.arange(len(some))[:, None, None] * len(shape) + faces[None]
        mesh.add(pts, nor, np.broadcast_to(hung["wide"][some, None], pts.shape), uv, col, idx, (0,))
    for level, (apart, size) in ((1, (0.105, 0.25)), (2, (0.19, 0.41)), (3, (0.34, 0.69))):
        c = cards(strip, plant, it, hung, apart, size, rng)
        if c is None or not len(c["pts"]):
            continue
        n = len(c["pts"])
        x = np.where(c["flip"][:, None], -CARD[None, :, 0], CARD[None, :, 0])
        box = np.array([CELLS[k] for k in c["kind"]], float)
        uv = np.stack([box[:, 0:1] + box[:, 2:3] * (0.5 + x * 0.99), box[:, 1:2] + box[:, 3:4] * (0.5 - CARD[None, :, 1] * 0.99)], -1) / ivy_leaves.SIZE
        nor = unit(c["face"][:, None] + c["wide"][:, None] * (CARD[:, 0] * 0.9)[None, :, None] + UP * (CARD[:, 1] * 0.5)[None, :, None])
        lit = 0.97 * np.exp(-0.03 * c["cover"]).clip(0.45, 1.0) * rng.uniform(0.9, 1.1, n)
        col = np.stack(np.broadcast_arrays(lit[:, None], rng.random(n)[:, None], np.full((n, 6), 0.35)), -1)
        tan = np.where(c["flip"][:, None], -c["wide"], c["wide"])
        mesh.add(c["pts"], nor, np.broadcast_to(tan[:, None], c["pts"].shape), uv, col, np.arange(n)[:, None, None] * 6 + CARD_FACES[None], (level,), c["flip"])
    return {"mesh": mesh, "leaves": len(ok), "lost": int((~hung["ok"]).sum()), "wood": len(pos), "old": old, "strip": strip, "trunk": float(r.max())}


def write(name: str, mesh: Mesh) -> list[int]:
    pos, nor, tan, uv = (np.concatenate(a).astype("<f4") for a in (mesh.pos, mesh.nor, mesh.tan, mesh.uv))
    col = (np.concatenate(mesh.col).clip(0, 1) * 255 + 0.5).astype(np.uint8)
    nor = unit(nor).astype("<f4")
    tan = unit(tan - nor * (tan * nor).sum(1, keepdims=True)).astype("<f4")
    idx = [np.concatenate(t).astype("<i4") if t else np.zeros((0, 3), "<i4") for t in mesh.tri]
    head = json.dumps({"vertices": len(pos), "tris": [len(i) for i in idx], "lod_edge": LOD_EDGE}).encode()
    body = pos.tobytes() + nor.tobytes() + tan.tobytes() + uv.tobytes() + np.c_[col, np.where(np.concatenate(mesh.mirrored), 0, 255).astype(np.uint8)].tobytes() + b"".join(i.tobytes() for i in idx)
    OUT.mkdir(parents=True, exist_ok=True)
    (OUT / (name + ".bin")).write_bytes(struct.pack("<I", len(head)) + head + body)
    return [len(i) for i in idx]


def main() -> None:
    plants = json.loads(PLANTS.read_text(encoding="utf-8"))["plants"]
    for plant in plants:
        name = plant["id"]
        if len(sys.argv) > 1 and name not in sys.argv[1:]:
            continue
        plant.setdefault("seed", zlib.crc32(name.encode()))
        got = grow(plant)
        tris = write(name, got["mesh"])
        print("ivy %-18s %5d leaves (%d in the way), %5d pieces of wood, trunk %.0f mm, triangles %s" % (name, got["leaves"], got["lost"], got["wood"], got["trunk"] * 2000, tris), flush=True)


if __name__ == "__main__":
    main()
