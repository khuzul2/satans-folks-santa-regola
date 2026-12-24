"""Faces of the forged humans: where the modelled features are, one deformity each ("freak show", never random), real eyeballs with lids.

Recipe keys (content_src/characters/<id>.json):
  freak  {tall, long, narrow, gap_m, drop_m:[l, r], jaw:[dx, out, drop], nose:[dx, out, drop, wide], brow_m, cheek_m, skull_dx}
         tall / long / narrow are factors about the eyes (1 = the library head); the rest are metres, left = +X
  gaze   {r:[l, r], out, lid:[l, r], low, iris:"#hex", iris_k, blind:"l"|"r"|"lr", look:[x, z]}
         r = eyeball radius, out = share of the radius that stands proud, lid = degrees above the middle where the upper lid ends (0 = half shut)
Landmarks are measured by rays on the bare head: fractions of the head height moved with hoods, stoops and body scale and doubled the features.
"""
from __future__ import annotations

import math

import bmesh
from mathutils import Vector
from mathutils.bvhtree import BVHTree

EYE_X = 0.034
HEAD_H = 0.2516                      # bare head of the library body, neck cut to crown
FWD = Vector((0.0, 1.0, 0.0))


def sm(a: float, b: float, x: float) -> float:
    t = min(1.0, max(0.0, (x - a) / (b - a)))
    return t * t * (3.0 - 2.0 * t)


def ga(d: float, s: float) -> float:
    return math.exp(-(d * d) / (2.0 * s * s))


def _jump(tree: BVHTree, x: float, z0: float, z1: float, k: float) -> float | None:
    """Height where the surface steps forward most when going up: the overhang of a lid, or the nose base."""
    best, at, last = 0.0035 * k, None, None
    n = max(1, int((z1 - z0) / (0.001 * k)))
    for i in range(n + 1):
        z = z0 + (z1 - z0) * i / n
        hit = tree.ray_cast(Vector((x, -2.0, z)), FWD, 4.0)
        y = hit[0].y if hit[0] is not None else None
        if y is not None and last is not None and last - y > best:
            best, at = last - y, z
        last = y
    return at


def landmarks(tree: BVHTree, head_z: float, k: float = 1.0) -> dict:
    eyes = [e for e in (_jump(tree, sx * EYE_X * k, head_z + 0.055 * k, head_z + 0.135 * k, k) for sx in (-1.0, 1.0)) if e is not None]
    eye = sum(eyes) / len(eyes) if eyes else head_z + 0.105 * k
    nose = _jump(tree, 0.0, eye - 0.060 * k, eye - 0.030 * k, k)       # not lower: the upper lip steps out further than a small nose
    return {"eye_z": eye, "nose_z": nose if nose is not None else eye - 0.050 * k, "measured": [bool(eyes), nose is not None]}


def freak(bm: bmesh.types.BMesh, fr, rec: dict, dm: dict, head_z: float) -> dict:
    """Measures the face, deforms it, and stores eye centres and landmarks in dm['face'] (all at body scale 1)."""
    f = rec.get("freak") or {}
    hs = float((rec.get("shape") or {}).get("head_scale", 1.0))
    lm = landmarks(BVHTree.FromBMesh(bm), head_z, hs)
    e, n = lm["eye_z"], lm["nose_z"]
    zn = fr.z_neck
    heads = [v for v in bm.verts if v.co.z > zn]
    cy = sum(v.co.y for v in heads) / max(1, len(heads))
    tall, long_, nar = float(f.get("tall", 1.0)), float(f.get("long", 1.0)), float(f.get("narrow", 1.0))
    gap, drop = float(f.get("gap_m", 0.0)), f.get("drop_m", [0.0, 0.0])
    jaw, nose = f.get("jaw", [0, 0, 0]), f.get("nose", [0, 0, 0, 0])
    brow, cheek, skull = float(f.get("brow_m", 0.0)), float(f.get("cheek_m", 0.0)), float(f.get("skull_dx", 0.0))
    tip_y = min((v.co.y for v in heads if abs(v.co.z - n) < 0.03 and abs(v.co.x) < 0.02), default=cy - 0.11)

    def move(p: Vector) -> Vector:
        w = sm(zn + 0.004, zn + 0.045, p.z)
        front = sm(cy + 0.02, cy - 0.05, p.y)
        dz, side = p.z - e, (1.0 if p.x > 0 else -1.0)
        q = p.copy()
        q.x *= 1.0 + (nar - 1.0) * w
        q.z += w * dz * ((tall - 1.0) if dz > 0 else (long_ - 1.0) * front)
        at_eye = ga(dz, 0.020) * front * w
        q.x += side * gap * at_eye * sm(0.004, 0.026, abs(p.x))
        q.z -= float(drop[0] if side > 0 else drop[1]) * ga(dz, 0.024) * front * w * sm(0.004, 0.022, abs(p.x))
        j = sm(n + 0.004, n - 0.050, p.z) * front * sm(zn - 0.002, zn + 0.02, p.z)
        q += Vector((jaw[0], -jaw[1], -jaw[2])) * j
        m = ga(p.z - (n + 0.010), 0.017) * ga(p.x, 0.016) * sm(tip_y + 0.045, tip_y + 0.012, p.y)
        q += Vector((nose[0], -nose[1], -nose[2])) * m
        q.x += p.x * float(nose[3]) * m
        q.y -= brow * ga(dz - 0.018, 0.011) * front * w * sm(0.070, 0.045, abs(p.x))
        c = ga(p.z - (n + 0.002), 0.020) * ga(abs(p.x) - 0.052, 0.018) * front
        q.y += cheek * c
        q.x -= side * cheek * 0.6 * c
        q.x += skull * sm(e + 0.02, e + 0.10, p.z)
        q.z = max(q.z, min(p.z, zn + 0.006))                           # nothing sinks through the plane the forge cuts the neck on
        return q

    if f:
        for v in heads:
            v.co = move(v.co)
        bm.normal_update()
    tree = BVHTree.FromBMesh(bm)
    eyes = []
    for side in (1.0, -1.0):                          # left, right
        p = Vector((side * EYE_X * hs, cy - 0.085 * hs, e - 0.004 * hs))
        q = move(p)
        hit = tree.ray_cast(Vector((q.x, -2.0, q.z)), FWD, 4.0)
        eyes.append(Vector((q.x, hit[0].y if hit[0] is not None else -0.085, q.z)))
    nz = move(Vector((0.0, tip_y, n)))
    dm["face"] = {"eye_z": 0.5 * (eyes[0].z + eyes[1].z), "nose_z": nz.z, "nose_x": nz.x, "eyes": eyes, "cy": cy, "k": hs, "jaw": list(jaw), "tree": tree}
    return {"face": {"eye_z": round(dm["face"]["eye_z"], 4), "nose_z": round(nz.z, 4), "measured": lm["measured"]}}


def report(rec: dict, dm: dict) -> dict:
    fc_ = dm["face"]
    out = {"eye_z": round(fc_["eye_z"], 4), "nose_z": round(fc_["nose_z"], 4), "nose_x": round(fc_["nose_x"], 4), "jaw_dx": round(float(fc_["jaw"][0]), 4),
           "eyes": [[round(c, 4) for c in p] for p in fc_["eyes"]]}
    if "balls" in fc_:
        out["balls"] = [[round(c, 4) for c in p] + [round(r, 4)] for p, r in fc_["balls"]]
    return out


def eyeballs(P, rec: dict, dm: dict) -> None:
    """Two eyeballs (front halves) and their lids, each on its own atlas rectangle; the bake paints them from the 3D position."""
    g = rec.get("gaze")
    if not g:
        return
    kit = P.kit
    fc_ = dm["face"]
    fc_["balls"] = []
    skin = P.colour("skin")
    rect = P.pack.take("m", "#eyes")                                       # one rectangle for both eyes: ball, upper lid, lower lid in a row each
    for i, side in enumerate((1.0, -1.0)):
        r = float(g.get("r", [0.0125, 0.0125])[i])
        s = fc_["eyes"][i]
        c = Vector((s.x, s.y + r * (1.0 - float(g.get("out", 0.55))), s.z))
        fc_["balls"].append((c, r))
        lid, low = math.radians(float(g.get("lid", [28, 28])[i])), math.radians(float(g.get("low", -34)))

        def patch(rad: float, els: list[float], az: float, n: int, col: tuple, cell: tuple) -> None:
            """One curved panel; cell = (u0, u1) of the eye's row in the shared rectangle."""
            before = set(P.bm.faces)
            rings = [[c + Vector((rad * math.cos(el) * math.sin(a), -rad * math.cos(el) * math.cos(a), rad * math.sin(el)))
                      for a in [-az + 2 * az * k / (n - 1) for k in range(n)]] for el in els]
            kit.loft(rings, 1, col, 0.0, "panel", weights=None, wrap=False)
            new = [q for q in P.bm.faces if q not in before]
            for v in {v for q in new for v in q.verts}:
                kit.set_weights(v, {"Head": 1.0})
            z0, z1 = rad * math.sin(min(els)), rad * math.sin(max(els))
            for q in new:
                for lo in q.loops:
                    d = lo.vert.co - c
                    u = 0.04 + 0.92 * (math.atan2(d.x, -d.y) + az) / (2 * az)
                    v = 0.04 + 0.92 * (d.z - z0) / (z1 - z0)
                    lo[kit.uv0].uv = (rect[0] + rect[2] * (cell[0] + (cell[1] - cell[0]) * u), rect[1] + rect[3] * 0.5 * (i + v))

        patch(r, [math.radians(a) for a in (58, 30, 8, -14, -36, -58)], math.radians(74), 7, (0.40, 0.38, 0.33, 1.0), (0.0, 0.56))
        patch(r * 1.12, [math.radians(82), (math.radians(82) + lid) / 2, lid], math.radians(84), 7, skin, (0.56, 0.78))
        patch(r * 1.10, [low, (low - math.radians(78)) / 2, math.radians(-78)], math.radians(82), 6, skin, (0.78, 1.0))


# ------------------------------------------------------------------------------------------------ cloth fitted to the face

def _surface(dm: dict, x: float, z: float, default: float) -> float:
    hit = dm["face"]["tree"].ray_cast(Vector((x, -2.0, z)), FWD, 4.0)
    return hit[0].y if hit[0] is not None else default


def scarf(P, it: dict, col: tuple, zn: float) -> None:
    """A cloth tied over nose and mouth: stands off the face, sags in folds and ends in a point on the chest."""
    f = P.dm["face"]
    cy, top = f["cy"], f["nose_z"] + float(it.get("rise_m", 0.024))
    ragged = bool(it.get("ragged", False))                                # VIS-29: deep dark folds and a torn lower edge
    n = 19 if ragged else 13
    rows = [top, f["nose_z"] + 0.004, f["nose_z"] - 0.026, f["nose_z"] - 0.056, zn - 0.02, zn - 0.075]
    rings = []
    for k, z in enumerate(rows):
        ring = []
        for i in range(n):
            u = -1.0 + 2.0 * i / (n - 1)
            th = u * math.radians(100)
            (rx, ry) = [(0.086, 0.104), (0.087, 0.106), (0.083, 0.106), (0.074, 0.100), (0.078, 0.098), (0.098, 0.112)][k]
            x, y = rx * math.sin(th), cy + 0.004 - ry * math.cos(th)
            if abs(u) < 0.62 and k < 4:                                    # over the nose and cheeks: the cloth lies on the highest points
                y = min(y, min(_surface(P.dm, x + d, z + e, y) for d in (-0.008, 0.0, 0.008) for e in (-0.010, 0.0, 0.010)) - 0.006)
            zz = z + 0.010 * u * u * (1 if k < 2 else 0) + (0.0045 * math.sin(9.0 * u + P.seed + 1.7 * k) if k else 0.0)
            y -= (0.014 if ragged and k >= 3 else 0.0065) * math.sin(8.0 * u + 1.3 * k + P.seed) * min(1.0, k / 3.0)
            if k == 5:
                zz += 0.060 * abs(u)
                y -= 0.020 * (1.0 - abs(u))
                if ragged:
                    zz += (0.020 if i % 2 else -0.016) * (1.0 + 0.5 * math.sin(2.3 * i + P.seed))
            ring.append(Vector((x, y, zz)))
        rings.append(ring)
    P.kit.loft(rings, 1, col, lambda k, i: 0.15 + 0.35 * (k in (0, 5)), "panel", weights=None, wrap=False, double=True)


def cover(tree: BVHTree, rings: list, off: float, where) -> None:
    """Moves the corners of a loft until no place inside its panels lies in the body: nothing shows through between two rings. where(k, i) names the panels."""
    n = len(rings[0])
    start = [[p.copy() for p in r] for r in rings]
    for _ in range(12):
        push = {}
        for k in range(len(rings) - 1):
            for i in range(n):
                if not where(k, i):
                    continue
                c = [(k, i), (k, (i + 1) % n), (k + 1, i), (k + 1, (i + 1) % n)]
                for s in (0.0, 0.25, 0.5, 0.75, 1.0):
                    for t in (0.0, 0.25, 0.5, 0.75, 1.0):
                        w = [(1 - s) * (1 - t), (1 - s) * t, s * (1 - t), s * t]
                        p = sum((rings[a][b] * u for (a, b), u in zip(c, w)), Vector())
                        loc, nrm, _i, dist = tree.find_nearest(p)
                        if loc is None or dist > 0.05:
                            continue
                        short = off - (p - loc).dot(nrm)
                        if short > 0.0:
                            for q, u in zip(c, w):
                                if u > 0.2 and short * u > push.get(q, (0.0, None))[0]:
                                    push[q] = (short * u, nrm.copy())
        if not push:
            return
        for (a, b), (d, nrm) in push.items():
            p = rings[a][b] + nrm * d - start[a][b]
            rings[a][b] = start[a][b] + p * min(1.0, 0.030 / max(p.length, 1e-6))


def close_crown(kit, first: list, rise: float, wrap: bool = True) -> None:
    """A fan over the open top ring of a loft; first = the faces between its first two rings, in order."""
    edge = [q.verts[0] for q in first] + ([] if wrap else [first[-1].verts[3]])
    top = kit.bm.verts.new(sum((v.co for v in edge), Vector()) / len(edge) + Vector((0.0, 0.0, rise)))
    top[kit.col], top[kit.wear] = edge[0][kit.col], edge[0][kit.wear]
    kit.copy_weights(top)
    for i in range(len(edge)):
        q = first[min(i, len(first) - 1)]
        tri = kit.bm.faces.new((edge[i], edge[(i + 1) % len(edge)], top))
        tri[kit.force], tri.smooth = q[kit.force], True
        a, b = q.loops[0][kit.uv0].uv.copy(), q.loops[3][kit.uv0].uv.copy()
        for lo, uv in zip(tri.loops, (a, b, (a + b) / 2)):
            lo[kit.uv0].uv = uv
        kit.extra_tris += 1


def eyehood(P, it: dict, col: tuple, zn: float, head_top: float) -> None:
    """A round, close hood over the whole head with two cut eye holes, tied at the neck and lying on the shoulders."""
    kit, f = P.kit, P.dm["face"]
    cy = f["cy"]
    ez = [p.z for p in f["eyes"]]
    ex = [abs(p.x) for p in f["eyes"]]
    x_in, x_out = min(ex) - 0.019, max(ex) + 0.021
    e = sum(ez) / 2
    a_in, a_out = math.asin(x_in / 0.100), math.asin(min(0.95, x_out / 0.100))
    front = [-math.radians(84), -a_out, -(a_in + a_out) / 2, -a_in, 0.0, a_in, (a_in + a_out) / 2, a_out, math.radians(84)]
    back = [math.radians(84 + 192 * k / 6) for k in range(1, 6)]
    ang = front + back
    zs = [head_top + 0.022, head_top + 0.004, e + 0.058, e + 0.013, e - 0.015, f["nose_z"] - 0.012, f["nose_z"] - 0.052, zn + 0.004, zn - 0.055, zn - float(it.get("fall_m", 0.13))]
    rad = [(0.022, 0.026), (0.074, 0.088), (0.099, 0.118), (0.099, 0.108), (0.099, 0.106), (0.097, 0.110), (0.090, 0.110), (0.076, 0.086), (0.155, 0.112), (0.235, 0.150)]
    rings = []
    for k, z in enumerate(zs):
        cyk = cy if k < 8 else 0.0
        ring = []
        for i, a in enumerate(ang):
            x, y = rad[k][0] * math.sin(a), cyk - rad[k][1] * math.cos(a)
            if 2 <= k <= 6 and abs(a) < 1.4:
                skin = _surface(P.dm, x, z, y) - 0.005
                y = min(0.5 * (y + skin), skin) if k in (3, 4) and 1 <= i <= 7 else min(y, skin)      # round the holes the cloth lies nearer the face: no empty hole from the side
            elif k >= 2:                                            # ears, the back of the skull, the nape and the shoulders stay under the cloth
                if k <= 7:
                    out = Vector((math.sin(a), -math.cos(a), 0.0))
                    hit = f["tree"].ray_cast(Vector((0.0, cy, z)) + out * 0.3, -out, 0.3)
                    if hit[0] is not None:
                        r = max(math.hypot(x, y - cy), math.hypot(hit[0].x, hit[0].y - cy) + 0.012)
                        x, y = r * out.x, cy + r * out.y
                if k <= 8 and abs(a) > 1.5:
                    hit = f["tree"].ray_cast(Vector((x, 2.0, z)), -FWD, 4.0)
                    if hit[0] is not None:
                        y = max(y, hit[0].y + 0.020)
                if k >= 8 and abs(x) > 0.06:
                    hit = f["tree"].ray_cast(Vector((x, y, zn + 0.01)), Vector((0.0, 0.0, -1.0)), 0.3)
                    if hit[0] is not None:
                        z = max(z, hit[0].z + 0.014)
            fold = 0.006 * math.sin(3.7 * a + P.seed + 0.9 * k) * (k / 9.0)
            rag = 0.022 * math.sin(5.3 * i + P.seed) if k == 9 else 0.0
            almond = {3: 0.009, 4: -0.008}.get(k, 0.0) if i in (2, 6) else 0.0
            wonky = 0.004 * math.sin(4.1 * i + P.seed) if k in (3, 4) else 0.0
            ring.append(Vector((x * (1 + fold * 4), y - fold, z + rag + almond + wonky)))
        rings.append(ring)
    cover(f["tree"], rings, 0.004, lambda k, i: k >= 6 and (k >= 7 or 8 <= i < len(ang)))
    before = set(kit.bm.faces)
    faces = kit.loft(rings, 1, col, lambda k, i: 0.6 if k in (3, 4) and i in (1, 2, 3, 5, 6, 7) else (0.5 if k == 9 else 0.18), "panel", weights=None, wrap=True, double=True)
    close_crown(kit, faces[:len(ang)], 0.004)
    lo, hi = zs[4], zs[3]
    cut = [q for q in kit.bm.faces if q not in before]
    holes = []
    for q in cut:
        c = q.calc_center_median()
        if lo < c.z < hi and c.y < cy - 0.05 and x_in < abs(c.x) < x_out and all(lo - 0.02 < v.co.z < hi + 0.02 for v in q.verts):
            holes.append(q)
    kit.extra_tris -= 2 * len(holes)
    bmesh.ops.delete(kit.bm, geom=holes, context="FACES_ONLY")


def jaw_tie(P, it: dict, col: tuple, zn: float, head_top: float) -> None:
    """Grave linen: a cap wound over the skull and the band that ties a dead man's jaw shut, under the chin and up past the ears."""
    kit, f = P.kit, P.dm["face"]
    cy, e = f["cy"], f["eye_z"]
    n = 14
    rings = []
    for k, (z, r) in enumerate([(head_top + 0.012, 0.25), (head_top - 0.012, 0.78), (e + 0.066, 1.0), (e + 0.036, 1.02)]):
        ring = []
        for i in range(n):
            a = 2 * math.pi * i / n
            j = 0.004 * math.sin(3.1 * i + P.seed + k)
            y = cy + (0.112 * r + j) * math.sin(a)
            x = (0.088 * r + j) * math.cos(a)
            if k >= 2 and math.sin(a) < -0.3:
                y = min(y, _surface(P.dm, x, z, y) - 0.006)
            ring.append(Vector((x, y, z + (0.012 * math.sin(a + 0.8) if k >= 2 else 0.0) - (0.02 * max(0.0, math.sin(a)) if k == 3 else 0.0))))
        rings.append(ring)
    kit.loft(rings, 1, col, lambda k, i: 0.2 + 0.15 * k, "panel", weights=None, wrap=True)
    chin = min(v.co.z for v in P.bm.verts if v.co.z > zn + 0.004 and v.co.y < cy - 0.06)
    zc, half = 0.5 * (head_top + chin) - 0.002, 0.5 * (head_top - chin) + 0.004
    rows = []
    for w in (-0.020, 0.020):
        row = []
        for i in range(16):
            a = 2 * math.pi * i / 16
            low = max(0.0, -math.cos(a))
            wx = 0.080 * math.sin(a)
            row.append(Vector((wx, cy - 0.028 - 0.022 * low + w * (1 + 0.15 * math.sin(5 * a)), zc + half * math.cos(a))))
        rows.append(row)
    kit.loft(rows, 1, col, 0.4, "panel", weights=None, wrap=True, flip=True)


def collar(P, it: dict, col: tuple, zn: float) -> None:
    """A rolled, frayed neckline that lies on the shoulders, so a shirt ends in cloth and not in a flat cut round the throat."""
    kit = P.kit
    n = 14
    cx, cy, ax, ay = kit.section(zn - 0.004, band=0.014, xmax=0.12)
    ax, ay = min(ax, 0.075), min(ay, 0.085)
    tree = BVHTree.FromBMesh(kit.bm)
    wide = float(it.get("wide_m", 0.050))
    rings = []
    for k, (grow, lift) in enumerate([(0.006, 0.006), (0.016, 0.014), (0.030, 0.010), (wide, 0.004)]):
        ring = []
        for i in range(n):
            a = 2 * math.pi * i / n
            r = grow + 0.004 * math.sin(4.3 * i + P.seed + k) + (0.018 * math.sin(7.9 * i + P.seed) if k == 3 else 0.0)
            x, y = cx + (ax + r) * math.cos(a), cy + (ay + r * (1.3 if math.sin(a) < 0 else 1.0)) * math.sin(a)
            if abs(math.sin(a)) > 0.5:                                     # chest and nape: lie on the cloth at a set height
                z = zn - (-0.002, 0.004, 0.022, 0.022 + 0.7 * r)[k]
                d = Vector((math.cos(a) * 0.35, math.sin(a), 0.0)).normalized()
                o = Vector((x, cy, z)) + d * 0.6
                hit = tree.ray_cast(o, -d, 0.8)
                q = hit[0] if hit[0] is not None else Vector((x, y, z))
                if (q - Vector((x, cy, z))).length > ay + 0.13:            # a hump or a growth is in the way
                    q = Vector((x, y, z))
                ring.append(q + d * lift)
            else:
                hit = tree.ray_cast(Vector((x, y, zn + 0.002)), Vector((0.0, 0.0, -1.0)), 0.10)
                ground = hit[0].z if hit[0] is not None else zn - 0.02 * k
                ring.append(Vector((x, y, ground + lift)))
        if k >= 1:                                                         # no hard folds where the shoulder part meets the chest part
            ring = [ring[i - 1] * 0.25 + ring[i] * 0.5 + ring[(i + 1) % n] * 0.25 + Vector((0.0, 0.0, 0.003)) for i in range(n)]
        rings.append(ring)
    kit.loft(rings, 1, col, lambda k, i: 0.2 + 0.2 * k, "panel", weights=None, wrap=True)
    if it.get("lining", False):                                            # seen from inside on a cut-off head: no hole in the cloth
        kit.loft(rings, 1, tuple(c * 0.6 for c in col[:3]) + (1.0,), 0.3, "panel", weights=None, wrap=True, flip=True)


def stitched_mouth(P, it: dict, col: tuple) -> None:
    """A crooked grin sewn into sackcloth: one long cord and the cross stitches that hold it."""
    f = P.dm["face"]
    tree = BVHTree.FromBMesh(P.kit.bm)
    z0 = f["nose_z"] - 0.024

    def at(x: float, z: float) -> Vector:
        hit = tree.ray_cast(Vector((x, -2.0, z)), FWD, 4.0)
        return Vector((x, (hit[0].y if hit[0] is not None else f["cy"] - 0.1) - 0.002, z))

    line = [(-0.052, 0.020), (-0.030, 0.004), (0.0, -0.002), (0.030, 0.000), (0.056, 0.014)]
    P.tube([at(x, z0 + z) for x, z in line], [0.0028] * 5, col, 0.4, 4, seg=1, bone="Head")
    for i, x in enumerate((-0.044, -0.026, -0.008, 0.011, 0.029, 0.047)):
        zc = z0 + 0.004 + 6.0 * (x - 0.004) ** 2
        t = 0.004 * math.sin(5.0 * i + P.seed)
        P.tube([at(x - t, zc + 0.011), at(x + t, zc - 0.011)], [0.0022, 0.0022], col, 0.4, 3, seg=1, bone="Head")
