"""Silhouette work for the night-ambush enemies (task P3-E): body proportions and worn or carried pieces on the villager skeleton.

Not run by itself: forge_segment_body.py imports it. Blender 5.3 Python only, deterministic (fixed hash noise, no random module).
Recipes without a "shape" or "pieces" block build exactly as before.

Recipe block "shape" (rest-pose mesh changes; the bones do not move, so every clip still plays):
  shoulders   {width, drop_m}         widen the upper trunk and carry the arms out with it (width 1.25 = a bull of a man)
  head_scale  k                       the head about the neck
  arm_scale   k                       thin or thicken both arms about their axis
  belly       {push_m, z}             a pot belly (push forward and sideways)
  digitigrade {back_m, heel_m}        demon legs: the shin bows backwards, a heel rises behind the foot
  stoop_legs  {knee_fwd_m}            knees that sit forward (crooked stance)
Recipe block "pieces": a list, each {"type": ..., params, "key": colour key}. Types: cowl, cloak, veil, helm, sack, pauldron, chest, band,
  bandages, growths, tufts, roots, beam, cross, whip, bow, quiver, club, axe, torch, shroud_strips, tusks, spines, fingers. Every piece takes a
  UV rectangle in the panel lane of the atlas strip (shelf packed by size), so two pieces never paint over one another in the bake.
  "bone": "<name>" fixes the whole piece to one bone (rigid, for carried things); without it the weights come from the nearest body vertex.
Everything is in Blender space: Z up, the body faces -Y, left is +X.
"""
from __future__ import annotations

import math

import bmesh
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree
from mathutils.interpolate import poly_3d_calc

import face_forms as ff
import garment_kit as gk
import gear_moves as gv
import hair_forms as hf
from ambush_forms import gk_hex

PANEL_U0, PANEL_U1 = 0.785, 0.995
PANEL_V0, PANEL_V1 = 0.812, 0.992


def hash01(i: float, seed: float, k: float = 1.0) -> float:
    return math.modf(abs(math.sin(i * 12.9898 * k + seed * 78.233)) * 43758.5453)[0]


# ------------------------------------------------------------------------------------------------ body proportions

def shape(bm: bmesh.types.BMesh, fr, rec: dict, dm: dict) -> dict:
    sh = rec.get("shape") or {}
    notes: dict = {}
    zn, zw = fr.z_neck, fr.z_waist
    sm = gk.smooth
    bm.verts.ensure_lookup_table()
    s = sh.get("shoulders")
    if s:
        k = float(s.get("width", 1.2))
        drop = float(s.get("drop_m", 0.0))
        for v in bm.verts:
            p = v.co
            if p.z < zw - 0.05:
                continue
            ramp = sm(zw - 0.05, zw + 0.25, p.z) * (1.0 - 0.0 * sm(zn, zn + 0.1, p.z))
            if p.z > zn + 0.03:
                ramp = 0.0
            if abs(p.x) <= fr.x_shoulder + 0.01:
                p.x *= 1.0 + (k - 1.0) * ramp
            else:
                p.x += math.copysign((fr.x_shoulder + 0.01) * (k - 1.0) * ramp, p.x)
            if drop:
                p.z -= drop * ramp * sm(0.0, 0.25, abs(p.x)) * (1.0 if abs(p.x) > fr.x_shoulder else 0.5)
        notes["shoulders"] = s
    hs = float(sh.get("head_scale", 1.0))
    if hs != 1.0:
        pivot = Vector((0.0, 0.0, zn - 0.02))
        for v in bm.verts:
            if v.co.z >= zn - 0.02:
                v.co = pivot + (v.co - pivot) * hs
        notes["head_scale"] = hs
    asc = float(sh.get("arm_scale", 1.0))
    if asc != 1.0:
        az, ay = fr.arm_axis
        for v in bm.verts:
            p = v.co
            if abs(p.x) > fr.x_shoulder + 0.03 and p.z > fr.z_arm_min:
                t = sm(fr.x_shoulder, fr.x_shoulder + 0.10, abs(p.x))
                f = 1.0 + (asc - 1.0) * t
                p.z = az + (p.z - az) * f
                p.y = ay + (p.y - ay) * f
        notes["arm_scale"] = asc
    bl = sh.get("belly")
    if bl:
        push = float(bl.get("push_m", 0.08))
        zc = float(bl.get("z", zw - 0.12))
        for v in bm.verts:
            p = v.co
            if abs(p.x) < fr.x_shoulder and abs(p.z - zc) < 0.22 and p.y < 0.03:
                w = math.exp(-((p.z - zc) / 0.12) ** 2) * (1.0 - min(1.0, abs(p.x) / 0.26) ** 2)
                p.y -= push * w
                p.x *= 1.0 + 0.35 * push / 0.08 * w * 0.3
        notes["belly"] = bl
    dg = sh.get("digitigrade")
    if dg:
        back = float(dg.get("back_m", 0.07))
        heel = float(dg.get("heel_m", 0.05))
        for v in bm.verts:
            p = v.co
            if p.z < fr.z_hip + 0.02 and p.z > 0.0:
                if p.z > fr.z_knee:                              # thigh: leans forward towards the knee
                    t = (fr.z_hip - p.z) / max(0.01, fr.z_hip - fr.z_knee)
                    p.y -= back * 0.55 * sm(0.0, 1.0, t)
                else:                                            # shin: bows back to a hock, the foot comes forward again
                    t = (fr.z_knee - p.z) / max(0.01, fr.z_knee - fr.z_ankle)
                    bow = math.sin(min(1.0, max(0.0, t)) * math.pi * 0.85)
                    p.y += back * (bow * 1.25 - 0.55 * (1.0 - t))
                    if p.y > 0.02 and p.z < fr.z_ankle + 0.10:
                        p.y += heel * sm(fr.z_ankle + 0.10, fr.z_ankle, p.z)
        notes["digitigrade"] = dg
    sl = sh.get("stoop_legs")
    if sl:
        kf = float(sl.get("knee_fwd_m", 0.05))
        for v in bm.verts:
            p = v.co
            if fr.z_ankle < p.z < fr.z_hip:
                p.y -= kf * math.sin(math.pi * min(1.0, max(0.0, (fr.z_hip - p.z) / (fr.z_hip - fr.z_ankle)))) * 0.9
        notes["stoop_legs"] = sl
    bm.normal_update()
    return notes


# ------------------------------------------------------------------------------------------------ atlas rectangles

class Packer:
    """Shelf packing of the panel lane of the atlas strip: a size class per piece, one rectangle per piece (or per colour for small ones)."""
    SIZES = {"s": (0.045, 0.050), "m": (0.075, 0.085), "l": (0.130, 0.085), "xl": (0.205, 0.085)}

    def __init__(self, k: float = 1.0, u0: float = PANEL_U0) -> None:
        self.k = k                                                       # the forge shrinks every rectangle a little when a dressed body overflows the lane
        self.u0 = u0
        self.x = u0
        self.y = PANEL_V0
        self.row_h = 0.0
        self.by_key: dict = {}

    def start_above(self, v: float) -> None:
        """The body's own panels (apron, tabard, pouch, scabbard) keep the lane below v; the pieces are packed over them."""
        self.y = max(self.y, v)

    def take(self, size: str, share: str | None = None) -> tuple[float, float, float, float]:
        if share is not None and share in self.by_key:
            return self.by_key[share]
        w, h = (c * self.k for c in self.SIZES[size])
        if self.x + w > PANEL_U1 + 1e-6:
            self.x = self.u0
            self.y += self.row_h
            self.row_h = 0.0
        if self.y + h > PANEL_V1 + 1e-6:
            raise RuntimeError("panel lane full: use smaller size classes (%s)" % size)
        r = (self.x + 0.003, self.y + 0.003, w - 0.006, h - 0.006)
        self.x += w
        self.row_h = max(self.row_h, h)
        if share is not None:
            self.by_key[share] = r
        return r


def squeeze_panels(kit: gk.Kit) -> float:
    """Moves everything that already uses the panel lane into its lower part, so that no piece is painted over an apron or a pouch. Returns the first free v."""
    u0, u1 = gk.LANES["panel"]
    keep = 0.38
    found = False
    for f in kit.bm.faces:
        uvs = [lo[kit.uv0].uv for lo in f.loops]
        if all(uv[0] >= u0 - 1e-6 and uv[1] >= gk.STRIP_V0 - 1e-6 for uv in uvs):
            found = True
            for lo in f.loops:
                u, v = lo[kit.uv0].uv
                lo[kit.uv0].uv = (u, gk.STRIP_V0 + 0.002 + (v - gk.STRIP_V0) * keep)
    return gk.STRIP_V0 + (gk.STRIP_V1 - gk.STRIP_V0) * keep + 0.006 if found else 0.0


class Pieces:
    def __init__(self, kit: gk.Kit, fr, rec: dict, dm: dict) -> None:
        self.kit = kit
        self.fr = fr
        self.rec = rec
        self.dm = dm
        self.bm = kit.bm
        self.pack = Packer(float(rec.get("pack_k", 1.0)), self.lane_start())
        self.seed = float(rec.get("seed", 1))
        self.cols = {k: gk_hex(v) for k, v in rec["colours"].items()}
        self.tris = 0
        self._mark: set = set()
        self.hair_verts: set = set()                                     # what hangs from the head: nothing else may rest on it
        self.notes: dict = {}

    # ------------------------------------------------------------------------------------ bookkeeping
    def lane_start(self) -> float:
        """`wide_lane`: a body without a kit hat or hood leaves the head lane of the strip empty; its pieces then have both lanes and keep their size."""
        if not self.rec.get("wide_lane"):
            return PANEL_U0
        a, b = gk.LANES["head"]
        for f in self.bm.faces:
            for lo in f.loops:
                u, v = lo[self.kit.uv0].uv
                if a + 0.001 < u < b - 0.001 and v > gk.STRIP_V0:
                    raise AssertionError("wide_lane: the head lane is already in use")
        return a + 0.005

    def colour(self, key: str | None, default: str = "tunic") -> tuple:
        return self.cols.get(key or default, self.cols[default])

    def begin(self) -> None:
        self._mark = set(self.bm.faces)

    def fresh(self) -> list:
        """The vertices of the faces made since begin()."""
        return list({v for f in self.bm.faces if f not in self._mark for v in f.verts})

    def end(self, size: str, share: str | None = None, bone: str | None = None, seg: int | None = None, plain: bool = False) -> int:
        """Moves the UVs of the faces made since begin() into a rectangle of the panel lane; fixes weights to a bone; sets the segment."""
        kit = self.kit
        new = [f for f in self.bm.faces if f not in self._mark]
        if not new:
            return 0
        groups: dict = {}
        for f in new:
            c = tuple(round(x, 3) for x in f.verts[0][kit.col])
            groups.setdefault(c, []).append(f)
        main = max(groups, key=lambda c: len(groups[c]))
        for c, fs in groups.items():                  # one rectangle per colour, so two colours of a piece never paint over one another
            rect = self.pack.take(size if c == main else "s", c)
            us = [lo[kit.uv0].uv[0] for f in fs for lo in f.loops]
            vs = [lo[kit.uv0].uv[1] for f in fs for lo in f.loops]
            u0, u1, v0, v1 = min(us), max(us), min(vs), max(vs)
            du, dv = max(1e-6, u1 - u0), max(1e-6, v1 - v0)
            for f in fs:
                for lo in f.loops:
                    a, b = lo[kit.uv0].uv
                    lo[kit.uv0].uv = (rect[0] + rect[2] * (a - u0) / du, rect[1] + rect[3] * (b - v0) / dv)
        if bone or seg is not None:
            verts = {v for f in new for v in f.verts}
            for v in verts:
                if bone:
                    kit.set_weights(v, {bone: 1.0})
            for f in new:
                if seg is not None:
                    f[kit.force] = seg + 1
        n = len(new) * 1                                                     # quads were counted by the kit; this is the triangle estimate of what we added
        return n

    def seg_of(self, p: Vector) -> int:
        return self.fr.seg(p)

    # ------------------------------------------------------------------------------------ primitives
    def blob(self, centre: Vector, radii: tuple, rot: Matrix | None, colour: tuple, wear: float = 0.3, u: int = 8, v: int = 5,
             bone: str | None = None, seg: int | None = None, noise: float = 0.0) -> list:
        bm = self.bm
        kit = self.kit
        res = bmesh.ops.create_uvsphere(bm, u_segments=u, v_segments=v, radius=1.0)
        verts = res["verts"]
        rot = rot if rot is not None else Matrix.Identity(3)
        sg = self.seg_of(centre) if seg is None else seg
        for i, vt in enumerate(verts):
            lp = vt.co.copy()
            k = 1.0 + noise * (hash01(i, self.seed + centre.x * 9 + centre.z * 5) - 0.5)
            vt.co = centre + rot @ Vector((lp.x * radii[0] * k, lp.y * radii[1] * k, lp.z * radii[2] * k))
            vt[kit.col] = colour
            vt[kit.wear] = wear
            if bone:
                kit.set_weights(vt, {bone: 1.0})
            else:
                kit.copy_weights(vt)
        faces = list({f for vt in verts for f in vt.link_faces})
        for f in faces:
            f[kit.force] = sg + 1
            f.smooth = True
            for lo in f.loops:
                lp = (lo.vert.co - centre)
                lo[kit.uv0].uv = (gk.LANES["panel"][0] + 0.5 * (1 + lp.x * 3.0) * 0.02, gk.STRIP_V0 + 0.5 * (1 + lp.z * 3.0) * 0.02)
        kit.extra_tris += sum(len(f.verts) - 2 for f in faces)
        return faces

    def tube(self, path: list, radii: list, colour: tuple, wear: float = 0.3, ring_n: int = 6, seg: int | None = None, close: bool = True,
             bone: str | None = None, up: Vector = Vector((0, 0, 1))) -> None:
        kit = self.kit
        path = list(path)
        radii = list(radii)
        if close:
            d0 = (path[0] - path[1]).normalized()
            d1 = (path[-1] - path[-2]).normalized()
            path = [path[0] + d0 * 0.002] + path + [path[-1] + d1 * 0.002]
            radii = [0.0006] + radii + [0.0006]
        rings = []
        for i, c in enumerate(path):
            a = path[min(i + 1, len(path) - 1)] - path[max(i - 1, 0)]
            t = a.normalized()
            ref = up if abs(t.dot(up)) < 0.95 else Vector((1, 0, 0))
            s = t.cross(ref).normalized()
            n = t.cross(s).normalized()
            rings.append([c + (s * math.cos(2 * math.pi * k / ring_n) + n * math.sin(2 * math.pi * k / ring_n)) * radii[i] for k in range(ring_n)])
        sg = self.seg_of(path[len(path) // 2]) if seg is None else seg
        faces = kit.loft(rings, sg, colour, wear, "panel", weights=None)
        bmesh.ops.recalc_face_normals(self.bm, faces=[f for f in faces if f.is_valid])
        if bone:
            for f in faces:
                for vt in f.verts:
                    kit.set_weights(vt, {bone: 1.0})

    def beam(self, a: Vector, b: Vector, w: float, d: float, colour: tuple, wear: float = 0.4, bone: str | None = None, seg: int | None = None,
             roll_up: Vector = Vector((0, 1, 0))) -> None:
        kit = self.kit
        axis = (b - a)
        ln = axis.length
        z = axis.normalized()
        x = roll_up.cross(z)
        if x.length < 1e-4:
            x = Vector((1, 0, 0)).cross(z)
        x.normalize()
        y = z.cross(x).normalized()
        rot = Matrix((x, y, z)).transposed()
        mid = (a + b) * 0.5
        sg = self.seg_of(mid) if seg is None else seg
        before = set(self.bm.verts)                            # new vertices may fill freed places: the last of the list are not always the new ones
        kit.box(mid, Vector((w, d, ln)), rot, sg, colour, wear, "panel")
        if bone:
            for v in [q for q in self.bm.verts if q not in before]:
                kit.set_weights(v, {bone: 1.0})

    def drape(self, z_top: float, z_hem: float, centre_deg: float, span_deg: float, colour: tuple, off_top: float, off_hem: float, rag: float,
              cols: int = 14, rows: int = 4, seg: int | None = None, tilt: float = 0.0, seed_k: float = 1.0, sway: float = 0.02,
              weights: dict | None = None, rx_k: float = 1.0, ry_k: float = 1.0, swing: float = 0.0, clear: float = 0.0) -> None:
        """A cloth sheet standing off the trunk from z_top to a ragged hem, over an arc of the trunk's ellipse (span 360 = a closed cowl or gown)."""
        kit = self.kit
        full = span_deg >= 359.0
        span = math.radians(span_deg)
        start = math.radians(centre_deg) - span / 2
        n = cols if not full else cols
        rings = []
        for k in range(rows + 1):
            t = k / rows
            ring = []
            for i in range(n):
                th = start + span * (i / n if full else i / max(1, n - 1))
                hem = z_hem + rag * (0.6 * (hash01(i, self.seed, seed_k) - 0.5) * 2.0 + (0.8 if hash01(i * 3.1, self.seed, seed_k) > 0.8 else 0.0) * -1.0)
                z = z_top + (hem - z_top) * t
                cx, cy, ax, ay = kit.section(min(max(z, 0.9), self.fr.z_neck - 0.02), band=0.02, xmax=0.30)
                ax, ay = max(ax, 0.13) * rx_k, max(ay, 0.09) * ry_k
                off = off_top + (off_hem - off_top) * t ** 1.3
                off += sway * math.sin(4.0 * th + self.seed + t * 2.0) * t
                ring.append(Vector((cx + (ax + off) * math.cos(th), cy + (ay + off) * math.sin(th) + tilt * t, z)))
            rings.append(ring)
        if clear > 0.0:
            self._clear_of_body(rings, start, span / max(1, n - 1), clear)
        faces = kit.loft(rings, 2 if seg is None else seg, colour, lambda k, i: 0.2 + 0.5 * (k / rows) ** 2, "panel", wrap=full, weights=None, double=not full)
        if weights:
            pass
        if swing > 0.0 and clear > 0.0 and kit.gown:
            # over a gown the cloak moves exactly as the gown does, or a stride drives one through the other
            for v in {v for f in faces for v in f.verts if v.co.z < kit.gown["top"]}:
                kit.set_weights(v, kit.gown["weights"](v.co, 0, 0))
        elif swing > 0.0:
            # a long cloak must not hang on one leg: below the waist it follows both thighs, the nearer one more, on top of the hips
            for v in {v for f in faces for v in f.verts if v.co.z < self.fr.z_hip + 0.10}:
                t = gk.clamp01((self.fr.z_hip + 0.10 - v.co.z) / 0.45) * swing
                side = gk.clamp01(0.5 + v.co.x / 0.40)
                kit.set_weights(v, {"pelvis": 1.0 - t, "thigh_l": t * side, "thigh_r": t * (1.0 - side)})

    def _clear_of_body(self, rings: list, start: float, step: float, clear: float) -> None:
        """Pushes an open drape outward until its flat panels, not only their corners, lie `clear` metres outside the trunk and the gown."""
        inner = [v.co for v in self.kit.body_verts if abs(v.co.x) < 0.22 and v.co.z > self.fr.z_hip]
        if self.kit.gown:
            g = self.kit.gown["rings"]
            n = len(g[0])
            for a, b in zip(g, g[1:]):
                for i in range(n):
                    inner += [a[i], (a[i] + b[i]) * 0.5, (a[i] + a[(i + 1) % n]) * 0.5, (b[i] + b[(i + 1) % n]) * 0.5]
            inner += [p for ring in self.kit.gown.get("belt", []) for p in ring]
        cols = len(rings[0])
        cy = sum(p.y for p in inner) / len(inner)
        polar = [(math.atan2(p.y - cy, p.x), math.hypot(p.x, p.y - cy), p.z) for p in inner]
        for _pass in range(12):
            worst = 0.0
            for k in range(len(rings) - 1):
                for i in range(cols - 1):
                    quad = (rings[k][i], rings[k][i + 1], rings[k + 1][i], rings[k + 1][i + 1])
                    ang = [math.atan2(p.y - cy, p.x) for p in quad]
                    ang = [a + 2.0 * math.pi if a < -math.pi / 2 else a for a in ang]
                    a0, a1 = min(ang), max(ang)
                    # the panel's nearest point to the axis lies on a chord between its corners
                    short = 0.0
                    for t in (0.0, 0.25, 0.5, 0.75, 1.0):
                        lo, hi = quad[0].lerp(quad[2], t), quad[1].lerp(quad[3], t)
                        z = lo.z * 0.5 + hi.z * 0.5
                        near = max((r for a, r, zz in polar if a0 <= (a + 2.0 * math.pi if a < -math.pi / 2 else a) <= a1 and abs(zz - z) < 0.06), default=0.0)
                        mid = (lo + hi) * 0.5
                        if near > 0.0:
                            short = max(short, near + clear - math.hypot(mid.x, mid.y - cy))
                    if short > 0.001:
                        worst = max(worst, short)
                        for p in quad:
                            out = Vector((p.x, p.y - cy, 0.0)).normalized()
                            p += out * short * 0.5
            if worst <= 0.001:
                break

    # ------------------------------------------------------------------------------------ limb measuring
    def limb_ring(self, axis: str, side: float, pos: float, n: int, grow: float, jag: float, seed: float) -> list[Vector]:
        """A ring round the arm (axis 'x': pos = |x|) or the leg (axis 'z': pos = z) at `pos`, `grow` metres outside the skin."""
        fr = self.fr
        pts = []
        for v in self.kit.body_verts:
            p = v.co
            if axis == "x":
                if p.x * side > 0 and abs(abs(p.x) - pos) < 0.016 and p.z > fr.z_arm_min - 0.1:
                    pts.append(p)
            else:
                if p.x * side > 0 and abs(p.z - pos) < 0.016 and p.z < fr.z_hip + 0.05:
                    pts.append(p)
        if len(pts) < 3:
            return []
        if axis == "x":
            cy = 0.5 * (max(p.y for p in pts) + min(p.y for p in pts))
            cz = 0.5 * (max(p.z for p in pts) + min(p.z for p in pts))
            ry = 0.5 * (max(p.y for p in pts) - min(p.y for p in pts)) + grow
            rz = 0.5 * (max(p.z for p in pts) - min(p.z for p in pts)) + grow
            ring = []
            for i in range(n):
                th = 2 * math.pi * i / n
                j = 1.0 + jag * (hash01(i, seed + pos * 17) - 0.5)
                ring.append(Vector((side * pos, cy + ry * j * math.cos(th), cz + rz * j * math.sin(th))))
            return ring
        cx = 0.5 * (max(p.x for p in pts) + min(p.x for p in pts))
        cy = 0.5 * (max(p.y for p in pts) + min(p.y for p in pts))
        rx = 0.5 * (max(p.x for p in pts) - min(p.x for p in pts)) + grow
        ry = 0.5 * (max(p.y for p in pts) - min(p.y for p in pts)) + grow
        ring = []
        for i in range(n):
            th = 2 * math.pi * i / n
            j = 1.0 + jag * (hash01(i, seed + pos * 17) - 0.5)
            ring.append(Vector((cx + rx * j * math.cos(th), cy + ry * j * math.sin(th), pos)))
        return ring

    def bandage_limb(self, axis: str, side: float, p0: float, p1: float, colour: tuple, grow: float = 0.008, steps: int = 4, n: int = 8,
                     seed: float = 1.0, jag: float = 0.12) -> None:
        rings = []
        for k in range(steps + 1):
            pos = p0 + (p1 - p0) * k / steps
            g = grow * (1.0 + 0.8 * hash01(k, seed))
            r = self.limb_ring(axis, side, pos, n, g, jag, seed)
            if not r:
                return
            rings.append(r)
        sg = self.seg_of(rings[len(rings) // 2][0])
        self.kit.loft(rings, sg, colour, lambda k, i: 0.5, "panel", weights=None, wrap=True)


# ------------------------------------------------------------------------------------------------ the piece types

def build(kit: gk.Kit, fr, rec: dict, dm: dict) -> dict:
    items = rec.get("pieces") or []
    if not items and not rec.get("gaze"):
        return {}
    P = Pieces(kit, fr, rec, dm)
    P.pack.start_above(squeeze_panels(kit))
    ff.eyeballs(P, rec, dm)
    zn = fr.z_neck
    head_top = dm["head_top"]
    head_h = dm["head_h"]
    out: dict = {}
    big_first = sorted(range(len(items)), key=lambda i: -(Packer.SIZES[items[i].get("size", DEFAULT_SIZE.get(items[i]["type"], "m"))][0] * Packer.SIZES[items[i].get("size", DEFAULT_SIZE.get(items[i]["type"], "m"))][1]))
    for n_item in big_first:
        it = items[n_item]
        typ = it["type"]
        col = P.colour(it.get("key"), it.get("key", "tunic"))
        before = kit.extra_tris
        P.begin()
        size = it.get("size", "m")
        share = it.get("share", it.get("key")) or f"#{n_item}"
        bone = it.get("bone")
        seg = it.get("seg")
        side = {"l": 1.0, "r": -1.0}.get(str(it.get("side", "l")), 1.0)
        sd = float(it.get("seed", n_item + 1))
        if typ == "cowl":
            _cowl(P, it, col, zn, head_top, head_h)
            size = it.get("size", "l")
        elif typ == "cloak":
            z_top = zn - float(it.get("top_drop", 0.03))
            P.drape(z_top, float(it["hem_z"]), float(it.get("centre_deg", 90.0)), float(it.get("span_deg", 240.0)), col,
                    float(it.get("off_top", 0.03)), float(it.get("off_hem", 0.12)), float(it.get("rag", 0.05)), cols=int(it.get("cols", 18)),
                    rows=int(it.get("rows", 5)), tilt=float(it.get("tilt", 0.04)), seed_k=sd, sway=float(it.get("sway", 0.03)),
                    rx_k=float(it.get("rx", 1.1)), ry_k=float(it.get("ry", 1.1)), swing=float(it.get("swing", 0.0)), clear=float(it.get("clear_m", 0.0)))
            size = it.get("size", "xl")
        elif typ == "veil":
            _veil(P, it, col, zn, head_top, head_h)
            size = it.get("size", "xl")
        elif typ == "helm":
            _helm(P, it, col, zn, head_top, head_h)
            size = it.get("size", "m")
        elif typ == "sack":
            _sack(P, it, col, zn, head_top, head_h)
            size = it.get("size", "m")
        elif typ == "pauldron":
            _pauldron(P, it, col, zn, side)
            kit.stiffen(P.fresh(), {gv.plate_bone(rec, "l" if side > 0 else "r"): 1.0})
            size = it.get("size", "s")
        elif typ == "chest":
            _chest(P, it, col, zn)
            kit.stiffen(P.fresh(), gv.CHEST)
            size = it.get("size", "m")
        elif typ == "band":
            _band(P, it, col, zn)
            if it.get("key") == "iron":
                for v in P.fresh():
                    kit.set_weights(v, gv.on_trunk(kit.weights_of(v)))
            size = it.get("size", "s")
        elif typ == "bandages":
            _bandages(P, it, col, fr, sd)
            size = it.get("size", "l")
        elif typ == "growths":
            for k, g in enumerate(it["list"]):
                c = Vector(g["at"])
                r = g.get("r", [0.05, 0.05, 0.05])
                P.blob(c, tuple(r), Matrix.Rotation(math.radians(g.get("rot", 0.0)), 3, "Z"), col, 0.5, 8, 5, noise=float(it.get("noise", 0.25)), seg=P.seg_of(c))
            size = it.get("size", "s")
        elif typ == "tufts":
            _tufts(P, it, col, fr, sd)
            size = it.get("size", "l")
        elif typ == "roots":
            _roots(P, it, col, sd)
            size = it.get("size", "s")
        elif typ == "beam":
            P.beam(Vector(it["a"]), Vector(it["b"]), float(it.get("w", 0.05)), float(it.get("d", 0.05)), col, 0.5, bone, seg)
        elif typ == "cross":
            _cross(P, it, col, bone)
            size = it.get("size", "m")
        elif typ == "whip":
            _whip(P, it, col, fr)
            size = it.get("size", "s")
        elif typ == "bow":
            _bow(P, it, col)
            size = it.get("size", "s")
        elif typ == "quiver":
            _quiver(P, it, col)
            size = it.get("size", "s")
        elif typ == "club":
            _club(P, it, col)
            size = it.get("size", "s")
        elif typ == "axe":
            _axe(P, it, col)
            size = it.get("size", "s")
        elif typ == "torch":
            _torch(P, it, col, fr)
            size = it.get("size", "s")
        elif typ == "scarf":
            ff.scarf(P, it, col, zn)
            size = it.get("size", "m")
        elif typ == "eyehood":
            ff.eyehood(P, it, col, zn, head_top)
            size = it.get("size", "xl")
        elif typ in ("hair", "beard", "coif", "caped_hood"):
            getattr(hf, typ)(P, it, col, zn, head_top)
            size = it.get("size", "l")
        elif typ in ("neck_folds", "felt_hat"):
            getattr(hf, typ)(P, it, col, zn, head_top)
            size = it.get("size", "m")
        elif typ == "oversleeve":
            hf.oversleeve(P, it, col, fr)
            size = it.get("size", "m")
        elif typ == "collar":
            ff.collar(P, it, col, zn)
            size = it.get("size", "m")
        elif typ == "stitches":
            ff.stitched_mouth(P, it, col)
            size = it.get("size", "s")
        elif typ == "jawtie":
            ff.jaw_tie(P, it, col, zn, head_top)
            size = it.get("size", "m")
        elif typ == "tusks":
            _tusks(P, it, col, zn, head_h)
            size = it.get("size", "s")
        elif typ == "spines":
            _spines(P, it, col, fr)
            size = it.get("size", "s")
        elif typ == "fingers":
            _fingers(P, it, col, fr)
            size = it.get("size", "s")
        elif typ == "strips":
            _strips(P, it, col, fr, sd)
            size = it.get("size", "l")
        elif typ == "headwrap":
            _headwrap(P, it, col, zn, head_top, head_h, sd)
            size = it.get("size", "m")
        elif typ == "hooks":
            _hooks(P, it, col)
            size = it.get("size", "s")
        elif typ == "rope":
            _rope(P, it, col)
            size = it.get("size", "s")
        elif typ == "hat":
            _hat(P, it, col, zn, head_top, head_h)
            size = it.get("size", "m")
        elif typ == "shield":
            _shield(P, it, col, fr)
            size = it.get("size", "m")
        elif typ == "flail":
            _flail(P, it, col, fr)
            size = it.get("size", "s")
        elif typ == "yoke":
            _yoke(P, it, col, zn)
            size = it.get("size", "m")
        elif typ == "tabard":
            _tabard(P, it, col, zn)
            size = it.get("size", "l")
        elif typ == "blades":
            _blades(P, it, col, fr, sd)
            size = it.get("size", "m")
        else:
            raise RuntimeError("unknown piece type " + typ)
        P.end(it.get("size", DEFAULT_SIZE.get(typ, "m")), share, bone if typ in ("beam",) and bone else None, seg)
        out[f"{n_item}_{typ}"] = kit.extra_tris - before
    if any(it["type"] == "cloak" and it.get("clear_m") for it in items):
        _draw_in_back(kit, fr)
    out["pieces_total"] = sum(out.values())
    return out


BACK_DRAWN_IN = 0.55                    # share of its depth the back gives up under a cloak


def _draw_in_back(kit: gk.Kit, fr) -> None:
    """The back under a cloak is never seen, and a runner's shoulder blades push through the cloth: it is drawn in. After all pieces, which are measured on it."""
    top, low = fr.z_neck - 0.03, fr.z_hip - 0.02
    moves = []
    for v in kit.body_verts:
        if not v.is_valid or not low < v.co.z < top or abs(v.co.x) > 0.20:
            continue
        cx, cy, ax, _ay = kit.section(v.co.z)
        if v.co.y <= cy:
            continue
        side = 1.0 - gk.smooth(0.72, 1.05, abs(v.co.x - cx) / max(ax, 0.01))
        moves.append((v, (v.co.y - cy) * BACK_DRAWN_IN * side * gk.smooth(top, top - 0.05, v.co.z)))
    for v, by in moves:
        v.co.y -= by


DEFAULT_SIZE = {"neck_folds": "l", "felt_hat": "m", "oversleeve": "m", "hair": "l", "beard": "m", "coif": "m", "caped_hood": "xl", "cowl": "l", "cloak": "xl", "veil": "xl", "helm": "m", "sack": "m", "pauldron": "s", "chest": "m", "band": "s", "bandages": "l",
                "growths": "s", "tufts": "l", "beam": "s", "cross": "m", "whip": "s", "bow": "s", "quiver": "s", "club": "s", "axe": "s",
                "torch": "s", "tusks": "s", "spines": "s", "fingers": "s", "strips": "l", "headwrap": "m", "hooks": "s", "rope": "s", "hat": "m", "shield": "m", "flail": "s", "yoke": "m", "tabard": "l", "blades": "m"}


def _head_axes(P: Pieces, z: float, xmax: float = 0.2) -> tuple:
    return P.kit.section(z, band=0.014, xmax=xmax)


def _cowl(P: Pieces, it: dict, col: tuple, zn: float, head_top: float, head_h: float) -> None:
    """A pointed hood that stands round the head and falls on the shoulders; open at the front by `open_deg`."""
    kit = P.kit
    peak = float(it.get("peak_m", 0.12))
    lean = float(it.get("lean_m", 0.06))
    open_deg = float(it.get("open_deg", 70.0))
    span = math.radians(360.0 - open_deg)
    start = math.radians(-90.0) + math.radians(open_deg) / 2     # the gap is at the front (th = -90 deg, towards -Y)
    n = int(it.get("cols", 14))
    zs = [head_top + peak, head_top + 0.01, zn + 0.62 * head_h, zn + 0.25 * head_h, zn - 0.01, zn - float(it.get("fall_m", 0.16))]
    grow = it.get("grow", [0.0, 0.040, 0.050, 0.045, 0.06, 0.13])
    rings = []
    for k, z in enumerate(zs):
        cx, cy, ax, ay = kit.section(min(z, head_top - 0.01) if z > zn + 0.02 else z, band=0.016, xmax=0.2 if z > zn + 0.02 else 0.30)
        if k == 0:
            ax, ay = 0.010, 0.010
            cy += lean
        elif k == 1:
            ax, ay = max(ax, 0.07) * 0.9, max(ay, 0.08) * 0.9
            cy += lean * 0.4
        ring = []
        for i in range(n):
            th = start + span * i / (n - 1)
            g = grow[k]
            jag = 0.018 * (hash01(i, P.seed, 2.0) - 0.5) * (k / 5.0)
            ring.append(Vector((cx + (ax * (1.15 if k >= 4 else 1.0) + g + jag) * math.cos(th), cy + (ay + g + jag) * math.sin(th) + (0.02 if k == 0 else 0.0),
                                z - (0.03 * hash01(i, P.seed, 3.0) if k == 5 else 0.0))))
        rings.append(ring)
    faces = kit.loft(rings, 1, col, lambda k, i: 0.25 + 0.2 * k / 5, "panel", wrap=False, weights=None, double=True)
    if it.get("closed"):
        ff.close_crown(kit, faces[:n - 1], 0.004, wrap=False)


def _veil(P: Pieces, it: dict, col: tuple, zn: float, head_top: float, head_h: float) -> None:
    """A long veil: closed over the head, hanging to the knees, widening from the shoulders."""
    kit = P.kit
    n = int(it.get("cols", 14))
    zs = [head_top + 0.025, zn + 0.60 * head_h, zn + 0.1 * head_h, zn - 0.14, zn - 0.45, float(it.get("hem_z", 0.55))]
    gr = it.get("grow", [0.0, 0.035, 0.040, 0.09, 0.15, 0.20])
    rings = []
    for k, z in enumerate(zs):
        zz = min(z, head_top - 0.01) if z > zn + 0.02 else max(z, 0.9)
        cx, cy, ax, ay = kit.section(zz, band=0.02, xmax=0.2 if z > zn + 0.02 else 0.30)
        if k == 0:
            ax, ay = 0.03, 0.03
        ring = []
        for i in range(n):
            th = 2 * math.pi * i / n
            g = gr[k] + (0.015 * (hash01(i, P.seed, 2.0) - 0.5) if k >= 4 else 0.0)
            drop = 0.05 * hash01(i, P.seed, 5.0) if k == 5 else 0.0
            back = 0.04 * (k / 5.0) * (1 if math.sin(th) > 0 else 0.3)
            ring.append(Vector((cx + (max(ax, 0.07) + g) * math.cos(th), cy + (max(ay, 0.08) + g) * math.sin(th) + back, z - drop)))
        rings.append(ring)
    if it.get("from_neck"):                                              # the head stays bare or wrapped on its own
        rings = rings[2:]
    kit.loft(rings, 1, col, lambda k, i: 0.15 + 0.3 * k / 5, "panel", weights=None, wrap=True)


def _helm(P: Pieces, it: dict, col: tuple, zn: float, head_top: float, head_h: float) -> None:
    kit = P.kit
    n = 12
    brim = float(it.get("brim_m", 0.0))
    z_low = P.dm["face"]["eye_z"] + float(it.get("above_eyes_m", 0.030))       # a rim on the brow, never over the eyes
    top = head_top + float(it.get("crown_m", 0.04))
    zs = [top, top - 0.012, top - 0.042, max(zn + 0.80 * head_h, z_low + 0.02), z_low]      # a round dome over a straight wall
    rings = []
    grows = [0.0, -0.028, 0.012, 0.028, 0.030]
    for k, z in enumerate(zs):
        cx, cy, ax, ay = kit.section(zs[3] if k < 4 else z_low, band=0.014, xmax=0.2)
        if k == 0:
            ax, ay = 0.012, 0.012
        ring = []
        for i in range(n):
            th = 2 * math.pi * i / n
            ring.append(Vector((cx + ((max(ax, 0.06) if k else ax) + grows[k]) * math.cos(th), cy + ((max(ay, 0.07) if k else ay) + grows[k]) * math.sin(th), z)))
        rings.append(ring)
    if brim > 0:
        cx, cy, ax, ay = kit.section(z_low, band=0.014, xmax=0.2)
        rings.append([Vector((cx + (max(ax, 0.06) + 0.03 + brim) * math.cos(2 * math.pi * i / n), cy + (max(ay, 0.07) + 0.03 + brim) * math.sin(2 * math.pi * i / n), z_low - 0.015))
                      for i in range(n)])
    faces = kit.loft(rings, 1, col, 0.35, "panel", weights=None, wrap=True)
    if it.get("closed"):
        ff.close_crown(kit, faces[:n], 0.002)
    if it.get("nasal", True):
        cx, cy, ax, ay = kit.section(zn + 0.60 * head_h, band=0.014, xmax=0.2)
        kit.box(Vector((cx, cy - ay - 0.040, zn + 0.58 * head_h)), Vector((0.018, 0.012, 0.115)), Matrix.Identity(3), 1, col, 0.3, "panel")
    if it.get("crest", False):
        kit.box(Vector((0, 0, head_top + 0.045)), Vector((0.012, 0.20, 0.06)), Matrix.Identity(3), 1, P.colour(it.get("crest_key"), it.get("key", "tunic")), 0.3, "panel")


def _sack(P: Pieces, it: dict, col: tuple, zn: float, head_top: float, head_h: float) -> None:
    kit = P.kit
    n = 12
    zs = [head_top + float(it.get("top_m", 0.07)), head_top - 0.01, zn + 0.6 * head_h, zn + 0.1 * head_h, zn - 0.03]
    gr = [0.0, 0.045, 0.050, 0.042, 0.030]
    rings = []
    for k, z in enumerate(zs):
        cx, cy, ax, ay = kit.section(min(z, head_top - 0.012), band=0.014, xmax=0.2)
        if k == 0:
            ax, ay = 0.02, 0.02
        ring = []
        for i in range(n):
            th = 2 * math.pi * i / n
            j = 0.012 * (hash01(i, P.seed, 4.0) - 0.5)
            ring.append(Vector((cx + (max(ax, 0.06) + gr[k] + j) * math.cos(th), cy + (max(ay, 0.07) + gr[k] + j) * math.sin(th) + (0.03 if k == 0 else 0.0), z)))
        rings.append(ring)
    kit.loft(rings, 1, col, 0.5, "panel", weights=None, wrap=True)


def _pauldron(P: Pieces, it: dict, col: tuple, zn: float, side: float) -> None:
    fr = P.fr
    r = it.get("r", [0.13, 0.11, 0.06])
    c = Vector((side * float(it.get("x", fr.x_shoulder - 0.01)), float(it.get("y", 0.0)), zn - float(it.get("drop", 0.075))))
    rot = Matrix.Rotation(math.radians(side * float(it.get("roll_deg", -22.0))), 3, "Y")
    P.blob(c, tuple(r), rot, col, 0.4, 10, 5, seg=3 if side > 0 else 6)
    if it.get("spike"):
        d = Vector((side * 0.6, 0.0, 1.0)).normalized()
        P.tube([c + d * 0.03, c + d * 0.10, c + d * 0.19], [0.020, 0.012, 0.0025], P.colour(it.get("spike_key"), it.get("key", "tunic")), 0.3, 5, seg=0 if False else (3 if side > 0 else 6))


def _chest(P: Pieces, it: dict, col: tuple, zn: float) -> None:
    fr = P.fr
    z0 = float(it.get("z", zn - 0.24))
    cx, cy, ax, ay = P.kit.section(z0, band=0.03)
    P.blob(Vector((cx, cy - ay * 0.55, z0)), (ax * 1.05, ay * 0.62, 0.15), None, col, 0.4, 10, 6, seg=0)
    if it.get("back"):
        P.blob(Vector((cx, cy + ay * 0.55, z0)), (ax * 1.05, ay * 0.62, 0.15), None, col, 0.4, 10, 6, seg=0)


def _band(P: Pieces, it: dict, col: tuple, zn: float) -> None:
    """A strap across the chest, or a belt of ropes: a loft ring tilted."""
    kit = P.kit
    n = 14
    z0 = float(it.get("z", zn - 0.30))
    tilt = float(it.get("tilt_m", 0.18))
    w = float(it.get("w", 0.05))
    rings = []
    for k in (0, 1):
        ring = []
        for i in range(n):
            th = 2 * math.pi * i / n
            cx, cy, ax, ay = kit.section(z0, band=0.03)
            z = z0 + tilt * math.cos(th + 0.5) * 0.5 - (w if k else 0.0)
            ring.append(Vector((cx + (ax + 0.016) * math.cos(th), cy + (ay + 0.016) * math.sin(th), z)))
        rings.append(ring)
    kit.loft(rings, 0, col, 0.4, "panel", weights=None, wrap=True)


def _bandages(P: Pieces, it: dict, col: tuple, fr, sd: float) -> None:
    for j, spec in enumerate(it["list"]):
        axis = spec["axis"]
        side = 1.0 if spec.get("side", "l") == "l" else -1.0
        P.bandage_limb(axis, side, float(spec["p0"]), float(spec["p1"]), col, float(spec.get("grow", 0.008)), int(spec.get("steps", 4)), 8, sd + j, float(spec.get("jag", 0.14)))


def _tufts(P: Pieces, it: dict, col: tuple, fr, sd: float) -> None:
    """Blades of straw or rags radiating from anchor points: each a two-ring strip."""
    kit = P.kit
    for a_i, a in enumerate(it["anchors"]):
        at = Vector(a["at"])
        d0 = Vector(a.get("dir", [0, 0, -1])).normalized()
        cnt = int(a.get("count", 6))
        L = float(a.get("len", 0.25))
        spread = float(a.get("spread", 0.6))
        for k in range(cnt):
            h1, h2, h3 = hash01(k + a_i * 7, sd), hash01(k + a_i * 7, sd, 2.3), hash01(k + a_i * 7, sd, 4.1)
            ang = 2 * math.pi * h1
            perp1 = d0.cross(Vector((0, 0, 1)) if abs(d0.z) < 0.9 else Vector((1, 0, 0))).normalized()
            perp2 = d0.cross(perp1)
            d = (d0 + (perp1 * math.cos(ang) + perp2 * math.sin(ang)) * spread * (0.4 + h2)).normalized()
            ln = L * (0.6 + 0.8 * h3)
            wd = float(it.get("width_m", 0.016)) * (0.7 + 0.8 * h2)
            edge = d.cross(Vector((0, 1, 0)) if abs(d.y) < 0.9 else Vector((1, 0, 0))).normalized() * wd
            rings = []
            for s in range(4):
                t = s / 3
                droop = Vector((0, 0, -0.10 * ln * t * t))
                c = at + d * ln * t + droop
                taper = 1.0 - 0.8 * t
                rings.append([c - edge * taper, c + edge * taper])
            sg = P.seg_of(at)
            bones = a.get("bones")                         # {bone: weight}: the whole tuft moves as one piece, it never stretches between two legs
            hold = (lambda p, kk, ii, h=bones: h) if bones else None
            kit.loft(rings, sg, col, lambda kk, ii: 0.5, "panel", wrap=False, weights=hold, double=True)


def _roots(P: Pieces, it: dict, col: tuple, sd: float) -> None:
    """Thin bent roots, or the loose end of a cord, that creep over cloth or skin: every point is laid on the surface and takes the weights of the very spot it lies on, so none can
    stand off like a spike. Hair is no ground for them: it hangs and moves with the head."""
    kit = P.kit
    kit.bm.verts.index_update()
    hanging = {v.index for v in P.hair_verts}
    solid = kit.bm.copy()
    bmesh.ops.delete(solid, geom=[v for v in solid.verts if v.index in hanging], context="VERTS")
    solid.faces.ensure_lookup_table()
    tree = BVHTree.FromBMesh(solid)
    held = solid.verts.layers.deform.active
    names = {i: n for n, i in kit.gi.items()}

    def ground(p: Vector) -> dict:
        """Bone weights of the surface at the spot nearest to p."""
        loc, _n, i, _d = tree.find_nearest(p)
        out: dict = {}
        for v, k in zip(solid.faces[i].verts, poly_3d_calc([v.co for v in solid.faces[i].verts], loc)):
            for g, w in v[held].items():
                out[names[g]] = out.get(names[g], 0.0) + w * k
        return out

    r0 = float(it.get("r_m", 0.005))
    thin = float(it.get("taper", 0.7))                                           # a root thins out, a cord does not
    steps = int(it.get("steps", 5))
    for a_i, a in enumerate(it["list"]):
        d0 = Vector(a.get("dir", [0, 0, -1])).normalized()
        for k in range(int(a.get("count", 2))):
            h = [hash01(k + a_i * 7, sd, c) for c in (0.0, 1.7, 2.3, 4.1)]
            p, n, _i, _d = tree.find_nearest(Vector(a["at"]) + Vector((h[0] - 0.5, h[1] - 0.5, 0.0)) * float(a.get("spread_m", 0.06)))
            step = float(a.get("len", 0.18)) * (0.7 + 0.6 * h[2]) / steps
            path, radii, up = [], [], []
            for s in range(steps + 1):
                r = r0 * (1.0 - thin * s / steps)
                path.append(p + n * r * 0.6)
                radii.append(r)
                up.append(n.copy())
                side = n.cross(d0)
                d = d0 + side * 0.9 * math.sin(2.1 * s + 6.28 * h[3])            # it bends to and fro on its way
                d = (d - n * d.dot(n)).normalized()
                p, n, _i, _d = tree.find_nearest(p + d * step)
            for _pass in range(4):                                               # between two points it must not dive under a rounded arm
                for s in range(steps):
                    sunk = 0.0
                    for u in (0.25, 0.5, 0.75):
                        q = path[s].lerp(path[s + 1], u)
                        loc, nrm, _i, _d = tree.find_nearest(q)
                        sunk = max(sunk, -(q - loc).dot(nrm))
                    for e in (s, s + 1):
                        path[e] += up[e] * min(sunk, 0.004)
            before = set(kit.bm.verts)
            P.tube(path, radii, col, 0.4, 4)
            for v in kit.bm.verts:
                if v not in before:
                    axis = min((path[s].lerp(path[s + 1], u / 4) for s in range(steps) for u in range(5)), key=lambda q: (q - v.co).length_squared)
                    kit.set_weights(v, ground(axis))
    solid.free()


def _strips(P: Pieces, it: dict, col: tuple, fr, sd: float) -> None:
    """Hanging cloth strips from given anchor points (shroud ends, loincloths, cords)."""
    _tufts(P, {**it, "width_m": it.get("width_m", 0.03)}, col, fr, sd)


def _cross(P: Pieces, it: dict, col: tuple, bone: str | None) -> None:
    """A large wooden cross: upright and cross-arm as hewn boxes (a little off square), with lashings."""
    foot = Vector(it["foot"])
    top = Vector(it["top"])
    arm_z = float(it.get("arm_t", 0.72))
    half = float(it.get("arm_half", 0.5))
    w = float(it.get("w", 0.11))
    d = float(it.get("d", 0.07))
    up = (top - foot)
    across = Vector(it.get("across", [1, 0, 0])).normalized()
    centre = foot + up * arm_z
    P.beam(foot, top, w, d, col, 0.5, bone, 0, roll_up=across)
    P.beam(centre - across * half, centre + across * half, w * 0.9, d, col, 0.5, bone, 0, roll_up=up.normalized())
    lash = P.colour(it.get("lash_key"), it.get("key", "tunic"))
    for sgn in (0.0,):
        P.beam(centre - up.normalized() * 0.03, centre + up.normalized() * 0.03, w * 1.12, d * 1.25, lash, 0.7, bone, 0, roll_up=across)


def _whip(P: Pieces, it: dict, col: tuple, fr) -> None:
    """Handle in the right hand and a lash of three cords hanging and trailing."""
    side = -1.0 if it.get("side", "r") == "r" else 1.0
    hand = Vector((side * (fr.x_wrist + 0.07), fr.arm_axis[1], fr.arm_axis[0]))
    bone = "hand_r" if side < 0 else "hand_l"
    P.tube([hand + Vector((side * -0.05, 0, 0)), hand + Vector((side * 0.07, 0, 0))], [0.014, 0.014], col, 0.3, 6, bone=bone)
    cord = P.colour(it.get("cord_key"), it.get("key", "tunic"))
    for k in range(int(it.get("cords", 3))):
        h = hash01(k, P.seed)
        base = hand + Vector((side * 0.07, 0, 0))
        pts = [base]
        for s in range(1, 7):
            t = s / 6
            pts.append(base + Vector((side * (0.03 + 0.05 * h) * t, 0.04 * math.sin(t * 5 + k) * (1 - t * 0.2), -float(it.get("len_m", 0.9)) * t)))
        P.tube(pts, [0.009 * (1 - 0.7 * i / 6) for i in range(7)], cord, 0.5, 4, bone=bone, close=True)


def _bow(P: Pieces, it: dict, col: tuple) -> None:
    """A bow slung across the back, with its string."""
    c = Vector(it.get("at", [0.0, 0.17, 1.15]))
    L = float(it.get("len_m", 1.05))
    ang = math.radians(float(it.get("tilt_deg", 28.0)))
    ax = Vector((math.sin(ang), 0, math.cos(ang)))
    side = Vector((0, 1, 0))
    pts = []
    for i in range(9):
        t = i / 8 - 0.5
        pts.append(c + ax * (L * t) + side * (0.10 * (1 - (2 * t) ** 2)))
    P.tube(pts, [0.010, 0.014, 0.017, 0.019, 0.020, 0.019, 0.017, 0.014, 0.010], col, 0.4, 5, bone="spine_02")
    cord = P.colour(it.get("cord_key"), it.get("key", "tunic"))
    P.tube([pts[0], pts[-1]], [0.003, 0.003], cord, 0.3, 4, bone="spine_02")


def _quiver(P: Pieces, it: dict, col: tuple) -> None:
    c = Vector(it.get("at", [-0.10, 0.17, 1.20]))
    tilt = Vector((0.25, 0.0, 1.0)).normalized()
    P.tube([c - tilt * 0.30, c, c + tilt * 0.26], [0.045, 0.055, 0.050], col, 0.5, 7, bone="spine_02")
    fl = P.colour(it.get("fletch_key"), it.get("key", "tunic"))
    for k in range(4):
        h = hash01(k, P.seed)
        top = c + tilt * 0.27 + Vector((0.025 * (h - 0.5), 0.02 * (hash01(k, P.seed, 3.0) - 0.5), 0))
        P.tube([top, top + tilt * 0.10], [0.004, 0.003], fl, 0.2, 3, bone="spine_02")


def _club(P: Pieces, it: dict, col: tuple) -> None:
    c = Vector(it.get("at", [0.20, -0.05, 0.92]))
    d = Vector(it.get("dir", [0.35, -0.15, -1.0])).normalized()
    L = float(it.get("len_m", 0.72))
    pts = [c - d * L * 0.5 + d * L * i / 5 for i in range(6)]
    P.tube(pts, [0.016, 0.018, 0.024, 0.034, 0.046, 0.050][::-1] if it.get("head_up", False) else [0.016, 0.018, 0.024, 0.034, 0.046, 0.050], col, 0.5, 7, bone="pelvis")


def _axe(P: Pieces, it: dict, col: tuple) -> None:
    c = Vector(it.get("at", [0.0, 0.18, 1.0]))
    d = Vector(it.get("dir", [0.45, 0.0, 1.0])).normalized()
    L = float(it.get("len_m", 0.80))
    bone = it.get("bone", "spine_02")
    pts = [c - d * L * 0.5 + d * L * i / 4 for i in range(5)]
    P.tube(pts, [0.016] * 5, col, 0.5, 5, bone=bone)
    head_c = c + d * L * 0.5 - d * 0.07
    blade = P.colour(it.get("blade_key"), it.get("key", "tunic"))
    P.blob(head_c + Vector((0.06 * (1 if d.x >= 0 else -1), 0, 0)), (0.075, 0.016, 0.085), Matrix.Rotation(math.radians(15), 3, "Y"), blade, 0.3, 8, 4, bone=bone)


def _torch(P: Pieces, it: dict, col: tuple, fr) -> None:
    """A torch held up in the left hand: a wrapped stick and a flame in the emissive slot."""
    side = 1.0 if it.get("side", "l") == "l" else -1.0
    hand = Vector((side * (fr.x_wrist + 0.07), fr.arm_axis[1], fr.arm_axis[0]))
    bone = "hand_l" if side > 0 else "hand_r"
    top = hand + Vector((side * 0.03, 0.0, 0.42))
    P.tube([hand + Vector((side * -0.01, 0, -0.18)), hand + Vector((0, 0, 0.1)), top], [0.016, 0.018, 0.030], col, 0.5, 6, bone=bone)
    if it.get("flame", True):
        kit = P.kit
        P.end("s", it.get("share", it.get("key")))             # the stick takes its rectangle; the flame is not painted (eye material slot)
        P.begin()
        faces = P.blob(top + Vector((0, 0, 0.09)), (0.045, 0.045, 0.12), None, (0.0, 0.0, 0.0039, 1.0), 0.0, 8, 5, bone=bone)
        for f in faces:
            for lo in f.loops:
                lo[kit.uv0].uv = (gk.LANES["head"][0] + 0.01, gk.STRIP_V0 + 0.01)
        P._mark = set(P.bm.faces)


def _tusks(P: Pieces, it: dict, col: tuple, zn: float, head_h: float) -> None:
    kit = P.kit
    f = P.dm["face"]
    z0 = f["nose_z"] - 0.030 * f["k"]                                              # rooted in the corners of the mouth
    ln = float(it.get("len_m", 0.055))
    for side in (1.0, -1.0):
        x = f["nose_x"] + side * 0.021 * f["k"]
        base = Vector((x, ff._surface(P.dm, x, z0, f["cy"] - 0.09) + 0.008, z0))
        pts = [base + Vector((side * (0.016 * t + 0.010 * t * t), -0.026 * math.sin(t * 2.2), ln * t ** 1.3)) for t in [i / 4 for i in range(5)]]
        P.tube(pts[::-1], [0.0015, 0.0036, 0.0055, 0.0068, 0.0074], col, 0.3, 5, seg=1, bone="Head")


def _spines(P: Pieces, it: dict, col: tuple, fr) -> None:
    """A ridge of bone spikes down the back (rigid on the spine)."""
    n = int(it.get("count", 6))
    z0, z1 = float(it.get("z0", fr.z_neck - 0.05)), float(it.get("z1", fr.z_waist + 0.1))
    for i in range(n):
        t = i / max(1, n - 1)
        z = z0 + (z1 - z0) * t
        cx, cy, ax, ay = P.kit.section(z, band=0.03)
        base = Vector((cx + 0.012 * (hash01(i, P.seed) - 0.5), cy + ay * 0.9, z))
        ln = float(it.get("len_m", 0.12)) * (1.0 - 0.45 * t) * (0.8 + 0.4 * hash01(i, P.seed, 2.0))
        d = Vector((0.0, 0.8, 0.5 - 0.5 * t)).normalized()
        P.tube([base + d * ln, base + d * ln * 0.55, base - d * 0.01], [0.0020, 0.008 * (1 - 0.3 * t), 0.016 * (1 - 0.3 * t)], col, 0.4, 5, seg=0, bone="spine_03" if t < 0.5 else "spine_02")


def _fingers(P: Pieces, it: dict, col: tuple, fr) -> None:
    """Long bony fingers: extra claw-like tubes on both hands (the struck lead)."""
    L = float(it.get("len_m", 0.12))
    for side, bone in ((1.0, "hand_l"), (-1.0, "hand_r")):
        hand = Vector((side * (fr.x_wrist + 0.07), fr.arm_axis[1], fr.arm_axis[0]))
        for k in range(4):
            f = (k + 0.5) / 4 - 0.5
            base = hand + Vector((side * 0.05, f * 0.05, 0.0))
            pts = [base + Vector((side * L * t, 0.0, -0.04 * t * t * L * 3)) for t in [i / 4 for i in range(5)]]
            P.tube(pts[::-1], [0.0015, 0.004, 0.0055, 0.0065, 0.007], col, 0.3, 4, bone=bone)


def _headwrap(P: Pieces, it: dict, col: tuple, zn: float, head_top: float, head_h: float, sd: float) -> None:
    """Strips of cloth wound round the head, tilted, each a short band."""
    kit = P.kit
    n = 14
    for j, u in enumerate(it.get("u", [0.35, 0.55, 0.75])):
        z = zn + u * head_h
        tilt = 0.022 * (1 if j % 2 == 0 else -1)
        rings = []
        for k in (0, 1):
            zz = z + (0.02 if k == 0 else -0.02)
            cx, cy, ax, ay = kit.section(min(zz, head_top - 0.012), band=0.014, xmax=0.2)
            ring = []
            for i in range(n):
                th = 2 * math.pi * i / n
                g = 0.012 + 0.006 * hash01(i + j * 5, sd)
                ring.append(Vector((cx + (max(ax, 0.06) + g) * math.cos(th), cy + (max(ay, 0.07) + g) * math.sin(th), zz + tilt * math.sin(th + j))))
            rings.append(ring)
        kit.loft(rings, 1, col, 0.55, "panel", weights=None, wrap=True)
    if it.get("cap", False):                               # the crown is closed under the windings, which stay as they are
        rings = []
        for k, (z, g) in enumerate([(head_top + 0.014, 0.0), (head_top + 0.004, 0.012), (head_top - 0.022, 0.019), (head_top - 0.055, 0.017)]):
            cx, cy, ax, ay = kit.section(min(z, head_top - 0.012), band=0.014, xmax=0.2)
            rings.append([Vector((cx + (0.002 if k == 0 else ax + g) * math.cos(2 * math.pi * i / n), cy + (0.002 if k == 0 else ay + g) * math.sin(2 * math.pi * i / n),
                                  z + 0.003 * math.sin(2.3 * i + sd) * min(1, k))) for i in range(n)])
        kit.loft(rings, 1, col, 0.45, "panel", weights=None, wrap=True)


def _hooks(P: Pieces, it: dict, col: tuple) -> None:
    """A three-hooked sign hung on the chest: a short bar and three curved hooks, rigid on the spine."""
    c = Vector(it.get("at", [0.0, -0.13, 1.28]))
    bar = [c + Vector((x, 0, 0)) for x in (-0.09, 0.0, 0.09)]
    P.tube([bar[0], bar[2]], [0.009, 0.009], col, 0.4, 5, bone="spine_03", seg=0)
    for k, b in enumerate(bar):
        pts = []
        for i in range(8):
            t = i / 7
            ang = t * math.pi * 1.25
            pts.append(b + Vector((0.035 * (1 - math.cos(ang)) * (1 if k != 1 else -1) * 0.5, -0.012 * t, -0.16 * math.sin(ang * 0.8) * 0.8 - 0.01 * t)))
        P.tube(pts, [0.008 - 0.0045 * i / 7 for i in range(8)], col, 0.4, 5, bone="spine_03", seg=0)


def _rope(P: Pieces, it: dict, col: tuple) -> None:
    """A rope belt with trailing ends (rigid on the pelvis)."""
    kit = P.kit
    z = float(it.get("z", 1.0))
    n = 14
    rings = []
    for k in (0, 1):
        cx, cy, ax, ay = kit.section(z - 0.02 * k, band=0.03)
        rings.append([Vector((cx + (ax + 0.022 - 0.004 * k) * math.cos(2 * math.pi * i / n), cy + (ay + 0.022 - 0.004 * k) * math.sin(2 * math.pi * i / n), z - 0.03 * k + 0.004 * math.sin(i * 2.3))) for i in range(n)])
    kit.loft(rings, 2, col, 0.5, "panel", weights=None, wrap=True)
    for sgn in (1.0, -1.0):
        base = Vector((sgn * 0.07, -0.13, z))
        P.tube([base, base + Vector((sgn * 0.02, -0.03, -0.22)), base + Vector((sgn * 0.01, -0.02, -0.40))], [0.011, 0.010, 0.008], col, 0.5, 5, seg=2, bone="pelvis")


# ------------------------------------------------------------------------------------------------ P3-M pieces: silhouettes that read at 20 m
def _hat(P: Pieces, it: dict, col: tuple, zn: float, head_top: float, head_h: float) -> None:
    """A wide-brimmed hat over the hood: a low crown and a brim that droops all round, a flat disc against the sky."""
    kit = P.kit
    n = 14
    brim = float(it.get("brim_m", 0.17))
    crown = float(it.get("crown_m", 0.07))
    rows = [(head_top + crown, 0.0, 0.012), (head_top + crown * 0.55, 0.05, None), (head_top + 0.01, 0.075, None), (head_top - 0.02, 0.085 + brim * 0.5, None),
            (head_top - 0.055, 0.075 + brim, None)]
    rings = []
    for k, (z, g, fixed) in enumerate(rows):
        cx, cy, ax, ay = kit.section(head_top - 0.012, band=0.014, xmax=0.2)
        ring = []
        for i in range(n):
            th = 2 * math.pi * i / n
            j = 0.01 * (hash01(i, P.seed, 6.0) - 0.5) if k == len(rows) - 1 else 0.0
            tilt = 0.03 * math.sin(th) if k >= 3 else 0.0                # the brim tips a little, a hat worn askew
            r_x = (fixed if fixed else max(ax, 0.07) + g + j)
            r_y = (fixed if fixed else max(ay, 0.08) + g + j)
            ring.append(Vector((cx + r_x * math.cos(th), cy + r_y * math.sin(th), z + tilt)))
        rings.append(ring)
    back = math.radians(float(it.get("tilt_back_deg", 0.0)))              # VIS-29: pushed back, so eyes show under the brim
    if back:
        _cx, cy, _ax, _ay = kit.section(head_top - 0.012, band=0.014, xmax=0.2)
        for ring in rings:
            for p in ring:                                                # about the line through the head; the face is -Y
                y, z = p.y - cy, p.z - (head_top - 0.04)
                p.y = cy + y * math.cos(back) + z * math.sin(back)
                p.z = head_top - 0.04 + z * math.cos(back) - y * math.sin(back)
    faces = kit.loft(rings, 1, col, 0.35, "panel", weights=None, wrap=True, double=True)
    if it.get("closed"):
        ff.close_crown(kit, faces[:n], 0.004)


def _shield(P: Pieces, it: dict, col: tuple, fr) -> None:
    """A round shield strapped to the forearm: a dished disc with a raised boss, rigid on the lower arm (it faces outwards when the arm hangs)."""
    side = 1.0 if it.get("side", "l") == "l" else -1.0
    bone = "lowerarm_l" if side > 0 else "lowerarm_r"
    r = float(it.get("r_m", 0.21))
    cx = side * (fr.x_elbow + 0.5 * (fr.x_wrist - fr.x_elbow))
    c = Vector((cx, fr.arm_axis[1], fr.arm_axis[0] + float(it.get("off_m", 0.055))))        # the top stays under the neck plane the forge cuts on
    n = 10
    prof = [(0.012, 0.030), (0.075, 0.018), (r, 0.004), (r, -0.010), (0.075, -0.012), (0.012, -0.014)]
    rings = []
    for k, (rad, dz) in enumerate(prof):
        ring = []
        for i in range(n):
            th = 2 * math.pi * i / n
            jag = 1.0 + (0.04 * (hash01(i, P.seed, 7.0) - 0.5) if k in (2, 3) else 0.0)
            ring.append(Vector((c.x + rad * jag * math.cos(th), c.y + rad * jag * math.sin(th), c.z + dz)))
        rings.append(ring)
    faces = P.kit.loft(rings, 4 if side > 0 else 7, col, 0.4, "panel", weights=lambda p, k, i: {bone: 1.0}, wrap=True)
    bmesh.ops.recalc_face_normals(P.bm, faces=[f for f in faces if f.is_valid])
    rim = P.colour(it.get("rim_key"), it.get("key", "tunic"))
    P.tube([c + Vector((-r * 0.94 * math.cos(a), -r * 0.94 * math.sin(a), 0.004)) for a in (0.0, 1.05, 2.1, 3.14, 4.2, 5.25, 6.28)], [0.011] * 7, rim, 0.4, 4, bone=bone, close=False)


def _flail(P: Pieces, it: dict, col: tuple, fr) -> None:
    """A flail: a haft in the right fist, a short hooked chain and a spiked iron ball (rigid on the hand, so it reads in every pose)."""
    side = -1.0 if it.get("side", "r") == "r" else 1.0
    bone = "hand_r" if side < 0 else "hand_l"
    g = Vector((side * (fr.x_wrist + 0.07), fr.arm_axis[1], fr.arm_axis[0]))
    L = float(it.get("haft_m", 0.34))
    P.tube([g + Vector((side * -0.06, 0, 0)), g + Vector((side * L, 0, 0))], [0.016, 0.018], col, 0.4, 5, bone=bone)
    chain = P.colour(it.get("cord_key"), it.get("key", "tunic"))
    e = g + Vector((side * L, 0, 0))
    # the hook bows forwards (not up): nothing may cross the neck plane that the forge cuts the body on
    pts = [e, e + Vector((side * 0.08, -0.08, 0.0)), e + Vector((side * 0.17, -0.07, -0.03)), e + Vector((side * 0.23, -0.02, -0.06))]
    P.tube(pts, [0.010] * 4, chain, 0.5, 3, bone=bone)
    ball = pts[-1] + Vector((side * 0.03, 0.0, -0.05))
    P.blob(ball, (0.060, 0.060, 0.060), None, P.colour(it.get("ball_key"), it.get("key", "tunic")), 0.4, 7, 4, bone=bone)
    for k in range(int(it.get("spikes", 4))):
        a = 2 * math.pi * k / int(it.get("spikes", 4))
        d = Vector((math.cos(a) * 0.8, math.sin(a) * 0.8, 0.25 * math.sin(a * 2.0 + 1.0))).normalized()
        P.tube([ball + d * 0.05, ball + d * 0.11], [0.013, 0.003], P.colour(it.get("ball_key"), it.get("key", "tunic")), 0.3, 3, bone=bone)


def _yoke(P: Pieces, it: dict, col: tuple, zn: float) -> None:
    """A heavy yoke across the shoulders with a chain hanging from each end to an iron weight at the hip: a broad, burdened shape."""
    half = float(it.get("half_m", 0.36))
    zb = zn - float(it.get("drop_m", 0.085))        # the beam stays under the neck plane the forge cuts on
    P.beam(Vector((-half, 0.0, zb)), Vector((half, 0.0, zb)), 0.075, 0.075, col, 0.5, "spine_03", 0, roll_up=Vector((0, 1, 0)))
    iron = P.colour(it.get("chain_key"), it.get("key", "tunic"))
    for sgn in (1.0, -1.0):
        top = Vector((sgn * (half - 0.03), -0.02, zb - 0.02))
        mid = Vector((sgn * (half - 0.02), -0.06, 1.10))
        low = Vector((sgn * 0.20, -0.10, float(it.get("hang_z", 0.78))))
        P.tube([top, mid], [0.013, 0.012], iron, 0.5, 3, bone="spine_02", close=False)
        P.tube([mid, low], [0.012, 0.012], iron, 0.5, 3, bone="pelvis", close=False)
        P.blob(low + Vector((0, 0, -0.06)), (0.07, 0.07, 0.08), None, iron, 0.4, 6, 3, bone="pelvis")


def _tabard(P: Pieces, it: dict, col: tuple, zn: float) -> None:
    """A long tabard front and back, close at the chest and flaring wide at the hem (a bell against the legs)."""
    kit = P.kit
    hem = float(it.get("hem_z", 0.42))
    flare = float(it.get("flare_m", 0.20))
    cols = 7
    zs = [zn - 0.10, 1.05, 0.5 * (1.05 + hem) + 0.04, hem]
    half = [0.16, 0.19, 0.28, 0.20 + flare + 0.10]
    for sgn in (-1.0, 1.0):
        rings = []
        for k, z in enumerate(zs):
            cx, cy, ax, ay = kit.section(min(max(z, 0.9), zn - 0.05), band=0.03, xmax=0.3)
            ring = []
            for i in range(cols):
                u = -1.0 + 2.0 * i / (cols - 1)
                ragged = (0.04 * (hash01(i + (3 if sgn > 0 else 0), P.seed, 9.0) - 0.5) if k == len(zs) - 1 else 0.0)
                y = cy + sgn * (max(ay, 0.09) + 0.02 + (0.12 + flare * 0.4) * (k / (len(zs) - 1)) ** 1.6 * (1.0 - 0.35 * abs(u)))
                ring.append(Vector((cx + u * half[k], y, z + ragged)))
            rings.append(ring)
        kit.loft(rings, 2, col, lambda k, i: 0.2 + 0.4 * k / 3.0, "panel", wrap=False, weights=None, double=True)


def _blades(P: Pieces, it: dict, col: tuple, fr, sd: float) -> None:
    """Solid hanging blades (bone splinters, rusted iron shards) from anchor points: tapered diamond-section prisms, opaque from every side."""
    for a_i, a in enumerate(it["anchors"]):
        at = Vector(a["at"])
        d0 = Vector(a.get("dir", [0, 0, -1])).normalized()
        cnt = int(a.get("count", 3))
        spread = float(a.get("spread", 0.3))
        for k in range(cnt):
            h1, h2, h3 = hash01(k + a_i * 5, sd), hash01(k + a_i * 5, sd, 2.3), hash01(k + a_i * 5, sd, 4.1)
            ang = 2 * math.pi * h1
            perp1 = d0.cross(Vector((0, 0, 1)) if abs(d0.z) < 0.9 else Vector((1, 0, 0))).normalized()
            perp2 = d0.cross(perp1)
            d = (d0 + (perp1 * math.cos(ang) + perp2 * math.sin(ang)) * spread * (0.4 + h2)).normalized()
            ln = float(a.get("len", 0.4)) * (0.65 + 0.7 * h3)
            w = float(it.get("width_m", 0.022)) * (0.8 + 0.5 * h2)
            pts = [at + d * ln * t + Vector((0, 0, -0.06 * ln * t * t)) for t in (0.0, 0.33, 0.66, 1.0)]
            colr = P.colour(it.get("alt_key"), it.get("key", "tunic")) if (k + a_i) % 2 else col
            P.tube(pts, [w, w * 0.9, w * 0.55, w * 0.12], colr, 0.5, 4, close=True)
