"""The kitchen gardens and what stands about them: beds of cabbages and leeks, cabbage rows, bean poles with their withered bines, nettles, the midden and the
washing on its line. Boards, poles and ropes are made of props.py's pieces; leaves are cut out of the weeds' sheet (tools/forge/build_weeds.py), to which
`python3 tools/forge/props/garden.py` adds the cabbage's and the leek's. The things are written by props.py, which reads this file."""
import math
import os

import numpy as np

import props
from drape import faces, net, normals, settle
from props import rod, rope, turn

ROOT = props.ROOT
SHEET = os.path.join(ROOT, "assets/forged/textures/tex_weeds/albedo.webp")
MATS = "res://assets/forged/materials/%s.tres"
LEAVES, EARTH, LINEN = "garden_leaves", "garden_earth", "garden_linen"
MATERIALS = {LEAVES: MATS % "mat_garden_leaves", EARTH: MATS % "mat_grave_earth", LINEN: MATS % "mat_garden_linen"}
# Leaves on the sheet of 1024 pixels: left, top, right, bottom, and where across the stalk comes in.
SHAPE = {"cabbage_0": (274, 706, 556, 1020, 0.5), "cabbage_1": (562, 706, 844, 1020, 0.5), "cabbage_dry": (850, 790, 1018, 1020, 0.5), "leek": (170, 330, 1010, 396, 0.5),
         "dock_dry": (2, 513, 153, 801, 0.53), "nettle_0": (282, 505, 423, 678, 0.53), "nettle_1": (445, 505, 582, 676, 0.49), "nettle_2": (597, 505, 736, 677, 0.45),
         "nettle_dry": (750, 505, 889, 678, 0.50), "small": (898, 503, 994, 626, 0.57), "small_dry": (4, 820, 100, 951, 0.5), "stalk": (111, 814, 121, 950, 0.5), "spike": (0, 30, 35, 462, 0.5)}
UP = np.array([0.0, 1.0, 0.0])


def more(t, name, p, n, uv, rgb):
    """Triangles (three corners a row after the other) of a surface of its own beside the thing's wood."""
    p, n, uv, rgb = (np.asarray(a, float) for a in (p, n, uv, rgb))
    t.more.setdefault(name, []).append((p, n / np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9), uv, np.clip(rgb, 0, 1)))


def sheet_of(grid, uv, rgb, up=None):
    """A bent sheet of (rows, across, 3) places as triangles with smooth normals."""
    a, b = grid.shape[:2]
    da, db = np.gradient(grid, axis=0), np.gradient(grid, axis=1)
    n = np.cross(db, da)
    n /= np.maximum(np.linalg.norm(n, axis=2, keepdims=True), 1e-9)
    if up is not None and np.sum(n * up) < 0:
        n = -n
    i, j = np.meshgrid(np.arange(a - 1), np.arange(b - 1), indexing="ij")
    i, j = i.ravel(), j.ravel()
    corner = np.stack([i * b + j, (i + 1) * b + j, (i + 1) * b + j + 1, i * b + j, (i + 1) * b + j + 1, i * b + j + 1], 1)
    flat = grid.reshape(-1, 3)
    tri = corner.reshape(-1, 3)
    turned = np.einsum("ij,ij->i", np.cross(flat[tri[:, 1]] - flat[tri[:, 0]], flat[tri[:, 2]] - flat[tri[:, 0]]), n.reshape(-1, 3)[tri].sum(1)) < 0
    tri[turned] = tri[turned][:, ::-1]
    at = tri.ravel()
    return flat[at], n.reshape(-1, 3)[at], uv.reshape(-1, 2)[at], rgb.reshape(-1, 3)[at]


def leaf(t, shape, foot, way, up, long, wide, bend=0.0, cup=0.0, twist=0.0, tone=0.5, rows=5, across=3, inner=0.0, wave=0.0, dip=0.0):
    """One leaf from its foot along `way`, its face to `up`: `bend` turns it down over its length (radians), `cup` lifts its sides, `wave` ruffles its rim."""
    rng = t.rng
    x0, y0, x1, y1, mid = SHAPE[shape]
    way = np.asarray(way, float) / np.linalg.norm(way)
    side = np.cross(way, up)
    side /= max(np.linalg.norm(side), 1e-9)
    up = np.cross(side, way)
    s = np.linspace(0, 1, rows)
    turned = np.cumsum(np.concatenate([[0], np.full(rows - 1, bend / (rows - 1))])) - 0.0
    step = long / (rows - 1)
    line = [np.asarray(foot, float)]
    ways = [way * math.cos(a) - up * math.sin(a) for a in turned]
    ups = [up * math.cos(a) + way * math.sin(a) for a in turned]
    for k in range(rows - 1):
        line.append(line[-1] + 0.5 * (ways[k] + ways[k + 1]) * step)
    c = np.linspace(-1, 1, across)
    grid = np.zeros((rows, across, 3))
    seed = rng.uniform(0, 9)
    for k in range(rows):
        roll = twist * s[k]
        e = side * math.cos(roll) + ups[k] * math.sin(roll)
        f = ups[k] * math.cos(roll) - side * math.sin(roll)
        lift = cup * wide * 0.5 * np.abs(c) ** 1.6 + wave * wide * np.abs(c) ** 2 * np.sin(s[k] * 9 + c * 1.7 + seed) - dip * wide * (1 - np.abs(c)) * math.sin(math.pi * s[k])
        grid[k] = line[k] + e * (c * wide * 0.5 * (1 - 0.18 * abs(cup)))[:, None] + f * lift[:, None]
    horizontal = x1 - x0 > 3 * (y1 - y0)
    if horizontal:                                                # the leek's lies along the sheet, its foot at the left
        uv = np.stack(np.broadcast_arrays((x0 + (x1 - x0) * s[:, None]) / 1024, (y0 + (y1 - y0) * (0.5 + 0.5 * c[None])) / 1024), 2)
    else:
        uv = np.stack(np.broadcast_arrays((x0 + (x1 - x0) * np.clip(mid + 0.5 * c[None], 0.0, 1.0)) / 1024, (y1 - (y1 - y0) * s[:, None]) / 1024), 2)
    rgb = np.stack([np.full((rows, across), tone), np.full((rows, across), rng.uniform(0, 1)), np.broadcast_to(np.clip(inner + (1 - inner) * s[:, None], 0, 1), (rows, across))], 2)
    more(t, LEAVES, *sheet_of(grid, uv, rgb, ups[0]))


def stem(t, path, r, tone=0.45, out=0.5):
    """A plant's thin stalk, three-sided, from the strip on the sheet."""
    path = np.asarray(path, float)
    r = np.broadcast_to(np.asarray(r, float), (len(path),))
    x0, y0, x1, y1, _ = SHAPE["stalk"]
    way = np.gradient(path, axis=0)
    way /= np.linalg.norm(way, axis=1, keepdims=True)
    side = np.cross(way, (0.31, 0.2, 0.93))
    side /= np.linalg.norm(side, axis=1, keepdims=True)
    other = np.cross(way, side)
    a = np.arange(4) * 2 * math.pi / 3
    ring = side[:, None] * np.cos(a)[None, :, None] + other[:, None] * np.sin(a)[None, :, None]
    grid = path[:, None] + ring * r[:, None, None]
    s = np.linspace(0, 1, len(path))
    uv = np.stack(np.broadcast_arrays((x0 + (x1 - x0) * np.linspace(0.1, 0.9, 4)[None]) / 1024, (y1 - (y1 - y0) * s[:, None]) / 1024), 2)
    rgb = np.stack([np.full((len(path), 4), tone), np.full((len(path), 4), 0.5), np.full((len(path), 4), out)], 2)
    p, n, w, c = sheet_of(grid, uv, rgb)
    near = path[np.argmin(np.linalg.norm(p[:, None] - path[None], axis=2), axis=1)]
    away = p - near
    flip = np.einsum("ij,ij->i", n, away) < 0
    n[flip] *= -1
    tri = p.reshape(-1, 3, 3)
    turned = np.einsum("ij,ij->i", np.cross(tri[:, 1] - tri[:, 0], tri[:, 2] - tri[:, 0]), n.reshape(-1, 3, 3).sum(1)) < 0
    order = np.arange(len(p)).reshape(-1, 3)
    order[turned] = order[turned][:, ::-1]
    order = order.ravel()
    more(t, LEAVES, p[order], n[order], w[order], c[order])


# ---------------------------------------------------------------------------------------------------------------- earth

def value(x, z, seed):
    """Smooth noise, -1..1."""
    ix, iz = np.floor(x), np.floor(z)
    fx, fz = x - ix, z - iz
    fx, fz = fx * fx * (3 - 2 * fx), fz * fz * (3 - 2 * fz)
    of = lambda a, b: np.modf(np.abs(np.sin(a * 127.1 + b * 311.7 + seed * 74.7) * 43758.5453))[0]
    return ((of(ix, iz) * (1 - fx) + of(ix + 1, iz) * fx) * (1 - fz) + (of(ix, iz + 1) * (1 - fx) + of(ix + 1, iz + 1) * fx) * fz) * 2 - 1


def earth(t, half, high, step=0.055, tone=0.5):
    """Turned earth over -half..half: `high(x, z)` its height; crumbs and clods come by themselves."""
    seed = float(t.rng.integers(1000))
    nx, nz = (int(round(2 * h / step)) + 1 for h in half)
    x, z = np.meshgrid(np.linspace(-half[0], half[0], nx), np.linspace(-half[1], half[1], nz), indexing="ij")
    inside = np.minimum(np.minimum(x + half[0], half[0] - x), np.minimum(z + half[1], half[1] - z)) > 1e-6
    x = x + inside * t.rng.uniform(-0.3, 0.3, x.shape) * step
    z = z + inside * t.rng.uniform(-0.3, 0.3, z.shape) * step
    crumb = 0.020 * value(x * 7, z * 7, seed) + 0.014 * value(x * 17, z * 17, seed + 1) + 0.026 * np.clip(value(x * 11 + 3, z * 11, seed + 2) - 0.35, 0, 1)
    base = high(x, z)
    y = base + crumb * np.clip(base / 0.05 + 0.6, 0.1, 1)
    mean = np.zeros_like(y)
    for a in (-1, 0, 1):
        for b in (-1, 0, 1):
            mean += np.roll(np.roll(y, a, 0), b, 1) / 9
    shade = np.clip(tone * (1 + 11 * np.clip(y - mean, -0.03, 0.02)), 0.12, 0.9)
    more(t, EARTH, *sheet_of(np.stack([x, y, z], 2), np.zeros((nx, nz, 2)), np.repeat(shade[..., None], 3, 2), UP))


def clod(t, at, r, tone=0.45):
    """A lump of earth or dung lying loose."""
    rng, (a, b) = t.rng, (5, 7)
    v, u = np.meshgrid(np.linspace(0, math.pi, a), np.linspace(0, 2 * math.pi, b), indexing="ij")
    out = np.stack([np.sin(v) * np.cos(u), np.cos(v), np.sin(v) * np.sin(u)], 2)
    bumps = 1 + 0.35 * np.sin(out @ rng.normal(0, 2.4, 3) + rng.uniform(0, 6)) * np.sin(v)
    size = r * np.array([rng.uniform(0.8, 1.3), rng.uniform(0.5, 0.8), rng.uniform(0.8, 1.2)])
    p, n, uv, c = sheet_of(out * bumps[..., None] * size @ turn(rng.uniform(0, 40), rng.uniform(0, 360), rng.uniform(0, 40)).T + np.asarray(at, float), np.zeros((a, b, 2)), np.full((a, b, 3), tone))
    away = p - np.asarray(at, float)
    if np.sum(n * away) < 0:
        n, p, c = -n, p.reshape(-1, 3, 3)[:, ::-1].reshape(-1, 3), c
        n = n.reshape(-1, 3, 3)[:, ::-1].reshape(-1, 3)
    more(t, EARTH, p, n, uv, c)


# ---------------------------------------------------------------------------------------------------------------- plants

def cabbage(t, at, size=1.0, headed=True):
    """A late cabbage: a head of leaves folded over each other in a collar of open, eaten ones; or what is left when the head was cut."""
    rng, at = t.rng, np.asarray(at, float)
    start = rng.uniform(0, 2 * math.pi)
    count = 8 if headed else 5
    for k in range(count):
        a = start + k * 2.399 + rng.normal(0, 0.12)
        old = k / (count - 1)                                      # the lowest leaves are the oldest and lie flattest
        rise = math.radians(rng.normal(18 + 40 * (1 - old), 6)) if headed else math.radians(rng.normal(16, 9))
        out = np.array([math.cos(a), 0, math.sin(a)])
        way = out * math.cos(rise) + UP * math.sin(rise)
        up = UP * math.cos(rise) - out * math.sin(rise)
        dry = old > 0.8 and rng.random() < 0.45
        long = size * rng.uniform(0.20, 0.27) * (0.85 + 0.25 * old)
        leaf(t, "cabbage_dry" if dry else "cabbage_%d" % rng.integers(2), at + out * 0.025 * size + UP * (0.03 + 0.05 * (1 - old)) * size, way, up, long, long * rng.uniform(0.92, 1.1),
             bend=rng.uniform(0.25, 0.9) if headed else rng.uniform(0.5, 1.1), cup=rng.uniform(0.15, 0.5), twist=rng.normal(0, 0.15), tone=rng.uniform(0.42, 0.66), rows=5, across=4,
             inner=0.25 + 0.3 * old, wave=0.055)
    if not headed:
        stem(t, [at - UP * 0.03, at + UP * 0.05 * size, at + UP * 0.085 * size], [0.022 * size, 0.02 * size, 0.018 * size], tone=0.8, out=0.7)
        return
    r, middle = size * rng.uniform(0.085, 0.108), at + UP * size * 0.135
    for k in range(6):
        a = start + 1.1 + k * 2.399
        out = np.array([math.cos(a), 0, math.sin(a)])
        side = np.cross(UP, out)
        s, c = np.meshgrid(np.linspace(-0.62, 0.62 + 0.05 * k, 6), np.linspace(-1, 1, 5), indexing="ij")
        turn_ = c * (1.12 - 0.35 * np.clip(s, 0, 1))
        lat = s * math.pi / 2 * 1.35
        reach = r * (1.10 - 0.022 * k) * (1 + 0.03 * np.sin(4 * c + k))
        peel = 0.016 * size * np.clip(np.abs(c) - 0.75, 0, 1) * 4 + 0.012 * size * np.clip(s - 0.45, 0, 1) * 5
        ball = (np.cos(lat) * np.cos(turn_))[..., None] * out + (np.cos(lat) * np.sin(turn_))[..., None] * side + np.sin(lat)[..., None] * UP * 0.92
        grid = middle + ball * (reach + peel)[..., None]
        x0, y0, x1, y1, _ = SHAPE["cabbage_%d" % (k % 2)]
        uv = np.stack([(x0 + (x1 - x0) * (0.5 + 0.47 * c)) / 1024, (y1 - (y1 - y0) * (0.06 + 0.86 * (s + 0.62) / 1.3)) / 1024], 2)
        light = 0.62 + 0.14 * np.clip(s, -0.6, 0.6)
        rgb = np.stack([light + rng.normal(0, 0.03), np.full(s.shape, rng.uniform(0, 1)), np.clip(0.45 + 0.8 * s, 0.1, 1)], 2)
        p, n, w, col = sheet_of(grid, uv, rgb)
        if np.sum(n * (p - middle)) < 0:
            p, n, w, col = (q.reshape(-1, 3, q.shape[1])[:, ::-1].reshape(-1, q.shape[1]) for q in (p, -n, w, col))
        more(t, LEAVES, p, n, w, col)


def leek(t, at, size=1.0):
    """A leek: a pale shank, the leaves in a fan to both sides, the outer ones broken over."""
    rng, at = t.rng, np.asarray(at, float)
    a = rng.uniform(0, math.pi)
    fan = np.array([math.cos(a), 0, math.sin(a)])
    for k in range(8):
        way = 1 if k % 2 else -1
        out = k / 7
        rise = math.radians(84 - 38 * out + rng.normal(0, 5))
        go = fan * way * math.cos(rise) + UP * math.sin(rise) + np.cross(fan, UP) * rng.normal(0, 0.10)
        up = UP * math.cos(rise) - fan * way * math.sin(rise)
        long = size * rng.uniform(0.36, 0.58)
        leaf(t, "leek", at + UP * (0.02 + 0.02 * (1 - out)), go, up, long, size * rng.uniform(0.030, 0.044), bend=rng.uniform(0.5, 1.2) + (1.1 if rng.random() < 0.35 else 0), cup=0.7,
             twist=rng.normal(0, 0.4), tone=rng.uniform(0.45, 0.7), rows=7, across=3, inner=0.45)


def nettle(t, at, high, lean, dry=0.25):
    """One nettle: a stalk with leaves in pairs, each pair across the last, hanging, smaller towards the top."""
    rng, at = t.rng, np.asarray(at, float)
    lean = np.array([lean[0], 0, lean[1]])
    s = np.linspace(0, 1, 6)[:, None]
    path = at + UP * high * s + lean * high * s ** 1.7
    stem(t, path, 0.0052 - 0.0028 * s[:, 0], tone=rng.uniform(0.25, 0.42), out=0.6)
    pairs = max(4, int(high / 0.085))
    a = rng.uniform(0, math.pi)
    for k in range(pairs):
        h = 0.20 + 0.80 * k / (pairs - 1)
        foot = np.array([np.interp(h, s[:, 0], path[:, i]) for i in range(3)])
        a += math.pi / 2 + rng.normal(0, 0.2)
        size = np.interp(h, [0.2, 0.5, 0.85, 1.0], [0.085, 0.115, 0.075, 0.035]) * rng.uniform(0.85, 1.2)
        for way in (0, math.pi):
            if h < 0.45 and rng.random() < 0.35:
                continue                                            # the lower ones have dropped
            out = np.array([math.cos(a + way), 0, math.sin(a + way)])
            rise = math.radians(rng.normal(8 - 30 * (1 - h), 10))
            old = rng.random() < dry * (1.6 - h)
            leaf(t, "nettle_dry" if old else "nettle_%d" % rng.integers(3), foot, out * math.cos(rise) + UP * math.sin(rise), UP * math.cos(rise) - out * math.sin(rise), size * 1.25, size * 0.92,
                 bend=rng.uniform(0.5, 1.1), cup=rng.uniform(-0.1, 0.25), twist=rng.normal(0, 0.25), tone=rng.uniform(0.04, 0.20), rows=4, across=3, inner=0.08 + 0.20 * h)


def nettles(t):
    for k in range(15):
        a, d = t.rng.uniform(0, 2 * math.pi), 0.36 * math.sqrt(t.rng.uniform(0, 1))
        out = np.array([math.cos(a), math.sin(a)]) * d
        nettle(t, (out[0], -0.02, out[1]), t.rng.uniform(0.5, 1.08), out * 0.4 + t.rng.normal(0, 0.05, 2))


# ---------------------------------------------------------------------------------------------------------------- beds

def garden_bed(t):
    """A raised plot of 2.4 x 1.2 m between old boards held by pegs: two rows of cabbages, some cut, one of leeks between."""
    rng = t.rng
    ridges = lambda x, z: 0.115 + 0.045 * np.cos(z / 0.36 * 2 * math.pi) + 0.012 * np.sin(x * 2.3) - 0.10 * np.clip((np.abs(z) - 0.53) / 0.06, 0, 1) - 0.06 * np.clip((np.abs(x) - 1.12) / 0.08, 0, 1)
    earth(t, (1.21, 0.605), ridges, tone=0.46)
    for z in (-0.615, 0.615):
        lap = rng.uniform(-0.3, 0.3)
        for a, b in ((-1.27, lap), (lap - 0.02, 1.27)):
            t.bar(((a + b) / 2, 0.075 + rng.normal(0, 0.008), z + rng.normal(0, 0.006)), turn(rng.normal(0, 3), rng.normal(0, 0.5), rng.normal(0, 0.8)), (b - a, 0.23, 0.036), t.tone(0.40), kind="plank")
        for x in (-1.12, lap + 0.05, 1.10):
            t.bar((x, 0.06, z + math.copysign(0.045, z)), turn(rng.normal(0, 4), rng.uniform(0, 90), rng.normal(0, 4)), (0.045, 0.44 + rng.uniform(-0.06, 0.08), 0.045), t.tone(0.42), kind="post")
    for x in (-1.245, 1.245):
        t.bar((x, 0.075, 0), turn(0, 90, rng.normal(0, 1.2)), (1.22, 0.23, 0.036), t.tone(0.40), kind="plank")
    for z in (-0.36, 0.36):
        for c in range(5):
            if rng.random() < 0.10:
                continue
            cabbage(t, (-0.96 + 0.48 * c + rng.normal(0, 0.03), 0.135, z + rng.normal(0, 0.02)), rng.uniform(0.82, 1.12), rng.random() > 0.2)
    for c in range(9):
        if rng.random() < 0.15:
            continue
        leek(t, (-1.0 + 0.25 * c + rng.normal(0, 0.02), 0.125, rng.normal(0, 0.015)), rng.uniform(0.8, 1.1))
    for _ in range(5):
        x, z = rng.uniform(-1.1, 1.1), rng.uniform(-0.5, 0.5)
        clod(t, (x, 0.145, z), rng.uniform(0.018, 0.035), 0.5)


def cabbage_rows(t):
    """Three rows of cabbages and one of leeks on ridges drawn with the hoe; at its rims the earth runs out under the grass."""
    rng = t.rng

    def ridges(x, z):
        rim = np.clip((1.62 + 0.10 * np.sin(z * 5) - np.abs(x)) / 0.22, 0, 1) * np.clip((1.08 + 0.07 * np.sin(x * 4 + 1) - np.abs(z)) / 0.20, 0, 1)
        return -0.10 + rim * (0.125 + 0.05 * np.cos((z + 0.70) / 0.46 * 2 * math.pi))
    earth(t, (1.75, 1.2), ridges, step=0.07, tone=0.46)
    for r in range(4):
        for c in range(6 if r < 3 else 10):
            if r < 3:
                if rng.random() < 0.08:
                    continue
                cabbage(t, (-1.2 + 0.48 * c + rng.normal(0, 0.035), 0.055, -0.7 + 0.46 * r + rng.normal(0, 0.025)), rng.uniform(0.8, 1.15), rng.random() > 0.25)
            elif rng.random() > 0.12:
                leek(t, (-1.25 + 0.27 * c + rng.normal(0, 0.025), 0.05, 0.68 + rng.normal(0, 0.02)), rng.uniform(0.85, 1.15))
    for _ in range(9):
        x, z = rng.uniform(-1.4, 1.4), rng.uniform(-0.9, 0.9)
        clod(t, (x, float(ridges(np.array(x), np.array(z))) + 0.015, z), rng.uniform(0.02, 0.045), 0.5)


def bean_poles(t):
    """Three tripods of hazel, tied near the top, the bines on them withered since the frost, a few dry pods left."""
    rng = t.rng
    for k in range(3):
        cx = (k - 1) * 0.85
        top = np.array([cx + rng.normal(0, 0.05), rng.uniform(1.62, 1.75), rng.normal(0, 0.05)])
        for i in range(3):
            a = i * 2 * math.pi / 3 + 0.3 * k + rng.normal(0, 0.12)
            foot = np.array([cx + 0.31 * math.cos(a), -0.08, 0.31 * math.sin(a)])
            way = top + rng.normal(0, 0.012, 3) - foot
            s = np.linspace(0, 1 + rng.uniform(0.08, 0.22), 6)[:, None]
            off = np.cross(way, UP)
            off /= np.linalg.norm(off)
            path = foot + way * s + off * 0.022 * np.sin(s * 5 + i)
            rod(t, path, 0.0165 - 0.0065 * s[:, 0], t.tone(0.34, 0.05), sides=5)
            # the bine winds up the pole
            if rng.random() < 0.85:
                high = rng.uniform(0.55, 1.0)
                u = np.linspace(0.02, high, 26)
                line = np.array([[np.interp(v, s[:, 0], path[:, j]) for j in range(3)] for v in u])
                ax = way / np.linalg.norm(way)
                e = np.cross(ax, off)
                w = u * 17 + rng.uniform(0, 6)
                wind = line + (off * np.cos(w)[:, None] + e * np.sin(w)[:, None]) * 0.021
                stem(t, wind, 0.0036, tone=0.36, out=0.8)
                for v in range(2, 26):
                    if rng.random() < 0.52:
                        continue
                    out = off * math.cos(w[v]) + e * math.sin(w[v])
                    size = rng.uniform(0.055, 0.10)
                    hang = out * rng.uniform(0.3, 0.9) - UP * rng.uniform(0.3, 1.0) + rng.normal(0, 0.2, 3)
                    leaf(t, ("nettle_dry", "small_dry", "dock_dry")[rng.choice(3, p=(0.5, 0.35, 0.15))], wind[v], hang, out + UP * 0.6, size * 1.15, size, bend=rng.uniform(-0.6, 1.2), cup=rng.uniform(-0.9, 0.9),
                         twist=rng.normal(0, 0.7), tone=rng.uniform(0.28, 0.55), rows=4, across=3, inner=0.7)
                    if rng.random() < 0.18:                          # a dry pod
                        p = wind[v] + out * 0.012
                        stem(t, [p, p - UP * 0.05 + out * 0.012, p - UP * 0.11 + out * 0.008], [0.004, 0.0065, 0.002], tone=0.6, out=0.9)
        ring = np.linspace(0, 2 * math.pi * 3, 34)
        tie = top - UP * 0.015 + np.stack([0.032 * np.cos(ring), (ring / (2 * math.pi) - 1.5) * 0.011, 0.032 * np.sin(ring)], 1)
        rope(t, tie, 0.0045, 0.42)


def midden(t):
    """Where the house throws what nobody needs: dung and rotten straw, cabbage stalks, bones, shards, and nettles feeding on it."""
    rng = t.rng
    earth(t, (1.65, 1.35), lambda x, z: -0.12 + 0.44 * np.exp(-((x / 0.95) ** 2 + (z / 0.72) ** 2) ** 1.25) + 0.13 * np.exp(-(((x + 0.85) / 0.4) ** 2 + ((z - 0.35) / 0.35) ** 2)), step=0.075, tone=0.34)
    lie = lambda x, z: -0.12 + 0.44 * math.exp(-((x / 0.95) ** 2 + (z / 0.72) ** 2) ** 1.25) + 0.13 * math.exp(-(((x + 0.85) / 0.4) ** 2 + ((z - 0.35) / 0.35) ** 2))
    for _ in range(420):
        x, z = rng.normal(-0.15, 0.55), rng.normal(0.08, 0.42)
        if lie(x, z) < -0.03:
            continue
        a = rng.uniform(0, 2 * math.pi)
        t.stalk(np.array([x, lie(x, z) + rng.uniform(0.0, 0.035), z]), (math.cos(a), rng.normal(0, 0.22), math.sin(a)), (rng.normal(0, 0.4), 1, rng.normal(0, 0.4)), rng.uniform(0.14, 0.34), rng.uniform(0.18, 0.5), bend=rng.uniform(-0.2, 0.3))
    for _ in range(16):
        x, z = rng.normal(0, 0.6), rng.normal(0, 0.45)
        clod(t, (x, lie(x, z) + 0.02, z), rng.uniform(0.03, 0.065), rng.uniform(0.22, 0.4))
    for _ in range(9):                                                # leaves thrown out of the kitchen
        x, z, a = min(rng.normal(0.1, 0.5), 1.2), rng.normal(0, 0.4), rng.uniform(0, 2 * math.pi)
        leaf(t, rng.choice(["cabbage_dry", "cabbage_0", "dock_dry"]), (x, lie(x, z) + 0.045, z), (math.cos(a), 0.15, math.sin(a)), (0, 1, 0), 0.19, 0.17, bend=rng.uniform(-0.5, 0.6), cup=rng.uniform(-0.4, 0.5),
             tone=rng.uniform(0.25, 0.45), rows=4, across=3, inner=0.6, wave=0.06)
    for _ in range(5):                                                # stalks of cabbage
        x, z, a = rng.normal(0, 0.55), rng.normal(0, 0.4), rng.uniform(0, 2 * math.pi)
        p, w = np.array([x, lie(x, z) + 0.04, z]), np.array([math.cos(a), rng.uniform(-0.1, 0.4), math.sin(a)])
        stem(t, [p, p + w * 0.09, p + w * 0.17], [0.019, 0.016, 0.012], tone=0.5, out=0.7)
    for _ in range(5):                                                # what is left of a pot
        x, z = rng.normal(0.2, 0.5), rng.normal(0, 0.4)
        shard(t, (x, lie(x, z) + 0.03, z), rng.uniform(0.05, 0.10))
    for x, z, a in ((0.35, 0.42, 0.4), (-0.4, 0.5, 2.0), (0.62, -0.1, 1.2)):
        bone(t, (x, lie(x, z) + 0.035, z), a, rng.uniform(0.16, 0.24))
    for x, z in ((0.88, -0.55), (0.95, -0.33), (-1.00, -0.62), (0.75, -0.72), (-1.12, -0.45)):
        nettle(t, (x, -0.06, z), rng.uniform(0.45, 0.8), rng.normal(0, 0.12, 2))


def shard(t, at, r):
    """A curved bit of a crock, broken out of its side: 6 mm thick, its corners uneven, the break paler than the glaze."""
    rng = t.rng
    p, n, uv = props.PIECE["crock"]
    tri, tuv = p.reshape(-1, 3, 3), uv.reshape(-1, 3, 2)
    k = rng.integers(len(tri))
    away = np.linalg.norm(tri.mean(1) - tri[k].mean(0), axis=1)
    dense = np.linalg.norm(tuv[k, 1] - tuv[k, 0]) / max(np.linalg.norm(tri[k, 1] - tri[k, 0]), 1e-4)
    here = tuv[np.argsort(away)[:6]].mean((0, 1))
    bow, thick, count = rng.uniform(0.09, 0.15), 0.0065, int(rng.integers(4, 7))
    corner = np.sort(rng.uniform(0, 2 * math.pi, count) * 0.35 + np.arange(count) * 2 * math.pi / count)
    far = r * rng.uniform(0.62, 1.12, count)
    a = np.linspace(0, 2 * math.pi, 19)[:-1]                          # straight breaks from corner to corner, a little ragged
    tips = np.stack([far * np.cos(corner), far * np.sin(corner)], 1)
    rim = np.array([tips[i % count] * (1 - f) + tips[(i + 1) % count] * f for i, f in ((int(q * count), q * count % 1) for q in np.arange(18) / 18)])
    rim += rng.normal(0, 0.035 * r, rim.shape)
    ring = [rim * q for q in (1.0, 0.62, 0.28)] + [np.zeros((1, 2))]
    lift = lambda q, h: np.c_[q[:, 0], np.sqrt(np.maximum(bow ** 2 - q[:, 0] ** 2, 1e-6)) - bow + h, q[:, 1]]
    b = turn(rng.normal(0, 14) + (180 if rng.uniform() < 0.45 else 0), rng.uniform(0, 360), rng.normal(0, 12))

    def face(corners, flat, tone):
        c = np.asarray(corners)
        m = np.cross(c[1] - c[0], c[2] - c[0])
        m = m / max(np.linalg.norm(m), 1e-12)
        t.parts.append((c @ b.T + np.asarray(at, float), np.repeat((m @ b.T)[None], 3, 0), np.asarray([here + dense * q for q in flat]), np.full(3, tone)))

    for high, tone in ((thick, 0.80), (0.0, 0.62)):
        rows = [lift(q, high) for q in ring]
        for u, v, fu, fv in zip(rows[:-1], rows[1:], ring[:-1], ring[1:]):
            for i in range(18):
                e = (i + 1) % 18
                quad = [(u[i], fu[i]), (v[i % len(v)], fv[i % len(v)]), (u[e], fu[e])]
                more_ = [(u[e], fu[e]), (v[i % len(v)], fv[i % len(v)]), (v[e % len(v)], fv[e % len(v)])]
                for bit in (quad, more_)[:2 if len(v) > 1 else 1]:
                    if high == 0.0:
                        bit = bit[::-1]
                    face([q[0] for q in bit], [q[1] for q in bit], tone)
    over, under = lift(ring[0], thick), lift(ring[0], 0.0)
    for i in range(18):
        e = (i + 1) % 18
        for bit in ((over[i], over[e], under[i]), (over[e], under[e], under[i])):
            face(bit, [ring[0][i]] * 3, 1.0)


def bone(t, at, yaw, long):
    """A gnawed long bone: thick at both ends. The bowl's pale wood does for its colour."""
    s = np.linspace(-0.5, 0.5, 9)
    r = 0.009 + 0.011 * np.clip((np.abs(s) - 0.33) / 0.17, 0, 1) ** 1.5
    way = np.array([math.cos(yaw), 0.05, math.sin(yaw)])
    first = len(t.parts)
    rod(t, np.asarray(at, float) + way * (s * long)[:, None] + UP * (0.012 * np.cos(s * 5))[:, None], r, 1.0, sides=6)
    q, m, uv, tone = t.parts[first]
    pale = props.PIECE["crock"][2].mean(0)
    t.parts[first] = (q, m, pale + (uv - uv.mean(0)) * 0.02, np.full(len(tone), 0.95))


# ---------------------------------------------------------------------------------------------------------------- washing

def folded(count, step, wide):
    """`count` points `step` apart along a line that goes to and fro in Z, so that all of them take up `wide` along X."""
    amp = np.sqrt(max(0.0, 1 - (wide / ((count - 1) * step)) ** 2))
    k = np.arange(count - 1)
    z = amp * np.where((k // 2) % 2 == 0, 1.0, -1.0) * step
    x = np.full(count - 1, wide / (count - 1))
    return np.r_[0, np.cumsum(x)] - 0.5 * wide, np.r_[0, np.cumsum(z)] - 0.5 * z[0]


def washing(t, line, x, wide, high, kind, seed):
    """A piece of linen on the line at x: a sheet or a strip hung over it, or a shirt pegged at its shoulders with its sleeves hanging. `wide`: how much of the line it takes."""
    rng = t.rng
    step = 0.034
    wind = (rng.normal(0, 0.15), 0, rng.uniform(0.5, 1.1))
    if kind == "shirt":
        body, sleeve = 0.31, 0.27                                      # half of the body and how far a sleeve reaches beyond it
        rows, across = int(high / step) + 1, 2 * int((body + sleeve) / step) + 1
        v, c = np.meshgrid(np.arange(rows) * step, (np.arange(across) - across // 2) * step, indexing="ij")
        mask = (np.abs(c) <= body + 1e-6) | (v <= 0.19)
        front = mask & ~((np.abs(c) < 0.115) & (v < 0.105 * np.sqrt(np.clip(1 - (c / 0.115) ** 2, 0, 1)) + 1e-6))
        back = mask & ~((np.abs(c) < 0.115) & (v < 0.030))
        ia, pa = net(front, step)
        ib, pb = net(back, step)
        ib = np.where(ib >= 0, ib + front.sum(), -1)
        pairs = pa + [(a + front.sum(), b + front.sum(), far, stiff) for a, b, far, stiff in pb]
        edge = lambda i, j: v[i, j] < 0.5 * step or (v[i, j] > 0.19 - step and np.abs(c[i, j]) > body) or (v[i, j] > 0.18 and (j == 0 or not mask[i, j - 1] or j + 1 == across or not mask[i, j + 1]))
        both = [(i, j) for i in range(rows) for j in range(across) if ia[i, j] >= 0 and ib[i, j] >= 0]
        pairs += [(ia[q], ib[q], 0.004, 1.0) for q in both if edge(*q)]
        apart = (np.array([ia[q] for q in both]), np.array([ib[q] for q in both]))
        px, pz = c * (wide / (2 * body)), 0.012 * np.sin(c * 21 + rng.uniform(0, 6))
        place = np.stack([x + px, -v, pz], -1)
        p = np.concatenate([place[front] + (0, 0, 0.012), place[back] - (0, 0, 0.012)])
        pins = {}
        for way in (-1, 1):
            j = across // 2 + way * int(round(0.17 / step))
            for k in (j, j + way):
                spot = np.array([x + way * 0.42 * wide * (1 if k == j else 1.10), 0, 0])
                spot[1] = line(spot[0]) - 0.004
                pins[ia[0, k]], pins[ib[0, k]] = spot + (0, 0, 0.004), spot - (0, 0, 0.004)
        p[:, 1] += np.mean([q[1] for q in pins.values()])
        nets = ((ia, 1), (ib, -1))
        far = np.concatenate([v[front], v[back]]) / high
        sheet = np.concatenate([np.stack([c, v], -1)[front], np.stack([c + 0.31, v + 0.17], -1)[back]])
    else:
        back = rng.uniform(0.18, 0.45) * high if kind == "sheet" else 0.75 * high
        rows, across = int((high + back) / step) + 1, max(4, int(wide * (1.42 if kind == "sheet" else 1.12) / step) + 1)
        over = int(back / step)                                         # the row that lies on the line
        v, c = np.meshgrid((np.arange(rows) - over) * step, np.arange(across) * step, indexing="ij")
        ia, pairs = net(np.ones((rows, across), bool), step)
        fx, fz = folded(across, step, wide)
        side = np.where(v >= 0, 1.0, -1.0)
        p = np.stack([np.broadcast_to(x + fx, v.shape), -np.abs(v), side * (0.012 + 0.02 * np.minimum(np.abs(v) * 8, 1)) + fz * np.clip(np.abs(v) * 6, 0, 1)], -1).reshape(-1, 3)
        p[:, 1] += np.array([line(q) for q in p[:, 0]])
        pins, apart = {}, None
        for j in range(across):
            spot = x + fx[j]
            pins[ia[over, j]] = np.array([spot, line(spot) + 0.009, 0.0])
        mirror = [(ia[over + k, j], ia[over - k, j]) for k in range(1, over + 1) for j in range(across) if over + k < rows]
        apart = (np.array([q[0] for q in mirror]), np.array([q[1] for q in mirror]))
        nets = ((ia, 1),)
        far = np.clip(np.abs(v) / high, 0, 1).ravel()
        sheet = np.stack([c, v], -1).reshape(-1, 2)
    p = settle(p, pairs, pins, wind, apart=apart, seed=seed)
    tone = 0.60 + 0.07 * value(sheet[:, 0] * 6 + seed, sheet[:, 1] * 6, seed + 4) - 0.10 * np.clip(far - 0.85, 0, 1) * 6 * (0.5 + 0.5 * np.sin(sheet[:, 0] * 30 + seed))
    tone = tone * rng.uniform(0.86, 1.06)
    if kind == "shirt" and seed == 1:                                    # washed and washed, and still there
        d = np.hypot((sheet[:, 0] + 0.05) * 3.1, (sheet[:, 1] - 0.36) * 2.4) + 0.12 * value(sheet[:, 0] * 17, sheet[:, 1] * 10, 3)
        tone = tone * (1 - 0.42 * np.clip((0.50 - d) / 0.16, 0, 1)) * (1 - 0.18 * np.exp(-((d - 0.50) / 0.05) ** 2))
    rgb = np.stack([tone, np.full(len(p), seed * 0.137 % 1.0), far], 1)
    for index, way in nets:
        tri = faces(index)
        n = normals(p, tri)
        if np.sum(n[tri[:, 0]][:, 2] * np.where(p[tri[:, 0]][:, 2] >= 0, 1, -1 if kind != "shirt" else 1)) * way < 0:
            tri, n = tri[:, ::-1], -n
        q = tri.ravel()
        more(t, LINEN, p[q], n[q], sheet[q] / 0.55, rgb[q])
    pegs = [x + q * 0.42 * wide * 1.05 for q in (-1, 1)] if kind == "shirt" else ([x - 0.44 * wide, x + 0.44 * wide] if kind == "sheet" else [x])
    for q in pegs:
        t.bar((q, line(q) - 0.012, 0.0), turn(rng.normal(0, 8), rng.uniform(-15, 15), rng.normal(0, 8)), (0.013, 0.085, 0.034), t.tone(0.6), kind="board")


def laundry_line(t):
    """A line between two poles, propped in the middle by a forked one: shirts, a sheet, strips of swaddling."""
    rng, span = t.rng, 4.4
    line = lambda x: 2.06 - 0.20 * math.cos(x / (0.5 * span) * math.pi / 2) - 0.028 * math.cos(x * 5.0) * math.cos(x / (0.5 * span) * math.pi / 2)
    for way in (-1, 1):
        lean = rng.uniform(2, 4)
        path = [np.array([way * (0.5 * span - 0.02 + 0.10 * (h / 2.2) - 0.02 * math.sin(h * 2)), h, 0.015 * math.sin(h * 3 + way)]) for h in (-0.25, 0.4, 0.9, 1.4, 1.9, 2.24)]
        rod(t, path, np.array([0.056, 0.053, 0.050, 0.046, 0.043, 0.040]), t.tone(0.36, 0.05), sides=7)
        a = np.linspace(0, 2 * math.pi * 2.5, 26)
        at = np.interp(2.06, [p[1] for p in path], [p[0] for p in path])
        rope(t, np.stack([at + 0.052 * np.cos(a), 2.045 + a * 0.0016, 0.052 * np.sin(a)], 1), 0.0062, 0.46)
        del lean
    x = np.linspace(-0.5 * span, 0.5 * span, 100)
    rope(t, np.stack([x, [line(q) for q in x], 0 * x], 1), 0.0062, 0.48)
    # the prop
    y = line(0.32)
    rod(t, [(0.62, -0.05, 0.34), (0.56, 0.6, 0.25), (0.44, 1.3, 0.12), (0.35, y - 0.16, 0.03)], [0.027, 0.025, 0.022, 0.021], 0.36, sides=6)
    for way in (-1, 1):
        rod(t, [(0.35, y - 0.18, 0.035), (0.33 + 0.028 * way, y - 0.06, 0.012 + 0.018 * way), (0.31 + 0.052 * way, y + 0.075, 0.005 + 0.026 * way)], [0.017, 0.014, 0.010], 0.38, sides=5)
    for k, (x, wide, high, kind) in enumerate(((-1.66, 0.62, 0.98, "sheet"), (-0.83, 0.37, 0.92, "shirt"), (-0.14, 0.13, 0.80, "strip"), (0.06, 0.12, 0.66, "strip"), (0.86, 0.36, 1.04, "shirt"), (1.68, 0.56, 0.62, "sheet"))):
        washing(t, line, x, wide, high, kind, k)


GARDEN = {"garden_bed": garden_bed, "cabbage_rows": cabbage_rows, "bean_poles": bean_poles, "nettles": nettles, "midden": midden, "laundry_line": laundry_line}


# ---------------------------------------------------------------------------------------------------------------- the sheet's new leaves

def paint():
    """The cabbage's leaves, drawn from the photographed dock's: its veins on a round leaf with a broad pale rib; and the leek's from its midrib's grain."""
    from PIL import Image
    from scipy.ndimage import gaussian_filter, map_coordinates
    sheet = np.asarray(Image.open(SHEET).convert("RGBA")).astype(float) / 255
    full = sheet.copy()
    cover = gaussian_filter(sheet[..., 3], 3)[..., None]
    filled = gaussian_filter(sheet[..., :3] * sheet[..., 3:], (3, 3, 0)) / np.maximum(cover, 1e-3)
    inside = sheet[..., :3] * sheet[..., 3:] + filled * (1 - sheet[..., 3:])
    rng = np.random.default_rng(411)
    for name, source, dry in (("cabbage_0", (162, 10, 344, 298, 0.40, 0.52), False), ("cabbage_1", (372, 20, 520, 302, 0.47, 0.47), False), ("cabbage_dry", (2, 513, 153, 801, 0.52, 0.53), True)):
        x0, y0, x1, y1, _ = SHAPE[name]
        h, w = y1 - y0, x1 - x0
        yy, xx = np.mgrid[0:h, 0:w]
        v = 1 - (yy + 0.5) / h                                      # 0 at the foot
        c = (xx + 0.5) / w * 2 - 1
        a = np.arctan2(c, (v - 0.42) * 2)
        ruffle = 0.045 * np.sin(a * 7 + rng.uniform(0, 6)) + 0.03 * np.sin(a * 13 + rng.uniform(0, 6)) + 0.018 * np.sin(a * 29 + rng.uniform(0, 6))
        far = np.hypot(c, (v - 0.47) * 2.0 * 0.98)
        rim = 0.93 + ruffle - 0.10 * np.exp(-(a / 0.16) ** 2) * 0.6
        neck = np.where(v < 0.14, np.abs(c) < 0.10 + 0.55 * np.clip(v / 0.14, 0, 1) ** 1.8, True)
        alpha = np.clip((rim - far) * 60, 0, 1) * np.where(v < 0.14, np.where(neck, 1, 0), 1)
        alpha = np.maximum(alpha, np.where((v < 0.18) & (np.abs(c) < 0.085), 1, 0))
        for _ in range(7 if not dry else 4):                        # caterpillars
            p, q, r = rng.uniform(-0.7, 0.7), rng.uniform(0.25, 0.9), rng.uniform(0.02, 0.06)
            alpha *= 1 - np.clip((r - np.hypot(c - p, (v - q) * 2) + 0.012 * np.sin(a * 23 + p * 9)) * 60, 0, 1)
        sx0, sy0, sx1, sy1, top, foot = source
        reach = np.sqrt(np.clip(1 - ((v - 0.47) * 2) ** 2, 0.05, 1))
        t = 0.10 + 0.80 * v
        middle = (foot + (top - foot) * t) * (sx1 - sx0) + sx0
        wide = 0.36 * (sx1 - sx0) * np.sin(np.pi * np.clip(0.18 + 0.66 * t, 0, 1))
        at = [sy1 - t * (sy1 - sy0) * 0.96, middle + np.clip(c / reach, -1.1, 1.1) * wide]
        rgb = np.stack([map_coordinates(inside[..., k], at, order=1) for k in range(3)], 2)
        grey = rgb.mean(2, keepdims=True)
        smooth = gaussian_filter(grey, (14, 14, 0))
        rgb = rgb * (0.65 + 0.35 * smooth.mean() / np.maximum(smooth, 0.02))
        rib = np.exp(-(c / (0.018 + 0.085 * (1 - v) ** 1.7)) ** 2)
        side = np.zeros_like(c)
        for k in range(7):                                         # side ribs leave the middle one in turn and bend towards the rim
            for way in (-1, 1):
                start = 0.10 + 0.115 * k + (0.05 if way > 0 else 0)
                run = np.clip(c * way, 0, 1)
                line = start + run * (0.62 - 0.03 * k) - 0.24 * run ** 2 + 0.012 * np.sin(run * 11 + k * 2.1 + way)
                side = np.maximum(side, np.exp(-((v - line) / (0.0045 + 0.010 * (1 - run) * (1 - start))) ** 2) * (c * way > 0) * np.clip(1.15 - run, 0, 1))
        pale = np.clip(rib * (0.55 + 0.45 * (1 - v)) + 0.44 * side, 0, 1)[..., None]
        rgb = rgb * (1 - pale) + pale * (np.array([0.62, 0.70, 0.50]) if not dry else np.array([0.72, 0.58, 0.34]))
        bloom = 0.10 * (1 + np.sin(c * 9 + v * 13) * 0.4)[..., None] if not dry else 0.0
        rgb = rgb * (1 - bloom) + bloom * np.array([0.50, 0.60, 0.50])
        full[y0:y1, x0:x1, :3] = np.clip(rgb, 0, 1)
        full[y0:y1, x0:x1, 3] = alpha
    x0, y0, x1, y1, _ = SHAPE["leek"]
    h, w = y1 - y0, x1 - x0
    yy, xx = np.mgrid[0:h, 0:w]
    s, c = (xx + 0.5) / w, (yy + 0.5) / h * 2 - 1
    grain = gaussian_filter(rng.normal(0, 1, (h, w)), (0.8, 40)) * 7
    broad = gaussian_filter(rng.normal(0, 1, (h, w)), (6, 60)) * 14
    green = np.array([0.20, 0.33, 0.12])[None, None] * (1 + 0.22 * grain + 0.25 * broad)[..., None]
    white = np.array([0.80, 0.82, 0.66])[None, None] * (1 + 0.05 * grain)[..., None]
    k = np.clip((s - 0.10) / 0.22, 0, 1)[..., None]
    rgb = white * (1 - k) + green * k
    rgb = rgb * (1 - 0.35 * np.exp(-(c / 0.07) ** 2))[..., None]
    tip = np.clip((s - 0.86 + 0.05 * broad) / 0.10, 0, 1)[..., None]
    rgb = rgb * (1 - tip) + tip * np.array([0.52, 0.38, 0.18])
    full[y0:y1, x0:x1, :3] = np.clip(rgb, 0, 1)
    full[y0:y1, x0:x1, 3] = np.clip((0.94 * np.minimum(1, np.sqrt(np.clip((1 - s) / 0.35, 0, 1))) - np.abs(c)) * 14, 0, 1)
    # colour under the cut-away parts, so that no rim shows from afar
    for name in ("cabbage_0", "cabbage_1", "cabbage_dry", "leek"):
        x0, y0, x1, y1, _ = SHAPE[name]
        a, b, c0, d = max(y0 - 6, 0), min(y1 + 2, 1024), max(x0 - 6, 0), min(x1 + 6, 1024)
        part = full[a:b, c0:d]
        weight = gaussian_filter(part[..., 3], 7)[..., None]
        spread = gaussian_filter(part[..., :3] * part[..., 3:], (7, 7, 0)) / np.maximum(weight, 1e-4)
        part[..., :3] = np.where(part[..., 3:] > 0.5, part[..., :3], np.clip(spread, 0, 1))
    Image.fromarray((np.clip(full, 0, 1) * 255 + 0.5).astype(np.uint8), "RGBA").save(SHEET, lossless=True, exact=True, method=6)


if __name__ == "__main__":
    paint()
