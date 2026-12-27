#!/usr/bin/env python3
"""Paints tex_tonalite, the pale weathered granite of the Adamello for the named stones, and tex_tonalite_moss, the same rock with the
moss of their north side on it (LORE-1). Deterministic, numpy and PIL only.

    python tools/forge/paint_tonalite.py [--sheet=<file.png>]

Writes assets/forged/textures/tex_tonalite{,_moss}/{albedo,normal,roughness,ao}.png, 1024 x 1024, tiling; a tile is 3 m. The world shader's
triplanar mapping reads v up the stone, so the picture stands on its head, and its water streaks hang down every upright face.
What is in it, from the rock outwards: a light grey ground of feldspar and quartz, black grains of biotite and hornblende, a few dark
round enclaves, rain-washed and grey-filmed patches, crusts of pale and of black lichen, and the black streaks where water runs after
rain. The occlusion map stays at 0.8 and above: from about 0.75 down master_world inks a surface black (ink_crevice), and a boulder in
the open has no such crevices. The mossy rock is the bare one point for point, with cushions on two thirds of it: both lie on a stone by
the same mapping, so no line shows where one side ends and the other begins.
"""
from __future__ import annotations

import sys
from pathlib import Path

import numpy as np
from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parent))
from paint_mood_textures import N, OUT, blur, fnoise, smooth  # noqa: E402

TILE_M = 3.0
PX = N / TILE_M                                                            # pixels per metre


def rgb(hex_text: str) -> np.ndarray:
    return np.array([int(hex_text[i:i + 2], 16) / 255 for i in (1, 3, 5)])


def lay(col: np.ndarray, over: np.ndarray, k: np.ndarray) -> np.ndarray:
    return col * (1 - k[..., None]) + over * k[..., None]


def discs(rng: np.random.Generator, count: int, size: tuple[float, float], flat: float, ragged: np.ndarray, amount: float) -> np.ndarray:
    """0 to 1: how deep inside one of `count` round patches of `size` (least, most) metres a point lies; 0 outside. They wrap round."""
    y, x = np.mgrid[0:N, 0:N]
    out = np.zeros((N, N))
    for _ in range(count):
        r = (size[0] + (size[1] - size[0]) * rng.random() ** 2.2) * 0.5 * PX
        cx, cy, turn, squeeze = rng.uniform(0, N), rng.uniform(0, N), rng.uniform(0, np.pi), rng.uniform(flat, 1.0)
        dx, dy = (x - cx + N / 2) % N - N / 2, (y - cy + N / 2) % N - N / 2
        a, b = dx * np.cos(turn) + dy * np.sin(turn), (dy * np.cos(turn) - dx * np.sin(turn)) / squeeze
        out = np.maximum(out, 1.0 - np.hypot(a, b) / r * (1.0 + amount * (ragged - 0.5)))
    return out


def grains(rng: np.random.Generator, count: int, length: tuple[float, float], thin: tuple[float, float], crowd: np.ndarray) -> np.ndarray:
    """0 to 1: short dark crystals lying every way, thicker where `crowd` is high. Drawn on a grid twice as fine."""
    big = np.zeros((N * 2, N * 2), dtype=np.float32)
    at = rng.uniform(0, N * 2, size=(count, 2))
    keep = rng.random(count) < crowd[(at[:, 1] / 2).astype(int) % N, (at[:, 0] / 2).astype(int) % N]
    long_px = (length[0] + (length[1] - length[0]) * rng.random(count) ** 2) * PX * 2
    wide = rng.uniform(thin[0], thin[1], count)
    turn = rng.uniform(0, np.pi, count)
    dark = rng.uniform(0.6, 1.0, count)
    for i in np.nonzero(keep)[0]:
        a, b = long_px[i] * 0.5, max(long_px[i] * 0.5 * wide[i], 1.0)
        r = int(a) + 2
        gy, gx = np.mgrid[-r:r + 1, -r:r + 1]
        u, v = gx * np.cos(turn[i]) + gy * np.sin(turn[i]), gy * np.cos(turn[i]) - gx * np.sin(turn[i])
        k = np.clip((1.15 - np.maximum(np.abs(u) / a, np.abs(v) / b)) * 4.0, 0, 1) * dark[i]
        ys, xs = (int(at[i, 1]) + gy) % (N * 2), (int(at[i, 0]) + gx) % (N * 2)
        big[ys, xs] = np.maximum(big[ys, xs], k)
    return big.reshape(N, 2, N, 2).mean(axis=(1, 3))


def streaks(rng: np.random.Generator, count: int) -> np.ndarray:
    """0 to 1: ink streaks. Each comes in below nothing in particular, runs down with small bends, as wide as the water had it from
    hand to hand, blotched, and frays out into threads."""
    y, x = np.mgrid[0:N, 0:N]
    wander = (blur(fnoise(rng, 1.7, 1.0, 2.2), 5) - 0.5) * 0.30 * PX
    threads, blotch = fnoise(rng, 0.9, 1.0, 16.0), fnoise(rng, 0.9, 1.0, 2.5)
    broad = blur(fnoise(rng, 1.3, 1.0, 3.0), 3)
    out = np.zeros((N, N))
    for _ in range(count):
        cx, top = rng.uniform(0, N), rng.uniform(0, N)
        half, run = (0.025 + 0.13 * rng.random() ** 1.6) * PX, rng.uniform(0.9, 2.6) * PX
        dx, down = (x + wander - cx + N / 2) % N - N / 2, (y - top) % N
        t = down / run
        across = np.abs(dx) / (half * (0.55 + 0.9 * broad) * (1.0 - 0.35 * np.clip(t, 0, 1)))
        body = 1.0 - smooth(0.25, 1.35, across + 0.8 * (threads - 0.5) + 0.35 * (blotch - 0.5))
        body *= smooth(0.0, 0.30, t + 0.22 * (threads - 0.5) + 0.12 * (blotch - 0.5)) * (1.0 - smooth(0.40, 1.0, t + 0.40 * (threads - 0.5)))
        out = np.maximum(out, body * (0.62 + 0.38 * smooth(0.25, 0.65, blotch)) * rng.uniform(0.55, 1.0))
    return out


def paint() -> tuple[np.ndarray, np.ndarray, np.ndarray, np.ndarray]:
    rng = np.random.default_rng(1564)
    grain, crystal = fnoise(rng, 0.15), fnoise(rng, 0.55)
    ragged, cloud, wide = fnoise(rng, 1.0), fnoise(rng, 1.6), fnoise(rng, 2.0)
    col = lay(np.ones((N, N, 3)) * rgb("#A6A6A1"), rgb("#C6C5BE"), smooth(0.35, 0.8, 0.6 * crystal + 0.4 * grain))
    col = lay(col, rgb("#8C9092"), 0.6 * smooth(0.62, 0.9, fnoise(rng, 0.45)))          # quartz, a shade darker and glassy
    enclave = smooth(0.0, 0.18, discs(rng, 5, (0.05, 0.15), 0.5, ragged, 0.35))
    black = grains(rng, 30000, (0.006, 0.019), (0.35, 0.8), 0.35 + 0.65 * smooth(0.25, 0.75, cloud))
    col = lay(col, rgb("#5D5F60"), 0.75 * enclave)
    col = lay(col, rgb("#2E3031"), 0.88 * black)
    # weather: a grey film in broad patches, washed paler between
    film = smooth(0.35, 0.85, wide)
    col = col * (1.06 - 0.24 * film)[..., None]
    # lichen: pale crusts with a grey rim, small black ones in swarms
    pale = discs(rng, 90, (0.03, 0.34), 0.55, 0.6 * ragged + 0.4 * fnoise(rng, 0.8), 1.3)
    crust = smooth(0.0, 0.10, pale) * (0.55 + 0.45 * smooth(0.25, 0.7, fnoise(rng, 0.7)))
    col = lay(col, rgb("#B9BCAD"), 0.72 * crust)
    col = col * (1.0 - 0.22 * smooth(0.0, 0.05, pale) * (1.0 - smooth(0.05, 0.16, pale)))[..., None]
    spots = smooth(0.0, 0.25, discs(rng, 240, (0.012, 0.055), 0.6, ragged, 0.6)) * smooth(0.45, 0.7, fnoise(rng, 1.4))
    col = lay(col, rgb("#3C3D3A"), 0.8 * spots)
    wet = streaks(rng, 15)
    col = col * (1.0 - 0.62 * wet)[..., None]
    height = 0.30 * crystal + 0.12 * grain + 0.55 * cloud - 0.10 * black + 0.10 * crust + 0.05 * spots
    pits = smooth(0.72, 0.95, fnoise(rng, 0.9))
    height = height - 0.22 * pits
    ao = np.clip(1.0 - 0.55 * np.clip(blur(height, 7) - height, 0, 1) - 0.06 * pits, 0.8, 1.0)
    rough = np.clip(0.88 + 0.06 * crust - 0.10 * wet - 0.05 * black + 0.05 * (grain - 0.5), 0, 1)
    return col[::-1], height[::-1], rough[::-1], ao[::-1]


def moss(rock: np.ndarray, height: np.ndarray, rough: np.ndarray, ao: np.ndarray) -> tuple[np.ndarray, np.ndarray, np.ndarray, np.ndarray]:
    """The same rock under cushions of moss, dense in clumps, in crumbs between them; old tufts dry and grey, young ones darker."""
    rng = np.random.default_rng(1565)
    clump, crumb, tuft, age = fnoise(rng, 1.7, 1.0, 1.4), fnoise(rng, 0.9), fnoise(rng, 0.3), fnoise(rng, 1.8)
    raw = 0.62 * clump + 0.26 * crumb + 0.12 * tuft
    low, high = np.quantile(raw, 0.27), np.quantile(raw, 0.45)
    cover = smooth(low, high, raw)
    green = lay(np.ones((N, N, 3)) * rgb("#59624A"), rgb("#868C70"), smooth(0.3, 0.8, 0.55 * age + 0.45 * tuft))
    green = green * (0.8 + 0.4 * smooth(0.2, 0.8, tuft))[..., None]
    col = lay(rock, green, 0.95 * cover)
    col = col * (1.0 - 0.25 * smooth(0.0, 0.4, cover) * (1.0 - smooth(0.4, 0.9, cover)))[..., None]      # damp rock round a cushion
    height = height * (1.0 - 0.7 * cover) + cover * (0.55 + 0.35 * tuft)
    return col, height, rough * (1.0 - cover) + 0.97 * cover, np.maximum(ao - 0.05 * cover * (1.0 - tuft), 0.8)


def main() -> None:
    bare = paint()
    write("tex_tonalite", *bare)
    write("tex_tonalite_moss", *moss(*bare))


def write(name: str, col: np.ndarray, height: np.ndarray, rough: np.ndarray, ao: np.ndarray) -> None:
    folder = OUT / name
    folder.mkdir(parents=True, exist_ok=True)
    gx, gy = ((np.roll(height, -1, a) - np.roll(height, 1, a)) * 3.2 for a in (1, 0))
    n = np.stack([-gx, -gy, np.ones_like(gx)], -1)                          # rows run up the stone, and so does the map's green
    n /= np.linalg.norm(n, axis=-1, keepdims=True)
    for key, a in (("albedo", col), ("normal", n * 0.5 + 0.5), ("roughness", rough), ("ao", ao)):
        Image.fromarray((np.clip(a, 0, 1) * 255 + 0.5).astype(np.uint8)).save(folder / (key + ".png"))
    linear = np.where(col <= 0.04045, col / 12.92, ((np.clip(col, 0, 1) + 0.055) / 1.055) ** 2.4)
    print("[paint] %s mean linear luma %.3f, ao least %.2f" % (name, (linear @ np.array([0.2126, 0.7152, 0.0722])).mean(), ao.min()))
    for a in sys.argv[1:]:
        if a.startswith("--sheet="):
            sheet = Image.new("RGB", (N * 2, N * 2))
            for i, key in enumerate(("albedo", "normal", "roughness", "ao")):
                sheet.paste(Image.open(folder / (key + ".png")).convert("RGB"), ((i % 2) * N, (i // 2) * N))
            sheet.save(a[8:].replace(".png", "_%s.png" % name))


if __name__ == "__main__":
    main()
