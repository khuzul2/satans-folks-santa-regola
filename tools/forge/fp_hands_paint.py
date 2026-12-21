"""Skin texture set of the first-person hands (P2-F): albedo, normal, roughness, occlusion, 1024 px, painted by script.

Called by forge_fp_hands.py. The mesh is rasterised into its UV layout; every texel knows its 3D position (skeleton space, hand at game
size), its normal, its nail weight and its distance to the finger bones, and the skin is painted from those, so no feature meets a UV seam:
weathered male skin (sun on the backs, pale palms), pores, knuckle and joint creases, veins, nails with dirt under and round them, calluses,
two old scars and grime in the creases. Deterministic: fixed seeds, numpy only. Not run by itself.
"""
from __future__ import annotations

import struct
import zlib
from pathlib import Path

import numpy as np

SIZE = 1024
FINGERS = ("index", "middle", "ring", "pinky")


# ------------------------------------------------------------------------------------------------ noise

def _hash3(ix: np.ndarray, iy: np.ndarray, iz: np.ndarray, seed: int) -> np.ndarray:
    h = (ix * 374761393 + iy * 668265263 + iz * 2147483647 + seed * 1274126177) & 0xFFFFFFFF
    h = (h ^ (h >> 13)) * 1274126177 & 0xFFFFFFFF
    h = h ^ (h >> 16)
    return (h & 0xFFFF).astype(np.float64) / 65535.0


def vnoise(p: np.ndarray, freq: float, seed: int, stretch: tuple[float, float, float] = (1.0, 1.0, 1.0)) -> np.ndarray:
    """3D value noise in 0..1 for points (n, 3); `stretch` scales the three axes (anisotropic: veins run along the arm)."""
    q = p * freq * np.array(stretch)
    i = np.floor(q).astype(np.int64)
    f = q - i
    f = f * f * (3.0 - 2.0 * f)
    out = np.zeros(len(p))
    for dx in (0, 1):
        for dy in (0, 1):
            for dz in (0, 1):
                w = (f[:, 0] if dx else 1 - f[:, 0]) * (f[:, 1] if dy else 1 - f[:, 1]) * (f[:, 2] if dz else 1 - f[:, 2])
                out += w * _hash3(i[:, 0] + dx, i[:, 1] + dy, i[:, 2] + dz, seed)
    return out


def fbm(p: np.ndarray, freq: float, seed: int, octaves: int = 4, stretch: tuple[float, float, float] = (1.0, 1.0, 1.0)) -> np.ndarray:
    tot = np.zeros(len(p))
    amp = 1.0
    norm = 0.0
    for o in range(octaves):
        tot += amp * vnoise(p, freq * (2 ** o), seed + 17 * o, stretch)
        norm += amp
        amp *= 0.5
    return tot / norm


# ------------------------------------------------------------------------------------------------ rasterising

def _vertex_normals(co: np.ndarray, faces: list[tuple[int, ...]]) -> np.ndarray:
    n = np.zeros_like(co)
    for f in faces:
        for k in range(1, len(f) - 1):
            a, b, c = co[f[0]], co[f[k]], co[f[k + 1]]
            fn = np.cross(b - a, c - a)
            for vi in (f[0], f[k], f[k + 1]):
                n[vi] += fn
    ln = np.linalg.norm(n, axis=1, keepdims=True)
    return n / np.maximum(ln, 1e-12)


def rasterise(arr: dict, size: int) -> dict[str, np.ndarray]:
    """Per-texel attribute maps from the UV layout: pos, normal, nail, valid. Seam texels get the nearest triangle."""
    co = arr["co"]
    nrm = _vertex_normals(co, arr["faces"])
    nails = arr["nails"]
    pos = np.zeros((size, size, 3))
    nor = np.zeros((size, size, 3))
    nail = np.zeros((size, size))
    valid = np.zeros((size, size), bool)
    for fi, f in enumerate(arr["faces"]):
        uv = np.array(arr["loop_uv"][fi])
        for k in range(1, len(f) - 1):
            ids = (0, k, k + 1)
            t = uv[list(ids)] * size
            vi = [f[i] for i in ids]
            x0, y0 = int(np.floor(t[:, 0].min())) - 1, int(np.floor(t[:, 1].min())) - 1
            x1, y1 = int(np.ceil(t[:, 0].max())) + 1, int(np.ceil(t[:, 1].max())) + 1
            x0, y0, x1, y1 = max(x0, 0), max(y0, 0), min(x1, size - 1), min(y1, size - 1)
            if x1 < x0 or y1 < y0:
                continue
            xs, ys = np.meshgrid(np.arange(x0, x1 + 1) + 0.5, np.arange(y0, y1 + 1) + 0.5)
            d = (t[1, 1] - t[2, 1]) * (t[0, 0] - t[2, 0]) + (t[2, 0] - t[1, 0]) * (t[0, 1] - t[2, 1])
            if abs(d) < 1e-9:
                continue
            l0 = ((t[1, 1] - t[2, 1]) * (xs - t[2, 0]) + (t[2, 0] - t[1, 0]) * (ys - t[2, 1])) / d
            l1 = ((t[2, 1] - t[0, 1]) * (xs - t[2, 0]) + (t[0, 0] - t[2, 0]) * (ys - t[2, 1])) / d
            l2 = 1.0 - l0 - l1
            m = (l0 >= -0.02) & (l1 >= -0.02) & (l2 >= -0.02)
            if not m.any():
                continue
            px = (xs[m] - 0.5).astype(int)
            py = (ys[m] - 0.5).astype(int)
            w = np.stack([l0[m], l1[m], l2[m]], axis=1)
            pos[py, px] = w @ co[vi]
            nor[py, px] = w @ nrm[vi]
            nail[py, px] = w @ nails[vi]
            valid[py, px] = True
    nor /= np.maximum(np.linalg.norm(nor, axis=2, keepdims=True), 1e-9)
    return {"pos": pos, "nor": nor, "nail": nail, "valid": valid}


def dilate(img: np.ndarray, valid: np.ndarray, steps: int = 8) -> np.ndarray:
    """Pads the islands so mip levels and bilinear filtering never read the empty background."""
    img = img.copy()
    ok = valid.copy()
    for _ in range(steps):
        acc = np.zeros_like(img)
        cnt = np.zeros(ok.shape)
        for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1), (1, 1), (-1, -1), (1, -1), (-1, 1)):
            sh_ok = np.roll(np.roll(ok, dy, axis=0), dx, axis=1)
            sh = np.roll(np.roll(img, dy, axis=0), dx, axis=1)
            acc += sh * sh_ok[..., None] if img.ndim == 3 else sh * sh_ok
            cnt += sh_ok
        grow = (~ok) & (cnt > 0)
        if img.ndim == 3:
            img[grow] = acc[grow] / cnt[grow][:, None]
        else:
            img[grow] = acc[grow] / cnt[grow]
        ok = ok | grow
    return img


# ------------------------------------------------------------------------------------------------ painting

def _seg_dist(p: np.ndarray, a: np.ndarray, b: np.ndarray) -> tuple[np.ndarray, np.ndarray]:
    ab = b - a
    t = np.clip(((p - a) @ ab) / (ab @ ab), 0.0, 1.0)
    q = a + t[:, None] * ab
    return np.linalg.norm(p - q, axis=1), t


def _smooth(a: float, b: float, x: np.ndarray) -> np.ndarray:
    t = np.clip((x - a) / (b - a), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def paint_skin(arr: dict, lh: dict, hs: float, out_dir: Path) -> dict:
    ras = rasterise(arr, SIZE)
    valid = ras["valid"]
    idx = np.nonzero(valid.ravel())[0]
    P = ras["pos"].reshape(-1, 3)[idx]
    N = ras["nor"].reshape(-1, 3)[idx]
    nail_pts = arr["co"][arr["nails"] > 0.4]
    nail_d = np.full(len(idx), 1e9)
    for c0 in range(0, len(idx), 100000):
        chunk = ras["pos"].reshape(-1, 3)[idx][c0:c0 + 100000]
        nail_d[c0:c0 + 100000] = np.min(np.linalg.norm(chunk[:, None, :] - nail_pts[None, :, :], axis=2), axis=1)
    nail_w = 1.0 - np.clip((nail_d - 0.0035) / 0.004, 0.0, 1.0)             # the group marks the fingertip patch only: grow a plate round it
    wl = np.array([lh["hand_l"].x, lh["hand_l"].y, lh["hand_l"].z])
    rel = P - wl                                                           # wrist-centred, skeleton metres at game size
    rng_seed = 4242

    def joint(name: str) -> np.ndarray:
        v = lh[name]
        return wl + hs * (np.array([v.x, v.y, v.z]) - wl)

    # --- finger chains: distance to the nearest bone segment, axial coordinate along it
    best_d = np.full(len(P), 1e9)
    wr = np.zeros(len(P))                                                  # joint-crease strength
    callus = np.zeros(len(P))
    tip_w = np.zeros(len(P))
    chains = {f: [joint(f"{f}_0{k}_l") for k in (1, 2, 3)] + [joint(f"{f}_04_leaf_l")] for f in FINGERS}
    chains["thumb"] = [joint(f"thumb_0{k}_l") for k in (1, 2, 3)] + [joint("thumb_04_leaf_l")]
    for fname, pts in chains.items():
        for si in range(3):
            d, t = _seg_dist(P, pts[si], pts[si + 1])
            near = d < 0.016
            best_d = np.minimum(best_d, np.where(near, d, 1e9))
        axis = pts[3] - pts[0]
        ax_len = np.linalg.norm(axis)
        axu = axis / ax_len
        along = (P - pts[0]) @ axu
        perp = np.linalg.norm(P - pts[0] - np.outer(along, axu), axis=1)
        on_finger = (perp < 0.017) & (along > -0.012) & (along < ax_len + 0.004)
        for ji, jp in enumerate(pts[:3]):
            jd = (P - jp) @ axu
            envelope = np.exp(-(jd / 0.0055) ** 2) * on_finger
            lines = np.zeros(len(P))
            for oi, off in enumerate((-0.0018, 0.0020)):
                wob = (vnoise(P, 260.0, rng_seed + 70 + oi + 7 * ji) - 0.5) * 0.0016
                lines = np.maximum(lines, np.exp(-((jd - off + wob) / 0.0011) ** 2) * (0.55 + 0.45 * vnoise(P, 140.0, rng_seed + 90 + oi)))
            wr += envelope * lines * (0.55 if ji == 0 else 1.0)               # the knuckle (first joint) is smoother
        tip = _smooth(ax_len * 0.72, ax_len * 0.98, along) * on_finger
        tip_w = np.maximum(tip_w, tip)
        pad = on_finger & (along > 0.0)
        callus = np.maximum(callus, np.exp(-((along - 0.35 * ax_len) / 0.012) ** 2) * pad * 0.6)
    wr = np.clip(wr, 0.0, 1.0)

    back = np.clip(N[:, 2] * 1.4 + 0.05, -1.0, 1.0)                        # T-pose, palm down: the back of the hand faces +Z
    dorsal = _smooth(-0.15, 0.35, back)
    palmar = 1.0 - dorsal
    along_arm = rel[:, 0]
    forearm = _smooth(0.0, -0.05, along_arm)
    n_low = fbm(P, 28.0, rng_seed, 3)
    n_mid = fbm(P, 95.0, rng_seed + 5, 3)
    pores = vnoise(P, 520.0, rng_seed + 9)
    grain = vnoise(P, 1400.0, rng_seed + 11)

    # --- base colour: sunburnt, weathered male skin, palms paler and yellower
    # P3-K: the art director found the hands saturated orange plastic: the base is 25 % nearer #8C857A (0.55, 0.52, 0.48) and the shader's tint is white
    grey = np.array([0.549, 0.522, 0.478])
    base_back = np.array([0.60, 0.43, 0.34]) * 0.75 + grey * 0.25
    base_palm = np.array([0.68, 0.52, 0.43]) * 0.75 + grey * 0.25
    col = base_back * dorsal[:, None] + base_palm * palmar[:, None]
    tone = (n_low - 0.5) * 0.12 + (n_mid - 0.5) * 0.06
    col = col * (1.0 + tone[:, None])
    sun = _smooth(0.25, 0.75, fbm(P + 3.1, 16.0, rng_seed + 21, 3)) * dorsal
    col = col + sun[:, None] * np.array([0.035, -0.010, -0.018])                # ruddy, sun-baked patches on the back
    ruddy_knuckle = np.zeros(len(P))
    for fname, pts in chains.items():
        ruddy_knuckle = np.maximum(ruddy_knuckle, np.exp(-(np.linalg.norm(P - pts[0], axis=1) / 0.011) ** 2))
    col = col + (ruddy_knuckle * dorsal)[:, None] * np.array([0.07, -0.025, -0.02])      # knuckle redness
    col = col * (1.0 + (pores - 0.5)[:, None] * 0.07 + (grain - 0.5)[:, None] * 0.04)
    # callused pads: paler, yellowish and a touch grey
    cal = np.clip(callus * palmar, 0.0, 1.0) + _smooth(0.4, 0.8, fbm(P + 9.0, 40.0, rng_seed + 31, 2)) * palmar * 0.35 * (1 - forearm)
    col = col * (1 - cal[:, None] * 0.35) + cal[:, None] * 0.35 * np.array([0.66, 0.56, 0.42])

    # --- veins: thin raised blue-green ridges along the arm on the back of the hand and the forearm
    vein_n = np.abs(vnoise(P, 36.0, rng_seed + 41, (0.35, 1.0, 1.0)) - 0.5) * 2.0
    vein_n2 = np.abs(vnoise(P + 1.7, 52.0, rng_seed + 43, (0.4, 1.0, 1.0)) - 0.5) * 2.0
    veins = np.clip(1.0 - np.minimum(vein_n, vein_n2) * 9.0, 0.0, 1.0) * dorsal * _smooth(-0.1, 0.02, rel[:, 0] * -1.0 + 0.02)
    veins *= 1.0
    col = col * (1 - veins[:, None] * 0.30) + veins[:, None] * 0.30 * np.array([0.40, 0.44, 0.52])

    # --- creases, grime, soot
    palm_lines = np.zeros(len(P))
    for ci, (a, b) in enumerate((("index_01_l", "pinky_01_l"), ("thumb_01_l", "index_01_l"))):
        pa = wl + hs * (np.array(list(lh[a])) - wl) + np.array([-0.012 + 0.012 * ci, 0.0, 0.0])
        pb = wl + hs * (np.array(list(lh[b])) - wl) + np.array([-0.026 + 0.012 * ci, 0.0, 0.0])
        d, _ = _seg_dist(P, pa, pb)
        palm_lines = np.maximum(palm_lines, np.exp(-(d / 0.0016) ** 2) * palmar * (1 - forearm))
    crease = np.clip(wr + palm_lines * 0.9, 0.0, 1.0)
    grime_n = fbm(P + 5.0, 55.0, rng_seed + 51, 4)
    grime = np.clip(_smooth(0.45, 0.8, grime_n) * 0.55 + crease * 0.35 + tip_w * 0.25 + (1 - dorsal) * 0.08, 0.0, 1.0)
    # scuffed grey-black soot smudge on the back of the hand and near the wrist
    soot = _smooth(0.6, 0.85, fbm(P + 11.0, 22.0, rng_seed + 53, 3)) * dorsal * 0.5
    dirt_col = np.array([0.26, 0.19, 0.14])
    col = col * (1 - grime[:, None] * 0.30) + grime[:, None] * 0.30 * dirt_col * 1.2
    col = col * (1 - soot[:, None] * 0.35) + soot[:, None] * 0.35 * np.array([0.17, 0.15, 0.14])

    # --- scars: a pale slash across the back of the hand, a smaller one on the first knuckle, a bruise
    def scar(a: np.ndarray, b: np.ndarray, width: float) -> np.ndarray:
        d, t = _seg_dist(P, wl + np.array(a), wl + np.array(b))
        wob = (vnoise(P, 400.0, rng_seed + 61) - 0.5) * width * 0.6
        return np.clip(1.0 - np.abs(d + wob) / width, 0.0, 1.0) * dorsal * np.sin(np.pi * t)

    s1 = scar([0.032, 0.018, 0.02], [0.062, -0.002, 0.02], 0.0013)
    s2 = scar(list(joint("index_01_l") - wl + np.array([-0.004, -0.004, 0.012])), list(joint("index_01_l") - wl + np.array([0.004, 0.008, 0.012])), 0.0011)
    s3 = scar([0.012, -0.012, 0.018], [0.03, -0.01, 0.018], 0.0009)
    scars = np.clip(s1 + s2 + s3, 0.0, 1.0)
    col = col * (1 - scars[:, None] * 0.55) + scars[:, None] * 0.55 * np.array([0.74, 0.55, 0.50])
    bruise = np.exp(-(np.linalg.norm(rel - np.array([0.045, -0.02, 0.02]), axis=1) / 0.016) ** 2) * dorsal * 0.35
    col = col * (1 - bruise[:, None]) + bruise[:, None] * np.array([0.42, 0.30, 0.36])

    # --- nails: pale plates, a dark rim, dirt trapped under the free edge
    nail = _smooth(0.45, 0.7, nail_w) * dorsal
    rim = _smooth(0.05, 0.4, nail_w) * (1 - _smooth(0.45, 0.7, nail_w)) * dorsal
    ridges = 0.5 + 0.5 * np.sin(rel[:, 1] * 2200.0 + n_mid * 6.0)
    nail_col = np.array([0.74, 0.58, 0.52]) * (0.96 + 0.06 * ridges[:, None])
    free_edge = tip_w * nail
    nail_col = nail_col * (1 - free_edge[:, None] * 0.6) + free_edge[:, None] * 0.6 * np.array([0.22, 0.16, 0.11])
    col = col * (1 - nail[:, None]) + nail[:, None] * nail_col
    col = col * (1 - rim[:, None] * 0.55) + rim[:, None] * 0.55 * np.array([0.32, 0.22, 0.17])
    col = np.clip(col, 0.02, 0.95)

    # --- height (normal map): pores, creases, veins, nail plates, scars, pad softness
    h = (pores - 0.5) * 0.03 + (grain - 0.5) * 0.02 + (n_mid - 0.5) * 0.06
    h -= wr * 0.35
    h -= palm_lines * 0.4
    h += veins * 0.09
    h -= scars * 0.5
    h += nail * 0.12 + rim * 0.05                                           # P3-K: a nail plate is nearly flat: the strong relief lit thin bright slivers along the finger edges
    h += ruddy_knuckle * dorsal * 0.35
    h *= (1.0 - cal * 0.5)
    # --- roughness: dry skin, oily tendons, smooth nails, dirty creases rougher
    rough = 0.74 + (n_mid - 0.5) * 0.18 + grime * 0.15 + cal * 0.08 - nail * 0.36 - veins * 0.06
    rough = np.clip(rough, 0.25, 1.0)
    # --- occlusion: creases and the clenched notches between the fingers
    ao = np.clip(1.0 - wr * 0.45 - palm_lines * 0.4 - grime * 0.10, 0.45, 1.0)

    def to_img(v: np.ndarray, ch: int) -> np.ndarray:
        img = np.zeros((SIZE * SIZE, ch))
        img[idx] = v.reshape(len(idx), ch)
        return img.reshape(SIZE, SIZE, ch)

    alb_img = dilate(to_img(col, 3), valid)
    h_img = dilate(to_img(h, 1)[..., 0], valid)
    for _ in range(2):
        h_img = (h_img + np.roll(h_img, 1, 0) + np.roll(h_img, -1, 0) + np.roll(h_img, 1, 1) + np.roll(h_img, -1, 1)) / 5.0
    gy, gx = np.gradient(h_img)
    strength = 9.0
    nx, ny = -gx * strength, -gy * strength                                 # height gradient, V up (OpenGL convention, as Godot reads it)
    nz = np.ones_like(nx)
    ln = np.sqrt(nx * nx + ny * ny + nz * nz)
    nrm_img = np.stack([nx / ln, ny / ln, nz / ln], axis=2) * 0.5 + 0.5
    rough_img = dilate(to_img(rough, 1)[..., 0], valid)
    ao_img = dilate(to_img(ao, 1)[..., 0], valid)

    out_dir.mkdir(parents=True, exist_ok=True)
    files = {
        "fp_skin_albedo.png": _rgb8(alb_img),
        "fp_skin_normal.png": _rgb8(nrm_img),
        "fp_skin_roughness.png": _rgb8(np.stack([rough_img] * 3, axis=2)),
        "fp_skin_ao.png": _rgb8(np.stack([ao_img] * 3, axis=2)),
    }
    for name, img in files.items():
        _write_png(out_dir / name, img)
    covered = float(valid.mean())
    return {"files": sorted(files), "size": SIZE, "uv_coverage": round(covered, 3)}


def _rgb8(a: np.ndarray) -> np.ndarray:
    # image rows: texel (x, y) with V up in Blender UVs -> PNG top row is V = 1
    return np.round(np.clip(a, 0.0, 1.0)[::-1] * 255.0).astype(np.uint8)


def _write_png(path: Path, arr: np.ndarray) -> None:
    h, w, c = arr.shape
    raw = b"".join(b"\x00" + arr[y].tobytes() for y in range(h))

    def chunk(tag: bytes, data: bytes) -> bytes:
        body = tag + data
        return struct.pack(">I", len(data)) + body + struct.pack(">I", zlib.crc32(body) & 0xFFFFFFFF)

    png = (b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0))
           + chunk(b"IDAT", zlib.compress(raw, 9)) + chunk(b"IEND", b""))
    path.write_bytes(png)
