#!/usr/bin/env python3
"""Unique (non-tiling) texture sets for the wayside cross, painted in UV space from world position.

    python tools/forge/paint_wayside_cross.py <tmpdir> <outdir>

Rasterises the unwrapped Stone and Iron meshes into position/normal maps, then paints every texel from its world position:
weathered limestone (mottling, bedding, pits, grime streaks), lichen and moss (north and lower faces, step tops), dirt rising
from the ground, cracks, an incised date and cross, forged iron with rust bloom and hammer dents. The painting is a function of
position, so no texture repeats. Height -> OpenGL normal map; ambient occlusion from the height cavity is baked into the albedo.
Writes <outdir>/{stone,iron}_{albedo,normal,rough,ao,metal}.png (the shader reads the R channel of each) and report.json. Deterministic.
"""
from __future__ import annotations

import json
import sys
import zlib
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

sys.path.insert(0, str(Path(__file__).resolve().parent))
import wayside_noise as wn  # noqa: E402
from stored import stored  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
TEX = ROOT / "assets" / "forged" / "textures"
SOIL = 1


def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0.0, 1.0)
    return t * t * (3 - 2 * t)


def mix(a, b, t):
    return a + (b - a) * t[..., None] if np.ndim(t) == 1 and np.ndim(a) == 2 else a + (b - a) * t


def rasterise(npz, res: int):
    d = np.load(npz)
    co, nrm, tris, tl, uv, cls = d["co"], d["nrm"], d["tris"], d["tl"], d["uv"], d["cls"]
    P = np.zeros((res, res, 3), np.float32)
    N = np.zeros((res, res, 3), np.float32)
    C = np.zeros((res, res), np.int8)
    valid = np.zeros((res, res), bool)
    area_world = 0.0
    for t in range(len(tris)):
        v = tris[t]
        p = co[v]
        area_world += 0.5 * np.linalg.norm(np.cross(p[1] - p[0], p[2] - p[0]))
        q = uv[tl[t]].astype(np.float64)
        X = q[:, 0] * res
        Y = (1.0 - q[:, 1]) * res
        x0, x1 = int(np.floor(X.min())), int(np.ceil(X.max()))
        y0, y1 = int(np.floor(Y.min())), int(np.ceil(Y.max()))
        x0, y0 = max(x0, 0), max(y0, 0)
        x1, y1 = min(x1, res - 1), min(y1, res - 1)
        if x1 < x0 or y1 < y0:
            continue
        gx, gy = np.meshgrid(np.arange(x0, x1 + 1) + 0.5, np.arange(y0, y1 + 1) + 0.5)
        den = (Y[1] - Y[2]) * (X[0] - X[2]) + (X[2] - X[1]) * (Y[0] - Y[2])
        if abs(den) < 1e-12:
            continue
        l0 = ((Y[1] - Y[2]) * (gx - X[2]) + (X[2] - X[1]) * (gy - Y[2])) / den
        l1 = ((Y[2] - Y[0]) * (gx - X[2]) + (X[0] - X[2]) * (gy - Y[2])) / den
        l2 = 1 - l0 - l1
        eps = -0.02
        m = (l0 >= eps) & (l1 >= eps) & (l2 >= eps)
        if not m.any():
            continue
        ys, xs = np.nonzero(m)
        w = np.stack([l0[m], l1[m], l2[m]], axis=1).astype(np.float32)
        P[ys + y0, xs + x0] = w @ p
        N[ys + y0, xs + x0] = w @ nrm[v]
        C[ys + y0, xs + x0] = cls[t]
        valid[ys + y0, xs + x0] = True
    nl = np.linalg.norm(N, axis=2, keepdims=True)
    N = N / np.maximum(nl, 1e-6)
    texel_m = float(np.sqrt(area_world / max(valid.sum(), 1)))
    return P, N, C, valid, texel_m, area_world


def dilate(img: np.ndarray, valid: np.ndarray, iters: int = 8) -> np.ndarray:
    img = img.copy()
    ok = valid.copy()
    for _ in range(iters):
        acc = np.zeros_like(img, dtype=np.float32)
        cnt = np.zeros(ok.shape, np.float32)
        for dy in (-1, 0, 1):
            for dx in (-1, 0, 1):
                if dx == 0 and dy == 0:
                    continue
                o = np.roll(np.roll(ok, dy, 0), dx, 1)
                i = np.roll(np.roll(img, dy, 0), dx, 1)
                acc += i * (o[..., None] if img.ndim == 3 else o)
                cnt += o
        fill = (~ok) & (cnt > 0)
        div = cnt[..., None] if img.ndim == 3 else cnt
        img[fill] = (acc / np.maximum(div, 1))[fill]
        ok = ok | fill
    return img


def blur(a: np.ndarray, sigma: float) -> np.ndarray:
    r = int(sigma * 3) + 1
    k = np.exp(-0.5 * (np.arange(-r, r + 1) / sigma) ** 2)
    k /= k.sum()
    out = a.astype(np.float32)
    for ax in (0, 1):
        pad = [(0, 0), (0, 0)]
        pad[ax] = (r, r)
        p = np.pad(out, pad, mode="edge")
        acc = np.zeros_like(out)
        for i, w in enumerate(k):
            acc += w * (p[i:i + out.shape[0]] if ax == 0 else p[:, i:i + out.shape[1]])
        out = acc
    return out


def load_tex(name: str) -> np.ndarray:
    return np.asarray(Image.open(stored(TEX / name / "albedo.png")).convert("RGB"), dtype=np.float32) / 255.0


def tri_sample(tex: np.ndarray, P: np.ndarray, N: np.ndarray, tile: float) -> np.ndarray:
    h, w = tex.shape[:2]
    wts = np.abs(N) ** 4
    wts /= wts.sum(axis=1, keepdims=True)
    out = np.zeros((len(P), 3), np.float32)
    for ax, (a, b) in enumerate(((1, 2), (0, 2), (0, 1))):
        u = (P[:, a] / tile) % 1.0 * w
        v = (P[:, b] / tile) % 1.0 * h
        x0, y0 = np.floor(u).astype(int) % w, np.floor(v).astype(int) % h
        x1, y1 = (x0 + 1) % w, (y0 + 1) % h
        fx, fy = (u - np.floor(u))[:, None], (v - np.floor(v))[:, None]
        s = (tex[y0, x0] * (1 - fx) * (1 - fy) + tex[y0, x1] * fx * (1 - fy) + tex[y1, x0] * (1 - fx) * fy + tex[y1, x1] * fx * fy)
        out += s * wts[:, ax:ax + 1]
    return out


def cap_sat(rgb: np.ndarray, cap: float) -> np.ndarray:
    mx, mn = rgb.max(axis=1), rgb.min(axis=1)
    sat = (mx - mn) / np.maximum(mx, 1e-5)
    k = np.minimum(1.0, cap / np.maximum(sat, 1e-5))
    g = rgb.mean(axis=1, keepdims=True)
    return g + (rgb - g) * k[:, None]


def glyph_bitmap(px_per_m: int = 2400, w_m: float = 0.70, h_m: float = 0.40) -> np.ndarray:
    """Date and a short Latin line as an incised-letter mask in plinth-face coordinates (x right, z up)."""
    W, H = int(w_m * px_per_m), int(h_m * px_per_m)
    img = Image.new("L", (W, H), 0)
    dr = ImageDraw.Draw(img)
    big = ImageFont.load_default(size=int(0.135 * px_per_m))
    small = ImageFont.load_default(size=int(0.045 * px_per_m))
    t1, t2 = "MDCXX", "ORA PRO NOBIS"
    b1 = dr.textbbox((0, 0), t1, font=big)
    dr.text(((W - (b1[2] - b1[0])) / 2 - b1[0], 0.06 * px_per_m - b1[1]), t1, fill=255, font=big)
    b2 = dr.textbbox((0, 0), t2, font=small)
    dr.text(((W - (b2[2] - b2[0])) / 2 - b2[0], 0.255 * px_per_m - b2[1]), t2, fill=255, font=small)
    # a thin ruled line above and below, as masons cut them
    dr.rectangle([int(0.09 * px_per_m), int(0.225 * px_per_m), int(0.61 * px_per_m), int(0.229 * px_per_m)], fill=255)
    img = img.filter(ImageFilter.GaussianBlur(px_per_m * 0.0012))
    return np.asarray(img, dtype=np.float32) / 255.0


def paint_stone(P, N, C, valid, texel_m, res):
    n = len(P)
    x, y, z = P[:, 0], P[:, 1], P[:, 2]
    up = np.clip(N[:, 2], 0, 1)
    north = np.clip(N[:, 1], 0, 1)                   # back of the cross: damp, mossy
    side = 1 - np.abs(N[:, 2])
    soil = C == SOIL
    # --- limestone body
    tone = wn.fbm3(P * 2.1, 4, 5) * 1.25 - 0.12
    tone2 = wn.fbm3(P * 9.0 + 3, 3, 6)
    warm = wn.fbm3(P * 1.1 + 7, 3, 7)
    base = np.array([0.305, 0.285, 0.250], np.float32)
    col = base[None] * (0.66 + 0.62 * tone + 0.22 * tone2)[:, None]
    col += (warm - 0.5)[:, None] * np.array([0.07, 0.015, -0.08], np.float32)
    # sedimentary bedding: faint wavy horizontal layers
    bed = np.sin(z * 71.0 + wn.fbm3(P * 3.0, 3, 8) * 7.0)
    col *= (1.0 + 0.045 * bed)[:, None]
    # fine grain and pits
    grain = wn.fbm3(P * 70.0, 2, 9)
    col *= (0.92 + 0.16 * grain)[:, None]
    pit_n = wn.fbm3(P * 47.0, 2, 10)
    pits = smooth(0.74, 0.82, pit_n)
    col *= (1.0 - 0.17 * pits)[:, None]
    # vertical rain streaks and grime, heaviest under ledges
    st = wn.fbm3(np.stack([x * 17.0 + y * 17.0, np.zeros(n, np.float32) + 3.0, z * 1.6], 1), 4, 11)
    streak = smooth(0.50, 0.78, st) * side
    ledge = np.clip(1.0 - np.abs((z - 1.80) * 5.0), 0, 1) * side * 0.3
    col *= (1.0 - 0.36 * streak - ledge)[:, None]
    # --- dirt rising from the ground and splashed on the steps
    zn = wn.fbm3(P * 4.0, 3, 12)
    mud = smooth(0.42, 0.05, z + (zn - 0.5) * 0.22)
    mud_col = np.array([0.20, 0.155, 0.115], np.float32)
    col = col * (1 - mud[:, None] * 0.82) + mud_col[None] * (0.7 + 0.6 * wn.fbm3(P * 14, 2, 13))[:, None] * (mud[:, None] * 0.82)
    dust = up * smooth(0.45, 0.7, wn.fbm3(P * 5.5, 3, 14)) * smooth(1.0, 0.0, z) * 0.55
    col = col * (1 - dust[:, None]) + (mud_col * 1.35)[None] * dust[:, None]
    # --- cracks (worley cell borders, only in some regions)
    warp = (wn.fbm3(P * 2.3 + 11, 3, 25)[:, None] - 0.5) * 0.55
    wv = np.stack([wn.fbm3(P * 1.9 + 31, 2, 26), wn.fbm3(P * 1.9 + 41, 2, 27), wn.fbm3(P * 1.9 + 51, 2, 28)], 1) - 0.5
    f1, f2 = wn.worley3((P + wv * 0.35) * 2.1, 21)
    edge = f2 - f1
    cmask = smooth(0.60, 0.70, wn.fbm3(P * 1.1 + 9, 3, 22))
    crack = smooth(0.026, 0.006, edge) * cmask
    cr = np.clip(crack, 0, 1)
    col *= (1.0 - 0.42 * cr)[:, None]
    # --- lichen and moss
    lowz = np.exp(-np.maximum(z, 0) / 1.1)
    wgt = 0.15 + 0.60 * north + 0.45 * lowz + 0.25 * up
    m = wn.fbm3(P * 3.3 + 20, 5, 30)
    thr = 0.84 - 0.26 * wgt
    patch = smooth(thr, thr + 0.07, m) * (1 - 0.5 * streak)
    lich_tex = tri_sample(load_tex("tex_rock_moss"), P, N, 0.55)
    lich = cap_sat(lich_tex * 0.66 + np.array([0.05, 0.05, 0.03], np.float32), 0.24)
    col = col * (1 - 0.78 * patch[:, None]) + lich * (0.78 * patch[:, None])
    # pale grey-white and ochre lichen rosettes on exposed faces
    r1, _r2 = wn.worley3(P * 15.0, 31)
    ros = smooth(0.42, 0.32, r1) * smooth(0.60, 0.72, wn.fbm3(P * 4.2 + 50, 3, 32)) * (0.4 + 0.6 * (1 - north))
    ros_col = np.where((wn.fbm3(P * 3.0, 2, 33) > 0.5)[:, None], np.array([0.46, 0.44, 0.30], np.float32), np.array([0.50, 0.50, 0.45], np.float32))
    col = col * (1 - 0.72 * ros[:, None]) + ros_col * (0.72 * ros)[:, None]
    # deep moss: base, step tops, damp concave
    mo = smooth(0.60, 0.70, wn.fbm3(P * 6.3 + 2, 4, 34) + 0.30 * lowz * (0.3 + up) + 0.05 * up * lowz - 0.10)
    moss_col = np.array([0.190, 0.235, 0.120], np.float32) * (0.7 + 0.6 * wn.fbm3(P * 40, 2, 35))[:, None]
    col = col * (1 - 0.92 * mo[:, None]) + moss_col * (0.92 * mo)[:, None]
    # --- soil
    sn = wn.fbm3(P * 16.0, 3, 40)
    peb1 = np.full(n, 1.0, np.float32)
    if soil.any():
        peb1[soil] = wn.worley3(P[soil] * 13.0, 41)[0]
    pebble = smooth(0.30, 0.20, peb1) * smooth(0.5, 0.65, wn.fbm3(P * 3.5, 2, 42))
    soil_col = mud_col[None] * (0.55 + 0.9 * sn)[:, None]
    soil_col = soil_col * (1 - pebble[:, None]) + (np.array([0.36, 0.34, 0.30], np.float32)[None] * (0.7 + 0.6 * sn)[:, None]) * pebble[:, None]
    blades = smooth(0.62, 0.72, wn.fbm3(P * 38.0, 2, 43)) * smooth(0.4, 0.7, wn.fbm3(P * 2.1, 2, 44))
    soil_col = soil_col * (1 - 0.6 * blades[:, None]) + np.array([0.20, 0.23, 0.09], np.float32)[None] * (0.6 * blades)[:, None]
    # --- incised inscription (plinth front) and a cross on the shaft
    inscr = np.zeros(n, np.float32)
    on_front = (N[:, 1] < -0.75) & (y > -0.37) & (y < -0.29)
    gm = on_front & (np.abs(x) < 0.34) & (z > 0.94) & (z < 1.26)
    if gm.any():
        bm = glyph_bitmap()
        H, W = bm.shape
        u = ((x[gm] + 0.35) / 0.70 * W).astype(int)
        v = ((1.26 - z[gm]) / 0.40 * H).astype(int)
        ok = (u >= 0) & (u < W) & (v >= 0) & (v < H)
        tmp = np.zeros(gm.sum(), np.float32)
        tmp[ok] = bm[v[ok], u[ok]]
        inscr[gm] = tmp
    shaft = (N[:, 1] < -0.75) & (z > 2.5) & (z < 3.05) & (np.abs(x) < 0.2)
    xc = x - 0.0
    cross_v = (np.abs(xc) < 0.013) & (z > 2.62) & (z < 2.98)
    cross_h = (np.abs(xc) < 0.085) & (np.abs(z - 2.86) < 0.013)
    inscr = np.maximum(inscr, (shaft & (cross_v | cross_h)).astype(np.float32) * 0.9)
    # stone cut face colour: slightly fresher inside, grimed at the bottom
    col *= (1.0 - 0.22 * inscr)[:, None]
    col = np.where(soil[:, None], soil_col, col)
    col = cap_sat(col, 0.34)
    # --- height (metres)
    hgt = (0.0042 * wn.fbm3(P * 14.0, 4, 50) + 0.0016 * wn.fbm3(P * 70.0, 2, 51) - 0.0035 * pits - 0.0042 * cr
           + 0.0014 * patch + 0.0022 * mo - 0.0042 * inscr)
    # tooling: faint parallel chisel marks across the faces
    chisel = np.sin((x * 0.6 + z * 1.0 + y * 0.8) * 190.0 + wn.fbm3(P * 6.0, 2, 52) * 9.0) * wn.fbm3(P * 5.0, 2, 53)
    hgt += 0.0007 * chisel * (1 - patch)
    hgt = np.where(soil, 0.012 * sn + 0.012 * pebble - 0.002, hgt)
    rough = 0.86 + 0.10 * wn.fbm3(P * 9.0, 2, 60)
    rough = np.where(patch > 0.3, 0.96, rough)
    rough = np.where(mo > 0.3, 0.98, rough)
    rough = np.where(mud > 0.4, 0.78, rough)
    rough = np.where(soil, 1.0, rough)
    rough = np.where(inscr > 0.3, 0.92, rough)
    return col.astype(np.float32), hgt.astype(np.float32), np.clip(rough, 0, 1).astype(np.float32), np.zeros(n, np.float32)


def paint_iron(P, N, C, valid, texel_m, res):
    n = len(P)
    x, y, z = P[:, 0], P[:, 1], P[:, 2]
    dark = np.array([0.105, 0.098, 0.095], np.float32)[None] * (0.7 + 0.7 * wn.fbm3(P * 22.0, 3, 70))[:, None]
    rust_tex = tri_sample(load_tex("tex_rust"), P, N, 0.22)
    rust = cap_sat(rust_tex * np.array([0.62, 0.40, 0.26], np.float32) * 1.25 + np.array([0.04, 0.015, 0.0], np.float32), 0.52)
    bloom = smooth(0.40, 0.62, wn.fbm3(P * 14.0, 4, 71) + 0.10 * np.clip(N[:, 2], 0, 1) - 0.06)
    drip = smooth(0.5, 0.78, wn.fbm3(np.stack([x * 55.0, y * 55.0, z * 3.5], 1), 3, 72))
    rmask = np.clip(bloom * 0.9 + drip * 0.5 * (1 - np.abs(N[:, 2])), 0, 1)
    col = dark * (1 - rmask[:, None]) + rust * rmask[:, None]
    lime = smooth(0.66, 0.72, wn.fbm3(P * 9.0, 2, 73)) * 0.22                 # pale bird lime / lichen crumbs
    col = col * (1 - lime[:, None]) + np.array([0.46, 0.45, 0.38], np.float32)[None] * lime[:, None]
    col = cap_sat(col, 0.45)
    f1, _ = wn.worley3(P * 60.0, 74)
    dents = smooth(0.55, 0.30, f1) * 0.5
    hgt = 0.0012 * wn.fbm3(P * 40.0, 3, 75) - 0.0008 * dents + 0.0016 * rmask * wn.fbm3(P * 90.0, 2, 76) - 0.0016 * smooth(0.7, 0.75, wn.fbm3(P * 70.0, 2, 77))
    rough = np.clip(0.52 + 0.4 * rmask + 0.08 * wn.fbm3(P * 20.0, 2, 78), 0, 1)
    metal = np.clip((1 - rmask) * 0.55, 0, 1)
    return col.astype(np.float32), hgt.astype(np.float32), rough.astype(np.float32), metal.astype(np.float32)


def save_png(path: Path, arr: np.ndarray) -> None:
    Image.fromarray(np.clip(np.round(arr * 255.0), 0, 255).astype(np.uint8)).save(path, optimize=True, compress_level=9)


def bake(name: str, npz: Path, res: int, painter, out: Path, orm_res: int, normal_strength: float) -> dict:
    import time
    t0 = time.time()
    P, N, C, valid, texel_m, area = rasterise(npz, res)
    print(f"[paint] {name} rasterised {time.time() - t0:.0f}s", flush=True)
    ys, xs = np.nonzero(valid)
    Pv, Nv, Cv = P[ys, xs], N[ys, xs], C[ys, xs]
    col, hgt, rough, metal = painter(Pv, Nv, Cv, valid, texel_m, res)
    print(f"[paint] {name} painted {time.time() - t0:.0f}s", flush=True)
    A = np.zeros((res, res, 3), np.float32)
    H = np.zeros((res, res), np.float32)
    R = np.zeros((res, res), np.float32)
    M = np.zeros((res, res), np.float32)
    A[ys, xs], H[ys, xs], R[ys, xs], M[ys, xs] = col, hgt, rough, metal
    A, H, R, M = dilate(A, valid), dilate(H, valid), dilate(R, valid), dilate(M, valid)
    # cavity ambient occlusion from the height field, baked into the albedo (the house style: no AO slot in the glb)
    cav = blur(H, 7.0) - H
    ao = np.clip(1.0 - cav * 160.0 * normal_strength, 0.45, 1.0)
    Pfull = dilate(P, valid)
    ground = np.clip(0.55 + 0.45 * (Pfull[..., 2] / 0.35), 0.55, 1.0)
    ao = ao * ground
    A = np.clip(A * (0.70 + 0.30 * ao[..., None]), 0, 1)
    # normal map (OpenGL, +Y up in the image): slope from the height gradient, metres per texel
    gy, gx = np.gradient(blur(H, 0.7))
    sx = -gx / texel_m * normal_strength
    sy = gy / texel_m * normal_strength
    nz = np.ones_like(sx)
    ln = np.sqrt(sx * sx + sy * sy + nz * nz)
    nm = np.stack([sx / ln, sy / ln, nz / ln], axis=2) * 0.5 + 0.5
    save_png(out / f"{name}_albedo.png", A)
    save_png(out / f"{name}_normal.png", nm)
    for key, arr in (("rough", R), ("ao", ao), ("metal", M)):
        if key == "metal" and name == "stone":
            continue                                      # stone is never metallic: the material leaves metallic_tex unset
        im = Image.fromarray(np.clip(np.round(arr * 255.0), 0, 255).astype(np.uint8), mode="L").resize((orm_res, orm_res), Image.BILINEAR)
        im.save(out / f"{name}_{key}.png", optimize=True, compress_level=9)
    return {"res": res, "valid_texels": int(valid.sum()), "coverage": round(float(valid.mean()), 3), "texel_mm": round(texel_m * 1000, 2),
            "surface_m2": round(float(area), 2)}


def main() -> None:
    tmp, out = Path(sys.argv[1]), Path(sys.argv[2])
    out.mkdir(parents=True, exist_ok=True)
    rep = {"stone": bake("stone", tmp / "stone.npz", 2048, paint_stone, out, 1024, 1.0),
           "iron": bake("iron", tmp / "iron.npz", 1024, paint_iron, out, 512, 1.0)}
    (out / "report.json").write_text(json.dumps(rep, indent=2, sort_keys=True) + "\n", encoding="utf-8", newline="\n")
    print(json.dumps(rep))


if __name__ == "__main__":
    main()
