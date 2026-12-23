"""Three look models of Baron Miclet for the owner to choose from (LOOK-10, taste gate TG6).

Posed and unrigged: they settle shape, silhouette and what hides his face. The chosen one is then
rebuilt on the male body with its own segment set (M3-15). The budget of art-direction.md is 6,000
triangles; with the mane of hair cards these have 8,000 to 11,000, so the final one is cut down or gets a new budget.

    python tools/forge/baron_looks.py -- <a|b|c> <still|attack> <out.glb>

a: bowed, his own mane hides the face   b: hood of a wolf's pelt   c: burial shroud over the head
Metres, Z up, he faces -Y.
"""
import math
import random
import sys
import tempfile
from pathlib import Path

import bpy
from mathutils import Matrix, Vector, noise

sys.path.insert(0, str(Path(__file__).resolve().parent))

V = Vector
BUDGET = 6000


def frames(pts: list[Vector], up: Vector) -> list[tuple[Vector, Vector]]:
    """Side and up axes along a polyline, carried along so that a tube never twists."""
    out = []
    for i, p in enumerate(pts):
        t = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
        side = t.cross(up)
        side = side.normalized() if side.length > 1e-4 else V((1, 0, 0))
        up = side.cross(t).normalized()
        out.append((side, up))
    return out


def smooth_path(pts: list, steps: int) -> list[Vector]:
    """Catmull-Rom through the points; tuples may carry radii after x, y, z."""
    p = [pts[0], *pts, pts[-1]]
    out = []
    for i in range(1, len(p) - 2):
        for s in range(steps):
            t = s / steps
            out.append(tuple(0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t ** 3)
                             for a, b, c, d in zip(p[i - 1], p[i], p[i + 1], p[i + 2])))
    return [*out, tuple(pts[-1])]


class Look:
    def __init__(self, seed: int) -> None:
        self.objs: list[bpy.types.Object] = []
        self.rng = random.Random(seed)

    def add(self, name: str, verts: list, faces: list, mat: str, smooth: bool = True) -> bpy.types.Object:
        me = bpy.data.meshes.new(name)
        me.from_pydata([tuple(v) for v in verts], [], faces)
        me.validate()
        ob = bpy.data.objects.new(name, me)
        bpy.context.scene.collection.objects.link(ob)
        me.materials.append(bpy.data.materials.get(mat) or bpy.data.materials.new(mat))
        for f in me.polygons:
            f.use_smooth = smooth
        self.objs.append(ob)
        return ob

    def tube(self, name: str, path: list, n: int, mat: str, up: Vector = V((0, -1, 0)), wob: float = 0.0) -> bpy.types.Object:
        """path: (x, y, z, r_side, r_up) rings."""
        pts = [V(p[:3]) for p in path]
        fr = frames(pts, up)
        vs, fs = [], []
        for (p, (s, u), q) in zip(pts, fr, path):
            for k in range(n):
                a = 2 * math.pi * k / n
                w = 1 + wob * noise.noise(p * 9 + V((k * 1.7, 0, 0)))
                vs.append(p + s * math.cos(a) * q[3] * w + u * math.sin(a) * q[4] * w)
        for r in range(len(path) - 1):
            for k in range(n):
                a, b = r * n + k, r * n + (k + 1) % n
                fs.append((a, b, b + n, a + n))
        fs += [tuple(range(n))[::-1], tuple(range(len(vs) - n, len(vs)))]
        return self.add(name, vs, fs, mat)

    def fuse(self, objs: list, voxel: float, tris: int, dents: list = (), lumps: float = 0.0) -> bpy.types.Object:
        """Melt closed pieces into one skin, press the dents in, then reduce it to tris."""
        ob = objs[0]
        bpy.ops.object.select_all(action="DESELECT")
        for o in objs:
            o.select_set(True)
        bpy.context.view_layer.objects.active = ob
        bpy.ops.object.join()
        for o in objs[1:]:
            self.objs.remove(o)
        for kind, kw in (("REMESH", {"mode": "VOXEL", "voxel_size": voxel}), ("SMOOTH", {"iterations": 4, "factor": 0.5})):
            m = ob.modifiers.new(kind, kind)
            for k, v in kw.items():
                setattr(m, k, v)
            bpy.ops.object.modifier_apply(modifier=m.name)
        me = ob.data
        for v in me.vertices:
            for c, r, d in dents:
                q = (v.co - c).length / r
                if q < 1:
                    v.co += d * (1 - q * q) ** 2
            if lumps:
                v.co += v.normal * lumps * noise.noise(v.co * 16)
        n = sum(len(p.vertices) - 2 for p in me.polygons)
        m = ob.modifiers.new("d", "DECIMATE")
        m.ratio = min(1.0, tris / n)
        bpy.ops.object.modifier_apply(modifier=m.name)
        for f in ob.data.polygons:
            f.use_smooth = True
        return ob

    def fur(self, name: str, roots: list, length: float, width: float, droop: float = .6) -> None:
        """Matted locks as hair cards. roots: (point, direction, outward normal)."""
        from baron_head import cards
        cards(self, name, [(p, d.normalized(), o.normalized(), length, width) for p, d, o in roots], droop)

    def cloth(self, name: str, rings: list, cols: int, mat: str, gap: tuple = (0, 0), folds: int = 9, depth: float = 0.05,
              rag: float = 0.12, seed: float = 0.0) -> bpy.types.Object:
        """A hanging cloth. rings: (cx, cy, z, rx, ry) from the top; gap: opening angles, 0 is the front."""
        vs, fs = [], []
        a0, a1 = gap[1], 2 * math.pi - gap[0]
        full = gap == (0, 0)
        for i, (cx, cy, z, rx, ry) in enumerate(rings):
            t = i / (len(rings) - 1)
            for k in range(cols):
                a = a0 + (a1 - a0) * k / (cols if full else cols - 1)
                n = noise.noise(V((math.cos(a) * 1.6, math.sin(a) * 1.6, seed + t * .5)))
                f = (math.sin(a * folds + 3.5 * n + seed) * .6 + n) * depth * t ** .8
                dz = rag * t ** 4 * (noise.noise(V((k * .83, seed, 2))) + .5 * noise.noise(V((k * 2.3, seed, 5))))
                vs.append(V((cx + math.sin(a) * (rx + f), cy - math.cos(a) * (ry + f), z + dz)))
        for r in range(len(rings) - 1):
            for k in range(cols if full else cols - 1):
                a, b = r * cols + k, r * cols + (k + 1) % cols
                fs.append((a, a + cols, b + cols, b))
        return self.add(name, vs, fs, mat)

    def moved(self, objs: list, m: Matrix) -> None:
        for o in objs:
            o.data.transform(m)


def hand(L: Look, wrist: Vector, aim: Vector, palm: Vector, side: int, curl: float, name: str) -> None:
    """A long bony hand; aim along the fingers, palm the way it faces."""
    aim = aim.normalized()
    across = aim.cross(palm).normalized() * side
    palm = across.cross(aim).normalized() * side
    pieces = [L.tube(name, [(*(wrist + aim * a), w, t) for a, w, t in ((-.05, .026, .022), (.02, .034, .02), (.08, .05, .02), (.125, .05, .018))], 8, "skin", palm)]
    for f in range(5):
        thumb = f == 4
        o = wrist + aim * (.02 if thumb else .115 - abs(f - 1.4) * .008) + across * (.04 if thumb else (f - 1.5) * -.026)
        d = (aim + across * (.75 if thumb else (1.5 - f) * .13)).normalized()
        ln = (.135, .16, .155, .125, .115)[f]
        pts, q = [(*o, .0135, .0135)], o.copy()
        for j in range(3):
            c = curl * (.35, .75, .6)[j]
            d = (d * math.cos(c) + palm * math.sin(c)).normalized()
            seg = ln * (.44, .32, .24)[j]
            q = q + d * seg * .55
            pts.append((*q, .0095, .0095))
            q = q + d * seg * .45
            pts.append((*q, .0125 - j * .0012, .0125 - j * .0012))
        pieces.append(L.tube(name, pts, 6, "skin", palm))
        d2 = (d + palm * .5).normalized()
        L.tube(name + "claw", [(*(q - d * .012), .0095, .0085), (*(q + d * .035), .0065, .0065), (*(q + d2 * .078), .0008, .0008)], 4, "claw", palm)
    L.fuse(pieces, .0045, 310)


def leg(L: Look, hip: Vector, foot: Vector, s: int) -> None:
    """Backward-bent leg with a long clawed foot."""
    knee = V((foot.x * .9, hip.y - .2, hip.z * .6))
    hock = V((foot.x, foot.y + .24, hip.z * .28))
    ball = foot + V((0, -.02, .045))
    p = [(*hip, .1, .11), (*(hip.lerp(knee, .5)), .085, .095), (*knee, .056, .06), (*(knee.lerp(hock, .4)), .05, .062), (*hock, .03, .036), (*(hock.lerp(ball, .5)), .027, .03), (*ball, .042, .034)]
    parts = [L.tube("leg", smooth_path(p, 3), 10, "hide")]
    for k in range(4):
        d = V(((k - 1.5) * .28, -1, 0)).normalized()
        parts.append(L.tube("toe", [(*ball, .022, .022), (*(ball + d * .07 + V((0, 0, .004))), .017, .02), (*(ball + d * .13 + V((0, 0, -.02))), .015, .015)], 6, "skin", V((0, 0, 1))))
        q = ball + d * .125 + V((0, 0, -.016))
        L.tube("claw", [(*q, .01, .01), (*(q + d * .035 + V((0, 0, .003))), .007, .007), (*(q + d * .07 + V((0, 0, -.026))), .001, .001)], 5, "claw", V((0, 0, 1)))
    L.fuse(parts, .009, 240)


def band_sleeve(L: Look, a: Vector, b: Vector, c: Vector, r: float, bands: int, mat: str, down: float) -> None:
    """Strips of cloth wound round the arm, standing proud like the ridges of a grub."""
    line = smooth_path([(*a, r * 1.15), (*a.lerp(b, .5), r * 1.05), (*b, r * .86), (*b.lerp(c, .5), r * .7), (*b.lerp(c, down), r * .55)], 12)
    path = []
    for i in range(bands * 2 + 1):
        q = line[int(i / (bands * 2) * (len(line) - 1))]
        k = 1.13 if i % 2 else .9
        k += L.rng.uniform(-.05, .05)
        path.append((*q[:3], q[3] * k, q[3] * k))
    L.tube("sleeve", path, 7, mat, wob=.12)


def cord(L: Look, pts: list, r: float, knots: int, mat: str) -> None:
    line = smooth_path(pts, 8)
    path = []
    for i in range(knots * 2 + 1):
        q = line[int(i / (knots * 2) * (len(line) - 1))]
        k = r * (L.rng.uniform(.9, 1.35) if i % 2 else .45)
        path.append((*q, k, k))
    L.tube("cord", path, 4, mat)


def build(kind: str, attack: bool, out: Path) -> Look:
    L = Look({"a": 3, "b": 5, "c": 8}[kind])
    # joints: he is 2.25 m to the top of the bent back when he stands still
    if attack:
        hips, chest, neck = V((0, .08, 1.08)), V((0, -.16, 1.6)), V((0, -.36, 1.86))
        head, pitch = V((0, -.5, 1.96)), math.radians(4)
        arms = {-1: (V((-.27, -.26, 1.78)), V((-.62, -.3, 1.72)), V((-.72, -.68, 1.98))), 1: (V((.27, -.26, 1.78)), V((.55, -.2, 1.42)), V((.52, -.66, 1.3)))}
        aims = {-1: (V((-.05, -.55, .75)), V((.1, -.7, -.6))), 1: (V((-.12, -1, .12)), V((-.3, -.1, -1)))}
        feet = {-1: V((-.24, -.3, 0)), 1: V((.24, .22, 0))}
    else:
        hips, chest, neck, head, pitch = {
            "a": (V((0, .06, 1.12)), V((0, .0, 1.74)), V((0, -.2, 2.02)), V((0, -.33, 2.1)), math.radians(97)),
            "b": (V((0, .14, 1.02)), V((0, -.1, 1.58)), V((0, -.36, 1.84)), V((0, -.5, 1.9)), math.radians(52)),
            "c": (V((0, .05, 1.2)), V((0, .04, 1.82)), V((0, -.06, 2.1)), V((0, -.12, 2.17)), math.radians(80))}[kind]
        s0, dz = {"a": (.27, 0), "b": (.29, -.06), "c": (.24, .04)}[kind]
        yy = chest.y - .08
        arms = {-1: (V((-s0, yy, chest.z + .16)), V((-s0 - .13, yy + .08, 1.38 + dz)), V((-s0 - .04, yy - .22, 1.0 + dz))),
                1: (V((s0, yy, chest.z + .16)), V((s0 + .11, yy + .12, 1.36 + dz)), V((s0 + .07, yy - .02, .88 + dz)))}
        aims = {-1: (V((.18, -.3, -1)), V((.9, .3, .1))), 1: (V((.0, -.12, -1)), V((-.9, .1, 0)))}
        feet = {-1: V((-.16, -.12, 0)), 1: V((.17, .02, 0))}
        if kind == "b":
            feet = {-1: V((-.24, -.26, 0)), 1: V((.24, .1, 0))}
    cloth = {"a": "coat", "b": "coat", "c": "coat"}[kind]

    # trunk, arms and neck in one skin; most of it is under cloth, so it stays cheap
    trunk = [L.tube("trunk", smooth_path([(*hips, .15, .12), (*hips.lerp(chest, .45), .13, .105), (*chest, .2, .15), (*chest.lerp(neck, .65), .17, .12), (*neck, .08, .085), (*neck.lerp(head, .8), .068, .075)], 2), 12, "hide")]
    for s, (a, b, c) in arms.items():
        trunk.append(L.tube("arm", smooth_path([(*chest.lerp(a, .6), .07, .07), (*a, .068, .068), (*a.lerp(b, .5), .05, .054), (*b, .04, .042), (*b.lerp(c, .3), .042, .042), (*c, .024, .022)], 2), 8, "skin"))
        hand(L, c, aims[s][0], aims[s][1], s, .95 if attack else (.62 if s < 0 else .45), f"hand{s}")
    L.fuse(trunk, .013, 320 if kind == "a" else 330)
    for s, f in feet.items():
        leg(L, hips + V((s * .1, 0, -.02)), f, s)

    # the head is a little too big for him, as the arms are too long
    import baron_head
    baron_head.hair_texture(out / "baron_mane.png")
    baron_head.hair_material(out / "baron_mane.png")
    rot = Matrix.Rotation(pitch, 4, "X")
    h = baron_head.head(L, out, baron_head.JAW if attack else math.radians(3), rot.inverted() @ V((0, 0, -1)), kind != "a" and not attack)
    place = Matrix.Translation(head) @ rot @ Matrix.Scale(1.18, 4)
    L.moved(h, place)
    at = lambda x, y, z: place @ V((x, y, z))  # noqa: E731  a point in head space

    # the coat: closed for a and b, open down the front over the legs for c
    z0 = chest.z + .1
    rows = 9
    lean = hips.y - chest.y
    ring = []
    for i in range(rows):
        t = i / (rows - 1)
        z = z0 + ({'a': .05, 'b': .62, 'c': .3}[kind] - z0) * t
        cy = chest.y + lean * min(1, t * 1.8) + .05 * t
        w = .27 - .05 * math.sin(math.pi * min(1, t * 2)) + {'a': .26, 'b': .12, 'c': .17}[kind] * t ** 1.4
        ring.append((0, cy, z, w + (.05 if attack else 0) * t, w * .82 + (.16 if attack else .05) * t))
    L.cloth("coat", ring, 27, cloth, (.32, .32) if kind == "c" else ((.5, .5) if attack else (.05, .05) if kind == 'a' else (.3, .3)), 9, .055 if kind != "c" else .045, {'a': .1, 'b': .5, 'c': .34}[kind], 2.0)
    # a cape over the back and the shoulders carries the outline of the picture
    if kind != "c":
        cr = [(0, neck.y + .05, neck.z + .02, .11, .1), (0, chest.y + .03, chest.z + .17, .31, .2), (0, chest.y + .07, chest.z - .1, .39, .26), (0, hips.y + .08, 1.1, .41, .3), (0, hips.y + .12, .6, .47, .36), (0, hips.y + .16, .08, .58, .46)]
        if kind == 'b':  # a whole hide, cut short and ragged
            cr = [*cr[:4], (0, hips.y + .12, .82, .42, .3)]
        L.cloth("cape", cr, 24, "cape" if kind == "a" else "fur", (1.25, 1.25), 7, .06, .16 if kind == "a" else .4, 6.0)

    # sleeves: the left one is wound in bands, the right one is a torn noble sleeve
    a, b, c = arms[-1]
    band_sleeve(L, a, b, c, .088, 12, "band", .72)
    a, b, c = arms[1]
    q = smooth_path([(*a, .095, .095), (*a.lerp(b, .5), .085, .085), (*b, .08, .08), (*b.lerp(c, .5), .085, .085), (*b.lerp(c, .8), .115, .1)], 2)
    L.tube("sleeve2", q, 10, cloth, wob=.35)

    # fur over both shoulders and round the neck
    roots = []
    for _ in range({"a": 230, "b": 230, "c": 120}[kind]):
        s = L.rng.choice((-1, 1))
        t = L.rng.random() ** .8 if kind != "c" else L.rng.uniform(.45, 1)
        base = neck.lerp(arms[s][0] + V((s * .04, 0, .0)), t)
        ang = L.rng.uniform(-1.7, 1.9)
        o = V((s * .5 * t, math.sin(ang), math.cos(ang)))
        p = base + V((s * .03 * t, math.sin(ang) * .12, math.cos(ang) * .1))
        roots.append((p, o * .35 + V((s * .5 * t, .15, -.75)), o))
    L.fur("mantle", roots, {"a": .24, "b": .27, "c": .17}[kind], .04)
    hair = []
    for s, (a, b, c) in arms.items():      # greasy hair down the bare forearm to the back of the hand
        for _ in range(34):
            t, g = L.rng.uniform(.55, 1.0), L.rng.uniform(0, 2 * math.pi)
            o = V((math.cos(g), math.sin(g), .15))
            hair.append((b.lerp(c, t) + o * .024, (c - b).normalized() + o * .3, o))
    for s, f in feet.items():
        hip, hock = hips + V((s * .1, 0, 0)), V((f.x, f.y + .24, hips.z * .28))
        knee = V((f.x * .9, hip.y - .2, hip.z * .6))
        for _ in range(48):
            t, g = L.rng.random(), L.rng.uniform(0, 2 * math.pi)
            a, b, w = (hip.lerp(knee, .4), knee, .075) if t < .5 else (knee, hock, .05)
            o = V((math.cos(g), math.sin(g), .1))
            hair.append((a.lerp(b, t * 2 % 1) + o * w, (b - a).normalized() + o * .2 - V((0, 0, .5)), o))
    L.fur("arm_hair", hair, .13, .017, .5)
    pad = [(*arms[-1][0] + V((-.05, .0, -.02)),), (*(neck + V((0, .05, -.02))),), (*arms[1][0] + V((.05, .0, -.02)),)]
    mid = smooth_path([(*pad[0], .06, .07), (*V(pad[0]).lerp(V(pad[1]), .45), .1, .1), (*pad[1], .11, .11), (*V(pad[2]).lerp(V(pad[1]), .45), .1, .1), (*pad[2], .06, .07)], 2)
    L.tube("pad", mid, 7, "fur", V((0, 0, 1)), .3)

    ch = chest + V((0, -.2, .08))
    cord(L, [tuple(ch + V((-.09, .02, .1))), tuple(ch + V((-.06, -.03, -.12))), tuple(V((-.05, hips.y - .29, 1.3))), tuple(V((-.07, hips.y - .34, 1.08)))], .017, 9, "bone")

    if kind == "a" and not attack:
        # his own mane falls forward over the bowed face and hides it
        r3 = []
        for _ in range(120):
            g, t = L.rng.uniform(-1.9, 1.9), L.rng.random()
            o = V((math.sin(g), -math.cos(g), 0))
            r3.append((at(0, -.02 - .1 * t, .06) + V((o.x * (.12 + .05 * t), o.y * (.06 + .07 * t), .05 - .2 * t)), o * .22 + V((0, 0, -1)), o))
        L.fur("forelock", r3, .3, .034, .2)
    if kind == "b":
        # the hide keeps its hair down the back
        r4 = []
        for _ in range(130):
            g, t = L.rng.uniform(-1.8, 1.8), L.rng.random()
            c0 = chest.lerp(V((0, hips.y + .06, .95)), t)
            o = V((math.sin(g), math.cos(g), .2))
            r4.append((c0 + V((o.x * (.36 + .06 * t), .06 + o.y * (.24 + .06 * t), .06)), V((o.x * .25, o.y * .25, -1)), o))
        L.fur("hide_fur", r4, .26, .045, .2)
    if kind == "b" and not attack:
        # a wolf's pelt worn as a hood: its dead face hangs over his own, and he throws it off to strike
        hood = []
        for y, w, z in ((.16, .13, -.02), (.06, .135, .035), (-.05, .132, .055), (-.14, .105, .05), (-.22, .075, .025), (-.31, .058, .0), (-.38, .04, -.02)):
            hood.append((y, w, z))
        cols, vs, fs = 11, [], []
        for y, w, z in hood:
            for k in range(cols):
                g = math.radians(-118 + 236 * k / (cols - 1))
                vs.append(at(math.sin(g) * w * 1.03, y + .01 * noise.noise(V((k, y * 9, 1))), z - .03 + math.cos(g) * w * .85))
        for r in range(len(hood) - 1):
            for k in range(cols - 1):
                x = r * cols + k
                fs.append((x, x + cols, x + cols + 1, x + 1))
        L.add("hood", vs, fs, "fur")
        nz = [at(0, -.36 - k, -.035) for k in (0, .025, .045)]
        L.tube("hood_nose", [(*nz[0], .036, .026), (*nz[1], .03, .024), (*nz[2], .012, .01)], 7, "skin_dark", rot @ V((0, 0, 1)))
        for s in (-1, 1):  # empty eye slits
            e = [at(s * .06, -.165 + d, .043) for d in (-.03, 0, .03)]
            L.tube("slit", [(*e[0], .002, .002), (*e[1], .013, .008), (*e[2], .002, .002)], 5, "dark", rot @ V((s * .5, 0, 1)))
        for s in (-1, 1):
            e = [at(s * .075, .02, .13), at(s * .1, .05, .2), at(s * .115, .075, .25)]
            L.tube("hood_ear", [(*e[0], .042, .015), (*e[1], .03, .01), (*e[2], .002, .002)], 6, "fur", rot @ V((0, -1, 0)))
        r2 = []
        for _ in range(130):
            y, w, z = L.rng.choice(hood[:6])
            g = math.radians(L.rng.uniform(-105, 105))
            r2.append((at(math.sin(g) * w, y, z - .03 + math.cos(g) * w * .85), rot @ V((math.sin(g) * .35, .9, math.cos(g) * .3)), rot @ V((math.sin(g), -.2, math.cos(g)))))
        L.fur("hood_fur", r2, .11, .02, .4)
    if kind == "c":
        # the shroud he was buried in: whole while he stands, torn open round the jaws when he strikes
        cols, vs, fs = 20, [], []
        rows_ = [(.17, .06), (.15, .12), (.07, .165), (-.06, .175), (-.165, .15), (-.27, .135), (-.39, .16), (-.53, .19)] if not attack else [(.13, .09), (.08, .115), (.0, .126), (-.06, .128), (-.1, .13)]
        for i, (y, w) in enumerate(rows_):
            for k in range(cols):
                g = 2 * math.pi * k / cols
                f = (.012 + .006 * max(0, i - 3)) * math.sin(g * 5 + i * .3) + .012 * noise.noise(V((math.cos(g) * 2, math.sin(g) * 2, i * .6)))
                tear = (.05 * noise.noise(V((k * .9, 3, 1))) - .02) if attack and i == len(rows_) - 1 else 0
                p = at(math.sin(g) * (w + f), y + tear, -.012 + math.cos(g) * (w + f) * (.98 if y > -.12 else .8))
                if not attack and i > 4:
                    p.z -= (i - 4) * .075 * noise.noise(V((k * .7, 0, 4)))
                vs.append(p)
        for r in range(len(rows_) - 1):
            for k in range(cols):
                x, y = r * cols + k, r * cols + (k + 1) % cols
                fs.append((x, y, y + cols, x + cols))
        fs.append(tuple(range(cols))[::-1])
        L.add("shroud", vs, fs, "linen")
        for y in ((.06,) if attack else (-.155,)):
            line = [at(math.sin(g) * (.131 if attack else .154), y + .008 * math.sin(3 * g), -.012 + math.cos(g) * (.13 if attack else .136)) for g in [2 * math.pi * k / 14 for k in range(15)]]
            L.tube("tie", [(*p, .008, .008) for p in line], 4, "bone")
        for s in ((-1, 1) if attack else ()):
            for k in range(3):
                p = at(s * (.1 + .012 * k), -.03 + .05 * k, -.06)
                L.tube("rag", [(*p, .03, .003), (*(p + V((s * .02, .05, -.13))), .026, .003), (*(p + V((s * .03, .09, -.27 - .05 * k))), .006, .002)], 4, "linen")
        # the tall standing collar of a nobleman's coat, and the sash
        cl = [(0, neck.y + .03, neck.z - .12, .21, .17), (0, neck.y + .05, neck.z + .02, .2, .16), (0, neck.y + .08, neck.z + .13, .23, .18)]
        L.cloth("collar", cl, 20, cloth, (.9, .9), 5, .02, .08, 1.0)
        sash = [(math.sin(g) * .235, hips.y - .01 - math.cos(g) * .2, hips.z + .1 + .03 * math.sin(g)) for g in [2 * math.pi * k / 16 for k in range(17)]]
        L.tube("sash", [(*p, .02, .045) for p in sash], 6, "linen", V((0, 0, 1)), .2)
        cord(L, [(.1, hips.y - .2, 1.22), (.12, hips.y - .26, 1.0), (.1, hips.y - .24, .8)], .02, 4, "linen")
    return L


def main() -> None:
    kind, state, out = sys.argv[sys.argv.index("--") + 1:][:3]
    bpy.ops.wm.read_factory_settings(use_empty=True)
    tmp = Path(tempfile.mkdtemp())
    L = build(kind, state == "attack", tmp)
    n = sum(len(p.vertices) - 2 for o in L.objs for p in o.data.polygons)
    top = max(v.co.z for o in L.objs for v in o.data.vertices)
    print(f"[baron] {kind} {state}: {n} triangles, {top:.2f} m")
    if n > BUDGET:
        print(f"[baron] over the budget of {BUDGET}")
    bpy.ops.export_scene.gltf(filepath=out, export_format="GLB")


if __name__ == "__main__":
    main()
