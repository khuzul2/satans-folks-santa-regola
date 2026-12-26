"""Bakes and paints the textures master_skin reads for a forged segmented body (M2-E, rebuilt in M2-J for garments).

Run: python tools/gd.py forge tools/forge/bake_body_albedo.py content_src/characters/en_villager.json
Blender 5.3, headless, deterministic (noise seeded from the recipe). Reads assets/forged/characters/<id>/<id>.glb (UV0 atlas, COLOR_0, UV2 wear,
rest-pose positions) and writes beside it:
  <id>_albedo.png     sRGB. The vertex tint rasterised into UV0, hard-edged where the recipe's garments end (shoe top, wraps, cuffs, hairline), then
                      painted per texel from the 3D position of that texel: coarse wool (twill streaks and fibre), tonal blotches, dirt rising from the
                      feet, sweat under the arms, soot, stains, frayed edges where the forge wrote wear, sewn patches, quilting (gambeson), cross-gartered
                      wraps, leather cracks, hair strands, face (eye sockets, brows, stubble, mouth, nostrils), pores and flush on skin
  <id>_rough.png      R roughness: cloth 0.9+, leather 0.6, hair 0.75, skin with sweat sheen; on iron R and G by iron_map.py
  <id>_normal.png     tangent-space: fibre unevenness, quilt grooves, stitches, wrap ridges, pores
  <id>_mask.png       VIS-29, read by master_skin by day only (cloth_mask.py): R cloth tone gain, G skin, B leather or brass,
                      A nap, weave and fold shade of cloth
  <id>_bake.json      report
Atlas (garment_kit.py): the body's own UV is in v 0..0.78, lofted extras (skirt, belt, head, panels) in the strip above.
"""
from __future__ import annotations

import math
import sys
from pathlib import Path

import bpy
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

sys.path.insert(0, str(Path(__file__).resolve().parent))
import forge_common as fc  # noqa: E402
import ambush_forms as af  # noqa: E402
import ambush_paint as ap  # noqa: E402
import cloth_mask as cm_  # noqa: E402
import face_forms as ff  # noqa: E402
import hair_forms as hf  # noqa: E402
import iron_map as im_  # noqa: E402

SIZE = 1024
DILATE = 6
BODY_V = 0.78
STRIP_V0 = 0.80
LANES = {"skirt": (0.00, 0.40), "belt": (0.40, 0.52), "head": (0.52, 0.78), "panel": (0.78, 1.00)}
CH = ["r", "g", "b", "x", "y", "z", "wear", "seg", "nx", "ny", "nz"]
LEG_SEGS = (9, 10, 11, 12)
CLOTH_SAT = 0.55      # M2-U: cloth colour towards its own grey; with the value factor it reads soot-brown under the lantern
CLOTH_VALUE = 0.62    # linear factor on cloth albedo (about 0.83 in sRGB)


def lin_to_srgb(c: np.ndarray) -> np.ndarray:
    c = np.clip(c, 0.0, 1.0)
    return np.where(c <= 0.0031308, c * 12.92, 1.055 * np.power(c, 1.0 / 2.4) - 0.055)


def hex_lin(h: str) -> np.ndarray:
    h = h.lstrip("#")
    c = np.array([int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4)])
    return np.where(c <= 0.04045, c / 12.92, np.power((c + 0.055) / 1.055, 2.4))


def value_noise(rng: np.random.Generator, size: int, cx: int, cy: int | None = None) -> np.ndarray:
    """Smooth tileable value noise 0..1, size x size, cx x cy lattice (cy None = square). Streaks: cy far smaller than cx."""
    cy = cx if cy is None else cy
    g = rng.random((cy, cx))
    xs = np.linspace(0, cx, size, endpoint=False)
    ys = np.linspace(0, cy, size, endpoint=False)
    x0 = np.floor(xs).astype(int) % cx
    x1 = (x0 + 1) % cx
    y0 = np.floor(ys).astype(int) % cy
    y1 = (y0 + 1) % cy
    fx = xs - np.floor(xs)
    fx = fx * fx * (3 - 2 * fx)
    fy = ys - np.floor(ys)
    fy = fy * fy * (3 - 2 * fy)
    a = g[np.ix_(y0, x0)] * (1 - fx)[None, :] + g[np.ix_(y0, x1)] * fx[None, :]
    b = g[np.ix_(y1, x0)] * (1 - fx)[None, :] + g[np.ix_(y1, x1)] * fx[None, :]
    return a * (1 - fy)[:, None] + b * fy[:, None]


def fbm(rng: np.random.Generator, size: int, base: int, octaves: int = 4, aniso: float = 1.0) -> np.ndarray:
    out = np.zeros((size, size))
    amp = 1.0
    tot = 0.0
    for o in range(octaves):
        cx = base * (2 ** o)
        out += amp * value_noise(rng, size, cx, max(2, int(cx / aniso)))
        tot += amp
        amp *= 0.5
    return out / tot


def raster(me: "bpy.types.Mesh", chans: np.ndarray) -> tuple[np.ndarray, np.ndarray]:
    """chans: per-loop values (n_loops, C). Returns image SIZE x SIZE x C (row 0 = v 1) and a filled mask. Caps are skipped."""
    cc = chans.shape[1]
    img = np.zeros((SIZE, SIZE, cc))
    mask = np.zeros((SIZE, SIZE), dtype=bool)
    uv = me.uv_layers[0].data
    uv2 = me.uv_layers[1].data if len(me.uv_layers) > 1 else None
    me.calc_loop_triangles()
    for tri in me.loop_triangles:
        lp = tri.loops
        if uv2 is not None and uv2[lp[0]].uv[1] < 0.0:
            continue                       # stump cap (UV2.y > 1 inside Godot): its UV0 is a stand-in, the shader paints raw flesh
        p = np.array([[uv[l].uv[0] * SIZE, (1.0 - uv[l].uv[1]) * SIZE] for l in lp])
        c = np.array([chans[l] for l in lp])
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


def dilate(img: np.ndarray, mask: np.ndarray, n: int) -> tuple[np.ndarray, np.ndarray]:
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
    return img, mask


def smoothstep(a: float, b: float, x: np.ndarray) -> np.ndarray:
    t = np.clip((x - a) / (b - a), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def gauss(d2: np.ndarray, s: float) -> np.ndarray:
    return np.exp(-d2 / (2.0 * s * s))


def lining(me: "bpy.types.Mesh", chans: np.ndarray, colour: np.ndarray, where: np.ndarray, open_: np.ndarray, pos: np.ndarray, nrm: np.ndarray, k: float, speck: int = 0) -> np.ndarray:
    """Texels of the body that lie under a piece in this colour (hood, hair), or poke through it a little. They are painted like the piece,
    so a chip of the neck between two coarse panels never shows as bare skin. In open_ (the face) only what pokes through counts, and only
    in spots of at least `speck` texels: a lone one is a tip of hair that just touches the face, and painted it would grow into a dark mark."""
    uv = me.uv_layers[0].data
    pts, tris = [], []
    for tri in me.loop_triangles:
        lp = list(tri.loops)
        if uv[lp[0]].uv[1] > BODY_V and np.abs(chans[lp, 0:3].mean(axis=0) - colour).sum() < 0.03:
            tris.append((len(pts), len(pts) + 1, len(pts) + 2))
            pts += [Vector(chans[q, 3:6]) for q in lp]
    out = np.zeros_like(where)
    if not tris:
        return out
    tree = BVHTree.FromPolygons(pts, tris)
    for y, x in np.argwhere(where):
        n = Vector(nrm[y, x])
        if n.length < 1e-6:
            continue
        n.normalize()
        p = Vector(pos[y, x])
        hit = tree.ray_cast(p + n * 0.0005, -n, (0.014 if open_[y, x] else 0.028) * k)[0]
        if hit is None and not open_[y, x]:
            hit = tree.ray_cast(p, n, 0.045 * k)[0]
        out[y, x] = hit is not None
    left = {(int(y), int(x)) for y, x in np.argwhere(out & open_)} if speck > 1 else set()
    while left:
        spot = [left.pop()]
        for y, x in spot:
            near = {(y + dy, x + dx) for dy in (-1, 0, 1) for dx in (-1, 0, 1)} & left
            left -= near
            spot += sorted(near)
        if len(spot) < speck:
            for y, x in spot:
                out[y, x] = False
    return out


def straw(X: np.ndarray, Y: np.ndarray, Z: np.ndarray, SEG: np.ndarray, mid: np.ndarray, width: float) -> np.ndarray:
    """Brightness of straw bound round a limb: stalks `width` metres wide that run along it, each of its own tone, dark between them."""
    arm = np.isin(SEG, (3, 4, 5, 6, 7, 8))
    along = np.where(arm, np.abs(X), Z)
    turn = np.where(arm, np.arctan2(Z - 1.456, Y - 0.065) * 0.045, np.arctan2(Y - 0.04, np.abs(X) - 0.114) * 0.07)
    t = (turn + 0.010 * (mid - 0.5) + 0.05 * along) / width
    stalk = np.floor(t)

    def pick(n: np.ndarray, salt: float) -> np.ndarray:
        return np.mod(np.abs(np.sin(n * 12.9898 + salt)) * 43758.5453, 1.0)

    piece = np.floor(along / 0.13 + 3.0 * pick(stalk, 1.7))
    tone = 0.50 + 0.65 * pick(stalk * 7.0 + piece, 4.1)
    gap = np.maximum(smoothstep(0.0, 0.25, 0.5 - np.abs(t - stalk - 0.5)), pick(stalk, 9.3) * 0.5)      # some lie close, some show the dark below
    return np.where(SEG == 1, 0.5, tone * (0.06 + 0.94 * gap))      # the head lies in the shade of its sack


def inside_swatch(me: "bpy.types.Mesh", chans: np.ndarray, colour: np.ndarray, U: np.ndarray, V: np.ndarray) -> np.ndarray:
    """0 to 1: the few texels that every inner face of the cloak shares (the faces whose normal looks at the body), with a soft rim."""
    uv = me.uv_layers[0].data
    pts = []
    for p in me.polygons:
        li = list(p.loop_indices)
        if np.abs(chans[li, 0:3] - colour).max() < 0.004 and float((chans[li, 8:10].mean(axis=0) * chans[li, 3:5].mean(axis=0)).sum()) < 0.0:
            pts += [tuple(uv[i].uv) for i in li]
    assert pts, "the cloak has no inner faces"
    lo, hi = np.min(pts, axis=0), np.max(pts, axis=0)
    assert float((hi - lo).max()) < 0.03, "the inner faces of the cloak do not share one swatch"
    off = np.maximum(np.maximum(lo[0] - U, U - hi[0]), np.maximum(lo[1] - V, V - hi[1])) * SIZE
    return 1.0 - smoothstep(1.5, 5.0, off)


def main() -> None:
    rec = fc.load_json(Path(fc.recipe_args()[0]) if Path(fc.recipe_args()[0]).is_absolute() else fc.ROOT / fc.recipe_args()[0])
    rec = hf.dressed(rec)
    cid = rec["id"]
    out = fc.ROOT / "assets" / "forged" / "characters" / cid
    meta = fc.load_json(out / (cid + ".json"))
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(out / (cid + ".glb")))
    body = next(o for o in bpy.data.objects if o.type == "MESH")
    me = body.data
    assert len(me.uv_layers) >= 1 and len(me.color_attributes) >= 1, "body needs UV0 and COLOR_0"
    mw = body.matrix_world
    ca = me.color_attributes[0]
    nl = len(me.loops)
    chans = np.zeros((nl, len(CH)))
    uv2 = me.uv_layers[1].data
    for i, lo in enumerate(me.loops):
        v = me.vertices[lo.vertex_index]
        c = ca.data[i].color if ca.domain == "CORNER" else ca.data[lo.vertex_index].color
        w = mw @ v.co
        n = (mw.to_3x3() @ v.normal)
        seg = int(math.floor((uv2[i].uv[0]) * 16.0))
        chans[i] = (c[0], c[1], c[2], w.x, w.y, w.z, max(0.0, min(0.9, 1.0 - uv2[i].uv[1])), seg, n.x, n.y, n.z)
    img_all, mask = raster(me, chans)
    img_all, mask = dilate(img_all, mask, DILATE)
    img = img_all[..., 0:3].copy()
    X, Y, Z = img_all[..., 3], img_all[..., 4], img_all[..., 5]
    WEAR = img_all[..., 6]
    SEG = np.round(img_all[..., 7]).astype(int)
    NY = img_all[..., 9]
    col = {k: hex_lin(v) for k, v in rec["colours"].items()}
    paint_cfg = rec.get("paint") or {}
    repaint = {k: hex_lin(v) for k, v in (paint_cfg.get("repaint") or {}).items()}      # VIS-23: other paint on a finished body, whose vertex colours stay
    img_new = img.copy()
    if repaint:
        fresh = chans.copy()
        for a in repaint:
            for b in repaint:                              # the model knows a zone by its colour alone
                assert rec["colours"][a].upper() != rec["colours"][b].upper() or (repaint[a] == repaint[b]).all(), f"repaint: {a} and {b} share a colour on {cid} but not the new one"
        for name, c_new in repaint.items():
            worn = np.abs(chans[:, 0:3] - col[name]).max(axis=1) < 0.003
            assert worn.any(), f"repaint: nothing on {cid} has the colour of {name}"
            fresh[worn, 0:3] = c_new
        img_new = dilate(*raster(me, fresh), DILATE)[0][..., 0:3].copy()
    skin_c_pre = col["skin"]
    tex = rec.get("texture", {})
    face = rec.get("face", {})
    lg = rec["legs"]
    tn = rec["tunic"]
    style = rec["style"]
    kind = rec["head"]["type"]
    ks = rec.get("armature_scale") or 1.0                      # one factor, or [width, depth, height]
    ks = [float(v) for v in ks] if isinstance(ks, list) else [float(ks)] * 3
    k_body = ks[2]
    fm = meta["head"]["face"]                                  # measured by the forge (face_forms.py), at body scale 1
    lm = {"eye_z": fm["eye_z"] * k_body, "nose_z": fm["nose_z"] * k_body}
    eye_pos = [[c * k for c, k in zip(p, ks)] for p in fm["eyes"]]
    hh = ff.HEAD_H * k_body                                       # the bare head of the library body
    hz0 = lm["eye_z"] - 0.575 * hh                             # every fraction below is now measured from the modelled eyes
    U = (np.arange(SIZE)[None, :] + 0.5) / SIZE * np.ones((SIZE, 1))
    V = 1.0 - (np.arange(SIZE)[:, None] + 0.5) / SIZE * np.ones((1, SIZE))
    body_zone = V <= BODY_V + 0.005
    seed = int(rec.get("seed", 1)) * 1009 + sum(ord(ch) for ch in cid)
    rng = np.random.default_rng(seed)

    def key(name: str, mask_: np.ndarray) -> None:
        img[mask_] = col.get(name, col["tunic"])
        img_new[mask_] = repaint.get(name, col.get(name, repaint.get("tunic", col["tunic"])))

    # ---- hard-edged garment boundaries from the 3D position of each texel (vertex tint is blurred over coarse triangles)
    legs = np.isin(SEG, LEG_SEGS) & body_zone
    shoe = legs & (Z < float(lg["shoe_top_z"]))
    wrap = legs & np.isin(SEG, (10, 12)) & (Z >= float(lg["shoe_top_z"])) & (Z < float(lg["wrap_top_z"]))
    hose = legs & ~shoe & ~wrap
    key("hose", hose)
    key("wrap", wrap)
    key("shoes", shoe)
    cuff_x = meta["planes"]["x_wrist"] - float(tn.get("cuff_back_m", 0.075))
    arm_low = np.isin(SEG, (4, 7)) & body_zone
    ax = np.abs(X)
    key("cuff", arm_low & (ax >= cuff_x - 0.05) & (ax < cuff_x))
    key("skin", arm_low & (ax >= cuff_x))
    u_head = (Z - hz0) / hh
    head = (SEG == 1) & body_zone
    ay = np.abs(X)
    side_back = (ay > 0.07) & (u_head > 0.30) & (Y > -0.045)
    if kind == "hair":
        m = (u_head > 0.80) | ((Y > 0.012) & (u_head > 0.40)) | ((ay > 0.07) & (u_head > 0.60) & (Y > -0.03))
        key("skin", head & ~m)
        key("hair", head & m)
    elif kind == "cap":
        capm = u_head > 0.72
        hair = ((Y > 0.012) & (u_head > 0.40)) | (side_back & (u_head > 0.55))
        key("skin", head)
        key("hair", head & hair)
        key("cap", head & capm)
    elif kind == "coif":
        m = (u_head > 0.68) | ((Y > -0.005) & (u_head > 0.03)) | ((ay > 0.075) & (u_head > 0.25) & (Y > -0.045))
        key("skin", head)
        key("coif", head & m)
    elif kind == "hood":
        m = (u_head > 0.62) | ((Y > -0.03) & (u_head > 0.02)) | ((ay > 0.07) & (u_head > 0.22) & (Y > -0.06))
        key("skin", head)
        key("hood", head & m)
    elif kind == "wimple":
        front = Y < -0.03
        in_oval = front & (((X / 0.066) ** 2 + ((u_head - 0.40) / 0.36) ** 2) < 1.0)
        ov = (X / 0.066) ** 2 + ((u_head - 0.40) / 0.36) ** 2
        key("skin", head)
        key("wimple", head & ~in_oval)
        key("hair", head & front & (ov >= 1.0) & (ov < 1.26) & (u_head > 0.50))     # a line of hair at the edge of the linen
    if rec["head"].get("beard"):
        bz = head & (Y < 0.015) & (ay < 0.082) & (u_head < 0.22 + 0.16 * smoothstep(0.025, 0.075, ay)) & ~((ay < 0.03) & (u_head > 0.235) & (u_head < 0.30))
        bz &= (np.abs(img - skin_c_pre).sum(axis=2) < 0.05)                          # only over bare skin
        key("hair", bz)
    torso_collar = (SEG == 0) & body_zone & (Z > meta["planes"]["z_neck"] - 0.05) & (np.abs(X) < 0.10)
    if style != "gambeson" and kind != "wimple":
        key("shirt", torso_collar)
    if rec.get("mask"):                                   # P2-E: a scarf over the lower face and the neck (rule shared with the forge)
        key("scarf", head & af.mask_zone(X, Y, u_head, rec["mask"]))
        key("scarf", (SEG <= 1) & body_zone & (Z > meta["planes"]["z_neck"] - 0.04) & (Z < meta["planes"]["z_neck"] + 0.03) & (ay < 0.10))
    if rec.get("tabard") and style == "gambeson":
        tabm = np.isin(SEG, (0, 2)) & body_zone & (np.abs(X) < 0.14) & (Z < meta["planes"]["z_neck"] - 0.16) & (Z > float(tn["belt_z"]) - 0.03)
        key("tabard", tabm)
    bare = np.clip(1.0 - np.linalg.norm(img - skin_c_pre, axis=2) / 0.045, 0.0, 1.0)      # the skin before the lining: the sores keep their places
    for name in rec.get("lined", []):                     # MOOD-11: what lies under hood or hair has its colour
        z_n = meta["planes"]["z_neck"]
        near = body_zone & (SEG <= 1) & (Z > z_n - 0.17 * k_body) & (np.abs(X) < 0.22 * k_body)
        face_front = (SEG == 1) & (Y < (fm["eyes"][0][1] + 0.050) * k_body) & (Z > lm["nose_z"] - 0.075 * k_body)
        key(name, lining(me, chans, col[name], near, face_front, img_all[..., 3:6], img_all[..., 8:11], k_body, int(tex.get("speck", 0))))
    # cloth classes by texel
    skin_c = col["skin"]
    dist = np.linalg.norm(img - skin_c, axis=2)
    skin_w = np.clip(1.0 - dist / 0.045, 0.0, 1.0)
    strip = V >= STRIP_V0 - 0.005
    lane_mask = {k: strip & (U >= a) & (U < b) for k, (a, b) in LANES.items()}
    if rec.get("wide_lane"):                               # its pieces are packed over both lanes (enemy_forms.Pieces.lane_start)
        lane_mask["panel"] = lane_mask["panel"] | lane_mask["head"]
    leather = (lane_mask["belt"] | shoe)
    hair_m = np.linalg.norm(img - col.get("hair", skin_c), axis=2) < 0.02
    hair_m &= head | (lane_mask["panel"] & (SEG == 1) & bool(rec.get("dress")))        # painted hair, and the modelled hair and beards (hair_forms.py)
    cloth = (1.0 - skin_w)
    soil = paint_cfg.get("cloak_soil")                     # a long cloak is lived in: mud from the hem up, stains, greasy shoulders, a dark inside
    soil_m = (np.abs(img - col[soil["key"]]).max(axis=2) < 0.004) if soil else None
    img_model = img.copy()                                 # VIS-29: the class mask finds its garments by the colours of the model
    img = img_new                                          # every zone is found by the colours of the model: from here on the new paint counts

    # ---- noise fields
    low = fbm(rng, SIZE, 4)
    mid = fbm(rng, SIZE, 16, 3)
    fine = rng.random((SIZE, SIZE))
    streak_v = fbm(rng, SIZE, 96, 2, aniso=16.0)           # fibres running along v: coarse wool
    streak_u = fbm(rng, SIZE, 80, 2, aniso=0.08)
    twill = 0.5 + 0.5 * np.sin((np.arange(SIZE)[None, :] + np.arange(SIZE)[:, None]) * 2.0 * np.pi / 14.0 + 3.0 * (mid - 0.5))
    wool = 0.78 * (streak_v - 0.5) + 0.55 * (streak_u - 0.5) + 0.45 * (twill - 0.5) * (0.4 + (mid - 0.3)) + 0.25 * (fine - 0.5)
    blot = (low - 0.5)

    # ---- cloth
    k = 1.0 + 0.30 * blot + 0.20 * wool + 0.10 * (mid - 0.5)
    coarse, grime = float(tex.get("coarse", 0.0)), float(tex.get("grime", 0.0))       # MOOD-11: undyed homespun, dirt in the skin
    rng2 = np.random.default_rng(seed + 77)
    slub = value_noise(rng2, SIZE, 180, 26) - 0.5             # thick and thin places in the yarn, both ways
    slub = slub + value_noise(rng2, SIZE, 26, 180) - 0.5
    heather = fbm(rng2, SIZE, 70, 2) - 0.5
    k += coarse * (0.24 * slub + 0.55 * heather + 0.25 * wool)
    stain = np.clip((fbm(rng, SIZE, 5, 4) - 0.56) * 5.0, 0.0, 1.0)
    k *= 1.0 - 0.32 * float(tex.get("stains", 0.5)) * stain
    # dirt rising from the feet and hem; sweat and soot
    dirt = np.clip(1.0 - Z / 0.62, 0.0, 1.0) ** 1.3 * (0.55 + 0.9 * fbm(rng, SIZE, 10, 3))
    mud = np.array([0.060, 0.044, 0.030])
    sweat_pits = (gauss((ax - 0.19) ** 2 + (Z - 1.36 - (meta["planes"]["z_neck"] - 1.56)) ** 2, 0.07) +
                  gauss(X ** 2 + (Z - (meta["planes"]["z_neck"] - 0.03)) ** 2, 0.07) * 0.8) * (np.isin(SEG, (0, 3, 6, 2)) & body_zone)
    sweat_pits = np.clip(sweat_pits * (0.7 + 0.6 * mid), 0.0, 1.0) * float(tex.get("sweat", 0.5))
    soot = np.clip(fbm(rng, SIZE, 7, 4) - 0.45, 0.0, 1.0) * 2.0 * float(tex.get("soot", 0.25)) * (0.4 + 0.6 * smoothstep(1.0, 1.5, Z))
    cloth_rgb = img * np.clip(k, 0.45, 1.5)[..., None]
    cloth_rgb = cloth_rgb * (1.0 - 0.45 * sweat_pits)[..., None] + np.array([0.02, 0.016, 0.0]) * sweat_pits[..., None]
    cloth_rgb *= (1.0 - 0.55 * soot)[..., None]
    cloth_rgb = cloth_rgb * (1.0 - 0.62 * np.clip(dirt, 0, 1))[..., None] + mud * (0.62 * np.clip(dirt, 0, 1))[..., None]
    if soil:
        rise = float(soil["hem_up_m"]) * (0.35 + 1.3 * mid)
        clean = 1.0 - 0.72 * smoothstep(1.0, 0.35, (Z - float(soil["hem_z"])) / rise)
        ragged = fbm(np.random.default_rng(seed + 23), SIZE, 72, 3)             # its own numbers: nothing else on the body moves
        for sx, sz, sr, deep in soil["stains"]:            # x, z, radius (m), depth
            far = np.hypot(X - sx, (Z - sz) * 0.65) / sr + 3.6 * (ragged - 0.5)
            clean *= 1.0 - deep * smoothstep(1.15, 0.35, far) * (Y > 0.0)
        clean *= 1.0 - 0.68 * smoothstep(-0.16, 0.06, Z - float(soil["shoulder_z"]) + 0.55 * (ragged - 0.5))
        clean *= 1.0 - 0.92 * smoothstep(-0.035, -0.015, Z - float(soil["top_z"]))      # the upper edge lies in the shade of the hood
        inside = inside_swatch(me, chans, col[soil["key"]], U, V)
        clean = clean * (1.0 - inside) + float(soil["inside"]) * inside
        cloth_rgb *= np.where(soil_m, clean, 1.0)[..., None]
    # frayed and worn edges where the forge wrote wear: darker, with pale loose threads
    wear_k = np.clip((WEAR - 0.22) / 0.5, 0.0, 1.0)
    fray = wear_k * np.clip(rng.random((SIZE, SIZE)) * 1.6 - 0.35, 0.0, 1.0)
    cloth_rgb = cloth_rgb * (1.0 - 0.38 * wear_k)[..., None] + np.array([0.30, 0.26, 0.20]) * (0.16 * fray)[..., None]
    # sewn patches on the tunic, sleeves and hose: torn, irregular outlines in other cloth, stitched unevenly
    patch_n = int(tex.get("patches", 2))
    patch_mask = np.zeros((SIZE, SIZE), dtype=bool)
    patch_edge = np.zeros((SIZE, SIZE), dtype=bool)
    patchable = body_zone & np.isin(SEG, (0, 2, 3, 4, 6, 7, 9, 11)) & (cloth > 0.9) & mask & (Z < 1.5)
    pys, pxs = np.nonzero(patchable)
    patch_cloths = [hex_lin(h) for h in ("#5A5040", "#4A2B24", "#3C3C38", "#2E3A42", "#524632", "#6A6150")]
    placed = 0
    tries = 0
    pinned = tex.get("patch_spots") or []         # [row, column] of every try, from the report of an earlier bake: a change of the mesh elsewhere
    spots = []                                    # would else deal the patches anew, and with them all noise after them, down to the dirt on the face
    while len(pys) > 0 and placed < patch_n and tries < patch_n * 6:
        tries += 1
        j = int(rng.integers(0, len(pys)))
        cy_, cx_ = (int(q) for q in pinned[tries - 1]) if tries <= len(pinned) else (int(pys[j]), int(pxs[j]))
        spots.append([cy_, cx_])
        rad = int(rng.integers(13, 26))
        sq_x, sq_y = 0.6 + 0.8 * rng.random(), 0.6 + 0.8 * rng.random()
        y0, y1, x0, x1 = max(0, cy_ - 34), min(SIZE, cy_ + 34), max(0, cx_ - 34), min(SIZE, cx_ + 34)
        gy_, gx_ = np.mgrid[y0:y1, x0:x1]
        dx_, dy_ = (gx_ - cx_) / sq_x, (gy_ - cy_) / sq_y
        ang = np.arctan2(dy_, dx_)
        ph = rng.random(4) * 6.28
        rr = rad * (1.0 + 0.30 * np.sin(2 * ang + ph[0]) + 0.22 * np.sin(3 * ang + ph[1]) + 0.12 * np.sin(5 * ang + ph[2])
                    + 0.10 * np.sin(9 * ang + ph[3]) + 0.08 * (fine[y0:y1, x0:x1] - 0.5))
        pm = np.hypot(dx_, dy_) < rr
        if pm.sum() < 80 or patchable[y0:y1, x0:x1][pm].mean() < 0.95:
            continue
        pc = patch_cloths[int(rng.integers(0, len(patch_cloths)))] * (0.8 + 0.4 * rng.random())
        sub = cloth_rgb[y0:y1, x0:x1]
        sub[pm] = pc * (1.0 + 0.5 * wool[y0:y1, x0:x1][pm][:, None] * 0.6) * (0.9 + 0.3 * blot[y0:y1, x0:x1][pm][:, None])
        patch_mask[y0:y1, x0:x1] |= pm
        inner = pm.copy()
        for _ in range(3):
            inner = inner & np.roll(inner, 1, 0) & np.roll(inner, -1, 0) & np.roll(inner, 1, 1) & np.roll(inner, -1, 1)
        rim = pm & ~inner
        dash = (rng.random(pm.shape) < 0.55) & (((gx_ // 2 + gy_ // 2) % 3) != 0)          # uneven, hand-sewn stitches
        patch_edge[y0:y1, x0:x1] |= rim & dash
        halo = ~pm
        outer = pm.copy()
        for _ in range(2):
            outer = outer | np.roll(outer, 1, 0) | np.roll(outer, -1, 0) | np.roll(outer, 1, 1) | np.roll(outer, -1, 1)
        shadow = outer & ~pm
        cloth_rgb[y0:y1, x0:x1][shadow] *= 0.7                                                # puckered, dirtied seam around it
        placed += 1
    cloth_rgb[patch_edge] *= 0.45
    # quilting lines (gambeson): vertical and horizontal channels about every 6 cm
    height_q = np.zeros((SIZE, SIZE))
    if style == "gambeson":
        # hand-stitched quilting: channels wander (warped by the noise fields), spacing swells and tightens, every line has its own
        # depth and some stitches are skipped. torso: tall channels about 5 cm apart with crooked cross seams; arms: runs about the axis
        arm = np.isin(SEG, (3, 4, 6, 7))
        wz = 0.016 * (low - 0.5) + 0.007 * (mid - 0.5)
        wa = 0.010 * (low - 0.5) + 0.005 * (mid - 0.5)
        ang_t = np.arctan2(Y - 0.02, X) * 0.16 + wa
        aang = np.arctan2(Z - 1.456, Y - 0.065) * 0.045 + wa * 0.5
        ta = np.where(arm, aang / 0.04, ang_t / 0.052)
        tz = np.where(arm, ax / 0.07, (Z + wz) / 0.095)
        ta = ta + 0.20 * np.sin(2 * np.pi * (ta * 0.33 + 0.7 * tz * 0.21) + 1.3) + 0.08 * np.sin(2 * np.pi * (tz * 0.9) + 0.4)
        tz = tz + 0.16 * np.sin(2 * np.pi * (tz * 0.41 + ta * 0.23) + 2.1) + 0.06 * np.sin(2 * np.pi * (ta * 1.1) + 0.9)
        def line_hash(idx: np.ndarray, salt: float) -> np.ndarray:
            return np.mod(np.abs(np.sin(idx * 12.9898 + salt)) * 43758.5453, 1.0)
        fa, fz = np.floor(ta + 0.5), np.floor(tz + 0.5)
        da = np.abs(ta - fa) * np.where(arm, 0.04, 0.052)
        dz_ = np.abs(tz - fz) * np.where(arm, 0.07, 0.095)
        depth_a = 0.55 + 0.7 * line_hash(fa, 1.7)
        depth_z = 0.45 + 0.8 * line_hash(fz, 5.1)
        skip = (line_hash(np.floor(Z / 0.03) + fa * 7.0, 3.3) < 0.22)        # a missed stitch: the groove fades out for a stretch
        qmask = (np.isin(SEG, (0, 2, 3, 4, 6, 7)) & body_zone).astype(float) * cloth
        groove = (np.clip(1.0 - da / 0.0030, 0.0, 1.0) * 0.85 * depth_a * np.where(skip, 0.35, 1.0)
                  + np.clip(1.0 - dz_ / 0.0026, 0.0, 1.0) * 0.55 * depth_z)
        groove = np.clip(groove, 0.0, 1.0) * (0.45 + 0.7 * mid)
        puff = np.clip(1.0 - np.maximum(da / 0.026, dz_ / 0.045), 0.0, 1.0) * 0.14              # padding swells between the seams
        cloth_rgb *= (1.0 - 0.34 * groove * qmask)[..., None]
        cloth_rgb *= (1.0 + (0.10 * puff + 0.05 * (1.0 - groove) * (mid - 0.3)) * qmask)[..., None]
        height_q = (-groove + puff) * qmask
    if style == "kirtle":
        # front lacing: a dark seam with cross stitches
        lace = (SEG == 0) & body_zone & (NY < -0.3) & (np.abs(X) < 0.012) & (Z > float(tn["belt_z"]) + 0.02) & (Z < meta["planes"]["z_neck"] - 0.12)
        cross = lace & ((np.floor(Z / 0.012).astype(int) % 2) == 0)
        cloth_rgb[lace] *= 0.55
        cloth_rgb[cross & (np.abs(X) > 0.004)] *= 0.5
    if kind == "wimple":
        band = head & (np.abs(u_head - 0.745) < 0.022) & (Y < 0.02)
        cloth_rgb[band] *= 0.78
        drape = head & (cloth > 0.5) & (fbm(rng, SIZE, 12, 2, aniso=6.0) > 0.58)
        cloth_rgb[drape] *= 0.88
    # cross-gartered wraps: diagonal bands of two tones with dark gaps
    height_w = np.zeros((SIZE, SIZE))
    if lg.get("wrap_top_z", 0) > lg["shoe_top_z"]:
        ph = (Z / 0.036 + np.arctan2(Y - 0.04, X - np.sign(X) * 0.114) * 0.9) % 1.0
        band = smoothstep(0.0, 0.12, ph) * (1.0 - smoothstep(0.80, 0.97, ph))
        wm = wrap.astype(float)
        cloth_rgb = cloth_rgb * (1.0 - wm[..., None] * (0.45 * (1.0 - band))[..., None])
        cloth_rgb *= (1.0 + wm * 0.18 * (band - 0.5) * (0.5 + mid))[..., None]
        height_w = wm * (band - 0.5)
    # hair strands
    strands = fbm(rng, SIZE, 200, 2, aniso=14.0)
    cloth_rgb = np.where(hair_m[..., None], img * (0.55 + 1.0 * (strands - 0.3))[..., None] * (0.8 + 0.4 * mid)[..., None], cloth_rgb)
    # leather cracks and shine
    crack = np.clip(1.0 - np.abs(fbm(rng, SIZE, 24, 3) - 0.5) / 0.02, 0.0, 1.0)
    cloth_rgb = np.where(leather[..., None], cloth_rgb * (1.0 - 0.5 * crack)[..., None], cloth_rgb)

    # ---- skin
    flush = np.clip((mid - 0.5) * 2.0, -1.0, 1.0)
    skin_rgb = img * (0.86 + 0.32 * blot + 0.08 * (fine - 0.5))[..., None]
    skin_rgb = skin_rgb + flush[..., None] * np.array([0.04, 0.003, -0.006]) * 1.2
    skin_rgb = skin_rgb * (1.0 - 0.34 * np.clip((fbm(rng, SIZE, 8) - 0.56) * 5.0, 0.0, 1.0))[..., None]   # ingrained dirt
    skin_rgb = skin_rgb * (1.0 - 0.5 * np.clip(dirt, 0, 1))[..., None] + mud * (0.5 * np.clip(dirt, 0, 1))[..., None]
    if grime > 0.0:                                           # soot and earth rubbed into the skin: smears, and dark in every fold
        smear = smoothstep(0.44, 0.66, fbm(rng2, SIZE, 9, 4)) * (0.6 + 0.8 * rng2.random((SIZE, SIZE)))
        folds = (gauss((np.abs(X) - 0.030) ** 2 + (Z - lm["nose_z"]) ** 2, 0.012) + gauss((Z - lm["nose_z"] + 0.075) ** 2, 0.020)) * head
        g_ = np.clip(grime * (0.20 + 0.75 * smear + 0.55 * folds), 0.0, 0.85)[..., None]
        skin_rgb = skin_rgb * (1.0 - g_) + mud * 1.15 * g_
    # the head: sockets, brows, stubble, mouth, nostrils (painted from the 3D position: front-facing head texels)
    fh = (head & (NY < -0.15) & (Y < -0.02))
    masked = bool(rec.get("mask"))
    noise_edge = (fbm(rng, SIZE, 60, 2) - 0.5)
    img_free = skin_rgb.copy()
    balls = fm.get("balls") or []
    brows = np.zeros(fh.shape, dtype=bool)
    for ei, sx in ((1, -1.0), (0, 1.0)):
        ex, eye_z = eye_pos[ei][0], eye_pos[ei][2]
        d2 = ((X - ex) / 1.0) ** 2 + ((Z - eye_z) / 0.85) ** 2
        sock = gauss(d2, 0.019) * fh
        skin_rgb = skin_rgb * (1.0 - 0.55 * float(face.get("sockets", 0.6)) * sock)[..., None] + np.array([0.012, 0.006, 0.010]) * (0.5 * sock)[..., None]
        if not balls:                                               # a head without modelled eyeballs gets painted eyes
            eye = fh & (((X - ex) / 0.012) ** 2 + ((Z - eye_z) / 0.0042) ** 2 < 1.0)
            skin_rgb[eye] = np.array([0.30, 0.26, 0.22]) * 0.5
            iris = fh & (((X - ex) / 0.0050) ** 2 + ((Z - eye_z) / 0.0045) ** 2 < 1.0)
            skin_rgb[iris] = np.array([0.01, 0.008, 0.007])
            lid = fh & (np.abs((Z - eye_z) - 0.0042 * np.sqrt(np.clip(1 - ((X - ex) / 0.0125) ** 2, 0, 1))) < 0.0012) & (np.abs(X - ex) < 0.0125)
            skin_rgb[lid] *= 0.35
        slope = (X - ex) * sx * 0.25
        brow = fh & (((X - ex) / 0.025) ** 2 + ((Z - (eye_z + (0.023 if balls else 0.021) * k_body + slope + 0.0035 * noise_edge)) / (0.0062 * (1.25 - 9.0 * np.abs(X - ex)))) ** 2 < 1.0)
        # the mask takes a narrower, broken brow: the whole painted shape read as two grey stickers
        brows |= fh & (((X - ex) / 0.022) ** 2 + ((Z - (eye_z + (0.023 if balls else 0.021) * k_body + slope + 0.0035 * noise_edge)) / (0.0042 * (1.25 - 9.0 * np.abs(X - ex)))) ** 2 < 1.0) & (fine > 0.42)
        bshade = (0.35 + 0.8 * fine)[..., None]
        skin_rgb = np.where(brow[..., None], col.get("hair", np.array([0.02, 0.016, 0.014])) * bshade * float(face.get("brow", 0.7)) + skin_rgb * (1.0 - float(face.get("brow", 0.7))), skin_rgb)
    mouth_z = lm["nose_z"] - 0.027 * k_body
    mx = X - fm.get("nose_x", 0.0) - 0.6 * fm.get("jaw_dx", 0.0)
    m_w, m_skew = 0.026 * float(face.get("mouth_w", 1.0)), float(face.get("mouth_skew", 0.0))
    mouth_c = mouth_z + 0.003 * np.cos(mx * 90.0) + m_skew * mx + float(face.get("grin", 0.0)) * (np.abs(mx) / 0.026) ** 2 * 0.006
    mouth = fh & (np.abs(Z - mouth_c) < 0.0017) & (np.abs(mx) < m_w)
    skin_rgb[mouth] = skin_rgb[mouth] * 0.42 + np.array([0.04, 0.012, 0.012]) * 0.4
    lip = fh & (np.abs(Z - mouth_z + 0.004) < 0.004) & (np.abs(mx) < m_w * 0.85)
    skin_rgb[lip] *= 0.88
    nostril = fh & ((((np.abs(X - fm.get("nose_x", 0.0)) - 0.010) / 0.0045) ** 2 + ((Z - (lm["nose_z"] - 0.001)) / 0.0035) ** 2) < 1.0)
    skin_rgb[nostril] *= 0.3
    nose_sh = gauss((X) ** 2 + (Z - (lm["nose_z"] + 0.008)) ** 2, 0.012) * fh * 0.12
    skin_rgb *= (1.0 - nose_sh)[..., None]
    hollow = (gauss((np.abs(X) - 0.058) ** 2 + (Z - (hz0 + 0.33 * hh)) ** 2, 0.022) * fh) * 0.25 * float(face.get("age", 0.5))
    skin_rgb *= (1.0 - hollow)[..., None]
    stub_top = lm["nose_z"] - 0.006 * k_body + 0.55 * np.clip(np.abs(X) - 0.028, 0.0, 0.05) + 0.030 * noise_edge
    stub_fade = smoothstep(0.012, -0.014, Z - stub_top)          # thins out instead of ending in a line
    stub_area = fh & (stub_fade > 0.0) & (np.abs(X) < 0.085) & ~mouth & ~lip
    stub_k = float(face.get("stubble", 0.5))
    stub = stub_area & (rng.random((SIZE, SIZE)) < 0.55 * stub_k * stub_fade * (0.4 + smoothstep(0.35, 0.0, (u_head - 0.0))))
    skin_rgb = np.where(stub[..., None], skin_rgb * 0.45, skin_rgb)
    skin_rgb = np.where((stub_area)[..., None], skin_rgb * (1.0 - 0.18 * stub_k * stub_fade)[..., None], skin_rgb)
    if masked:                                                   # cloth over nose and mouth: no painted nostrils, lips or stubble on it
        under = fh & (Z < lm["nose_z"] + 0.022 * k_body)
        skin_rgb = np.where(under[..., None], img_free, skin_rgb)
    # grime on hands, forearms, neck
    hands = np.isin(SEG, (5, 8, 4, 7)) & (skin_w > 0.5)
    skin_rgb = np.where(hands[..., None], skin_rgb * (0.92 - 0.25 * np.clip(fbm(rng, SIZE, 9, 3) - 0.45, 0, 1))[..., None], skin_rgb)

    # M2-U: the shader no longer lifts value or saturation (value_gain 1.0), so the baked albedo is what is measured. Skin is warmed (a
    # little more red than the recipe colour, the waxy grey is gone) and carries grime where a person is never clean: the neck, the
    # hairline and the hands. Cloth is soot-brown: desaturated and darkened, value <= 0.25 and saturation <= 0.30 (checked in the report).
    skin_rgb = skin_rgb * np.array(paint_cfg.get("skin_mul", [1.18, 1.02, 0.86]))
    neck_z = meta["planes"]["z_neck"]
    neck = (SEG <= 1) & body_zone & (skin_w > 0.5) & (np.abs(Z - neck_z) < 0.045) & (ay < 0.09)
    hair_or_cloth_head = head & (skin_w < 0.5)
    band = hair_or_cloth_head.copy()
    for _ in range(11):
        band = band | np.roll(band, 1, 0) | np.roll(band, -1, 0) | np.roll(band, 1, 1) | np.roll(band, -1, 1)
    hairline = band & head & (skin_w > 0.5)
    grime_n = np.clip(0.55 + 0.9 * (fbm(rng, SIZE, 14, 3) - 0.5) + 0.3 * (fine - 0.5), 0.0, 1.0)
    grime_zone = np.where(neck, 0.62, 0.0) + np.where(hairline, 0.5, 0.0)
    skin_rgb = skin_rgb * (1.0 - np.clip(grime_zone, 0.0, 0.7) * grime_n)[..., None] + mud * (np.clip(grime_zone, 0.0, 0.7) * grime_n * 0.5)[..., None]
    extra_h = np.zeros((SIZE, SIZE))
    rough_delta = np.zeros((SIZE, SIZE))
    paint_notes: dict = {}
    if paint_cfg:
        ctx = {"SIZE": SIZE, "X": X, "Y": Y, "Z": Z, "SEG": SEG, "skin_w": skin_w, "bare": bare, "skin_rgb": skin_rgb, "cloth_rgb": cloth_rgb, "body_zone": body_zone,
               "head": head, "fine": fine, "mid": mid, "hz0": hz0, "hh": hh, "fh": fh, "WEAR": WEAR}
        res = ap.apply(rec, ctx, value_noise)
        skin_rgb, cloth_rgb = ctx["skin_rgb"], ctx["cloth_rgb"]
        extra_h, rough_delta, paint_notes = res["height"], res["rough_delta"], res["notes"]
    lum_c = (cloth_rgb * np.array([0.2126, 0.7152, 0.0722])).sum(axis=2, keepdims=True)
    cloth_rgb = (lum_c + (cloth_rgb - lum_c) * float(paint_cfg.get("cloth_sat", CLOTH_SAT))) * float(paint_cfg.get("cloth_value", CLOTH_VALUE))
    alb = skin_rgb * skin_w[..., None] + cloth_rgb * (1.0 - skin_w[..., None])
    alb = np.clip(alb, 0.0, 1.0)

    # ---- eyeballs and lids: painted from the 3D position of the atlas strip (face_forms.eyeballs)
    ball_m = np.zeros((SIZE, SIZE), dtype=bool)
    gz = rec.get("gaze") or {}
    for ei, (bx, by, bz, br) in enumerate(balls):
        dx_, dy_, dz_ = X / ks[0] - bx, Y / ks[1] - by, Z / ks[2] - bz
        d_ = np.sqrt(dx_ ** 2 + dy_ ** 2 + dz_ ** 2) / br
        near = ~body_zone & (SEG == 1) & (d_ < 1.20)
        ball = near & (d_ < 1.05)
        lidm = near & ~ball
        lx, lz = gz.get("look", [0.0, 0.0])
        rr = np.hypot(dx_ / br - lx, dz_ / br - lz)
        edge = np.hypot(dx_, dz_) / br
        vein = np.clip((fbm(rng, SIZE, 90, 2, aniso=5.0) - 0.60) * 6.0, 0.0, 1.0) * smoothstep(0.45, 0.95, edge)
        scl = np.array([0.42, 0.36, 0.26]) * (1.0 - 0.55 * smoothstep(0.55, 1.0, edge))[..., None]
        scl = scl * (1.0 - 0.6 * vein)[..., None] + np.array([0.20, 0.03, 0.02]) * (0.6 * vein)[..., None]
        ik = float(gz.get("iris_k", 0.42))
        ic = hex_lin(gz.get("iris", "#5E6A5C"))
        if "lr"[ei] in gz.get("blind", ""):
            e_rgb = np.where((rr < ik)[..., None], np.array([0.36, 0.38, 0.38]) * (1.0 - 0.25 * rr / ik)[..., None], scl)       # a milky, blind eye
        else:
            e_rgb = np.where((rr < ik)[..., None], ic * (0.55 + 0.7 * rr / ik)[..., None], scl)
            e_rgb = np.where(((rr > ik * 0.86) & (rr < ik * 1.06))[..., None], ic * 0.25, e_rgb)
            e_rgb = np.where((rr < ik * float(gz.get("pupil", 0.42)))[..., None], np.array([0.004, 0.003, 0.003]), e_rgb)
        alb = np.where(ball[..., None], e_rgb, alb)
        lid_c = (hex_lin(paint_cfg["lid"]) if "lid" in paint_cfg else skin_c) * np.array([0.72, 0.50, 0.50]) * (0.8 + 0.4 * mid)[..., None]
        alb = np.where(lidm[..., None], lid_c, alb)
        ball_m |= ball
    if paint_cfg.get("stalks"):                            # straw: light stalks and dark gaps along the limbs, broken here and there
        alb = np.where(((skin_w > 0.5) & ~ball_m)[..., None], alb * straw(X, Y, Z, SEG, mid, float(paint_cfg["stalks"]))[..., None], alb)
    under = paint_cfg.get("under_loin")                    # hips and thighs that show through the loincloth are the colour of cloth, not of skin
    if under:
        hip = body_zone & np.isin(SEG, (0, 2, 9, 11)) & (Z < float(under["belt_z"]))
        hip_k = (hip * smoothstep(float(under["from_z"]) - 0.02, float(under["from_z"]) + 0.02, Z + 0.05 * (mid - 0.5)))[..., None]
        alb = alb * (1.0 - hip_k) + hex_lin(under["colour"]) * (0.7 + 0.6 * mid)[..., None] * hip_k
    if paint_cfg.get("grey"):                              # no hue at all: straw and sackcloth, eyes and lids too
        alb = (alb * np.array([0.2126, 0.7152, 0.0722])).sum(axis=2, keepdims=True) * np.ones(3)

    # ---- roughness
    cloth_rough = (0.96 - 0.06 * (streak_v - 0.5) - 0.05 * mid)
    rough = np.where(leather, 0.62 + 0.1 * (fine - 0.5) - 0.12 * (1.0 - crack), cloth_rough)
    rough = np.where(hair_m, 0.78, rough)
    sweat = np.clip((fbm(rng, SIZE, 6) - 0.46) * 4.0, 0.0, 1.0)
    skin_rough = 0.74 - 0.20 * sweat + 0.10 * (mid - 0.5) + 0.12 * (fine - 0.5) - 0.10 * (low - 0.5)   # M2-U: oily patches and dry patches, no uniform wax sheen
    rough = rough * (1.0 - skin_w) + skin_rough * skin_w
    rough = rough + rough_delta
    rough = np.where(ball_m, 0.16, rough)                      # wet eyes catch the lantern
    rough = np.clip(rough, 0.05, 1.0)[..., None] * np.ones((1, 1, 3))

    def save(a: np.ndarray, name: str, srgb: bool) -> None:
        v = np.clip(np.round((lin_to_srgb(a) if srgb else a) * 255.0) / 255.0, 0.0, 1.0)
        rgba = np.concatenate([v[::-1], np.ones((SIZE, SIZE, 1))], axis=2)     # Blender images are bottom-up
        im = bpy.data.images.new(name, SIZE, SIZE, alpha=False)
        im.colorspace_settings.name = "Non-Color"                               # values are already encoded: write them as they are
        im.pixels.foreach_set(rgba.astype(np.float32).ravel())
        im.filepath_raw = str(out / name)
        im.file_format = "PNG"
        im.save()

    # ---- normal map: fibre, quilt grooves, wrap ridges, stitches, pores (tangent space, +Y up)
    fine_s = 0.25 * (fine + np.roll(fine, 1, 0) + np.roll(fine, 1, 1) + np.roll(fine, (1, 1), (0, 1)))
    height = (0.55 * mid + 0.25 * fine_s + 0.35 * (streak_v - 0.5)) * (1.0 - skin_w) + (0.2 * fine_s + 0.8 * mid) * skin_w
    height = np.where(ball_m, 0.0, height) 
    if rec.get("dress"):                                       # MOOD-11: yarn and strands stand out; the other bodies stay as they were
        height = height + (1.0 - skin_w) * (coarse * 0.55 * slub * ~hair_m + 0.9 * (strands - 0.5) * hair_m)
    height = height + extra_h * 0.06 + 0.9 * height_q * 0.05 * 10.0 + 0.5 * height_w * 0.2 - 0.12 * patch_edge - 0.25 * crack * leather
    gy, gx = np.gradient(height)
    nrm = np.stack([-gx * 3.0, gy * 3.0, np.ones_like(gx)], axis=2)
    nrm = nrm / np.linalg.norm(nrm, axis=2, keepdims=True)
    nrm = nrm * 0.5 + 0.5
    save(alb, cid + "_albedo.png", True)
    save(rough, cid + "_rough.png", False)
    im_.paint(cid)                                             # iron gets its own roughness and its place in the map
    save(nrm, cid + "_normal.png", False)
    folds = dilate(*raster(me, cm_.fold_light(me, mw)), DILATE)[0][..., 0]
    cm_.save(out / (cid + "_mask.png"), cm_.build(col, img_model, alb, skin_w, lane_mask["belt"], hair_m, ball_m, mask, X, Y, Z, folds, seed, shoe, cid, lane_mask["skirt"], rec.get("day_tones", {}), brows))
    cm = mask & (skin_w < 0.1) & ~hair_m & ~leather
    cs = lin_to_srgb(alb[cm])
    cmax, cmin = cs.max(axis=1), cs.min(axis=1)
    cloth_stats = (round(float(np.median(cmax)), 4), round(float(np.median((cmax - cmin) / np.maximum(cmax, 1e-6))), 4))
    rep = {"id": cid, "size": SIZE, "filled_texels": int(mask.sum()), "fill_ratio": round(float(mask.mean()), 4),
           "skin_ratio": round(float((skin_w[mask] > 0.5).mean()), 4), "seed": seed,
           "skin_colour_linear": [round(float(x), 4) for x in skin_c],
           "mean_albedo_srgb": [round(float(x), 4) for x in lin_to_srgb(alb[mask].mean(axis=0))],
           "patch_spots": spots, "cloth_median_value": cloth_stats[0], "cloth_median_saturation": cloth_stats[1],
           "patches": patch_n, "style": style, "head": kind, "paint": paint_notes,
           "source": "COLOR_0 + UV0 + UV2 + rest positions of " + cid + ".glb", "files": [cid + "_albedo.png", cid + "_rough.png", cid + "_normal.png", cid + "_mask.png"]}
    fc.write_report(out / (cid + "_bake.json"), rep)
    print("[forge] baked", cid, rep["fill_ratio"], rep["skin_ratio"], flush=True)


main()
