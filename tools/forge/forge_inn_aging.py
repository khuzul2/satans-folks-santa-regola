"""PM1-R3-F: aged wood texture sets for the inn tables, benches and stairs, and the soft cobweb card. Deterministic, procedural.
tex_inn_planks  derived from tex_planks (CC0 polyhaven source, already painted by paint_textures.py): uneven planks, dark worn top,
                grime in the grain, ale rings, wax drips, dark spills. Same 1024 px, same UV layout as the source.
tex_inn_timber  the same treatment on tex_timber (vertical grain: stairs, posts).
tex_web         soft dusty cobweb card, alpha-blended (quarter web: corner at the lower-left, radiating to the upper-right).
Usage: python tools/forge/forge_inn_aging.py   -> assets/forged/textures/tex_inn_*/ and tex_web/web.png"""
import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

sys.path.insert(0, str(Path(__file__).resolve().parent))
from stored import stored  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
TEX = ROOT / "assets" / "forged" / "textures"
S = 1024


def pnoise(rng, cells_x, cells_y, octaves=3):
    """Periodic value noise 0..1, anisotropic through the cell counts."""
    out = np.zeros((S, S), np.float32)
    amp, tot = 1.0, 0.0
    for o in range(octaves):
        cx, cy = cells_x * 2 ** o, cells_y * 2 ** o
        g = rng.random((cy, cx)).astype(np.float32)
        im = Image.fromarray((g * 255).astype(np.uint8)).resize((S, S), Image.BICUBIC)
        # make periodic by tiling-aware blur: wrap via 3x tile then crop
        out += np.asarray(im, np.float32) / 255.0 * amp
        tot += amp
        amp *= 0.5
    return out / tot


def wrap_blur(a, r):
    big = np.tile(a, (3, 3))
    im = Image.fromarray(np.clip(big * 255, 0, 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(r))
    return np.asarray(im, np.float32)[S:2 * S, S:2 * S] / 255.0


def stamp(canvas, fn):
    """Draw with `fn(draw, dx, dy)` at the nine wrapped offsets so features tile."""
    img = Image.fromarray((canvas * 255).astype(np.uint8))
    d = ImageDraw.Draw(img)
    for dx in (-S, 0, S):
        for dy in (-S, 0, S):
            fn(d, dx, dy)
    return np.asarray(img, np.float32) / 255.0


def age(name, src, vertical, seed, boards, out_scale):
    rng = np.random.default_rng(seed)
    alb = np.asarray(Image.open(stored(TEX / src / "albedo.png")).convert("RGB"), np.float32) / 255.0
    nrm = np.asarray(Image.open(stored(TEX / src / "normal.png")).convert("RGB"), np.float32) / 255.0
    rgh = np.asarray(Image.open(stored(TEX / src / "roughness.png")).convert("L"), np.float32) / 255.0
    if vertical:  # work with the grain along x
        alb, nrm, rgh = alb.transpose(1, 0, 2), nrm.transpose(1, 0, 2).copy(), rgh.T
        nrm = nrm[..., [1, 0, 2]]
    lum = alb @ np.array([0.299, 0.587, 0.114], np.float32)
    # uneven boards: random band heights, each with its own tone, grain shift and hue lean
    edges = np.sort(rng.random(boards - 1))
    edges = np.concatenate([[0.0], edges, [1.0]])
    edges = np.maximum.accumulate(edges)
    ys = np.arange(S) / S
    band = np.searchsorted(edges, ys, side="right") - 1
    tone = rng.uniform(0.45, 1.15, boards)
    shift = rng.integers(0, S, boards)
    hue = rng.uniform(-0.05, 0.05, boards)
    alb2, nrm2, rgh2 = alb.copy(), nrm.copy(), rgh.copy()
    for b in range(boards):
        rows = np.where(band == b)[0]
        if len(rows) == 0:
            continue
        alb2[rows] = np.roll(alb[rows], shift[b], axis=1) * tone[b]
        alb2[rows, :, 0] *= 1 + hue[b]
        alb2[rows, :, 2] *= 1 - hue[b]
        nrm2[rows] = np.roll(nrm[rows], shift[b], axis=1)
        rgh2[rows] = np.roll(rgh[rows], shift[b], axis=1)
    alb, nrm, rgh = alb2, nrm2, rgh2
    height = lum.copy()
    # gaps between boards: dark, uneven width, slightly wavy
    gap = np.zeros((S, S), np.float32)
    wav = wrap_blur(pnoise(rng, 24, 1, 2), 3)
    for e in edges[1:-1]:
        y0 = int(e * S)
        w = int(rng.integers(3, 9))
        for x in range(S):
            yy = int(y0 + (wav[0, x] - 0.5) * 7)
            for k in range(w):
                gap[(yy + k) % S, x] = 1.0 - abs(k - w / 2) / (w / 2 + 1)
    gap = wrap_blur(gap, 1.2)
    # grime in the grain: dark streaks stretched along the grain, more in the troughs
    streak = pnoise(rng, 3, 90, 3)
    streak = np.clip((streak - 0.45) * 2.2, 0, 1)
    low = wrap_blur(pnoise(rng, 5, 5, 3), 6)
    worn = np.clip((low - 0.35) * 1.8, 0, 1)
    trough = np.clip(1.15 - lum * 1.6, 0, 1)
    dark = 0.98 + 0.0 * lum
    k = dark * (1 - 0.62 * streak * (0.4 + trough)) * (0.62 + 0.5 * worn)
    out = alb * k[..., None]
    # stains
    stain = np.zeros((S, S), np.float32)
    rings = np.zeros((S, S), np.float32)
    wax = np.zeros((S, S), np.float32)
    ring_pos = [(rng.integers(0, S), rng.integers(0, S), rng.integers(55, 100)) for _ in range(6)]
    wax_pos = [(rng.integers(0, S), rng.integers(0, S), rng.integers(16, 38)) for _ in range(8)]
    spill_pos = [(rng.integers(0, S), rng.integers(0, S), rng.integers(90, 190)) for _ in range(5)]

    def f_rings(d, dx, dy):
        for x, y, r in ring_pos:
            d.ellipse([x + dx - r, y + dy - r * 0.92, x + dx + r, y + dy + r * 0.92], outline=255, width=int(rng.integers(8, 14)))

    def f_wax(d, dx, dy):
        for x, y, r in wax_pos:
            d.ellipse([x + dx - r, y + dy - r * 0.7, x + dx + r, y + dy + r * 0.7], fill=255)
            d.ellipse([x + dx + r * 0.4, y + dy - r * 0.2, x + dx + r * 1.6, y + dy + r * 0.5], fill=255)

    def f_spill(d, dx, dy):
        for x, y, r in spill_pos:
            for _ in range(5):
                ox, oy = rng.integers(-r // 2, r // 2 + 1, 2)
                rr = int(r * rng.uniform(0.4, 0.8))
                d.ellipse([x + dx + ox - rr, y + dy + oy - rr * 0.6, x + dx + ox + rr, y + dy + oy + rr * 0.6], fill=255)

    rings = wrap_blur(stamp(rings, f_rings), 2.6)
    wax = wrap_blur(stamp(wax, f_wax), 1.4)
    spill = wrap_blur(stamp(stain, f_spill), 14) * (0.5 + 0.8 * pnoise(rng, 8, 8, 2))
    out *= (1 - 0.55 * np.clip(rings * 2.4, 0, 1))[..., None]
    out *= (1 - 0.62 * np.clip(spill * 1.6, 0, 1))[..., None]
    out = out * (1 - gap[..., None] * 0.75)
    waxc = np.array([0.46, 0.42, 0.34], np.float32)
    wm = np.clip(wax * 1.4, 0, 1)[..., None] * 0.45
    out = out * (1 - wm) + waxc * wm * (0.6 + 0.4 * lum[..., None])
    out = np.clip(out, 0, 1)
    # normal: source detail stronger, plus the board gaps cut in and the wax filling the grain
    nx, ny = (nrm[..., 0] - 0.5) * 2.0 * 1.35, (nrm[..., 1] - 0.5) * 2.0 * 1.35
    gy = np.gradient(gap, axis=0) * 6.0
    wy = np.gradient(wax, axis=0) * 2.0
    ny = ny - gy
    nx = nx * (1 - 0.7 * wax)
    ny = ny * (1 - 0.7 * wax) - wy
    nz = np.sqrt(np.clip(1 - nx ** 2 - ny ** 2, 0.05, 1))
    nrm_out = np.stack([nx * 0.5 + 0.5, ny * 0.5 + 0.5, nz * 0.5 + 0.5], -1)
    # roughness: dry and rough in the grime, glossier in the rings and wax, matt in the gaps
    rgh_out = np.clip(rgh * (0.85 + 0.2 * streak) - 0.22 * rings - 0.18 * wax + 0.1 * gap, 0.2, 1.0)
    ao = np.clip(1.0 - 0.8 * gap - 0.25 * streak * 0.5, 0.0, 1.0)
    if vertical:
        out, nrm_out, rgh_out, ao = out.transpose(1, 0, 2), nrm_out.transpose(1, 0, 2)[..., [1, 0, 2]], rgh_out.T, ao.T
    d = TEX / name
    d.mkdir(parents=True, exist_ok=True)
    Image.fromarray((out * 255 + 0.5).astype(np.uint8)).save(d / "albedo.png")
    Image.fromarray((np.clip(nrm_out, 0, 1) * 255 + 0.5).astype(np.uint8)).save(d / "normal.png")
    Image.fromarray((rgh_out * 255 + 0.5).astype(np.uint8), "L").save(d / "roughness.png")
    Image.fromarray((ao * 255 + 0.5).astype(np.uint8), "L").save(d / "ao.png")
    return {"mean_luma": round(float((out @ np.array([0.299, 0.587, 0.114])).mean()), 3), "src_mean_luma": round(float(lum.mean()), 3)}


def web(path):
    R = 512
    SSF = 2
    n = R * SSF
    rng = np.random.default_rng(404)
    img = Image.new("L", (n, n), 0)
    d = ImageDraw.Draw(img)
    # the corner is the lower-left; angle sweeps 0..90 degrees up to the right
    import math
    spokes = 7
    rmax = n * 0.97
    def pt(r, a, sag=0.0):
        return (r * math.cos(a), n - r * math.sin(a))
    angles = [i / (spokes - 1) * math.pi / 2 * 0.96 + 0.02 for i in range(spokes)]
    for a in angles:
        pts = [pt(rmax * t, a + 0.02 * math.sin(t * 5 + a * 9)) for t in np.linspace(0, 1, 12)]
        d.line(pts, fill=150, width=3)
    for ring in range(1, 9):
        rr = rmax * (ring / 9.0) ** 0.9 + rng.uniform(-8, 8)
        for i in range(spokes - 1):
            a0, a1 = angles[i], angles[i + 1]
            pts = []
            for t in np.linspace(0, 1, 7):
                a = a0 + (a1 - a0) * t
                sag = 0.05 * rr * math.sin(t * math.pi) * (0.7 + 0.6 * rng.random())
                pts.append(pt(rr - sag, a))
            if rng.random() > 0.12:
                d.line(pts, fill=int(rng.integers(80, 140)), width=2)
    a = np.asarray(img, np.float32) / 255.0
    a = np.asarray(Image.fromarray((a * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(2.2)), np.float32) / 255.0
    halo = np.asarray(Image.fromarray((a * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(14)), np.float32) / 255.0
    # dust: clumps of fluff along the threads, soft and uneven
    dust = np.asarray(Image.fromarray((rng.random((64, 64)) * 255).astype(np.uint8)).resize((n, n), Image.BICUBIC), np.float32) / 255.0
    alpha = np.clip(a * 1.3 + halo * 2.6 * (0.45 + dust), 0, 1)
    yy, xx = np.mgrid[0:n, 0:n].astype(np.float32)
    dist = np.sqrt(xx ** 2 + (n - yy) ** 2) / n
    alpha *= np.clip((1.02 - dist) * 5.0, 0, 1) * (0.35 + 0.65 * np.clip(dust * 1.6, 0, 1))
    alpha = np.clip(alpha * 0.72, 0, 0.62)
    alpha = np.asarray(Image.fromarray((alpha * 255).astype(np.uint8)).resize((R, R), Image.LANCZOS), np.float32) / 255.0
    rgbv = np.array([0.62, 0.60, 0.55], np.float32)
    rgb = np.broadcast_to(rgbv * (0.8 + 0.2 * halo[:R * 0 + 1, :1].mean()), (R, R, 3))
    im = np.dstack([np.clip(rgb * 255, 0, 255), alpha * 255]).astype(np.uint8)
    Image.fromarray(im[::-1].copy(), "RGBA").save(path)   # corner at the top-left: the card hangs from its corner point
    return {"mean_alpha": round(float(alpha.mean()), 3), "max_alpha": round(float(alpha.max()), 3)}


def main():
    rep = {}
    rep["tex_inn_planks"] = age("tex_inn_planks", "tex_planks", False, 31, 13, 1.0)
    rep["tex_inn_timber"] = age("tex_inn_timber", "tex_timber", True, 57, 9, 1.0)
    (TEX / "tex_web").mkdir(parents=True, exist_ok=True)
    rep["tex_web"] = web(TEX / "tex_web" / "web.png")
    print("[inn aging]", json.dumps(rep))


if __name__ == "__main__":
    main()
