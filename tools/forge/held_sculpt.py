"""First-person quality models for the held weapons (P3-I). Blender 5.3 Python only; imported by forge_held.py (kind "sculpt").

Every builder works in GODOT coordinates (x right, y up = blade/shaft direction, -z forward) and returns (Sculpt, markers). `Sculpt`
lofts bevelled blade sections, swept shafts and lathes into one bmesh with a material class per face, splits the edges sharper than
SPLIT_DEG (crisp bevels, smooth curves) and writes glTF-ready normals. Deterministic: the only randomness is `random.Random(seed)`.
Material classes (the glTF material is named held_<class>; the game swaps it for a kit shader, see FpRig.MATERIALS):
  blade (worn steel), iron (blackened forged iron), pewter (brass rivets), timber, ash, leather, horn, wax, flame, rust, cloth.
"""
from __future__ import annotations

import math
import random

import bmesh
import bpy
from mathutils import Matrix, Vector

SPLIT_DEG = 38.0


def V(x: float = 0.0, y: float = 0.0, z: float = 0.0) -> Vector:
    return Vector((x, y, z))


class Sculpt:
    def __init__(self) -> None:
        self.bm = bmesh.new()
        self.lay = self.bm.faces.layers.int.new("cls")
        self.names: dict[str, int] = {}

    # ------------------------------------------------------------------ plumbing
    def _vert(self, p: Vector, m: Matrix | None):
        q = (m @ p) if m is not None else p
        return self.bm.verts.new((q.x, -q.z, q.y))            # Godot (x, y, z) -> Blender (x, -z, y)

    def _tag(self, faces: list, cls: str) -> None:
        idx = self.names.setdefault(cls, len(self.names))
        for f in faces:
            f[self.lay] = idx
        bmesh.ops.recalc_face_normals(self.bm, faces=faces)
        # Blender guesses the outside from one far face and gets a thin blade wrong: a closed shell must hold a positive volume
        inside = set(faces)
        if all(sum(g in inside for g in e.link_faces) == 2 for f in faces for e in f.edges):
            o = faces[0].verts[0].co.copy()
            volume = 0.0
            for f in faces:
                vs = [v.co - o for v in f.verts]
                volume += sum(vs[0].dot(vs[i].cross(vs[i + 1])) for i in range(1, len(vs) - 1))
            if volume < 0.0:
                bmesh.ops.reverse_faces(self.bm, faces=faces)

    # ------------------------------------------------------------------ primitives
    def loft(self, cls: str, rings: list, m: Matrix | None = None, cap0: bool = True, cap1: bool = True) -> None:
        """rings: lists of Godot points, all the same length; the last may be a single Vector (a point tip)."""
        vr = []
        for r in rings:
            vr.append([self._vert(r, m)] if isinstance(r, Vector) else [self._vert(p, m) for p in r])
        faces = []
        for a, b in zip(vr[:-1], vr[1:]):
            n = max(len(a), len(b))
            for i in range(n):
                j = (i + 1) % n
                if len(b) == 1:
                    faces.append(self.bm.faces.new((a[i], a[j], b[0])))
                elif len(a) == 1:
                    faces.append(self.bm.faces.new((a[0], b[j], b[i])))
                else:
                    faces.append(self.bm.faces.new((a[i], a[j], b[j], b[i])))
        if cap0 and len(vr[0]) > 2:
            faces.append(self.bm.faces.new(vr[0]))
        if cap1 and len(vr[-1]) > 2:
            faces.append(self.bm.faces.new(list(reversed(vr[-1]))))
        self._tag(faces, cls)

    def sweep(self, cls: str, path: list[Vector], sections, hint: Vector = Vector((0, 0, 1)), m: Matrix | None = None,
              cap0: bool = True, cap1: bool = True, tip: bool = False) -> None:
        """Rings of `sections[i]` (2D points (a, b) in the frame side/normal of the path) at each path point."""
        rings = []
        n = len(path)
        for i, c in enumerate(path):
            t = (path[min(i + 1, n - 1)] - path[max(i - 1, 0)]).normalized()
            side = t.cross(hint)
            if side.length < 1e-6:
                side = t.cross(Vector((1, 0, 0)))
            side.normalize()
            nrm = side.cross(t).normalized()
            sec = sections[i] if isinstance(sections[0], list) and isinstance(sections[0][0], tuple) else sections
            rings.append([c + side * a + nrm * b for (a, b) in sec])
        if tip:
            rings[-1] = path[-1].copy()
        self.loft(cls, rings, m, cap0, cap1 and not tip)

    def lathe(self, cls: str, prof: list[tuple[float, float]], n: int = 10, c: Vector = Vector((0, 0, 0)),
              squash: tuple[float, float] = (1.0, 1.0), m: Matrix | None = None, rot: float = 0.0, close_ends: bool = True) -> None:
        """Surface of revolution about the y axis through c. prof = [(radius, y)] bottom to top; radius 0 = a point."""
        rings: list = []
        for (r, y) in prof:
            if r <= 1e-6:
                rings.append(c + V(0, y, 0))
            else:
                rings.append([c + V(r * squash[0] * math.cos(rot + math.tau * k / n), y, r * squash[1] * math.sin(rot + math.tau * k / n)) for k in range(n)])
        if isinstance(rings[0], Vector):               # a point at the start: flip so the point is last
            rings.reverse()
        self.loft(cls, rings, m, cap0=close_ends, cap1=close_ends)

    def bevbox(self, cls: str, c: Vector, size, bevel: float = 0.002, m: Matrix | None = None) -> None:
        """A box with chamfered edges, centred on c."""
        bm2 = bmesh.new()
        bmesh.ops.create_cube(bm2, size=1.0)
        for v in bm2.verts:
            v.co.x *= size[0]
            v.co.y *= size[1]
            v.co.z *= size[2]
        bmesh.ops.bevel(bm2, geom=list(bm2.edges), offset=bevel, segments=1, affect="EDGES")
        faces = []
        vmap = {}
        for f in bm2.faces:
            vs = []
            for v in f.verts:
                if v not in vmap:
                    vmap[v] = self._vert(c + Vector(v.co), m)         # bm2 is built in Godot axes: x, y, z as given
                vs.append(vmap[v])
            faces.append(self.bm.faces.new(vs))
        bm2.free()
        self._tag(faces, cls)

    def ring_torus(self, cls: str, c: Vector, major: float, minor: float, plane: str = "xy", n: int = 14, k: int = 5,
                   m: Matrix | None = None) -> None:
        """A torus lying in the plane (xy: axis z, yz: axis x, xz: axis y)."""
        rings = []
        for i in range(n):
            a = math.tau * i / n
            ring = []
            for j in range(k):
                b = math.tau * j / k
                r = major + minor * math.cos(b)
                z = minor * math.sin(b)
                if plane == "xy":
                    ring.append(c + V(r * math.cos(a), r * math.sin(a), z))
                elif plane == "yz":
                    ring.append(c + V(z, r * math.cos(a), r * math.sin(a)))
                else:
                    ring.append(c + V(r * math.cos(a), z, r * math.sin(a)))
            rings.append(ring)
        faces = []
        vr = [[self._vert(p, m) for p in ring] for ring in rings]
        for i in range(n):
            a, b = vr[i], vr[(i + 1) % n]
            for j in range(k):
                jj = (j + 1) % k
                faces.append(self.bm.faces.new((a[j], b[j], b[jj], a[jj])))
        self._tag(faces, cls)

    # ------------------------------------------------------------------ output
    def to_object(self, name: str) -> bpy.types.Object:
        bm = self.bm
        bm.normal_update()
        # split every edge sharper than SPLIT_DEG (and every class boundary), the rest stay smooth
        cut = []
        lim = math.radians(SPLIT_DEG)
        for e in bm.edges:
            if len(e.link_faces) == 2:
                f0, f1 = e.link_faces
                if f0[self.lay] != f1[self.lay] or f0.normal.angle(f1.normal, 0.0) > lim:
                    cut.append(e)
        bmesh.ops.split_edges(bm, edges=cut)
        inv = {v: k for k, v in self.names.items()}
        per_poly = [inv[f[self.lay]] for f in bm.faces]
        bm.faces.layers.int.remove(self.lay)
        me = bpy.data.meshes.new(name)
        bm.to_mesh(me)
        bm.free()
        me.polygons.foreach_set("use_smooth", [True] * len(me.polygons))
        obj = bpy.data.objects.new(name, me)
        bpy.context.scene.collection.objects.link(obj)
        bpy.context.view_layer.objects.active = obj
        return obj, per_poly


# =============================================================================================== sections

def ell(rx: float, ry: float, n: int = 10, rot: float = 0.0) -> list[tuple[float, float]]:
    return [(rx * math.cos(rot + math.tau * k / n), ry * math.sin(rot + math.tau * k / n)) for k in range(n)]


def blade_sec(hw: float, ht: float, fw: float = 0.0, fd: float = 0.0) -> list[tuple[float, float]]:
    """Double-edged section, 14 points: lenticular facets and, when fd > 0, a fuller groove of half-width fw on both faces."""
    g = max(fd, 1e-5)
    fw = max(fw, 1e-4)
    return [(hw, 0.0), (hw * 0.58, ht), (fw + 0.0018, ht), (fw, ht - g), (-fw, ht - g), (-fw - 0.0018, ht), (-hw * 0.58, ht),
            (-hw, 0.0), (-hw * 0.58, -ht), (-fw - 0.0018, -ht), (-fw, -(ht - g)), (fw, -(ht - g)), (fw + 0.0018, -ht), (hw * 0.58, -ht)]


def knife_sec(xe: float, xs: float, ht: float) -> list[tuple[float, float]]:
    """Single-edge section from the edge at xe (negative side) to the spine at xs: a secondary bevel, a flat, a squared spine."""
    w = xs - xe
    return [(xe, 0.0), (xe + 0.30 * w, ht * 0.92), (xs - 0.006, ht), (xs, ht * 0.55), (xs, -ht * 0.55), (xs - 0.006, -ht), (xe + 0.30 * w, -ht * 0.92)]


def lens_sec(hw: float, ht: float) -> list[tuple[float, float]]:
    return [(hw, 0.0), (hw * 0.5, ht * 0.8), (0.0, ht), (-hw * 0.5, ht * 0.8), (-hw, 0.0), (-hw * 0.5, -ht * 0.8), (0.0, -ht), (hw * 0.5, -ht * 0.8)]


def lerp_table(tab: list[tuple[float, float]], y: float) -> float:
    if y <= tab[0][0]:
        return tab[0][1]
    for (a, va), (b, vb) in zip(tab[:-1], tab[1:]):
        if y <= b:
            return va + (vb - va) * (y - a) / max(b - a, 1e-9)
    return tab[-1][1]


def wrapped(r: float, ridge: float, y0: float, y1: float, step: float, ends: float = 0.0) -> list[tuple[float, float]]:
    """Lathe profile of a cord-wrapped grip: radius alternates between r and r+ridge every half step."""
    out = [(r - ends, y0)]
    y = y0 + step * 0.5
    up = True
    while y < y1 - step * 0.25:
        out.append((r + (ridge if up else 0.0), y))
        up = not up
        y += step * 0.5
    out.append((r - ends, y1))
    return out


def wrap_sweep(s: Sculpt, cls: str, pf, y0: float, y1: float, r: float, ridge: float, step: float, n: int = 8,
               sq: tuple[float, float] = (1.0, 1.0), ends: float = 0.0) -> None:
    """A cord-wound grip that follows the path function pf(y) -> Vector (the shaft centre)."""
    prof = wrapped(r, ridge, y0, y1, step, ends)
    s.sweep(cls, [pf(y) for (_r, y) in prof], [ell(rr * sq[0], rr * sq[1], n) for (rr, _y) in prof], hint=V(0, 0, 1))


def ring4(z: float, w: float, h: float) -> list[Vector]:
    return [V(w, h, z), V(-w, h, z), V(-w, -h, z), V(w, -h, z)]


# =============================================================================================== weapons

def build_sword(p: dict):
    s = Sculpt()
    top = 0.811
    st = [(0.113, 0.0265, 0.0048, 0.0), (0.128, 0.0264, 0.0046, 0.0), (0.150, 0.0262, 0.0046, 0.0013), (0.35, 0.0248, 0.0040, 0.0014),
          (0.52, 0.0225, 0.0035, 0.0014), (0.60, 0.0205, 0.0032, 0.0004), (0.64, 0.0185, 0.0030, 0.0), (0.72, 0.0125, 0.0026, 0.0),
          (0.775, 0.0075, 0.0020, 0.0), (0.803, 0.0028, 0.0012, 0.0)]
    rings = [blade_sec(hw, ht, 0.0062 * (hw / 0.0262), fd) for (_y, hw, ht, fd) in st]
    s.sweep("blade", [V(0, y, 0) for (y, *_r) in st] + [V(0, top, 0)], rings + [rings[-1]], tip=True)
    # crossguard: a bar with quillons that droop toward the blade and end in turned balls, a boss over the blade root
    gp, gs = [], []
    for k in range(-8, 9):
        x = 0.0800 * k / 8.0
        gp.append(V(x, 0.1005 + 0.012 * (abs(x) / 0.08) ** 2, 0))
        gs.append(ell(0.0150 - 0.0055 * abs(k) / 8.0, 0.0125 - 0.0035 * abs(k) / 8.0, 8))
    s.sweep("forged", gp, gs)
    for sx in (-1, 1):
        s.lathe("forged", [(0.0, 0.0), (0.0075, 0.0025), (0.0105, 0.0090), (0.0105, 0.0125), (0.0070, 0.0190), (0.0, 0.0215)], 8,
                m=Matrix.Translation(V(sx * 0.0785, 0.1005 + 0.012, 0)) @ Matrix.Rotation(math.radians(-90.0 * sx), 4, "Z"))
    s.bevbox("forged", V(0, 0.1005, 0), (0.040, 0.034, 0.030), 0.005)
    # leather wound in cord over the grip, iron ferrules at both ends, a wheel pommel
    s.lathe("leather", wrapped(0.0172, 0.0016, -0.090, 0.082, 0.0125, ends=0.0014), 8, squash=(1.0, 0.88))
    s.lathe("forged", [(0.0140, 0.080), (0.0185, 0.083), (0.0185, 0.0905), (0.0165, 0.094)], 10, squash=(1.0, 0.9))
    s.lathe("forged", [(0.0185, -0.088), (0.0165, -0.095), (0.0185, -0.0965)], 10, squash=(1.0, 0.9))
    s.lathe("forged", [(0.0, -0.0955), (0.0165, -0.0965), (0.0225, -0.104), (0.0235, -0.116), (0.0215, -0.128), (0.0150, -0.1365),
                       (0.0095, -0.1395), (0.0095, -0.1433), (0.0, -0.1433)], 12)
    return s, {"grip_main": V(0, 0, 0)}


def build_knife(p: dict):
    s = Sculpt()
    tip = 0.265
    spine = [(0.040, 0.026), (0.10, 0.026), (0.17, 0.0255), (0.21, 0.0225), (0.240, 0.0140), (0.258, 0.0035), (tip, 0.0)]
    edge = [(0.040, -0.0305), (0.08, -0.0330), (0.13, -0.0328), (0.18, -0.0300), (0.215, -0.0235), (0.240, -0.0150), (0.258, -0.0055), (tip, 0.0)]
    ys = [0.040, 0.060, 0.10, 0.14, 0.18, 0.21, 0.235, 0.252, 0.262]
    rings = [knife_sec(lerp_table(edge, y), lerp_table(spine, y), max(0.0032 - 0.0025 * max(0.0, (y - 0.15) / 0.115), 0.0007)) for y in ys]
    s.sweep("blade", [V(0, y, 0) for y in ys] + [V(0, tip, 0)], rings + [rings[-1]], tip=True)
    # steel bolster, a wooden handle swelling to the palm with three brass rivets a side, a steel butt cap
    s.sweep("blade", [V(0, 0.026, 0), V(0, 0.046, 0)], [ell(0.0168, 0.0138, 10)] * 2)
    s.lathe("timber", [(0.0105, -0.0665), (0.0128, -0.060), (0.0143, -0.045), (0.0150, -0.020), (0.0148, 0.000), (0.0140, 0.018), (0.0128, 0.027)], 10,
            squash=(0.92, 1.0))
    s.lathe("blade", [(0.0, -0.0745), (0.0090, -0.0745), (0.0125, -0.0700), (0.0125, -0.0665)], 10, squash=(0.92, 1.0))
    for yy in (-0.038, -0.012, 0.012):
        for sz in (-1, 1):
            s.lathe("pewter", [(0.0, 0.0), (0.0042, 0.0), (0.0034, 0.0020), (0.0, 0.0030)], 6,
                    m=Matrix.Translation(V(0, yy, sz * 0.0146)) @ Matrix.Rotation(math.radians(90.0 * sz), 4, "X"))
    return s, {"grip_main": V(0, 0, 0)}


def build_throwing_knife(p: dict):
    s = Sculpt()
    ys = [0.062, 0.082, 0.115, 0.15, 0.18, 0.20, 0.211]
    wid = [0.0105, 0.0150, 0.0160, 0.0135, 0.0090, 0.0048, 0.0022]
    s.sweep("blade", [V(0, y, 0) for y in ys] + [V(0, 0.2185, 0)], [lens_sec(w, 0.0024) for w in wid] + [lens_sec(wid[-1], 0.0024)], tip=True)
    s.bevbox("forged", V(0, 0.0635, 0), (0.0580, 0.0120, 0.0130), 0.0028)
    s.lathe("leather", wrapped(0.0100, 0.0013, -0.030, 0.058, 0.0115, ends=0.0010), 8)
    s.lathe("forged", [(0.0080, -0.030), (0.0105, -0.034), (0.0125, -0.043), (0.0115, -0.054), (0.0070, -0.061), (0.0, -0.061)], 10)
    return s, {"grip_main": V(0, 0, 0)}


HAFT = [(-0.200, -0.020), (-0.185, -0.016), (-0.165, -0.012), (-0.140, -0.008), (-0.08, -0.002), (0.0, 0.004), (0.10, 0.010), (0.20, 0.013),
        (0.27, 0.014), (0.312, 0.0145)]


def build_handaxe(p: dict):
    s = Sculpt()
    pf = lambda y: V(lerp_table(HAFT, y), y, 0.0)
    rad = [(0.0150, 0.0140), (0.0225, 0.0170), (0.0185, 0.0150), (0.0150, 0.0130), (0.0140, 0.0118), (0.0145, 0.0122), (0.0150, 0.0125),
           (0.0158, 0.0130), (0.0160, 0.0132), (0.0160, 0.0132)]
    s.sweep("ash", [pf(y) for (y, _x) in HAFT], [ell(rx, rz, 10) for (rx, rz) in rad])
    # P3-V: the winding ends in a slope that runs into the wood (its flat upper end showed as a dark open ring round the haft), and sits where the fist closes
    wrap_sweep(s, "leather", pf, -0.148, 0.012, 0.0156, 0.0013, 0.0125, 8, (1.0, 0.88), ends=0.0045)
    # iron head: an eye block round the haft, a poll behind it, a flared bearded bit whose edge is ground to a line
    s.bevbox("forged", V(0.0125, 0.2750, 0), (0.0640, 0.0880, 0.0400), 0.0045)
    xs = [0.040, 0.075, 0.110, 0.145, 0.172, 0.181]
    ht = [0.0220, 0.0190, 0.0145, 0.0090, 0.0042, 0.0010]
    top = [0.3170, 0.3170, 0.3150, 0.3090, 0.3000, 0.2900]
    bot = [0.2350, 0.2050, 0.1750, 0.1500, 0.1300, 0.1200]
    rings = []
    for i in range(len(xs)):
        yt, yb, t = top[i], bot[i], ht[i]
        d, ym = 0.22 * (yt - yb), 0.5 * (yt + yb)
        rings.append([(yt, 0.0), (yt - d, t * 0.85), (ym, t), (yb + d, t * 0.85), (yb, 0.0), (yb + d, -t * 0.85), (ym, -t), (yt - d, -t * 0.85)])
    s.sweep("blade", [V(x, 0, 0) for x in xs], rings, hint=V(0, 0, -1))
    s.bevbox("forged", V(-0.012, 0.2740, 0), (0.026, 0.040, 0.030), 0.004)
    s.bevbox("forged", V(0.0140, 0.3175, 0), (0.0360, 0.0050, 0.0300), 0.0012)
    return s, {"grip_main": V(0, 0, 0)}


def build_club(p: dict):
    rng = random.Random(41)
    s = Sculpt()
    ys = [-0.215, -0.20, -0.17, -0.12, -0.05, 0.04, 0.12, 0.20, 0.27, 0.34, 0.41, 0.47, 0.525, 0.553, 0.570, 0.5775]
    rr = [0.020, 0.0300, 0.0300, 0.0230, 0.0215, 0.0235, 0.0290, 0.0300, 0.0345, 0.0405, 0.0470, 0.0510, 0.0500, 0.0440, 0.0300, 0.0120]
    knot = {0.12: 0.009, 0.27: 0.011, 0.41: 0.013, 0.34: -0.006}
    n = 12
    phase = [rng.uniform(0, math.tau) for _ in ys]
    # P3-V: the grip is whittled down to what the hand can close on (3.7 cm over the leather); the knob, the swell and the head above it are as they were
    for (y, r) in ((-0.12, 0.0150), (-0.05, 0.0150), (0.04, 0.0205)):
        rr[ys.index(y)] = r
    for (y, r) in ((-0.146, 0.0156), (0.012, 0.0155)):
        i = next(k for k, v in enumerate(ys) if v > y)
        ys.insert(i, y)
        rr.insert(i, r)
        phase.insert(i, phase[i])
    bent = lambda y: V(0.006 * math.sin(y * 7.0) + 0.004 * math.sin(y * 17.0 + 1.0), y, 0.005 * math.cos(y * 6.0 + 0.5))

    def pf(y: float) -> Vector:                         # the branch is crooked above the grip; the grip itself is straight (P3-V: the little finger could not reach it)
        t = min(max((y - 0.02) / 0.10, 0.0), 1.0)
        t = t * t * (3.0 - 2.0 * t)
        c = bent(-0.06)
        return V(c.x, y, c.z).lerp(bent(y), t)

    sections = []
    for i, y in enumerate(ys):
        sec = []
        for k in range(n):
            a = math.tau * k / n
            bump = 1.0 + 0.10 * math.sin(a * 2 + phase[i]) + 0.05 * math.sin(a * 3 + phase[i] * 1.7)
            kn = sum(v * math.exp(-((y - ky) / 0.03) ** 2) * max(0.0, math.cos(a - ky * 40.0)) for ky, v in knot.items())
            sec.append(((rr[i] * bump + kn) * math.cos(a), (rr[i] * bump + kn) * math.sin(a)))
        sections.append(sec)
    s.sweep("timber", [pf(y) for y in ys], sections)
    wrap_sweep(s, "leather", pf, -0.144, 0.014, 0.0180, 0.0013, 0.0125, 10, ends=0.0035)
    # iron nails driven in a spiral round the head: a flat head sunk in the wood, a square spike standing out
    for i, y in enumerate([0.255, 0.30, 0.335, 0.37, 0.405, 0.435, 0.465, 0.495, 0.525, 0.318, 0.455, 0.35]):
        a = i * 2.399 + 0.4
        r_here = lerp_table(list(zip(ys, rr)), y) * 0.86
        c = pf(y)
        m = Matrix.Translation(c + V(r_here * math.cos(a), 0, r_here * math.sin(a))) @ Matrix.Rotation(-a, 4, "Y") @ Matrix.Rotation(-math.pi / 2, 4, "Z")
        s.lathe("rust" if i % 5 == 4 else "forged", [(0.0125, -0.004), (0.0125, 0.0015), (0.0078, 0.003), (0.0070, 0.010), (0.0, 0.056)], 4, m=m, rot=0.4)
    s.lathe("forged", [(0.0, -0.2185), (0.0070, -0.2185), (0.0090, -0.2120), (0.0040, -0.200)], 4)
    for (y, a) in ((0.155, 1.0), (0.385, 3.9), (0.23, 5.2)):                                       # stubs of cut-off twigs
        c = pf(y)
        r0 = lerp_table(list(zip(ys, rr)), y) * 0.8
        m = Matrix.Translation(c + V(r0 * math.cos(a), 0, r0 * math.sin(a))) @ Matrix.Rotation(-a, 4, "Y") @ Matrix.Rotation(-math.pi / 2 + 0.3, 4, "Z")
        s.lathe("timber", [(0.0150, 0.0), (0.0120, 0.012), (0.0100, 0.026), (0.0, 0.030)], 6, m=m)
    return s, {"grip_main": V(0, 0, 0)}


def build_pitchfork(p: dict):
    s = Sculpt()
    ys = [-0.472, -0.45, -0.30, -0.05, 0.20, 0.45, 0.62, 0.80]
    rr = [0.0140, 0.0146, 0.0146, 0.0146, 0.0147, 0.0158, 0.0160, 0.0155]      # P3-V: 3.7 cm in the hands (the game draws it 1.25 times larger), it was 4.4
    s.sweep("ash", [V(0, y, 0) for y in ys], [ell(r, r * 0.97, 10) for r in rr])
    s.lathe("forged", [(0.0, -0.4745), (0.0155, -0.4745), (0.0172, -0.4600), (0.0162, -0.4300), (0.0142, -0.4300)], 10)
    wrap_sweep(s, "leather", lambda y: V(0, y, 0), -0.075, 0.075, 0.0154, 0.0013, 0.0130, 8, ends=0.0025)
    s.lathe("forged", [(0.0175, 0.640), (0.0225, 0.655), (0.0245, 0.690), (0.0230, 0.740), (0.0195, 0.775), (0.0185, 0.800)], 10)
    for sx in (-1, 1):
        s.bevbox("forged", V(sx * 0.0215, 0.600, 0), (0.0040, 0.1300, 0.0170), 0.0012)
        for yy in (0.555, 0.600, 0.640):
            s.lathe("forged", [(0.0, 0.0), (0.0042, 0.0), (0.0036, 0.0018), (0.0, 0.0028)], 6,
                    m=Matrix.Translation(V(sx * 0.0236, yy, 0)) @ Matrix.Rotation(math.radians(-90.0 * sx), 4, "Z"))
    s.bevbox("forged", V(0, 0.810, 0), (0.3480, 0.0300, 0.0260), 0.005)
    for (x0, ytop) in ((-0.165, 1.188), (0.0, 1.2195 - 0.034), (0.165, 1.188)):
        path, sec = [], []
        n = 9
        for k in range(n):
            t = k / (n - 1)
            path.append(V(x0 * (1.0 + 0.03 * math.sin(math.pi * t)), 0.822 + (ytop - 0.822) * t, 0.0))
            w = 0.0105 * (1.0 - 0.72 * t) + 0.0022
            th = 0.0095 * (1.0 - 0.60 * t) + 0.0022
            sec.append([(w, 0.0), (w * 0.72, th), (-w * 0.72, th), (-w, 0.0), (-w * 0.72, -th), (w * 0.72, -th)])
        path.append(V(x0, ytop + 0.034, 0.0))
        s.sweep("forged", path, sec + [sec[-1]], tip=True)
    return s, {"grip_main": V(0, 0, 0), "grip_off": V(0, 0.1705, 0)}


def build_bow(p: dict):
    s = Sculpt()
    half = float(p["length"]) / 2.0
    sweep = float(p["sweep"])
    n = 15
    path, sec = [], []
    for i in range(n + 1):
        y = -half + 2.0 * half * i / n
        k = abs(y) / half
        path.append(V(0.0, y, sweep * k ** 2.2))
        w, d = 0.0175 - 0.0090 * k, 0.0150 - 0.0070 * k
        # P3-K: a rounded limb (a flattened oval, a little flatter on the belly facing the archer), not the flat plank of the first sections
        sec.append([(w * math.cos(a), d * math.sin(a) * (1.0 if math.sin(a) > 0 else 0.85)) for a in (math.tau * j / 12.0 for j in range(12))])
    s.sweep("ash", path, sec, hint=V(1, 0, 0))
    s.lathe("leather", wrapped(0.0200, 0.0015, -0.066, 0.066, 0.0130, ends=0.0016), 9, squash=(1.0, 1.15))
    s.bevbox("ash", V(0.014, 0.046, -0.002), (0.0140, 0.0500, 0.0200), 0.003)
    s.bevbox("leather", V(0.014, 0.0475, 0.0045), (0.0150, 0.0520, 0.0035), 0.0008)
    for sgn in (-1, 1):
        tip = path[0 if sgn < 0 else n]
        m = Matrix.Translation(V(0, sgn * (half - 0.010), tip.z)) @ (Matrix.Rotation(math.pi, 4, "Z") if sgn < 0 else Matrix.Identity(4))
        s.lathe("horn", [(0.0075, -0.010), (0.0090, -0.002), (0.0065, 0.006), (0.0035, 0.0105), (0.0, 0.011)], 6, m=m)
    return s, {"grip_main": V(0, 0, 0), "grip_off": V(0, 0, sweep), "string_top": V(0, half - 0.016, sweep), "string_bottom": V(0, -half + 0.016, sweep)}


def build_crossbow(p: dict):
    s = Sculpt()
    zs = [-0.150, -0.18, -0.24, -0.33, -0.42, -0.50, -0.60, -0.72, -0.86, -0.97, -1.005]
    top = [0.024, 0.030, 0.030, 0.030, 0.030, 0.030, 0.030, 0.030, 0.030, 0.026, 0.020]
    # P3-V: the belly under the lock was a board 21 cm deep that no hand can close on (the wrist had to turn past its limit): a straight slim tiller and a carved grip
    bot = [-0.040, -0.046, -0.046, -0.044, -0.042, -0.042, -0.042, -0.042, -0.040, -0.034, -0.030]
    wid = [0.020, 0.028, 0.030, 0.030, 0.028, 0.026, 0.025, 0.024, 0.023, 0.020, 0.015]
    rings = []
    for z, t, b, w in zip(zs, top, bot, wid):
        h = t - b
        pts = [(w * 0.6, t), (w, t - 0.25 * h), (w, b + 0.45 * h), (w * 0.55, b), (-w * 0.55, b), (-w, b + 0.45 * h), (-w, t - 0.25 * h), (-w * 0.6, t)]
        rings.append([V(a, bb, z) for (a, bb) in pts])
    s.loft("ash", rings)
    s.bevbox("horn", V(0, 0.034, -0.27), (0.026, 0.020, 0.050), 0.004)                                  # the nut the string catches on
    s.bevbox("forged", V(0, 0.0300, -0.64), (0.011, 0.007, 0.700), 0.0015)                              # the flight rail
    # iron prod: a flat strip bow across the stock, tips bent toward the archer, horn nocks, a leather binding at the centre
    pz, half_x = -0.66, 0.340
    pp, ps = [], []
    for k in range(-12, 13):
        t = abs(k) / 12.0
        pp.append(V(half_x * k / 12.0, 0.004, pz + 0.075 * t ** 2))
        wz, hy = 0.0085 * (1.0 - 0.4 * t), 0.018 * (1.0 - 0.45 * t)
        ps.append([(wz, 0.0), (wz * 0.5, hy), (-wz * 0.5, hy), (-wz, 0.0), (-wz * 0.5, -hy), (wz * 0.5, -hy)])
    s.sweep("forged", pp, ps, hint=V(0, 1, 0))
    for sx in (-1, 1):
        s.lathe("horn", [(0.0085, 0.0), (0.0095, 0.010), (0.0070, 0.020), (0.0, 0.028)], 6,
                m=Matrix.Translation(V(sx * half_x, 0.004, pz + 0.075)) @ Matrix.Rotation(math.radians(-90.0 * sx), 4, "Z"))
    s.bevbox("leather", V(0, 0.003, pz), (0.115, 0.040, 0.050), 0.007)
    s.ring_torus("forged", V(0, -0.005, -1.005), 0.034, 0.0075, "xy", 14, 5)                           # the stirrup
    s.bevbox("forged", V(0, 0.012, -0.955), (0.060, 0.044, 0.030), 0.006)
    for sx in (-1, 1):                                                                                # the string, drawn back to the nut
        a = [V(sx * half_x + x, 0.006 + y, pz + 0.075) for (x, y) in ell(0.0020, 0.0020, 4)]
        b = [V(sx * 0.012 + x, 0.030 + y, -0.27) for (x, y) in ell(0.0020, 0.0020, 4)]
        s.loft("leather", [a, b])
    gy = [-0.030, -0.054, -0.086, -0.120, -0.152, -0.169, -0.175]                                     # the grip behind the trigger, raked back
    gr = [(0.0190, 0.0290), (0.0165, 0.0225), (0.0158, 0.0195), (0.0168, 0.0208), (0.0162, 0.0200), (0.0172, 0.0215), (0.0120, 0.0160)]
    s.sweep("ash", [V(0, y, -0.352 - 0.42 * (y + 0.030)) for y in gy], [ell(a, b, 12) for (a, b) in gr], hint=V(0, 0, 1))
    s.sweep("forged", [V(0, -0.036, -0.418), V(0, -0.062, -0.420), V(0, -0.084, -0.427), V(0, -0.100, -0.439)],
            [ell(0.0045, 0.0060, 8), ell(0.0042, 0.0055, 8), ell(0.0042, 0.0048, 8), ell(0.0045, 0.0035, 8)], hint=V(0, 0, 1))                    # trigger
    s.bevbox("forged", V(0, -0.0080, -0.1565), (0.042, 0.070, 0.010), 0.003)                           # butt plate
    s.lathe("forged", [(0.0, 0.0), (0.0225, 0.0), (0.0225, 0.0085), (0.0140, 0.0110), (0.0140, 0.026)], 10,
            m=Matrix.Translation(V(-0.026, 0.0, -0.20)) @ Matrix.Rotation(math.radians(90), 4, "Z"))   # the winding boss the crank handle turns on
    return s, {"grip_main": V(0, 0, 0), "grip_off": V(-0.0096, -0.0463, -0.1971)}


def build_bolt(p: dict):
    s = Sculpt()
    s.loft("forged", [V(0, 0, -0.1936), ring4(-0.171, 0.0085, 0.0085), ring4(-0.150, 0.0125, 0.0125), ring4(-0.146, 0.0100, 0.0100)])
    s.sweep("ash", [V(0, 0, -0.147), V(0, 0, 0.116)], [ell(0.0078, 0.0078, 8)] * 2, hint=V(0, 1, 0))
    for k in range(3):                                                                                 # three leather vanes, one up
        s.bevbox("leather", V(0, 0.021, 0.151), (0.0016, 0.026, 0.060), 0.0004, m=Matrix.Rotation(math.radians(120.0 * k), 4, "Z"))
    s.lathe("horn", [(0.0, 0.0), (0.0085, 0.0), (0.0095, 0.006), (0.0060, 0.012)], 8,
            m=Matrix.Translation(V(0, 0, 0.1160)) @ Matrix.Rotation(math.radians(90), 4, "X"))
    return s, {"grip_main": V(0, 0, 0)}


def build_hand_lantern(p: dict):
    s = Sculpt()
    r_post, zt, zb = 0.062, 0.0, -0.2260
    s.lathe("forged", [(0.0, -0.2690), (0.0700, -0.2690), (0.1020, -0.2600), (0.1020, -0.2530), (0.0760, -0.2420), (0.0680, -0.2260), (0.0, -0.2260)], 12)
    for k in range(4):
        a = math.pi / 4 + k * math.pi / 2
        a2 = a + math.pi / 2
        px, pz = r_post * math.cos(a), r_post * math.sin(a)
        s.sweep("forged", [V(px, zb, pz), V(px, zt, pz)], [ell(0.0050, 0.0050, 6)] * 2)
        c0, c1 = V(px, 0, pz), V(r_post * math.cos(a2), 0, r_post * math.sin(a2))
        mid = (c0 + c1) * 0.5
        out = V(mid.x, 0, mid.z).normalized()
        tang = c1 - c0
        rings = []
        for yy in (zb + 0.012, zb + 0.060, zt - 0.040, zt - 0.010):
            bow = 0.006 if yy > zb + 0.02 else 0.0012
            rin = []
            for (u, o) in [(-0.46, 0.0), (0.46, 0.0), (0.46, -0.004), (-0.46, -0.004)]:
                rin.append(mid + tang * u + out * (o + bow * (1 - (u / 0.46) ** 2)) + V(0, yy, 0))
            rings.append(rin)
        s.loft("pane", rings)
        s.sweep("forged", [c0 + V(0, -0.110, 0), c1 + V(0, -0.110, 0)], [ell(0.0035, 0.0035, 6)] * 2, hint=V(0, 1, 0))
    s.lathe("forged", [(0.0, 0.0), (0.0740, 0.0), (0.0760, 0.0060), (0.0660, 0.0100), (0.0560, 0.0200), (0.0300, 0.0420), (0.0220, 0.0500),
                       (0.0300, 0.0520), (0.0300, 0.0560), (0.0130, 0.0600), (0.0, 0.0610)], 12)
    s.lathe("wax", [(0.0, -0.2260), (0.0185, -0.2260), (0.0180, -0.2000), (0.0165, -0.1750), (0.0190, -0.1620), (0.0150, -0.1540), (0.0, -0.1520)], 10)
    s.lathe("forged", [(0.0014, -0.1530), (0.0014, -0.1400), (0.0, -0.1380)], 4)
    s.lathe("flame", [(0.0, -0.1520), (0.0050, -0.1480), (0.0095, -0.1390), (0.0090, -0.1330), (0.0050, -0.1270), (0.0, -0.1200)], 8)
    return s, {"grip_main": V(0, 0, 0), "flame": V(0, -0.1244, 0)}


def build_lantern_bail(p: dict):
    """P3-V: the carrying handle of the hand lantern, in the lantern's own frame and scale: an iron bail from two lugs on the cap, a turned wooden grip across its top, wide
    enough for the whole fist (the ring the game drew before, 4 cm inside, took no more than two fingers)."""
    s = Sculpt()
    top = 0.186
    path = [V(-0.063, 0.008, 0), V(-0.076, 0.026, 0), V(-0.087, 0.060, 0), V(-0.090, 0.105, 0), V(-0.089, 0.150, 0), V(-0.085, 0.176, 0), V(-0.074, top, 0)]
    path = path + [V(-q.x, q.y, 0) for q in reversed(path)]
    s.sweep("forged", path, [ell(0.0045, 0.0045, 8)] * len(path))
    for sx in (-1, 1):
        s.bevbox("forged", V(sx * 0.0635, 0.0085, 0), (0.0150, 0.0130, 0.0160), 0.0025)
    m = Matrix.Translation(V(0, top, 0)) @ Matrix.Rotation(math.radians(-90.0), 4, "Z")
    s.lathe("timber", [(0.0120, -0.0760), (0.0165, -0.0735), (0.0180, -0.0600), (0.0190, -0.0300), (0.0193, 0.0), (0.0190, 0.0300), (0.0180, 0.0600), (0.0165, 0.0735), (0.0120, 0.0760)], 12, m=m)
    return s, {"grip_main": V(0, 0, 0), "grip_bar": V(0, top, 0)}


def shield_bar(standoff: float, half: float, r: float) -> Sculpt:
    """P3-V: the grip of a buckler: an upright wooden bar behind the boards, on two iron brackets. Origin in the middle of the bar, the boards at z = -standoff."""
    s = Sculpt()
    s.lathe("timber", [(r * 0.86, -half), (r * 0.95, -half * 0.8), (r, -half * 0.35), (r, half * 0.35), (r * 0.95, half * 0.8), (r * 0.86, half)], 12)
    for sy in (-1, 1):
        y = sy * (half + 0.006)
        s.bevbox("iron", V(0, y, -0.5 * standoff + 0.5 * r), (0.030, 0.012, standoff + r + 0.004), 0.003)
        s.bevbox("iron", V(0, y + sy * 0.020, -standoff + 0.003), (0.030, 0.052, 0.008), 0.002)
        s.lathe("iron", [(0.0, 0.0), (0.0065, 0.0), (0.0052, 0.0030), (0.0, 0.0044)], 8,
                m=Matrix.Translation(V(0, y + sy * 0.030, -standoff + 0.007)) @ Matrix.Rotation(math.radians(90.0), 4, "X"))
    return s


def shield_back(r: float, boards: int, face: float, depth: float, gap: float, rim: list, strap: dict, boss: dict) -> Sculpt:
    """P3-X: what a round shield with a bare iron back lacks: upright boards let into the back inside the rim (chamfered, their joints open on an
    iron plate). forge_held.open_back takes the bare middle out first; the boards lie deep, because the knuckles reach 8 cm behind the grip;
    a leather strap nailed across them behind the fist, and an iron boss on the face. Same origin and axes as shield_bar; the boards' faces lie at z = face."""
    s = Sculpt()
    rng = random.Random(23)
    cuts = [-r + 2.0 * r * k / boards + (rng.uniform(-0.007, 0.007) if 0 < k < boards else 0.0) for k in range(boards + 1)]
    chamfer = 0.0014

    def outline(x0: float, x1: float, z: float, inset: float) -> list[Vector]:
        rr = r - inset
        xs = [x0 + inset, 0.5 * (x0 + x1), x1 - inset]
        ys = [math.sqrt(max(rr * rr - x * x, 0.0)) for x in xs]
        ys = [max(y, 0.030 - inset) for y in ys]                                             # the outermost boards end in a short edge, not in a point
        return [V(x, -y, z) for x, y in zip(xs, ys)] + [V(x, y, z) for x, y in reversed(list(zip(xs, ys)))]

    for a, b in zip(cuts[:-1], cuts[1:]):
        x0, x1 = a + 0.5 * gap, b - 0.5 * gap
        if a == cuts[0]:
            x0 = -math.sqrt(r * r - 0.030 ** 2)
        if b == cuts[-1]:
            x1 = math.sqrt(r * r - 0.030 ** 2)
        z = face - rng.uniform(0.0, 0.0008)
        s.loft("timber", [outline(x0, x1, z - depth, 0.0), outline(x0, x1, z - chamfer, 0.0), outline(x0, x1, z, chamfer)])
    n = 16                                                                                    # the rim's own corners: the hole is lined and closed
    ring = lambda q, z: [V(q * math.cos(math.tau * k / n), q * math.sin(math.tau * k / n), z) for k in range(n)]
    before = set(s.bm.faces)
    s.loft("iron", [ring(rim[0], face - depth + 0.0004), ring(rim[0], rim[1])], cap0=True, cap1=False)
    bmesh.ops.reverse_faces(s.bm, faces=[f for f in s.bm.faces if f not in before])            # a cup, seen from inside
    w, h, t = strap["half"], strap["width"] * 0.5, strap["thick"]
    rings = []
    for (x, k, up) in ((-w, 0.8, t), (-0.075, 1.0, 0.0010), (0.075, 1.0, 0.0010), (w, 0.8, t)):          # pressed flat where the knuckles pass
        rings.append([V(x, -h * k, face - 0.001), V(x, h * k, face - 0.001), V(x, h * k, face + up), V(x, -h * k, face + up)])
    s.loft("leather", rings)
    for sx in (-1, 1):
        s.lathe("iron", [(0.0075, 0.0), (0.0, 0.0042)], 6, m=Matrix.Translation(V(sx * (w - 0.014), 0, face + t - 0.0004)) @ Matrix.Rotation(math.radians(90.0), 4, "X"))
    br, bz = boss["r"], boss["z"]
    s.lathe("iron", [(br, 0.0), (br * 0.94, 0.006), (br * 0.62, 0.026), (0.0, 0.034)], 10, m=Matrix.Translation(V(0, 0, bz)) @ Matrix.Rotation(math.radians(-90.0), 4, "X"))
    return s


def build_torch(p: dict):
    s = Sculpt()
    zc = lambda y: 0.060 * ((y + 0.162) / 0.648)
    ys = [-0.162, -0.15, -0.10, 0.0, 0.10, 0.20, 0.28]
    rr = [0.0170, 0.0210, 0.0220, 0.0200, 0.0205, 0.0215, 0.0225]
    s.sweep("timber", [V(0.0, y, zc(y)) for y in ys], [ell(r, r * 0.96, 9, 0.3) for r in rr], hint=V(1, 0, 0))
    head = [(0.0, 0.268), (0.0300, 0.285), (0.0440, 0.320), (0.0500, 0.370), (0.0470, 0.420), (0.0360, 0.462), (0.0190, 0.484), (0.0, 0.486)]
    s.lathe("tow", head, 10, c=V(0, 0, zc(0.37)), rot=0.3)
    for (r, y) in [(0.0475, 0.332), (0.0512, 0.372), (0.0495, 0.412)]:
        s.lathe("forged", [(r - 0.0012, y - 0.0050), (r + 0.0015, y - 0.0040), (r + 0.0015, y + 0.0040), (r - 0.0012, y + 0.0050)], 10, c=V(0, 0, zc(0.37)),
                close_ends=False)
    s.lathe("forged", [(0.0225, 0.2500), (0.0300, 0.2600), (0.0300, 0.2780), (0.0225, 0.2880)], 10, c=V(0, 0, zc(0.27)))
    s.lathe("forged", [(0.0, 0.268), (0.0280, 0.274), (0.0330, 0.300), (0.0210, 0.318), (0.0, 0.318)], 8, c=V(0, 0, zc(0.29)), rot=0.5)
    return s, {"grip_main": V(0, 0, 0), "flame": V(0.0003, 0.4701, 0.0645)}


def hammered(rng: random.Random, radius: float, cell: float, depth: float):
    """Height of a face beaten over with a round hammer: shallow bowls about `cell` across that meet in low ridges. Returns f(x, z) in metres."""
    at: list[tuple[float, float]] = []
    for _ in range(4000):
        x, z = rng.uniform(-radius, radius), rng.uniform(-radius, radius)
        if all((x - a) ** 2 + (z - b) ** 2 > (0.72 * cell) ** 2 for a, b in at):
            at.append((x, z))
    return lambda x, z: depth * (min(((x - a) ** 2 + (z - b) ** 2) / (0.5 * cell) ** 2 for a, b in at) - 0.5)


def curve(knots: list[tuple[float, ...]], t: float) -> tuple[float, ...]:
    """A smooth line through the knots (Catmull-Rom) at 0..1 of its length in knots."""
    x = t * (len(knots) - 1)
    i = min(int(x), len(knots) - 2)
    u = x - i
    a, b, c, d = (knots[min(max(i + k, 0), len(knots) - 1)] for k in (-1, 0, 1, 2))
    return tuple(0.5 * (2 * q + (r - p) * u + (2 * p - 5 * q + 4 * r - e) * u * u + (3 * q - p - 3 * r + e) * u ** 3) for p, q, r, e in zip(a, b, c, d))


def build_candle_holder(p: dict):
    """The candle holder of the dream village: a beaten iron pan with a pricket on a short wooden grip for the whole fist (19 mm half thick, as the torch's
    hand pose wants it), old tallow set in the pan and one run of it over the rim. The candle itself is not here: it stands at the marker WaxSeat."""
    s = Sculpt()
    rng = random.Random(int(p.get("seed", 7)))
    r_pan, floor, lift, thick = 0.0560, 0.0760, 0.0125, 0.0021
    dent, back = hammered(rng, r_pan * 1.1, 0.0175, 0.00125), hammered(rng, r_pan * 1.1, 0.0185, 0.00085)
    spill = 0.62                                        # where the rim is bent down a little and the tallow ran over (radians, 0 = +x)

    def lip(a: float) -> float:
        return math.exp(-((math.remainder(a - spill, math.tau)) / 0.30) ** 2)

    def rim(a: float) -> float:
        return 1.0 + 0.012 * math.sin(2 * a + 1.1) + 0.007 * math.sin(5 * a + 0.4) + 0.022 * lip(a)

    def high(q: float, a: float) -> float:
        """The upper face at the share q of the way out."""
        t = min(1.0, max(0.0, (q - 0.52) / 0.48))
        wave = 0.0007 * math.sin(3 * a + 0.7) + 0.0005 * math.sin(7 * a) - 0.0030 * lip(a)
        return floor + lift * t * t * (3 - 2 * t) * 0.72 + lift * 0.28 * t * t + wave * t

    n = 52
    turn = [math.tau * k / n for k in range(n)]

    def ring(q: float, drop: float, face, swell: float = 0.0) -> list[Vector]:
        out = []
        for a in turn:
            r = r_pan * q * (1.0 + (rim(a) - 1.0) * q * q) + swell
            x, z = r * math.cos(a), r * math.sin(a)
            out.append(V(x, high(q, a) - drop + face(x, z) * min(1.0, 2.2 - 2.0 * q), z))
        return out

    rings = [ring(q, 0.0, dent) for q in (0.40, 0.50, 0.59, 0.67, 0.75, 0.83, 0.90, 0.96)]
    rings += [ring(1.0, -0.0001, dent, -0.0004), ring(1.0, thick * 0.35, dent, 0.0005), ring(1.0, thick * 0.80, dent, 0.0003), ring(1.0, thick * 1.10, back, -0.0006)]
    rings += [ring(q, thick * 1.05, back) for q in (0.93, 0.84, 0.74, 0.63, 0.50, 0.36, 0.20)]
    s.loft("forged", rings, cap0=False, cap1=False)
    # the tallow: a skin over the floor with the stump of older candles round the pricket, its edge ragged, a tongue of it at the bent rim
    m = 40
    pool = []
    for q, h in ((0.0, 0.0), (0.26, 0.0001), (0.36, -0.0010), (0.56, -0.0018), (0.76, -0.0022), (0.90, -0.0029), (0.97, -0.0040), (1.0, -0.0056)):
        if q == 0.0:
            pool.append(V(0, floor + 0.0052, 0))
            continue
        row = []
        for k in range(m):
            a = math.tau * k / m
            edge = 0.0365 + 0.0024 * math.sin(3 * a + 2.0) + 0.0016 * math.sin(5 * a + 0.5) + 0.0006 * math.sin(9 * a + 4.0) + 0.0150 * lip(a)
            r = edge * q
            lump = (0.0005 * math.sin(3 * a + 9 * q) + 0.0004 * math.sin(7 * a - 5 * q)) * min(1.0, max(0.0, 5.0 * q - 1.3))
            x, z = r * math.cos(a), r * math.sin(a)
            rise = max(0.0, high(min(1.0, r / r_pan), a) - floor)
            row.append(V(x, floor + 0.0052 + h + lump + rise * (0.95 if q > 0.5 else 0.0), z))
        pool.append(row)
    s.loft("wax", list(reversed(pool)), cap0=False)
    ca, sa = math.cos(spill), math.sin(spill)
    over, y1 = r_pan * rim(spill), high(1.0, spill)
    knots = [(0.70, 0.0000, 0.0105, 0.0009), (0.86, 0.0006, 0.0080, 0.0019), (0.975, 0.0010, 0.0060, 0.0022), (1.022, -0.0012, 0.0050, 0.0024), (1.026, -0.0060, 0.0042, 0.0023),
             (0.998, -0.0115, 0.0034, 0.0021), (0.976, -0.0170, 0.0028, 0.0021), (0.970, -0.0205, 0.0032, 0.0028), (0.969, -0.0232, 0.0018, 0.0016)]
    run = [curve(knots, k / 16.0) for k in range(17)]
    s.sweep("wax", [V(over * q * ca, (high(q, spill) if q < 1.0 else y1) + d, over * q * sa) for q, d, _w, _h in run], [ell(w, h, 8) for _q, _d, w, h in run], hint=V(ca, 0.8, sa))
    # the pricket: a square spike drawn to a point, standing through the tallow
    base, top = floor + 0.0030, floor + 0.0052 + 0.0150
    spike = lambda w, y, x=0.0: [V(x + w, y, w), V(x - w, y, w), V(x - w, y, -w), V(x + w, y, -w)]
    s.loft("forged", [spike(0.0031, base), spike(0.0024, base + 0.006), spike(0.0014, top - 0.004, 0.0003), V(0.0005, top, 0.0002)], m=Matrix.Rotation(0.5, 4, "Y"))
    # the tang under the pan, the ferrule and the grip, a little out of true as a whittled one is
    s.lathe("forged", [(0.0118, 0.0595), (0.0086, 0.0615), (0.0070, 0.0650), (0.0078, 0.0690), (0.0125, 0.0722), (0.0190, 0.0742)], 10, close_ends=False, rot=0.2)
    s.lathe("forged", [(0.0172, 0.0440), (0.0188, 0.0446), (0.0190, 0.0500), (0.0184, 0.0566), (0.0170, 0.0590), (0.0100, 0.0602)], 18, close_ends=False)
    ys = [(-0.0600, 0.0125), (-0.0585, 0.0158), (-0.0545, 0.0184), (-0.0502, 0.0191), (-0.0488, 0.0179), (-0.0474, 0.0192), (-0.0300, 0.0193), (-0.0100, 0.0184),
          (0.0080, 0.0183), (0.0290, 0.0187), (0.0334, 0.0186), (0.0348, 0.0174), (0.0362, 0.0184), (0.0460, 0.0174)]
    body = []
    for y, r in ys:
        body.append([V(r * (1.0 + 0.018 * math.sin(2 * a + 14 * y) + 0.012 * math.sin(5 * a + 0.6)) * math.cos(a), y, r * 0.985 * (1.0 + 0.014 * math.sin(3 * a + 1.0 - 9 * y)) * math.sin(a))
                     for a in (math.tau * k / 18 for k in range(18))])
    s.loft("timber", body)
    s.lathe("forged", [(0.0, -0.0632), (0.0040, -0.0628), (0.0052, -0.0612), (0.0082, -0.0608), (0.0085, -0.0594)], 9, close_ends=False, rot=0.4)       # the tang clenched over a washer
    # a rat-tail hook drawn out from under the rim and curled in, to hang it from a nail
    a0 = spill + math.pi * 0.83
    c, d = math.cos(a0), math.sin(a0)
    r0, y0 = r_pan * rim(a0), high(1.0, a0) - thick * 0.6
    path = [(r0 - 0.0130, high(0.77, a0) - thick - 0.0008), (r0 - 0.0060, high(0.89, a0) - thick - 0.0004), (r0 + 0.0010, y0 - 0.0002)]
    for k in range(15):
        ang = 0.10 + 4.70 * k / 14
        q = 0.0112 * (1.0 - 0.062 * ang) - 0.0014 * max(0.0, ang - 2.6)
        path.append((r0 + 0.0068 + q * math.sin(ang), y0 + 0.0004 - 0.0112 + q * math.cos(ang)))
    s.sweep("forged", [V(r * c, y, r * d) for r, y in path], [ell(0.0011 + 0.0004 * k / 17, 0.0056 * (1 - k / 17) ** 0.8 + 0.0013, 8) for k in range(18)], hint=V(-d, 0, c))
    return s, {"grip_main": V(0, 0, 0), "WaxSeat": V(0, floor + 0.0048, 0)}


BUILDERS = {"sword": build_sword, "knife": build_knife, "throwing_knife": build_throwing_knife, "handaxe": build_handaxe, "club": build_club,
            "pitchfork": build_pitchfork, "bow": build_bow, "crossbow": build_crossbow, "bolt": build_bolt, "hand_lantern": build_hand_lantern, "lantern_bail": build_lantern_bail,
            "torch": build_torch, "candle_holder": build_candle_holder}
