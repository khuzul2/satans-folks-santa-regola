"""Hair, beards, coifs and hoods for the forged people (MOOD-11): modelled over the finished head, so nothing covers the face.

Every form is measured from the head itself: a ray from outside to the head's axis gives the skull at each angle and height. Angles are in degrees
from the front of the face (0 = nose, 90 = the wearer's left ear, 180 = nape). Hair hangs in clumps: even columns are the ridge and the tip of a
clump, odd columns the parting between two clumps.
"""
from __future__ import annotations

import copy
import math

from mathutils import Vector
from mathutils.bvhtree import BVHTree

import face_forms as ff


def _sm(a: float, b: float, x: float) -> float:
    t = min(1.0, max(0.0, (x - a) / (b - a)))
    return t * t * (3.0 - 2.0 * t)


def _h(i: float, s: float) -> float:
    return math.modf(abs(math.sin(i * 12.9898 + s * 78.233)) * 43758.5453)[0]


def dressed(rec: dict) -> dict:
    """The recipe with its `dress` block laid over it (enemy_specs.DRESS). It stays a block of its own, so that a variant forged from this recipe
    never inherits the hair and clothes of its base. pieces: `drop` lists piece types to leave out, `add` the new ones; `skin` recolours every key that had the skin's colour."""
    d = rec.get("dress")
    if not d:
        return rec
    out = copy.deepcopy(rec)
    old = rec["colours"]["skin"]
    for k, v in d.items():
        if k == "skin":                                                    # bare bodies name their skin under many keys
            out["colours"] = {n: v if c == old else c for n, c in out["colours"].items()}
        elif k == "add":
            out["pieces"] = [q for q in out.get("pieces") or [] if q["type"] not in d.get("drop", [])] + copy.deepcopy(v)
        elif isinstance(v, dict) and k != "head":
            out[k] = {**(out.get(k) or {}), **copy.deepcopy(v)}
        elif k != "drop":
            out[k] = copy.deepcopy(v)
    for q in out.get("pieces") or []:
        if q["type"] in ("hat", "helm", "cowl"):                           # no round hole in the top of the crown
            q["closed"] = True
    return out


class Skull:
    """Radius of the bare head by angle and height, ears left out."""

    def __init__(self, P, zn: float, head_top: float) -> None:
        self.tree = P.dm["face"]["tree"]
        self.cy = P.dm["face"]["cy"]
        self.zn, self.top = zn, head_top
        self.eye = P.dm["face"]["eye_z"]
        self.nose = P.dm["face"]["nose_z"]

    def direction(self, deg: float) -> Vector:
        a = math.radians(deg)
        return Vector((math.sin(a), -math.cos(a), 0.0))

    def radius(self, deg: float, z: float) -> float:
        d = self.direction(deg)
        z = min(z, self.top - 0.004)
        o = Vector((0.0, self.cy, z))
        hit = self.tree.ray_cast(o + d * 0.5, -d, 0.5)
        r = (hit[0] - o).length if hit[0] is not None else 0.02
        side = abs(math.sin(math.radians(deg)))
        if side > 0.6 and self.nose - 0.02 < z < self.eye + 0.05:          # an ear stands out here: take the skull beside it
            r = min(r, 0.080 / side)
        return r

    def at(self, deg: float, z: float, r: float) -> Vector:
        d = self.direction(deg)
        return Vector((d.x * r, self.cy + d.y * r, z))


def _clear(tree: BVHTree, p: Vector, off: float) -> Vector:
    """The point itself, or the nearest place `off` metres outside the surface when it lies in or on it."""
    loc, nrm, _i, _d = tree.find_nearest(p)
    if loc is not None and (p - loc).dot(nrm) < off:
        return loc + nrm * off
    return p


def _curve(points: list, deg: float) -> float:
    """Piecewise smooth value over |angle|; points = [[angle, value], ...]."""
    a = abs(((deg + 180.0) % 360.0) - 180.0)
    for (a0, v0), (a1, v1) in zip(points, points[1:]):
        if a <= a1:
            return v0 + (v1 - v0) * _sm(a0, a1, a)
    return points[-1][1]


HANG_HEAD = 0.85                                                         # least share of the Head bone in any hair: with less, the tips stay behind on the back when the head bows


def _follow_head(P, before: set, zn: float, tuck: float = 0.0) -> None:
    """Hair hangs from the skull: it follows the head, and only the nape hair below the neck joint gives way a little to the neck. Never the back or
    the shoulders (a bowed head would leave its hair stretched out behind it) and never the locks beside the face: a head thrown back would drag them
    across the eyes."""
    cy = P.dm["face"]["cy"]
    for v in P.kit.bm.verts:
        if v not in before:
            P.hair_verts.add(v)
            h = max(HANG_HEAD + (1.0 - HANG_HEAD) * _sm(zn - 0.07 + 0.09 * tuck, zn + 0.01 + 0.07 * tuck, v.co.z), 1.0 - _sm(cy + 0.02, cy + 0.06, v.co.y))
            P.kit.set_weights(v, {"Head": h, "neck_01": 1.0 - h})


def hair(P, it: dict, col: tuple, zn: float, head_top: float) -> None:
    """A greasy mop in clumps. fringe_m / temple_m / side_m / back_m: where the hair ends, in metres above (+) or below (-) the eyes."""
    sk = Skull(P, zn, head_top)
    n = 2 * int(it.get("clumps", 12))
    vol = float(it.get("volume_m", 0.012))
    bald = float(it.get("bald_m", 0.0))                                    # a bare crown: hair starts this far below the top
    ends = [[0, float(it.get("fringe_m", 0.052))], [26, float(it.get("fringe_m", 0.052)) + 0.004], [52, float(it.get("temple_m", 0.020))],
            [78, float(it.get("side_m", -0.050))], [180, float(it.get("back_m", -0.090))]]
    skew = float(it.get("skew_deg", 6.0))
    rag = float(it.get("rag_m", 0.022))
    rows = int(it.get("rows", 5))
    tuck = float(it.get("tuck", 0.0))                                      # 0..1: the ends at the nape lie in against the neck and thin out, for a head that always hangs
    nape = float(it.get("nape_m", 0.0))                                    # how uneven the ends are where long hair meets the shoulders; 0: all of them end on the shoulder, in one line
    wave = float(it.get("wave_m", 0.0))                                    # long hair swings in and out on its way down
    crown = head_top - bald
    before = set(P.kit.bm.verts)
    rings = []

    def uneven(i: int, deg: float, end: float) -> float:
        """The end of a column over the nape: tips stop at different heights just above the shoulder, the partings between them higher up."""
        over = _sm(95.0, 120.0, abs(((deg + 180.0) % 360.0) - 180.0))
        if nape <= 0.0 or over <= 0.0:
            return end
        q = sk.at(deg, zn + 0.045, sk.radius(deg, zn + 0.045) + 0.006)
        on = sk.tree.ray_cast(q, Vector((0.0, 0.0, -1.0)), 0.20)
        floor = on[0].z + 0.004 if on[0] is not None else zn - 0.02
        up = nape * (_h(i // 2, P.seed + 9.3) - 0.35 if i % 2 == 0 else 0.45 + 0.75 * _h(i // 2, P.seed + 6.1))
        return end + (max(end, floor + up) - end) * over

    for k in range(rows + 1):
        t = k / rows
        ring = []
        for i in range(n):
            deg = 360.0 * (i + 0.5) / n
            tip = i % 2 == 0
            j = _h(i // 2, P.seed + 0.7)
            end = sk.eye + _curve(ends, deg - skew)
            end += -rag * j * 1.3 if tip else rag * 0.8
            end = max(end, sk.eye + 0.030) if min(deg, 360.0 - deg) < 46.0 else end        # never into the eyes
            end = uneven(i, deg, end)
            z = crown - (crown - end) * t ** 1.35
            if k == 0 and bald <= 0.0:
                r, z = 0.0003, head_top + vol
            else:
                r = sk.radius(deg, z)
                if z < zn + 0.02:
                    neck = sk.radius(deg, zn + 0.045)
                    r = min(max(r, neck * 0.92), neck + 0.012 + 0.012 * _sm(140.0, 180.0, abs(((deg + 180.0) % 360.0) - 180.0)))      # it hangs beside the neck: laid out along the shoulder it would stand off like a spike once the head bows
                r = max(r, 0.030)
                lift = vol * (0.55 + 0.45 * math.sin(math.pi * min(1.0, t * 1.1))) + (0.017 * (0.4 + j) if tip else -0.003) * _sm(0.05, 0.6, t)
                if k == rows:
                    lift = 0.012 * j if tip else 0.002
                if bald > 0.0 and k == 0:
                    lift = 0.001
                side = abs(math.sin(math.radians(deg)))
                beside = 0.0 if not it.get("cheek", False) else 1.0 - _sm(66.0, 84.0, abs(((deg + 180.0) % 360.0) - 180.0))        # the lock in front of the ear lies on the cheek: no light between
                if side > 0.75 and z < sk.eye + 0.045:                     # the hair goes over the ear, not round it
                    r += 0.014 * (1.0 - beside)
                if z < sk.eye + 0.045:
                    lift *= 1.0 - 0.75 * beside
                r += lift + wave * math.sin(2.0 * math.pi * (1.6 * t + 0.35 * _h(i // 2, P.seed + 4.4))) * _sm(0.25, 0.6, t)
                if tuck > 0.0 and z < sk.nose:
                    close = tuck * _sm(105.0, 150.0, abs(((deg + 180.0) % 360.0) - 180.0)) * _sm(0.45, 1.0, t)
                    r += (min(r, sk.radius(deg, max(z, zn + 0.030)) + 0.003) - r) * close
            sway = (4.0 * (j - 0.5) + (360.0 / n) * 0.35 * (_h(i // 2, P.seed + 3.1) - 0.5)) * t
            p = sk.at(deg + sway, z, r)
            if z < zn + 0.02:                                              # and ends where the shoulder begins
                on = sk.tree.ray_cast(Vector((p.x, p.y, zn + 0.045)), Vector((0.0, 0.0, -1.0)), 0.20)
                if on[0] is not None:
                    p.z = max(p.z, on[0].z + 0.004)
            ring.append(p)
        rings.append(ring)
    if it.get("cover", False):                                             # no bare scalp between two clumps on the back of the head
        ff.cover(sk.tree, rings, 0.003, lambda k, i: 1 <= k < rows - 1 and 110.0 < 360.0 * (i + 1.0) / n < 250.0)
    P.kit.loft([list(reversed(r)) for r in rings], 1, col, lambda k, i: 0.15 + 0.25 * (k / rows), "panel", weights=None, wrap=True, flip=True)
    for q in it.get("locks", []):                                          # single greasy strands: [angle, start above the eyes, length, thickness]
        deg, z0, ln, th = (float(c) for c in q)
        pts = []
        for m in range(4):
            u = m / 3
            z = sk.eye + z0 - ln * u
            r = max(sk.radius(deg, z), sk.radius(deg, max(z, sk.nose - 0.02)) * 0.95) + 0.010 + 0.006 * math.sin(3.0 * u + deg)
            pts.append(sk.at(deg + 5.0 * math.sin(2.4 * u + deg), z, r))
        P.tube(pts, [th * 0.7, th, th * 0.75, th * 0.2], col, 0.3, 3, seg=1, close=False)
    _follow_head(P, before, zn, tuck)


def beard(P, it: dict, col: tuple, zn: float, head_top: float) -> None:
    """A matted beard from ear to ear, in clumps, with the mouth left open. len_m: how far it hangs below the chin.
    ragged (VIS-29): deeper, uneven clumps, full on the chin, and never carried far off the face by the cloth under it
    (as smooth sheets it read as two tusks and a loose slab over a bare chin)."""
    sk = Skull(P, zn, head_top)
    n = 2 * int(it.get("clumps", 6)) + 1
    ln = float(it.get("len_m", 0.05))
    mouth = sk.nose - 0.027
    half = float(it.get("half_deg", 82.0))
    jaw = P.dm["face"].get("jaw", [0, 0, 0])
    chin = mouth - 0.040 - float(jaw[2])
    full = float(it.get("volume_m", 0.012))
    fork = float(it.get("fork_m", 0.0))
    ragged = bool(it.get("ragged", False))
    before = set(P.kit.bm.verts)
    over = BVHTree.FromBMesh(P.kit.bm) if it.get("over", False) else None  # it lies on the cloth round the neck
    rings = []
    for k in range(5):
        ring = []
        for i in range(n):
            u = -1.0 + 2.0 * i / (n - 1)
            a = abs(u)
            deg = u * half
            tip = i % 2 == 1
            j = _h(i, P.seed + 5.0)
            top = (mouth - 0.010) + 0.024 * _sm(0.16, 0.42, a) + 0.040 * _sm(0.5, 1.0, a)
            low = chin - ln * (1.0 - a) ** 0.7 * ((0.40 + 1.2 * j) if ragged else (0.75 + 0.5 * j)) * (1.0 if tip else (0.30 if ragged else 0.62)) + 0.050 * _sm(0.45, 1.0, a) + fork * _sm(0.2, 0.0, a)
            z = top + (low - top) * (k / 4) ** 0.9
            zs = max(z, chin + 0.006)
            r = sk.radius(deg, zs) + (0.0015 if k == 0 else full * (0.6 + 0.6 * math.sin(math.pi * k / 4)) + (0.007 if tip else -0.002))
            if z < chin:
                r *= 1.0 - 0.9 * (chin - z)
            if ragged and k:
                r += (0.004 if tip else -0.003) + 0.006 * (_h(i + 13 * k, P.seed + 2.0) - 0.5)
                if a < 0.45 and k < 3:                                     # over the chin, which stands before the head's round
                    r += 0.005
                z += 0.010 * (_h(i + 29 * k, P.seed + 3.0) - 0.5)
            p = sk.at(deg * (1.0 - 0.30 * _sm(chin, chin - 0.08, z)), z, r)
            p.x += float(jaw[0]) * (1.0 - a)
            own = p.y
            if over is not None and k >= 2 and a < 0.62:                   # not the ends at the ears: they stay on the cheek
                for dx in (-0.014, 0.0, 0.014):                            # a fold may stand between two points of the beard
                    on = over.ray_cast(p + Vector((dx, -0.25, 0.0)), Vector((0.0, 1.0, 0.0)), 0.25 + 0.03)
                    if on[0] is not None:
                        p.y = min(p.y, on[0].y - float(it.get("over_m", 0.010)))
                p.y = min(p.y, rings[-1][i].y + 0.004)                     # and hangs straight down from its foremost place
                if ragged:
                    p.y = max(p.y, own - 0.016)                            # but stays on the chin: no sheet out to the folds
            ring.append(p)
        rings.append(ring)
    P.kit.loft(rings, 1, col, lambda k, i: 0.15 + 0.25 * k / 4, "panel", weights=None, wrap=False)
    back = []                                                              # the underside, so that no hollow shows from below
    for i in range(n):
        q = rings[4][i].copy()
        q.y += 0.030
        q.z += 0.020
        q.x *= 0.85
        if over is not None and q.z < chin:                                # a long beard before the neck: its underside goes up to the throat
            q.y += 0.030
            q.z = max(q.z, chin - 0.004)
        back.append(q)
    P.kit.loft([rings[4], back], 1, col, 0.45, "panel", weights=None, wrap=False)
    _follow_head(P, before, zn)


def coif(P, it: dict, col: tuple, zn: float, head_top: float) -> None:
    """A close linen cap that covers the ears, with its two strings tied under the chin (or left hanging: tied = false)."""
    sk = Skull(P, zn, head_top)
    before = set(P.kit.bm.verts)
    brow = float(it.get("brow_m", 0.050))
    n = 15
    zs = [head_top + 0.018, head_top + 0.007, head_top - 0.030, sk.eye + brow + 0.004, sk.eye + 0.012, sk.nose - 0.004, sk.nose - 0.034]
    gap = [0.0, 0.0, 0.0, 0.0, 58.0, 66.0, 84.0]                           # half opening of the face at each row, in degrees
    rings = []
    for k, z in enumerate(zs):
        ring = []
        for i in range(n):
            deg = gap[k] + (360.0 - 2.0 * gap[k]) * i / (n - 1)
            back = _sm(90.0, 180.0, 180.0 - abs(180.0 - deg))
            zz = z - (0.018 * back if k >= 4 else 0.0) + (0.003 * math.sin(5.0 * (i % (n - 1)) + P.seed) if k >= 3 else 0.0)
            r = 0.0003 if k == 0 else max(sk.radius(deg, zz), 0.03) + (0.017 if i not in (0, n - 1) or k < 3 else 0.004) + 0.0022 * math.sin(2.9 * (i % (n - 1)) + P.seed + k)
            if abs(180.0 - deg) > 60.0 and k >= 4:
                r += 0.006
            if abs(math.sin(math.radians(deg))) > 0.75 and k >= 4:         # over the ear
                r += 0.020
            ring.append(sk.at(deg, zz, r))
        rings.append(ring)
    P.kit.loft([list(reversed(r)) for r in rings], 1, col, lambda k, i: 0.5 if i in (0, n - 2) or k == 6 else 0.18, "panel", weights=None, wrap=False, flip=True)
    jaw = P.dm["face"].get("jaw", [0, 0, 0])
    chin = sk.nose - 0.070 - float(jaw[2])
    w = 0.007
    if it.get("tied", True):
        rows = []
        for dz in (w, -w):
            row = []
            for m in range(9):
                u = -1.0 + 2.0 * m / 8
                z = chin + (zs[6] - chin) * abs(u) ** 1.6 - 0.006
                r = sk.radius(84.0 * u, max(z, chin + 0.012)) + 0.004
                p = sk.at(84.0 * u, z + dz * 0.6, r)
                p.y += 0.030 * (1.0 - abs(u)) + (0.004 if dz < 0 else 0.0)
                row.append(_clear(sk.tree, p, 0.005))
            rows.append(row)
        P.kit.loft(rows, 1, col, 0.4, "panel", weights=None, wrap=False, double=True)
        for s in (-1.0, 1.0):
            a = rows[1][4] + Vector((0.003 * s, 0.0, 0.002))
            P.tube([a, _clear(sk.tree, a + Vector((0.012 * s, 0.004, -0.030)), 0.006), _clear(sk.tree, a + Vector((0.017 * s, 0.004, -0.066)), 0.008)], [0.0045, 0.0050, 0.0030], col, 0.5, 3, seg=1, close=False)
    else:
        for s in (-1.0, 1.0):
            a = sk.at(84.0 * s, zs[6] + 0.004, sk.radius(84.0, zs[6]) + 0.012)
            P.tube([a, a + Vector((0.004 * s, -0.012, -0.045)), a + Vector((-0.004 * s, -0.020, -0.105))], [0.0045, 0.0055, 0.0030], col, 0.5, 3, seg=1, close=False)
    _follow_head(P, before, zn)


def caped_hood(P, it: dict, col: tuple, zn: float, head_top: float) -> None:
    """A wool hood with its own shoulder cape: a round opening that frames the whole face, folds at the throat, a torn hem on the shoulders."""
    kit = P.kit
    sk = Skull(P, zn, head_top)
    n = int(it.get("cols", 17))
    brow = float(it.get("brow_m", 0.058))
    loose = float(it.get("loose_m", 0.022))
    fall = float(it.get("fall_m", 0.17))
    peak = float(it.get("peak_m", 0.035))
    down = bool(it.get("down", False))                                     # thrown back: only the cape and a roll behind the neck
    chin = sk.nose - 0.070 - float(P.dm["face"].get("jaw", [0, 0, 0])[2])
    tree = BVHTree.FromBMesh(kit.bm)
    head_rows = [(head_top + 0.018, 0.0, None), (head_top + 0.004, 0.0, None), (sk.eye + brow + 0.026, 0.0, None), (sk.eye + brow, 30.0, None),
                 (sk.eye + 0.005, 47.0, None), (sk.nose - 0.012, 47.0, None), (chin + 0.002, 34.0, None), (chin - 0.022, 0.0, None)]
    cape = [(zn - 0.012, 0.020, 0.100, 0.092), (zn - 0.030 - 0.25 * fall, 0.022, 0.150, 0.115), (zn - 0.030 - 0.60 * fall, 0.022, 0.205, 0.135),
            (zn - 0.030 - fall, 0.026, 0.245, 0.150)]                      # height, distance from the cloth below, half width, half depth
    rings = []
    for k, (z, gap, _) in enumerate(head_rows):
        ring = []
        for i in range(n):
            deg = gap + (360.0 - 2.0 * gap) * i / (n - 1)
            behind = _sm(110.0, 180.0, 180.0 - abs(180.0 - deg))
            edge = i in (0, n - 1)
            if k == 0:
                p = Vector((0.0, sk.cy + 0.030 + 0.9 * peak, z + 0.6 * peak)) + sk.direction(deg) * 0.0003
            else:
                r = max(sk.radius(deg, max(z, zn + 0.03)), 0.045 if k == 1 else 0.060)
                r += loose * (1.0 + 0.5 * behind) + 0.004 * math.sin(3.3 * (i % (n - 1)) + P.seed + 0.8 * k)
                if loose < 0.020 and abs(math.sin(math.radians(deg))) > 0.7 and 3 <= k <= 5:
                    r += 0.014                                             # a close hood still has to go over the ears
                if abs(180.0 - deg) > 100.0 and k >= 3:
                    r += 0.012                                             # the rim stands a little in front of the cheeks
                p = sk.at(deg, z, r)
            p.z += peak * behind * (1.0 if k in (1, 2) else 0.0)
            p.y += peak * 0.9 * behind * (0.0 if k == 0 else (1.0 if k <= 3 else 0.35))
            if edge and 3 <= k <= 6:
                p.z += 0.003 * math.sin(4.0 * k + P.seed)
            ring.append(p)
        rings.append(ring)
    if down:
        rings = rings[7:]
        if not it.get("roll", True):                                       # under neck_folds the cape has no standing collar: it begins close at the neck
            rings = []
            cape.insert(0, (zn + 0.014, 0.006, 0.066, 0.060))
    for m, (z, off, wide, deep) in enumerate(cape, 4 - len(cape)):
        ring = []
        for i in range(n - 1):
            a = 2.0 * math.pi * i / (n - 1)
            side = abs(math.sin(a))
            zz = z - (0.034 * _h(i, P.seed + 9.0) if m == 3 else 0.0)
            x, y = wide * math.sin(a), sk.cy * 0.4 - deep * math.cos(a)
            on = tree.ray_cast(Vector((x, y, zn + 0.05)), Vector((0.0, 0.0, -1.0)), 0.60)
            if on[0] is not None and on[0].z > zz - 0.05:                  # the wool lies on the shoulder
                lie = zz * (1.0 - 0.7 * side) + on[0].z * 0.7 * side
                zz = max(lie, on[0].z) if side > 0.55 else lie         # a thick coat reaches out behind: there the cape hangs down over it
            d = Vector((math.sin(a) * 0.5, -math.cos(a), 0.0)).normalized()
            hit = tree.ray_cast(Vector((x, y, zz)) + d * 0.35, -d, 0.35)
            p = hit[0] if hit[0] is not None else Vector((x, y, zz))       # chest and back: come out of them
            p = p + d * (0.010 * math.sin(6.0 * a + P.seed + 0.5 * m) * m / 3.0)
            loc = tree.find_nearest(p)[0]
            if (p - loc).length > 0.050:                                   # no tent in front of the armpits
                p = loc + (p - loc).normalized() * 0.050
            ring.append(p)
        ring = [ring[i - 1] * 0.25 + ring[i] * 0.5 + ring[(i + 1) % (n - 1)] * 0.25 for i in range(n - 1)]
        for _ in range(3):
            ring = [_clear(tree, p, off) for p in ring]
        ring.append(ring[0].copy())
        rings.append(ring)
    last = len(rings) - 1
    if not down:                                                           # no skin between the hood and its cape
        ff.cover(P.dm["face"]["tree"], rings, 0.005, lambda k, i: last - 5 < k < last - 1 and 3 <= i < n - 4)
    kit.loft([list(reversed(r)) for r in rings], 1, col, lambda k, i: 0.55 if k == last or (not down and 3 <= k <= 6 and i in (0, n - 1)) else 0.18,
             "panel", weights=None, wrap=False, flip=True)
    kit.loft([[p + Vector((-u * p.x, -u * p.y, -0.06 * u)) for p in r] for r, u in zip(rings[-3:], (0.12, 0.12, 0.05))], 1, tuple(c * 0.55 for c in col[:3]) + (1.0,), 0.5, "panel", weights=None, wrap=False, flip=True)   # the underside looks inwards
    if not down:                                                           # the turned-in rim: the opening has a thickness and a dark inside
        for s in (0, n - 1):
            col_out = [rings[k][s] for k in range(2, 8)]                   # from the brow's middle, so that no sky shows between rim and forehead
            col_in = []
            for k in range(2, 8):
                p = rings[k][s]
                q = Vector((p.x * 0.88, p.y + 0.085, p.z))
                col_in.append(q)
            kit.loft([[a, b] for a, b in zip(col_out, col_in)], 1, tuple(c * 0.80 for c in col[:3]) + (1.0,), 0.2, "panel", weights=None, wrap=False, double=True)
        if it.get("throat", False):                                        # the inside of the hood behind the throat: no sky under the chin
            for a, b in ((1, 8), (n - 8, n - 1)):
                kit.loft([r[a:b] for r in rings[4:8]], 1, tuple(c * 0.55 for c in col[:3]) + (1.0,), 0.2, "panel", weights=None, wrap=False, flip=True)
    elif it.get("roll", True):                                            # the empty hood lies in a roll on the nape
        pts, rad = [], []
        for m in range(7):
            u = -1.0 + m / 3
            a = math.radians(180.0 + 88.0 * u)
            pts.append(Vector((0.098 * math.sin(a), sk.cy * 0.5 - 0.105 * math.cos(a) + 0.012, zn + 0.012 - 0.030 * abs(u) + 0.012 * (1 - abs(u)))))
            rad.append(0.018 + 0.026 * (1.0 - abs(u)))
        P.tube(pts, rad, col, 0.35, 6, seg=1)


def neck_folds(P, it: dict, col: tuple, zn: float, head_top: float) -> None:
    """The loose cowl of a hood that lies round the neck: thick, uneven folds that sag in front and pile up on the nape."""
    sk = Skull(P, zn, head_top)
    n = int(it.get("cols", 16))
    big = float(it.get("volume_m", 1.0))
    sag = float(it.get("sag_m", 0.020))
    tree = BVHTree.FromBMesh(P.kit.bm)
    skin = P.dm["face"]["tree"]
    prof = [(0.004, 0.012), (0.012, 0.042), (0.034, 0.044), (0.046, 0.022), (0.034, 0.006), (0.058, 0.000), (0.066, -0.022), (0.040, -0.046)]   # from the neck outwards and down: two rolls and the groove between
    rings = []
    for k, (out, up) in enumerate(prof):
        ring = []
        for i in range(n):
            deg = 360.0 * i / n
            front = _sm(100.0, 0.0, abs(((deg + 180.0) % 360.0) - 180.0))
            back = _sm(100.0, 180.0, abs(((deg + 180.0) % 360.0) - 180.0))
            thick = big * (0.80 + 0.45 * _h(i // 2, P.seed + (2.0 if k < 4 else 7.0)) + 0.35 * back)
            z = zn + up * thick - sag * front * (1.0 if k < 5 else 1.25) + 0.008 * math.sin(math.radians(deg * 2.0 + 60.0 * k) + P.seed) - 0.006
            o = Vector((0.0, sk.cy * 0.5, zn + 0.020))
            d = sk.direction(deg)
            hit = skin.ray_cast(o + d * 0.4, -d, 0.4)
            base = min((hit[0] - o).length, 0.085) if hit[0] is not None else 0.06
            p = o + d * (base + out * thick)
            p.z = z
            ring.append(p if k == 0 else _clear(tree, p, (0.008, 0.012, -0.010)[max(0, k - len(prof) + 3)]))
        rings.append(ring)
    P.kit.loft(rings, 1, col, lambda k, i: 0.45 if k in (1, 2, 5, 6) else 0.10, "panel", weights=lambda p, k, i: {"neck_01": 0.45, "spine_03": 0.55} if k < 5 else {"neck_01": 0.15, "spine_03": 0.85}, wrap=True)


def felt_hat(P, it: dict, col: tuple, zn: float, head_top: float) -> None:
    """A shapeless felt hat: a round crown that has been sat on, and a brim turned up all round, higher behind."""
    sk = Skull(P, zn, head_top)
    n = int(it.get("cols", 16))
    crown = float(it.get("crown_m", 0.050))
    room = float(it.get("room_m", 0.022))                                  # space for the hair below
    sit = sk.eye + float(it.get("brow_m", 0.062))
    brim = float(it.get("brim_m", 0.040))
    turn = float(it.get("turn_m", 0.042))
    tilt = float(it.get("tilt", 0.07))
    top = head_top + crown
    rows = [(top + 0.003, None, 0.0), (top, 0.42, 0.0), (top - 0.022, 0.82, 0.0), ((top + sit) * 0.5 + 0.004, 1.0, 0.004), (sit + 0.006, 1.0, 0.002),
            (sit + 0.004, 1.0, brim * 0.50), (sit + turn * 0.92, 1.0, brim - 0.012), (sit + turn, 1.0, brim * 0.96), (sit + turn * 0.35, 1.0, brim), (sit - 0.010, 1.0, brim * 0.62),
            (sit - 0.004, 1.0, -room - 0.012)]                                    # down the crown, up the inside of the brim, over its edge and back under it
    rings = []
    for k, (z, f, out) in enumerate(rows):
        ring = []
        for i in range(n):
            deg = 360.0 * i / n
            a = math.radians(deg)
            if f is None:
                r, zz = 0.0003, z
            else:
                r = max(sk.radius(deg, sit), 0.082) + room
                r = r * f + out * (1.0 + 0.25 * math.sin(2.0 * a + P.seed)) + 0.004 * (_h(i, P.seed + 1.5 * min(k, 6)) - 0.5)
                zz = z + (0.010 * math.sin(2.0 * a + P.seed * 1.7) if k in (1, 2) else 0.0)
                if k in (6, 7, 8):
                    zz += (turn * 0.35 * _sm(60.0, 180.0, abs(((deg + 180.0) % 360.0) - 180.0)) + 0.014 * (_h(i // 2, P.seed + 8.0) - 0.5)) * (0.4 if k == 8 else 1.0)
            p = sk.at(deg, zz, r)
            p.z += tilt * (p.y - sk.cy) * -0.6 + tilt * p.x
            ring.append(p)
        rings.append(ring)
    for v in P.hair_verts:                                                 # no lock of the forehead comes out through the underside of the brim
        if v.is_valid and v.co.y < sk.cy and abs(v.co.x) < 0.055 and v.co.z > sit - 0.020:
            d = Vector((v.co.x, v.co.y - sk.cy, 0.0))
            deg = math.degrees(math.atan2(d.x, -d.y))
            far = max(sk.radius(deg, sit), 0.082) - 0.002
            if d.length > far:
                d *= far / d.length
            v.co = Vector((d.x, sk.cy + d.y, max(v.co.z, sit + 0.016)))
    P.kit.loft(rings, 1, col, lambda k, i: 0.6 if k in (1, 6, 7) else 0.2, "panel", weights=lambda p, k, i: {"Head": 1.0}, wrap=True, mirror=True)


def oversleeve(P, it: dict, col: tuple, fr) -> None:
    """A wide sleeve that ends below the elbow in a torn hem; the arm comes out of it in a tight dark undersleeve (tunic.cuff_len_m)."""
    n = int(it.get("cols", 9))
    flare = float(it.get("flare_m", 0.030))
    hang = float(it.get("hang_m", 0.022))
    x0 = fr.x_elbow - float(it.get("above_m", 0.10))
    x1 = fr.x_elbow + (fr.x_wrist - fr.x_elbow) * float(it.get("end", 0.42))
    tree = BVHTree.FromBMesh(P.kit.bm)
    az, ay = fr.arm_axis
    for s in (1.0, -1.0):
        rings = []
        t_el = (fr.x_elbow - x0) / (x1 - x0)
        for k, t in enumerate((0.0, t_el, 0.5 * (t_el + 1.0), 1.0, 0.60)):
            ring = []
            for i in range(n):
                a = 2.0 * math.pi * i / n
                d = Vector((0.0, math.cos(a), math.sin(a)))
                rag = 0.030 * (_h(i, P.seed + 11.0 + s) - 0.5) if k == 3 else 0.0
                x = s * (x0 + (x1 - x0) * t + rag)
                o = Vector((x, ay, az))
                hit = tree.ray_cast(o + d * 0.25, -d, 0.25)
                r = (hit[0] - o).length if hit[0] is not None else 0.045
                out = -0.006 if k == 0 else (-0.002 if k == 4 else 0.006 + flare * t ** 1.4 + 0.004 * math.sin(3.0 * a + 2.0 * k + P.seed))      # the last ring goes back in to the arm: nobody looks through the sleeve
                p = o + d * (r + out)
                if 0 < k < 4:
                    p.z -= hang * t * (0.5 - 0.5 * math.sin(a))              # the cloth hangs away from the arm below, and lies on it above
                ring.append(p)
            rings.append(ring)
        plug = []                                                            # at the elbow each half closes on to the arm: a cut there leaves a sleeve with a flat end, not an empty tube
        for i, p in enumerate(rings[1]):
            o = Vector((p.x, ay, az))
            d = (p - o).normalized()
            hit = tree.ray_cast(o + d * 0.25, -d, 0.25)
            plug.append(o + d * (((hit[0] - o).length if hit[0] is not None else 0.045) - 0.004))
        for part, first, seg in ((rings[:2] + [plug], 0, 3 if s > 0 else 6), ([plug] + rings[1:], 1, 4 if s > 0 else 7)):
            if s < 0.0:
                part = [list(reversed(r)) for r in part]
            faces = P.kit.loft(part, seg, col, lambda k, i, f=first: 0.65 if f and k >= 3 else 0.2, "panel", weights=None, wrap=True)
            P.bm.normal_update()
            wall = [f for f in faces[first * n:(first + 1) * n] if f.is_valid]
            if sum((f.calc_center_median() - Vector((f.calc_center_median().x, ay, az))).dot(f.normal) for f in wall) < 0.0:
                for f in faces:
                    f.normal_flip()
