"""The leaves of the ivy on the walls: drawn from the way an ivy leaf is built, since no free library has a scan of one.

    python -I tools/forge/ivy_leaves.py [<picture to look at>]

An ivy leaf is a hand: five veins leave the foot of the blade, each ends in the point of a lobe, side veins leave them in pairs, and the
blade swells between them. Each leaf here has its own lobes, veins, blemishes and light, and its height gives the normal map.
Writes assets/forged/textures/tex_ivy/albedo.webp and normal.png (1024 x 1024). The left edge holds the bark of the old stems, which repeats
upwards, and a thin shoot with its rootlets; then single leaves, foot down; below them sprigs for the plant seen from afar, put together
from the same leaves. numpy, scipy and PIL; deterministic.
"""
from __future__ import annotations

import math
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "assets" / "forged" / "textures" / "tex_ivy"
SIZE = 1024
BARK = (0, 72)                      # columns of the bark, the whole height
SHOOT = (80, 128)                   # columns of the thin shoot
LEFT, PAD = 136, 6
FINE = 3                            # drawn this much larger, then made smaller
# name: (points of the side lobes, of the lobes at the foot, how deep the bays between them go 0..1, how far the sides bulge, cell height in
# pixels, how withered). Points are in lengths of the middle vein, x outwards and y towards the tip; the foot of the blade is at 0, 0.
LEAVES = {
    "old_a": ((0.62, 0.50), (0.56, -0.10), 0.50, 0.05, 214, 0.00),
    "old_b": ((0.56, 0.56), (0.60, -0.04), 0.30, 0.08, 214, 0.04),
    "old_c": ((0.72, 0.46), (0.52, -0.16), 0.66, 0.03, 214, 0.00),
    "old_d": ((0.50, 0.44), (0.58, -0.02), 0.10, 0.12, 206, 0.10),
    "old_e": ((0.64, 0.42), (0.46, -0.14), 0.55, 0.05, 206, 0.28),
    "long_a": ((0.50, 0.30), (0.36, -0.14), 0.55, 0.06, 206, 0.00),
    "young_a": ((0.58, 0.48), (0.50, -0.08), 0.45, 0.05, 150, 0.00),
    "young_b": ((0.50, 0.50), (0.52, -0.02), 0.25, 0.09, 150, 0.00),
    "dead_a": ((0.58, 0.44), (0.46, -0.12), 0.50, 0.04, 180, 1.00),
    "dead_b": ((0.44, 0.40), (0.38, -0.12), 0.40, 0.06, 180, 1.00),
}
FOOT = 0.33                         # the blade's foot above the lower rim of its cell, as a share of the cell's height
LONG = 0.63                         # the middle vein, as a share of the cell's height
WIDE = 1.02                         # a cell's width beside its height
SPRIGS = {"sprig_a": (3, 26), "sprig_b": (11, 22), "sprig_c": (23, 24), "sprig_thin": (31, 13)}     # seed, number of leaves
SPRIG_PX = 208


def fine_noise(rng: np.random.Generator, shape: tuple, size: float) -> np.ndarray:
    """Smooth noise of about unit spread with features `size` pixels wide."""
    coarse = rng.normal(size=(int(shape[0] / size) + 4, int(shape[1] / size) + 4))
    out = ndimage.zoom(coarse, size, order=3)[: shape[0], : shape[1]]
    return out / (out.std() + 1e-9)


def segment_distance(px: np.ndarray, py: np.ndarray, line: np.ndarray, widths: np.ndarray) -> tuple[np.ndarray, np.ndarray]:
    """Distance to a line of points and how wide it is at the nearest one."""
    best, wide = np.full(px.shape, 1e9), np.zeros(px.shape)
    for a, b, wa, wb in zip(line[:-1], line[1:], widths[:-1], widths[1:]):
        d = b - a
        t = np.clip(((px - a[0]) * d[0] + (py - a[1]) * d[1]) / (d @ d + 1e-12), 0, 1)
        far = np.hypot(px - a[0] - t * d[0], py - a[1] - t * d[1])
        near = far < best
        best = np.where(near, far, best)
        wide = np.where(near, wa + (wb - wa) * t, wide)
    return best, wide


def bent(foot: np.ndarray, angle: float, long: float, bend: float, n: int = 7) -> np.ndarray:
    """A vein: a line that turns by `bend` radians on its way."""
    a = angle + bend * np.linspace(-0.5, 0.5, n - 1)
    step = np.stack([np.sin(a), np.cos(a)], 1) * long / (n - 1)
    return foot + np.vstack([[0, 0], np.cumsum(step, 0)])


def rim_line(side: np.ndarray, low: np.ndarray, bay: float, bulge: float, rng: np.random.Generator) -> np.ndarray:
    """The outline of a blade as a ring of points: straight sides that run from every point into the bays, and two round lobes by the stalk."""
    ring = []
    for s in (1.0, -1.0):
        tip, a, b = np.array([0.0, 1.0]), side * rng.uniform(0.93, 1.07, 2), low * [rng.uniform(0.92, 1.08), 1.0]
        first = (tip * 0.40 + a * 0.60) * [1.0, 0.92] * (1.0 - 0.62 * bay)                   # the bays lie on the way between two points, drawn in towards the foot
        second = (a + b) / 2 * (1.0 - 0.50 * bay)
        back = [np.array([0.36, -0.30]) * rng.uniform(0.92, 1.08), np.array([0.13, -0.27]), np.array([0.015, -0.02])]
        corners = [tip, first, a, second, b, *back]
        half = []
        for p, q, out in zip(corners[:-1], corners[1:], (1.0, 1.0, 1.0, 1.0, 1.6, 0.8, -0.2)):
            t = np.linspace(0, 1, 14, endpoint=False)[:, None]
            across = np.array([-(q - p)[1], (q - p)[0]])                                       # outwards, on the right side
            half.append(p + (q - p) * t + across * (4 * t * (1 - t)) * bulge * out * 1.6)
        half = np.vstack(half + [corners[-1][None]]) * [s, 1.0]
        ring.append(half if s > 0 else half[::-1])
    return np.vstack(ring)


def leaf(name: str, rng: np.random.Generator) -> dict[str, np.ndarray]:
    """One leaf, foot down, as colour, alpha and height."""
    side, low, bay, bulge, high, dry = LEAVES[name]
    n = high * FINE
    scale = LONG * n
    w = int(n * WIDE)
    ring = rim_line(np.array(side), np.array(low), bay, bulge, rng)
    canvas = Image.new("L", (w, n), 0)
    ImageDraw.Draw(canvas).polygon([(float(w / 2 + p[0] * scale), float(n - FOOT * n - p[1] * scale)) for p in ring], fill=255)
    solid = ndimage.gaussian_filter(np.asarray(canvas, np.float64) / 255, scale * 0.013) > 0.5      # its points and bays are a little round
    inside = (ndimage.distance_transform_edt(solid) - ndimage.distance_transform_edt(~solid)) / FINE   # pixels of the finished picture from the rim
    y, x = np.mgrid[0:n, 0:w].astype(np.float64) + 0.5
    # the blade is never quite flat or even: its plan is bent a little
    warp, sway = 0.016, 0.05 * rng.normal()
    push = [warp * scale * fine_noise(rng, x.shape, n / 3.0) for _ in range(2)]
    lean = sway * ((n - y) / scale - FOOT / LONG).clip(0) ** 2 * scale
    inside = ndimage.map_coordinates(inside, [y - 0.5 + push[1], x - 0.5 + push[0] - lean], order=1, mode="nearest") + 0.35 * fine_noise(rng, x.shape, n / 28.0)
    px, py = (x + push[0] - lean - w / 2) / scale, ((n - y - push[1]) - FOOT * n) / scale
    alpha = np.clip(inside + 0.5, 0, 1)
    lobes = [(0.0, 1.0, 0)]
    for i, p in ((1, side), (2, low)):
        for s in (-1, 1):
            lobes.append((math.atan2(p[0] * s, p[1]), math.hypot(*p), i))

    # veins: five from the foot, side veins in pairs, a net between them
    main, side_veins = np.full(px.shape, 1e9), np.full(px.shape, 1e9)
    glow = np.zeros(px.shape)
    foot = np.zeros(2)
    for a, r, i in lobes:
        line = bent(foot, a, r * 0.95, rng.normal() * 0.10)
        d, wd = segment_distance(px, py, line, np.linspace(0.013, 0.002, len(line)) * (1.15 if i == 0 else 0.85))
        glow = np.maximum(glow, np.exp(-(d / (wd + 0.003)) ** 2))
        main = np.minimum(main, d)
        steps = 6 if i == 0 else 4
        for k in range(1, steps):
            t = (k + rng.uniform(-0.2, 0.2)) / (steps + 0.3)
            at = np.array([np.interp(t, np.linspace(0, 1, len(line)), line[:, c]) for c in range(2)])
            for s in (-1, 1):
                twig = bent(at, a + s * math.radians(rng.uniform(36, 48)), r * (0.40 - 0.05 * k) * (1.0 if i == 0 else 0.7), -s * 0.35, 5)
                d, wd = segment_distance(px, py, twig, np.linspace(0.004, 0.001, len(twig)))
                glow = np.maximum(glow, 0.38 * np.exp(-(d / (wd + 0.004)) ** 2))
                side_veins = np.minimum(side_veins, d)
    cells = rng.uniform([0, 0], [w, n], (int(420 * high / 200), 2))
    grid = np.zeros((n, w), bool)
    grid[cells[:, 1].astype(int), cells[:, 0].astype(int)] = True
    near, idx = ndimage.distance_transform_edt(~grid, return_indices=True)
    owner = idx[0] * w + idx[1]
    net = (ndimage.maximum_filter(owner, 3) != ndimage.minimum_filter(owner, 3)).astype(float)
    net = ndimage.gaussian_filter(net, FINE * 0.55)

    # the blade swells between its veins, dips along them, and turns down at the rim
    swell = 1.0 - np.exp(-np.minimum(main, side_veins * 1.4) / 0.045)
    rim = np.clip(inside / (0.10 * high), 0, 1)
    height = 0.014 * swell + 0.030 * np.sqrt(rim) - 0.003 * glow - 0.0012 * net + 0.010 * fine_noise(rng, px.shape, n / 5.0)
    if dry > 0.5:
        height += 0.035 * fine_noise(rng, px.shape, n / 7.0)           # a dead leaf shrivels

    # colour in linear light: a dark blade, pale veins, blotches, a worn rim
    tone = 0.055 * (1.0 + 0.16 * fine_noise(rng, px.shape, n / 6.0) + 0.07 * fine_noise(rng, px.shape, n / 26.0) + 0.05 * fine_noise(rng, px.shape, FINE * 1.5))
    tone = tone * (0.82 + 0.30 * np.clip(main / 0.16, 0, 1))
    if name.startswith("young"):
        tone = tone * 1.45
    tone = np.clip(tone, 0.012, 1.0)
    vein = 0.125 if not name.startswith("young") else 0.16
    tone = tone + (vein - tone) * np.clip(glow, 0, 1) * 0.80
    tone = tone * (1.0 + 0.16 * net)
    green = np.stack([tone * 0.80, tone * 1.12, tone * 0.62], -1)
    brown = np.stack([tone * 1.55 + 0.020, tone * 1.08 + 0.010, tone * 0.62 + 0.004], -1)
    spots = fine_noise(rng, px.shape, n / 14.0)
    if dry > 0.5:
        withered = np.ones(px.shape)
        green, brown = brown, brown * (0.80 + 0.20 * np.clip(fine_noise(rng, px.shape, n / 9.0), -1.5, 1.5))[..., None]
    else:
        from_rim = 1.0 - np.clip(inside / ((0.006 + 0.20 * dry) * high), 0, 1)
        withered = np.clip(from_rim * (1.1 + 0.7 * spots) + np.clip(spots - (2.6 - 2.4 * dry), 0, 1) * 1.5, 0, 1)
    colour = green + (brown - green) * withered[..., None]
    if dry > 0.0:                                                      # something ate of it
        hole = fine_noise(rng, px.shape, n / 11.0) + 0.5 * fine_noise(rng, px.shape, n / 30.0)
        alpha = alpha * np.clip((2.45 - 0.35 * min(dry, 0.6) / 0.6 - hole) * 6.0, 0, 1)

    # the stalk goes on below the blade, thin
    stalk = bent(np.array([0.0, 0.02]), math.pi + rng.normal() * 0.06, 0.30, rng.normal() * 0.2, 5)
    d, _ = segment_distance(px, py, stalk, np.full(5, 0.011))
    on = np.clip((0.012 - d) * scale / FINE + 0.5, 0, 1)
    colour = np.where((on > alpha)[..., None], np.array([0.085, 0.080, 0.050]), colour)
    alpha = np.maximum(alpha, on)
    return {"rgb": colour, "a": alpha, "h": height * scale / FINE, }


def smaller(a: np.ndarray, by: int) -> np.ndarray:
    h, w = a.shape[0] // by * by, a.shape[1] // by * by
    return a[:h, :w].reshape(h // by, by, w // by, by, *a.shape[2:]).mean((1, 3))


def finish(item: dict) -> dict:
    """Down to the size of the atlas; colour weighted by alpha, normals out of the height."""
    a = smaller(item["a"], FINE)
    rgb = smaller(item["rgb"] * item["a"][..., None], FINE) / np.maximum(a, 1e-4)[..., None]
    h = smaller(item["h"], FINE)
    gy, gx = np.gradient(ndimage.gaussian_filter(h, 0.6))
    nor = np.dstack([-gx, gy, np.ones_like(gx)])
    return {"rgb": rgb, "a": a, "n": nor / np.linalg.norm(nor, axis=-1, keepdims=True)}


def bark(rng: np.random.Generator, wide: int) -> dict:
    """Old ivy wood: long flakes between dark furrows, crossed by the scars of its rootlets. Repeats upwards."""
    h, w = SIZE * 2, wide * 2
    v, u = np.mgrid[0:h, 0:w].astype(np.float64)
    turn = 2 * np.pi * v / h
    ridge = np.zeros((h, w))
    for size, high, push in ((5.0, 3, 1.0), (9.0, 5, 0.8), (17.0, 9, 0.5), (31.0, 14, 0.3)):
        for _ in range(4):
            a, b, c = rng.uniform(0, 2 * np.pi, 3)
            bend = 0.9 * np.sin(turn * rng.integers(1, high) + a) + 0.5 * np.sin(turn * rng.integers(high, 3 * high) + b)
            ridge += push * np.sin(u / w * size * 2.2 + bend + c)
    ridge = ridge / ridge.std()
    grain = rng.normal(size=(h, w))
    grain = ndimage.gaussian_filter1d(ndimage.gaussian_filter1d(grain, 14, axis=0, mode="wrap"), 0.8, axis=1)
    grain /= grain.std()
    height = np.tanh(ridge * 0.9) + 0.28 * grain
    tone = 0.062 * np.exp(0.42 * np.clip(height, -2.4, 2.0))
    for _ in range(90):                                                # rootlet scars
        y0, x0 = rng.integers(0, h), rng.uniform(0, w)
        d = np.hypot((u - x0) / rng.uniform(2, 5), (((v - y0 + h / 2) % h) - h / 2) / rng.uniform(1.5, 3.0))
        tone *= 1.0 - 0.45 * np.exp(-d ** 2)
    rgb = np.stack([tone * 1.14, tone * 1.0, tone * 0.80], -1)
    height = smaller(height, 2)
    gy, gx = np.gradient(height)
    nor = np.dstack([-gx * 0.9, gy * 0.9, np.ones_like(gx)])
    return {"rgb": smaller(rgb, 2), "a": np.ones((SIZE, wide)), "n": nor / np.linalg.norm(nor, axis=-1, keepdims=True)}


def shoot(rng: np.random.Generator, wide: int) -> dict:
    """A thin shoot with the rootlets it holds on with, repeating upwards."""
    k = 3
    h, w = SIZE * k, wide * k
    v, u = np.mgrid[0:h, 0:w].astype(np.float32)
    middle = w / 2 + w * 0.05 * np.sin(2 * np.pi * v / h * 3) + w * 0.03 * np.sin(2 * np.pi * v / h * 11 + 1.0)
    half = w * 0.15 * (1.0 + 0.10 * np.sin(2 * np.pi * v / h * 19))
    d = np.abs(u - middle)
    a = np.clip(half - d + 0.5, 0, 1)
    shade = np.sqrt(np.clip(1.0 - (d / half) ** 2, 0.05, 1))
    tone = 0.060 * (0.55 + 0.6 * shade) * (1.0 + 0.15 * ndimage.gaussian_filter1d(rng.normal(size=(h, w)), 9, axis=0, mode="wrap") * 4)
    hair = Image.new("L", (w, h), 0)
    pen = ImageDraw.Draw(hair)
    for _ in range(420):
        y0 = rng.uniform(0, h)
        side = rng.choice([-1, 1])
        x0 = float(np.interp(y0, np.arange(h), middle[:, 0])) + side * half.mean() * 0.8
        reach, lean = rng.uniform(0.10, 0.34) * w, rng.normal() * 0.9
        pts = [(x0 + side * reach * t, y0 + reach * (lean * t + 0.4 * rng.normal() * t * t)) for t in np.linspace(0, 1, 5)]
        for shift in (-h, 0, h):
            pen.line([(p[0], p[1] + shift) for p in pts], fill=255, width=2)
    fringe = np.asarray(hair, np.float32) / 255
    tone = np.where(fringe * (1 - a) > 0.3, 0.040, tone)
    a = np.maximum(a, fringe * 0.95)
    a2 = smaller(a, k)
    rgb = smaller(np.stack([tone * 1.18, tone, tone * 0.72], -1) * a[..., None], k) / np.maximum(a2, 1e-4)[..., None]
    nx = smaller(np.where(d < half, (u - middle) / half * 0.8, 0.0), k)
    nor = np.dstack([nx, np.zeros_like(nx), np.ones_like(nx)])
    return {"rgb": rgb, "a": a2, "n": nor / np.linalg.norm(nor, axis=-1, keepdims=True)}


def sprig(name: str, leaves: dict) -> dict:
    """What a hand's breadth of the plant looks like from afar: leaves over each other, the lower ones in the shade of the upper."""
    seed, many = SPRIGS[name]
    rng = np.random.default_rng(seed)
    n = SPRIG_PX * 2
    rgb, alpha, nor = np.zeros((n, n, 3)), np.zeros((n, n)), np.zeros((n, n, 3))
    nor[..., 2] = 1.0
    kinds = ["old_a", "old_b", "old_c", "old_d", "old_e", "long_a"]
    spots = []
    while len(spots) < many:
        p = rng.uniform(-1, 1, 2)
        if np.hypot(*p) < 1 and all(np.hypot(*(p - q)) > (0.22 if many > 15 else 0.32) for q in spots):
            spots.append(p)
    spots.sort(key=lambda p: -np.hypot(*p) + rng.normal() * 0.35)      # the middle ones lie on top
    for k, p in enumerate(spots):
        it = leaves[kinds[rng.integers(len(kinds))]]
        long = n * rng.uniform(0.25, 0.36)
        turn = math.pi + rng.normal() * 0.55 - p[0] * 0.5              # points hang down and outwards
        s = long / (0.92 * it["a"].shape[0])
        c, q = math.cos(turn) / s, math.sin(turn) / s
        v, u = np.mgrid[0:n, 0:n] + 0.5
        cx, cy = n / 2 + p[0] * n * 0.35, n / 2 + p[1] * n * 0.35
        hx, hy = it["a"].shape[1] / 2, it["a"].shape[0] * 0.50
        at = [q * (u - cx) + c * (v - cy) + hy, c * (u - cx) - q * (v - cy) + hx]
        a = ndimage.map_coordinates(it["a"], at, order=1)
        shade = ndimage.gaussian_filter(a, n * 0.022)
        rgb *= (1.0 - 0.55 * np.roll(shade, (int(n * 0.018), 0), (0, 1)))[..., None]
        lit = 0.78 + 0.38 * k / max(many - 1, 1)
        col = np.dstack([ndimage.map_coordinates(it["rgb"][..., i], at, order=1, mode="nearest") for i in range(3)]) * lit * rng.uniform(0.85, 1.15)
        m = np.dstack([ndimage.map_coordinates(it["n"][..., i], at, order=1, mode="nearest") for i in range(3)])
        mx, my = m[..., 0].copy(), -m[..., 1].copy()                   # turned with the leaf; then the leaf itself leans
        m[..., 0], m[..., 1] = (math.cos(turn) * mx - math.sin(turn) * my) + rng.normal() * 0.22, -(math.sin(turn) * mx + math.cos(turn) * my) + rng.normal() * 0.16
        rgb = rgb * (1 - a[..., None]) + col * a[..., None]
        nor = nor * (1 - a[..., None]) + m * a[..., None]
        alpha = np.maximum(alpha, a)
    a = smaller(alpha, 2)
    out = smaller(rgb * alpha[..., None], 2) / np.maximum(a, 1e-4)[..., None]
    m = smaller(nor, 2)
    return {"rgb": out, "a": a, "n": m / np.linalg.norm(m, axis=-1, keepdims=True)}


def cells() -> dict[str, tuple[int, int, int, int]]:
    """Where everything lies in the atlas: x, y, width, height. Known without drawing it."""
    out, x, y, row = {}, LEFT, 0, 0
    sizes = [(k, int(v[4] * FINE * WIDE) // FINE, v[4]) for k, v in LEAVES.items()] + [(k, SPRIG_PX, SPRIG_PX) for k in SPRIGS]
    for name, w, h in sizes:
        if x + w > SIZE:
            x, y, row = LEFT, y + row + PAD, 0
        if y + h > SIZE:
            raise SystemExit("the leaves do not fit")
        out[name] = (x, y, w, h)
        x, row = x + w + PAD, max(row, h)
    return out


def srgb(c: np.ndarray) -> np.ndarray:
    c = np.clip(c, 0, 1)
    return np.where(c <= 0.0031308, c * 12.92, 1.055 * c ** (1 / 2.4) - 0.055)


def main() -> None:
    rgb, alpha, nor = np.zeros((SIZE, SIZE, 3)), np.zeros((SIZE, SIZE)), np.zeros((SIZE, SIZE, 3))
    nor[..., 2] = 1.0
    items = {name: finish(leaf(name, np.random.default_rng(100 + i))) for i, name in enumerate(LEAVES)}
    items |= {name: sprig(name, items) for name in SPRIGS}
    for name, (x, y, w, h) in cells().items():
        it = items[name]
        rgb[y:y + h, x:x + w], alpha[y:y + h, x:x + w], nor[y:y + h, x:x + w] = it["rgb"][:h, :w], it["a"][:h, :w], it["n"][:h, :w]
    away = ndimage.distance_transform_edt(alpha < 0.5, return_distances=False, return_indices=True)
    keep = (alpha > 0.85)[..., None]
    rgb, nor = np.where(keep, rgb, rgb[tuple(away)]), np.where(keep, nor, nor[tuple(away)])      # the rim's colour goes on outside: no pale edge in the small mips
    for (x0, x1), it in ((BARK, bark(np.random.default_rng(7), BARK[1] - BARK[0])), (SHOOT, shoot(np.random.default_rng(8), SHOOT[1] - SHOOT[0]))):
        rgb[:, x0:x1], alpha[:, x0:x1], nor[:, x0:x1] = it["rgb"], it["a"], it["n"]
    rgb[:, BARK[1]:SHOOT[0]], alpha[:, BARK[1]:BARK[1] + 4] = rgb[:, BARK[1] - 1:BARK[1]], 1.0
    OUT.mkdir(parents=True, exist_ok=True)
    Image.fromarray((np.dstack([srgb(rgb), alpha]) * 255 + 0.5).astype(np.uint8), "RGBA").save(OUT / "albedo.png")
    Image.fromarray(((nor * 0.5 + 0.5) * 255 + 0.5).clip(0, 255).astype(np.uint8), "RGB").save(OUT / "normal.png")
    print("tex_ivy: %d leaves, %d sprigs, %.0f%% of the picture filled" % (len(LEAVES), len(SPRIGS), 100 * (alpha > 0.5).mean()))
    if len(sys.argv) > 1:
        a = alpha[..., None]
        lit = rgb * (0.35 + 0.9 * np.clip(nor @ np.array([-0.45, 0.55, 0.70]), 0, 1))[..., None] * 3.0
        Image.fromarray((srgb(lit * a + 0.32 * (1 - a)) * 255).astype(np.uint8)).save(sys.argv[1], quality=92)


if __name__ == "__main__":
    main()
