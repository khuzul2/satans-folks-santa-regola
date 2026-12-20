"""Body deformation and extra pieces for the night-ambush enemies (task P2-E): en_struck, en_shade, en_demon, en_brigand, en_revived.

Not run by itself: forge_segment_body.py imports it when a recipe carries one of the blocks below. Blender 5.3 Python only,
deterministic (mathutils noise with fixed offsets, no random module). Existing recipes carry none of these blocks and build as before.

Recipe blocks (all optional):
  deform   {hunch:{head_fwd_m, upper_fwd_m, hump_m, head_pitch_deg}, shoulder_high:{side, raise_m}, long_arm:{side, extra_m},
            swellings:[{centre:[x, y, dz_from_neck], radius, push}], leg_scale, torso_x, brow_m}
  mask     {top_u, rise_u, offset_m}              scarf over the lower face (rule shared with bake_body_albedo.py)
  eyes     {glow, size_m, gap_m, slit, recess_m, colour}   second material slot "mat_<id>_eyes" (emissive in game)
  horns    {length, base_r, out_m, back_m, curl_m, sides}
  claws    {length, base_r, per_hand}
  tatters  {count, length_m, width_m, seed}          ragged strips hanging from shoulders, forearms and the hem (shade)
  rags     {count, length_m, width_m}                short torn cloth strips at the waist (struck, revived)
Everything is in Blender space: Z up, the body faces -Y, left is +X.
"""
from __future__ import annotations

import math

import bmesh
from mathutils import Matrix, Vector

import garment_kit as gk

EYE_SENTINEL = (0.0, 0.0, 0.0039, 1.0)   # vertex colour marking eye faces (linear); make_material moves them to slot 1


# ------------------------------------------------------------------------------------------------ face mask rule (shared with the bake)

def mask_zone(x, y, u, mk: dict):
    """True for the head texels a scarf covers: front of the face below the eyes (numpy arrays or floats)."""
    import numpy as np
    top = float(mk.get("top_u", 0.50))
    front = np.asarray(y) < float(mk.get("front_y", -0.012))
    wide = np.abs(np.asarray(x)) < float(mk.get("half_w", 0.095))
    return front & wide & (np.asarray(u) < top - 0.04 * np.clip(np.abs(np.asarray(x)) / 0.09, 0.0, 1.0))


# ------------------------------------------------------------------------------------------------ deformation

def _smooth(a: float, b: float, x: float) -> float:
    return gk.smooth(a, b, x)


def deform(bm: bmesh.types.BMesh, fr, rec: dict, dm: dict) -> dict:
    """Static rest-pose deformation (the bones do not move: the clips play unchanged). Returns notes for the report."""
    d = rec.get("deform") or {}
    notes: dict = {}
    seed = float(rec.get("seed", 1))
    bm.verts.ensure_lookup_table()
    zn, zw = fr.z_neck, fr.z_waist
    # ---- hunch: a shear of the upper body forward (-Y) and a hump on the back; the head pitches about the neck
    hu = d.get("hunch")
    if hu:
        hf = float(hu.get("head_fwd_m", 0.10))
        uf = float(hu.get("upper_fwd_m", 0.05))
        hump = float(hu.get("hump_m", 0.04))
        pitch = math.radians(float(hu.get("head_pitch_deg", 10.0)))
        pivot = Vector((0.0, 0.0, zn))
        rot = Matrix.Rotation(pitch, 3, "X")           # positive pitch about +X sends +Y up/forward... sign chosen so the chin drops
        for v in bm.verts:
            p = v.co
            torso_t = _smooth(zw, zn - 0.02, p.z)
            arm = abs(p.x) > fr.x_shoulder and p.z > fr.z_arm_min
            if p.z >= zn:
                q = rot @ (p - pivot) + pivot
                p.y, p.z = q.y, q.z
                p.y -= hf
            else:
                p.y -= uf * torso_t * (0.6 if arm else 1.0)
                if p.y > 0.0 and not arm:               # the back above the shoulder blades rises into a hump
                    p.z += hump * torso_t * _smooth(0.0, 0.10, p.y) * (1.0 - _smooth(zn - 0.07, zn - 0.01, p.z))
        notes["hunch"] = hu
    # ---- one shoulder high
    sh = d.get("shoulder_high")
    if sh:
        both = sh.get("side") == "both"
        sgn = 1.0 if sh.get("side", "left") == "left" else -1.0
        raise_m = float(sh.get("raise_m", 0.05))
        for v in bm.verts:
            p = v.co
            if (not both and p.x * sgn <= 0.0) or p.z < zw + 0.05:
                continue
            if abs(p.x) < 0.02:
                continue
            w = _smooth(0.02, fr.x_shoulder, abs(p.x)) * (1.0 - _smooth(fr.x_shoulder, fr.x_elbow, abs(p.x))) * _smooth(zw + 0.05, zn - 0.15, p.z)
            p.z += raise_m * w * (1.0 - 0.6 * _smooth(zn - 0.06, zn - 0.005, p.z))
        notes["shoulder_high"] = sh
    # ---- a too-long arm: lower arm and hand slide outwards along the arm axis (they hang lower in every clip)
    la = d.get("long_arm")
    if la:
        both = la.get("side") == "both"
        sgn = 1.0 if la.get("side", "right") == "left" else -1.0
        extra = float(la.get("extra_m", 0.12))
        for v in bm.verts:
            p = v.co
            s_here = (1.0 if p.x > 0.0 else -1.0) if both else sgn
            if p.x * s_here <= fr.x_elbow - 0.06 or p.z < fr.z_arm_min:
                continue
            t = _smooth(fr.x_elbow - 0.06, fr.x_wrist, abs(p.x))
            p.x += s_here * extra * t
        notes["long_arm"] = la
    # ---- bulk: a barrel chest, thicker arms and a thick neck (demon)
    bk = d.get("bulk")
    if bk:
        tb = float(bk.get("torso", 1.1))
        ab = float(bk.get("arm", 1.15))
        nb = float(bk.get("neck", 1.2))
        cy_t = sum(v.co.y for v in bm.verts if zw < v.co.z < zn and abs(v.co.x) < 0.1) / max(1, len([1 for v in bm.verts if zw < v.co.z < zn and abs(v.co.x) < 0.1]))
        az, ay = fr.arm_axis
        for v in bm.verts:
            p = v.co
            if abs(p.x) <= fr.x_shoulder + 0.02 and zw - 0.10 < p.z < zn + 0.03:
                tt = _smooth(zw - 0.10, zw + 0.12, p.z) * (1.0 - _smooth(zn - 0.04, zn + 0.03, p.z))
                f = 1.0 + (tb - 1.0) * tt
                p.x *= f
                p.y = cy_t + (p.y - cy_t) * (1.0 + (tb - 1.0) * 0.8 * tt)
            if p.z > zn - 0.06 and p.z < zn + 0.04 and abs(p.x) < 0.09:
                tn_ = _smooth(zn + 0.04, zn - 0.02, p.z)
                p.x *= 1.0 + (nb - 1.0) * tn_
                p.y = cy_t + (p.y - cy_t) * (1.0 + (nb - 1.0) * tn_) if p.y > cy_t - 0.2 else p.y
            if abs(p.x) > fr.x_shoulder - 0.03 and p.z > fr.z_arm_min and abs(p.x) < fr.x_wrist + 0.01:
                dz, dy = p.z - az, p.y - ay
                if math.hypot(dz, dy) < 0.15:
                    ramp = _smooth(fr.x_shoulder - 0.03, fr.x_shoulder + 0.05, abs(p.x)) * (1.0 - _smooth(fr.x_wrist - 0.06, fr.x_wrist + 0.01, abs(p.x)))
                    f = 1.0 + (ab - 1.0) * ramp
                    p.z = az + dz * f
                    p.y = ay + dy * f
        notes["bulk"] = bk
    # ---- swellings: goitre, jaw, a lump on the shoulder (a gaussian push along the normal)
    sw = d.get("swellings") or []
    if sw:
        bm.normal_update()
        shifts: dict = {}
        for v in bm.verts:
            tot = Vector()
            for s in sw:
                c = Vector((float(s["centre"][0]), float(s["centre"][1]), zn + float(s["centre"][2])))
                r = float(s["radius"])
                dist = (v.co - c).length
                if dist < 2.4 * r:
                    tot += v.normal * float(s["push"]) * math.exp(-(dist * dist) / (2.0 * r * r))
            if tot.length > 1e-6:
                shifts[v.index] = tot
        for v in bm.verts:
            if v.index in shifts:
                v.co += shifts[v.index]
        notes["swellings"] = len(sw)
    # ---- thin or thicken the legs about their centre line; brows and cheeks
    ls = float(d.get("leg_scale", 1.0))
    if ls != 1.0:
        for v in bm.verts:
            p = v.co
            if p.z < fr.z_hip + 0.02 and p.z > fr.z_ankle - 0.02:
                cx = 0.108 if p.x > 0.0 else -0.108
                f = 1.0 - (1.0 - ls) * _smooth(fr.z_hip + 0.02, fr.z_hip - 0.12, p.z) * (1.0 - _smooth(fr.z_ankle + 0.06, fr.z_ankle - 0.02, p.z))
                p.x = cx + (p.x - cx) * f
                p.y = 0.0 + (p.y - 0.02) * f + 0.02
        notes["leg_scale"] = ls
    bm.normal_update()
    return notes


def dress_head_mask(bm: bmesh.types.BMesh, fr, rec: dict, dm: dict) -> None:
    """Scarf over nose and mouth: colour key 'scarf', thickened with folds, and a wrap at the neck."""
    mk = rec.get("mask")
    if not mk:
        return
    import numpy as np
    col = {k: gk_hex(v) for k, v in rec["colours"].items()}
    cl = bm.verts.layers.float_color["Col"]
    wl = bm.verts.layers.float["wear"]
    seed = float(rec.get("seed", 1))
    off = float(mk.get("offset_m", 0.016))
    zone = [v for v in bm.verts if v.co.z > fr.z_neck + 0.01 and bool(mask_zone(v.co.x, v.co.y, (v.co.z - fr.z_neck) / dm["head_h"], mk))]
    for _ in range(int(mk.get("smooth", 4))):                 # cloth hides the nose and the lips: flatten the features first
        bmesh.ops.smooth_vert(bm, verts=zone, factor=0.5, use_axis_x=True, use_axis_y=True, use_axis_z=False)
    bm.normal_update()
    for v in bm.verts:
        p = v.co
        if p.z < fr.z_neck - 0.04:
            continue
        u = (p.z - fr.z_neck) / dm["head_h"]
        inside = bool(mask_zone(p.x, p.y, u, mk))
        wrap = p.z < fr.z_neck + 0.03 and abs(p.x) < 0.10
        if inside or wrap:
            v[cl] = col["scarf"]
            v[wl] = 0.35
            fold = 0.006 * gk.n3(p, seed + 5.0, 26.0, 9.0, 26.0)
            hn = Vector((v.normal.x, v.normal.y, 0.0))        # horizontal only: the jaw must not sag across the neck plane
            if hn.length > 1e-6:
                v.co = p + hn.normalized() * (off + fold + (0.01 if wrap else 0.0))
    bm.normal_update()


def gk_hex(c: str) -> tuple:
    import forge_common as fc
    r, g, b = fc._hex(c)
    return (fc._srgb_to_linear(r), fc._srgb_to_linear(g), fc._srgb_to_linear(b), 1.0)


# ------------------------------------------------------------------------------------------------ extras

def _tube(kit: gk.Kit, path: list[Vector], radii: list[float], seg: int, colour: tuple, wear: float, ring_n: int = 6, lane: str = "belt",
          up: Vector = Vector((0, 0, 1))) -> None:
    """A tapered tube along a path, tip first. Rings are circles perpendicular to the path (a stable frame from `up`)."""
    rings: list[list[Vector]] = []
    for i, c in enumerate(path):
        a = path[min(i + 1, len(path) - 1)] - path[max(i - 1, 0)]
        t = a.normalized()
        ref = up if abs(t.dot(up)) < 0.95 else Vector((1, 0, 0))
        s = t.cross(ref).normalized()
        n = t.cross(s).normalized()
        ring = []
        for k in range(ring_n):
            th = 2.0 * math.pi * k / ring_n
            ring.append(c + (s * math.cos(th) + n * math.sin(th)) * radii[i])
        rings.append(ring)
    faces = kit.loft(rings, seg, colour, wear, lane, weights=None)
    bmesh.ops.recalc_face_normals(kit.bm, faces=[f for f in faces if f.is_valid])


def _curve(base: Vector, dirs: list[Vector], step: float) -> list[Vector]:
    pts = [base.copy()]
    for d in dirs:
        pts.append(pts[-1] + d.normalized() * step)
    return pts


def add_horns(kit: gk.Kit, fr, rec: dict, dm: dict) -> int:
    hn = rec.get("horns")
    if not hn:
        return 0
    col = gk_hex(rec["colours"].get("horn", "#2A2420"))
    length = float(hn.get("length", 0.22))
    r0 = float(hn.get("base_r", 0.022))
    out_m = float(hn.get("out_m", 0.07))
    back_m = float(hn.get("back_m", 0.04))
    curl = float(hn.get("curl_m", 0.10))
    z0 = fr.z_neck + 0.80 * dm["head_h"]
    cx, cy, ax, ay = kit.section(z0, band=0.014, xmax=0.2)
    before = kit.extra_tris
    for side in (1.0, -1.0):
        base = Vector((cx + side * ax * 0.80, cy - 0.005, z0))
        n = 7
        pts = []
        for i in range(n):
            t = i / (n - 1)
            pts.append(Vector((base.x + side * out_m * math.sin(t * 1.4) - side * curl * 0.35 * t ** 3.0,
                               base.y + back_m * math.sin(t * 1.6) - curl * 0.5 * t ** 3.0,      # sweeps back, then forward at the tip
                               base.z + length * t)))
        pts.reverse()                                       # tip first
        radii = [0.0022 + (r0 - 0.0022) * (i / (n - 1)) ** 1.15 for i in range(n)]
        _tube(kit, pts, radii, 1, col, 0.3, ring_n=6)
    return kit.extra_tris - before


def add_claws(kit: gk.Kit, fr, rec: dict, dm: dict) -> int:
    cw = rec.get("claws")
    if not cw:
        return 0
    col = gk_hex(rec["colours"].get("claw", "#1C1815"))
    length = float(cw.get("length", 0.05))
    r0 = float(cw.get("base_r", 0.0065))
    per = int(cw.get("per_hand", 4))
    before = kit.extra_tris
    for side, seg in ((1.0, 5), (-1.0, 8)):
        hand = [v.co.copy() for v in kit.body_verts if v.co.x * side > fr.x_wrist and kit.fr.seg(v.co) == seg]
        if not hand:
            continue
        xmax = max(p.x * side for p in hand)
        tip = [p for p in hand if p.x * side > xmax - 0.030]
        ys = sorted(p.y for p in tip)
        zs = sorted(p.z for p in tip)
        yc = 0.5 * (ys[0] + ys[-1])
        zc = 0.5 * (zs[0] + zs[-1])
        span = max(0.02, (zs[-1] - zs[0]))
        for k in range(per):
            f = (k + 0.5) / per - 0.5
            base = Vector((side * (xmax - 0.004), yc + 0.002 * f, zc + f * span * 0.95))
            dirs = [Vector((side * 1.0, 0.0, -0.10)), Vector((side * 1.0, 0.0, -0.35)), Vector((side * 0.8, 0.0, -0.75)), Vector((side * 0.5, 0.0, -1.0))]
            pts = _curve(base, dirs, length / 4.0)
            pts.reverse()
            radii = [0.0012] + [r0 * s for s in (0.30, 0.55, 0.80, 1.0)]
            radii = radii[:len(pts)]
            _tube(kit, pts, radii, seg, col, 0.3, ring_n=5, up=Vector((0, 1, 0)))
    return kit.extra_tris - before


def add_eyes(kit: gk.Kit, fr, rec: dict, dm: dict) -> int:
    ey = rec.get("eyes")
    if not ey:
        return 0
    bm = kit.bm
    size = float(ey.get("size_m", 0.014))
    gap = float(ey.get("gap_m", 0.034))
    slit = float(ey.get("slit", 0.55))
    recess = float(ey.get("recess_m", -0.004))
    eye_z = fr.z_neck + float(ey.get("u", 0.575)) * dm["head_h"]
    before = kit.extra_tris
    from mathutils.bvhtree import BVHTree
    bvh = BVHTree.FromBMesh(bm)
    for side in (1.0, -1.0):
        hit = bvh.ray_cast(Vector((side * gap, -1.0, eye_z)), Vector((0.0, 1.0, 0.0)), 2.0)    # the face surface in front of the eye
        y_face = hit[0].y if hit[0] is not None else -0.085
        ctr = Vector((side * gap, y_face + recess, eye_z))   # recess < 0: the eye stands proud of the face
        res = bmesh.ops.create_icosphere(bm, subdivisions=1, radius=size)
        verts = res["verts"]
        for v in verts:
            v.co = Vector((v.co.x * 1.0, v.co.y * 0.45, v.co.z * slit)) + ctr
        for v in verts:
            v[kit.col] = EYE_SENTINEL
            v[kit.wear] = 0.0
            kit.copy_weights(v)
        faces = {f for v in verts for f in v.link_faces}
        for f in faces:
            f[kit.force] = 2                              # segment 1 (head)
            f.smooth = True
            for lo in f.loops:
                lo[kit.uv0].uv = (gk.LANES["head"][0] + 0.01, gk.STRIP_V0 + 0.01)
        kit.extra_tris += len(faces)
    return kit.extra_tris - before


def add_strips(kit: gk.Kit, fr, rec: dict, dm: dict, block: str) -> int:
    """Hanging ragged strips. 'tatters' (shade): from the shoulders and hem down, from the forearms outwards. 'rags': a few at the belt."""
    tb = rec.get(block)
    if not tb:
        return 0
    seed = float(tb.get("seed", rec.get("seed", 1)))
    col_key = tb.get("colour", "tatter")
    colour = gk_hex(rec["colours"].get(col_key, rec["colours"]["tunic"]))
    n_strips = int(tb.get("count", 12))
    length = float(tb.get("length_m", 0.45))
    width = float(tb.get("width_m", 0.05))
    before = kit.extra_tris
    belt = float(rec["tunic"]["belt_z"])
    for i in range(n_strips):
        h1 = math.modf(abs(math.sin(i * 12.9898 + seed * 78.233)) * 43758.5453)[0]
        h2 = math.modf(abs(math.sin(i * 39.346 + seed * 11.135)) * 24634.6345)[0]
        h3 = math.modf(abs(math.sin(i * 7.223 + seed * 3.7)) * 9421.1)[0]
        kind = tb.get("kinds", ["hem"])[i % len(tb.get("kinds", ["hem"]))]
        seg = 2
        side = 1.0
        L = length * (0.55 + 0.9 * h2)
        w = width * (0.6 + 0.9 * h3)
        if kind == "arm":
            side = 1.0 if i % 2 == 0 else -1.0
            seg = 4 if side > 0 else 7
            xa = fr.x_elbow + (fr.x_wrist - fr.x_elbow) * (0.1 + 0.6 * h1)
            base = Vector((side * xa, fr.arm_axis[1] + 0.02 * (h3 - 0.5), fr.arm_axis[0] - 0.02))
            path = [base + Vector((side * L * t, 0.03 * math.sin(t * 5 + h1 * 6) * t, -0.10 * t * t - 0.02 * math.sin(t * 4 + h3 * 6))) for t in [k / 5 for k in range(6)]]
            edge = Vector((0.0, 1.0, 0.0)) * w
        elif kind == "shoulder":
            side = 1.0 if i % 2 == 0 else -1.0
            seg = 0
            base = Vector((side * (0.10 + 0.07 * h1), 0.05 * (h3 - 0.5) * 2.0, fr.z_neck - 0.04))
            path = [base + Vector((side * 0.05 * t, 0.04 * math.sin(t * 4 + h2 * 6), -L * t)) for t in [k / 5 for k in range(6)]]
            edge = Vector((1.0, 0.0, 0.0)) * w
        else:                                               # hem and belt
            th = 2.0 * math.pi * (i + 0.5 * h1) / max(1, n_strips)
            z0 = belt - 0.02 if block == "rags" else belt - 0.28 - 0.06 * h3
            cx, cy, ax, ay = kit.section(min(z0, belt), band=0.02)
            ax, ay = max(ax, 0.15) * 1.10 + 0.03, max(ay, 0.10) * 1.10 + 0.03
            base = Vector((cx + ax * math.cos(th), cy + ay * math.sin(th), z0))
            outward = Vector((math.cos(th), math.sin(th), 0.0))
            path = [base + outward * (0.05 * t * (0.5 + h1)) + Vector((0, 0, -L * t)) + Vector((0.025 * math.sin(t * 5 + h2 * 6) * math.sin(th + 1.57), 0.025 * math.sin(t * 5 + h2 * 6) * math.cos(th + 1.57), 0)) for t in [k / 5 for k in range(6)]]
            edge = Vector((-math.sin(th), math.cos(th), 0.0)) * w
        rings = []
        for k, c in enumerate(path):
            taper = 1.0 - 0.75 * (k / (len(path) - 1)) ** 1.5       # ragged: the strip narrows to a point
            jag = 0.6 + 0.8 * math.modf(abs(math.sin((k + 1) * 17.13 + i * 5.1)) * 1731.7)[0]
            rings.append([c - edge * taper * 0.5 * jag, c + edge * taper * 0.5 * (2.0 - jag)])
        wcol = (lambda k_, i_: colour)
        kit.loft(rings, seg, wcol, lambda k_, i_: 0.55 + 0.35 * (k_ / 5), "skirt", wrap=False, weights=None, double=True)
    return kit.extra_tris - before
