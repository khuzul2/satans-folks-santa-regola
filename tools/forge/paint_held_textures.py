#!/usr/bin/env python3
"""Textures of the wood and leather in the player's hands (P3-X): assets/forged/textures/{tex_ash,tex_ash_long,tex_leather}/.

A haft is seen from 40 cm, so the world sets do not serve: tex_planks wraps its plank seams round a shaft as rings, tex_cloth is a grey weave.
  tex_ash       Poly Haven rough_wood (CC0, already in assets/library): one continuous board, no seams. A light paint filter, the board's large stains
                evened out, graded to aged grey ash. The grain runs along V, which object-space triplanar lays along a shaft standing on Y.
  tex_ash_long  the same, transposed (grain along U): for pieces that lie along Z (the crossbow's stock, a bolt).
  tex_darkwood  the same board as a dark, dirty branch: the grain flows round painted knots, dirt sits in patches and along the grain (club, buckler).
  tex_leather   made here from noise: worn dark hide with creases, darkened by grease and paler where it is rubbed.
P3-X3: hardly any colour of their own (saturation under 15 %, art-direction.md 2.1): only the light of a flame colours what the hands hold.
Deterministic (fixed seed, no clock), 512 x 512, all tile. Writes albedo, normal (OpenGL), roughness and ao, and assets/forged/textures/held_report.json.
Usage: python tools/forge/paint_held_textures.py
"""
from __future__ import annotations

import hashlib
import json
from pathlib import Path

import numpy as np
from PIL import Image

import paint_textures as pt

OUT = Path(pt.OUT)
SIZE = 512
SEED = 20261222
ASH_SRGB = np.array([0.300, 0.285, 0.265])       # aged grey ash, mean colour
ASH_CONTRAST = 0.85                            # share of the board's own light and dark that is kept
DARKWOOD_SRGB = np.array([0.175, 0.165, 0.152])  # dirty old oak, mean colour
KNOTS = 9
LEATHER_SRGB = np.array([0.200, 0.189, 0.176])    # worn dark hide, mean colour
LEATHER_RUBBED = np.array([0.280, 0.264, 0.246])
LEATHER_GREASE = np.array([0.110, 0.103, 0.096])


def noise(rng: np.random.Generator, cells_y: int, cells_x: int) -> np.ndarray:
    """Smooth value noise in 0..1 that tiles."""
    grid = rng.random((cells_y, cells_x))
    y = np.arange(SIZE) * cells_y / SIZE
    x = np.arange(SIZE) * cells_x / SIZE
    y0, x0 = y.astype(int), x.astype(int)
    fy, fx = (y - y0)[:, None], (x - x0)[None, :]
    fy, fx = fy * fy * (3 - 2 * fy), fx * fx * (3 - 2 * fx)
    y1, x1 = (y0 + 1) % cells_y, (x0 + 1) % cells_x
    top = grid[y0][:, x0] * (1 - fx) + grid[y0][:, x1] * fx
    low = grid[y1][:, x0] * (1 - fx) + grid[y1][:, x1] * fx
    return top * (1 - fy) + low * fy


def fbm(rng: np.random.Generator, cells: int, octaves: int) -> np.ndarray:
    total, amp, norm = np.zeros((SIZE, SIZE)), 1.0, 0.0
    for k in range(octaves):
        total += amp * noise(rng, cells << k, cells << k)
        norm += amp
        amp *= 0.55
    return total / norm


def creases(rng: np.random.Generator, count: int, warp: float) -> np.ndarray:
    """0..1, 1 on the borders of warped cells: the grain and the creases of a hide. Tiles."""
    pts = rng.random((count, 2)) * SIZE
    gy, gx = np.mgrid[0:SIZE, 0:SIZE].astype(float)
    gy = gy + (fbm(rng, 6, 3) - 0.5) * warp
    gx = gx + (fbm(rng, 6, 3) - 0.5) * warp
    near = np.full((SIZE, SIZE), 1e9)
    second = np.full((SIZE, SIZE), 1e9)
    for py, px in pts:
        dy = np.abs(gy - py) % SIZE
        dx = np.abs(gx - px) % SIZE
        d = np.hypot(np.minimum(dy, SIZE - dy), np.minimum(dx, SIZE - dx))
        second = np.where(d < near, near, np.minimum(second, d))
        near = np.minimum(near, d)
    return np.exp(-(((second - near) / 2.2) ** 2))


def normal_of(height: np.ndarray, strength: float) -> np.ndarray:
    dx = (np.roll(height, -1, 1) - np.roll(height, 1, 1)) * strength
    dy = (np.roll(height, -1, 0) - np.roll(height, 1, 0)) * strength
    n = np.stack([-dx, dy, np.ones_like(height)], -1)          # OpenGL: +Y up, image rows run down
    return n / np.linalg.norm(n, axis=-1, keepdims=True)


def to8(a: np.ndarray) -> np.ndarray:
    return (np.clip(a, 0.0, 1.0) * 255 + 0.5).astype(np.uint8)


def ash() -> dict[str, np.ndarray]:
    def load(kind: str) -> np.ndarray:
        im = Image.open(pt.find("polyhaven", "rough-wood", kind)).convert("RGB").resize((SIZE, SIZE), Image.Resampling.BOX)
        return np.asarray(im)
    lum = pt.kuwahara(load("albedo").astype(np.float32) / 255.0, 1) @ np.array([0.299, 0.587, 0.114], dtype=np.float32)
    rel = lum / pt.gauss(lum, 40.0)                               # the board's knots and stains would each be a dark ring on a thin shaft
    rel = np.clip(1.0 + (rel - rel.mean()) * ASH_CONTRAST, 0.45, 1.5)
    rng = np.random.default_rng(SEED)
    hue = (noise(rng, 2, 24) - 0.5)[..., None]                     # streaks along the grain: some greyer, some browner
    grey = ASH_SRGB.mean()
    base = grey + (ASH_SRGB - grey) * (1.0 + 0.7 * hue)
    arm = load("arm").astype(np.float32) / 255.0
    n = pt.paint_normal(load("normal-gl"))
    return {"albedo": to8(base * rel[..., None]), "normal": n, "roughness": to8(0.72 + 0.28 * arm[..., 1]), "ao": to8(arm[..., 0])}


def darkwood() -> dict[str, np.ndarray]:
    def load(kind: str) -> np.ndarray:
        im = Image.open(pt.find("polyhaven", "rough-wood", kind)).convert("RGB").resize((SIZE, SIZE), Image.Resampling.BOX)
        return np.asarray(im)
    rng = np.random.default_rng(SEED + 2)
    lum = pt.kuwahara(load("albedo").astype(np.float32) / 255.0, 1) @ np.array([0.299, 0.587, 0.114], dtype=np.float32)
    rel = lum / pt.gauss(lum, 40.0)
    gy, gx = np.mgrid[0:SIZE, 0:SIZE].astype(float)
    shift = np.zeros((SIZE, SIZE))
    knot, ring = np.zeros((SIZE, SIZE)), np.zeros((SIZE, SIZE))
    for i in range(KNOTS):                                         # one in each of nine rows and columns, so that every side of a shaft shows some
        ky = (i + rng.uniform(0.2, 0.8)) * SIZE / KNOTS
        kx = ((i * 4) % KNOTS + rng.uniform(0.2, 0.8)) * SIZE / KNOTS
        size = rng.uniform(9.0, 19.0)
        dy = (gy - ky + SIZE / 2) % SIZE - SIZE / 2
        dx = (gx - kx + SIZE / 2) % SIZE - SIZE / 2
        d = np.hypot(dx, dy / 1.5) / size
        shift -= np.sign(dx) * np.minimum(np.abs(dx), size) * np.exp(-((dy / (2.6 * size)) ** 2)) * np.exp(-np.maximum(np.abs(dx) - size, 0.0) / (1.6 * size))
        inside = np.clip((1.15 - d) * 5.0, 0.0, 1.0)
        knot = np.maximum(knot, inside)
        ring = np.where(inside > 0.0, 0.5 + 0.5 * np.cos(d * 11.0 + rng.uniform(0.0, 6.28)), ring)
    sx = np.mod(gx + shift, SIZE)                                  # the grain parts round a knot
    x0 = sx.astype(int) % SIZE
    fx = sx - np.floor(sx)
    rows = np.arange(SIZE)[:, None]

    def flow(a: np.ndarray) -> np.ndarray:
        f = fx[..., None] if a.ndim == 3 else fx
        return a[rows, x0] * (1.0 - f) + a[rows, (x0 + 1) % SIZE] * f
    streak = flow(noise(rng, 3, 72)) * 0.6 + flow(noise(rng, 5, 150)) * 0.4      # painted fibres along V
    crack = np.clip((flow(noise(rng, 4, 60)) - 0.80) * 9.0, 0.0, 1.0)
    dirt = np.clip((fbm(rng, 3, 4) - 0.47) * 4.5, 0.0, 1.0)
    rel = np.clip(1.0 + (flow(rel) - rel.mean()) * 1.1 + (streak - 0.5) * 0.65, 0.4, 1.7)
    hue = (flow(noise(rng, 2, 30)) - 0.5)[..., None]
    grey = DARKWOOD_SRGB.mean()
    col = (grey + (DARKWOOD_SRGB - grey) * (1.0 + 0.8 * hue)) * rel[..., None]
    col = col * (1.0 - 0.45 * knot * (0.55 + 0.45 * ring))[..., None]
    col = col * (1.0 - 0.55 * crack)[..., None]
    col = col + (np.array([0.084, 0.080, 0.074]) - col) * (0.62 * dirt)[..., None]
    height = 0.8 * (rel - 1.0) - 1.6 * crack + knot * (0.5 + 0.5 * ring)
    return {"albedo": to8(col), "normal": to8(normal_of(height, 1.1) * 0.5 + 0.5),
            "roughness": to8(0.86 + 0.10 * dirt - 0.06 * knot), "ao": to8(1.0 - 0.55 * crack - 0.25 * knot * ring)}


def transposed(maps: dict[str, np.ndarray]) -> dict[str, np.ndarray]:
    out = {k: np.ascontiguousarray(np.swapaxes(v, 0, 1)) for k, v in maps.items()}
    n = out["normal"].copy()
    out["normal"][..., 0], out["normal"][..., 1] = 255 - n[..., 1], 255 - n[..., 0]      # image rows run down, V runs up
    return out


def leather() -> dict[str, np.ndarray]:
    rng = np.random.default_rng(SEED + 1)
    grain = creases(rng, 2200, 26.0)
    fold = creases(rng, 26, 130.0)
    blot, rub, fine = fbm(rng, 4, 4), fbm(rng, 6, 4), fbm(rng, 48, 2)
    rub_k = np.clip((rub - 0.52) * 5.0, 0.0, 1.0)[..., None]
    grease_k = np.clip((0.47 - blot) * 5.0, 0.0, 1.0)[..., None]
    col = LEATHER_SRGB * (1.0 + 0.35 * (blot - 0.5) + 0.25 * (fine - 0.5))[..., None]
    col = col + (LEATHER_RUBBED - col) * rub_k * 0.6
    col = col + (LEATHER_GREASE - col) * grease_k * 0.5
    col = col * (1.0 - 0.05 * grain - 0.22 * fold)[..., None]
    height = -(0.12 * grain + 1.0 * fold) + 0.35 * fine
    return {"albedo": to8(col), "normal": to8(normal_of(height, 0.9) * 0.5 + 0.5),
            "roughness": to8(0.80 + 0.12 * grain + 0.10 * (0.5 - rub_k[..., 0])), "ao": to8(1.0 - 0.15 * grain - 0.3 * fold)}


def main() -> None:
    wood = ash()
    report: dict[str, dict] = {}
    for name, maps in (("tex_ash", wood), ("tex_ash_long", transposed(wood)), ("tex_leather", leather()), ("tex_darkwood", darkwood())):
        files = {}
        for kind, a in maps.items():
            p = OUT / name / (kind + ".png")
            pt.save_png(a, str(p))
            files[kind + ".png"] = hashlib.sha256(p.read_bytes()).hexdigest()
        mean = maps["albedo"].reshape(-1, 3).mean(0) / 255.0
        report[name] = {"source": "made" if name == "tex_leather" else "polyhaven/rough-wood (CC0)", "size": SIZE,
                        "mean_albedo_srgb": [round(float(c), 3) for c in mean], "outputs_sha256": files}
        print(name, report[name]["mean_albedo_srgb"])
    (OUT / "held_report.json").write_text(json.dumps(report, indent=2, sort_keys=True) + "\n", encoding="utf-8", newline="\n")


if __name__ == "__main__":
    main()
