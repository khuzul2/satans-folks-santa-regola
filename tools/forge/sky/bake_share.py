"""The village's share of the sky's light: per grid point and direction, what reaches it of an open field's light.

    nice python3 -I tools/forge/sky/bake_share.py <folder> [--rays=N]     (needs numpy, scipy, embreex; about 3 minutes)

Reads geometry.bin and ground.bin that village_geometry.tscn wrote into <folder>, and village.json beside this file.
Rays are cast under an overcast sky, twice: the second pass adds what surfaces throw back, read from the first.
Writes <folder>/share.bin (uint8; z slowest, then six direction slabs +x -x +y -y +z -z times the heights, then x fastest)
and <folder>/ground_grid.bin (float32, the ground's height at the grid's x and z).
"""
import argparse
import json
import os
import time
from multiprocessing import Pool

import numpy as np
from embreex import rtcore_scene
from embreex.mesh_construction import TriangleMesh
from scipy import ndimage

SETTINGS = os.path.join(os.path.dirname(os.path.abspath(__file__)), "village.json")
DIRECTIONS = np.array([(1, 0, 0), (-1, 0, 0), (0, 1, 0), (0, -1, 0), (0, 0, 1), (0, 0, -1)], float)
FIRST_PASS_RAYS = 12                 # the first pass only has to say what surfaces throw back
ROWS_PER_TASK = 4
LOWEST_M = 0.12                      # the lowest cells stand this far over the ground, not in it
GROUND_ALBEDO = 0.12
BUILT_ALBEDO = 0.18
FROM_BELOW = 0.12                    # what a ray that leaves the village downwards brings back
BURIED_MAX = 0.035                   # a point that gets no more than this from any side is inside a wall, a house or the ground
SPREAD_STEPS = 3
BURIED_FILL = np.array([.42, .42, 1, .12, .42, .42], np.float32)     # what is still buried counts as open


class Village:
    """The settings, the ground, the grid's points and the ray scene, loaded once in each process."""

    def __init__(self, folder, with_scene=True):
        """Reads village.json and ground.bin of the folder; with_scene also reads geometry.bin and builds the ray scene."""
        with open(SETTINGS, encoding="utf-8") as file:
            settings = json.load(file)
        self.box = tuple(float(v) for v in settings["box"])
        self.nx, self.ny, self.nz = settings["cells"]
        self.top = float(settings["top_m"])
        self.low = float(settings["low_m"])
        self.step = float(settings["ground_step_m"])
        self.wide = int(round(self.box[2] / self.step)) + 1        # ground samples in x and in z
        self.deep = int(round(self.box[3] / self.step)) + 1
        self.heights = np.fromfile(os.path.join(folder, "ground.bin"), np.float32).reshape(self.deep, self.wide)
        self.xs = self.box[0] + np.linspace(0, 1, self.nx) * self.box[2]
        self.zs = self.box[1] + np.linspace(0, 1, self.nz) * self.box[3]
        self.levels = self.low * ((1 + self.top / self.low) ** (np.arange(self.ny) / (self.ny - 1)) - 1)
        self.levels[0] = LOWEST_M
        if with_scene:
            self.scene, self.built = self._scene(os.path.join(folder, "geometry.bin"))

    def _scene(self, path):
        """The ray scene of the buildings' triangles with the ground's after them, and the number of the former."""
        built = np.fromfile(path, np.float32).reshape(-1, 3, 3)
        x = self.box[0] + np.arange(self.wide) * self.step
        z = self.box[1] + np.arange(self.deep) * self.step
        flat = np.stack(np.meshgrid(x, z), -1)
        points = np.stack([flat[..., 0], self.heights, flat[..., 1]], -1).astype(np.float32)
        a, b = points[:-1, :-1], points[:-1, 1:]
        c, d = points[1:, 1:], points[1:, :-1]
        ground = np.concatenate([np.stack([a, b, c], -2).reshape(-1, 3, 3), np.stack([a, c, d], -2).reshape(-1, 3, 3)])
        scene = rtcore_scene.EmbreeScene()
        TriangleMesh(scene, np.concatenate([built, ground]))
        return scene, len(built)

    def ground(self, x, z):
        """The ground's height at world x and z, between the samples."""
        fx = np.clip((x - self.box[0]) / self.step, 0, self.wide - 1.001)
        fz = np.clip((z - self.box[1]) / self.step, 0, self.deep - 1.001)
        i = fx.astype(int)
        j = fz.astype(int)
        a = fx - i
        b = fz - j
        h = self.heights
        return (h[j, i] * (1 - a) + h[j, i + 1] * a) * (1 - b) + (h[j + 1, i] * (1 - a) + h[j + 1, i + 1] * a) * b

    def look(self, earlier, points, normals):
        """The light that an earlier pass's grid holds for points on surfaces with these normals."""
        x = np.clip((points[:, 0] + normals[:, 0] * .5 - self.box[0]) / self.box[2] * (self.nx - 1) + .5, 0, self.nx - 1).astype(int)
        z = np.clip((points[:, 2] + normals[:, 2] * .5 - self.box[1]) / self.box[3] * (self.nz - 1) + .5, 0, self.nz - 1).astype(int)
        h = np.maximum(points[:, 1] + normals[:, 1] * .5 - self.ground(points[:, 0], points[:, 2]), 0)
        level = np.log(1 + h / self.low) / np.log(1 + self.top / self.low) * (self.ny - 1)
        y = np.clip(level + .5, 0, self.ny - 1).astype(int)
        weights = normals * normals
        light = 0
        for axis in range(3):
            light = light + weights[:, axis] * earlier[z, (normals[:, axis] < 0) * 1 + 2 * axis, y, x]
        return light

    def row(self, iz, count, earlier):
        """One row of the grid along x: the light by direction, height and x, from `count` rays each."""
        x = np.repeat(self.xs[None], self.ny, 0)
        y = self.ground(self.xs, np.full(self.nx, self.zs[iz]))[None] + self.levels[:, None]
        points = np.stack([x, y, np.full_like(x, self.zs[iz])], -1).reshape(-1, 3)
        out = np.zeros((6, self.ny * self.nx))
        for k, direction in enumerate(DIRECTIONS):
            rays = cosine_rays(count, k) @ frame(direction)
            origins = np.repeat(points, count, 0).astype(np.float32)
            towards = np.tile(rays, (len(points), 1)).astype(np.float32)
            out[k] = self.light(origins, towards, earlier).reshape(-1, count).mean(1)
        return out.reshape(6, self.ny, self.nx)

    def light(self, origins, towards, earlier):
        """What each ray brings: the overcast sky, the little from below, or (second pass) what the surface hit throws back."""
        hit = self.scene.run(origins, towards, query='INTERSECT', output=1)
        miss = hit['primID'] < 0
        overcast = (1 + 2 * np.maximum(towards[:, 1], 0)) / 3 / (7 / 9)       # brightest overhead
        light = np.where(miss & (towards[:, 1] > 0), overcast, 0.)
        light = np.where(miss & (towards[:, 1] <= 0), FROM_BELOW, light)
        if earlier is None:
            return light
        met = ~miss
        normals = hit['Ng'][met]
        normals = normals / np.maximum(np.linalg.norm(normals, axis=1, keepdims=True), 1e-9)
        normals = np.where((normals * towards[met]).sum(1, keepdims=True) > 0, -normals, normals)     # the side the ray met
        at = origins[met] + towards[met] * hit['tfar'][met][:, None]
        albedo = np.where(hit['primID'][met] >= self.built, GROUND_ALBEDO, BUILT_ALBEDO)
        light[met] = albedo * self.look(earlier, at, normals)
        return light


def cosine_rays(count, seed):
    """Directions round +y, spread by the cosine to it; the same for the same count and seed."""
    random = np.random.default_rng(seed)
    i = np.arange(count) + .5
    u = i / count
    turn = i * 2.399963 + random.random() * 6.28
    radius = np.sqrt(u)
    return np.stack([radius * np.cos(turn), np.sqrt(1 - u), radius * np.sin(turn)], -1)


def frame(direction):
    """A basis that turns the rays round +y towards `direction`."""
    u = np.roll(direction, 1)
    w = np.cross(direction, u)
    return np.stack([u, direction, w])


_village = None


def load_in_worker(folder):
    """Loads the village into a worker process of the pool."""
    global _village
    _village = Village(folder)


def bake_row(task):
    """A worker's task: (row, rays, earlier grid or None)."""
    return _village.row(*task)


def trace(folder, rays, depth):
    """Both passes over the whole grid: light by z, direction, height and x."""
    began = time.time()
    workers = max((os.cpu_count() or 1) - 1, 1)
    grid = None
    with Pool(workers, load_in_worker, (folder,)) as pool:
        for count in (FIRST_PASS_RAYS, rays):
            grid = np.stack(pool.map(bake_row, [(iz, count, grid) for iz in range(depth)], ROWS_PER_TASK))
            print("[SKY] pass of %d rays done after %d s" % (count, time.time() - began), flush=True)
    return grid


def clean(grid):
    """Gives points inside walls, houses and the ground the light of the open air beside them, then packs into bytes."""
    g = grid.astype(np.float16).astype(np.float32)      # half floats: all that the bytes can use
    buried = g.max(1) < BURIED_MAX
    for _ in range(SPREAD_STEPS):                       # or the outside of a wall would darken
        open_air = (~buried).astype(np.float32)
        kernel = np.ones((3, 3, 3), np.float32)
        near = ndimage.convolve(open_air, kernel, mode='nearest')
        sums = [ndimage.convolve(g[:, d] * open_air, kernel, mode='nearest') for d in range(6)]
        fill = np.stack(sums, 1) / np.maximum(near, 1)[:, None]
        filled = buried & (near > 0)
        g = np.where(filled[:, None], fill, g)
        buried = buried & ~filled
    g = np.where(buried[:, None], BURIED_FILL[None, :, None, None], g)
    print("[SKY] %.1f %% of the points stay buried" % (buried.mean() * 100))
    return (np.clip(g, 0, 1) * 255 + .5).astype(np.uint8)


def ground_grid(folder):
    """The ground's height at the grid's own x and z, float32."""
    village = Village(folder, with_scene=False)
    z = np.linspace(0, village.deep - 1, village.nz)
    x = np.linspace(0, village.wide - 1, village.nx)
    at = np.meshgrid(z, x, indexing='ij')
    return ndimage.map_coordinates(village.heights, at, order=1).astype(np.float32), village.nz


def main():
    """Bakes the folder's village and writes share.bin and ground_grid.bin into it."""
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("folder", help="where geometry.bin and ground.bin are")
    parser.add_argument("--rays", type=int, help="rays per point and direction (default: village.json)")
    options = parser.parse_args()
    rays = options.rays
    if rays is None:
        with open(SETTINGS, encoding="utf-8") as file:
            rays = json.load(file)["rays"]
    if rays < 1:
        parser.error("--rays needs at least 1")
    heights, depth = ground_grid(options.folder)
    heights.tofile(os.path.join(options.folder, "ground_grid.bin"))
    clean(trace(options.folder, rays, depth)).tofile(os.path.join(options.folder, "share.bin"))


if __name__ == "__main__":
    main()
