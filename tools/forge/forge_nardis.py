"""The Nardis Waterfall (LORE-3): a granite spur with a bay on the west wall of the valley, and the water that slides down it.

    python tools/gd.py forge tools/forge/forge_nardis.py content_src/models/nardis.json [--ao=N]
    python tools/import/nardis_materials.py ; python tools/gd.py import

Writes assets/forged/world/nardis/nardis_cliff.glb, nardis_water.glb and nardis.json (where they stand, lip and foot, mist, the
polygon without far trees, the trees that stand on the spur). Deterministic: formulas and seeded noise, no source mesh. numpy only.

Frame of the model: x = s (to the right, north, seen from the village), y up, z = out (towards the village). The origin is the
pool at the foot; nardis.json holds its world position and yaw. The wall is a sheet of columns: every column has a point of the
edge, a direction out of the mountain and a section (metres out from the edge for every height); the flanks lead the edge back
into the slope and all lower borders end under the drawn ground (the 16 m cells of the backdrop ring, tools/world/build_terrain.gd).

Vertex colours of the rock, as src/world/backdrop_rock.gdshader reads them: R dark growth (wood on the flanks and the top; on the
wall wet streaks, open joints and the shade under overhangs), G snow (none), B bare rock (1). A = how much sky a point sees (the
shader does not read it). Of the water: R foam, G how far its edges break up; UV.x 0..1 across, UV.y metres of flow from the lip.
"""
from __future__ import annotations

import math
import sys
from pathlib import Path

import bpy
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree
from mathutils.kdtree import KDTree

sys.path.insert(0, str(Path(__file__).resolve().parent))
import forge_common as fc  # noqa: E402

OUT = fc.ROOT / "assets" / "forged" / "world" / "nardis"
HEIGHTS = fc.ROOT / "content_src" / "world" / "out" / "backdrop.r32"
FRONT_STEP = 0.7                     # columns and rows of the fine wall before it is thinned out
FLANK_STEP = 3.6
ROWS, TOP_ROWS = 220, 16
UNDER = 5.0                          # a lower border ends this far under the drawn ground
POOL_Y = 83.35                       # height of the water in the pool


# --------------------------------------------------------------------------------------------------------------- noise
def _hash(seed: int, *cells: np.ndarray) -> np.ndarray:
    """0..1 for whole-number cells, the same on every machine."""
    h = np.full(np.shape(cells[0]), seed * 2654435761 % 4294967296, dtype=np.uint64)
    for k, c in enumerate(cells):
        h = (h ^ (np.asarray(c).astype(np.int64).astype(np.uint64) * np.uint64((374761393, 668265263, 2147483629)[k]))) & np.uint64(0xFFFFFFFF)
        h = (h * np.uint64(1274126177)) & np.uint64(0xFFFFFFFF)
        h ^= h >> np.uint64(15)
    h = (h * np.uint64(2246822519)) & np.uint64(0xFFFFFFFF)
    h ^= h >> np.uint64(13)
    return h.astype(np.float64) / 4294967295.0


def value(seed: int, *p: np.ndarray) -> np.ndarray:
    """Smooth value noise in -1..1 over one to three coordinates (in cells)."""
    p = np.broadcast_arrays(*[np.asarray(q, dtype=np.float64) for q in p])
    cell = [np.floor(q) for q in p]
    f = [(q - c) for q, c in zip(p, cell)]
    f = [t * t * (3.0 - 2.0 * t) for t in f]
    out = np.zeros(p[0].shape)
    for corner in range(1 << len(p)):
        w = np.ones(p[0].shape)
        at = []
        for k in range(len(p)):
            hi = (corner >> k) & 1
            w = w * (f[k] if hi else 1.0 - f[k])
            at.append(cell[k] + hi)
        out += w * _hash(seed, *at)
    return out * 2.0 - 1.0


def fbm(seed: int, *p: np.ndarray, octaves: int = 3) -> np.ndarray:
    out, amp, total = 0.0, 1.0, 0.0
    for o in range(octaves):
        out = out + amp * value(seed + 31 * o, *[np.asarray(q) * 2.03 ** o + 5.7 * o for q in p])
        total += amp
        amp *= 0.5
    return out / total


def step(a: float, b: float, x: np.ndarray) -> np.ndarray:
    t = np.clip((np.asarray(x, dtype=np.float64) - a) / (b - a), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def table(points: list, x: np.ndarray) -> np.ndarray:
    """A curve through [x, y] points in any order of x, without overshoot (monotone cubic)."""
    pts = np.array(sorted([q[:2] for q in points]), dtype=np.float64)
    px, py = pts[:, 0], pts[:, 1]
    x = np.clip(np.asarray(x, dtype=np.float64), px[0], px[-1])
    d = np.diff(py) / np.diff(px)
    m = np.concatenate([[d[0]], np.where(d[:-1] * d[1:] > 0.0, 2.0 * d[:-1] * d[1:] / np.where(d[:-1] + d[1:] == 0.0, 1.0, d[:-1] + d[1:]), 0.0), [d[-1]]])
    i = np.clip(np.searchsorted(px, x, side="right") - 1, 0, len(px) - 2)
    h = px[i + 1] - px[i]
    t = (x - px[i]) / h
    return py[i] * (1 + 2 * t) * (1 - t) ** 2 + h * m[i] * t * (1 - t) ** 2 + py[i + 1] * t * t * (3 - 2 * t) + h * m[i + 1] * t * t * (t - 1)


# -------------------------------------------------------------------------------------------------------------- ground
class Ground:
    """The drawn ground of the near backdrop ring: 16 m cells, each split along the same diagonal."""

    def __init__(self) -> None:
        self.h = np.fromfile(HEIGHTS, dtype="<f4").reshape(513, 513)[::2, ::2].astype(np.float64)

    def at(self, x: np.ndarray, z: np.ndarray) -> np.ndarray:
        u, v = (np.asarray(x) + 2048.0) / 16.0, (np.asarray(z) + 2048.0) / 16.0
        i, j = np.floor(u).astype(int), np.floor(v).astype(int)
        fx, fz = u - i, v - j
        a, b, c, d = self.h[j, i], self.h[j, i + 1], self.h[j + 1, i], self.h[j + 1, i + 1]
        return np.where(fx + fz <= 1.0, a + (b - a) * fx + (c - a) * fz, d - (d - c) * (1.0 - fx) - (d - b) * (1.0 - fz))


# ---------------------------------------------------------------------------------------------------------------- rock
class Sheets:
    """Slabs between joints. Every panel stands a little in or out, is turned a little, and is peeled in sheets: above an arched
    edge the sheet still hangs, under it the rock is set back and comes out again on the way down."""

    def __init__(self, seed: int, first: float, last: float, wide: tuple, stand: float, turn: float, gap: tuple, peel: tuple, arch: tuple) -> None:
        rng = np.random.RandomState(seed)
        edges = [first]
        while edges[-1] < last:
            edges.append(edges[-1] + wide[0] + (wide[1] - wide[0]) * rng.rand() ** 1.6)
        self.edges = np.array(edges)
        n = len(edges) + 1
        self.stand = (rng.rand(n) * 2.0 - 1.0) * stand
        self.turn = (rng.rand(n) * 2.0 - 1.0) * turn
        self.open = np.where(rng.rand(n) < 0.30, 0.9 + 1.9 * rng.rand(n), 0.25)
        self.roofs = []
        for _ in range(n):
            y, rows = 214.0 - rng.rand() * gap[1], []
            while y > 60.0:
                rows.append((y, peel[0] + (peel[1] - peel[0]) * rng.rand(), arch[0] + (arch[1] - arch[0]) * rng.rand(), (rng.rand() - 0.5) * 3.0))
                y -= gap[0] + (gap[1] - gap[0]) * rng.rand()
            self.roofs.append(rows)

    def at(self, a: np.ndarray, y: np.ndarray) -> tuple[np.ndarray, np.ndarray, np.ndarray]:
        """(metres out, depth of the open joint, middle of the panel)."""
        k = np.clip(np.searchsorted(self.edges, a), 1, len(self.edges) - 1)
        lo, hi = self.edges[k - 1], self.edges[k]
        mid, x = (lo + hi) * 0.5, (a - lo) / (hi - lo) * 2.0 - 1.0
        out = self.stand[k] + self.turn[k] * (a - mid)
        for p in np.unique(k):
            m = k == p
            xm, ym = x[m], y[m]
            best = np.zeros(xm.shape)
            rows = self.roofs[p]
            for n, (top, peel, arch, lean) in enumerate(rows):
                edge = top + arch * (1.0 - xm ** 2) + lean * xm
                under = edge - rows[n + 1][0] if n + 1 < len(rows) else np.full(xm.shape, 25.0)
                t = (edge - ym) / np.maximum(under, 6.0)
                best = np.where(t >= 0.0, -peel * np.clip(1.0 - t, 0.0, 1.0) ** 1.3, best)
            out[m] += best
        near_lo, near_hi = a - lo, hi - a
        joint = np.maximum(self.open[k - 1] * np.exp(-(near_lo / 0.8) ** 2), self.open[k] * np.exp(-(near_hi / 0.8) ** 2))
        return out, joint, mid


class Cliff:
    def __init__(self, p: dict) -> None:
        self.p, self.seed = p, int(p["seed"])
        s = self.seed
        self.big = Sheets(s + 1, -420.0, 420.0, (16.0, 34.0), 1.0, 0.05, (22.0, 46.0), (1.6, 3.6), (5.0, 13.0))
        self.small = Sheets(s + 2, -420.0, 420.0, (4.5, 15.0), 0.7, 0.11, (12.0, 34.0), (0.5, 1.6), (0.8, 4.5))
        self.rim = np.array(p["rim"], dtype=np.float64)
        yaw = math.radians(p["yaw_deg"])
        self.origin = np.array(p["origin"], dtype=np.float64)
        self.out_dir = np.array([math.sin(yaw), math.cos(yaw)])
        self.side_dir = np.array([math.cos(yaw), -math.sin(yaw)])
        self.ground = Ground()
        self.lines = [np.array(q["path"], dtype=np.float64) for q in p["strands"]]
        self.thin = [np.array(q["path"], dtype=np.float64) for q in p["trickles"]]

    # -- places
    def world(self, s: np.ndarray, out: np.ndarray) -> tuple[np.ndarray, np.ndarray]:
        return (self.origin[0] + self.side_dir[0] * s + self.out_dir[0] * out, self.origin[2] + self.side_dir[1] * s + self.out_dir[1] * out)

    def ground_at(self, s: np.ndarray, out: np.ndarray) -> np.ndarray:
        return self.ground.at(*self.world(np.asarray(s), np.asarray(out)))

    # -- water lines on the wall
    @staticmethod
    def line(path: np.ndarray, y: np.ndarray) -> tuple[np.ndarray, np.ndarray]:
        return table(path[:, [0, 1]].tolist(), y), table(path[:, [0, 2]].tolist(), y)

    def channel(self, s: np.ndarray, y: np.ndarray, grow: float = 2.0) -> np.ndarray:
        """1 in the bed of a strand, 0 a few metres beside it."""
        best = np.zeros(np.shape(s))
        for path in self.lines:
            mid, half = self.line(path, y)
            low = 1.0 if path is self.lines[0] else step(path[-1, 0] - 3.0, path[-1, 0], y)      # the main strand's bed runs on into the pool
            on = low * (1.0 - step(path[0, 0] + 14.0, path[0, 0] + 22.0, y))
            best = np.maximum(best, on * np.exp(-(np.abs(s - mid) / (half + grow)) ** 4))
        return best

    # -- the wall
    def detail(self, a: np.ndarray, y: np.ndarray, calm: np.ndarray, wood: np.ndarray) -> tuple[np.ndarray, np.ndarray, np.ndarray]:
        """(metres out along the column's direction, depth of open joints, middle of the small panel)."""
        s = self.seed
        lean = 0.9 * fbm(s + 11, y / 13.0, a / 60.0) + 0.035 * (y - 140.0)
        out_b, joint_b, _ = self.big.at(a + 1.4 * lean, y)
        out_s, joint_s, mid = self.small.at(a + lean, y)
        joint = np.maximum(joint_b * 1.3, joint_s) * (0.35 + 0.65 * step(-0.35, 0.25, fbm(s + 12, a / 17.0, y / 23.0)))
        rough = 1.5 * fbm(s + 13, a / 21.0, y / 26.0) + 0.28 * fbm(s + 14, a / 2.3, y / 3.4, octaves=2)
        wall = out_b + out_s - joint + rough
        slope = 3.4 * fbm(s + 15, a / 34.0, y / 30.0) + 1.15 * out_b + 1.0 * out_s - 0.7 * joint + 0.5 * fbm(s + 16, a / 5.0, y / 6.0, octaves=2)
        return (wall * (1.0 - wood) + slope * wood) * (1.0 - 0.88 * calm), joint * (1.0 - calm) * (1.0 - 0.5 * wood), mid

    def section(self, s: np.ndarray, y: np.ndarray) -> np.ndarray:
        """Metres out from the edge, for the front: the bay in the middle, the buttresses beside it. The benches tilt and wander."""
        sd = self.seed
        mid = np.sin(np.pi * np.clip((y - 84.0) / 97.0, 0.0, 1.0)) ** 0.7
        y2 = y - mid * (0.10 * (s + 6.0) + 2.6 * value(sd + 21, s / 19.0) + 0.8 * value(sd + 22, s / 6.0) * (1.0 - self.channel(s, y, 5.0)))
        inner = 1.0 - np.maximum(step(-22.0, -35.0, s), step(20.0, 32.0, s))
        return table(self.p["bay"], y2) * inner + table(self.p["buttress"], y2) * (1.0 - inner)

    def edge_out(self, s: np.ndarray) -> np.ndarray:
        """Where the edge runs. The walls of the bay turn in steps from slab to slab, not in a curve."""
        k = np.clip(np.searchsorted(self.small.edges, s), 1, len(self.small.edges) - 1)
        mid = np.clip((self.small.edges[k - 1] + self.small.edges[k]) * 0.5, self.rim[0, 0], self.rim[-1, 0])
        soft = table(self.rim[:, [0, 1]].tolist(), s)
        return soft + 0.6 * (table(self.rim[:, [0, 1]].tolist(), mid) - soft) * step(7.0, 12.0, np.abs(s + 1.0))

    def front(self, s: np.ndarray, y: np.ndarray, fine: bool = True) -> np.ndarray:
        """Metres out (z) of the wall at (s, y), between the corners."""
        s, y = np.broadcast_arrays(np.asarray(s, dtype=np.float64), np.asarray(y, dtype=np.float64))
        out = self.edge_out(s) + self.section(s, y)
        calm = self.channel(s, y)
        out = out - 1.1 * calm + self.boss(s, y)
        if fine:
            out = out + self.detail(s, y, calm, np.zeros(s.shape))[0]
        return out

    def boss(self, s: np.ndarray, y: np.ndarray) -> np.ndarray:
        """The nose of rock that parts the two strands."""
        left, _ = self.line(self.lines[0], y)
        right, half = self.line(self.lines[1], y)
        width = np.maximum((right - left) * 0.5, 0.6)
        gap = step(2.0, 9.0, right - left) * step(94.0, 103.0, y) * (1.0 - step(172.0, 179.0, y))
        return 1.5 * gap * np.exp(-((s - (left + right) * 0.5) / (width * 0.62)) ** 2)

    # -- the whole sheet
    def columns(self) -> dict:
        """The edge from the end of the left flank round the front to the end of the right one."""
        p = self.p
        rim = p["rim"]
        s = np.arange(rim[0][0], rim[-1][0] + 0.01, FRONT_STEP)
        front = {"s": s, "out": self.edge_out(s), "y": table([[q[0], q[2]] for q in rim], s), "ns": np.zeros(len(s)), "no": np.ones(len(s)), "wood": np.zeros(len(s)), "slope": np.zeros(len(s))}
        parts = []
        for side, corner, flank, slope in ((-1.0, p["corner_left"], p["flank_left"], p["flank_slope_deg"][0]), (1.0, p["corner_right"], p["flank_right"], p["flank_slope_deg"][1])):
            end = 0 if side < 0 else -1
            r, turn = corner["radius"], math.radians(corner["turn_deg"])
            cs, co = s[end], front["out"][end] - r
            th = np.linspace(0.0, turn, 30)[1:]
            line_s, line_o = cs + side * r * np.sin(th), co + r * np.cos(th)
            back = np.array([[line_s[-1], line_o[-1], flank[0][2]]] + flank, dtype=np.float64)
            run = np.concatenate([[0.0], np.cumsum(np.hypot(np.diff(back[:, 0]), np.diff(back[:, 1])))])
            t = np.arange(FLANK_STEP * 0.5, run[-1], FLANK_STEP)
            fs, fo, fy = (table(np.stack([run, back[:, k]], 1).tolist(), t) for k in range(3))
            ts, to = np.gradient(fs), np.gradient(fo)
            ln = np.hypot(ts, to)
            fns, fno = -side * to / ln, side * ts / ln
            turn_in = step(0.0, 45.0, t)
            ns = np.concatenate([side * np.sin(th), side * math.sin(turn) * (1.0 - turn_in) + fns * turn_in])
            no = np.concatenate([np.cos(th), math.cos(turn) * (1.0 - turn_in) + fno * turn_in])
            ln = np.hypot(ns, no)
            y0 = front["y"][end]
            ys = np.concatenate([y0 + (flank[0][2] - y0) * th / turn, fy])
            wood = np.concatenate([0.5 * step(0.1, 1.0, th / turn), 0.5 + 0.5 * step(0.0, 20.0, t)])
            parts.append({"s": np.concatenate([line_s, fs]), "out": np.concatenate([line_o, fo]), "y": ys, "ns": ns / ln, "no": no / ln, "wood": wood, "slope": np.full(len(ys), slope)})
        left, right = parts
        c = {k: np.concatenate([left[k][::-1], front[k], right[k]]) for k in front}
        c["first"], c["count"] = len(left["s"]), len(s)
        # length along the sheet, for joints that run on round the corners
        ms, mo = c["s"] + 14.0 * c["ns"], c["out"] + 14.0 * c["no"]
        run = np.concatenate([[0.0], np.cumsum(np.hypot(np.diff(ms), np.diff(mo)))])
        a = run - run[c["first"]] + s[0]
        a[c["first"]:c["first"] + c["count"]] = s
        c["a"] = a
        blocks = np.array([_hash(self.seed + 41, np.floor(self.small.at(a, np.full(len(a), 190.0))[2] * 7.0))]).ravel()
        lip = step(4.0, 11.0, np.abs(c["s"] + 2.0)) + (np.abs(c["ns"]) > 0.01)
        c["y"] = c["y"] + np.clip(lip, 0.0, 1.0) * (2.2 * (blocks - 0.5) + 2.0 * fbm(self.seed + 42, a / 26.0) * (1.0 + c["wood"]))
        return c

    def macro(self, c: dict, y: np.ndarray) -> np.ndarray:
        """Metres out from the edge for every column (first axis) at heights y (columns x rows), without the detail."""
        s = np.repeat(np.clip(c["s"], self.rim[0, 0], self.rim[-1, 0])[:, None], y.shape[1], 1)
        first, n = c["first"], c["count"]
        s[:first] = self.rim[0, 0]
        s[first + n:] = self.rim[-1, 0]
        steep = self.section(s, y)
        cot = 1.0 / np.tan(np.radians(np.where(c["slope"] > 0.0, c["slope"], 45.0)))[:, None]
        drop = c["y"][:, None] - y
        crag = 7.0 * (1.0 - np.exp(-np.maximum(drop, 0.0) / 9.0))         # the edge itself stays a wall on the flank, too
        gentle = np.maximum(drop, 0.0) * cot - crag * 0.55 + np.minimum(drop, 0.0) * 0.3
        w = c["wood"][:, None]
        return steep * (1.0 - w) + gentle * w

    def crest_y(self, s: np.ndarray, out: np.ndarray) -> np.ndarray:
        """The land behind the edge: a gentle back with the bed of the stream in it."""
        back = table(self.p["crest"], out)
        bed = 11.0 * np.exp(-((s + 2.0) / 10.0) ** 2) * step(-150.0, -40.0, out)
        return back - bed + 1.6 * fbm(self.seed + 51, s / 24.0, out / 24.0)

    def build(self) -> dict:
        c = self.columns()
        n = len(c["s"])
        fine_y = np.repeat(np.linspace(0.0, 1.0, 700)[None, :], n, 0)
        fine_y = 50.0 + (c["y"][:, None] - 50.0) * fine_y                  # from deep below up to the edge
        off = self.macro(c, fine_y)
        ps, po = c["s"][:, None] + c["ns"][:, None] * off, c["out"][:, None] + c["no"][:, None] * off
        under = fine_y < self.ground_at(ps, po) - UNDER
        ys = np.zeros((n, ROWS))
        for i in range(n):
            low = np.nonzero(under[i])[0]
            k = int(low[-1]) if len(low) else 0
            col_y, col_o = fine_y[i, k:], off[i, k:]
            run = np.concatenate([[0.0], np.cumsum(np.hypot(np.diff(col_y), np.diff(col_o)))])
            ys[i] = np.interp(np.linspace(0.0, run[-1], ROWS), run, col_y)
        a = np.repeat(c["a"][:, None], ROWS, 1)
        wood = np.repeat(c["wood"][:, None], ROWS, 1)
        off = self.macro(c, ys)
        s0 = np.repeat(c["s"][:, None], ROWS, 1)
        front = np.zeros((n, ROWS))
        front[c["first"]:c["first"] + c["count"]] = 1.0
        calm = self.channel(s0, ys) * front
        bed = self.p["run"]                                                     # the stream's bed below the pool is worn smooth, too
        flow = c["out"][:, None] + c["no"][:, None] * off
        calm = np.maximum(calm, np.exp(-((s0 - table(bed, flow)) / 4.5) ** 4) * step(bed[0][0] - 4.0, bed[0][0], flow) * front)
        det, joint, _ = self.detail(a, ys, calm, wood)
        det += (self.boss(s0, ys) - 1.1 * calm) * front
        # fallen blocks where the wall meets the ground
        ground = self.ground_at(s0 + c["ns"][:, None] * off, c["out"][:, None] + c["no"][:, None] * off)
        foot = 1.0 - step(2.0, 15.0, ys - np.maximum(ground, 78.0))
        cell = _hash(self.seed + 61, np.floor(a / 3.1 + 0.6 * value(self.seed + 62, ys / 5.0)), np.floor(ys / 2.7 + 0.8 * value(self.seed + 63, a / 6.0)))
        det += foot * (1.0 - calm) * (1.0 - wood) * (2.6 * cell - 0.9)
        off = off + det * step(0.0, 0.03, np.linspace(1.0, 0.0, ROWS))[None, :] ** 0.5
        s = c["s"][:, None] + c["ns"][:, None] * off
        out = c["out"][:, None] + c["no"][:, None] * off
        # the top: from the edge inwards to the middle of the back
        q = np.linspace(0.0, 1.0, TOP_ROWS + 1)[1:] ** 1.7
        spine_s = np.where(front[:, 0] > 0.5, c["s"] * 0.55, np.sign(c["s"]) * -3.0)
        spine_o = np.where(front[:, 0] > 0.5, -72.0, np.minimum(c["out"] - 6.0, -40.0))
        ts = s[:, -1:] + (spine_s[:, None] - s[:, -1:]) * q
        to = out[:, -1:] + (spine_o[:, None] - out[:, -1:]) * q
        inward = np.hypot(ts - s[:, -1:], to - out[:, -1:])
        near = step(0.0, 16.0, inward)
        ty = ys[:, -1:] * (1.0 - near) + self.crest_y(ts, to) * near + 0.9 * np.sin(np.pi * np.clip(inward / 10.0, 0.0, 1.0))
        full = {"s": np.concatenate([s, ts], 1), "y": np.concatenate([ys, ty], 1), "out": np.concatenate([out, to], 1)}
        rows = full["s"].shape[1]
        pad = np.zeros((n, TOP_ROWS))
        full["a"] = np.repeat(c["a"][:, None], rows, 1)
        full["wood"] = np.repeat(c["wood"][:, None], rows, 1)
        full["joint"] = np.concatenate([joint, pad], 1)
        full["top"] = np.concatenate([np.zeros((n, ROWS)), step(1.0, 6.0, inward)], 1)
        full["columns"] = c
        return full


# ---------------------------------------------------------------------------------------------------------------- mesh
def to_blender(s: np.ndarray, y: np.ndarray, out: np.ndarray, floor: float) -> np.ndarray:
    return np.stack([np.ravel(s), -np.ravel(out), np.ravel(y) - floor], 1)


def grid_faces(n: int, m: int, flip: bool = False) -> np.ndarray:
    i, j = np.meshgrid(np.arange(n - 1), np.arange(m - 1), indexing="ij")
    k = (i * m + j).ravel()
    f = np.stack([k, k + m, k + m + 1, k + 1], 1)
    return f[:, ::-1] if flip else f


def make_object(name: str, verts: np.ndarray, faces: np.ndarray) -> bpy.types.Object:
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(verts.tolist(), [], faces.tolist())
    mesh.validate()
    mesh.update()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    return obj


def points_of(mesh: bpy.types.Mesh) -> tuple[np.ndarray, np.ndarray]:
    n = len(mesh.vertices)
    co, no = np.zeros(n * 3), np.zeros(n * 3)
    mesh.vertices.foreach_get("co", co)
    mesh.vertices.foreach_get("normal", no)
    return co.reshape(n, 3), no.reshape(n, 3)


def set_colours(mesh: bpy.types.Mesh, rgba: np.ndarray) -> None:
    layer = mesh.color_attributes.new("Color", "FLOAT_COLOR", "POINT")
    layer.data.foreach_set("color", np.clip(rgba, 0.0, 1.0).astype(np.float32).ravel())
    mesh.color_attributes.active_color = layer
    mesh.color_attributes.render_color_index = 0


def slot(name: str, colour: tuple[float, float, float], rough: float) -> bpy.types.Material:
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    mat.use_backface_culling = False
    node = mat.node_tree.nodes["Principled BSDF"]
    node.inputs["Base Color"].default_value = (*colour, 1.0)
    node.inputs["Roughness"].default_value = rough
    return mat


def export(path: Path) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.export_scene.gltf(
        filepath=str(path), export_format="GLB", export_yup=True, export_apply=True, export_materials="EXPORT", export_cameras=False, export_lights=False,
        export_extras=False, export_animations=False, export_vertex_color="ACTIVE", export_all_vertex_colors=False, export_active_vertex_color_when_no_material=True)


def sky_seen(tree: BVHTree, at: np.ndarray, normal: np.ndarray, rays: int) -> np.ndarray:
    """0..1: the share of the sky over a point (cosine weighted, near rock counts most)."""
    k = np.arange(rays) + 0.5
    r, phi = np.sqrt(k / rays), k * 2.399963
    lx, ly, lz = r * np.cos(phi), r * np.sin(phi), np.sqrt(1.0 - k / rays)
    out = np.zeros(len(at))
    for i in range(len(at)):
        n = Vector(normal[i])
        t = n.orthogonal().normalized()
        b = n.cross(t)
        o = Vector(at[i]) + n * 0.35
        seen = 0.0
        for q in range(rays):
            hit = tree.ray_cast(o, t * lx[q] + b * ly[q] + n * lz[q], 45.0)
            seen += 1.0 if hit[0] is None else (hit[3] / 45.0) ** 0.5
        out[i] = seen / rays
    return out


def rock(cliff: Cliff, rays: int) -> tuple[bpy.types.Object, dict]:
    p = cliff.p
    floor = float(cliff.origin[1])
    g = cliff.build()
    n, m = g["s"].shape
    verts = to_blender(g["s"], g["y"], g["out"], floor)
    obj = make_object("nardis_cliff", verts, grid_faces(n, m))
    mesh = obj.data
    mesh.materials.append(slot("nardis_rock", (0.2, 0.2, 0.19), 1.0))
    tree = BVHTree.FromPolygons([Vector(v) for v in verts.tolist()], grid_faces(n, m).tolist())
    find = KDTree(len(verts))
    for i, v in enumerate(verts.tolist()):
        find.insert(v, i)
    find.balance()
    # thin out: the flanks and the top far more than the bay
    keep = obj.vertex_groups.new(name="keep")
    ridge = np.clip(1.0 - g["wood"] * 0.9, 0.05, 1.0) * (1.0 - 0.75 * g["top"]) * np.where(g["y"] < 84.0, 0.4, 1.0)
    weight = np.round(np.ravel(ridge), 2)
    for w in np.unique(weight):
        keep.add(np.nonzero(weight == w)[0].tolist(), float(w), "REPLACE")
    thin = obj.modifiers.new("thin", "DECIMATE")
    thin.decimate_type = "COLLAPSE"
    thin.use_collapse_triangulate = True
    thin.ratio = p["rock_triangles"] / (2.0 * len(mesh.polygons))
    thin.vertex_group = "keep"
    thin.vertex_group_factor = 6.0
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    bpy.ops.object.modifier_apply(modifier="thin")
    obj.vertex_groups.clear()
    at, normal = points_of(mesh)
    near = np.array([find.find(v)[1] for v in at.tolist()])
    s, y, out = at[:, 0], at[:, 2] + floor, -at[:, 1]
    sky = sky_seen(tree, at, normal, rays)
    rgba = paint(cliff, s, y, out, normal, sky, {k: np.ravel(g[k])[near] for k in ("a", "wood", "joint", "top")})
    set_colours(mesh, rgba)
    # crisp slab edges, soft inside a slab
    mesh.shade_smooth()
    mesh.update()
    sharp = np.zeros(len(mesh.edges), dtype=bool)
    faces_of: dict = {}
    for poly in mesh.polygons:
        for key in poly.edge_keys:
            faces_of.setdefault(key, []).append(poly.index)
    pn = np.zeros(len(mesh.polygons) * 3)
    mesh.polygons.foreach_get("normal", pn)
    pn = pn.reshape(-1, 3)
    limit = math.cos(math.radians(34.0))
    for e in mesh.edges:
        f = faces_of.get(tuple(sorted(e.vertices)), [])
        sharp[e.index] = len(f) == 2 and float(pn[f[0]] @ pn[f[1]]) < limit
    mesh.attributes.new("sharp_edge", "BOOLEAN", "EDGE").data.foreach_set("value", sharp)
    ground = cliff.ground_at(s, out)
    border = np.zeros(len(at), dtype=bool)
    for key, f in faces_of.items():
        if len(f) == 1:
            border[list(key)] = True
    border &= y < 170.0
    info = {"fine_vertices": len(verts), "triangles": fc.triangle_count(obj), "sharp_edges": int(sharp.sum()),
            "border_under_ground_m": [round(float(v), 2) for v in np.percentile((ground - y)[border], [0, 50, 100])], "sky_seen": [round(float(v), 3) for v in np.percentile(sky, [5, 50, 95])]}
    return obj, {"info": info, "grid": g, "tree": tree}


def paint(cliff: Cliff, s: np.ndarray, y: np.ndarray, out: np.ndarray, normal: np.ndarray, sky: np.ndarray, g: dict) -> np.ndarray:
    """The vertex colours of the rock."""
    sd = cliff.seed
    up = normal[:, 2]
    front = (s > cliff.rim[0, 0] - 2.0) & (s < cliff.rim[-1, 0] + 2.0)
    # wood: the flanks but for some bare crags, and the top but for the bed of the stream
    crag = step(0.22, 0.52, fbm(sd + 71, g["a"] / 30.0, y / 17.0)) * step(0.80, 0.55, up) * step(98.0, 78.0, -s) * step(80.0, 71.0, s)      # none far out, a lone pale spot in the wood looks wrong
    wood = step(0.22, 0.55, g["wood"] + 0.30 * fbm(sd + 72, g["a"] / 16.0, y / 16.0)) * (1.0 - 0.95 * crag)
    top = g["top"] * step(5.0, 11.0, np.abs(s + 2.0))
    # shade: open joints and the rock under overhangs
    shade = np.maximum(step(0.50, 0.24, sky), 0.95 * step(0.55, 1.3, g["joint"]))
    # water that seeps: dark bands beside the strands, wider down the wall, and stripes under the benches
    wet = np.zeros(len(s))
    for k, path in enumerate(cliff.lines + cliff.thin):
        mid, half = cliff.line(path, y)
        on = step(path[-1, 0] - 6.0, path[-1, 0], y) * (1.0 - step(path[0, 0] - 0.5, path[0, 0] + 1.5, y))
        strand = path[:, 2].max() > 1.5
        side = np.where(s > mid, 7.0, 0.0)                                      # each side for itself, here a wide apron, there none
        far = step(-0.35, 0.55, value(sd + 73, y / 17.0 + side + k, np.full(len(s), 3.3 * k)) + 0.35 * fbm(sd + 76, s / 2.4, y / 30.0))
        reach = half + (0.2 if strand else -0.1) + (5.4 if strand else 1.6) * far
        wet = np.maximum(wet, on * step(reach + 0.9, reach - 0.9, np.abs(s - mid)) * (0.55 + 0.45 * step(reach + 0.4, half, np.abs(s - mid))))
    # the bay under the lip: black with water that spreads down the wall, in a widening apron between the pale dry buttresses
    down = np.maximum(181.0 - y, 0.0)
    left, right = -6.0 - np.minimum(0.62 * down, 19.0), 3.0 + np.minimum(0.52 * down, 16.0)
    torn = 5.0 * fbm(sd + 77, s / 5.0, y / 26.0) + 1.6 * fbm(sd + 78, s / 1.6, y / 15.0)
    apron = step(left - 1.2, left + 1.2, s + torn) * step(right + 1.2, right - 1.2, s + torn) * step(181.0, 176.0, y)
    dry = step(0.10, 0.34, fbm(sd + 79, s / 6.5, y / 21.0))                                # slabs the water leaves out
    wet = np.maximum(wet, apron * (1.0 - 0.95 * dry))
    seep = fbm(sd + 74, g["a"] / 3.1, y / 48.0, octaves=2) + 0.55 * fbm(sd + 75, g["a"] / 24.0, y / 30.0)
    stripes = step(0.30, 0.52, seep) * step(0.62, 0.40, np.abs(up)) * (1.0 - g["wood"])
    dark = np.maximum.reduce([wood, top, shade, wet * front, 0.92 * stripes])
    return np.stack([dark, np.zeros(len(s)), np.ones(len(s)), np.clip(sky * 1.15, 0.0, 1.0)], 1)


# --------------------------------------------------------------------------------------------------------------- water
def ribbon(cliff: Cliff, path: np.ndarray, lift: float, across: int, join: np.ndarray | None, seed: int) -> dict:
    """A strand as a sheet that follows the wall: where the wall falls back under a bench the water falls free and lands further down."""
    top, foot = path[0, 0], path[-1, 0]
    ys = np.arange(top, foot - 0.01, -0.12)
    mid, half = Cliff.line(path, ys)
    u = np.linspace(0.0, 1.0, across)
    wobble_l = 0.22 * fbm(seed + 1, ys / 5.0) + 0.12 * fbm(seed + 2, ys / 1.7)
    wobble_r = 0.22 * fbm(seed + 3, ys / 5.0) + 0.12 * fbm(seed + 4, ys / 1.7)
    left, right = mid - half * (1.0 + wobble_l), mid + half * (1.0 + wobble_r)
    s = left[:, None] + (right - left)[:, None] * u
    wall = np.zeros(s.shape)
    for d in (-0.8, 0.0, 0.8):                                               # the highest rock near by, so nothing sticks through
        wall = np.maximum(wall, cliff.front(s + d, np.repeat(ys[:, None], across, 1))) if d > -0.8 else cliff.front(s + d, np.repeat(ys[:, None], across, 1))
    grad = np.gradient(wall, -0.12, axis=0)                                  # metres out per metre of height
    lift_o, lift_y = lift / np.sqrt(1.0 + grad ** 2), lift * np.clip(-grad, 0.0, None) / np.sqrt(1.0 + grad ** 2)
    rock_o = wall + lift_o
    water = rock_o.copy()
    fall = np.zeros(s.shape)
    push = np.zeros(across)
    drop = np.zeros(across)
    for i in range(1, len(ys)):
        free = water[i - 1] + push * 0.12
        on = rock_o[i] >= free
        water[i] = np.where(on, rock_o[i], free)
        rock_push = np.clip((rock_o[i] - rock_o[i - 1]) / 0.12, 0.12, 0.62)
        drop = np.where(on, 0.0, drop + 0.12)
        push = np.where(on, rock_push, push * (1.0 - 0.12 / (3.0 + 2.0 * drop)))
        fall[i] = drop
    for _ in range(2):
        water[:, 1:-1] = np.maximum(rock_o[:, 1:-1], (water[:, :-2] + water[:, 1:-1] * 2.0 + water[:, 2:]) * 0.25)
    yy = ys[:, None] + lift_y * (fall < 0.05)
    centre = np.stack([s[:, across // 2], yy[:, across // 2], water[:, across // 2]], 1)
    run = np.concatenate([[0.0], np.cumsum(np.linalg.norm(np.diff(centre, axis=0), axis=1))])
    air = fall.mean(1)
    # foam: some everywhere, more on the steep, most where it lands or runs over a bench, then it thins out again
    steep = np.clip(1.0 - np.gradient(water[:, across // 2], -0.12) * -1.0 / 1.2, 0.0, 1.0)
    bench = np.clip(np.gradient(water[:, across // 2], -0.12) * -1.0 - 0.9, 0.0, 1.5) / 1.5
    hit = np.zeros(len(ys))
    landed = np.zeros(len(ys), dtype=bool)
    for i in range(1, len(ys)):
        landed[i] = air[i] < 0.2 and air[i - 1] >= 1.0
        hit[i] = max(hit[i - 1] * math.exp(-(run[i] - run[i - 1]) / 9.0), 1.0 if (landed[i] or bench[i] > 0.6) else 0.0)
    foam = np.clip(0.34 + 0.22 * steep * step(6.0, 30.0, run) + 0.55 * hit + 0.25 * step(0.8, 4.0, air) + 0.10 * fbm(seed + 5, run / 6.0), 0.0, 1.0)
    foam = foam * (0.75 + 0.25 * step(0.0, 5.0, run))
    torn = np.clip(0.18 + 0.30 * step(0.5, 5.0, air) + 0.30 * hit + 0.30 * step(run[-1] * 0.55, run[-1], run) + 0.25 * step(2.4, 0.8, half), 0.0, 1.0)
    if join is not None:
        torn = np.maximum(torn, 0.85 * step(run[-1] - 9.0, run[-1], run))
        torn = np.maximum(torn, 0.6 * step(5.0, 0.0, run))
    marks = np.linspace(0.0, run[-1], max(int(run[-1] / 1.25), 6) + 1)
    pick = [np.stack([np.interp(marks, run, a[:, k]) for k in range(across)], 1) for a in (s, yy, water)]
    return {"s": pick[0], "y": pick[1], "out": pick[2], "u": np.repeat(u[None, :], len(marks), 0), "v": np.repeat(marks[:, None], across, 1),
            "foam": np.repeat(np.interp(marks, run, foam)[:, None], across, 1), "torn": np.repeat(np.interp(marks, run, torn)[:, None], across, 1), "length": float(run[-1]),
            "landings": [[float(s[i, across // 2]), float(ys[i]), float(water[i, across // 2])] for i in np.nonzero(landed)[0]]}


def water_object(name: str, r: dict, floor: float, mat: bpy.types.Material) -> bpy.types.Object:
    """The sheet as a mesh; its front (and its normals) look away from the rock, the pool's look up."""
    n, m = r["s"].shape
    obj = make_object(name, to_blender(r["s"], r["y"], r["out"], floor), grid_faces(n, m, flip=name == "water_pool"))
    mesh = obj.data
    mesh.materials.append(mat)
    uv = mesh.uv_layers.new(name="UVMap")
    idx = np.zeros(len(mesh.loops), dtype=np.int64)
    mesh.loops.foreach_get("vertex_index", idx)
    # Blender's v runs the other way than glTF's: the exporter writes 1 - v
    uv.data.foreach_set("uv", np.stack([np.ravel(r["u"])[idx], 1.0 - np.ravel(r["v"])[idx]], 1).astype(np.float32).ravel())
    zero = np.zeros(n * m)
    set_colours(mesh, np.stack([np.ravel(r["foam"]), np.ravel(r["torn"]), zero, zero + 1.0], 1))
    mesh.shade_smooth()
    return obj


def pool(cliff: Cliff, centre: tuple[float, float], size: tuple[float, float]) -> dict:
    """The water in the hollow, as rings round the place where the strand lands (v = metres from there)."""
    rings, spokes = 6, 28
    th = np.linspace(0.0, 2.0 * np.pi, spokes)
    edge = 1.0 + 0.16 * np.sin(3.0 * th + 0.7) + 0.09 * np.sin(5.0 * th + 2.0)
    q = np.linspace(0.02, 1.0, rings)[:, None]
    s = centre[0] + size[0] * q * edge * np.cos(th)
    out = centre[1] + size[1] * q * edge * np.sin(th)
    v = np.hypot(s - centre[0], out - centre[1])
    return {"s": s, "out": out, "y": np.full(s.shape, POOL_Y), "u": np.repeat((th / (2.0 * np.pi))[None, :], rings, 0), "v": v, "foam": np.clip(1.0 - 0.75 * q + 0.0 * s, 0.0, 1.0), "torn": np.clip(0.1 + 0.6 * q ** 3 + 0.0 * s, 0.0, 1.0)}


def stream(cliff: Cliff, points: list, tree: BVHTree) -> dict:
    """The stream from the pool down through the hollow, laid on the rock or on the drawn ground, whichever is higher."""
    pts = np.array(points, dtype=np.float64)
    outs = np.arange(pts[0, 0], pts[-1, 0], 1.0)
    mid = table(pts[:, [0, 1]].tolist(), outs) + 0.8 * fbm(cliff.seed + 91, outs / 7.0)
    half = table(pts[:, [0, 2]].tolist(), outs)
    u = np.linspace(0.0, 1.0, 5)
    s = mid[:, None] + half[:, None] * (u * 2.0 - 1.0)
    out = np.repeat(outs[:, None], 5, 1)
    floor = float(cliff.origin[1])

    def land(at_s: np.ndarray, at_o: np.ndarray) -> np.ndarray:
        high = cliff.ground_at(at_s, at_o)
        for i in np.ndindex(high.shape):
            hit = tree.ray_cast(Vector((at_s[i], -at_o[i], 60.0)), Vector((0.0, 0.0, -1.0)))
            if hit[0] is not None:
                high[i] = max(high[i], hit[0].z + floor)
        return high
    high = np.maximum.reduce([land(s + ds, out + do) for ds in (-0.6, 0.6) for do in (-0.7, 0.7)])
    y = np.maximum(high + 0.75, np.where(out < pts[0, 0] + 3.0, POOL_Y + 0.05, -99.0))
    y = np.maximum(np.maximum.accumulate(y.max(1)[::-1])[::-1][:, None] * 0.5 + y * 0.5, high + 0.7)     # water never runs uphill
    c = np.stack([s[:, 2], y[:, 2], out[:, 2]], 1)
    run = np.concatenate([[0.0], np.cumsum(np.linalg.norm(np.diff(c, axis=0), axis=1))])
    fall = np.clip(-np.gradient(y[:, 2], outs), 0.0, 1.0)
    foam = np.clip(0.35 + 0.6 * fall + 0.35 * np.exp(-run / 6.0), 0.0, 1.0)
    torn = np.clip(0.25 + 0.75 * step(run[-1] * 0.6, run[-1], run), 0.0, 1.0)
    return {"s": s, "y": y, "out": out, "u": np.repeat(u[None, :], len(outs), 0), "v": np.repeat(run[:, None], 5, 1), "foam": np.repeat(foam[:, None], 5, 1), "torn": np.repeat(torn[:, None], 5, 1), "length": float(run[-1])}


# -------------------------------------------------------------------------------------------------------------- report
def hull(points: np.ndarray) -> np.ndarray:
    pts = sorted(map(tuple, np.round(points, 3)))

    def half(seq: list) -> list:
        out: list = []
        for q in seq:
            while len(out) >= 2 and (out[-1][0] - out[-2][0]) * (q[1] - out[-2][1]) - (out[-1][1] - out[-2][1]) * (q[0] - out[-2][0]) <= 0:
                out.pop()
            out.append(q)
        return out[:-1]
    return np.array(half(pts) + half(pts[::-1]))


def outline(cliff: Cliff, g: dict) -> list:
    """World polygon (x, z) without far trees: the spur where it stands out of the ground, and the strip in front of the lower
    fall whose trees would hide it from the village."""
    c = g["columns"]
    n = len(c["s"])
    over = g["y"][:, :ROWS] > cliff.ground_at(g["s"][:, :ROWS], g["out"][:, :ROWS]) + 0.5
    edge = []
    for i in range(0, n, 3):
        k = np.nonzero(over[i])[0]
        if len(k):
            edge.append((g["s"][i, k[0]] + 2.0 * c["ns"][i], g["out"][i, k[0]] + 2.0 * c["no"][i], c["s"][i], c["out"][i]))
    e = np.array(edge)
    front = [i for i in range(len(e)) if -24.0 < e[i, 2] < 20.0 and e[i, 3] > -34.0 and e[i, 1] > 0.0]
    pts = [(q[0], q[1]) for q in e[:front[0]]] + [tuple(q) for q in cliff.p["view_strip"]] + [(q[0], q[1]) for q in e[front[-1] + 1:]]
    x, z = cliff.world(np.array([q[0] for q in pts]), np.array([q[1] for q in pts]))
    return [[round(float(a), 1), round(float(b), 1)] for a, b in zip(x, z)]


def spur_trees(cliff: Cliff, tree: BVHTree, g: dict) -> list:
    """Where pines stand on the spur (world x, y, z of the foot): the wood of the flanks and the top, and a few on the benches."""
    t = cliff.p["trees"]
    floor = float(cliff.origin[1])
    cell = t["step"]
    out = []
    lo_s, hi_s = float(g["s"].min()), float(g["s"].max())
    for gi in range(int(lo_s // cell), int(hi_s // cell) + 1):
        for gj in range(int(-225 // cell), int(45 // cell) + 1):
            h = _hash(cliff.seed + 101, np.array([gi] * 4), np.array([gj] * 4), np.arange(4))
            s, o = (gi + float(h[0])) * cell, (gj + float(h[1])) * cell
            hit = tree.ray_cast(Vector((s, -o, 300.0 - floor)), Vector((0.0, 0.0, -1.0)))
            if hit[0] is None:
                continue
            y, up = hit[0].z + floor, abs(hit[1].z)
            if y < float(cliff.ground_at(s, o)) + 0.3 or up < (0.5 if o > -30.0 and -40.0 < s < 36.0 else 0.40):
                continue
            if any(path[-1, 0] - 6.0 < y < path[0, 0] + 3.0 and abs(s - float(Cliff.line(path, np.array(y))[0])) < 6.5 for path in cliff.lines) or (o > 0.0 and -20.0 < s < 14.0):
                continue
            in_bay = -40.0 < s < 36.0 and o > -36.0
            if abs(s + 2.0) < 9.0 and o > -110.0:                               # the bed of the stream
                continue
            chance = t["density"] * (0.45 if in_bay else 1.0) * (0.55 + 0.75 * float(fbm(cliff.seed + 102, np.array([s / 26.0]), np.array([o / 26.0]))[0] + 0.5))
            if float(h[2]) > chance:
                continue
            x, z = cliff.world(np.array(s), np.array(o))
            out.append([round(float(x), 2), round(y - 0.3, 2), round(float(z), 2), round((0.62 if in_bay else 0.85) + 0.35 * float(h[3]), 2)])
    return out


def scrub(cliff: Cliff, tree: BVHTree) -> list:
    """Low young firs and dwarf pine (world x, y, z of the foot, scale) on the strip before the lower fall, where no tall tree may
    stand. Thickest along the two swells of the ground over which the village sees the foot of the fall: bare, they cut the pool
    and the rock off in straight lines, since the drawn ground has cells of 16 m."""
    t = cliff.p["scrub"]
    floor, cell, bed = float(cliff.origin[1]), t["step"], cliff.p["run"]
    strip = np.array(cliff.p["view_strip"], dtype=np.float64)
    out = []
    for gi in range(int(strip[:, 0].min() // cell), int(strip[:, 0].max() // cell) + 1):
        for gj in range(int(strip[:, 1].min() // cell), int(strip[:, 1].max() // cell) + 1):
            h = _hash(cliff.seed + 111, np.array([gi] * 4), np.array([gj] * 4), np.arange(4))
            s, o = (gi + float(h[0])) * cell, (gj + float(h[1])) * cell
            inside, border = _in_strip(strip, s, o)
            if not inside or o < t["from"] or (o > bed[0][0] and abs(s - float(table(bed, np.array(o)))) < t["bed"]):
                continue
            swell = max(math.exp(-((o - at) / wide) ** 2) for at, wide in t["swells"])
            clump = 0.5 + 0.9 * float(fbm(cliff.seed + 112, np.array([s / 7.0]), np.array([o / 7.0]))[0])
            if float(h[2]) > (t["thin"] + (1.0 - t["thin"]) * swell) * (0.35 + clump):
                continue
            x, z = cliff.world(np.array(s), np.array(o))
            y = float(cliff.ground_at(s, o))
            hit = tree.ray_cast(Vector((s, -o, 300.0 - floor)), Vector((0.0, 0.0, -1.0)))
            if hit[0] is not None:
                y = max(y, hit[0].z + floor)
            # taller toward the strip's border, where the wood begins
            scale = t["scale"][0] + (t["scale"][1] - t["scale"][0]) * float(h[3]) ** 1.5 + t["border"] * max(1.0 - border / 6.0, 0.0)
            out.append([round(float(x), 2), round(y - 0.1, 2), round(float(z), 2), round(scale, 2)])
    return out


def _in_strip(strip: np.ndarray, s: float, o: float) -> tuple[bool, float]:
    """Whether (s, o) lies in the polygon, and how far it is from its border."""
    inside, border = False, 1e9
    for a, b in zip(strip, np.roll(strip, -1, 0)):
        if (a[1] > o) != (b[1] > o) and s < (b[0] - a[0]) * (o - a[1]) / (b[1] - a[1]) + a[0]:
            inside = not inside
        d = b - a
        t = min(max(((s - a[0]) * d[0] + (o - a[1]) * d[1]) / float(d @ d), 0.0), 1.0)
        border = min(border, math.hypot(s - a[0] - t * d[0], o - a[1] - t * d[1]))
    return inside, border


def seen_from(cliff: Cliff, tree: BVHTree, ribbons: dict) -> list:
    """For places in the village [x, eye height, z]: how much of each strand is in view past the rock and the drawn hills, and how
    far down the main strand can be followed. Trees are not counted (the outline keeps the far ones out of the way)."""
    floor = float(cliff.origin[1])
    rows = []
    for ex, ey, ez in cliff.p["eyes"]:
        row: dict = {"eye": [ex, ey, ez]}
        for name in ("water_main", "water_second"):
            r = ribbons[name]
            mid = r["s"].shape[1] // 2
            clear = []
            for s, y, o in zip(r["s"][:, mid], r["y"][:, mid], r["out"][:, mid]):
                x, z = cliff.world(np.array(s), np.array(o))
                t = np.linspace(0.0, 1.0, 400)[1:-4]
                px, pz = x + (ex - x) * t, z + (ez - z) * t
                hill = np.any((cliff.ground.at(px, pz) > y + (ey - y) * t) & (px < -128.0))
                d = np.array([ex - float(x), ez - float(z)])
                ray = Vector((float(d @ cliff.side_dir), -float(d @ cliff.out_dir), ey - y)).normalized()
                hit = tree.ray_cast(Vector((s, -o, y - floor)) + ray * 0.15, ray)
                clear.append(not hill and hit[0] is None)
            seen = np.array(clear)
            row[name] = round(float(seen.mean()), 2)
            if name == "water_main" and seen.any():
                row["lowest_y"] = round(float(r["y"][seen, mid].min()), 1)
                row["fall_in_view_m"] = round(float(r["y"][0, mid] - r["y"][seen, mid].min()), 1)
        rows.append(row)
    return rows


def main() -> None:
    args = fc.recipe_args()
    path = Path(next(a for a in args if not a.startswith("--")))
    p = fc.load_json(path if path.is_absolute() else fc.ROOT / path)
    rays = next((int(a[5:]) for a in args if a.startswith("--ao=")), 56)
    cliff = Cliff(p)
    floor = float(cliff.origin[1])
    fc.reset_scene()
    _, made = rock(cliff, rays)
    export(OUT / "nardis_cliff.glb")
    g, tree = made["grid"], made["tree"]
    fc.reset_scene()
    mat = slot("nardis_water", (0.55, 0.58, 0.60), 0.4)
    ribbons, triangles = {}, 0
    for k, q in enumerate(p["strands"] + p["trickles"]):
        thin = k >= len(p["strands"])
        ribbons[q["name"]] = ribbon(cliff, np.array(q["path"], dtype=np.float64), p["lift"] * (0.6 if thin else 1.0) + (0.12 if "joins" in q else 0.0), 3 if thin else 9, q.get("joins"), cliff.seed + 200 + 10 * k)
    main_strand = ribbons["water_main"]
    end = (float(main_strand["s"][-1, 4]), float(main_strand["out"][-1, 4]))
    ribbons["water_pool"] = pool(cliff, (end[0] + 0.5, end[1] + 4.5), (10.0, 8.0))
    ribbons["water_run"] = stream(cliff, p["run"], tree)
    for name, r in ribbons.items():
        triangles += fc.triangle_count(water_object(name, r, floor, mat))
    export(OUT / "nardis_water.glb")

    def world(s: float, y: float, o: float) -> list:
        x, z = cliff.world(np.array(s), np.array(o))
        return [round(float(x), 2), round(float(y), 2), round(float(z), 2)]

    mist = [{"at": world(end[0], POOL_Y + 2.5, end[1] + 3.0), "radius": 14.0, "strength": 1.0}]
    for name in ("water_main", "water_second"):
        for s, y, o in ribbons[name]["landings"]:
            if y > POOL_Y + 8.0:
                mist.append({"at": world(s, y + 1.0, o + 1.0), "radius": 6.0 if name == "water_main" else 3.5, "strength": 0.55 if name == "water_main" else 0.35})
    report = {
        "id": "nardis", "kind": "made", "units": "metres, Y up; the model's +Z looks at the village; positions, outline and trees in world coordinates",
        "files": ["assets/forged/world/nardis/nardis_cliff.glb", "assets/forged/world/nardis/nardis_water.glb"],
        "position": [round(float(v), 3) for v in cliff.origin], "yaw_deg": p["yaw_deg"],
        "lip": world(float(main_strand["s"][0, 4]), float(main_strand["y"][0, 4]), float(main_strand["out"][0, 4])), "foot": world(end[0], POOL_Y, end[1]),
        "fall_m": round(float(main_strand["y"][0, 4]) - POOL_Y, 1), "triangles": made["info"]["triangles"], "water_triangles": triangles, "budget_triangles": p["budget_triangles"],
        "water": [{"mesh": n, "length_m": round(r["length"], 1), "width_m": round(float(np.mean(r["s"][:, -1] - r["s"][:, 0])), 1)} for n, r in ribbons.items() if "length" in r],
        "mist": mist, "sound": world(end[0], POOL_Y + 12.0, end[1]), "outline": outline(cliff, g), "trees": spur_trees(cliff, tree, g) + scrub(cliff, tree), "rock": made["info"], "in_view": seen_from(cliff, tree, ribbons),
    }
    path_out = OUT / "nardis.json"
    fc.write_report(path_out, report)
    fc.log("nardis cliff=%d water=%d triangles, fall %.1f m, trees %d, border %s" % (report["triangles"], triangles, report["fall_m"], len(report["trees"]), made["info"]["border_under_ground_m"]))


if __name__ == "__main__":
    main()
