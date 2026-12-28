"""Step 5: eyes, lashes, brows, hair and beard as opaque geometry, textured from the strips (strips.py). Writes <work>/all.blend.

Where they grow is written in the first villager's coordinates (`own` of the body), so every other face takes them over.
Recipe: hair {style, length, amount, front (only the front half, under a hood), ...}, beard {length, chin, amount, moustache, wide, shaved (a moustache alone)} or null, brows {amount, thick, long, up, lift, most}, eyes {off, blind: side or "both", only: one side}, skin.bald.
Hair that reaches the shoulders and more says `hang`: it falls on the clothes as they hang, and goes half with the chest.
`bowed` (degrees) is for wearers who stoop in all they do: what grows before the ears hangs plumb when the head is bowed that far, and goes
with the head alone; `back` shortens the rest. `ear_free` l or r: it is
tucked behind that ear. `plait` {side, length, thick}: a thin one before the shoulder. A long beard has `locks` [[x at the chin, x at the end, length], ...]
(metres): it parts into these. What is knotted in are the finds of mantle.py.
Bald men: `temple` (y before the ear, like -0.04) is where their hair begins at the temple; it then grows round a round crown and thins out toward
the skin. Without it the hair ends in a straight edge there. beard `cheeks` "fine": several thin strands in place of each wide strip, which
from the side looks like a patch.
Styles: loose (parted, to the ears), short, combed (back to the nape, for braids and buns), covered (only wisps under a headcloth), none.
"""
import sys

from base import *

import mantle
from strips import BLIND, EYE, SOLID, cell

DOWN = Vector((0, 0, -1))
CROWN = (.052, 1.735, .030)                       # a bald crown reaches back to this y and down to this z, with a corner this round (the paint of the scalp does so too)


class Head:
    def __init__(self, rec: dict) -> None:
        self.rec, self.d = rec, WORK / rec["id"]
        other = "face_of" in rec
        P = self.P = Person(recipe(wearer(rec)))
        shift = self.other_face(rec) if other else None
        was = P.v
        P.v = was + shift if other else was
        groups = json.load(open(MH / "mesh_metadata/basemesh_vertex_groups.json"))
        part = lambda n: np.concatenate([P.v[a:b + 1] for a, b in groups[n]])
        self.eye = {s: (lambda q: (q.min(0) + q.max(0)) / 2)(part(f"helper-{s}-eye")) for s in "lr"}
        self.eye_r = {s: float(np.ptp(part(f"helper-{s}-eye")[:, 0]) / 2) for s in "lr"}
        self.lash = {s: part(f"helper-{s}-eyelashes-2") for s in "lr"}
        bpy.ops.wm.open_mainfile(filepath=str(WORK / wearer(rec) / "uv.blend"))
        self.lo = {o["part"]: o for o in bpy.data.objects if o.type == "MESH" and o.get("hi", 1) == 0}
        b = self.lo["body"]
        self.v = co(b)
        self.own = np.stack([np.array([x.value for x in b.data.attributes["own%d" % k].data]) for k in range(3)], 1)
        self.polys = [q.vertices[:] for q in b.data.polygons]
        if other:                               # the face moves, the neck and what the clothes lie on stay
            i = np.nonzero(self.own[:, 2] > 1.50)[0]
            self.v[i] += nearest_weights(self.v[i], was, P.f, shift) * ss(1.50, 1.56, self.own[i, 2])[:, None]
            setco(b, self.v)
        self.nrm = normals(b)
        self.skin = tree(self.v, self.polys)
        near = [q for q in self.polys if all(self.own[i, 2] > 1.45 and abs(self.own[i, 0]) < 0.2 for i in q)]
        self.near = near
        self.canon = tree(self.own, near)
        k = np.unique(np.concatenate([np.array(q) for q in near]))
        k = k[self.own[k, 2] > 1.58]
        fit = [np.polyfit(self.own[k, a], self.v[k, a], 1) for a in range(3)]
        self.k, self.k0 = np.array([f[0] for f in fit]), np.array([f[1] for f in fit])
        self.hs = float(self.k.mean())
        over = [g["name"] for g in rec["garments"] if g["kind"] != "kerchief"]
        self.long = bool((rec.get("hair") or {}).get("hang"))
        self.cloth = [self.hung(n) if self.long else tree(co(self.lo[n]), [q.vertices[:] for q in self.lo[n].data.polygons])
                      for n in over + [k for k in self.lo if self.long and k.startswith("gear_leg")]]
        self.C = Vector(self.k * [0, .012, 1.69] + self.k0)
        self.R = np.random.default_rng(rec.get("seed", 3) + 8)
        self.V, self.F, self.UV, self.N, self.W = [], [], [], [], []
        self.paths = {}                          # the middle lines of what hangs long: locks of the beard by number, the plait

    def hung(self, n):
        """A garment as it hangs with the arms down; on a fleece the hair lies on the locks."""
        o, C = self.lo[n], np.load(WORK / wearer(self.rec) / "cloth.npz")
        W = read_weights(o, self.P.names)
        v = np.einsum("vb,bij,vj->vi", W / W.sum(1, keepdims=True), C["mats"], np.c_[co(o), np.ones(len(W))])[:, :3]
        q = obj("hung", v, [p.vertices[:] for p in o.data.polygons])
        if o["mat"] == "hide":
            v = v + normals(q) * .016 * self.hs
        bpy.data.objects.remove(q)
        return tree(v, [p.vertices[:] for p in o.data.polygons])

    def falls(self, p) -> dict:
        """Weights of long hair and beard: from the chin down more and more of the chest's."""
        chin = float(self.k[2] * 1.56 + self.k0[2])
        t = .80 * float(ss(chin + .02 * self.hs, chin - .24 * self.hs, p[2]))
        return {"Head": 1 - t, "spine_03": t}

    def other_face(self, rec: dict) -> np.ndarray:
        """How far each vertex of the base mesh lies from where the wearer has it, on the wearer's own skull bone."""
        P = self.P
        d = morph(rec) - morph(P.rec)
        d = np.stack([d[:, 0], -d[:, 2], d[:, 1]], 1) * 0.1 * P.source_scale * P.rec.get("head_scale", 1.0)
        groups = json.load(open(MH / "mesh_metadata/basemesh_vertex_groups.json"))
        inside = np.zeros(len(d), bool)
        for n, rows in groups.items():
            if n.endswith(("-eye", "eyelashes-1", "eyelashes-2")):
                for a, b in rows:
                    inside[a:b + 1] = True
        return d * np.maximum(P.w[:, P.names.index("Head")], inside)[:, None]

    # ---- places
    def on_face(self, x, z):
        """The point of this face that the first villager has at (x, z), seen from the front: position, normal."""
        c, n, i, d = self.canon.ray_cast(Vector((x, -.4, z)), Vector((0, 1, 0)))
        if c is None:
            return None, None
        q = self.near[i][:3] if len(self.near[i]) == 3 else self.near[i]
        w = np.array([1 / (1e-5 + (Vector(self.own[j]) - c).length ** 2) for j in q])
        w /= w.sum()
        p = Vector(w @ self.v[list(q)])
        s, nn, _, _ = self.skin.find_nearest(p)
        return s, nn

    def out(self, p):
        d = (p - self.C) / self.hs
        d.z *= .6
        return d.normalized()

    def push(self, p, off, trees):
        for t in trees:
            c, n, _, d = t.find_nearest(p)
            if d > .05 * self.hs:
                continue
            s = (p - c).dot(n)
            if s < off:
                p = c + n * off if s < 0 or d < 1e-6 else p + (p - c).normalized() * (off - s)
        return p

    @staticmethod
    def pierces(pts, t) -> bool:
        for a, b in zip(pts, pts[1:]):
            d = b - a
            if t.ray_cast(a, d.normalized(), d.length * 1.05)[0] is not None:
                return True
        return False

    # ---- geometry
    def card(self, pts, w, rect, outn, cols=3, arc=.25, rootw=.8, tipw=.9, flip=False, bones=None) -> None:
        u0, u1, v0, v1 = rect
        if flip:
            v0, v1 = v1, v0
        V, F, N = self.V, self.F, self.N
        n, a, side = len(pts), len(V), None
        for i, p in enumerate(pts):
            t = (pts[min(i + 1, n - 1)] - pts[max(i - 1, 0)]).normalized()
            o = outn(i)
            s = t.cross(o)
            if s.length < 1e-4:
                s = side or Vector((1, 0, 0))
            s.normalize()
            side = s
            f = i / (n - 1)
            hw = w * .5 * (rootw + (1 - rootw) * min(1, f * 3)) * (1 - (1 - tipw) * f)
            o = s.cross(t).normalized()
            for c in range(cols):
                e = -1 + 2 * c / (cols - 1)
                V.append(p + s * e * hw + o * arc * w * (1 - e * e) * .5)
                self.UV.append((u0 + (u1 - u0) * f, v0 + (v1 - v0) * (e + 1) / 2))
                N.append((o + s * e * .55).normalized())
                self.W.append(bones(p) if bones else {"Head": 1.0})
        b = len(F)
        for i in range(n - 1):
            for c in range(cols - 1):
                F.append((a + i * cols + c, a + (i + 1) * cols + c, a + (i + 1) * cols + c + 1, a + i * cols + c + 1))
        q = F[-1]
        if (V[q[1]] - V[q[0]]).cross(V[q[3]] - V[q[0]]).dot(N[q[0]]) < 0:
            for k in range(b, len(F)):
                F[k] = F[k][::-1]

    def ribbon(self, pts, w, lane, outn, tipw=.1, rootw=1) -> None:
        self.card(pts, w, (*((.1, .4) if lane == "brow" else (.58, .78)), *SOLID), outn, cols=2, arc=0, rootw=rootw, tipw=tipw)

    def strand(self, p, n, L, seg, off, curl, wl, ph, stiff, comb, trees, lift=.55, fall=.75, to=None, down=DOWN):
        """`to`: a point that the strand is combed to over the head (a braid, a bun); it ends there, one on the other."""
        hs = self.hs
        d = (n * lift + comb * .8).normalized()
        q = p + n * .001
        out, st, sub = [q], L / seg, 3
        for i in range(seg * sub):
            f = i / (seg * sub)
            if to is None:
                d = (d * (1 - stiff) + (down * fall + comb * .35 * (1 - f)) * stiff).normalized()
            else:
                gap = to - q
                pull = min(.75, .12 + 1.1 * f + (.4 if gap.length < .03 * hs else 0))
                d = (d * (1 - pull) + (gap.normalized() if gap.length > .008 * hs else DOWN) * pull).normalized()
            q = self.push(q + d * st / sub, off * min(1, .25 + f * 4), trees)
            if (i + 1) % sub == 0:
                out.append(q.copy())
        for _ in range(2):                      # no kinks where a strand meets the collar
            out = [out[0]] + [out[i] * .5 + (out[i - 1] + out[i + 1]) * .25 for i in range(1, seg)] + [out[-1]]
        for i in range(1, len(out)):
            f = i / seg
            t = (out[min(i + 1, seg)] - out[i - 1]).normalized()
            o = self.out(out[i])
            s = t.cross(o).normalized()
            a, amp = ph + f * L / (wl * hs) * 2 * math.pi, curl * hs * min(1, f * 2.2)
            out[i] = out[i] + s * amp * math.cos(a) + o * amp * (.55 + .55 * math.sin(a))
        return out

    def sample(self, polys, weight, n, mind):
        """Up to `n` points on the polygons, `mind` apart: position, normal, canonical position."""
        a = np.array([self.area(q) for q in polys]) * weight
        a /= a.sum()
        out, tries = [], 0
        while len(out) < n and tries < n * 30:
            tries += 1
            q = polys[self.R.choice(len(a), p=a)][:3]
            s, t = self.R.random(2)
            if s + t > 1:
                s, t = 1 - s, 1 - t
            w = np.array([1 - s - t, s, t])
            p = Vector(w @ self.v[list(q)])
            if all((p - o[0]).length > mind * self.hs for o in out):
                out.append((p, Vector(w @ self.nrm[list(q)]).normalized(), w @ self.own[list(q)]))
        return out

    def area(self, q) -> float:
        a = self.v[list(q)]
        return float(sum(np.linalg.norm(np.cross(a[i] - a[0], a[i + 1] - a[0])) / 2 for i in range(1, len(q) - 1)))

    def centre(self, q):
        return self.own[list(q)].mean(0)

    # ---- hair
    def off_the_eyes(self, s: list) -> list:
        """A strand of the fringe ends at the brows (recipe hair "eyes_free")."""
        for i, p in enumerate(s):
            x, y, z = np.array(p - Vector(self.k0)) / self.k
            if abs(x) < .058 and y < -.055 and z < 1.694 + .10 * max(0.0, .03 - abs(x)):
                return s[:i]
        return s

    def by_the_ear(self, s: list, side: str) -> bool:
        """Does a strand pass over this ear?"""
        k = 1 if side == "l" else -1
        for p in s:
            x, y, z = np.array(p - Vector(self.k0)) / self.k
            if x * k > .068 and -.035 < y < .040 and 1.625 < z < 1.700:
                return True
        return False

    def tucked(self, p, n, L, h: dict, trees: list) -> list:
        """A strand laid over the head to a place behind the ear, from where it hangs."""
        R, k = self.R, 1 if h["ear_free"] == "l" else -1
        at = Vector(self.k * [k * R.uniform(.074, .082), R.uniform(.056, .088), R.uniform(1.680, 1.712)] + self.k0)
        a = self.strand(p, n, (at - p).length * 1.06, 5, R.uniform(.002, .006) * self.hs, .001, .1, 0, .30, Vector((k * .5, .8, -.3)).normalized(), trees, lift=.03, fall=.30, to=at)
        b = self.strand(a[-1], self.out(a[-1]), max(L - (at - p).length, .10 * self.hs), 7, R.uniform(.003, .012) * self.hs, R.uniform(.0015, .0045) * h["curl"], R.uniform(.075, .12),
                        R.uniform(0, 6.28), .45, Vector((k * .15, .25, -.9)).normalized(), trees, lift=.05, fall=1.2)
        return a + b[1:]

    def rim(self, c) -> float:
        """How deep in the hair a place lies that grows round a bald crown (metres, below 0 it is bare): the crown is round, and at the
        temple the hair stands back to recipe hair "temple" (y before the ear) and farther the higher it grows."""
        x, y, z = c
        s = 2.1 if x > 0 else 0
        z = z + self.rec.get("skin", {}).get("hairline", 0)
        a, b = CROWN[2] - (z - CROWN[1]), CROWN[2] - (CROWN[0] - y)
        crown = math.hypot(max(a, 0), max(b, 0)) + min(max(a, b), 0) - CROWN[2] + .003 * math.sin(95 * y + s) + .002 * math.sin(230 * y + 2 * s)
        front = y - self.rec["hair"]["temple"] - .8 * (z - 1.69) + .003 * math.sin(170 * z + s) + .002 * math.sin(390 * z + 2 * s)
        return min(crown, front)

    def scalp(self, c) -> bool:
        x, y, z = c
        ax, bald = abs(x), self.rec.get("skin", {}).get("bald", 0)
        z = z + self.rec.get("skin", {}).get("hairline", 0)
        if ax > .082 and -.02 < y < .05 and z < 1.675:
            return False
        if bald and self.rec["hair"].get("temple") is not None:
            return self.rim(c) > 0 and z > (1.678 if y < .045 else 1.60)
        if bald and z > 1.735 and y < .065:
            return False
        if self.rec.get("hair", {}).get("style") == "combed" and -.06 < y < -.005:
            return z > float(np.interp(y, [-.06, -.005], [1.738 - (.02 if ax > .055 else 0), 1.690]))
        if y < -.03:
            return z > 1.738 - (.02 if ax > .055 else 0)
        if y < .045:
            return z > 1.690 - (.8 * max(0, y + .01) if self.rec.get("hair", {}).get("style") == "combed" else 0)
        return z > 1.60

    def hair(self) -> None:
        h = {"style": "loose", "length": 1.0, "amount": 1.0, "part": .012, "wide": 1.0, "curl": 1.0, **self.rec.get("hair", {})}
        style, R, hs = h["style"], self.R, self.hs
        if style == "none":
            return
        trees = [self.skin, *self.cloth]
        if style == "covered":                  # a few wisps that slip out at the temples
            veil = [tree(co(self.lo[g["name"]]), [q.vertices[:] for q in self.lo[g["name"]].data.polygons]) for g in self.rec["garments"] if g["kind"] == "kerchief"]

            def grow(polys, want, mind, length, wide, fall, lift, comb) -> None:
                left = int(want * h["amount"])
                for p, n, c in self.sample(polys, np.ones(len(polys)), left * 4, mind):
                    if not left:
                        break
                    q = self.strand(p, n, length * hs * R.uniform(.6, 1.2), 8, R.uniform(.0015, .0045) * hs, R.uniform(.001, .005) * h["curl"], R.uniform(.05, .09), R.uniform(0, 6.28), .30,
                                    comb(math.copysign(1, c[0] - h["part"])), [self.skin], lift=lift, fall=fall)
                    if any(self.pierces(q, t) for t in veil):
                        continue
                    left -= 1
                    self.card(q, wide * hs * R.uniform(.6, 1.2), cell("hair", 3 + R.integers(0, 3)) if wide < .012 else cell("hair", R.integers(0, 4)), lambda i, q=q: self.out(q[i]), cols=2, arc=.1,
                              flip=R.random() < .5)
            at = [(q, self.centre(q)) for q in self.near]
            grow([q for q, c in at if c[1] < -.02 and self.scalp(c) and c[2] < 1.775], 120, .004, .075, .016, .25, .05, lambda s: Vector((s * 1.0, .45, -.10)).normalized())
            grow([q for q, c in at if .050 < abs(c[0]) < .078 and -.080 < c[1] < -.035 and 1.695 < c[2] < 1.725], 14, .0015, .085 * h["length"], .010, .75, .2, lambda s: Vector((s * .2, -.1, -1)))
            return
        rim = h.get("temple") is not None and bool(self.rec.get("skin", {}).get("bald"))
        polys = [q for q in self.near if self.scalp(self.centre(q)) or rim and any(self.scalp(self.own[i]) for i in q)]
        if h.get("front"):                      # under a hood: none at the nape, where it would come through the cloth when the head hangs
            polys = [q for q in polys if self.centre(q)[1] < .015]
        if h.get("nape"):                       # below a bandaged skull: only what hangs out at the back
            polys = [q for q in polys if (lambda c: c[1] > .02 and c[2] < 1.655)(self.centre(q))]
        one = np.ones(len(polys))
        part = h["part"]

        def comb(c):
            s = 1 if c[0] > part else -1
            if style == "combed":
                return Vector((s * .35, .95, -.35 if c[1] > .03 else .05)).normalized()
            if h.get("bowed") and c[1] < -.005:   # a curtain that opens in the middle, the face stays to be seen
                return Vector((s * 1.1, .05, -.35)).normalized()
            if self.long:                       # it hangs by its own weight, close to head and neck
                return Vector((s * (.55 if c[1] < 0 else .30), .30, -.65)).normalized()
            if rim:                             # what is left at the sides lies back and down
                return Vector((s * .30, .30, -.75)).normalized()
            if style == "short":
                return Vector((s * .45, -.15 if c[1] < -.02 else .3, -.6)).normalized()
            if c[1] < 0:
                return Vector((s * 1.0, .35, -.2)).normalized()
            return Vector((s * .8, .35, -.5)).normalized() if c[1] < .05 else Vector((s * .25, .5, -.8)).normalized()
        knot = Vector(self.k * [0, .097, 1.632] + self.k0) if style == "combed" else None
        layers = {"loose": ((95, .0125, .15, .034, (.003, .009)), (105, .011, .155, .030, (.009, .018)), (70, .012, .13, .020, (.012, .019))),
                  "short": ((150, .0100, .060, .026, (.002, .006)), (170, .0090, .058, .022, (.005, .011)), (90, .010, .050, .014, (.008, .013))),
                  "combed": ((120, .0110, .15, .030, (.002, .004)), (120, .0100, .15, .024, (.004, .007)), (60, .012, .14, .012, (.006, .009)))}[style]
        for num, mind, l0, wd, off in layers:
            for p, n, c in self.sample(polys, one, int(num * h["amount"]), mind):
                if h.get("bowed") and c[1] < -.035 and abs(c[0] - part) < .024:
                    continue
                if rim and not self.scalp(c):
                    continue
                deep = float(ss(.002, .024, self.rim(c))) if rim else 1.0         # toward a bald crown and at the temples: thinner and shorter
                top = max(0, min(1, (c[2] - 1.66) / .12))
                L = (l0 + (.05 * top if style == "loose" else .012 * top)) * hs * R.uniform(.8, 1.2) * h["length"]
                if style == "combed":           # round the head to where the braid or bun begins
                    gap = (knot - p).length
                    L = (gap * (1 + .35 * min(1, gap / (.20 * hs))) + .012 * hs) * R.uniform(.96, 1.04)
                if rim and h["length"] < 1 and c[1] < .015:        # before the ear: single thin locks that end at different heights, no flap
                    deep, L = deep * .4, L * R.uniform(.45, 1.05)
                L *= .55 + .45 * deep
                stoop = math.radians(h.get("bowed", 0)) if c[1] < -.005 else 0
                L *= 1 if stoop or not h.get("bowed") else h.get("back", 1)
                s = self.strand(p, n, L, 11 if style != "short" else 6, R.uniform(*off) * hs, R.uniform(.0015, .0045) * h["curl"] * (.4 if style == "combed" else 1), R.uniform(.075, .12),
                                R.uniform(0, 6.28), .30 if not self.long else .40, comb(c), trees, lift=.10 if self.long else .28 if style == "loose" else .15 if knot is None else .04,
                                fall=1.1 if self.long else .75 if style != "combed" else .30, to=knot,
                                down=Vector((0, -math.sin(stoop), -math.cos(stoop))) if stoop else DOWN)
                if h.get("eyes_free") and len(s := self.off_the_eyes(whole := s)) < (3 if h["eyes_free"] != "bare" else len(whole)):
                    continue                    # "bare": no fringe at all, the forehead stays open
                if h.get("ear_free") and self.by_the_ear(s, h["ear_free"]):
                    if not h.get("tuck") or self.by_the_ear(s := self.tucked(p, n, L, h, trees), h["ear_free"]):
                        continue
                tw = R.normal(0, .35 if style != "combed" else .12)
                self.card(s, wd * hs * R.uniform(.75, 1.2) * h["wide"] * (.18 + .82 * deep), cell("hair", R.integers(0, 6)),
                          lambda i, s=s, tw=tw: (self.out(s[i]) + tw * i / 11 * self.out(s[i]).cross(Vector((0, 0, 1)))).normalized(), flip=R.random() < .5,
                          tipw=((.9 if not self.long else .35) if knot is None else .45) if not rim else .30 + .25 * deep, rootw=.8 if not rim else .35 + .45 * deep, bones=self.falls if self.long and not stoop else None)
        if rim:                                 # single hairs where the skin begins
            for p, n, c in self.sample(polys, one, int(1500 * h["amount"]), .0016):
                e = self.rim(c)
                if not -.005 < e < .016 or not self.scalp(np.array(c) + (0, .005, -.005)):
                    continue
                s = self.strand(p, n, layers[0][2] * hs * R.uniform(.35, .75) * h["length"], 5, R.uniform(.001, .004) * hs, R.uniform(.001, .003) * h["curl"], R.uniform(.04, .08), R.uniform(0, 6.28), .30, comb(c), trees, lift=.06, fall=.75)
                self.card(s, R.uniform(.0018, .0038) * hs, cell("beard", 3 + R.integers(0, 3)), lambda i, s=s: self.out(s[i]), cols=2, arc=0, rootw=.5, tipw=.25, flip=R.random() < .5)
        if h.get("tuck"):                       # the side of the head above the free ear
            k = 1 if h["ear_free"] == "l" else -1
            side = [q for q in self.near if (lambda c: c[0] * k > .04 and -.058 < c[1] < .030 and 1.706 < c[2] < 1.748)(self.centre(q))]
            for p, n, c in self.sample(side, np.ones(len(side)), h["tuck"], .007):
                s = self.tucked(p, n, layers[0][2] * hs * R.uniform(.7, 1.1) * h["length"], h, trees)
                if not self.by_the_ear(s, h["ear_free"]):
                    self.card(s, .026 * hs * R.uniform(.75, 1.2) * h["wide"], cell("hair", R.integers(0, 6)), lambda i, s=s: self.out(s[i]), cols=2, arc=.1, flip=R.random() < .5, tipw=.35, bones=self.falls)
        # thin strands over the parting, so that no bare scalp shows from the front
        fp = [q for q in polys if abs(self.centre(q)[0] - part) < .022 and self.centre(q)[1] < .02]
        for p, n, c in self.sample(fp, np.ones(len(fp)), 46, .005) if fp else []:
            s = self.strand(p, n, layers[0][2] * hs * R.uniform(.8, 1.15) * h["length"] * (.22 if h.get("bowed") else 1) if knot is None else (knot - p).length * 1.38, 11, R.uniform(.002, .006) * hs, R.uniform(.001, .003), R.uniform(.075, .12), R.uniform(0, 6.28), .30, comb(c), trees, lift=.1 if knot is None else .03,
                            fall=.75 if style != "combed" else .30, to=knot)
            if h.get("eyes_free") and len(s := self.off_the_eyes(whole := s)) < (3 if h["eyes_free"] != "bare" else len(whole)):
                continue
            if h.get("ear_free") and self.by_the_ear(s, h["ear_free"]):
                continue
            self.card(s, .020 * hs * R.uniform(.7, 1.2), cell("hair", R.integers(0, 6)), lambda i, s=s: self.out(s[i]), flip=R.random() < .5, bones=self.falls if self.long else None)
        if h.get("plait"):
            self.plait(h["plait"])
        if knot is not None:                    # what slips out of the comb: at the temples, over the ears and in the nape
            rim = [q for q in self.near if self.scalp(self.centre(q)) and (lambda c: c[1] < -.01 and c[2] < 1.752 or c[1] < .06 and c[2] < 1.70 or c[1] >= .06 and c[2] < 1.635)(self.centre(q))]
            for p, n, c in self.sample(rim, np.ones(len(rim)), int(44 * h["amount"]), .004):
                s = math.copysign(1, c[0])
                q = self.strand(p, n, hs * R.uniform(.030, .095), 8, R.uniform(.003, .008) * hs, R.uniform(.002, .006) * h["curl"], R.uniform(.04, .08), R.uniform(0, 6.28), .30,
                                Vector((s * .5, .25 if c[1] < .03 else .05, -.8)).normalized(), [self.skin], lift=.55, fall=.45)
                self.card(q, .007 * hs * R.uniform(.6, 1.4), cell("hair", 3 + R.integers(0, 3)), lambda i, q=q: self.out(q[i]), cols=2, arc=.1, flip=R.random() < .5)
        if h.get("braid"):
            self.braid(h)

    def hangs(self, top, down, off, n=36) -> list:
        """A line from `top` that falls by `down` and lies on what is worn there."""
        q = [top + down * (i / (n - 1)) for i in range(n)]
        for _ in range(3):
            q = [q[0]] + [self.push(p, off, [self.skin, *self.cloth]) for p in q[1:]]
            for _ in range(3):
                q = [q[0]] + [q[i] * .5 + (q[i - 1] + q[i + 1]) * .25 for i in range(1, n - 1)] + [q[-1]]
        return q

    def plait(self, e) -> None:
        """A thin plait from the temple down before the shoulder."""
        k, hs = 1 if e.get("side", "r") == "l" else -1, self.hs
        top = Vector(self.k * [.081 * k, -.028, 1.700] + self.k0)
        L, r = e.get("length", .34), e.get("thick", .0075) * hs
        path = self.paths["plait"] = self.hangs(top, Vector((.012 * k, -.030, -L)), r * 1.6, 44)
        n = len(path)
        for j in range(3):
            c, nn = [], []
            for i, p in enumerate(path):
                f = i / (n - 1)
                t = (path[min(i + 1, n - 1)] - path[max(i - 1, 0)]).normalized()
                o = Vector((.35 * k, -1, .1)).normalized()
                s = t.cross(o).normalized()
                a = 2 * math.pi * (f * L / (.044 * hs) + j / 3)
                w = r * (1 - .35 * f) * float(ss(0, .06, f) * .7 + .3)
                c.append(p + s * math.sin(a) * w * .95 + o * math.sin(2 * a) * w * .45)
                nn.append((o + s * math.sin(a) * .5).normalized())
            for side in (-1, 1):
                self.card(c, r * 1.6, cell("hair", j), lambda i, nn=nn, side=side: nn[i] * side, cols=3, arc=.7, rootw=1, tipw=.6, bones=self.falls)
        for _ in range(7):
            e_, a = path[-1], self.R.uniform(0, 6.28)
            d = Vector((math.cos(a) * .3, -.1 + math.sin(a) * .2, -1)).normalized()
            q = [e_ + Vector((0, 0, .004))] + [e_ + d * .016 * hs * i for i in (1, 2, 3)]
            self.card(q, .010 * hs, cell("beard", self.R.integers(0, 6)), lambda i: Vector((math.cos(a) * .4, -1, 0)).normalized(), cols=2, arc=0, bones=self.falls)

    def braid(self, h) -> None:
        """A plait of three from the nape down the back, on whatever is worn there."""
        hs, L = self.hs, h["braid"]
        r = h.get("braid_thick", .017) * hs
        top = Vector(self.k * [0, .100, 1.625] + self.k0)
        path, q = [top], top.copy()
        while (path[-1] - top).length < L:
            q = q + Vector((h.get("braid_side", .0) * .01, .001, -.01))
            q = self.push(q, r * .8, [self.skin, *self.cloth])
            path.append(q.copy())
        for _ in range(3):
            path = [path[0]] + [path[i] * .5 + (path[i - 1] + path[i + 1]) * .25 for i in range(1, len(path) - 1)] + [path[-1]]
        g = self.lo[next(x["name"] for x in self.rec["garments"] if x["kind"] == "dress")]
        gv = co(g)
        names = {x.index: x.name for x in g.vertex_groups}

        def bones(p):
            t = max(0.0, min(1.0, (top.z - p.z) / .10))
            k = int(np.argmin(np.linalg.norm(gv - np.array(p), axis=1)))
            w = {names[x.group]: x.weight * t for x in g.data.vertices[k].groups if names[x.group] in self.P.names}
            w["Head"] = w.get("Head", 0) + (1 - t) * .4
            w["neck_01"] = w.get("neck_01", 0) + (1 - t) * .6
            return w
        n = len(path)
        turns = L / (.055 * hs)
        for k in range(3):
            c, nn = [], []
            for i, p in enumerate(path):
                f = i / (n - 1)
                t = (path[min(i + 1, n - 1)] - path[max(i - 1, 0)]).normalized()
                o = Vector((0, 1, .1)).normalized()
                s = t.cross(o).normalized()
                a = 2 * math.pi * (f * turns + k / 3)
                w = r * (1 - .45 * f)
                c.append(p + s * math.sin(a) * w * .95 + o * math.sin(2 * a) * w * .42)
                nn.append((o * 1.0 + s * math.sin(a) * .5).normalized())
            for side in (-1, 1):                # a round lock: front and back
                self.card(c, r * 1.55, cell("hair", k), lambda i, nn=nn, side=side: nn[i] * side, cols=4, arc=.75, rootw=1, tipw=.55, bones=bones)
        for _ in range(9):                      # the loose end
            e, a = path[-1], self.R.uniform(0, 6.28)
            d = Vector((math.cos(a) * .35, math.sin(a) * .2 + .1, -1)).normalized()
            q = [e + Vector((0, .002, .004))] + [e + d * .022 * hs * i for i in (1, 2, 3)]
            self.card(q, .012 * hs, cell("beard", self.R.integers(0, 6)), lambda i: Vector((math.cos(a) * .4, 1, 0)).normalized(), cols=2, arc=0, bones=bones)

    # ---- beard
    @staticmethod
    def bearded(c) -> float:
        x, y, z = c
        ax = abs(x)
        if y > .012 or z > 1.665 or z < 1.532 or (abs(z - 1.5985) < .0065 and ax < .024 and y < -.085):
            return 0
        if 1.604 < z < 1.619:
            return 3.2 if ax < .036 and y < -.075 else (1 if ax > .052 else 0)
        if z <= 1.604:
            return 1.2
        return .8 if ax > .060 and y > -.055 else 0

    def beard(self) -> None:
        b = self.rec.get("beard")
        if not b:
            return
        b = {"length": 1.0, "chin": 1.0, "amount": 1.0, "moustache": 1.0, "wide": 1.0, **b}      # a short beard of wide strips looks like scales
        R, hs = self.R, self.hs
        polys = [q for q in self.near if self.bearded(self.centre(q)) > 0]
        if b.get("shaved"):                     # chin and cheeks: only the moustache is left
            polys = [q for q in polys if (lambda c: c[2] > 1.604 and c[1] < -.07 and abs(c[0]) < .04)(self.centre(q))]
        weight = np.array([self.bearded(self.centre(q)) for q in polys])
        for k, (x0, x1, long) in enumerate(b.get("locks", [])):
            top = self.on_face(x0, 1.556)[0]
            self.paths[k] = self.hangs(top, Vector((x1 - x0, -.012, -long)), .013 * hs)
        ties = {(e["lock"], e["at"]) for e in self.rec.get("gear", []) if e["kind"] == "find"}
        for layer, (num, mind) in enumerate(((230, .0045), (260, .0036))):
            for p, n, c in self.sample(polys, weight, int(num * b["amount"]), mind):
                ax, s = abs(c[0]), math.copysign(1, c[0])
                mous = c[2] > 1.604 and c[1] < -.07 and ax < .04
                chin = math.exp(-(ax / .035) ** 2) * (c[1] < -.04)
                L = (.030 + .036 * chin * (c[2] < 1.60) * b["chin"]) * R.uniform(.75, 1.25) * b["length"] if not mous else R.uniform(.018, .028) * b["moustache"]
                if c[2] > 1.62:
                    L *= .7
                d = Vector((s * (.25 + ax * 22), -.25, -.75)) if mous else Vector((-s * .10, -.35 if c[1] < -.05 else -.12, -1))
                if mous and b.get("fine"):                 # seen from close: several thin strands instead of one that ends in a point at the lip
                    for _ in range(3):
                        at = p + Vector((R.normal(0, .0022), 0, R.normal(0, .0012))) * hs
                        way = (d + Vector((R.normal(0, .16), 0, 0))).normalized()
                        q = self.strand(at, n, L * R.uniform(.7, 1.25) * hs, 4, R.uniform(.001, .0035) * hs, R.uniform(.0008, .0022), R.uniform(.03, .05), R.uniform(0, 6.28), .33, way, (self.skin,))
                        self.card(q, R.uniform(.0034, .0056) * hs, cell("beard", 3 + R.integers(0, 3)),
                                  lambda i, q=q, n=n: (n * .6 + self.out(q[i]) * .6).normalized(), cols=2, arc=0, rootw=.8, flip=R.random() < .5)
                    continue
                if b.get("cheeks") == "fine" and not mous:             # seen from the side a strip as wide as a finger is a patch
                    for _ in range(3 if L < .018 else 2):
                        at = p + Vector((R.normal(0, .0012), R.normal(0, .0036), R.normal(0, .0036))) * hs
                        way = (d + Vector((R.normal(0, .10), R.normal(0, .22), 0))).normalized()
                        q = self.strand(at, n, L * R.uniform(.7, 1.4) * hs, 2 if L < .022 else 3 if L < .045 else 5, (R.uniform(.001, .004) + .003 * layer) * hs, R.uniform(.0008, .0022), R.uniform(.03, .05), R.uniform(0, 6.28), .33, way, (self.skin,))
                        self.card(q, R.uniform(.0021, .0040) * (1 + 12 * L) * hs, cell("beard", R.integers(0, 6)),
                                  lambda i, q=q, n=n: (n * .6 + self.out(q[i]) * .6).normalized(), cols=2, arc=0, rootw=.6, tipw=.30, flip=R.random() < .5)
                    continue
                if b.get("locks") and not mous and c[2] < 1.612:
                    self.long_strand(p, c, b, ties, layer)
                    continue
                q = self.strand(p, n, L * hs, 4, (R.uniform(.001, .004) + .004 * layer * (not mous) + .0015 * mous) * hs, R.uniform(.0008, .0022), R.uniform(.03, .05), R.uniform(0, 6.28), .33,
                                d.normalized(), (self.skin,))
                tw = R.normal(0, .4)
                self.card(q, (R.uniform(.011, .016) if not mous else R.uniform(.007, .010)) * b["wide"] * hs, cell("beard", R.integers(0, 6)),
                          lambda i, q=q, n=n, tw=tw: (n * .6 + self.out(q[i]) * .6 + tw * i / 4 * n.cross(Vector((0, 0, 1)))).normalized(), cols=2, arc=0, rootw=1 if b["wide"] == 1 else .35, flip=R.random() < .5)

    def long_strand(self, p, c, b, ties, layer) -> None:
        """One strand of a long beard: it joins the nearest of the locks and thins out along it."""
        R, hs, ax = self.R, self.hs, abs(c[0])
        locks = b["locks"]
        k = int(np.argmin([abs(c[0] * .72 - q[0]) + abs(R.normal(0, .009)) for q in locks]))
        path = self.paths[k]
        m = len(path)
        far = R.beta(2.6, 1.5) * (.92 if ax < .035 else .62 if ax < .055 else .40) + .08
        way, turn, wide, wave = R.uniform(0, 6.28), R.uniform(-2.5, 2.5), R.uniform(.25, 1.0), R.uniform(0, 6.28)
        gap = p - path[0]
        seg = max(4, int(3 + far * 8))
        q = [p.copy()]
        for i in range(1, seg + 1):
            t = far * i / seg
            a = t * (m - 1)
            j = min(int(a), m - 2)
            at = path[j].lerp(path[j + 1], a - j)
            tie = min([abs(t - w) for l, w in ties if l == k] or [1.0])
            r = (.021 * (1 - .72 * t) * float(ss(0, .16, t)) * (1 - .80 * math.exp(-(tie / .045) ** 2)) + .002) * hs * wide
            an = way + turn * t
            at = at + Vector((math.cos(an) * r + (.0024 * math.sin(15 * t + wave) + .0016 * math.sin(31 * t + 2 * wave)) * hs * (1 - math.exp(-(tie / .05) ** 2)), -abs(math.sin(an)) * r * .8, 0)) + gap * float(1 - ss(0, .34, t))
            q.append(self.push(at, (.0015 + .003 * layer) * hs, [self.skin, *self.cloth]))
        tw = R.normal(0, .4)
        fine = R.random() < .35                  # a few hairs by themselves, or a whole lock
        self.card(q, (R.uniform(.005, .008) if fine else R.uniform(.015, .023)) * hs * b["wide"], cell("beard", 3 + R.integers(0, 3)) if fine else cell("hair", 1 + R.integers(0, 5)),
                  lambda i, q=q, tw=tw: (Vector((math.cos(way) * .5, -1, .15)) * .8 + self.out(q[i]) * .3 + Vector((tw * i / seg, 0, 0))).normalized(), cols=2, arc=0, rootw=.55, tipw=.30, flip=R.random() < .5,
                  bones=self.falls)

    def finds(self) -> None:
        """What he has knotted into the hair, brought from the bench (mantle.py) to its place on the lock."""
        for o in self.lo.values():
            if "find" not in o:
                continue
            e = self.rec["gear"][o["find"]]
            path = self.paths[e["lock"]]
            i = max(1, min(len(path) - 2, int(round(e["at"] * (len(path) - 1)))))
            up = (path[i - 1] - path[i + 1]).normalized()
            out = Vector((0, -1, .1))
            out = (out - up * out.dot(up)).normalized()
            side = (-out).cross(up).normalized()
            x = co(o) - mantle.bench(o["find"])
            setco(o, np.array(path[i] + out * .002 * self.hs) + x @ np.array([side, -out, up]))
            o.vertex_groups.clear()
            w, W = self.falls(path[i]), np.zeros((len(x), len(self.P.names)))
            for n, k in w.items():
                W[:, self.P.names.index(n)] = k
            weights(o, self.P.names, W)

    # ---- brows, lashes, eyes
    def brow_drop(self, s: int, most: float) -> float:
        """How much lower than on the first villager this side's brow sits, so that its middle is at most `most` of the way from eye to chin
        above the eye: a face with a high forehead would carry it there, off the bone."""
        eye = self.eye["l" if s > 0 else "r"][2]
        chin = self.v[(abs(self.own[:, 0]) < .012) & (self.own[:, 1] < -.03) & (self.own[:, 2] > 1.52) & (self.own[:, 2] < 1.62)][:, 2].min()
        for down in np.arange(0, .03, .0005):
            c, _ = self.on_face(s * .030, 1.6995 - down)
            if c is not None and c.z - eye <= most * (eye - chin):
                return float(down)
        return .03

    def brows(self) -> None:
        b = {"amount": 260, "thick": 1.0, "lift": 0.0, "uneven": .0018, "long": 1.0, "up": .70, "most": .185, **self.rec.get("brows", {})}
        R, hs = self.R, self.hs
        for s in (1, -1):
            drop = self.brow_drop(s, b["most"])
            print("brow lower by", round(drop, 4))
            for _ in range(b["amount"]):
                f = R.random() ** .9
                z = 1.6945 - drop + b["lift"] + .0050 * math.sin(min(f / .62, 1) * math.pi / 2) - .0085 * max(0, f - .62) / .38 + R.normal(0, .0021 * b["thick"]) * (1.15 - .7 * f) + (b["uneven"] if s < 0 else 0)
                c, n = self.on_face(s * (.010 + .041 * f), z)
                if c is None:
                    continue
                L = R.uniform(.006, .011) * (1 - .3 * f) * hs * b["long"]
                d = Vector((s * (.35 + .75 * f), -.18, b["up"] - (b["up"] + .30) * f + R.normal(0, .18))).normalized()
                q = [c + n * .0002]
                for _ in range(2):
                    d = (d - n * d.dot(n) * .75 + n * .12).normalized()
                    q.append(self.push(q[-1] + d * L / 2, .0008 * hs, (self.skin,)))
                self.ribbon(q, R.uniform(.00045, .0008) * hs, "brow", lambda i, n=n: n, tipw=.08, rootw=.5)

    def lashes(self) -> None:
        R, hs, long = self.R, self.hs, self.rec.get("lashes", 1.0)
        for s in "lr":
            c, q = self.eye[s], self.lash[s]
            xs = np.sort(q[:, 0])
            a, b = xs[2], xs[-3]
            root, tip = [], []
            for x in np.linspace(a, b, 9):
                m = q[abs(q[:, 0] - x) < (b - a) / 8]
                i = m[:, 1].argsort()
                tip.append(m[i[:2]].mean(0))
                root.append(m[i[-2:]].mean(0))
            root = np.array(root)
            pr = [np.polyfit(root[:, 0] - c[0], root[:, k], 4) for k in (1, 2)]
            for x in np.linspace(a, b, 46) + R.normal(0, .0003, 46):
                r = Vector((x, np.polyval(pr[0], x - c[0]), np.polyval(pr[1], x - c[0])))
                L = .0070 * hs * long * R.uniform(.7, 1.1)
                d = Vector(((x - c[0]) / (.015 * hs) * .45 + R.normal(0, .1), -1, .05)).normalized()
                self.ribbon([r, r + d * L * .5, r + d * L * .9 + Vector((0, 0, L * .30))], .00042 * hs, "lash", lambda i: Vector((0, -.35, 1)).normalized(), tipw=.15)

    def eyes(self) -> None:
        e = {"off": 1.0, "size": .987, **self.rec.get("eyes", {})}
        rows, nn = [0, .16, .30, .40, .47, .56, .75, 1.0, 1.3, 1.6], 24
        V, F, N = self.V, self.F, self.N
        for s in e.get("only", "lr"):
            c, r, a = Vector(self.eye[s]), self.eye_r[s] * e["size"], len(V)
            cu, cv, cr = BLIND if e.get("blind") in (s, "both") else EYE
            yaw = (.035 if s == "l" else -.02) * e["off"]
            M = Matrix.Rotation(yaw, 3, "Z") @ Matrix.Rotation(-.02, 3, "X")
            for k, th in enumerate(rows):
                for j in range(nn if k else 1):
                    ph = 2 * math.pi * j / nn
                    d = Vector((math.sin(th) * math.cos(ph), -math.cos(th), math.sin(th) * math.sin(ph)))
                    V.append(c + Vector((0, .0004, 0)) + M @ (d * r * (1 + .045 * max(0, 1 - (th / .47) ** 2))))
                    N.append(M @ d)
                    self.UV.append((cu + cr * th / 1.6 * math.cos(ph), cv + cr * th / 1.6 * math.sin(ph)))
                    self.W.append({"Head": 1.0})
            ix = lambda k, j: a if k == 0 else a + 1 + (k - 1) * nn + j % nn
            for k in range(len(rows) - 1):
                for j in range(nn):
                    q = [ix(k, j), ix(k, j + 1), ix(k + 1, j + 1), ix(k + 1, j)]
                    q = [q[0], q[2], q[3]] if k == 0 else q
                    F.append(tuple(q) if (V[q[1]] - V[q[0]]).cross(V[q[2]] - V[q[0]]).dot(N[q[-1]]) > 0 else tuple(q[::-1]))

    def under_covers(self) -> None:
        """No strand comes through a headcloth or a helmet: whatever would is laid just below it."""
        names = [g["name"] for g in self.rec["garments"] if g["kind"] == "kerchief"] + [n for n in self.lo if n in ("gear_helm", "gear_hat", "gear_linen")]
        moved = 0
        for t in (tree(co(self.lo[n]), [q.vertices[:] for q in self.lo[n].data.polygons]) for n in names):
            for i, p in enumerate(self.V):
                d = p - self.C
                hit, _, _, far = t.ray_cast(self.C, d.normalized())
                if hit is None or d.length < far - .009 * self.hs:
                    continue
                skin, _, _, r = self.skin.ray_cast(self.C, d.normalized())
                low = r - .004 * self.hs if skin is not None else 0.0     # (into the scalp, where the cloth lies tight)
                self.V[i] = self.C + d.normalized() * max(low, far - .011 * self.hs)
                moved += 1
            # a long flat strand between two such points can still cut through a round crown: it goes
            keep = []
            for f in self.F:
                q = [self.V[i] for i in f]
                mid = [sum(q, 0 * q[0]) / len(q)] + [(a + b) / 2 for a, b in zip(q, q[1:] + q[:1])]
                for p in mid:
                    d = p - self.C
                    hit, _, _, far = t.ray_cast(self.C, d.normalized())
                    if hit is not None and d.length > far - .005 * self.hs:
                        break
                else:
                    keep.append(f)
            print("strands cut", len(self.F) - len(keep))
            self.F[:] = keep
        if names:
            print("laid under", names, moved)

    def run(self) -> None:
        count, last = {}, 0
        for n in ("hair", "beard", "brows", "lashes", "eyes"):
            getattr(self, n)()
            if n == "hair":
                self.under_covers()
            count[n] = sum(len(f) - 2 for f in self.F[last:])
            last = len(self.F)
        o = obj("head_extras", [v[:] for v in self.V], self.F)
        uv = o.data.uv_layers.new(name="uv")
        li = np.empty(len(o.data.loops), int)
        o.data.loops.foreach_get("vertex_index", li)
        uv.data.foreach_set("uv", np.array(self.UV)[li].ravel().astype(np.float32))
        o.data.normals_split_custom_set_from_vertices([tuple(n) for n in self.N])
        M = np.zeros((len(self.V), len(self.P.names)))
        for i, w in enumerate(self.W):
            for n, x in w.items():
                M[i, self.P.names.index(n)] += x
        weights(o, self.P.names, top4(M))
        o["part"], o["hi"], o["mat"], o["tint_a"], o["tint_b"] = "extras", 0, "hair", 0, 0
        self.finds()
        if self.rec.get("straw"):
            import straw
            straw.tufts(self)
        if self.rec.get("fur"):
            import beast
            beast.fur(self)
        if mantle.has(self.rec):
            mantle.Fleece(self).add()
        print("triangles", count)
        bpy.ops.wm.save_as_mainfile(filepath=str(self.d / "all.blend"))


if __name__ == "__main__":
    Head(recipe(sys.argv[1])).run()
