"""The Dream's drowned church: a Gothic nave hung upside down over black water, as a kit of carved pieces.

    python tools/gd.py forge tools/forge/forge_dream_church.py content_src/models/dream_church.json          (every piece)
    python tools/gd.py forge tools/forge/forge_dream_church.py content_src/models/dream_church.json capital  (ids that begin with dream_capital)
    python tools/import/prop_materials.py

Writes assets/forged/props/dream_*.glb and .json. Deterministic. Metres, Z up here, Y up in the .glb.

Every piece is modelled as it hangs: heights are the true ones over the water (z 0), the church's paved floor lies overhead at 17, column bases
up there, capitals low, and the arches spring downward from 3.42 into the water, where the mirror closes them. What lies under the water or against another
stone is left out. The shapes are signed distances (sdf_kit.py): mouldings are drawn as sections and swept, leaves are drawn along a curve, and age is
taken from the edges.
"""
from __future__ import annotations

import math
import sys
import time
from pathlib import Path

import bpy  # noqa: F401  (gd.py runs a script in Blender when it finds this line)
import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
import forge_common as fc  # noqa: E402
import sdf_kit as sk  # noqa: E402
from sdf_kit import Field2, box2, box3, bump, curve_field, fbm, hash01, noise, octagon, plate, smax, smin, step  # noqa: E402

TOP = 17.0                       # the walking face of the floor overhead
SPRING = 3.42                    # where the arches begin, under the capitals
NECK = 4.95                      # where shaft and capital meet
WET = -0.10                      # nothing is built further down than this: the water is a mirror
BAY = 6.5                        # from column to column
SLOTS = {"dream_stone": "#5E5C57", "dream_ashlar": "#5A5853", "dream_wood": "#3A332C"}


# ---------------------------------------------------------------------------------------------------------- age

def aged(d, x, y, z, edge, seed: int, chip: float = 1.0):
    """Worn stone: edges rubbed round everywhere, eaten here and there, with a few larger chips; the faces a little uneven."""
    soft = step(fbm(x * 1.7, y * 1.7, z * 1.7, seed), -0.15, 0.45)
    bite = step(noise(x * 4.3, y * 4.3, z * 4.3, seed + 3), 0.45, 0.80)
    big = step(noise(x * 2.1, y * 2.1, z * 2.1, seed + 7), 0.62, 0.85)
    return d + edge * (0.002 + 0.006 * soft + chip * (0.016 * bite + 0.055 * big)) + 0.0025 * noise(x * 3.0, y * 3.0, z * 3.0, seed + 11)


def jagged(t, x, y, z, seed: int, rough: float = 0.16):
    """A break across a stone: distance beyond `t` = 0, in a few big splinters."""
    k = 0.45 / rough
    a = noise(x * k, y * k, z * k, seed)
    b = np.abs(noise(x * k * 2.3, y * k * 2.3, z * k * 2.3, seed + 9))
    return (t + rough * a - rough * 0.6 * b) * 0.72


def smooth_line(points: list[tuple[float, float]], per: int = 10) -> np.ndarray:
    """A soft line through the points (Catmull and Rom)."""
    p = np.asarray([points[0]] + list(points) + [points[-1]], float)
    out = []
    for i in range(1, len(p) - 2):
        for k in range(per):
            t = k / per
            out.append(0.5 * (2 * p[i] + (p[i + 1] - p[i - 1]) * t + (2 * p[i - 1] - 5 * p[i] + 4 * p[i + 1] - p[i + 2]) * t * t
                              + (3 * p[i] - p[i - 1] - 3 * p[i + 1] + p[i + 2]) * t ** 3))
    out.append(p[-2])
    return np.asarray(out)


# --------------------------------------------------------------------------------------------------------- column

def _plan(x, y):
    """A clustered pier: a round core, four stout shafts to the sides, four thin ones between."""
    d = np.hypot(x, y) - 0.45
    a, b = np.maximum(np.abs(x), np.abs(y)), np.minimum(np.abs(x), np.abs(y))
    d = smin(d, np.hypot(a - 0.46, b) - 0.19, 0.02)
    return smin(d, np.hypot(a - 0.345, b - 0.345) - 0.105, 0.02)


PLAN = None


def plan() -> Field2:
    global PLAN
    if PLAN is None:
        PLAN = Field2(_plan, (-1.3, -1.3), (1.3, 1.3), 0.005)
    return PLAN


def _roll(p, z, out: float, at: float, r: float):
    return np.hypot(p - out, z - at) - r


def column(p: dict) -> list[sk.Part]:
    seed = p["seed"]
    pl = plan()
    joints = [5.85, 6.95, 9.75, 10.9, 13.3]
    rings = [8.35, 12.15]

    def f(x, y, z):
        drum = np.zeros(x.shape, np.int32)
        for j in joints + rings:
            drum += z > j
        dx, dy = (hash01(drum, seed) - 0.5) * 0.014, (hash01(drum, seed + 1) - 0.5) * 0.014
        q = pl.at(x + dx, y + dy)
        h = TOP - z
        d = q + 0.0
        for j in joints:
            d = d + 0.016 * bump(z, j, 0.02)
        d = d + 0.006 * step(fbm(x * 2.1, y * 2.1, z * 0.9, seed), 0.0, 0.5)
        for r in rings:                                                          # shaft rings: a stout roll between two fine ones on a collar
            ring = np.minimum(np.minimum(_roll(q, z, 0.045, r, 0.072), _roll(q, z, 0.022, r - 0.125, 0.036)), _roll(q, z, 0.022, r + 0.125, 0.036))
            ring = np.minimum(ring, np.maximum(q - 0.024, np.abs(z - r) - 0.185))
            d = np.minimum(d, ring + 0.05 * step(noise(x * 3.3, y * 3.3, z * 3.3, seed + 4), 0.45, 0.8))
        # the base: two steps of eight sides, then a wide roll, a hollow and a small roll
        o1, o2 = octagon(x, y, 1.06), octagon(x, y, 0.93)
        foot = np.minimum(plate(o1, h - 0.21, 0.21, 0.05), plate(o2, h - 0.52, 0.16, 0.03))
        mould = np.minimum(_roll(q, h, 0.150, 0.775, 0.105), _roll(q, h, 0.050, 1.055, 0.058))
        mould = np.minimum(mould, np.maximum(q - 0.10 + 0.9 * np.clip(h - 0.86, 0, 0.2), np.abs(h - 0.88) - 0.14))
        mould = np.minimum(mould, np.maximum(q - 0.035, np.abs(h - 1.12) - 0.05))
        d = np.minimum(d, np.minimum(foot + 0.02 * step(noise(x * 2.0, y * 2.0, z * 2.0, seed + 6), 0.2, 0.7), mould))
        d = np.maximum(d, np.maximum(NECK - z, z - TOP))
        return d + 0.002 * noise(x * 3.0, y * 3.0, z * 3.0, seed + 11)

    part = sk.carve(f, (-1.12, -1.12, NECK), (1.12, 1.12, TOP), 0.0125, p["triangles"], "dream_stone")
    return [part.without(lambda c, n: ((c[:, 2] > TOP - 0.02) & (n[:, 2] > 0.8)) | ((c[:, 2] < NECK + 0.02) & (n[:, 2] < -0.8)))]


# -------------------------------------------------------------------------------------------------------- capital

def _sector(x, y, n: int, turn: float):
    """Folds the plane into one of n equal slices: along its middle, across it, and which one."""
    a = np.arctan2(y, x) - turn
    w = 2 * math.pi / n
    k = np.round(a / w)
    b = a - k * w
    r = np.hypot(x, y)
    return r * np.cos(b), r * np.sin(b), np.mod(k, n)


class Leaf:
    """A stiff Gothic leaf that climbs along a curve (out from the middle, height) and rolls over at its tip into a bud."""

    def __init__(self, points: list[tuple[float, float]], wide: float, lobes: int, bud: float, lo, hi) -> None:
        line = smooth_line(points)
        self.field = curve_field(line, lo, hi, 0.006)
        self.length = float(np.hypot(*(line[1:] - line[:-1]).T).sum())
        self.wide, self.lobes, self.bud, self.tip = wide, lobes, bud, line[-1]

    def at(self, u, v, h, gain, thick: float = 1.0):
        n = -self.field.at(u, h, 1)                                             # positive on the outer face
        s = self.field.at(u, h, 2) / self.length
        t = np.clip(s, 0.0, 1.0)
        shape = (0.50 + 0.50 * np.maximum(np.sin(np.pi * np.clip(t * 1.05 + 0.02, 0, 1)), 0) ** 0.8) * (1.0 - 0.62 * step(t, 0.74, 0.98))
        w = 2 * np.pi * (self.lobes * t + 0.15)                                  # lobes that rise slowly and fall back: they point up the leaf
        lobe = 0.5 - 0.5 * np.cos(w - 0.55 * np.sin(w))
        half = self.wide * gain * shape * (0.68 + 0.32 * lobe)
        q = np.clip(np.abs(v) / np.maximum(half, 0.01), 0, 1.3)
        valley = bump(np.mod(self.lobes * t - 0.75 * q + 0.15, 1.0), 0.0, 0.16) + bump(np.mod(self.lobes * t - 0.75 * q + 0.15, 1.0), 1.0, 0.16)
        body = (0.020 + 0.022 * (1 - np.minimum(q, 1) ** 2) + 0.020 * bump(v, 0.0, 0.030) - 0.016 * valley * step(q, 0.18, 0.45)) * thick
        body = np.maximum(body, 0.0135) * step(s, -0.02, 0.10)                    # thinner than two steps of the grid it would come out in holes
        lift = 0.075 * q * q * step(t, 0.05, 0.5) - 0.018 * bump(q, 0.30, 0.25)     # the edges stand off the bell, a channel runs beside the rib
        d = smax(np.abs(n - lift) - body, np.abs(v) - half, 0.014)
        d = np.maximum(d, (-s) * self.length) * 0.74
        # the bud: a middle knob and two side lobes, folded under
        u0, h0 = self.tip
        r = self.bud * gain
        knob = np.sqrt((u - u0) ** 2 + (h - h0) ** 2 + v * v) - r
        side = np.sqrt((u - u0 + 0.25 * r) ** 2 + (h - h0 - 0.45 * r) ** 2 + (np.abs(v) - 0.95 * r) ** 2) - 0.72 * r
        low = np.sqrt((u - u0 + 0.75 * r) ** 2 + (h - h0 + 0.55 * r) ** 2 + v * v) - 0.66 * r
        return smin(d, np.minimum(np.minimum(knob, side), low), 0.012)


def capital(p: dict) -> list[sk.Part]:
    """Modelled upright (h from the neck to the slab) and hung: h runs down from NECK to SPRING."""
    seed = p["seed"]
    pl = plan()
    box = ((0.45, -0.1), (1.35, 1.6))
    upper = Leaf([(0.665, 0.20), (0.680, 0.52), (0.745, 0.78), (0.885, 0.985), (1.035, 1.045), (1.125, 0.985), (1.115, 0.895), (1.045, 0.865)], 0.235, 4, 0.080, *box)
    lower = Leaf([(0.650, 0.115), (0.685, 0.30), (0.755, 0.49), (0.865, 0.61), (0.965, 0.61), (1.000, 0.54), (0.950, 0.485)], 0.240, 3, 0.066, *box)
    bell = curve_field(smooth_line([(0.62, -0.1), (0.615, 0.2), (0.625, 0.6), (0.70, 0.95), (0.86, 1.20), (0.95, 1.30)]), *box)

    def f(x, y, z):
        h = NECK - z
        r = np.hypot(x, y)
        d = -bell.at(r, h, 1) * 0.95
        d = np.where(r < 0.45, r - 0.6, d)
        d = np.minimum(d, np.maximum(pl.at(x, y), h - 0.10))
        d = np.minimum(d, _roll(pl.at(x, y), h, 0.040, 0.055, 0.055))              # the neck's roll
        for leaf, count, turn, salt in ((lower, 8, 0.0, 1), (upper, 8, math.pi / 8, 2)):
            u, v, k = _sector(x, y, count, turn)
            g = 0.93 + 0.14 * hash01(k, seed + salt)
            lean = (hash01(k, seed + 5 * salt) - 0.5) * 0.05
            leafd = leaf.at(u, v + lean * step(h, 0.2, 1.0), h + (g - 1.0) * 0.25, g)
            broken = hash01(k, seed + 9 * salt) < p["broken"]                       # a bud lost
            cut = jagged(u - 0.90 + 0.05 * hash01(k, seed + 3), x, y, z, seed + 21, 0.05)
            leafd = np.where(broken, np.maximum(leafd, cut), leafd)
            d = smin(d, leafd, 0.012)
        # the slab: a hollow, a fillet and a worn roll, eight-sided
        o = octagon(x, y, 1.0)
        slab = np.maximum(o - 0.035, np.abs(h - 1.445) - 0.085)
        slab = np.minimum(slab, np.hypot(np.maximum(o + 0.02, 0), h - 1.46) - 0.075)
        neck = np.maximum(o + 0.075 - 0.9 * np.clip(h - 1.24, 0, 0.14), np.abs(h - 1.30) - 0.085)
        e = np.clip(1.0 - np.abs(o - 0.03) / 0.07, 0, 1)
        slab = np.minimum(slab, neck)
        slab = slab + e * (0.006 + 0.045 * step(noise(x * 2.9, y * 2.9, z * 2.9, seed + 13), 0.50, 0.80))
        d = np.minimum(d, slab)
        d = np.maximum(d, np.maximum(-h, h - (NECK - SPRING)))
        return d + 0.0025 * noise(x * 4.0, y * 4.0, z * 4.0, seed + 17)

    part = sk.carve(f, (-1.22, -1.22, SPRING), (1.22, 1.22, NECK), 0.0085, p["triangles"], "dream_stone")
    return [part.without(lambda c, n: (c[:, 2] > NECK - 0.02) & (n[:, 2] > 0.8))]


# ---------------------------------------------------------------------------------------------------------- arches

ARCH_IN = 0.92                                                                   # from the column's axis to the arch's inner line
ARCH_R = 1.15 * (BAY - 2 * ARCH_IN)
ARCH_DEEP = 0.80


def _arch_section(u, q):
    """Half the section of an arcade arch: u across the wall, q from the inner line outward. Three orders with rolls and hollows."""
    u = np.abs(u)
    d = np.hypot(u, q - 0.125) - 0.118                                             # the soffit's roll with its fillet
    d = np.minimum(d, box2(u, q - 0.06, 0.036, 0.075))
    d = np.minimum(d, box2(u, q - 0.52, 0.135, 0.32))
    two = np.maximum(box2(u, q - 0.58, 0.315, 0.27), 0.085 - np.hypot(u - 0.175, q - 0.315))
    d = np.minimum(d, two)
    d = np.minimum(d, np.hypot(u - 0.268, q - 0.325) - 0.078)
    three = np.maximum(box2(u, q - 0.68, 0.475, 0.15), 0.075 - np.hypot(u - 0.345, q - 0.53))
    d = np.minimum(d, three)
    d = np.minimum(d, np.hypot(u - 0.415, q - 0.555) - 0.070)
    return d


SECTION = None


def _leg(p: dict, side: float, seed: int, cut: float | None) -> list[sk.Part]:
    """One leg of an arch: from the capital at y 0 down into the water. `side` turns it to the other column. `cut`: broken off after that many metres."""
    global SECTION
    if SECTION is None:
        SECTION = Field2(_arch_section, (-0.62, -0.2), (0.62, 1.0), 0.004)
    sec = SECTION
    centre = ARCH_IN + ARCH_R

    def ring(x, y, z):
        r = np.hypot(centre - y, SPRING - z)
        phi = np.arctan2(SPRING - z, centre - y)
        s = ARCH_R * phi
        k = np.floor(s / 0.43)
        return r - ARCH_R, s, k

    def f(x, y, z):
        q, s, k = ring(x, y, z)
        q = q + (hash01(k, seed) - 0.5) * 0.012
        u = x + (hash01(k, seed + 1) - 0.5) * 0.014
        d = sec.at(u, q)
        e = sec.edge(u, q)
        d = aged(d, x, y, z, e, seed, 1.15)
        off = np.abs(s / 0.43 - np.round(s / 0.43)) * 0.43
        d = d + 0.013 * bump(off, 0.0, 0.016) * step(s, 0.1, 0.3)
        if cut is not None:
            d = np.maximum(d, jagged(s - cut + 0.18 * (q - 0.4), x, y, z, seed + 31, 0.20))
        return np.maximum(d, np.maximum(z - SPRING, WET - z))

    parts = [sk.carve(f, (-0.55, 0.0, WET), (0.55, 2.35, SPRING), 0.012, p["triangles"], "dream_stone")]

    def web(x, y, z):
        q, s, _ = ring(x, y, z)
        course = np.floor(z / 0.36)
        row = np.floor(y / 0.42 + 0.5 * np.mod(course, 2.0))
        low = p["web"] + 0.50 * (hash01(np.floor(y / 0.40), seed + 5) - 0.35) * step(y, 0.02, 0.2) - 0.25 * step(y, 0.3, 1.2)
        d = np.maximum(np.abs(x) - 0.235 - 0.010 * hash01(row * 13 + course, seed + 2), ARCH_DEEP - 0.12 - q)
        d = np.maximum(d, low - z + 0.10 * fbm(x * 4.0, y * 4.0, z * 4.0, seed + 6))
        joint = np.abs(z / 0.36 - np.round(z / 0.36)) * 0.36
        d = d + 0.010 * bump(joint, 0.0, 0.016)
        return np.maximum(np.maximum(d, z - SPRING), -y) * 0.85

    if cut is None or cut > 1.0:
        parts.append(sk.carve(web, (-0.3, 0.0, 0.6), (0.3, 1.5, SPRING), 0.014, p["web_triangles"], "dream_ashlar"))
    hidden = lambda c, n: ((c[:, 2] > SPRING - 0.02) & (n[:, 2] > 0.8)) | ((c[:, 2] < WET + 0.02) & (n[:, 2] < -0.8)) | ((c[:, 1] < 0.015) & (n[:, 1] < -0.8))
    parts = [q.without(hidden) for q in parts]
    if side < 0:
        turn = np.diag([-1.0, -1.0, 1.0])
        parts = [q.moved(turn, (0, 0, 0)) for q in parts]
    return parts


def arch(p: dict) -> list[sk.Part]:
    """From column to column along the wall (y 0 is the middle of the bay)."""
    half = np.array([0, -BAY / 2, 0.0])
    out = [q.moved(np.eye(3), half) for q in _leg(p, 1.0, p["seed"], None)]
    cut = p.get("cut")
    out += [q.moved(np.eye(3), -half) for q in _leg(p, -1.0, p["seed"] + 40, cut)]
    if cut is not None:                                                          # the piece that broke off still floats there, turned a little
        lost = _fragment(p, p["seed"] + 60, cut + p["gap"])
        a = math.radians(p["drift_deg"])
        turn = np.array([[1, 0, 0], [0, math.cos(a), -math.sin(a)], [0, math.sin(a), math.cos(a)]]) @ np.diag([-1.0, -1.0, 1.0])
        middle = lost.v.mean(0)
        out.append(lost.moved(np.eye(3), -middle).moved(turn, middle * np.array([-1, -1, 1]) + np.array(p["drift"]) - half))
    return out


def _fragment(p: dict, seed: int, start: float) -> sk.Part:
    sec = SECTION
    centre = ARCH_IN + ARCH_R

    def f(x, y, z):
        r = np.hypot(centre - y, SPRING - z)
        s = ARCH_R * np.arctan2(SPRING - z, centre - y)
        q = r - ARCH_R
        d = aged(sec.at(x, q), x, y, z, sec.edge(x, q), seed, 1.3)
        d = np.maximum(d, jagged(start - s, x, y, z, seed + 31, 0.18))
        return np.maximum(d, jagged(s - start - p["lost"], x, y, z, seed + 37, 0.18))

    return sk.carve(f, (-0.55, -0.1, WET - 1.2), (0.55, 2.8, SPRING), 0.013, p["lost_triangles"], "dream_stone")


# ----------------------------------------------------------------------------------------------- ribs of the aisles

RIB_FROM = 0.52                                                                  # from the corner's axis, along the ribs' way
RIB_WAY = math.hypot(2.4, 3.25)                                                  # from a corner to the middle of an aisle bay
BOSS_Z = 0.74


def _rib_section(u, q):
    """A rib: a pointed roll at the inside (q 0), hollows, a square back."""
    u = np.abs(u)
    d = np.hypot(u, q - 0.085) - 0.078
    d = np.minimum(d, box2(u, q - 0.05, 0.026, 0.055))
    back = np.maximum(box2(u, q - 0.245, 0.135, 0.105), 0.075 - np.hypot(u - 0.115, q - 0.115))
    d = np.minimum(d, back)
    return np.minimum(d, box2(u, q - 0.2, 0.05, 0.12))


def _rib_line(short: float = 0.0) -> np.ndarray:
    n = 48
    reach, fall = RIB_WAY - RIB_FROM - short, SPRING - BOSS_Z
    return np.array([(RIB_FROM + reach * (1 - math.cos(a)), SPRING - fall * math.sin(a)) for a in np.linspace(0, math.pi / 2, n)])


def _rib_part(seed: int, triangles: int, cut: float | None, z_low: float = 0.3) -> sk.Part:
    """A diagonal rib along +x, from its springing at a corner to the boss, or broken off after `cut` metres."""
    line = curve_field(_rib_line(), (-0.5, 0.0), (4.3, 3.7), 0.01)
    sec = Field2(_rib_section, (-0.3, -0.15), (0.3, 0.5), 0.003)

    def f(x, y, z):
        q = -line.at(x, z, 1)                                                    # outward, down and away from the vault's room
        s = line.at(x, z, 2)
        k = np.floor(s / 0.62)
        w = y + (hash01(k, seed) - 0.5) * 0.012
        d = aged(sec.at(w, q), x, y, z, sec.edge(w, q), seed, 0.7)
        off = np.abs(s / 0.62 - np.round(s / 0.62)) * 0.62
        d = d + 0.010 * bump(off, 0.0, 0.014) * step(s, 0.1, 0.3)
        if cut is not None:
            d = np.maximum(d, jagged(s - cut, x, y, z, seed + 3, 0.13))
        return np.maximum(np.maximum(d, z - SPRING), x - (RIB_WAY - 0.14))

    x_end = RIB_WAY if cut is None else min(RIB_WAY, RIB_FROM + 0.9 * cut + 0.3)
    return sk.carve(f, (RIB_FROM - 0.45, -0.17, z_low if cut is None else SPRING - cut - 0.25), (x_end, 0.17, SPRING), 0.0095, triangles, "dream_stone")


def rib(p: dict) -> list[sk.Part]:
    part = _rib_part(p["seed"], p["triangles"], p.get("cut"))
    return [part.without(lambda c, n: ((c[:, 2] > SPRING - 0.015) & (n[:, 2] > 0.8)) | ((c[:, 0] > RIB_WAY - 0.16) & (n[:, 0] > 0.8)))]


def boss(p: dict) -> list[sk.Part]:
    """The keystone of an aisle vault, its carved face upward: two whorls of leaves round a bud."""
    seed = p["seed"]
    box = ((-0.05, -0.2), (0.55, 0.45))
    outer = Leaf([(0.10, 0.055), (0.20, 0.10), (0.30, 0.10), (0.375, 0.045), (0.375, -0.02), (0.33, -0.04)], 0.135, 2, 0.040, *box)
    inner = Leaf([(0.06, 0.12), (0.12, 0.175), (0.18, 0.175), (0.215, 0.13), (0.20, 0.10)], 0.090, 1, 0.030, *box)

    def f(x, y, z):
        h = z - BOSS_Z
        r = np.hypot(x, y)
        d = np.maximum(np.hypot(r, np.maximum(h + 0.02, 0) * 2.4) - 0.31, -(h + 0.33)) * 0.8
        d = np.minimum(d, np.hypot(r - 0.33, h + 0.07) - 0.052)                   # its rim
        d = np.minimum(d, np.maximum(r - 0.30 + 0.9 * np.clip(-h - 0.12, 0, 0.3), np.abs(h + 0.2) - 0.14))
        for leaf, count, turn, salt in ((outer, 8, 0.0, 1), (inner, 6, 0.3, 2)):
            u, v, k = _sector(x, y, count, turn)
            g = 0.93 + 0.14 * hash01(k, seed + salt)
            d = smin(d, leaf.at(u, v, h, g, 0.62), 0.008)
        d = smin(d, np.sqrt(r * r + (h - 0.13) ** 2) - 0.062, 0.012)
        return d + 0.002 * noise(x * 6, y * 6, z * 6, seed)

    return [sk.carve(f, (-0.46, -0.46, BOSS_Z - 0.36), (0.46, 0.46, BOSS_Z + 0.30), 0.005, p["triangles"], "dream_stone")]


# --------------------------------------------------------------------------------------------- piers of the outer wall

def _pier_plan(x, y):
    """Against the outer wall: a square back, a stout half shaft into the aisle (-x), a thin one on each side."""
    d = box2(x - 0.18, y, 0.30, 0.40)
    d = smin(d, np.hypot(x + 0.16, y) - 0.20, 0.02)
    a = np.abs(y)
    d = smin(d, np.hypot(x + 0.05, a - 0.33) - 0.105, 0.02)
    return smin(d, np.hypot(x - 0.18, a - 0.42) - 0.12, 0.02)


def pier(p: dict) -> list[sk.Part]:
    """The church's outer row, seen from inside only: x runs outward. Under its capital the ribs broke off short."""
    seed = p["seed"]
    pl = Field2(_pier_plan, (-1.0, -1.1), (1.0, 1.1), 0.006)
    sec = Field2(_rib_section, (-0.3, -0.15), (0.3, 0.5), 0.004)
    line = curve_field(_rib_line(), (-0.8, 0.0), (4.3, 3.7), 0.015)
    joints = [5.2, 6.4, 7.7, 10.6, 12.2]

    def f(x, y, z):
        q = pl.at(x, y)
        h = TOP - z
        d = q + 0.0
        for j in joints:
            d = d + 0.014 * bump(z, j, 0.02)
        ring = np.minimum(_roll(q, z, 0.035, 9.1, 0.065), np.maximum(q - 0.022, np.abs(z - 9.1) - 0.13))
        d = np.minimum(d, ring)
        foot = np.minimum(np.maximum(q - 0.24, np.abs(h - 0.3) - 0.3), np.minimum(_roll(q, h, 0.12, 0.70, 0.095), _roll(q, h, 0.04, 0.92, 0.05)))
        d = np.minimum(d, foot)
        # a plain moulded capital: roll, bell, slab
        k = z - SPRING
        bell = np.maximum(q - 0.24 * (1.0 - step(k, 0.22, 0.62)) ** 1.5, np.abs(k - 0.42) - 0.24)
        slab = np.minimum(np.maximum(q - 0.27, np.abs(k - 0.20) - 0.05), np.minimum(_roll(q, k, 0.25, 0.095, 0.085), np.maximum(q - 0.25, np.abs(k - 0.09) - 0.09)))
        slab = slab + 0.05 * step(noise(x * 2.7, y * 2.7, z * 2.7, seed + 5), 0.45, 0.8)
        d = np.minimum(d, np.minimum(np.minimum(bell, slab), _roll(q, k, 0.035, 0.80, 0.05)))
        d = np.maximum(d, np.maximum(SPRING - z, h * -1.0))
        # stumps of ribs
        for n, a in enumerate((math.pi, math.pi - 0.934, math.pi + 0.934)):
            u, w = x * math.cos(a) + y * math.sin(a), -x * math.sin(a) + y * math.cos(a)
            s = line.at(u + 0.42, z, 2)
            stump = np.maximum(sec.at(w, -line.at(u + 0.42, z, 1)), jagged(s - p["stumps"][n], x, y, z, seed + n, 0.14))
            d = np.minimum(d, np.maximum(stump, z - SPRING - 0.02))
        return d + 0.0025 * noise(x * 3, y * 3, z * 3, seed + 11)

    part = sk.carve(f, (-1.0, -0.9, SPRING - 1.3), (0.5, 0.9, TOP), 0.0145, p["triangles"], "dream_stone")
    return [part.without(lambda c, n: ((c[:, 2] > TOP - 0.03) & (n[:, 2] > 0.8)) | ((c[:, 0] > 0.42) & (n[:, 0] > 0.8)))]


# ------------------------------------------------------------------------------------------------- hanging tracery

def _strokes(d, half: float):
    return np.abs(d) - half


def _pointed(u, v, half: float, r: float):
    """Distance to a pointed arch that opens upward from v 0: negative inside. Below v 0 a straight shaft."""
    c = r - half
    d = np.hypot(np.abs(u) + c, np.maximum(v, 0.0)) - r
    return np.where(v > 0, d, np.abs(u) - half)


def _foils(u, v, n: int, r: float, turn: float):
    """Inside a circle of radius r: n round lobes. Negative inside the lobes."""
    a = np.arctan2(v, u) - turn
    w = 2 * math.pi / n
    b = a - np.round(a / w) * w
    q = np.hypot(u, v)
    x, y = q * np.cos(b), q * np.sin(b)
    s = math.sin(math.pi / n)
    lobe = r * s / (1 + s) * 1.05
    return np.minimum(np.hypot(x - (r - lobe), y) - lobe, q - (r - lobe) * 0.62)


WIN_HALF, WIN_SPRING, WIN_R, WIN_SILL = 2.62, 6.15, 5.05, 12.45


def _window_drawings():
    """Three drawings of the window in its plane (u across, v downward from the spring of its arch): the frame's inner line, bars, cusped plates."""
    wide = WIN_HALF - 0.16
    light = 2 * wide / 3

    def f(u, v):
        hole = _pointed(u, v, wide, WIN_R - 0.16)
        bars = np.full(u.shape, 9.0)
        cusps = np.full(u.shape, 9.0)
        for k in (-1, 0, 1):
            w = u - k * light
            head = _pointed(w, v - 0.12, light / 2, light * 0.98)
            bars = np.minimum(bars, _strokes(head, 0.058))
            # a trefoil in each light's head: two lobes at the sides, a pointed one in the middle
            tre = np.minimum(np.hypot(np.abs(w) - 0.36, v - 0.30) - 0.385, np.hypot(w, v - 0.78) - 0.37)
            tre = np.minimum(tre, np.maximum(np.abs(w) - 0.72, v - 0.12))
            cusps = np.minimum(cusps, np.maximum(head, -tre))
        for cu, cv, r, n, turn in ((-0.86, 2.02, 0.74, 4, math.pi / 4), (0.86, 2.02, 0.74, 4, math.pi / 4), (0.0, 3.17, 0.62, 3, math.pi / 2), (0.0, 1.62, 0.0, 0, 0)):
            if n == 0:
                continue
            c = np.hypot(u - cu, v - cv) - r
            bars = np.minimum(bars, _strokes(c, 0.056))
            cusps = np.minimum(cusps, np.maximum(c, -_foils(u - cu, v - cv, n, r - 0.05, turn)))
        bars = np.maximum(bars, hole - 0.03)
        cusps = np.maximum(cusps, hole)
        return bars, cusps, hole

    lo, hi = (-3.4, -6.6), (3.4, 5.2)
    one = Field2(lambda u, v: f(u, v)[0], lo, hi, 0.008)
    two = Field2(lambda u, v: f(u, v)[1], lo, hi, 0.008)
    three = Field2(lambda u, v: f(u, v)[2], lo, hi, 0.008)
    return one, two, three


def window(p: dict) -> list[sk.Part]:
    """A window of the outer wall between two piers, in the plane x 0, y across: sill overhead, three lights, its cusped head pointing down at the water."""
    seed = p["seed"]
    bars, cusps, hole = _window_drawings()

    def f(x, y, z):
        v = WIN_SPRING - z
        x = x + 0.02 * noise(y * 0.7, z * 0.7, y * 0, seed)
        b, c, o = bars.at(y, v), cusps.at(y, v), hole.at(y, v)
        d = plate(b, x, 0.135, 0.055)
        d = np.minimum(d, plate(c, x, 0.062, 0.035))
        d = np.minimum(d, np.hypot(b + 0.03, np.abs(x) - 0.125) - 0.036)          # a fine roll on the face of every bar
        # the frame: two orders, the outer one with a roll on its edge
        frame = np.maximum(np.abs(o - 0.085) - 0.10, np.abs(x) - 0.20)
        frame = np.minimum(frame, np.maximum(np.abs(o - 0.22) - 0.10, np.abs(x) - 0.27))
        frame = np.minimum(frame, np.hypot(o - 0.14, np.abs(x) - 0.235) - 0.052)
        d = np.minimum(d, frame)
        e = np.clip(1.2 - np.abs(np.abs(x) - 0.14) / 0.06, 0, 1)
        d = d + e * (0.003 + 0.022 * step(noise(x * 3.9, y * 3.9, z * 3.9, seed + 3), 0.5, 0.85))
        joint = np.abs(v / 0.95 - np.round(v / 0.95)) * 0.95
        d = d + 0.008 * bump(joint, 0.0, 0.015)
        for hy, hz, r in p.get("holes", []):                                     # what the years knocked out
            gone = r - np.hypot(y - hy, z - hz)
            d = np.maximum(d, jagged(gone, x, y, z, seed + 9, 0.22))
        return np.maximum(d, z - WIN_SILL)

    part = sk.carve(f, (-0.32, -2.95, WIN_SPRING - 4.75), (0.32, 2.95, WIN_SILL), 0.0165, p["triangles"], "dream_stone")
    return [part.without(lambda c, n: (c[:, 2] > WIN_SILL - 0.03) & (n[:, 2] > 0.8))]


def wall(p: dict) -> list[sk.Part]:
    """The outer wall under a window (overhead here), from its sill to the floor; or what is left of it where the window has gone."""
    seed = p["seed"]
    low = p["low"]

    def f(x, y, z):
        row = np.floor((z - 0.1) / 0.42)
        col = np.floor(y / 0.62 + 0.5 * np.mod(row, 2.0))
        block = hash01(col * 7 + row * 31, seed)
        d = np.maximum(np.abs(x) - 0.24 - 0.016 * block, np.abs(y) - BAY / 2 + 0.30)
        if p["ragged"] > 0:                                                      # whole blocks fell out, and the lowest left are worn
            zc, yc = (row + 0.5) * 0.42 + 0.1, (col + 0.5 - 0.5 * np.mod(row, 2.0)) * 0.62
            line = low + p["ragged"] * (0.75 * np.cos(yc * 1.1 + seed) ** 2 + 0.45 * block)
            d = np.where(zc > line, d + 0.05 * step(line + 0.5 - z, 0.0, 0.5) * step(noise(x * 3, y * 3, z * 3, seed + 1), 0.0, 0.6), 0.03)
        else:
            d = np.maximum(d, low - z)
            sill = np.maximum(np.abs(x) - 0.36, np.abs(z - low - 0.14) - 0.13)     # the sill's slab, its drip a roll
            sill = np.minimum(sill, np.hypot(np.abs(x) - 0.33, z - low - 0.09) - 0.07)
            sill = np.maximum(sill, np.abs(y) - BAY / 2 + 0.34) + 0.05 * step(noise(x * 2.4, y * 2.4, z * 2.4, seed + 6), 0.5, 0.8)
            d = np.minimum(d, sill)
        jz = np.abs((z - 0.1) / 0.42 - np.round((z - 0.1) / 0.42)) * 0.42
        d = d + 0.010 * bump(jz, 0.0, 0.02)
        return np.maximum(d, z - TOP)

    part = sk.carve(f, (-0.42, -BAY / 2, low - 0.1), (0.42, BAY / 2, TOP), 0.024, p["triangles"], "dream_ashlar")
    return [part.without(lambda c, n: (c[:, 2] > TOP - 0.03) & (n[:, 2] > 0.8))]


# ------------------------------------------------------------------------------------------------------ the end wall

ROSE_Z = 8.6
ROSE_IN, ROSE_OUT = 4.05, 4.72


def _rose_drawings():
    """The rose in its plane, a twelfth part of it drawn (a round the middle, r outward)."""
    def f(u, v):
        r = np.hypot(u, v)
        a = np.arctan2(v, u)
        w = math.pi / 6
        b = a - np.round(a / w) * w                                              # 0 in the middle of a petal
        x, y = r * np.cos(b), r * np.sin(b)
        c = (np.floor(a / w) + 0.5) * w                                          # and on the spoke between two
        xs, ys = r * np.cos(a - c), r * np.sin(a - c)
        eye = r - 0.86
        bars = _strokes(eye, 0.075)
        spoke = np.maximum(np.abs(ys) - 0.052, np.maximum(0.86 - xs, xs - 2.72))
        bars = np.minimum(bars, spoke)
        head_r = 2.62 * math.sin(w / 2)
        head = np.where(x > 2.62 * math.cos(w / 2), np.hypot(x - 2.62 * math.cos(w / 2), y) - head_r, 9.0)
        petal = np.minimum(head, np.maximum(np.maximum(np.abs(ys) * -1.0, x - 2.62 * math.cos(w / 2)), 0.86 - r))
        bars = np.minimum(bars, np.where(x > 2.50, _strokes(np.hypot(x - 2.53, y) - head_r, 0.052), 9.0))
        ring = np.hypot(xs - 3.50, ys) - 0.555
        bars = np.minimum(bars, _strokes(ring, 0.052))
        small = np.hypot(x - 3.635, y) - 0.385
        bars = np.minimum(bars, _strokes(small, 0.045))
        bars = np.maximum(bars, r - ROSE_IN - 0.05)
        # plates with foils cut through them
        cusps = np.maximum(eye, -_foils(u, v, 6, 0.80, 0.0))
        cusps = np.minimum(cusps, np.maximum(ring, -_foils(xs - 3.50, ys, 4, 0.505, math.pi / 4)))
        cusps = np.minimum(cusps, np.maximum(small, -_foils(x - 3.635, y, 3, 0.34, math.pi)))
        inside = np.maximum(np.hypot(x - 2.53, y) - head_r, 2.40 - x)
        tre = np.minimum(np.hypot(x - 2.60, np.abs(y) - 0.315) - 0.315, np.hypot(x - 2.93, y) - 0.30)
        tre = np.minimum(tre, np.maximum(np.abs(y) - 0.62, x - 2.52))
        cusps = np.minimum(cusps, np.maximum(inside, -tre))
        cusps = np.minimum(cusps, bars - 0.035)                                  # a thin second order behind every bar
        return bars, cusps
    lo, hi = (-4.3, -4.3), (4.3, 4.3)
    return Field2(lambda u, v: f(u, v)[0], lo, hi, 0.008), Field2(lambda u, v: f(u, v)[1], lo, hi, 0.008)


def rose(p: dict) -> list[sk.Part]:
    """The wheel window of the end wall, about 9 m across, in the plane y 0: twelve petals round a six-foiled eye, quatrefoils between their heads."""
    seed = p["seed"]
    bars, cusps = _rose_drawings()

    def tracery(x, y, z):
        u, v = x, z - ROSE_Z
        y = y + 0.03 * noise(u * 0.5, v * 0.5, u * 0, seed)
        b, c = bars.at(u, v), cusps.at(u, v)
        d = plate(b, y, 0.15, 0.06)
        d = np.minimum(d, np.hypot(b + 0.028, np.abs(y) - 0.142) - 0.036)
        d = np.minimum(d, plate(c, y, 0.07, 0.04))
        e = np.clip(1.2 - np.abs(np.abs(y) - 0.15) / 0.06, 0, 1)
        d = d + e * (0.003 + 0.022 * step(noise(x * 3.3, y * 3.3, z * 3.3, seed + 3), 0.5, 0.85))
        for hx, hz, r in p["holes"]:
            d = np.maximum(d, jagged(r - np.hypot(x - hx, z - hz), x, y, z, seed + 9, 0.24))
        return np.maximum(d, np.hypot(u, v) - ROSE_IN - 0.10)

    def rim(x, y, z):
        """Three round orders one behind the other, with a row of carved balls in the hollow."""
        u, v = x, z - ROSE_Z
        r = np.hypot(u, v)
        a = np.abs(y)
        d = box2(r - 4.20, y, 0.14, 0.24)
        d = np.minimum(d, box2(r - 4.46, y, 0.14, 0.36))
        d = np.minimum(d, box2(r - 4.72, y, 0.14, 0.46))
        d = np.minimum(d, np.hypot(r - 4.09, a - 0.22) - 0.062)
        d = np.minimum(d, np.hypot(r - 4.345, a - 0.335) - 0.066)
        d = np.minimum(d, np.hypot(r - 4.60, a - 0.445) - 0.072)
        w = math.pi / 24
        t = np.arctan2(v, u)
        b = (t / w - np.round(t / w)) * w * r
        ball = np.sqrt((r - 4.47) ** 2 + b * b + (a - 0.385) ** 2) - 0.072
        lost = hash01(np.round(t / w) + 60, seed) < 0.18
        d = np.minimum(d, np.where(lost, 9.0, ball))
        k = np.abs(t / (2 * w) - np.round(t / (2 * w))) * 2 * w * r
        d = d + 0.012 * bump(k, 0.0, 0.02)
        e = np.clip(1.0 - np.minimum(np.abs(a - 0.24), np.minimum(np.abs(a - 0.36), np.abs(a - 0.46))) / 0.06, 0, 1)
        d = d + e * 0.05 * step(noise(x * 2.1, y * 2.1, z * 2.1, seed + 4), 0.5, 0.8)
        return d + 0.003 * noise(x * 3, y * 3, z * 3, seed + 5)

    r = ROSE_OUT + 0.2
    return [sk.carve(tracery, (-4.25, -0.2, ROSE_Z - 4.25), (4.25, 0.2, ROSE_Z + 4.25), 0.017, p["triangles"], "dream_stone"),
            sk.carve(rim, (-r, -0.55, ROSE_Z - r), (r, 0.55, ROSE_Z + r), 0.022, p["rim_triangles"], "dream_stone")]


def end_wall(p: dict) -> list[sk.Part]:
    """What is left of the wall round the rose: whole overhead, eaten away at both sides, the wheel hanging out of it below."""
    seed = p["seed"]
    half = p["half"]

    def f(x, y, z):
        row = np.floor(z / 0.46)
        block = hash01(np.floor(x / 0.72 + 0.5 * np.mod(row, 2.0)) * 7 + row * 31, seed)
        d = np.maximum(np.abs(y) - 0.40 - 0.02 * block, ROSE_OUT + 0.02 - np.hypot(x, z - ROSE_Z))
        xc, zc = (np.floor(x / 0.72 + 0.5 * np.mod(row, 2.0)) + 0.5 - 0.5 * np.mod(row, 2.0)) * 0.72, (row + 0.5) * 0.46
        a = np.abs(xc)
        low = 5.7 + 4.6 * step(a, 4.4, half) + 0.6 * np.sin(xc * 1.3 + 1.0) + 1.1 * (block - 0.5)
        side = half - 0.4 - 1.6 * hash01(row * 5 + 3 * np.sign(xc), seed + 4) * step(zc, 15.5, 11.0)
        d = np.where((zc > low) & (a < side), d + 0.05 * step(low + 0.8 - z, 0.0, 0.8) * step(noise(x * 3, y * 3, z * 3, seed + 1), 0.0, 0.6), 0.03)
        a = np.abs(x)
        d = np.minimum(d, np.maximum(np.maximum(np.abs(y) - 0.47, np.abs(z - 14.6) - 0.09), a - half + 0.8) * 1.0)       # a string course over the wheel
        jz = np.abs(z / 0.46 - np.round(z / 0.46)) * 0.46
        d = d + 0.012 * bump(jz, 0.0, 0.03)
        return np.maximum(d, z - TOP)

    part = sk.carve(f, (-half, -0.52, 3.6), (half, 0.52, TOP), 0.036, p["triangles"], "dream_ashlar")
    return [part.without(lambda c, n: (c[:, 2] > TOP - 0.05) & (n[:, 2] > 0.8))]


# ------------------------------------------------------------------------------------------------------- the spire

SPIRE_FOOT, SPIRE_TIP = 15.2, 4.95


def _spire_flat(z):
    """From the axis to a face of the spire."""
    t = np.clip((SPIRE_FOOT - z) / (SPIRE_FOOT - SPIRE_TIP), 0.0, 1.0)
    return 1.92 * (1.0 - t) + 0.085 * t + 0.10 * t * (1 - t)


def spire(p: dict) -> list[sk.Part]:
    """The spire over the altar, tip down: eight faces with rolls on the arrises, bands, pierced panels, gables and pinnacles round its foot."""
    seed = p["seed"]
    bands = [12.55, 10.55, 8.70, 7.05, 5.75]
    k8 = math.cos(math.pi / 8)

    def body(x, y, z):
        flat = _spire_flat(z)
        o = octagon(x, y, 0.0)
        u, v, face = _sector(x, y, 8, 0.0)
        ua, va, _ = _sector(x, y, 8, math.pi / 8)
        d = (o - flat) * 0.985
        inner = 9.0
        for hi, lo in zip([SPIRE_FOOT - 0.1] + bands, bands + [5.0]):            # a sunk panel in every face between two bands
            room = np.maximum(np.abs(v) - flat * 0.414 + 0.13, np.abs(z - (hi + lo) / 2) - (hi - lo) / 2 + 0.17)
            inner = np.minimum(inner, room)
        d = np.maximum(d, -np.maximum(inner, -(o - flat + 0.055)))
        for n, (z0, r) in enumerate(((11.55, 0.27), (9.6, 0.20), (7.85, 0.135))):  # and a quatrefoil pierced through each second panel
            hole = _foils(v, z - z0, 4, r, math.pi / 4)
            d = np.where(np.mod(face, 2) == n % 2, np.maximum(d, -np.maximum(hole, flat - 0.5 - u)), d)
            rim = np.hypot(np.hypot(v, z - z0) - r * 1.06, u - flat + 0.045) - 0.030
            d = np.minimum(d, np.where(np.mod(face, 2) == n % 2, rim, 9.0))
        d = np.minimum(d, np.maximum(np.hypot(ua - flat / k8, va) - 0.045 - 0.018 * flat, np.maximum(z - SPIRE_FOOT, SPIRE_TIP - z)))
        for b in bands:
            f0 = _spire_flat(b)
            d = np.minimum(d, np.maximum(o - f0 - 0.075, np.abs(z - b) - 0.055))
            d = np.minimum(d, np.hypot(o - f0 - 0.065, z - b) - 0.055)
        # the drum it stands on, with a cornice
        d = np.minimum(d, plate(o - 2.18, z - 16.2, 0.95, 0.05))
        d = np.minimum(d, np.maximum(o - 2.32, np.abs(z - 15.33) - 0.10))
        d = np.minimum(d, np.hypot(o - 2.32, z - 15.34) - 0.085)
        d = np.minimum(d, np.hypot(o - 2.20, z - 15.17) - 0.06)
        d = d + 0.03 * step(noise(x * 2.3, y * 2.3, z * 2.3, seed), 0.55, 0.85)
        # a gable over each face: a leaning plate with a moulded edge and a pierced trefoil
        g = z - 13.05
        lean = u - 1.98 + 0.03 * (15.2 - z)
        tri = np.maximum((np.abs(v) - 0.40 * np.clip(g, -1, 9)) * 0.93, z - 15.22)
        tre = np.minimum(np.minimum(np.hypot(np.abs(v) - 0.14, z - 14.55) - 0.15, np.hypot(v, z - 14.30) - 0.15), np.hypot(v, z - 14.55) - 0.10)
        gable = np.maximum(np.maximum(tri, np.abs(lean) - 0.05), -tre)
        gable = np.minimum(gable, np.maximum(np.maximum(np.abs(tri + 0.04) - 0.045, np.abs(lean) - 0.10), z - 15.22))
        gable = np.minimum(gable, np.sqrt(v * v + (g + 0.10) ** 2 + lean * lean) - 0.10)
        d = np.minimum(d, gable)
        # a small pinnacle on every arris between them
        pin = octagon(ua - 2.12, va, 0.0)
        cone = np.where(z > 14.1, 0.135, np.maximum(0.135 * (z - 12.75) / 1.35, 0.0))
        pin = np.maximum((pin - cone) * 0.97, np.maximum(z - 15.3, 12.8 - z))
        pin = np.minimum(pin, np.maximum(octagon(ua - 2.12, va, 0.175), np.abs(z - 14.12) - 0.045))
        pin = np.minimum(pin, np.sqrt((ua - 2.12) ** 2 + va * va + (z - 12.78) ** 2) - 0.065)
        d = np.minimum(d, pin)
        d = np.maximum(d, np.maximum(z - TOP, SPIRE_TIP - 0.05 - z))
        return d + 0.0025 * noise(x * 3, y * 3, z * 3, seed + 5)

    core = sk.carve(body, (-2.6, -2.6, SPIRE_TIP - 0.1), (2.6, 2.6, TOP), 0.021, p["triangles"], "dream_stone")
    parts = [core.without(lambda c, n: (c[:, 2] > TOP - 0.03) & (n[:, 2] > 0.8))]

    # crockets up every arris, each a small leaf that rolls over
    box = ((-0.1, -0.1), (0.4, 0.45))
    curl = Leaf([(-0.02, 0.00), (0.07, 0.03), (0.16, 0.10), (0.225, 0.20), (0.205, 0.27), (0.145, 0.27)], 0.130, 1, 0.046, *box)
    crockets = [sk.carve(lambda x, y, z, g=g: curl.at(x, y, z, 0.95 + 0.1 * g, 0.75), (-0.06, -0.17, -0.06), (0.33, 0.17, 0.36), 0.0065, p["crocket_triangles"], "dream_stone")
                for g in (0, 1)]
    count = 0
    for k in range(8):
        a = math.pi / 8 + k * math.pi / 4
        z = 12.25
        while z > 5.35:
            flat = float(_spire_flat(np.float64(z)))
            size = 0.62 + 0.62 * flat / 1.4
            slope = math.atan2(float(_spire_flat(np.float64(z)) - _spire_flat(np.float64(z - 0.5))) / k8, 0.5)
            out = np.array([math.cos(a), math.sin(a), 0.0])
            along = np.array([-out[0] * math.sin(slope), -out[1] * math.sin(slope), -math.cos(slope)])     # toward the tip
            away = out * math.cos(slope) - np.array([0, 0, 1.0]) * math.sin(slope)
            turn = np.stack([away, np.cross(along, away), along], 1) * size
            if hash01(np.array(count), seed + 2) > p["lost"]:
                q = crockets[count % 2]
                at = out * (flat / k8 + 0.02) + np.array([0, 0, z])
                m = q.moved(turn, at)
                m.n = m.n / np.maximum(np.linalg.norm(m.n, axis=2), 1e-9)[:, :, None]
                parts.append(m)
            count += 1
            z -= 0.40 + 0.28 * flat / 1.4

    # the finial: a knob, four leaves in a cross, a bud
    box = ((-0.05, -0.1), (0.75, 0.9))
    big = Leaf([(0.05, 0.10), (0.13, 0.22), (0.26, 0.33), (0.39, 0.34), (0.44, 0.26), (0.40, 0.19)], 0.19, 3, 0.062, *box)

    def finial(x, y, z):
        h = SPIRE_TIP + 0.02 - z                                                 # upright: from the tip on
        r = np.hypot(x, y)
        d = np.maximum(r - 0.085, np.abs(h - 0.4) - 0.42)
        d = smin(d, np.hypot(np.maximum(r - 0.12, 0), h - 0.09) - 0.055, 0.02)
        for turn, salt, dh, g in ((0.0, 1, 0.0, 1.0), (math.pi / 4, 2, 0.30, 0.74)):
            u, v, k = _sector(x, y, 4, turn)
            d = smin(d, leaf_scaled(big, u, v, h - dh, g * (0.95 + 0.1 * hash01(k, seed + salt))), 0.015)
        bud = np.hypot(np.maximum(r - 0.02, 0), np.maximum(np.abs(h - 0.82) - 0.05, 0)) - 0.085
        return smin(d, bud, 0.02)

    parts.append(sk.carve(finial, (-0.6, -0.6, SPIRE_TIP - 0.98), (0.6, 0.6, SPIRE_TIP + 0.05), 0.0075, p["finial_triangles"], "dream_stone"))
    return parts


def leaf_scaled(leaf: Leaf, u, v, h, size):
    return leaf.at(u / size, v / size, h / size, 1.0) * size


# --------------------------------------------------------------------------------------------- the floor overhead

CELL = 3.25


def _stone(rng: np.random.Generator, ring: np.ndarray, z: float, thick: float, tilt=(0.0, 0.0), drop: float = 0.0, cap: bool = False, edge: float = 0.026) -> sk.Part:
    """A flat stone with a soft worn edge round its walking face, which looks down. `ring`: its outline, counter-clockwise."""
    n = len(ring)
    mid = ring.mean(0)
    inner = ring + (mid - ring) / np.linalg.norm(mid - ring, axis=1)[:, None] * edge * 1.5
    lift = rng.uniform(-0.004, 0.004, n)
    v = np.concatenate([np.c_[inner, np.full(n, z) + lift], np.c_[ring, np.full(n, z + edge)], np.c_[ring, np.full(n, z + thick)]])
    m = np.array([*mid, z])
    q = v - m
    q[:, 2] += q[:, 0] * math.tan(tilt[0]) + q[:, 1] * math.tan(tilt[1]) - drop
    v = q + m
    polys = [list(range(n))[::-1]]
    for a, b in ((0, n), (n, 2 * n)):
        polys += [[a + i, a + (i + 1) % n, b + (i + 1) % n, b + i] for i in range(n)]
    if cap:
        polys.append([2 * n + i for i in range(n)])
    return sk.flat_part(v, polys, "dream_stone")


def _outline(rng: np.random.Generator, x0: float, x1: float, y0: float, y1: float, gone: float = 0.34) -> np.ndarray:
    """A squared stone's outline: uneven corners, some of them knocked off."""
    gap = 0.011
    c = [(x0 + gap, y0 + gap), (x1 - gap, y0 + gap), (x1 - gap, y1 - gap), (x0 + gap, y1 - gap)]
    ring = []
    for i in range(4):
        p0, p1, p2 = np.array(c[i - 1]), np.array(c[i]) + rng.uniform(-0.007, 0.007, 2), np.array(c[(i + 1) % 4])
        if rng.random() < gone:
            a, b = rng.uniform(0.05, 0.17), rng.uniform(0.05, 0.17)
            ring += [p1 + (p0 - p1) / np.linalg.norm(p0 - p1) * a, p1 + (p2 - p1) / np.linalg.norm(p2 - p1) * b]
        else:
            ring.append(p1)
    return np.array(ring)


def _cracked(rng: np.random.Generator, ring: np.ndarray) -> list[np.ndarray]:
    """The two halves of a stone that broke across."""
    mid = ring.mean(0) + rng.uniform(-0.12, 0.12, 2)
    way = rng.uniform(0, math.pi)
    axis = np.array([math.cos(way), math.sin(way)])
    out = []
    for side in (1.0, -1.0):
        d = ((ring - mid) @ axis) * side - 0.006
        half = []
        for i in range(len(ring)):
            j = (i + 1) % len(ring)
            if d[i] > 0:
                half.append(ring[i])
            if (d[i] > 0) != (d[j] > 0):
                half.append(ring[i] + (ring[j] - ring[i]) * d[i] / (d[i] - d[j]))
        out.append(np.array(half))
    return out


def paving(p: dict) -> list[sk.Part]:
    """A square of the paved floor, 3.25 m, seen from below. `keep`: whole; an edge that broke off toward +x; a few loose stones."""
    rng = np.random.default_rng(p["seed"])
    half = CELL / 2
    out: list[sk.Part] = []
    kind = p["kind"]
    slabs = []

    def rows(x0: float, x1: float, y0: float, y1: float, deep: list[float], across: int) -> None:
        y = y0
        for r in deep:
            d = r * (y1 - y0) / sum(deep)
            cuts = rng.uniform(0.75, 1.25, across)
            cuts = np.concatenate([[0], np.cumsum(cuts / cuts.sum())]) * (x1 - x0) + x0
            slabs.extend((cuts[i], cuts[i + 1], y, y + d) for i in range(across))
            y += d

    if p.get("ledger"):                                                          # a grave's slab in the floor, a cross raised on it
        lx, ly = 0.52, 1.06
        rows(-half, half, -half, -ly, [1.0], 4)
        rows(-half, half, ly, half, [1.0], 4)
        rows(-half, -lx, -ly, ly, p["rows"], 2)
        rows(lx, half, -ly, ly, p["rows"][::-1], 2)
        out.append(_stone(rng, _outline(rng, -lx, lx, -ly, ly, 0.5), TOP - 0.03, 0.22))
        for bx, by, hx, hy in ((0, 0, 0.045, 0.82), (0, 0.38, 0.27, 0.045), (0, -0.70, 0.16, 0.05)):
            out.append(_stone(np.random.default_rng(5), _outline(np.random.default_rng(5), bx - hx - 0.011, bx + hx + 0.011, by - hy - 0.011, by + hy + 0.011, 0.0), TOP - 0.055, 0.05, edge=0.012))
    else:
        rows(-half, half, -half, half, p["rows"], p["across"])
    n = 6 if kind == "edge" else 3
    keep = np.ones((n, n), bool)
    for a, b, c, d in slabs:
        cx, cy = (a + b) / 2, (c + d) / 2
        z = TOP + rng.uniform(-0.014, 0.014)
        thick = rng.uniform(0.15, 0.22)
        ring = _outline(rng, a, b, c, d)
        halves = _cracked(rng, ring) if rng.random() < p.get("cracked", 0.2) else [ring]
        line = 0.15 + 0.55 * math.sin(cy * 2.1 + p["seed"]) + rng.uniform(-0.25, 0.25)
        for ring in halves:
            sag = rng.uniform(0, 0.022) if len(halves) > 1 else 0.0
            lean = 0.022 if len(halves) > 1 else 0.008
            if kind == "whole":
                loose = rng.random() < 0.06
                out.append(_stone(rng, ring, z - (0.05 if loose else sag), thick, (rng.uniform(-0.05, 0.05) if loose else rng.uniform(-lean, lean), rng.uniform(-lean, lean))))
            elif kind == "edge" and ring.mean(0)[0] < line - 0.45:
                out.append(_stone(rng, ring, z - sag, thick, (rng.uniform(-lean, lean), rng.uniform(-lean, lean))))
            elif kind == "edge" and ring.mean(0)[0] < line + 0.25:               # hanging by one side
                out.append(_stone(rng, ring, z, thick, (-rng.uniform(0.05, 0.30), rng.uniform(-0.12, 0.12)), rng.uniform(0.02, 0.14), True))
            elif kind == "loose" and rng.random() < p.get("share", 0.6):         # let go, and not yet fallen
                out.append(_stone(rng, ring, z, thick, (rng.uniform(-0.5, 0.5), rng.uniform(-0.5, 0.5)), rng.uniform(0.15, 1.6), True))
    if kind == "loose":
        return out
    g = np.linspace(-half, half, n + 1)
    if kind == "edge":
        for i in range(n):
            for j in range(n):
                keep[i, j] = (g[i] + g[i + 1]) / 2 < 0.10 + 0.55 * math.sin((g[j] + g[j + 1]) / 2 * 2.1 + p["seed"]) + rng.uniform(-0.3, 0.3)
    out.append(_bed(rng, g, keep, TOP + 0.10, 0.50))
    return out


def _bed(rng: np.random.Generator, g: np.ndarray, keep: np.ndarray, z: float, thick: float) -> sk.Part:
    """The rubble the stones are laid in, ragged where the floor broke."""
    n = len(g) - 1
    shake = rng.uniform(-0.13, 0.13, (n + 1, n + 1, 2))
    shake[0], shake[-1], shake[:, 0], shake[:, -1] = 0, 0, 0, 0
    down = rng.uniform(-0.03, 0.03, (n + 1, n + 1))
    v, polys = [], []
    index = {}

    def vert(i: int, j: int, top: int) -> int:
        if (i, j, top) not in index:
            index[(i, j, top)] = len(v)
            v.append((g[i] + shake[i, j, 0], g[j] + shake[i, j, 1], z + (thick if top else down[i, j])))
        return index[(i, j, top)]

    for i in range(n):
        for j in range(n):
            if not keep[i, j]:
                continue
            ring = [(i, j), (i + 1, j), (i + 1, j + 1), (i, j + 1)]
            polys.append([vert(*q, 0) for q in ring][::-1])
            polys.append([vert(*q, 1) for q in ring])
            for (di, dj), (a, b) in (((0, -1), (0, 1)), ((1, 0), (1, 2)), ((0, 1), (2, 3)), ((-1, 0), (3, 0))):
                ii, jj = i + di, j + dj
                if 0 <= ii < n and 0 <= jj < n and not keep[ii, jj]:
                    polys.append([vert(*ring[a], 0), vert(*ring[b], 0), vert(*ring[b], 1), vert(*ring[a], 1)])
    return sk.flat_part(v, polys, "dream_ashlar")


# --------------------------------------------------------------------------------------------------- altar and font

def altar(p: dict) -> list[sk.Part]:
    """An old stone altar standing in the water on a broad step, a blind arcade round it, its front to -y. The slab's top is at 1.075, the step's at 0.16."""
    seed = p["seed"]

    def steps(x, y, z):
        k = np.floor((x + 0.17) / 0.9)
        jx = np.abs((x + 0.17) / 0.9 - np.round((x + 0.17) / 0.9)) * 0.9
        worn = 0.030 * np.exp(-(x / 0.75) ** 2) * step(-y, 0.45, 0.95)            # hollowed by those who stood there
        low = box3(x, y + 0.012 * (hash01(k, seed) - 0.5), z - 0.02 + 0.008 * hash01(k, seed + 1), 1.8 - 0.03, 0.95 - 0.03, 0.14 - 0.03) - 0.03 + worn
        low = np.minimum(low, np.hypot(np.maximum(box2(x, y, 1.775, 0.925), -0.03) + 0.0, z - 0.118) - 0.036)
        high = box3(x, y, z - 0.2, 1.34 - 0.02, 0.54 - 0.02, 0.085 - 0.02) - 0.02
        low = low + 0.012 * bump(jx, 0.0, 0.016)
        edge = np.clip(1 - np.abs(box2(x, y, 1.8, 0.95) + 0.02) / 0.07, 0, 1)
        low = low + edge * 0.06 * step(noise(x * 2.6, y * 2.6, z * 2.6, seed + 2), 0.45, 0.8)
        return np.maximum(np.minimum(low, high + 0.03 * step(noise(x * 3, y * 3, z * 3, seed + 3), 0.5, 0.8)), WET - z) + 0.002 * noise(x * 4, y * 4, z * 4, seed)

    def _arcade(u, n, z, half: float, count: int, deep: float):
        """Blind arches along a face: u along it, n outward from it. Returns what is cut away and what is put on."""
        w = 2 * half / count
        k = np.clip(np.floor((u + half) / w), 0, count - 1)
        c = u + half - (k + 0.5) * w
        arch = _pointed(c, z - 0.66, w / 2 - 0.045, (w - 0.09) * 0.95)
        hood = np.maximum(np.hypot(arch - 0.012, n) - 0.014, 0.655 - z)
        arch = np.maximum(arch, 0.385 - z)
        r = w / 2 - 0.045
        tre = np.minimum(np.hypot(np.abs(c) - r * 0.46, z - 0.685) - r * 0.50, np.hypot(c, z - 0.66 - r * 0.72) - r * 0.44)
        tre = np.minimum(tre, np.maximum(np.abs(c) - r * 0.93, z - 0.66))
        s = np.clip(np.round((u + half) / w), 0, count) * w - half
        shaft = np.maximum(np.hypot(u - s, n - 0.004) - 0.027, np.abs(z - 0.525) - 0.125)
        for zz, rr in ((0.402, 0.043), (0.655, 0.045), (0.625, 0.034)):
            shaft = np.minimum(shaft, np.hypot(np.maximum(np.hypot(u - s, n - 0.004) - rr + 0.016, 0), z - zz) - 0.016)
        cut = np.maximum(arch, -(n + deep))
        plate_ = np.maximum(np.maximum(arch, -tre), np.abs(n + 0.052) - 0.024)
        return cut, np.minimum(np.minimum(shaft, plate_), hood)

    hx, hy = 1.14, 0.40

    def body(x, y, z):
        d = box3(x, y, z - 0.62, hx - 0.012, hy - 0.012, 0.36 - 0.012) - 0.012
        front, on1 = _arcade(x, -y - hy, z, hx - 0.05, 6, 0.125)
        side, on2 = _arcade(y, np.abs(x) - hx, z, hy - 0.04, 2, 0.070)                  # shallow, or the two meet in the corner
        d = np.maximum(d, -front)
        d = np.maximum(d, -side)
        d = np.minimum(np.minimum(d, on1), on2)
        plinth = box3(x, y, z - 0.315, hx + 0.03, hy + 0.03, 0.035) - 0.012
        d = np.minimum(d, plinth)
        chip = step(noise(x * 3.4, y * 3.4, z * 3.4, seed + 4), 0.5, 0.8)
        e = np.clip(1 - (np.abs(np.abs(x) - hx) + np.abs(np.abs(y) - hy)) / 0.1, 0, 1)
        return d + 0.05 * chip * e + 0.0015 * noise(x * 7, y * 7, z * 7, seed + 5)

    def slab(x, y, z):
        b = box2(x, y, 1.26, 0.46)
        d = np.maximum(box2(x, y, 1.285, 0.485) - 0.005, np.abs(z - 1.042) - 0.033)
        d = np.minimum(d, np.hypot(np.maximum(b, 0), z - 1.035) - 0.040)
        under = np.maximum(b - 0.012 + 0.8 * np.clip(1.0 - z, 0, 0.08), np.abs(z - 0.965) - 0.037)
        d = np.minimum(d, under)
        for cx, cy in ((0, 0), (-1.02, -0.30), (1.02, -0.30), (-1.02, 0.30), (1.02, 0.30)):     # five crosses cut when it was blessed
            u, v = x - cx, y - cy
            cross = np.minimum(box2(u, v, 0.055, 0.007), box2(u, v, 0.007, 0.055))
            d = np.maximum(d, -np.maximum(cross, 1.066 - z))
        crack = np.abs(x - 0.52 - 0.10 * np.sin(y * 5.1) - 0.05 * noise(x * 0, y * 9, x * 0, seed + 6))          # and the crack across it
        d = np.maximum(d, -(np.maximum(crack - 0.009, 1.03 - z)))
        e = np.clip(1 - np.abs(b - 0.02) / 0.07, 0, 1)
        d = d + e * (0.004 + 0.055 * step(noise(x * 2.7 + 0.4, y * 2.7, z * 2.7, seed + 7), 0.48, 0.8))
        return d + 0.0015 * noise(x * 6, y * 6, z * 6, seed + 8)

    return [sk.carve(steps, (-1.86, -1.0, WET), (1.86, 1.0, 0.30), 0.013, p["step_triangles"], "dream_stone").without(lambda c, n: (c[:, 2] < WET + 0.02) & (n[:, 2] < -0.8)),
            sk.carve(body, (-1.23, -0.49, 0.265), (1.23, 0.49, 0.97), 0.0075, p["triangles"], "dream_stone").without(lambda c, n: np.abs(n[:, 2]) * (np.abs(c[:, 2] - 0.62) - 0.34) > 0),
            sk.carve(slab, (-1.36, -0.56, 0.92), (1.36, 0.56, 1.09), 0.008, p["slab_triangles"], "dream_stone")]


def font(p: dict) -> list[sk.Part]:
    """An eight-sided font: two steps, a stem with eight small shafts, leaves under the bowl, a carved panel on each side of it."""
    seed = p["seed"]
    under = Leaf([(0.20, 0.90), (0.255, 1.00), (0.36, 1.11), (0.50, 1.19), (0.60, 1.20), (0.62, 1.14), (0.575, 1.105)], 0.155, 3, 0.040, (0.1, 0.75), (0.85, 1.4))

    def low(x, y, z):
        o = octagon(x, y, 0.0)
        d = np.minimum(plate(o - 0.78, z, 0.13, 0.03), plate(o - 0.60, z - 0.15, 0.12, 0.03))
        d = np.minimum(d, np.hypot(o - 0.40, z - 0.315) - 0.055)
        d = np.minimum(d, np.maximum(o - 0.40, np.abs(z - 0.30) - 0.06))
        d = np.minimum(d, np.hypot(o - 0.30, z - 0.395) - 0.035)
        d = np.minimum(d, np.maximum(o - 0.205, np.abs(z - 0.65) - 0.4))
        ua, va, _ = _sector(x, y, 8, math.pi / 8)
        s = np.hypot(ua - 0.265, va)
        shaft = np.maximum(s - 0.040, np.abs(z - 0.65) - 0.27)
        for zz, r in ((0.415, 0.052), (0.65, 0.050), (0.905, 0.052)):
            shaft = np.minimum(shaft, np.hypot(np.maximum(s - r + 0.018, 0), z - zz) - 0.022)
        d = np.minimum(d, shaft)
        e = np.clip(1 - np.abs(o - 0.76) / 0.08, 0, 1) + np.clip(1 - np.abs(o - 0.58) / 0.08, 0, 1)
        d = d + e * 0.05 * step(noise(x * 2.9, y * 2.9, z * 2.9, seed + 1), 0.42, 0.78)
        return np.maximum(d, np.maximum(WET - z, z - 0.97)) + 0.0015 * noise(x * 6, y * 6, z * 6, seed)

    def bowl(x, y, z):
        o = octagon(x, y, 0.0)
        r = np.hypot(x, y)
        u, v, face = _sector(x, y, 8, 0.0)
        ua, va, _ = _sector(x, y, 8, math.pi / 8)
        # the underside, a hollow curve full of leaves
        t = np.clip((z - 0.92) / 0.33, 0, 1)
        d = np.maximum((o - (0.23 + 0.44 * t ** 1.9)) * 0.72, np.abs(z - 1.085) - 0.175)
        uu, vv, k = _sector(x, y, 8, 0.0)
        d = smin(d, under.at(uu, vv, z, 0.95 + 0.1 * hash01(k, seed + 2), 0.72), 0.008)
        # the bowl's eight sides: a frame, a sunk panel, and in it foils round a flower
        d = np.minimum(d, plate(o - 0.70, z - 1.455, 0.205, 0.02))
        panel = np.maximum(np.abs(v) - 0.225, np.abs(z - 1.455) - 0.145)
        d = np.maximum(d, -np.maximum(panel, 0.628 - o))
        w, h = v, z - 1.455
        foil = _foils(w, h, 4, 0.135, math.pi / 4)
        three = _foils(w, h + 0.018, 3, 0.134, math.pi / 2)
        shape = np.where(np.mod(face, 2) == 0, foil, three)
        d = np.minimum(d, np.maximum(np.maximum(panel, -shape), np.abs(o - 0.662) - 0.024))
        flower = np.sqrt(w * w + h * h + (o - 0.645) ** 2) - 0.034
        a = np.arctan2(h, w)
        petals = np.maximum(np.hypot(w, h) - 0.060 - 0.014 * np.cos(4 * a), np.abs(o - 0.634) - 0.018)
        d = np.minimum(d, np.where(np.mod(face, 2) == 0, np.minimum(flower, petals), 9.0))
        d = np.minimum(d, np.maximum(np.hypot(ua - 0.70 / math.cos(math.pi / 8) + 0.006, va) - 0.032, np.abs(z - 1.455) - 0.2))
        # the rim: a hollow, then a stout roll worn by hands
        d = np.minimum(d, np.hypot(o - 0.715, z - 1.665) - 0.024)
        d = np.minimum(d, np.maximum(o - 0.725, np.abs(z - 1.72) - 0.05))
        d = np.minimum(d, np.hypot(np.maximum(o - 0.725, 0), z - 1.748) - 0.052)
        d = np.minimum(d, np.hypot(o - 0.265, z - 0.95) - 0.045)
        d = np.maximum(d, -np.maximum(r - 0.565, 1.50 - z))
        e = np.clip(1 - np.abs(o - 0.75) / 0.07, 0, 1) * step(z, 1.66, 1.72)
        d = d + e * (0.003 + 0.055 * step(noise(x * 2.7, y * 2.7, z * 2.7, seed + 3), 0.5, 0.8))
        return d + 0.0012 * noise(x * 7, y * 7, z * 7, seed + 4)

    return [sk.carve(low, (-0.82, -0.82, WET), (0.82, 0.82, 0.97), 0.0085, p["foot_triangles"], "dream_stone").without(lambda c, n: ((c[:, 2] < WET + 0.02) & (n[:, 2] < -0.8)) | ((c[:, 2] > 0.955) & (n[:, 2] > 0.8))),
            sk.carve(bowl, (-0.86, -0.86, 0.90), (0.86, 0.86, 1.81), 0.0075, p["triangles"], "dream_stone")]


# ------------------------------------------------------------------------------------------------------------ pews

def _polygon(u, v, pts: list[tuple[float, float]]):
    """Exact distance to a closed outline."""
    p = np.asarray(pts, float)
    d = np.full(u.shape, 1e9)
    inside = np.zeros(u.shape, bool)
    for i in range(len(p)):
        a, b = p[i - 1], p[i]
        e = b - a
        wu, wv = u - a[0], v - a[1]
        t = np.clip((wu * e[0] + wv * e[1]) / (e @ e), 0, 1)
        d = np.minimum(d, np.hypot(wu - t * e[0], wv - t * e[1]))
        cross = ((a[1] <= v) != (b[1] <= v)) & (u < a[0] + (v - a[1]) * e[0] / (e[1] if e[1] != 0 else 1e-9))
        inside ^= cross
    return np.where(inside, -d, d)


END_AT = -0.165                                                                  # where the finial of a bench end stands


def _end_drawing(s, z):
    body = _polygon(s, z, [(-0.31, -0.2), (0.31, -0.2), (0.31, 0.085), (0.285, 0.115), (0.255, 0.13), (0.245, 0.50), (0.262, 0.545), (0.245, 0.60), (0.19, 0.625),
                           (0.10, 0.632), (0.02, 0.665), (-0.035, 0.735), (-0.060, 0.83), (-0.068, 0.955), (-0.262, 0.955), (-0.255, 0.13), (-0.285, 0.115), (-0.31, 0.085)])
    u = s - END_AT
    a = np.abs(u)
    d = np.minimum(body, box2(u, z - 0.975, 0.115, 0.022) - 0.006)
    stem = box2(u, z - 1.05, 0.026, 0.08)
    middle = np.hypot(u, np.maximum(np.abs(z - 1.205) - 0.055, 0)) - 0.047 + 0.35 * np.clip(z - 1.24, 0, 1)
    side = np.maximum(np.hypot(a - 0.080, z - 1.115) - 0.070, 0.034 - np.hypot(a - 0.105, z - 1.085))
    side = np.minimum(side, np.hypot(a - 0.112, z - 1.052) - 0.030)
    foot = np.hypot(a - 0.040, z - 1.018) - 0.030
    return np.minimum(d, smin(smin(smin(stem, middle, 0.015), side, 0.015), foot, 0.015))


END = None


def pew(p: dict) -> list[sk.Part]:
    """A bench 2.2 m wide facing +y, its ends carved: a pointed panel in tracery and a fleur-de-lis on top. `pose`: turned and sunk, with boards gone."""
    global END
    if END is None:
        END = Field2(_end_drawing, (-0.4, -0.25), (0.4, 1.4), 0.003, 0.012)
    seed = p["seed"]
    pose = p.get("pose")
    turn, at = np.eye(3), np.zeros(3)
    if pose:
        a, b, c = (math.radians(q) for q in pose["turn_deg"])
        turn = (np.array([[math.cos(c), -math.sin(c), 0], [math.sin(c), math.cos(c), 0], [0, 0, 1]])
                @ np.array([[1, 0, 0], [0, math.cos(a), -math.sin(a)], [0, math.sin(a), math.cos(a)]])
                @ np.array([[math.cos(b), 0, math.sin(b)], [0, 1, 0], [-math.sin(b), 0, math.cos(b)]]))
        at = np.array(pose["at"])

    def grain(x, y, z, k: int):
        return 0.0022 * noise(x * 3.0, y * 34.0, z * 34.0, seed + k) + 0.0035 * noise(x * 1.7, y * 8.0, z * 8.0, seed + k + 1)

    def end(x, y, z):
        d2 = END.at(y, z)
        thick = 0.036 + 0.010 * step(z, 0.99, 1.10)
        d = plate(d2, x, thick, 0.012)
        d = np.minimum(d, np.hypot(d2 + 0.012, np.abs(x) - thick + 0.004) - 0.010)
        # the panel: two lancets under a small round, sunk into both faces
        c = np.abs(y) - 0.092
        lancet = np.maximum(_pointed(c, z - 0.40, 0.072, 0.13), 0.185 - z)
        d = np.maximum(d, -np.maximum(lancet, thick - 0.011 - np.abs(x)))
        dot = np.maximum(np.hypot(y, z - 0.525) - 0.034, thick - 0.009 - np.abs(x))
        d = np.maximum(d, -dot)
        e = END.edge(y, z)
        d = d + e * (0.0015 + 0.020 * step(noise(x * 5, y * 5, z * 5, seed + 2), 0.55, 0.85))
        return np.maximum(d + 0.0018 * noise(x * 30, y * 30, z * 3.0, seed + 5), WET - 0.35 - z)

    def boards(x, y, z):
        d = np.full(x.shape, 9.0, np.float32)
        sag = 0.012 * np.cos(x * 1.45)
        for k, (yy, zz, hy, hz, lx, rx) in enumerate(p["boards"]):
            cy, cz = yy + 0.004 * math.sin(k * 2.3), zz - sag * 0.6 + 0.004 * math.cos(k * 1.7)
            q = box3(x - (lx + rx) / 2, y - cy, z - cz, (rx - lx) / 2 - 0.006, hy - 0.007, hz - 0.007) - 0.007
            for side, end_x in ((-1, lx), (1, rx)):
                if abs(end_x) < 1.0:                                             # snapped: long splinters
                    split = 0.10 * noise(x * 0 + k, y * 40, z * 26, seed + 7) + 0.09 * noise(x * 0 + k, y * 9, z * 13, seed + 8)
                    q = np.maximum(q, (side * (x - end_x) + 0.10 + split) * 0.5)
            d = np.minimum(d, q + grain(x, y, z, k * 3))
        rail = np.hypot(y + 0.187, z - 0.985 + sag * 0.5) - 0.036
        if p["rail"]:
            d = np.minimum(d, np.maximum(rail, np.abs(x) - 1.09) + grain(x, y, z, 40))
        return d

    parts = []
    for side in (-1.0, 1.0):
        part = sk.carve(end, (-0.06, -0.34, WET - 0.35 if pose else WET), (0.06, 0.34, 1.33), 0.0052, p["end_triangles"], "dream_wood")
        parts.append((part if side > 0 else _mirrored(part)).moved(np.eye(3), (side * 1.10, 0, 0)))
    parts.append(sk.carve(boards, (-1.12, -0.26, 0.08), (1.12, 0.30, 1.05), 0.0095, p["board_triangles"], "dream_wood"))
    if pose:
        parts = [q.moved(turn, at) for q in parts]
    return [q.without(lambda c, n: c[:, 2] < WET - 0.05) for q in parts]


def _mirrored(part: sk.Part) -> sk.Part:
    m = np.diag([-1.0, 1.0, 1.0])
    q = part.moved(m, (0, 0, 0))
    return sk.Part(q.v, q.t[:, ::-1], q.n[:, ::-1], q.slot)


# ---------------------------------------------------------------------------------------------------------- output

BUILDERS = {"column": column, "capital": capital, "arch": arch, "rib": rib, "boss": boss, "pier": pier, "window": window, "wall": wall, "rose": rose, "end_wall": end_wall,
            "spire": spire, "paving": paving, "altar": altar, "font": font, "pew": pew}
ORIGINS: dict[str, str] = {}


def slot_material(slot: str) -> bpy.types.Material:
    m = bpy.data.materials.get(slot)
    if m is None:
        m = bpy.data.materials.new(slot)
        m.use_nodes = True
        b = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
        b.inputs["Base Color"].default_value = (*[fc._srgb_to_linear(c) for c in fc._hex(SLOTS[slot])], 1.0)
        b.inputs["Roughness"].default_value = 0.8
        m.use_backface_culling = True
    return m


def build(rec: dict) -> dict:
    start = time.time()
    parts = BUILDERS[rec["builder"]](rec["params"])
    facing = [sk.check_facing(q) for q in parts]
    against = max(q["against"] for q in facing)
    if against > 0.002:
        raise RuntimeError("%s: %.2f %% of its surface is wound against its normals" % (rec["id"], against * 100))
    obj = sk.to_object(rec["id"], parts, {s: slot_material(s) for s in SLOTS})
    for m in [m for m in bpy.data.materials if not any(q.slot == m.name for q in parts)]:
        bpy.data.materials.remove(m)
    rep = {"kind": "made", "builder": rec["builder"], "params": rec["params"], "ad_row": "AD 7: the Dream", "budget_triangles": rec["budget_triangles"],
           "origin": ORIGINS.get(rec["builder"], "the water under the piece's axis: heights are those it hangs at"),
           "surface_against_normals": against}
    out = fc.finish_item(obj, fc.PROPS_OUT, rec["id"], {}, rep)
    if out["triangles"] > rec["budget_triangles"]:
        raise RuntimeError("%s has %d triangles, budget %d" % (rec["id"], out["triangles"], rec["budget_triangles"]))
    fc.log("%s took %.0f s" % (rec["id"], time.time() - start))
    return out


def main() -> None:
    args = fc.recipe_args()
    path = Path(args[0])
    recipes = fc.load_json(path if path.is_absolute() else fc.ROOT / path)["items"]
    if len(args) > 1:
        recipes = [r for r in recipes if any(r["id"].startswith("dream_" + a) for a in args[1:])]
    for rec in recipes:
        fc.reset_scene()
        build(rec)
    fc.log("done recipes=%d" % len(recipes))


if __name__ == "__main__":
    main()
