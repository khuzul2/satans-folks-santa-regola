"""Armour and other stiff gear: each function gets the Maker (geo.py) and its entry in the recipe's "gear" ({"kind", "side", ...}).

Every piece hangs on ONE bone, so that iron and boards never bend: `weights` 1.0 on it, and the whole piece belongs to that bone's segment
(export.py reads `bone` from the object). Shapes are found by rays from inside the wearer through the finished clothes, so a plate always lies
over what is worn. Built in the T-pose; lengths in real metres times M.u.
"""
from base import *

from scipy.interpolate import PchipInterpolator
from scipy.ndimage import map_coordinates

from extras import grid, merge

BONE_SEGMENT = {"Head": 1, "clavicle_l": 0, "clavicle_r": 0, "spine_03": 0, "spine_02": 0, "pelvis": 2, "upperarm_l": 3, "lowerarm_l": 4,
                "upperarm_r": 6, "lowerarm_r": 7, "calf_l": 10, "calf_r": 12}


def spread(a, n, ring=(False, False)):
    """Widens the high places of a grid and rounds them: what lies over cloth touches its crests."""
    for ax in (0, 1):
        q = [np.roll(a, k, ax) if ring[ax] else np.take(a, np.clip(np.arange(a.shape[ax]) + k, 0, a.shape[ax] - 1), ax) for k in (-1, 0, 1)]
        a = np.maximum.reduce(q)
    for _ in range(n):
        for ax in (0, 1):
            q = [np.roll(a, k, ax) if ring[ax] else np.take(a, np.clip(np.arange(a.shape[ax]) + k, 0, a.shape[ax] - 1), ax) for k in (-1, 1)]
            a = 0.5 * a + 0.25 * (q[0] + q[1])
    return a


def look_up(a, s, t):
    """The grid `a` (over s, t in 0..1) read between its points."""
    n, m = a.shape
    return map_coordinates(a, [np.clip(s, 0, 1) * (n - 1), np.clip(t, 0, 1) * (m - 1)], order=3, mode="nearest")


class Smith:
    """Puts pieces on one wearer."""

    def __init__(self, M) -> None:
        self.M, self.P, self.u = M, M.P, M.u
        worn = [o for n, o in M.hi.items() if n in M.kind and M.kind[n] in ("dress", "hood", "wrap")] + [M.hi["body"]]
        self.trees = [tree(baked(o), self.quads(o)) for o in worn]

    @staticmethod
    def quads(o):
        dg = bpy.context.evaluated_depsgraph_get()
        me = o.evaluated_get(dg).to_mesh()
        return [q.vertices[:] for q in me.polygons]

    def reach(self, at, to, far) -> float:
        """How far out the clothes go from `at` in the direction `to`, up to `far`."""
        best = 0.0
        for t in self.trees:
            p, d = Vector(at), Vector(to).normalized()
            gone = 0.0
            for _ in range(12):
                hit, _, _, far_ = t.ray_cast(p, d, far - gone)
                if hit is None:
                    break
                gone += far_ + 1e-4
                best = max(best, gone)
                p = Vector(at) + d * gone
        return best

    def put(self, name, lo, hi, mat, bone, tint=(0, 0)) -> None:
        M = self.M
        a, b = obj("gear_" + name, *lo), obj("gear_" + name, *hi)
        W = np.zeros((len(a.data.vertices), len(self.P.names)))
        W[:, M.ix[bone]] = 1.0
        weights(a, self.P.names, W)
        M.put("gear_" + name, a, b, mat, tint)
        a["bone"] = bone

    def sheet(self, fn, n, m, thick, inside, ring=False):
        """The sheet fn(s, t) with a thickness, closed; `inside` is a point or a line of points that its back faces. `n`: rows, or their places."""
        rows = np.linspace(0, 1, n) if isinstance(n, int) else np.asarray(n, float)
        n = len(rows)
        s, t = np.meshgrid(rows, np.linspace(0, 1, m, endpoint=not ring), indexing="ij")
        p = fn(s.ravel(), t.ravel()).reshape(n, m, 3)
        a = np.gradient(p, axis=0)
        b = np.roll(p, -1, 1) - np.roll(p, 1, 1) if ring else np.gradient(p, axis=1)
        q = np.cross(a, b)
        q /= np.linalg.norm(q, axis=2)[..., None] + 1e-12
        if ((p - inside(p)) * q).sum() < 0:
            q = -q
        v = np.concatenate([p.reshape(-1, 3), (p - q * thick).reshape(-1, 3)])
        k = n * m
        f = grid(n, m, ring) + [tuple(i + k for i in g[::-1]) for g in grid(n, m, ring)]
        turn = range(m) if ring else range(m - 1)
        for r in (0, (n - 1) * m):
            f += [(r + i, r + (i + 1) % m, r + k + (i + 1) % m, r + k + i) for i in turn]
        if not ring:
            for c in (0, m - 1):
                f += [(i * m + c, (i + 1) * m + c, (i + 1) * m + c + k, i * m + c + k) for i in range(n - 1)]
        return (v, f), p, q

    def cover(self, p, q, thick, bone) -> None:
        """Notes the inner face of a plate (from sheet()): what lies below it is strapped down with it, see Maker.under_gear()."""
        n, m = p.shape[:2]
        v = (p - q * thick).reshape(-1, 3)
        f = grid(n, m)
        a = v[list(f[len(f) // 2])]
        if np.cross(a[1] - a[0], a[2] - a[0]) @ q.reshape(-1, 3)[f[len(f) // 2][0]] < 0:
            f = [g[::-1] for g in f]
        self.M.plates.append((tree(v, f), bone))
        self.M.sheets.append(((v, f), bone))

    def studs(self, places, r):
        """Rivet heads: `places` = (point, normal)."""
        out = []
        for c, n in places:
            n = np.asarray(n) / np.linalg.norm(n)
            a = np.cross(n, [0.3, 0.8, 0.5])
            a /= np.linalg.norm(a)
            b = np.cross(n, a)
            v = [np.asarray(c) + n * r * 0.75]
            for h, w in ((0.62, 0.5), (0.35, 0.85), (-0.25, 1.05)):
                v += [np.asarray(c) + n * r * h + (a * math.cos(x) + b * math.sin(x)) * r * w for x in np.linspace(0, 2 * np.pi, 10, endpoint=False)]
            f = [(0, 1 + i, 1 + (i + 1) % 10) for i in range(10)] + [tuple(1 + x for x in g) for g in grid(3, 10)]
            out.append((v, f))
        return out


def edge(s, t, w=0.05, along=(True, True)):
    """1 on the rim of a sheet, falling to 0 inside."""
    d = np.ones_like(s)
    if along[0]:
        d = np.minimum(d, np.minimum(s, 1 - s) / w)
    if along[1]:
        d = np.minimum(d, np.minimum(t, 1 - t) / w)
    return np.exp(-(d * 1.6) ** 2)


def dents(seed, n, deep, wide):
    R = np.random.default_rng(seed)
    q = [(R.uniform(.1, .9), R.uniform(.1, .9), R.uniform(.5, 1) * deep, R.uniform(.6, 1.3) * wide) for _ in range(n)]
    return lambda s, t: -sum(d * np.exp(-((s - a) ** 2 + (t - b) ** 2) / w ** 2) for a, b, d, w in q)


def helm(M, e) -> None:
    """An iron kettle hat: a riveted band, a low crown with a ridge and a bent brim. The eyes stay free."""
    S, P, u = Smith(M), M.P, M.u
    H = M.fine[M.fine[:, 2] > M.neck + 0.05 * u]
    zb = P.z(e.get("sits", 1.692))
    q = H[abs(H[:, 2] - zb - 0.02 * u) < 0.02 * u]
    c = np.array([0.0, (q[:, 1].min() + q[:, 1].max()) / 2, zb])
    room = e.get("room", 0.016) * u
    ax, ay = abs(q[:, 0]).max() + room, float(np.ptp(q[:, 1])) / 2 + room
    top = P.top + 0.020 * u - zb
    brim, drop = e.get("brim", 0.036) * u, e.get("drop", 0.013) * u
    tilt, side = math.radians(e.get("tilt", -12)), math.radians(e.get("lean", 3))
    hit = dents(e.get("seed", 5), 9, 0.0035 * u, 0.055)
    # crown from the top down to the band, then the brim
    k = np.array([0, .10, .22, .36, .50, .63, .74, .80, .86, .92, .97, 1.0])
    curve = [PchipInterpolator(k, q) for q in (
        [.02, .36, .64, .845, .95, .99, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0],                # round
        [1.0, .965, .84, .60, .33, .10, -.03, -.05, -.05, -.05, -.05, -.05],         # high
        [0, 0, 0, 0, 0, 0, 0, .10, .40, .70, .92, 1.0])]                             # out over the brim

    def fn(s, t):
        a = 2 * np.pi * t
        rr, zz, w = (q(s) for q in curve)
        zz = zz * top - drop * w ** 1.3
        zz += w * u * (0.0045 * np.sin(2 * a + 1.1) + 0.003 * np.sin(5 * a + 0.4))
        ridge = 0.006 * u * np.exp(-(np.sin(a) * rr / 0.07) ** 2) * ss(.62, .40, s) if e.get("ridge", True) else 0
        band = 0.0022 * u * ss(.56, .575, s) * ss(.765, .755, s)
        lip = 0.0028 * u * np.exp(-((s - 1) / 0.018) ** 2)
        d = band + hit(s, t) * (1 - w)
        x, y = (ax * rr + d + brim * w) * np.sin(a), -(ay * rr + d + brim * w * 1.05) * np.cos(a)
        p = np.stack([x, y, zz + lip + ridge * (rr < .97)], 1)
        ct, st, cs, sn = math.cos(tilt), math.sin(tilt), math.cos(side), math.sin(side)
        p = np.stack([p[:, 0], ct * p[:, 1] - st * p[:, 2], st * p[:, 1] + ct * p[:, 2]], 1)
        return np.stack([cs * p[:, 0] + sn * p[:, 2], p[:, 1], -sn * p[:, 0] + cs * p[:, 2]], 1) + c
    core = lambda p: np.broadcast_to(c + [0, 0, 0.03], p.shape)
    lo, _, _ = S.sheet(fn, [0, .06, .13, .21, .30, .40, .50, .562, .578, .66, .752, .768, .80, .86, .93, .978, 1], 36, 0.004 * u, core, True)
    hi, p, n = S.sheet(fn, 150, 420, 0.003 * u, core, True)
    row = int(.67 * 149)
    rivets = S.studs([(p[row, j], n[row, j]) for j in range(0, 420, 35)], 0.0042 * u)
    S.put("helm", lo, merge([hi, *rivets]), "iron", "Head")
    # the strap under the chin
    jaw = M.fine[(abs(M.fine[:, 0]) < 0.03) & (M.fine[:, 1] < c[1] - 0.05 * u) & (M.fine[:, 2] > P.z(1.5))]
    zc = float(jaw[:, 2].min())
    a = [(ax * .94, c[1] + 0.005, zb - 0.01 * u), (ax * .93, c[1] - 0.012, zb - 0.07 * u), (ax * .60, c[1] - 0.045 * u, zc + 0.022 * u), (0, c[1] - 0.062 * u, zc - 0.004 * u)]
    a = a + [(-x, y, q_) for x, y, q_ in a[-2::-1]]
    path, N = M.surface_path(a, 40, 0.003 * u, ["body"])
    before = set(M.lo)
    M.band_along("gear_strap", path, N, 0.014 * u, 0.0025 * u, "leather", "body")
    o = M.lo[(set(M.lo) - before).pop()]
    W = np.zeros((len(o.data.vertices), len(P.names)))
    W[:, M.ix["Head"]] = 1.0
    weights(o, P.names, W)
    o["bone"] = "Head"


def torso(M, e) -> None:
    """Breastplate and backplate, joined by leather over the shoulders and at the sides."""
    S, P, u = Smith(M), M.P, M.u
    cy = float(M.P.head["spine_03"][1])
    z0, z1 = P.z(e.get("low", 1.160)), P.z(e.get("high", 1.44))
    wide = lambda z: np.interp(z, [P.z(1.10), P.z(1.27), P.z(1.34), P.z(1.40), P.z(1.47)], np.radians([84, 80, 58, 45, 40]))
    ends = {}
    for which, way in (("breast", -1), ("back", 1)):
        front = way < 0
        n, m = 15, 25

        def place(s, t, which_front=front):
            a = 2 * t - 1
            scoop = (0.050 if which_front else 0.018) * u * np.exp(-(a / 0.42) ** 2)
            z = z0 + (z1 - scoop + 0.022 * u * np.exp(-((abs(a) - .72) / .25) ** 2) - z0) * s
            z += (0.012 * u * a ** 2 - 0.006 * u) * (1 - s)
            return a * wide(z), z
        g = np.zeros((n, m))
        for i, s in enumerate(np.linspace(0, 1, n)):
            for j, t in enumerate(np.linspace(0, 1, m)):
                a, z = place(np.array([s]), np.array([t]))
                d = (math.sin(a[0]), way * math.cos(a[0]), 0.0)
                g[i, j] = S.reach((0, cy, z[0]), d, 0.26 * u)
        g = spread(np.maximum(g, np.quantile(g, .1)), 4 if front else 9) + (0.007 if front else 0.0095) * u
        hit = dents(e.get("seed", 3) + way, 12, 0.0055 * u, 0.075)

        def fn(s, t, g=g, hit=hit, way=way, front=front, place=place):
            a, z = place(s, t)
            r = look_up(g, s, t)
            if front:
                r = r + 0.013 * u * np.exp(-(a / 0.30) ** 2) * np.interp(s, [0, .25, .6, 1], [.5, 1, .8, .1])
            r = r + 0.017 * u * ss(.12, 0, s) + 0.0035 * u * edge(s, t, .035) + hit(s, t)
            return np.stack([r * np.sin(a), cy + way * r * np.cos(a), z], 1)
        core = lambda p: np.stack([0 * p[..., 0], 0 * p[..., 0] + cy, p[..., 2]], -1)
        lo, p, q = S.sheet(fn, 11, 19, 0.004 * u, core)
        S.cover(p, q, 0.004 * u, "spine_03")
        hi, p, q = S.sheet(fn, 170, 260, 0.003 * u, core)
        at = [(12, j) for j in range(16, 250, 38)] + [(80, 7), (80, 253), (45, 7), (45, 253)]
        S.put(which, lo, merge([hi, *S.studs([(p[i, j], q[i, j]) for i, j in at], 0.0045 * u)]), "iron", "spine_03")
        on = lambda i, j, p=p, q=q: (p[i, j] + q[i, j] * 0.0012 * u, q[i, j])            # the strap's end lies on the plate
        ends[which] = {1: on(np.linspace(138, 169, 6).astype(int), 226), -1: on(np.linspace(138, 169, 6).astype(int), 33)}
        ends[which + "_side"] = {1: on(62, np.linspace(236, 259, 6).astype(int)), -1: on(62, np.linspace(23, 0, 6).astype(int))}
    onto = [n for n in M.lo if n in M.kind and M.kind[n] in ("dress", "hood")]
    for s, side in ((1, "l"), (-1, "r")):
        for tag, w in (("top", 0.036), ("side", 0.028)):
            key = "" if tag == "top" else "_side"
            (a, an), (b, bn) = ends["breast" + key][s], ends["back" + key][s]
            if tag == "side":                  # a short bridge; the sleeve is too near to feel for the coat here
                k = np.linspace(0, 1, 14)[1:-1, None]
                q = a[-1] * (1 - k) + b[-1] * k + np.sin(np.pi * k) * [0.006 * u * s, 0, 0]
                N = an[-1] * (1 - k) + bn[-1] * k
            else:
                q, N = M.surface_path([a[-1], (a[-1] + b[-1]) / 2 + [0, 0, 0.035 * u], b[-1]], 22, 0.007 * u, onto)
                q, N = q[1:-1], N[1:-1]
            q, N = np.concatenate([a, q, b[::-1]]), np.concatenate([an, N, bn[::-1]])
            for _ in range(5):                 # the turn from plate to cloth is a soft one
                q[5:-5] = (q[4:-6] + 2 * q[5:-5] + q[6:-4]) / 4
                N[1:-1] = (N[:-2] + 2 * N[1:-1] + N[2:]) / 4
            N /= np.linalg.norm(N, axis=1)[:, None]
            before = set(M.lo)
            M.band_along(f"gear_{tag}_{side}", q, N, w * u, 0.0035 * u, "leather", onto[0])
            o = M.lo[(set(M.lo) - before).pop()]
            W = np.zeros((len(o.data.vertices), len(P.names)))
            W[:, M.ix["spine_03"]] = 1.0
            weights(o, P.names, W)
            o["bone"] = "spine_03"
            if tag == "top":
                hold = [(q[k] + N[k] * 0.0035 * u, N[k]) for k in (1, len(q) - 2)]
                S.put(f"hold_{side}", merge(S.studs(hold, 0.007 * u)), merge(S.studs(hold, 0.007 * u)), "iron", "spine_03")


def shoulder(M, e) -> None:
    """A shoulder of plates: the top one stays with the collarbone, each lower one turns with the upper arm."""
    S, P, u, side = Smith(M), M.P, M.u, e["side"]
    sg = 1 if side == "l" else -1
    mat, size = e.get("mat", "iron"), e.get("size", 1.0)
    J, E = P.head["upperarm_" + side], P.head["lowerarm_" + side]
    d = (E - J) / np.linalg.norm(E - J)
    up = np.array([0, 0, 1.0]) - d * d[2]
    up /= np.linalg.norm(up)
    fw = np.array([0, -1.0, 0]) - d * -d[1]
    fw -= up * (fw @ up)
    fw /= np.linalg.norm(fw)
    lames = e.get("lames", 3)
    long, lap_ = 0.058 * u * size, 0.017 * u * size
    for k in range(lames + 1):
        x0 = (-0.062 * size * u) if k == 0 else (-0.012 * u + (k - 1) * (long - lap_))
        x1 = 0.030 * u * size if k == 0 else x0 + long
        half = math.radians((74 if k == 0 else 96 - 7 * k) * min(1.08, size ** .5))
        n, m = 7, 15
        g = np.zeros((n, m))
        for i, s in enumerate(np.linspace(0, 1, n)):
            for j, t in enumerate(np.linspace(-1, 1, m)):
                x = x0 + (x1 - x0) * s
                g[i, j] = S.reach(J + d * x, up * math.cos(t * half) + fw * math.sin(t * half), 0.15 * u)
        # one round form over all plates, so that they slide on each other
        g = spread(np.maximum(g, np.quantile(g, .25)), 4)
        g = 0.45 * g + 0.55 * g.mean(1, keepdims=True) + (0.007 + 0.0045 * (lames - k)) * u
        hit = dents(e.get("seed", 1) + k, 5, 0.0032 * u, 0.13)

        def fn(s, t, g=g, x0=x0, x1=x1, half=half, hit=hit, k=k):
            a = (2 * t - 1) * half
            r = look_up(g, s, t) + 0.0035 * u * edge(s, t, .10, (True, False)) + 0.002 * u * edge(s, t, .04, (False, True)) + hit(s, t)
            r += 0.006 * u * np.exp(-(a / 0.16) ** 2) * (mat == "iron") * (0.4 + 0.6 * np.sin(np.pi * s))
            x = x0 + (x1 - x0) * s + (0.016 * u * np.cos(a * 1.1) - 0.010 * u) * s
            if mat == "leather":
                r += 0.0022 * u * np.sin(9 * a + k) * s
            return J + d * x[:, None] + (up * np.cos(a)[:, None] + fw * np.sin(a)[:, None]) * r[:, None]
        core = lambda p: J + d * ((p - J) @ d)[..., None]
        lo, p, q = S.sheet(fn, 5, 13, 0.004 * u, core)
        S.cover(p, q, 0.004 * u, ("clavicle_" if k == 0 else "upperarm_") + side)
        hi, p, q = S.sheet(fn, 90, 260, 0.003 * u, core)
        studs = S.studs([(p[i, j], q[i, j]) for i, j in ((14, 14), (14, 245), (76, 14), (76, 245), (14, 90), (14, 170))], 0.0042 * u)
        S.put(f"plate{k}_{side}", lo, merge([hi, *studs]), mat, ("clavicle_" if k == 0 else "upperarm_") + side)


def buckler(M, e) -> None:
    """A small round shield of planks with an iron rim and boss, strapped to the back of the forearm."""
    S, P, u, side = Smith(M), M.P, M.u, e.get("side", "l")
    J, E = P.head["lowerarm_" + side], P.head["hand_" + side]
    d = (E - J) / np.linalg.norm(E - J)
    up = np.array([0, 0, 1.0]) - d * d[2]
    up /= np.linalg.norm(up)
    ac = np.cross(up, d)
    R = e.get("radius", 0.185) * u
    lift = max(S.reach(J + (E - J) * k, up, 0.12 * u) for k in (.3, .5, .7)) + 0.012 * u
    c = J + (E - J) * e.get("along", 0.52) + up * lift
    ph = M.rng.uniform(0, 6)
    n_plank, dome = 5, 0.016 * u
    gap = lambda y: np.min([abs(y - R * (2 * k / n_plank - 1)) for k in range(1, n_plank)], axis=0)

    def disc(nr, na, fine):
        def face(z, sign):
            v = []
            for r in np.linspace(0.02, 1, nr):
                for a in np.linspace(0, 2 * np.pi, na, endpoint=False):
                    q = r * R * (1 + (0.012 * math.sin(7 * a + ph) + 0.008 * math.sin(13 * a) if r > .98 else 0))
                    x, y = q * math.cos(a), q * math.sin(a)
                    h = z + dome * (1 - r ** 2)
                    if fine:
                        g = gap(np.array([y]))[0]
                        h -= sign * 0.0035 * u * math.exp(-(g / (0.0022 * u)) ** 2)
                        h += sign * 0.0016 * u * math.sin(37 * math.floor((y / R + 1) * n_plank / 2) + ph)
                    v.append(c + d * x + ac * y + up * h)
            return v
        a, b = face(0.009 * u, 1), face(0.0, -1)
        k = nr * na
        f = grid(nr, na) + [tuple(i + k for i in g[::-1]) for g in grid(nr, na)]
        f += [((nr - 1) * na + i, (nr - 1) * na + (i + 1) % na, k + (nr - 1) * na + (i + 1) % na, k + (nr - 1) * na + i) for i in range(na)]
        f += [tuple(range(na))[::-1], tuple(k + i for i in range(na))]
        return a + b, f
    S.put("board", disc(4, 26, False), disc(90, 420, True), "wood", "lowerarm_" + side)

    def iron(na, m, nb, fine):
        parts = []
        a = np.linspace(0, 2 * np.pi, na, endpoint=False)
        ring = [c + (d * math.cos(x) + ac * math.sin(x)) * (R * (1.0 + (0.006 * math.sin(3 * x + ph)))) + up * 0.0045 * u for x in a]
        prof = [(-0.013, .0065), (-0.004, .0078), (.004, .0060), (.0045, -.0045), (-.004, -.0070), (-0.013, -.0058)]
        v = [p + (d * math.cos(x) + ac * math.sin(x)) * q * u + up * h * u for q, h in prof for p, x in zip(ring, a)]
        k = len(prof)
        parts.append((v, [(i * na + j, i * na + (j + 1) % na, ((i + 1) % k) * na + (j + 1) % na, ((i + 1) % k) * na + j) for i in range(k) for j in range(na)]))
        br = 0.050 * u
        v = []
        for r in np.linspace(0.03, 1.35, nb):
            for x in np.linspace(0, 2 * np.pi, max(12, na // 3), endpoint=False):
                h = 0.034 * u * math.sqrt(max(0.0, 1 - r * r)) if r < 1 else 0.0
                v.append(c + (d * math.cos(x) + ac * math.sin(x)) * br * r + up * (0.0115 * u + dome * (1 - (br * r / R) ** 2) + h))
        q = max(12, na // 3)
        parts.append((v, grid(nb, q) + [tuple(range(q))[::-1]]))
        if fine:
            at = [(c + (d * math.cos(x) + ac * math.sin(x)) * (R - 0.006 * u) + up * 0.0125 * u, up) for x in np.linspace(0, 2 * np.pi, 14, endpoint=False)]
            at += [(c + (d * math.cos(x) + ac * math.sin(x)) * br * 1.18 + up * (0.0125 * u + dome * .85), up) for x in np.linspace(.4, 2 * np.pi + .4, 6, endpoint=False)]
            parts += S.studs(at, 0.0045 * u)
        return merge(parts)
    S.put("rim", iron(30, 6, 6, False), iron(360, 6, 60, True), "iron", "lowerarm_" + side)
    # two straps round the forearm
    def straps(na, m):
        out = []
        for k in (.30, .72):
            at = J + (E - J) * k
            th = np.linspace(0, 2 * np.pi, na, endpoint=False)
            r = np.array([S.reach(at, up * math.cos(x) + ac * math.sin(x), 0.10 * u) for x in np.linspace(0, 2 * np.pi, 24, endpoint=False)])
            r = np.convolve(np.r_[r[-2:], np.maximum(r, np.median(r)), r[:2]], np.ones(5) / 5, "valid") + 0.003 * u
            rr = np.interp(th, np.linspace(0, 2 * np.pi, 25), np.r_[r, r[0]])
            v = []
            for q, h in ((-.013, -.002), (-.012, .002), (.012, .002), (.013, -.002)):
                v += [at + d * q * u + (up * math.cos(x) + ac * math.sin(x)) * (b + h * u) for x, b in zip(th, rr)]
            out.append((v, [(i * na + j, i * na + (j + 1) % na, ((i + 1) % 4) * na + (j + 1) % na, ((i + 1) % 4) * na + j) for i in range(4) for j in range(na)]))
        return merge(out)
    S.put("grip", straps(12, 4), straps(120, 4), "leather", "lowerarm_" + side)
