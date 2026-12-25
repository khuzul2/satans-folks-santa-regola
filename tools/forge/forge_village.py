"""Village and forest pieces of the second visual pass (LOOK-3, LOOK-7): woven fences, dry stone wall, low sheds, fallen trunks.

    python tools/gd.py forge tools/forge/forge_village.py content_src/models/village_pass2.json            (every recipe)
    python tools/gd.py forge tools/forge/forge_village.py content_src/models/village_pass2.json wattle_    (ids that start with wattle_)

Uses the mesh kit, material slots and writer of forge_mood.py. Metres; Z up in Blender is Y up in the .glb; origin on the ground.
Fences and walls run along X and are 2.0 m long, from -1.0 to 1.0, so they snap end to end on the 2 m grid. A shed opens to
Blender -Y (Godot +Z). No Mesh.block here: its bmesh subdivision gives slightly
different vertices on each run. Everything reaches 0.15 m or more into the ground, so it can stand on a slope.
"""
from __future__ import annotations

import math
import random
import sys
from pathlib import Path

import bpy  # noqa: F401  (loads the Blender modules that forge_mood needs)
from mathutils import Vector

sys.path.insert(0, str(Path(__file__).resolve().parent))
import forge_mood as fm  # noqa: E402
from forge_mood import Mesh, TILE, fbm  # noqa: E402


def rod(m: Mesh, pts: list[Vector], r0: float, r1: float, slot: str, sides: int = 3) -> None:
    """A thin stick along a line of points."""
    rings = []
    for i, q in enumerate(pts):
        d = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
        e = Vector((0, 0, 1)).rotation_difference(d)
        r = r0 + (r1 - r0) * i / (len(pts) - 1)
        rings.append([m.vert(q + e @ Vector((math.cos(math.tau * j / sides) * r, math.sin(math.tau * j / sides) * r, 0))) for j in range(sides)])
    m.rings(rings, slot, cap=True)


def weave(m: Mesh, rng: random.Random, xs: list[float], y: float, height, rows: int, slot: str = "timber", missing: float = 0.0,
          loose: float = 0.03, over: float = 0.06) -> None:
    """Hazel rods woven in and out of the stakes at `xs`; `height(x)` is the top edge."""
    for k in range(rows):
        if rng.random() < missing:
            continue
        a, b = xs[0] - over * rng.uniform(0.3, 1.0), xs[-1] + over * rng.uniform(0.3, 1.0)
        if missing and rng.random() < 0.5:                                          # a broken rod stops half way
            b = rng.uniform(xs[1], xs[-1])
        pts = []
        stops = [a] + [x for x in xs if a < x < b] + [b]
        for i, x in enumerate(stops):
            side = 1 if (i + k) % 2 else -1
            z = 0.05 + (height(x) - 0.12) * (k + 0.5) / rows + rng.uniform(-loose, loose)
            pts.append(Vector((x, y + side * 0.036, z)))
        if missing and b < xs[-1]:
            pts[-1].z -= rng.uniform(0.05, 0.25)
            pts[-1].y += rng.uniform(-0.2, 0.2)
        r = rng.uniform(0.021, 0.033)
        rod(m, pts if rng.random() < 0.5 else pts[::-1], r, r * 0.6, slot)


def build_wattle(p: dict) -> tuple[Mesh, dict]:
    m = Mesh()
    rng = random.Random(p["seed"])
    h, stakes, gone = p["height"], p.get("stakes", 5), p.get("missing", 0.0)
    xs = [-1.0 + 2.0 * i / (stakes - 1) for i in range(stakes)]
    for i, x in enumerate(xs[:-1] if p.get("open_end", True) else xs):              # the next panel brings the last stake
        lean = rng.uniform(-0.05, 0.05) * (3.0 if gone else 1.0)
        m.pole((x, 0, -0.25), (x + lean, rng.uniform(-0.05, 0.05), h + rng.uniform(0.04, 0.22)), 0.034, 0.024, "timber", rng, 5, 2, 0.02)
    low = [h * rng.uniform(0.86, 1.0) for _ in xs]
    if gone:
        low[stakes // 2] = h * 0.55

    def height(x: float) -> float:
        f = min(max((x + 1.0) / 2.0 * (stakes - 1), 0.0), stakes - 1.001)
        return low[int(f)] + (low[int(f) + 1] - low[int(f)]) * (f - int(f))

    weave(m, rng, xs, 0.0, height, p["rows"], missing=gone)
    return m, {}


def stone_face(m: Mesh, rng: random.Random, x0: float, x1: float, z0: float, z1: float, y, side: int, seed: float, slot: str = "stone") -> None:
    """One field stone in the face of the wall: a raised, uneven front with four bevels running back to a crooked joint."""
    gap = 0.010
    corners = []
    for x, z, sx, sz in ((x0, z0, 1, 1), (x1, z0, -1, 1), (x1, z1, -1, -1), (x0, z1, 1, -1)):
        free = min(1.0, (1.0 - abs(x)) * 6.0)                                       # the courses meet level at both ends of the piece
        z += 0.062 * fbm(x * 1.6 + seed, side * 3.0 + z * 0.8) * free
        x += 0.10 * fbm(x * 2.0 + seed, z * 5.0 + side) * free
        d, e = rng.uniform(0.015, 0.075), rng.uniform(0.012, 0.055)
        corners.append((x, z, sx, sz, d, e, rng.uniform(-0.01, 0.075)))
    mx, mz = sum(c[0] for c in corners) / 4, sum(c[1] for c in corners) / 4
    back, front = [], []
    for x, z, sx, sz, d, e, bulge in corners:
        yb = y(z)
        back.append(m.vert((x + sx * gap, side * (yb - 0.05), z + sz * gap)))
        # never past the stone's middle: on small stones the bevels crossed and the stone was folded
        dx, dz = min(gap + d, max(0.62 * (mx - x) * sx, gap)), min(gap + e, max(0.62 * (mz - z) * sz, gap))
        front.append(m.vert((x + sx * dx, side * (yb + min(bulge, 1.6 * min(dx, dz))), z + sz * dz)))
    ring = [0, 1, 2, 3] if side < 0 else [3, 2, 1, 0]
    m.face([front[i] for i in ring], slot)
    for i in range(4):
        a, b = ring[i], ring[(i + 1) % 4]
        m.face([back[a], back[b], front[b], front[a]], slot)


def rough_stone(m: Mesh, rng: random.Random, size, centre, turn: float = 0.0) -> None:
    """A loose stone of ten triangles: a box with every corner moved, narrower on top, open below."""
    h = Vector(size) / 2
    c, s = math.cos(turn), math.sin(turn)
    ids = []
    for z in (-1, 1):
        for x, y in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
            k = 0.80 if z > 0 else 1.0
            q = Vector((x * h.x * k * rng.uniform(0.86, 1.08), y * h.y * k * rng.uniform(0.86, 1.08), z * h.z * rng.uniform(0.80, 1.12)))
            ids.append(m.vert((centre[0] + q.x * c - q.y * s, centre[1] + q.x * s + q.y * c, centre[2] + q.z)))
    m.face(ids[4:], "stone")
    for i in range(4):
        j = (i + 1) % 4
        m.face([ids[i], ids[j], ids[j + 4], ids[i + 4]], "stone")


def build_dry_wall(p: dict) -> tuple[Mesh, dict]:
    """A dry stone wall, 2 m: battered faces laid in broken courses round a dark core, cope stones set on edge on top."""
    m = Mesh()
    rng = random.Random(p["seed"])
    h, foot, head = p["height"], p.get("foot", 0.34), p.get("head", 0.22)
    fall = p.get("fall", 0.0)                                                       # share of the height lost toward +X

    def top_at(x: float) -> float:
        return h * (1.0 - fall * min(max((x + 0.55) / 1.4, 0.0), 1.0) ** 1.2)

    def half(z: float) -> float:
        return foot + (head - foot) * min(max(z / h, 0.0), 1.0)

    core = []
    for x in (-1.0, -0.35, 0.3, 1.0):                                               # the dark joints
        t = top_at(x) - 0.05
        core.append([m.vert((x, -half(0) + 0.05, -0.2)), m.vert((x, -half(t) + 0.05, t)), m.vert((x, half(t) - 0.05, t)), m.vert((x, half(0) - 0.05, -0.2))])
    m.rings(core, "soil", closed=False)
    for side in (-1, 1):
        z = -0.12
        while z < h - 0.03:
            c = rng.uniform(0.13, 0.26) * (1.15 - 0.35 * max(z, 0) / h)
            x = -1.0
            while x < 1.0 - 1e-6:
                w = rng.choice((rng.uniform(0.15, 0.26), rng.uniform(0.24, 0.40), rng.uniform(0.38, 0.62)))
                if 1.0 - (x + w) < 0.18:
                    w = 1.0 - x
                z1 = min(z + c * rng.uniform(0.86, 1.06), h)
                if z1 <= top_at(x + w / 2) + 0.03:
                    if c > 0.19 and w < 0.3 and rng.random() < 0.45:                # two flat stones where the course is high
                        zm = z + (z1 - z) * rng.uniform(0.4, 0.6)
                        stone_face(m, rng, x, x + w, z, zm, half, side, p["seed"])
                        stone_face(m, rng, x, x + w, zm, z1, half, side, p["seed"])
                    else:
                        stone_face(m, rng, x, x + w, z, z1, half, side, p["seed"])
                x += w
            z += c
    if p.get("end"):                                                                # a closed head at +X
        z = -0.12
        while z < top_at(1.0) - 0.05:
            c = rng.uniform(0.17, 0.25)
            rough_stone(m, rng, (0.27, half(z) * 2.10, c * 1.04), (0.90, 0, z + c / 2), rng.uniform(-0.04, 0.04))
            z += c
    x = -0.97
    while x < 0.97:                                                                 # cope
        w = rng.uniform(0.10, 0.19)
        t = top_at(x + w / 2)
        if t > h * 0.8 and rng.random() > p.get("cope_gone", 0.0):
            rough_stone(m, rng, (w * 1.02, head * 2.15 * rng.uniform(0.88, 1.08), rng.uniform(0.17, 0.27)), (x + w / 2, rng.uniform(-0.02, 0.02), t + 0.08),
                        rng.uniform(-0.10, 0.10))
        x += w
    for _ in range(p.get("fallen", 0)):                                             # stones in the grass below the gap
        s = rng.uniform(0.16, 0.32)
        rough_stone(m, rng, (s * 1.4, s, s * 0.75), (rng.uniform(-0.1, 1.0), rng.choice((-1, 1)) * rng.uniform(0.45, 0.95), s * 0.18), rng.uniform(0, 3))
    return m, {}


def thatch_slope(m: Mesh, rng: random.Random, x0: float, x1: float, low: Vector, high: Vector, seed: float, thick: float = 0.20) -> None:
    """A single slope of thatch from the eave `low` to `high` (y, z), sagging and ragged at the eave."""
    nx, ny = max(int((x1 - x0) / 0.32), 6), 5
    run = math.hypot(high.y - low.y, high.z - low.z)
    top, tuv, bottom = [], [], []
    for j in range(ny + 1):
        t = j / ny
        ring, uv, under = [], [], []
        for i in range(nx + 1):
            x = x0 + (x1 - x0) * i / nx
            c = low.lerp(high, t)
            sag = 0.10 * math.sin(math.pi * i / nx) * (0.4 + 0.6 * t)
            z = c.z - sag + 0.05 * fbm(x * 1.1 + seed, c.y * 1.3) + (rng.uniform(-0.07, 0.04) if j == 0 else 0.0)
            e = 0.05 * math.sin(i * 1.9 + seed) if j in (0, ny) else 0.0
            ring.append(m.vert((x, c.y + e, z + 0.06 * math.sin(math.pi * t))))
            uv.append((x / TILE["thatch"], run * t / TILE["thatch"]))
            under.append(m.vert((x, c.y + e + 0.03, z - thick)))
        top.append(ring)
        tuv.append(uv)
        bottom.append(under)
    m.rings(top, "thatch", closed=False, uvs=tuv)
    m.rings(bottom[::-1], "thatch", closed=False, uvs=tuv[::-1])
    for a, b in ((bottom[0], top[0]), (top[-1], bottom[-1])):                       # eave and top edge
        m.rings([a, b], "thatch", closed=False, uvs=[[(i * 0.2, 0.0) for i in range(nx + 1)], [(i * 0.2, 0.13) for i in range(nx + 1)]])
    for i, flip in ((0, True), (nx, False)):                                        # verges
        a, b = [r[i] for r in bottom], [r[i] for r in top]
        uv = [[(k * 0.2, 0.0) for k in range(ny + 1)], [(k * 0.2, 0.13) for k in range(ny + 1)]]
        m.rings([b, a] if flip else [a, b], "thatch", closed=False, uvs=uv)
    for _ in range(int((x1 - x0) * 26)):                                            # loose straw
        x = rng.uniform(x0, x1)
        u = rng.random()
        z = low.z - thick * rng.uniform(0.1, 0.9)
        m.face([m.vert((x, low.y, z)), m.vert((x + 0.04, low.y, z)), m.vert((x + rng.uniform(-0.04, 0.08), low.y - rng.uniform(0.0, 0.08), z - rng.uniform(0.08, 0.30)))],
               "thatch", [(u, 0.2), (u + 0.02, 0.2), (u + 0.01, 0.0)])


def build_shed(p: dict) -> tuple[Mesh, dict]:
    """A low shed, open to the front: `lean` leans on a house wall behind it, otherwise a byre with a roof to both sides."""
    m = Mesh()
    rng = random.Random(p["seed"])
    w, d, eave = p["width"] / 2, p["depth"] / 2, p["eave"]
    bays = p.get("bays", 2)
    xs = [-w + 2 * w * i / bays for i in range(bays + 1)]
    ridge_y = d if p.get("lean") else 0.12
    top = eave + p["rise"]
    rows = [(-d, eave), (d, top if p.get("lean") else eave)]
    for y, z in rows:
        for x in xs:
            m.pole((x, y, -0.3), (x + rng.uniform(-0.06, 0.06), y + rng.uniform(-0.05, 0.05), z), 0.085, 0.065, "timber", rng, 6, 3, 0.05)
        m.pole((-w - 0.22, y, z), (w + 0.22, y, z - rng.uniform(0.0, 0.07)), 0.07, 0.055, "timber", rng, 6, 4, 0.05)
    if not p.get("lean"):
        m.pole((-w - 0.2, ridge_y, top - 0.10), (w + 0.2, ridge_y, top - 0.16), 0.07, 0.055, "timber", rng, 6, 4, 0.05)
        for x in (xs[0], xs[-1]):
            m.pole((x, ridge_y, eave - 0.1), (x, ridge_y, top - 0.08), 0.06, 0.05, "timber", rng, 5, 1, 0.0)
            m.pole((x, -d, eave), (x, d, eave), 0.055, 0.05, "timber", rng, 5, 2, 0.03)
    for x in xs:                                                                    # rafters
        m.pole((x, -d - 0.30, eave - 0.16), (x, ridge_y, top - 0.06), 0.045, 0.035, "timber", rng, 5, 2, 0.03)
        if not p.get("lean"):
            m.pole((x, d + 0.30, eave - 0.16), (x, ridge_y, top - 0.06), 0.045, 0.035, "timber", rng, 5, 2, 0.03)
    over = 0.42
    thatch_slope(m, rng, -w - over, w + over, Vector((0, -d - 0.55, eave - 0.10)), Vector((0, ridge_y + 0.06, top + 0.18)), p["seed"])
    if not p.get("lean"):
        n0 = len(m.v)
        thatch_slope(m, rng, -w - over, w + over, Vector((0, -d - 0.55, eave - 0.10)), Vector((0, -ridge_y + 0.06, top + 0.17)), p["seed"] + 5.0)
        for i in range(n0, len(m.v)):                                               # the back slope is the front one, turned half round
            x, y, z = m.v[i]
            m.v[i] = (-x, -y, z)
    # Walls: woven panels at the back and the ends, one of them half gone.
    def panel(a: Vector, b: Vector, h: float, gone: float) -> None:
        n0 = len(m.v)
        ln = (b - a).length
        k = max(int(ln / 0.55), 3)
        px = [-ln / 2 + ln * i / k for i in range(k + 1)]
        for x in px[1:-1]:
            m.pole((x, 0, -0.2), (x, 0, h), 0.026, 0.022, "timber", rng, 4, 1, 0.0)
        weave(m, rng, px, 0.0, lambda x: h, int(h / 0.13), missing=gone, over=0.02)
        q = Vector((1, 0, 0)).rotation_difference((b - a).normalized())
        for i in range(n0, len(m.v)):
            v = q @ Vector(m.v[i]) + (a + b) / 2
            m.v[i] = (v.x, v.y, v.z)
    if not p.get("lean"):
        panel(Vector((-w, d, 0)), Vector((w, d, 0)), eave * 0.92, 0.0)
    panel(Vector((-w, -d, 0)), Vector((-w, d, 0)), eave * 0.9, 0.0)
    panel(Vector((w, -d * 0.3, 0)), Vector((w, d, 0)), eave * 0.62, 0.25)
    for _ in range(p.get("logs", 0)):                                               # split wood stacked against the back
        k = rng.random()
        x, z = rng.uniform(-w * 0.8, w * 0.1), 0.07 + 0.42 * k * k
        m.pole((x, d - 0.62, z), (x + rng.uniform(-0.04, 0.04), d - 0.10, z), 0.075, 0.07, "timber", rng, 5, 1, 0.0)
    return m, {}


def build_fallen_trunk(p: dict) -> tuple[Mesh, dict]:
    """A dead pine that fell across the ground: a long bent trunk, dead branches on the upper side, a torn root plate or a broken butt."""
    m = Mesh()
    rng = random.Random(p["seed"])
    ln, r = p["length"], p["radius"]
    lift = p.get("lift", 0.0)                                                       # height of the thin end, when it hangs in another tree
    slot = "Bark_NormalTree"
    n, sides = 9, 10

    def centre(t: float) -> Vector:
        return Vector((-ln / 2 + ln * t, 0.28 * math.sin(t * 3.0 + p["seed"]), r * 0.62 + lift * t ** 1.15 - 0.12 * math.sin(math.pi * t)))

    def rad(t: float) -> float:
        return r * (1.0 - 0.68 * t) * (1.0 + 0.35 * max(0.0, 0.12 - t) / 0.12)

    rings = []
    for k in range(n + 1):
        t = k / n
        rr = rad(t)
        rings.append([m.vert(centre(t) + Vector((rng.uniform(-0.05, 0.05), math.cos(math.tau * j / sides) * rr * (1 + 0.16 * fbm(t * 6, j * 1.3)),
                                                 math.sin(math.tau * j / sides) * rr * (1 + 0.16 * fbm(t * 6 + 9, j * 1.3))))) for j in range(sides)])
    m.rings(rings, slot, cap=True)
    for k in range(p["branches"]):                                                  # bare branches, most of them up and to the sides
        t = 0.24 + 0.74 * (k + rng.random()) / p["branches"]
        a = rng.uniform(-0.25, math.pi + 0.25)
        d = Vector((rng.uniform(0.15, 0.65), math.cos(a), math.sin(a))).normalized()
        size = (2.3 * (1.0 - t) + 0.7) * rng.uniform(0.45, 1.15)
        s = centre(t) + d * rad(t) * 0.7
        pts = [s]
        for i in range(1, 5):
            d = (d + Vector((rng.uniform(-0.22, 0.22), rng.uniform(-0.22, 0.22), rng.uniform(-0.10, 0.24)))).normalized()
            pts.append(pts[-1] + d * size / 4)
        rod(m, pts, 0.026 + 0.04 * (1 - t), 0.006, slot)
        for i in (2, 3):
            if size > 0.7:
                e = (d + Vector((rng.uniform(-0.9, 0.9), rng.uniform(-0.9, 0.9), rng.uniform(-0.2, 0.7)))).normalized()
                rod(m, [pts[i], pts[i] + e * size * 0.2, pts[i] + e * size * 0.36 + Vector((0, 0, 0.05))], 0.011, 0.003, slot)
    if p.get("roots", True):                                                        # the torn plate stands on edge
        c = centre(0.0)
        plate = []
        for x, k in ((-0.30, 0.55), (-0.20, 1.0), (0.02, 1.08), (0.22, 0.62)):                      # earth still held by the roots
            ring = []
            for j in range(10):
                a = math.tau * j / 10
                q = r * 2.1 * k * (1.0 + 0.45 * fbm(math.cos(a) * 1.7 + p["seed"], math.sin(a) * 1.7, x * 2.0))
                ring.append(m.vert((c.x + x + rng.uniform(-0.05, 0.05), c.y + math.cos(a) * q, max(r * 1.2 + math.sin(a) * q, -0.15))))
            plate.append(ring)
        m.rings(plate, "soil", cap=True)
        for k in range(p.get("root_count", 15)):
            a = math.tau * (k + rng.uniform(0, 0.7)) / p.get("root_count", 15)
            d = Vector((-0.35, math.cos(a), math.sin(a))).normalized()
            size = r * rng.uniform(2.3, 4.6)
            pts = [c + Vector((-0.05, 0, r * 0.5)) + d * r * 0.5]
            for i in range(1, 6):
                d = (d + Vector((rng.uniform(-0.45, 0.10), rng.uniform(-0.35, 0.35), rng.uniform(-0.42, 0.18)))).normalized()
                q = pts[-1] + d * size / 5
                pts.append(Vector((q.x, q.y, max(q.z, -0.1))))
            rod(m, pts, r * rng.uniform(0.13, 0.26), 0.008, slot, 4)
    else:                                                                           # snapped: long splinters
        for k in range(9):
            a = math.tau * k / 9
            s = centre(0.0) + Vector((0.08, math.cos(a) * r * 0.7, math.sin(a) * r * 0.7))
            rod(m, [s, s + Vector((-rng.uniform(0.2, 0.75), rng.uniform(-0.05, 0.05), rng.uniform(-0.05, 0.08)))], r * 0.28, 0.01, slot)
    return m, {}


fm.BUILDERS.update({"wattle": build_wattle, "dry_wall": build_dry_wall, "shed": build_shed, "fallen_trunk": build_fallen_trunk})
fm.ORIGINS.update({"wattle": "ground, middle of the 2 m panel", "dry_wall": "ground, middle of the 2 m piece",
                   "shed": "ground, middle of the posts", "fallen_trunk": "ground, middle of the trunk; the root end is Godot -X"})

if __name__ == "__main__":
    fm.main()
