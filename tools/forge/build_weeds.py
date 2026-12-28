#!/usr/bin/env python3
"""The weeds of the forest floor and the village edges (P3-155) from real leaves: Poly Haven's weed_plant_02 (a dock) and shrub_03, both CC0.

    python -I tools/forge/build_weeds.py <folder with weed_plant_02/ and shrub_03/, each with diff.jpg and alpha.png at 1K>

Writes assets/forged/textures/tex_weeds/albedo.webp (single leaves, foot down, and two seed stalks) and assets/forged/nature/<id>.glb:
  weed-burdock  a low wide rosette      weed-dock   narrower leaves round two seed stalks
  weed-balm     stems with pairs of heart-shaped leaves, a few of them yellow      weed-stalks   what stands of a flower in autumn
GrassField puts them in place of the kit's plants. The sources are not in the repository. numpy, scipy and PIL; deterministic.
Vertex colour for shaders/weed.gdshader: red the tone of the leaf, green its own number, blue how far out it is.
"""
from __future__ import annotations

import math
import sys
from pathlib import Path

import numpy as np
from PIL import Image
from scipy import ndimage

sys.path.insert(0, str(Path(__file__).resolve().parent))
from bare_growth import unit  # noqa: E402
from build_firs import OUT, ROOT, Surface, write_glb  # noqa: E402

SIZE, PAD, SLOT = 1024, 6, "Weed"
RIM = 0.07                                       # room below a leaf's foot and above its tip, as a share of its length
UP = np.array([0.0, 1.0, 0.0])
# source, a point on the leaf, its foot, its tip (pixels at 1K), radius that cuts off the smeared stems, cell in the atlas (x, y, height)
LEAVES = {
    "dock_a": ("weed_plant_02", (690, 147), (258, 140), 14, 310), "dock_b": ("weed_plant_02", (673, 637), (150, 724), 14, 310),
    "dock_c": ("weed_plant_02", (911, 896), (352, 970), 14, 310), "dock_d": ("weed_plant_02", (896, 520), (911, 169), 18, 310),
    "dock_long": ("weed_plant_02", (668, 366), (273, 391), 9, 310), "dock_dry": ("weed_plant_02", (125, 150), (133, 589), 12, 310),
    "balm_a": ("shrub_03", (192, 655), (166, 320), 4, 190), "balm_b": ("shrub_03", (637, 955), (601, 622), 4, 190),
    "balm_c": ("shrub_03", (440, 352), (384, 128), 4, 190), "balm_dry": ("shrub_03", (169, 298), (146, 44), 4, 190),
    "balm_small": ("shrub_03", (543, 590), (537, 389), 4, 150), "balm_small_dry": ("shrub_03", (358, 784), (358, 641), 4, 150),
}
STALKS = {"stalk_dry": ((965, 981), (46, 968), 44), "stalk_seed": ((905, 893), (800, 290), 76)}    # shrub_03: foot, tip, half width


def cut(rgb: np.ndarray, mask: np.ndarray, foot: tuple, tip: tuple, half: float, high: int) -> np.ndarray:
    """The picture turned so that foot stands below and tip above, `high` pixels tall."""
    a, b = np.array(foot, float), np.array(tip, float)
    long = np.linalg.norm(b - a)
    along = (b - a) / long
    across = np.array([-along[1], along[0]])
    k = long * (1 + 2 * RIM) / high                                              # source pixels for each one here
    wide = int(math.ceil(2 * half / k))
    v, u = np.mgrid[0:high, 0:wide] + 0.5
    p = a[:, None, None] - along[:, None, None] * long * RIM + along[:, None, None] * (high - v) * k + across[:, None, None] * (u - wide / 2) * k
    q = [p[1], p[0]]
    soft = max(k * 0.5, 0.4)
    m = ndimage.gaussian_filter(mask.astype(np.float32), soft)
    w = np.maximum(m, 1e-3)
    col = [ndimage.map_coordinates(ndimage.gaussian_filter(rgb[..., c] * mask, soft) / w, q, order=1, mode="constant") for c in range(3)]
    return np.dstack(col + [np.clip(ndimage.map_coordinates(m, q, order=1) * 1.15, 0, 1)])


def pictures(folder: Path) -> tuple[np.ndarray, dict]:
    src = {}
    for name in ("weed_plant_02", "shrub_03"):
        rgb = np.asarray(Image.open(folder / name / "diff.jpg").convert("RGB"), np.float32) / 255
        a = np.asarray(Image.open(folder / name / "alpha.png").convert("L").resize(rgb.shape[1::-1], Image.LANCZOS))
        src[name] = (rgb, (a > 110) & (rgb.sum(-1) > 0.2))
    items = {}
    for name, (plant, foot, tip, cut_r, high) in LEAVES.items():
        rgb, whole = src[plant]
        lab, _ = ndimage.label(ndimage.binary_erosion(whole, iterations=cut_r))
        mid = (np.array(foot) * 0.45 + np.array(tip) * 0.55).astype(int)
        near = lab[mid[1] - 12:mid[1] + 13, mid[0] - 12:mid[0] + 13]
        own = ndimage.binary_dilation(lab == np.bincount(near[near > 0]).argmax(), iterations=cut_r + 3) & whole
        ys, xs = np.nonzero(own)
        d = np.stack([xs, ys], 1) - np.array(foot)
        way = (np.array(tip) - np.array(foot)) / np.linalg.norm(np.array(tip) - np.array(foot))
        half = np.percentile(np.abs(d @ np.array([-way[1], way[0]])), 99.9) + 4
        items[name] = cut(rgb, own, foot, tip, half, high)
    for name, (foot, tip, half) in STALKS.items():
        rgb, whole = src["shrub_03"]
        im = items[name] = cut(rgb, whole, foot, tip, half, 490)
        wide = im.shape[1]
        im[240:, np.abs(np.arange(wide) - im[300:440, :, 3].mean(0).argmax()) > 7, 3] = 0.0       # smears of the source beside the bare stem
    bare = items["stalk_seed"][300:440]
    rows = [r[r[:, 3] > 0.9] for r in bare]
    items["stem"] = np.stack([np.c_[np.stack([np.interp(np.linspace(0, len(r) - 1, 12), np.arange(len(r)), r[:, c]) for c in range(3)], 1), np.ones(12)] for r in rows if len(r) > 2])
    atlas, cells, x, y, row = np.zeros((SIZE, SIZE, 4)), {}, 0, 0, 0
    for name, im in sorted(items.items(), key=lambda i: (-i[1].shape[0], i[0])):
        h, w = im.shape[:2]
        if x + w > SIZE:
            x, y, row = 0, y + row + PAD, 0
        if y + h > SIZE:
            raise SystemExit("the leaves do not fit")
        atlas[y:y + h, x:x + w] = im
        cells[name] = (x, y, w, h)
        x, row = x + w + PAD, max(row, h)
    solid = atlas[..., 3] > 0.5
    away = ndimage.distance_transform_edt(~solid, return_distances=False, return_indices=True)
    atlas[..., :3] = np.where((atlas[..., 3] > 0.9)[..., None], atlas[..., :3], atlas[..., :3][tuple(away)])     # the rim's colour goes on outside: no pale edge in the small mips
    return atlas, cells


class Plant:
    def __init__(self, cells: dict) -> None:
        self.s, self.cells, self.n = Surface(), cells, 0

    def add(self, line: np.ndarray, side: np.ndarray, half: np.ndarray, cell: str, v0: float, v1: float, fold: float, tone: float) -> None:
        """A strip along `line`, three points wide and folded along its middle."""
        x, y, w, h = self.cells[cell]
        t = np.linspace(0, 1, len(line))
        way = unit(np.gradient(line, axis=0))
        nor = unit(np.cross(side, way))
        nor = nor * np.where(nor[:, 1:2] < 0, -1, 1)
        at = np.array([-1.0, 0.0, 1.0])
        pos = line[:, None] + side[:, None] * (at * half[:, None])[..., None] + nor[:, None] * (np.abs(at) * half[:, None] * fold)[..., None]
        uv = np.stack(np.broadcast_arrays(x + w * (at + 1) / 2, (y + h * (1 - (v0 + (v1 - v0) * t)))[:, None]), -1) / SIZE
        self.n += 1
        far = np.clip(np.linalg.norm(pos * np.array([1.0, 0.8, 1.0]), axis=-1) / 0.6, 0, 1)
        self.s.grid(pos, np.broadcast_to(unit(nor * 0.6 + UP * 0.7)[:, None], pos.shape), uv, np.stack(np.broadcast_arrays(tone * 0.8, (self.n * 0.377) % 1.0, far), -1))

    def leaf(self, foot: np.ndarray, turn: float, rise: float, droop: float, long: float, cell: str, wide: float = 1.0, stem: float = 0.0, bits: int = 4,
             fold: float = 0.22, tone: float = 1.0) -> None:
        """rise: the way it leaves the plant, droop: how far it bends down by its tip (radians)."""
        x, y, w, h = self.cells[cell]
        out = np.array([math.cos(turn), 0.0, math.sin(turn)])
        side = np.array([-out[2], 0.0, out[0]])
        whole = stem + long
        a = rise - droop * np.linspace(0, 1, 25) ** 1.3
        step = (out[None] * np.cos(a)[:, None] + UP[None] * np.sin(a)[:, None]) * whole / 24
        path = foot + np.r_[np.zeros((1, 3)), np.cumsum(step, 0)[:-1]]
        far = np.linspace(0, whole, 25)
        if stem > 0.0:
            p = np.stack([np.interp(np.linspace(0, stem + long * 0.07, 3), far, path[:, i]) for i in range(3)], 1)
            self.add(p, side, np.array([0.007, 0.006, 0.005]), "stem", 0.0, 1.0, 0.6, tone)
        p = np.stack([np.interp(np.linspace(stem, whole, bits + 1), far, path[:, i]) for i in range(3)], 1)
        self.add(p, side, np.full(bits + 1, long * w / h / 2 * wide), cell, 0.0, 1.0, fold, tone)

    def stalk(self, foot: np.ndarray, turn: float, lean: float, high: float, cell: str, wide: float = 1.0, tone: float = 1.0) -> None:
        x, y, w, h = self.cells[cell]
        out = np.array([math.cos(turn), 0.0, math.sin(turn)])
        t = np.linspace(0, 1, 4)[:, None]
        line = foot + UP * high * t + out * high * lean * t ** 2
        for side in (np.array([-out[2], 0.0, out[0]]), out):
            self.add(line, side, np.full(4, high * w / h / 2 * wide), cell, 0.0, 1.0, 0.0, tone)
        self.add(line[:3], side, np.array([0.005, 0.004, 0.003]) * high, "stem", 0.0, 1.0, 0.6, tone)      # its picture is too thin to hold from afar


def burdock(p: Plant, rng: np.random.Generator) -> None:
    kinds = ["dock_a", "dock_b", "dock_c", "dock_d", "dock_b"]
    for i in range(14):
        inner = i >= 9
        long = rng.uniform(0.26, 0.36) if inner else rng.uniform(0.34, 0.50)
        p.leaf(np.zeros(3), i * 2.4 + rng.uniform(-0.25, 0.25), rng.uniform(1.05, 1.3) if inner else rng.uniform(0.55, 0.95), rng.uniform(0.9, 1.5) if inner else rng.uniform(0.9, 1.35),
               long, "dock_dry" if i == 4 else kinds[i % 5], 1.25, rng.uniform(0.08, 0.20), 4, 0.25, rng.uniform(0.75, 1.15))


def dock(p: Plant, rng: np.random.Generator) -> None:
    kinds = ["dock_long", "dock_b", "dock_long", "dock_c", "dock_dry"]
    for i in range(11):
        p.leaf(np.zeros(3), i * 2.4 + rng.uniform(-0.3, 0.3), rng.uniform(0.8, 1.25), rng.uniform(0.8, 1.5), rng.uniform(0.24, 0.40), kinds[i % 5], 1.0, rng.uniform(0.05, 0.14), 4, 0.25, rng.uniform(0.75, 1.15))
    for i in range(2):
        p.stalk(np.array([0.02 - 0.05 * i, 0.0, 0.02 * i]), 1.0 + 2.6 * i, rng.uniform(0.08, 0.2), 0.88 - 0.2 * i, "stalk_dry", 1.0, 0.9)


def balm(p: Plant, rng: np.random.Generator) -> None:
    for i in range(7):
        turn, high = i * 1.9 + rng.uniform(-0.4, 0.4), rng.uniform(0.30, 0.56)
        out = np.array([math.cos(turn), 0.0, math.sin(turn)])
        foot, lean = out * rng.uniform(0.03, 0.17), rng.uniform(0.15, 0.45)
        if i == 1:
            p.stalk(foot, turn, lean * 0.6, high * 1.35, "stalk_dry", 1.0, 0.9)
        line = lambda t: foot + UP * high * t + out * high * lean * t ** 2           # noqa: E731
        p.add(np.stack([line(t) for t in (0.0, 0.5, 1.0)]), np.array([-out[2], 0.0, out[0]]), np.array([0.005, 0.004, 0.002]), "stem", 0.0, 1.0, 0.6, 0.9)
        pairs = 5 if high > 0.46 else 4
        for k in range(pairs):
            t = 0.26 + 0.74 * k / (pairs - 1)
            for side in (0.0, math.pi):
                dry = k == 0 or (k == 1 and rng.random() < 0.4)
                long = (0.21 - 0.10 * t) * rng.uniform(0.85, 1.2)
                cell = ("balm_dry" if dry else ("balm_a", "balm_b", "balm_c")[int(rng.integers(3))]) if t < 0.8 else ("balm_small" if not dry else "balm_small_dry")
                p.leaf(line(t), turn + k * math.pi / 2 + side + rng.uniform(-0.25, 0.25), rng.uniform(0.1, 0.5) + 0.5 * (t > 0.95), rng.uniform(0.5, 1.2), long, cell, 1.0, 0.0, 1 if t > 0.8 else 2, 0.25, rng.uniform(0.75, 1.15))


def stalks(p: Plant, rng: np.random.Generator) -> None:
    """Drawn at 0.3 to 0.5 of this size, as the flower it stands in for: knee to hip high."""
    for i in range(7):
        turn = i * 2.4
        p.stalk(np.array([math.cos(turn), 0.0, math.sin(turn)]) * rng.uniform(0.1, 0.75), turn + rng.uniform(-0.8, 0.8), rng.uniform(0.05, 0.30), rng.uniform(1.4, 2.5),
                ("stalk_dry", "stalk_dry", "stalk_seed")[i % 3], 0.8, rng.uniform(0.7, 1.0))
    for i in range(5):
        p.leaf(np.zeros(3) + UP * 0.02, i * 1.35, rng.uniform(0.6, 1.0), rng.uniform(0.9, 1.5), rng.uniform(0.55, 0.8), ("dock_dry", "dock_long")[i % 2], 0.8, 0.12, 3, 0.25, 0.85)


def main() -> None:
    atlas, cells = pictures(Path(sys.argv[1]))
    path = ROOT / "assets/forged/textures/tex_weeds/albedo.webp"
    path.parent.mkdir(parents=True, exist_ok=True)
    Image.fromarray((np.clip(atlas, 0, 1) * 255 + 0.5).astype(np.uint8), "RGBA").save(path.with_suffix(".png"))
    for i, (name, make) in enumerate((("weed-burdock", burdock), ("weed-dock", dock), ("weed-balm", balm), ("weed-stalks", stalks))):
        plant = Plant(cells)
        make(plant, np.random.default_rng(700 + i))
        print(name, write_glb(OUT / (name + ".glb"), name, [(SLOT, plant.s)]))


if __name__ == "__main__":
    main()
