#!/usr/bin/env python3
"""Pictures of bare twigs for tools/forge/build_bare_trees.py:

  assets/forged/textures/tex_bare_twigs/albedo.webp    dead fir branches and sprays of a bare broad-leaved tree, from above and from the side
  content_src/models/bare_twigs.json                  where each picture lies and what it spans in metres

    python tools/forge/bare_source.py

All of it is grown here and by bare_growth.py; numpy and PIL only, deterministic. Every twig is drawn as a line at least THIN pixels wide,
because a truer one falls through the alpha cut.
"""
from __future__ import annotations

import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

sys.path.insert(0, str(Path(__file__).resolve().parent))
from bare_growth import Noise, chains, grow, radii, unit  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
OUT_TEX = ROOT / "assets/forged/textures/tex_bare_twigs/albedo.webp"
OUT_JSON = ROOT / "content_src/models/bare_twigs.json"
SIZE, PPM, PAD, FINE = 2048, 360, 8, 4           # atlas pixels, pixels per metre, pixels between two pictures, supersampling
THIN = 2.6                                       # pixels
FIRS, SPRAYS = 5, 7
MEAN = np.array([0.100, 0.088, 0.076])           # linear mean of the twigs; the materials' tints are made for it

Wood = list[tuple[np.ndarray, np.ndarray]]       # lines and their radii


def smooth(line: np.ndarray) -> np.ndarray:
    out = line.copy()
    if len(line) > 2:
        out[1:-1] = line[1:-1] * 0.5 + (line[:-2] + line[2:]) * 0.25
    return out


def fir(n: int) -> tuple[Wood, float]:
    """A dead fir branch: a comb of dry twigs on both sides, hanging, many of them broken off."""
    rng = np.random.default_rng(100 + n)
    noise, length = Noise(rng), (2.0, 1.75, 1.45, 1.1, 0.85)[n]

    def twig(start: np.ndarray, way: np.ndarray, long: float, r: float, sag: float, bits: int) -> np.ndarray:
        t = np.linspace(0, 1, bits)[:, None]
        q = start + way * long * t - np.array([0, 0, sag * long]) * t ** 2
        return q + noise(q, 0.35) * 0.02 * long * t

    main = twig(np.zeros(3), np.array([1.0, 0, 0]), length, 0.0, 0.05, 25)
    wood: Wood = [(main, np.linspace(0.0105, 0.0026, 25))]
    s, side = 0.10 * length, 1
    while s < length * 0.985:
        s += rng.uniform(0.022, 0.05)
        side = -side if rng.random() < 0.8 else side
        far = s / length
        if far > 0.99 or rng.random() < 0.20 + 0.35 * (1 - far):                  # lost
            continue
        long = min(0.46 * length * (1.03 - far) ** 0.75 * min(1.0, 0.35 + far * 2.2), 0.62) * rng.uniform(0.55, 1.0)
        a = np.radians(rng.uniform(48, 66))
        at = np.array([np.interp(s, np.linspace(0, length, 25), main[:, i]) for i in range(3)])
        q = twig(at, np.array([np.cos(a), side * np.sin(a), rng.uniform(-0.16, 0.08)]), long, 0.0, rng.uniform(0.15, 0.5), 9)
        whole = 9 if rng.random() < 0.6 else rng.integers(3, 8)
        wood.append((q[:whole], np.linspace(0.0040, 0.0021, 9)[:whole]))
        u, turn = 0.05, 1
        while u < long * (whole - 1) / 8:                                              # and the twigs of the twigs
            u += rng.uniform(0.02, 0.045)
            turn = -turn
            if rng.random() < 0.42 or u > long * (whole - 1) / 8:
                continue
            b = a + turn * np.radians(rng.uniform(38, 58))
            at = np.array([np.interp(u, np.linspace(0, long, 9), q[:, i]) for i in range(3)])
            small = twig(at, np.array([np.cos(b), side * np.sin(b), rng.uniform(-0.2, 0.05)]), min(0.45 * (long - u) + 0.02, 0.16) * rng.uniform(0.4, 1.0), 0.0, rng.uniform(0.2, 0.7), 4)
            wood.append((small, np.linspace(0.0024, 0.0020, 4)))
    return wood, length


def spray(n: int) -> tuple[Wood, float]:
    """The last metre and a bit of a broad-leaved branch: crooked twigs that part again and again, with gaps and a ragged rim."""
    rng = np.random.default_rng(500 + n)
    noise, length, open_ = Noise(rng), 1.12 + 0.05 * (n % 4), 0.62 + 0.07 * (n % 3)
    stem = np.stack([np.linspace(0, 0.14, 5), np.zeros(5), np.zeros(5)], 1)
    room = rng.uniform([0.08, -0.6, -0.3], [1.2, 0.6, 0.3], (16000, 3))
    far, turn = np.hypot(room[:, 0], room[:, 1]), np.arctan2(room[:, 1], room[:, 0])
    rim = length * (1.0 - 0.45 * (np.abs(turn) / open_) ** 2) * (1 + 0.55 * noise(np.stack([turn * 2.2, turn * 0, turn * 0], 1), 0.8)[:, 0])
    room = room[(np.abs(turn) < open_) & (far < rim) & (np.abs(room[:, 2]) < 0.05 + 0.17 * np.sin(np.pi * np.clip(far / length, 0, 1)))]
    room = room[noise(room, 0.30)[:, 0] > -0.12][:430]
    pos, parent = grow(stem, room, 0.024, 0.45, 0.050, rng, 0.42, np.array([0.05, 0.0, 0.03]))
    out = np.clip(pos[:, :1] / 0.3, 0, 1)
    pos = pos + noise(pos, 0.38) * 0.030 * out
    r = radii(parent, 0.0020, 2.45)
    r *= 0.0085 / r[0]
    return [(smooth(smooth(pos[c])), np.maximum(r[c] if i == 0 else np.r_[r[c[1]], r[c[1:]]], 0.0020)) for i, c in enumerate(chains(parent, r))], float(pos[:, 0].max())


def draw(wood: Wood, across: int, box: tuple[float, float, float], size: tuple[int, int], seed: int) -> np.ndarray:
    """Seen along the axis that is neither the first nor `across`. box: end, low, high in metres."""
    rng, deep, k = np.random.default_rng(seed), 3 - across, PPM * FINE
    im = Image.new("RGBA", (size[0] * FINE, size[1] * FINE), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    parts = []
    for line, r in wood:
        tone = rng.uniform(0.78, 1.16)
        for i in range(len(line) - 1):
            parts.append(((line[i, deep] + line[i + 1, deep]) / 2 * (1 if across == 1 else -1), line[i], line[i + 1], (r[i] + r[i + 1]) / 2, tone))
    lo, hi = min(p[0] for p in parts), max(p[0] for p in parts)
    for depth, a, b, r, tone in sorted(parts, key=lambda p: p[0]):
        tone *= 0.62 + 0.38 * (depth - lo) / (hi - lo + 1e-6)                    # what lies behind the rest is darker
        w = max(2 * r * k, THIN * FINE)
        at = [((p[0]) * k, (box[2] - p[across]) * k) for p in (a, b)]
        for part, shift, light in ((1.0, 0.0, 0.62), (0.66, -0.13, 0.95), (0.30, -0.22, 1.32)):    # round: dark under, light on top
            v = int(np.clip(118 * tone * light, 0, 255))
            q = [(x, y + shift * w) for x, y in at]
            d.line(q, fill=(v, v, v, 255), width=max(1, round(w * part)))
            for x, y in q:
                h = w * part / 2
                d.ellipse((x - h, y - h, x + h, y + h), fill=(v, v, v, 255))
    f = np.asarray(im, dtype=np.float32).reshape(size[1], FINE, size[0], FINE, 4) / 255
    a = f[..., 3:]
    cover = a.mean((1, 3))
    return np.dstack([(f[..., :3] * a).mean((1, 3)) / np.maximum(cover, 1e-4), cover])


def main() -> None:
    items = [("fir", *fir(n)) for n in range(FIRS)] + [("spray", *spray(n)) for n in range(SPRAYS)]
    atlas = np.zeros((SIZE, SIZE, 4), np.float32)
    rows, x, y, tall = [], 0, 0, 0
    for i, (kind, wood, length) in enumerate(items):
        p, r = np.concatenate([w[0] for w in wood]), max(float(w[1].max()) for w in wood) + 1.5 * THIN / PPM
        end, half = float(p[:, 0].max()) + 0.01, float(np.abs(p[:, 1]).max()) + r
        low, high = float(p[:, 2].min()) - r, float(p[:, 2].max()) + r
        w, h_top, h_side = (round(v * PPM) for v in (end, 2 * half, high - low))
        if x + w > SIZE or (i and items[i - 1][0] != kind):
            x, y, tall = 0, y + tall, 0
        if y + h_top + h_side + PAD > SIZE:
            raise SystemExit("the pictures do not fit into %d" % SIZE)
        atlas[y:y + h_top, x:x + w] = draw(wood, 1, (end, -half, half), (w, h_top), i)
        atlas[y + h_top + PAD:y + h_top + PAD + h_side, x:x + w] = draw(wood, 2, (end, low, high), (w, h_side), i)
        rows.append({"kind": kind, "length": round(length, 4), "end": round(end, 4), "half": round(half, 4), "low": round(low, 4), "high": round(high, 4),
                     "top_px": [x, y, w, h_top], "side_px": [x, y + h_top + PAD, w, h_side]})
        x, tall = x + w + PAD, max(tall, h_top + h_side + 2 * PAD)
    rgb, a = atlas[..., 0], atlas[..., 3]
    lin = rgb ** 2.2
    lin = lin / lin[a > 0.5].mean()
    ys, xs = np.mgrid[0:SIZE, 0:SIZE] / PPM
    patch = Noise(np.random.default_rng(9))(np.stack([xs, ys, xs * 0], -1).reshape(-1, 3), 0.22).reshape(SIZE, SIZE, 3)[..., 0]
    grey = np.clip(patch * 0.8, 0, 1)[..., None]                                 # lichen: paler and cooler in places
    col = MEAN * lin[..., None] * (1 - 0.6 * grey) + np.array([0.135, 0.140, 0.125]) * lin[..., None] * 0.6 * grey
    col = np.where((a > 0.02)[..., None], col, MEAN * 0.8)                       # far mips keep the wood's colour at the rim
    out = np.where(col <= 0.0031308, col * 12.92, 1.055 * np.clip(col, 0, 1) ** (1 / 2.4) - 0.055)
    OUT_TEX.parent.mkdir(parents=True, exist_ok=True)
    Image.fromarray((np.dstack([np.clip(out, 0, 1), a]) * 255 + 0.5).astype(np.uint8), "RGBA").save(OUT_TEX.with_suffix(".png"))
    OUT_JSON.write_text(json.dumps({"_comment": "Written by tools/forge/bare_source.py: the pictures in tex_bare_twigs, in pixels, and what they span in metres.",
                                    "atlas": SIZE, "boughs": rows}, indent=1) + "\n", newline="\n")
    print("rows end at %d, cover %.3f" % (y + tall, (a > 0.42).mean()))


if __name__ == "__main__":
    main()
