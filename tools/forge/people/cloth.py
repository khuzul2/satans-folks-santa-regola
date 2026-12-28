"""Step 1: every garment of a recipe, simulated as cloth on the relaxed body. Writes <work>/cloth.npz.

A garment is {"kind": ..., "name": ..., ...}, in the order they are put on; each lies on the ones before it. Heights and sleeve lengths are in the
library skeleton's metres (`Person.z`, `Person.x`), eases in real metres. Kinds:
  dress     tunic, gown, cassock or padded coat: hem, hem_ease, ease {hip, waist, chest}, belt (height or null), sleeve [[x, radius], ...],
            sleeve_end, neck (height of the neckline), neck_front (how much lower in front), one_shoulder (Person.opening), fall ([[height, metres], ...]: how much fuller
            it hangs in front below the chest, see geo.py). `skirt` [metres above the belt]: only a skirt, the body above it stays bare
  apron     top, hem, width, gather (share of the width left at the band), bib (height or null), bib_width: hangs from the belt line
  hood      rings [[rx, ry, y, z], ...] and hem: a cape with a loose collar (hood down)
  wrap      shawl or cloak: from, to (degrees round the body, 0 = front, going left), top, hem_front, hem_back, ease, lay,
            points ([[degrees, half its width in degrees, metres], ...]: where a tongue of the hem hangs lower). With `hides` it is sewn of
            skins (mantle.py)
  kerchief  face [half width, chin height, brow height], hem, ease, forward: a cloth or a hood over the head, open at the face.
            With `eyes` [half width, half height] and `lip` [half width, height] instead: two holes for the eyes, and open below the nose.
            `peak`: a hood with a corner at the back. `ragged` as on a dress, `holes` [[x, height, 1 back or -1 front, half width, half height], ...].
            With `scarf` [height of the edge over the mouth, how much higher at the nape] instead: wound round neck and jaw, nothing above.
"""
import sys
import time

from base import *

import bmesh

FRAMES = 55


def tube(rings, close=True):
    n = len(rings[0])
    v = np.concatenate(rings)
    f = [(k * n + i, k * n + (i + 1) % n, (k + 1) * n + (i + 1) % n, (k + 1) * n + i) for k in range(len(rings) - 1) for i in range(n)]
    if close:
        f.append(tuple(range(n))[::-1])
        f.append(tuple((len(rings) - 1) * n + i for i in range(n)))
    return v, f


def join_remesh(parts, name, vox, smooth=8):
    """One closed skin round overlapping tubes, in even quads."""
    bpy.ops.object.select_all(action="DESELECT")
    for p in parts:
        bm = bmesh.new()
        bm.from_mesh(p.data)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        bm.to_mesh(p.data)
        bm.free()
    a = parts[0]
    bpy.context.view_layer.objects.active = a
    for p in parts[1:]:
        m = a.modifiers.new("b", "BOOLEAN")
        m.operation = "UNION"
        m.object = p
        m.solver = "EXACT"
        bpy.ops.object.modifier_apply(modifier="b")
        bpy.data.objects.remove(p)
    a.name = name
    a.data.remesh_voxel_size = vox
    a.select_set(True)
    bpy.ops.object.voxel_remesh()
    m = a.modifiers.new("s", "SMOOTH")
    m.iterations = smooth
    m.factor = 0.5
    bpy.ops.object.modifier_apply(modifier="s")
    return a


def cut(o, test) -> None:
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if test(f.calc_center_median())], context="FACES")
    # crumbs
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    left, best = set(bm.faces), []
    while left:
        stack, isl = [left.pop()], []
        while stack:
            f = stack.pop()
            isl.append(f)
            for e in f.edges:
                for g in e.link_faces:
                    if g in left:
                        left.discard(g)
                        stack.append(g)
        best.append(isl)
    best.sort(key=len)
    bmesh.ops.delete(bm, geom=[f for isl in best[:-1] for f in isl], context="FACES")
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    bm.to_mesh(o.data)
    bm.free()
    o.data.polygons.foreach_set("use_smooth", [True] * len(o.data.polygons))
    o.data.update()


def relax(P, frame, up=70, fwd=8, elbow=22) -> None:
    """The arms hang and the elbows are a little bent at `frame`: cloth takes its folds in this pose."""
    arm = P.arm
    bpy.context.view_layer.objects.active = arm
    for pb in arm.pose.bones:
        pb.rotation_mode = "QUATERNION"
        pb.rotation_quaternion = (1, 0, 0, 0)
        pb.keyframe_insert("rotation_quaternion", frame=1)
    bpy.context.scene.frame_set(frame)
    for s, k in (("l", 1), ("r", -1)):
        for n, rots in ((f"upperarm_{s}", [(up * k, "Y"), (-fwd, "X")]), (f"lowerarm_{s}", [(-elbow, "X")])):
            pb = arm.pose.bones[n]
            bpy.context.view_layer.update()
            m = pb.matrix.copy()
            h = m.to_translation()
            R = Matrix()
            for a, ax in rots:
                R = Matrix.Rotation(math.radians(a), 4, ax) @ R
            pb.matrix = Matrix.Translation(h) @ R @ Matrix.Translation(-h) @ m
            pb.keyframe_insert("rotation_quaternion", frame=frame)
    bpy.context.view_layer.update()


def waves(rng, amps=(0.012, 0.008, 0.006), k=(3, 11, 23)):
    ph = rng.uniform(0, 6.28, len(k))
    return lambda a: sum(m * math.sin(q * a + p) for m, q, p in zip(amps, k, ph))


def simulate(o, frames, *a, **k) -> None:
    clothe(o, frames, *a, **k)
    t0 = time.time()
    for f in range(1, frames + 1):
        bpy.context.scene.frame_set(f)
    print("sim", o.name, len(o.data.vertices), round(time.time() - t0, 1), "s", flush=True)


def clothe(o, frames, shrink, bend=7, stiff=25, mass=0.35, pin="", dist=0.004, quality=6, selfc=True, air=2, touch=2) -> None:
    m = o.modifiers.new("cloth", "CLOTH")
    s = m.settings
    s.quality, s.mass = quality, mass
    s.tension_stiffness = s.compression_stiffness = stiff
    s.shear_stiffness, s.bending_stiffness = 8, bend
    s.tension_damping = s.compression_damping = 8
    s.air_damping, s.shrink_min = air, shrink
    if pin:
        s.vertex_group_mass = pin
    c = m.collision_settings
    c.distance_min, c.use_self_collision, c.self_distance_min, c.collision_quality = dist, selfc, 0.0035, touch
    m.point_cache.frame_end = frames


def collider(o, thick=0.004, friction=14) -> None:
    o.modifiers.new("col", "COLLISION")
    o.collision.thickness_outer = thick
    o.collision.cloth_friction = friction


class Tailor:
    def __init__(self, rec: dict) -> None:
        self.rec = rec
        self.P = P = Person(rec)
        self.u = 1.0 / P.stature                      # a real metre in skeleton space
        self.rng = np.random.default_rng(rec.get("seed", 3))
        self.body = obj("body", P.v, P.f)
        weights(self.body, P.names, P.w)
        rig(self.body, P.arm)
        arms = P.w[:, [i for i, n in enumerate(P.names) if n.split("_")[0] in ("upperarm", "lowerarm", "hand") + FINGERS]].sum(1)
        self.trunk = P.v[P.used[arms[P.used] < 0.4]]
        self.out = {}                                  # name -> arrays
        self.worn = []                                 # static colliders, inner to outer
        self.over = self.trunk                         # points that the next garment has to lie round

    def ring(self, zs, ease, n=48, pts=None, half=0.03):
        """Outline of the body (or of `pts`) at a height, `ease` wider."""
        p = self.trunk if pts is None else pts
        p = p[abs(p[:, 2] - zs) < half]
        a = np.linspace(0, 2 * np.pi, n, endpoint=False)
        c = np.array([0, (p[:, 1].min() + p[:, 1].max()) / 2])
        d = np.stack([np.cos(a), np.sin(a)], 1)
        r = ((p[:, :2] - c) @ d.T).max(0)
        out = np.array([min(r[k] / max(1e-3, math.cos(t - a[k])) for k in range(n) if math.cos(t - a[k]) > 0.2) for t in a])
        return np.stack([c[0] + np.cos(a) * (out + ease), c[1] + np.sin(a) * (out + ease), np.full(n, zs)], 1)

    def surfaces_weights(self, pts, smooth, o, under=None):
        """Weights of the body, or of the garment `under`, below the points."""
        if under:
            g = self.out[under]
            M = nearest_weights(pts, g["v"], faces(g["f"]), g["w"])
        else:
            M = nearest_weights(pts, self.P.v, self.P.f, self.P.w)
        return lap(M, edges(o), smooth)

    def adopt(self, old, name) -> None:
        """A garment as it lay after an earlier run, while others are sewn anew."""
        self.belt_z, self.hem_z = float(old["belt"]), float(old["hem"])
        o = obj(name, old[name + ".v"], faces(old[name + ".f"]))
        self.finish(name, o, old[name + ".w"], old[name + ".i"])

    def finish(self, name, o, W, init, frames=FRAMES) -> None:
        v = baked(o)
        self.out[name] = {"v": v, "f": faces_of(o), "w": W, "i": init}
        s = obj(name + "_worn", v, faces(self.out[name]["f"]))
        collider(s, 0.005)
        s.hide_render = True
        self.worn.append(s)
        bpy.data.objects.remove(o)
        self.over = np.concatenate([self.over, v])

    # ---- the skirt goes with the legs as tools/forge/gown_moves.py has it
    def skirt(self, M, r, belt, hem, full=1.0):
        sys.path.insert(0, str(HERE.parent))
        import gown_moves as gm
        P = self.P
        ix = {n: i for i, n in enumerate(P.names)}
        tn = {"stride_pull": 0.86, "stride_width_m": 0.16, "stride_cap": 0.93 * full, "stride_heel_m": 0.34, "stride_shin_front": 0.45}
        mid = float(np.median(self.trunk[abs(self.trunk[:, 2] - P.z(1.0)) < 0.05][:, 1]))
        for a in np.nonzero(r[:, 2] < belt + 0.06)[0]:
            if abs(r[a, 0]) > 0.6 and r[a, 2] > P.z(1.2):
                continue
            w = gm.weights(tuple(r[a]), mid, belt, hem, self.P.head["calf_l"][2], tn)
            row = np.zeros(M.shape[1])
            for n, x in w.items():
                row[ix[n]] = x
            t = float(ss(belt + 0.06, belt - 0.03, r[a, 2]))
            M[a] = M[a] * (1 - t) + row * t
        return M

    def dress(self, g) -> None:
        P, u = self.P, self.u
        e = {"hip": 0.065, "waist": 0.05, "chest": 0.035, **g.get("ease", {})}
        hem, belt = P.z(g["hem"]), P.z(g["belt"]) if g.get("belt") else None
        hz = P.z(0.88)
        R = []
        rag = np.array(g.get("ragged", (0.012, 0.008, 0.006))) * u
        low = hem - max(0.03, rag.sum() + 0.012)               # the tube ends below the deepest notch
        steps = max(3, int((hz - hem) / 0.11))
        for k in range(steps):
            t = k / steps
            q = self.ring(max(low + (hz - hem) * t, P.z(0.86)), (g["hem_ease"] * (1 - t) + e["hip"] * t) * u)
            q[:, 2] = low + (hz - low) * t
            R.append(q)
        for zc, ease in ((0.88, e["hip"]), (0.98, e["waist"]), (1.08, e["waist"]), (1.2, (e["waist"] + e["chest"]) / 2), (1.33, e["chest"]), (1.43, 0.02)):
            R.append(self.ring(P.z(zc), ease * u))
        if "skirt" in g:
            return self.only_skirt(g, R[:-3], hem, belt, rag)
        wide = P.head["upperarm_l"][0] / P.library["upperarm_l"][0]
        t = np.linspace(0, 2 * np.pi, 48, endpoint=False)
        cy = P.head["neck_01"][1] - 0.021
        nk = np.array(P.v[P.used])
        nk = nk[(abs(nk[:, 2] - P.z(1.56)) < 0.012) & (abs(nk[:, 0]) < 0.12)]
        nr = max(0.05, float(abs(nk[:, 0]).max())) + 0.02 * u
        R.append(np.stack([(0.135 * wide) * np.cos(t), cy + 0.105 * wide * np.sin(t), np.full(48, P.z(1.50))], 1))
        R.append(np.stack([nr * np.cos(t), cy - 0.005 + nr * 0.97 * np.sin(t), np.full(48, P.z(1.56))], 1))
        parts = [obj("t0", *tube(R))]
        az, ay = P.head["upperarm_l"][2] - 0.011, P.head["upperarm_l"][1]
        end = P.x(g["sleeve_end"])
        a = np.linspace(0, 2 * np.pi, 32, endpoint=False)
        for k in (1, -1):
            s = [np.stack([np.full(32, P.x(xc) * k), ay + r * u * np.cos(a), az + (0.115 - r) * 0.15 + r * u * np.sin(a)], 1) for xc, r in g["sleeve"]]
            parts.append(obj("s", *tube(s)))
        o = join_remesh(parts, g["name"], g.get("voxel", 0.0115))
        wav = waves(self.rng, tuple(rag))
        top, front = P.z(g.get("neck", 1.535)), g.get("neck_front", 0.0) * u

        def away(p):
            if p.z < hem + wav(math.atan2(p.y, p.x)) or abs(p.x) > end and p.z > P.z(1.15):
                return True
            return bool(P.opening(g, p)[0])      # (the shoulders lie higher than the neckline)
        cut(o, away)
        init = co(o)
        W = self.surfaces_weights(init, 12, o)
        weights(o, P.names, W)
        rim = (init[:, 2] > top - front - 0.012) & (np.hypot(init[:, 0], (init[:, 1] - cy) * 1.25) < (g.get("neck_wide", 0.135) + 0.018) * wide)      # the neckline stays put
        if g.get("one_shoulder"):                        # held on the other shoulder; the free edge lies on chest and back by itself
            rim &= init[:, 0] * (1 if g["one_shoulder"][0] == "l" else -1) < -0.04 * wide
        if belt:
            pin = self.tie(o, init, belt, g)
            waist = (abs(init[:, 2] - belt) < 0.016) & (abs(init[:, 0]) < P.x(0.35))
            pin.add(np.nonzero(rim & ~waist)[0].tolist(), 0.6, "REPLACE")
        else:
            pin = o.vertex_groups.new(name="pin")
            pin.add(np.nonzero(rim)[0].tolist(), 0.6, "REPLACE")
        rig(o, P.arm)
        simulate(o, g.get("frames", FRAMES), g.get("shrink", -0.085), g.get("bend", 7), pin="pin", mass=g.get("mass", 0.35))
        W = self.surfaces_weights(init, 12, o)
        W = self.skirt(W, init, belt or P.z(1.0), hem)
        self.belt_z, self.hem_z = belt or P.z(1.0), hem
        self.finish(g["name"], o, W, init)

    def only_skirt(self, g, rings, hem, belt, rag) -> None:
        """A length of cloth tied round the hips, ragged at both ends."""
        if not self.rec.get("caps", True):
            raise SystemExit("a child is always dressed")
        P, u = self.P, self.u
        o = join_remesh([obj("t0", *tube(rings))], g["name"], g.get("voxel", 0.0105))
        low, high = waves(self.rng, tuple(rag)), waves(self.rng, tuple(np.array((0.006, 0.005, 0.004)) * u))
        top = belt + g["skirt"] * u
        cut(o, lambda p: p.z < hem + low(math.atan2(p.y, p.x)) or p.z > top + high(math.atan2(p.y, p.x)))
        init = co(o)
        W = self.surfaces_weights(init, 12, o)
        weights(o, P.names, W)
        self.tie(o, init, belt, g)
        rig(o, P.arm)
        simulate(o, g.get("frames", FRAMES), g.get("shrink", -0.085), g.get("bend", 7), pin="pin", mass=g.get("mass", 0.35))
        self.belt_z, self.hem_z = belt, hem
        self.finish(g["name"], o, self.skirt(self.surfaces_weights(init, 12, o), init, belt, hem), init)

    def tie(self, o, init, belt, g):
        """A belt draws the cloth in to the body during the first frames."""
        o.shape_key_add(name="Basis")
        key = o.shape_key_add(name="belt")
        pin = o.vertex_groups.new(name="pin")
        q = self.ring(belt, g.get("belt_ease", 0.014) * self.u, 96)
        by = q[:, 1].mean()
        qa = np.arctan2(q[:, 1] - by, q[:, 0])
        for i, p in enumerate(init):
            if abs(p[2] - belt) < 0.016 and abs(p[0]) < self.P.x(0.35):
                k = np.argmin(abs(np.angle(np.exp(1j * (qa - math.atan2(p[1] - by, p[0]))))))
                key.data[i].co = (q[k, 0], q[k, 1], p[2])
                pin.add([i], 1.0, "REPLACE")
        key.value = 0
        key.keyframe_insert("value", frame=1)
        key.value = 1
        key.keyframe_insert("value", frame=25)
        return pin

    def posed_outline(self, zs, ang, pts, half=0.03, wide=0.16):
        """Farthest points from the axis at a height, per angle (0 = front, turning to the left)."""
        p = pts[abs(pts[:, 2] - zs) < half]
        cy = self.axis_y
        a = np.arctan2(p[:, 0], -(p[:, 1] - cy))
        r = np.hypot(p[:, 0], p[:, 1] - cy)
        out = np.zeros(len(ang))
        for i, t in enumerate(ang):
            near = abs(np.angle(np.exp(1j * (a - t)))) < wide
            out[i] = r[near].max() if near.any() else 0
        return out

    def body_only(self, keep_arms=False):
        """Posed points of what is worn, without the hanging arms."""
        if keep_arms:
            return self.over
        x = self.P.head["upperarm_l"][0]
        pts = self.over
        return pts[~((abs(pts[:, 0]) > x * 0.93) & (pts[:, 2] > self.P.z(0.75)) & (pts[:, 2] < self.P.z(1.42)))]

    def apron(self, g) -> None:
        P, u = self.P, self.u
        self.axis_y = float(self.trunk[abs(self.trunk[:, 2] - P.z(1.0)) < 0.04][:, 1].mean())
        under = self.out[g["over"]]["v"]
        x = P.head["upperarm_l"][0]
        pts = under[(abs(under[:, 0]) < x * 1.02) & ~((abs(under[:, 0]) > x * 0.86) & (under[:, 2] > P.z(0.8)))]
        top, hem = P.z(g["top"]), P.z(g["hem"])
        bib = P.z(g["bib"]) if g.get("bib") else None
        n = 41
        half = g["width"] * u / 2
        r0 = self.posed_outline(top, np.array([0.0]), pts, 0.02, 0.5)[0]
        zs = list(np.arange(hem, top, 0.0125)) + [top]
        if bib:
            zs += list(np.arange(top + 0.0125, bib, 0.0125)) + [bib]
        wav = waves(self.rng, tuple(np.array((0.008, 0.006, 0.004)) * u))
        V = []
        for z in zs:
            wz = half
            if z > top and bib:
                t = min(1.0, (z - top) / (0.07 * u))
                wz = half * (1 - t) + g["bib_width"] * u / 2 * t
            ang = np.linspace(-1, 1, n) * wz / r0
            r = self.posed_outline(z, ang, pts)
            r = np.maximum(r, np.interp(ang, ang, np.convolve(np.pad(r, 4, mode="edge"), np.ones(9) / 9, "valid")))
            V.append((ang, r + 0.012, z))
        R = np.array([r for _, r, _ in V])
        for _ in range(6):                    # stiffer than the folds beneath it
            R[1:-1] = np.maximum(R[1:-1], (R[:-2] + R[2:]) / 2 - 0.0002)
        v = []
        for (ang, _, z), r in zip(V, R):
            for a, q in zip(ang, r):
                v.append((q * math.sin(a), self.axis_y - q * math.cos(a), z + (wav(a * 3) if z < hem + 0.02 else 0)))
        f = [(k * n + i, k * n + i + 1, (k + 1) * n + i + 1, (k + 1) * n + i) for k in range(len(zs) - 1) for i in range(n - 1)]
        o = obj(g["name"], v, f)
        init = co(o)
        pin = o.vertex_groups.new(name="pin")
        for i, p in enumerate(init):
            if abs(p[2] - top) < 0.009 or (bib and p[2] > bib - 0.013 and abs(i % n - n // 2) > n // 2 - 5):
                pin.add([i], 1.0, "REPLACE")
            elif g.get("hold") and p[2] < top:              # leather keeps its hang instead of swinging to one side
                pin.add([i], g["hold"], "REPLACE")
        if g.get("gather"):                       # drawn together at the band: the folds below come from this
            o.shape_key_add(name="Basis")
            key = o.shape_key_add(name="gather")
            for i, p in enumerate(init):
                if abs(p[2] - top) < 0.009:
                    r, a = math.hypot(p[0], p[1] - self.axis_y), math.atan2(p[0], -(p[1] - self.axis_y))
                    q = a * g["gather"]
                    r = float(self.posed_outline(top, np.array([q]), pts, 0.02, 0.10)[0]) + 0.006 * (1 + math.sin(i % n * 1.9 + 2 * math.sin(i % n * 0.7)))
                    key.data[i].co = (r * math.sin(q), self.axis_y - r * math.cos(q), p[2])
            key.value = 0
            key.keyframe_insert("value", frame=1)
            key.value = 1
            key.keyframe_insert("value", frame=25)
        simulate(o, g.get("frames", 90 if bib else 60), g.get("shrink", 0.0), g.get("bend", 6 if g.get("gather") else 12), pin="pin", mass=0.4, air=6)      # (it would swing for long)
        flat = np.array([((i % n) - n // 2) / (n // 2) * half for i in range(len(init))])
        W = self.surfaces_weights(baked(o), 6, o, g["over"])
        init[:, 0] = flat
        self.apron_top = [Vector(baked(o)[i]) for i in (len(init) - n, len(init) - 1)] if bib else None
        self.finish(g["name"], o, W, init)

    def hood(self, g) -> None:
        P, u = self.P, self.u
        wide = P.head["upperarm_l"][0] / P.library["upperarm_l"][0]
        hs = self.headsize
        t = np.linspace(0, 2 * np.pi, 96, endpoint=False)
        base = [(.36, .27, .035, 1.24), (.345, .25, .035, 1.36), (.32, .225, .035, 1.47), (.26, .19, .035, 1.545), (.175, .15, .025, 1.60), (.135, .133, .012, 1.63),
                (.150, .150, .0, 1.655), (.165, .170, -.005, 1.69), (.165, .175, .0, 1.73), (.155, .165, .005, 1.765), (.15, .16, .005, 1.80)]
        rings = []
        for rx, ry, y, zc in g.get("rings", base):
            q = wide * g.get("loose", 1.0) if zc < 1.56 else hs
            z = P.z(zc) if zc < 1.56 else P.z(1.56) + (zc - 1.56) * hs
            rings.append(np.stack([rx * q * np.cos(t), y + ry * q * np.sin(t), z + (0.03 if zc > 1.7 else 0) * np.sin(t)], 1))
        o = join_remesh([obj("g", *tube(rings))], g["name"], 0.0105, 4)
        hem, hb = P.z(g["hem"]), P.z(g.get("hem_back", g["hem"]))
        wav = waves(self.rng, tuple(np.array((0.010, 0.006)) * u), (5, 13))
        top = P.z(1.56) + g.get("high", 0.205) * hs

        def away(p):
            k = 0.5 - 0.5 * p.y / max(1e-6, math.hypot(p.x, p.y))      # 1 in front
            return p.z < hem * k + hb * (1 - k) + wav(math.atan2(p.y, p.x)) or p.z > top + 0.23 * p.y
        cut(o, away)
        init = co(o)
        simulate(o, g.get("frames", 65), -0.008, 14, mass=0.4, dist=0.005)
        W = self.surfaces_weights(baked(o), 2, o)
        W = self.loose(W, o, 25)
        self.finish(g["name"], o, W, init)

    def loose(self, W, o, smooth):
        """What hangs round the neck goes with neck and chest, never with the head."""
        ix = {n: i for i, n in enumerate(self.P.names)}
        W[:, ix["spine_03"]] += 0.75 * W[:, ix["Head"]]
        W[:, ix["neck_01"]] += 0.25 * W[:, ix["Head"]]
        W[:, ix["Head"]] = 0
        return lap(W, edges(o), smooth)

    def wrap(self, g) -> None:
        """An open cloth laid round the shoulders. Rows run down, columns round from one front edge over the back to the other."""
        P, u = self.P, self.u
        self.axis_y = float(self.trunk[abs(self.trunk[:, 2] - P.z(1.3)) < 0.04][:, 1].mean())
        cols, a0, a1 = g.get("cols", 170), math.radians(g["from"]), math.radians(g["to"])
        ang = np.linspace(a0, a1, cols)
        top, ztop = g.get("top", 1.545), P.z(g.get("top", 1.545))
        lim = P.z(1.36)                                   # from here down the cloth hangs free of the shoulders
        pts = self.body_only(True)
        wide = P.head["upperarm_l"][0] / P.library["upperarm_l"][0]
        neck = self.posed_outline(ztop, ang, self.trunk, 0.02, 0.4)
        neck = np.full(cols, max(float(np.median(neck[neck > 0])), 0.06) + g.get("collar", 0.035) * u)
        full = np.max([self.posed_outline(z, ang, pts, 0.05, 0.25) for z in np.linspace(lim, P.z(1.46), 4)], axis=0) + g.get("ease", 0.03) * u
        k = 9
        full = np.convolve(np.pad(full, k // 2, mode="edge"), np.ones(k) / k, "valid")
        back = 0.5 - 0.5 * np.cos(ang)                    # 0 in front, 1 behind
        lay = np.clip(abs(ang) - math.pi, 0, 1) * 0 + (g.get("lay", 0.0) * u) * (np.arange(cols) / cols)
        wav = waves(self.rng, tuple(np.array(g.get("ragged", (0.010, 0.006, 0.004))) * u))
        hem = P.z(g["hem_front"]) * (1 - back ** g.get("point", 1.0)) + P.z(g["hem_back"]) * back ** g.get("point", 1.0)
        for at, half, deep in g.get("points", []):         # the legs and necks of the skins it is sewn of
            hem -= deep * u * np.exp(-(abs(ang - math.radians(at)) / math.radians(half)) ** 2.6)
        # arc length from the neck: over the shoulder first, then straight down
        lengths = []
        for c in range(cols):
            run = math.hypot(full[c] - neck[c], (ztop - lim) * 0.45)
            lengths.append(run + max(0.02, lim + (ztop - lim) * 0.55 - hem[c]))
        rows = int(max(lengths) / 0.0125)
        v = np.zeros((rows, cols, 3))
        flare = g.get("flare", 0.0) * u
        for c in range(cols):
            run = math.hypot(full[c] - neck[c], (ztop - lim) * 0.45)
            for r in range(rows):
                s = lengths[c] * r / (rows - 1)
                if s < run:
                    t = s / run
                    q = neck[c] + (full[c] - neck[c]) * math.sin(t * math.pi / 2)
                    z = ztop - (ztop - lim) * 0.45 * (1 - math.cos(t * math.pi / 2)) * 1.0
                else:
                    q = full[c] + flare * (s - run) / max(1e-6, max(lengths) - run)
                    z = ztop - (ztop - lim) * 0.45 - (s - run)
                if r == rows - 1:
                    z += wav(ang[c])
                q += lay[c]
                v[r, c] = (q * math.sin(ang[c]), self.axis_y - q * math.cos(ang[c]), z)
        f = [(r * cols + c, r * cols + c + 1, (r + 1) * cols + c + 1, (r + 1) * cols + c) for r in range(rows - 1) for c in range(cols - 1)]
        o = obj(g["name"], v.reshape(-1, 3), f[:])
        init = np.stack([np.repeat(np.arange(rows), cols) / rows, np.tile(ang, rows), np.zeros(rows * cols)], 1)
        pin = o.vertex_groups.new(name="pin")
        for i in range(rows * cols):
            r, c = divmod(i, cols)
            edge = min(c, cols - 1 - c)
            if r == 0 and g.get("pin_neck", True):
                pin.add([i], 0.5, "REPLACE")
            if edge < 5 and abs(r - int(rows * g.get("clasp", 0.12))) < 3:
                pin.add([i], 1.0, "REPLACE")
        simulate(o, g.get("frames", 50), g.get("shrink", 0.0), g.get("bend", 10), pin="pin", mass=0.4, dist=0.005)
        r = baked(o)
        W = self.surfaces_weights(r, 2, o, g.get("over"))
        W = self.off_the_hands(W, r)
        if hem.min() < P.z(0.80):
            W = self.skirt(W, r, self.belt_z, float(hem.min()))
        W = self.loose(W, o, 15)
        self.finish(g["name"], o, W, init)

    def off_the_hands(self, W, r):
        """A shawl or cloak lies on the upper arms at most: forearms and hands move freely below it, and lower down it hangs from the trunk."""
        P, ix, W = self.P, {n: i for i, n in enumerate(self.P.names)}, W.copy()
        arm = np.zeros(len(P.v))
        for s in "lr":
            low = [i for n, i in ix.items() if n.endswith("_" + s) and n.split("_")[0] in ("lowerarm", "hand") + FINGERS]
            W[:, ix["upperarm_" + s]] += W[:, low].sum(1)
            W[:, low] = 0
            arm += P.w[:, low].sum(1) + P.w[:, ix["upperarm_" + s]]
        T = nearest_weights(r, P.v, [q for q in P.f if all(arm[i] < 0.4 for i in q)], P.w)
        up = [ix["upperarm_l"], ix["upperarm_r"]]
        T[:, up] = 0
        T /= T.sum(1, keepdims=True)
        give = W[:, up] * ss(P.z(1.24), P.z(0.98), r[:, 2])[:, None]
        W[:, up] -= give
        return W + T * give.sum(1, keepdims=True)

    def eyes(self) -> list:
        groups = json.load(open(MH / "mesh_metadata/basemesh_vertex_groups.json"))
        q = [np.concatenate([self.P.v[a:b + 1] for a, b in groups[f"helper-{s}-eye"]]) for s in "lr"]
        return [(p.min(0) + p.max(0)) / 2 for p in q]

    def kerchief(self, g) -> None:
        P, u, hs = self.P, self.u, self.headsize
        L = self.marks
        hv = P.v[P.used]
        hv = hv[(hv[:, 2] > L["chin"][2]) & (abs(hv[:, 0]) < 0.14 * hs)]
        cy = (hv[:, 1].min() + 0.035 * hs + hv[:, 1].max()) / 2
        ry, rx = (hv[:, 1].max() - hv[:, 1].min() - 0.035 * hs) / 2, float(np.quantile(abs(hv[:, 0]), 0.985))
        e = g.get("ease", 0.012) * u
        t = np.linspace(0, 2 * np.pi, 96, endpoint=False)
        zt, zc = P.top, L["chin"][2]
        wide = P.head["upperarm_l"][0] / P.library["upperarm_l"][0]
        hem = P.z(g["hem"])
        cy -= g.get("forward", 0.0) * u                   # the edge of a hood stands out before the brow
        rings = []
        for k in range(9):                                # the crown
            q = math.sin((k + 0.6) / 9 * math.pi / 2)
            rings.append((rx * q + e, ry * q + e, cy, zt + e * 0.8 - (zt - L["brow"][2]) * (1 - math.cos((k + 0.6) / 9 * math.pi / 2))))
        rings.append((rx + e * 1.3, ry + e * 1.3, cy, L["mouth"][2] + 0.03))
        nw = g.get("neck_wide", 0.86)
        rings.append((rx * nw + e * 1.4, ry * nw + e * 1.4, cy + 0.01, zc - 0.02 * hs))
        rings.append((rx * nw + e * 2.2, ry * nw + e * 2.2, cy + 0.01, P.z(1.55)))
        rings.append((0.19 * wide + e, 0.14 * wide + e, 0.03, P.z(1.525)))
        rings.append((0.27 * wide + e, 0.19 * wide + e, 0.035, P.z(1.48)))
        rings.append((0.31 * wide + e, 0.22 * wide + e, 0.035, P.z(1.38)))
        rings.append((0.33 * wide + e, 0.24 * wide + e, 0.035, min(hem, P.z(1.38)) - 0.05))
        if g.get("taper"):                                # a long veil: over the arms like a shawl, close at the back, where it ends in a point
            low = P.z(g["hem_back"]) - 0.05
            del rings[-3:]
            rings += [(a * wide + e, b * wide + e, 0.015, P.z(z)) for a, b, z in ((0.28, 0.18, 1.48), (0.34, 0.195, 1.38), (0.41, 0.20, 1.27), (0.46, 0.205, 1.14))]
            rings += [(0.46 * wide + e, 0.205 * wide + e, 0.015, q) for q in np.linspace(P.z(1.14), low, 6)[1:]]
        R = [np.stack([a * np.cos(t), y + b * np.sin(t), np.full(96, z)], 1) for a, b, y, z in rings]
        if g.get("eyes") or g.get("scarf"):               # cut close: from the crown to the chin it follows the head, nose and brow too
            zs = np.linspace(zt - 0.006 * hs, zc + 0.012 * hs, 26)
            close = [self.ring(z, e, 96, half=0.011 * hs) for z in zs]
            cap = close[0].copy()
            cap[:, :2] = cap[:, :2].mean(0) + (cap[:, :2] - cap[:, :2].mean(0)) * 0.55
            cap[:, 2] = zt + e
            R = [cap, *close, *R[10:]]
        o = join_remesh([obj("g", *tube(R))], g["name"], g.get("voxel", 0.0095), 5)
        fw, chin, brow = g.get("face", (0.07, 0.0, 0.0))
        fw, chin = fw * hs, zc + chin * hs
        brow = L["brow"][2] + brow * hs
        wav = waves(self.rng, tuple(np.array((0.010, 0.006)) * u), (5, 13))
        if g.get("ragged"):                               # an old shroud: torn all along its edge, and in holes
            wav = waves(self.rng, tuple(np.array(g["ragged"]) * u), (5, 13, 29))
        holes, torn = g.get("holes", []), waves(np.random.default_rng(self.rec.get("seed", 3) + 9), (0.26, 0.20, 0.17), (2, 5, 11))
        hb = P.z(g.get("hem_back", g["hem"]))
        eyes = self.eyes() if g.get("eyes") else []
        fray = waves(self.rng, tuple(np.array((0.004, 0.003)) * u), (4, 9))

        def rim(p):
            """The upper edge of a scarf."""
            k = 0.5 + 0.5 * (p[1] - cy) / max(1e-6, math.hypot(p[0], p[1] - cy))
            return L["mouth"][2] + (g["scarf"][0] + g["scarf"][1] * k) * hs + fray(math.atan2(p[1], p[0]))

        def away(p):
            k = 0.5 - 0.5 * (p.y - cy) / max(1e-6, math.hypot(p.x, p.y - cy))
            k = k ** g.get("taper", 1.0)
            for hx, hz, side, hw, hh in holes:
                a, b = (p.x - hx * wide) / (hw * u), (p.z - P.z(hz)) / (hh * u)
                if (p.y - cy) * side > 0 and math.hypot(a, b) < 1 + torn(math.atan2(b, a) + 7 * hx):
                    return True
            if p.z < hem * k + hb * (1 - k) + wav(math.atan2(p.y, p.x)):
                return True
            if g.get("scarf"):
                return p.z > rim(p)
            if g.get("eyes"):
                if p.y > cy - 0.02 * hs:
                    return False
                w, h = g["eyes"]
                wide_, top_ = g.get("lip", (0.0, 0.0))
                lip = L["nose"][2] + top_ * hs
                return any(((p.x - e_[0]) / w) ** 2 + ((p.z - e_[2]) / h) ** 2 < 1 for e_ in eyes) or \
                    p.z < lip and abs(p.x) < wide_ * hs * math.sqrt(min(1.0, (lip - p.z) / (0.02 * hs)))
            if p.y < cy - 0.02 * hs:
                m, h = (brow + chin) / 2, (brow - chin) / 2
                if g.get("open"):                          # tied at the back or falling free: open below the chin too
                    return p.z < brow and abs(p.x) < fw * math.sqrt(max(0.0, 1 - max(0.0, (p.z - m) / h) ** 2))
                return ((p.x / fw) ** 2 + ((p.z - m) / h) ** 2) < 1
            return False
        cut(o, away)
        if g.get("peak"):                                  # sewn to a corner at the back of the head, which hangs
            q = co(o)
            far = np.linalg.norm(q - [0, cy + ry * 0.75, zt - 0.045 * hs], axis=1)
            lift = np.exp(-(far / (0.075 * hs)) ** 2)[:, None] * [0, 0.85, 0.35] * g["peak"] * u
            a = np.arctan2(q[:, 0], cy - q[:, 1])
            wave = 0.006 * u * np.sin(9 * a + 2.2 * np.sin(2 * a) + q[:, 2] * 22) * ss(brow + 0.03 * hs, zc, q[:, 2]) * ss(0.5, 1.1, abs(a))
            setco(o, q + lift + np.stack([np.sin(a), -np.cos(a), 0 * a], 1) * wave[:, None])
        if g.get("scarf"):                                 # wound round twice or thrice: each turn is a soft roll
            q = co(o)
            a = np.arctan2(q[:, 0], cy - q[:, 1])
            turn = np.sin(2 * np.pi * (q[:, 2] / (0.030 * u) + 0.55 * np.sin(a + 0.7) + 0.25 * np.sin(3 * a)))
            out = np.stack([np.sin(a), -np.cos(a), 0 * a], 1)
            setco(o, q + out * ((0.5 + 0.5 * turn) * 0.011 * u * ss(P.z(1.50), P.z(1.54), q[:, 2]))[:, None])
        init = co(o)
        pin = o.vertex_groups.new(name="pin")
        for i, p in enumerate(init):
            if g.get("scarf"):
                if p[2] > rim(p) - 0.014 * hs:
                    pin.add([i], 0.9, "REPLACE")
            elif g.get("eyes") and p[1] < cy and p[2] > L["nose"][2]:
                pin.add([i], 0.7, "REPLACE")
            elif g.get("peak"):                            # a hood sits loose: held at the edge before the brow, it falls into folds
                if p[2] > brow - 0.05 * hs and p[1] < cy - 0.35 * ry:
                    pin.add([i], 0.8, "REPLACE")
                elif p[2] > zt - 0.03 * hs:
                    pin.add([i], 0.25, "REPLACE")
            elif p[2] > brow - 0.035 * hs:
                pin.add([i], 0.85 if p[1] < cy else 0.4, "REPLACE")
        simulate(o, g.get("frames", 55), g.get("shrink", 0.03), g.get("bend", 6), pin="pin", mass=0.3, dist=0.0035)
        r = baked(o)
        if g.get("taper") and self.rec.get("belt"):        # the belt is laid on later: room for it below the veil
            k = (np.exp(-((r[:, 2] - self.belt_z) / (0.045 * u)) ** 2) * ss(cy, cy + 0.05, r[:, 1]))[:, None]
            r = r + k * np.array([0, 0.02 * u, 0])
            o.modifiers.clear()
            setco(o, r)
        W = self.surfaces_weights(r, 2, o)
        if g.get("taper"):
            W = self.off_the_hands(W, r)
            if hb < P.z(0.80):
                W = self.skirt(W, r, self.belt_z, hb)
        ix = {n: i for i, n in enumerate(P.names)}
        up = ss(zc - 0.055 * hs, zc + 0.03 * hs, r[:, 2])
        low = W.copy()
        low[:, ix["spine_03"]] += 0.7 * low[:, ix["Head"]]
        low[:, ix["neck_01"]] += 0.3 * low[:, ix["Head"]]
        low[:, ix["Head"]] = 0
        head = np.zeros_like(W)
        head[:, ix["Head"]] = 1
        W = lap(low * (1 - up)[:, None] + head * up[:, None], edges(o), 8, lock=r[:, 2] > zc + 0.05 * hs)
        self.finish(g["name"], o, W, init)

    def run(self, keep=()) -> None:
        P = self.P
        old = dict(np.load(WORK / self.rec["id"] / "cloth.npz")) if keep else {}
        C = canon()
        used = P.used
        near = lambda q: used[np.argmin(np.linalg.norm(C[used] - q, axis=1))]
        self.marks = {n: P.v[near(np.array(q))] for n, q in MARKS.items()}
        self.headsize = (P.top - self.marks["chin"][2]) / (C[used][:, 2].max() - C[near(np.array(MARKS["chin"]))][2])
        relax(P, 30)
        collider(self.body)
        first = [g for g in self.rec["garments"] if g["kind"] == "dress"]
        for g in first[:1]:
            bpy.context.scene.frame_set(1)
            if g["name"] in keep:
                self.adopt(old, g["name"])
            else:
                self.dress(g)
        # everything else goes over the body as it hangs now
        bpy.context.scene.frame_set(FRAMES)
        self.mats = np.array([np.array(P.arm.pose.bones[n].matrix @ P.arm.data.bones[n].matrix_local.inverted()) for n in P.names])
        self.posed = baked(self.body)
        bpy.data.objects.remove(self.body)
        s = obj("body_worn", self.posed, P.f)
        collider(s, 0.004)
        self.over = np.concatenate([self.posed[used], self.over[len(self.trunk):]])
        self.trunk = self.posed[used][np.isin(used, used[P.w[used][:, [i for i, n in enumerate(P.names) if n.split("_")[0] in ("upperarm", "lowerarm", "hand") + FINGERS]].sum(1) < 0.4])]
        rest = P.v
        P.v = self.posed                                   # nearest weights are looked up on the posed body from here on
        for g in self.rec["garments"]:
            if g not in first[:1]:
                bpy.context.scene.frame_set(1)
                if g["name"] in keep:
                    self.adopt(old, g["name"])
                else:
                    getattr(self, g["kind"])(g)
        P.v = rest
        d = WORK / self.rec["id"]
        d.mkdir(parents=True, exist_ok=True)
        pack = {f"{n}.{k}": x for n, g in self.out.items() for k, x in g.items()}
        np.savez(d / "cloth.npz", order=list(self.out), mats=self.mats, posed=self.posed, belt=self.belt_z, hem=self.hem_z,
                 straps=np.array(self.apron_top) if getattr(self, "apron_top", None) else np.zeros((0, 3)), headsize=self.headsize,
                 marks=json.dumps({k: list(map(float, x)) for k, x in self.marks.items()}), **pack)


# points of a face in the first villager's coordinates
MARKS = {"nose": (0.003, -0.128, 1.623), "mouth": (0.0, -0.105, 1.5985), "chin": (0.0, -0.092, 1.560), "brow": (0.0, -0.105, 1.700), "back": (0.0, 0.11, 1.68),
         "ear": (0.083, 0.02, 1.655), "temple": (0.07, -0.03, 1.70), "crown": (0.0, 0.0, 1.79)}

if __name__ == "__main__":
    canon()                                                # (the first time it is built, in a scene of its own, which would take this person's away)
    T = Tailor(recipe(sys.argv[1]))
    T.run(next((a[5:].split(",") for a in sys.argv if a.startswith("keep=")), ()))
    if "look" in sys.argv:
        import look
        tone = {"dress": (.24, .21, .17), "apron": (.33, .30, .25), "hood": (.14, .12, .10), "wrap": (.15, .13, .12), "kerchief": (.38, .35, .3)}
        for o in T.worn + [bpy.data.objects["body_worn"]] * T.rec.get("caps", True):      # (of a child only the clothes are shown)
            m = bpy.data.materials.new("m")
            m.use_nodes = True
            kind = next((g["kind"] for g in T.rec["garments"] if g["name"] + "_worn" == o.name), "")
            m.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (*tone.get(kind, (.5, .38, .3)), 1)
            m.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.9
            o.data.materials.append(m)
            o.hide_render = False
            q = o.modifiers.new("ss", "SUBSURF")
            q.levels = q.render_levels = 1
        look.body(str(WORK / T.rec["id"] / "cloth"), T.P.top)
