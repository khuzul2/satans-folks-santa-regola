"""Village and forest pieces of the mood plan: thatched roofs, market cross, hides on X frames, graves, church tower, tall pines, cave roots.

    python tools/gd.py forge tools/forge/forge_mood.py content_src/models/mood.json          (every recipe)
    python tools/gd.py forge tools/forge/forge_mood.py content_src/models/mood.json hide_    (ids that start with hide_)
    python tools/gd.py forge tools/forge/forge_mood.py content_src/models/graves.json        (wooden crosses and the open grave)

Writes assets/forged/props/<id>.glb + .json. Deterministic. Metres; Z up in Blender is Y up in the .glb; origin on the
ground at the middle of the footprint, except the roofs. Materials are named slots without textures (mood_thatch, mood_stone,
mood_timber, mood_hide, mood_soil): the game puts its own kit materials on them.

A thatched roof is a drop-in for mk/roof-round-tiles-<span>x<length>: same origin (wall top + 0.596), ridge along Godot Z.
It is hipped and closes the house on all four sides, so the gable pieces and the door awning are left out. Its eave hangs
0.72 m out and 1.08 m below the origin: 2.5 m above the ground on a one-storey house, its cut edge 0.3 m lower. Thatch UVs:
v runs up the slope, one unit is 1.6 m.
"""
from __future__ import annotations

import math
import random
import sys
from pathlib import Path

import bpy
import bmesh  # after bpy: the bpy module of pip only offers bmesh once it is loaded
from mathutils import Matrix, Vector, noise

sys.path.insert(0, str(Path(__file__).resolve().parent))
import forge_common as fc  # noqa: E402
import hide_shape  # noqa: E402

SLOTS = {"thatch": "#6A6150", "stone": "#5A5A57", "timber": "#3E342B", "hide": "#5A1815", "soil": "#2C241E"}
TILE = {"thatch": 1.6, "stone": 1.2, "timber": 0.6, "hide": 1.0, "soil": 1.2}


def nvec(p: Vector) -> Vector:
    """Smooth noise in three directions. Not Blender's noise_vector: that one starts from other random offsets in every run."""
    return Vector((noise.noise(p), noise.noise(p + Vector((31.7, 11.3, 5.9))), noise.noise(p + Vector((7.1, 43.9, 23.3)))))


class Mesh:
    """Faces with a slot, optional UVs and a smooth flag."""

    def __init__(self) -> None:
        self.v: list[tuple[float, float, float]] = []
        self.f: list[tuple[list[int], str, list | None]] = []
        self.light: dict[int, Vector] = {}                              # face -> the normal all its corners take

    def vert(self, p) -> int:
        self.v.append((float(p[0]), float(p[1]), float(p[2])))
        return len(self.v) - 1

    def face(self, ids: list[int], slot: str, uv: list | None = None, light: Vector | None = None) -> None:
        if light is not None:
            self.light[len(self.f)] = light
        self.f.append((list(ids), slot, uv))

    def rings(self, rings: list[list[int]], slot: str, closed: bool = True, cap: bool = False, uvs: list | None = None) -> None:
        for k in range(len(rings) - 1):
            a, b = rings[k], rings[k + 1]
            n = len(a)
            for i in range(n if closed else n - 1):
                j = (i + 1) % n
                uv = [uvs[k][i], uvs[k][i + 1], uvs[k + 1][i + 1], uvs[k + 1][i]] if uvs else None
                self.face([a[i], a[j], b[j], b[i]], slot, uv)
        if cap:
            self.face(list(reversed(rings[0])), slot)
            self.face(rings[-1], slot)

    def pole(self, a, b, r0: float, r1: float, slot: str, rng: random.Random, sides: int = 6, parts: int = 4, bend: float = 0.03) -> None:
        """A round stick with a slight bend and uneven thickness."""
        a, b = Vector(a), Vector(b)
        q = Vector((0, 0, 1)).rotation_difference((b - a).normalized())
        off = q @ Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), 0)) * bend
        rings = []
        for k in range(parts + 1):
            t = k / parts
            c = a.lerp(b, t) + off * math.sin(math.pi * t)
            r = (r0 + (r1 - r0) * t) * rng.uniform(0.92, 1.08)
            rings.append([self.vert(c + q @ Vector((math.cos(math.tau * i / sides) * r, math.sin(math.tau * i / sides) * r, 0)))
                          for i in range(sides)])
        self.rings(rings, slot, cap=True)

    def lashing(self, c, axis, r: float, rng: random.Random, turns: int = 3) -> None:
        """Turns of dark cord. Cord shares the wood's slot: grey fibre on grey poles, and no surface of its own."""
        q = Vector((0, 0, 1)).rotation_difference(Vector(axis).normalized())
        for k in range(turns):
            z = (k - (turns - 1) / 2) * 0.026
            tilt = Matrix.Rotation(rng.uniform(-0.2, 0.2), 3, "X")
            rings = []
            for rr, dz in ((r, -0.012), (r + 0.014, 0.0), (r, 0.012)):
                rings.append([self.vert(Vector(c) + q @ (tilt @ Vector((math.cos(math.tau * i / 7) * rr, math.sin(math.tau * i / 7) * rr, z + dz)))) for i in range(7)])
            self.rings(rings, "timber")

    def block(self, size, centre, slot: str, rng: random.Random, wear: float = 0.02, bevel: float = 0.04, turn: float = 0.0, cuts: int = 2,
              taper: float = 1.0) -> None:
        """A weathered stone: subdivided box, corners pulled in, faces uneven."""
        bm = bmesh.new()
        bmesh.ops.create_cube(bm, size=2.0)
        bmesh.ops.subdivide_edges(bm, edges=list(bm.edges), cuts=cuts, use_grid_fill=True)
        h = Vector(size) / 2
        rot = Matrix.Rotation(turn, 3, "Z")
        seed = Vector((rng.uniform(0, 50), rng.uniform(0, 50), rng.uniform(0, 50)))
        base = len(self.v)
        # Blender numbers the parts of a subdivided cube differently on every run: in a fixed order the same recipe gives the same file
        for v in bm.verts:
            v.co = [round(c, 5) for c in v.co]
        bm.verts.sort(key=lambda v: (v.co.z + 2.0) * 10000.0 + (v.co.y + 2.0) * 100.0 + v.co.x)
        bm.verts.index_update()
        bm.faces.sort(key=lambda f: sum(c * k for c, k in zip(f.calc_center_median(), (1.0, 100.0, 10000.0))))
        for v in bm.verts:
            c = v.co.copy()
            at_edge = sum(1 for i in range(3) if abs(c[i]) > 0.99)
            p = Vector((c.x * h.x, c.y * h.y, c.z * h.z))
            if at_edge >= 2:
                for i in range(3):
                    if abs(c[i]) > 0.99:
                        p[i] -= math.copysign(min(bevel, h[i] * 0.4) * (0.5 if at_edge == 2 else 0.75), c[i])
            k = 1.0 + (taper - 1.0) * (c.z + 1) / 2
            p.x *= k
            p.y *= k
            d = nvec(p * 2.3 + seed) * wear + nvec(p * 7.0 + seed) * wear * 0.45
            self.vert(rot @ (p + d) + Vector(centre))
        for f in bm.faces:
            ring = [base + v.index for v in f.verts]
            first = ring.index(min(ring))
            self.face(ring[first:] + ring[:first], slot)
        bm.free()

    def to_object(self, name: str, sharp_deg: float = 38.0) -> bpy.types.Object:
        me = bpy.data.meshes.new(name)
        me.from_pydata(self.v, [], [f[0] for f in self.f])
        slots = sorted({f[1] for f in self.f})
        for s in slots:
            me.materials.append(slot_material(s))
        me.update()
        uv = me.uv_layers.new(name="UVMap")
        for poly, (_, slot, puv) in zip(me.polygons, self.f):
            poly.material_index = slots.index(slot)
            poly.use_smooth = True
            n = poly.normal
            ax = max(range(3), key=lambda i: abs(n[i]))
            a, b = [(1, 2), (0, 2), (0, 1)][ax]
            for k, li in enumerate(poly.loop_indices):
                co = me.vertices[me.loops[li].vertex_index].co
                uv.data[li].uv = puv[k] if puv else (co[a] / TILE[slot], co[b] / TILE[slot])
        me.set_sharp_from_angle(angle=math.radians(sharp_deg))
        if self.light:
            normals = [Vector(c.vector) for c in me.corner_normals]
            for i, n in self.light.items():
                for li in me.polygons[i].loop_indices:
                    normals[li] = n
            me.normals_split_custom_set(normals)
        obj = bpy.data.objects.new(name, me)
        bpy.context.scene.collection.objects.link(obj)
        return obj


def slot_material(slot: str) -> bpy.types.Material:
    name = "mood_" + slot if slot.islower() else slot
    if name in bpy.data.materials:
        return bpy.data.materials[name]
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    b.inputs["Base Color"].default_value = (*[fc._srgb_to_linear(c) for c in fc._hex(SLOTS[slot])], 1.0)
    b.inputs["Roughness"].default_value = 0.95
    m.use_backface_culling = slot not in ("hide", "thatch", "Needles_Tall")
    return m


def fbm(x: float, y: float, z: float = 0.0) -> float:
    return noise.fractal(Vector((x, y, z)), 0.9, 2.0, 4)


# ------------------------------------------------------------------------------------------------------- thatch

EAVE_OUT = 0.72
EAVE_Z = -1.08
THICK = 0.30
HIP = 0.24                      # how far the ridge ends stand in from the end walls, in half spans: steep hips, not a cone
BLUNT = 0.46                    # half width of the ridge's back
FRINGE_STEP = 0.066             # metres between two strands of the ragged edge
CUT_V = -3.0                    # the band of cut straw ends has its v below this (in the .glb, 1 - v, above 4): squeezed to stipple


def _loop(a: float, hx: float, hy: float, radius: float) -> tuple[float, float]:
    """Point at share a (0 to 1) of the outline of a rounded rectangle, evenly spaced along its length."""
    r = max(min(radius, hx, hy), 0.001)
    sx, sy, q = 2 * (hx - r), 2 * (hy - r), math.pi * r / 2
    d = (a % 1.0) * (2 * sx + 2 * sy + 4 * q)
    parts = ((sx, "l", (-hx + r, -hy), (1, 0)), (q, "c", (hx - r, -hy + r), -math.pi / 2), (sy, "l", (hx, -hy + r), (0, 1)),
             (q, "c", (hx - r, hy - r), 0.0), (sx, "l", (hx - r, hy), (-1, 0)), (q, "c", (-hx + r, hy - r), math.pi / 2),
             (sy, "l", (-hx, hy - r), (0, -1)), (q, "c", (-hx + r, -hy + r), math.pi))
    for ln, kind, p, e in parts:
        if d <= ln + 1e-9:
            if kind == "l":
                return p[0] + e[0] * d, p[1] + e[1] * d
            t = e + d / r
            return p[0] + math.cos(t) * r, p[1] + math.sin(t) * r
        d -= ln
    return -hx + r, -hy


def _side_loop(a: float, hx: float, hy: float, radius: float, foot: tuple[float, float, float]) -> tuple[float, float]:
    """Like _loop, but share a is measured on the eave's outline `foot` and carried to the same place on the same side of this ring,
    so that straw and rain lanes run straight up the slope instead of slanting round the roof."""
    def spans(x: float, y: float, r: float) -> list[float]:
        r = max(min(r, x, y), 0.001)
        q = math.pi * r / 2
        return [2 * (x - r), q, 2 * (y - r), q] * 2

    eave, ring = spans(*foot), spans(hx, hy, radius)
    d, done = (a % 1.0) * sum(eave), 0.0
    for ln, here in zip(eave, ring):
        if d <= ln + 1e-9:
            return _loop((done + here * d / max(ln, 1e-9)) / sum(ring) * (1 - 1e-9), hx, hy, radius)
        d -= ln
        done += here
    return _loop(0.0, hx, hy, radius)


def _wave(points: list[float], a: float) -> float:
    """A closed soft line through evenly spaced points, a from 0 to 1."""
    q = (a % 1.0) * len(points)
    i = int(q)
    f = q - i
    f = f * f * (3 - 2 * f)
    return points[i % len(points)] * (1 - f) + points[(i + 1) % len(points)] * f


def build_thatch(p: dict) -> tuple[Mesh, dict]:
    """`corner` (metres) lets the eave hang lower at the four corners only: on two storeys the lit upper windows stay clear of it."""
    m = Mesh()
    rng = random.Random(p["seed"])
    hs, hl, rise = p["span"] / 2, p["length"] / 2, p["rise"]
    ridge = max(hl - hs * p.get("hip", HIP), 0.60)          # half length of the ridge
    ox, oy = hs + EAVE_OUT, hl + EAVE_OUT
    n, courses = 60, 9
    sway = 0.12 + 0.016 * p["length"]
    foot = (ox, oy, 0.91)
    # a patch that slid: a hollow high up, the straw heaped below it, the eave pushed down
    slump_side = rng.choice((-1, 1))
    slump_y, slump_w = rng.uniform(-0.35, 0.35) * hl, rng.uniform(0.7, 1.0)

    wander = [rng.uniform(-0.10, 0.07) for _ in range(11)]   # the eave line wanders over metres, then frays point by point
    fray = [rng.uniform(-0.035, 0.025) for _ in range(n)]

    def ragged(a: float) -> float:
        x, y = _loop(a, *foot)
        q = (a % 1.0) * n
        i = int(q)
        z = _wave(wander, a) + fray[i % n] * (1 - q + i) + fray[(i + 1) % n] * (q - i)
        away = math.hypot(ox - abs(x), oy - abs(y))          # metres from the nearest corner of the eave
        z -= p.get("corner", 0.0) * max(0.0, 1.0 - away) ** 1.3
        if x * slump_side > ox - 0.2:
            z -= 0.10 * math.exp(-((y - slump_y) / slump_w) ** 2)
        return z

    def surf(t: float, i: int) -> Vector:
        """t: 0 at the eave, 1 at the ridge."""
        w = 1.0 - t
        hx, hy = BLUNT + (ox - BLUNT) * w, ridge + (oy - ridge) * w
        x, y = _side_loop(i / n, hx, hy, 0.16 + 0.75 * w, foot)
        z = EAVE_Z + (rise - EAVE_Z) * (t ** 0.94) + 0.16 * math.sin(math.pi * t)
        z -= sway * math.cos(min(abs(y) / max(hl, 0.1), 1.0) * math.pi / 2) * t                 # the ridge sags in the middle
        z += ragged(i / n) * w ** 2.2
        bump = 0.17 * fbm(x * 0.55 + p["seed"] * 7.1, y * 0.55, z * 0.55) + 0.075 * fbm(x * 1.5, y * 1.5 + p["seed"], z * 1.5)
        if x * slump_side > 0:
            here = math.exp(-((y - slump_y) / slump_w) ** 2)
            bump += here * (0.13 * math.exp(-((t - 0.22) / 0.12) ** 2) - 0.17 * math.exp(-((t - 0.52) / 0.16) ** 2))
        nrm = Vector((x / max(ox, 0.1), y / max(oy, 0.1), 0.8)).normalized()
        return Vector((x, y, z)) + nrm * bump * min(1.0, 0.45 + 2.0 * t)

    def side_uv(ids: list[int], vs: list[float]) -> list:
        """Straw lies straight down the slope of its side: u runs along that side's eave, so the only seams are the hips."""
        q = [Vector(m.v[i]) for i in ids]
        mid = sum(q, Vector()) / len(q)
        nrm = (q[2] - q[0]).cross(q[3] - q[1])
        across = abs(nrm.x) * 1.0 > abs(nrm.y) * 1.0
        shift = (3.7 if across else 0.0) + (1.9 if (mid.x if across else mid.y) > 0 else 0.0)      # opposite slopes read other straw
        return [((c.y if across else c.x) / TILE["thatch"] + shift, v) for c, v in zip(q, vs)]

    def band(rows: list[list[int]], vs: list[tuple[float, float]]) -> None:
        for k, (v0, v1) in enumerate(vs):
            for i in range(n):
                j = (i + 1) % n
                ids = [rows[k][i], rows[k][j], rows[k + 1][j], rows[k + 1][i]]
                m.face(ids, "thatch", side_uv(ids, [v0, v0, v1, v1]))

    slope = math.hypot(ox, rise - EAVE_Z)
    # the first course is short: there the straw rolls over the edge
    ts = [0.0, 0.035] + [0.035 + 0.965 * k / (courses - 1) for k in range(1, courses)]
    rings = [[m.vert(surf(t, i)) for i in range(n)] for t in ts]
    band(rings, [(slope * a / TILE["thatch"], slope * b / TILE["thatch"]) for a, b in zip(ts, ts[1:])])
    m.face(rings[-1], "thatch", [(m.v[i][0] / 1.6, m.v[i][1] / 1.6) for i in rings[-1]])

    # The cut ends of the eave, and the underside back to the wall.
    under = []
    for inset, dz in ((0.07, -THICK * 0.80), (0.32, -THICK), (EAVE_OUT + 0.20, 0.58)):
        ring = []
        for i in range(n):
            x, y = _side_loop(i / n, ox - inset, oy - inset, 0.86, foot)
            ring.append(m.vert((x, y, EAVE_Z + dz + (ragged(i / n) if inset < 0.4 else 0.0))))
        under.append(ring)
    band([under[2], under[1], under[0]], [(-0.9, -0.3), (-0.3, -0.16)])
    band([under[0], rings[0]], [(CUT_V - 1.1, CUT_V)])
    # a lid on the wall heads: through open timber work one looked up into the roof and out at the sky
    lx, ly = ox - EAVE_OUT - 0.20, oy - EAVE_OUT - 0.20
    lid = [m.vert((x, y, EAVE_Z + 0.58)) for x, y in ((-lx, -ly), (-lx, ly), (lx, ly), (lx, -ly))]
    m.face(lid, "thatch", [(m.v[i][0] / 1.6, -0.9) for i in lid])

    # The frayed edge: one strand beside the other, uneven, in bunches. A fourth hang over the band of cut ends, the rest from under it.
    per = 4 * (ox + oy)
    count = int(per / FRINGE_STEP)
    bunch = 0.0
    for k in range(count):
        if k % 5 == 0:
            bunch = rng.random()
        a = (k + rng.uniform(-0.3, 0.3)) / count
        over = k % 4 == 0
        half = (rng.uniform(0.2, 0.45) if over else rng.uniform(0.4, 0.85)) * FRINGE_STEP / per
        inset = 0.0 if over else rng.choice((0.04, 0.06, 0.09))
        e = 1 / n
        base = math.floor(a / e) * e                           # on the straight edge between two eave points, not on the true curve
        f = (a - base) / e
        (xa, ya), (xb, yb) = _side_loop(base, ox - inset, oy - inset, 0.88, foot), _side_loop(base + e, ox - inset, oy - inset, 0.88, foot)
        x0, y0 = xa + (xb - xa) * f, ya + (yb - ya) * f
        along = Vector((xb - xa, yb - ya, 0)).normalized() * half * per
        z = EAVE_Z + ragged(a) + (0.03 if over else -THICK * rng.uniform(0.35, 0.7))
        drop = (0.10 if over else 0.02) + 0.15 * (0.3 + 0.7 * bunch) * rng.random() ** 1.5 + (0.10 * rng.random() if rng.random() < 0.04 else 0.0)
        low = (z if over else EAVE_Z + ragged(a) - THICK) - drop
        side = rng.uniform(-0.03, 0.03)
        # a leaning wisp, pointed at both ends: with a straight upper edge it looked like cut-out paper
        lean = 1.0 if k % 2 else -1.0
        belly = z - (0.30 + 0.25 * bunch) * (z - low)
        ids = [(x0 - lean * along.x, y0 - lean * along.y, z), (x0 + side * along.normalized().x, y0 + side * along.normalized().y, low),
               (x0 + 0.35 * lean * along.x, y0 + 0.35 * lean * along.y, belly)]
        u = per * a / TILE["thatch"]
        tall = (z - low) / TILE["thatch"]
        # v eight tiles down: below the band of cut ends, by which house_age.gdshaderinc knows the wisps (1 - v there: 8 to 9) and keeps them as dark as the straw behind
        uvs = [(u - lean * 0.02, tall - 8.0), (u, -8.0), (u + lean * 0.02, tall * 0.6 - 8.0)]
        if lean < 0:                                            # mirrored: turned round again, so that every wisp faces outwards
            ids, uvs = ids[::-1], uvs[::-1]
        m.face([m.vert(c) for c in ids], "thatch", uvs)

    # Ridge: a thicker saddle of straw, pinned with crossed hazel rods.
    prof = 7
    steps = max(int(ridge * 2 / 0.5), 3)
    saddle, suv = [], []
    tan = (rise - EAVE_Z) / (ox - BLUNT)
    for s in range(steps + 1):
        y = -ridge - 0.06 + (2 * ridge + 0.12) * s / steps
        low = 0.72 + (0.14 if s % 2 else 0.0) + rng.uniform(-0.05, 0.05)
        zc = rise - sway * math.cos(min(abs(y) / max(hl, 0.1), 1.0) * math.pi / 2) + rng.uniform(-0.03, 0.04)
        ring = []
        for j in range(prof):
            u = (j / (prof - 1)) * 2 - 1
            d = abs(u) * low
            x = u * (0.16 + d * 0.62)
            z = zc + 0.15 - max(0.0, abs(x) - BLUNT * 0.55) * tan * 0.86 - 0.05 * abs(u) - (0.12 if abs(u) > 0.99 else 0.0)
            z += 0.17 * fbm(x * 0.55 + p["seed"] * 7.1, y * 0.55, zc * 0.55) + rng.uniform(-0.015, 0.015)
            ring.append(m.vert((x, y, z)))
        saddle.append(ring)
        suv.append([(y / 1.6, j / 3.0) for j in range(prof)])
    m.rings(saddle, "thatch", closed=False, uvs=suv)
    for s in range(1, steps - 1):                                # none at the ends: they stood out against the sky
        for side in (0, prof - 1):
            inner = 2 if side == 0 else prof - 3
            for a, b in ((saddle[s][side], saddle[s + 1][inner]), (saddle[s + 1][side], saddle[s][inner])):
                va, vb = Vector(m.v[a]), Vector(m.v[b])
                up = Vector((0.03 if side else -0.03, 0, 0.03))
                m.pole(va + up, vb + up, 0.016, 0.012, "timber", rng, sides=3, parts=1, bend=0.0)
    return m, {}


def build_thatch_collar(p: dict) -> tuple[Mesh, dict]:
    """A roll of straw round a chimney of `side` metres. The builder shears it to the slope, so its own ground is level."""
    m = Mesh()
    rng = random.Random(p["seed"])
    h, n = p["side"] / 2, 28
    rings, uvs = [], []
    for out, z in ((-0.06, 0.20), (0.05, 0.25), (0.20, 0.20), (0.34, 0.06), (0.42, -0.16)):
        ring = []
        for i in range(n):
            x, y = _loop(i / n, h + out, h + out, 0.03 + max(out, 0.0) * 0.8)
            k = fbm(x * 1.7 + p["seed"], y * 1.7)
            q = 1.0 + 0.10 * k * (out > 0.0)
            ring.append(m.vert((x * q, y * q, z + 0.07 * k + rng.uniform(-0.02, 0.02))))
        rings.append(ring)
        uvs.append([(8 * h * i / n / 1.6, 0.9 - 0.25 * len(uvs)) for i in range(n + 1)])
    m.rings(list(reversed(rings)), "thatch", uvs=list(reversed(uvs)))
    return m, {}


# ---------------------------------------------------------------------------------------------------- stone cross

def build_market_cross(p: dict) -> tuple[Mesh, dict]:
    m = Mesh()
    rng = random.Random(p["seed"])
    z = -0.12
    for step, (r, h, k) in enumerate(((1.75, 0.34, 8), (1.25, 0.27, 8), (0.80, 0.26, 4))):
        for i in range(k):                                                         # stones round an uneven ring
            a = math.tau * (i + 0.5) / k + step * 0.2
            deep = 0.62 if k == 4 else 0.84
            wide = 2 * (r - deep / 2) * math.tan(math.pi / k) * (1.12 if k == 8 else 1.0)
            c = (math.cos(a) * (r - deep / 2), math.sin(a) * (r - deep / 2), z + h / 2 + rng.uniform(-0.025, 0.02))
            m.block((deep, wide, h), c, "stone", rng, 0.035, 0.06, a + rng.uniform(-0.03, 0.03))
        z += h * 0.96
    m.block((1.08, 1.08, 0.16), (0, 0, z - 0.09), "stone", rng, 0.02, 0.05, 0.2)
    m.block((0.84, 0.84, 0.52), (0, 0, z + 0.20), "stone", rng, 0.03, 0.09, 0.2, taper=0.86)       # socket stone
    z += 0.44
    lean = Matrix.Rotation(math.radians(2.6), 4, "Y") @ Matrix.Rotation(math.radians(-1.2), 4, "X")
    base = len(m.v)
    top = p["height"] - z
    rings = []
    for k in range(11):                                                                              # eight-sided worn shaft
        t = k / 10
        w = 0.30 - 0.085 * t + (0.03 if k == 0 else 0.0)                                     # thick enough to hide behind
        ring = []
        for i in range(8):
            a = math.tau * (i + 0.5) / 8 + 0.2
            q = Vector((math.cos(a) * w, math.sin(a) * w, top * 0.80 * t))
            ring.append(m.vert(q + nvec(q * 3.1 + Vector((3, 1, 4))) * 0.022 + nvec(q * 9.0) * 0.009))
        rings.append(ring)
    m.rings(rings, "stone", cap=True)
    hz = top * 0.80
    m.block((0.56, 0.52, 0.15), (0, 0, hz), "stone", rng, 0.014, 0.04, 0.2)                          # collar
    m.block((0.36, 0.27, 1.00), (0, 0, hz + 0.54), "stone", rng, 0.016, 0.022, 0.2, cuts=3)          # upright of the head
    c, s = math.cos(0.2), math.sin(0.2)
    m.block((0.62, 0.25, 0.33), (-0.44 * c, -0.44 * s, hz + 0.62), "stone", rng, 0.016, 0.022, 0.2, cuts=3)  # whole arm
    m.block((0.36, 0.24, 0.30), (0.31 * c, 0.31 * s, hz + 0.61), "stone", rng, 0.050, 0.03, 0.2, cuts=3)     # broken arm
    for i in range(base, len(m.v)):
        q = lean @ (Vector(m.v[i])) + Vector((0, 0, z - 0.02))
        m.v[i] = (q.x, q.y, q.z)
    m.block((0.30, 0.17, 0.19), (0.62, -1.28, 0.56), "stone", rng, 0.04, 0.05, 0.9)                 # the fallen arm on the step
    return m, {}


# --------------------------------------------------------------------------------------------------- hide frames

def build_hide_frame(p: dict) -> tuple[Mesh, dict]:
    """A raw skin stretched on two crossed poles, flesh side to -Y (Godot +Z), with two spreader sticks behind it. `loose` names the feet whose
    cord gave way ("fore" or "hind", -1 left or 1 right): there the skin sags. `sag` lets the whole skin hang slack between its feet."""
    m = Mesh()
    rng = random.Random(p["seed"])
    h, hw = p["height"], p["width"] / 2
    loose = [(hide_shape.FORE_FOOT if which == "fore" else hide_shape.HIND_FOOT, side) for which, side in p.get("loose", [])]
    feet = [(-hw, 0.0), (hw, 0.07)]
    for sx, y in feet:                                                             # the crossed poles stand in the mud, tops wide apart
        m.pole((sx * 1.02, y, -0.18), (-sx * 0.98, y * 0.4, h * rng.uniform(1.0, 1.07)), 0.055, 0.034, "timber", rng, 7, 5, 0.035)
    m.pole((0.0, 0.95, -0.12), (0.0, 0.10, h * 0.56), 0.048, 0.036, "timber", rng, 6, 3, 0.03)       # prop behind
    m.lashing((0, 0.045, h * 0.5), (0.0, 1.0, 0.15), 0.085, rng, 4)
    z0, z1 = h * 0.12, h * 0.95
    for at, half in ((0.86, 0.80), (0.21, 0.74)):                                   # spreaders: their ends show beside the skin
        z = z0 + (z1 - z0) * at
        m.pole((-hw * half - rng.uniform(0.0, 0.16), -0.045, z + rng.uniform(-0.07, 0.07)), (hw * half + rng.uniform(0.0, 0.16), -0.045, z + rng.uniform(-0.07, 0.07)),
               0.020, 0.015, "timber", rng, 5, 3, 0.03)

    def place(x: float, z: float) -> tuple[float, float]:
        """Shares of the skin to metres: a foot whose cord gave way swings down and in, and takes its leg with it."""
        dx, dz = 0.0, -p.get("sag", 0.0) * max(0.0, 1.0 - abs(x)) ** 2 * (0.4 + 0.6 * z)
        for i, side in loose:
            fx, fz = side * hide_shape.HALF[i][0], hide_shape.HALF[i][1]
            near = max(0.0, 1.0 - math.hypot((x - fx) / 0.75, (z - fz) / 0.42)) ** 0.8
            dx -= side * near * (0.42 if fz > 0.5 else 0.34)
            dz -= near * (0.30 if fz > 0.5 else 0.12)
        return (x + dx) * hw * 0.94, z0 + (z1 - z0) * (z + dz)

    corners = hide_shape.outline()
    shares: list[tuple[float, float]] = []                                         # torn outline: the feet stay, the runs between them wander
    feet_at: list[tuple[int, int, int]] = []
    count = len(corners)
    for i, (x, z) in enumerate(corners):
        for foot in (hide_shape.FORE_FOOT, hide_shape.HIND_FOOT):
            if i in (foot, count - foot):
                feet_at.append((len(shares), foot, 1 if i == foot else -1))
        x2, z2 = corners[(i + 1) % count]
        shares.append((x * rng.uniform(0.95, 1.03), z + rng.uniform(-0.012, 0.012)))
        shares.append(((x + x2) / 2 + rng.uniform(-0.05, 0.05), (z + z2) / 2 + rng.uniform(-0.022, 0.022)))
    n = len(shares)
    zc = 0.46

    def skin(x: float, z: float) -> float:
        """Distance in front of the poles: a taut sheet, hollow between the legs, with the ribs and spine pressed through and folds to the feet."""
        side = abs(x) / (hw * 0.5)
        mid = z0 + (z1 - z0) * zc
        ribs = 0.016 * math.sin((z + 0.22 * abs(x)) * 34.0) * max(0.0, 1 - side) * max(0.0, 1 - abs(z - mid - 0.12 * h) / (0.26 * h))
        spine = 0.026 * math.exp(-(x / 0.035) ** 2)
        folds = 0.020 * math.sin(math.atan2(abs(z - mid), abs(x) + 0.05) * 15.0 + p["seed"]) * min(1.0, math.hypot(x, z - mid) / (0.4 * h)) ** 2
        return -0.185 + 0.045 * max(0.0, 1 - side ** 2) - ribs - spine - folds + 0.045 * fbm(x * 2.4 + p["seed"], z * 2.4)

    front, back, flat = [], [], []
    for k, s in enumerate((1.0, 0.90, 0.72, 0.50, 0.26)):
        ring, rear, uvs = [], [], []
        for i, (x, z) in enumerate(shares):
            core = max(min(z, zc + 0.30), zc - 0.30)                                # every ring closes on the spine, not on one point
            u, v = x * s, core + (z - core) * s ** 0.8
            px, pz = place(u, v)
            curl = -0.05 - 0.09 * fbm(px * 3.0, pz * 3.0, p["seed"]) if k == 0 else 0.0      # the dried edge curls forward, here more, there less
            y = skin(px, pz) + curl
            ring.append(m.vert((px, y, pz)))
            rear.append(m.vert((px * 0.995, y + (0.006 if k == 0 else 0.020), pz)))
            uvs.append(hide_shape.uv(u, v))
        front.append(ring)
        back.append(rear)
        flat.append(uvs + uvs[:1])
    m.rings(front, "hide", uvs=flat)
    m.rings([list(reversed(r)) for r in back], "hide", uvs=[list(reversed(f)) for f in flat])
    m.rings([back[0], front[0]], "hide", uvs=[flat[0], flat[0]])
    for i in range(n // 2):                                                          # close along the spine: point i faces its mirror
        j, i2, j2 = (n - i) % n, i + 1, n - i - 1
        at = list(dict.fromkeys((i, i2, j2, j)))
        if len(at) > 2:
            m.face([front[-1][q] for q in at], "hide", [flat[-1][q] for q in at])
            m.face([back[-1][q] for q in reversed(at)], "hide", [flat[-1][q] for q in reversed(at)])
    for i, foot, sx in feet_at:                                     # cords from the four feet of the skin to the poles
        px, pz = place(*shares[i])
        if (foot, sx) in loose:                                                     # torn off: the cord's end hangs from the pole
            t = 0.93 if foot == hide_shape.FORE_FOOT else 0.16
            b = Vector((sx * hw * abs(1 - 2 * t), 0.0, h * t))
            m.pole(b, b + Vector((0.02 * sx, -0.05, -0.24)), 0.011, 0.007, "timber", rng, 4, 2, 0.02)
        else:
            t = min(max(pz / h, 0.02), 0.99)
            b = Vector((sx * hw * abs(1 - 2 * t) * 1.02, 0.0, pz + 0.03))
            m.pole((px, -0.10, pz), b, 0.012, 0.012, "timber", rng, 4, 1, 0.0)
        m.lashing(b, (sx if t > 0.5 else -sx, 0, h / (2 * hw)), 0.055, rng, 2)
    for _ in range(4):                                                             # strips and shreds that hang from the lower edge
        x = rng.uniform(-0.26, 0.26)
        px, pz = place(x, 0.10)
        a = Vector((px, skin(px, pz) - 0.012, pz))
        tip = a + Vector((rng.uniform(-0.02, 0.05), -0.02, -rng.uniform(0.14, 0.30)))
        ids = [m.vert(a), m.vert(tip), m.vert(a + Vector((0.05, 0, 0.01)))]
        u, v = hide_shape.uv(x, 0.10)
        m.face(ids, "hide", [(u, v), (u + 0.01, v - 0.05), (u + 0.02, v)])
        m.face(list(reversed([m.vert(Vector(m.v[q]) + Vector((0, 0.004, 0))) for q in ids])), "hide", [(u + 0.02, v), (u + 0.01, v - 0.05), (u, v)])
    return m, {}


# --------------------------------------------------------------------------------------------------------- graves

def _mound(m: Mesh, lx: float, ly: float, h: float, seed: float, cy: float = 0.0, rough: float = 0.05, nx: int = 9, ny: int = 13) -> None:
    grid = []
    for j in range(ny):
        row = []
        for i in range(nx):
            u, v = i / (nx - 1) * 2 - 1, j / (ny - 1) * 2 - 1
            d = max(0.0, 1 - (abs(u) ** 2.4 + abs(v) ** 3.0))
            x, y = u * lx / 2, v * ly / 2 + cy
            row.append(m.vert((x + 0.05 * fbm(y * 2, seed), y + 0.05 * fbm(x * 2, seed + 9), -0.06 + (h + 0.06) * d ** 0.6 + rough * fbm(x * 3.1 + seed, y * 3.1) * min(d * 3, 1))))
        grid.append(row)
    for j in range(ny - 1):
        for i in range(nx - 1):
            m.face([grid[j][i], grid[j][i + 1], grid[j + 1][i + 1], grid[j + 1][i]], "soil")


def build_grave_cross(p: dict) -> tuple[Mesh, dict]:
    """A poor man's cross in the mud, its foot in a collar of thrown earth. `kind`: "beam" two hewn beams, "branch" two peeled branches, "board" a board
    nailed across a split stake, "broken" with one arm gone. `mound` adds the grave before it."""
    m = Mesh()
    rng = random.Random(p["seed"])
    h, kind = p["height"], p.get("kind", "beam")
    lean = Matrix.Rotation(rng.uniform(-0.16, 0.16), 4, "Y") @ Matrix.Rotation(rng.uniform(-0.10, 0.10), 4, "X")
    base = len(m.v)
    half, up = h * 0.28, h * 0.70
    slant = rng.uniform(-0.09, 0.09) * h
    if kind == "branch":
        m.pole((0, 0, -0.3), (0.02, 0, h), 0.050, 0.030, "timber", rng, 6, 5, 0.05)
        m.pole((-half * 1.1, -0.055, up - slant * 0.5), (half * 1.05, -0.055, up + slant * 0.5), 0.034, 0.024, "timber", rng, 6, 4, 0.045)
        m.pole((0.03, 0.0, h * 0.44), (0.20, -0.02, h * 0.54), 0.018, 0.010, "timber", rng, 4, 1, 0.0)          # a stub of a side twig
    else:
        wide = 0.105 if kind != "board" else 0.075
        m.block((wide, 0.07, h + 0.3), (0, 0, h / 2 - 0.15), "timber", rng, 0.016, 0.018, 0.0, cuts=3, taper=0.86)
        if kind == "broken":
            m.block((half * 1.15, 0.055, 0.10), (-half * 0.45, -0.055, up), "timber", rng, 0.018, 0.018, 0.0, cuts=2)
            m.pole((0.05, -0.055, up), (0.15, -0.05, up + 0.035), 0.030, 0.006, "timber", rng, 5, 1, 0.0)        # the splinter that is left
        else:
            deep = 0.055 if kind == "beam" else 0.028
            m.block((half * 2, deep, 0.095 if kind == "beam" else 0.15), (0.01, -0.055, up), "timber", rng, 0.014, 0.014, 0.0, cuts=2)
    if kind != "board":
        m.lashing((0, -0.03, up), (0.7, 0.0, 0.7), 0.092, rng, 2)
        m.lashing((0, -0.03, up), (-0.7, 0.0, 0.7), 0.092, rng, 2)
    for i in range(base, len(m.v)):
        q = lean @ Vector(m.v[i])
        m.v[i] = (q.x, q.y, q.z)
    _mound(m, 0.62, 0.52, 0.13, p["seed"] + 3.0, 0.0, 0.06, 7, 7)
    if p["mound"]:
        _mound(m, 0.95, 2.0, 0.24, p["seed"], -1.05)
    return m, {}


def _clod(m: Mesh, at: tuple[float, float, float], r: float, rng: random.Random) -> None:
    """A lump of earth: an uneven body of eight faces."""
    x, y, z = at
    turn = rng.uniform(0, math.tau)
    ring = [m.vert((x + math.cos(turn + math.tau * k / 4) * r * rng.uniform(0.75, 1.25), y + math.sin(turn + math.tau * k / 4) * r * rng.uniform(0.75, 1.25), z + r * rng.uniform(-0.2, 0.2))) for k in range(4)]
    top = m.vert((x + r * rng.uniform(-0.3, 0.3), y + r * rng.uniform(-0.3, 0.3), z + r * rng.uniform(0.55, 0.85)))
    low = m.vert((x, y, z - r * 0.8))
    for k in range(4):
        m.face([ring[k], ring[(k + 1) % 4], top], "soil")
        m.face([ring[(k + 1) % 4], ring[k], low], "soil")


def build_grave_mound(p: dict) -> tuple[Mesh, dict]:
    """The earth of an old grave, sunk and uneven. Origin: its middle, on the ground; it runs along Godot Z."""
    m = Mesh()
    _mound(m, p["width"], p["length"], p["height"], p["seed"], 0.0, 0.05)
    return m, {}


def build_crypt_seal(p: dict) -> tuple[Mesh, dict]:
    """The sealed stair of the church crypt: a sunk kerb of worn stones and a heavy ledger that broke across, with two iron-dark ring stubs.
    Origin: its middle, on the ground; it runs along Godot Z. Nothing stands higher than a step."""
    m = Mesh()
    rng = random.Random(p["seed"])
    half, long = p["width"] / 2, p["length"] / 2
    for side in (-1, 1):                                                        # kerb: stones of unequal length, some sunk
        y = -long
        while y < long - 0.1:
            run = min(rng.uniform(0.45, 0.85), long - y)
            m.block((0.30, run - 0.02, 0.24), (side * (half - 0.13) + rng.uniform(-0.03, 0.03), y + run / 2, rng.uniform(-0.06, 0.01)), "stone", rng, 0.03, 0.05, rng.uniform(-0.05, 0.05))
            y += run
        x = -half + 0.30
        while x < half - 0.35:
            run = min(rng.uniform(0.45, 0.80), half - 0.28 - x)
            m.block((run - 0.02, 0.30, 0.24), (x + run / 2, side * (long - 0.13), rng.uniform(-0.06, 0.01)), "stone", rng, 0.03, 0.05, rng.uniform(-0.04, 0.04))
            x += run
    lx, ly = p["width"] - 0.62, p["length"] - 0.62
    for part, mid, drop in ((0.58, -0.21, 0.0), (0.40, 0.295, -0.045)):          # the ledger, broken: the smaller part has sunk
        m.block((lx, ly * part, 0.20), (rng.uniform(-0.03, 0.03), ly * mid, 0.03 + drop), "stone", rng, 0.03, 0.045, rng.uniform(-0.03, 0.03) + drop, cuts=2)
    for y in (-0.36, 0.30):
        m.block((0.20, 0.07, 0.07), (0.05, ly * y, 0.14), "timber", rng, 0.01, 0.02, rng.uniform(-0.4, 0.4))
    return m, {}


def build_open_grave(p: dict) -> tuple[Mesh, dict]:
    """An open grave that lies ON the ground: the terrain needs no hole. A rim of thrown earth stands round the pit, inside it dark walls go down to a
    black floor just above the ground, so from a man's height it reads as deep. The spoil heap lies on +X with a spade in it. Origin: middle of the
    pit at ground level; the pit runs along Y (Godot Z), its head end to Godot -Z. The foot of rim and heap goes 0.12 m into the ground."""
    m = Mesh()
    rng = random.Random(p["seed"])
    n = 40
    half, long = p["width"] / 2, p["length"] / 2
    rings = []
    for grow, z, rough in ((0.78, -0.12, 0.0), (0.60, 0.0, 0.05), (0.38, 0.09, 0.09), (0.19, 0.18, 0.12), (0.05, 0.22, 0.09), (0.0, 0.17, 0.04)):
        ring = []
        for i in range(n):
            x, y = _loop(i / n, half + grow, long + grow, 0.10 + grow * 0.8)
            ragged = 0.07 + 0.10 * max(grow - 0.2, 0.0)                          # the foot of the rim runs out unevenly into the mud
            ring.append(m.vert((x + ragged * fbm(x * 3.1, y * 3.1, 1), y + ragged * fbm(x * 3.1, y * 3.1, 5), z + rough * (fbm(x * 2.6, y * 2.6, 2) + 0.6 * fbm(x * 8.0, y * 8.0, 4)))))
        rings.append(ring)
    m.rings(rings, "soil")
    wall = [rings[-1]]                                                          # cut walls, their upper edge shared with the rim
    for shrink, z in ((0.015, 0.12), (0.03, 0.055)):
        wall.append([m.vert((*(c * (1 - shrink) for c in m.v[q][:2]), z)) for q in rings[-1]])
    m.rings(wall[:2], "soil")                                                   # wet earth at the top, black below
    m.rings(wall[1:], "pit")
    m.face(list(wall[-1]), "pit")
    base = len(m.v)
    _mound(m, 1.45, 2.5, 0.66, 77.0, 0.0, 0.11, 11, 15)
    for i in range(base, len(m.v)):                                             # its edge follows no ground: push it under
        x, y, z = m.v[i]
        m.v[i] = (x + 1.45, y, z - 0.06)
    for _ in range(p["clods"]):                                                 # loose lumps on the rim, thinning out over the mud
        a, far = rng.random(), 0.10 + 0.95 * rng.random() ** 1.4
        x, y = _loop(a, half + far, long + far, 0.10 + far * 0.8)
        if x > half + 0.35:                                                     # the heap lies there
            continue
        r = rng.uniform(0.035, 0.085) * (1.15 - 0.5 * far)
        _clod(m, (x, y, max(0.20 - 0.27 * far, 0.0) + r * 0.25), r, rng)
    m.pole((1.30, -0.35, 0.35), (1.05, -0.62, 1.62), 0.021, 0.019, "timber", rng, 6, 3, 0.015)      # spade left in the heap
    m.pole((0.93, -0.59, 1.60), (1.17, -0.66, 1.64), 0.018, 0.018, "timber", rng, 5, 1, 0.0)
    m.block((0.19, 0.025, 0.30), (1.33, -0.32, 0.42), "timber", rng, 0.004, 0.02, 0.25)
    return m, {}


# ------------------------------------------------------------------------------------------- church tower, forest, cave

def build_tower_cap(p: dict) -> tuple[Mesh, dict]:
    """Corbels, worn battlements and a low lead roof for a square bell tower, `size` metres wide. Origin: middle of the tower at the top of the belfry walls."""
    m = Mesh()
    rng = random.Random(p["seed"])
    h = p["size"] / 2 + 0.16
    corbels, stones = round(p["size"] * 1.17), round(p["size"] * 0.67)
    merlons = p["merlons"]                                                                      # per side, between the corner blocks
    gap = (2 * h - 0.9) / (merlons + 1)
    for side in range(4):
        rot = Matrix.Rotation(math.pi / 2 * side, 3, "Z")
        yaw = math.pi / 2 * side
        for i in range(corbels):                                                                # corbels under the ledge
            q = rot @ Vector((-h + 0.3 + i * (2 * h - 0.6) / (corbels - 1), -h - 0.08, 0.0))
            m.block((0.26, 0.34, 0.30), q, "stone", rng, 0.015, 0.05, yaw, cuts=1)
        for i in range(stones):                                                                 # ledge and parapet in uneven stones
            x = -h - 0.2 + (i + 0.5) * (2 * h + 0.4) / stones
            m.block(((2 * h + 0.4) / stones + 0.02, 0.52, 0.26), rot @ Vector((x, -h - 0.02, 0.26 + rng.uniform(-0.02, 0.02))), "stone", rng, 0.022, 0.045, yaw, cuts=1)
            m.block(((2 * h + 0.1) / stones + 0.02, 0.40, 0.62), rot @ Vector((x * 0.97, -h - 0.03 + rng.uniform(-0.02, 0.02), 0.70)), "stone", rng, 0.026, 0.04, yaw, cuts=1)
        for i in range(merlons):
            x = -h + 0.45 + gap * (i + 1) + rng.uniform(-0.06, 0.06)
            if [side, i] in p["fallen"]:                                                        # the stump of a merlon that fell
                m.block((0.62, 0.38, 0.24), rot @ Vector((x + 0.08, -h - 0.03, 1.09)), "stone", rng, 0.07, 0.05, yaw)
                continue
            tall = rng.uniform(0.66, 0.86)
            m.block((rng.uniform(0.84, 1.00), 0.42, tall), rot @ Vector((x, -h - 0.03, 1.00 + tall / 2)), "stone", rng, 0.034, 0.05, yaw, taper=0.95)
    for sx in (-1, 1):
        for sy in (-1, 1):
            tall = rng.uniform(1.30, 1.46)
            m.block((0.86, 0.86, tall), (sx * (h - 0.06), sy * (h - 0.06), 0.46 + tall / 2), "stone", rng, 0.036, 0.06, 0.0, taper=0.95)
    a = [m.vert((sx * h, sy * h, 0.62)) for sx, sy in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
    top = m.vert((0, 0, 1.30))
    for i in range(4):
        m.face([a[i], a[(i + 1) % 4], top], "stone")
    return m, {}


def build_quoins(p: dict) -> tuple[Mesh, dict]:
    """Corner stones of a tower, long and short in turn, some proud and some worn back. Origin: the corner at the ground; the walls run to -X and +Y
    (Godot -X and -Z)."""
    m = Mesh()
    rng = random.Random(p["seed"])
    z, i = -0.1, 0
    while z < p["height"] - 0.05:
        tall = min(rng.uniform(0.52, 0.92), p["height"] - z)
        if p["height"] - z - tall < 0.4:
            tall = p["height"] - z
        long, short, proud = rng.uniform(0.86, 1.15), rng.uniform(0.50, 0.66), 0.27 + rng.uniform(-0.03, 0.04)
        wide, deep = (long, short) if i % 2 == 0 else (short, long)
        m.block((wide, deep, tall + 0.02), (proud - wide / 2, -proud + deep / 2, z + tall / 2), "stone", rng, 0.028, 0.045, rng.uniform(-0.02, 0.02), cuts=1)
        z += tall
        i += 1
    return m, {}


def build_buttress(p: dict) -> tuple[Mesh, dict]:
    """Stepped buttress for a tower corner: stands with its back at the origin and leans out to -Y (Godot +Z)."""
    m = Mesh()
    rng = random.Random(p["seed"])
    z = -0.2
    for k, (deep, wide, h) in enumerate(((1.05, 1.0, p["height"] * 0.40), (0.78, 0.86, p["height"] * 0.34), (0.50, 0.74, p["height"] * 0.26))):
        cuts = [0.0]                                                                            # uneven courses, now and then of two stones
        while cuts[-1] < h - 0.45:
            cuts.append(min(cuts[-1] + rng.uniform(0.34, 0.66), h))
        cuts[-1] = h
        for low, high in zip(cuts, cuts[1:]):
            y, zz, tall = 0.15 - deep / 2, z + (low + high) / 2, high - low + 0.03
            split = rng.uniform(0.36, 0.64) * wide if rng.random() < 0.45 else 0.0
            for x0, x1 in (((-wide / 2, split - wide / 2), (split - wide / 2, wide / 2)) if split else ((-wide / 2, wide / 2),)):
                grow = rng.uniform(-0.03, 0.03)
                m.block((x1 - x0 + 0.02 + grow, deep + 0.3 + grow, tall), ((x0 + x1) / 2, y, zz), "stone", rng, 0.024, 0.03, 0.0, cuts=1)
        z += h
        i0 = len(m.v)                                                                           # sloping weathering stone on every step
        for x in (-wide / 2 - 0.04, wide / 2 + 0.04):
            for y, zz in ((-deep - 0.06, -0.06), (-deep - 0.06, 0.04), (0.12, 0.44), (0.12, -0.06)):
                m.vert((x, y, z + zz))
        for ids in ((0, 1, 2, 3), (7, 6, 5, 4), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)):
            m.face([i0 + i for i in ids], "stone")
    return m, {}


def build_tall_pine(p: dict) -> tuple[Mesh, dict]:
    """An old, starved pine: a bent bare trunk with dead snags and, in the top quarter to third, thin drooping boughs with sky between them.
    `level` 0 to 2 builds the same boughs with fewer faces: Decimate would tear the alpha-cut cards."""
    m = Mesh()
    rng = random.Random(p["seed"])
    h, r0, level = p["height"], p["radius"], p.get("level", 0)
    lean, turn, bend = p.get("lean", 0.02), rng.uniform(0, math.tau), p.get("bend", 0.2)
    ph = [rng.uniform(0, math.tau) for _ in range(4)]

    def sway(z: float) -> Vector:
        return Vector((math.sin(z * 0.42 + ph[0]) + 0.45 * math.sin(z * 1.05 + ph[1]), math.sin(z * 0.37 + ph[2]) + 0.45 * math.sin(z * 0.93 + ph[3]), 0))

    def axis(z: float) -> Vector:
        k = max(z, 0.0)
        return Vector((math.cos(turn) * lean * k, math.sin(turn) * lean * k, z)) + (sway(k) - sway(0.0)) * bend * min(k / 5.0, 1.0)

    def girth(z: float) -> float:
        t = max(z, 0) / h
        knot = 1.0 + 0.10 * noise.noise(Vector((z * 0.9, p["seed"], 0.0))) + 0.05 * noise.noise(Vector((z * 2.7, p["seed"], 9.0)))
        return r0 * (1 - p.get("taper", 0.85) * t ** 1.15) * knot + r0 * 0.75 * math.exp(-max(z + 0.1, 0) / 0.33)

    sides = (10, 7, 5)[level]
    every = (1.15, 1.9, 3.2)[level]

    def stem(at, radius, z0: float, z1: float, foot: bool, jagged: bool) -> None:
        zs = ([-0.5, 0.0, 0.35, 0.9] if level < 2 else [-0.5, 0.6]) if foot else [z0]
        n = max(2, round((z1 - zs[-1]) / every))
        zs += [zs[-1] + (z1 - zs[-1]) * (i + 1) / n for i in range(n)]
        rings, uvs = [], []
        for k, z in enumerate(zs):
            c, r, ring = at(z), radius(z), []
            for i in range(sides):
                a = math.tau * i / sides
                flare = 1.0 + 0.35 * max(0.0, math.cos(a * 3 + p["seed"])) * math.exp(-max(z, 0) / 0.4) if foot else 1.0
                rr = r * flare * (1 + 0.09 * noise.noise(Vector((math.cos(a) * 1.3, math.sin(a) * 1.3, z * 0.5 + p["seed"]))))
                q = c + Vector((math.cos(a) * rr, math.sin(a) * rr, 0))
                if jagged and k == len(zs) - 1:                                                 # snapped: long splinters on one side
                    q.z += r0 * (2.6 * max(0.0, math.cos(a - turn)) ** 2 + 0.5 * (i % 2))
                ring.append(m.vert(q))
            rings.append(ring)
            twist = 0.05 * z
            uvs.append([(i / sides + twist + p["seed"] * 0.37, z / 3.0) for i in range(sides + 1)])
        m.rings(rings, "Bark_Tall", uvs=uvs)
        m.face(rings[-1], "Bark_Tall", [(0.1 + 0.02 * i, 0.1) for i in range(sides)])

    broken = p.get("top") == "broken"
    stem(axis, girth, 0.0, h * (0.90 if broken else 1.0), True, broken)
    leaders = [(axis, girth, h * p["crown"], h * (0.93 if broken else 1.0), 1.0)]
    if p.get("top") == "fork":                                                                  # a second leader, weaker, pulls away and up again
        zf = h * p["fork"]
        away = Vector((math.cos(turn + 2.0), math.sin(turn + 2.0), 0))
        end = h * 0.95

        def side_axis(z: float) -> Vector:
            t = max(0.0, (z - zf) / (end - zf))
            return axis(z) + away * (1.35 * (1 - (1 - t) ** 2.6))

        def side_girth(z: float) -> float:
            return girth(zf) * 0.66 * (1 - 0.80 * max(0.0, (z - zf) / (end - zf)))

        stem(side_axis, side_girth, zf - 0.15, end, False, False)
        leaders.append((side_axis, side_girth, h * (p["crown"] + 0.05), end, 0.75))
    crown = h * p["crown"]
    for k in range(p["stubs"]):                                                                 # dead snags, uneven, more of them toward the crown
        z = h * 0.16 + (crown - h * 0.16) * rng.random() ** 0.7
        a = rng.uniform(0, math.tau)
        ln = rng.choice((0.12, 0.2, 0.3, 0.45, 0.7, 1.1)) * rng.uniform(0.7, 1.3) * (0.7 + 0.5 * z / crown)
        thick, down = 0.018 + 0.022 * rng.random(), rng.uniform(-0.55, 0.15)
        seed = rng.random()
        if level == 2 and ln < 0.3:
            continue
        c, r = axis(z), girth(z)
        d = Vector((math.cos(a), math.sin(a), down))
        m.pole(c + d * r * 0.6, c + d * (r + ln), thick, 0.007, "Bark_Tall", random.Random(seed), 3, 2 if level == 0 and ln > 0.4 else 1, 0.06 * ln)

    strips = ((0.0, 0.25), (0.25, 0.5))
    for at, radius, z0, z1, share in leaders:
        n = round(p["branches"] * share)
        for k in range(n):
            t = min(0.985, max(0.0, (k + rng.uniform(-0.6, 0.6)) / n))
            z = z0 + (z1 - z0) * t
            a = k * 2.399 + rng.uniform(-0.8, 0.8)
            profile = 0.62 + 0.75 * t if t < 0.4 else 0.92 * (1 - ((t - 0.4) / 0.6) ** 1.6) + 0.14
            ln = max(0.35, p["spread"] * profile * rng.choice((0.42, 0.62, 0.8, 1.0, 1.18)) * rng.uniform(0.85, 1.1))
            rise, droop, curl = rng.uniform(-0.05, 0.22) + 0.30 * t, rng.uniform(0.45, 0.95), rng.uniform(-0.22, 0.22)
            dead, strip, tilt, flip = rng.random() < (0.30 if t < 0.2 else 0.08), strips[rng.random() < 0.5], rng.uniform(-0.35, 0.35), rng.random() < 0.5
            width, hang = ln * rng.uniform(0.17, 0.23) + 0.07, ln * rng.uniform(0.18, 0.30) + 0.12
            out, side = Vector((math.cos(a), math.sin(a), 0)), Vector((-math.sin(a), math.cos(a), 0))
            root = at(z)

            def bough(s: float) -> Vector:
                return root + out * ln * s * (1 - 0.12 * s) + side * curl * ln * s * s + Vector((0, 0, ln * (rise * s - droop * s * s)))

            if dead:
                strip = (0.75, 1.0)
                if rng.random() < 0.5:
                    ln *= 0.6                                                                   # broken off
            parts = (3, 2, 1)[level]
            if level == 2:                                                                      # one flat card has to stand for the bow
                pts = [(root, 0.0), (bough(1.0) + Vector((0, 0, 0.10 * ln)), 1.0)]
            else:
                pts = [(bough(i / parts), i / parts) for i in range(parts + 1)]
            wide = side * math.cos(tilt) + Vector((0, 0, math.sin(tilt)))
            light = (out * 0.75 + Vector((0, 0, 0.85))).normalized()                            # lit as part of a loose crown, not as a flat plate
            fold = Vector((0, 0, -0.35 * width))
            rows = []
            for q, _ in pts:
                row = [q - wide * width + fold, q + wide * width + fold]
                rows.append([m.vert(row[0]), m.vert(q), m.vert(row[1])] if level == 0 else [m.vert(row[0]), m.vert(row[1])])
            us = [strip[0] + (strip[1] - strip[0]) * i / (len(rows[0]) - 1) for i in range(len(rows[0]))]
            for j in range(parts):
                v0, v1 = 1.0 - pts[j][1], 1.0 - pts[j + 1][1]                                   # image rows run down, the root is at the top
                for i in range(len(us) - 1):
                    m.face([rows[j][i], rows[j][i + 1], rows[j + 1][i + 1], rows[j + 1][i]], "Needles_Tall",
                           [(us[i], v0), (us[i + 1], v0), (us[i + 1], v1), (us[i], v1)], light)
            if dead:
                continue
            low = [m.vert(q + Vector((0, 0, -hang)) + side * (0.10 * hang if flip else -0.10 * hang)) for q, _ in pts]
            top = [m.vert(q) for q, _ in pts]
            for j in range(parts):                                                              # the twigs that hang under it
                v0, v1 = 1.0 - pts[j][1], 1.0 - pts[j + 1][1]
                m.face([top[j], low[j], low[j + 1], top[j + 1]], "Needles_Tall", [(0.507, v0), (0.75, v0), (0.75, v1), (0.507, v1)], light)
    return m, {}


def build_roots(p: dict) -> tuple[Mesh, dict]:
    """A curtain of roots over a cave mouth. Origin: middle of the upper lip; roots hang down along -Z, thin toward the middle."""
    m = Mesh()
    rng = random.Random(p["seed"])
    hw, drop = p["width"] / 2, p["drop"]
    for k in range(p["count"]):
        u = (k + rng.random()) / p["count"] * 2 - 1
        x, y = u * hw, rng.uniform(-0.25, 0.30)
        ln = drop * (0.28 + 0.72 * abs(u) ** 1.4) * rng.uniform(0.6, 1.12)
        r = rng.uniform(0.02, 0.05) + 0.075 * (rng.random() ** 4)
        pts = [Vector((x + rng.uniform(-0.35, 0.35), y + rng.uniform(0.35, 0.8), rng.uniform(0.2, 0.55))), Vector((x, y - 0.05, 0.12))]
        steps = 4 if r < 0.06 else 6
        for i in range(1, steps + 1):
            z = -ln * i / steps
            pts.append(Vector((x + 0.24 * fbm(z * 0.8 + k, p["seed"]), y + 0.18 * fbm(z * 0.8, k + 5.0), z)))
        rings = []
        sides = 4 if r < 0.06 else 6
        for i, q in enumerate(pts):
            rr = r * (1.25 - 1.1 * (i / (len(pts) - 1)) ** 1.3)
            d = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
            e = Vector((0, 0, -1)).rotation_difference(d)
            rings.append([m.vert(q + e @ Vector((math.cos(math.tau * j / sides) * rr, math.sin(math.tau * j / sides) * rr, 0))) for j in range(sides)])
        m.rings(rings, "Bark_NormalTree", cap=True)
        if r > 0.045 and ln > 0.8:                                                                # side rootlets
            for _ in range(2):
                q = pts[rng.randrange(2, len(pts) - 1)]
                e = q + Vector((rng.uniform(-0.45, 0.45), rng.uniform(-0.2, 0.1), -rng.uniform(0.2, 0.6)))
                m.pole(q, e, r * 0.45, 0.006, "Bark_NormalTree", rng, 3, 2, 0.06)
    return m, {}


SLOTS["Bark_NormalTree"] = "#3A342D"                 # the tree pipeline and the import remap know these names
SLOTS["Bark_Tall"] = "#4A4138"
SLOTS["Needles_Tall"] = "#3A4034"
TILE["Bark_NormalTree"] = 0.8
TILE["Bark_Tall"] = 1.0
TILE["Needles_Tall"] = 1.0
SLOTS["pit"] = "#050404"
TILE["pit"] = 1.0
BUILDERS = {"thatch": build_thatch, "thatch_collar": build_thatch_collar, "market_cross": build_market_cross, "hide_frame": build_hide_frame, "grave_cross": build_grave_cross,
            "open_grave": build_open_grave, "grave_mound": build_grave_mound, "crypt_seal": build_crypt_seal, "tower_cap": build_tower_cap, "buttress": build_buttress, "quoins": build_quoins, "tall_pine": build_tall_pine, "roots": build_roots}
ORIGINS = {"thatch": "wall top + 0.596, middle of the house",
           "thatch_collar": "middle of the chimney, on the slope", "tower_cap": "top of the belfry walls, middle of the tower",
           "roots": "middle of the upper lip of the cave mouth"}


def build(rec: dict) -> dict:
    m, markers = BUILDERS[rec["builder"]](rec["params"])
    obj = m.to_object(rec["id"])
    rep = {"kind": "made", "builder": rec["builder"], "params": rec["params"], "ad_row": "mood plan", "budget_triangles": rec["budget_triangles"],
           "origin": ORIGINS.get(rec["builder"], "ground, middle of the footprint")}
    out = fc.finish_item(obj, fc.ROOT / "assets" / "forged" / rec.get("folder", "props"), rec["id"], markers, rep)
    if out["triangles"] > rec["budget_triangles"]:
        raise RuntimeError("%s has %d triangles, budget %d" % (rec["id"], out["triangles"], rec["budget_triangles"]))
    return out


def main() -> None:
    args = fc.recipe_args()
    path = Path(args[0])
    recipes = fc.load_json(path if path.is_absolute() else fc.ROOT / path)["items"]
    if len(args) > 1:
        recipes = [r for r in recipes if r["id"].startswith(args[1])]
    for rec in recipes:
        fc.reset_scene()
        build(rec)
    fc.log("done recipes=%d" % len(recipes))


if __name__ == "__main__":
    main()
