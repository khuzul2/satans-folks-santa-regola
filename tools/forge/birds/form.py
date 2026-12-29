"""The solid parts of a bird: the body under its feathers (an implicit form, meshed and laid flat), beak, eyes, arms and feet as lofts."""
from __future__ import annotations

import math

import bpy
import numpy as np
from scipy.spatial import cKDTree

import mesh                                   # tools/forge/hoofed
import sdf
import view
from pose import Skeleton, unit

BODY, BEAK, MOUTH, EYE, LEG, CLAW, ARM, COMB = range(8)


class Form:
    """`v` places, `f` triangles, `uv` per corner in the unit square of its own region, `n` normals, `w` {bone: weights}, by part."""

    def __init__(self, r: dict) -> None:
        self.r = r
        self.sk = Skeleton(r)
        self.body = self._field()
        self.nd, self.pr = self.body.field()

    # -- the body ------------------------------------------------------------------------------------------------------------------------------
    def _trunk(self, q):
        T, O = self.sk.rest["Body"]
        return O + T @ np.array((0.0, q[0], 0.0))

    def _field(self) -> sdf.Body:
        r, b = self.r, sdf.Body()
        b.sweep([self._trunk(q) for q in r["trunk"]], [q[1:4] for q in r["trunk"]], .02)
        n = r["neck"]
        b.sweep([n["base"], n["mid"], n["head"]], n["r"], .03)
        h = r["head"]
        b.blob(n["head"], h["r"], h["k"], along=h["along"])
        for q in r["blobs"]:
            b.blob(q["c"], q["r"], q["k"], along=q.get("along", (0, 1, 0)))
        t = r["thigh_r"]
        b.sweep([q[:3] for q in t], [(q[3], q[3]) for q in t], .022)
        return b

    def spine(self):
        """From the beak to the tail: places, and the feathers' region at each."""
        n = self.r["neck"]
        back = [self._trunk(q) for q in self.r["trunk"]][::-1]
        return np.array([self.r["beak"]["base"], n["head"], n["mid"], *back])

    def flow(self, P, N):
        """The lie of the feathers: from the beak to the tail along the body, down the thigh."""
        S = self.spine()
        d = np.diff(S, axis=0)
        L = np.linalg.norm(d, axis=1)
        best, out = np.full(len(P), np.inf), np.zeros((len(P), 3))
        Q = np.abs(P) * (1, 0, 0) + P * (0, 1, 1)
        wsum = np.zeros(len(P))
        for i in range(len(d)):                                                    # soft over the joints
            t = np.clip(((Q - S[i]) @ d[i]) / (L[i] ** 2), 0, 1)
            e = np.linalg.norm((Q - S[i] - t[:, None] * d[i]) * (.6, 1, 1), axis=1)
            w = np.exp(-e / .010)
            out += w[:, None] * (d[i] / L[i])
            wsum += w
        out /= wsum[:, None]
        th = self.thigh(P)
        t = np.array([q[:3] for q in self.r["thigh_r"]])
        down = unit(t[-1] - t[0])
        out = out * (1 - th[:, None]) + down * th[:, None]
        out -= N * (out * N).sum(1, keepdims=True)
        return out / np.maximum(np.linalg.norm(out, axis=1, keepdims=True), 1e-9)

    def thigh(self, P):
        """1 on the feathered leg, 0 on the trunk."""
        t = np.array([q for q in self.r["thigh_r"]])
        Q = np.abs(P) * (1, 0, 0) + P * (0, 1, 1)
        z = np.interp(Q[:, 2], t[::-1, 2], np.arange(len(t))[::-1])
        c = np.stack([np.interp(z, np.arange(len(t)), t[:, k]) for k in range(3)], 1)
        rad = np.interp(z, np.arange(len(t)), t[:, 3])
        far = np.linalg.norm(Q - c, axis=1) / rad
        low = np.clip((t[0, 2] - Q[:, 2]) / (t[0, 2] - t[1, 2]) / 1.3, 0, 1)
        return np.clip(1.9 - far, 0, 1) * low

    def region(self, P):
        """Share of head, neck, throat, back, breast, belly, thigh at each place, as in the recipe's `feathers`."""
        T, O = self.sk.rest["Body"]
        n = {k: np.array(v, float) for k, v in self.r["neck"].items() if k != "r"}
        q = (P - O) @ T
        up = q[:, 2] / .05
        head = np.clip(1.25 - np.linalg.norm((P - n["head"] - (0, .010, 0)) * (1, .75, 1), axis=1) / .034, 0, 1)
        ax = unit(n["head"] - n["base"])
        t = ((P - n["base"]) @ ax) / np.linalg.norm(n["head"] - n["base"])
        neck = np.clip(t * 2.2 + .15, 0, 1) * (1 - head)
        front = np.clip(((P - n["mid"]) @ np.cross(ax, (-1.0, 0, 0))) / .02, -1, 1)
        side = np.cross((1.0, 0, 0), ax)                                           # towards the nape
        front = np.clip(-((P - n["mid"]) @ side) / .018 + .1, 0, 1)
        th = self.thigh(P)
        out = {"head": head, "throat": neck * front, "neck": neck * (1 - front)}
        rest = 1 - head - neck
        out["thigh"] = rest * th
        rest = rest * (1 - th)
        dors = np.clip(up * 1.4 + .35, 0, 1)
        fore = np.clip(q[:, 1] / .06 + .5, 0, 1)
        out["back"], out["breast"], out["belly"] = rest * dors, rest * (1 - dors) * fore, rest * (1 - dors) * (1 - fore)
        return out

    def half(self, target: int):
        """The left half as an open sheet: reduced, with its island(s) flat. Returns (v, f, uv per corner)."""
        h = self.r["grid"]
        lo, hi = np.array((0, self.nd[:, 1].min() - .05, self.nd[:, 2].min() - .05)), self.nd[:, :3].max(0) + (.07, .05, .05)
        f, o = sdf.grid(self.body, lo, hi, h)
        f = f[2:]
        f[-1], f[:, 0], f[:, -1], f[:, :, 0], f[:, :, -1] = 1, 1, 1, 1, 1
        v, F, _, _ = mesh.marching_cubes(f, 0.0)
        v = v * h + np.array((0, o[1], o[2]))
        n = np.cross(v[F[:, 1]] - v[F[:, 0]], v[F[:, 2]] - v[F[:, 0]])
        g = sdf.gradient(v[F].mean(1), self.nd, self.pr, h)
        if (n * g).sum() < 0:
            F = F[:, ::-1]
        F = mesh._largest(F, len(v))
        used = np.unique(F)
        m = np.full(len(v), -1)
        m[used] = np.arange(len(used))
        v, F = v[used], m[F]
        mid = v[:, 0] < h * .01
        v[mid, 0] = 0
        self.fine_v, self.fine_f = v, F
        q, t = self._reduce(v, F, target)
        q[q[:, 0] < h * .6, 0] = np.where(self._rim(q, t)[q[:, 0] < h * .6], 0, q[q[:, 0] < h * .6, 0])
        c = q[t].mean(1)
        lab = (self.thigh(c) > .55).astype(int)
        lab = np.where((c[:, 1] > self.r["neck"]["mid"][1] + .008) & (c[:, 2] > self.r["neck"]["mid"][2] + .010), 2, lab)
        lab = mesh._clean(t, lab, len(q))
        self.lab = lab
        uv = mesh.unwrap(q, t, lab, lambda k: {0: 1.0, 1: .8, 2: 1.5}[int(k)])
        return q, t, uv

    @staticmethod
    def _rim(q, t):
        """Vertices on the open edge."""
        e = np.sort(np.concatenate((t[:, (0, 1)], t[:, (1, 2)], t[:, (2, 0)])), 1)
        u, n = np.unique(e, axis=0, return_counts=True)
        out = np.zeros(len(q), bool)
        out[u[n == 1].ravel()] = True
        return out

    def _reduce(self, v, F, target):
        ob = view.add_mesh("half", v, F)
        d = np.clip(self.region(v)["head"], 0, 1) * .75
        vg = ob.vertex_groups.new(name="d")
        lv = np.clip(np.round((1 - d) * 20).astype(int), 1, 20)
        for q in np.unique(lv):
            vg.add(np.nonzero(lv == q)[0].tolist(), float(q) / 20.0, "REPLACE")
        m = ob.modifiers.new("d", "DECIMATE")
        m.ratio, m.vertex_group, m.vertex_group_factor, m.use_collapse_triangulate = target / len(F), "d", 2.0, True
        e = ob.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh()
        q = np.empty(len(e.vertices) * 3, np.float32)
        e.vertices.foreach_get("co", q)
        e.calc_loop_triangles()
        t = np.empty(len(e.loop_triangles) * 3, np.int32)
        e.loop_triangles.foreach_get("vertices", t)
        bpy.data.objects.remove(ob)
        return q.reshape(-1, 3).astype(float), t.reshape(-1, 3).astype(np.int64)

    def normal(self, P):
        return sdf.gradient(P, self.nd, self.pr, .002).astype(float)

    def weights(self, P) -> dict:
        """The trunk, the neck in its two bones, the head, the tail's root, and the feathered leg."""
        n = {k: np.array(v, float) for k, v in self.r["neck"].items() if k != "r"}
        T, O = self.sk.rest["Body"]
        a1, a2 = unit(n["mid"] - n["base"]), unit(n["head"] - n["mid"])
        t1 = ((P - n["base"]) @ a1) / np.linalg.norm(n["mid"] - n["base"])
        t2 = ((P - n["mid"]) @ a2) / np.linalg.norm(n["head"] - n["mid"])

        def s(x, a, b):
            x = np.clip((x - a) / (b - a), 0, 1)
            return x * x * (3 - 2 * x)
        nk = s(t1, -.35, .75)
        n2 = s(t2, -.45, .45)
        hd = s(t2, .45, 1.05)
        out = {"Head": hd, "Neck2": (1 - hd) * n2, "Neck1": (1 - hd) * (1 - n2) * nk}
        rest = 1 - out["Head"] - out["Neck2"] - out["Neck1"]
        y = ((P - O) @ T)[:, 1]
        tl = s(-y, .092, .140) * rest
        out["Tail"] = tl
        rest = rest - tl
        th = self.thigh(P)
        kn = self.r["thigh_r"]
        lo = s(-P[:, 2], -kn[1][2] - .006, -kn[1][2] + .026)
        for i, sd in enumerate("LR"):
            on = (P[:, 0] > 0) if i == 0 else (P[:, 0] < 0)
            leg = rest * s(th, .15, .95) * on
            out["Shin" + sd], out["Thigh" + sd] = leg * lo, leg * (1 - lo) * .8
        out["Body"] = np.maximum(1 - sum(out.values()), 0)
        return out

    # -- beak, eyes, arms, feet ----------------------------------------------------------------------------------------------------------------
    def beak(self, rings: int, sides: int) -> list[dict]:
        """Upper and lower half, each closed, meeting on the gape."""
        q, out = self.r["beak"], []
        A = np.array(q["base"], float)
        for upper in (True, False):
            ln = q["length"] * (1.0 if upper else .90)
            V, U = [], []
            for i in range(rings):
                t = i / (rings - 1)
                k = 1 - t
                half = q["half"] * (k ** .72 * .96 + .04 * (k > 0)) if i < rings - 1 else q["half"] * .03
                mid = A + (0, ln * t - (.0 if upper else .002), -q["drop"] * t ** 2.1)
                if upper:
                    mid[2] -= q["hook"] * max(t - .82, 0) / .18 * (t > .82)
                    high = q["up"] * (1 - .16 * t - .84 * t ** 2.9) * (1 - .04 * math.sin(math.pi * min(t * 2.2, 1)))
                else:
                    high = -q["down"] * (1 - .30 * t - .70 * t ** 2.2)
                for j in range(sides):
                    a = math.pi * j / (sides - 1)
                    x, z = math.cos(a), math.sin(a)
                    x, z = np.sign(x) * abs(x) ** .82, z ** (.78 if upper else .9)
                    V.append(mid + (x * half * (.92 + .08 * z), 0, z * high + (.0002 if upper else -.0002)))
                    U.append((t, j / (sides - 1)))
            V, U = np.array(V), np.array(U)
            F = []
            for i in range(rings - 1):
                for j in range(sides - 1):
                    a, b, c, d = i * sides + j, i * sides + j + 1, (i + 1) * sides + j + 1, (i + 1) * sides + j
                    F += [(a, c, b), (a, d, c)] if upper else [(a, b, c), (a, c, d)]
            out.append({"v": V, "f": np.array(F), "uv": U, "part": BEAK, "w": {"Head" if upper else "Jaw": np.ones(len(V))}, "low": not upper})
            m = []                                                                 # the flat of the mouth
            base = len(V)
            inner = np.concatenate([V[[i * sides, i * sides + sides - 1]] for i in range(rings)])
            for i in range(rings - 1):
                a, b, c, d = 2 * i, 2 * i + 1, 2 * i + 3, 2 * i + 2
                m += [(a, b, c), (a, c, d)] if upper else [(a, c, b), (a, d, c)]
            iu = np.array([(i / (rings - 1), j) for i in range(rings) for j in (0, 1)], float)
            out.append({"v": inner, "f": np.array(m), "uv": iu, "part": MOUTH, "w": {"Head" if upper else "Jaw": np.ones(len(inner))}, "low": not upper})
            del base
        return out

    def side(self, y: float, z: float) -> float:
        """How far out the left side of the body lies at a height."""
        x = np.linspace(0, .12, 1200)
        d = sdf.evaluate(np.stack((x, np.full_like(x, y), np.full_like(x, z)), 1), self.nd, self.pr)
        return float(x[np.nonzero(d < 0)[0].max()]) if (d < 0).any() else 0.0

    def eye(self, seg: int, rng: int) -> dict:
        q = self.r["eye"]
        c = np.array(q["at"], float)
        c[0] = self.side(c[1], c[2]) - q["r"] * q.get("deep", .30)
        out = self.normal(c[None] + (.004, 0, 0))[0]
        ax = unit(out + (0, .25, 0))
        u = unit(np.cross(ax, (0, 0, 1.0)))
        w = np.cross(ax, u)
        V, U = [], []
        for i in range(rng + 1):
            a = math.pi * .62 * i / rng
            for j in range(seg + 1):
                b = 2 * math.pi * j / seg
                V.append(c + q["r"] * (ax * math.cos(a) + (u * math.cos(b) + w * math.sin(b)) * math.sin(a)))
                U.append((.5 + .5 * i / rng * math.cos(b), .5 + .5 * i / rng * math.sin(b)))
        F = [f for i in range(rng) for j in range(seg) for a in [i * (seg + 1) + j] for f in ((a, a + seg + 1, a + seg + 2), (a, a + seg + 2, a + 1))]
        V, F = np.array(V), np.array(F)
        n = np.cross(V[F[:, 1]] - V[F[:, 0]], V[F[:, 2]] - V[F[:, 0]])
        if (n * (V[F].mean(1) - c)).sum() < 0:
            F = F[:, ::-1]
        return {"v": V, "f": F, "uv": np.array(U), "part": EYE, "w": {"Head": np.ones(len(V))}}

    @staticmethod
    def tube(path, rad, sides, part, w, u0=0.0, u1=1.0, flat=1.0, ref=(0, 0, 1.0)) -> dict:
        path = np.asarray(path, float)
        V, U = [], []
        n = len(path)
        for i, p in enumerate(path):
            t = unit(path[min(i + 1, n - 1)] - path[max(i - 1, 0)])
            a = np.cross(np.asarray(ref, float), t)
            a = unit(a if np.linalg.norm(a) > 1e-3 else np.cross((0, 1.0, 0), t))
            b = np.cross(t, a)
            for j in range(sides + 1):
                q = 2 * math.pi * j / sides
                V.append(p + rad[i] * (a * math.cos(q) + b * math.sin(q) * flat))
                U.append((mix(u0, u1, i / (n - 1)), j / sides))
        F = [f for i in range(n - 1) for j in range(sides) for a in [i * (sides + 1) + j] for f in ((a, a + 1, a + sides + 2), (a, a + sides + 2, a + sides + 1))]
        V, F = np.array(V), np.array(F)
        c = path[np.minimum(F[:, 0] // (sides + 1), n - 1)]
        m = np.cross(V[F[:, 1]] - V[F[:, 0]], V[F[:, 2]] - V[F[:, 0]])
        if (m * (V[F].mean(1) - c)).sum() < 0:
            F = F[:, ::-1]
        w = {k: (np.repeat(x, sides + 1) if np.ndim(x) else np.full(len(V), float(x))) for k, x in w.items()}
        return {"v": V, "f": F, "uv": np.array(U), "part": part, "w": w}

    def comb(self, cols: int, sides: int) -> list[dict]:
        """The left half of a hen's comb, a notched leaf along the top of the head, and her left wattle."""
        q, out = self.r.get("comb"), []
        if not q:
            return out
        line = np.array(q["line"], float)                                          # y, z along the skull from the beak to the nape
        t = np.linspace(0, 1, cols * q["points"] + 1)
        at = np.stack([np.interp(t, np.linspace(0, 1, len(line)), line[:, k]) for k in (0, 1)], 1)
        k = t * q["points"]
        tooth = 1 - np.abs((k % 1.0) * 2 - 1) ** 1.3
        high = q["height"] * np.sin(math.pi * np.clip(t * .86 + .09, 0, 1)) ** .7 * (.42 + .58 * tooth)
        lean = np.stack((-(.15 + .55 * t), np.ones_like(t)), 1)
        lean /= np.linalg.norm(lean, axis=1, keepdims=True)
        V, U = [], []
        for h, x in ((-.35, 1.0), (.35, .85), (.80, .55), (1.0, 0.0)):
            p = at + lean * (high * max(h, 0) + min(h, 0) * .012)[:, None]
            wave = q.get("wave", 0) * np.sin(t * 9 + 1) * max(h, 0)
            V.append(np.stack((q["thick"] * x + wave * 0, p[:, 0], p[:, 1]), 1))
            U.append(np.stack((t, np.full_like(t, np.clip(h, 0, 1))), 1))
        n = len(t)
        F = [f for r in range(3) for i in range(n - 1) for a in [r * n + i] for f in ((a, a + 1, a + n + 1), (a, a + n + 1, a + n))]
        V, U, F = np.concatenate(V), np.concatenate(U), np.array(F)
        m = np.cross(V[F[:, 1]] - V[F[:, 0]], V[F[:, 2]] - V[F[:, 0]])
        if m[:, 0].sum() < 0:
            F = F[:, ::-1]
        out.append({"v": V, "f": F, "uv": U, "part": COMB, "w": {"Head": np.ones(len(V))}})
        w = q["wattle"]
        a = np.array(w["at"], float)
        path = [a + (0, 0, .004), a - (0, 0, w["length"] * .35), a - (-.0008, 0, w["length"] * .72), a - (-.001, 0, w["length"])]
        out.append(self.tube(path, [w["r"] * .55, w["r"] * .95, w["r"] * .85, w["r"] * .12], sides, COMB, {"Head": .35, "Jaw": .65}, flat=.42, ref=(1.0, 0, 0)))
        return out

    def feet(self, sides: int, joints: int) -> list[dict]:
        """The left foot: shank, three toes forward, one back, claws."""
        r, out = self.r["leg"], []
        ank, foot = (np.array(r[k], float) for k in ("ankle", "foot"))
        q = r["tarsus_r"]
        d = foot - ank
        path = [ank - unit(d) * .012, ank, ank + d * .12, ank + d * .5, ank + d * .88, foot]
        out.append(self.tube(path, [q * 1.0, q * 1.28, q * .98, q * .86, q * 1.02, q * 1.15], sides, LEG, {"FootL": 1.0}, 0, .5, ref=(1.0, 0, 0)))
        G, _ = self.sk.rest["ToesL"]
        for ang, ln, bone in [(a, l_, "ToesL") for a, l_ in r["toes"]] + [(180.0, r["hind"], "HindL")]:
            a = math.radians(ang)
            along = G[:, 0] * math.cos(a) + G[:, 1] * math.sin(a)
            tr = r["toe_r"] * (1.0 if bone == "ToesL" else 1.12)
            pts, rad = [foot - along * tr * .5 + (0, 0, .001)], [tr * 1.1]
            for i in range(1, joints + 1):
                t = i / joints
                hump = math.sin(math.pi * t) * .0045 * (ln / .04)
                p = foot + along * ln * t
                p[2] = mix(foot[2], tr * .85, min(t * 2.2, 1)) + hump * (.25 if t < 1 else 0)
                pts.append(p)
                rad.append(tr * (1.0 - .22 * t) * (1.16 if i % 2 else .94))
            out.append(self.tube(pts, rad, sides, LEG, {bone: 1.0}, .5, 1.0))
            c, cl = pts[-1], r["claw"] * (1.0 if bone == "ToesL" else 1.15)
            arc = [c - along * tr * .3, c + along * cl * .30 + (0, 0, cl * .16), c + along * cl * .66 + (0, 0, cl * .05), c + along * cl * .88 + (0, 0, -tr * .8)]
            arc = [np.maximum(p, (-9, -9, .0004)) for p in arc]
            out.append(self.tube(arc, [tr * .74, tr * .62, tr * .36, tr * .05], max(sides - 1, 4), CLAW, {bone: 1.0}, flat=1.25))
        return out

    def arm(self, sides: int) -> list[dict]:
        """Flesh of the left wing: a thin limb from the shoulder to the tip of the hand, mostly hidden by coverts."""
        w, out = self.r["wing"], []
        q = w["arm_r"]
        for i, (name, key) in enumerate((("UpperL", "upper"), ("ArmL", "arm"), ("HandL", "hand"))):
            R, x = self.sk.rest[name]
            ln = w[key]["length"]
            out.append(self.tube([x - R[:, 0] * q[i] * .3, x + R[:, 0] * ln * .5, x + R[:, 0] * (ln + q[i + 1] * .3)], [q[i], (q[i] + q[i + 1]) * .46, q[i + 1]],
                                 sides, ARM, {name: 1.0}, flat=.62, ref=R[:, 1]))
        return out


def mix(a, b, t):
    return a + (b - a) * t


def near(P, Q, k=1):
    return cKDTree(P).query(Q, k=k)
