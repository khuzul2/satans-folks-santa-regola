#!/usr/bin/env python3
"""What lies on the floor of the woods, and which dead trees have come down (ForestFloor, FallenTrees in src/world/dressing).

    python tools/world/scatter_forest.py          writes content_src/world/out/forest_floor.json and assets/forged/world/woods_bare.png
    python tools/world/scatter_forest.py --check  writes nothing; fails if a file is out of date

woods_bare.png says where under the trees no grass grows (G, a metre to the pixel, the picture GrassField starts its mask from): round the
trunks and in patches of some metres between them. Roots lie at the foot of every tall, dead or old tree of vegetation.json, beds of leaves, moss and twigs where it is bare, thickest along the
road and the tracks; boughs under the firs, brushwood in clumps beside the way. Dead trees lean in the crowns of their neighbours, some of them over the
road, high enough for a cart; others lie on the ground, the earth still on their roots. The kinds are the meshes of
tools/forge/forest/floor.py. Run it again after scatter_vegetation or a change of the roads, and tools/world/bake_village.sh after that: the
fallen trees are solid.
"""
import json
import math
import random
import sys
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools/world"))
from scatter_litter import Ground  # noqa: E402

OUT = ROOT / "content_src/world/out/forest_floor.json"
BARE = ROOT / "assets/forged/world/woods_bare.png"
OPEN_FROST = 128      # A of a pixel, as AutumnGround.OPEN_FROST
HEIGHTS = "content_src/world/out/height.r32"
CELL = 16.0           # as ForestFloor.FOREST_CELL_M
STEP = 1.7            # metres between two beds tried
SHAPES = {"bed": "abcd", "boughs": "abc", "thicket": "abc", "roots": "abc", "rootsold": "ab"}
TRUNK = {"roots": 0.30, "rootsold": 1.0}          # as floor.py: the trunk its roots are made for
# Radius of a trunk a hand above the ground at scale 1, and how tall the tree is
TREES = {"pine-tall-1": (0.29, 16.0), "pine-tall-2": (0.39, 18.0), "pine-tall-3": (0.23, 13.0), "dead-tree-1": (0.21, 9.4), "dead-tree-2": (0.29, 11.0),
         "dead-tree-3": (0.26, 13.0), "dead-tree-4": (0.37, 10.1), "dead-tree-5": (0.33, 16.0),
         "gnarled-tree-1": (0.80, 17.0), "gnarled-tree-2": (0.94, 19.0), "gnarled-tree-3": (1.00, 17.0), "gnarled-tree-4": (0.92, 18.0), "gnarled-tree-5": (0.88, 17.0)}
SNAGS = ["dead-tree-1", "dead-tree-2", "dead-tree-3", "dead-tree-4", "dead-tree-5"]
STONE = 0.95          # radius of a boulder at scale 1
CART = 2.7            # metres a trunk over the road is above it
QUIET = 22.0          # no fallen tree or brushwood this close to a place people come to


class Woods(Ground):
    def __init__(self):
        super().__init__()
        self.height = np.fromfile(ROOT / HEIGHTS, "<f4").reshape(1025, 1025)
        edge = self.ctl[..., 0] * 8.0 - 3.0
        far = np.where(edge < 4.9, np.maximum(edge, 0.0), 1e3)                 # the picture knows the first 5 m, the rest is walked
        for _ in range(60):
            grown = far.copy()
            for shift, axis in ((1, 0), (-1, 0), (1, 1), (-1, 1)):
                grown = np.minimum(grown, np.roll(far, shift, axis) + 1.0)
            far = grown
        self.far = far
        self.trees = []
        self.stones = []          # boulders: x, z, radius
        data = json.loads((ROOT / "content_src/world/out/vegetation.json").read_text(encoding="utf-8"))
        for cell in data["cells"]:
            d = cell["d"]
            for i in range(0, len(d), 6):
                name = data["species"][int(d[i])]
                if name in TREES:
                    self.trees.append((d[i + 1], d[i + 3], name, d[i + 5]))
                elif name.startswith("rock-"):
                    self.stones.append((d[i + 1], d[i + 3], STONE * d[i + 5]))
        self.places = [(p["x"], p["z"]) for p in self.pois.values()]

    def y(self, x, z):
        i, j = min(max(x + 512.0, 0.0), 1023.99), min(max(z + 512.0, 0.0), 1023.99)
        a, b = int(i), int(j)
        u, v, h = i - a, j - b, self.height
        return float((h[b, a] * (1 - u) + h[b, a + 1] * u) * (1 - v) + (h[b + 1, a] * (1 - u) + h[b + 1, a + 1] * u) * v)

    def away(self, x, z):
        return float(self._at(self.far, x, z))

    def quiet(self, x, z):
        return min(math.hypot(x - p[0], z - p[1]) for p in self.places)


def lattice(seed, x, z):
    """Value noise, 0..1."""
    def at(i, j):
        return random.Random(seed * 7919 + i * 104729 + j * 1299709).random()
    i, j = math.floor(x), math.floor(z)
    u, v = x - i, z - j
    u, v = u * u * (3 - 2 * u), v * v * (3 - 2 * v)
    return (at(i, j) * (1 - u) + at(i + 1, j) * u) * (1 - v) + (at(i, j + 1) * (1 - u) + at(i + 1, j + 1) * u) * v


def smooth(size, cells, seed):
    """Value noise 0..1 over the whole map, `cells` across."""
    grid = np.random.default_rng(seed).random((cells + 3, cells + 3))
    at = np.arange(size) / size * cells
    i, f = at.astype(int), at % 1.0
    f = f * f * (3 - 2 * f)
    rows = grid[i] * (1 - f)[:, None] + grid[i + 1] * f[:, None]
    return rows[:, i] * (1 - f) + rows[:, i + 1] * f


def bare(woods):
    """0..1 for each square metre: how surely no grass grows there."""
    size = woods.ctl.shape[0]
    field = 0.6 * smooth(size, 150, 41) + 0.4 * smooth(size, 420, 42)
    field = np.clip((field - 0.40) / 0.16, 0.0, 1.0)
    for x, z, name, scale in woods.trees:
        reach = (1.0 + 2.2 * TREES[name][0] * scale) if not name.startswith("gnarled") else 3.0
        a, b = int(x + 512 - reach), int(z + 512 - reach)
        for j in range(b, b + int(2 * reach) + 2):
            for i in range(a, a + int(2 * reach) + 2):
                if 0 <= i < size and 0 <= j < size:
                    near = 1.0 - math.hypot(i + 0.5 - x - 512, j + 0.5 - z - 512) / reach
                    field[j, i] = max(field[j, i], min(near * 2.5, 1.0))
    forest = np.clip((woods.ctl[..., 3] - 0.45) / 0.3, 0.0, 1.0)
    edge = woods.ctl[..., 0] * 8.0 - 3.0
    return field * forest * np.clip((edge - 0.6) / 1.2, 0.0, 1.0)                  # the road keeps its green edge


def lie(woods, rng, clear):
    items, shapes = [], {}

    def lay(kind, x, z, scale, turn=None):
        shape = shapes.setdefault((kind, int(x // CELL), int(z // CELL)), rng.choice(SHAPES[kind]))
        items.append([kind + "_" + shape, round(x, 2), round(z, 2), rng.randrange(360) if turn is None else turn, round(scale, 2), 0])

    for x, z, name, scale in woods.trees:
        kind = "rootsold" if name.startswith("gnarled") else "roots"
        lay(kind, x, z, min(TREES[name][0] * scale / TRUNK[kind], 1.7))
        edge, _, forest = woods.road(x, z)
        if forest < 0.3 or name.startswith("gnarled"):
            continue
        if rng.random() < 0.30:
            r, a = rng.uniform(0.9, 2.6), rng.uniform(0, math.tau)
            bx, bz = x + r * math.cos(a), z + r * math.sin(a)
            if woods.road(bx, bz)[0] > 0.9:
                lay("boughs", bx, bz, rng.uniform(0.8, 1.25))
    n = int(1000 / STEP)
    for j in range(n):
        for i in range(n):
            x, z = -500 + (i + rng.random()) * STEP, -500 + (j + rng.random()) * STEP
            edge, _, forest = woods.road(x, z)
            if forest < 0.35 or edge < 0.25:
                continue
            away = woods.away(x, z)
            if away < 60.0 and clear[int(z + 512), int(x + 512)] > 0.4 and rng.random() < (0.85 if away < 14.0 else 0.85 - 0.62 * min((away - 14.0) / 26.0, 1.0)) * min(forest * 1.6, 1.0):
                lay("bed", x, z, rng.uniform(0.85, 1.2))
            clump = lattice(5, x / 9.0, z / 9.0)
            if edge > 1.5 and away < 45.0 and clump > 0.56 and rng.random() < 0.30 * min((clump - 0.56) / 0.16, 1.0) and woods.quiet(x, z) > 12.0:
                lay("thicket", x, z, rng.uniform(0.8, 1.35))
    return items


def fall(woods, rng):
    """[tree, x, z, degrees it points to, degrees above level, degrees about itself, scale]: foot, direction and slope of each dead tree that came down."""
    near = {}
    for t in woods.trees:
        near.setdefault((int(t[0] // 8), int(t[1] // 8)), []).append(t)

    def round_about(x, z, reach):
        k = int(reach // 8) + 1
        a, b = int(x // 8), int(z // 8)
        return [t for i in range(-k, k + 1) for j in range(-k, k + 1) for t in near.get((a + i, b + j), ())]

    def free(x, z, ux, uz, upto, wide, but=None, low=1e9):
        """No other trunk beside the first `upto` metres, no boulder beside the first `low`."""
        for q in woods.stones:
            s = (q[0] - x) * ux + (q[1] - z) * uz
            if -q[2] - 0.6 < s < min(upto, low) + q[2] and abs((q[0] - x) * uz - (q[1] - z) * ux) < wide + q[2]:
                return False
        for t in round_about(x + ux * upto / 2, z + uz * upto / 2, upto / 2 + 2):
            if t is but:
                continue
            s = (t[0] - x) * ux + (t[1] - z) * uz
            if -1.0 < s < upto and abs((t[0] - x) * uz - (t[1] - z) * ux) < wide + TREES[t[2]][0] * t[3]:
                return False
        return True

    found = {"over": [], "lean": [], "down": []}
    hosts = [t for t in woods.trees if not t[2].startswith("dead") and woods.away(t[0], t[1]) < 32.0 and woods.quiet(t[0], t[1]) > QUIET]
    rng.shuffle(hosts)

    def lean(host, spread, tries, across):
        """A dead tree that caught in the host's crown: its foot `spread` metres off, clear of every other trunk; at least `across`
        metres of it over a road, high enough for a cart, or none of it."""
        hx, hz, kind, size = host
        thick = TREES[kind][0] * size
        if thick < 0.18:
            return None
        for _ in range(tries):
            name = rng.choice(SNAGS if spread[1] < 12.0 else SNAGS[2:3] + SNAGS[4:])
            scale = rng.uniform(0.85, 1.15) * (1.0 if spread[1] < 12.0 else 1.2)
            r, tall = TREES[name][0] * scale, TREES[name][1] * scale
            a, d = rng.uniform(0, math.tau), rng.uniform(*spread)
            ux, uz = -math.cos(a), -math.sin(a)
            side = rng.choice([-1, 1]) * (thick * 0.8 + r * 0.7)
            x, z = hx - ux * d - uz * side, hz - uz * d + ux * side
            if woods.road(x, z)[0] < 2.2 or woods.quiet(x, z) < QUIET:
                continue
            foot = woods.y(x, z)
            touch = woods.y(hx, hz) + rng.uniform(3.2, 6.5) if spread[1] < 12.0 else woods.y(hx, hz) + rng.uniform(6.0, 12.5)
            slope = math.atan2(touch - foot, d)
            if not math.radians(17) < slope < math.radians(49) or tall * math.cos(slope) < d + 1.2 or not free(x, z, ux, uz, d, r + 0.05, host, 1.9 / math.tan(slope)):
                continue
            over, low = 0.0, 1e9
            for k in range(1, 67):
                s = tall * math.cos(slope) * k / 66
                px, pz = x + ux * s, z + uz * s
                gap = foot + s * math.tan(slope) - r - woods.y(px, pz)
                edge = woods.road(px, pz)[0]
                if edge < 0.3:
                    low = min(low, gap)
                    over += tall * math.cos(slope) / 66 if edge < 0.0 and s < d else 0.0
                elif gap < 0.2 and s > 1.5:
                    low = -1.0
            if low >= CART and (over >= across if across > 0.0 else over == 0.0):
                return [name, x, z, math.degrees(math.atan2(uz, ux)), math.degrees(slope), rng.uniform(0, 360), scale]
        return None

    for host in hosts:
        if woods.away(host[0], host[1]) < 9.0:
            got = lean(host, (8.0, 14.5), 900, 1.8)                       # it lies right across, not only its tip
            if got:
                found["over"].append(got)
    for host in hosts:
        if woods.road(host[0], host[1])[2] < 0.3:
            continue
        got = lean(host, (4.0, 11.0), 26, 0.0)
        if got:
            found["lean"].append(got)
    tries = 0
    while len(found["down"]) < 400 and tries < 60000:
        tries += 1
        t = rng.choice(hosts)
        x, z = t[0] + rng.uniform(-6, 6), t[1] + rng.uniform(-6, 6)
        name, scale, a = rng.choice(SNAGS), rng.uniform(0.8, 1.1), rng.uniform(0, math.tau)
        r, tall = TREES[name][0] * scale, TREES[name][1] * scale
        ux, uz = math.cos(a), math.sin(a)
        if any(woods.road(x + ux * s, z + uz * s)[0] < 1.4 for s in np.arange(-1.0, tall + 1.0, 1.0)) or woods.road(x, z)[2] < 0.4 or woods.quiet(x, z) < QUIET:
            continue
        at = [woods.y(x + ux * s, z + uz * s) for s in np.linspace(0, 0.8 * tall, 9)]
        line = np.linspace(at[0], at[-1], 9)
        if max(abs(np.array(at) - line)) > 0.30 or not free(x, z, ux, uz, tall * 0.9, r + 0.25):
            continue
        found["down"].append([name, x, z, math.degrees(a), math.degrees(math.atan2(at[-1] - at[0] + r * 0.4, 0.8 * tall)), rng.uniform(0, 360), scale])
    out = []

    def pick(kind, many, apart):
        for f in found[kind]:
            if many > 0 and all(math.hypot(f[1] - o[1], f[2] - o[2]) > (apart if o[7] == kind else 7.0) for o in out):
                out.append(f + [kind])
                many -= 1

    pick("over", 12, 46.0)
    pick("lean", 34, 17.0)
    pick("down", 40, 17.0)
    return [[f[0], round(f[1], 2), round(f[2], 2), round(f[3], 1), round(f[4], 1), round(f[5]), round(f[6], 2), f[7]] for f in out]


def main():
    woods, rng = Woods(), random.Random(1552)
    fallen = fall(woods, rng)
    clear = bare(woods)
    items = lie(woods, rng, clear)
    picture = np.zeros((*clear.shape, 4), np.uint8)
    picture[..., 1] = np.round(clear * 255)
    picture[..., 3] = OPEN_FROST
    names = sorted({it[0] for it in items})
    items.sort(key=lambda it: (it[2] // 16, it[1] // 16, it[0]))
    data = {"_comment": "Generated by tools/world/scatter_forest.py: items [kind, x, z, degrees, scale, 0]; fallen [tree, x, z, degrees it points to, above level, about itself, scale, how it lies]",
            "kinds": names, "fallen": fallen, "items": [[names.index(it[0])] + it[1:] for it in items]}
    text = json.dumps(data, separators=(",", ":")).replace("],[", "],\n[") + "\n"
    if "--check" in sys.argv:
        fresh = OUT.read_text(encoding="utf-8") == text and np.array_equal(np.asarray(Image.open(BARE)), picture)
        sys.exit(0 if fresh else "forest_floor.json or woods_bare.png is out of date: run tools/world/scatter_forest.py")
    OUT.write_text(text, encoding="utf-8", newline="\n")
    Image.fromarray(picture).save(BARE)
    count = {}
    for it in items:
        k = it[0].split("_")[0]
        count[k] = count.get(k, 0) + 1
    print(len(items), count, {k: sum(1 for f in fallen if f[7] == k) for k in ("over", "lean", "down")}, "%d kB" % (len(text) // 1024))


if __name__ == "__main__":
    main()
