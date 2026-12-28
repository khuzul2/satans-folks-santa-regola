"""Armour and other stiff gear: each function gets the Maker (geo.py) and its entry in the recipe's "gear" ({"kind", "side", ...}).

Every piece hangs on ONE bone, so that iron and boards never bend: `weights` 1.0 on it, and the whole piece belongs to that bone's segment
(export.py reads `bone` from the object). Shapes are found by rays from inside the wearer through the finished clothes, so a plate always lies
over what is worn. Built in the T-pose; lengths in real metres times M.u.
"""
from base import *

from scipy.interpolate import PchipInterpolator
from scipy.spatial import ConvexHull, cKDTree
from scipy.ndimage import gaussian_filter1d, map_coordinates, maximum_filter, median_filter

from beast import hooves, horns, spikes      # noqa: F401  (kinds of a recipe's "gear")
from extras import grid, merge, pipe
from mantle import find, leg, thong          # noqa: F401  (kinds of a recipe's "gear")
from noise3 import value
from straw import cowl, stake             # noqa: F401

BONE_SEGMENT = {"Head": 1, "clavicle_l": 0, "clavicle_r": 0, "spine_03": 0, "spine_02": 0, "pelvis": 2, "upperarm_l": 3, "lowerarm_l": 4,
                "upperarm_r": 6, "lowerarm_r": 7, "calf_l": 10, "calf_r": 12, "foot_l": 10, "foot_r": 12, "neck_01": 1, "hand_l": 5, "hand_r": 8}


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


def taut(r):
    """A loop of cloth drawn tight round an outline (its radii at evenly spaced angles): it bridges every hollow."""
    q = np.linspace(0, 2 * np.pi, len(r), endpoint=False)
    u = np.stack([np.cos(q), np.sin(q)], 1)
    side = ConvexHull(u * np.maximum(r, 1e-3)[:, None]).equations
    c = u @ side[:, :2].T
    return np.where(c > 1e-6, -side[:, 2] / np.maximum(c, 1e-6), np.inf).min(1)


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


def scourge(M, e) -> None:
    """A scourge in the fist: a wooden grip bound with cord, and knotted cords that hang as they do while the wearer stands, a little splayed.
    All of it follows the hand's bone: the blows of the clips were made for a stiff one."""
    P, u, side = M.P, M.u, e.get("side", "r")
    s, H, F = (1 if side == "l" else -1), P.head["hand_" + side], P.head["middle_01_" + side]
    rng = np.random.default_rng(e.get("seed", 7))
    palm = H + (F - H) * 0.80 + np.array([0, 0, -0.024]) * u
    d = np.array(e.get("aim", [0.62, -0.78, 0.0])) * [s, 1, 1]
    d = d / np.linalg.norm(d)                                      # held aslant through the palm, the cords on the side of the thumb
    back, long = 0.055 * u, e.get("grip", 0.25) * u
    a, b = palm - d * back, palm + d * (long - back)

    def haft(n, m, fine):
        t = np.linspace(0, 1, n)
        r = (0.0125 + 0.0025 * np.exp(-((t - 0.02) / 0.05) ** 2) + 0.003 * np.exp(-((t - 0.98) / 0.03) ** 2)) * u
        r = r + (0.0006 * u * np.sin(t * 37) * np.sin(t * 91 + 1) if fine else 0)
        r[[0, -1]] *= 0.6
        return pipe(a + (b - a) * t[:, None], r, m)

    def binding(n, m, turns=11):
        t = np.linspace(0, 1, n)
        x = np.cross(d, [0, 0, 1.0])
        x /= np.linalg.norm(x)
        y = np.cross(d, x)
        w = 2 * np.pi * turns * t
        c = a + (b - a) * (0.80 + 0.17 * t)[:, None]
        return pipe(c + (x * np.cos(w)[:, None] + y * np.sin(w)[:, None]) * 0.0155 * u, 0.0021 * u, m)
    S = Smith(M, ())
    bone = "hand_" + side
    S.put("haft", haft(7, 7, False), haft(160, 40, True), "wood", bone)
    S.put("bind", pipe([b - d * 0.05 * u, b - d * 0.03 * u, b - d * 0.004 * u], 0.0175 * u, 7), binding(700, 10), "rope", bone)
    lo, hi = [], []
    hang = np.array(e.get("hang", [0.93, 0.30, -0.20])) * [s, 1, 1]      # where down is for this hand when the wearer stands or walks
    aside = np.cross(d, hang)
    aside /= np.linalg.norm(aside)
    for k in range(e.get("cords", 5)):
        splay, bend, l = rng.normal(0, 0.16), rng.uniform(0.25, 0.45), rng.uniform(0.30, 0.40)
        x = np.linspace(0, 1, 200)
        f = np.clip(x / bend, 0, 1)
        f = f * f * (3 - 2 * f)
        way = d * (1 - f)[:, None] + (hang + aside * splay) * f[:, None] + aside * (0.10 * np.sin(6 * x + 2 * k))[:, None]
        way /= np.linalg.norm(way, axis=1)[:, None]                # out of the grip along it, then over it and down
        way = np.concatenate([[[0, 0, 0]], np.cumsum((way[1:] + way[:-1]) / 2, axis=0) / 199]) * l * u

        def cord(t):
            return b + np.stack([np.interp(t, x, way[:, c]) for c in range(3)], axis=1)
        knots = np.sort(rng.uniform(0.35, 0.92, 2)).tolist() + [0.985]
        thick = lambda t: (0.0031 + sum(0.0052 * np.exp(-((t - q) / (0.014 if len(t) > 50 else 0.05)) ** 2) for q in knots)) * u
        t = np.sort(np.r_[np.linspace(0, 1, 7), knots])
        lo.append(pipe(cord(t), thick(t), 4))
        t = np.linspace(0, 1, 420)
        hi.append(pipe(cord(t), thick(t) * (1 + 0.10 * np.sin(t * l * 900)), 12))
    S.put("cords", merge(lo), merge(hi), "rope", bone)


def twisted(path, r, m, lay=0.0):
    """A laid rope along `path`: three strands that turn once every `lay` metres (0: a plain round bar)."""
    v, f = pipe(path, r, m)
    if lay:
        p = np.asarray(path, float)
        along = np.r_[0, np.cumsum(np.linalg.norm(np.diff(p, axis=0), axis=1))]
        q = np.linspace(0, 2 * np.pi, m, endpoint=False)
        swell = 1 + 0.20 * (np.abs(np.cos(1.5 * (q[None] + 2 * np.pi * along[:, None] / lay))) - 0.6)
        v = (p[:, None] + (v.reshape(len(p), m, 3) - p[:, None]) * swell[..., None]).reshape(-1, 3)
    return v, f


def timber(a, b, side, w, d, seed, fine):
    """A beam hewn with the axe from `a` to `b`: `w` wide along `side`, `d` deep. Its faces are a row of shallow flats, its edges are broken, and
    drying has split it."""
    a, b = np.asarray(a, float), np.asarray(b, float)
    long = np.linalg.norm(b - a)
    t = (b - a) / long
    x = np.asarray(side, float) - t * (np.asarray(side, float) @ t)
    x /= np.linalg.norm(x)
    y = np.cross(t, x)
    R = np.random.default_rng(seed)
    knots = np.linspace(0, 1, 6)
    bend = np.stack([np.interp(np.linspace(0, 1, 60), knots, R.normal(0, 0.006, 6)) for _ in range(2)], 1)
    girth = np.interp(np.linspace(0, 1, 60), knots, R.uniform(0.93, 1.07, 6))
    m, rows = (120, int(long / 0.006)) if fine else (8, 7)
    s = np.linspace(0, 1, rows)
    if fine:                                              # around: a rectangle with broken corners
        q = np.linspace(0, 2 * np.pi, m, endpoint=False) + 1e-4
        c, z = np.cos(q), np.sin(q)
        k = 1.0 / np.maximum(np.abs(c), np.abs(z))
        k = np.minimum(k, 1.80 / (np.abs(c) + np.abs(z)))
        ring = np.stack([c * k, z * k], 1)
    else:
        e = 0.84
        ring = np.array([(1, e), (e, 1), (-e, 1), (-1, e), (-1, -e), (-e, -1), (e, -1), (1, -e)])
    k = np.stack([np.interp(s, np.linspace(0, 1, 60), bend[:, i]) for i in (0, 1)], 1)
    g = np.interp(s, np.linspace(0, 1, 60), girth)
    ends = np.ones(rows)
    p = a + t * (s * long)[:, None] + x * k[:, :1] + y * k[:, 1:]
    size = np.broadcast_to((g * ends)[:, None], (rows, len(ring))).copy()
    if fine:
        face = np.where(np.abs(ring[:, 0]) > np.abs(ring[:, 1]), np.where(ring[:, 0] > 0, 0, 1), np.where(ring[:, 1] > 0, 2, 3))
        place = np.where(face < 2, ring[:, 1], ring[:, 0])
        S = s * long
        deep = np.zeros_like(size)
        for n in range(4):                                # the axe's flats: each stroke leaves a shallow scoop with a sharp lip
            cuts = np.cumsum(R.uniform(0.05, 0.13, int(long / 0.05)))
            slant = R.uniform(-0.03, 0.03, len(cuts) + 1)
            scoop = R.uniform(0.0008, 0.0032, len(cuts) + 1)
            at = S[:, None] + place[None] * 0.02
            i = np.clip(np.searchsorted(cuts, at), 0, len(cuts) - 1)
            lo_, hi_ = np.r_[0, cuts][i], cuts[i]
            u = (at - lo_) / np.maximum(hi_ - lo_, 1e-4)
            deep += (face[None] == n) * (scoop[i] * (1 - (2 * u - 1) ** 2) + 0.0022 * (0.5 + slant[i] * 10 * place[None]) * (u - 0.5))
        Q = np.stack([np.broadcast_to(S[:, None], deep.shape), np.broadcast_to(ring[None, :, 0] * w / 2, deep.shape), np.broadcast_to(ring[None, :, 1] * d / 2, deep.shape)], -1).reshape(-1, 3) + seed
        grain = value(Q, [9, 260, 260], 3) - 0.5
        split = value(Q, [2.2, 55, 55], 5)
        crack = np.exp(-((split - 0.5) / 0.012) ** 2) * ss(0.45, 0.7, value(Q, [5, 20, 20], 6))
        deep = deep - (0.0010 * grain - 0.0065 * crack).reshape(deep.shape)
        chew = np.exp(-S / 0.05)[:, None] * 0.010 * value(Q, 45, 8).reshape(deep.shape) if long > 1.5 else 0        # the foot is dragged over stones
        size = size - (deep + chew) / (min(w, d) / 2)
    v = p[:, None] + size[..., None] * (ring[None, :, :1] * w / 2 * x + ring[None, :, 1:] * d / 2 * y)
    n = len(ring)
    f = grid(rows, n) + [tuple(range(n))[::-1], tuple((rows - 1) * n + i for i in range(n))]
    return v.reshape(-1, 3), f


def cross(M, e) -> None:
    """A tall rough cross lashed to the back, its foot behind the heels: two hewn beams, cord round their joint, and two ropes that hold it, over each
    shoulder to the other flank."""
    P, u = M.P, M.u
    r = e.get("rope", 0.0095) * u
    loops = []
    with M.arms_down(["body"] + [k for k in M.lo if M.kind.get(k) == "hood"]) as hang:
        for s in (1, -1):
            low = P.z(1.16 - 0.03 * s)
            loop = [(-0.15 * s, 0.05, low), (-0.13 * s, -0.12, low + 0.02), (-0.01 * s, -0.17, P.z(1.27)), (0.08 * s, -0.12, P.z(1.42)), (0.115 * s, 0.0, P.z(1.55)),
                    (0.085 * s, 0.12, P.z(1.45)), (0.0, 0.17, P.z(1.31)), (-0.11 * s, 0.14, low + 0.03), (-0.15 * s, 0.05, low + 0.004)]
            q, N = M.over_shoulder(loop, 72, r * (0.75 + 0.9 * (s < 0)), ["body"], (0.0, 0.02, P.z(1.33)))
            c = np.array([0.0, 0.02, P.z(1.33)])                       # a closed loop, drawn tight: no single ray may throw it out
            far = np.linalg.norm(q[:-1] - c, axis=1)
            calm = median_filter(far, 13, mode="wrap")
            far = gaussian_filter1d(np.where(far > calm + 0.03 * u, calm, np.maximum(far, calm)), 1.0, mode="wrap")
            q[:-1] = c + (q[:-1] - c) / np.linalg.norm(q[:-1] - c, axis=1)[:, None] * far[:, None]
            q[-1] = q[0]
            name = "rope_" + ("a" if s > 0 else "b")
            t = np.linspace(0, len(q) - 1, 900)
            path = np.stack([np.interp(t, np.arange(len(q)), q[:, j]) for j in range(3)], 1)
            lo, hi = obj(name, *twisted(q[::3], r, 5)), obj(name + "_hi", *twisted(path, r, 16, 0.034 * u))
            M.bind(lo, 2, ["body"])
            M.put(name, lo, hi, "rope")
            for k in M.lo:
                if M.kind.get(k) == "hood":
                    M.lift_over(k, name)
            hang(name, ["body"])
            loops.append(q)
    S = Smith(M)
    for n in ("rope_a", "rope_b"):
        S.trees.append(tree(co(M.hi[n]), [f.vertices[:] for f in M.hi[n].data.polygons]))
    w, d, tall = e.get("wide", 0.125) * u, e.get("deep", 0.085) * u, e.get("tall", 2.42) * u
    foot, top = np.array([0.0, e.get("foot", 0.40) * u, 0.035]), np.array([0.0, e.get("head", 0.17) * u, tall])
    z = np.linspace(P.z(0.95), P.top, 24)                                        # where it lies on the back
    k = (z - foot[2]) / (top[2] - foot[2])
    mid = P.head["spine_03"][1]
    back = np.array([max(S.reach([x, mid, h], (0, 1, 0), 0.4 * u) for x in (-0.05 * u, 0, 0.05 * u)) for h in z]) + mid
    push = max(0.0, float((back + d / 2 + 0.002 * u - (foot[1] + (top[1] - foot[1]) * k)).max()))
    foot[1] += push
    top[1] += push
    print("cross moved back %.3f" % push)
    at = foot + (top - foot) * e.get("arms", 0.80)
    half = e.get("arm", 0.58) * u
    tilt = math.radians(e.get("tilt", 2.5))
    across = np.array([math.cos(tilt), 0, math.sin(tilt)])
    behind_ = np.array([0, 1.0, 0]) * d * 0.42
    bone, seed = "spine_02", e.get("seed", 21)
    beams = lambda fine: merge([timber(foot, top, (1, 0, 0), w, d, seed, fine),
                                timber(at - across * half + behind_, at + across * half * 0.96 + behind_, (0, 0, 1), w * 0.92, d * 0.9, seed + 4, fine)])
    S.put("cross", beams(False), beams(True), "wood", bone)

    def lash(m, n, lay):                                                       # cord crossed over the joint, and a few turns round the post below the shoulders
        out = []
        c = at + behind_ * 0.5
        up = (top - foot) / np.linalg.norm(top - foot)
        for sign in (1, -1):
            for j in range(4):
                g = (up + sign * across) / math.sqrt(2)
                o = (up - sign * across) / math.sqrt(2)
                q = np.linspace(0, 2 * np.pi, n) + j
                ell = lambda a, h: (g * a * np.cos(q)[:, None] + np.array([0, 1.0, 0]) * h * np.sin(q)[:, None])
                out.append(twisted(c + o * (j - 1.5) * 0.013 * u + ell(0.098 * u, d * 1.16 + 0.004 * u * (sign > 0)), 0.0058 * u, m, lay))
        return merge(out)
    S.put("lash", lash(4, 13, 0), lash(10, 220, 0.021 * u), "rope", bone)
    turns = []
    for h in (P.z(1.30), P.z(1.315), P.z(1.332)):
        c = foot + (top - foot) * (h - foot[2]) / (top[2] - foot[2])
        turns.append((c, h))

    def hold(m, n, lay):
        q = np.linspace(0, 2 * np.pi, n)
        sq = lambda a: np.sign(a) * np.abs(a) ** 0.55
        return merge([twisted(c + np.stack([sq(np.cos(q)) * (w / 2 + r * 0.8), sq(np.sin(q)) * (d / 2 + r * 0.8), 0.006 * u * np.sin(q + i)], 1), r * 0.9, m, lay) for i, (c, h) in enumerate(turns)])
    S.put("hold", hold(5, 17, 0), hold(14, 260, 0.034 * u), "rope", bone)


def hooks(M, e) -> None:
    """The Sisters' sign: three iron hooks on one ring, hung on a cord round the neck, on the breast."""
    S, P, u = Smith(M), M.P, M.u
    mid = np.array([0.0, P.head["spine_03"][1], P.z(e.get("at", 1.27))])
    on = lambda p, lift: p + np.array([0, -1.0, 0]) * (S.reach(p, (0, -1, 0), 0.4 * u) + lift * u)
    c = on(mid, 0.007)
    size = e.get("size", 1.0) * u

    def ring(n, m):
        q = np.linspace(0, 2 * np.pi, n, endpoint=False)
        return pipe(c + np.stack([np.cos(q) * 0.017, 0 * q, np.sin(q) * 0.017], 1) * size, 0.0031 * size, m, True)

    def claw(turn, n, m):
        t = np.linspace(0, 1, n)
        q = np.clip((t - 0.45) / 0.55, 0, 1) * math.radians(205)                 # a shank, then the bend back up
        s = np.minimum(t, 0.45) / 0.45 * 0.046
        x, z = 0.0165 * (1 - np.cos(q)), -(0.015 + s + 0.0165 * np.sin(q))
        y = -0.004 - 0.012 * np.sin(q * 0.5)
        a, b = math.cos(turn), math.sin(turn)
        p = c + np.stack([x * a - z * b, y, x * b + z * a], 1) * size
        r = np.interp(t, [0, 0.06, 0.45, 0.85, 0.97, 1.0], [0.0042, 0.0032, 0.0031, 0.0024, 0.0010, 0.0003]) * size
        return pipe(p, r * (1 + (0.10 * np.sin(t * 60 + turn * 5) * np.sin(t * 23) if n > 40 else 0)), m)
    turns = [math.radians(k) for k in e.get("turns", (-52, 4, 58))]
    S.put("hooks", merge([ring(9, 4)] + [claw(k, 9, 5) for k in turns]), merge([ring(90, 14)] + [claw(k, 160, 14) for k in turns]), "metal", "spine_03")
    lo, hi = [], []
    for s in (1, -1):
        t = np.linspace(0, 1, 28)[:, None]
        p = mid + np.array([0.008 * s, 0, 0.016]) * u + t * (np.array([0.070 * s * u, 0, P.z(e.get("neck", 1.46)) - mid[2]]))
        q = np.array([on(x, 0.003) for x in p])
        q[:, 1] = np.minimum(q[:, 1], np.convolve(np.pad(q[:, 1], 2, mode="edge"), np.ones(5) / 5, "valid"))
        f = np.linspace(0, len(q) - 1, 260)
        lo.append(pipe(q[::3], 0.0024 * u, 4))
        hi.append(twisted(np.stack([np.interp(f, np.arange(len(q)), q[:, j]) for j in range(3)], 1), 0.0024 * u, 10, 0.010 * u))
    S.put("hooks_cord", merge(lo), merge(hi), "leather", "spine_03")


def bonds(M, e) -> None:
    """What is left of the cord a thrall's hands were tied with: a few turns round the wrist, over the sleeve, a knot and two frayed ends that hang
    down when the arm does."""
    S, P, u, side = Smith(M, ("dress",)), M.P, M.u, e["side"]
    J, E = P.head["lowerarm_" + side], P.head["hand_" + side]
    long = float(np.linalg.norm(E - J))
    d = (E - J) / long
    front = np.array([0, -1.0, 0]) - d * -d[1]
    front /= np.linalg.norm(front)
    down = np.cross(d, front) * (1 if np.cross(d, front)[2] < 0 else -1)
    rng = np.random.default_rng(e.get("seed", 5) + (side == "r"))
    turns, thick = e.get("turns", 3.6), e.get("thick", 0.0034) * u
    k0, k1 = e.get("from", 0.84), e.get("to", 0.93)
    m = 40
    g = np.zeros((6, m))
    for i, k in enumerate(np.linspace(k0 - 0.02, k1 + 0.02, 6)):
        for j in range(m):
            a = 2 * np.pi * j / m
            g[i, j] = S.reach(J + (E - J) * k, front * math.cos(a) + down * math.sin(a), 0.10 * u)
    g = np.minimum(spread(np.maximum(g, 0.02 * u), 2, (False, True)), np.median(g) * 1.35)

    def coil(n):
        t = np.linspace(0, 1, n)
        a = 2 * np.pi * turns * t
        k = k0 + (k1 - k0) * (t + 0.10 * np.sin(a * 0.5 + 1) + 0.05 * np.sin(a))
        r = look_up(g, (k - k0 + 0.02) / (k1 - k0 + 0.04), (a / (2 * np.pi)) % 1.0) + thick * (0.8 + 0.6 * (np.sin(a * 0.5) > 0.6))
        return J + (E - J) * k[:, None] + (front * np.cos(a)[:, None] + down * np.sin(a)[:, None]) * r[:, None]
    bone = "lowerarm_" + side
    knot = J + (E - J) * k1 + front * (look_up(g, np.array([0.9]), np.array([0.0]))[0] + 1.6 * thick)
    lo, hi = [pipe(coil(int(turns * 9)), thick, 4)], [twisted(coil(900), thick, 12, 0.011 * u)]
    q = np.linspace(0, 1, 60)
    for n, m_, out in ((9, 4, lo), (90, 12, hi)):                      # the knot, as a short thick loop
        a = np.linspace(0, 2.6 * np.pi, n)
        out.append(pipe(knot + (d * np.cos(a)[:, None] * 0.9 + down * np.sin(a)[:, None] + front * (0.35 * np.sin(2 * a))[:, None]) * 1.5 * thick, thick, m_))
    for j, l in enumerate(e.get("ends", (0.16, 0.11))):
        bend, aside = rng.uniform(0.10, 0.22), rng.uniform(-0.10, 0.22) + (0.12 if j else -0.05)
        path = knot + (d * (q * l)[:, None] + down * (aside * l * q ** 1.4)[:, None] + front * (0.010 * np.sin(q * np.pi) + bend * l * q * (1 - q))[:, None]) * u
        fray = np.interp(q, [0, 0.86, 0.90, 1.0], [1.0, 1.0, 1.5, 0.5])
        lo.append(pipe(path[::10], (thick * fray)[::10], 4))
        f = np.linspace(0, len(q) - 1, 300)
        fine = np.stack([np.interp(f, np.arange(len(q)), path[:, c]) for c in range(3)], 1)
        hi.append(twisted(fine, thick * np.interp(f, np.arange(len(q)), fray), 12, 0.011 * u))
    S.put("bonds_" + side, merge(lo), merge(hi), "rope", bone)


def linen(M, e) -> None:
    """Strips of linen. Round the head: `loops` [[height, tilt, lean, width, ahead], ...] in the order they were wound, each drawn tight over the
    ones before; tilt lowers its front (90: below the jaw and over the crown), lean its left side, `ahead` moves it forward. With `side` instead: a
    spiral round that forearm, `from`, `to` (shares of its length), `turns`, `width`, and a loose end."""
    if "side" in e:
        return bandaged_arm(M, e)
    S, P, u = Smith(M), M.P, M.u
    o, lo = M.hi["body"], M.lo["body"]
    v, head = baked(o), read_weights(lo, P.names)[:, M.ix["Head"]] > 0.55           # neither neck nor shoulders: a strip bridges them
    own = head[cKDTree(co(lo)).query(v)[1]]
    S.trees = [tree(v, [q for q in S.quads(o) if own[list(q)].all()])]
    skull = v[own & (v[:, 2] > P.z(1.66))]
    y0 = (skull[:, 1].min() + skull[:, 1].max()) / 2
    rng = np.random.default_rng(e.get("seed", 3))
    coarse, fine = [], []
    for k, (height, tilt, lean, wide, ahead) in enumerate(e["loops"]):
        a, b, wide = math.radians(tilt), math.radians(lean), wide * u
        c = np.array([0.0, y0 - ahead * u, P.z(height)])
        front = np.array([0, -math.cos(a), -math.sin(a)])
        left, up = np.array([1.0, 0, 0]), np.array([0, -math.sin(a), math.cos(a)])
        left, up = left * math.cos(b) - up * math.sin(b), up * math.cos(b) + left * math.sin(b)
        n, m = 7, 120
        g = np.array([[S.reach(c + up * (s - .5) * wide, front * math.cos(q) + left * math.sin(q), 0.20 * u) for q in np.linspace(0, 2 * np.pi, m, endpoint=False)] for s in np.linspace(0, 1, n)])
        g = np.array([taut(r) for r in g])
        nose = 1.590 < height - 0.10 * math.sin(a) < 1.665                          # over the nose it bridges the tip, also with few triangles
        near = nose * np.exp(-(((np.arange(m) + m / 2) % m - m / 2) / (0.07 * m)) ** 2)
        g += (maximum_filter(g, (3, 5), mode=("nearest", "wrap")) - g) * near
        g = gaussian_filter1d(g, 0.8, axis=0, mode="nearest")
        g = np.c_[g, g[:, :1]]
        ph, seed = rng.uniform(0, 2 * np.pi, 6), 11 * k + e.get("seed", 3)

        def fn(s, t):
            q = 2 * np.pi * t
            narrow = 1 - 0.10 * np.sin(2 * q + ph[0]) - 0.05 * np.sin(5 * q + ph[1])
            fray = (value(np.stack([60 * t, 0 * t, 9 * (s > .5)], 1), 1, seed) - .5) * 0.004 * u * np.abs(2 * s - 1) ** 6
            w = (s - .5) * wide * narrow + 0.0035 * u * np.sin(q + ph[2]) + 0.002 * u * np.sin(3 * q + ph[3]) + fray
            Q = np.stack([6 * np.cos(q), 6 * np.sin(q), 7 * s + 1.5 * np.sin(q + ph[4])], 1)                     # pleats that run along the strip
            r = look_up(g, w / wide + .5, t) + (0.0022 + 0.0030 * (value(Q, 0.9, seed + 1) - .4) + 0.0012 * (value(Q, 2.2, seed + 2) - .5)) * u
            return c + up * w[:, None] + (front * np.cos(q)[:, None] + left * np.sin(q)[:, None]) * r[:, None]
        core = lambda p, c=c, up=up: c + up * ((p - c) @ up)[..., None]
        _, p, q = S.sheet(fn, 5, 49, 0.0018 * u, core)
        S.cover(p, q, 0.0018 * u, "Head")
        coarse.append(S.sheet(fn, e.get("rows", 3), 38, 0.0018 * u, core, True)[0])
        fine.append(S.sheet(fn, 34, 700, 0.0014 * u, core, True)[0])
        S.trees.append(tree(*S.sheet(fn, 9, 160, 0.0014 * u, core, True)[0]))
    S.put("linen", merge(coarse), merge(fine), "linen", "Head")


def bandaged_arm(M, e) -> None:
    S, P, u, side = Smith(M, ()), M.P, M.u, e["side"]
    J, E = P.head["lowerarm_" + side], P.head["hand_" + side]
    long = float(np.linalg.norm(E - J))
    d = (E - J) / long
    front = np.array([0, -1.0, 0]) - d * -d[1]
    front /= np.linalg.norm(front)
    down = np.cross(d, front) * (1 if np.cross(d, front)[2] < 0 else -1)
    k0, k1, turns, wide = e.get("from", 0.30), e.get("to", 0.95), e.get("turns", 6.5), e.get("width", 0.052) * u / long
    n, m, seed = 24, 48, e.get("seed", 5) + (side == "r")
    ends = k0 - wide, k1 + wide
    g = np.array([[S.reach(J + (E - J) * k, front * math.cos(a) + down * math.sin(a), 0.10 * u) for a in np.linspace(0, 2 * np.pi, m, endpoint=False)] for k in np.linspace(*ends, n)])
    g = np.maximum(g, np.median(g, 1)[:, None] * 0.8)
    g = np.array([taut(r) for r in g])
    g = np.c_[g, g[:, :1]]

    def fn(s, t):
        a = 2 * np.pi * turns * t
        fray = (value(np.stack([70 * t * turns / 6, 0 * t, 9 * (s > .5)], 1), 1, seed) - .5) * 0.10 * np.abs(2 * s - 1) ** 6
        k = k0 + (k1 - k0) * (t + 0.018 * np.sin(a * .37 + 1) + 0.010 * np.sin(a)) + wide * (s - .5 + fray) * (0.92 + 0.14 * np.sin(a * .61))
        Q = np.stack([5 * np.cos(a), 5 * np.sin(a), 6 * s + 7 * np.floor(turns * t)], 1)
        r = look_up(g, (k - ends[0]) / (ends[1] - ends[0]), (a / (2 * np.pi)) % 1.0)
        r = r + (0.0046 - 0.0030 * s + 0.0026 * (value(Q, 0.9, seed + 1) - .4) + 0.0010 * (value(Q, 2.4, seed + 2) - .5)) * u        # each turn lies on the last one
        return J + (E - J) * k[:, None] + (front * np.cos(a)[:, None] + down * np.sin(a)[:, None]) * r[:, None]
    core = lambda p: J + d * ((p - J) @ d)[..., None]
    bone = "lowerarm_" + side
    lo, p, q = S.sheet(fn, 3, int(turns * 11), 0.0018 * u, core)
    hi = S.sheet(fn, 30, int(turns * 170), 0.0014 * u, core)[0]
    tube = lambda s, t: J + (E - J) * (k0 + (k1 - k0) * s)[:, None] + (front * np.cos(2 * np.pi * t)[:, None] + down * np.sin(2 * np.pi * t)[:, None]) * (look_up(g, (k0 + (k1 - k0) * s - ends[0]) / (ends[1] - ends[0]), t) + 0.0012 * u)[:, None]
    _, p, q = S.sheet(tube, 14, 33, 0.001 * u, core)
    S.cover(p, q, 0.001 * u, bone)
    lo, hi = [lo], [hi]
    tail = e.get("tail", 0.11) * u
    if tail:                                             # the loose end, down from the wrist
        rng = np.random.default_rng(seed)
        at, out, sway = fn(np.array([.5]), np.array([1.0]))[0], down * .4 + front * .9, rng.uniform(-.3, .3)
        out /= np.linalg.norm(out)
        across = np.cross(d, out)

        def end(s, t):
            w = (t - .5) * wide * long * (1 - 0.35 * s) * (1 + 0.10 * np.sin(17 * s))
            curl = 0.010 * u * np.sin(4.5 * s + 1) + 0.004 * u * np.cos(5 * t + 6 * s)
            torn = 0.014 * u * (value(np.stack([9 * t, 0 * t, 0 * t], 1), 1, seed + 5) - .5) * s ** 8
            return at + d * (s * tail + torn)[:, None] + across * (w + sway * tail * s ** 1.5)[:, None] + out * (0.003 * u + curl * s)[:, None]
        far = lambda p: at - out * 0.05 * u + 0 * p
        lo.append(S.sheet(end, 5, 3, 0.0018 * u, far)[0])
        hi.append(S.sheet(end, 120, 40, 0.0014 * u, far)[0])
    S.put("linen_" + side, merge(lo), merge(hi), "linen", bone)


def stole(M, e) -> None:
    """A priest's stole over everything he wears: from the nape over both shoulders and down in front to `hem`. It hangs from the breast, over the
    belt, and follows the gown."""
    P, u, over = M.P, M.u, e["over"]
    w, x0, hem = e.get("wide", 0.078) * u, e.get("apart", 0.082) * u, P.z(e.get("hem", 0.50))
    S = Smith(M)
    with M.arms_down(over) as hang:
        T = [tree(co(M.lo[k]), [q.vertices[:] for q in M.lo[k].data.polygons]) for k in [*over, "belt"] if k in M.lo]
        chest = P.z(e.get("breast", 1.36))

        def front(x, z) -> float:
            hits = [t.ray_cast(Vector((x + a * w * .45, -0.9, z)), Vector((0, 1, 0)))[0] for t in T for a in (-1, 0, 1)]
            return min([h[1] for h in hits if h is not None], default=9.0)
        sides, normals_ = [], []
        for s in (1, -1):
            z = np.linspace(chest, hem + (0.02 * u if s < 0 else 0), 60)
            x = s * x0 * (1 + 0.10 * np.linspace(0, 1, 60) ** 2)
            y = np.array([front(a, b) for a, b in zip(x, z)])
            for i in range(1, len(y)):                    # it falls straight from what stands out most, and leans back a little
                y[i] = min(y[i], y[i - 1] + 0.10 * (z[i - 1] - z[i]))
            y = gaussian_filter1d(y, 2.0, mode="nearest") - 0.006 * u
            up, N = M.over_shoulder([(s * x0, y[0], chest), (s * (x0 + 0.014 * u), -0.085 * u, P.z(1.47)), (s * (x0 + 0.022 * u), 0.02 * u, P.z(1.545)), (s * 0.075 * u, 0.11 * u, P.z(1.485)),
                                     (0.0, 0.14 * u, P.z(1.425))], 40, 0.007 * u, over, (s * 0.05 * u, 0.02, P.z(1.38)))
            down = np.stack([x, y, z], 1)[::-1]
            k = ss(0, 8, np.arange(len(up)))[:, None]          # the two paths meet on the breast
            up = up * k + (down[-1] + (up - up[0])) * (1 - k)
            sides.append(np.concatenate([down[:-1], up]))
            normals_.append(np.concatenate([np.broadcast_to([0.0, -1.0, 0.0], (len(down) - 1, 3)), N]))
        q = np.concatenate([sides[0], sides[1][::-1][1:]])
        N = np.concatenate([normals_[0], normals_[1][::-1][1:]])
        for _ in range(6):
            q[1:-1] = (q[:-2] + 2 * q[1:-1] + q[2:]) / 4
            N[1:-1] = (N[:-2] + 2 * N[1:-1] + N[2:]) / 4
        N /= np.linalg.norm(N, axis=1)[:, None]
        seed, count = e.get("seed", 4), len(q)

        def cloth(s, t):
            i = s * (count - 1)
            read = lambda a: np.stack([np.interp(i, np.arange(count), a[:, j]) for j in range(3)], 1)
            c, n = read(q), read(N)
            along = np.gradient(q, axis=0)
            a = read(along / np.linalg.norm(along, axis=1)[:, None])
            b = np.cross(a, n)
            b /= np.linalg.norm(b, axis=1)[:, None]
            free = np.maximum(ss(.16, 0, s), ss(.84, 1, s))                               # towards the ends it is broader, frayed and waves
            wide = w * (1 + 0.22 * free) * (1 + 0.03 * np.sin(31 * s + seed))
            torn = (value(np.stack([13 * t, 0 * t, 3 * (s > .5)], 1), 1, seed) - .4) * 0.030 * u * np.where((s < .012) | (s > .988), 1, 0) * np.where(s < .5, -1, 1)
            Q = np.stack([8 * s, 1.1 * t, 0 * s], 1)
            fold = 0.0035 * u * (value(Q, 1, seed + 1) - .5) + 0.006 * u * free * np.sin(5 * t + 40 * s)
            return c + a * torn[:, None] + b * ((t - .5) * wide)[:, None] + n * (fold + 0.002 * u)[:, None]
        inner = lambda p: p * [0, 0, 1] + np.array([0, 0.03, 0])
        rows = np.r_[0, np.linspace(0.012, 0.988, 52), 1]
        lo, hi = S.sheet(cloth, rows, 4, 0.003 * u, inner)[0], S.sheet(cloth, 900, 60, 0.0022 * u, inner)[0]
        a, b = obj("belt_stole", *lo), obj("belt_stole_hi", *hi)
        M.bind(a, 2, over)
        M.put("belt_stole", a, b, "linen")
        hang("belt_stole", over)


def pendant(M, e) -> None:
    """A heavy iron cross on a cord round the neck."""
    S, P, u = Smith(M, ("dress", "hood", "wrap", "kerchief")), M.P, M.u
    plain, stole = S.trees[:], None
    for n in ("belt_stole",):
        if n in M.lo:
            S.trees.append(tree(co(M.lo[n]), [q.vertices[:] for q in M.lo[n].data.polygons]))
    mid = np.array([0.0, P.head["spine_03"][1], P.z(e.get("at", 1.25))])
    on = lambda p, lift: p + np.array([0, -1.0, 0]) * (S.reach(p, (0, -1, 0), 0.4 * u) + lift * u)
    size = e.get("size", 1.0) * u
    c = np.minimum.reduce([on(mid + np.array([x, 0, z]) * size, 0.008) for x, z in ((0, .05), (0, 0), (0, -.06), (.035, .02), (-.035, .02))]) * [0, 1, 0] + mid * [1, 0, 1]

    def bar(a, b, n, m):
        t = np.linspace(0, 1, n)
        r = 0.0075 * (0.72 + 0.62 * np.abs(2 * t - 1) ** 3) * (1 + (0.05 * np.sin(37 * t) * np.sin(13 * t + 1) if n > 20 else 0))
        r[0] = r[-1] = r[1] * 0.9 if n > 20 else r[0]
        v, f = pipe(np.asarray(a) + (np.asarray(b) - np.asarray(a)) * t[:, None], r, m)
        v = v * [1, 0.55, 1]
        return v * size + c, f
    beams = lambda n, m: merge([bar((0, 0, -.085), (0, 0, .062), n, m), bar((-.046, 0, .016), (.046, 0, .021), n, m)])
    S.put("pendant", beams(5, 6), beams(120, 16), "metal", "spine_03")
    if len(S.trees) > len(plain):
        stole = S.trees[-1]
    S.trees = plain
    lo, hi = [], []
    for s in (1, -1):                                     # below the stole, over everything else
        t = np.linspace(0, 1, 40)[:, None]
        p = c * [1, 0, 1] + np.array([0, mid[1], 0.064 * size]) + t * np.array([e.get("spread", 0.098) * s * u, 0, P.z(e.get("neck", 1.47)) - c[2] - 0.064 * size])
        q = np.array([on(x, 0.003) for x in p])
        y = np.minimum.reduce([np.roll(np.pad(q[:, 1], 2, mode="edge"), k)[2:-2] for k in (-2, -1, 0, 1, 2)])
        q[:, 1] = gaussian_filter1d(y, 1.5, mode="nearest")
        q[0, 1] = c[1]
        if stole:                                         # where the stole lies on it, it may press into the cloth but never comes through
            under = [stole.ray_cast(Vector((x[0], -0.9, x[2])), Vector((0, 1, 0)))[0] for x in q]
            q[:, 1] = np.maximum(q[:, 1], gaussian_filter1d([-9.0 if h is None else h[1] + 0.0085 * u for h in under], 0.4, mode="nearest"))
        f = np.linspace(0, len(q) - 1, 260)
        lo.append(pipe(q[::3], 0.0028 * u, 4))
        hi.append(twisted(np.stack([np.interp(f, np.arange(len(q)), q[:, j]) for j in range(3)], 1), 0.0028 * u, 10, 0.012 * u))
    S.put("pendant_cord", merge(lo), merge(hi), "leather", "spine_03")


def chain(top, count, size, seed, fine):
    """Links hanging from `top`, each turned against the last, and an iron hook below them. Returns the parts and where they end."""
    R = np.random.default_rng(seed)
    parts, z = [], 0.0
    n, m = (60, 10) if fine else (8, 4)
    for k in range(count):
        q = np.linspace(0, 2 * np.pi, n, endpoint=False)
        x, h = np.cos(q) * 0.40, np.sin(q) * 0.42 + np.sign(np.sin(q)) * 0.30
        a = math.pi / 2 * (k % 2) + R.uniform(-.25, .25)
        p = np.stack([x * math.cos(a), x * math.sin(a), h - 0.72], 1) * size + np.array(top) + [0, 0, z]
        parts.append(pipe(p, 0.135 * size * (1 + (0.08 * np.sin(5 * q + k) if fine else 0)), m, True))
        z -= 1.16 * size
    t = np.linspace(0, 1, 90 if fine else 11)
    q = np.clip((t - .42) / .58, 0, 1) * math.radians(215)
    p = np.stack([1.15 * size * (1 - np.cos(q)), 0 * q, -(0.2 + np.minimum(t, .42) / .42 * 1.9 + 1.15 * np.sin(q)) * size], 1) + np.array(top) + [0, 0, z + 0.2 * size]
    parts.append(pipe(p, np.interp(t, [0, .05, .42, .85, .97, 1], [.24, .17, .17, .13, .06, .02]) * size, 12 if fine else 5))
    return parts


def yoke(M, e) -> None:
    """The bearer's yoke: a hewn beam across the shoulders behind the neck, tied on with cord over each shoulder, and a chain with a hook at both ends."""
    P, u = M.P, M.u
    r = 0.0085 * u
    on = ["body"] + [k for k in M.lo if M.kind.get(k) in ("dress", "hood")]
    with M.arms_down(on) as hang:
        for s in (1, -1):
            loop = [(0.10 * s, 0.125, P.z(1.47)), (0.115 * s, 0.03, P.z(1.56)), (0.115 * s, -0.09, P.z(1.47)), (0.15 * s, -0.12, P.z(1.36)), (0.185 * s, -0.03, P.z(1.27)), (0.165 * s, 0.10, P.z(1.32)),
                    (0.115 * s, 0.15, P.z(1.42)), (0.10 * s, 0.13, P.z(1.465))]
            c = np.array([0.085 * s, 0.02, P.z(1.40)])
            q, _ = M.over_shoulder([np.array(k) * [u, u, 1] for k in loop], 60, r * 0.8, on, c)
            name = "rope_" + ("a" if s > 0 else "b")
            t = np.linspace(0, len(q) - 1, 700)
            path = np.stack([np.interp(t, np.arange(len(q)), q[:, j]) for j in range(3)], 1)
            lo, hi = obj(name, *twisted(q[::3], r, 5)), obj(name + "_hi", *twisted(path, r, 16, 0.032 * u))
            M.bind(lo, 2, on)
            M.put(name, lo, hi, "rope")
            hang(name, on)
    S = Smith(M)
    for n in ("rope_a", "rope_b"):
        S.trees.append(tree(co(M.hi[n]), [f.vertices[:] for f in M.hi[n].data.polygons]))
    half, w, d = e.get("half", 0.47) * u, 0.082 * u, 0.066 * u
    h, mid = P.z(e.get("at", 1.485)), P.head["spine_03"][1]
    back = max(S.reach([x * u, mid, h + z * u], (0, 1, 0), 0.45 * u) for x in (-.14, -.09, -.05, 0, .05, .09, .14) for z in (-.03, 0, .03)) + mid + d * .5 + 0.002 * u
    lean = math.radians(e.get("tilt", 3))
    across, c, seed = np.array([math.cos(lean), 0, math.sin(lean)]), np.array([0, back, h]), e.get("seed", 9)
    S.put("yoke", timber(c - across * half, c + across * half, (0, 0, 1), w, d, seed, False), timber(c - across * half, c + across * half, (0, 0, 1), w, d, seed, True), "wood", "spine_03")

    def lashing(m, n, lay):
        out = []
        for x in (-0.105, 0.105):
            for k in range(3):
                q = np.linspace(0, 2 * np.pi, n) + k
                sq = lambda a: np.sign(a) * np.abs(a) ** 0.55
                out.append(twisted(c + across * (x + (k - 1) * 0.017) * u + np.stack([0.004 * u * np.sin(q), sq(np.cos(q)) * (d / 2 + r * .7), sq(np.sin(q)) * (w / 2 + r * .7)], 1), r * .85, m, lay))
        return merge(out)
    S.put("yoke_lash", lashing(5, 15, 0), lashing(12, 240, 0.030 * u), "rope", "spine_03")

    def iron(fine):
        out = []
        for s in (1, -1):
            at = c + across * s * (half - 0.045 * u)
            q = np.linspace(0, 2 * np.pi, 80 if fine else 12, endpoint=False)
            sq = lambda a: np.sign(a) * np.abs(a) ** 0.5
            out.append(pipe(at + np.stack([0 * q, sq(np.cos(q)) * (d / 2 + .004 * u), sq(np.sin(q)) * (w / 2 + .004 * u)], 1), 0.0052 * u, 12 if fine else 5, True))      # an iron band that holds the chain
            out += chain(at - [0, 0, w / 2 + 0.004 * u], e.get("links", 9) + (s < 0), 0.030 * u, seed + (s > 0), fine)
        return merge(out)
    S.put("yoke_chain", iron(False), iron(True), "metal", "spine_03")


def cords(M, e) -> None:
    """Cord tied round the trunk over the garment `over`, at the heights `at`: what a shroud is bound with."""
    P, u, over, r = M.P, M.u, e["over"], e.get("thick", 0.0058) * M.u
    T = [tree(*M.layers([over], True)[:2])]
    rng = np.random.default_rng(e.get("seed", 6))
    mid = P.head["spine_03"][1]
    for k, h in enumerate(e["at"]):
        n, c = 96, np.array([0, mid + 0.01 * u, P.z(h)])
        a = np.linspace(0, 2 * np.pi, n, endpoint=False)
        out = np.stack([np.sin(a), -np.cos(a), 0 * a], 1)
        slant = np.stack([0 * a, 0 * a, (0.012 * np.sin(a + rng.uniform(0, 6)) + 0.005 * np.sin(3 * a + rng.uniform(0, 6))) * u], 1)
        g = np.zeros(n)
        for i in range(n):
            hit = T[0].ray_cast(Vector(c + slant[i] + out[i] * 0.6), Vector(-out[i]))
            g[i] = 0.6 - hit[3] if hit[0] is not None else 0.0
        if e.get("tell"):
            print("cord", k, (g * 1000).astype(int)[::6])
        wide = np.median(g) * np.where(abs(out[:, 0]) > 0.45, 1.3, 9)                  # (a sleeve beside the trunk is not tied in)
        g = taut(np.minimum(g, wide)) - e.get("bite", 0.004) * u                       # it bites into the cloth
        path = lambda lane: c + slant + out * (g + r)[:, None] + np.array([0, 0, (lane - .5) * 1.9 * r]) + out * (0.4 * r * np.sin(5 * a + lane * 2))[:, None]
        ring = lambda lane, m: np.stack([np.interp(np.linspace(0, n, m, endpoint=False), np.arange(n + 1), np.r_[path(lane)[:, j], path(lane)[:1, j]]) for j in range(3)], 1)
        lo, hi = [], []
        for lane in (0, 1):
            lo.append(pipe(ring(lane, 30), r, 5, True))
            q = np.linspace(0, 2 * np.pi, 14, endpoint=False)
            p = ring(lane, 640)
            v, f = pipe(p, r, 14, True)
            swell = 1 + 0.18 * np.cos(3 * (q[None] - 2 * np.pi * 26 * np.arange(640)[:, None] / 640))
            hi.append(((p[:, None] + (v.reshape(640, 14, 3) - p[:, None]) * swell[..., None]).reshape(-1, 3), f))
        knot = ring(0, 30)[1] + np.array([0, -0.9 * r, 0])
        for j, long in enumerate((e.get("end", 0.15), e.get("end", 0.15) * .7)):         # the knot's two ends, down over the cloth
            t = np.linspace(0, 1, 40)
            x, z = knot[0] + (0.02 * j - 0.008 + 0.02 * t * (1 if j else -1)) * u, knot[2] - t * long * u
            y = np.empty(40)
            for i in range(40):
                hit = T[0].ray_cast(Vector((x[i], -0.8, z[i])), Vector((0, 1, 0)))
                y[i] = (hit[0][1] if hit[0] is not None else knot[1]) - r * 1.2
            y = np.minimum(y, np.r_[knot[1], np.minimum.accumulate(y)[:-1] + 0.004 * u])
            p = np.stack([x, gaussian_filter1d(y, 1.5, mode="nearest"), z], 1)
            lo.append(pipe(p[::5], r * .8, 4))
            f = np.linspace(0, 39, 260)
            hi.append(twisted(np.stack([np.interp(f, np.arange(40), p[:, j_]) for j_ in range(3)], 1), r * .8, 12, 0.02 * u))
        b = np.linspace(0, 2.7 * np.pi, 60)
        q = knot + np.stack([np.cos(b) * 1.7, -0.5 - 0.6 * np.sin(2 * b), np.sin(b) * 1.5], 1) * r
        lo.append(pipe(q[::6], r * .9, 4))
        hi.append(pipe(q, r * .9, 12))
        band = np.concatenate([path(0) - out * r, path(1) - out * r])
        M.press(over, band, [(i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n)], lambda p: (lambda d: d / np.linalg.norm(d))((p - c) * [1, 1, 0]))
        name = "rope_c%d" % k
        lo, hi = obj(name, *merge(lo)), obj(name + "_hi", *merge(hi))
        M.bind(lo, 2, over)
        M.put(name, lo, hi, "rope")
