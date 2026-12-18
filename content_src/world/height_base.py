"""Deterministic valley heightmap (architecture.md 8.2, game-design.md 3).

Writes content_src/world/out/height.r32: 1025 x 1025 little-endian float32,
row-major with rows running along +Z. Sample (i, j) is the height at
x = -512 + i, z = -512 + j (metres). The origin (the well) is at height 0.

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
RIM_WIDTH = 44.0
RIM_HEIGHT = 18.0

AXIS = np.arange(N, dtype=np.float64) + ORIGIN
XX, ZZ = np.meshgrid(AXIS, AXIS)  # ZZ[j, i] = z of row j


def smoothstep(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def value_noise(seed, cell):
    rng = np.random.default_rng(seed)
    n = int(math.ceil(SIZE / cell)) + 3
    lat = rng.random((n, n))
    u = (XX - ORIGIN) / cell
    v = (ZZ - ORIGIN) / cell
    i0 = np.floor(u).astype(int)
    j0 = np.floor(v).astype(int)
    fu = u - i0
    fv = v - j0
    fu = fu * fu * (3.0 - 2.0 * fu)
    fv = fv * fv * (3.0 - 2.0 * fv)
    a = lat[j0, i0] * (1 - fu) + lat[j0, i0 + 1] * fu
    b = lat[j0 + 1, i0] * (1 - fu) + lat[j0 + 1, i0 + 1] * fu
    return a * (1 - fv) + b * fv


def fbm(seed, cell, octaves=4):
    total = np.zeros((N, N))
    amp = 1.0
    norm = 0.0
    for k in range(octaves):
        total += amp * value_noise(seed + 101 * k, cell / (2 ** k))
        norm += amp
        amp *= 0.5
    return total / norm * 2.0 - 1.0  # about [-1, 1]


BOUNDARY = [((-128, -128), (-128, 320)), ((-128, -128), (256, -128)), ((256, -128), (256, 320)),
            ((-128, 320), (-64, 320)), ((64, 320), (256, 320)),
            ((-64, 320), (-64, 512)), ((64, 320), (64, 512)), ((-64, 512), (64, 512))]


def built_inside_distance():
    """Distance to the boundary of the built union, positive inside, negative outside."""
    best = np.full((N, N), 1e9)
    for (a, b) in BOUNDARY:
        ax, az = a
        bx, bz = b
        dx, dz = bx - ax, bz - az
        t = np.clip(((XX - ax) * dx + (ZZ - az) * dz) / (dx * dx + dz * dz), 0.0, 1.0)
        best = np.minimum(best, np.hypot(XX - (ax + t * dx), ZZ - (az + t * dz)))
    inside = np.zeros((N, N), dtype=bool)
    for (x0, z0, x1, z1) in BUILT_RECTS:
        inside |= (XX >= x0) & (XX <= x1) & (ZZ >= z0) & (ZZ <= z1)
    return np.where(inside, best, -best)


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


def base_terrain():
    r = np.hypot(XX, ZZ)
    plane = 0.015 * ZZ + 0.006 * XX  # the village is gently sloped, well at 0
    # South corridor: the road enters through a gap in the valley wall.
    corridor = smoothstep(110, 240, ZZ) * (1.0 - smoothstep(45, 170, np.abs(XX)))
    open_factor = 1.0 - 0.97 * corridor
    t = np.clip((r - 160.0) / 340.0, 0, 1)
    rise = 95.0 * t ** 1.7
    cliff = 120.0 * np.clip((r - 440.0) / 200.0, 0, 1) ** 2
    bowl = (rise + cliff) * open_factor
    # Ridged noise: ridge lines on the valley walls.
    n1 = fbm(SEED + 1, 220.0, 3)
    ridged = 1.0 - np.abs(n1)
    ridges = 22.0 * ridged ** 2 * smoothstep(200, 420, r) * open_factor
    rough = 12.0 * fbm(SEED + 2, 90.0, 3) * smoothstep(130, 300, r) * (1 - 0.8 * corridor)
    rolling = 0.3 * fbm(SEED + 3, 30.0, 2) * (1 - smoothstep(60, 140, r)) \
        + 1.5 * fbm(SEED + 4, 50.0, 2) * smoothstep(60, 160, r) * (1 - smoothstep(260, 420, r))
    return plane + bowl + ridges + rough + rolling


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


def stamp_poi(h, poi, masks):
    x, z, rad = poi["x"], poi["z"], float(poi["radius"])
    if rad <= 0.0 or poi.get("type") == "vegetation":
        return  # a place without ground of its own (poi_vegetation) never flattens terrain
    blend = max(8.0, rad * 0.6)
    reach = rad + blend
    ci, cj = int(round(x - ORIGIN)), int(round(z - ORIGIN))
    m = int(reach) + 2
    i0, i1 = max(0, ci - m), min(N, ci + m + 1)
    j0, j1 = max(0, cj - m), min(N, cj + m + 1)
    if i0 >= i1 or j0 >= j1:
        return
    d = np.hypot(XX[j0:j1, i0:i1] - x, ZZ[j0:j1, i0:i1] - z)
    if poi["id"] == "poi_square":
        target = 0.0
    else:
        core = d <= rad * 0.5
        target = float(h[j0:j1, i0:i1][core].mean()) if core.any() else float(h[cj, ci])
    w = 1.0 - smoothstep(rad, reach, d)
    sub = h[j0:j1, i0:i1]
    sub += (target - sub) * w
    mm = masks["poi"][j0:j1, i0:i1]
    np.maximum(mm, 1.0 - smoothstep(rad, reach, d), out=mm)


def stamp_road(h, road, masks):
    pts = catmull(road["points"], 0.5)
    hs = sample_bilinear(h, pts[:, 0], pts[:, 1])
    k = 33  # +- 8 m grade smoothing at 0.5 m spacing
    padded = np.concatenate([np.full(k, hs[0]), hs, np.full(k, hs[-1])])
    kern = np.ones(2 * k + 1) / (2 * k + 1)
    hs = np.convolve(padded, kern, mode="same")[k:-k]
    half = road["width"] / 2.0
    shoulder = 4.0
    reach = half + shoulder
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
    w = 1.0 - smoothstep(half, reach, dist)
    h += (rh - h) * w
    core = 1.0 - smoothstep(half, half + 1.5, dist)
    np.maximum(masks["road"], core, out=masks["road"])
    np.maximum(masks["road_wide"], w, out=masks["road_wide"])


def generate():
    pois = load_json("pois.json")["pois"]
    roads = load_json("roads.json")["roads"]
    h = base_terrain()
    inside = built_inside_distance()
    t = np.clip(1.0 - inside / RIM_WIDTH, 0.0, 1.0)
    h += RIM_HEIGHT * t * t * (3.0 - 2.0 * t) * (1.0 + 0.2 * fbm(SEED + 5, 30.0, 2))
    # Streams cut a gully into the finished terrain; the road ford is stamped later.
    carve_stream(h, [(-120, -128), (-112, -40), (-108, 40), (-112, 120), (-102, 200), (-108, 300), (-96, 420)], 3.5, 1.6)
    carve_stream(h, [(200, -128), (168, -20), (150, 70), (154, 150), (150, 232), (162, 310), (200, 420)], 3.5, 1.6)
    # Re-anchor the well to exactly 0 before stamping.
    masks = {"poi": np.zeros((N, N)), "road": np.zeros((N, N)), "road_wide": np.zeros((N, N))}
    for poi in sorted(pois, key=lambda p: 0 if p["id"] == "poi_square" else 1):
        stamp_poi(h, poi, masks)
    for road in roads:
        stamp_road(h, road, masks)
    return {"height": h.astype(np.float32), "masks": masks, "pois": pois, "roads": roads}


def write_preview(h, path):
    from PIL import Image
    gx, gz = np.gradient(h.astype(np.float64))
    shade = np.clip(0.5 + 0.35 * (gx - gz), 0.0, 1.0)
    hn = (h - h.min()) / (h.max() - h.min())
    img = np.stack([shade * (0.4 + 0.6 * hn)] * 3, axis=-1)
    Image.fromarray((img * 255).astype(np.uint8)).save(path)


def main():
    OUT.mkdir(exist_ok=True)
    res = generate()
    h = res["height"]
    h.astype("<f4").tofile(OUT / "height.r32")
    write_preview(h, OUT / "preview_height.png")
    print("height min %.1f max %.1f well %.3f" % (h.min(), h.max(), h[512, 512]))


if __name__ == "__main__":
    main()
