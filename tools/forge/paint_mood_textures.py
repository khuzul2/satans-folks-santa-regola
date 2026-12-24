#!/usr/bin/env python3
"""Paints the texture sets tex_thatch and tex_hide of the mood plan (MOOD-7, MOOD-8). Tiling, deterministic, numpy and PIL only.

    python tools/forge/paint_mood_textures.py [thatch] [hide]

Writes assets/forged/textures/tex_{thatch,hide}/{albedo,normal,roughness,ao}.png (1024). One thatch tile is 1.6 m; its straw runs along v.
"""
from __future__ import annotations

import sys
from pathlib import Path

import numpy as np
from PIL import Image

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


if __name__ == "__main__":
    want = sys.argv[1:] or ["thatch", "hide"]
    if "thatch" in want:
        thatch()
    if "hide" in want:
        hide()
