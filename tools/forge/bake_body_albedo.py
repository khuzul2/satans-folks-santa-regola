"""Bakes the dress tint (COLOR_0) of a forged segmented body into the textures master_skin reads (M2-E).

Run: python tools/gd.py forge tools/forge/bake_body_albedo.py content_src/characters/en_villager.json
Blender 5.3, headless, deterministic (fixed noise seeds). Reads assets/forged/characters/<id>/<id>.glb (UV0 + COLOR_0), writes beside it:
  <id>_albedo.png     sRGB: the vertex tint rasterised into UV0, then weave on cloth, pores and flush on skin, grime and sweat-dark patches
  <id>_rough.png      grey: cloth rough, skin 0.5 with wet-sheen patches (sweat), a little noise
  <id>_normal.png     tangent-space normal: cloth fibre unevenness, pores on skin
  <id>_bake.json      report (texture size, filled texels, share of skin and cloth texels, colour of each region)
master_skin has no vertex-colour input, so the tint travels in this texture; the glb is not touched, so a re-forge of the body
followed by this bake gives the same materials (tools/import/skin_materials.py makes the .tres).
Skin is told from cloth by distance to the recipe's skin colour.
"""
from __future__ import annotations

import sys
from pathlib import Path

import bpy
import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
import forge_common as fc  # noqa: E402

SIZE = 1024
DILATE = 6


def lin_to_srgb(c: np.ndarray) -> np.ndarray:
    c = np.clip(c, 0.0, 1.0)
    return np.where(c <= 0.0031308, c * 12.92, 1.055 * np.power(c, 1.0 / 2.4) - 0.055)


def hex_lin(h: str) -> np.ndarray:
    h = h.lstrip("#")
    c = np.array([int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4)])
    return np.where(c <= 0.04045, c / 12.92, np.power((c + 0.055) / 1.055, 2.4))


def value_noise(rng: np.random.Generator, size: int, cells: int) -> np.ndarray:
    """Smooth tileable value noise 0..1, size x size, cells x cells lattice."""
    g = rng.random((cells, cells))
    xs = np.linspace(0, cells, size, endpoint=False)
    i0 = np.floor(xs).astype(int) % cells
    i1 = (i0 + 1) % cells
    f = xs - np.floor(xs)
    f = f * f * (3 - 2 * f)
    a = g[np.ix_(i0, i0)] * (1 - f)[None, :] + g[np.ix_(i0, i1)] * f[None, :]
    b = g[np.ix_(i1, i0)] * (1 - f)[None, :] + g[np.ix_(i1, i1)] * f[None, :]
    return a * (1 - f)[:, None] + b * f[:, None]


def fbm(rng: np.random.Generator, size: int, base: int, octaves: int = 4) -> np.ndarray:
    out = np.zeros((size, size))
    amp = 1.0
    tot = 0.0
    for o in range(octaves):
        out += amp * value_noise(rng, size, base * (2 ** o))
        tot += amp
        amp *= 0.5
    return out / tot


def raster(me: "bpy.types.Mesh", colors: np.ndarray) -> tuple[np.ndarray, np.ndarray]:
    """colors: per-loop RGB (linear). Returns image HxWx3 and a filled mask."""
    img = np.zeros((SIZE, SIZE, 3))
    mask = np.zeros((SIZE, SIZE), dtype=bool)
    uv = me.uv_layers[0].data
    uv2 = me.uv_layers[1].data if len(me.uv_layers) > 1 else None
    me.calc_loop_triangles()
    for tri in me.loop_triangles:
        lp = tri.loops
        if uv2 is not None and uv2[lp[0]].uv[1] < 0.0:
            continue                       # stump cap (UV2.y > 1 inside Godot): its UV0 is a stand-in, the shader paints raw flesh
        p = np.array([[uv[l].uv[0] * SIZE, (1.0 - uv[l].uv[1]) * SIZE] for l in lp])
        c = np.array([colors[l] for l in lp])
        x0, x1 = int(np.floor(p[:, 0].min())), int(np.ceil(p[:, 0].max()))
        y0, y1 = int(np.floor(p[:, 1].min())), int(np.ceil(p[:, 1].max()))
        x0, y0, x1, y1 = max(x0, 0), max(y0, 0), min(x1, SIZE - 1), min(y1, SIZE - 1)
        if x1 < x0 or y1 < y0:
            continue
        d = (p[1, 1] - p[2, 1]) * (p[0, 0] - p[2, 0]) + (p[2, 0] - p[1, 0]) * (p[0, 1] - p[2, 1])
        if abs(d) < 1e-9:
            continue
        xs, ys = np.meshgrid(np.arange(x0, x1 + 1) + 0.5, np.arange(y0, y1 + 1) + 0.5)
        l0 = ((p[1, 1] - p[2, 1]) * (xs - p[2, 0]) + (p[2, 0] - p[1, 0]) * (ys - p[2, 1])) / d
        l1 = ((p[2, 1] - p[0, 1]) * (xs - p[2, 0]) + (p[0, 0] - p[2, 0]) * (ys - p[2, 1])) / d
        l2 = 1.0 - l0 - l1
        inside = (l0 >= -0.02) & (l1 >= -0.02) & (l2 >= -0.02)
        col = l0[..., None] * c[0] + l1[..., None] * c[1] + l2[..., None] * c[2]
        sub = img[y0:y1 + 1, x0:x1 + 1]
        sub[inside] = col[inside]
        mask[y0:y1 + 1, x0:x1 + 1] |= inside
    return img, mask


def dilate(img: np.ndarray, mask: np.ndarray, n: int) -> np.ndarray:
    img = img.copy()
    mask = mask.copy()
    for _ in range(n):
        acc = np.zeros_like(img)
        cnt = np.zeros(mask.shape)
        for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            m = np.roll(mask, (dy, dx), (0, 1))
            acc += np.roll(img, (dy, dx), (0, 1)) * m[..., None]
            cnt += m
        grow = (~mask) & (cnt > 0)
        img[grow] = acc[grow] / cnt[grow][:, None]
        mask |= grow
    return img


def main() -> None:
    rec = fc.load_json(Path(fc.recipe_args()[0]) if Path(fc.recipe_args()[0]).is_absolute() else fc.ROOT / fc.recipe_args()[0])
    cid = rec["id"]
    out = fc.ROOT / "assets" / "forged" / "characters" / cid
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(out / (cid + ".glb")))
    body = next(o for o in bpy.data.objects if o.type == "MESH")
    me = body.data
    assert len(me.uv_layers) >= 1 and len(me.color_attributes) >= 1, "body needs UV0 and COLOR_0"
    ca = me.color_attributes[0]
    colors = np.zeros((len(me.loops), 3))
    if ca.domain == "CORNER":
        for i, d in enumerate(ca.data):
            colors[i] = d.color[:3]
    else:
        for i, lo in enumerate(me.loops):
            colors[i] = ca.data[lo.vertex_index].color[:3]
    img, mask = raster(me, colors)
    img = dilate(img, mask, DILATE)
    img[~(mask | (img.sum(axis=2) > 0))] = np.array([0.25, 0.2, 0.16])
    skin = hex_lin(rec["colours"]["skin"])
    dist = np.linalg.norm(img - skin, axis=2)
    skin_w = np.clip(1.0 - dist / 0.045, 0.0, 1.0)            # 1 on skin, 0 on cloth (soft edge)
    seed = sum(ord(ch) for ch in cid)
    rng = np.random.default_rng(seed)
    low = fbm(rng, SIZE, 4)                                       # blotches
    mid = fbm(rng, SIZE, 16, 3)
    fine = rng.random((SIZE, SIZE))
    weave_x = 0.5 + 0.5 * np.sin(np.arange(SIZE) * 2 * np.pi / 3.0)[None, :]
    weave_y = 0.5 + 0.5 * np.sin(np.arange(SIZE) * 2 * np.pi / 4.0)[:, None]
    weave = 0.5 * (weave_x + weave_y)
    # cloth: weave, patchy grime, a little fibre noise; dark where it has been handled (low-frequency blotches)
    cloth_k = 0.84 + 0.14 * weave + 0.22 * (mid - 0.5) + 0.55 * (low - 0.5) + 0.10 * (fine - 0.5)
    cloth_k *= 1.0 - 0.38 * np.clip((low - 0.58) * 4.0, 0.0, 1.0)   # grime blotches
    # skin: sun and flush (warm shift), pores, grime and sweat-dark creases
    flush = np.clip((mid - 0.5) * 2.0, -1.0, 1.0)
    skin_rgb = img * np.array([1.0, 1.0, 1.0])
    skin_rgb = skin_rgb * (0.88 + 0.34 * (low - 0.5) + 0.08 * (fine - 0.5))[..., None]
    skin_rgb = skin_rgb + flush[..., None] * np.array([0.04, 0.003, -0.006]) * 1.2
    skin_rgb = skin_rgb * (1.0 - 0.30 * np.clip((fbm(rng, SIZE, 8) - 0.58) * 5.0, 0.0, 1.0))[..., None]   # ingrained dirt
    cloth_rgb = img * cloth_k[..., None]
    alb = skin_rgb * skin_w[..., None] + cloth_rgb * (1.0 - skin_w[..., None])
    alb = np.clip(alb, 0.0, 1.0)
    rough = (0.97 - 0.06 * weave - 0.05 * mid)[..., None] * np.ones((1, 1, 3))
    sweat = np.clip((fbm(rng, SIZE, 6) - 0.46) * 4.0, 0.0, 1.0)     # wet-sheen patches
    skin_rough = 0.58 - 0.26 * sweat + 0.06 * (fine - 0.5)
    rough = rough * (1.0 - skin_w[..., None]) + skin_rough[..., None] * skin_w[..., None] * np.ones((1, 1, 3))
    rough = np.clip(rough, 0.05, 1.0)
    def save(a: np.ndarray, name: str, srgb: bool) -> None:
        v = np.clip(np.round((lin_to_srgb(a) if srgb else a) * 255.0) / 255.0, 0.0, 1.0)
        rgba = np.concatenate([v[::-1], np.ones((SIZE, SIZE, 1))], axis=2)     # Blender images are bottom-up
        im = bpy.data.images.new(name, SIZE, SIZE, alpha=False)
        im.colorspace_settings.name = "Non-Color"                               # values are already encoded: write them as they are
        im.pixels.foreach_set(rgba.astype(np.float32).ravel())
        im.filepath_raw = str(out / name)
        im.file_format = "PNG"
        im.save()
    # normal map: weave threads on cloth, pores and creases on skin (tangent space, +Y up, strength per texel)
    fine_s = 0.25 * (fine + np.roll(fine, 1, 0) + np.roll(fine, 1, 1) + np.roll(fine, (1, 1), (0, 1)))
    height = (0.7 * mid + 0.3 * fine_s) * (1.0 - skin_w) + (0.2 * fine_s + 0.8 * mid) * skin_w      # no periodic weave: at body scale it reads as a waffle
    gy, gx = np.gradient(height)
    nrm = np.stack([-gx * 3.0, gy * 3.0, np.ones_like(gx)], axis=2)
    nrm = nrm / np.linalg.norm(nrm, axis=2, keepdims=True)
    nrm = nrm * 0.5 + 0.5
    save(alb, cid + "_albedo.png", True)
    save(rough, cid + "_rough.png", False)
    save(nrm, cid + "_normal.png", False)
    rep = {"id": cid, "size": SIZE, "filled_texels": int(mask.sum()), "fill_ratio": round(float(mask.mean()), 4),
           "skin_ratio": round(float((skin_w[mask] > 0.5).mean()), 4), "seed": seed,
           "skin_colour_linear": [round(float(x), 4) for x in skin],
           "mean_albedo_srgb": [round(float(x), 4) for x in lin_to_srgb(alb[mask].mean(axis=0))],
           "source": "COLOR_0 + UV0 of " + cid + ".glb", "files": [cid + "_albedo.png", cid + "_rough.png", cid + "_normal.png"]}
    fc.write_report(out / (cid + "_bake.json"), rep)
    print("[forge] baked", cid, rep["fill_ratio"], rep["skin_ratio"], flush=True)


main()
