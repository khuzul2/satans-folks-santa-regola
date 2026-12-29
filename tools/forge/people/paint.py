"""Step 7: colour, relief, roughness and class mask of every part, painted per texel in the parts' own coordinates. Writes <work>/tex.npz.

Skin is painted in the first villager's coordinates (base.canon), so a face carries its creases, lips and stubble wherever the person's own
face has them. Cloth is painted on the flat garment, before it fell into folds. Mask: r cloth (gain / 6), g bare skin, b leather, a tone.
"""
import sys
import time

from base import *

from scipy.spatial import cKDTree

from noise3 import cells, combed, fbm, lerp, value

NOSE = (0.003, -0.128, 1.623)          # canonical
LIP_Z = 1.5985


def rgb(c) -> np.ndarray:
    return np.array([int(c[i:i + 2], 16) for i in (1, 3, 5)], np.float32) / 255


def sm(a, b, x):
    return ss(a, b, x).astype(np.float32)


def lines(q, width):
    """1 on every whole-and-a-half of q, falling off within `width` of the spacing."""
    return np.clip(1 - abs(q - np.floor(q) - 0.5) * 2 / width, 0, 1)


class Texels:
    """The texels of some parts, with what was baked there."""

    def __init__(self, d, ids, S, stature, off) -> None:
        I = np.load(d / "b_id.npy", mmap_mode="r")
        idm = np.rint(np.asarray(I[..., 0], np.float32) * 64).astype(np.int8)
        sel = np.isin(idm, ids) & (I[..., 1] > 0.5)
        ys, xs = np.nonzero(sel)
        self.box = b = np.s_[ys.min():ys.max() + 1, xs.min():xs.max() + 1]
        self.s = s = sel[b]
        self.grid = np.load(d / "b_pos.npy", mmap_mode="r")[b].astype(np.float32)
        self.pos = self.grid[s]
        self.P = np.load(d / "b_own.npy", mmap_mode="r")[b].astype(np.float32)[s]
        self.N = np.load(d / "b_nrm.npy", mmap_mode="r")[b].astype(np.float32)[s]
        ao = np.load(d / "b_ao.npy").astype(np.float32)[..., 0]
        self.ao = np.repeat(np.repeat(ao, 2, 0), 2, 1)[b][s].clip(0, 1)
        B = np.load(d / "b_normal.npy", mmap_mode="r")[b].astype(np.float32)[s] * 2 - 1
        B[B[:, 2] < 0.35] = [0, 0, 1]
        self.B = B
        self.ids = idm[b][s]
        yy, xx = np.nonzero(s)
        self.yy, self.xx = yy + ys.min(), xx + xs.min()
        self.n, self.S, self.stature = len(self.P), S, stature
        self.Q = self.P * stature + off          # where noise is read: real metres, another place for every person
        self.col = np.zeros((self.n, 3), np.float32)
        self.h = np.zeros(self.n, np.float32)
        self.rough = np.full(self.n, 0.9, np.float32)
        self.glow = np.zeros(self.n, np.float32)            # fire in the cracks of a demon
        self.iron = np.zeros(self.n, np.float32)            # 1 on bare metal, about 0.35 on rust (master_skin, iron_amount)
        self.mask = np.zeros((self.n, 4), np.float32)
        self.mask[:, 3] = 0.5

    def mix(self, c, m) -> None:
        c = rgb(c) if isinstance(c, str) else c
        self.col += (c - self.col) * m[:, None]

    def mul(self, m) -> None:
        self.col *= m[:, None] if np.ndim(m) == 1 else m

    def shade(self) -> np.ndarray:
        """The baked normals with the painted relief `h` (real metres) added."""
        H = np.zeros(self.s.shape, np.float32)
        H[self.s] = self.h

        def grad(a, ax):
            d = np.roll(a, -1, ax) - np.roll(a, 1, ax)
            ok = np.roll(self.s, -1, ax) & np.roll(self.s, 1, ax)
            return np.where(ok if a.ndim == 2 else ok[..., None], d, 0)[self.s]
        B = self.B
        for k, ax in ((0, 1), (1, 0)):
            step = np.linalg.norm(grad(self.grid, ax), axis=-1) * self.stature
            B[:, k] -= np.clip(grad(H, ax) / np.maximum(step, 2e-4), -1.2, 1.2) * B[:, 2]
        return B / np.linalg.norm(B, axis=1)[:, None]


class Painter:
    def __init__(self, rec: dict) -> None:
        self.rec, self.d = rec, WORK / rec["id"]
        self.S = S = rec.get("atlas", 4096)
        self.P = Person(rec)
        meta = json.loads((self.d / "parts.json").read_text())
        self.parts, self.mat, self.dense = meta["parts"], meta["mat"], meta["uv_per_m"]
        C = np.load(self.d / "cloth.npz")
        self.hem, self.belt = float(C["hem"]), float(C["belt"])
        self.garment = {g["name"]: g for g in rec["garments"]}
        self.seed = rec.get("seed", 3)
        self.off = np.random.default_rng(self.seed).uniform(0, 40, 3).astype(np.float32) if self.seed != 3 else np.zeros(3, np.float32)
        self.A = np.zeros((S, S, 3), np.uint8)
        self.A[:] = (40, 34, 28)
        self.Nm = np.zeros((S, S, 3), np.uint8)
        self.Nm[:] = (128, 128, 255)
        self.R = np.full((S, S), 230, np.uint8)
        self.I, self.G = np.zeros((S, S), np.uint8), np.zeros((S, S), np.uint8)
        self.M = np.zeros((S, S, 4), np.uint8)
        self.M[..., 3] = 128
        self.O = np.full((S, S), 255, np.uint8)

    def put(self, t) -> None:
        y, x = t.yy, t.xx
        self.Nm[y, x] = (t.shade() * 0.5 + 0.5) * 255 + 0.5
        self.A[y, x] = t.col.clip(0, 1) * 255 + 0.5
        self.R[y, x] = t.rough.clip(0, 1) * 255
        self.I[y, x] = t.iron.clip(0, 1) * 255
        self.G[y, x] = t.glow.clip(0, 1) * 255
        self.M[y, x] = t.mask.clip(0, 1) * 255
        self.O[y, x] = t.ao * 255

    # ---- skin, scalp, hose
    def skin(self, t) -> None:
        K = {"tone": ["#6d5344", "#7d6250"], "age": 0.6, "beard": 0.0, "red": 1.0, "dirt": 1.0, "spots": 1.0, "lips": "#6a4338", "hairline": 0.0, "hair": "#1d1612", "bald": 0.0, "crop": 0.0, "sides": 0.0, "ink": 0.0, "stone": 0.0, "ash": 0.0,
             **self.rec.get("skin", {})}
        P, Q, N, ao, n = t.P, t.Q, t.N, t.ao, t.n
        x, y, z = P.T
        ax = abs(x)
        bare_x = self.rec.get("bare_arms", 0.6)
        head, hand = (z > 1.45) & (ax < 0.2), ax > bare_x
        live = head | hand
        trunk = np.zeros(n, bool)                    # bare above the belt and below the hem (a skirt alone)
        if any("skirt" in g for g in self.rec["garments"]):
            pz = t.pos[:, 2]
            trunk = ~live & ((pz > self.belt - 0.03) | bool(self.rec.get("legs", {}).get("bare")))
        elif self.rec.get("legs", {}).get("bare"):  # no hose under the clothes: skin wherever they are torn, short or cut
            trunk = ~live
        live |= trunk
        headed, handed = head.astype(np.float32), hand.astype(np.float32)
        if trunk.any():                              # one skin from head to hand: what sets them apart fades in
            headed, handed = headed * sm(1.45, 1.52, z), handed * sm(bare_x, bare_x + 0.10, ax)
        big, mid, fine = fbm(Q, 9, 3, 5), fbm(Q, 42, 3, 9), fbm(Q, 300, 2, 11)
        t.col[:] = lerp(rgb(K["tone"][0]), rgb(K["tone"][1]), big[:, None]) * (0.86 + 0.28 * mid)[:, None]
        self.brow_skin = (rgb(K["tone"][0]) + rgb(K["tone"][1])) / 2
        nx, ny, nz = NOSE
        g = lambda cx, cy, cz, r: np.exp(-(((ax - cx) ** 2 + (y - cy) ** 2 + (z - cz) ** 2) / r ** 2))
        front = sm(0.02, -0.05, y)
        red = np.clip(1.0 * g(0, ny, nz, 0.018) + 0.7 * g(0.042, -0.075, 1.632, 0.024) + 0.6 * g(0.085, 0.01, 1.65, 0.03) + 0.35 * g(0, -0.1, 1.565, 0.02), 0, 1)
        t.mul(1 + (red * (0.55 + 0.9 * mid) * K["red"])[:, None] * np.array([0.09, -0.07, -0.09], np.float32))
        sock = np.clip(0.95 * g(0.026, -0.10, 1.660, 0.015) + 0.7 * g(0.016, -0.10, 1.678, 0.011), 0, 1) * (0.45 + 0.55 * K["age"] / 0.6)
        t.mul(1 - sock[:, None] * np.array([0.33, 0.42, 0.36], np.float32))
        t.mul(1 - 0.22 * K["age"] / 0.6 * g(0.05, -0.07, 1.60, 0.022))
        spots = sm(0.66, 0.86, value(Q, 330, 3)) * sm(0.45, 0.7, big) * live
        t.mul(1 - 0.20 * K["spots"] * spots[:, None] * np.array([0.6, 1, 1.1], np.float32))
        if K["age"] > 0.8:                         # the brown spots of old skin
            old = sm(0.70, 0.80, value(Q, 120, 63)) * live * (K["age"] - 0.8) * 2.5
            t.mul(1 - 0.3 * np.clip(old, 0, 1)[:, None] * np.array([0.7, 1, 1.15], np.float32))
        # pores and the fine net of lines
        F1, _ = cells(Q, np.full(3, 760.0), 2)
        por = sm(0.42, 0.05, F1) * head * (0.45 + 0.9 * g(0, ny, nz, 0.035) + 0.5 * g(0.04, -0.08, 1.63, 0.025))
        a, b = cells(Q, np.full(3, 420.0), 6)
        net = sm(0.12, 0.0, b - a)
        t.h -= 0.00009 * por + 0.00005 * net * (head * 0.7 + hand * 1.6) - 0.00012 * (fine - 0.5) * live
        # creases: brow, crow's feet, under the eyes, between the brows, neck, knuckles
        wr = np.zeros(n, np.float32)
        fz = np.clip(sm(1.695, 1.71, z) * sm(1.765, 1.735, z) * front * sm(0.062, 0.045, ax), 0, 1)
        q = (z + 0.0045 * np.cos(x * 42) + 0.004 * (value(Q, 45, 31) - 0.5)) / 0.0105
        wr += fz * lines(q, 0.26) * (0.5 + 0.9 * value(Q, [60, 60, 10], 8))
        an, rr = np.arctan2(z - 1.672, ax - 0.047), np.hypot(z - 1.672, ax - 0.047)
        cf = sm(0.002, 0.008, rr) * sm(0.034, 0.014, rr) * sm(0.040, 0.05, ax) * sm(0.05, -0.02, y)
        wr += cf * lines(an * 3.3 + 0.5 * value(Q, 70, 3), 0.25) * 0.38
        ub = sm(1.640, 1.648, z) * sm(1.662, 1.655, z) * sm(0.009, 0.016, ax) * sm(0.046, 0.038, ax) * front
        wr += ub * lines((z - 0.35 * (ax - 0.026) ** 2 * 30) / 0.0046 + 0.4 * value(Q, 60, 14), 0.3) * 0.6
        wr += 0.45 * np.exp(-((ax - 0.007 - 0.0015 * np.sin(z * 300)) / 0.0011) ** 2) * sm(1.682, 1.688, z) * sm(1.712, 1.70, z) * front
        nk = sm(1.56, 1.545, z) * head * sm(0.03, -0.03, y)
        wr += nk * lines((z + 0.006 * np.sin(x * 30) + 0.004 * value(Q, 40, 2)) / 0.013, 0.16) * 0.7
        if K["age"] > 0.8:                         # cheeks and upper lip of the old
            ck = sm(1.665, 1.64, z) * sm(1.575, 1.60, z) * sm(0.034, 0.045, ax) * sm(0.04, -0.01, y)
            wr += (K["age"] - 0.8) * 2.0 * ck * lines((ax * 0.8 + (z - 1.6) * 0.55) / 0.0085 + 0.9 * value(Q, 55, 71), 0.24)
            ul = sm(1.6035, 1.606, z) * sm(1.619, 1.613, z) * sm(0.026, 0.02, ax) * front
            wr += (K["age"] - 0.8) * 1.6 * ul * lines(x / 0.0042 + 0.6 * value(Q, 80, 72), 0.3)
        wr *= K["age"] / 0.6
        if hand.any():
            lib = self.P.library
            q = (ax + 0.002 * value(Q, 120, 2)) / 0.0032
            kn = hand * sm(0.80, 0.83, ax) * sm(0.4, 0.7, N[:, 2]) * lines(q, 0.35)
            near = np.zeros(n, np.float32)
            for f in FINGERS[:4]:
                for k in (1, 2, 3):
                    p = lib[f"{f}_0{k}_l"]
                    near += np.exp(-(((ax - p[0]) / 0.007) ** 2 + ((y - p[1]) / 0.012) ** 2))
            near = np.clip(near, 0, 1)
            wr += kn * near * 1.2 * (0.4 + K["age"])
            t.mul(1 + near[:, None] * hand[:, None] * np.array([0.03, -0.08, -0.08], np.float32))
            vein = sm(0.05, 0.0, abs(value(Q, [22, 55, 30], 41) - 0.5)) * hand * sm(0.83, 0.79, ax) * sm(0.72, 0.76, ax) * sm(0.3, 0.7, N[:, 2]) * min(1.0, K["age"] * 1.4)
            if bare_x < 0.6:
                vein = np.maximum(vein, 0.8 * sm(0.035, 0.0, abs(value(Q, [9, 45, 30], 42) - 0.5)) * hand * sm(0.72, 0.68, ax) * sm(bare_x, bare_x + 0.05, ax))
            t.h += 0.0005 * vein
            t.mul(1 - vein[:, None] * np.array([0.12, 0.04, 0.0], np.float32))
        wr *= 0.25 + 1.1 * sm(0.3, 0.7, value(Q, [95, 95, 95], 61))
        t.h -= 0.00050 * np.clip(wr, 0, 1.3)
        t.mul(1 - 0.17 * np.clip(wr, 0, 1))
        # lips
        lip = np.exp(-((z - LIP_Z) / 0.0065) ** 2) * sm(0.027, 0.018, ax) * sm(-0.085, -0.098, y)
        t.mix(K["lips"], lip * 0.75)
        t.h -= 0.00018 * min(1.0, 0.1 + 1.5 * K["age"]) * lip * lines(x * 520 + 2 * value(Q, 90, 3), 0.4)      # (a child's lips are smooth)
        seam = np.exp(-((z - LIP_Z - 0.0012 * np.cos(x * 90)) / 0.0011) ** 2) * sm(0.029, 0.024, ax) * sm(-0.085, -0.098, y)
        t.mul(1 - 0.7 * seam)
        # stubble or the ground under a beard, and the scalp
        jaw = sm(1.612, 1.598, z) * sm(1.535, 1.55, z) * sm(0.055, 0.02, y)
        mo = sm(1.619, 1.612, z) * sm(1.600, 1.604, z) * sm(0.034, 0.026, ax) * front
        ck = sm(0.052, 0.062, ax) * sm(1.66, 1.62, z) * sm(1.535, 1.55, z) * sm(0.03, 0.01, y)
        bd = np.clip(jaw + mo + ck, 0, 1) * (1 - lip) * (0.75 + 0.4 * mid) * K["beard"]
        st = sm(0.55, 0.75, value(Q, 900, 21))
        t.mix(K["hair"], np.clip(bd * (0.72 + 0.25 * st), 0, 0.93))
        t.h += 0.00016 * bd * st
        lift = K["hairline"] - 0.055 * K["bald"]
        hl = sm(1.742 - lift, 1.752 - lift, z + 0.010 * (value(Q, 50, 3) - 0.5) + 0.25 * np.maximum(y + 0.03, 0) + 0.10 * np.maximum(ax - 0.035, 0))
        hl = np.maximum(hl, sm(0.045, 0.06, y) * sm(1.58, 1.6, z) * sm(0.0, 0.02, 0.088 - ax * 0))
        if K["sides"]:                          # thin hair: its ground reaches down to the ears
            hl = np.maximum(hl, K["sides"] * sm(1.684, 1.700, z + 0.012 * (value(Q, 50, 3) - 0.5)) * sm(-0.060, -0.040, y) * sm(0.045, 0.055, ax))
        hl *= head * (1 - sm(0.3, 0.6, g(0.085, 0.018, 1.655, 0.032)))
        if K["bald"]:
            hl *= 1 - K["bald"] * sm(1.700, 1.722, z + 0.012 * (value(Q, 40, 4) - 0.5)) * sm(0.075, 0.045, y)
        if K["crop"]:                                                 # shorn, and coming out in tufts: no edge drawn with a ruler
            ring = sm(0.000, 0.055, y + 0.030 * (fbm(Q, 26, 4, 5) - 0.5)) * sm(1.555, 1.600, z + 0.020 * (value(Q, 60, 6) - 0.5)) * head
            ring *= 1 - sm(0.3, 0.6, g(0.085, 0.018, 1.655, 0.032))
            ring *= 1 - 0.85 * K["bald"] * sm(1.705, 1.740, z + 0.020 * (value(Q, 40, 4) - 0.5))
            hl = np.maximum(hl * (1 - K["crop"]), ring * K["crop"] * sm(0.30, 0.62, fbm(Q, 34, 5, 7, 0.62)) * (0.45 + 0.55 * sm(0.35, 0.7, value(Q, 1100, 22))))
        t.mix(K["hair"], hl * 0.92)
        root = combed(P, self.off[0])                               # between the cards of parted hair one sees its roots, not a painted skull
        t.mul(1 + hl * (0.42 + 0.62 * root - 1) * (1 - K["crop"]) * (1 - K["bald"]))
        t.h += 0.0002 * hl * root * (1 - K["crop"]) * (1 - K["bald"])
        t.col[live] *= 0.86
        # dirt: soot in smears, ground into the creases; brown hands
        di = sm(0.50, 0.74, fbm(Q, 24, 4, 77)) * 0.5 + sm(0.55, 0.75, fbm(Q, 95, 3, 78)) * 0.35
        di = di * (0.75 * headed + 1.0 * handed) + 0.5 * sm(0.75, 0.35, ao) * live
        di = np.clip(di * 1.2 * K["dirt"], 0, 0.85)
        t.col[hand] = lerp(t.col[hand], t.col[hand].mean(1)[:, None] * np.array([1.16, 0.98, 0.86], np.float32), 0.6 * handed[hand, None])
        t.mix("#2a2019", di * 0.62)
        t.rough = (0.60 + 0.16 * mid - 0.10 * g(0, ny, nz, 0.03) - 0.07 * fz + 0.18 * di).astype(np.float32)
        t.rough = np.where(lip > 0.4, 0.52, t.rough)
        if hand.any():
            for f in FINGERS[:4]:
                a = lib[f"{f}_04_leaf_l"]
                d = np.hypot((ax - a[0] - 0.004) / 0.0085, (y - a[1]) / 0.0055)
                m = sm(1.05, 0.85, d) * (N[:, 2] > 0.35) * hand
                rim = np.exp(-((d - 1) / 0.12) ** 2) * (N[:, 2] > 0.2) * hand
                t.mix("#7a6552", m * 0.7)
                t.mix("#120d0a", np.clip((rim * 0.8 + m * sm(0.35, 0.9, (ax - a[0] - 0.004) / 0.0085) * 0.8) * min(1.0, K["dirt"]), 0, 0.9))
                t.h -= 0.0003 * rim
                t.rough = np.where(m > 0.5, 0.55, t.rough)
        if hand.any() and (K["ink"] or K["stone"]):        # a writer's and a carver's hands: ink about the pen's fingers, stone flour in the creases
            pen = sm(0.012, 0.004, np.min([abs(y - lib[f"{f}_02_l"][1]) for f in ("index", "middle")], 0)) * sm(0.835, 0.865, ax) * (x < 0)
            crease = np.clip(1.3 * kn * near + 0.5 * net + 0.8 * sm(0.75, 0.4, ao), 0, 1) * hand
            t.mix("#8f8c84", np.clip(crease * 0.75 + 0.22 * sm(0.42, 0.7, fbm(Q, 60, 3, 83)), 0, 1) * hand * sm(0.70, 0.76, ax) * (1 - 0.8 * pen) * K["stone"])
            t.mix("#12141a", np.clip(crease * 0.9 + 0.7 * sm(0.50, 0.66, value(Q, 110, 81)), 0, 0.9) * pen * K["ink"])
        if trunk.any():
            self.bare_trunk(t, trunk, K, mid)
        if K.get("ribs"):
            self.ribs(t, live, K["ribs"])
        if K.get("dead"):
            self.dead(t, live, K["dead"], g)
        if self.rec.get("swellings"):
            self.buboes(t, live)
        if K.get("earth"):
            self.earth(t, live, K["earth"])
        if K["ash"]:
            self.ash(t, front * headed, K["ash"])
        t.mul(0.62 + 0.38 * sm(0.05, 0.75, ao))
        hairy = np.clip(hl + bd * 0.55, 0, 1)
        t.mask[:, 1] = live * (1 - hairy)
        t.mask[:, 0] = 0.2 * hairy
        hid = ~live                                  # hose, and what the clothes cover
        t.col[hid] = rgb(self.rec.get("hose", "#2b2722")) * (0.8 + 0.4 * mid[hid, None])
        t.rough[hid], t.h[hid] = 0.9, 0
        t.mask[hid] = [0.45, 0, 0, 0.4]

    def bare_trunk(self, t, on, K, mid) -> None:
        """A body that goes half naked in all weathers: hair on chest and shins, grime, black feet, and the marks of the scourge."""
        Q, N, P = t.Q, t.N, t.P
        x, y, z = P.T
        ax, st = abs(x), self.P.stature
        k = on * np.where(ax < 0.2, sm(1.45, 1.36, z), 1) * sm(self.rec.get("bare_arms", 0.6), self.rec.get("bare_arms", 0.6) - 0.08, ax)
        k = k.astype(np.float32)
        t.mul(1 - 0.10 * k)
        chest = sm(0.13, 0.05, ax) * sm(1.12, 1.24, z) * sm(1.46, 1.38, z) * sm(0.0, -0.04, y) + 0.5 * sm(0.05, 0.02, ax) * sm(1.0, 1.05, z) * sm(1.24, 1.12, z) * sm(0.0, -0.04, y)
        shin = sm(0.50, 0.42, z) * sm(0.07, 0.13, z)
        strand = sm(0.60, 0.78, value(Q, [620, 620, 95], 141)) * sm(0.35, 0.65, value(Q, 55, 142))
        self.bones_under_skin(t, k * sm(0.30, 0.24, ax))
        t.mix(K["hair"], k * strand * np.clip(0.8 * chest + 0.45 * shin, 0, 0.8))
        t.h += 0.00012 * k * strand * chest
        grime = 0.55 * sm(0.45, 0.72, fbm(Q, 9, 5, 143)) + 0.35 * sm(0.52, 0.75, fbm(Q, 40, 4, 144)) + 0.5 * sm(0.8, 0.4, t.ao)
        low = z * st
        grime += 1.1 * sm(0.16, 0.03, low + 0.06 * (fbm(Q, 30, 4, 145) - 0.5)) + 0.5 * sm(0.5, 0.15, low)
        grime = np.clip(grime * K["dirt"], 0, 1.25) * k
        t.mix("#261d16", np.clip(grime * 0.62, 0, 0.88))
        t.h += 0.0003 * k * sm(0.12, 0.03, low) * fbm(Q, 150, 3, 146)
        t.rough = np.where(on, 0.66 + 0.14 * mid + 0.10 * np.clip(grime, 0, 1), t.rough).astype(np.float32)
        if K.get("lashes"):
            self.lashes(t, np.nonzero(on & (z > 1.02) & (ax < 0.36))[0], int(K["lashes"]))

    def ash(self, t, face, much) -> None:
        """A cross drawn on the brow with a thumb dipped in ash, begun heavy and running dry."""
        Q, (x, _y, z) = t.Q, t.P.T
        u, v = x + 0.0016 * (value(Q, 90, 311) - 0.5), z + 0.0016 * (value(Q, 90, 312) - 0.5)
        bar = lambda d, along, a, b, r: sm(r + 0.0022, r - 0.0014, abs(d)) * sm(a - 0.003, a + 0.002, along) * sm(b + 0.003, b - 0.002, along)
        mark = np.maximum(bar(u + 0.10 * (v - 1.725), v, 1.701, 1.752, 0.0052) * (1.0 - 0.35 * sm(1.725, 1.703, v)), bar(v - 1.733 - 0.08 * u, u, -0.021, 0.019, 0.0046) * (1.0 - 0.45 * sm(-0.004, 0.018, u)))
        mark = mark * face * (0.50 + 0.75 * value(Q, 420, 313))
        t.mix("#17171a", np.clip(mark * much * 0.9, 0, 0.92))
        t.mix("#2c2a2b", np.clip(0.28 * much * face * np.exp(-((x / 0.026) ** 2 + ((z - 1.727) / 0.028) ** 2)) * fbm(Q, 60, 3, 314), 0, 0.4))

    def dead(self, t, on, much, g) -> None:
        """Long dead, or long sick: sunk sockets, blue-brown blotches where the blood settled, dark veins like the roots of a tree, skin that dried to parchment
        and came off in places."""
        Q, y, k = t.Q, t.P[:, 1], on.astype(np.float32) * much
        sock = np.clip(1.1 * g(0.026, -0.100, 1.664, 0.017) + 0.7 * g(0.016, -0.10, 1.680, 0.012) + 0.6 * g(0.038, -0.092, 1.652, 0.014), 0, 1)
        t.mix("#1f1b1e", 0.72 * sock * k)
        t.mix("#2b2528", 0.45 * k * g(0.052, -0.062, 1.607, 0.026))                   # the hollow of the cheek and the temple
        t.mix("#2f2a2e", 0.30 * k * g(0.066, -0.045, 1.700, 0.022))
        low = 0.12 * sm(0.0, 0.08, y)                                                 # it settled on the side they lay on
        blot = sm(0.50, 0.68, fbm(Q, 10, 5, 161, 0.60) + low)
        t.mix("#3c3338", 0.55 * blot * k)
        t.mix("#7d7f7a", 0.25 * sm(0.55, 0.75, fbm(Q, 16, 4, 162)) * (1 - blot) * k)
        bend = np.stack([value(Q, 30, s) - 0.5 for s in (163, 164, 165)], 1) * 0.020
        W = Q + bend
        where = sm(0.44, 0.60, fbm(Q, 8, 3, 166))
        root = sm(0.030, 0.004, abs(value(W, 17, 167) - 0.5)) + 0.7 * sm(0.030, 0.006, abs(value(W, 39, 168) - 0.5)) * sm(0.45, 0.6, value(Q, 20, 169))
        root = np.clip(root, 0, 1) * where * k
        t.mix("#232a2c", 0.50 * root)
        t.h += 0.00012 * root
        a, b = cells(Q, np.full(3, 95.0), 170)
        dry = sm(0.52, 0.66, fbm(Q, 13, 4, 171))                                       # cracked like a dry leaf
        crack = sm(0.07, 0.0, b - a) * dry * k
        t.h -= 0.00035 * crack
        t.mul(1 - 0.35 * crack)
        edge = fbm(Q, 21, 5, 172, 0.62) + 0.10 * (fbm(Q, 6, 2, 173) - 0.5)
        off = sm(0.715, 0.735, edge) * k
        rim = np.exp(-((edge - 0.712) / 0.010) ** 2) * k
        t.mix("#4a3a35", (0.50 + 0.35 * value(Q, 140, 174)) * off)                       # any darker, it read as a hole by day
        t.mix("#8d8778", 0.40 * rim)
        t.h += 0.0006 * rim - 0.0006 * off
        t.rough = np.clip(t.rough + 0.14 * dry * k + 0.05 * off - 0.06 * blot * k, 0.35, 0.95).astype(np.float32)

    def ribs(self, t, on, much) -> None:
        """Starved: the skin sinks between the ribs, below the collar bones and along the breastbone."""
        x, y, z = t.P.T
        x = abs(x)
        k = on.astype(np.float32) * much * sm(0.21, 0.17, x)
        run = z - 0.45 * y - 0.025 * sm(0.11, 0.03, x) * sm(0.02, -0.05, y) + 0.005 * (value(t.Q, 14, 201) - 0.5)      # they climb towards the spine, and to the breastbone
        wave = 0.5 + 0.5 * np.cos(2 * np.pi * run / 0.0265)
        cage = sm(1.085, 1.17, z + 0.30 * np.maximum(0.10 - x, 0)) * sm(1.40, 1.33, z) * sm(0.022, 0.05, x)
        cage = cage * (0.45 + 0.55 * sm(0.05, 0.13, x)) * np.clip(0.35 + 1.0 * value(t.Q, [9, 9, 34], 202), 0, 1.15)       # no washboard: some show more than others
        t.h += 0.0030 * (wave - 0.5) * cage * k
        t.mul(1 - 0.27 * (1 - wave) ** 1.5 * cage * k)
        t.mul(1 + 0.10 * wave * cage * k)
        pit = np.exp(-(((x - 0.085) / 0.045) ** 2 + ((z - 1.487) / 0.013) ** 2)) * (y < 0.0)
        bone = np.exp(-(((x - 0.085) / 0.07) ** 2 + ((z - 1.462) / 0.009) ** 2)) * (y < 0.0)
        t.h += (0.0030 * bone - 0.0035 * pit) * k
        t.mul((1 - 0.30 * pit * k) * (1 + 0.10 * bone * k))
        spine = np.exp(-(x / 0.012) ** 2) * (y > 0.03) * sm(0.95, 1.0, z) * sm(1.52, 1.46, z)
        t.h += 0.0026 * spine * (0.4 + 0.6 * np.cos(2 * np.pi * z / 0.034)) * k

    def earth(self, t, on, much) -> None:
        """The ground they lay in: ground into every hollow, caked on hands, feet and hair line, dried to a crust that broke."""
        Q, ax = t.Q, abs(t.P[:, 0])
        z = t.pos[:, 2] * self.P.stature
        hand = sm(0.60, 0.80, ax)
        cover = 0.55 * fbm(Q, 12, 5, 181, 0.6) + 0.45 * fbm(Q, 55, 4, 182, 0.6)
        cover += self.rec["skin"].get("hands_earth", 0.20) * hand + 0.22 * sm(0.30, 0.04, z) + 0.30 * sm(0.80, 0.35, t.ao)
        k = on.astype(np.float32) * much
        m = sm(0.56, 0.70, cover) * k
        a, b = cells(Q, np.full(3, 150.0), 183)
        gap = sm(0.10, 0.0, b - a) * sm(0.66, 0.78, cover)
        t.mix("#2a221a", np.clip(0.30 * sm(0.42, 0.62, cover) * k + 0.60 * m * (1 - 0.5 * gap), 0, 0.92))
        t.h += (0.0007 * sm(0.60, 0.75, cover) * fbm(Q, 210, 3, 184) - 0.0004 * gap) * k
        t.rough = np.clip(t.rough + 0.22 * m, 0, 0.96).astype(np.float32)

    def buboes(self, t, on) -> None:
        """Swellings of the plague (base.py raises them): tight shining skin, a bruise around, veins, and on the ripe ones a black crown that broke and ran."""
        from base import canon
        Q, C, k0 = t.Q, canon(), on.astype(np.float32)
        wob = value(Q, 60, 191) - 0.5
        for j, q in enumerate(self.rec["swellings"]):
            c, r, ripe = C[q["vertex"]], q["r"] * self.P.top / (self.P.stature * 1.76), q.get("ripe", 0.5)
            v = t.P - c
            d = np.linalg.norm(v, axis=1) / r + 0.22 * wob
            at = np.nonzero((d < 3.2) & on)[0]
            if not len(at):
                continue
            e, s = d[at], np.zeros(t.n, np.float32)

            def mix(colour, m):
                s[:] = 0
                s[at] = m
                t.mix(colour, s * k0)
            mix("#3a2529", 0.62 * sm(2.1, 1.05, e) * sm(0.45, 0.95, e) * (0.55 + 0.9 * value(Q[at], 26, 192)))
            mix("#83805a", 0.72 * sm(1.0, 0.55, e))
            mix("#a19a74", 0.55 * sm(0.62, 0.20, e))
            net = sm(0.045, 0.0, abs(value(Q[at] + 0.012 * (value(Q[at], 40, 193)[:, None] - 0.5), 48, 194) - 0.5))
            mix("#4a2429", 0.55 * net * sm(1.7, 1.1, e) * sm(0.15, 0.5, e))
            t.rough[at] = np.where(e < 1.05, t.rough[at] * (1 - sm(1.05, 0.6, e)) + 0.36 * sm(1.05, 0.6, e), t.rough[at])
            if ripe > 0.4:
                crown = sm(0.34 * ripe + 0.10, 0.34 * ripe, e + 0.12 * (value(Q[at], 170, 195) - 0.5))
                rim = np.exp(-((e - 0.34 * ripe - 0.07) / 0.05) ** 2)
                mix("#160e0d", 0.90 * crown)
                mix("#5b2c28", 0.45 * rim)
                t.h[at] += 0.0009 * rim - 0.0010 * crown
                t.rough[at] = t.rough[at] * (1 - 0.6 * crown) + 0.55 * 0.6 * crown
            if ripe > 0.7:                                                             # it ran down and dried
                w = v[at]
                u = w[:, 0] if abs(c[0]) < 0.25 else w[:, 1]
                down = -w[:, 2] / (r * (2.4 + 1.2 * (j % 3)))
                m = np.exp(-((u + 0.004 * np.sin(down * 6 + j)) / (0.0045 * (1.15 - 0.5 * np.clip(down, 0, 1)))) ** 2) * sm(0.0, 0.10, down) * sm(1.0, 0.85, down)
                mix("#6a5a34", 0.55 * m)
                mix("#2b1512", 0.50 * m * sm(0.45, 0.6, value(Q[at], 90, 196)))
                t.h[at] += 0.0004 * m

    def bones_under_skin(self, t, k) -> None:
        """Ribs, breastbone, collarbones, spine and shoulder blades of a lean trunk: height, and a little shade in the hollows."""
        x, y, z = t.P.T
        ax, front, back = abs(x), sm(0.02, -0.03, y), sm(0.02, 0.07, y)
        z = z / self.P.top                                  # as shares of the height: chest muscles end at .733, navel about .6
        wave = value(t.Q, 14, 147) - 0.5
        fade = 0.45 + 0.9 * value(t.Q, 7, 148)
        rib = np.cos(2 * np.pi * (z + 0.17 * ax + 0.006 * wave) / 0.0185)
        cage = sm(0.625, 0.655, z + 0.10 * np.clip(0.10 - ax, 0, 1)) * sm(0.728, 0.710, z) * sm(0.030, 0.075, ax) * front
        flank = 0.8 * sm(0.63, 0.66, z) * sm(0.74, 0.71, z) * sm(0.10, 0.13, ax) * back
        bone = (cage + flank) * fade * k
        t.h += 0.0011 * rib * bone
        t.mul(1 - 0.17 * np.clip(-rib, 0, 1) * bone)
        t.mix("#a08a78", 0.10 * np.clip(rib, 0, 1) * bone)
        sternum = np.exp(-(x / 0.010) ** 2) * sm(0.715, 0.735, z) * sm(0.80, 0.785, z) * front * k
        collar = np.exp(-((z - 0.812 - 0.05 * ax) / 0.006) ** 2) * sm(0.02, 0.04, ax) * sm(0.17, 0.13, ax) * front * k
        edge = np.exp(-((z - 0.731 - 0.055 * np.clip(ax - 0.09, 0, 1)) / 0.006) ** 2) * sm(0.02, 0.05, ax) * sm(0.17, 0.13, ax) * front * k
        spine = np.exp(-(x / 0.011) ** 2) * sm(0.60, 0.64, z) * back * k
        knob = np.clip(np.cos(2 * np.pi * z / 0.019), 0, 1) * np.exp(-(x / 0.007) ** 2) * sm(0.60, 0.64, z) * back * k
        blade = np.exp(-((ax - 0.062 - 0.35 * np.clip(0.775 - z, 0, 1)) / 0.009) ** 2) * sm(0.70, 0.725, z) * sm(0.80, 0.785, z) * back * k
        t.h += -0.0016 * sternum + 0.0022 * collar - 0.0012 * edge - 0.0022 * spine + 0.0014 * knob - 0.0018 * blade
        t.mul(1 - 0.16 * sternum - 0.20 * edge - 0.20 * spine - 0.16 * blade)
        nipple = np.hypot(ax - 0.098, (z - 0.741) * self.P.top) * front + (1 - front)
        t.mix("#4f3229", 0.55 * k * sm(0.0125, 0.009, nipple))
        t.h += 0.0009 * k * sm(0.004, 0.002, nipple)

    def lashes(self, t, at, many) -> None:
        """Strokes of a scourge with three or four knotted cords, most of them over the shoulders onto the back: old scars, scabs, and open ones that ran."""
        rng = np.random.default_rng(self.seed + 500)
        st = self.P.stature
        X, Z, back, Q = t.P[at, 0] * st, t.P[at, 2] * st, t.N[at, 1], t.Q[at]
        wob, brk, fine = value(Q, 34, 151) - 0.5, value(Q, 160, 152), value(Q, 420, 153) - 0.5
        col, h, rough = t.col[at], t.h[at], t.rough[at]
        for s in range(many):
            side = 1 if rng.random() < 0.74 else -1
            facing = sm(0.05, 0.3, back * side)
            age = rng.random() * 0.55 + 0.45 * s / many              # the newest lie on top
            cx, cz = rng.normal(0, 0.085), rng.uniform(1.12, 1.47) * st
            a = math.radians(rng.uniform(28, 72)) * (1 if cx < 0 else -1) * (1 if rng.random() < 0.85 else -1)
            long = rng.uniform(0.10, 0.24)
            bow = rng.uniform(-0.5, 0.5)
            for c in range(rng.integers(2, 5)):
                off, turn = (c - 1.5) * rng.uniform(0.010, 0.026), a + rng.normal(0, 0.10)
                u0, v0 = X - cx, Z - cz
                u = u0 * math.cos(turn) + v0 * math.sin(turn) + rng.normal(0, 0.02)
                v = -u0 * math.sin(turn) + v0 * math.cos(turn) - off
                v = v - bow * (u * u) / long + 0.004 * wob + 0.0006 * fine
                near = np.nonzero((abs(u) < long * 0.6) & (abs(v) < 0.022) & (facing > 0))[0]
                if not len(near):
                    continue
                u, v, f, b = u[near], v[near], facing[near], brk[near]
                w = rng.uniform(0.0008, 0.0021) * (0.35 + 1.2 * b)
                run = sm(-0.5, -0.36, u / long) * sm(0.5, 0.44, u / long) * f
                knot = np.hypot(u - 0.44 * long, v) / 0.0042             # where the knot bit
                core = np.maximum(np.exp(-(v / w) ** 2) * run, np.exp(-knot ** 2) * f)
                rim = np.maximum(np.exp(-((abs(v) - 2.0 * w) / (1.1 * w)) ** 2) * run, np.exp(-((knot - 1.5) / 0.5) ** 2) * f)
                red = np.maximum(np.exp(-(v / (3.6 * w)) ** 2) * run, np.exp(-(knot / 2.6) ** 2) * f)
                q = col[near]
                if age < 0.46:                                           # a scar: pale, raised, shining
                    q += (rgb("#94796a") - q) * (0.55 * core)[:, None]
                    h[near] += 0.00045 * core
                    rough[near] -= 0.14 * core
                elif age < 0.80:                                         # a scab that breaks up
                    core = core * sm(0.18, 0.42, b)
                    q += (rgb("#6e4639") - q) * (0.25 * red)[:, None]
                    q += (rgb("#25100c") - q) * (0.88 * core)[:, None]
                    h[near] += 0.0007 * core + 0.0002 * red
                    rough[near] += 0.12 * core
                else:                                                    # open
                    q += (rgb("#7a3f34") - q) * (0.32 * red)[:, None]
                    q += (rgb("#43130e") - q) * (0.90 * core)[:, None]
                    h[near] += 0.0006 * rim - 0.0007 * core
                    rough[near] = rough[near] * (1 - core) + 0.34 * core
                col[near] = q
                if age > 0.80 and rng.random() < 0.6:                    # it ran down and dried
                    e = 0.44 * long * (1 if math.sin(turn) < 0 else -1)
                    px, pz = cx + e * math.cos(turn) - off * math.sin(turn), cz + e * math.sin(turn) + off * math.cos(turn)
                    drop = rng.uniform(0.03, 0.13)
                    d = (pz - Z) / drop
                    v = X - px - 0.010 * np.sin(d * 5 + s) * d - 0.004 * wob
                    near = np.nonzero((d > 0) & (d < 1.05) & (abs(v) < 0.006) & (facing > 0))[0]
                    m = np.exp(-(v[near] / (0.0017 * (1 - 0.35 * d[near]))) ** 2) * sm(1.0, 0.9, d[near]) * facing[near]
                    col[near] += (rgb("#3a100c") - col[near]) * (0.85 * m)[:, None]
                    h[near] += 0.0002 * m
                    rough[near] = rough[near] * (1 - 0.7 * m) + 0.45 * 0.7 * m
        t.col[at], t.h[at], t.rough[at] = col, h, rough.astype(np.float32)

    def extra(self, name) -> dict:
        """The recipe's entry of a thing that hangs at the belt (extras.py) or of a piece of gear (gear.py); `parts` there holds its small pieces."""
        if name == "strap_b":
            return next((e for e in self.rec.get("gear", []) if e["kind"] == "baldric"), {})
        if name.startswith("belt_"):
            return next((e for e in self.rec.get("gear", []) if e["kind"] == name[5:]), {})
        if name.startswith("gear_"):
            e = next((e for e in self.rec.get("gear", []) if name[5:].startswith(e["kind"])), {})
            part = name[5 + len(e.get("kind", "")):].lstrip("_")
            return e if part in ("", "l", "r") else e.get("parts", {}).get(part, {})
        return next((e for e in self.rec.get("extras", []) if name.startswith("tail_" + e["kind"])), {})

    # ---- wool and linen
    def cloth(self, t, name) -> None:
        limb = name.startswith(("wrap_", "shoe"))            # (a foot in rags)
        g = self.garment.get(name) or self.rec.get("legs" if limb else "belt" if name in ("belt", "tail") else "", None) or self.extra(name)
        if name.startswith(("strap", "roll")):               # (a baldric is leather)
            g = next(q for q in self.rec["garments"] if q["kind"] == ("apron" if name.startswith("strap") else "dress"))
        linen = self.mat[name] == "linen"
        c = g.get("colour", ["#7a705c", "#8d836e"] if linen else ["#4c4333", "#5d5241"])
        step, wear = g.get("tone", 1.35 if linen else 1.0), g.get("wear", 1.0)
        Q, ao, n, pos = t.Q, t.ao, t.n, t.pos
        x, y, z = pos.T
        st = self.P.stature
        big, mid = fbm(Q, 9, 3, 5), fbm(Q, 42, 3, 9)
        t.col[:] = lerp(rgb(c[0]), rgb(c[1]), (0.6 * big + 0.4 * mid)[:, None])
        # threads: coarse twill for wool, plain weave for linen, in real metres of the cloth but never finer than the texels
        per = max(g.get("thread", 0.0022 if linen else 0.0032) * self.dense[name] * self.S, 2.9 if linen else 4.0)
        wob = max(0.4, per / 3)
        uu = t.xx + wob * (value(Q, 60, 1) - 0.5) * 2
        vv = t.yy + wob * (value(Q, 60, 2) - 0.5) * 2
        flat = lambda a, b: value(np.stack([a, b, 0 * a], 1).astype(np.float32), 1, 5)
        k = 4.4 / per
        warp = flat(uu * 0.02 * k, vv * 0.9 * k)
        weft = flat(uu * 0.9 * k + 91, vv * 0.02 * k)
        if linen:
            tw = 0.5 + 0.25 * (np.sin(2 * np.pi * uu / per) + np.sin(2 * np.pi * vv / per))
            felt = 0.35 * sm(0.35, 0.7, fbm(Q, 30, 3, 12))
        else:
            tw = (0.5 + 0.5 * np.sin(2 * np.pi * (uu + vv) / per)) * 0.6 + (0.5 + 0.5 * np.sin(2 * np.pi * vv / (per * 0.62))) * 0.4
            felt = np.ones(t.n, np.float32) if g.get("kind") == "hat" else sm(0.35, 0.7, fbm(Q, 30, 3, 12))
        amp = 1 - 0.65 * felt
        weave = tw * amp + 0.5 * (1 - amp)
        th = (warp + weft) / 2
        fib = fbm(Q, 1500, 2, 31)
        t.h += (0.00009 if linen else 0.00014) * weave + 0.00013 * (th - 0.5) + (0.00010 if linen else 0.00022) * (fib - 0.5) + 0.0006 * (mid - 0.5)
        t.mul((0.74 + 0.30 * weave) * ((0.90 + 0.20 * th) if linen else (0.80 + 0.40 * th)) * (0.84 + 0.32 * fib))
        slub = sm(0.80, 0.9, flat(uu * 0.03 * k, vv * 0.35 * k + 37))
        t.mul(1 + (0.12 if linen else 0.22) * slub)
        t.h += 0.00017 * slub
        if not linen:
            pill = sm(0.82, 0.92, value(Q, 640, 44)) * sm(0.4, 0.7, big)
            t.h += 0.0005 * pill
            t.mul(1 + 0.05 * pill)
        if g.get("quilt"):
            t.h += 0.0004 * (fbm(Q, 130, 2, 18) - 0.5)
        # folds hold dirt, ridges are rubbed pale; broad stains and grease
        t.mul(0.50 + 0.55 * sm(0.15, 0.9, ao))
        t.mul(1 + 0.22 * sm(0.88, 1.0, ao) * fbm(Q, 60, 2, 3))
        t.mul(1 - 0.26 * wear * sm(0.42, 0.75, fbm(Q, 11, 5, 60, 0.62)))
        grease = sm(0.58, 0.75, fbm(Q, 17, 3, 90)) * min(1.0, wear)
        t.mul(1 - 0.14 * grease)
        low = self.hem * st                          # the ground side of the longest garment, real metres
        zr = z * st
        kind = g.get("kind", "legs" if limb else "")
        if kind in ("dress", "apron", "wrap", "legs"):
            reach = g.get("mud", max(0.30, 0.62 - 0.25 * low))
            wet = zr + 0.22 * (fbm(Q, 14, 4, 70) - 0.5)
            mud = sm(low + reach, low + 0.02, wet) if kind != "legs" else sm(0.30, 0.09, wet)
            mud *= wear
            spl = sm(0.72, 0.78, value(Q, 75, 71)) * sm(low + reach + 0.2, low + 0.1, zr) + sm(0.80, 0.84, value(Q, 160, 72)) * sm(low + reach + 0.25, low + 0.12, zr)
            if g.get("spatter") == "fine":               # drops of every size with ragged edges
                far = fbm(Q, 26, 5, 74, 0.7) + 0.10 * (value(Q, 170, 75) - 0.5)
                spl = sm(0.66, 0.72, far) * sm(low + reach + 0.15, low + 0.05, zr) + sm(0.72, 0.77, fbm(Q, 95, 3, 76, 0.7)) * sm(low + reach + 0.25, low + 0.12, zr)
            t.mix("#2f271d", np.clip(mud * 0.72, 0, 0.86) * (1 - 0.22 * weave))      # it sits between the threads and never hides them
            t.mix(g.get("splash", "#4a4131"), np.clip(spl * 0.5 * wear, 0, 0.6))
            t.h += 0.0005 * mud * fbm(Q, 120, 3, 73) + 0.0007 * np.clip(spl * wear, 0, 1)
        if g.get("crosses"):                         # sewn on at the breast and above both ends (gear.stole)
            xc = g.get("apart", 0.082) / st
            for up, size, wider in ((g.get("breast", 1.36) - 0.05, 0.022, 1.0), (g.get("hem", 0.50) + 0.11, 0.030, 1.09)):
                dx, dz = abs(abs(t.P[:, 0]) - xc * wider), t.P[:, 2] - self.P.z(up)
                arm = 0.0045 * (1 + 0.7 * np.maximum(dx, abs(dz)) / size)
                on = np.maximum(sm(arm + 0.0008, arm - 0.0008, dx) * sm(size + 0.001, size - 0.001, abs(dz)), sm(arm + 0.0008, arm - 0.0008, abs(dz)) * sm(size + 0.001, size - 0.001, dx))
                on = on * (0.55 + 0.6 * value(Q, 260, 77)) * (1 - 0.5 * grease)
                t.mix(g["crosses"], np.clip(0.75 * on, 0, 0.9))
                t.h += 0.0005 * on
        if g.get("daub"):                            # a cross daubed on the breast with lime: two strokes of a rag, thin at their ends, runs below
            d = g["daub"]
            u, v = t.P[:, 0] + 0.010 * (fbm(Q, 14, 3, 321) - 0.5), t.P[:, 2] - self.P.z(d["at"]) + 0.010 * (fbm(Q, 14, 3, 322) - 0.5)
            half, tall, wide = d["thick"] / 2, d["tall"], d["wide"]
            rag = 0.006 * (value(Q, 190, 323) - 0.5) + 0.004 * (value(Q, 420, 324) - 0.5)
            up = sm(half + 0.003, half - 0.002, abs(u + 0.05 * v) + rag) * sm(-tall * 0.68, -tall * 0.60, v + rag) * sm(tall * 0.42, tall * 0.36, v + rag)
            across = sm(half + 0.002, half - 0.002, abs(v - tall * 0.10 - 0.07 * u) + rag) * sm(wide * 0.56, wide * 0.48, abs(u) + rag)
            runs = sm(0.80, 0.88, value(np.stack([u, 0 * u, 0 * u], 1).astype(np.float32), 150, 325)) * sm(half * 0.9, half * 0.3, abs(u) - half * 0.4) * sm(-tall * 1.05, -tall * 0.62, v) * (v < 0)
            on = np.maximum(np.maximum(up, across), 0.7 * runs) * sm(-0.1, -0.4, t.N[:, 1])
            on *= sm(0.18, 0.50, value(Q, 300, 326) + 0.25 * weave) * (0.65 + 0.5 * sm(0.3, 0.6, mid)) * (1 - 0.4 * grease)          # it sits on the threads and has cracked off
            t.mix(d.get("colour", "#a9a69c"), np.clip(0.85 * on, 0, 0.88))
            t.h += 0.0004 * on
        if kind == "dress":
            sweat = np.exp(-(((abs(x) - self.P.x(0.19)) / 0.07) ** 2 + ((z - self.P.z(1.33)) / 0.09) ** 2))
            t.mul(1 - 0.28 * sweat * wear)
            end = self.P.x(g.get("sleeve_end", 0.7))      # (a skirt has none)
            cuff = sm(end - 0.075, end - 0.01, abs(x)) * sm(self.P.z(1.2), self.P.z(1.3), z)
            cuff *= 1 if end > self.P.x(0.30) else 0.35       # (without sleeves the whole flank lies that far out)
            t.mul(1 - np.minimum(0.40 * cuff * (0.6 + 0.6 * mid) * wear, 0.5))
        if kind == "apron":                          # wiped hands, soup and soot
            f = np.exp(-((x / 0.20) ** 2 + ((z - self.P.z(0.86)) / 0.16) ** 2))
            t.mix("#3a2f23", np.clip(f * sm(0.42, 0.68, fbm(Q, 26, 4, 101)) * 0.75 * wear, 0, 0.8))
            t.mix("#2a221a", 0.55 * wear * sm(0.70, 0.78, fbm(Q, 34, 3, 102)))
            crease = sum(np.exp(-((t.P[:, 0] - a) / 0.0022) ** 2) for a in (-0.125, 0.0, 0.125)) + sum(np.exp(-((t.P[:, 2] - self.P.z(a)) / 0.0022) ** 2) for a in (0.50, 0.72))
            t.h -= 0.0009 * np.clip(crease, 0, 1) * (0.3 + 0.9 * value(Q, 25, 103))
        if kind in ("kerchief", "hood") or "rain" in g:
            t.mul(1 - 0.12 * sm(0.45, 0.7, fbm(Q, [20, 20, 6], 3, 20)))
        if kind == "kerchief":                       # greasy where it lies on hair and brow
            t.mul(1 - 0.22 * wear * sm(self.P.z(1.66), self.P.z(1.72), z) * fbm(Q, 30, 3, 21)[:])
        if kind == "hood" or g.get("lint"):
            t.mix("#5a5144", sm(0.86, 0.93, value(Q, 620, 55)) * 0.22)
        for p in g.get("patches", []):
            self.patch(t, *p, weave, mid)
        t.rough = (0.93 + 0.06 * (fib - 0.5) - 0.10 * grease).astype(np.float32)
        lum = (t.col ** 2.2 * [0.04, 0.56, 0.40]).sum(1).mean()
        gain = 0.135 * step / lum
        t.mask[:, 0] = np.clip(gain / 6, 0.03, 1)
        t.mask[:, 3] = np.clip(0.5 * (0.55 + 0.5 * sm(0.1, 0.9, ao)) * (0.86 + 0.28 * weave), 0, 1)
        print(name, "gain", round(float(gain), 2), "px per thread", round(per, 1))

    def patch(self, t, cx, cz, side, w, hh, a, tone, weave, mid) -> None:
        """A patch sewn on by hand: side -1 front, 1 back, 0 top of a sleeve (cz: how far from the arm's axis)."""
        P, st = t.P, self.P.stature
        if side == 0:
            u0, v0, ok = P[:, 0] - self.P.x(abs(cx)) * np.sign(cx), P[:, 1] - self.P.head["upperarm_l"][1] - cz, t.N[:, 2] > 0
        else:
            u0, v0, ok = P[:, 0] - self.P.x(abs(cx)) * np.sign(cx), P[:, 2] - self.P.z(cz), (P[:, 1] * side > 0) & (abs(P[:, 0]) < self.P.x(0.35))
        u0, v0 = u0 * st, v0 * st
        u, v = u0 * math.cos(a) + v0 * math.sin(a), -u0 * math.sin(a) + v0 * math.cos(a)
        d = np.maximum(abs(u) - w, abs(v) - hh) + 0.004 * (value(t.Q, 45, 7) - 0.5)
        m = sm(0.0008, -0.0008, d) * ok
        t.mix(rgb(tone) * (0.75 + 0.5 * mid[:, None]) * (weave * 0.3 + 0.8)[:, None], m * 0.85)
        t.h += 0.0010 * m
        t.mul(1 - 0.55 * np.exp(-(d / 0.0011) ** 2) * ok)
        q = np.where(abs(u) / w > abs(v) / hh, v, u) / 0.0075
        stitch = np.exp(-((d + 0.0028) / 0.0024) ** 2) * ok * (abs(q - np.floor(q) - 0.5) < 0.13)
        t.mix("#8a7c62", stitch * 0.8)
        t.h += 0.0005 * stitch

    # ---- leather, rope, iron
    def leather(self, t, name) -> None:
        shoe = name.startswith("shoe")
        g = self.garment.get(name) or self.extra(name) or (self.rec.get("shoes", {}) if shoe else self.rec.get("belt") or {})
        c = g.get("colour", ["#1f1712", "#32261c"])
        Q = t.Q
        big, mid, fine = fbm(Q, 9, 3, 5), fbm(Q, 42, 3, 9), fbm(Q, 300, 2, 11)
        t.col[:] = lerp(rgb(c[0]), rgb(c[1]), (0.5 * big + 0.5 * mid)[:, None])
        a, b = cells(Q, np.full(3, 260.0), 3)
        crack = sm(0.10, 0.0, b - a) * sm(0.4, 0.7, mid)
        t.h += -0.00030 * crack + 0.00008 * cells(Q, np.full(3, 900.0), 4)[0]
        t.mul((1 - 0.45 * crack) * (0.85 + 0.3 * fine))
        scuff = sm(0.55, 0.75, fbm(Q, [55, 90, 55], 4, 8))
        t.mix(g.get("scuff", "#5a4836"), scuff * 0.42)
        t.rough = (0.62 + 0.22 * scuff + 0.1 * crack).astype(np.float32)
        t.mask[:, 2] = 0.95
        if g.get("kind") == "apron":                 # scorched and blackened
            t.mix("#0f0c0a", 0.7 * sm(0.45, 0.72, fbm(Q, 8, 4, 95)))
            burn = sm(0.80, 0.86, value(Q, 60, 96))
            t.mix("#080605", burn * 0.85)
            t.h -= 0.0008 * burn
        if shoe:
            zr = t.pos[:, 2] * self.P.stature
            mud = sm(0.075, 0.02, zr + 0.05 * (fbm(Q, 35, 4, 70) - 0.5))
            t.mix("#2e271e", mud * 0.85)
            t.h += 0.0007 * mud * fbm(Q, 140, 3, 73)
            t.rough += (0.2 * mud).astype(np.float32)
            t.mask[:, 2], t.mask[:, 0] = 0, 0.3
            seam = np.exp(-((zr - 0.034 - 0.004 * np.sin(t.pos[:, 1] * 30)) / 0.0014) ** 2)
            t.h -= 0.0008 * seam
            t.mul(1 - 0.6 * seam)
        t.mul(0.5 + 0.5 * sm(0.1, 0.8, t.ao))

    def rope(self, t, name) -> None:
        Q = t.Q
        fib, mid = fbm(Q, [900, 900, 500], 2, 31), fbm(Q, 42, 3, 9)
        old = self.rec.get("belt", {}).get("grey") if name in ("belt", "tail") else None      # a dead man's cord: two colours, and darker
        c = old or self.extra(name).get("colour", ["#45452f", "#7b7353"] if self.mat[name] == "straw" else ["#4a3f2c", "#7a6a4c"])
        t.col[:] = lerp(rgb(c[0]), rgb(c[1]), (0.5 * fib + 0.5 * mid)[:, None])
        t.h += 0.0004 * (fib - 0.5)
        t.mul((0.45 + 0.6 * sm(0.1, 0.9, t.ao)) * (1 - 0.3 * sm(0.5, 0.75, fbm(Q, 20, 3, 90))))
        t.mask[:, 0] = np.clip((0.135 * 1.1 if not old else 0.085) / (t.col ** 2.2 * [0.04, 0.56, 0.40]).sum(1).mean() / 6, 0.03, 1)

    straw = rope

    def metal(self, t, name) -> None:
        Q = t.Q
        mid = fbm(Q, 80, 3, 9)
        t.col[:] = lerp(rgb("#1c1a18"), rgb("#3a3632"), mid[:, None])
        rust = sm(0.45, 0.7, fbm(Q, 120, 3, 12))
        t.mix("#3b2417", rust * 0.6)
        t.h += 0.0003 * (fbm(Q, 400, 2, 5) - 0.5)
        t.rough = (0.45 + 0.35 * rust).astype(np.float32)
        t.iron = (0.8 - 0.5 * rust).astype(np.float32)
        t.mask[:, 0], t.mask[:, 3] = 0.12, 0.5
        t.mul(0.5 + 0.5 * sm(0.1, 0.8, t.ao))

    def iron(self, t, name) -> None:
        """Plate: hammered, blackened with oil and soot, rust in the corners, bare where it rubs."""
        g, Q = self.extra(name), t.Q
        big, mid, fine = fbm(Q, 9, 3, 41), fbm(Q, 42, 3, 42), fbm(Q, 300, 2, 43)
        t.col[:] = lerp(rgb("#3a3937"), rgb("#5c5954"), (0.35 * big + 0.35 * mid + 0.30 * fine)[:, None])
        a, b = cells(Q, np.full(3, 52.0), 44)
        t.h += 0.00055 * np.minimum(a, 0.7) ** 2                                 # hammer marks: shallow bowls
        rub = sm(0.45, 0.85, fbm(Q, 30, 6, 45, 0.66)) * sm(0.55, 0.95, t.ao)
        t.mix("#7c7870", 0.45 * rub)
        t.mix("#a09b91", 0.5 * lines(fbm(Q, [150, 60, 60], 2, 46) * 9, 0.04) * rub)
        W = Q + 0.0022 * np.stack([fbm(Q, 260, 3, 81 + k) - 0.5 for k in range(3)], 1).astype(np.float32) * 2      # or the noise's cells show as squares
        run = fbm(W, [150, 150, 11], 3, 47)                                       # it creeps down from seams and dents, in streaks
        spot = fbm(W, 34, 6, 50, 0.68)
        rust = np.clip(sm(0.50, 0.70, 0.62 * spot + 0.38 * run) * 0.9 + 1.2 * sm(0.80, 0.40, t.ao), 0, 1) * g.get("rust", 0.75)
        t.mix("#33211a", rust * (0.45 + 0.40 * mid))
        t.mix("#4f2f1c", rust * sm(0.58, 0.80, fbm(Q, 210, 3, 48)) * 0.55)
        pit = sm(0.66, 0.74, value(Q, 420, 49)) * rust
        t.h -= 0.00030 * pit
        t.mul(1 - 0.35 * pit)
        t.rough = np.clip(0.54 - 0.12 * rub + 0.30 * rust + 0.10 * (fine - 0.5), 0.40, 0.85).astype(np.float32)
        t.iron = (1.0 - 0.65 * np.clip(rust * 1.3, 0, 1)).astype(np.float32)
        t.mask[:, 0], t.mask[:, 3] = 0.12, 0.5
        t.mul(0.35 + 0.65 * sm(0.1, 0.8, t.ao))

    def wood(self, t, name) -> None:
        """Old split boards; the grain runs along the forearm on a shield, along the grip on a knife."""
        g, Q = self.extra(name), t.Q
        along = [9, 170, 90] if name == "gear_board" else [260, 260, 14]
        c = g.get("colour", ["#33271a", "#5a4830"])
        grain, broad = fbm(Q, along, 4, 51), fbm(Q, 14, 3, 52)
        t.col[:] = lerp(rgb(c[0]), rgb(c[1]), (0.65 * grain + 0.35 * broad)[:, None])
        split = sm(0.62, 0.72, fbm(Q, [along[0] * .6, along[1] * 2.2, along[2] * 2.2] if name == "gear_board" else along, 3, 53))
        t.h += 0.0005 * (grain - 0.5) - 0.0007 * split
        t.mul(1 - 0.5 * split)
        t.mix("#6b6454", 0.35 * sm(0.5, 0.7, fbm(Q, 33, 3, 54)))                 # grey where the weather got at it
        t.mix("#14100c", 0.6 * sm(0.55, 0.75, fbm(Q, 17, 4, 55)))
        t.rough = (0.78 + 0.12 * grain).astype(np.float32)
        t.mask[:, 2] = 0.95
        t.mul(0.4 + 0.6 * sm(0.1, 0.8, t.ao))

    def hide(self, t, name) -> None:
        import mantle
        mantle.paint(self, t, name)

    def bone(self, t, name) -> None:
        self.plain(t, name, ["#6f6652", "#a59a80"], [40, 40, 300], .55, 0.10)

    def horn(self, t, name) -> None:
        self.plain(t, name, ["#1b1612", "#41362b"], [50, 50, 400], .5, 0.2)

    def thread(self, t, name) -> None:
        """Once red."""
        self.plain(t, name, ["#33201c", "#57352e"], [500, 500, 500], .9, 0.2)

    def bark(self, t, name) -> None:
        """Birch: pale and papery outside, with dark slits across."""
        self.plain(t, name, ["#6b655a", "#a8a294"], [60, 60, 60], .75, 0.30)
        slit = sm(0.66, 0.74, fbm(t.Q, [70, 70, 420], 2, 58))
        t.mix("#241d17", 0.8 * slit)
        t.h -= 0.0003 * slit

    def parchment(self, t, name) -> None:
        """Folded, handled for years, close written; nothing of it can be read."""
        self.plain(t, name, ["#7a6d54", "#a0917a"], [18, 18, 18], .70, 0.25)
        x, z = t.Q[:, 0] + 0.25 * t.Q[:, 2], t.Q[:, 2] - 0.25 * t.Q[:, 0]
        ink = lines(z / 0.0062, 0.42) * sm(0.40, 0.56, value(np.stack([x, np.floor(z / 0.0062), 0 * x], 1).astype(np.float32), [420, 1, 1], 59))
        ink *= sm(0.30, 0.42, value(np.stack([x, np.floor(z / 0.0062), 0 * x], 1).astype(np.float32), [75, 1, 1], 60))
        t.mix("#2a2119", 0.75 * ink)

    def plain(self, t, name, tones, grain, rough, dirt) -> None:
        c, Q = self.extra(name).get("colour", tones), t.Q
        t.col[:] = lerp(rgb(c[0]), rgb(c[1]), (0.55 * fbm(Q, grain, 3, 56) + 0.45 * fbm(Q, 30, 3, 57))[:, None])
        t.h += 0.0002 * (fbm(Q, [6 * g for g in grain], 2, 5) - 0.5)
        t.mix("#2a221a", dirt * sm(0.4, 0.7, fbm(Q, 60, 4, 55)) + 0.5 * sm(0.8, 0.4, t.ao))
        t.rough[:] = rough
        t.mask[:, 0] = np.clip(0.135 * 1.2 / (t.col ** 2.2 * [0.04, 0.56, 0.40]).sum(1).mean() / 6, 0.03, 1)
        t.mul(0.5 + 0.5 * sm(0.1, 0.8, t.ao))

    def crushed(self, t, name) -> np.ndarray:
        """0..1: how much the cloth here is pushed together in the T-pose and opens again when the arms hang, as it was sewn."""
        C = np.load(self.d / "cloth.npz")
        if name + ".v" not in C.files:
            return np.zeros(t.n, np.float32)
        v, f = C[name + ".v"], C[name + ".f"].copy()
        f[f[:, 3] < 0, 3] = f[f[:, 3] < 0, 2]
        T = np.einsum("vb,bij->vij", C[name + ".w"], C["mats"])
        rest = np.linalg.solve(T[:, :3, :3], (v - T[:, :3, 3])[..., None])[..., 0]
        size = lambda p: np.linalg.norm(np.cross(p[f[:, 2]] - p[f[:, 0]], p[f[:, 3]] - p[f[:, 1]]), axis=1)
        a, b = np.zeros(len(v)), np.zeros(len(v))
        for k in range(4):
            np.add.at(a, f[:, k], size(v))
            np.add.at(b, f[:, k], size(rest))
        far, near = cKDTree(rest).query(t.pos, 6, workers=-1)
        w = 1 / (far + 1e-4)
        return sm(1.2, 1.7, ((a / (b + 1e-12))[near] * w).sum(1) / w.sum(1))

    def opened(self, t, k) -> None:
        """Where the T-pose is much darker than the poses people are seen in (shade.py), those poses' shade."""
        if not (self.d / "shade.npz").exists():            # the infant: one bundle, always as it was baked
            return
        z = np.load(self.d / "shade.npz")
        on = z["part"] == k
        side = 0.02                                        # metres; keeps the inside of a cloth apart from its outside
        far, near = cKDTree(np.c_[z["pos"][on], z["n"][on] * side]).query(np.c_[t.pos, t.N * side], 4, workers=-1)
        w = 1 / (far + 1e-4)
        w /= w.sum(1, keepdims=True)
        flat, seen = (((z[q][on])[near] * w).sum(1).astype(np.float32) for q in ("flat", "seen"))
        t.ao += np.maximum(seen ** 0.7 - t.ao, 0) * sm(0.05, 0.25, seen - flat)

    def legs_lit(self, t) -> None:
        """The legs from the knee up, never quite dark: a deep lunge or a fall lays a thigh bare that saw no sky in any pose of shade.py,
        and in the game it was a black hole in the skirt. Bare legs and hides are in sight anyway and keep their own shade."""
        if self.rec["skin"].get("beast") or self.rec.get("legs", {}).get("bare") or any("skirt" in g for g in self.rec["garments"]):
            return
        z = t.pos[:, 2]                                    # least light on them: from the knees that show below a tunic up to the hip
        t.ao = np.maximum(t.ao, 0.72 * (abs(t.pos[:, 0]) < 0.40) * sm(self.hem - 0.26, self.hem - 0.14, z) * (1 - sm(0.80, 1.00, z)))

    def run(self) -> None:
        import strips
        for k, n in enumerate(self.parts):
            t0 = time.time()
            t = Texels(self.d, [k + 1], self.S, self.P.stature, self.off)
            self.opened(t, k)
            if n.startswith("gear"):           # plates slide on each other: no hard shadow of how they lay in the T-pose
                t.ao = 0.72 + 0.28 * t.ao
            m = self.mat[n]
            if m == "skin":
                self.skin(t)
                self.legs_lit(t)
                if self.rec["skin"].get("sack"):
                    import straw
                    straw.sack(self, t, self.rec["skin"]["sack"])
                if self.rec["skin"].get("beast"):
                    import beast
                    beast.hide(self, t, self.rec["skin"]["beast"])
            elif m in ("wool", "linen", "quilt", "hide"):
                # Creases of the T-pose open in motion: a steep baked slope at the bottom of one would face away from the sky, a black sliver.
                t.B[:, :2] *= (0.2 + 0.8 * sm(0.25, 0.75, t.ao))[:, None]
                t.B[:, :2] *= np.minimum(1, 0.9 * t.B[:, 2] / np.maximum(np.linalg.norm(t.B[:, :2], axis=1), 1e-6))[:, None]
                t.B /= np.linalg.norm(t.B, axis=1)[:, None]
                opens = self.crushed(t, n)
                t.B[:, :2] *= 1 - 0.8 * opens[:, None]
                t.B /= np.linalg.norm(t.B, axis=1)[:, None]
                shade = t.ao + (1 - t.ao) * 0.85 * opens
                t.ao = np.cbrt(shade ** 3 + 0.42 ** 3).clip(0, 1)               # what the dirt goes by
                (self.hide if m == "hide" else self.cloth)(t, n)
                t.ao = np.cbrt(shade ** 3 + 0.6 ** 3).clip(0, 1)
            else:
                getattr(self, m)(t, n)
            self.put(t)
            print("painted", n, t.n, round(time.time() - t0, 1), "s", t.col.mean(0).round(3), flush=True)
        AL = strips.paint(self)
        np.savez(self.d / "tex.npz", A=self.A, AL=AL, N=self.Nm, R=self.R, I=self.I, G=self.G, M=self.M, O=self.O)


if __name__ == "__main__":
    Painter(recipe(sys.argv[1])).run()
