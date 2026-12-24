"""Colour grade of the artist's first-person arms textures (art-direction.md 5.5; P3-R). numpy only (runs inside Blender).

The source maps (CC BY 4.0, "First Person arms" by DJMaesen, see CREDITS.md) show near-black fingerless gloves, a black cloth sleeve and
pale pink skin. The game wants worn, grim, medieval: the gloves become aged dark leather, the sleeve a dark grey wool, the skin a
plain working man's tone with grime round the nails and in the creases. The source files are never touched: the grade is computed here from
the source maps every time (deterministic: a fixed seed, no clock), and the graded maps are what the game loads.

Regions come from the mesh, not from guesses about colour: every face is rasterised into the UV sheet and labelled sleeve (weighted to the
upper arm and elbow bones) or hand; inside the hand label the bare skin (fingertips) is told from the glove by its saturation.
"""
from __future__ import annotations

import numpy as np

# P3-X3: the picture is black and white except blood and fire (art-direction.md 2.1, 2.3), so the maps carry hardly any colour of their own (saturation
# under 15 %, still a touch warm): only the light of a flame colours the hands. Light and dark are as before, but for the soot.
SEED = 20261221
SLEEVE_BASE = np.array([0.325, 0.308, 0.288])    # sRGB: grey wool (P3-X: lighter, the shader no longer adds a false lamp shine)
LEATHER_BASE = np.array([0.275, 0.258, 0.240])     # sRGB: aged grey-brown leather
LEATHER_CONTRAST = 0.55                          # exponent on the artist's light and dark: at 1 the rubbed patches read as orange on black
SKIN_TARGET_MUL = np.array([0.575, 0.557, 0.545])     # plain working man's skin: darker and flatter than the source's pink
SKIN_DESAT = 0.8
NAIL_SHINE = 0.75                                  # brightest channel of the source: above it only nails and skin (the glove's lightest wear stays under 0.4)
SOOT = 0.25                                        # deepest soot on the glove (P3-X3: was 0.45, the right glove lay in a patch of it and read black by day)
GRIME = np.array([0.165, 0.155, 0.143])             # dirt and soot, sRGB

# P3-45: a trace of brown in the gloves and the people's skin tone on the bare fingers. The picture's grade (art-direction.md 2.3) takes nearly all
# colour from anything dim, so by day the hands need more light and more colour in the map than at night, where a flame colours them already: a map for
# the night, one for the day and two between them (FpArms.day_step picks one by the hour).
# Of a chroma only the ratios of its linear channels count; a gain is a factor on the grade's own grey (GREY_W, content/light/mood_tuning.tres).
GREY_W = np.array([0.04, 0.56, 0.40])
GLOVE_CHROMA = ("FFE6D0", "FFC8B1")                 # night, day: always paler in colour than the skin
GLOVE_GAIN = (1.0, 2.4)
BARE_CHROMA = ("FFDCC4", "FFCDAE")
BARE_GAIN = (0.95, 2.7)
STEPS = 3                                           # night (0) to day (3)


def rasterise_labels(size: int, tris_uv: np.ndarray, labels: np.ndarray) -> np.ndarray:
    """tris_uv: (n, 3, 2) in 0..1 with v up; labels: (n,) ints > 0. Returns (size, size) int labels, 0 where no face (row 0 = top of the image)."""
    out = np.zeros((size, size), dtype=np.int8)
    px = tris_uv.copy() * size
    px[:, :, 1] = size - px[:, :, 1]
    for tri, lab in zip(px, labels):
        x0 = max(int(np.floor(tri[:, 0].min())), 0)
        x1 = min(int(np.ceil(tri[:, 0].max())) + 1, size)
        y0 = max(int(np.floor(tri[:, 1].min())), 0)
        y1 = min(int(np.ceil(tri[:, 1].max())) + 1, size)
        if x1 <= x0 or y1 <= y0:
            continue
        xs, ys = np.meshgrid(np.arange(x0, x1) + 0.5, np.arange(y0, y1) + 0.5)
        (ax, ay), (bx, by), (cx, cy) = tri
        den = (by - cy) * (ax - cx) + (cx - bx) * (ay - cy)
        if abs(den) < 1e-9:
            continue
        l1 = ((by - cy) * (xs - cx) + (cx - bx) * (ys - cy)) / den
        l2 = ((cy - ay) * (xs - cx) + (ax - cx) * (ys - cy)) / den
        l3 = 1.0 - l1 - l2
        inside = (l1 >= -0.02) & (l2 >= -0.02) & (l3 >= -0.02)
        out[y0:y1, x0:x1][inside] = lab
    return out


def fill_gaps(lab: np.ndarray, steps: int) -> np.ndarray:
    """Grows labelled pixels into the empty padding round the islands."""
    lab = lab.copy()
    for _ in range(steps):
        if not (lab == 0).any():
            break
        grown = lab.copy()
        for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1), (1, 1), (-1, -1), (1, -1), (-1, 1)):
            shifted = np.roll(np.roll(lab, dy, axis=0), dx, axis=1)
            take = (grown == 0) & (shifted > 0)
            grown[take] = shifted[take]
        lab = grown
    return lab


def box_blur(a: np.ndarray, radius: int) -> np.ndarray:
    """Separable box blur with wrap-around on (h, w)."""
    if radius <= 0:
        return a.astype(np.float64)
    out = a.astype(np.float64)
    for axis in (0, 1):
        acc = out.copy()
        for s in range(1, radius + 1):
            acc += np.roll(out, s, axis=axis) + np.roll(out, -s, axis=axis)
        out = acc / (2 * radius + 1)
    return out


def big_blur(a: np.ndarray, radius: int) -> np.ndarray:
    """A wide blur: a few passes of a smaller box (close to a gaussian)."""
    r = max(1, radius // 3)
    out = a
    for _ in range(3):
        out = box_blur(out, r)
    return out


def fbm(size: int, rng: np.random.Generator, octaves: int = 5, base: int = 6) -> np.ndarray:
    """Value-noise fbm in 0..1 (bilinear up-sampling of random grids with wrap)."""
    total = np.zeros((size, size))
    amp = 1.0
    norm = 0.0
    for o in range(octaves):
        n = base * (2 ** o)
        g = rng.random((n, n))
        ys = np.arange(size) / size * n
        y0 = np.floor(ys).astype(int) % n
        y1 = (y0 + 1) % n
        fy = (ys - np.floor(ys))
        fy = fy * fy * (3 - 2 * fy)
        fyc = fy[:, None]
        fxr = fy[None, :]
        a = (g[y0][:, y0] * (1 - fyc) * (1 - fxr) + g[y0][:, y1] * (1 - fyc) * fxr
             + g[y1][:, y0] * fyc * (1 - fxr) + g[y1][:, y1] * fyc * fxr)
        total += a * amp
        norm += amp
        amp *= 0.5
    return total / norm


def luminance(rgb: np.ndarray) -> np.ndarray:
    return rgb[..., 0] * 0.2126 + rgb[..., 1] * 0.7152 + rgb[..., 2] * 0.0722


def skin_mask(src: np.ndarray, labels: np.ndarray) -> np.ndarray:
    mx = src.max(axis=2)
    mn = src.min(axis=2)
    sat = (mx - mn) / np.maximum(mx, 1e-4)
    # the shine on a nail is too pale for the saturation test (it came out as a leather-coloured speck on the thumbnail): nothing on the glove is that bright
    skin = (labels == 2) & (((sat > 0.2) & (mx > 0.3)) | (mx > NAIL_SHINE))
    return box_blur(skin.astype(np.float64), 1) > 0.5


def region_map(src: np.ndarray, labels: np.ndarray) -> np.ndarray:
    """The regions in flat colours: bare skin red, sleeve green, glove blue."""
    skin = skin_mask(src, labels)
    return np.stack([skin, labels == 1, (labels == 2) & ~skin], axis=2).astype(np.float64)


def grade_albedo(src: np.ndarray, labels: np.ndarray) -> tuple[np.ndarray, dict]:
    """src: (h, w, 3) sRGB 0..1; labels: (h, w) 1 sleeve, 2 hand. Returns the graded sRGB map and its statistics."""
    h = src.shape[0]
    rng = np.random.default_rng(SEED)
    lum = luminance(src)
    sleeve = labels == 1
    skin = skin_mask(src, labels)
    glove = (labels == 2) & ~skin
    out = src.copy()
    n_low = fbm(h, rng, 4, 3)
    n_mid = fbm(h, rng, 5, 8)
    n_hi = box_blur(rng.random((h, h)), 1)

    # sleeve: wool. Keep the artist's folds (luminance against its own local mean), lift it from black to grey-umber, add a grain.
    local = big_blur(lum, 48) + 0.015
    rel = np.clip(lum / local, 0.35, 2.6)
    wool = SLEEVE_BASE[None, None, :] * (rel ** 1.15)[:, :, None]
    wool *= (0.82 + 0.36 * n_low)[:, :, None]
    wool *= (0.93 + 0.14 * n_hi)[:, :, None]
    wool *= (0.92 + 0.16 * n_mid)[:, :, None]
    out[sleeve] = wool[sleeve]

    # gloves: aged leather. Seams, stitching and the artist's wear stay; patchy fading and soot on top.
    gl_mean = float(lum[glove].mean()) if glove.any() else 0.1
    rel_g = np.clip((lum + 0.008) / (gl_mean + 0.008), 0.12, 2.0) ** LEATHER_CONTRAST
    leather = LEATHER_BASE[None, None, :] * rel_g[:, :, None]
    fade = np.clip((n_mid - 0.5) * 2.4, 0.0, 1.0)
    pale = np.array([0.36, 0.340, 0.318])[None, None, :] * rel_g[:, :, None]
    leather = leather * (1.0 - 0.25 * fade)[:, :, None] + pale * (0.25 * fade)[:, :, None]
    soot = np.clip((0.42 - n_low) * 3.0, 0.0, 1.0)
    leather *= (1.0 - SOOT * soot)[:, :, None]
    leather *= (0.9 + 0.2 * n_hi)[:, :, None]
    out[glove] = leather[glove]

    # skin: a plain working man's tone, flatter and darker than the source's pink; grime round the nails and in the creases.
    skin_c = src * (1.0 - SKIN_DESAT) + lum[..., None] * SKIN_DESAT
    skin_c = skin_c * SKIN_TARGET_MUL[None, None, :]
    if skin.any():
        nail = skin & (lum > 0.72)
    else:
        nail = skin
    ring = (box_blur(nail.astype(np.float64), 11) > 0.04) & ~nail
    dirt = np.clip(0.16 * (1.0 - n_mid) + 0.30 * ring + 0.30 * np.clip((0.4 - n_low) * 2.0, 0.0, 1.0), 0.0, 0.85)
    dirt = box_blur(dirt, 2)
    skin_c = skin_c * (1.0 - dirt[..., None]) + GRIME[None, None, :] * dirt[..., None]
    skin_c *= (0.94 + 0.12 * n_hi)[..., None]
    out[skin] = skin_c[skin]

    out = np.clip(out, 0.0, 1.0)

    def mean(m: np.ndarray) -> list[float] | None:
        return [round(float(v), 3) for v in out[m].mean(axis=0)] if m.any() else None

    return out, {"sleeve_mean_srgb": mean(sleeve), "glove_mean_srgb": mean(glove), "skin_mean_srgb": mean(skin),
                 "skin_share": round(float(skin.sum() / max(1, int((labels > 0).sum()))), 3)}


def to_linear(c: np.ndarray) -> np.ndarray:
    return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)


def to_srgb(c: np.ndarray) -> np.ndarray:
    return np.where(c <= 0.0031308, c * 12.92, 1.055 * np.clip(c, 0.0, None) ** (1.0 / 2.4) - 0.055)


def _hue_of(code: str) -> np.ndarray:
    """The linear colour of a chroma whose grade-grey is 1."""
    c = to_linear(np.array([int(code[i:i + 2], 16) for i in (0, 2, 4)]) / 255.0)
    return c / float(c @ GREY_W)


def paint_hour(graded: np.ndarray, src: np.ndarray, labels: np.ndarray, step: int) -> tuple[np.ndarray, dict]:
    """P3-45: the graded map with the leather and the bare skin in their colour of step 0 (night) to STEPS (day); the sleeve is not touched."""
    k = step / STEPS
    skin = skin_mask(src, labels)
    out = graded.copy()
    stats = {}
    for name, m, chroma, gain in (("glove", (labels == 2) & ~skin, GLOVE_CHROMA, GLOVE_GAIN), ("skin", skin, BARE_CHROMA, BARE_GAIN)):
        tone = to_linear(graded[m]) @ GREY_W * gain[0] ** (1.0 - k) * gain[1] ** k
        hue = _hue_of(chroma[0]) * (1.0 - k) + _hue_of(chroma[1]) * k
        out[m] = np.clip(to_srgb(tone[:, None] * hue[None, :]), 0.0, 1.0)
        stats[name + "_mean_srgb"] = [round(float(v), 3) for v in out[m].mean(axis=0)]
    return out, stats


def grade_roughness(src_r: np.ndarray, labels: np.ndarray, albedo_src: np.ndarray) -> np.ndarray:
    """Matte: leather and cloth never shine (art-direction 5.5), skin keeps a little of the source's sheen."""
    rng = np.random.default_rng(SEED + 1)
    skin = skin_mask(albedo_src, labels)
    n = fbm(src_r.shape[0], rng, 5, 8)
    matte = np.clip(0.90 + 0.08 * (src_r - 0.6) + 0.05 * (n - 0.5), 0.86, 1.0)
    return np.where(skin, np.clip(src_r * 0.9 + 0.1, 0.62, 0.86), matte)
