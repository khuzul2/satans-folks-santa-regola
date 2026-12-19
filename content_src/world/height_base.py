"""Deterministic valley heightmap (architecture.md 8.2, game-design.md 3).

Writes content_src/world/out/height.r32: 1025 x 1025 little-endian float32,
row-major with rows running along +Z. Sample (i, j) is the height at
x = -512 + i, z = -512 + j (metres). The origin (the well) is at height 0.

Also writes out/backdrop.r32 (513 x 513 floats, 8 m spacing, x and z from -2048 to 2048) and
out/backdrop_col.png (the vertex colours of the far mountains): the same natural terrain function
continued beyond the slice, so the mountain ring meets the built valley walls without a seam
(tools/world/build_terrain.gd turns them into the far meshes).

Shape of the land (L4): the village is a sloping shelf at the foot of the north wall (about 15 m of fall
from the north houses to the gate), the valley floor is a ragged corridor (folds, hummocks, a gully) that
climbs south to a saddle at the arrival point, and walls rise from the floor edge: forested slopes first,
then steeper rock, then, beyond the slice, the far peaks.

Run:  python content_src/world/height_base.py
"""
import json
import math
from pathlib import Path

import numpy as np

HERE = Path(__file__).parent
OUT = HERE / "out"
N = 1025
SIZE = 1024.0
ORIGIN = -512.0
SEED = 20261217

# The slice builds this union of rectangles (x0, z0, x1, z1); see M1-07.
BUILT_RECTS = [(-128.0, -128.0, 256.0, 320.0), (-64.0, 320.0, 64.0, 512.0)]

AXIS = np.arange(N, dtype=np.float64) + ORIGIN
XX, ZZ = np.meshgrid(AXIS, AXIS)  # ZZ[j, i] = z of row j

BACK_HALF = 2048.0
BACK_STEP = 8.0
BACK_N = int(2 * BACK_HALF / BACK_STEP) + 1  # 513


def smoothstep(e0, e1, x):
    t = np.clip((np.asarray(x, dtype=np.float64) - e0) / (e1 - e0), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


_LAT = {}


def _lattice(seed):
    if seed not in _LAT:
        _LAT[seed] = np.random.default_rng(seed).random((512, 512))
    return _LAT[seed]


def value_noise(seed, X, Z, cell_x, cell_z=None):
    """Smooth lattice noise in [0, 1] at arbitrary coordinates; cells may be anisotropic."""
    lat = _lattice(seed)
    cz = cell_x if cell_z is None else cell_z
    u = X / cell_x + 100.0
    v = Z / cz + 100.0
    i0 = np.floor(u).astype(np.int64)
    j0 = np.floor(v).astype(np.int64)
    fu = u - i0
    fv = v - j0
    fu = fu * fu * (3.0 - 2.0 * fu)
    fv = fv * fv * (3.0 - 2.0 * fv)
    i0 &= 511
    j0 &= 511
    i1 = (i0 + 1) & 511
    j1 = (j0 + 1) & 511
    a = lat[j0, i0] * (1 - fu) + lat[j0, i1] * fu
    b = lat[j1, i0] * (1 - fu) + lat[j1, i1] * fu
    return a * (1 - fv) + b * fv


def fbm(seed, X, Z, cell, octaves=4, cell_z=None):
    total = 0.0
    amp = 1.0
    norm = 0.0
    for k in range(octaves):
        total = total + amp * value_noise(seed + 101 * k, X, Z, cell / (2 ** k),
                                          None if cell_z is None else cell_z / (2 ** k))
        norm += amp
        amp *= 0.5
    return total / norm * 2.0 - 1.0  # about [-1, 1]


def blur1d(values, sigma):
    r = int(sigma * 3)
    k = np.exp(-0.5 * (np.arange(-r, r + 1) / sigma) ** 2)
    k /= k.sum()
    padded = np.concatenate([np.full(r, values[0]), values, np.full(r, values[-1])])
    return np.convolve(padded, k, mode="valid")


# ---------------------------------------------------------------------------------------------
# The land
# ---------------------------------------------------------------------------------------------

# Height of the valley floor along z (metres, the well is 0). Village shelf falls south, the floor then
# rises along the road to the saddle at the arrival point (z 470) and beyond it.
FLOOR_PROFILE = [(-2200, 22.0), (-128, 22.0), (-100, 19.0), (-75, 11.5), (-60, 6.3), (-50, 3.5), (-38, 1.7), (-18, 0.6),
                 (0, 0.0), (24, -0.6), (60, -4.2), (92, -8.0), (118, -10.2), (150, -11.4), (196, -9.6), (250, -4.4),
                 (320, 1.7), (400, 9.6), (470, 17.8), (490, 19.2), (2200, 19.8)]
_PZ = np.arange(-2200.0, 2200.5, 1.0)
_PH = blur1d(np.interp(_PZ, [p[0] for p in FLOOR_PROFILE], [p[1] for p in FLOOR_PROFILE]), 12.0)

# Wall height above the floor against distance from the floor's edge (metres).
WALL_PROFILE = [(0, 0.0), (8, 1.5), (25, 11.0), (60, 31.0), (110, 62.0), (200, 125.0), (320, 215.0), (500, 380.0),
                (800, 700.0), (1200, 1170.0), (1800, 1760.0), (4000, 2300.0)]
_WD = np.arange(0.0, 4001.0, 1.0)
_WH = blur1d(np.interp(_WD, [p[0] for p in WALL_PROFILE], [p[1] for p in WALL_PROFILE]), 14.0)

# Floor shapes: ("rect", cx, cz, ex, ez) or ("seg", ax, az, bx, bz, half_width_a, half_width_b).
FLOOR_SHAPES = [
    ("rect", 2.5, 25.0, 102.5, 100.0),            # the village shelf, x -100..105, z -75..125
    ("seg", 0, 120, 0, 196, 40, 42),               # the gate and the road to the crossroads
    ("seg", 0, 196, 0, 330, 42, 30),               # the road south: folds and a narrowing
    ("seg", 0, 330, 0, 470, 20, 15),               # the pass road
    ("seg", 0, 470, 0, 482, 15, 11),               # the saddle
    ("seg", 0, 196, 195, 214, 38, 28),             # track east
    ("seg", 195, 214, 212, 222, 28, 24),
    ("seg", 0, 196, -95, 190, 38, 28),             # track west
]
SMOOTH_K = 18.0


def seg_sd(X, Z, ax, az, bx, bz, wa, wb):
    dx, dz = bx - ax, bz - az
    t = np.clip(((X - ax) * dx + (Z - az) * dz) / (dx * dx + dz * dz), 0.0, 1.0)
    return np.hypot(X - (ax + t * dx), Z - (az + t * dz)) - (wa + (wb - wa) * t)


def rect_sd(X, Z, cx, cz, ex, ez):
    qx = np.abs(X - cx) - ex
    qz = np.abs(Z - cz) - ez
    return np.hypot(np.maximum(qx, 0.0), np.maximum(qz, 0.0)) + np.minimum(np.maximum(qx, qz), 0.0)


def floor_distance(X, Z):
    """Signed distance to the valley floor: negative on it, positive on the walls (smooth union)."""
    sds = []
    for s in FLOOR_SHAPES:
        if s[0] == "rect":
            sds.append(rect_sd(X, Z, *s[1:]))
        else:
            sds.append(seg_sd(X, Z, *s[1:]))
    stack = np.stack(sds)
    m = stack.min(axis=0)
    d = m - SMOOTH_K * np.log(np.exp(-(stack - m) / SMOOTH_K).sum(axis=0))
    # Pinch points and bulges of the floor edge.
    d = d + 8.0 * fbm(SEED + 7, X, Z, 70.0, 2) * smoothstep(-20.0, 10.0, d)
    return d


def natural_height(X, Z, with_parts=False):
    """The land without roads, pads or streams."""
    X = np.asarray(X, dtype=np.float64)
    Z = np.asarray(Z, dtype=np.float64)
    d = floor_distance(X, Z)
    dp = np.maximum(d, 0.0)
    floor = np.interp(Z, _PZ, _PH) + 0.012 * np.clip(X, -300, 300)
    wall = np.interp(dp, _WD, _WH)
    mod = 1.0 + 0.30 * fbm(SEED + 1, X, Z, 160.0, 3) * smoothstep(20.0, 140.0, dp) \
        + 0.35 * fbm(SEED + 2, X, Z, 520.0, 3) * smoothstep(200.0, 700.0, dp)
    wall = wall * np.maximum(mod, 0.4)
    spurs = (1.0 - np.abs(fbm(SEED + 3, X, Z, 58.0, 3))) ** 2 * 15.0 * smoothstep(25.0, 110.0, dp)
    peaks = (1.0 - np.abs(fbm(SEED + 4, X, Z, 300.0, 4))) ** 2.2 * 300.0 * smoothstep(300.0, 950.0, dp)
    crags = 3.0 * fbm(SEED + 5, X, Z, 14.0, 2) * smoothstep(20.0, 90.0, dp)
    # Folds across the road: low ridges and hollows that hide what is ahead.
    calm = smoothstep(20.0, 62.0, np.hypot(X, Z - 196.0)) * smoothstep(30.0, 110.0, np.hypot(X, Z - 470.0))
    fold_mask = calm * smoothstep(125.0, 200.0, Z) * (1.0 - smoothstep(25.0, 110.0, dp)) * (1.0 - smoothstep(470.0, 520.0, Z))
    folds = 4.2 * fbm(SEED + 6, X, Z, 52.0, 3, cell_z=34.0) * fold_mask
    knolls = 2.2 * fbm(SEED + 8, X, Z, 24.0, 2) * (1.0 - smoothstep(10.0, 90.0, dp)) \
        * (0.35 + 0.65 * smoothstep(110.0, 190.0, Z)) * (0.2 + 0.8 * calm)
    # Cliff bands between forested benches: the wall climbs in ledges, the rock shows where it is steep.
    wd = dp + 14.0 * fbm(SEED + 10, X, Z, 40.0, 2)
    t = np.maximum(wd, 0.0) / 46.0
    ledge = (np.floor(t) + smoothstep(0.76, 1.0, t - np.floor(t))) * 15.0
    ledge_mask = smoothstep(-0.25, 0.30, fbm(SEED + 11, X, Z, 46.0, 2)) * smoothstep(32.0, 70.0, dp)
    ledges = ledge * ledge_mask * (1.0 - 0.6 * smoothstep(500.0, 1200.0, dp))
    swell = 2.5 * fbm(SEED + 9, X, Z, 75.0, 2) * (1.0 - smoothstep(20.0, 70.0, dp)) * smoothstep(-30.0, 40.0, Z)
    relief = wall + ledges + peaks
    relief = np.where(relief < 700.0, relief, 700.0 + 800.0 * np.tanh((relief - 700.0) / 800.0))  # peaks top out near 1500 m
    h = floor + swell + relief + spurs + crags + folds + knolls
    if with_parts:
        return h, dp
    return h


def village_relief(X, Z):
    """Micro-relief of the village basin (R2-T): plot terraces, hummocks and a few hollows, within ~150 m of the
    square, faded out on the walls. Added to the natural land before the pads and roads are stamped, so every
    building pad and every road grade is still set afterwards."""
    X = np.asarray(X, dtype=np.float64)
    Z = np.asarray(Z, dtype=np.float64)
    r = np.hypot(X - 10.0, Z - 25.0)
    m = 1.0 - smoothstep(105.0, 165.0, r)
    # The square and the churchyard stay level: their pads read the ground round them, and the church steps are fixed.
    m = m * smoothstep(40.0, 58.0, np.hypot(X, Z)) * smoothstep(22.0, 38.0, np.hypot(X, Z + 38.0))
    # Terraces: the shelf steps down south in irregular plot steps (a riser of 0.5..1.6 m, treads that lean back).
    warp = 22.0 * fbm(SEED + 31, X, Z, 46.0, 2)
    t = (Z + warp + 0.18 * X) / 19.0
    f = t - np.floor(t)
    saw = f - smoothstep(0.55, 1.0, f)                  # tread rising, then a quick riser
    patch = smoothstep(-0.30, 0.15, fbm(SEED + 32, X, Z, 38.0, 2))     # terraces only on some plots
    amp = 1.0 + 0.6 * fbm(SEED + 33, X, Z, 30.0, 2)
    terr = 1.7 * (saw - 0.5) * amp * patch              # treads level out the fall of the shelf, risers drop
    # Hummocks and furrows between the plots.
    hum = 0.85 * fbm(SEED + 34, X, Z, 15.0, 3) + 0.45 * fbm(SEED + 35, X, Z, 6.5, 2)
    # Two gentle hollows and a rise.
    shape = 0.0
    for (cx, cz, rad, dep) in ((38.0, 36.0, 15.0, -1.9), (-34.0, 100.0, 17.0, -2.2), (-52.0, -34.0, 12.0, -1.4),
                               (66.0, 92.0, 14.0, 1.6)):
        shape = shape + dep * np.exp(-((X - cx) ** 2 + (Z - cz) ** 2) / (2.0 * (rad * 0.5) ** 2))
    dp = floor_distance(X, Z)
    m = m * (1.0 - 0.85 * np.exp(-((X - 20.0) ** 2 + (Z + 44.0) ** 2) / (2.0 * 17.0 ** 2)))  # the rectory lane stays gentle
    return (terr + hum + shape) * m * (1.0 - smoothstep(0.0, 30.0, dp))


# ---------------------------------------------------------------------------------------------
# Streams, pads, roads
# ---------------------------------------------------------------------------------------------

def load_json(name):
    with open(HERE / name, encoding="utf-8") as f:
        return json.load(f)


def sample_bilinear(h, x, z):
    u = np.clip(np.asarray(x) - ORIGIN, 0, N - 1.001)
    v = np.clip(np.asarray(z) - ORIGIN, 0, N - 1.001)
    i0 = np.floor(u).astype(int)
    j0 = np.floor(v).astype(int)
    fu = u - i0
    fv = v - j0
    a = h[j0, i0] * (1 - fu) + h[j0, i0 + 1] * fu
    b = h[j0 + 1, i0] * (1 - fu) + h[j0 + 1, i0 + 1] * fu
    return a * (1 - fv) + b * fv


def catmull(points, step=0.5):
    p = np.array(points, dtype=np.float64)
    ext = np.vstack([2 * p[0] - p[1], p, 2 * p[-1] - p[-2]])
    out = []
    for k in range(1, len(ext) - 2):
        p0, p1, p2, p3 = ext[k - 1], ext[k], ext[k + 1], ext[k + 2]
        m = max(2, int(np.linalg.norm(p2 - p1) / step))
        t = np.linspace(0.0, 1.0, m, endpoint=False)[:, None]
        out.append(0.5 * ((2 * p1) + (-p0 + p2) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t ** 2
                          + (-p0 + 3 * p1 - 3 * p2 + p3) * t ** 3))
    out.append(p[-1][None])
    return np.vstack(out)


def carve_stream(h, points, half_width, depth):
    pts = catmull(points, 1.0)
    dist = np.full(h.shape, 1e9)
    margin = int(half_width * 2 + 4)
    for (px, pz) in pts:
        ci = int(round(px - ORIGIN))
        cj = int(round(pz - ORIGIN))
        i0, i1 = max(0, ci - margin), min(N, ci + margin + 1)
        j0, j1 = max(0, cj - margin), min(N, cj + margin + 1)
        if i0 >= i1 or j0 >= j1:
            continue
        d = np.hypot(XX[j0:j1, i0:i1] - px, ZZ[j0:j1, i0:i1] - pz)
        sub = dist[j0:j1, i0:i1]
        np.minimum(sub, d, out=sub)
    w = 1.0 - smoothstep(0.0, half_width * 2.0, dist)
    h -= depth * w * w
    return dist


def load_feet():
    try:
        return load_json("footprints.json")["feet"]
    except FileNotFoundError:
        return {}


PAD_MARGIN = {"square": 2.0, "church": 3.0, "inn": 3.0, "house": 2.0, "forge": 2.5, "garden": 2.0, "gate": 3.0}
PAD_BLEND = 7.0
SOUTH_STRIP = {"poi_church": 7.0}
# Houses up the hill sit a little into it (the cut bank behind them) so that their lanes stay gentle.
PAD_OFFSET = {"poi_house_1": -2.7, "poi_rectory": -1.5, "poi_priest_house": -0.2}


def rotated_rect_sd(X, Z, cx, cz, yaw_deg, foot, margin):
    """Signed distance to the padded footprint (local rect turned by yaw about the POI centre)."""
    a = math.radians(yaw_deg)
    dx, dz = X - cx, Z - cz
    # inverse of Basis(UP, yaw): local = R(-yaw) * world
    lx = dx * math.cos(a) - dz * math.sin(a)
    lz = dx * math.sin(a) + dz * math.cos(a)
    ex = (foot["x1"] - foot["x0"]) * 0.5 + margin
    ez = (foot["z1"] - foot["z0"]) * 0.5 + margin
    ccx = (foot["x1"] + foot["x0"]) * 0.5
    ccz = (foot["z1"] + foot["z0"]) * 0.5
    return rect_sd(lx, lz, ccx, ccz, ex, ez)


def stamp_poi(h, h0, poi, feet, masks, level=None, keep=None):
    x, z, rad = poi["x"], poi["z"], float(poi["radius"])
    if rad <= 0.0 or poi.get("type") == "vegetation":
        return  # a place without ground of its own (poi_vegetation) never flattens terrain
    pid = poi["id"]
    foot = feet.get(pid)
    use_rect = foot is not None and pid != "poi_crossroads"
    if use_rect:
        reach = max(abs(foot["x0"]), abs(foot["x1"]), abs(foot["z0"]), abs(foot["z1"])) * 1.5 \
            + PAD_MARGIN.get(poi["type"], 2.0) + PAD_BLEND + 3
        blend = PAD_BLEND
    else:
        pad = {"poi_crossroads": 14.0}.get(pid, rad)
        blend = max(8.0, rad * 0.6)
        reach = pad + blend
    ci, cj = int(round(x - ORIGIN)), int(round(z - ORIGIN))
    m = int(reach) + 2
    i0, i1 = max(0, ci - m), min(N, ci + m + 1)
    j0, j1 = max(0, cj - m), min(N, cj + m + 1)
    if i0 >= i1 or j0 >= j1:
        return
    X = XX[j0:j1, i0:i1]
    Z = ZZ[j0:j1, i0:i1]
    if use_rect:
        sd = rotated_rect_sd(X, Z, x, z, float(poi.get("yaw", 0.0)), foot, PAD_MARGIN.get(poi["type"], 2.0))
        inside = rotated_rect_sd(X, Z, x, z, float(poi.get("yaw", 0.0)), foot, 0.0) <= 0.0
    else:
        sd = np.hypot(X - x, Z - z) - pad
        inside = sd <= -pad * 0.5
    if pid == "poi_square":
        target = 0.0
    elif level is not None:
        target = float(level)
    else:
        base = h0[j0:j1, i0:i1]
        if use_rect and pid in SOUTH_STRIP:
            # The church fronts the square: it takes the level of its south strip and is cut into the hill behind.
            lx = (X - x) * math.cos(math.radians(float(poi.get("yaw", 0.0)))) - (Z - z) * math.sin(math.radians(float(poi.get("yaw", 0.0))))
            lz = (X - x) * math.sin(math.radians(float(poi.get("yaw", 0.0)))) + (Z - z) * math.cos(math.radians(float(poi.get("yaw", 0.0))))
            inside = inside & (lz >= foot["z1"] - SOUTH_STRIP[pid])
        target = float(base[inside].mean()) if inside.any() else float(h0[cj, ci])
    target += PAD_OFFSET.get(pid, 0.0)
    w = 1.0 - smoothstep(0.0, blend, sd)
    sub = h[j0:j1, i0:i1]
    sub += (target - sub) * w
    mm = masks["poi"][j0:j1, i0:i1]
    np.maximum(mm, 1.0 - smoothstep(0.0, 6.0, sd), out=mm)
    if use_rect and keep is not None:
        keep.append((x, z, float(poi.get("yaw", 0.0)), foot, target))


def limit_grade(hs, step, grade):
    """Clamp the slope of a profile to `grade` (two passes), then round the kinks."""
    out = hs.copy()
    lim = grade * step
    for i in range(1, len(out)):
        out[i] = min(max(out[i], out[i - 1] - lim), out[i - 1] + lim)
    for i in range(len(out) - 2, -1, -1):
        out[i] = min(max(out[i], out[i + 1] - lim), out[i + 1] + lim)
    return blur1d(out, 12.0)


def road_profile(h, road, masks=None):
    """Smoothed, grade-limited height along the road centreline (0.5 m spacing). With `masks` the profile keeps
    the level of the pads it passes through."""
    pts = catmull(road["points"], 0.5)
    raw = sample_bilinear(h, pts[:, 0], pts[:, 1])
    hs = raw
    k = int(road.get("smooth", 16)) * 2 + 1  # half window in samples (0.5 m): grade smoothing
    padded = np.concatenate([np.full(k, hs[0]), hs, np.full(k, hs[-1])])
    kern = np.ones(2 * k + 1) / (2 * k + 1)
    hs = np.convolve(padded, kern, mode="same")[k:-k]
    if road.get("max_grade", 0.0) > 0.0:
        hs = limit_grade(hs, 0.5, float(road["max_grade"]))
    if masks is not None:
        # Inside a pad the road keeps the pad's level (smoothing would dig a trench under the building).
        pad_k = np.clip(sample_bilinear(masks["poi"], pts[:, 0], pts[:, 1]) * 1.4, 0.0, 1.0)
        pad_k = np.maximum(pad_k, blur1d(pad_k, 28.0) * 1.15).clip(0.0, 1.0)  # fade over ~25 m either side
        hs = raw * pad_k + hs * (1.0 - pad_k)
        if road["id"].startswith("lane_"):
            # A lane links two places: an even grade from the edge of one pad to the edge of the other.
            on_pad = sample_bilinear(masks["poi"], pts[:, 0], pts[:, 1]) > 0.5
            ia = 0
            while ia + 1 < len(pts) and on_pad[ia + 1]:
                ia += 1
            ib = len(pts) - 1
            while ib - 1 > ia and on_pad[ib - 1]:
                ib -= 1
            if ib > ia:
                t = np.linspace(0.0, 1.0, ib - ia + 1)
                hs = raw.copy()
                hs[ia:ib + 1] = raw[ia] + (raw[ib] - raw[ia]) * t
    return pts, hs


def stamp_road(h, road, masks, fixed=None):
    if fixed is not None:
        pts, hs = fixed
    else:
        pts, hs = road_profile(h, road, masks)
    half = road["width"] / 2.0
    shoulder = 4.0
    reach = half + shoulder + 2.0
    dist = np.full(h.shape, 1e9)
    rh = np.zeros(h.shape)
    m = int(reach) + 2
    for (px, pz), ph in zip(pts, hs):
        ci, cj = int(round(px - ORIGIN)), int(round(pz - ORIGIN))
        i0, i1 = max(0, ci - m), min(N, ci + m + 1)
        j0, j1 = max(0, cj - m), min(N, cj + m + 1)
        if i0 >= i1 or j0 >= j1:
            continue
        d = np.hypot(XX[j0:j1, i0:i1] - px, ZZ[j0:j1, i0:i1] - pz)
        sd = dist[j0:j1, i0:i1]
        better = d < sd
        sd[better] = d[better]
        srh = rh[j0:j1, i0:i1]
        srh[better] = ph
    w = 1.0 - smoothstep(half, half + shoulder, dist)
    h += (rh - h) * w
    if road.get("bank", 0.0) > 0.0:
        # A low verge on both sides: the road runs in a shallow cut.
        bump = smoothstep(half + 0.4, half + 1.6, dist) * (1.0 - smoothstep(half + 1.6, half + 4.2, dist))
        h += float(road["bank"]) * bump
    core = 1.0 - smoothstep(half, half + 1.5, dist)
    np.maximum(masks["road"], core, out=masks["road"])
    np.maximum(masks["road_wide"], w, out=masks["road_wide"])
    return dist


def village_verges(h, road, dist, masks, others):
    """Ditch and raised verge along the village lanes, and a deeper cut where the south road enters the village:
    the surface of the road itself is not touched (grades stay as stamped), only the ground beside it."""
    half = road["width"] / 2.0
    if road["id"] == "south_road":
        # Cut deepens towards the gate (z 118) and stays until the square apron.
        zmask = smoothstep(190.0, 140.0, ZZ) * smoothstep(30.0, 52.0, ZZ)
        bank, ditch = 1.0, 0.30
    elif road["id"].startswith("lane_"):
        zmask = np.ones_like(h)
        bank, ditch = 0.45, 0.22
    else:
        return
    n = 0.65 + 0.7 * (value_noise(SEED + 41, XX, ZZ, 9.0) )
    free = (1.0 - np.clip(masks["poi"] * 1.3, 0.0, 1.0)) * smoothstep(19.0, 27.0, np.hypot(XX, ZZ))
    gutter = smoothstep(half + 0.3, half + 1.3, dist) * (1.0 - smoothstep(half + 1.5, half + 3.0, dist))
    verge = smoothstep(half + 1.6, half + 4.2, dist) * (1.0 - smoothstep(half + 4.8, half + 9.0, dist))
    for od, ohalf in others:
        free = free * smoothstep(ohalf + 0.3, ohalf + 3.0, od)
    h += (verge * bank * n - gutter * ditch) * zmask * free


def ease_steep(h, masks):
    """Relief + pad blends can meet in a bank steeper than the navigation agent climbs (45 deg): ease any slope over
    ~36 deg in the village (not on roads, not on the wall of the valley) by a few passes of local averaging."""
    r = np.hypot(XX - 10.0, ZZ - 25.0)
    zone = (1.0 - smoothstep(110.0, 160.0, r)) * (1.0 - np.clip(masks["road"] * 2.0, 0.0, 1.0))
    for _ in range(14):
        gz, gx = np.gradient(h)
        slope = np.degrees(np.arctan(np.hypot(gx, gz)))
        bad = smoothstep(33.0, 41.0, slope)
        bad = np.maximum(bad, np.roll(bad, 1, 0) * 0.7)
        bad = np.maximum(bad, np.roll(bad, -1, 0) * 0.7)
        bad = np.maximum(bad, np.roll(bad, 1, 1) * 0.7)
        bad = np.maximum(bad, np.roll(bad, -1, 1) * 0.7)
        if float((bad * zone).max()) < 0.05:
            break
        pad = np.pad(h, 1, mode="edge")
        avg = (pad[:-2, 1:-1] + pad[2:, 1:-1] + pad[1:-1, :-2] + pad[1:-1, 2:] + 4.0 * h) / 8.0
        h += (avg - h) * bad * zone * 0.8


def generate():
    pois = load_json("pois.json")["pois"]
    roads = load_json("roads.json")["roads"]
    feet = load_feet()
    h, dp = natural_height(XX, ZZ, with_parts=True)
    # Relief stays off the ground just round every building (its yard is level): it starts ~12 m from the footprint.
    yard = np.ones_like(h)
    for poi in pois:
        foot = feet.get(poi["id"])
        if foot is None or poi["id"] in ("poi_square", "poi_crossroads"):
            continue
        sd = rotated_rect_sd(XX, ZZ, poi["x"], poi["z"], float(poi.get("yaw", 0.0)), foot, PAD_MARGIN.get(poi["type"], 2.0))
        np.minimum(yard, smoothstep(2.0, 13.0, sd), out=yard)
    h = h + village_relief(XX, ZZ) * yard
    # Streams cut a gully into the finished terrain; the road ford is stamped later.
    carve_stream(h, [(-120, -128), (-112, -40), (-108, 40), (-112, 120), (-102, 200), (-108, 262)], 3.5, 2.6)
    carve_stream(h, [(200, -128), (168, -20), (150, 70), (154, 150), (150, 232), (162, 300)], 3.5, 2.6)
    # Re-anchor the well to exactly 0 before stamping.
    h -= h[512, 512]
    h0 = h.copy()
    masks = {"poi": np.zeros((N, N)), "road": np.zeros((N, N)), "road_wide": np.zeros((N, N))}
    # Roads flagged profile_first are graded on the land as it is; pads that sit on them take the road's level.
    fixed = {}
    for road in roads:
        if road.get("profile_first"):
            fixed[road["id"]] = road_profile(h0, road)
    levels = {}
    for poi in pois:
        for rid, (pts, hs) in fixed.items():
            d = np.hypot(pts[:, 0] - poi["x"], pts[:, 1] - poi["z"])
            if d.min() <= 10.0 and poi["id"] != "poi_square":
                levels[poi["id"]] = float(hs[int(np.argmin(d))])
    keep = []
    for poi in sorted(pois, key=lambda p: 0 if p["id"] == "poi_square" else 1):
        stamp_poi(h, h0, poi, feet, masks, levels.get(poi["id"]), keep)
    dists = {}
    for road in roads:
        dists[road["id"]] = stamp_road(h, road, masks, fixed.get(road["id"]))
    for road in roads:
        village_verges(h, road, dists[road["id"]], masks,
                       [(dists[o["id"]], o["width"] / 2.0) for o in roads if o["id"] != road["id"]])
    ease_steep(h, masks)
    # Last word: the ground under every footprint is its pad again, whatever a lane or a shoulder did to it.
    for (x, z, yaw, foot, target) in keep:
        m = int(max(abs(foot["x0"]), abs(foot["x1"]), abs(foot["z0"]), abs(foot["z1"])) * 1.5 + 6)
        ci, cj = int(round(x - ORIGIN)), int(round(z - ORIGIN))
        i0, i1 = max(0, ci - m), min(N, ci + m + 1)
        j0, j1 = max(0, cj - m), min(N, cj + m + 1)
        sd = rotated_rect_sd(XX[j0:j1, i0:i1], ZZ[j0:j1, i0:i1], x, z, yaw, foot, 0.4)
        w = 1.0 - smoothstep(0.0, 1.2, sd)
        sub = h[j0:j1, i0:i1]
        sub += (target - sub) * w
    return {"height": h.astype(np.float32), "masks": masks, "pois": pois, "roads": roads, "floor_d": dp}


def write_preview(h, path):
    from PIL import Image
    gx, gz = np.gradient(h.astype(np.float64))
    shade = np.clip(0.5 + 0.35 * (gx - gz), 0.0, 1.0)
    hn = (h - h.min()) / (h.max() - h.min())
    img = np.stack([shade * (0.4 + 0.6 * hn)] * 3, axis=-1)
    Image.fromarray((img * 255).astype(np.uint8)).save(path)


VIEW_EYE = (0.0, 20.0, 6.0)  # the village centre (x, z, eye height): the far mountains never rise more than ~26 deg here
BACK_MAX_ELEV = math.radians(23.0)


def backdrop():
    """The far mountains: natural terrain on a coarse grid with ragged crests and spurs, lowered so that nothing
    reads overhead from inside the village (R2-T), plus per-vertex masks (R forest, G snow, B steep rock)."""
    from PIL import Image
    ax = np.arange(BACK_N) * BACK_STEP - BACK_HALF
    X, Z = np.meshgrid(ax, ax)
    h, dp = natural_height(X, Z, with_parts=True)
    h = h - float(natural_height(np.array([0.0]), np.array([0.0]))[0])  # same anchor as the well
    h_nat = h.copy()
    slice_d = np.minimum.reduce([rect_sd(X, Z, (r[0] + r[2]) * 0.5, (r[1] + r[3]) * 0.5, (r[2] - r[0]) * 0.5, (r[3] - r[1]) * 0.5)
                                 for r in BUILT_RECTS])
    # Never overhead: the elevation angle seen from the village is squeezed to a soft ceiling (identity for gentle ground,
    # so the slice walls join without a seam; the squeeze fades in from the slice edge outwards).
    ex, ez, eh = VIEW_EYE
    dist = np.maximum(np.hypot(X - ex, Z - ez), 1.0)
    elev = (h - eh) / dist
    emax = math.tan(BACK_MAX_ELEV)
    pos = np.maximum(elev, 0.0)
    squeezed = np.where(elev > 0.0, pos / (1.0 + (pos / emax) ** 3) ** (1.0 / 3.0), elev)
    w = smoothstep(0.0, 110.0, slice_d)
    h = eh + (elev * (1.0 - w) + squeezed * w) * dist
    # Ragged crests: with the ceiling, the silhouette is broken by noise measured in degrees of elevation (so it reads
    # the same at every distance): crest wobble, spurs running down the flanks, and a few notches.
    far = smoothstep(100.0, 400.0, slice_d)
    ridged = (1.0 - np.abs(fbm(SEED + 63, X, Z, 170.0, 3))) ** 3
    crest = 0.55 * fbm(SEED + 61, X, Z, 120.0, 4) + 0.45 * fbm(SEED + 62, X, Z, 44.0, 3)
    notch = -(1.0 - np.abs(fbm(SEED + 64, X, Z, 75.0, 3))) ** 6
    high = smoothstep(0.08, 0.30, elev)  # only where there is a mountain to carve
    h = h + dist * 0.05 * (crest + 0.9 * ridged + 0.8 * notch) * far * high
    gz, gx = np.gradient(h_nat, BACK_STEP)   # the masks follow the natural land, not the squeezed one
    slope = np.degrees(np.arctan(np.hypot(gx, gz)))
    n_big = fbm(SEED + 21, X, Z, 90.0, 3)
    n_small = fbm(SEED + 22, X, Z, 28.0, 2)
    tree_line = 760.0 + 110.0 * n_big
    rock_line = 1020.0 + 100.0 * n_small
    forest = 1.0 - smoothstep(tree_line - 90.0, tree_line + 40.0, h_nat)
    forest *= 1.0 - smoothstep(30.0, 44.0, slope + 4.0 * n_small)
    forest *= smoothstep(-5.0, 18.0, dp)
    snow = smoothstep(rock_line - 80.0, rock_line + 120.0, h_nat + 40.0 * n_small) * (1.0 - smoothstep(34.0, 48.0, slope))
    rock = smoothstep(24.0, 40.0, slope)
    col = np.stack([forest, snow, rock], axis=-1)
    col = np.clip(col, 0.0, 1.0)
    return h.astype(np.float32), (col * 255.0 + 0.5).astype(np.uint8), Image


def main():
    OUT.mkdir(exist_ok=True)
    res = generate()
    h = res["height"]
    h.astype("<f4").tofile(OUT / "height.r32")
    write_preview(h, OUT / "preview_height.png")
    bh, bcol, Image = backdrop()
    bh.astype("<f4").tofile(OUT / "backdrop.r32")
    Image.fromarray(bcol, "RGB").save(OUT / "backdrop_col.png")
    print("height min %.1f max %.1f well %.3f backdrop max %.0f" % (h.min(), h.max(), h[512, 512], bh.max()))


if __name__ == "__main__":
    main()
