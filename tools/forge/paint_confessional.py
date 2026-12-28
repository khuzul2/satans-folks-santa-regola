"""Textures of the confessional (forge_confessional.py): planed larch as a solid, worn by the valley, and heavy wool.

Every board is painted as a slice through its own tree: the year rings are evaluated in the board's own three dimensions, so the
figure runs over edges and ends as in real timber, and no two boards share a pattern. On top of that comes what a church in a wet
valley does to a new box: a dark damp foot with a tide line, soot of a tallow candle, edges worn pale by hands, nails that bleed
black into the wood, joiner's marks, scratches. Pure functions of position and seed (numpy only): deterministic, no source image.
"""
from __future__ import annotations

import math

import numpy as np

F = np.float32


# ------------------------------------------------------------------------------------------------------ noise

def _h2(ix: np.ndarray, iy: np.ndarray, seed: int) -> np.ndarray:
    h = ix.astype(np.int64) * 374761393 + iy.astype(np.int64) * 668265263 + seed * 1442695040888963407 % (1 << 40)
    h = (h ^ (h >> 13)) & 0xFFFFFFFF
    h = (h * 1274126177) & 0xFFFFFFFF
    return ((h ^ (h >> 16)) & 0xFFFFFF).astype(F) / F(16777215.0)


def vn(x: np.ndarray, y: np.ndarray, seed: int) -> np.ndarray:
    """2D value noise, 0..1."""
    x, y = np.broadcast_arrays(np.asarray(x, np.float64), np.asarray(y, np.float64))
    ix, iy = np.floor(x), np.floor(y)
    fx, fy = (x - ix).astype(F), (y - iy).astype(F)
    fx, fy = fx * fx * (3 - 2 * fx), fy * fy * (3 - 2 * fy)
    a, b = _h2(ix, iy, seed), _h2(ix + 1, iy, seed)
    c, d = _h2(ix, iy + 1, seed), _h2(ix + 1, iy + 1, seed)
    return (a + (b - a) * fx) * (1 - fy) + (c + (d - c) * fx) * fy


def fbm(x: np.ndarray, y: np.ndarray, seed: int, octaves: int = 3) -> np.ndarray:
    out, amp, tot = 0.0, 1.0, 0.0
    for o in range(octaves):
        out = out + amp * vn(x * 2.03 ** o + 3.1 * o, y * 2.03 ** o + 7.7 * o, seed + 31 * o)
        tot += amp
        amp *= 0.5
    return out / tot


def ss(a: float, b: float, x: np.ndarray) -> np.ndarray:
    t = np.clip((x - a) / (b - a), 0.0, 1.0)
    return t * t * (3 - 2 * t)


def mix(a, b, k):
    k = np.asarray(k)
    return a + (b - a) * (k[..., None] if np.ndim(a) == 3 or np.ndim(b) == 1 else k)


def segment(px: np.ndarray, py: np.ndarray, p0, p1) -> tuple[np.ndarray, np.ndarray]:
    """Distance to the line from p0 to p1 and the place along it (0..1)."""
    dx, dy = p1[0] - p0[0], p1[1] - p0[1]
    k = np.clip(((px - p0[0]) * dx + (py - p0[1]) * dy) / (dx * dx + dy * dy), 0.0, 1.0)
    return np.hypot(px - p0[0] - k * dx, py - p0[1] - k * dy), k


# ------------------------------------------------------------------------------------------------------- wood

EARLY = np.array([0.104, 0.085, 0.068], F)       # linear: pale early wood of dressed larch gone brown
LATE = np.array([0.040, 0.0315, 0.0245], F)      # the hard dark line of each year
WORN = np.array([0.370, 0.322, 0.265], F)        # where hands took colour and dirt off
SOOT = np.array([0.0085, 0.0078, 0.0080], F)
DAMP = np.array([0.0170, 0.0150, 0.0130], F)
IRON = np.array([0.0200, 0.0190, 0.0190], F)
WAX = np.array([0.200, 0.180, 0.148], F)


def wood(a, t, l, w: dict, px_a: float, px_l: float) -> tuple[np.ndarray, np.ndarray, np.ndarray]:
    """Year rings of one board. a, t, l: metres across, out of and along the board. Returns late wood 0..1, tone, knot 0..1."""
    s = w["seed"]
    a0 = w["a0"] + 0.016 * (fbm(l * 0.9, l * 0, s + 1) - 0.5) * 2
    depth = w["d"] + w["slope"] * l + 0.030 * (fbm(l * 0.75, l * 0, s + 2) - 0.5) * 2
    aa = a + 0.0022 * (fbm(a * 14, l * 2.6, s + 3) - 0.5) * 2 + 0.0008 * (vn(a * 60, l * 9, s + 4) - 0.5) * 2
    r = np.sqrt((aa - a0) ** 2 + (t + depth) ** 2)
    knot = np.zeros_like(r)
    ring = r / w["sp"] + 1.1 * (vn(r * 70, r * 0 + 0.5, s + 5) - 0.5) * 2
    for ka, kl, kr in w["knots"]:
        dk = np.hypot(aa - ka, (l - kl) / 1.35) * (1 + 0.16 * (vn(a * 90 + 5, l * 70, s + 6) - 0.5))
        ring = ring + 3.4 * np.exp(-(dk / (2.1 * kr)) ** 2) * (kr / 0.012) + 1.3 * np.exp(-(dk / (4.5 * kr)) ** 2)
        k = ss(kr * 1.12, kr * 0.90, dk)
        ring = np.where(k > 0, ring * (1 - k) + (dk / 0.0016) * k, ring)
        knot = np.maximum(knot, k)
    g = np.hypot(np.gradient(ring, axis=1), np.gradient(ring, axis=0))         # cycles per texel: too fine rings fade to their mean
    seen = ss(0.46, 0.17, g)
    idx = np.floor(ring)
    f = ring - idx
    late = ss(0.30, 0.88, f) * (1 - ss(0.93, 1.0, f))
    late = late * (0.55 + 0.9 * _h2(idx, idx * 0, s + 7))
    late = 0.36 + (np.clip(late, 0, 1.2) - 0.36) * seen
    tone = 1.0 + 0.16 * (_h2(idx // 3, idx * 0, s + 8) - 0.5) * seen
    return late, tone, knot


def paint_wood(isl: dict, ao: np.ndarray, world: dict) -> tuple[np.ndarray, np.ndarray, np.ndarray]:
    """One island: albedo (linear), height (m) and roughness. isl: grids a, t, l, P (world), s (along the section), edge, tag, wood."""
    a, t, l, P, tag, w = isl["a"], isl["t"], isl["l"], isl["P"], isl["tag"], isl["wood"]
    sd = w["seed"]
    X, Y, Z = P[..., 0], P[..., 1], P[..., 2]
    late, tone, knot = wood(a, t, l, w, isl["px_a"], isl["px_l"])
    fine = 0.6 * vn(a * 520 + t * 520, l * 7, sd + 11) + 0.4 * vn(a * 1500 + t * 1500, l * 22, sd + 12)         # fibres
    pore = ss(0.80, 0.93, vn(a * 900 + t * 900, l * 46, sd + 13)) * ss(0.25, 0.6, vn(a * 40, l * 3, sd + 14))
    broad = fbm(a * 7 + sd, l * 1.4, sd + 15, 3)
    col = mix(np.broadcast_to(EARLY, late.shape + (3,)), LATE, np.clip(late, 0, 1))
    col = col * (tone * w["tone"] * (0.82 + 0.36 * fine) * (0.72 + 0.56 * broad) * (1 - 0.45 * pore))[..., None]
    col = mix(col, col * np.array([0.50, 0.44, 0.40], F), knot * 0.85)
    h = (late - 0.36) * 0.00008 + (fine - 0.5) * 0.00007 - pore * 0.00012
    rough = 0.66 + 0.10 * (fine - 0.5) - 0.06 * late

    # the plane's tracks: long shallow hollows a hand wide, a faint ridge where two strokes meet
    if isl["planed"]:
        pw = 0.043
        q = a / pw + 0.35 * (vn(l * 0.6, l * 0, sd + 16) - 0.5) + sd * 0.37
        qf = np.abs(q - np.floor(q) - 0.5) * 2
        h = h + 0.00016 * qf ** 2 + 0.00004 * np.sin(l * 2 * math.pi / 0.011 + 6 * vn(q // 1, l * 0, sd + 17)) * ss(0.62, 0.8, vn(np.floor(q) * 3.3, l * 1.7, sd + 18))

    # drying cracks: from the ends and out of the knots, along the grain
    for ca, l0, l1, wd in w["cracks"]:
        line = ca + 0.0035 * (fbm(l * 9, l * 0, sd + 19) - 0.5) * 2 + 0.0008 * (vn(l * 80, l * 0, sd + 20) - 0.5)
        wide = wd * ss(l0 - 1e-4, l0 + 0.03, l) * ss(l1 + 1e-4, l1 - 0.10, l) if l0 > 0.02 else wd * ss(l1, l1 - (l1 - l0) * 0.9, l)
        c = ss(1.0, 0.35, np.abs(a - line) / np.maximum(wide, 1e-5)) * (wide > 1e-5) * isl["face"]
        col = mix(col, col * 0.16, c)
        h = h - 0.0010 * c
        rough = np.maximum(rough, 0.85 * c)

    # world marks: scratches, joiner's numerals, the circle against evil
    for m in world["marks"]:
        if m["tag"] != tag or (m.get("only") and not isl["name"].startswith(m["only"])):
            continue
        u, v = P[..., m["axes"][0]], P[..., m["axes"][1]]
        if u.max() < m["box"][0] or u.min() > m["box"][2] or v.max() < m["box"][1] or v.min() > m["box"][3]:
            continue
        cut = np.zeros_like(a)
        for seg in m["segments"]:
            d, k = segment(u, v, seg[0], seg[1])
            taper = (0.35 + 0.65 * np.sin(np.clip(k, 0.02, 0.98) * math.pi) ** 0.6) if m.get("taper") else 1.0
            cut = np.maximum(cut, ss(1.0, 0.25, d / (m["width"] * taper * (0.8 + 0.5 * vn(u * 300, v * 300, 77)))))
        for c in m.get("arcs", []):
            d = np.abs(np.hypot(u - c[0], v - c[1]) - c[2])
            inside = ss(c[5] + 0.0006, c[5], np.hypot(u - c[3], v - c[4]))
            cut = np.maximum(cut, ss(1.0, 0.25, d / (m["width"] * (0.7 + 0.6 * vn(u * 200, v * 200, 78)))) * inside)
        cut = cut * isl["face"] * m.get("strength", 1.0)
        fresh = m.get("pale", 0.5)
        col = mix(col, WORN * 1.1 if fresh > 0.5 else col * 0.35, cut * (0.95 if fresh > 0.5 else 0.85))
        h = h - m["depth"] * cut

    # nails: a square forged head set into the wood, iron black, bleeding down the grain
    nail = np.zeros_like(a)
    for na, nl in isl["nails"]:
        da, dl = a - na, l - nl
        turn = 0.6 * (_h2(np.array([int(nl * 991)]), np.array([int(na * 997)]), sd)[0] - 0.5)
        x, y = da * math.cos(turn) - dl * math.sin(turn), da * math.sin(turn) + dl * math.cos(turn)
        nr = isl["nail_r"]
        d = (np.abs(x) ** 3.2 + np.abs(y) ** 3.2) ** (1 / 3.2)
        n = ss(nr * 1.08, nr * 0.90, d) * isl["face"]
        dish = ss(nr * 2.4, nr * 1.0, d) * (1 - n) * isl["face"]
        down = isl["down"]                                                                      # +1: the board's l runs up
        run = np.exp(-(da / (nr * (0.9 + 0.5 * vn(l * 60, a * 200, sd + 21)))) ** 2) * ss(-0.002, 0.004, -dl * down) * np.exp(np.minimum(dl * down, 0) / (nr * 9)) if down else 0.0
        col = mix(col, col * 0.22, np.clip(run * 0.8 + dish * 0.6, 0, 1))
        col = mix(col, IRON * (0.7 + 0.7 * vn(a * 700, l * 700, sd + 22))[..., None], n)
        h = h - 0.0004 * dish + n * (0.0010 - 0.0007 * (d / nr) ** 2)
        rough = mix(rough, 0.62, n)
        nail = np.maximum(nail, n)

    inside = tag in ("part", "in", "sill", "kneel", "lath", "frame", "floor", "ceil", "bracket")

    # hands and knees: pale, smooth, the grain rubbed flat
    wear = np.zeros_like(a)
    edge = isl["edge"]
    brk = ss(0.30, 0.72, fbm(l * 16, a * 30 + t * 30, sd + 23, 3))
    wear += edge * (0.10 + 0.30 * brk)
    if tag == "post":
        hold = np.exp(-((Y - 1.24) / 0.36) ** 2)                                                    # where one takes hold to step in
        for gx, amount in world["grips"]:
            near = ss(0.085, 0.010, np.abs(X - gx) + 0.55 * np.maximum(1.05 - Z, 0) * 0.6)
            patch = 0.45 + 0.75 * fbm(a * 24 + t * 24, l * 5.5, sd + 24, 3)
            wear += amount * hold * near * patch * 1.7
    if tag == "head":
        wear += edge * 0.15
    if tag == "sill":
        for gz in (0.415, 0.60):
            wear += 0.95 * np.exp(-((Z - gz) / 0.075) ** 2) * ss(-0.075, -0.125, X) * (0.5 + 0.8 * brk)
    if tag == "kneel":
        for gz in (0.405, 0.605):
            wear += 1.15 * np.exp(-((Z - gz) / 0.085) ** 2 - ((X + 0.165) / 0.085) ** 2) * (0.55 + 0.6 * fbm(a * 20, l * 8, sd + 25, 3))
    if tag == "threshold":
        wear += 0.75 * np.exp(-((X + 0.45) / 0.20) ** 2) * ss(0.03, 0.07, Y) * (0.4 + 0.9 * brk)
    if tag == "floor":
        wear += 0.38 * np.exp(-((X + 0.52) / 0.20) ** 2 - ((Z - 0.56) / 0.26) ** 2) * (0.4 + 0.9 * fbm(X * 9, Z * 9, 91, 3))
    if tag == "lath":
        d = np.hypot((Z - 0.50) / 0.15, (Y - 1.60) / 0.17)
        wear += edge * 0.35 * ss(1.3, 0.3, d) * (0.4 + 0.9 * brk)
    if tag == "bench":
        wear += (0.35 + 0.5 * edge) * brk
    wear = np.clip(wear, 0, 1)
    flat = 0.5 * (EARLY + LATE) * 1.0
    col = mix(col, mix(np.broadcast_to(WORN, col.shape), col * 2.5, np.full(a.shape, 0.42, F)), wear * 0.85)
    rough = rough - 0.13 * wear
    h = h * (1 - 0.4 * wear) - 0.00025 * wear

    # grease of foreheads and hands round the lattice: darker, a dull shine
    if tag in ("frame", "lath", "part"):
        d = np.hypot((Z - 0.50) / 0.27, (Y - 1.61) / 0.30)
        g = ss(1.25, 0.70, d) * (0.35 + 0.8 * fbm(Z * 11, Y * 11, 92, 3)) * (1 - 0.8 * wear)
        g = g * (1.0 if tag == "frame" else 0.55)
        col = col * (1 - 0.42 * np.clip(g, 0, 1))[..., None]
        rough = rough - 0.16 * np.clip(g, 0, 1)

    # soot: a tallow candle stood on the sill's end and on the middle post
    soot = np.zeros_like(a)
    for (sx, sy, sz, plane, amount) in world["soot"]:
        if plane == "x" and tag in ("part", "frame", "lath", "sill", "bracket"):
            up = Y - sy
            side = Z - sz + 0.018 * np.sin(up * 9.0) + 0.030 * (fbm(up * 5, Z * 3, 93, 2) - 0.5)
            wdt = 0.050 + 0.17 * np.maximum(up, 0) ** 0.8
            s = np.exp(-(side / wdt) ** 2) * ss(-0.01, 0.07, up) * (1 - 0.35 * ss(0.15, 0.75, up))
            soot = np.maximum(soot, amount * s * (0.62 + 0.6 * fbm(Z * 16, Y * 6, 94, 3)))
        if plane == "x" and tag == "ceil":
            d = np.hypot(X - sx, Z - sz)
            soot = np.maximum(soot, amount * 0.95 * np.exp(-(d / 0.20) ** 2) * (0.6 + 0.6 * fbm(X * 9, Z * 9, 95, 3)))
        if plane == "z" and tag in ("post", "frieze", "cornice", "head"):
            up = Y - sy
            side = X - sx + 0.012 * np.sin(up * 11.0) + 0.02 * (fbm(up * 5, X * 3, 96, 2) - 0.5)
            wdt = 0.026 + 0.16 * np.maximum(up, 0) ** 0.8
            s = np.exp(-(side / wdt) ** 2) * ss(-0.01, 0.08, up) * (1 - 0.55 * ss(0.2, 0.8, up)) * ss(1.0, 1.03, Z)
            soot = np.maximum(soot, amount * s * (0.6 + 0.6 * fbm(X * 16, Y * 6, 97, 3)))
    if tag == "sill":                                                                              # the candle burnt down into the wood
        d = np.hypot(X + 0.085, Z - 0.285) * (1 + 0.25 * (fbm(X * 60, Z * 60, 98, 2) - 0.5))
        soot = np.maximum(soot, 1.1 * ss(0.034, 0.018, d))
    soot = np.clip(soot, 0, 1)
    col = mix(col, SOOT, soot * 0.96)
    rough = mix(rough, 0.95, soot * 0.9)
    h = h * (1 - 0.6 * soot)

    # damp: it climbs the grain from the floor, a dark ragged front with a thin pale line of salt above it
    if tag not in ("sill", "lath", "frame", "shutter", "cornice", "frieze", "ceil", "head", "bench"):
        along = Z if abs(isl["T"][0]) > 0.5 else X
        reach = (0.22 if inside else 0.40) * world["damp"].get(isl["name"], 1.0)
        front = reach * (0.55 + 0.9 * fbm(along * 3.1, along * 0 + 0.3, 99, 3)) + 0.13 * (vn(a * 95 + t * 95, l * 1.7, sd + 26) - 0.45) + 0.05 * (vn(a * 320 + t * 320, l * 5, sd + 27) - 0.5)
        wet = ss(0.10, -0.07, Y - front)
        rot = ss(0.085, 0.0, Y + 0.05 * (fbm(along * 22, Y * 10, 100, 3) - 0.5)) * (0.6 if tag == "floor" else 1.0)
        if tag in ("floor", "kneel", "threshold"):
            wet = wet * (0.45 if tag != "floor" else 0.55) * (1 - 0.75 * wear)
            rot = rot * 0.35
        col = mix(col, col * 0.24 + DAMP * 0.35, wet * 0.95)
        salt = ss(0.024, 0.004, np.abs(Y - front - 0.055)) * ss(0.45, 0.7, vn(a * 160 + t * 160, l * 12, sd + 28)) * (0 if tag in ("floor", "kneel", "threshold") else 1)
        col = mix(col, np.array([0.150, 0.144, 0.130], F), salt * 0.5)
        mould = ss(0.60, 0.80, fbm(a * 60 + t * 60, l * 60, sd + 29, 3)) * wet
        col = mix(col, np.array([0.060, 0.064, 0.056], F), mould * 0.38)
        col = mix(col, np.array([0.0085, 0.0078, 0.0072], F), rot * 0.85)
        rough = mix(rough, 0.90, np.maximum(wet, rot))
        h = h - wet * (late - 0.36) * -0.00022 - rot * 0.0007 * fbm(a * 180 + t * 180, l * 40, sd + 30, 2)

    # rain and mop water, dust on what lies flat
    if tag in ("out", "door", "post", "frieze"):
        run = ss(0.60, 0.86, vn((X + Z) * 34, Y * 0.5 + sd % 7, 101)) * ss(1.0, 2.1, Y)
        col = col * (1 - 0.30 * run)[..., None]
    if tag in ("cornice", "lid"):
        up = isl["up"]
        col = mix(col, np.array([0.105, 0.098, 0.088], F), up * (0.35 + 0.45 * fbm(X * 12, Z * 12, 102, 3)))
        rough = mix(rough, 0.95, up)
    if tag == "priest":                                                                            # nobody is meant to see in there
        col = col * 0.42
        rough = mix(rough, 0.92, np.full(a.shape, 0.7, F))
    if tag == "bench":
        col = col * 0.80
    if tag == "shutter":
        col = col * 0.72

    # dirt in the corners, from the baked occlusion
    crev = ss(0.72, 0.25, ao)
    dirt = np.clip(crev * (0.55 + 0.6 * fbm(a * 50 + t * 50, l * 16, sd + 31, 3)), 0, 1) * (1 - 0.6 * nail)
    col = mix(col, np.array([0.0120, 0.0105, 0.0092], F), dirt * 0.62)
    rough = mix(rough, 0.92, dirt * 0.7)
    return np.clip(col, 0.004, 0.5), h, np.clip(rough, 0.40, 0.98)


def paint_iron(isl: dict, ao: np.ndarray, world: dict) -> tuple[np.ndarray, np.ndarray, np.ndarray]:
    a, t, l, sd = isl["a"], isl["t"], isl["l"], isl["wood"]["seed"]
    n = fbm(a * 260 + t * 260, l * 200, sd, 3)
    big = fbm(a * 40, l * 26, sd + 1, 3)
    col = IRON[None, None, :] * (0.65 + 0.9 * n)[..., None]
    rust = ss(0.52, 0.75, big) * ss(0.35, 0.65, n)
    col = mix(col, np.array([0.050, 0.034, 0.024], F), rust * 0.8)
    col = mix(col, np.array([0.110, 0.106, 0.102], F), isl["edge"] * 0.35 * ss(0.4, 0.7, n))
    return col, (n - 0.5) * 0.0005, 0.66 + 0.2 * rust


def paint_wax(isl: dict, ao: np.ndarray, world: dict) -> tuple[np.ndarray, np.ndarray, np.ndarray]:
    a, l, sd = isl["a"], isl["l"], isl["wood"]["seed"]
    n = fbm(a * 120, l * 90, sd, 3)
    col = WAX[None, None, :] * (0.55 + 0.75 * n)[..., None]
    col = mix(col, np.array([0.035, 0.030, 0.026], F), ss(0.62, 0.80, fbm(a * 300, l * 300, sd + 1, 2)) * 0.7)
    return col, (n - 0.5) * 0.0010, 0.52 + 0.2 * n


def paint_dark(isl: dict, ao: np.ndarray, world: dict) -> tuple[np.ndarray, np.ndarray, np.ndarray]:
    z = np.zeros_like(isl["a"])
    return np.broadcast_to(np.array([0.006, 0.0055, 0.0052], F), z.shape + (3,)).copy(), z, z + 0.95


PAINTERS = {"wood": paint_wood, "iron": paint_iron, "wax": paint_wax, "dark": paint_dark}


def normal_from_height(h: np.ndarray, px_a: float, px_l: np.ndarray, gain: float) -> np.ndarray:
    """Tangent-space normal (OpenGL, +Y along the board) of a height in metres; rows run DOWN the image, so along -l."""
    dx = np.gradient(h, axis=1) * px_a * gain
    dy = -np.gradient(h, axis=0) * px_l * gain
    n = np.stack([-dx, -dy, np.ones_like(h)], -1)
    return n / np.linalg.norm(n, axis=-1, keepdims=True)


def srgb(x: np.ndarray) -> np.ndarray:
    x = np.clip(x, 0, 1)
    return np.where(x <= 0.0031308, x * 12.92, 1.055 * x ** (1 / 2.4) - 0.055)


# ------------------------------------------------------------------------------------------------------ cloth

def paint_cloth(res: int, width: float, height: float, hem: float) -> dict[str, np.ndarray]:
    """The curtain laid flat: u runs from its leading edge (the one hands pull) to the fixed one, v from hem to top. Undyed grey-brown wool, felted."""
    v, u = np.mgrid[0:res, 0:res].astype(F)
    x = (u + 0.5) / res * width
    y = (1 - (v + 0.5) / res) * height
    px, py = res / width, res / height
    warp = vn(x * 420, y * 34, 1) * 0.55 + vn(x * 210, y * 15, 2) * 0.45                       # threads, thick and thin
    weft = vn(x * 30, y * 300, 3) * 0.55 + vn(x * 13, y * 170, 4) * 0.45
    felt = fbm(x * 260, y * 230, 5, 2)
    broad = fbm(x * 5, y * 3, 6, 4)
    band = vn(x * 0 + 0.5, y * 9, 7) * 0.5 + vn(x * 0 + 0.5, y * 41, 8) * 0.5                  # weft bands of the loom
    tone = (0.62 + 0.30 * warp + 0.30 * weft + 0.32 * (felt - 0.5)) * (0.70 + 0.62 * broad) * (0.90 + 0.2 * band)
    col = np.array([0.064, 0.058, 0.052], F)[None, None, :] * tone[..., None]
    h = (warp - 0.5) * 0.00042 + (weft - 0.5) * 0.00042 + (felt - 0.5) * 0.00030
    rough = 0.94 + 0.04 * (felt - 0.5)
    # hem and leading edge: turned over and sewn with thick thread
    for d, along in ((y, x), (x, y)):
        inside = ss(hem + 0.003, hem - 0.003, d)
        h = h + inside * 0.0011
        st = np.abs(d - (hem - 0.007))
        dash = ss(0.35, 0.45, np.abs((along / 0.017) % 1.0 - 0.5) * 2)
        stitch = ss(0.0022, 0.0010, st) * dash
        col = mix(col, np.array([0.115, 0.105, 0.092], F), stitch * 0.75)
        h = h + stitch * 0.0008 - ss(0.005, 0.002, st) * 0.0008
        col = col * (1 - 0.30 * ss(0.004, 0.0, np.abs(d - hem)))[..., None]
    # hands: the leading edge is greasy dark in the middle of the grip and rubbed pale on its rim
    grip = np.exp(-((y - height * 0.62) / 0.22) ** 2)
    grease = grip * ss(0.22, 0.03, x) * (0.45 + 0.8 * fbm(x * 22, y * 14, 9, 3))
    col = col * (1 - 0.50 * np.clip(grease, 0, 1))[..., None]
    rough = rough - 0.14 * np.clip(grease, 0, 1)
    rub = np.exp(-((y - height * 0.62) / 0.30) ** 2) * ss(0.012, 0.002, x) + 0.35 * ss(0.008, 0.001, x)
    col = mix(col, np.array([0.180, 0.164, 0.142], F), np.clip(rub, 0, 1) * 0.55)
    # damp and mud from the floor, a tide line, older stains, moth and a darned tear
    front = 0.17 + 0.20 * fbm(x * 4.2, x * 0, 10, 3) + 0.02 * (vn(x * 160, y * 10, 11) - 0.5)
    wet = ss(0.05, -0.05, y - front)
    col = mix(col, col * 0.40 + np.array([0.007, 0.006, 0.005], F), wet * 0.9)
    tide = ss(0.016, 0.003, np.abs(y - front - 0.04)) * (0.4 + 0.6 * vn(x * 40, y * 40, 12))
    col = mix(col, col * 1.7, tide * 0.35)
    mud = ss(0.60, 0.78, fbm(x * 26, y * 26, 13, 3)) * ss(0.45, 0.05, y)
    col = mix(col, np.array([0.060, 0.050, 0.041], F), mud * 0.55)
    for cx, cy, r, k in ((0.62, 1.05, 0.13, 0.45), (1.02, 0.74, 0.10, 0.35), (0.35, 1.52, 0.07, 0.30)):
        d = np.hypot((x - cx), (y - cy) * 0.7) / (r * (0.75 + 0.5 * fbm(x * 12, y * 12, 14, 3)))
        col = col * (1 - k * ss(1.0, 0.80, d) * (0.55 + 0.45 * ss(0.5, 0.95, d)))[..., None]
    dx, dy = x - 0.78, y - 1.36
    tear = ss(0.012, 0.004, np.abs(dx + 0.14 * dy)) * ss(0.052, 0.042, np.abs(dy))
    darn = tear * ss(0.30, 0.55, np.abs(((dy + 0.3 * dx) / 0.0052) % 1.0 - 0.5) * 2)
    col = mix(col, np.array([0.030, 0.027, 0.024], F), tear * 0.7)
    col = mix(col, np.array([0.135, 0.124, 0.108], F), darn * 0.7)
    h = h + darn * 0.0009
    n = normal_from_height(h, px, np.full((res, 1), py, F), 1.0)
    return {"albedo": srgb(np.clip(col, 0.004, 0.4)), "normal": n * 0.5 + 0.5, "rough": np.clip(rough, 0.6, 1.0)}
