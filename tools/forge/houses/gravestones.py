"""The old stones of the churchyard, each cut as a solid of its own: a disc on a neck with a splayed cross, a slab that broke, a rough stone with a cross on
steps, a squat stone cross, a double stone, a small house of stone with a worn face in it, and the pillar for the light of the dead.
A stone's own frame: x to its right, y up from the ground, z towards the grave it stands at the head of."""
import os
import sys

import numpy as np

sys.path.append(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
import sdf_kit as kit
from sdf_kit import box2, box3, fbm, noise, octagon, plate, smax, smin, step

DEEP = -0.22                         # how far a stone goes into the ground
CELL = 0.0065
SHARES = (1.0, 0.30, 0.08)           # of its triangles, for each level of detail


def grain(x, y, z, seed, rough):
    """Weathered granite: broad dents, a pitted skin and shallow flakes that frost has lifted off."""
    flake = step(noise(x * 8.5, y * 8.5, z * 8.5, seed + 7) + 0.25 * noise(x * 27.0, y * 27.0, z * 27.0, seed + 8), 0.34, 0.52)
    return rough * (fbm(x * 5.0, y * 5.0, z * 5.0, seed) + 0.55 * noise(x * 23.0, y * 23.0, z * 23.0, seed + 3) + 0.9 * flake)


def by_hand(shape, seed, far=0.011):
    """The shape as a mason without a straightedge cuts it: nothing quite straight, no side like the other."""
    def f(x, y, z):
        a = far * fbm(x * 2.3 + 9.0, y * 2.3, z * 2.3, seed + 90, 2)
        b = far * fbm(x * 2.3, y * 2.3 + 9.0, z * 2.3, seed + 91, 2)
        return shape(x + a, y + b, z + 0.6 * b - 0.4 * a)
    return f


def arched(u, v, half, foot, spring):
    """An opening or a slab with a round head: `half` its width, from `foot` up to where the round begins."""
    return np.where(v > spring, np.hypot(u, v - spring) - half, np.maximum(np.abs(u) - half, foot - v))


def cut(z, depth, where):
    """The front of a slab pushed back by `depth` where `where` is 1."""
    return np.where(z > 0, z + depth * where, z)


def latin(u, v, middle, up, down, side, half):
    """A cross with straight arms, its middle at (0, middle)."""
    return np.minimum(box2(u, v - middle - 0.5 * (up - down), half, 0.5 * (up + down)), box2(u, v - middle, side, half))


def splayed(u, v, reach, waist, flare):
    """A cross whose four arms widen towards their ends."""
    a, b = np.maximum(np.abs(u), np.abs(v)), np.minimum(np.abs(u), np.abs(v))
    return np.maximum((b - waist - flare * a) * 0.92, a - reach)


def disc(x, y, z):
    u, v = x, y - 0.74
    r = np.hypot(u, v)
    d2 = smin(r - 0.262, box2(x, y - 0.22, 0.125 + 0.05 * step(-y, -0.42, 0.05), 0.42), 0.05)
    cross = np.maximum(splayed(u, v, 0.215, 0.030, 0.30), r - 0.205)
    field = np.maximum(r - 0.212, -cross)
    boss = r - 0.045
    q = cut(z, 0.017, step(-field, 0.0, 0.012)) - np.where(z > 0, 0.010, 0) * step(-boss, 0.0, 0.02)
    return plate(d2, q, 0.078, 0.022) + grain(x, y, z, 11, 0.0065)


BREAK = (0.47, 0.42)                 # the height of the slab's break in the middle, and how steeply it runs


def slab(x, y, z):
    """The whole slab, before it broke."""
    top = smax(np.hypot(x, y - 0.74) - 0.27, -(y - 0.74) - 2.0, 0.01)
    d2 = np.minimum(box2(x, y - 0.24, 0.262, 0.50), top)
    cross = latin(x, y, 0.66, 0.20, 0.36, 0.155, 0.021)
    rim = np.abs(d2 + 0.045) - 0.006
    q = cut(z, 0.013, np.maximum(step(-cross, -0.006, 0.008), 0.6 * step(-rim, -0.004, 0.004)))
    return plate(d2, q, 0.066, 0.016) + grain(x, y, z, 23, 0.0060)


def broken(x, y, z):
    line = y - BREAK[0] - BREAK[1] * x - 0.030 * fbm(x * 9, z * 7, 0 * x, 5) - 0.012 * noise(x * 33, z * 33, 0 * x, 6)
    return smax(slab(x, y, z), line * 0.9, 0.006)


def fallen(x, y, z):
    """The part that came down, in the frame it had while it stood."""
    line = y - BREAK[0] - BREAK[1] * x - 0.030 * fbm(x * 9, z * 7, 0 * x, 5) - 0.012 * noise(x * 33, z * 33, 0 * x, 6)
    chip = np.hypot(x + 0.22, y - 0.96) - 0.075 + 0.02 * noise(x * 20, y * 20, z * 20, 9)
    return smax(smax(slab(x, y, z), -line * 0.9 + 0.012, 0.006), -chip, 0.012)


def rough_stone(x, y, z):
    wide = 0.245 - 0.06 * step(y, 0.45, 1.0) + 0.030 * fbm(y * 3.1, np.sign(x) * 4.0, 0 * x, 31)
    tilt = y - 0.10 * x
    d2 = smax(np.abs(x + 0.02 * noise(y * 2.2, 0 * x, 0 * x, 32)) - wide, tilt - 0.93, 0.13)
    cross = latin(x, y, 0.71, 0.115, 0.29, 0.10, 0.017)
    steps = np.minimum(box2(x, y - 0.405, 0.055, 0.013), np.minimum(box2(x, y - 0.372, 0.092, 0.013), box2(x, y - 0.339, 0.13, 0.013)))
    marks = np.minimum(np.hypot(x - 0.115, y - 0.80) - 0.022, np.maximum(np.hypot(x + 0.115, y - 0.80) - 0.024, -(np.hypot(x + 0.104, y - 0.80) - 0.021)))     # sun and moon
    where = np.maximum(step(-np.minimum(cross, marks), -0.005, 0.008), 0.7 * step(-steps, -0.004, 0.006))
    thick = 0.094 - 0.030 * step(y, 0.2, 0.95) + 0.018 * fbm(x * 4, y * 4, np.sign(z) * 3.0, 33)
    return smax(d2, np.abs(cut(z, 0.013, where)) - thick, 0.045) + grain(x, y, z, 34, 0.0085)


def stone_cross(x, y, z):
    foot = box3(x, y - 0.0, z, 0.20, 0.13, 0.145) - 0.012
    shaft = box3(x, y - 0.45, z, 0.075 + 0.022 * step(-y, -0.62, -0.10) + 0.020 * step(y, 0.74, 0.95), 0.495, 0.070)
    end = 0.018 * step(np.abs(x), 0.12, 0.27)
    arms = box3(x, y - 0.655, z, 0.265, 0.072 + end, 0.066)
    d = np.minimum(smin(shaft, arms, 0.028), foot)
    bevel = (np.minimum(np.abs(x) + np.abs(z) - 0.133, 0.3) * 0.707)
    d = np.where((y < 0.55) & (y > 0.16), np.maximum(d, bevel), d)
    gone = -(x - 0.165 - 0.35 * (y - 0.65) - 0.024 * fbm(y * 11, z * 11, 0 * x, 41))                          # the end of its right arm is off
    d = smax(d, np.where(y > 0.5, -gone, -1.0), 0.006)
    ring = np.abs(np.hypot(x, y - 0.655) - 0.052) - 0.010
    d = np.where(z > 0, smax(d, -(np.maximum(ring, 0.058 - z)), 0.004), d)
    return d + grain(x, y, z, 42, 0.0060)


def double(x, y, z):
    s = np.abs(x) - 0.205
    d2 = np.minimum(np.where(y > 0.50, np.hypot(s, y - 0.50) - 0.215, np.abs(x) - 0.42), 9.0)
    panel = arched(s, y, 0.150, 0.14, 0.50)
    left = latin(s, y, 0.485, 0.105, 0.27, 0.095, 0.020)
    right = splayed(s, y - 0.47, 0.115, 0.016, 0.24)
    raised = np.where(x < 0, left, right)
    q = cut(z, 0.020, step(-np.maximum(panel, -raised), 0.0, 0.012))
    crack = np.abs(x + 0.03 - 0.30 * (y - 0.4) - 0.030 * noise(y * 9, 0 * x, 0 * x, 51)) - 0.007 * step(y, 0.02, 0.6)
    d = plate(d2, q, 0.088, 0.020)
    return smax(d, -np.maximum(crack, 0.04 - np.abs(z)), 0.004) + grain(x, y, z, 52, 0.0065)


def housed(x, y, z):
    """A stele under a roof of its own; in its niche a face that rain has nearly taken."""
    body = plate(box2(x, y - 0.32, 0.168, 0.50), z, 0.088, 0.018)
    slope = (np.abs(x) * 0.80 + (y - 1.03)) * 0.781
    roof = np.maximum(np.maximum(slope, 0.775 + 0.10 * (0.25 - np.abs(x)) - y), np.maximum(np.abs(x) - 0.242, np.abs(z) - 0.140))
    d = smin(body, roof, 0.012)
    d = smax(d, -np.maximum(arched(x, y, 0.108, 0.385, 0.60), 0.040 - z), 0.010)
    fx, fy, fz = x / 0.068, (y - 0.555) / 0.098, (z - 0.030) / 0.044
    face = (np.sqrt(fx * fx + fy * fy + fz * fz) - 1.0) * 0.046
    eyes = np.minimum(np.hypot((x - 0.026) * 0.9, (y - 0.576) * 1.25), np.hypot((x + 0.027) * 0.9, (y - 0.580) * 1.25)) - 0.0125
    mouth = np.hypot(x * 0.80, (y - 0.511) * 1.10) - 0.0095
    nose = np.maximum(np.abs(x) - 0.0095, np.maximum(np.abs(y - 0.553) - 0.026, z - 0.083))
    face = smin(face, nose, 0.014)
    face = smax(face, -np.maximum(np.minimum(eyes, mouth), 0.056 - z), 0.017)
    neck = box3(x, y - 0.42, z - 0.035, 0.075 - 0.12 * np.clip(y - 0.42, 0, 0.05), 0.055, 0.028) - 0.012
    return smin(d, smin(face, neck, 0.02), 0.008) + grain(x, y, z, 62, 0.0050)


def light_of_the_dead(x, y, z):
    """The pillar with a small house for a flame on its head, that the dead may find home: square foot, eight-sided shaft, four openings, a steep cap."""
    foot = np.minimum(box3(x, y - 0.0, z, 0.385, 0.17, 0.385), box3(x, y - 0.24, z, 0.285, 0.12, 0.285))
    foot = smax(foot, (y - 0.36 + 0.55 * (np.maximum(np.abs(x), np.abs(z)) - 0.235)) * 0.87, 0.01)
    wide = 0.168 - 0.022 * np.clip((y - 0.3) / 1.3, 0, 1)
    shaft = np.maximum(octagon(x, z, wide), np.maximum(0.2 - y, y - 1.62))
    square = np.maximum(np.abs(x), np.abs(z))
    collar = np.maximum(square - (0.150 + 0.095 * step(y, 1.52, 1.64)), np.maximum(1.50 - y, y - 1.70))
    house = np.maximum(square - 0.200, np.maximum(1.66 - y, y - 2.13))
    near, far = np.minimum(np.abs(x), np.abs(z)), square
    opening = np.where(y > 1.96, np.hypot(near, y - 1.96) - 0.092, np.maximum(near - 0.092, 1.775 - y))
    hollow = np.maximum(square - 0.142, np.maximum(1.775 - y, y - 2.09))
    house = np.maximum(house, -np.minimum(np.maximum(opening, 0.05 - far), hollow))
    cap = np.maximum((square * 1.75 + (y - 2.56)) * 0.496, np.maximum(2.105 + 0.03 * square - y, square - 0.262))
    tip = np.minimum(box3(x, y - 2.62, z, 0.027, 0.165, 0.024), box3(x, y - 2.68, z, 0.082, 0.025, 0.022))
    d = np.minimum(np.minimum(smin(foot, shaft, 0.02), smin(collar, shaft, 0.012)), np.minimum(house, smin(cap, tip, 0.02)))
    return d + grain(x, y, z, 72, 0.0065) * step(-y, -2.62, -2.45) + 0.0028 * noise(x * 30, y * 30, z * 30, 73)


def stub(x, y, z):
    """What is left of the last candle, run down over the sill."""
    a, r = np.arctan2(z, x), np.hypot(x - 0.012, z + 0.01)
    run = 0.034 + 0.030 * step(-y, -1.835, -1.775) * (0.6 + 0.4 * np.sin(a * 5 + 1.0))
    return np.maximum((r - run) * 0.8, np.maximum(y - 1.868 - 0.25 * x, 1.76 - y))


# name: (shape, box from, box to, triangles, cell)
STONES = {
    "gravestone-round": (disc, (-0.32, DEEP, -0.12), (0.32, 1.04, 0.13), 4000, CELL),
    "gravestone-broken": (broken, (-0.32, DEEP, -0.11), (0.32, 0.68, 0.11), 2500, CELL),
    "fallen": (fallen, (-0.32, 0.28, -0.11), (0.32, 1.06, 0.11), 2500, CELL),
    "gravestone-bevel": (rough_stone, (-0.34, DEEP, -0.17), (0.34, 1.04, 0.17), 4000, CELL),
    "gravestone-cross": (stone_cross, (-0.33, DEEP, -0.19), (0.33, 1.00, 0.19), 3200, CELL),
    "gravestone-wide": (double, (-0.47, DEEP, -0.13), (0.47, 0.76, 0.14), 4400, CELL),
    "gravestone-roof": (housed, (-0.29, DEEP, -0.18), (0.29, 1.09, 0.18), 4800, 0.0052),
    "cross-column": (light_of_the_dead, (-0.43, DEEP, -0.43), (0.43, 2.82, 0.43), 7000, 0.0085),
    "stub": (stub, (-0.09, 1.74, -0.09), (0.09, 1.90, 0.09), 260, 0.0050),
}


def corners(part):
    """One vertex for each corner that faces another way."""
    n = kit._share(part.t, part.n, 40.0)
    key = np.concatenate([part.t.reshape(-1, 1).astype(np.float64), np.round(n.reshape(-1, 3), 3)], 1)
    _, first, back = np.unique(key, axis=0, return_index=True, return_inverse=True)
    return part.v[part.t.ravel()[first]].astype(float), n.reshape(-1, 3)[first].astype(float), back.reshape(-1, 3)


def tone_of(shape, p, n, seed):
    """Dark where dirt gathers and where the ground's wet climbs, streaked by rain, pale where lichen sits on what looks up."""
    at = lambda far: np.clip(kit._sample(shape, (p + n * far).astype(kit.F)) / far, 0, 1)
    open_ = 0.55 * at(0.016) + 0.45 * at(0.05)
    x, y, z = p.T
    rain = 1.0 - 0.20 * np.clip(noise(x * 24, y * 2.0, z * 24, seed + 1) + 0.1, 0, 1) * (np.abs(n[:, 1]) < 0.5)
    lichen = step(fbm(x * 8, y * 8, z * 8, seed + 2), 0.16, 0.42) * (0.35 + 0.65 * np.clip(n[:, 1] + 0.4, 0, 1))
    wet = 0.62 + 0.38 * step(y + 0.10 * noise(x * 7, 0 * y, z * 7, seed + 4), 0.02, 0.30)
    return np.clip((0.30 + 0.70 * open_ ** 1.5) * rain * wet * (1.0 + 0.10 * fbm(x * 3, y * 3, z * 3, seed)) * (1 + 0.42 * lichen), 0.12, 1.5)


_made = {}


def lay(surface, frame, name, mark, tone=1.0):
    """The stone `name` in its place."""
    seed = 300 + 7 * list(STONES).index(name)
    if name not in _made:
        shape, lo, hi, triangles, cell = STONES[name]
        shape = by_hand(shape, seed if name != "fallen" else seed - 7)            # the two halves of one slab
        _made[name] = [(*corners(kit.carve(shape, lo, hi, cell, int(triangles * share), "stone")), shape) for share in SHARES]
    levels, points, normals, tones, count = [], [], [], [], 0
    for p, n, tri, shape in _made[name]:
        levels.append(tri + count)
        points.append(p)
        normals.append(n)
        tones.append(tone_of(shape, p, n, seed))
        count += len(p)
    surface.add(frame, np.concatenate(points), np.concatenate(normals), tone * np.concatenate(tones), mark, levels)
