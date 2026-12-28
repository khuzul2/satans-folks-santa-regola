#!/usr/bin/env python3
"""Where the small things lie that people, carts and weather leave on the ground (src/world/dressing/ground_litter.gd draws them).

    python tools/world/scatter_litter.py          writes content_src/world/out/litter.json
    python tools/world/scatter_litter.py --check  writes nothing; fails if the file is out of date

Stones and gravel gather where the wheels push them, along the edges of roads and lanes; clods lie on the mud, twigs under the trees, straw
and scraps in the village: at the feet of the walls, by stalls, hen coops and carts. Read from ground_ctl.png (distance to the road's edge,
forest), so it follows the roads as drawn, from the houses in content_src/buildings and from dressing.json. The kinds are the meshes of
tools/forge/ground/litter.py. Run it again after author_dressing.py, author_village.gd or a change of the roads.
"""
import json
import math
import random
import sys
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools/forge/houses"))
import layout  # noqa: E402

OUT = ROOT / "content_src/world/out/litter.json"
MAPS = ROOT / "assets/forged/world"
KINDS = {"stones": "abc", "gravel": "ab", "clods": "ab", "straw": "abc", "twigs": "ab", "scraps": "a"}
STEP = 0.9            # metres between two places tried
VILLAGE = 105.0       # radius in which people live
SQUARE = 23.0         # the plaza's disc
CELL = 12.0           # as GroundLitter.CELL_M
GAP = 0.40            # two patches are never closer
# What gathers round the things of dressing.json: kind, how many, how far off
ROUND = {
    "straw_patch": ("straw", 3, 1.6), "straw_heap": ("straw", 4, 1.7), "hen_coop": ("straw", 3, 1.6), "shed_byre": ("straw", 6, 2.8), "shed_lean": ("straw", 3, 2.2),
    "cart_broken": ("straw", 3, 1.9), "straw_clump": ("straw", 2, 1.0), "hay-bale": ("straw", 3, 1.4), "woodshed": ("twigs", 4, 1.9), "firewood_stack": ("twigs", 3, 1.4),
    "firewood_stack_big": ("twigs", 4, 1.7), "log_pile": ("twigs", 3, 1.8), "branch_pile": ("twigs", 3, 1.5), "stump_1": ("twigs", 2, 0.9), "stump_2": ("twigs", 2, 0.9),
    "fallen_log_1": ("twigs", 2, 1.4), "fallen_log_2": ("twigs", 2, 1.4), "fallen_trunk_a": ("twigs", 4, 2.6), "fallen_trunk_b": ("twigs", 4, 2.6),
    "midden": ("scraps", 4, 1.7), "crockery_shards": ("scraps", 1, 0.6), "trough": ("clods", 4, 1.5), "dry_wall_broken": ("stones", 4, 1.5), "dry_wall_a": ("stones", 1, 1.1),
    "dry_wall_b": ("stones", 1, 1.1), "rubble": ("stones", 3, 1.2), "garden_bed": ("clods", 2, 1.2),
}
INDOOR = 1
LIKE_FOOTPRINT = ("poi_inn", "poi_gate")      # these have no scene in content_src/buildings: their outline comes from footprints.json
DOORSTEP = 1.0        # no stones this close to a door


def turned(x, z, yaw):
    """A place in a building's own metres, turned as Godot turns it."""
    return x * math.cos(yaw) + z * math.sin(yaw), -x * math.sin(yaw) + z * math.cos(yaw)


class Ground:
    def __init__(self):
        self.ctl = np.asarray(Image.open(MAPS / "ground_ctl.png"), np.float32) / 255.0
        self.rects, self.doors = [], []
        self.pois = {p["id"]: p for p in json.loads((ROOT / "content_src/world/pois.json").read_text(encoding="utf-8"))["pois"]}
        for path in sorted((ROOT / "content_src/buildings").glob("poi_*.tscn")):
            p = self.pois.get(path.stem)
            if p is None or path.stem == "poi_square":
                continue
            house, yaw = layout.read(path, path.stem), math.radians(p.get("yaw") or 0.0)
            cx, cz, sx, sz, _ = house.plinth
            x, z = turned(cx, cz, yaw)
            self.rects.append((p["x"] + x, p["z"] + z, 0.5 * sx, 0.5 * sz, yaw))
            for wall in house.walls:
                for o in wall.openings:
                    if o.door and o.storey == 0:
                        at = wall.origin + wall.along * o.u + wall.out * 0.6
                        x, z = turned(at[0], at[2], yaw)
                        self.doors.append((p["x"] + x, p["z"] + z))
        for r in json.loads((ROOT / "content_src/world/out/footprints.json").read_text(encoding="utf-8"))["rects"]:
            if r["poi"] in LIKE_FOOTPRINT:
                self.rects.append((r["x"], r["z"], r["hx"], r["hz"], math.radians(r["yaw"])))

    @staticmethod
    def _at(img, x, z):
        u, v = min(max(x + 511.5, 0.0), 1022.99), min(max(z + 511.5, 0.0), 1022.99)
        i, j = int(u), int(v)
        a, b = u - i, v - j
        return (img[j, i] * (1 - a) + img[j, i + 1] * a) * (1 - b) + (img[j + 1, i] * (1 - a) + img[j + 1, i + 1] * a) * b

    def road(self, x, z):
        """Metres to the nearest road's edge (below 0 on the road), half its width, forest 0..1."""
        c = self._at(self.ctl, x, z)
        return float(c[0]) * 8.0 - 3.0, float(c[1]) * 4.0, float(c[3])

    def wall(self, x, z):
        """Metres to the nearest building, below 0 inside."""
        best = 1e9
        for cx, cz, hx, hz, yaw in self.rects:
            dx, dz = x - cx, z - cz
            lx = abs(dx * math.cos(yaw) - dz * math.sin(yaw)) - hx
            lz = abs(dx * math.sin(yaw) + dz * math.cos(yaw)) - hz
            best = min(best, math.hypot(max(lx, 0), max(lz, 0)) + min(max(lx, lz), 0))
        return best


def scatter():
    ground, rng = Ground(), random.Random(1552)
    items, near, shapes = [], {}, {}

    def lay(kind, x, z, scale=1.0, tight=GAP):
        if ground.wall(x, z) < 0.12 or (kind == "stones" and any(math.hypot(x - q[0], z - q[1]) < DOORSTEP for q in ground.doors)):
            return False
        cell = (int(x // 1), int(z // 1))
        for i in range(-1, 2):
            for j in range(-1, 2):
                for q in near.get((cell[0] + i, cell[1] + j), ()):
                    if math.hypot(q[0] - x, q[1] - z) < tight:
                        return False
        near.setdefault(cell, []).append((x, z))
        dry = 0.0 if math.hypot(x, z) < SQUARE - 2.0 else min(max((ground.road(x, z)[0] + 0.5) / 0.7, 0.0), 1.0)
        # one shape of each kind in a cell of the game's (GroundLitter.CELL_M): every shape more is one more draw call
        shape = shapes.setdefault((kind, int(x // CELL), int(z // CELL)), rng.choice(KINDS[kind]))
        items.append([kind + "_" + shape, round(x, 2), round(z, 2), rng.randrange(360), round(scale * rng.uniform(0.82, 1.22), 2), round(dry, 1)])
        return True

    def draw(shares):
        k = rng.random() * sum(shares.values())
        for name, s in shares.items():
            k -= s
            if k <= 0:
                return name
        return next(iter(shares))

    # at the feet of the walls
    for cx, cz, hx, hz, yaw in ground.rects:
        long = 4 * (hx + hz)
        for i in range(int(long / 0.75)):
            s, out = i * 0.75 + rng.uniform(-0.3, 0.3), 0.18 + 0.8 * rng.random() ** 1.6
            if rng.random() > 0.75:
                continue
            s %= long
            for wide, a, b, sx, sz in ((2 * hx, 1, 0, -hx, -hz - out), (2 * hz, 0, 1, hx + out, -hz), (2 * hx, -1, 0, hx, hz + out), (2 * hz, 0, -1, -hx - out, hz)):
                if s < wide:
                    lx, lz = sx + a * s, sz + b * s
                    break
                s -= wide
            x, z = turned(lx, lz, yaw)
            x, z = cx + x, cz + z
            lay(draw({"stones": 0.24, "straw": 0.30, "gravel": 0.14, "clods": 0.12, "scraps": 0.10, "twigs": 0.10}), x, z)
    for x, z in ground.doors:
        for kind in ("straw", "straw", "gravel"):
            lay(kind, x + rng.uniform(-0.8, 0.8), z + rng.uniform(-0.8, 0.8))
    # round the things that stand about
    dressing = json.loads((ROOT / "content_src/world/out/dressing.json").read_text(encoding="utf-8"))
    names = [m["path"].split("/")[-1].split(".")[0].replace("_unrigged", "") for m in dressing["meshes"]]
    for group in dressing["groups"]:
        p = ground.pois.get(group["poi"], {})
        yaw = math.radians(p.get("yaw") or 0.0)
        for it in group["items"]:
            rule = next((r for n, r in ROUND.items() if names[it[0]] == n or names[it[0]].endswith("_" + n)), None)
            if rule is None or int(it[6]) & INDOOR:
                continue
            bx, bz = turned(it[1], it[2], yaw)
            bx, bz = bx + p.get("x", 0.0), bz + p.get("z", 0.0)
            for _ in range(rule[1]):
                r, a = rule[2] * rng.uniform(0.45, 1.0), rng.uniform(0, math.tau)
                lay(rule[0], bx + r * math.cos(a), bz + r * math.sin(a))
    # roads, lanes and the square
    n = int(1000 / STEP)
    for j in range(n):
        for i in range(n):
            x, z = -500 + (i + rng.random()) * STEP, -500 + (j + rng.random()) * STEP
            edge, half, forest = ground.road(x, z)
            lived = math.hypot(x, z) < VILLAGE
            if math.hypot(x, z) < SQUARE + 1.0:
                rim = max(0.0, 1.0 - (SQUARE - math.hypot(x, z)) / 7.0)
                if rng.random() < 0.27 + 0.22 * rim:
                    lay(draw({"gravel": 0.27, "straw": 0.40, "clods": 0.28, "scraps": 0.05}), x, z, 0.9)
                continue
            if edge > 1.6:
                continue
            verge = math.exp(-((edge - 0.15) / 0.42) ** 2)
            on = 1.0 if edge < -0.35 else 0.0
            if rng.random() < 0.85 * verge:
                lay(draw({"stones": 0.34, "gravel": 0.26, "clods": 0.12, "twigs": 0.06 + 0.40 * forest, "straw": 0.16 if lived else 0.0, "scraps": 0.03 if lived else 0.0}), x, z)
            elif on and rng.random() < 0.28:
                lay(draw({"clods": 0.46, "gravel": 0.32, "twigs": 0.05 + 0.2 * forest, "straw": 0.2 if lived else 0.02}), x, z, 0.85)
    names_out = sorted({it[0] for it in items})
    items.sort(key=lambda it: (it[2] // 16, it[1] // 16, it[0]))
    return {"_comment": "Generated by tools/world/scatter_litter.py: [kind, x, z, degrees, scale, how dry the ground is]", "kinds": names_out, "items": [[names_out.index(it[0])] + it[1:] for it in items]}


def main():
    data = scatter()
    text = json.dumps(data, separators=(",", ":")).replace('],[', '],\n[') + "\n"
    if "--check" in sys.argv:
        sys.exit(0 if OUT.read_text(encoding="utf-8") == text else "litter.json is out of date: run tools/world/scatter_litter.py")
    OUT.write_text(text, encoding="utf-8", newline="\n")
    count = {}
    for it in data["items"]:
        k = data["kinds"][it[0]].split("_")[0]
        count[k] = count.get(k, 0) + 1
    print(len(data["items"]), count, "%d kB" % (len(text) // 1024))


if __name__ == "__main__":
    main()
