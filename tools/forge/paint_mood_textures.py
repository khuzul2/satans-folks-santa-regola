#!/usr/bin/env python3
"""Paints tex_thatch, tex_hide, tex_pine_bark and the bough strips tex_pine_needles of the mood plan (MOOD-7, MOOD-8, MOOD-10). Deterministic, numpy and PIL only.

    python tools/forge/paint_mood_textures.py [thatch] [hide] [pine_bark] [needles]

Writes, all 1024 x 1024, under assets/forged/textures/:
  tex_{thatch,hide,pine_bark}/{albedo,normal,roughness,ao}.png   tiling; a thatch tile is 1.6 m with its straw along v, a bark tile goes once
                                                                 round the trunk and is 3 m high
  tex_pine_needles/albedo.png                                    four strips side by side with alpha, not tiling
"""
from __future__ import annotations

import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "assets" / "forged" / "textures"
N = 1024


def fnoise(rng: np.random.Generator, beta: float, sx: float = 1.0, sy: float = 1.0) -> np.ndarray:
    """Tiling noise with a 1/f^beta spectrum, 0 to 1. sx, sy > 1 stretch it along x or y."""
    fy, fx = np.meshgrid(np.fft.fftfreq(N) * N * sy, np.fft.fftfreq(N) * N * sx, indexing="ij")
    f = np.hypot(fx, fy)
    f[0, 0] = 1.0
    amp = f ** (-beta)
    amp[0, 0] = 0.0
    a = np.fft.ifft2(np.fft.fft2(rng.normal(size=(N, N))) * amp).real
    lo, hi = np.percentile(a, [1, 99])
    return np.clip((a - lo) / (hi - lo), 0, 1)


def blur(a: np.ndarray, s: float) -> np.ndarray:
    fy, fx = np.meshgrid(np.fft.fftfreq(N), np.fft.fftfreq(N), indexing="ij")
    return np.fft.ifft2(np.fft.fft2(a) * np.exp(-2 * (np.pi * s) ** 2 * (fx ** 2 + fy ** 2))).real


def smooth(a: float, b: float, x: np.ndarray) -> np.ndarray:
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def ramp(t: np.ndarray, stops: list[tuple[float, str]]) -> np.ndarray:
    xs = [s[0] for s in stops]
    cs = np.array([[int(s[1][i:i + 2], 16) / 255 for i in (1, 3, 5)] for s in stops])
    return np.stack([np.interp(t, xs, cs[:, k]) for k in range(3)], -1)


def save(name: str, albedo: np.ndarray, height: np.ndarray, rough: np.ndarray, strength: float) -> None:
    d = OUT / name
    d.mkdir(parents=True, exist_ok=True)
    gx = (np.roll(height, -1, 1) - np.roll(height, 1, 1)) * strength
    gy = (np.roll(height, -1, 0) - np.roll(height, 1, 0)) * strength
    n = np.stack([-gx, gy, np.ones_like(gx)], -1)                      # image rows go down, the normal map is Y up (OpenGL)
    n /= np.linalg.norm(n, axis=-1, keepdims=True)
    ao = np.clip(1.0 - 2.2 * np.clip(blur(height, 9) - height, 0, 1), 0.25, 1.0)
    for key, a in (("albedo", albedo * (0.72 + 0.28 * ao[..., None])), ("normal", n * 0.5 + 0.5), ("roughness", rough), ("ao", ao)):
        Image.fromarray((np.clip(a, 0, 1) * 255 + 0.5).astype(np.uint8)).save(d / (key + ".png"))
    print("[paint]", name, "mean albedo %.3f" % albedo.mean())


def thatch() -> None:
    rng = np.random.default_rng(71)
    y, x = np.mgrid[0:N, 0:N] / N
    warp = (fnoise(rng, 1.8, 1, 1) - 0.5) * 0.05
    xi = ((x + warp) % 1.0 * N).astype(int) % N
    yi = np.arange(N)[:, None]
    fine, mid = fnoise(rng, 0.55, 1.0, 26.0), fnoise(rng, 0.9, 1.0, 12.0)
    straw = 0.55 * fine[yi, xi] + 0.45 * mid[yi, xi]
    # Two soft courses per tile, each with a ragged cut lower edge that throws a small shadow on the next one.
    edge = (fnoise(rng, 0.8, 1.0, 40.0) - 0.5) * 0.42 + (fnoise(rng, 1.5, 1.0, 40.0) - 0.5) * 0.40
    c = (y * 2 + edge) % 1.0                                            # 0 at the top of a course, 1 at its cut end
    height = straw * 0.72 + 0.28 * c ** 2.0
    shade = 1.0 - 0.30 * np.exp(-c / 0.07)
    old = fnoise(rng, 1.9, 1.0, 2.0)
    col = ramp(np.clip(straw * 0.90 + 0.10 * c, 0, 1), [(0.0, "#17140F"), (0.35, "#3A3327"), (0.62, "#5F5644"), (0.85, "#7D735E"), (1.0, "#968C76")])
    wet = smooth(0.35, 0.95, old)[..., None]
    col = col * (1 - 0.06 * wet)
    # Wet runs and moss that repeat with the tile gave it away: the shader lays them over the whole roof (inc/house_age).
    moss = 0.08 * smooth(0.60, 0.95, fnoise(rng, 1.6) * 0.75 + 0.25 * straw)[..., None]
    col = col * (1 - 0.75 * moss) + np.array([0.155, 0.175, 0.115]) * (0.55 + 0.75 * straw[..., None]) * 0.75 * moss
    save("tex_thatch", col * shade[..., None], height, 0.98 - 0.18 * wet[..., 0], 9.0)


def hide() -> None:
    rng = np.random.default_rng(72)
    soft, mid, fine = fnoise(rng, 1.9), fnoise(rng, 1.3), fnoise(rng, 0.5)
    t = 0.55 * soft + 0.35 * mid + 0.10 * fine
    col = ramp(t, [(0.0, "#200302"), (0.35, "#4C0604"), (0.6, "#6E0906"), (0.85, "#860D09"), (1.0, "#96140E")])
    ridge = 1.0 - np.abs(fnoise(rng, 1.35) * 2 - 1)                      # veins and membranes
    vein = smooth(0.93, 0.99, ridge)
    fat = 0.7 * smooth(0.76, 0.96, fnoise(rng, 1.5, 1.0, 2.0)) * (0.6 + 0.4 * fine)
    col = col * (1 - 0.55 * vein[..., None])
    col = col * (1 - 0.6 * fat[..., None]) + np.array([0.46, 0.24, 0.18]) * 0.6 * fat[..., None]
    height = 0.6 * mid + 0.15 * fine + 0.25 * fat - 0.12 * vein
    save("tex_hide", col, height, 0.62 - 0.22 * smooth(0.4, 0.8, soft) + 0.15 * fat, 5.0)


def pine_bark() -> None:
    """Bark of the tall pines (MOOD-10). u goes once round the trunk, v is 3 m: long furrows, one side paler and streaked by the rain."""
    rng = np.random.default_rng(73)
    y, x = np.mgrid[0:N, 0:N] / N
    warp = (fnoise(rng, 1.7, 1.0, 1.5) - 0.5) * 0.06
    xi = ((x + warp) % 1.0 * N).astype(int) % N
    yi = np.arange(N)[:, None]
    # two sets of long furrows that wander, part and meet again
    a = np.abs(np.sin(np.pi * (26 * x + 2.6 * blur(fnoise(rng, 1.5, 1.0, 5.0), 9) + 0.35 * fnoise(rng, 0.9, 1.0, 8.0))))
    b = np.abs(np.sin(np.pi * (15 * x + 2.4 * blur(fnoise(rng, 1.5, 1.0, 4.0), 9) + 0.4 * fnoise(rng, 0.9, 1.0, 8.0) + 0.37)))
    plates = smooth(0.10, 0.85, a) * (0.35 + 0.65 * smooth(0.05, 0.40, b))
    plates = plates * (0.62 + 0.38 * smooth(0.25, 0.70, fnoise(rng, 1.2, 1.0, 2.0))) + 0.20 * smooth(0.55, 0.85, fnoise(rng, 1.3, 1.0, 3.0))
    crack = 0.6 * smooth(0.93, 1.0, 1.0 - np.abs(fnoise(rng, 1.4, 7.0, 1.0) * 2 - 1)) * plates    # short cross cracks between the plates
    fine = fnoise(rng, 0.8, 1.0, 14.0)[yi, xi]
    height = np.clip(0.75 * plates + 0.25 * fine - 0.35 * crack, 0, 1)
    col = ramp(height, [(0.0, "#2A241F"), (0.30, "#3B332C"), (0.60, "#54493F"), (0.85, "#6B6055"), (1.0, "#7F7367")])
    d = np.abs((x + (fnoise(rng, 1.9, 2.0, 1.0) - 0.5) * 0.25 - 0.35 + 0.5) % 1.0 - 0.5)       # distance from the pale side
    pale = 1.0 - smooth(0.06, 0.24, d)
    streak = smooth(0.52, 0.80, fnoise(rng, 0.9, 1.0, 40.0)) * smooth(0.10, 0.30, d + 0.12)
    col = col * (0.80 + 0.45 * pale * (0.35 + 0.65 * plates))[..., None]
    col = col * (1 - 0.55 * streak)[..., None]
    lichen = smooth(0.70, 0.92, fnoise(rng, 1.3)) * plates * (1 - pale) * 0.35
    col = col * (1 - lichen[..., None]) + np.array([0.44, 0.42, 0.36]) * lichen[..., None]
    save("tex_pine_bark", col, height, 0.96 - 0.22 * streak, 7.0)


def needles() -> None:
    """Boughs of the tall pines (MOOD-10), four strips side by side, root at the top: two seen from above, one hanging fringe
    (its wood runs along the left edge, twigs hang to the right), one nearly dead."""
    n, over = 1024, 2
    rng = np.random.default_rng(74)
    im = Image.new("RGBA", (n * over, n * over), (58, 62, 50, 0))
    dr = ImageDraw.Draw(im)
    w = n * over // 4

    def twig(x0: float, y0: float, ang: float, ln: float, col: int, live: float, wood: float) -> None:
        """A bent twig from (x0, y0); ang from straight down the strip; needles stand along it, forward."""
        steps = max(4, int(ln / 7))
        px, py, a = x0, y0, ang
        bend = rng.uniform(-0.5, 0.5) / steps
        lo, hi = col * w + 6, (col + 1) * w - 6
        for i in range(steps):
            t = i / steps
            qx, qy = px + np.sin(a) * ln / steps, py + np.cos(a) * ln / steps
            if not (lo < qx < hi and 0 <= qy < n * over - 8):
                break
            dr.line((px, py, qx, qy), fill=(52, 42, 33, 255), width=max(3, int(wood * (1 - 0.7 * t))))
            for side in (-1, 1):
                if rng.random() > live * (0.45 + 0.75 * t):
                    continue
                b = a + side * rng.uniform(0.35, 0.95)
                nl = rng.uniform(26, 50) * (1.0 - 0.35 * t)
                ex, ey = np.clip(px + np.sin(b) * nl, lo, hi), min(py + np.cos(b) * nl, n * over - 4)
                g = rng.uniform(0.62, 1.12) * (0.72 + 0.40 * t)
                dr.line((px, py, ex, ey), fill=(int(82 * g), int(92 * g), int(72 * g), 255), width=5 if rng.random() < 0.6 else 4)
            px, py, a = qx, qy, a + bend

    for col, live in ((0, 0.95), (1, 0.80), (3, 0.10)):
        cx, y = (col + 0.5) * w, 0.0
        wood = 15.0 if col != 3 else 13.0
        sway = rng.uniform(0, 6.28)
        pts = [(cx + 16 * np.sin(sway + 5 * t) * t, t * n * over * 0.90) for t in np.linspace(0, 1, 40)]
        for i in range(39):
            dr.line((*pts[i], *pts[i + 1]), fill=(50, 40, 32, 255), width=int(wood * (1 - 0.75 * i / 39)) + 3)
        for i in range(3, 40):
            t = i / 39
            for side in (-1, 1):
                if rng.random() < (0.16 if col != 3 else 0.55):
                    continue                                             # a lost twig: sky shows through
                reach = (0.30 + 0.95 * t) if t < 0.55 else (1.55 - 1.15 * t)
                twig(*pts[i], side * rng.uniform(0.55, 1.05), w * 0.62 * reach * rng.uniform(0.45, 1.1), col, live, 7)
        twig(*pts[-1], 0.0, 0.08 * n * over, col, live, 6)
    x0 = 2 * w + 14
    dr.line((x0, 0, x0, n * over * 0.94), fill=(50, 40, 32, 255), width=9)
    y = 40.0
    while y < n * over * 0.93:
        t = y / (n * over)
        reach = (0.45 + 0.9 * t) if t < 0.5 else (1.5 - 1.2 * t)
        if rng.random() > 0.12:
            twig(x0, y, rng.uniform(1.15, 1.60), w * 0.92 * reach * rng.uniform(0.30, 1.05), 2, 0.9, 6)
        y += rng.uniform(26, 62)
    im = np.asarray(im, dtype=np.float32) / 255.0
    a = im[..., 3].reshape(n, over, n, over).mean((1, 3))
    rgb = (im[..., :3] * im[..., 3:]).reshape(n, over, n, over, 3).sum((1, 3)) / np.maximum(im[..., 3].reshape(n, over, n, over).sum((1, 3)), 1e-6)[..., None]
    mean = (rgb * a[..., None]).sum((0, 1)) / a.sum()
    # transparent texels take the colour of the needles around them, so that small mip levels get no dark rim
    known = a > 0.02
    fill = np.where(known[..., None], rgb, 0.0)
    weight = known.astype(np.float32)
    acc, cnt = fill.copy(), weight.copy()
    for s in (1, 2, 4, 8, 16):
        for ax in (0, 1):
            acc = acc + np.roll(acc, s, ax) + np.roll(acc, -s, ax)
            cnt = cnt + np.roll(cnt, s, ax) + np.roll(cnt, -s, ax)
    soft = np.where(cnt[..., None] > 0, acc / np.maximum(cnt, 1e-6)[..., None], mean)
    rgb = np.where(known[..., None], rgb, soft)
    out = (np.clip(np.dstack([rgb, a]), 0, 1) * 255 + 0.5).astype(np.uint8)
    (OUT / "tex_pine_needles").mkdir(parents=True, exist_ok=True)
    Image.fromarray(out, "RGBA").save(OUT / "tex_pine_needles" / "albedo.png")
    print("[paint] tex_pine_needles cover %.3f mean %s" % ((a > 0.5).mean(), mean.round(3)))


if __name__ == "__main__":
    want = sys.argv[1:] or ["thatch", "hide", "pine_bark", "needles"]
    if "thatch" in want:
        thatch()
    if "hide" in want:
        hide()
    if "pine_bark" in want:
        pine_bark()
    if "needles" in want:
        needles()
