"""Armour and other stiff gear: each function gets the Maker (geo.py) and its entry in the recipe's "gear" ({"kind", "side", ...}).

Every piece hangs on ONE bone, so that iron and boards never bend: `weights` 1.0 on it, and the whole piece belongs to that bone's segment
(export.py reads `bone` from the object). Shapes are found by rays from inside the wearer through the finished clothes, so a plate always lies
over what is worn. Built in the T-pose; lengths in real metres times M.u.
"""
from base import *

from scipy.interpolate import PchipInterpolator
from scipy.ndimage import map_coordinates

from extras import grid, merge, pipe
from mantle import find, leg, thong          # noqa: F401  (kinds of a recipe's "gear")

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

    def __init__(self, M, over=("dress", "hood", "wrap")) -> None:
        self.M, self.P, self.u = M, M.P, M.u
        worn = [o for n, o in M.hi.items() if n in M.kind and M.kind[n] in over] + [M.hi["body"]]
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


def on_head(M, e, sits, room):
    """The outline of the head at the height where a hat sits: its middle, half its width and half its depth."""
    P, u = M.P, M.u
    H = M.fine[M.fine[:, 2] > M.neck + 0.05 * u]
    zb = P.z(e.get("sits", sits))
    q = H[abs(H[:, 2] - zb - 0.02 * u) < 0.02 * u]
    room = e.get("room", room) * u
    return np.array([0.0, (q[:, 1].min() + q[:, 1].max()) / 2, zb]), abs(q[:, 0]).max() + room, float(np.ptp(q[:, 1])) / 2 + room


def tipped(p, c, tilt, side):
    """Points round the middle of the head, tilted back (negative) and to one side, put on it."""
    ct, st, cs, sn = math.cos(tilt), math.sin(tilt), math.cos(side), math.sin(side)
    p = np.stack([p[:, 0], ct * p[:, 1] - st * p[:, 2], st * p[:, 1] + ct * p[:, 2]], 1)
    return np.stack([cs * p[:, 0] + sn * p[:, 2], p[:, 1], -sn * p[:, 0] + cs * p[:, 2]], 1) + c


def helm(M, e) -> None:
    """An iron kettle hat: a riveted band, a low crown with a ridge and a bent brim. The eyes stay free."""
    S, P, u = Smith(M), M.P, M.u
    c, ax, ay = on_head(M, e, 1.692, 0.016)
    zb = c[2]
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
        return tipped(np.stack([x, y, zz + lip + ridge * (rr < .97)], 1), c, tilt, side)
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
    o.vertex_groups.clear()
    weights(o, P.names, W)
    o["bone"] = "Head"


def hat(M, e) -> None:
    """A wide felt hat that has lost its shape in the rain: a dented crown with a cord, a sagging brim. Worn tilted back, the eyes stay free."""
    S, P, u = Smith(M), M.P, M.u
    c, ax, ay = on_head(M, e, 1.700, 0.012)
    top = P.top + 0.030 * u - c[2]
    brim = e.get("brim", 0.115) * u
    tilt, side = math.radians(e.get("tilt", -13)), math.radians(e.get("lean", 5))
    R = np.random.default_rng(e.get("seed", 7))
    ph = R.uniform(0, 2 * np.pi, 8)
    hit = dents(e.get("seed", 7), 8, 0.010 * u, 0.10)
    k = np.array([0, .10, .20, .30, .38, .44, .49, .53, .58, .68, .84, 1.0])
    curve = [PchipInterpolator(k, q) for q in (
        [.02, .40, .72, .90, .97, 1.0, 1.015, 1.03, 1.03, 1.03, 1.03, 1.03],         # round
        [1.0, .995, .93, .74, .44, .18, .04, 0, 0, 0, 0, 0],                         # high
        [0, 0, 0, 0, 0, 0, 0, .02, .12, .36, .71, 1.0])]                             # out over the brim

    def fn(s, t):
        a = 2 * np.pi * t
        rr, zz, w = (q(s) for q in curve)
        w = np.maximum(w, 0)
        wide = brim * (1 + 0.05 * np.sin(3 * a + ph[0]) + 0.02 * np.sin(7 * a + ph[1]) + 0.008 * np.sin(23 * a + ph[2]))
        z = zz * top - 0.021 * u * np.exp(-(rr * np.sin(a + .1) / .24) ** 2) * ss(.36, .08, s)              # pinched along the top
        z -= brim * (0.05 * w + 0.13 * w ** 2 * (1 + 0.8 * np.cos(2 * a)))                                   # it sags before and behind
        z += w ** 1.5 * brim * (0.13 * np.sin(2 * a + ph[3]) + 0.09 * np.sin(3 * a + ph[4]) + 0.02 * np.sin(5 * a + ph[5]))
        z += w ** 2 * brim * 0.42 * np.exp(-(np.angle(np.exp(1j * (a - e.get("up", 1.9)))) / .55) ** 2)      # one side turned up
        z += 0.0015 * u * w * np.sin(17 * a + ph[6] + 6 * w)
        d = hit(s, t) * (1 - w) + 0.004 * u * np.sin(4 * a + ph[7]) * ss(.45, .2, s)
        return tipped(np.stack([(ax * rr + d + wide * w) * np.sin(a), -(ay * rr + d + wide * w) * np.cos(a), z], 1), c, tilt, side)
    core = lambda p: np.broadcast_to(c + [0, 0, 0.03], p.shape)
    lo, _, _ = S.sheet(fn, [0, .05, .11, .17, .23, .30, .37, .44, .50, .56, .66, .78, .90, 1], 34, 0.005 * u, core, True)
    hi, _, _ = S.sheet(fn, 150, 420, 0.004 * u, core, True)
    S.put("hat", lo, hi, "wool", "Head")

    def cord(na, nb, fine):
        a = np.linspace(0, 1, na, endpoint=False)
        ring = fn(np.full(na, .455), a) + 0.0045 * u * np.stack([np.sin(2 * np.pi * a), -np.cos(2 * np.pi * a), 0 * a], 1)
        r = 0.0052 * u * np.ones(na)
        v, f = pipe(ring, r, nb, True)
        if fine:                                             # two strands laid round each other
            q = np.linspace(0, 2 * np.pi, nb, endpoint=False)
            swell = 0.72 + 0.34 * abs(np.cos(q[None] + 2 * np.pi * 34 * a[:, None]))
            v = (np.repeat(ring, nb, 0) + (v - np.repeat(ring, nb, 0)) * swell.reshape(-1, 1))
        return v, f
    S.put("hatcord", cord(34, 5, False), cord(900, 14, True), "rope", "Head")


def torso(M, e) -> None:
    """Breastplate and backplate, joined by leather over the shoulders and at the sides. `only` breast: the straps end behind, under a cloak."""
    S, P, u = Smith(M, ("dress", "hood")), M.P, M.u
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
        bare = which not in e.get("only", ("breast", "back"))
        g = spread(np.maximum(g, np.quantile(g, .1)), 4 if front else 9) + (0.002 if bare else 0.007 if front else 0.0095) * u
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
        if not bare:
            S.cover(p, q, 0.004 * u, "spine_03")
        hi, p, q = S.sheet(fn, 170, 260, 0.003 * u, core)
        at = [(12, j) for j in range(16, 250, 38)] + [(80, 7), (80, 253), (45, 7), (45, 253)]
        if not bare:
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
            o.vertex_groups.clear()
            weights(o, P.names, W)
            o["bone"] = "spine_03"
            if tag == "top":
                hold = [(q[k] + N[k] * 0.0035 * u, N[k]) for k in (1, len(q) - 2)]
                S.put(f"hold_{side}", merge(S.studs(hold, 0.007 * u)), merge(S.studs(hold, 0.007 * u)), "iron", "spine_03")


def nail(c, n, long, m, up):
    """A forged spike on a plate: a flattened foot, four soft edges, the point blunted and a little bent upwards."""
    n = np.asarray(n) / np.linalg.norm(n)
    a = np.cross(n, up)
    a /= np.linalg.norm(a)
    b = np.cross(a, n)
    v = []
    for h, r in ((-.06, .30), (.02, .30), (.05, .175), (.30, .130), (.62, .080), (.90, .036), (1.0, .012)):
        for x in np.linspace(0, 2 * np.pi, m, endpoint=False):
            sq = 1 + 0.10 * math.cos(4 * x) * (h > .04)
            v.append(c + n * h * long + b * 0.10 * long * max(h, 0) ** 2 + (a * math.cos(x) + b * math.sin(x)) * r * long * sq)
    k = 7 * m
    return v, grid(7, m) + [tuple(range(m))[::-1], tuple(k - m + i for i in range(m))]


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
        # `spikes`: [plate, along it, round it, length in metres], forged nails driven through from below
        nails = [(p[int(s_ * 89), int(t_ * 259)], q[int(s_ * 89), int(t_ * 259)], long_) for k_, s_, t_, long_ in e.get("spikes", []) if k_ == k]
        lo = merge([lo, *(nail(c, w, l * u, 6, up) for c, w, l in nails)])
        S.put(f"plate{k}_{side}", lo, merge([hi, *studs, *(nail(c, w, l * u, 28, up) for c, w, l in nails)]), mat, ("clavicle_" if k == 0 else "upperarm_") + side)


def buckler(M, e) -> None:
    """A small round shield of planks with an iron rim and boss, strapped to the back of the forearm."""
    S, P, u, side = Smith(M, ("dress", "hood")), M.P, M.u, e.get("side", "l")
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


def behind(S, line, wide, far, at_least=0.0):
    """The straight line behind the wearer that clears all that is worn along `line` (points in the body): the points, moved back."""
    y = np.array([max(S.reach(p + [x, 0, 0], (0, 1, 0), far) for x in (-wide, 0, wide)) for p in line])
    k = np.linspace(-1, 1, len(line))
    lean = float(np.clip(np.polyfit(k, y, 1)[0], -0.05, 0.05))
    off = float((y - lean * k).max()) + at_least
    return line + np.stack([0 * k, off + lean * k, 0 * k], 1)


def quiver(M, e) -> None:
    """A leather quiver with arrows, on the back behind the right shoulder."""
    S, P, u = Smith(M), M.P, M.u
    R = np.random.default_rng(e.get("seed", 5))
    lean, long, r0 = math.radians(e.get("lean", -16)), 0.50 * u, 0.043 * u
    d = np.array([math.sin(lean), 0, math.cos(lean)])
    mid = np.array([e.get("x", -0.075) * u, P.head["spine_03"][1], P.z(e.get("at", 1.235))])
    line = behind(S, mid + np.linspace(-.5, .5, 8)[:, None] * long * d, r0 * .7, 0.32 * u, r0 * 0.86 + 0.003 * u)
    a0, a1 = line[0], line[-1]
    d = (a1 - a0) / np.linalg.norm(a1 - a0)
    x = np.cross(d, [0, 1.0, 0])
    x /= np.linalg.norm(x)
    y = np.cross(x, d)

    def bag(rows, m, fine):
        v = []
        for k in rows:
            r = np.interp(k, [0, .015, .06, .5, .93, .945, .985, 1.0], [.62, .74, .80, .88, 1.0, 1.10, 1.10, 1.02]) * r0
            for q in np.linspace(0, 2 * np.pi, m, endpoint=False):
                w = r * (1 + (0.022 * math.sin(3 * q + 5 * k) + 0.018 * math.sin(2 * q + 13 * k + 1)))
                if fine:
                    w += 0.0016 * u * math.exp(-(math.sin((q - 1.2) / 2) * 2 / .10) ** 2)                      # the seam
                    w -= 0.0014 * u * sum(math.exp(-((k - z) / .004) ** 2) for z in (.10, .13, .80, .83))        # tooled lines
                v.append(a0 + d * k * long + x * w * math.cos(q) + y * w * 0.84 * math.sin(q))
        n = len(rows)
        for k, w in ((.995, .84), (.90, .80)):                                                                   # the mouth
            v += [a0 + d * k * long + (x * math.cos(q) + y * .84 * math.sin(q)) * r0 * w for q in np.linspace(0, 2 * np.pi, m, endpoint=False)]
        return v, grid(n + 2, m) + [tuple(range(m))[::-1], tuple((n + 1) * m + i for i in range(m))]
    S.put("quiver", bag([0, .02, .08, .5, .925, .945, .985, 1.0], 12, False), bag(np.linspace(0, 1, 260), 120, True), "leather", "spine_03")
    shafts, vanes, fine = [], [], []
    for i in range(e.get("arrows", 8)):
        q, w = 2 * math.pi * i / 8 + R.uniform(-.2, .2), R.uniform(.25, .62) * r0
        foot = a1 - d * 0.045 * u + (x * math.cos(q) + y * .8 * math.sin(q)) * w
        way = d + (x * math.cos(q) + y * .8 * math.sin(q)) * R.uniform(.02, .11) + x * R.normal(0, .03)
        way /= np.linalg.norm(way)
        out = R.uniform(.150, .205) * u
        shafts.append(pipe([foot, foot + way * out], 0.0040 * u, 5))
        fine.append(pipe([foot, foot + way * out * .5, foot + way * out], 0.0040 * u, 12))
        s0 = np.cross(way, [.3, .8, .5])
        s0 /= np.linalg.norm(s0)
        s1, turn = np.cross(way, s0), R.uniform(0, 2)
        for j in range(3):                                   # the feathers: cut slanting, frayed
            o = s0 * math.cos(turn + 2.094 * j) + s1 * math.sin(turn + 2.094 * j)
            t = np.cross(way, o) * 0.0007 * u
            h = R.uniform(.0085, .0115) * u
            pts = [(out - .078 * u, .003 * u), (out - .060 * u, h * .75), (out - .024 * u, h), (out - .012 * u, h * R.uniform(.5, .9)), (out - .012 * u, .003 * u)]
            v = [foot + way * z + o * k + t for z, k in pts] + [foot + way * z + o * k - t for z, k in pts]
            f = [(0, 1, 2, 3, 4), (9, 8, 7, 6, 5)] + [(k, 5 + k, 5 + (k + 1) % 5, (k + 1) % 5) for k in range(5)]
            vanes.append((v, f))
    S.put("quiver_shafts", merge(shafts), merge(fine), "wood", "spine_03")
    S.put("quiver_vanes", merge(vanes), merge(vanes), "straw", "spine_03")


def bow(M, e) -> None:
    """A short hunting bow of yew, strung, across the back outside of everything else."""
    S, P, u = Smith(M), M.P, M.u
    for n, o in M.hi.items():
        if n == "gear_quiver":
            S.trees.append(tree(co(o), [q.vertices[:] for q in o.data.polygons]))
    lean, long, deep = math.radians(e.get("lean", 30)), e.get("long", 1.36) * u, e.get("deep", 0.15) * u
    d = np.array([math.sin(lean), 0, math.cos(lean)])
    b = np.array([math.cos(lean), 0, -math.sin(lean)]) * e.get("side", 1)
    mid = np.array([e.get("x", 0.0) * u, P.head["spine_03"][1], P.z(e.get("at", 1.26))]) - b * deep * .6
    k = np.linspace(-.5, .5, 25)
    bend = lambda k: deep * (1 - (2 * np.abs(k)) ** 2.1)
    limb = mid + k[:, None] * long * d + bend(k)[:, None] * b
    cord = mid + k[:, None] * long * d
    trunk = abs(limb[:, 0]) < P.x(0.19)
    reach = lambda p: S.reach(p, (0, 1, 0), 0.36 * u) if P.z(.7) < p[2] < P.z(1.52) and abs(p[0]) < P.x(.2) else 0.0
    y = np.maximum([reach(p) for p in limb], [reach(p) for p in cord])
    near = y > 0
    slope = float(np.clip(np.polyfit(k[near], y[near], 1)[0], -.10, .10))
    off = float((y - slope * k)[near].max()) + 0.013 * u
    lift = (off + slope * k)[:, None] * [0, 1.0, 0]
    limb, cord = limb + lift, cord + lift

    def stave(n, m, fine):
        kk = np.linspace(-.5, .5, n)
        c = np.stack([np.interp(kk, k, limb[:, j]) for j in range(3)], 1)
        for _ in range(3 if fine else 0):
            c[1:-1] = (c[:-2] + 2 * c[1:-1] + c[2:]) / 4
        t = np.gradient(c, axis=0)
        t /= np.linalg.norm(t, axis=1)[:, None]
        o = np.cross(t, [0, 1.0, 0])
        o /= np.linalg.norm(o, axis=1)[:, None]
        p = np.cross(t, o)
        v = []
        for i, a in enumerate(kk):
            w = (0.0150 - 0.0085 * (2 * abs(a)) ** 1.6) * u * (1 + (0.03 * math.sin(41 * a) + 0.02 * math.sin(97 * a + 1) if fine else 0))
            if fine and abs(abs(a) - .488) < .004:           # the nock
                w *= 0.8
            for x in np.linspace(0, 2 * np.pi, m, endpoint=False):
                v.append(c[i] + (o[i] * math.cos(x) + p[i] * math.sin(x) * 1.12) * w)
        return (v, grid(n, m) + [tuple(range(m))[::-1], tuple((n - 1) * m + i for i in range(m))]), c, o, p
    lo, *_ = stave(20, 6, False)
    hi, c, o, p = stave(500, 32, True)
    S.put("bow", lo, hi, "wood", "spine_03")

    def grip(n, m, fine):
        i = np.linspace(222, 278, n).astype(int)
        return pipe(c[i], [(0.0172 + (0.0011 * abs(math.sin(j * math.pi * 9 / n)) if fine else 0)) * u for j in range(n)], m)
    S.put("bow_grip", grip(3, 7, False), grip(57, 40, True), "leather", "spine_03")
    ends = [c[4], c[-5]]
    S.put("bow_string", pipe(ends, 0.0022 * u, 4), pipe([ends[0], (ends[0] + ends[1]) / 2, ends[1]], 0.0022 * u, 10), "rope", "spine_03")


def baldric(M, e) -> None:
    """A broad strap over one shoulder, across chest and back to the other hip, laid over the garments `over` with the arms hanging.

    At the hip it lies on the first of them: a cloak falls over arm and strap there. What is named in `under` lies over the strap, as a hood
    does whose loose neck it would cut through."""
    P, u = M.P, M.u
    s = 1 if e.get("side", "l") == "l" else -1
    over, w = e["over"], e.get("wide", 0.050) * u
    low = P.z(e.get("low", 1.13))
    loop = [(-0.17 * s, 0.03, low - 0.012), (-0.13 * s, -0.13, low + 0.012), (0.0, -0.17, P.z(1.275)), (0.075 * s, -0.12, P.z(1.44)), (0.105 * s, 0.0, P.z(1.56)),
            (0.085 * s, 0.12, P.z(1.46)), (0.0, 0.17, P.z(1.30)), (-0.13 * s, 0.14, low + 0.02), (-0.17 * s, 0.03, low - 0.006)]
    above = [k for k in M.lo if (M.kind.get(k) == "wrap" and k not in over) or k in e.get("under", [])]
    with M.arms_down(over + above) as hang:
        (q, N), (a, b) = (M.over_shoulder(loop, 64, e.get("lift", 0.002) * u, k, (0.03 * s, 0.02, P.z(1.33))) for k in (over, over[:1]))
        t = ss(P.x(0.10), P.x(0.15), -s * a[:, 0])[:, None]
        q, N = q + (a - q) * t, N + (b - N) * t
        M.band_along("strap_b", q, N, w, 0.0038 * u, "leather", over)
        for k in above:
            M.lift_over(k, "strap_b")
        hang("strap_b", over)
    buckle = e.get("buckle")
    if buckle:
        S = Smith(M)
        a = M.lo["strap_b"]
        v = co(a)
        at = np.array([buckle[0] * s, -0.4, P.z(buckle[1])])
        t = tree(v, [f.vertices[:] for f in a.data.polygons])
        c, n, _, _ = t.ray_cast(Vector(at), Vector((0, 1, 0)))
        if c is not None:
            n = np.array(n) * (1 if n[1] < 0 else -1)
            f = np.array([s * .62, 0, .78]) - n * (np.array([s * .62, 0, .78]) @ n)
            f /= np.linalg.norm(f)
            g = np.cross(n, f)
            ring = lambda m: [np.array(c) + n * 0.004 * u + (f * math.copysign(abs(math.cos(x)) ** .5, math.cos(x)) * .024 + g * math.copysign(abs(math.sin(x)) ** .5, math.sin(x)) * .034) * u
                              for x in np.linspace(0, 2 * np.pi, m, endpoint=False)]
            pin = [np.array(c) + n * 0.005 * u - f * .024 * u, np.array(c) + n * 0.009 * u, np.array(c) + n * 0.005 * u + f * .028 * u]
            S.put("buckle", merge([pipe(ring(12), 0.0036 * u, 5, True), pipe(pin, 0.0026 * u, 4)]),
                  merge([pipe(ring(90), 0.0036 * u, 14, True), pipe(pin, 0.0026 * u, 12)]), "metal", "spine_03")


def vambrace(M, e) -> None:
    """Hard leather round a forearm, laced on the inner side; a cloak falls over it."""
    S, P, u, side = Smith(M, ("dress",)), M.P, M.u, e["side"]
    J, E = P.head["lowerarm_" + side], P.head["hand_" + side]
    long = float(np.linalg.norm(E - J))
    d = (E - J) / long
    up = np.array([0, 0, 1.0]) - d * d[2]
    up /= np.linalg.norm(up)
    ac = np.cross(up, d)
    k0, k1 = e.get("from", 0.24), e.get("to", 0.86)
    half, n, m = math.radians(163), 8, 24
    g = np.zeros((n, m))
    for i, s in enumerate(np.linspace(0, 1, n)):
        for j, t in enumerate(np.linspace(-1, 1, m)):
            g[i, j] = S.reach(J + (E - J) * (k0 + (k1 - k0) * s), up * math.cos(t * half) + ac * math.sin(t * half), 0.11 * u)
    g = spread(np.maximum(g, np.quantile(g, .15)), 5) + 0.0035 * u
    hit = dents(e.get("seed", 2), 5, 0.0016 * u, 0.12)

    def fn(s, t):
        a = (2 * t - 1) * half
        r = look_up(g, s, t) + 0.0016 * u * edge(s, t, .05) + hit(s, t)
        k = k0 + (k1 - k0) * s + 0.035 * (s > .5) * np.cos(a) * (s - .5) * 2 - 0.03 * (s < .5) * np.cos(a) * (.5 - s) * 2
        return J + (E - J) * k[:, None] + (up * np.cos(a)[:, None] + ac * np.sin(a)[:, None]) * r[:, None]
    core = lambda p: J + d * ((p - J) @ d)[..., None]
    bone = "lowerarm_" + side
    lo, p, q = S.sheet(fn, 6, 16, 0.004 * u, core)
    S.cover(p, q, 0.004 * u, bone)
    hi, p, q = S.sheet(fn, 150, 300, 0.003 * u, core)
    S.put("vambrace_" + side, lo, hi, "leather", bone)
    n = 7
    a = [p[int(i), 9] + q[int(i), 9] * 0.0022 * u for i in np.linspace(10, 139, n)]
    b = [p[int(i), 290] + q[int(i), 290] * 0.0022 * u for i in np.linspace(10, 139, n)]
    zig = [x for i in range(n) for x in ((a[i], b[i]) if i % 2 == 0 else (b[i], a[i]))]
    fine = np.concatenate([np.linspace(x, y, 12, endpoint=False) for x, y in zip(zig, zig[1:])] + [zig[-1:]])
    S.put("lace_" + side, pipe(zig, 0.0022 * u, 4), pipe(fine, 0.0022 * u, 10), "rope", bone)
