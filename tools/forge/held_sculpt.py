"""Sculpted held items, today the candle holder of the dream village. Blender 5.3 Python only; imported by forge_held.py (kind "sculpt").
The weapons, the torch and the buckler are forged in tools/forge/weapons, the lantern in tools/forge/lantern.

Every builder works in GODOT coordinates (x right, y up = shaft direction, -z forward) and returns (Sculpt, markers). `Sculpt`
lofts sections, swept shafts and lathes into one bmesh with a material class per face, splits the edges sharper than
SPLIT_DEG (crisp bevels, smooth curves) and writes glTF-ready normals. Deterministic: the only randomness is `random.Random(seed)`.
Material classes (the glTF material is named held_<class>; the game swaps it for a kit shader, see FpRig.MATERIALS):
  forged (blackened forged iron), timber, wax.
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


# =============================================================================================== items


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


BUILDERS = {"candle_holder": build_candle_holder}
