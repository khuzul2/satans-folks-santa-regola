"""What stands in the smithy: the walled hearth under its hood with the bellows that blow it, the anvil on its stump, the grindstone, the bench, the iron
against the wall and the tools on their rails. Stones, boards, tubs and coals are props.py's pieces, iron and leather yard.py's surfaces, the hood is the
houses' plaster gone black with smoke. The glow of the coals is the building's (author_village.gd). Written by props.py, which reads this file."""
import math

import numpy as np

import props
from garden import more, sheet_of, value
from props import rod, rope, turn
from room import course
from yard import IRON, LEATHER, MATS, bar, chain, outward, plate, smooth

PLASTER = "smithy_plaster"
COALS = "forge_glow"
STONE = "smithy_stone"               # the houses' own, so that the smithy is drawn in no more goes
MATERIALS = {PLASTER: MATS % "mat_house_plaster", STONE: MATS % "mat_house_stone", COALS: "res://scenes/world/buildings/forge_glow.tres"}
HEARTH = (2.0, 1.26, 0.84)           # wide, deep, high to the top of its kerb
FIRE = (0.0, 0.46, 0.42, 0.24)       # the burning heart of the bed: its middle in X and Z, half its width and half its depth


def charcoal(t, at, long, tone=None):
    rng = t.rng
    wide = long * rng.uniform(0.32, 0.6)
    t.bar(at, turn(rng.normal(0, 26), rng.uniform(0, 360), rng.normal(0, 26)), (long, wide * rng.uniform(0.6, 1.0), wide), rng.uniform(0.045, 0.12) if tone is None else tone,
          kind="post" if rng.uniform() < 0.6 else "board")


def tongs(t, at, basis, long=0.52, open_=0.05, jaw=0.075):
    """Smith's tongs hanging head down from `at` (the hook goes between their reins), flat against the plane of the basis' x and y."""
    at, basis = np.asarray(at, float), np.asarray(basis, float)
    place = lambda pts: at + np.asarray(pts, float) @ basis.T
    for s in (-1, 1):
        line = smooth([(open_ * s, 0.0, 0.004 * s), (0.036 * s, -0.45 * long, 0.004 * s), (0.013 * s, -0.86 * long, 0.004 * s), (-0.010 * s, -long, 0.003 * s), (-0.020 * s, -long - 0.45 * jaw, 0), (-0.006 * s, -long - jaw, 0)], 13)
        bar(t, place(line), np.r_[np.linspace(0.0045, 0.0065, 8), 0.010, 0.0105, 0.0085, 0.0085, 0.006], sides=6, square=2.4, side=basis[:, 0])
    bar(t, place([(0, -0.95 * long, -0.013), (0, -0.95 * long, 0.013)]), [0.0085, 0.0085], sides=8, square=2, tone=0.62)


def hammer(t, at, basis, long=0.36, head=0.115, half=0.021):
    """A hammer: its handle along the basis' y from the foot at `at`, the head across x."""
    at, basis = np.asarray(at, float), np.asarray(basis, float)
    place = lambda pts: at + np.asarray(pts, float) @ basis.T
    rod(t, place([(0, 0, 0), (0.002, 0.4 * long, 0), (0, 0.8 * long, 0), (0, long + 0.012, 0)]), [0.0135, 0.0145, 0.0115, 0.0105], 0.52, sides=7)
    bar(t, place([(-0.52 * head, long, 0), (-0.40 * head, long, 0), (-0.12 * head, long, 0), (0.15 * head, long, 0), (0.5 * head, long, 0)]), [half, half, 0.80 * half, 0.85 * half, 0.24 * half],
        [half, half, 0.80 * half, 0.9 * half, 1.05 * half], side=basis[:, 1], sides=8, square=5, tone=0.58)


def horseshoe(t, at, basis, wide=0.062, tone=0.5):
    at, basis = np.asarray(at, float), np.asarray(basis, float)
    a = np.linspace(-0.80 * math.pi, 0.80 * math.pi, 15)
    line = np.stack([wide * np.sin(a) * (1 - 0.10 * (np.abs(a) > 2.0) * (np.abs(a) - 2.0) / 0.5), 1.12 * wide * np.cos(a), np.zeros(15)], 1)
    bar(t, at + line @ basis.T, 0.0045, 0.0125 - 0.003 * (np.abs(a) / 2.5) ** 2, side=basis[:, 2], sides=6, square=4, tone=tone)


def forge_hood(t):
    """An oak frame let into the wall, on it four-sided plaster that draws in to the flue: lumpy, cracked at the frame, black where the smoke rolls out."""
    w, front, low, high = 0.98, 1.15, 1.80, 3.85
    t.bar((0, low - 0.075, front), turn(0, 0, 0.6), (2 * w + 0.26, 0.155, 0.150), 0.30, kind="post")
    for s in (-1, 1):
        t.bar((s * w, low - 0.070, 0.5 * front - 0.05), turn(0, 90, 0), (front + 0.16, 0.140, 0.125), 0.30, kind="post")
        t.bar((s * w, low - 0.40, 0.20), turn(-41, 0, 0), (0.085, 0.80, 0.085), 0.28, kind="post")          # the braces down to the wall
        bar(t, [(s * (w - 0.10), low - 0.005, front + 0.079), (s * (w - 0.10), low - 0.155, front + 0.079)], 0.017, 0.0032, side=(1, 0, 0), sides=6, square=5)
        for y in (0.028, 0.125):
            bar(t, [(s * (w - 0.10), low - y, front + 0.080), (s * (w - 0.10), low - y, front + 0.087)], [0.009, 0.005], sides=6, square=2)
    for x, spin in ((-0.36, 14), (0.02, -5), (0.36, 178)):                 # luck, nailed to the oak
        horseshoe(t, (x, 1.722, 1.234), turn(0, 0, spin), 0.060, 0.42)
    rows, across = 34, 60
    v = np.linspace(0, 1, rows)
    draw = 1 - (1 - v) ** 1.25
    half = w + 0.015 + (0.40 - w) * draw
    deep = front + 0.02 + (0.44 - front) * draw
    y = low + (high - low) * v
    u = np.linspace(0, 1, across)
    grid = np.zeros((rows, across, 3))
    for i in range(rows):
        a, b = half[i], deep[i]
        s = u * (2 * a + 2 * b)
        r = min(0.10, 0.3 * b)                                             # its corners were rounded with the hand
        x = np.where(s < b, -a, np.where(s > b + 2 * a, a, s - b - a))
        z = np.where(s < b, s, np.where(s > b + 2 * a, 2 * a + 2 * b - s, b))
        for sx in (-1, 1):
            near = np.maximum(r - np.abs(sx * a - x), 0) , np.maximum(r - (b - z), 0)
            both = (near[0] > 0) & (near[1] > 0)
            d = np.hypot(near[0], near[1])
            k = np.where(both & (d > 1e-6), np.maximum(d - r, 0) / np.maximum(d, 1e-6), 0)
            x, z = x - sx * k * near[0], z - k * near[1]
        grid[i] = np.stack([x, np.full(across, y[i]), z], 1)
    lump = 0.020 * value(u[None] * 11 + 2, v[:, None] * 9, 3.0) + 0.009 * value(u[None] * 30, v[:, None] * 24 + 4, 5.0)
    out = np.stack([grid[..., 0], np.zeros((rows, across)), grid[..., 2] - 0.2], 2)
    out /= np.maximum(np.linalg.norm(out, axis=2, keepdims=True), 1e-6)
    lift = np.clip(np.minimum(u, 1 - u)[None] / 0.04, 0, 1)
    grid += out * (lump * lift)[..., None]
    front_ = np.exp(-((u[None] - 0.5) / 0.24) ** 2)
    smoke = 1.15 * np.exp(-(v[:, None] / 0.36) ** 1.3) * (0.45 + 0.55 * front_) + 0.35 * np.exp(-v[:, None] / 0.06) + 0.30 * v[:, None] ** 2
    tone = 0.47 + 0.05 * value(u[None] * 7, v[:, None] * 6, 7.0) - 0.36 * np.clip(smoke + 0.10 * value(u[None] * 16 + 3, v[:, None] * 5, 11.0), 0, 1)
    rgb = np.repeat(np.clip(tone, 0.045, 1)[..., None], 3, 2)
    middle = lambda p: np.c_[np.zeros(len(p)), p[:, 1] - 0.3, np.full(len(p), 0.12)]
    p, n, uv, c = sheet_of(grid, np.zeros((rows, across, 2)), rgb)
    more(t, PLASTER, *outward(p, n, uv, c, middle(p)))
    inner = grid - out * 0.05
    inner[..., 1] -= 0.01
    inner = inner[::3, ::2]
    p, n, uv, c = sheet_of(inner, np.zeros(inner.shape[:2] + (2,)), np.full(inner.shape, 0.05))
    p, n, uv, c = outward(p, n, uv, c, middle(p))
    flip = np.arange(len(p)).reshape(-1, 3)[:, ::-1].ravel()
    more(t, PLASTER, p[flip], -n[flip], uv[flip], c[flip])


def bed_high(x, z):
    """How high the coals lie on the hearth."""
    return 0.735 + 0.10 * math.exp(-((x / 0.62) ** 2 + ((z - 0.42) / 0.36) ** 2)) + 0.05 * math.exp(-((z - 0.12) / 0.2) ** 2)


def forge_coals(t):
    """What burns in the hearth, at the hearth's own place. Red of its colour: how deep a spot lies between the pieces, where the blast keeps it hot;
    green: how near it is to the heart of the fire (glow.gdshader). Its UV are metres."""
    rng = t.rng
    cx, cz, rx, rz = FIRE
    warm = lambda x, z: np.clip(1.32 - 1.05 * np.hypot((x - cx) / rx, (z - cz) / rz), 0, 1)
    z, x = np.meshgrid(np.linspace(cz - 1.25 * rz, cz + 1.25 * rz, 15), np.linspace(cx - 1.25 * rx, cx + 1.25 * rx, 25), indexing="ij")
    high = np.vectorize(bed_high)(x, z) + 0.008 * value(x * 23, z * 23, 3.0) + 0.012 - 0.030 * np.clip(np.hypot((x - cx) / rx, (z - cz) / rz) - 0.95, 0, 1)
    p, n, uv, c = sheet_of(np.stack([x, high, z], 2), np.stack([x, z], 2), np.stack([np.ones(x.shape), warm(x, z), np.zeros(x.shape)], 2), np.array([0, 1.0, 0]))
    more(t, COALS, p, n, uv, c)
    for k in range(330):
        a, far = rng.uniform(0, 2 * math.pi), 1.14 * math.sqrt(rng.uniform(0, 1))
        px, pz = cx + rx * far * math.cos(a), cz + rz * far * math.sin(a)
        long = rng.uniform(0.028, 0.078)
        up = 0.010 + 0.30 * long + (0.026 if k > 230 else 0) * (1.1 - 0.7 * far)
        q, m = lump(rng, (px, bed_high(px, pz) + up, pz), long)
        low, top = q[:, 1].min(), q[:, 1].max()
        deep = np.clip(1.0 - (q[:, 1] - low) / max(top - low, 1e-4) * 1.2, 0, 1) ** 1.3
        more(t, COALS, q, m, q[:, [0, 2]], np.stack([deep, warm(q[:, 0], q[:, 2]), np.full(len(q), rng.uniform(0, 1))], 1))


def lump(rng, at, long):
    """A broken bit of charcoal: a crooked prism with flat faces. Returns corners and normals."""
    sides, wide = 6, 0.5 * long * rng.uniform(0.42, 0.72)
    a = np.arange(sides) * 2 * math.pi / sides + rng.uniform(-0.25, 0.25, sides)
    ring = np.stack([np.zeros(sides), np.cos(a), np.sin(a) * rng.uniform(0.65, 1.0)], 1) * wide
    ends = [ring * rng.uniform(0.80, 1.12, (sides, 1)) + [[s * 0.5 * long + rng.normal(0, 0.05 * long), 0, 0]] + np.c_[rng.normal(0, 0.09 * long, sides), np.zeros((sides, 2))] for s in (-1, 1)]
    faces = []
    for i in range(sides):
        j = (i + 1) % sides
        faces += [(ends[0][i], ends[0][j], ends[1][i]), (ends[0][j], ends[1][j], ends[1][i])]
    for e in ends:
        faces += [(e[0], e[i], e[i + 1]) for i in range(1, sides - 1)]
    tri = np.array(faces) @ turn(rng.normal(0, 40), rng.uniform(0, 360), rng.normal(0, 26)).T
    n = np.cross(tri[:, 1] - tri[:, 0], tri[:, 2] - tri[:, 0])
    n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9)
    turned = np.einsum("ij,ij->i", n, tri.mean(1)) < 0
    tri[turned], n[turned] = tri[turned][:, ::-1], -n[turned]
    return tri.reshape(-1, 3) + np.asarray(at, float), np.repeat(n, 3, 0)


def core(t, low, high, tone):
    """What fills a wall behind its stones, so that nobody sees through the joints."""
    (x0, y0, z0), (x1, y1, z1) = low, high
    for o, u, v in (((x0, y0, z1), (x1 - x0, 0, 0), (0, y1 - y0, 0)), ((x0, y0, z0), (x1 - x0, 0, 0), (0, y1 - y0, 0)), ((x0, y0, z0), (0, 0, z1 - z0), (0, y1 - y0, 0)),
                    ((x1, y0, z0), (0, 0, z1 - z0), (0, y1 - y0, 0)), ((x0, y1, z0), (x1 - x0, 0, 0), (0, 0, z1 - z0))):
        o, u, v = (np.array(q, float) for q in (o, u, v))
        grid = np.array([[o, o + u], [o + v, o + u + v]])
        p, n, uv, c = sheet_of(grid, np.zeros((2, 2, 2)), np.full((2, 2, 3), tone))
        more(t, STONE, *outward(p, n, uv, c, np.repeat([[(x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2]], len(p), 0)))


def forge_hearth(t):
    """Its back at Z 0, the coals in the middle of the top at y 0.86, blown from the right (+X); ash falls into the hole in front."""
    rng = t.rng
    w, d, h = HEARTH
    a, y = 0.36, 0.0
    levels = [0.16, 0.15, 0.165, 0.145, 0.115]
    for i, high in enumerate(levels):
        hole = i < 3
        for s in (-1, 1):                                                  # the front on both sides of the ash hole, then the two ends
            x0, x1 = sorted((s * w / 2, s * (a if hole else 0.0)))
            course(t, y, high, x0, x1, d - 0.30, d, 0.40)
            x0, x1 = sorted((s * w / 2, s * (w / 2 - 0.27)))
            course(t, y, high, x0, x1, 0.0, d - 0.30, 0.38)
        if hole:                                                           # what one sees inside it is black
            course(t, y, high, -a, a, 0.40, 0.56, 0.09)
            for s in (-1, 1):
                x0, x1 = sorted((s * a, s * (a + 0.16)))
                course(t, y, high, x0, x1, 0.56, d - 0.30, 0.13)
        y += high
    own = np.ptp(props.PIECE["stone_1"][0], axis=0)
    t.put("stone_1", (0, 0.545, d - 0.14), turn(0, 2, 0.5), 0.37, np.array([2 * a + 0.30, 0.15, 0.34]) / own)                # the lintel over the hole
    for k in range(16):                                                    # ash and dead coals drawn out of it
        charcoal(t, (rng.normal(0, 0.16), 0.02, d - 0.10 + rng.uniform(0, 0.24)), rng.uniform(0.03, 0.07), rng.uniform(0.1, 0.3))
    course(t, y, h - y, -w / 2 - 0.02, w / 2 + 0.02, d - 0.25, d + 0.03, 0.43)          # the kerb: flat slabs
    for s in (-1, 1):
        x0, x1 = sorted((s * w / 2, s * (w / 2 - 0.22)))
        course(t, y, h - y, x0, x1, 0.0, d - 0.25, 0.41)
    core(t, (-w / 2 + 0.05, 0, 0.05), (-a - 0.03, y, d - 0.05), 0.34)     # clay between the stones
    core(t, (a + 0.03, 0, 0.05), (w / 2 - 0.05, y, d - 0.05), 0.34)
    core(t, (-0.90, y - 0.2, -0.02), (0.90, y + 0.98, 0.112), 0.02)              # in front of the house's own wall, which stands out up to a hand's breadth
    level = 0.0
    while level < 0.95:                                                    # the fireback up into the hood
        high = rng.uniform(0.13, 0.19)
        course(t, y + level, high, -0.92, 0.92, 0.06, 0.18, 0.11)
        level += high
    bed = np.array([[(x, bed_high(x, z) + 0.010 * math.sin(17 * x + 3) * math.sin(19 * z), z) for x in np.linspace(-0.80, 0.80, 24)] for z in np.linspace(0.05, d - 0.18, 16)])
    p, n, uv, c = sheet_of(bed, np.zeros(bed.shape[:2] + (2,)), np.full(bed.shape, 0.10), np.array([0, 1.0, 0]))
    more(t, STONE, p, n, uv, c)
    for _ in range(190):                                                   # charcoal round the fire
        x, z = rng.normal(0, 0.42), 0.46 + rng.normal(0, 0.25)
        if abs(x) > 0.76 or not 0.10 < z < d - 0.24:
            continue
        if math.hypot((x - FIRE[0]) / FIRE[2], (z - FIRE[1]) / FIRE[3]) < 1.05:
            continue
        charcoal(t, (x, bed_high(x, z) + 0.022, z), rng.uniform(0.04, 0.10))
    # the nozzle comes through the kerb on the right, clay round it
    bar(t, [(1.10, 0.900, 0.46), (0.86, 0.893, 0.46), (0.62, 0.880, 0.46), (0.44, 0.868, 0.46)], [0.060, 0.050, 0.038, 0.030], sides=10, square=2, tone=0.40)
    t.put("stone_2", (0.90, 0.885, 0.46), turn(8, 80, 4), 0.33, np.array([0.30, 0.17, 0.25]) / np.ptp(props.PIECE["stone_2"][0], axis=0))
    # the rail in front with what the fire needs
    z = d + 0.085
    for x in (-0.86, 0.86):
        bar(t, [(x, 0.665, d - 0.03), (x, 0.665, z), (x, 0.690, z + 0.004)], [0.0095, 0.0085, 0.007], sides=6, square=3)
    bar(t, [(-0.93, 0.677, z - 0.001), (-0.3, 0.672, z), (0.3, 0.674, z), (0.93, 0.678, z - 0.001)], 0.0085, sides=8, square=2.4)
    for x, tilt, long in ((-0.76, 2, 0.46), (-0.63, -3, 0.52), (-0.50, 1, 0.42), (0.62, -2, 0.50)):
        tongs(t, (x, 0.686, z + 0.012), turn(0, 0, tilt), long)
    line = [(0.76, 0.700, z + 0.013), (0.763, 0.692, z + 0.020), (0.757, 0.45, z + 0.016), (0.752, 0.13, z + 0.014), (0.752, 0.09, z + 0.030)]      # the poker
    bar(t, smooth(line, 12), 0.0058, sides=6, square=2.2)
    hammer(t, (-0.70, h + 0.024, d - 0.10), turn(0, 28, 0) @ turn(0, 0, -90), 0.34)
    bar(t, [(0.10, 0.875, 0.52), (0.14, 0.905, 0.95), (0.18, 0.93, 1.40), (0.185, 0.932, 1.52)], [0.010, 0.0105, 0.0095, 0.0095], sides=8, square=4)


def bellows(t):
    """Two boards and a third between them in a skin of ox hide, on a stand; its nose at the origin points to -X at the height 0.90, its pole hangs from a gallows."""
    rng = t.rng
    long, axis = 1.22, 0.90
    half = lambda x: 0.052 + 0.262 * np.clip(x / 0.86, 0, 1) ** 0.85 * np.sqrt(np.clip(1 - np.clip((x - 0.80) / (long + 0.03 - 0.80), 0, 1) ** 2.6, 0, 1))
    gape = lambda x: np.clip((x - 0.10) / (long - 0.10), 0, 1)
    tops = {"low": lambda x: axis - 0.030 - 0.185 * gape(x), "mid": lambda x: axis + 0.0 * x, "top": lambda x: axis + 0.030 + 0.260 * gape(x)}
    for name, high in tops.items():
        tilt = math.degrees(math.atan2(high(np.array(long)) - high(np.array(0.1)), long - 0.1))
        first, count = len(t.parts), 4
        for k in range(count):
            z = (k + 0.5) / count * 0.62 - 0.31
            t.bar((0.5 * long + 0.06, float(high(np.array(0.5 * long + 0.06))), z), turn(0, 0, tilt), (long + 0.02, 0.034, 0.153), t.tone(0.40, 0.04), kind="plank")
        for i in range(first, len(t.parts)):                               # sawn to the shape of the skin
            p, n, uv, tone = t.parts[i]
            lim = half(np.clip(p[:, 0], 0, long + 0.02)) + 0.012
            p = p.copy()
            p[:, 2] = np.clip(p[:, 2], -lim, lim)
            t.parts[i] = (p, n, uv, tone)
    s = np.linspace(-1, 1, 71)                                             # once round from the nose over the tail and back
    run = np.abs(s)
    around = np.where(run > 0.24, 0.05 + (long - 0.05) * (1 - (run - 0.24) / 0.76), long)
    z = half(around) * np.sign(s)
    end = run <= 0.24
    a = s[end] / 0.24 * math.pi / 2
    wide_at = half(np.array(long - 0.10))
    xx, zz = around.copy(), z.copy()
    xx[end] = long - 0.10 + 0.115 * np.cos(a)
    zz[end] = wide_at * np.sin(a)
    for lower, upper, folds in (("low", "mid", 3), ("mid", "top", 4)):
        rows = folds * 6 + 1
        q = np.linspace(0, 1, rows)
        grid = np.zeros((rows, 71, 3))
        tone = np.zeros((rows, 71))
        for i, f in enumerate(q):
            fold = 0.5 - 0.5 * math.cos(2 * math.pi * folds * f)
            open_ = gape(xx)
            y = tops[lower](xx) * (1 - f) + tops[upper](xx) * f
            inward = 0.052 * (0.4 + 0.6 * open_) * (1 - fold) + 0.004 * np.sin(s * 40 + 5 * f)
            nx, nz = np.gradient(zz), -np.gradient(xx)
            m = np.maximum(np.hypot(nx, nz), 1e-6)
            sign = -1.0 if np.mean((xx - 0.6) * nx + zz * nz) > 0 else 1.0
            grid[i] = np.stack([xx + sign * nx / m * inward, y, zz + sign * nz / m * inward], 1)
            tone[i] = 0.46 * (0.55 + 0.55 * fold) + 0.05 * np.sin(s * 23 + 3 * f)
        p, n, uv, c = sheet_of(grid, np.zeros((rows, 71, 2)), np.repeat(tone[..., None], 3, 2))
        more(t, LEATHER, *outward(p, n, uv, c, np.c_[np.clip(p[:, 0], 0.2, 0.95), p[:, 1], np.zeros(len(p))]))
    for name, high in tops.items():                                        # a strip of hide nailed along each board's edge
        for k in range(0, 71, 2):
            x, zed = xx[k], zz[k]
            way = np.array([x - 0.62, 0, zed * 2.2])
            way /= np.linalg.norm(way)
            at = np.array([x, float(high(np.array(x))), zed]) + way * 0.012
            bar(t, [at, at + way * 0.006], [0.0075, 0.0040], sides=5, square=2, tone=0.62)
    rod(t, [(-0.02, axis, 0), (0.10, axis, 0), (0.17, axis, 0)], [0.058, 0.080, 0.070], 0.34, sides=9)                       # the head the boards are hinged to
    bar(t, [(0.075, axis, 0), (0.100, axis, 0)], 0.086, sides=12, square=2)
    # a stone to press the top down
    own = np.ptp(props.PIECE["stone_3"][0], axis=0)
    t.put("stone_3", (0.86, float(tops["top"](np.array(0.86))) + 0.075, 0.03), turn(0, 25, 13), 0.42, np.array([0.27, 0.12, 0.20]) / own)
    # the stand
    for x in (0.16, 1.02):
        for s1 in (-1, 1):
            t.bar((x, 0.43, 0.335 * s1), turn(3 * s1, 0, 0), (0.075, 0.90, 0.075), t.tone(0.36, 0.04), kind="post")
        t.bar((x, axis - (0.075 if x < 0.5 else 0.265), 0), turn(0, 90, 0), (0.78, 0.07, 0.06), t.tone(0.36, 0.04), kind="post")
        t.bar((x, 0.20, 0), turn(0, 90, 0), (0.70, 0.06, 0.05), t.tone(0.36, 0.04), kind="post")
    t.bar((0.59, 0.235, 0.33), turn(0, 0, 0), (0.95, 0.06, 0.05), t.tone(0.36, 0.04), kind="post")
    # the gallows: the pole rocks on it, a chain to the lower board, a cord with a horn for the hand
    fork = np.array([0.74, 2.08, 0.50])                                    # a post with a forked head before the bellows
    tail, hand = np.array([1.27, 1.99, 0.0]), np.array([0.12, 2.20, 1.085])
    t.bar((fork[0], 0.99, fork[2]), turn(0, 43, 0), (0.090, 2.02, 0.090), 0.36, kind="post")
    along = (hand - tail) / np.linalg.norm(hand - tail)
    side = np.cross(along, (0, 1.0, 0))
    side /= np.linalg.norm(side)
    for s in (-1, 1):
        t.bar(fork + side * 0.052 * s - np.array([0, 0.03, 0]), turn(0, 43, 0), (0.085, 0.24, 0.026), 0.38, kind="board")
    bar(t, [fork - side * 0.085, fork, fork + side * 0.085], 0.0085, sides=8, square=2)
    line = np.array([tail, 0.5 * (tail + fork), fork, 0.5 * (fork + hand), hand])
    rod(t, line, [0.026, 0.030, 0.031, 0.026, 0.020], 0.44, sides=8)
    chain(t, tail + (-0.03, -0.02, 0.02), (1.225, float(tops["low"](np.array(1.2))) + 0.02, 0.02), link=0.055, r=0.0040)
    end = hand - along * 0.05
    rope(t, np.array([end + (0.004 * math.sin(k), -0.02 - 0.042 * k, 0.004 * math.cos(k * 1.3)) for k in range(17)]), 0.0075, 0.46)
    low = end + np.array([0, -0.70, 0])
    bar(t, smooth([low + (-0.035, 0.0, 0), low + (-0.02, -0.04, 0), low + (0.005, -0.085, 0), low + (0.05, -0.125, 0.002), low + (0.11, -0.14, 0.005)], 9), np.linspace(0.017, 0.004, 9), own=LEATHER, sides=8, square=2, tone=0.86)


def anvil(t, base):
    """A smith's anvil with one horn along +X, its foot at the height `base`, 0.30 m high."""
    rows = [(0.000, 0.150, 0.110, 5), (0.030, 0.150, 0.108, 5), (0.052, 0.128, 0.088, 4), (0.095, 0.088, 0.058, 3.2), (0.130, 0.080, 0.052, 3), (0.160, 0.092, 0.053, 3.4), (0.195, 0.150, 0.055, 5),
            (0.222, 0.192, 0.057, 7), (0.262, 0.200, 0.058, 9), (0.294, 0.200, 0.058, 9), (0.300, 0.196, 0.054, 9), (0.300, 0.0, 0.0, 9)]
    a = np.arange(41) * 2 * math.pi / 40 + math.pi / 40
    grid, tone = [], []
    for y, x, z, k in rows:
        c, s = np.cos(a), np.sin(a)
        far = (np.abs(c) ** k + np.abs(s) ** k) ** (-1 / k)
        grid.append(np.stack([c * far * x - (0.02 if y > 0.18 else 0), np.full(41, base + y), s * far * z], 1))
        tone.append(np.full(41, 0.40 if y < 0.26 else (0.55 if y < 0.299 else 0.95)))
    grid, tone = np.array(grid), np.array(tone)
    p, n, uv, c = sheet_of(grid, np.zeros(grid.shape[:2] + (2,)), np.repeat(tone[..., None], 3, 2))
    more(t, IRON, *outward(p, n, uv, c, np.c_[np.clip(p[:, 0], -0.10, 0.10) * 0.8, np.full(len(p), base + 0.14), np.zeros(len(p))]))
    top = base + 0.258
    x = np.array([0.150, 0.190, 0.230, 0.280, 0.330, 0.375, 0.405, 0.418])
    r = np.array([0.050, 0.048, 0.044, 0.036, 0.026, 0.015, 0.007, 0.002])
    bar(t, np.stack([x, top + 0.034 - 0.80 * r + 0.012 * (x / 0.42) ** 3, np.zeros(8)], 1), r * 1.02, r * 0.92, side=(0, 0, 1), sides=14, square=2, tone=0.72, rough=0.008)
    for z in (0.028,):                                                     # the hole for the hardy
        plate(t, [(-0.012, -0.012), (0.012, -0.012), (0.012, 0.012), (-0.012, 0.012)], 0.0012, (-0.175, base + 0.3004, 0.0), (1, 0, 0), (0, 0, -1), tone=0.03, bevel=0.0004)


def anvil_stump(t):
    """The anvil on a piece of oak let into the floor, hooped twice; the hammer lies on it, tongs lean below, scale lies about."""
    rng = t.rng
    high, wide = 0.52, 0.56
    t.put("block", (0, high / 2 - 0.02, 0), turn(0, 140, 90), 0.44, ((high + 0.04) / 0.598, wide / 0.565, wide / 0.547))
    a = np.arange(28) * 2 * math.pi / 28
    shape = props.PIECE["block"][0] * np.array([(high + 0.04) / 0.598, wide / 0.565, wide / 0.547]) @ turn(0, 140, 90).T
    for y in (0.10, high - 0.085):
        near = shape[np.abs(shape[:, 1] + high / 2 - 0.02 - y) < 0.09]
        round_ = np.array([np.max(near @ np.array([math.cos(q), 0, math.sin(q)])) for q in a]) if len(near) > 20 else np.full(28, 0.5 * wide)
        round_ = np.convolve(np.r_[round_[-2:], round_, round_[:2]], np.ones(5) / 5, "valid") + 0.004
        bar(t, np.stack([round_ * np.cos(a), np.full(28, y) + 0.003 * np.sin(a * 2), round_ * np.sin(a)], 1), 0.021, 0.0035, side=(0, 1, 0), sides=6, square=5, closed=True)
    anvil(t, high)
    for s in (-1, 1):                                                      # spikes hold its foot
        for z in (-1, 1):
            bar(t, [(0.165 * s, high - 0.02, 0.085 * z), (0.160 * s, high + 0.028, 0.080 * z), (0.140 * s, high + 0.040, 0.070 * z)], [0.008, 0.008, 0.011], sides=6, square=3)
    hammer(t, (-0.13, high + 0.323, 0.20), turn(-4, 10, 0) @ turn(-90, 0, 0), 0.33, 0.125, 0.024)
    tongs(t, (-0.196, 0.60, 0.205), turn(0, -44, 0) @ turn(-9, 0, 4), 0.50)
    for _ in range(26):                                                    # hammer scale and clippings
        q, far = rng.uniform(0, 2 * math.pi), rng.uniform(0.32, 0.62)
        s = rng.uniform(0.008, 0.026)
        at = np.array([far * math.cos(q), 0.004, far * math.sin(q)])
        way = np.array([math.cos(q * 5), 0, math.sin(q * 5)])
        bar(t, [at - way * s, at + way * s], 0.0016, 0.4 * s, side=(0, 1, 0), sides=4, square=2, tone=0.34)


def grindstone(t):
    """A sandstone wheel, worn uneven, its axle along X on a trestle, a crank at +X; it runs through a trough of wood."""
    rng = t.rng
    axle = 0.70
    a = np.linspace(0, 2 * math.pi, 57)
    round_ = 0.385 + 0.006 * np.sin(2 * a + 1) + 0.004 * np.sin(5 * a)
    round_[-1] = round_[0]
    prof = [(-0.064, 0.035), (-0.060, 0.10), (-0.056, 0.94), (-0.047, 0.985), (-0.018, 0.996), (0.012, 0.988), (0.044, 0.985), (0.056, 0.945), (0.058, 0.10), (0.064, 0.035)]
    rows, grid, tone = [], [], []
    for x, k in prof:
        chip = 1 - 0.010 * np.abs(value(a * 5 + x * 30, a * 0 + x * 9, 4.0)) * (k > 0.9)
        grid.append(np.stack([np.full(57, x), axle + round_ * k * chip * np.sin(a), round_ * k * chip * np.cos(a)], 1))
        tone.append(np.full(57, 0.62 if 0.9 < k else 0.55) + 0.05 * np.sin(3 * a + 2) - (0.22 if k > 0.97 and abs(x) < 0.04 else 0) * (np.sin(a) < -0.4))
    grid = np.array(grid)
    grid[:, -1] = grid[:, 0]
    p, n, uv, c = sheet_of(grid, np.zeros(grid.shape[:2] + (2,)), np.repeat(np.array(tone)[..., None], 3, 2))
    more(t, STONE, *outward(p, n, uv, c, np.c_[np.clip(p[:, 0], -0.03, 0.03), np.full(len(p), axle), np.zeros(len(p))]))
    bar(t, [(-0.30, axle, 0), (0.0, axle, 0), (0.345, axle, 0)], 0.015, sides=8, square=5)
    bar(t, [(0.345, axle - 0.012, 0), (0.349, axle + 0.05, 0.05), (0.352, axle + 0.115, 0.115), (0.354, axle + 0.128, 0.128)], [0.015, 0.012, 0.012, 0.014], 0.008, sides=6, square=4, side=(1, 0, 0))
    rod(t, [(0.345, axle + 0.122, 0.122), (0.40, axle + 0.122, 0.122), (0.475, axle + 0.122, 0.122)], [0.015, 0.019, 0.017], 0.62, sides=8)
    for x in (-0.20, 0.20):
        for z in (-1, 1):
            t.bar((x, 0.345, 0.235 * z), turn(-20 * z, 0, 0), (0.075, 0.74, 0.085), t.tone(0.40, 0.04), kind="post")
        t.bar((x, axle - 0.045, 0), turn(0, 90, 0), (0.44, 0.085, 0.080), t.tone(0.38, 0.04), kind="post")
        t.bar((x, 0.17, 0), turn(0, 90, 0), (0.70, 0.060, 0.050), t.tone(0.38, 0.04), kind="post")
        bar(t, [(x, axle - 0.002, -0.045), (x, axle + 0.020, -0.026), (x, axle + 0.026, 0), (x, axle + 0.020, 0.026), (x, axle - 0.002, 0.045)], 0.005, 0.020, sides=6, square=4, side=(0, 1, 0))
    for z in (-1, 1):                                                      # the trough hangs between the legs
        t.bar((0, 0.335, 0.150 * z), turn(-28 * z, 0, 0), (0.36, 0.20, 0.024), t.tone(0.34, 0.03), kind="board")
    t.bar((0, 0.245, 0), turn(0, 0, 0), (0.36, 0.026, 0.24), 0.30, kind="board")
    for x in (-0.168, 0.168):
        t.bar((x, 0.330, 0), turn(0, 90, 0), (0.36, 0.17, 0.022), 0.33, kind="board")
    # wet bits of stone under it
    for _ in range(12):
        t.put("stone_%d" % rng.integers(4), (rng.normal(0, 0.2), 0.005, rng.normal(0, 0.2)), turn(0, rng.uniform(0, 360), 0), 0.4, rng.uniform(0.03, 0.07))


def smith_bench(t):
    """A thick board on hewn legs along X, its back at -Z: files, a stake, horseshoes, a hinge half done; bars and a basket of scrap below."""
    rng = t.rng
    for k, (z, deep) in enumerate(((-0.24, 0.30), (0.075, 0.33))):
        t.bar((rng.normal(0, 0.01), 0.80, z), turn(0, rng.normal(0, 0.3), rng.normal(0, 0.3)), (1.86, 0.085, deep), 0.40, kind="plank")
    for x in (-0.78, 0.78):
        for z in (-0.30, 0.15):
            t.bar((x + rng.normal(0, 0.01), 0.375, z), turn(rng.normal(0, 1.5), rng.uniform(-6, 6), rng.normal(0, 1.5)), (0.125, 0.79, 0.115), t.tone(0.36, 0.04), kind="post")
        t.bar((x, 0.66, -0.07), turn(0, 90, 0), (0.60, 0.10, 0.07), t.tone(0.36, 0.04), kind="post")
    t.box((0, 0.22, -0.07), (1.62, 0.028, 0.46), across=0.16, tone=0.34)
    for x in (-0.78, 0.78):
        t.bar((x, 0.185, -0.07), turn(0, 90, 0), (0.55, 0.06, 0.05), 0.34, kind="post")
    top = 0.845
    bar(t, [(0.58, top - 0.02, 0.02), (0.58, top + 0.09, 0.02), (0.58, top + 0.135, 0.02), (0.58, top + 0.150, 0.02)], [0.016, 0.019, 0.030, 0.029], sides=8, square=4)       # a stake to bend on
    bar(t, [(0.60, top + 0.133, 0.02), (0.68, top + 0.138, 0.02), (0.75, top + 0.146, 0.02)], [0.020, 0.014, 0.003], sides=8, square=2)
    for k in range(4):
        horseshoe(t, (-0.62 + rng.normal(0, 0.006), top + 0.006 + 0.0095 * k, 0.05 + rng.normal(0, 0.006)), turn(-90, 0, rng.uniform(0, 360)), 0.060, rng.uniform(0.42, 0.55))
    horseshoe(t, (-0.45, top + 0.006, 0.12), turn(-90, 0, 70), 0.064, 0.5)
    for k, (x, z, yaw, long) in enumerate(((-0.17, 0.10, 82, 0.26), (-0.10, 0.09, 96, 0.22), (-0.03, 0.11, 88, 0.30))):       # files with their wooden grips
        b = turn(0, yaw, 0)
        at = np.array([x, top + 0.013, z])
        bar(t, [at + b @ np.array([q, 0, 0]) for q in (0, 0.55 * long, long)], [0.0115, 0.0105, 0.005], 0.0035, sides=6, square=5, side=b[:, 2], tone=0.60)
        rod(t, [at + b @ np.array([q, 0, 0]) for q in (0.005, -0.03, -0.085, -0.11)], [0.008, 0.0125, 0.0135, 0.007], 0.56, sides=7)
    hammer(t, (0.20, top + 0.022, 0.14), turn(0, 12, 0) @ turn(-90, 0, 0), 0.31, 0.10, 0.018)
    tongs(t, (0.36, top + 0.010, 0.16), turn(0, 10, 0) @ turn(90, 0, 0), 0.40)
    t.put("bowl", (-0.28, top, -0.22), turn(0, 40, 0), 0.42, (0.95,) * 3)          # nails in a bowl
    for _ in range(26):
        q, far = rng.uniform(0, 2 * math.pi), 0.055 * math.sqrt(rng.uniform(0, 1))
        at = np.array([-0.28 + far * math.cos(q), top + 0.040 + rng.uniform(0, 0.018), -0.22 + far * math.sin(q)])
        way = np.array([math.cos(q * 7), rng.normal(0, 0.35), math.sin(q * 7)]) * 0.024
        bar(t, [at - way, at + way * 0.85, at + way], [0.0008, 0.0022, 0.0052], sides=4, square=2, tone=0.5)
    line = smooth([(0.12, top + 0.004, -0.24), (0.24, top + 0.004, -0.25), (0.34, top + 0.004, -0.21), (0.385, top + 0.004, -0.25), (0.35, top + 0.004, -0.285), (0.325, top + 0.004, -0.262)], 18)
    bar(t, line, 0.0035, np.linspace(0.021, 0.006, 18), sides=6, square=4, side=(0, 1, 0))
    t.put("basket", (-0.50, 0.235, -0.06), turn(0, 25, 0), 0.40, (0.62, 0.55, 0.62))
    for _ in range(22):
        q, far = rng.uniform(0, 2 * math.pi), 0.10 * math.sqrt(rng.uniform(0, 1))
        at = np.array([-0.50 + far * math.cos(q), 0.235 + rng.uniform(0.12, 0.20), -0.06 + far * math.sin(q)])
        way = np.array([math.cos(q * 5), rng.normal(0, 0.5), math.sin(q * 5)]) * rng.uniform(0.03, 0.09)
        bar(t, smooth([at - way, at + np.array([0, 0.02, 0]), at + way], 5), rng.uniform(0.004, 0.009), rng.uniform(0.002, 0.005), sides=5, square=3, tone=rng.uniform(0.3, 0.5))
    for k in range(9):                                                     # bars of iron on the lower board
        z, y = -0.20 + 0.034 * (k % 6) + rng.normal(0, 0.004), 0.246 + 0.022 * (k // 6)
        x0, x1 = 0.00 + rng.normal(0, 0.05), 0.98 + rng.normal(0, 0.10)
        bar(t, [(x0, y, z), (0.5 * (x0 + x1), y + 0.002, z + rng.normal(0, 0.003)), (x1, y, z + rng.normal(0, 0.01))], rng.uniform(0.007, 0.011), sides=6, square=rng.choice([2.0, 5.0]), tone=rng.uniform(0.32, 0.46))


def iron_stock(t):
    """What leans at the wall behind (-Z): bars in a rack, a wheel's tyre, a plough's coulter, a scythe's blade, three pikes' heads on their shafts."""
    rng = t.rng
    for y in (0.16, 0.98):
        t.bar((0.08, y, -0.30), turn(0, 0, rng.normal(0, 0.4)), (1.30, 0.075, 0.060), 0.36, kind="post")
    for x in (-0.50, 0.66):
        t.bar((x, 0.56, -0.345), turn(0, 0, rng.normal(0, 0.6)), (0.080, 1.14, 0.070), 0.36, kind="post")
        t.bar((x, 0.035, -0.12), turn(0, 90, 0), (0.56, 0.070, 0.080), 0.34, kind="post")
    for k in range(4):
        rod(t, [(-0.38 + 0.30 * k, 0.985, -0.29), (-0.38 + 0.30 * k, 0.995, -0.215), (-0.38 + 0.30 * k, 1.000, -0.155)], [0.014, 0.0135, 0.011], 0.5, sides=7)
    x = -0.34
    while x < 0.56:                                                        # bars, no two the same length
        foot = np.array([x + rng.normal(0, 0.008), 0.02, 0.02 + rng.uniform(-0.03, 0.05)])
        top = np.array([x + rng.normal(0, 0.025), rng.uniform(1.10, 1.62), -0.262])
        q = np.linspace(0, 1, 5)[:, None]
        bow = np.array([0.006, 0, 0.006]) * rng.normal(0, 1) * np.sin(q * math.pi)
        bar(t, foot * (1 - q) + top * q + bow, rng.uniform(0.007, 0.013), rng.uniform(0.005, 0.011), side=(1, 0, 0), sides=8, square=rng.choice([2.0, 5.0]), tone=rng.uniform(0.30, 0.46))
        x += rng.uniform(0.035, 0.085)
    hoop(t, 0.465, 0.0235, 0.0055, turn(-17, 0, 0), np.array([-0.28, 0.012, 0.19]))          # the tyre leans before them
    for k, (x, high) in enumerate(((0.80, 1.86), (0.88, 2.02), (0.95, 1.78))):          # pikes
        foot, top = np.array([x, 0.0, 0.06 - 0.03 * k]), np.array([x - 0.07 + 0.02 * k, high, -0.285])
        q = np.linspace(0, 1, 7)[:, None]
        rod(t, foot * (1 - q) + top * q, np.full(7, 0.0155), 0.52, sides=7)
        way = (top - foot) / np.linalg.norm(top - foot)
        bar(t, [top - way * 0.13, top - way * 0.02, top + way * 0.06, top + way * 0.10, top + way * 0.17, top + way * 0.30], [0.018, 0.019, 0.013, 0.019, 0.016, 0.001], [0.018, 0.018, 0.011, 0.0065, 0.0055, 0.001],
            side=(1, 0, 0), sides=8, square=2, tone=0.62)
    line = smooth([(-0.62, 1.30, -0.255), (-0.40, 1.42, -0.245), (-0.10, 1.45, -0.240), (0.20, 1.38, -0.245), (0.36, 1.27, -0.250)], 18)        # the scythe's blade on two pegs
    bar(t, line, np.linspace(0.030, 0.006, 18), 0.0028, side=(0, 1, 0), sides=6, square=2.2, tone=0.55)
    for x, y in ((-0.38, 1.385), (0.16, 1.36)):
        bar(t, [(x, y - 0.004, -0.345), (x, y, -0.235), (x, y + 0.02, -0.225)], 0.006, sides=5, square=2)


def hoop(t, r, wide, thick, basis, at, tone=0.42):
    """A flat iron hoop of radius `r` standing on the floor in the plane of the basis' x and y."""
    a = np.linspace(0, 2 * math.pi, 53)
    rough = 1 + 0.004 * np.sin(3 * a + 1) + 0.002 * np.sin(8 * a)
    rough[-1] = rough[0]
    rings = []
    for far, z in ((r - thick, -wide), (r, -wide), (r + 0.0008, 0.0), (r, wide), (r - thick, wide), (r - thick, 0.0), (r - thick, -wide)):
        rings.append(np.stack([far * rough * np.cos(a), r + far * rough * np.sin(a), np.full(53, z)], 1) @ basis.T + at)
    grid = np.array(rings)
    for i in range(6):                                                     # each face for itself: its edges stay sharp
        p, n, uv, c = sheet_of(grid[i:i + 2], np.zeros((2, 53, 2)), np.full((2, 53, 3), tone))
        middle = np.array([0, r, 0]) @ basis.T + at
        axis = basis[:, 2]
        away = {0: -1, 3: 1}
        if i in away:
            want = axis * away[i]
            if np.sum(n @ want) < 0:
                n = -n
            tri = p.reshape(-1, 3, 3)
            bad = np.einsum("ij,j->i", np.cross(tri[:, 1] - tri[:, 0], tri[:, 2] - tri[:, 0]), want) < 0
            order = np.arange(len(p)).reshape(-1, 3)
            order[bad] = order[bad][:, ::-1]
            order = order.ravel()
            more(t, IRON, p[order], n[order], uv[order], c[order])
        else:
            p, n, uv, c = outward(p, n, uv, c, np.repeat(middle[None], len(p), 0))
            if i >= 4:
                flip = np.arange(len(p)).reshape(-1, 3)[:, ::-1].ravel()
                p, n, uv, c = p[flip], -n[flip], uv[flip], c[flip]
            more(t, IRON, p, n, uv, c)


def tool_rail(t):
    """Two oak rails on the wall behind (-Z), 1.7 m along X at a man's reach: hammers, tongs, horseshoes, a coil of wire, swages on their rods."""
    rng = t.rng
    for y in (1.36, 1.86):
        t.bar((0, y, 0.020), turn(0, 0, rng.normal(0, 0.5)), (1.72, 0.085, 0.040), 0.34, kind="plank")
    for k in range(9):
        x = -0.76 + 0.19 * k
        rod(t, [(x, 1.862, 0.03), (x, 1.868, 0.075), (x, 1.880, 0.118)], [0.0095, 0.009, 0.0075], 0.5, sides=6)
    for x, long, tilt in ((-0.76, 0.40, 2), (-0.57, 0.48, -2), (-0.38, 0.36, 1), (0.19, 0.44, -1)):
        tongs(t, (x, 1.882, 0.085), turn(0, 0, tilt), long)
    for x, long, head in ((-0.16, 0.34, 0.13), (0.03, 0.29, 0.10), (0.40, 0.42, 0.16)):        # hammers, head up behind their pegs
        hammer(t, (x + 0.012, 1.885 - long, 0.075), turn(0, 0, rng.normal(0, 2)), long, head, 0.017 + 0.05 * (head - 0.10))
    for k in range(3):
        horseshoe(t, (0.57 + 0.004 * k, 1.815 - 0.004 * k, 0.062 + 0.012 * k), turn(rng.normal(0, 3), 0, 180 + rng.normal(0, 6)), 0.062, 0.44)
    q = np.arange(0, 4.2 * 2 * math.pi, 0.28)                              # wire
    bar(t, np.stack([0.76 + (0.085 + 0.003 * np.sin(q * 0.31)) * np.cos(q), 1.800 + (0.090 + 0.003 * np.cos(q * 0.27)) * np.sin(q), 0.070 + 0.010 * np.sin(q * 0.43)], 1), 0.0028, sides=5, square=2, tone=0.44)
    for k in range(7):                                                     # punches and chisels in the lower rail's holes
        x = -0.62 + 0.075 * k + rng.normal(0, 0.006)
        bar(t, [(x, 1.30 + rng.uniform(-0.03, 0.01), 0.058), (x, 1.40, 0.056), (x, 1.44 + rng.uniform(0, 0.03), 0.054)], [0.005, 0.0085, 0.0095], sides=6, square=3, tone=0.5)
    bar(t, [(-0.66, 1.372, 0.066), (-0.4, 1.372, 0.067), (-0.10, 1.372, 0.066)], 0.0035, 0.012, side=(0, 1, 0), sides=6, square=4)
    for x, r in ((0.22, 0.13), (0.40, 0.16)):                              # hoops for barrels
        hoop(t, r, 0.011, 0.003, turn(rng.normal(0, 4), rng.normal(0, 5), 0), np.array([x, 1.395 - 2 * r + 0.02, 0.066 + 0.02 * (r > 0.14)]))
        bar(t, [(x, 1.375, 0.03), (x, 1.378, 0.10), (x, 1.390, 0.108)], 0.0048, sides=5, square=2)


def slack_tub(t):
    """The tub in which iron is cooled; the water in it is the building's."""
    t.put("tub", (0, 0, 0), turn(0, 30, 0), 0.38, (1.0, 1.12, 1.0))


def chain_coil(t):
    """A chain let fall in rings, its hook on top."""
    q = np.linspace(0, 1, 60)
    ang = 2 * math.pi * 2.6 * q
    far = 0.40 - 0.23 * q + 0.03 * np.sin(5 * ang + 1)
    path = np.stack([far * np.cos(ang), 0.012 + 0.020 * (q > 0.42) * (0.6 + 0.4 * np.sin(9 * ang)), far * np.sin(ang)], 1)
    path = smooth(path, 74)
    for i in range(0, 73):
        links(t, path[i], path[i + 1], i)


def links(t, a, b, i, r=0.0058):
    way = b - a
    step = np.linalg.norm(way)
    way = way / step
    up = np.array([0, 1.0, 0])
    side = np.cross(way, up)
    side /= np.linalg.norm(side)
    side = side if i % 2 else up * 0.75 + side * 0.66
    q = np.arange(11) * 2 * math.pi / 11
    bend = np.sign(np.sin(q)) * np.abs(np.sin(q)) ** 0.8
    ring = 0.5 * (a + b) + way * ((0.5 * step + 1.7 * r) * np.cos(q))[:, None] + side * (0.019 * bend)[:, None]
    ring[:, 1] = np.maximum(ring[:, 1], r)
    bar(t, ring, r, sides=5, square=2.0, side=np.cross(way, side), closed=True, rough=0.03, tone=0.44)


def hook_chain(t):
    """A chain of 1.05 m from the origin down, a pot-hook at its end."""
    chain(t, (0, 0.0, 0), (0.004, -0.92, 0.002), link=0.062, r=0.0056)
    line = smooth([(0.004, -0.905, 0.002), (0.004, -0.955, 0.002), (0.030, -0.99, 0.002), (0.030, -1.03, 0.002), (-0.004, -1.05, 0.002), (-0.036, -1.025, 0.002), (-0.040, -0.985, 0.002)], 16)
    bar(t, line, np.linspace(0.0075, 0.0035, 16), sides=7, square=2)


SMITHY = {"forge_hearth": forge_hearth, "forge_coals": forge_coals, "forge_hood": forge_hood, "forge_bellows": bellows, "anvil_stump": anvil_stump, "grindstone": grindstone, "smith_bench": smith_bench, "iron_stock": iron_stock,
          "tool_rail": tool_rail, "slack_tub": slack_tub, "chain_coil": chain_coil, "hook_chain": hook_chain}
