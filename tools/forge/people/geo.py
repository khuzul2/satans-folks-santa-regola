"""Step 2: every worn and bare part as a light and a fine mesh in the T-pose, with bone weights. Writes <work>/geo.blend.

Each object has `part` (its name), `mat` (what it is painted as: skin, wool, linen, leather, rope, metal, straw), `hi` (1 = only baked from)
and, per vertex, `own0..2`: on the body the coordinates of the first villager's face and hands (base.canon), on cloth the place on the garment
before it fell into folds. Painting is written in those.
"""
import contextlib
import sys

from base import *

import bmesh
from scipy.spatial import cKDTree

import mantle
from cloth import tube, waves

TRIS = {"dress": 17000, "apron": 3500, "hood": 7000, "wrap": 7000, "kerchief": 6500}      # of the detailed body


class Maker:
    def __init__(self, rec: dict) -> None:
        self.rec = rec
        self.d = WORK / rec["id"]
        C = self.C = np.load(self.d / "cloth.npz")
        self.P = P = Person(rec)
        self.u = 1.0 / P.stature
        self.hs = float(C["headsize"])
        self.marks = {k: np.array(v) for k, v in json.loads(str(C["marks"])).items()}
        self.mats = C["mats"]
        self.kind = {g["name"]: "wrap" if g.get("taper") else g["kind"] for g in rec["garments"]}      # a long veil hangs like a cloak
        self.veils = {g["name"] for g in rec["garments"] if g["kind"] == "kerchief"}
        self.ix = {n: i for i, n in enumerate(P.names)}
        self.rng = np.random.default_rng(rec.get("seed", 3) + 4)
        self.lo, self.hi, self.tint = {}, {}, {}
        self.sheets = []                             # the same as points and faces
        self.plates = []                             # inner faces of the armour with the bone of each (gear.py)
        dress = next(g for g in rec["garments"] if g["kind"] == "dress")
        self.hem, self.belt = float(C["hem"]), float(C["belt"])
        self.bare = "skirt" in dress                       # nothing worn above the belt
        self.sleeve = P.x(dress.get("sleeve_end", 0.7))
        self.neck = self.belt if self.bare else P.z(dress.get("neck", 1.535)) - dress.get("neck_front", 0.0) * self.u

    # ---- helpers
    def unpose(self, v, M):
        T = np.einsum("vb,bij->vij", M, self.mats)
        return np.einsum("vij,vj->vi", np.linalg.inv(T), np.c_[v, np.ones(len(v))])[:, :3]

    def posed(self, v, M):
        """As it hung while it was sewn, arms down: the other way round from unpose()."""
        return np.einsum("vb,bij,vj->vi", M, self.mats, np.c_[v, np.ones(len(v))])[:, :3]

    def own(self, o, a) -> None:
        for k in range(3):
            q = o.data.attributes.get("own%d" % k) or o.data.attributes.new("own%d" % k, "FLOAT", "POINT")
            q.data.foreach_set("value", a[:, k].astype(np.float32))

    def decimate(self, o, ratio, group=None) -> None:
        m = o.modifiers.new("d", "DECIMATE")
        m.use_collapse_triangulate = True
        m.ratio = min(1.0, ratio)
        if group:
            m.vertex_group, m.vertex_group_factor = group, 1
        bpy.context.view_layer.objects.active = o
        bpy.ops.object.modifier_apply(modifier="d")

    @staticmethod
    def unfold(o) -> None:
        """Triangles that the reduction turned over (a dark notch in smooth cloth) are pulled flat between their neighbours."""
        for _ in range(8):
            n = np.empty(len(o.data.polygons) * 3)
            o.data.polygons.foreach_get("normal", n)
            n = n.reshape(-1, 3)
            v, e = co(o), edges(o)
            at = np.zeros_like(v)
            for p in o.data.polygons:
                for i in p.vertices:
                    at[i] += n[p.index] * p.area
            bad = np.zeros(len(v), bool)
            for p in o.data.polygons:
                around = sum(at[i] for i in p.vertices) - 3 * n[p.index] * p.area
                if n[p.index] @ around < 0.25 * np.linalg.norm(around):
                    bad[list(p.vertices)] = True
            if not bad.any():
                return
            setco(o, np.where(bad[:, None], lap(v, e, 1, 0.8), v))
            o.data.update()

    def copy(self, o, name):
        q = o.copy()
        q.data = o.data.copy()
        q.name = name
        bpy.context.collection.objects.link(q)
        return q

    def boundary(self, o):
        bm = bmesh.new()
        bm.from_mesh(o.data)
        r = [(e.verts[0].index, e.verts[1].index) for e in bm.edges if e.is_boundary]
        bm.free()
        return np.array(r)

    def put(self, name, lo, hi, mat, tint=(0, 0)) -> None:
        for o, h in ((lo, 0), (hi, 1)):
            o["part"], o["hi"], o["mat"] = name, h, mat
            if o.data.attributes.get("own0") is None:
                self.own(o, co(o))
        lo["tint_a"], lo["tint_b"] = tint
        lo.name, hi.name = name, name + "_hi"
        self.lo[name], self.hi[name] = lo, hi

    def bind(self, o, smooth=2, under=None) -> None:
        """Weights of the body, or of the finished garment `under` (or of several)."""
        if under:
            M = nearest_weights(co(o), *self.layers([under] if isinstance(under, str) else under, True))
        else:
            M = nearest_weights(co(o), self.bv, self.bf, self.bw)
        weights(o, self.P.names, top4(lap(M, edges(o), smooth)))

    # ---- parts
    def garment(self, g) -> None:
        C, n = self.C, g["name"]
        v, f, M, init = C[n + ".v"], faces(C[n + ".f"]), C[n + ".w"], C[n + ".i"]
        o = obj(n, v, f)
        e, b = edges(o), self.boundary(o)
        v = lap(v, b, {"dress": 10, "hood": 10, "kerchief": 24}.get(g["kind"], 3))      # the hem loses its voxel steps
        v = lap(v, e, g.get("smooth", {"dress": 1, "hood": 3, "kerchief": 2}.get(g["kind"], 1)))
        v = lap(v, b, {"dress": 10, "hood": 10, "kerchief": 24}.get(g["kind"], 3))      # last, or the rows behind it bring them back
        if g.get("neckline"):                              # a small crease below the chin would show the skin, or a black slit
            ring = np.unique(b)
            ring = ring[(abs(v[ring, 0]) < self.P.x(0.12)) & (v[ring, 2] > self.P.z(1.40))]
            near = ss(0.075 * self.u, 0.03 * self.u, cKDTree(v[ring]).query(v)[0])[:, None]
            edge = lap(v, b, 12)
            v = np.where(np.isin(np.arange(len(v)), ring)[:, None], edge, v)
            v = v + (lap(v, e, g["neckline"], lock=np.isin(np.arange(len(v)), ring)) - v) * near
        if g.get("crown"):                                 # a cap that wrinkles into itself on the skull is drawn smooth above the brow
            flat = lap(v, e, g["crown"])                   # twice, so that the skull keeps its size
            v = v + (2 * flat - lap(flat, e, g["crown"]) - v) * ss(self.P.z(1.735), self.P.z(1.765), v[:, 2])[:, None]
        if g.get("taper"):                                 # between arm and back a long veil is pinched into a small deep fold, which tears open once reduced
            a = M[:, [self.ix["upperarm_l"], self.ix["upperarm_r"]]].sum(1)
            pinch = lap(((a > 0.02) & (a < 0.6)).astype(float)[:, None], e, 8)
            v = v + (lap(v, e, 24, lock=np.isin(np.arange(len(v)), np.unique(b))) - v) * np.clip(pinch * 1.6, 0, 1)
        elif g["kind"] == "kerchief":
            M = self.off_the_arms(v, M)
        M = top4(lap(M, e, 14 if g.get("taper") else 10 if g["kind"] in ("dress", "hood") else 4))
        if g["kind"] == "hood":
            M = self.roll_as_one(v, M)
        if g.get("fall"):
            v = self.fall(v, M, e, g["fall"])
        hangs = self.kind[n] == "wrap"                        # reduced in the T-pose, triangles would span the folds that a cloak has below the arms
        if g.get("hides"):
            lo = mantle.skins(self, g, o, v, M, init)
        else:
            setco(o, self.unpose(v, M))
            self.own(o, init)
            if g.get("quilt"):
                self.quilt(o, init, g["quilt"])
            lo = self.copy(o, n)
            weights(lo, self.P.names, M)
            m = o.modifiers.new("s", "SUBSURF")
            m.levels = m.render_levels = 1
            if hangs:
                setco(lo, v)
        self.decimate(lo, g.get("tris", TRIS[g["kind"]]) / sum(len(q) - 2 for q in f))
        self.unfold(lo)
        if hangs:
            setco(lo, self.unpose(co(lo), top4(read_weights(lo, self.P.names))))
        self.put(n, lo, o, g.get("mat", "wool"), g.get("tint", (0, 0)))

    def roll_as_one(self, v, M):
        """The collar of a shoulder cape is rolled outwards. Its layers lie on each other but far apart along the cloth, so they followed the spine
        with other weights and corners of the inner one came out as small slits when he stoops. Around the neck, weights go by place alone."""
        k = ss(self.P.z(1.40), self.P.z(1.44), v[:, 2])
        at, t = np.nonzero(k)[0], cKDTree(v)
        M = M.copy()
        near = [M[q].mean(0) for q in t.query_ball_point(v[at], 0.045 * self.u)]
        M[at] += (np.array(near) - M[at]) * k[at, None]
        return top4(M)

    def fall(self, v, M, e, much):
        """Wide cloth hangs straight down from the chest. In the stooped stance of the clips the front below it tips back towards the belly,
        and the cloth would cling there: `much`, [[height, how far], ...], fills that hollow from in front."""
        P, z = self.P, np.array(much)[::-1]
        trunk = M[:, [self.ix[b] for b in ("pelvis", "spine_01", "spine_02", "spine_03")]].sum(1)
        mid = (v[trunk > 0.9, 1].min() + v[trunk > 0.9, 1].max()) / 2
        far = np.interp(v[:, 2], [P.z(q) for q in z[:, 0]], z[:, 1] * self.u)
        front = ss(P.x(0.17), P.x(0.09), abs(v[:, 0])) * ss(mid, mid - 0.09 * self.u, v[:, 1]) * ss(0.5, 0.95, trunk)
        v = v - lap((far * front)[:, None], e, 12) * [0, 1, 0]
        top = P.z(z[-1, 0])                                 # creases across the chest would model a grown body: it is ironed flat
        iron = front * ss(P.z(z[0, 0]), P.z(z[0, 0]) + 0.05 * self.u, v[:, 2]) * ss(top + 0.09 * self.u, top + 0.02 * self.u, v[:, 2])
        return v + (lap(v, e, 260) - v) * lap(iron[:, None], e, 12) * [0, 0.9, 0]

    def off_the_arms(self, v, M):
        """A cloth that lies loose on the shoulders is lifted a little by a raised arm, and its corner on the back not at all."""
        P, ix = self.P, self.ix
        wide = P.head["upperarm_l"][0] / P.library["upperarm_l"][0]
        keep = 0.6 * ss(0.08, 0.17, abs(v[:, 0]) / wide)
        keep *= 1 - 0.7 * ss(P.z(1.47), P.z(1.42), v[:, 2]) * ss(0.02, 0.06, v[:, 1])
        M = M.copy()
        for s in "lr":
            a = M[:, ix["upperarm_" + s]] * (1 - keep)
            M[:, ix["upperarm_" + s]] -= a
            M[:, ix["clavicle_" + s]] += 0.4 * a
            M[:, ix["spine_03"]] += 0.6 * a
        return M

    def quilt(self, o, init, step) -> None:
        """Padded channels down the coat and the sleeves."""
        P, u = self.P, self.u
        ay, az = P.head["upperarm_l"][1], P.head["upperarm_l"][2] - 0.011
        arm = (abs(init[:, 0]) > P.x(0.205)) & (init[:, 2] > P.z(1.2))
        a = np.where(arm, np.arctan2(init[:, 2] - az, init[:, 1] - ay) * 0.10, np.arctan2(init[:, 0], -init[:, 1]) * 0.20)
        t = a / (step * u)
        d = abs(t - np.floor(t) - 0.5) * 2              # 1 on the seam
        h = (0.0065 * np.sqrt(np.clip(1 - d ** 2.2, 0, 1)) - 0.0045) * u
        setco(o, co(o) + normals(o) * h[:, None])

    def body(self) -> None:
        P, u = self.P, self.u
        used, W = P.used, P.w[P.used]
        mp = -np.ones(len(P.v), int)
        mp[used] = np.arange(len(used))
        self.bf = bf = [[int(mp[i]) for i in q] for q in P.f]
        v = P.v[used]
        hi = obj("body_hi", v, bf)
        self.own(hi, canon()[used])
        uv = hi.data.uv_layers.new(name="uv")
        uv.data.foreach_set("uv", P.vt[np.concatenate([np.array(t) for t in P.ft])].ravel())
        self.bw = bw = top4(W)
        m = hi.modifiers.new("s", "SUBSURF")
        m.levels = 1
        limit = baked(hi)[:len(v)]
        hi.modifiers.clear()
        lo = self.copy(hi, "body")
        setco(lo, limit)
        nrm = normals(lo)
        knee = self.hem + 0.10
        own = canon()[used]
        trunk = (v[:, 2] > min(knee, 0.62)) & ((v[:, 2] < self.neck - 0.045 * u) | (abs(own[:, 0]) > 0.125)) & (abs(v[:, 0]) < self.sleeve - 0.075)
        trunk &= v[:, 2] > self.hem + 0.09
        dress = next(q for q in self.rec["garments"] if q["kind"] == "dress")
        shoulder = P.opening(dress, v, 0.03, 0.04) if dress.get("one_shoulder") else np.zeros(len(v), bool)
        trunk &= ~shoulder
        if self.bare:
            trunk &= (v[:, 2] < self.belt - 0.02 * u) & (abs(v[:, 0]) < 0.4)
        barefoot = self.rec.get("legs", {}).get("bare")
        foot = v[:, 2] <= 0.09
        hose = ~trunk & ~foot & (v[:, 2] < P.z(0.9)) & (abs(v[:, 0]) < 0.4)
        d = np.zeros(len(v))
        d[trunk], d[hose], d[foot] = -0.008 * u, 0.0 if barefoot else 0.004 * u, 0.0 if barefoot else -0.006
        # slimmer where cloth and body part ways in motion: shoulders, arms, and legs in a long skirt
        if not self.bare:
            d[trunk & (abs(own[:, 0]) > 0.11) & (own[:, 2] > 1.33)] = -0.022 * u
        if self.hem < P.z(0.45):
            leg = (abs(own[:, 0]) < 0.4) & (own[:, 2] < 0.86) & (v[:, 2] > self.hem + 0.10 * u)
            d[leg] = -np.interp(own[leg, 2], [0.12, 0.35, 0.5, 0.75, 0.86], [0.008, 0.020, 0.028, 0.036, 0.020]) * u
        d = lap(d[:, None], edges(lo), 4)[:, 0]
        setco(lo, limit + nrm * d[:, None])
        setco(hi, v + nrm * d[:, None])
        self.bv = co(hi)
        m = hi.modifiers.new("s", "SUBSURF")
        m.levels = m.render_levels = 2
        weights(lo, P.names, bw)
        for tag, ratio in (("trunk", 0.10), ("hose", 0.8 if barefoot else 0.35), ("hand", 0.55)):
            q = lo.vertex_groups.new(name="_d")
            vv = co(lo)
            if tag == "trunk":
                pick = (vv[:, 2] > self.hem + 0.10) & ((vv[:, 2] < self.neck - 0.06 * u) | (abs(vv[:, 0]) > P.x(0.14))) & (abs(vv[:, 0]) < self.sleeve - 0.09)
                if self.bare:
                    pick &= vv[:, 2] < self.belt - 0.04 * u
                if dress.get("one_shoulder"):
                    pick &= ~P.opening(dress, vv, 0.04, 0.05)
            elif tag == "hose":
                pick = (vv[:, 2] < self.hem + 0.08) & (abs(vv[:, 0]) < 0.4)
            else:
                pick = abs(vv[:, 0]) > self.sleeve - 0.07
            idx = np.nonzero(pick)[0].tolist()
            if not idx:
                lo.vertex_groups.remove(q)
                continue
            q.add(idx, 1.0, "REPLACE")
            inn = set(idx)
            tris = [(len(p.vertices) - 2, all(i in inn for i in p.vertices)) for p in lo.data.polygons]
            n0, part = sum(t for t, _ in tris), sum(t for t, a in tris if a)
            self.decimate(lo, 1 - part * (1 - ratio) / n0, "_d")
            lo.vertex_groups.remove(lo.vertex_groups["_d"])
        self.put("body", lo, hi, "skin")
        self.fine = baked(hi)
        if not self.rec.get("caps", True):                 # never cut (children): there is no body under the clothes at all
            for o in (lo, hi):
                self.bare(o)

    def bare(self, o) -> None:
        """Takes away every face of the body that the clothes cover; head, neck, hands and the hose below the hem stay."""
        u = self.u
        bm = bmesh.new()
        bm.from_mesh(o.data)
        own = bm.verts.layers.float.get("own0")

        def covered(v) -> bool:
            x, z = abs(v.co.x), v.co.z
            return z > self.hem + 0.13 * u and x < self.sleeve - 0.07 and (z < self.neck - 0.05 * u or abs(v[own]) > 0.125)
        bmesh.ops.delete(bm, geom=[f for f in bm.faces if all(covered(v) for v in f.verts)], context="FACES")
        bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
        bm.to_mesh(o.data)
        bm.free()

    def lathe(self, side, z0, z1, nz, na, f):
        s = 1 if side == "l" else -1
        pts = self.fine[(self.fine[:, 0] * s > 0) & (abs(self.fine[:, 0]) < 0.4)]
        vv = []
        for a in range(nz):
            z = z0 + (z1 - z0) * a / (nz - 1)
            p = pts[abs(pts[:, 2] - z) < 0.022]
            c = np.array([p[:, 0].mean(), (p[:, 1].min() + p[:, 1].max()) / 2])
            an, r = np.arctan2(p[:, 1] - c[1], p[:, 0] - c[0]), np.hypot(*(p[:, :2] - c).T)
            th = np.linspace(0, 2 * np.pi, na, endpoint=False)
            R = np.array([np.average(r, weights=np.exp(-(np.angle(np.exp(1j * (an - t))) / 0.22) ** 2) + 1e-9) for t in th]) + f(z, th)
            vv.append(np.stack([c[0] + R * np.cos(th), c[1] + R * np.sin(th), np.full(na, z)], 1))
        return np.concatenate(vv), [(a * na + i, a * na + (i + 1) % na, (a + 1) * na + (i + 1) % na, (a + 1) * na + i) for a in range(nz - 1) for i in range(na)]

    def legs(self) -> None:
        rec, u = self.rec.get("legs", {}), self.u
        if rec.get("bare"):
            return
        ck = canon()[self.P.used]
        for side in "lr":
            s = 1 if side == "l" else -1
            if rec.get("wraps"):
                ph = 0 if s > 0 else 2.1

                def f(z, th):
                    q = z / (0.048 * u) + s * (th + ph) / (2 * np.pi) + 0.10 * np.sin(2 * th + ph) + 0.05 * np.sin(z * 60 + 3 * th)
                    fr, k = q - np.floor(q), np.floor(q)
                    return (0.0065 + 0.0055 * (1 - fr) ** 0.7 + 0.0025 * np.sin(k * 2.4) + 0.0012 * np.sin(9 * th + k * 5) * fr) * u
                lo, hi = (obj("w", *self.lathe(side, 0.075, 0.445, a, b, f)) for a, b in ((40, 26), (260, 160)))
                self.bind(lo)
                self.put("wrap_" + side, lo, hi, "wool")
            v = self.P.v[self.P.used]
            keep = [q for q in self.bf if all(ck[i, 2] < 0.125 and v[i, 0] * s > 0 for i in q)]
            k = sorted({i for q in keep for i in q})
            r = {a: b for b, a in enumerate(k)}
            o0 = obj("tmp", v, self.bf)
            n0 = normals(o0)
            bpy.data.objects.remove(o0)
            o = obj("shoe", (v + n0 * 0.0095 * u)[k], [[r[i] for i in q] for q in keep])
            bm = bmesh.new()
            bm.from_mesh(o.data)
            bmesh.ops.holes_fill(bm, edges=[e for e in bm.edges if e.is_boundary])
            bm.to_mesh(o.data)
            bm.free()
            bpy.ops.object.select_all(action="DESELECT")
            o.select_set(True)
            bpy.context.view_layer.objects.active = o
            o.data.remesh_voxel_size = 0.0065 * u
            bpy.ops.object.voxel_remesh()
            p = lap(co(o), edges(o), 14)
            low = p[:, 2].min()
            p[:, 2] = np.where(p[:, 2] < low + 0.010, low + 0.002, p[:, 2])
            setco(o, p)
            bm = bmesh.new()
            bm.from_mesh(o.data)
            high = low + min(0.112 * u, 0.85 * (p[:, 2].max() - low))        # a flat old foot is lower than the usual cut
            bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.calc_center_median().z > high], context="FACES")
            bm.to_mesh(o.data)
            bm.free()
            o.data.polygons.foreach_set("use_smooth", [True] * len(o.data.polygons))
            p = lap(co(o), self.boundary(o), 6)
            a = np.clip((p[:, 2] - 0.03) / 0.05, 0, 1) * np.exp(-((p[:, 1] + 0.02) / 0.05) ** 2)
            p[:, 2] += 0.0025 * a * np.sin(p[:, 1] * 330 + p[:, 0] * 60)
            setco(o, p)
            lo = self.copy(o, "shoe_" + side)
            self.decimate(lo, 900 / (2 * len(o.data.polygons)))
            m = o.modifiers.new("s", "SUBSURF")
            m.levels = m.render_levels = 1
            if rec.get("rags"):
                for q in (lo, o):
                    self.rags(q, s)
            self.bind(lo, 1)
            self.put("shoe_" + side, lo, o, "wool" if rec.get("rags") else "leather")

    def rags(self, o, s) -> None:
        """Strips of cloth wound round the foot instead of a shoe: each lies half over the last, from the toes to the ankle and up."""
        if o.modifiers:
            bpy.context.view_layer.objects.active = o
            bpy.ops.object.modifier_apply(modifier=o.modifiers[0].name)
        u, p, n = self.u, co(o), normals(o)
        cx = float(np.median(p[:, 0]))
        ankle = ss(.045 * u, .085 * u, p[:, 2])
        round_ = np.arctan2(p[:, 0] - cx, p[:, 2] - .035 * u) * s
        q = (p[:, 1] / (.034 * u) + .5 * round_ / math.pi) * (1 - ankle) + (p[:, 2] / (.030 * u) + 6.3) * ankle
        q = q + .16 * np.sin(2.3 * round_ + 1.1 * s) + .10 * np.sin(p[:, 1] * 41 + 2 * round_)
        k, f = np.floor(q), q - np.floor(q)
        h = .0028 + .0062 * (1 - f) ** .8 + .0024 * np.sin(k * 2.4 + s) + .0012 * np.sin(6 * round_ + k * 5) * f
        flat = ss(.004, .014, p[:, 2] - p[:, 2].min())                # the sole is trodden flat
        setco(o, p + n * (h * u * (.25 + .75 * flat))[:, None])

    def belts(self) -> None:
        b = self.rec.get("belt")
        if not b:
            return
        u, zb = self.u, self.belt
        over = b.get("over") or next(g["name"] for g in self.rec["garments"] if g["kind"] == "dress")
        T = np.concatenate([co(self.hi[n]) for n in ([over] if isinstance(over, str) else over)])
        T = T[(abs(T[:, 2] - zb) < 0.035) & (abs(T[:, 0]) < 0.32)]
        cy = (T[:, 1].min() + T[:, 1].max()) / 2
        an, rr = np.arctan2(T[:, 1] - cy, T[:, 0]), np.hypot(T[:, 0], T[:, 1] - cy)
        th = np.linspace(0, 2 * np.pi, 240, endpoint=False)
        R0 = np.array([np.quantile(rr[abs(np.angle(np.exp(1j * (an - t)))) < 0.12], b.get("sit", 0.45)) for t in th])
        R0 = np.convolve(np.r_[R0[-6:], R0, R0[:6]], np.ones(13) / 13, "valid")
        at = lambda t: np.interp(np.mod(t, 2 * np.pi), np.r_[th, 2 * np.pi], np.r_[R0, R0[0]])
        self.belt_at, self.belt_cy = at, cy
        if b["kind"] == "rope":
            rr_ = 0.0065 * u

            def band(na, m, turns=70):
                t = np.linspace(0, 2 * np.pi, na, endpoint=False)
                v = []
                for lane in (0, 1):
                    c = np.stack([(at(t) + rr_ * 0.7) * np.cos(t), cy + (at(t) + rr_ * 0.7) * np.sin(t), zb + (lane - 0.5) * 2 * rr_ + 0.006 * np.sin(t + 1 + lane)], 1)
                    out = np.stack([np.cos(t), np.sin(t), 0 * t], 1)
                    for k in range(m):
                        ph = 2 * np.pi * k / m
                        q = rr_ * (1 + (0.16 * np.cos(3 * (ph - turns * t / 3)) if na > 200 else 0))
                        v.append(c + out * (q * np.cos(ph))[:, None] if np.ndim(q) else c + out * q * math.cos(ph))
                        v[-1][:, 2] += q * np.sin(ph)
                f = [(L * m * na + k * na + i, L * m * na + k * na + (i + 1) % na, L * m * na + ((k + 1) % m) * na + (i + 1) % na, L * m * na + ((k + 1) % m) * na + i)
                     for L in (0, 1) for k in range(m) for i in range(na)]
                return np.concatenate(v), f
            lo, hi = obj("belt", *band(36, 5)), obj("belt_hi", *band(720, 14))
        else:
            h = b.get("wide", 0.042) * u / 2
            prof = [(-h, -.004), (-h * .97, .0035), (-h * .7, .0055), (0, .006), (h * .7, .0055), (h * .97, .0035), (h, -.004)]

            def band(na):
                t = np.linspace(0, 2 * np.pi, na, endpoint=False)
                R = at(t)
                q = [np.stack([(R + o * u) * np.cos(t), cy + (R + o * u) * np.sin(t), zb + z + (0.006 * np.sin(t + 1) + 0.004 * np.sin(3 * t)) * u], 1) for z, o in prof]
                return np.concatenate(q), [(a * na + i, a * na + (i + 1) % na, (a + 1) * na + (i + 1) % na, (a + 1) * na + i) for a in range(len(q) - 1) for i in range(na)]
            lo, hi = obj("belt", *band(40)), obj("belt_hi", *band(240))
        self.bind(lo, 6)
        self.put("belt", lo, hi, {"rope": "rope", "cloth": "wool"}.get(b["kind"], "leather"), b.get("tint", (0, 0)))
        if b.get("tail"):
            tl, t0 = b["tail"] * u, -math.pi / 2 + b.get("tail_at", 0.28)
            skin = np.concatenate([co(self.hi[n]) for n in self.hi if self.hi[n]["mat"] in ("wool", "linen")])
            w0 = {"rope": 0.0065, "cloth": 0.02}.get(b["kind"], 0.0135) * u

            def tail(n):
                p = []
                for k in range(n):
                    q = k / (n - 1)
                    z = zb - 0.01 - tl * q
                    near = skin[(abs(skin[:, 2] - z) < 0.02) & (abs(np.angle(np.exp(1j * (np.arctan2(skin[:, 1] - cy, skin[:, 0]) - t0)))) < 0.10)]
                    r = max(at(t0), np.quantile(np.hypot(near[:, 0], near[:, 1] - cy), 0.9) if len(near) else 0) + 0.008 * u
                    c = np.array([r * math.cos(t0) + 0.012 * q, cy + r * math.sin(t0), z])
                    w = w0 * (1 if q < 0.94 else 0.75)
                    d = w * 0.8 if b["kind"] == "rope" else 0.003 * u
                    for dx, dy in ((-w, 0), (-w * .8, -d), (w * .8, -d), (w, 0), (w * .8, d), (-w * .8, d)):
                        p.append(c + np.array([dx, dy, 0]))
                f = [(k * 6 + i, k * 6 + (i + 1) % 6, (k + 1) * 6 + (i + 1) % 6, (k + 1) * 6 + i) for k in range(n - 1) for i in range(6)] + [tuple((n - 1) * 6 + i for i in range(6))]
                return p, f
            lo, hi = obj("tail", *tail(9)), obj("tail_hi", *tail(60))
            self.bind(lo, 2, over if isinstance(over, str) else over[-1])
            self.put("tail", lo, hi, self.lo["belt"]["mat"], b.get("tint", (0, 0)))

    def surface_path(self, pts, n, lift, onto):
        """A path of `n` points through `pts`, laid on the worn meshes `onto`."""
        T = [tree(co(self.lo[k]), [q.vertices[:] for q in self.lo[k].data.polygons]) for k in onto]
        P = np.array(pts, float)
        s = np.r_[0, np.cumsum(np.linalg.norm(np.diff(P, axis=0), axis=1))]
        q = np.stack([np.interp(np.linspace(0, s[-1], n), s, P[:, k]) for k in range(3)], 1)
        N = np.zeros_like(q)
        for _ in range(3):
            for i in range(n):
                best = None
                for t in T:
                    c, nn, _, d = t.find_nearest(Vector(q[i]))
                    side = (Vector(q[i]) - c).dot(nn)
                    if best is None or side < best[0]:
                        best = (side, c, nn)
                q[i] = best[1] + best[2] * lift
                N[i] = best[2]
            q[1:-1] = (q[:-2] + 2 * q[1:-1] + q[2:]) / 4
        return q, N

    def on_arm(self, W) -> np.ndarray:
        return W[:, [i for i, n in enumerate(self.P.names) if n[:8] in ("upperarm", "lowerarm") or n[:5] == "hand_"]].sum(1) > 0.6

    def layers(self, names, trunk=False):
        """Several garments as one surface: points, faces and weights. `trunk`: without the sleeves, which hang close beside it."""
        V, F, W, k = [], [], [], 0
        for n in names:
            V.append(co(self.lo[n]))
            F += [tuple(i + k for i in q.vertices) for q in self.lo[n].data.polygons]
            W.append(read_weights(self.lo[n], self.P.names))
            k += len(V[-1])
        W = np.concatenate(W)
        if trunk:
            arm = self.on_arm(W)
            F = [q for q in F if not arm[list(q)].any()]
        return np.concatenate(V), F, W

    @contextlib.contextmanager
    def arms_down(self, names):
        """The garments as they hang with the arms down: in the T-pose the cloth on the shoulders is a deep fold that would swallow a strap.

        Yields a function that takes a band laid on them back into the T-pose with them."""
        was = {}
        for n in names:
            lo, hi = self.lo[n], self.hi[n]
            W, rest = read_weights(lo, self.P.names), co(lo)
            WH = nearest_weights(co(hi), rest, [q.vertices[:] for q in lo.data.polygons], W)
            setco(lo, self.posed(rest, W))
            setco(hi, self.posed(co(hi), WH))
            was[n] = W, WH

        def back(band, on=None) -> None:
            a, b = self.lo[band], self.hi[band]
            w = nearest_weights(co(b), *self.layers(on or names, True))
            setco(b, self.unpose(co(b), top4(w)))
            setco(a, self.unpose(co(a), read_weights(a, self.P.names)))
        yield back
        for n, (W, WH) in was.items():
            setco(self.lo[n], self.unpose(co(self.lo[n]), W))
            setco(self.hi[n], self.unpose(co(self.hi[n]), WH))

    def over_shoulder(self, pts, n, lift, on, middle):
        """A path through `pts` on the outermost cloth of `on`, seen from `middle` in the chest: the nearest cloth can be the inside of a fold."""
        t = tree(*self.layers(on, True)[:2])
        P, C = np.array(pts, float), np.array(middle, float)
        s = np.r_[0, np.cumsum(np.linalg.norm(np.diff(P, axis=0), axis=1))]
        d = np.stack([np.interp(np.linspace(0, s[-1], n), s, P[:, k]) for k in range(3)], 1) - C
        d /= np.linalg.norm(d, axis=1)[:, None]
        r, N = np.zeros(n), np.zeros((n, 3))
        for i in range(n):
            hit, nn, _, far = t.ray_cast(Vector(C + d[i] * 0.6), Vector(-d[i]))
            r[i] = 0.6 - far if hit is not None else 0.0
            N[i] = np.array(nn) * (1 if nn.dot(Vector(d[i])) > 0 else -1) if hit is not None else d[i]
        ok = r > 0.5 * np.median(r[r > 0])                   # not out through the opening for the neck
        r = np.interp(np.arange(n), np.nonzero(ok)[0], r[ok])
        N[~ok] = d[~ok]
        r = np.maximum(r, np.convolve(np.pad(r, 2, mode="edge"), np.ones(5) / 5, "valid"))       # drawn tight: it bridges the hollows
        for _ in range(4):
            r[1:-1] = (r[:-2] + 2 * r[1:-1] + r[2:]) / 4
            N[1:-1] = (N[:-2] + 2 * N[1:-1] + N[2:]) / 4
        N = N + d
        return C + d * (r + lift)[:, None], N / np.linalg.norm(N, axis=1)[:, None]

    def band_along(self, name, q, N, width, thick, mat, under, tint=(0, 0)) -> None:
        def make(k, m):
            s = np.linspace(0, len(q) - 1, k)
            a = np.stack([np.interp(s, np.arange(len(q)), q[:, j]) for j in range(3)], 1)
            n = np.stack([np.interp(s, np.arange(len(q)), N[:, j]) for j in range(3)], 1)
            t = np.gradient(a, axis=0)
            t /= np.linalg.norm(t, axis=1)[:, None]
            b = np.cross(t, n)
            b /= np.linalg.norm(b, axis=1)[:, None]
            prof = [(-1, 0), (-.9, 1), (.9, 1), (1, 0)] if m == 0 else [(math.cos(x) * 1.0, max(0, math.sin(x)) ** .3) for x in np.linspace(math.pi, 0, 14)]
            v = np.concatenate([a + b * x * width / 2 + n * y * thick for x, y in prof])
            return v, [(j * k + i, j * k + i + 1, (j + 1) * k + i + 1, (j + 1) * k + i) for j in range(len(prof) - 1) for i in range(k - 1)]
        lo, hi = obj(name, *make(max(8, len(q) // 2), 0)), obj(name + "_hi", *make(len(q) * 4, 1))
        for k in [under] if isinstance(under, str) else under:
            if self.kind.get(k) in ("dress", "hood", "wrap"):
                self.press(k, *make(len(q), 0), lambda c: N[np.linalg.norm(q - c, axis=1).argmin()])
        self.bind(lo, 2, under)
        self.put(name, lo, hi, mat, tint)

    def press(self, under, v, f, outward) -> None:
        """Cloth gives way below a band drawn tight over it."""
        t, a = tree(v, f), self.lo[under]
        arm, at = self.on_arm(read_weights(a, self.P.names)), cKDTree(co(a))
        for o, deep in ((a, 0.006 * self.u), (self.hi[under], 0.003 * self.u)):         # its large triangles would cut through the band
            p = co(o)
            d = np.zeros_like(p)
            for i, x in enumerate(p):
                if arm[at.query(x)[1]]:
                    continue
                c, _, _, far = t.find_nearest(Vector(x), 0.022 * self.u)
                if c is None:
                    continue
                n = outward(np.array(c))
                s = (x - np.array(c)) @ n
                aside = far * far - s * s                       # beside the band rather than over or under it
                if s > -deep and aside < (0.011 * self.u) ** 2:
                    d[i] = -n * (s + deep)
            setco(o, p + np.where(d.any(1)[:, None], d, lap(d, edges(o), 3 if o is self.lo[under] else 8)))

    def lift_over(self, name, band, clear=0.006) -> None:
        """A cloak lies over a band worn below it: where it would pass through, it is lifted off the band."""
        a = self.hi[band]
        t = tree(co(a), [f.vertices[:] for f in a.data.polygons])
        for o in (self.lo[name], self.hi[name]):
            p = co(o)
            c0 = np.array([0.0, self.P.head["upperarm_l"][1], 0])
            out = (p - c0) * [1, 1, 0]
            out /= np.maximum(np.linalg.norm(out, axis=1), 1e-6)[:, None]
            d = np.zeros(len(p))
            for i, x in enumerate(p):
                c, _, _, far = t.ray_cast(Vector(x + out[i] * 0.05 * self.u), Vector(-out[i]), (0.05 + clear) * self.u)
                if c is not None:                                # the band lies outside this point, or closer than `clear` below it
                    d[i] = max(0.0, (0.05 + clear) * self.u - far)
            held = d > 0
            for _ in range(4 if o is self.lo[name] else 14):
                d = np.where(held, d, np.maximum(d, lap(d[:, None], edges(o), 1)[:, 0]))
            d = lap(d[:, None], edges(o), 2)[:, 0]
            setco(o, p + out * d[:, None])
            print("lifted", name, "over", band, int(held.sum()))

    def straps(self) -> None:
        for g in self.rec["garments"]:
            if g["kind"] != "apron" or not g.get("bib"):
                continue
            P, u, dress = self.P, self.u, g["over"]
            o = self.posed(co(self.lo[g["name"]]), read_weights(self.lo[g["name"]], P.names))
            zb = o[:, 2].max()
            row = o[o[:, 2] > zb - 0.02]
            with self.arms_down([dress]) as hang:
                for s, side in ((1, "l"), (-1, "r")):
                    a = row[(row[:, 0] * s).argmax()]
                    q, N = self.over_shoulder([a, (0.118 * s, -0.02, P.z(1.56)), (0.105 * s, 0.09, P.z(1.52)), (0.0, 0.16, P.z(1.40))], 30, 0.006 * u, [dress], (0.045 * s, 0.02, P.z(1.34)))
                    self.band_along("strap_" + side, q, N, 0.024 * u, 0.0035 * u, g.get("mat", "linen"), [dress], g.get("tint", (0, 0)))
                    hang("strap_" + side)

    def rolls(self) -> None:
        """Rolled-up sleeves: a thick turn of cloth at the end of the sleeve."""
        g = next(q for q in self.rec["garments"] if q["kind"] == "dress")
        if not g.get("rolled"):
            return
        u = self.u
        T = co(self.hi[g["name"]])
        for s, side in ((1, "l"), (-1, "r")):
            p = T[(T[:, 0] * s > self.sleeve - 0.03) & (T[:, 2] > self.P.z(1.2))]
            c = np.array([(self.sleeve - 0.012 * u) * s, p[:, 1].mean(), p[:, 2].mean()])
            r = float(np.median(np.hypot(p[:, 1] - c[1], p[:, 2] - c[2])))
            ph = self.rng.uniform(0, 6)

            def torus(na, nb):
                v = []
                for a in np.linspace(0, 2 * np.pi, na, endpoint=False):
                    for b in np.linspace(0, 2 * np.pi, nb, endpoint=False):
                        w = 0.022 * u * (1 + 0.18 * math.sin(2 * a + ph) + 0.06 * math.sin(5 * a + b))
                        k = 0.0085 * u * (1 + 0.25 * math.sin(3 * a + ph))
                        cr = 0.0012 * u * math.sin(3 * b + 4 * math.sin(2 * a)) if nb > 12 else 0
                        q = r + (k + cr) * math.cos(b)
                        v.append(c + np.array([(w * math.sin(b) + 0.006 * math.sin(a + ph)) * s, q * math.cos(a), q * math.sin(a)]))
                return v, [(a * nb + b, ((a + 1) % na) * nb + b, ((a + 1) % na) * nb + (b + 1) % nb, a * nb + (b + 1) % nb) for a in range(na) for b in range(nb)]
            lo, hi = obj("r", *torus(20, 8)), obj("r_hi", *torus(160, 48))
            self.bind(lo, 1)
            self.put("roll_" + side, lo, hi, g.get("mat", "wool"), g.get("tint", (0, 0)))

    def tuck(self, kinds=None) -> None:
        """What lies below another layer stays below it: anything that comes through, or nearly, is pressed a few millimetres under.

        From the outermost layer inwards, so that what one layer presses down still ends above the next. The cloth around gives way
        with it: a pressed point alone would fold the triangles beside it. `kinds`: only below garments of these kinds."""
        worn = [g["name"] for g in self.rec["garments"]]
        for k, name in reversed(list(enumerate(worn))):
            if kinds and self.kind[name] not in kinds:
                continue
            o = self.lo[name]
            coarse = tree(co(o), [q.vertices[:] for q in o.data.polygons])
            deep = (0.006 if self.kind[name] in ("kerchief", "hood", "wrap") else 0.003) * self.u      # what lies loose on the shoulders needs more
            h = self.hi[name]
            fine = tree(co(h), [q.vertices[:] for q in h.data.polygons])      # or it darkens the baked shade of what covers it
            for n in worn[:k] + ["body"]:
                if n == "body" and self.kind[name] not in ("kerchief", "hood") and name not in self.veils:
                    continue
                more = 0.004 * self.u * sum(self.kind[x] in ("kerchief", "hood", "wrap") for x in worn[worn.index(n) + 1:k]) if n != "body" else 0.0
                for q, T in ((self.lo[n], (coarse,)), (self.hi[n], (coarse, fine))):
                    v = co(q)
                    pick = np.arange(len(v))
                    if n == "body":
                        pick = np.nonzero(np.array([x.value for x in q.data.attributes["own2"].data]) > 1.50)[0]
                    m, way = np.zeros((len(v), 1)), np.zeros_like(v)
                    for t in T:
                        for i in pick:
                            c, nn, _, far = t.find_nearest(Vector(v[i]), 0.03 * self.u)
                            if c is None:
                                continue
                            s = (Vector(v[i]) - c).dot(nn)
                            if s > -deep - more and abs(s) > far * 0.8 and s + deep + more > m[i, 0]:
                                m[i, 0], way[i] = s + deep + more, -np.array(nn)
                    if not m.any():
                        continue
                    e = edges(q)
                    reach = float(np.median(np.linalg.norm(v[e[:, 0]] - v[e[:, 1]], axis=1)))
                    rounds = int(np.clip((0.022 * self.u / reach) ** 2, 4, 60))
                    must = m
                    for _ in range(rounds):
                        m = np.maximum(must, lap(m, e, 1))
                    way = lap(way * np.maximum(must, 1e-9), e, rounds)
                    way /= np.linalg.norm(way, axis=1)[:, None] + 1e-15
                    if n == "body":
                        keep = np.zeros((len(v), 1), bool)
                        keep[pick] = True
                        m = np.where(keep, m, 0)
                    setco(q, v + way * m)
                    print("tucked", n, "under", name, int((must > 0).sum()), "deepest %.1f mm" % (must.max() * 1000))

    def together(self, kinds) -> None:
        """Cloth that lies closely under another layer moves with it (its weights fade over at the rim), so no pose brings it out.

        What lies under a cloak is judged with the arms down, and keeps the shape it has there."""
        worn = [g["name"] for g in self.rec["garments"]]
        for k, name in reversed(list(enumerate(worn))):
            if self.kind[name] not in kinds:
                continue
            hangs = self.kind[name] == "wrap"
            free = next(g for g in self.rec["garments"] if g["name"] == name).get("free_sleeves")
            o = self.lo[name]
            v, f = co(o), [q.vertices[:] for q in o.data.polygons]
            W = read_weights(o, self.P.names)
            if hangs:
                v = self.posed(v, W)
            t = tree(v, f)
            for n in worn[:k]:
                q = self.lo[n]
                was, p, e = read_weights(q, self.P.names), co(q), edges(q)
                if hangs:
                    p = self.posed(p, was)
                c, T = np.zeros((len(p), 1)), np.zeros((len(p), W.shape[1]))
                for i, x in enumerate(p):
                    at, nn, j, far = t.find_nearest(Vector(x), 0.03 * self.u)
                    if at is None or abs((Vector(x) - at).dot(nn)) < far * 0.9:
                        continue
                    w = np.array([1 / (1e-4 + (Vector(v[a]) - at).length) for a in f[j]])
                    c[i], T[i] = 1, (w[:, None] * W[list(f[j])]).sum(0) / w.sum()
                if free:      # long sleeves come out from under it: from the elbow on they go with the arm
                    own = was[:, [self.ix[f"{b}_{s}"] for b in ("lowerarm", "hand") for s in "lr"]].sum(1, keepdims=True)
                    c, T = c * ss(.6, .15, own), T * ss(.6, .15, own)
                if not c.any():
                    continue
                c, T = lap(c, e, 4), lap(T, e, 4)                 # T fades with c, so T / c is the mean of what lies near
                M = top4((1 - c) * was + T)
                if hangs:
                    h, g = self.hi[n], [x.vertices[:] for x in q.data.polygons]
                    fine = self.posed(co(h), nearest_weights(co(h), co(q), g, was))
                    setco(h, self.unpose(fine, top4(nearest_weights(fine, p, g, M))))
                    setco(q, self.unpose(p, M))
                q.vertex_groups.clear()
                weights(q, self.P.names, M)
                print("moves with", name, n, int((c > .5).sum()))

    def under_gear(self) -> None:
        """Cloth under a plate is strapped down with it: it moves with the plate's bone, and lies a few millimetres below it."""
        if not self.plates:
            return
        for n, o in self.lo.items():
            if self.kind.get(n) not in ("dress", "hood", "wrap"):
                continue
            v, e = co(o), edges(o)
            C, near, push = np.zeros((len(v), len(self.P.names))), np.full(len(v), 1.0), np.zeros_like(v)
            for t, bone in self.plates:
                if self.kind[n] == "wrap" and bone.startswith("lowerarm"):
                    continue
                holds = self.kind[n] != "wrap" or not bone.startswith("upperarm")      # a cloak slides below the plates of the arm
                for i, p in enumerate(v):
                    c, nn, _, far = t.find_nearest(Vector(p), 0.045 * self.u)
                    if c is None or far >= near[i]:
                        continue
                    s = (Vector(p) - c).dot(nn)
                    if abs(s) > far * 0.8 and s < 0.02 * self.u:
                        near[i], C[i] = far, 0
                        C[i, self.ix[bone]] = float(holds)
                        push[i] = -np.array(nn) * max(0.0, s + 0.003 * self.u)
            if not C.any():
                continue
            reach = float(np.median(np.linalg.norm(v[e[:, 0]] - v[e[:, 1]], axis=1)))
            must = C
            for _ in range(int(np.clip((0.045 * self.u / reach) ** 2, 4, 40))):
                C = np.maximum(must, lap(C, e, 1))
            C *= np.where(abs(v[:, 0]) < self.P.x(0.24), ss(self.belt + 0.032 * self.u, self.belt + 0.09 * self.u, v[:, 2]), 1)[:, None]     # the belt holds it
            C /= np.maximum(C.sum(1, keepdims=True), 1)
            W = top4(C + (1 - C.sum(1, keepdims=True)) * read_weights(o, self.P.names))
            o.vertex_groups.clear()
            weights(o, self.P.names, W)
            v = v + np.where(push.any(1)[:, None], push, lap(push, e, 3))
            for _ in range(3):
                v = self.under_plates_hanging(v, e, W)
            setco(o, v)
            h = self.hi[n]                             # or the fine cloth, baked over the plate, would shade it black
            v, push = co(h), np.zeros((len(h.data.vertices), 3))
            for t, bone in self.plates:
                if self.kind[n] == "wrap" and bone.startswith("lowerarm"):
                    continue
                for i, p in enumerate(v):
                    c, nn, _, far = t.find_nearest(Vector(p), 0.02 * self.u)
                    s = (Vector(p) - c).dot(nn) if c is not None else -1
                    if s > -0.003 * self.u and abs(s) > far * 0.8:
                        push[i] = -np.array(nn) * (s + 0.003 * self.u)
            setco(h, v + np.where(push.any(1)[:, None], push, lap(push, edges(h), 9)))
            print("strapped down", n, int(must.any(1).sum()))
        if self.bare:                              # nothing is worn on the trunk
            return
        coat = next(self.lo[g["name"]] for g in self.rec["garments"] if g["kind"] == "dress")
        W, at = read_weights(coat, self.P.names), cKDTree(co(coat))
        o = self.lo["body"]                                # and so does the trunk below, a little drawn in, or it comes through where the back bends
        v = co(o)
        k = ss(self.belt - 0.04 * self.u, self.belt + 0.05 * self.u, v[:, 2]) * ss(self.neck - 0.04 * self.u, self.neck - 0.10 * self.u, v[:, 2])
        k = (k * ss(self.P.x(0.22), self.P.x(0.17), abs(v[:, 0])))[:, None]
        far, near = at.query(v, 6)
        w = 1 / (far + 1e-3)
        theirs = (W[near] * (w / w.sum(1, keepdims=True))[..., None]).sum(1)
        mine = read_weights(o, self.P.names)
        o.vertex_groups.clear()
        weights(o, self.P.names, top4(theirs * k + mine * (1 - k)))
        axis = np.array([0, float(np.median(v[k[:, 0] > 0.5, 1])), 0]) * [1, 1, 0] + v * [0, 0, 1]
        setco(o, v + (axis - v) * 0.14 * k)

    def under_plates_hanging(self, v, e, W) -> np.ndarray:
        """The same with hanging arms, as the cloth was sewn: there it bulges out beside the arms, through the rims of breast and back."""
        p, push = self.posed(v, W), np.zeros_like(v)
        for (a, f), bone in self.sheets:
            if not bone.startswith("spine"):
                continue
            t = tree(self.posed(a, np.repeat(np.eye(len(self.P.names))[self.ix[bone]][None], len(a), 0)), f)
            for i, q in enumerate(p):
                c, nn, _, far = t.find_nearest(Vector(q), 0.045 * self.u)
                if c is None:
                    continue
                s = (Vector(q) - c).dot(nn)
                if s > -0.003 * self.u and abs(s) > far * 0.8:
                    push[i] = -np.array(nn) * (s + 0.003 * self.u)
        print("pressed under hanging plates", int(push.any(1).sum()))
        for _ in range(12):                        # the cloth around gives way with it
            push = np.where(push.any(1)[:, None], push * 0.5, 0) + lap(push, e, 1) * np.where(push.any(1)[:, None], 0.5, 1)
        return self.unpose(p + push, W)

    def outward(self, only=None) -> None:
        for n, o in self.lo.items():
            if only is not None and n not in only:
                continue
            closed = n[:4] in ("belt", "tail", "wrap", "roll", "shoe", "gear", "rope") or o["mat"] == "metal"
            for q in (o, self.hi[n]):
                if closed:
                    bm = bmesh.new()
                    bm.from_mesh(q.data)
                    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
                    bm.to_mesh(q.data)
                    bm.free()
            if n[:4] in ("body", "rope") or "bone" in o and not n.startswith("gear_strap"):
                continue
            c0 = np.array([0.0, self.P.head["upperarm_l"][1], 0])
            for q in (o, self.hi[n]):
                s = 0.0
                for p in q.data.polygons:
                    c = np.array(p.center)
                    a = np.array([math.copysign(self.P.head["thigh_l"][0], c[0]), 0.04, c[2]]) if c[2] < 0.45 and n[:4] in ("shoe", "wrap") else np.array([0, 0.03, c[2]])
                    if abs(c[0]) > self.P.x(0.26) and c[2] > self.P.z(1.2):
                        a = np.array([c[0], c0[1], self.P.head["upperarm_l"][2]])
                    if n in ("hood", "kerchief") or q["mat"] == "linen" and c[2] > self.P.z(1.6):
                        a = np.array([0, 0.02, min(c[2], self.P.z(1.7))])
                    s += (c - a) @ np.array(p.normal) * p.area
                if s < 0:
                    q.data.flip_normals()

    def run(self) -> None:
        import extras
        import gear
        self.body()
        for g in self.rec["garments"]:
            self.garment(g)
        self.legs()
        self.straps()
        self.rolls()
        self.belts()
        for e in self.rec.get("extras", []):
            getattr(extras, e["kind"])(self, e)
        last = [e for e in self.rec.get("gear", []) if e["kind"] in ("baldric", "quiver", "bow")]      # slung over the finished clothes
        for e in self.rec.get("gear", []):
            if e not in last:
                getattr(gear, e["kind"])(self, e)
        self.under_gear()
        self.outward()
        self.tuck([k for k in TRIS if k != "wrap"])
        self.together(("kerchief", "hood"))
        wraps = [g["name"] for g in self.rec["garments"] if self.kind[g["name"]] == "wrap"]
        if wraps:                                          # a cloak is close to the coat only once the arms hang
            self.together(("wrap",))
            below = [n for n in self.lo if n.startswith("gear_vambrace")]
            with self.arms_down([g["name"] for g in self.rec["garments"]] + below):
                self.tuck(("wrap",))
                for w in wraps:
                    for n in below:
                        self.lift_over(w, n, 0.014)
        done = set(self.lo)
        for e in last:
            getattr(gear, e["kind"])(self, e)
        self.outward(set(self.lo) - done)
        print({n: sum(len(p.vertices) - 2 for p in o.data.polygons) for n, o in self.lo.items()})
        bpy.data.objects.remove(self.P.arm)
        bpy.ops.wm.save_as_mainfile(filepath=str(self.d / "geo.blend"))


if __name__ == "__main__":
    Maker(recipe(sys.argv[1])).run()
