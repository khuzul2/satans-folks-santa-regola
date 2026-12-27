"""The wall of the Dance of Death and what the weather did to it (tools/forge/paint_dance.py). Every fault has its cause: water from
the eaves runs down and leaves dark algae and white lime, damp climbs out of the ground and takes paint, then plaster, the thin
colours laid on dry flake off and leave the grey under-drawing, two places have come away to the stones. Then the normal and
roughness maps, and the sheet itself: a mesh whose torn rim thins out over the stones (edge.json, for tools/world/author_village.gd)."""
import json
import os

import numpy as np
from PIL import Image
from scipy import ndimage, spatial
import skia

from dance_wash import dabs, flow, hairs, noise, smooth

WARM = np.array([1.045, 1.000, 0.925])
PLASTER, MORTAR = 172.0, 92.0

# where the wall has come away to its stones: u, v (metres), reach across and up. None lies on a face, a breast or the book.
GONE = [(3.20, 0.02, 0.50, 0.30), (3.50, 0.30, 0.42, 0.27), (3.86, 0.10, 0.36, 0.16), (2.86, 0.16, 0.30, 0.12), (6.52, 2.10, 0.50, 0.22), (6.92, 1.96, 0.42, 0.30), (7.20, 1.76, 0.20, 0.15), (0.00, 0.16, 0.26, 0.34), (9.62, 0.10, 0.36, 0.30), (0.02, 2.12, 0.36, 0.22),
        (9.66, 2.10, 0.30, 0.26), (5.30, 0.00, 0.44, 0.13), (8.05, 0.00, 0.36, 0.15), (1.60, 0.00, 0.34, 0.11), (3.95, 2.12, 0.44, 0.10), (0.00, 1.18, 0.10, 0.26), (9.62, 1.35, 0.07, 0.24)]
# where the washes of the living, or of the dead, have gone and the drawing is left: u, v, reach, how much of it
PALE_FOLK = [(3.20, 0.92, 0.26, 0.50, 0.70), (5.52, 0.95, 0.22, 0.42, 0.55), (7.22, 1.02, 0.30, 0.60, 0.80), (4.36, 0.72, 0.22, 0.26, 0.7), (8.40, 0.80, 0.20, 0.36, 0.75), (2.06, 0.66, 0.24, 0.24, 0.55), (0.98, 1.7, 0.1, 0.1, 0.2), (9.36, 0.60, 0.16, 0.20, 0.4)]
PALE_DEAD = [(0.70, 0.74, 0.30, 0.40, 1.0), (2.84, 0.76, 0.28, 0.34, 0.8), (4.02, 0.72, 0.22, 0.34, 0.75), (6.94, 1.05, 0.30, 0.60, 0.78), (5.22, 0.62, 0.26, 0.22, 0.9), (7.50, 0.62, 0.24, 0.26, 0.75), (1.78, 0.60, 0.16, 0.22, 0.6), (5.86, 1.30, 0.18, 0.20, 0.55), (8.10, 1.45, 0.14, 0.2, 0.6)]
# water that comes over the eaves: u, breadth of the run, how far down, dark algae or white lime
RUNS = [(0.62, 0.05, 1.5, 0), (0.80, 0.09, 1.0, 0), (1.77, 0.03, 0.9, 1), (2.36, 0.07, 1.9, 0), (2.48, 0.02, 1.3, 1), (3.62, 0.03, 1.2, 0), (4.02, 0.12, 1.7, 0), (4.13, 0.035, 2.0, 1), (4.70, 0.03, 0.8, 0),
        (5.24, 0.05, 1.3, 0), (6.30, 0.04, 1.6, 1), (6.42, 0.10, 2.1, 0), (6.94, 0.05, 1.7, 0), (7.02, 0.025, 1.9, 1), (7.50, 0.03, 0.9, 0), (8.12, 0.11, 1.6, 0), (8.78, 0.03, 0.8, 1), (8.66, 0.05, 1.9, 0), (9.05, 0.04, 1.0, 0), (9.46, 0.08, 2.0, 0)]


# where rain gets at the wall, past the end of the eaves and through the hole above, everything has paled: u, v, reach, how much
WASHED = [(6.72, 1.25, 0.46, 0.95, 0.42), (0.10, 1.00, 0.42, 1.10, 0.40), (9.62, 1.20, 0.34, 0.80, 0.28), (3.45, 0.72, 0.60, 0.36, 0.34), (4.15, 1.55, 0.24, 0.60, 0.26)]


def on_sheet(h, w, draw):
    """What draw(canvas) paints in white, 0 to 1."""
    s = skia.Surface(w, h)
    c = s.getCanvas()
    c.clear(skia.ColorBLACK)
    draw(c)
    return s.makeImageSnapshot().toarray(colorType=skia.kRGBA_8888_ColorType)[..., 0].astype(np.float32) / 255.0


def pen(width, strength=1.0, blur=0.0):
    p = skia.Paint(AntiAlias=True, Color=skia.Color(255, 255, 255, int(255 * strength)))
    p.setStyle(skia.Paint.kStroke_Style)
    p.setStrokeCap(skia.Paint.kRound_Cap)
    p.setStrokeWidth(float(width))
    if blur:
        p.setMaskFilter(skia.MaskFilter.MakeBlur(skia.kNormal_BlurStyle, float(blur)))
    return p


def running_water(rng, h, w, px, kind):
    """Runs from the top, each a bundle of threads that wander, join and thin out downwards."""
    def draw(c):
        for u, broad, down, k in RUNS:
            if k != kind:
                continue
            for _ in range(int(3 + broad * 130)):
                x, y = (u + rng.normal(0, broad * 0.5)) * px, -4.0
                end = h * min(down / 2.1, 1.0) * rng.uniform(0.25, 1.05)
                fat, a, way = rng.uniform(1.2, 9.0) * (0.75 if kind else 1.0), rng.uniform(0.16, 0.46) * (1.5 if kind else 1.0), 0.0
                while y < end:
                    step = rng.uniform(14, 40)
                    way = way * 0.6 + rng.normal(0, 0.05)
                    t = y / end
                    c.drawLine(float(x), float(y), float(x + way * step), float(y + step), pen(max(fat * (1 - 0.7 * t), 0.7), min(a * (1 - t) ** 0.6, 1.0), 0.35 + fat * 0.18))
                    x, y = x + way * step, y + step
    return on_sheet(h, w, draw)


def crack_lines(rng, h, w, px):
    """Hair-thin cracks: a few long ones that follow the wall's settling, from corner to corner of what has fallen, and their twigs."""
    def run(c, x, y, a, length, width, twigs=True):
        way = a
        while length > 0:
            step = rng.uniform(5, 16)
            way += rng.normal(0, 0.30) + (a - way) * 0.22
            nx, ny = x + np.cos(way) * step, y + np.sin(way) * step
            if rng.random() > 0.05:
                c.drawLine(float(x), float(y), float(nx), float(ny), pen(max(width * rng.uniform(0.6, 1.3), 0.45), rng.uniform(0.55, 0.95)))
            if twigs and rng.random() < 0.045:
                run(c, nx, ny, way + rng.choice([-1, 1]) * rng.uniform(0.5, 1.2), rng.uniform(40, 240), width * 0.6, False)
            x, y, length = nx, ny, length - step
            width = max(width * 0.992, 0.5)

    def draw(c):
        for u, v, a, l, b in ((3.75, 0.55, -1.15, 700, 1.7), (3.05, 0.60, -2.1, 420, 1.2), (6.40, 1.70, 1.9, 760, 1.6), (7.10, 1.68, 1.1, 520, 1.3), (0.30, 1.95, 0.9, 480, 1.2), (9.30, 0.45, -1.9, 560, 1.3), (5.35, 0.18, -1.4, 620, 1.1), (1.85, 2.1, 1.7, 420, 1.0)):
            run(c, u * px, h - v * px, a, l, b)
        for _ in range(26):
            run(c, rng.uniform(0, w), rng.uniform(0, h), rng.uniform(0, 6.3), rng.uniform(60, 300), rng.uniform(0.5, 0.9))
    return on_sheet(h, w, draw)


def scratches(rng, h, w, px, faces):
    """What people left with a nail: crosses, tallies, marks of houses, a few letters, at the height of a hand; and the devil has lost his face."""
    def line(c, pts, width=1.2):
        p = [(x * px + rng.normal(0, 0.6), h - y * px + rng.normal(0, 0.6)) for x, y in pts]
        for a, b in zip(p, p[1:]):
            m = ((a[0] + b[0]) / 2 + rng.normal(0, 0.8), (a[1] + b[1]) / 2 + rng.normal(0, 0.8))
            for q, z in ((a, m), (m, b)):
                c.drawLine(float(q[0]), float(q[1]), float(z[0]), float(z[1]), pen(width * rng.uniform(0.6, 1.3), rng.uniform(0.5, 1.0)))
    LETTERS = {"B": [[(0, 0), (0, 1), (.5, .85), (.1, .52), (.55, .25), (0, 0)]], "M": [[(0, 0), (.05, 1), (.35, .4), (.65, 1), (.7, 0)]], "A": [[(0, 0), (.3, 1), (.6, 0)], [(.1, .4), (.5, .4)]], "Z": [[(0, 1), (.5, 1), (0, 0), (.55, 0)]],
               "I": [[(0, 0), (0, 1)]], "V": [[(0, 1), (.28, 0), (.55, 1)]], "P": [[(0, 0), (0, 1), (.5, .8), (0, .5)]], "F": [[(.5, 1), (0, 1), (0, 0)], [(0, .5), (.4, .5)]], "G": [[(.5, .85), (.2, 1), (0, .5), (.2, 0), (.5, .2), (.5, .45), (.3, .45)]]}

    def word(c, u, v, size, text):
        for ch in text:
            for s in LETTERS[ch]:
                line(c, [(u + x * size, v + y * size * rng.uniform(0.9, 1.1)) for x, y in s])
            u += size * rng.uniform(0.75, 1.0)
            v += rng.normal(0, size * 0.06)

    def draw(c):
        for u, v, k in ((1.78, 0.80, 0.07), (4.62, 0.66, 0.05), (4.72, 0.70, 0.08), (5.75, 0.95, 0.06), (7.55, 0.86, 0.05), (8.62, 1.02, 0.07), (2.92, 1.02, 0.05), (6.36, 0.72, 0.09)):      # crosses
            line(c, [(u, v), (u + rng.normal(0, 0.004), v + k)])
            line(c, [(u - k * 0.35, v + k * 0.62), (u + k * 0.35, v + k * 0.66)])
        for u, v, n in ((2.32, 0.62, 7), (5.80, 0.70, 11), (8.05, 0.64, 5)):      # tallies
            for i in range(n):
                line(c, [(u + i * 0.014, v + rng.normal(0, 0.004)), (u + i * 0.014 + 0.004, v + 0.05 + rng.normal(0, 0.006))], 1.0)
            line(c, [(u - 0.01, v + 0.012), (u + n * 0.014, v + 0.04)], 1.0)
        for u, v in ((4.10, 0.98), (7.92, 0.98)):      # marks of houses
            line(c, [(u, v), (u, v + 0.09), (u - 0.03, v + 0.06)])
            line(c, [(u, v + 0.09), (u + 0.03, v + 0.06)])
            line(c, [(u - 0.03, v + 0.02), (u + 0.03, v + 0.035)])
        for u, v, z, t in ((1.70, 0.60, 0.045, "BMF"), (5.62, 0.56, 0.055, "ZAB"), (8.55, 0.60, 0.04, "GVP"), (3.52, 0.84, 0.04, "PM"), (6.30, 0.92, 0.035, "AIB")):
            word(c, u, v, z, t)
        for _ in range(60):      # and what is no mark at all
            u, v, a, l = rng.uniform(0, 9.6), rng.uniform(0.2, 1.3), rng.normal(0.2, 0.7), rng.uniform(0.03, 0.22)
            line(c, [(u, v), (u + np.cos(a) * l, v + np.sin(a) * l)], 0.7)
        fu, fv = faces["devil"]
        for _ in range(34):      # hacked at with a knife, mostly from one side, short and close
            a, l, r = rng.choice([0.95, 0.95, 0.95, 2.4]) + rng.normal(0, 0.20), rng.uniform(0.015, 0.055), abs(rng.normal(0, 0.036))
            b = rng.uniform(0, 6.3)
            u, v = fu + r * np.cos(b) * 1.3, fv + r * np.sin(b)
            line(c, [(u - np.cos(a) * l / 2, v - np.sin(a) * l / 2), (u + np.cos(a) * l * 0.1, v + np.sin(a) * l * 0.1 + rng.normal(0, 0.004)), (u + np.cos(a) * l / 2, v + np.sin(a) * l / 2)], rng.choice([0.7, 1.0, 1.8]))
    return on_sheet(h, w, draw)


def pieces(rng, h, w, cell):
    """Old plaster breaks in pieces with corners: for every place the middle of its piece (row, column)."""
    n = int(h * w / cell ** 2)
    seeds = np.stack([rng.uniform(0, h, n), rng.uniform(0, w, n)], 1)
    y, x = np.mgrid[0:h, 0:w].astype(np.float32)
    y, x = y + cell * 0.30 * noise(rng, h, w, cell * 0.8, 4, 0.6), x + cell * 0.30 * noise(rng, h, w, cell * 0.8, 4, 0.6)
    _, i = spatial.cKDTree(seeds).query(np.stack([y.ravel(), x.ravel()], 1))
    c = np.clip(seeds[i].astype(int), 0, (h - 1, w - 1)).reshape(h, w, 2)
    return c[..., 0], c[..., 1]


def fallen(rng, h, w, uu, vv, guard):
    """How far the wall has come away at every place: 0 the rim of the hole down to the stones, above 0 inside it (about decimetres)."""
    wu = uu + 0.09 * noise(rng, h, w, 190, 3) + 0.030 * noise(rng, h, w, 42, 3)
    wv = vv + 0.07 * noise(rng, h, w, 170, 3) + 0.026 * noise(rng, h, w, 42, 3)
    field = np.full((h, w), -9.0, np.float32)
    for u, v, ru, rv in GONE:
        field = np.maximum(field, (1.0 - np.hypot((wu - u) / ru, (wv - v) / rv)) * min(ru, rv) * 10)
    # the four edges: the plaster ends where it broke, a hand's breadth inside its old limit here, at it there
    along = noise(rng, 1, w, 330, 4, 0.62)[0], noise(rng, 1, w, 300, 4, 0.62)[0], noise(rng, 1, h, 200, 4, 0.6)[0], noise(rng, 1, h, 200, 4, 0.6)[0]
    H, W = vv.max(), uu.max()
    field = np.maximum(field, (0.030 + 0.050 * along[0][None, :] - (H - wv)) * 10)
    field = np.maximum(field, (0.050 + 0.080 * along[1][None, :] - wv) * 10)
    field = np.maximum(field, (0.035 + 0.050 * along[2][:, None] - wu) * 10)
    field = np.maximum(field, (0.035 + 0.050 * along[3][:, None] - (W - wu)) * 10)
    big, less = pieces(rng, h, w, 46), pieces(rng, h, w, 17)
    field = 0.48 * field[big] + 0.32 * field[less] + 0.20 * field
    border = np.minimum(np.minimum(uu, W - uu), np.minimum(vv, H - vv))      # nothing is left at the very limit of the sheet
    field = np.maximum(field, (0.010 - border) * 30)
    field = np.where(guard < 0.6, np.minimum(field, -1.6), field)
    return ndimage.gaussian_filter(field, 0.9), big, less


def sheet(rng, stone, px):
    """The plaster as a mesh: points (u, v, how far behind the face of the wall painting), triangles, and the loops of its rims."""
    keep = ~stone
    lab, n = ndimage.label(keep)
    keep = lab == 1 + int(np.argmax(ndimage.sum(keep, lab, range(1, n + 1))))      # one piece: islands of plaster would hang in the air
    holes, n = ndimage.label(~keep)
    sizes = ndimage.sum(~keep, holes, range(1, n + 1))
    for i in np.flatnonzero(sizes < (0.07 * px) ** 2):
        keep |= holes == i + 1
    h, w = keep.shape
    dist = ndimage.distance_transform_edt(keep)
    rim = keep & (dist <= 1.0)

    def thin(mask, gap, seed_first=None):
        ys, xs = np.nonzero(mask)
        order = rng.permutation(len(xs))
        pts, grid, cell = [], {}, gap
        for x, y in (seed_first or []):
            grid.setdefault((int(x // cell), int(y // cell)), []).append((x, y))
        for i in order:
            x, y = float(xs[i]), float(ys[i])
            a, b = int(x // cell), int(y // cell)
            if all((x - q[0]) ** 2 + (y - q[1]) ** 2 >= gap * gap for da in (-1, 0, 1) for db in (-1, 0, 1) for q in grid.get((a + da, b + db), ())):
                grid.setdefault((a, b), []).append((x, y))
                pts.append((x, y))
        return pts
    outer = thin(rim, 0.026 * px)
    slope = 0.055 * px
    ring = thin(keep & (np.abs(dist - slope) < 1.5), 0.036 * px, outer)
    inner = thin(keep & (dist > slope * 2.0), 0.42 * px, outer + ring)
    pts = np.array(outer + ring + inner)
    kind = np.array([0] * len(outer) + [1] * len(ring) + [2] * len(inner))
    d = np.array([dist[int(y), int(x)] for x, y in pts])
    depth = noise(rng, h, w, 120, 3)
    z = np.zeros(len(pts))
    for i in np.flatnonzero(kind == 0):
        x, y = pts[i]
        z[i] = -np.clip(0.034 + 0.020 * depth[int(y), int(x)], 0.016, 0.060)
    tri = spatial.Delaunay(pts).simplices
    good = []
    for t in tri:
        p = pts[t]
        inside = all(keep[int(np.clip(q[1], 0, h - 1)), int(np.clip(q[0], 0, w - 1))] for q in (p.mean(0), (p[0] + p[1]) / 2 * 0.98 + p[2] * 0.02, (p[1] + p[2]) / 2 * 0.98 + p[0] * 0.02, (p[2] + p[0]) / 2 * 0.98 + p[1] * 0.02))
        area = (p[1][0] - p[0][0]) * (p[2][1] - p[0][1]) - (p[1][1] - p[0][1]) * (p[2][0] - p[0][0])
        if inside and abs(area) > 2.0:
            good.append(t if area < 0 else t[::-1])      # counter-clockwise with v up
    good = np.array(good)
    m = np.stack([pts[:, 0] / px, (h - pts[:, 1]) / px, z], 1)
    # a rim either leans clearly back to the stones or is not thinned at all: what looks straight at the graveyard lies in one plane,
    # on which the arrows stand (dance_of_death.gd)
    for _ in range(40):
        a, b, c = (m[good[:, i]] for i in range(3))
        n = np.cross(b - a, c - a)
        n /= np.linalg.norm(n, axis=1, keepdims=True)
        corner = np.zeros((len(m), 3))
        for i in range(3):
            np.add.at(corner, good[:, i], n)
        flat = (corner[:, 2] > 0.98 * np.linalg.norm(corner, axis=1)) & (m[:, 2] < 0)
        if not flat.any():
            break
        m[flat, 2] = 0.0
    edges = {}
    for t in good:
        for a, b in ((t[0], t[1]), (t[1], t[2]), (t[2], t[0])):
            edges[(int(a), int(b))] = edges.get((int(a), int(b)), 0) + 1
    border = {}
    for a, b in edges:
        if (b, a) not in edges:
            border.setdefault(a, []).append(b)
    loops = []
    while border:
        a = next(iter(border))
        loop, cur = [a], border[a].pop()
        while cur != a:
            loop.append(cur)
            nxt = border[cur].pop()
            if not border[cur]:
                del border[cur]
            cur = nxt
        if not border[a]:
            del border[a]
        loops.append(loop)
    loops.sort(key=len, reverse=True)
    used = np.unique(good)
    back = np.full(len(pts), -1)
    back[used] = np.arange(len(used))
    return m[used], back[good], [back[np.array(l)].tolist() for l in loops]


def finish(sheets, marks, faces, out, size, width, height, seed, preview=None):
    w, h = size
    px = w / width
    rng = np.random.default_rng(seed)
    k = sheets[0][0].shape[0] // h
    small = lambda a: a.reshape(h, k, w, k).mean(axis=(1, 3))
    tone, cover, ink, inked = [], [], [], []
    for wash, line in sheets:      # the ground, the living, the dead; colours are weighed by how much there is of them
        for s, v, a in ((wash, tone, cover), (line, ink, inked)):
            al = s[..., 3] / 255.0
            m = small(al)
            v.append(small(s[..., :3].mean(axis=2) * al) / np.maximum(m, 1e-4))
            a.append(m)
    sheets.clear()
    vv, uu = np.meshgrid((h - 0.5 - np.arange(h, dtype=np.float32)) / px, (np.arange(w, dtype=np.float32) + 0.5) / px, indexing="ij")
    frayed = 0.055 * noise(rng, h, w, 40, 4, 0.6)
    guard = np.ones((h, w), np.float32)      # 0 on faces and breasts: enough of them is left to know everyone
    for m in marks:
        for y, r in ((m["v_m"], 0.14), (0.41 + m["height_m"] * 0.88, 0.17)):
            guard = np.minimum(guard, smooth(r * 0.7, r * 1.5, np.hypot(uu - m["u_m"], vv - y) + frayed))

    # ---- the wall before the painter came: smoothed by hand, grey and yellowish by turns
    cloud, fine = noise(rng, h, w, 420, 5), noise(rng, h, w, 7, 3)
    trowel = noise(rng, h, w, 70, 3, stretch=(0.6, 2.6))
    plaster = PLASTER + 13 * cloud + 5 * fine + 7 * trowel
    # ---- the painting, laid down in strokes
    stages = [tone[0]]
    for i in (1, 2):
        stages.append(stages[-1] * (1 - cover[i]) + tone[i] * cover[i])
    drawn = np.clip(ndimage.gaussian_filter(np.maximum(cover[1], cover[2]), 1.5) + (vv < 0.33) + (vv > 1.875), 0, 1)
    way = flow(rng, stages[2], drawn)
    hair = hairs(rng, way) * (0.25 + 0.75 * drawn)
    painted = [0.84 * dabs(np.random.default_rng(seed + 20 + i), p, way, drawn) + 0.16 * p for i, p in enumerate(stages)]
    cover[0] = 1 - 0.62 * np.maximum(cover[1], cover[2])      # the field was laid round the figures, not under them: where one has gone its pale ghost stands
    # what holds and what lets go, 0 to 1: sand in the lime, the hairs of the brush, clouds of both
    sand = noise(rng, h, w, 3.2, 2)
    grain = 0.5 + 0.5 * np.clip(0.50 * noise(rng, h, w, 5, 2) + 0.55 * noise(rng, h, w, 20, 4, 0.6) + 0.18 * hair + 0.25 * sand, -1, 1)

    # ---- what is left of it
    damp_line = 0.40 + 0.16 * noise(rng, 1, w, 420, 4, 0.6)[0] + 0.03 * noise(rng, 1, w, 30, 2)[0]
    damp_line = damp_line[None, :]
    low = smooth(0.10, -0.30, vv - damp_line)                 # 1 where the ground's water stood in the wall
    dark_water, lime_water = running_water(rng, h, w, px, 0), running_water(rng, h, w, px, 1)
    worn = noise(rng, h, w, 260, 5, 0.6)
    eaves = smooth(0.42, 0.0, height - vv + 0.10 * worn)
    left = 0.88 - 0.38 * smooth(-0.2, 0.9, worn) - 0.62 * low * (0.75 + 0.5 * worn) - 0.34 * eaves - 0.50 * dark_water - 0.35 * lime_water
    for u, v, ru, rv, much in WASHED:
        left -= much * smooth(1.2, 0.2, np.hypot((uu - u) / ru, (vv - v) / rv) + 0.45 * worn)
    left += 0.12 * (1 - guard)
    left -= 0.36 * smooth(-0.15, 0.8, noise(rng, h, w, 150, 4, 0.6)) * smooth(0.36, 0.30, vv) * smooth(0.10, 0.15, vv)      # the verses, in the damp
    rubbed = smooth(0.10, 0.85, noise(rng, h, w, 62, 4, 0.6))
    pale = [np.zeros((h, w), np.float32)]
    for spots in (PALE_FOLK, PALE_DEAD):
        p = np.zeros((h, w), np.float32)
        for u, v, ru, rv, much in spots:
            d = np.hypot((uu - u) / ru, (vv - v) / rv)
            p = np.maximum(p, much * smooth(1.30, 0.45, d + 0.50 * noise(rng, h, w, 60, 3)))
        pale.append(p)
    flaky = noise(rng, h, w, 74, 6, 0.66) + 0.45 * worn + 0.35 * low + 0.35 * eaves      # dry paint comes off in scales with sharp edges
    value = plaster.copy()
    thin = [0.80, 0.84, 0.92]
    for i in range(3):
        keep = left - 0.95 * pale[i] - (0.34 if i == 2 else 0.16) * rubbed * (0.35 + 0.65 * guard)
        hold = smooth(-0.14, 0.20, keep - grain * 0.60 + 0.08)
        body = np.clip(thin[i] + 0.07 * hair + 0.16 * worn - 0.10 * sand, 0.15, 0.97) * hold * (0.60 + 0.40 * smooth(0.0, 0.5, keep))
        layer = painted[i]
        if i < 2:                                              # the dark field and the dark clothes were laid on when the wall was dry
            scale = smooth(0.0, 0.07, flaky - (0.42 if i == 0 else 0.62)) * (1.0 if i == 0 else smooth(120, 70, tone[1]))
            layer = painted[i] * (1 - 0.75 * scale) + (134 + 9 * cloud + 6 * fine) * 0.75 * scale
        a = cover[i] * body
        value = value * (1 - a) + layer * a
        # the drawing outlasts the colour; where the colour is gone it is the grey under-drawing one sees
        last = smooth(-0.40, 0.25, left - 0.25 * pale[i] - grain * 0.75 + 0.22)
        g = inked[i] * last * np.clip(0.72 + 0.20 * hair - 0.10 * sand, 0.05, 0.92)
        shade = ink[i] + 14 + (108 - ink[i]) * (1 - hold) * 0.8
        value = value * (1 - g) + shade * g

    # ---- the seams of the day's work: each day's plaster is laid against the last and dries to its own grey
    seam = np.zeros((h, w), np.float32)
    for u, step in ((2.28, 1.05), (4.62, 0.94), (6.32, 1.04), (8.10, 0.95)):
        x = u + 0.16 * noise(rng, h, 1, 260, 3)[:, :1] + 0.03 * noise(rng, h, 1, 40, 2)[:, :1]
        seam = np.maximum(seam, np.exp(-((uu - x) * px / 1.6) ** 2))
        value *= 1 + (step - 1) * smooth(-0.004, 0.004, uu - x) * smooth(1.9, 1.2, uu - x)
    # ---- water and dirt
    curtain = smooth(0.0, 0.9, noise(rng, 1, w, 130, 4, 0.6)[0] + 0.25)[None, :] * smooth(1.6, 0.1, (height - vv) + 0.5 * noise(rng, h, w, 260, 3, stretch=(2.0, 0.5)) + 0.6 * noise(rng, 1, w, 90, 3)[0][None, :])
    value *= 1 - 0.42 * curtain * (0.8 + 0.4 * noise(rng, h, w, 14, 3, stretch=(6.0, 0.6)))
    value *= 1 - 0.66 * np.clip(dark_water * (0.85 + 0.45 * worn), 0, 1)
    value += (192 - value) * np.clip(lime_water * 1.1, 0, 1) * (0.6 + 0.4 * grain)
    veil = 0.13 + smooth(-0.1, 0.9, noise(rng, h, w, 330, 4)) * 0.44 + 0.18 * low      # lime come through the paint like a mist
    value += (136 + 10 * fine + 8 * cloud - value) * veil * (1 - 0.25 * cover[2]) * (0.5 + 0.7 * grain) * (0.50 + 0.50 * guard)
    tide = np.exp(-((vv - damp_line - 0.02) / 0.022) ** 2) * smooth(-0.5, 0.4, worn)
    value *= 1 - 0.20 * tide
    salt = smooth(0.45, 1.0, noise(rng, h, w, 34, 4, 0.6) + 0.5 * smooth(0.16, 0.02, np.abs(vv - damp_line + 0.10)))
    value += (192 - value) * 0.45 * salt * low
    soot = smooth(0.34, 0.0, height - vv + 0.16 * noise(rng, h, w, 240, 4) - 0.02)
    green = smooth(0.30, 0.0, vv + 0.14 * noise(rng, h, w, 200, 4)) * smooth(-0.4, 0.5, noise(rng, h, w, 50, 4, 0.6))
    value *= (1 - 0.46 * soot) * (1 - 0.40 * green)
    value *= 1 + 0.17 * cloud + 0.08 * noise(rng, h, w, 150, 4, 0.6)
    lumps = noise(rng, h, w, 11, 3, 0.6)                                       # the lime is never smooth: dirt sits in its hollows, its crests are rubbed
    value *= 1 + 0.075 * lumps + 0.045 * sand
    bugs = smooth(0.98, 1.22, noise(rng, h, w, 6, 2) + 0.25 * worn)            # specks of mould and flies
    value *= 1 - 0.34 * bugs

    # ---- what people did, and the cracks
    scratch = scratches(rng, h, w, px, faces) * smooth(0.05, 0.4, grain + 0.25)
    value += (PLASTER + 4 - value) * 0.66 * scratch
    crack = crack_lines(rng, h, w, px)
    value *= 1 - 0.55 * crack

    # ---- what fell: paint and skin first, then the smooth coat down to the rough one, then all of it
    field, big, less = fallen(rng, h, w, uu, vv, guard)
    apart = noise(rng, h, w, 150, 4, 0.6)
    chips = noise(rng, h, w, 60, 5, 0.62) + 0.55 * low + 0.30 * eaves + 0.6 * ndimage.gaussian_filter(crack, 7) + 0.15 * worn - 1.06
    chips = 0.6 * chips[less] + 0.4 * chips
    hacked = 1.0 - np.hypot((uu - faces["devil"][0]) / 0.060, (vv - faces["devil"][1]) / 0.042) + 1.1 * noise(rng, h, w, 20, 4, 0.66)      # the devil has no face any more
    ring = 0.25 + 1.5 * apart
    near = np.maximum(field + 0.6 * ring[big] + 0.4 * ring[less], chips * 5.0)      # the coarse mortar shows, broadly here, not at all there
    near = np.where(guard < 0.5, np.minimum(near, -0.6), near)
    also = 0.10 + 1.5 * noise(rng, h, w, 120, 5, 0.62)
    skin = np.maximum(np.minimum(near, field + 1.2) + also, (noise(rng, h, w, 15, 3) + 0.45 * low + 0.3 * eaves + 0.15 * worn - 1.08) * 4)      # bare smooth lime
    skin = np.maximum(np.where(guard < 0.35, np.minimum(skin, -0.2), skin), hacked * 0.6)
    bare, rough_coat, stone = smooth(0.0, 0.10, skin + 0.06 * sand), smooth(0.0, 0.05, near + 0.03 * sand), field > 0.0
    lime = (150 + 12 * cloud + 7 * fine + 9 * lumps - (52 - 24 * noise(rng, h, w, 14, 3)) * smooth(-0.3, 0.2, hacked)) * (1 - 0.35 * soot) * (1 - 0.5 * dark_water) * (1 - 0.25 * green)
    value = value * (1 - 0.80 * bare) + lime * 0.80 * bare
    mortar = MORTAR + 13 * noise(rng, h, w, 26, 4, 0.7) + 15 * sand + 9 * cloud
    mortar += 40 * smooth(0.85, 1.05, noise(rng, h, w, 7, 2)) - 30 * smooth(0.75, 1.05, noise(rng, h, w, 9, 2))      # pebbles, pits
    mortar *= 1 - 0.30 * smooth(-0.35, 0.0, field)                              # dirt lies where it thins out over the stones
    lit = ndimage.shift(rough_coat, (3, 2), order=1, mode="nearest")
    mortar *= 1 - 0.50 * np.clip(rough_coat - lit, 0, 1)                        # the upper rim of a hole throws a shadow into it
    value = value * (1 - rough_coat) + mortar * rough_coat
    value = np.where(stone, mortar * 0.72, value)
    value = np.clip(value, 14, 206)
    cold = (1 - np.clip(cover[1] + cover[2], 0, 1)) * smooth(150, 100, tone[0]) * (1 - bare) * (1 - rough_coat)      # soot and lime make a colder grey than lime alone
    tint = 1 + (WARM - 1) * np.clip(0.86 + 0.30 * cloud - 0.42 * cold - 0.25 * soot, 0.36, 1.05)[..., None]
    albedo = np.clip(value[..., None] * tint, 0, 255)
    Image.fromarray(albedo.round().astype(np.uint8)).save(os.path.join(out, "albedo.png"), optimize=True)

    # ---- height in metres, then the normals (y up in the picture, as Godot reads them)
    hm = 0.0026 * noise(rng, h, w, 260, 3) + 0.0011 * trowel + 0.00042 * lumps + 0.00016 * fine + 0.00005 * hair * (1 - bare)
    hm -= 0.0011 * ndimage.gaussian_filter(crack, 0.7) + 0.0005 * scratch + 0.0006 * seam - 0.0007 * np.clip(lime_water, 0, 1)
    hm -= 0.0007 * ndimage.gaussian_filter(bare, 0.8) + 0.0075 * ndimage.gaussian_filter(rough_coat, 1.0)
    hm += rough_coat * (0.0030 * noise(rng, h, w, 22, 3, 0.6) + 0.0009 * sand)
    hm += 0.0010 * smooth(0.3, 1.0, noise(rng, h, w, 24, 3)) * low              # blisters
    gy, gx = np.gradient(ndimage.gaussian_filter(hm, 0.6), 1.0 / px)
    n = np.stack([-gx, gy, np.ones_like(gx)], -1)
    n /= np.linalg.norm(n, axis=-1, keepdims=True)
    Image.fromarray(((n * 0.5 + 0.5) * 255).round().astype(np.uint8)).save(os.path.join(out, "normal.png"), optimize=True)
    rough = np.where(rough_coat > 0.5, 0.97, 0.91 + 0.04 * cloud + 0.02 * fine - 0.08 * np.clip(lime_water, 0, 1))
    half = Image.fromarray((np.clip(rough, 0.6, 1.0) * 255).round().astype(np.uint8)).resize((w // 2, h // 2), Image.BOX)
    half.save(os.path.join(out, "roughness.png"), optimize=True)

    # ---- the sheet
    pts, tris, loops = sheet(np.random.default_rng(seed + 9), stone, px)
    with open(os.path.join(out, "edge.json"), "w", encoding="utf-8", newline="\n") as fh:
        json.dump({"outline_m": [[round(float(x), 4), round(float(y), 4)] for x, y, _ in pts[loops[0]]], "points_m": [[round(float(q), 4) + 0.0 for q in p] for p in pts],
                   "corners": tris.ravel().tolist(), "rims": loops}, fh, separators=(",", ":"))
        fh.write("\n")

    linear = (value / 255.0) ** 2.2
    sound = (rough_coat < 0.1) & (field < -0.2)
    bones = (cover[2] > 0.95) & (tone[2] > 205) & (inked[2] < 0.05) & sound
    behind = (cover[1] + cover[2] + inked[1] + inked[2] < 0.02) & (vv > 0.56) & (vv < 1.80) & sound
    report = {
        "size": [w, h], "metres": [width, height], "pixels_per_metre": round(px, 1),
        "albedo_mean": round(float(value[~stone].mean()), 1), "bones_mean": round(float(value[bones].mean()), 1), "field_mean": round(float(value[behind].mean()), 1),
        "contrast_bones_to_field_linear": round(float(linear[bones].mean() / linear[behind].mean()), 2),
        "stone_share": round(float(stone.mean()), 4), "mortar_share": round(float((rough_coat > 0.5)[~stone].mean()), 4), "paint_lost_share": round(float((bare > 0.5)[~stone].mean()), 4),
        "outline_points": len(loops[0]), "holes": len(loops) - 1, "triangles": int(len(tris) + 2 * sum(len(l) for l in loops)),
        "max_chroma": int((albedo.max(axis=2) - albedo.min(axis=2)).max()), "figures": len(marks),
    }
    with open(os.path.join(out, "report.json"), "w", encoding="utf-8", newline="\n") as fh:
        json.dump(report, fh, indent=1)
        fh.write("\n")
    print(json.dumps(report))
    if preview:
        flat = np.where(stone[..., None], 34.0, albedo)
        Image.fromarray(flat.round().astype(np.uint8)).save(os.path.join(preview, "aged.png"))
