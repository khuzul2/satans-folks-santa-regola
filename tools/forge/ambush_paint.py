"""Texture painting passes for the night-ambush enemies (task P2-E). Imported by bake_body_albedo.py when the recipe has a "paint" block.

Blender 5.3 Python (numpy). Deterministic: its own numpy generator seeded from the recipe id and seed; never touches the bake's generator, so
bodies without a "paint" block bake exactly as before. Everything is painted per texel from the 3D position of that texel, like the base bake.

paint block keys (all optional):
  skin_mul [r,g,b]       replaces the warm multiply of M2-U (default there: 1.18, 1.02, 0.86)
  cloth_sat, cloth_value override CLOTH_SAT / CLOTH_VALUE
  mottle {colours, amount, scale}      large soft blotches of other skin colours (plague grey-green, grave pallor)
  veins {colour, amount, scale}        dark network under the skin
  sores {count, radius, core, rim}     weeping sores: dark core, sallow rim, wet (rough lower), dented in the normal map
  cracks {colour, amount, scale, char} burnt crust with dark red fissures, charred patches
  dirt {colour, amount, up_to_z}       grave soil and mud on skin and cloth, strongest low on the body and in clumps
  hollows {amount}                     sunken eyes: blue-black rings round the sockets, hollow cheeks
  cloth_spots {colour, amount}         mould and old stains on cloth
  smoke {tone, streak, rim}            shade: near-black body with cold grey drifting streaks, lighter at the silhouette-facing normals
  fray_pale {amount}                   pale loose threads on torn edges (shroud)
"""
from __future__ import annotations

import math

import numpy as np


def _fbm(rng: np.random.Generator, size: int, base: int, octaves: int, vn) -> np.ndarray:
    out = np.zeros((size, size))
    amp, tot = 1.0, 0.0
    for o in range(octaves):
        cx = base * (2 ** o)
        out += amp * vn(rng, size, cx, cx)
        tot += amp
        amp *= 0.5
    return out / tot


def _smooth(a: float, b: float, x: np.ndarray) -> np.ndarray:
    t = np.clip((x - a) / (b - a), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def _hex_lin(h: str) -> np.ndarray:
    h = h.lstrip("#")
    c = np.array([int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4)])
    return np.where(c <= 0.04045, c / 12.92, np.power((c + 0.055) / 1.055, 2.4))


def apply(rec: dict, c: dict, vn) -> dict:
    """c: context from the bake (arrays and the two colour images). Modifies c["skin_rgb"], c["cloth_rgb"] in place and returns
    {"height": array, "rough_skin": array, "notes": dict}."""
    pt = rec.get("paint") or {}
    size = c["SIZE"]
    seed = int(rec.get("seed", 1)) * 7919 + sum(ord(ch) for ch in rec["id"]) * 31
    rng = np.random.default_rng(seed)
    X, Y, Z, SEG = c["X"], c["Y"], c["Z"], c["SEG"]
    skin_w = c["skin_w"]
    skin_rgb, cloth_rgb = c["skin_rgb"], c["cloth_rgb"]
    body = c["body_zone"]
    head = c["head"]
    height = np.zeros((size, size))
    rough_delta = np.zeros((size, size))
    notes: dict = {}
    sk = (skin_w > 0.5) & body
    cl = (skin_w <= 0.5) & body

    mt = pt.get("mottle")
    if mt:
        scale = int(mt.get("scale", 6))
        for k, hexc in enumerate(mt["colours"]):
            n = _fbm(rng, size, scale + 3 * k, 4, vn)
            m = _smooth(0.52, 0.66, n) * float(mt.get("amount", 0.5))
            skin_rgb = skin_rgb * (1.0 - m[..., None]) + (_hex_lin(hexc) * (0.8 + 0.5 * c["fine"][..., None])) * m[..., None]
        notes["mottle"] = len(mt["colours"])

    vn_ = pt.get("veins")
    if vn_:
        a = _fbm(rng, size, int(vn_.get("scale", 9)), 3, vn)
        b = _fbm(rng, size, int(vn_.get("scale", 9)) + 5, 3, vn)
        ridge = np.clip(1.0 - np.minimum(np.abs(a - 0.5), np.abs(b - 0.5)) / 0.012, 0.0, 1.0)
        ridge *= _smooth(0.35, 0.65, c["mid"])
        m = ridge * float(vn_.get("amount", 0.5))
        skin_rgb = skin_rgb * (1.0 - m[..., None]) + _hex_lin(vn_["colour"]) * m[..., None]
        height -= 0.15 * ridge * sk

    sr = pt.get("sores")
    if sr:
        ys, xs = np.nonzero((c["bare"] > 0.5) & body & (Z < 1.62))
        core, rim = _hex_lin(sr["core"]), _hex_lin(sr["rim"])
        gy, gx = np.mgrid[0:size, 0:size]
        n_s = int(sr.get("count", 20))
        r_lo, r_hi = [float(v) for v in sr.get("radius", [10, 22])]
        placed = 0
        for _ in range(n_s * 3):
            if placed >= n_s or len(ys) == 0:
                break
            j = int(rng.integers(0, len(ys)))
            cy_, cx_ = int(ys[j]), int(xs[j])
            rad = r_lo + (r_hi - r_lo) * float(rng.random()) ** 2
            y0, y1, x0, x1 = max(0, cy_ - 40), min(size, cy_ + 40), max(0, cx_ - 40), min(size, cx_ + 40)
            sy, sx = gy[y0:y1, x0:x1], gx[y0:y1, x0:x1]
            ang = np.arctan2(sy - cy_, sx - cx_)
            rr = rad * (1.0 + 0.25 * np.sin(3 * ang + float(rng.random()) * 6.3) + 0.15 * np.sin(5 * ang + float(rng.random()) * 6.3))
            d = np.hypot(sy - cy_, sx - cx_)
            inside = skin_w[y0:y1, x0:x1] > 0.5
            if inside.mean() < 0.9:
                continue
            core_m = (1.0 - _smooth(0.45 * rr.min(), 0.62 * rr.max(), d)) * inside
            rim_m = ((1.0 - _smooth(rr.min() * 0.7, rr.max() * 1.15, d)) * inside)
            sub = skin_rgb[y0:y1, x0:x1]
            sub[:] = sub * (1.0 - 0.8 * rim_m[..., None]) + rim * (0.8 * rim_m[..., None])
            sub[:] = sub * (1.0 - 0.9 * core_m[..., None]) + core * (0.9 * core_m[..., None])
            height[y0:y1, x0:x1] -= 0.8 * core_m
            height[y0:y1, x0:x1] += 0.25 * (rim_m - core_m).clip(0)
            rough_delta[y0:y1, x0:x1] -= 0.35 * core_m
            placed += 1
        notes["sores"] = placed

    cr = pt.get("cracks")
    if cr:
        a = _fbm(rng, size, int(cr.get("scale", 10)), 4, vn)
        crack = np.clip(1.0 - np.abs(a - 0.5) / float(cr.get("width", 0.02)), 0.0, 1.0)
        char = _smooth(0.45, 0.70, _fbm(rng, size, 4, 4, vn)) * float(cr.get("char", 0.6))
        skin_rgb = skin_rgb * (1.0 - 0.55 * char[..., None])
        m = (crack * float(cr.get("amount", 0.8)))
        skin_rgb = skin_rgb * (1.0 - m[..., None]) + _hex_lin(cr["colour"]) * m[..., None] * (0.6 + 0.8 * c["fine"][..., None])
        height -= 0.5 * crack * sk
        rough_delta += 0.15 * char

    dt = pt.get("dirt")
    if dt:
        col = _hex_lin(dt["colour"])
        clump = _smooth(0.50, 0.66, _fbm(rng, size, 9, 4, vn)) * (0.55 + 0.9 * c["fine"])
        low = np.clip(1.0 - Z / float(dt.get("up_to_z", 1.1)), 0.0, 1.0) ** 0.8
        m = np.clip(clump * (0.30 + 0.85 * low) * float(dt.get("amount", 0.6)), 0.0, 0.92)
        skin_rgb = skin_rgb * (1.0 - m[..., None]) + col * m[..., None]
        cloth_rgb = cloth_rgb * (1.0 - m[..., None]) + col * m[..., None] * 0.9
        height += 0.25 * m

    ho = pt.get("hollows")
    if ho:
        hz0, hh = c["hz0"], c["hh"]
        fh = c["fh"]
        amt = float(ho.get("amount", 1.0))
        eye_z = hz0 + 0.575 * hh
        for sx in (-1.0, 1.0):
            d2 = ((X - sx * 0.034) / 1.0) ** 2 + ((Z - eye_z) / 0.8) ** 2
            ring = np.exp(-d2 / (2.0 * 0.022 ** 2)) * fh
            skin_rgb = skin_rgb * (1.0 - 0.80 * amt * ring[..., None]) + np.array([0.004, 0.006, 0.010]) * (0.8 * amt * ring[..., None])
        cheek = np.exp(-(((np.abs(X) - 0.058) ** 2 + (Z - (hz0 + 0.33 * hh)) ** 2) / (2.0 * 0.020 ** 2))) * fh
        skin_rgb = skin_rgb * (1.0 - 0.35 * amt * cheek[..., None])

    cs = pt.get("cloth_spots")
    if cs:
        n = _smooth(0.55, 0.68, _fbm(rng, size, 11, 4, vn)) * float(cs.get("amount", 0.5))
        cloth_rgb = cloth_rgb * (1.0 - n[..., None]) + _hex_lin(cs["colour"]) * n[..., None]

    fp = pt.get("fray_pale")
    if fp:
        wear = c["WEAR"]
        edge = np.clip((wear - 0.2) / 0.5, 0.0, 1.0) * c["fine"]
        cloth_rgb = cloth_rgb + np.array([0.20, 0.19, 0.17]) * (edge * float(fp.get("amount", 0.4)))[..., None] * cl[..., None]

    sm = pt.get("smoke")
    if sm:
        tone = _hex_lin(sm.get("tone", "#08090B"))
        base_a = _fbm(rng, size, 6, 4, vn)
        streak = vn(rng, size, 40, 4) * 0.5 + _fbm(rng, size, 12, 3, vn) * 0.5
        lift = np.clip(streak - 0.45, 0.0, 1.0) * 2.0 * float(sm.get("streak", 0.5))
        cool = np.array([0.020, 0.024, 0.032])
        both = tone * (0.7 + 0.6 * base_a[..., None]) + cool * lift[..., None]
        skin_rgb = both
        cloth_rgb = both * (0.9 + 0.2 * c["fine"][..., None])
        rough_delta += 0.1

    la = pt.get("lashes")
    if la:                                                   # scourge welts across the bare back: slanting stripes, raw red with a bruised rim
        back = sk & (Y > 0.0) & (np.abs(X) < 0.22) & (Z > float(la.get("z0", 1.0))) & (Z < float(la.get("z1", 1.52))) & (SEG == 0)
        welt = np.zeros((size, size))
        core, rim = _hex_lin(la.get("core", "#5A0E0A")), _hex_lin(la.get("rim", "#4A2A3A"))
        for k in range(int(la.get("count", 16))):
            cx_ = (float(rng.random()) - 0.5) * 0.30
            cz_ = float(la.get("z0", 1.0)) + 0.10 + float(rng.random()) * (float(la.get("z1", 1.52)) - float(la.get("z0", 1.0)) - 0.2)
            ang = math.radians(25.0 + 40.0 * float(rng.random())) * (1.0 if rng.random() < 0.5 else -1.0)
            ln = 0.09 + 0.12 * float(rng.random())
            wd = 0.004 + 0.004 * float(rng.random())
            along = (X - cx_) * math.cos(ang) + (Z - cz_) * math.sin(ang)
            across = np.abs(-(X - cx_) * math.sin(ang) + (Z - cz_) * math.cos(ang))
            welt = np.maximum(welt, np.clip(1.0 - across / wd, 0.0, 1.0) * np.clip(1.0 - np.abs(along) / ln, 0.0, 1.0) ** 0.5)
        welt *= back
        halo = np.clip(welt * 3.0, 0.0, 1.0) * 0.0 + np.clip(_smooth(0.0, 0.5, welt), 0.0, 1.0)
        skin_rgb = skin_rgb * (1.0 - 0.6 * halo[..., None]) + rim * (0.6 * halo[..., None])
        hard = _smooth(0.4, 0.8, welt)
        skin_rgb = skin_rgb * (1.0 - 0.9 * hard[..., None]) + core * (0.9 * hard[..., None])
        height += 0.5 * hard
        notes["lashes"] = int(la.get("count", 16))

    skin_rgb = np.clip(skin_rgb, 0.0, 1.0)
    cloth_rgb = np.clip(cloth_rgb, 0.0, 4.0)
    c["skin_rgb"], c["cloth_rgb"] = skin_rgb, cloth_rgb
    return {"height": height, "rough_delta": rough_delta, "notes": notes}
