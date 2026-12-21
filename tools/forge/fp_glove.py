"""P3-O: the player's first-person hands are worn leather work gloves (art-direction.md 5.5, P3-O). Geometry helpers called by forge_fp_hands.py
inside Blender: the glove is the MPFB hand inflated along its normals (thick palm, real knuckle volume, a flared cuff over the wrist), a leather
bracer and a wrap-strip lie on the wool sleeve. Everything is deterministic and in skeleton space at the designed (game) hand size."""
from __future__ import annotations

import math

import bmesh
import bpy
import numpy as np
from mathutils import Vector

FINGER_PREFIX = ("index", "middle", "ring", "pinky", "thumb")
OFF_FINGER = 0.0030               # metres added to the finger radius (a finger is about 7.5 mm thick)
OFF_HAND = 0.0050                 # back and palm of the hand: a glove has a lining and a thick leather palm
OFF_PALM_EXTRA = 0.0012           # the padded palm
OFF_KNUCKLE = 0.0038              # the raised knuckle row on the back
OFF_CUFF_WRIST = 0.0050           # the cuff where it leaves the hand
OFF_CUFF_FLARE = 0.0052           # more, at the open end of the cuff, which is a flared gauntlet
CUFF_FLARE_LEN = 0.055            # the flare grows over this much of the forearm behind the wrist
WELT_AT = -0.014                  # a sewn welt round the wrist, metres behind the wrist along the forearm
BRACER_T = (0.50, 0.69)           # the bracer on the sleeve, as shares of the forearm length from the elbow
WRAP_T = (0.20, 0.46)             # the wrap-strip above it
WRAP_TURNS = 2.4
WRAP_WIDTH = 0.0105
BRACER_ROWS = 9
BRACER_THICK = 0.0034
WRAP_THICK = 0.0026


def _smooth(a: float, b: float, x: np.ndarray) -> np.ndarray:
    t = np.clip((x - a) / (b - a), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def inflate_glove(skin: bpy.types.Object, lh: dict, hs: float) -> dict:
    """Moves every vertex of the skin object out along its normal: fingers a little, the hand more, the wrist cuff flared; knuckle row raised."""
    wl = np.array(lh["hand_l"])
    axis = np.array(lh["hand_l"] - lh["lowerarm_l"])
    axis /= np.linalg.norm(axis)

    def joint(name: str) -> np.ndarray:
        return wl + hs * (np.array(lh[name]) - wl)

    mcp = [joint(f"{f}_01_l") for f in ("index", "middle", "ring", "pinky")]
    thumb_base = joint("thumb_01_l")
    me = skin.data
    names = {g.index: g.name for g in skin.vertex_groups}
    n = len(me.vertices)
    P = np.array([tuple(v.co) for v in me.vertices])
    N = np.array([tuple(v.normal) for v in me.vertices])
    fw = np.zeros(n)
    hw = np.zeros(n)
    lw = np.zeros(n)
    for v in me.vertices:
        for g in v.groups:
            nm = names[g.group]
            if nm.startswith(FINGER_PREFIX):
                fw[v.index] += g.weight
            elif nm == "hand_l":
                hw[v.index] += g.weight
            elif nm.startswith("lowerarm"):
                lw[v.index] += g.weight
    tot = np.maximum(fw + hw + lw, 1e-6)
    fw, hw, lw = fw / tot, hw / tot, lw / tot
    d = (P - wl) @ axis
    dorsal = _smooth(0.05, 0.55, N[:, 2])
    palmar = _smooth(0.05, 0.55, -N[:, 2])
    knuckle = np.zeros(n)
    for j in mcp:
        knuckle = np.maximum(knuckle, np.exp(-((np.linalg.norm(P - j, axis=1)) / 0.0105) ** 2))
    thumb_ball = np.exp(-((np.linalg.norm(P - (thumb_base + np.array([-0.012, 0.0, 0.0])), axis=1)) / 0.022) ** 2)
    cuff = OFF_CUFF_WRIST + OFF_CUFF_FLARE * _smooth(0.0, -CUFF_FLARE_LEN, d)
    welt = 0.0016 * np.exp(-((d - WELT_AT) / 0.0035) ** 2)
    cuff_w = lw * _smooth(0.012, -0.012, d) + (hw * _smooth(-0.004, -0.03, d))        # forearm-bone verts, and the hand-bone ring behind the wrist
    off = fw * OFF_FINGER + (1.0 - fw) * (hw * (OFF_HAND + OFF_PALM_EXTRA * palmar) + lw * OFF_HAND)
    off = off * (1.0 - cuff_w) + cuff_w * cuff + welt * cuff_w
    off = off + knuckle * dorsal * OFF_KNUCKLE * (1.0 - fw * 0.4) + thumb_ball * palmar * 0.0022
    off = np.where(d < -CUFF_FLARE_LEN - 0.02, np.maximum(off, 0.0030), off)
    for v in me.vertices:
        v.co = Vector(P[v.index] + N[v.index] * off[v.index])
    me.update()
    return {"mean_offset_m": float(off.mean()), "max_offset_m": float(off.max())}


def _ring_geometry(sleeve: bpy.types.Object, e: Vector, axis: Vector, bins: int):
    me = sleeve.data
    co = np.array([tuple(v.co) for v in me.vertices])
    n = len(co) // bins
    ring = co.reshape(n, bins, 3)
    centre = ring.mean(axis=1)
    t = (centre - np.array(e)) @ np.array(axis)
    return ring, centre, t


def _lerp_rows(ring: np.ndarray, centre: np.ndarray, t: np.ndarray, tq: float) -> tuple[np.ndarray, np.ndarray]:
    i = int(np.clip(np.searchsorted(t, tq) - 1, 0, len(t) - 2))
    f = float(np.clip((tq - t[i]) / max(t[i + 1] - t[i], 1e-9), 0.0, 1.0))
    return ring[i] * (1 - f) + ring[i + 1] * f, centre[i] * (1 - f) + centre[i + 1] * f


def _add_tag(obj: bpy.types.Object, tag: str, count: int) -> None:
    g = obj.vertex_groups.new(name=tag)
    g.add(list(range(count)), 1.0, "REPLACE")


def build_straps(sleeve: bpy.types.Object, skin: bpy.types.Object, lh: dict, bins: int) -> dict:
    """A leather bracer and a spiral wrap-strip on the sleeve, as one extra object joined into `skin` (weights: the forearm bone; tag groups
    "bracer" and "wrap" tell the painter which is which). Vertices follow the sleeve's own rings, so they lie on its folds."""
    e = lh["lowerarm_l"]
    axis = (lh["hand_l"] - lh["lowerarm_l"]).normalized()
    length = (lh["hand_l"] - lh["lowerarm_l"]).length
    ring, centre, t = _ring_geometry(sleeve, e, axis, bins)
    # sleeve rings run in increasing t from the open shoulder end to the cuff
    order = np.argsort(t)
    ring, centre, t = ring[order], centre[order], t[order]
    verts: list[tuple[float, float, float]] = []
    faces: list[tuple[int, ...]] = []
    bracer_rows: list[tuple[float, float, float]] = []
    t0, t1 = BRACER_T[0] * length, BRACER_T[1] * length
    profile = [0.15, 0.7, 1.0, 1.0, 1.0, 1.0, 1.0, 0.7, 0.15]            # the band's thickness across its width: soft edges, flat middle
    assert len(profile) == BRACER_ROWS
    for r in range(BRACER_ROWS):
        tq = t0 + (t1 - t0) * r / (BRACER_ROWS - 1)
        rr, cc = _lerp_rows(ring, centre, t, tq)
        bracer_rows.append((tq, float(cc[1]), float(cc[2])))
        for si in range(bins):
            out = rr[si] - cc
            out_axis = out - axis_proj(out, axis)
            ln = np.linalg.norm(out_axis)
            # the buckle strap: a raised patch on the side of the band
            a = math.atan2(out_axis[2], out_axis[1])
            buckle = 0.0016 * math.exp(-(((a - 0.55) / 0.14) ** 2)) * (1.0 if 1 <= r <= BRACER_ROWS - 2 else 0.0)
            lace = 0.0006 * math.exp(-(((a - 1.57) / 0.22) ** 2)) * (1.0 if 1 <= r <= BRACER_ROWS - 2 else 0.0)
            p = rr[si] + out_axis / max(ln, 1e-9) * (BRACER_THICK * profile[r] + 0.0004 + buckle + lace)
            verts.append(tuple(p))
    for r in range(BRACER_ROWS - 1):
        for si in range(bins):
            a, b = r * bins + si, r * bins + (si + 1) % bins
            faces.append((a, b, (r + 1) * bins + (si + 1) % bins, (r + 1) * bins + si))
    n_bracer = len(verts)
    # spiral wrap: a strip of two verts across (along the arm), WRAP_TURNS turns, steps of 7 degrees
    steps = int(WRAP_TURNS * 360 / 7)
    w0, w1 = WRAP_T[0] * length, WRAP_T[1] * length
    for k in range(steps + 1):
        f = k / steps
        a = -0.4 + f * WRAP_TURNS * 2 * math.pi
        tq = w0 + (w1 - w0) * f
        taper = min(1.0, f * 14.0, (1.0 - f) * 14.0)
        for side in (-1.0, 1.0):
            tt = tq + side * WRAP_WIDTH * 0.5 * (0.45 + 0.55 * taper)
            rr, cc = _lerp_rows(ring, centre, t, tt)
            # the sleeve's own point at this angle: nearest bin by angle, interpolated
            ang = np.arctan2(rr[:, 2] - cc[2], rr[:, 1] - cc[1])
            j = int(np.argmin(np.abs(np.angle(np.exp(1j * (ang - a))))))
            out = rr[j] - cc
            out_axis = out - axis_proj(out, axis)
            p = rr[j] + out_axis / max(np.linalg.norm(out_axis), 1e-9) * (WRAP_THICK * (0.3 + 0.7 * taper) + 0.0004)
            verts.append(tuple(p))
    base = n_bracer
    for k in range(steps):
        a0 = base + 2 * k
        faces.append((a0, a0 + 1, a0 + 3, a0 + 2))
    # outward winding: a face's normal must point away from the arm axis
    V = np.array(verts)
    ea, aa = np.array(e), np.array(axis)
    fixed = []
    for f in faces:
        pts = V[list(f)]
        nrm = np.cross(pts[1] - pts[0], pts[2] - pts[0])
        c = pts.mean(axis=0) - ea
        rad = c - aa * float(c @ aa)
        fixed.append(tuple(reversed(f)) if float(nrm @ rad) < 0 else f)
    me = bpy.data.meshes.new("FPStrapsL")
    me.from_pydata(verts, [], fixed)
    me.update()
    obj = bpy.data.objects.new("FPStrapsL", me)
    bpy.context.scene.collection.objects.link(obj)
    for p in me.polygons:
        p.use_smooth = True
    names_w = {"lowerarm_l": 1.0}
    for nm in names_w:
        g = obj.vertex_groups.new(name=nm)
        g.add(list(range(len(verts))), 1.0, "REPLACE")
    gb = obj.vertex_groups.new(name="bracer")
    gb.add(list(range(n_bracer)), 1.0, "REPLACE")
    gw = obj.vertex_groups.new(name="wrap")
    gw.add(list(range(n_bracer, len(verts))), 1.0, "REPLACE")
    # join into the skin object
    for o in bpy.context.view_layer.objects:
        o.select_set(False)
    skin.select_set(True)
    obj.select_set(True)
    bpy.context.view_layer.objects.active = skin
    bpy.ops.object.join()
    return {"bracer_rows": bracer_rows, "bracer_t": (t0, t1), "wrap_t": (w0, w1), "bracer_verts": n_bracer, "wrap_verts": len(verts) - n_bracer}


def axis_proj(v: np.ndarray, axis: Vector) -> np.ndarray:
    a = np.array(axis)
    return a * float(v @ a)
