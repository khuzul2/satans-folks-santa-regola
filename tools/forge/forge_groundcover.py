"""PM1-R3-F: ground-cover card atlas, painted procedurally (no source image, nothing downloaded). Deterministic.
Six 256 px cells (3 x 2) of one RGBA atlas, seen from above (the cards lie nearly flat, root at the cell centre):
  0 clover rosette   1 plantain rosette   2 low broadleaf weed   3 moss tuft   4 dry dead grass   5 stones and twigs
Alpha is a hard cut-out (alpha scissor in shaders/grass.gdshader); colours are muted alpine, tinted per zone in the shader.
Usage: python tools/forge/forge_groundcover.py   -> assets/forged/groundcover/cover_atlas.png, cover_sward.png, sward_tufts.png + cover_atlas_report.json"""
import json
import math
import random
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "assets" / "forged" / "groundcover"
CELL = 256
SS = 3  # supersample
N = CELL * SS


def col(r, g, b, jit, rng):
    k = 1.0 + rng.uniform(-jit, jit)
    return tuple(int(max(0, min(255, c * k))) for c in (r, g, b)) + (255,)


def leaf(d, cx, cy, ang, length, width, color, vein, rng, notch=0.0, base=0.0):
    """Pointed leaf from (cx,cy) along ang; optional serrated edge (notch) and a darker base."""
    pts_l, pts_r = [], []
    steps = 14
    ca, sa = math.cos(ang), math.sin(ang)
    for i in range(steps + 1):
        t = i / steps
        hw = width * (math.sin(math.pi * min(t * 1.0, 1.0) ** 0.75) ** 0.9)
        if notch > 0:
            hw *= 1.0 - notch * (0.5 + 0.5 * math.sin(t * 38.0 + rng.random()))
        x = t * length
        pts_l.append((cx + ca * x - sa * hw, cy + sa * x + ca * hw))
        pts_r.append((cx + ca * x + sa * hw, cy + sa * x - ca * hw))
    d.polygon(pts_l + pts_r[::-1], fill=color)
    if base > 0:
        dark = tuple(int(c * (1 - base)) for c in color[:3]) + (255,)
        sub = [(cx + ca * t * length * 0.45 - sa * w, cy + sa * t * length * 0.45 + ca * w) for t, w in ((0, 0), (1, width * 0.5))]
        d.line([(cx, cy), (cx + ca * length * 0.4, cy + sa * length * 0.4)], fill=dark, width=int(width * 0.9))
    if vein:
        d.line([(cx, cy), (cx + ca * length * 0.92, cy + sa * length * 0.92)], fill=vein, width=max(2, int(width * 0.12)))


def clover(rng):
    im = Image.new("RGBA", (N, N), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    c = N / 2
    n = 9
    for i in range(n):
        a = i / n * math.tau + rng.uniform(-0.25, 0.25)
        dist = N * rng.uniform(0.12, 0.34)
        px, py = c + math.cos(a) * dist, c + math.sin(a) * dist
        base = col(40, 76, 26, 0.18, rng)
        d.line([(c, c), (px, py)], fill=(52, 70, 34, 255), width=SS * 2)
        r = N * rng.uniform(0.075, 0.105)
        rot = rng.uniform(0, math.tau)
        for k in range(3):
            lx = px + math.cos(rot + k * math.tau / 3) * r * 0.75
            ly = py + math.sin(rot + k * math.tau / 3) * r * 0.75
            d.ellipse([lx - r, ly - r * 0.92, lx + r, ly + r * 0.92], fill=base)
            d.ellipse([lx - r * 0.55, ly - r * 0.5, lx + r * 0.55, ly + r * 0.5], outline=col(70, 100, 48, 0.1, rng), width=SS)
        # pale chevron
        d.arc([px - r * 1.1, py - r * 0.9, px + r * 1.1, py + r * 0.9], rot + 0.5, rot + 2.6, fill=(92, 112, 70, 255), width=SS * 2)
    return im


def plantain(rng):
    im = Image.new("RGBA", (N, N), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    c = N / 2
    n = 10
    for i in range(n):
        a = i / n * math.tau + rng.uniform(-0.2, 0.2)
        ln = N * rng.uniform(0.30, 0.46)
        leaf(d, c, c, a, ln, N * rng.uniform(0.055, 0.075), col(48, 72, 30, 0.2, rng), (112, 128, 84, 255), rng, base=0.45)
    return im


def weed(rng):
    im = Image.new("RGBA", (N, N), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    c = N / 2
    n = 8
    for i in range(n):
        a = i / n * math.tau + rng.uniform(-0.3, 0.3)
        ln = N * rng.uniform(0.28, 0.45)
        leaf(d, c, c, a, ln, N * rng.uniform(0.07, 0.10), col(58, 78, 34, 0.25, rng), (120, 128, 86, 255), rng, notch=0.45, base=0.35)
    # a couple of small round leaves in the middle
    for i in range(3):
        a = rng.uniform(0, math.tau)
        d.ellipse([c + math.cos(a) * N * 0.06 - N * 0.05, c + math.sin(a) * N * 0.06 - N * 0.045,
                   c + math.cos(a) * N * 0.06 + N * 0.05, c + math.sin(a) * N * 0.06 + N * 0.045], fill=col(70, 92, 40, 0.2, rng))
    return im


def moss(rng):
    im = Image.new("RGBA", (N, N), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    c = N / 2
    for i in range(160):
        a = rng.uniform(0, math.tau)
        r = (N * 0.40) * math.sqrt(rng.random()) * (0.75 + 0.25 * math.sin(a * 3 + 1.0))
        x, y = c + math.cos(a) * r, c + math.sin(a) * r
        s = N * rng.uniform(0.025, 0.06)
        shade = 0.55 + 0.6 * (1 - r / (N * 0.4)) * rng.random()
        d.ellipse([x - s, y - s, x + s, y + s], fill=col(78 * shade, 94 * shade, 36 * shade, 0.1, rng))
    # fuzz on the edge: small spikes
    for i in range(70):
        a = rng.uniform(0, math.tau)
        r = N * rng.uniform(0.30, 0.42)
        x, y = c + math.cos(a) * r, c + math.sin(a) * r
        d.line([(x, y), (x + math.cos(a) * N * 0.03, y + math.sin(a) * N * 0.03)], fill=(88, 100, 44, 255), width=SS * 2)
    return im


def dry(rng):
    im = Image.new("RGBA", (N, N), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    c = N / 2
    for i in range(34):
        a = rng.uniform(0, math.tau)
        ln = N * rng.uniform(0.22, 0.47)
        bend = rng.uniform(-0.5, 0.5)
        shade = rng.uniform(0.7, 1.15)
        color = (int(122 * shade), int(104 * shade), int(60 * shade), 255) if rng.random() > 0.15 else (int(70 * shade), int(76 * shade), int(40 * shade), 255)
        pts = []
        for k in range(9):
            t = k / 8
            aa = a + bend * t * t
            pts.append((c + math.cos(aa) * ln * t, c + math.sin(aa) * ln * t))
        w = max(2, int(N * rng.uniform(0.007, 0.014) * (1.0)))
        d.line(pts, fill=color, width=w)
        d.line(pts[:4], fill=(int(70 * shade), int(58 * shade), int(34 * shade), 255), width=w + 1)
    return im


def stones(rng):
    im = Image.new("RGBA", (N, N), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    c = N / 2
    for i in range(3):
        a = rng.uniform(0, math.tau)
        ln = N * rng.uniform(0.18, 0.34)
        x0, y0 = c + rng.uniform(-0.2, 0.2) * N, c + rng.uniform(-0.2, 0.2) * N
        pts = [(x0, y0)]
        for k in range(1, 6):
            aa = a + rng.uniform(-0.18, 0.18)
            pts.append((pts[-1][0] + math.cos(aa) * ln / 5, pts[-1][1] + math.sin(aa) * ln / 5))
        d.line(pts, fill=(64, 48, 32, 255), width=max(3, int(N * 0.012)))
    for i in range(6):
        x = c + rng.uniform(-0.3, 0.3) * N
        y = c + rng.uniform(-0.3, 0.3) * N
        rx = N * rng.uniform(0.04, 0.10)
        ry = rx * rng.uniform(0.6, 0.95)
        g = rng.uniform(0.75, 1.15)
        tone = (int(108 * g), int(104 * g), int(94 * g), 255)
        d.ellipse([x - rx, y - ry, x + rx, y + ry], fill=tone)
        d.ellipse([x - rx * 0.7, y - ry * 0.75, x + rx * 0.35, y + ry * 0.2], fill=(int(134 * g), int(128 * g), int(114 * g), 255))
        d.arc([x - rx, y - ry, x + rx, y + ry], 20, 160, fill=(int(54 * g), int(52 * g), int(48 * g), 255), width=SS * 2)
    for i in range(3):  # a dead leaf
        leaf(d, c + rng.uniform(-0.25, 0.25) * N, c + rng.uniform(-0.25, 0.25) * N, rng.uniform(0, math.tau), N * 0.14, N * 0.05,
             (92, 66, 36, 255), (60, 44, 26, 255), rng)
    return im


def sward(rng):
    """Turf seen from above: a ragged disc of fine blades, olive and brown, opaque in the middle (one card of the continuous
    sward under the rosettes; 1-2 m of ground per card, overlapped by its neighbours)."""
    im = Image.new("RGBA", (N, N), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    c = N / 2
    d.ellipse([c - N * 0.34, c - N * 0.34, c + N * 0.34, c + N * 0.34], fill=(40, 52, 26, 255))
    palette = [(40, 54, 26), (56, 70, 32), (74, 88, 40), (64, 60, 36), (84, 76, 44), (34, 46, 24), (60, 80, 36)]
    for i in range(2600):
        a = rng.uniform(0, math.tau)
        r0 = N * 0.46 * math.sqrt(rng.random())
        x, y = c + math.cos(a) * r0, c + math.sin(a) * r0
        # blades lean outward from the centre, scattered
        da = a + rng.uniform(-0.9, 0.9)
        ln = N * rng.uniform(0.04, 0.10) * (1.0 + 0.8 * r0 / (N * 0.46))
        if r0 + ln * 0.6 > N * 0.49:
            continue
        sh = rng.uniform(0.8, 1.2)
        col = palette[rng.randrange(len(palette))]
        col = tuple(int(max(0, min(255, v * sh))) for v in col) + (255,)
        bend = rng.uniform(-0.4, 0.4)
        pts = [(x + math.cos(da + bend * t * t) * ln * t, y + math.sin(da + bend * t * t) * ln * t) for t in (0, 0.5, 1.0)]
        d.line(pts, fill=col, width=max(2, int(N * rng.uniform(0.006, 0.011))))
    # a few dry stems and earth flecks
    for i in range(140):
        a = rng.uniform(0, math.tau)
        r0 = N * 0.42 * math.sqrt(rng.random())
        x, y = c + math.cos(a) * r0, c + math.sin(a) * r0
        da = rng.uniform(0, math.tau)
        d.line([(x, y), (x + math.cos(da) * N * 0.05, y + math.sin(da) * N * 0.05)], fill=(96, 84, 52, 255), width=SS * 1)
    return im


def tufts(rng: random.Random) -> Image.Image:
    """VIS-36: rank of the lowest tuft with a blade over each texel, for one 2.56 m tile (grass_cover.gdshader keeps a texel
    while the edge density is above its rank). Between the blades a high rank in 2 cm cells, so gaps open last and unevenly."""
    size, tile_m, grid, blades = 512, 2.56, 17, 6
    step, px_per_m = size / grid, size / tile_m
    cells = np.array([[rng.uniform(0.72, 0.98) for _ in range(size // 4)] for _ in range(size // 4)])
    img = np.kron(cells, np.ones((4, 4)))
    for gy in range(grid):
        for gx in range(grid):
            cx, cy = (gx + rng.random()) * step, (gy + rng.random()) * step
            rank = rng.uniform(0.03, 0.77)
            for b in range(blades):
                a = math.tau * (b + rng.random()) / blades
                dx, dy = math.cos(a), math.sin(a)
                length = int(rng.uniform(0.11, 0.28) * px_per_m)
                for i in range(length):
                    half = 3.6 * (1.0 - i / length)
                    for k in range(-math.ceil(half), math.ceil(half) + 1):
                        if abs(k) > half + 0.3:
                            continue
                        x = int(math.floor(cx + dx * i - dy * k)) % size
                        y = int(math.floor(cy + dy * i + dx * k)) % size
                        img[y, x] = min(img[y, x], rank)
    return Image.fromarray((img * 255.0 + 0.5).astype(np.uint8), "L")


MAKERS = [clover, plantain, weed, moss, dry, stones]
NAMES = ["clover_rosette", "plantain_rosette", "broadleaf_weed", "moss_tuft", "dry_grass", "stones_twigs"]


def bleed(img: Image.Image) -> Image.Image:
    """Fill transparent texels with the colour of their neighbours (no dark halo when mipmapped or filtered)."""
    a = np.asarray(img).astype(np.float32)
    al = a[..., 3:4] / 255.0
    rgb = a[..., :3] * al
    out = np.zeros_like(rgb)
    for r in (2, 6, 14):
        pr = Image.fromarray(np.clip(rgb, 0, 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(r))
        pa = Image.fromarray(np.clip(al[..., 0] * 255, 0, 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(r))
        pr, pa = np.asarray(pr).astype(np.float32), np.asarray(pa).astype(np.float32)[..., None] / 255.0
        fill = pr / np.maximum(pa, 1e-3)
        mask = (out.sum(-1, keepdims=True) == 0) & (pa > 0.02)
        out = np.where(mask, fill, out)
    res = np.where(al > 0.5, a[..., :3], out)
    return Image.fromarray(np.dstack([np.clip(res, 0, 255).astype(np.uint8), a[..., 3].astype(np.uint8)]), "RGBA")


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    atlas = Image.new("RGBA", (CELL * 3, CELL * 2), (0, 0, 0, 0))
    stats = {}
    for i, mk in enumerate(MAKERS):
        rng = random.Random(7000 + i)
        big = mk(rng)
        a = big.split()[3].point(lambda v: 255 if v > 127 else 0)
        big.putalpha(a)
        cell = bleed(big.resize((CELL, CELL), Image.LANCZOS))
        al = np.asarray(cell)[..., 3]
        cell.putalpha(Image.fromarray(np.where(al > 127, 255, 0).astype(np.uint8)) if False else Image.fromarray(al))
        atlas.paste(cell, ((i % 3) * CELL, (i // 3) * CELL))
        stats[NAMES[i]] = {"cell": [i % 3, i // 3], "coverage": round(float((al > 127).mean()), 3)}
    atlas.save(OUT / "cover_atlas.png")
    rng = random.Random(7100)
    big = sward(rng)
    big.putalpha(big.split()[3].point(lambda v: 255 if v > 127 else 0))
    sw = bleed(big.resize((CELL, CELL), Image.LANCZOS))
    sw.save(OUT / "cover_sward.png")
    stats["sward"] = {"size": [CELL, CELL], "coverage": round(float((np.asarray(sw)[..., 3] > 127).mean()), 3)}
    tufts(random.Random(7200)).save(OUT / "sward_tufts.png")
    (OUT / "cover_atlas_report.json").write_text(json.dumps({"size": list(atlas.size), "cells": stats}, indent=1) + "\n")
    print("[groundcover] wrote", OUT / "cover_atlas.png", stats)


if __name__ == "__main__":
    main()
