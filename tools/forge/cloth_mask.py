"""The class mask of a forged body (VIS-29), used by bake_body_albedo.py. master_skin reads it by day only, so people at night
look as before. RGBA, linear: R = cloth tone gain / GAIN_MAX (0 = not cloth), G = skin, B = leather (1) or brass and bone (0.5),
A = nap, weave and fold shade of the cloth (0.5 = unchanged, the albedo factor is 2 A). Mipmapped, so the weave fades out with
distance instead of shimmering.
"""
from __future__ import annotations

import json
import math
from pathlib import Path

import bpy
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

GAIN_MAX = 6.0
CLOTH_LUM = 0.135        # linear albedo luminance the main garment is raised to; the other garments are steps of it
# Steps between the garments (factor of CLOTH_LUM): hood, tunic, apron and hose read apart.
STEPS = {
    "tunic": 1.0, "sleeve": 0.80, "shirt": 1.35, "hose": 0.42, "wrap": 0.70, "cap": 0.62, "hood": 0.62, "cape": 0.66,
    "apron": 1.45, "tabard": 1.30, "hairshirt": 0.70, "loin": 0.55, "scarf": 0.62, "hoodc": 0.45, "stole": 0.55, "cowlg": 0.62,
    "cowlb": 0.55, "veil": 0.45, "felt": 0.9, "crest": 0.9, "tatter": 0.95, "linen": 1.25, "rope": 0.9, "cord": 0.9,
}
# cloth and hair (grey, nap) at their own tone: pale linen, the dark tight undersleeve ("cuff") that sets the lighter
# wool off, and hair, so that pale grey heads stay pale grey
KEEP = {"wimple", "coif", "cuff", "hair"}
HAIR_GAIN = 1.0
LEATHER = {"belt", "pouch", "scabbard", "leather", "handle"}      # belts and bags carry the brown; shoes stay as painted
# bodies whose cloth is lifted less than the rest: the Sisters' habit stays the darkest cloth in the village
BODY_LUM = {"en_sister": 0.35}
BRASS = {"buckle", "bone"}
# every other key (cloak, wood, iron, straw, growths, horn ...) is left as it was painted
NAP = ((0.011, 0.19), (0.028, 0.11), (0.007, 0.08))     # cell size in metres, amplitude
AO_RAYS = 24
AO_REACH = 0.16          # metres: under a hood or a cape, under a belt, between skirt and leg
AO_DEEP = 0.45           # share of the light a fully covered place loses
FOLD_RIM = 0.30          # raised edges of folds take this much more, hollows as much less


def cloth_gain(cid: str) -> float:
    """The body's day_cloth_gain as skin_materials.py writes it (day group, then per_id); 1 = none."""
    bodies = json.loads((Path(__file__).resolve().parents[2] / "content_src" / "materials" / "skin_materials.json").read_text(encoding="utf-8"))["bodies"]
    params = dict(bodies["params"])
    for group in bodies.get("day_groups", []):
        if cid in group["ids"]:
            params.update(group["params"])
    params.update(bodies.get("per_id", {}).get(cid, {}))
    return max(float(params.get("day_cloth_gain", 1.0)), 0.1)


def fold_light(me: "bpy.types.Mesh", mw) -> np.ndarray:
    """Per loop: how much light the cloth takes at its vertex, 1 = as before (covered places less, raised folds more)."""
    nv = len(me.vertices)
    co = [mw @ v.co for v in me.vertices]
    me.calc_loop_triangles()
    tree = BVHTree.FromPolygons(co, [tuple(me.loops[l].vertex_index for l in t.loops) for t in me.loop_triangles])
    rays = []
    for i in range(AO_RAYS):                  # cosine weighted over the upper half, a fixed spiral
        r = math.sqrt((i + 0.5) / AO_RAYS)
        a = i * 2.39996323
        rays.append((r * math.cos(a), r * math.sin(a), math.sqrt(max(0.0, 1.0 - r * r))))
    bend = np.zeros(nv)
    n_edges = np.zeros(nv)
    nrm = [(mw.to_3x3() @ v.normal).normalized() for v in me.vertices]
    for e in me.edges:
        a, b = e.vertices
        d = co[a] - co[b]
        if d.length < 1e-6:
            continue
        d.normalize()
        bend[a] += nrm[a].dot(d)
        bend[b] -= nrm[b].dot(d)
        n_edges[a] += 1
        n_edges[b] += 1
    lit = np.zeros(nv)
    for i in range(nv):
        n = nrm[i]
        t = n.orthogonal().normalized()
        s = n.cross(t)
        hits = 0.0
        for x, y, z in rays:
            d = t * x + s * y + n * z
            _, _, _, dist = tree.ray_cast(co[i] + n * 0.004, d, AO_REACH)
            if dist is not None:
                hits += 1.0 - dist / AO_REACH
        convex = bend[i] / max(n_edges[i], 1.0)
        lit[i] = (1.0 - AO_DEEP * min(1.0, 1.6 * hits / AO_RAYS)) * (1.0 + FOLD_RIM * max(-0.5, min(0.5, convex)))
    out = np.ones((len(me.loops), 1))
    for i, lo in enumerate(me.loops):
        out[i, 0] = lit[lo.vertex_index]
    return out


def _noise3(x: np.ndarray, y: np.ndarray, z: np.ndarray, salt: int) -> np.ndarray:
    """Smooth value noise 0..1 on a unit lattice of space."""
    ix, iy, iz = np.floor(x).astype(np.int64), np.floor(y).astype(np.int64), np.floor(z).astype(np.int64)
    fx, fy, fz = x - ix, y - iy, z - iz
    fx, fy, fz = fx * fx * (3 - 2 * fx), fy * fy * (3 - 2 * fy), fz * fz * (3 - 2 * fz)

    def at(dx: int, dy: int, dz: int) -> np.ndarray:
        h = ((ix + dx) * 374761393 + (iy + dy) * 668265263 + (iz + dz) * 1442695041 + salt * 2246822519) & 0xFFFFFFFF
        h = ((h ^ (h >> 13)) * 1274126177) & 0xFFFFFFFF
        return ((h ^ (h >> 16)) & 0xFFFFFF) / float(0xFFFFFF)

    a = at(0, 0, 0) * (1 - fx) + at(1, 0, 0) * fx
    b = at(0, 1, 0) * (1 - fx) + at(1, 1, 0) * fx
    c = at(0, 0, 1) * (1 - fx) + at(1, 0, 1) * fx
    d = at(0, 1, 1) * (1 - fx) + at(1, 1, 1) * fx
    return (a * (1 - fy) + b * fy) * (1 - fz) + (c * (1 - fy) + d * fy) * fz


def build(col: dict, img_model: np.ndarray, alb: np.ndarray, skin_w: np.ndarray, leather: np.ndarray, hair_m: np.ndarray,
          ball_m: np.ndarray, filled: np.ndarray, X: np.ndarray, Y: np.ndarray, Z: np.ndarray, folds: np.ndarray, seed: int,
          shoe: np.ndarray, cid: str, skirt: np.ndarray, tones: dict, brows: np.ndarray) -> np.ndarray:
    names = list(col.keys())
    stack = np.stack([np.abs(img_model - col[k]).sum(axis=2) for k in names])
    zone = np.argmin(stack, axis=0)
    lum = (alb * np.array([0.2126, 0.7152, 0.0722])).sum(axis=2)
    bare = skin_w > 0.5
    # red paint on cloth (lashes, sores, old blood) keeps its own colour and tone
    hi, lo = alb.max(axis=2), alb.min(axis=2)
    red = (alb[..., 0] >= hi) & (hi - lo > 0.62 * np.maximum(hi, 1e-6)) & (alb[..., 1] < alb[..., 2] * 1.6 + 0.004) & (hi > 0.01)
    other = ~bare & ~ball_m & ~red
    gain = np.zeros(lum.shape)
    brass = np.zeros(lum.shape, dtype=bool)
    other = other & ~shoe
    hide = leather & other & ~hair_m
    cloth_lum = CLOTH_LUM * BODY_LUM.get(cid, 1.0)
    for i, k in enumerate(names):
        here = (zone == i) & other & ~hair_m
        if k in LEATHER:
            hide |= here
        elif k in BRASS:
            brass |= here
        elif k in KEEP:
            gain[here & ~leather] = 1.0
        elif k in STEPS:
            here &= ~leather
            if here.any():
                median = float(np.median(lum[here & filled])) if (here & filled).any() else cloth_lum
                gain[here] = np.clip(cloth_lum * STEPS[k] / max(median, 1e-4), 0.7, GAIN_MAX - 0.05)
    # one person's own light and dark (recipe "day_tones"): a factor per garment, and "skirt" for the whole skirt whatever
    # its colour key. The person's base grey is day_cloth_gain of the material; master_skin never goes under 0.7 here
    for i, k in enumerate(names):
        here = (zone == i) & (gain > 0.0) & ~hair_m
        if k in tones:
            gain[here & ~skirt] *= float(tones[k])
    if "skirt" in tones:
        gain[skirt & (gain > 0.0) & ~hair_m] *= float(tones["skirt"])
    gain = np.where(gain > 0.0, np.clip(gain, 0.7, GAIN_MAX - 0.05), 0.0)
    # grey hair stays grey on a dark person: day_cloth_gain is for the cloth, so hair undoes it (or the recipe says)
    gain[hair_m & other] = HAIR_GAIN * float(tones.get("hair", 1.0 / cloth_gain(cid)))
    # painted brows are hair, not skin: counted as skin they were lifted and warmed into flesh-coloured lumps
    brows = brows & bare
    if brows.any():
        median = float(np.median(lum[brows]))
        gain[brows] = np.clip(float(tones.get("brow", 0.13)) / max(median, 1e-4), 0.7, GAIN_MAX - 0.05)
        bare = bare & ~brows
    cloth = gain > 0.0
    nap = np.ones(lum.shape)
    for n, (cell, amp) in enumerate(NAP):
        nap += amp * 2.0 * (_noise3(X / cell, Y / cell, Z / cell, seed + n) - 0.5)
    nap = np.where(cloth & ~hair_m, nap * folds, 1.0)
    out = np.zeros(lum.shape + (4,))
    out[..., 0] = gain / GAIN_MAX
    out[..., 1] = bare & ~ball_m
    out[..., 2] = np.where(hide, 1.0, np.where(brass, 0.5, 0.0))
    out[..., 3] = np.clip(nap * 0.5, 0.05, 1.0)
    return out


def save(path: Path, rgba: np.ndarray) -> None:
    half = 0.25 * (rgba[0::2, 0::2] + rgba[1::2, 0::2] + rgba[0::2, 1::2] + rgba[1::2, 1::2])     # half the albedo's size
    v = np.clip(np.round(half * 255.0) / 255.0, 0.0, 1.0)[::-1]        # Blender images are bottom-up
    size = v.shape[0]
    im = bpy.data.images.new(path.name, size, size, alpha=True)
    im.colorspace_settings.name = "Non-Color"
    im.alpha_mode = "CHANNEL_PACKED"
    im.pixels.foreach_set(v.astype(np.float32).ravel())
    im.filepath_raw = str(path)
    im.file_format = "PNG"
    im.save()
