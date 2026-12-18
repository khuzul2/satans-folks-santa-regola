#!/usr/bin/env python3
"""Paint filter (art-direction.md 4.3): photo-scan materials -> painted game textures.

Deterministic. Usage: python tools/forge/paint_textures.py [--out DIR] [--only SET ...]

Per output set <set> in assets/forged/textures/<set>/:
  albedo.png     Kuwahara (wrap-around, 2 passes) -> desaturate + palette pull -> ~24-colour posterise
                 -> saturation cap 0.35 (amber/red/sulphur reserve, AD 2.1). Tiles.
  normal.png     OpenGL-convention normal: gaussian low-pass, sharpened along strong edges, renormalised.
  roughness.png  G channel of the source `arm`, values unchanged (8-bit L). THIS is what the shader uses.
  ao.png         R channel of `arm` (carried over).
  metallic.png   B channel of `arm` (carried over).
Plus tex_hatch/hatch.png: RGBA, 1024^2, four NESTED densities of charcoal strokes, one per channel:
  R sparsest ... A densest (A contains all strokes of R,G,B). 255 = stroke, 0 = paper. All strokes run
  along ~-30 degrees (+-4 deg jitter) so the shader can rotate the UV to orient them. Seamless.
Report: assets/forged/textures/report.json
"""
import argparse, glob, hashlib, json, os, sys
import numpy as np
from PIL import Image, ImageDraw

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
LIB = os.path.join(ROOT, "assets", "library")
OUT = os.path.join(ROOT, "assets", "forged", "textures")

# output set -> (vendor, material). Table of art-direction 4.3; sets with three sources get an extra output.
SETS = {
    "tex_mud": ("polyhaven", "brown-mud-dry"),
    "tex_mud_leaves": ("polyhaven", "brown-mud-leaves-01"),
    "tex_forest_floor": ("polyhaven", "forrest-ground-01"),
    "tex_forest_floor_b": ("polyhaven", "forest-ground-04"),
    "tex_needles": ("polyhaven", "forest-leaves-02"),
    "tex_cobble": ("polyhaven", "cobblestone-floor-08"),
    "tex_cobble_moss": ("polyhaven", "mossy-cobblestone"),
    "tex_rock": ("polyhaven", "rocky-terrain-02"),
    "tex_rock_aerial": ("polyhaven", "aerial-rocks-02"),
    "tex_rock_moss": ("polyhaven", "mossy-rock"),
    "tex_church_stone": ("polyhaven", "medieval-blocks-03"),
    "tex_ruin_stone": ("polyhaven", "castle-wall-slates"),
    "tex_timber": ("polyhaven", "rough-wood"),
    "tex_planks": ("polyhaven", "weathered-brown-planks"),
    "tex_iron": ("ambientcg", "metal-032"),
    "tex_rust": ("polyhaven", "rusty-metal-02"),
    "tex_snow": ("polyhaven", "snow-02"),
    "tex_cloth": ("ambientcg", "fabric-030"),
}

# AD 2.1 palette minus the reserved colours (amber, arterial red, sulphur)
PALETTE = np.array([(0x0E, 0x0D, 0x0F), (0x1E, 0x1C, 0x1D), (0x3A, 0x2F, 0x26), (0x5A, 0x5A, 0x57),
                    (0x8C, 0x85, 0x7A), (0x6E, 0x7B, 0x86), (0x23, 0x2B, 0x25), (0x3D, 0x14, 0x12)],
                   dtype=np.float32) / 255.0

SAT_CAP = 0.35
N_COLOURS = 24
KUWAHARA_R = 4
KUWAHARA_PASSES = 2
PULL = 0.18
DESAT = 0.92
# Per-set overrides: hard stone needs a lighter touch, the r4 x2 painter turns granite into posterised camouflage (PM1-L1).
SET_FILTER = {"tex_rock_moss": {"r": 1, "passes": 1, "colours": 128, "pull": 0.10}}


def sha(b):
    return hashlib.sha256(b).hexdigest()


def sha_file(p):
    with open(p, "rb") as f:
        return sha(f.read())


def find(vendor, name, kind):
    pat = os.path.join(LIB, vendor, "materials", "*", vendor, "*_%s_%s.jpg" % (name, kind))
    m = sorted(glob.glob(pat))
    if len(m) != 1:
        raise SystemExit("source not found or ambiguous: %s -> %s" % (pat, m))
    return m[0]


def rel(p):
    return os.path.relpath(p, ROOT).replace("\\", "/")


def box_forward(a, n):
    """Mean over window [x, x+n-1] on both axes, wrap-around."""
    for ax in (0, 1):
        c = np.cumsum(np.concatenate([a, a.take(range(n - 1), axis=ax)], axis=ax), axis=ax, dtype=np.float64)
        z = np.zeros_like(a.take([0], axis=ax), dtype=np.float64)
        c = np.concatenate([z, c], axis=ax)
        hi = c.take(range(n, n + a.shape[ax]), axis=ax)
        lo = c.take(range(0, a.shape[ax]), axis=ax)
        a = ((hi - lo) / n).astype(np.float32)
    return a


def kuwahara(img, r):
    """Classic 4-quadrant Kuwahara, vectorised, wrap-around so the result still tiles."""
    n = r + 1
    lum = img @ np.array([0.299, 0.587, 0.114], dtype=np.float32)
    means = box_forward(img, n)
    m1 = box_forward(lum, n)
    m2 = box_forward(lum * lum, n)
    var = m2 - m1 * m1
    best = None
    out = np.zeros_like(img)
    bestvar = np.full(lum.shape, np.inf, dtype=np.float32)
    for oy in (-r, 0):
        for ox in (-r, 0):
            v = np.roll(var, (-oy, -ox), axis=(0, 1))
            m = np.roll(means, (-oy, -ox), axis=(0, 1))
            sel = v < bestvar
            bestvar = np.where(sel, v, bestvar)
            out = np.where(sel[..., None], m, out)
    return out


def rgb_to_hsv(rgb):
    mx = rgb.max(-1)
    mn = rgb.min(-1)
    d = mx - mn
    s = np.where(mx > 1e-6, d / np.maximum(mx, 1e-6), 0.0)
    return mx, s, d


def cap_saturation(rgb, cap):
    v, s, _ = rgb_to_hsv(rgb)
    s2 = np.minimum(s, cap)
    # scale chroma around the value: c = v*(1-s) is the minimum channel
    k = np.where(s > 1e-6, s2 / np.maximum(s, 1e-6), 1.0)
    return v[..., None] - (v[..., None] - rgb) * k[..., None]


def paint_albedo(rgb8, r=KUWAHARA_R, passes=KUWAHARA_PASSES, colours=N_COLOURS, pull=PULL):
    img = rgb8.astype(np.float32) / 255.0
    for _ in range(passes):
        img = kuwahara(img, r)
    lum = (img @ np.array([0.299, 0.587, 0.114], dtype=np.float32))[..., None]
    img = lum + (img - lum) * DESAT
    # palette pull: nearest non-reserved palette colour, blended in
    d = ((img[:, :, None, :] - PALETTE[None, None]) ** 2).sum(-1)
    near = PALETTE[d.argmin(-1)]
    img = img * (1 - pull) + near * pull
    img = cap_saturation(np.clip(img, 0, 1), SAT_CAP)
    pil = Image.fromarray((img * 255 + 0.5).astype(np.uint8))
    q = pil.quantize(colors=colours, method=Image.Quantize.MEDIANCUT, dither=Image.Dither.NONE)
    out = np.asarray(q.convert("RGB")).astype(np.float32) / 255.0
    out = cap_saturation(out, SAT_CAP)
    return (out * 255 + 0.5).astype(np.uint8)


def gauss(a, sigma):
    r = int(np.ceil(sigma * 3))
    k = np.exp(-0.5 * (np.arange(-r, r + 1) / sigma) ** 2)
    k = (k / k.sum()).astype(np.float32)
    for ax in (0, 1):
        pad = [(0, 0)] * a.ndim
        pad[ax] = (r, r)
        p = np.pad(a, pad, mode="wrap")
        acc = np.zeros_like(a)
        n = a.shape[ax]
        for i, w in enumerate(k):
            acc += w * p.take(range(i, i + n), axis=ax)
        a = acc
    return a


def paint_normal(n8):
    n = n8.astype(np.float32) / 255.0 * 2 - 1
    n[..., 2] = np.maximum(n[..., 2], 0.05)
    lp = gauss(n, 1.5)
    xy = lp[..., :2]
    gy, gx = np.gradient(xy[..., 0], axis=(0, 1))
    hy, hx = np.gradient(xy[..., 1], axis=(0, 1))
    edge = np.sqrt(gx ** 2 + gy ** 2 + hx ** 2 + hy ** 2)
    edge = gauss(edge, 1.0)
    e = np.clip(edge / (np.percentile(edge, 90) + 1e-6), 0, 1)
    mask = (e * e * (3 - 2 * e))[..., None]
    detail = lp - gauss(lp, 3.0)
    out = lp + mask * 1.6 * detail
    out = out / np.maximum(np.linalg.norm(out, axis=-1, keepdims=True), 1e-6)
    out[..., 2] = np.maximum(out[..., 2], 0.0)
    out = out / np.maximum(np.linalg.norm(out, axis=-1, keepdims=True), 1e-6)
    return ((out * 0.5 + 0.5) * 255 + 0.5).astype(np.uint8)


def make_hatch(size=1024):
    ss = 2
    S = size * ss
    rng = np.random.default_rng(20261218)
    counts = [500, 1200, 2400, 4200]
    layers = []
    canvas = Image.new("L", (S, S), 0)
    for ch, cnt in enumerate(counts):
        d = ImageDraw.Draw(canvas)
        for _ in range(cnt):
            x, y = rng.uniform(0, S, 2)
            ang = np.radians(-30 + rng.uniform(-4, 4))
            ln = rng.uniform(0.08, 0.20) * S
            wd = max(1, int(round(rng.uniform(1.6, 3.2) * ss)))
            dx, dy = np.cos(ang) * ln / 2, np.sin(ang) * ln / 2
            bend = rng.uniform(-0.01, 0.01) * S
            for ox in (-S, 0, S):
                for oy in (-S, 0, S):
                    cx, cy = x + ox, y + oy
                    if cx < -ln or cx > S + ln or cy < -ln or cy > S + ln:
                        continue
                    d.line([(cx - dx, cy - dy), (cx + bend, cy + bend * 0.3), (cx + dx, cy + dy)], fill=255, width=wd)
        a = np.asarray(canvas, dtype=np.float32).reshape(size, ss, size, ss).mean((1, 3))
        layers.append((a + 0.5).astype(np.uint8))
    return np.stack(layers, -1)


def save_png(arr, path):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    Image.fromarray(arr).save(path, format="PNG", compress_level=9, optimize=False)


def process(name, vendor, mat, out_dir):
    pa, pn, pr = find(vendor, mat, "albedo"), find(vendor, mat, "normal-gl"), find(vendor, mat, "arm")
    alb = np.asarray(Image.open(pa).convert("RGB"))
    nor = np.asarray(Image.open(pn).convert("RGB"))
    arm = np.asarray(Image.open(pr).convert("RGB"))
    d = os.path.join(out_dir, name)
    files = {
        "albedo.png": paint_albedo(alb, **SET_FILTER.get(name, {})),
        "normal.png": paint_normal(nor),
        "roughness.png": np.ascontiguousarray(arm[..., 1]),
        "ao.png": np.ascontiguousarray(arm[..., 0]),
        "metallic.png": np.ascontiguousarray(arm[..., 2]),
    }
    outs = {}
    for fn, a in files.items():
        p = os.path.join(d, fn)
        save_png(a, p)
        outs[fn] = sha_file(p)
    rough_back = np.asarray(Image.open(os.path.join(d, "roughness.png")))
    src_h = sha(np.ascontiguousarray(arm[..., 1]).tobytes())
    out_h = sha(np.ascontiguousarray(rough_back).tobytes())
    return {
        "material": mat, "vendor": vendor,
        "sources": {"albedo": rel(pa), "arm": rel(pr), "normal": rel(pn)},
        "size": [int(alb.shape[1]), int(alb.shape[0])],
        "outputs_sha256": outs,
        "roughness": {"source_G_pixels_sha256": src_h, "output_pixels_sha256": out_h, "equal": src_h == out_h},
    }


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", default=OUT)
    ap.add_argument("--only", nargs="*")
    a = ap.parse_args()
    report = {"filter": {"kuwahara_radius": KUWAHARA_R, "passes": KUWAHARA_PASSES, "colours": N_COLOURS,
                         "palette_pull": PULL, "desaturate": DESAT, "saturation_cap": SAT_CAP, "set_overrides": SET_FILTER}, "sets": {}}
    for name, (vendor, mat) in SETS.items():
        if a.only and name not in a.only:
            continue
        report["sets"][name] = process(name, vendor, mat, a.out)
        print(name, report["sets"][name]["roughness"]["equal"], flush=True)
    if not a.only or "tex_hatch" in a.only:
        h = make_hatch()
        p = os.path.join(a.out, "tex_hatch", "hatch.png")
        save_png(h, p)
        report["sets"]["tex_hatch"] = {"material": None, "sources": [], "size": [1024, 1024],
                                       "layout": "RGBA = 4 nested densities (R sparsest, A densest), 255 = stroke",
                                       "outputs_sha256": {"hatch.png": sha_file(p)}}
    with open(os.path.join(a.out, "report.json"), "w", newline="\n") as f:
        json.dump(report, f, indent=2, sort_keys=True)
        f.write("\n")


if __name__ == "__main__":
    main()
