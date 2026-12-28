#!/usr/bin/env python3
"""The bushes of the woods and the village edges (P3-157), late in autumn: many thin stems out of one root, with twigs of real leaves.

    python -I tools/forge/build_bushes.py <folder with shrub_02/ and shrub_03/, each with diff.jpg and alpha.png at 1K> [--only=bush-hazel]

Writes assets/forged/textures/tex_bushes/albedo.webp (a strip of bark and ten twigs with leaves, foot down) and assets/forged/nature/<id>.glb:
  bush-hazel-a, -b   tall and thin, half its leaves gone, the rest withered     bush-dogwood-a, -b   low and dense, dark narrow leaves
  bush-bramble-a, -b  arching canes that come back to the ground                 bush-bare-a, -b      nothing but wood
The leaves are cut out of Poly Haven's shrub_02 and shrub_03 (CC0) and set on drawn twigs. GrassField puts the bushes in place of the kit's.
The sources are not in the repository. numpy, scipy and PIL; deterministic.
Vertex colour for shaders/weed.gdshader: red the light that reaches the leaf, green its own number, blue how far out it is.
"""
from __future__ import annotations

import math
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage

sys.path.insert(0, str(Path(__file__).resolve().parent))
from bare_growth import Noise, unit  # noqa: E402
from build_firs import OUT, ROOT, Surface, write_glb  # noqa: E402
from build_weeds import cut  # noqa: E402

WIDE, HIGH, SLOT = 2048, 1024, "Bush"
BARK = (4, 0, 88, HIGH)                          # x, y, width, height of the strip of bark
CELL_W, CELL_H, GAP = 380, 500, 8
FINE = 2                                         # twigs are drawn this much larger
UP = np.array([0.0, 1.0, 0.0])
# source, a point on the leaf, its foot, its tip (pixels at 1K), radius that cuts off the smeared stems, half its width
LEAVES = {
    "narrow_a": ("shrub_02", (245, 700), (272, 846), (241, 312), 14, 78), "narrow_b": ("shrub_02", (582, 640), (584, 846), (577, 328), 14, 60),
    "narrow_c": ("shrub_02", (752, 672), (792, 840), (703, 420), 14, 62), "narrow_d": ("shrub_02", (902, 660), (945, 838), (855, 415), 14, 62),
    "narrow_dry_a": ("shrub_02", (362, 230), (380, 445), (362, 92), 8, 40), "narrow_dry_b": ("shrub_02", (370, 640), (412, 803), (393, 414), 8, 52),
    "narrow_dry_c": ("shrub_02", (772, 200), (799, 420), (781, 30), 8, 48), "narrow_dry_d": ("shrub_02", (893, 200), (910, 380), (899, 34), 8, 40),
    "round_a": ("shrub_03", (250, 490), (192, 655), (166, 320), 4, 175), "round_b": ("shrub_03", (620, 800), (637, 955), (601, 622), 4, 175),
    "round_c": ("shrub_03", (410, 240), (440, 352), (384, 128), 4, 120), "round_dry": ("shrub_03", (160, 170), (169, 298), (146, 44), 4, 130),
}


def sprites(folder: Path) -> dict[str, Image.Image]:
    """Every leaf upright, 300 pixels tall, on nothing."""
    out, seen = {}, {}
    for name, (source, on, foot, tip, stem, half) in LEAVES.items():
        if source not in seen:
            rgb = np.asarray(Image.open(folder / source / "diff.jpg").convert("RGB").resize((1024, 1024)), np.float32) / 255
            solid = np.asarray(Image.open(folder / source / "alpha.png").convert("L").resize((1024, 1024))) > 127
            seen[source] = rgb, solid
        rgb, solid = seen[source]
        y, x = np.ogrid[-stem:stem + 1, -stem:stem + 1]
        core = ndimage.binary_opening(solid, x * x + y * y <= stem * stem)
        parts, _ = ndimage.label(core)
        near = ndimage.distance_transform_edt(parts == 0, return_distances=False, return_indices=True)
        own = parts == parts[near[0][on[1], on[0]], near[1][on[1], on[0]]]
        own = ndimage.binary_dilation(own, iterations=3) & solid
        out[name] = cut(rgb, own, foot, tip, half, 300)
    return out


def tinted(leaf: np.ndarray, tone: tuple[float, float, float], keep: float) -> np.ndarray:
    """The leaf in another season's colour: its own light and dark, `keep` of its own hue."""
    grey = leaf[..., :3] @ np.array([0.299, 0.587, 0.114])
    middle = max(float((grey * leaf[..., 3]).sum() / max(leaf[..., 3].sum(), 1e-3)), 1e-3)
    own = leaf[..., :3] / middle * 0.30
    new = (grey / middle)[..., None] * np.array(tone)
    return np.dstack([np.clip(own * keep + new * (1 - keep), 0, 1), leaf[..., 3]])


BROWN, OCHRE, DARK, MURKY = (0.36, 0.25, 0.16), (0.42, 0.33, 0.18), (0.20, 0.27, 0.17), (0.25, 0.25, 0.17)
KINDS = {
    "hazel": {"leaves": [("round_a", BROWN, 0.1), ("round_b", OCHRE, 0.15), ("round_c", BROWN, 0.1), ("round_dry", OCHRE, 0.3), ("round_b", MURKY, 0.2)],
              "size": (42, 64), "there": 0.52, "side": 7, "spread": (0.6, 1.0), "step": 25, "wide": 1.0},
    "dogwood": {"leaves": [("narrow_a", DARK, 0.35), ("narrow_b", DARK, 0.35), ("narrow_c", DARK, 0.35), ("narrow_d", DARK, 0.35), ("narrow_b", MURKY, 0.4),
                           ("narrow_dry_a", BROWN, 0.5), ("narrow_dry_c", BROWN, 0.5)],
                "size": (46, 70), "there": 0.86, "side": 7, "spread": (0.5, 0.9), "step": 18, "wide": 1.25},
    "bramble": {"leaves": [("round_a", DARK, 0.1), ("round_b", DARK, 0.1), ("round_c", DARK, 0.1), ("round_c", MURKY, 0.1), ("round_dry", BROWN, 0.2)],
                "size": (44, 64), "there": 0.80, "side": 5, "spread": (0.7, 1.1), "step": 36, "wide": 0.72, "threes": True},
    "bare": {"leaves": [("round_dry", BROWN, 0.2)], "size": (38, 48), "there": 0.02, "side": 9, "spread": (0.45, 0.85), "step": 40, "wide": 0.8},
}
TWIGS = ("hazel", "hazel", "hazel", "dogwood", "dogwood", "dogwood", "bramble", "bramble", "bare", "bare")


def twig(kind: str, leaves: dict, rng: np.random.Generator) -> np.ndarray:
    """One twig with its leaves, foot in the middle below; what lies behind is darker."""
    k, w, h = KINDS[kind], CELL_W * FINE, CELL_H * FINE
    page = Image.new("RGBA", (w, h))
    pen = ImageDraw.Draw(page)

    def line(start: np.ndarray, way: float, long: float, bend: float) -> np.ndarray:
        n = max(int(long / 24), 3)
        a = way + bend * np.linspace(0, 1, n) + np.cumsum(rng.normal(size=n)) * 0.07
        return start + np.r_[np.zeros((1, 2)), np.cumsum(np.stack([np.sin(a), -np.cos(a)], 1) * long / n, 0)]

    main = line(np.array([w / 2, h - 2.0]), rng.normal() * 0.05, h * 0.86, rng.normal() * 0.25)
    runs, sign = [(main, 7.0, 3.0)], 1.0
    for at in np.linspace(0.16, 0.86, k["side"]):
        i = int(at * (len(main) - 1))
        d = main[i + 1] - main[i]
        way = math.atan2(d[0], -d[1]) + sign * rng.uniform(*k["spread"])
        side = line(main[i], way, h * rng.uniform(0.26, 0.42) * (1.15 - 0.6 * at), -sign * 0.35)
        runs.append((side, 4.2, 2.2))
        for j in range(2, len(side) - 1, 4 if kind != "bare" else 3):
            d = side[j + 1] - side[j]
            turn = 1.0 if (j // 2) % 2 else -1.0
            runs.append((line(side[j], math.atan2(d[0], -d[1]) + turn * rng.uniform(0.5, 0.9), h * rng.uniform(0.07, 0.14), 0.0), 2.8, 1.8))
        sign = -sign
    room = k["size"][1] * FINE * (1.3 if k.get("threes") else 0.95)              # the twig is drawn together until its leaves stay on the page
    every = np.concatenate([r[0] for r in runs])
    across = min(1.0, (w / 2 - room) / max(float(np.abs(every[:, 0] - w / 2).max()), 1.0))
    up = min(1.0, (h - room) / max(float(h - every[:, 1].min()), 1.0))
    runs = [(np.stack([w / 2 + (r[:, 0] - w / 2) * across, h - (h - r[:, 1]) * up], 1), r0, r1) for r, r0, r1 in runs]

    todo = []
    for run, _, _ in runs:
        far = np.r_[0, np.cumsum(np.linalg.norm(np.diff(run, axis=0), axis=1))]
        turn = 1.0
        for at in np.r_[np.arange(k["step"] * FINE * 0.7, far[-1], k["step"] * FINE), far[-1]]:
            here = np.array([np.interp(at, far, run[:, 0]), np.interp(at, far, run[:, 1])])
            i = min(int(np.searchsorted(far, at)), len(run) - 1)
            d = run[i] - run[max(i - 1, 0)] if i else run[1] - run[0]
            way = math.atan2(d[0], -d[1]) + (turn * rng.uniform(0.6, 1.25) if at < far[-1] else rng.normal() * 0.2)
            turn = -turn
            if rng.random() < k["there"]:
                todo.append((rng.random(), here, way))
    todo.sort(key=lambda x: x[0])

    def wood() -> None:
        for run, r0, r1 in reversed(runs):
            t = np.linspace(r0, r1, len(run) - 1)
            for a, b, r in zip(run[:-1], run[1:], t):
                v = rng.uniform(0.85, 1.12)
                pen.line([tuple(a), tuple(b)], fill=(int(92 * v), int(80 * v), int(68 * v), 255), width=max(int(round(r * FINE * 0.62)), 2), joint="curve")

    def leaf(here: np.ndarray, way: float, size: float, z: float) -> None:
        name, tone, keep = k["leaves"][rng.integers(len(k["leaves"]))]
        px = leaves[(name, tone, keep)]
        shade = (0.50 + 0.50 * z) * rng.uniform(0.85, 1.1)
        img = Image.fromarray((np.dstack([np.clip(px[..., :3] * shade, 0, 1), px[..., 3]]) * 255).astype(np.uint8), "RGBA")
        tall = size * FINE * rng.uniform(0.75, 1.0)                              # leaves seen at a slant look shorter or narrower
        img = img.resize((max(int(img.width * size * FINE / img.height * k["wide"] * rng.uniform(0.45, 1.0)), 3), max(int(tall), 3)), Image.LANCZOS)
        whole = Image.new("RGBA", (2 * max(img.size), 2 * max(img.size)))         # its foot in the middle, so that it turns about it
        c = whole.width // 2
        whole.paste(img, (c - img.width // 2, c - img.height))
        whole = whole.rotate(-math.degrees(way), Image.BICUBIC)
        page.alpha_composite(whole, (0, 0)) if whole.size == page.size else _lay(page, whole, int(here[0]) - c, int(here[1]) - c)

    drawn = False
    for z, here, way in todo:
        if z > 0.45 and not drawn:
            wood()
            drawn = True
        size = rng.uniform(*k["size"])
        if k.get("threes"):
            stalk = here + np.array([math.sin(way), -math.cos(way)]) * size * 0.4 * FINE
            pen.line([tuple(here), tuple(stalk)], fill=(84, 76, 62, 255), width=3)
            for turn, part in ((-1.2, 0.8), (1.2, 0.8), (0.0, 1.0)):
                leaf(stalk, way + turn, size * part, z)
        else:
            leaf(here, way, size, z)
    if not drawn:
        wood()
    px = np.asarray(page.resize((CELL_W, CELL_H), Image.BOX), np.float32) / 255
    rim = np.minimum.outer(np.minimum(np.arange(CELL_H) + 40, np.arange(CELL_H)[::-1] + 40), np.minimum(np.arange(CELL_W), np.arange(CELL_W)[::-1]))
    return np.dstack([px[..., :3], px[..., 3] * np.clip(rim / 5.0, 0, 1)])


def _lay(page: Image.Image, img: Image.Image, x: int, y: int) -> None:
    left, top = max(-x, 0), max(-y, 0)
    right, low = min(img.width, page.width - x), min(img.height, page.height - y)
    if right > left and low > top:
        page.alpha_composite(img.crop((left, top, right, low)), (x + left, y + top))


def picture(folder: Path) -> tuple[np.ndarray, dict]:
    raw = sprites(folder)
    leaves = {key: tinted(raw[key[0]], key[1], key[2]) for k in KINDS.values() for key in k["leaves"]}
    atlas = np.zeros((HIGH, WIDE, 4), np.float32)
    bark = np.asarray(Image.open(ROOT / "assets/forged/textures/tex_bark_old/albedo.webp").convert("RGB"), np.float32) / 255
    x, y, w, h = BARK
    strip = np.asarray(Image.fromarray((bark * 255).astype(np.uint8)).resize((w * 2, h)).crop((0, 0, w + 8, h)), np.float32) / 255
    grey = strip.mean(2, keepdims=True)
    atlas[:, 0:w + 8, :3] = np.clip(0.33 * (grey / grey.mean()) ** 0.8 * np.array([1.06, 1.0, 0.93]), 0, 1)
    atlas[:, 0:w + 8, 3] = 1
    cells: dict[str, list] = {}
    for n, kind in enumerate(TWIGS):
        cx, cy = 104 + GAP + (n % 5) * (CELL_W + GAP), 4 + (n // 5) * (CELL_H + GAP)
        atlas[cy:cy + CELL_H, cx:cx + CELL_W] = twig(kind, leaves, np.random.default_rng(910 + n))
        cells.setdefault(kind, []).append((cx, cy, CELL_W, CELL_H))
    empty = atlas[..., 3] < 0.02                                                 # the colour runs on under what is empty
    near = ndimage.distance_transform_edt(empty, return_distances=False, return_indices=True)
    atlas[..., :3] = atlas[near[0], near[1], :3]
    return atlas, cells


class Bush:
    def __init__(self, cells: dict, middle: float, wide: float, high: float) -> None:
        self.s, self.cells, self.n = Surface(), cells, 0
        self.heart, self.size = np.array([0.0, middle, 0.0]), np.array([wide, high, wide])

    def light(self, p: np.ndarray) -> np.ndarray:
        """1 on the bush's skin, less inside and near the ground."""
        out = np.clip(np.linalg.norm((p - self.heart) / self.size, axis=-1), 0, 1)
        return (0.42 + 0.58 * out ** 1.5) * (0.62 + 0.38 * np.clip(p[..., 1] / (0.6 * self.size[1]), 0, 1))

    def stem(self, line: np.ndarray, r: np.ndarray, sides: int) -> None:
        way = unit(np.gradient(line, axis=0))
        ref = np.array([1.0, 0.0, 0.0]) if abs(way[0, 0]) < 0.8 else np.array([0.0, 0.0, 1.0])
        a = np.linspace(0, math.tau, sides + 1)
        x = unit(np.cross(way, ref))
        y = np.cross(way, x)
        out = np.cos(a)[None, :, None] * x[:, None] + np.sin(a)[None, :, None] * y[:, None]
        far = np.r_[0, np.cumsum(np.linalg.norm(np.diff(line, axis=0), axis=1))]
        self.n += 1
        bx, by, bw, bh = BARK
        uv = np.stack(np.broadcast_arrays((bx + bw * a[None] / math.tau) / WIDE, 0.02 + 0.96 * np.clip(far[:, None] / 2.2, 0, 1)), -1)
        pos = line[:, None] + out * r[:, None, None]
        self.s.grid(pos, out, uv, np.stack(np.broadcast_arrays(self.light(pos) * 0.9, (self.n * 0.377) % 1.0, 1.0), -1))

    def twig(self, foot: np.ndarray, way: np.ndarray, long: float, kind: str, rng: np.random.Generator, droop: float = 0.15, bits: int = 2) -> None:
        cells = self.cells[kind]
        x, y, w, h = cells[int(rng.integers(len(cells)))]
        radial = unit(foot - self.heart * [1, 0.6, 1] + 1e-6)
        side = unit(np.cross(way, radial + rng.normal(size=3) * 0.55) + 1e-6)
        t = np.linspace(0, 1, bits + 1)[:, None]
        line = foot + way * long * t - UP * droop * long * t ** 2
        run = unit(np.gradient(line, axis=0))
        nor = unit(np.cross(side, run))
        nor = nor * np.where((nor @ radial)[:, None] < 0, -1, 1)
        if (np.cross(side, run)[0] @ radial) < 0:                                 # the front of the card looks out of the bush
            side = -side
        at = np.array([-1.0, 0.0, 1.0])
        across = (at * (1 if rng.random() < 0.5 else -1) + 1) / 2
        half = long * w / h / 2
        pos = line[:, None] + side * (at * half)[None, :, None] - nor[:, None] * (np.abs(at) * half * 0.28)[None, :, None]
        uv = np.stack(np.broadcast_arrays((x + w * across)[None] / WIDE, (y + h * (1 - t)) / HIGH), -1)
        self.n += 1
        soft = unit(nor[:, None] * 0.45 + unit(pos - self.heart * [1, 0.6, 1]) * 0.75)
        self.s.grid(pos, soft, uv, np.stack(np.broadcast_arrays(self.light(pos) * rng.uniform(0.85, 1.1), (self.n * 0.377) % 1.0, 1.0), -1))


def upright(b: Bush, rng: np.random.Generator, kind: str, stems: int, high: float, lean: float, long: float, every: float, low: float) -> None:
    """Stems out of one root, each a little bent, with side shoots; twigs at every end and along the thin wood."""
    noise = Noise(rng)
    for n in range(stems):
        turn = n * 2.39996 + rng.normal() * 0.35
        out = np.array([math.cos(turn), 0.0, math.sin(turn)])
        way = lean * math.sqrt((n + 0.5) / stems) * rng.uniform(0.35, 1.25)
        tall = high * rng.uniform(0.55, 1.0) * (1.0 - 0.15 * (n / stems))
        t = np.linspace(0, 1, 7)
        line = out * 0.17 * rng.random() - UP * 0.12 + UP * (tall + 0.12) * (t - 0.12 * t ** 2)[:, None] + out * (way * (0.45 * t + 0.55 * t ** 2))[:, None]
        line = line + noise(line + n * 1.7, 1.1) * 0.10 * t[:, None] + noise(line + n * 0.9, 0.45) * 0.035 * t[:, None]
        r0 = rng.uniform(0.006, 0.012)
        b.stem(line, np.linspace(r0, 0.004, 7), 4)
        far = np.r_[0, np.cumsum(np.linalg.norm(np.diff(line, axis=0), axis=1))]
        b.twig(line[-1] - unit(line[-1] - line[-2]) * 0.05, unit(line[-1] - line[-2] + rng.normal(size=3) * 0.04), long * rng.uniform(0.85, 1.1), kind, rng)
        at, sign = low + rng.random() * every, 1.0
        while at < far[-1] - 0.08:
            here = np.array([np.interp(at, far, line[:, i]) for i in range(3)])
            i = min(int(np.searchsorted(far, at)), 6)
            along = unit(line[i] - line[i - 1])
            across = unit(np.cross(along, UP + rng.normal(size=3) * 0.5) * sign + out * 0.7 + rng.normal(size=3) * 0.3)
            d = unit(along * 0.75 + across * 0.85)
            if at < 0.62 * far[-1]:                                             # a shoot of its own, with twigs
                shoot = here + d * np.linspace(0, 1, 4)[:, None] * rng.uniform(0.22, 0.38) + UP * 0.10 * np.linspace(0, 1, 4)[:, None] ** 2
                b.stem(shoot, np.linspace(0.006, 0.003, 4), 3)
                end = unit(shoot[-1] - shoot[-2])
                b.twig(shoot[-1] - end * 0.04, end, long * rng.uniform(0.7, 1.0), kind, rng)
                b.twig(shoot[1], unit(end + unit(np.cross(end, UP)) * sign * 0.9), long * rng.uniform(0.55, 0.85), kind, rng)
            else:
                b.twig(here, d, long * rng.uniform(0.6, 0.95), kind, rng)
            at += every * rng.uniform(0.75, 1.25)
            sign = -sign


def arching(b: Bush, rng: np.random.Generator, canes: int, high: float, reach: float) -> None:
    """Canes that rise, bow and come down again, tangled."""
    noise = Noise(rng)
    for n in range(canes):
        turn = n * 2.39996 + rng.normal() * 0.4
        bend = rng.normal() * 0.7
        far, tall = reach * rng.uniform(0.35, 1.1), high * rng.uniform(0.6, 1.05)
        t = np.linspace(0, 1, 9)
        a = turn + bend * t
        ring = 0.12 * rng.random() + far * t ** 1.15
        line = np.stack([np.cos(a) * ring, tall * np.sin(np.pi * np.clip(t * 0.94 + 0.04, 0, 1)) ** 0.8 * (1 - 0.15 * t) - 0.05, np.sin(a) * ring], 1)
        line = line + noise(line + n * 2.3, 0.7) * 0.05 * np.sin(np.pi * t)[:, None]
        b.stem(line, np.linspace(0.008, 0.0035, 9), 3)
        d = np.r_[0, np.cumsum(np.linalg.norm(np.diff(line, axis=0), axis=1))]
        at, sign = 0.18 + 0.1 * rng.random(), 1.0
        while at < d[-1]:
            here = np.array([np.interp(at, d, line[:, i]) for i in range(3)])
            i = min(int(np.searchsorted(d, at)), 8)
            along = unit(line[i] - line[i - 1])
            way = unit(along * 0.6 + unit(np.cross(along, UP)) * sign * 0.8 + UP * 0.45 + rng.normal(size=3) * 0.25)
            b.twig(here, way, rng.uniform(0.26, 0.40), "bramble", rng, 0.35)
            at += rng.uniform(0.11, 0.17)
            sign = -sign


def bushes(cells: dict) -> dict:
    out = {}
    for i, end in enumerate("ab"):
        rng = np.random.default_rng(1300 + i)
        b = out["bush-hazel-" + end] = Bush(cells, 0.65, 0.95, 0.95)
        upright(b, rng, "hazel", 15 + i, 1.28 - 0.08 * i, 0.80 + 0.1 * i, 0.52, 0.23, 0.26)
        rng = np.random.default_rng(1310 + i)
        b = out["bush-dogwood-" + end] = Bush(cells, 0.45, 0.95, 0.85)
        upright(b, rng, "dogwood", 17, 0.98 + 0.08 * i, 0.76, 0.48, 0.20, 0.14)
        rng = np.random.default_rng(1320 + i)
        b = out["bush-bramble-" + end] = Bush(cells, 0.25, 1.15, 0.65)
        arching(b, rng, 19 + i, 0.72 + 0.08 * i, 1.08)
        rng = np.random.default_rng(1330 + i)
        b = out["bush-bare-" + end] = Bush(cells, 0.65, 0.9, 0.95)
        upright(b, rng, "bare", 16, 1.22 + 0.08 * i, 0.78, 0.54, 0.22, 0.24)
    return out


def main() -> None:
    only = next((a[7:] for a in sys.argv[2:] if a.startswith("--only=")), "")
    atlas, cells = picture(Path(sys.argv[1]))
    path = ROOT / "assets/forged/textures/tex_bushes/albedo.webp"
    path.parent.mkdir(parents=True, exist_ok=True)
    Image.fromarray((np.clip(atlas, 0, 1) * 255 + 0.5).astype(np.uint8), "RGBA").save(path)
    for name, b in bushes(cells).items():
        if name.startswith(only):
            print(name, write_glb(OUT / (name + ".glb"), name, [(SLOT, b.s)]))


if __name__ == "__main__":
    main()
