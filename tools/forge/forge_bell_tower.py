"""The church's bell tower: a plain Romanesque campanile of a poor mountain village, one rough shaft with an open bell storey under a steep shingled spire.

    python tools/gd.py forge tools/forge/forge_bell_tower.py content_src/models/bell_tower.json
    python tools/import/prop_materials.py

Writes assets/forged/props/bell_tower.glb and .json. Deterministic; built with the mesh helpers of forge_mood.py.
Origin: the tower's axis at the ground; the front (Godot +Z) holds the doorway of the kit's round door. The shaft is hollow: its walls have an outer and
an inner face with closed reveals between them; in every slit window a pane in the shape of the slit lies deep in the wall, behind iron bars and before a
board. So no ray passes but through the doorway and the bell arches, and no light shows beside a pane.
The shaft leans and narrows a little above the door. The markers say where the bell, its beam and the lamps go.
"""
from __future__ import annotations

import math
import random
import sys
from pathlib import Path

import bpy  # noqa: F401  (gd.py runs a script in Blender when it finds this line; mathutils needs it loaded first)
from mathutils import Matrix, Vector

sys.path.insert(0, str(Path(__file__).resolve().parent))
import forge_mood as fm  # noqa: E402

FOOT = -0.3                          # the walls go this far into the ground
STRAIGHT = 2.7                       # below this height nothing leans: the door hangs there
# the opening of the kit's round door: half width, height of the straight sides, and its flat arch from left to right
DOOR_HALF, DOOR_SIDE = 0.65, 2.155
DOOR_ARC = [(-0.65, 2.155), (-0.505, 2.30), (-0.342, 2.398), (-0.172, 2.457), (0.0, 2.473), (0.172, 2.457), (0.342, 2.398), (0.505, 2.30), (0.65, 2.155)]
DOOR_HEAD = 2.62
SLIT_HALF, SLIT_TALL, SLIT_DEEP = 0.12, 1.15, 0.15
BELL_WALL = 0.42                     # thickness of the walls round the bell
ROW, COLUMN = 0.75, 0.68             # the net of the walls
ROUGH = 0.034
MID_COURSE = 7.9                     # a second thin string course, between the slits
BELL_HANGS = 0.50                    # the bell's mouth below the spring of the arches
for _slot, _colour, _tile in (("rubble", "#57564F", 1.2), ("slab", "#3C3E42", 1.2), ("iron", "#2A2826", 0.6), ("glow", "#C98A45", 1.0), ("belfry", "#C98A45", 1.0)):
    fm.SLOTS[_slot] = _colour
    fm.TILE[_slot] = _tile


class Hole:
    """An opening in a wall, seen from outside: a rectangle and, on its top, arches. Each arch is its points from left to right and the height at which the wall
    above it is whole again."""

    def __init__(self, left: float, right: float, low: float, spring: float, arcs: list[list[tuple[float, float]]] | None = None, head: float = 0.0) -> None:
        self.left, self.right, self.low, self.spring = left, right, low, spring
        self.arcs = arcs or []
        self.head = head if self.arcs else spring

    def lines_u(self) -> set[float]:
        out = {self.left, self.right}
        for arc in self.arcs:
            out |= {arc[0][0], arc[len(arc) // 2][0], arc[-1][0]}
        return out

    def covers(self, u: float, z: float) -> bool:
        if self.left < u < self.right and self.low < z < self.spring:
            return True
        return any(a[0][0] < u < a[-1][0] and self.spring < z < self.head for a in self.arcs)

    def outline(self, us: list[float], zs: list[float]) -> list[tuple[float, float]]:
        """Counter-clockwise, closed, through every line of the net that meets it."""
        side = [z for z in zs if self.low < z < self.spring]
        out = [(u, self.low) for u in us if self.left <= u <= self.right] + [(self.right, z) for z in side]
        if self.arcs:
            for arc in reversed(self.arcs):
                out += list(reversed(arc))
        else:
            out += [(u, self.spring) for u in reversed(us) if self.left <= u <= self.right]
        return out + [(self.left, z) for z in reversed(side)]


def _arc(mid: float, r: float, spring: float, n: int = 8) -> list[tuple[float, float]]:
    pts = [(mid - r * math.cos(math.pi * i / n), spring + r * math.sin(math.pi * i / n)) for i in range(n + 1)]
    pts[0], pts[n // 2], pts[n] = (mid - r, spring), (mid, spring + r), (mid + r, spring)
    return pts


def _lines(low: float, high: float, step: float, wanted: set[float], shut: list[tuple[float, float]]) -> list[float]:
    """The wanted lines and, between them, others about `step` apart, none inside a `shut` span."""
    keep = sorted({low, high} | {w for w in wanted if low <= w <= high})
    out = [keep[0]]
    for a, b in zip(keep, keep[1:]):
        if not any(s[0] <= a and b <= s[1] for s in shut):
            n = max(1, round((b - a) / step))
            out += [a + (b - a) * i / n for i in range(1, n)]
        out.append(b)
    return out


class Tower:
    def __init__(self, p: dict) -> None:
        self.p = p
        self.m = fm.Mesh()
        self.rng = random.Random(p["seed"])
        self.turn = [Matrix.Rotation(math.pi / 2 * k, 3, "Z") for k in range(4)]
        self.net: dict[tuple, int] = {}

    # ------------------------------------------------------------------ where things are

    def warp(self, q: Vector) -> Vector:
        """The settled tower: it narrows, leans and sways a little, from above the door on."""
        t = min(max((q.z - STRAIGHT) / (self.p["top"] - STRAIGHT), 0.0), 1.35)
        k = 1.0 - self.p["taper"] * t
        ease = t ** 1.3
        sway = 0.02 * math.sin(q.z * 0.62 + 1.0) * min(t * 4.0, 1.0)
        return Vector((q.x * k + self.p["lean"][0] * ease + sway, q.y * k - self.p["lean"][1] * ease, q.z))

    def at(self, side: int, u: float, out: float, z: float) -> Vector:
        """A point `out` metres from the axis on one side, `u` to the right as seen from outside."""
        return self.warp(self.turn[side] @ Vector((u, -out, z)))

    def corner(self, side: int, u: float, out: float, z: float, rough: float) -> int:
        """One vertex of the walls. Neighbouring faces and sides share it by its place, so nothing opens between them."""
        q = self.turn[side] @ Vector((u, -out, z))
        key = (round(q.x, 4), round(q.y, 4), round(q.z, 4), rough > 0.0)
        if key not in self.net:
            seed = Vector((3.7, 9.1, self.p["seed"]))
            d = fm.nvec(q * 1.1 + seed) * rough + fm.nvec(q * 3.7 + seed) * rough * 0.5
            self.net[key] = self.m.vert(self.warp(q + Vector((d.x, d.y, 0.0))))
        return self.net[key]

    # ------------------------------------------------------------------ walls

    def wall(self, side: int, out: float, us: list[float], zs: list[float], holes: list[Hole], rough: float, inward: bool = False) -> None:
        def face(points: list[tuple[float, float]]) -> None:
            ids = [self.corner(side, u, out, z, rough) for u, z in points]
            self.m.face(list(reversed(ids)) if inward else ids, "rubble")

        for a, b in zip(us, us[1:]):
            for low, high in zip(zs, zs[1:]):
                if not any(h.covers((a + b) / 2, (low + high) / 2) for h in holes):
                    face([(a, low), (b, low), (b, high), (a, high)])
        for h in holes:
            for arc in h.arcs:
                mid = len(arc) // 2
                left, right = (arc[0][0], h.head), (arc[-1][0], h.head)
                for i in range(mid):
                    face([left, arc[i], arc[i + 1]])
                top = [u for u in us if arc[0][0] <= u <= arc[-1][0]]
                for a, b in zip(top, top[1:]):                                   # every line of the net above ends on a corner here
                    face([(a, h.head), arc[mid], (b, h.head)])
                for i in range(mid, len(arc) - 1):
                    face([right, arc[i], arc[i + 1]])

    def reveal(self, side: int, points: list[tuple[float, float]], out: float, back: float, back_rough: float = 0.0) -> None:
        """The inside faces of an opening, from the outer face to `back` metres from the axis."""
        for (ua, za), (ub, zb) in zip(points, points[1:] + points[:1]):
            self.m.face([self.corner(side, ua, out, za, ROUGH), self.corner(side, ub, out, zb, ROUGH),
                         self.corner(side, ub, back, zb, back_rough), self.corner(side, ua, back, za, back_rough)], "rubble")

    def light(self, side: int, bells: Hole, out: float) -> None:
        """The lit far side of the bell storey: sheets in the shape of this side's arches that face inward only. Through the arches across one sees the
        bell and the far column dark before them; from this side one looks through them. They stand behind the column, near the outer face."""
        wide, tall = bells.right - bells.left, bells.arcs[0][len(bells.arcs[0]) // 2][1] - bells.low
        inner = [bells.arcs[0][-1][0], bells.arcs[1][0][0]]
        shapes = [[(inner[0], bells.low), (inner[1], bells.low), (inner[1], bells.spring), (inner[0], bells.spring)]]
        shapes += [[(arc[0][0], bells.low), (arc[-1][0], bells.low)] + list(reversed(arc)) for arc in bells.arcs]
        for shape in shapes:
            back = list(reversed(shape))
            self.m.face([self.m.vert(self.at(side, u, out, z)) for u, z in back], "belfry", [((u - bells.left) / wide, (z - bells.low) / tall) for u, z in back])

    def flat(self, half: float, z: float, up: bool, slot: str) -> None:
        ids = [self.m.vert(self.warp(Vector((x * half, y * half, z)))) for x, y in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
        self.m.face(ids if up else list(reversed(ids)), slot)

    def shaft(self) -> None:
        p = self.p
        half, inner, room = p["half"], p["half"] - p["wall"], p["half"] - BELL_WALL
        r, c, spring, top = p["arch"], p["pair"], p["spring"], p["top"]
        head = spring + r + 0.18
        holes: list[list[Hole]] = [[] for _ in range(4)]
        d = p["door"]
        door = Hole(d - DOOR_HALF, d + DOOR_HALF, 0.0, DOOR_SIDE, [[(d + u, z) for u, z in DOOR_ARC]], DOOR_HEAD)
        holes[0].append(door)
        slits = [(s, Hole(u - SLIT_HALF, u + SLIT_HALF, z, z + SLIT_TALL)) for s, u, z in p["slits"]]
        for s, h in slits:
            holes[s].append(h)
        bells = Hole(-c - r, c + r, p["sill"], spring, [_arc(-c, r, spring), _arc(c, r, spring)], head)
        wanted, shut = {STRAIGHT, p["floor"] - 0.1, p["floor"]}, [(DOOR_SIDE, DOOR_HEAD), (spring, head)]
        for h in [bells] + [h for side in holes for h in side]:
            wanted |= {h.low, h.spring, h.head}
        zs = _lines(FOOT, top, ROW, wanted, shut)
        low_zs, bell_zs = [z for z in zs if z <= p["floor"]], [z for z in zs if z >= p["floor"] - 0.1]
        nets: list[list[float]] = []
        for side in range(4):
            mine = holes[side] + [bells]
            us = _lines(-half, half, COLUMN, set().union(*(h.lines_u() for h in mine)), [(a[0][0], a[-1][0]) for h in mine for a in h.arcs] + [(h.left, h.right) for h in holes[side]])
            nets.append(us)
            self.wall(side, half, us, zs, mine, ROUGH)
            doors = [door] if side == 0 else []
            self.wall(side, inner, sorted({-inner, inner} | (door.lines_u() if doors else set())), low_zs, doors, 0.0, True)
            bell_us = sorted({-room, room} | {u for u in us if bells.left <= u <= bells.right})
            self.wall(side, room, bell_us, bell_zs, [bells], 0.0, True)
            self.reveal(side, bells.outline(us, zs), half, room)
            self.light(side, bells, half - 0.05)
            if doors:
                self.reveal(side, door.outline(us, zs), half, inner)
        for side, h in slits:                                                    # a slit ends on a board, its pane before it, bars before that
            ring = h.outline(nets[side], zs)
            back = half - SLIT_DEEP
            self.reveal(side, ring, half, back)
            self.m.face([self.m.vert(self.at(side, u, back, z)) for u, z in ring], "timber")
            shape = [(h.left, h.low), (h.right, h.low), (h.right, h.spring), (h.left, h.spring)]
            self.m.face([self.m.vert(self.at(side, u, back + 0.01, z)) for u, z in shape], "glow", [(0, 0), (1, 0), (1, 1), (0, 1)])
            mid, bar = (h.left + h.right) / 2, half - SLIT_DEEP * 0.5
            self.m.pole(self.at(side, mid, bar, h.low - 0.03), self.at(side, mid, bar, h.spring + 0.03), 0.013, 0.012, "iron", self.rng, 4, 2, 0.003)
            for k in (0.27, 0.72):
                z = h.low + SLIT_TALL * k
                self.m.pole(self.at(side, h.left - 0.03, bar, z), self.at(side, h.right + 0.03, bar, z + 0.01), 0.012, 0.012, "iron", self.rng, 4, 1, 0.0)
        self.flat(half - 0.06, p["floor"] - 0.1, False, "timber")                # the bell floor, and the boards over the bell
        self.flat(half - 0.06, p["floor"] + 0.02, True, "timber")
        self.flat(half - 0.06, top - 0.35, False, "timber")

    # ------------------------------------------------------------------ dressed stone

    def stone(self, side: int, size: tuple[float, float, float], u: float, out: float, z: float, slot: str = "stone", wear: float = 0.014, bevel: float = 0.02, cuts: int = 0,
              taper: float = 1.0) -> None:
        """A worn block on one side of the tower: size along the wall, into it, and up; its middle at u, `out`, z."""
        first = len(self.m.v)
        self.m.block(size, (u, -out, z), slot, self.rng, wear, bevel, 0.0, cuts, taper)
        for i in range(first, len(self.m.v)):
            self.m.v[i] = tuple(self.warp(self.turn[side] @ Vector(self.m.v[i])))

    def corners(self) -> None:
        """Small corner stones, long and short in turn, hardly proud of the wall; most are the wall's own stone."""
        rng, half = self.rng, self.p["half"]
        for side in range(4):                                                    # the corner at the right end of this side
            z, i = FOOT, side
            while z < self.p["top"] - 0.1:
                tall = min(rng.uniform(0.27, 0.46), self.p["top"] - z)
                long, short = rng.uniform(0.28, 0.46), rng.uniform(0.18, 0.28)
                along, deep = (long, short) if i % 2 == 0 else (short, long)
                if side == 0 and z < DOOR_HEAD + 0.2:                            # the door stands close to this corner
                    along = min(along, 0.24)
                proud = rng.uniform(0.030, 0.044)
                self.stone(side, (along, deep, tall - 0.012), half + proud - along / 2, half + proud - deep / 2, z + tall / 2,
                           "stone" if rng.random() < 0.18 else "rubble", 0.016, 0.03)
                z += tall
                i += 1

    def dress(self) -> None:
        """Sills and heads of the slits, two thin string courses, arch stones and the small middle columns."""
        p, rng = self.p, self.rng
        half, r, c, spring = p["half"], p["arch"], p["pair"], p["spring"]
        for side, u, z in p["slits"]:
            self.stone(side, (0.52, 0.12, 0.17), u + 0.02, half - 0.02, z - 0.085)
            self.stone(side, (0.60, 0.12, 0.21), u - 0.02, half - 0.02, z + SLIT_TALL + 0.105)
        for side in range(4):
            for level, tall in ((p["sill"] - 0.15, 0.13), (MID_COURSE, 0.10)):
                u = -half - 0.05
                while u < half:
                    run = min(rng.uniform(0.6, 1.1), half + 0.05 - u)
                    if half + 0.05 - u - run < 0.3:
                        run = half + 0.05 - u
                    self.stone(side, (run - 0.01, 0.16, tall), u + run / 2, half - 0.02 + rng.uniform(-0.008, 0.008), level + rng.uniform(-0.012, 0.012))
                    u += run
            for mid in (-c, c):
                rings = []
                for rr, out in ((r + 0.02, half - 0.03), (r - 0.012, half - 0.03), (r - 0.012, half + 0.035), (r + 0.155, half + 0.035), (r + 0.155, half - 0.04)):
                    rings.append([self.m.vert(self.at(side, a, out, b)) for a, b in _arc(mid, rr, spring)])
                self.m.rings(rings, "stone", closed=False)
                self.m.face([ring[0] for ring in rings], "stone")
                self.m.face([ring[-1] for ring in reversed(rings)], "stone")
            deep = half - BELL_WALL / 2                                          # the column stands in the middle of the wall
            wide = 2 * (c - r)
            self.stone(side, (wide - 0.02, 0.30, 0.13), 0.0, deep, p["sill"] + 0.055)
            first = len(self.m.v)
            self.m.pole((0, -deep, p["sill"] + 0.10), (0, -deep, spring - 0.32), 0.108, 0.094, "stone", rng, 8, 3, 0.008)
            for i in range(first, len(self.m.v)):
                self.m.v[i] = tuple(self.warp(self.turn[side] @ Vector(self.m.v[i])))
            self.stone(side, (0.19, 0.21, 0.19), 0.0, deep, spring - 0.235, taper=1.45)                       # capital
            self.stone(side, (wide - 0.01, BELL_WALL + 0.05, 0.15), 0.0, deep, spring - 0.068)              # impost under both arches

    # ------------------------------------------------------------------ roof

    def reach(self, z: float) -> float:
        """How far the roof's face stands from the axis at a height."""
        r = self.p["roof"]
        for (z0, r0), (z1, r1) in zip(r, r[1:]):
            if z <= z1:
                return r0 + (r1 - r0) * (z - z0) / (z1 - z0)
        return 0.0

    def roof(self) -> None:
        """A closed core under laid slabs: each lies free of the next lower course at its foot, none as long or as thick as its neighbour."""
        p, rng = self.p, self.rng
        rings = []
        for z, r in p["roof"][:-1]:
            rings.append([self.m.vert(self.warp(Vector((x * r, y * r, z)))) for x, y in ((-1, -1), (1, -1), (1, 1), (-1, 1))])
        tip = self.m.vert(self.warp(Vector((0, 0, p["roof"][-1][0]))))
        self.m.face(list(reversed(rings[0])), "timber")
        self.m.rings(rings, "slab")
        for i in range(4):
            self.m.face([rings[-1][i], rings[-1][(i + 1) % 4], tip], "slab")
        heights: list[float] = []
        for (z0, r0), (z1, r1) in zip(p["roof"], p["roof"][1:]):
            n = max(1, round(math.hypot(z1 - z0, r1 - r0) / p["course"]))
            heights += [z0 + (z1 - z0) * i / n for i in range(n)]
        heights.append(p["roof"][-1][0])
        for side in range(4):
            for row, (low, high) in enumerate(zip(heights, heights[1:])):
                r_low, r_high = self.reach(low), self.reach(high)
                steep = (high - low) / math.hypot(high - low, r_low - r_high)
                joints = [-9.0]
                u = -r_low + p["slab"] * rng.uniform(0.35, 1.0)
                while u < r_low - p["slab"] * 0.35:
                    joints.append(u)
                    u += p["slab"] * rng.uniform(0.72, 1.3)
                joints.append(9.0)
                for a, b in zip(joints, joints[1:]):
                    thick = rng.uniform(0.035, 0.07)
                    drop = rng.uniform(0.0, 0.075) + (0.05 if row == 0 else 0.0)
                    if rng.random() < 0.05:                                      # one has slipped or lost its foot
                        drop += rng.uniform(-0.13, 0.10)
                    z = low - drop * steep
                    slope = (r_low - r_high) / (high - low)
                    foot, head = r_low + (low - z) * slope, r_high + 0.006
                    lift = foot + thick / steep
                    tilt = rng.uniform(-0.014, 0.014)
                    gap = 0.006
                    lo = [min(max(x, -lift), lift) for x in (a + gap, b - gap)]
                    hi = [min(max(x, -head), head) for x in (a + gap, b - gap)]
                    if lo[1] - lo[0] < 0.02:
                        continue
                    v = [self.m.vert(self.at(side, *q)) for q in (
                        (lo[0], lift, z - tilt), (lo[1], lift, z + tilt), (hi[1], head, high), (hi[0], head, high),
                        (lo[0], foot - 0.02, z - tilt), (lo[1], foot - 0.02, z + tilt))]
                    self.m.face(v[:4] if hi[1] - hi[0] > 0.001 else v[:3], "slab")      # at a hip only a corner is left of it
                    self.m.face([v[4], v[5], v[1], v[0]], "slab")                # the cut foot, and the two flanks
                    if row == 0 or a < -8.0 or b > 8.0:                          # over the eave and past a hip its underside is seen from the ground
                        self.m.face([v[5], v[4], v[3], v[2]] if hi[1] - hi[0] > 0.001 else [v[5], v[4], v[3]], "slab")
                    self.m.face([v[4], v[0], v[3]], "slab")
                    self.m.face([v[1], v[5], v[2]], "slab")
        top = p["roof"][-1][0]
        self.stone(0, (0.34, 0.34, 0.26), 0.0, 0.0, top - 0.05, "slab", 0.02, 0.03, 1, 0.6)

    def cross(self) -> None:
        """A plain iron cross, bent by the years."""
        rng, z, tall = self.rng, self.p["roof"][-1][0], self.p["cross"]
        foot = self.warp(Vector((0, 0, z)))
        tip = foot + Vector((0.05, -0.03, tall))
        self.m.pole(foot, tip, 0.034, 0.026, "iron", rng, 5, 3, 0.012)
        mid = foot.lerp(tip, 0.66)
        self.m.pole(mid + Vector((-0.29, 0.0, 0.015)), mid + Vector((0.29, 0.0, -0.02)), 0.026, 0.024, "iron", rng, 5, 2, 0.008)

    def markers(self) -> dict[str, Vector]:
        p = self.p
        mouth = p["spring"] - BELL_HANGS
        front = self.at(0, -1.56, p["half"], p["floor"] - 1.35)
        return {"bell": self.warp(Vector((0, 0, mouth))), "beam": self.warp(Vector((0, 0, mouth + 1.0))), "belfry_lamp": self.warp(Vector((0, 0, mouth - 0.38))),
                "lantern": front, "high_lantern": self.at(0, p["half"], p["half"], p["spring"] - 0.20)}         # on the corner, its arm runs out between two sides


def build_bell_tower(p: dict) -> tuple[fm.Mesh, dict]:
    t = Tower(p)
    t.shaft()
    t.corners()
    t.dress()
    t.roof()
    t.cross()
    return t.m, t.markers()


fm.BUILDERS["bell_tower"] = build_bell_tower
fm.ORIGINS["bell_tower"] = "ground, the tower's axis; the front looks to Godot +Z"

if __name__ == "__main__":
    fm.main()
