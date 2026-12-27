"""A mantle of skins: hides and raw wool sewn together, with moss and dry fern caught in it. A `wrap` whose recipe has `hides`:

  hides   [[degrees, how far down (0 neck, 1 hem), kind, tone 0..1], ...]: one skin each, reaching half way to the next. Kinds:
          wool (a fleece, locks outward), goat (long coarse hair), deer (short hair), skin (the bare inner side outward)
  fern    [[degrees, how far down, metres, turn in degrees], ...]: dry fronds stuck in the seams
  moss    0..1: how much of it grows on the shoulders and at the hem

Used by the steps in turn: geo.py `skins()` gives the cloth the skins' own thickness and seams; strips.py `strips()` paints the locks that lie
over them; paint.py `paint()` colours the skins; head.py `Fleece` sets the locks on the mantle as it hangs, one part `fleece` of stiff cards;
export.py `carry()` lets each card go with the place it is rooted in, in every pose and blend shape.
"""
from base import *

from noise3 import cells, fbm, value

ROUND, LONG = 0.42, 1.12                                   # the flat mantle: metres per radian round the back, metres from neck to hem
KINDS = ("wool", "goat", "deer", "skin")
THICK = (0.016, 0.008, 0.004, 0.0015)                      # metres
HAIR = {"wool": (.0, 7), "goat": (.217, 6), "deer": (.403, 3), "fern": (.496, 4), "moss": (.62, 3)}      # where the cards of a kind start, how many
U0, U1, ROW = 0.906, 0.998, 0.031                          # the free column right of the parts (atlas.py packs them into 0.9 of the width)


def cell(kind: str, k: int) -> tuple:
    """Rectangle (u0, u1, v0, v1) of card `k` of a kind; strands run along u."""
    v0, n = HAIR[kind]
    v = .004 + v0 + ROW * (k % n)
    return U0, U1, v, v + ROW - .0012


def has(rec: dict):
    """The garment of a recipe that is sewn of skins, or None."""
    return next((g for g in rec["garments"] if g.get("hides")), None)


class Skins:
    """Which skin lies where, on the flat mantle."""

    def __init__(self, g: dict, seed: int) -> None:
        q = g["hides"]
        self.at_ = np.array([[(math.radians(a[0]) - math.pi) * ROUND, a[1] * LONG] for a in q], np.float32)
        self.kind = np.array([KINDS.index(a[2]) for a in q])
        self.tone = np.array([a[3] for a in q], np.float32)
        self.seed = seed

    @staticmethod
    def flat(own) -> np.ndarray:
        """Metres round the back and down from (share of the way down, angle)."""
        return np.stack([(own[:, 1] - math.pi) * ROUND, own[:, 0] * LONG, 0 * own[:, 0]], 1).astype(np.float32)

    def find(self, Q) -> tuple:
        """Per place: the skin, the metres to its seam, and the place along that seam."""
        W = Q.copy()
        for k in (0, 1):
            W[:, k] += 0.055 * (value(Q, 6.5, self.seed + k) - .5) + 0.018 * (value(Q, 22, self.seed + 3 + k) - .5)
        D = ((W[:, None, :2] - self.at_[None]) ** 2).sum(2)
        i = np.argsort(D, 1)[:, :2]
        a, b = self.at_[i[:, 0]], self.at_[i[:, 1]]
        way = b - a
        far = np.linalg.norm(way, axis=1) + 1e-6
        d = (np.take_along_axis(D, i[:, 1:], 1)[:, 0] - np.take_along_axis(D, i[:, :1], 1)[:, 0]) / (2 * far)
        along = (-(W[:, 0] * way[:, 1]) + W[:, 1] * way[:, 0]) / far
        return i[:, 0], d, along

    def relief(self, own, fine: bool) -> np.ndarray:
        """Metres that the skins stand out from the cloth they were simulated as."""
        Q = self.flat(own)
        k, d, _ = self.find(Q)
        kind = self.kind[k]
        rise = ss(-.002, .020, d) if fine else ss(-.01, .03, d)
        h = np.array(THICK)[kind] * rise
        if not fine:
            return h + .004 * (value(Q, 14, 91) - .5) * rise
        w, g, e, s = (kind == i for i in range(4))
        F, _ = cells(Q, np.array([44, 26, 1.]), 71)
        h[w] += (.0085 * (1 - np.minimum(F, 1)) + .002 * (fbm(Q, [160, 90, 1], 2, 5) - .5))[w] * rise[w]
        h[g] += (.006 * (fbm(Q, [230, 11, 1], 3, 6) - .5))[g] * rise[g]
        h[e] += (.0016 * (fbm(Q, [330, 40, 1], 2, 7) - .5))[e]
        h[s] += (.006 * (value(Q, 24, 8) - .5) + .0022 * ss(.012, .003, d))[s]      # it curls up at the edge
        return h - .003 * np.exp(-(d / .004) ** 2)


# ---- geo.py
def skins(M, g, o, v, W, init):
    """The light and the fine mesh of the mantle, from the simulated cloth `o`: thickened as it hangs, then taken into the T-pose."""
    S, u, names = Skins(g, M.rec.get("seed", 3)), M.u, M.P.names
    setco(o, v)
    M.own(o, init)
    weights(o, names, W)
    lo = M.copy(o, g["name"])
    axis = np.array([0, float(v[:, 1].mean()), 0])
    n = normals(lo)
    way = 1 if ((v - axis) * [1, 1, 0] * n).sum() > 0 else -1
    setco(lo, v + n * way * S.relief(init, False)[:, None] * u)
    m = o.modifiers.new("s", "SUBSURF")
    m.levels = m.render_levels = 2
    bpy.context.view_layer.objects.active = o
    bpy.ops.object.modifier_apply(modifier="s")
    own = np.stack([np.array([x.value for x in o.data.attributes["own%d" % k].data]) for k in range(3)], 1)
    fine, p = read_weights(o, names), co(o)
    p = p + normals(o) * way * S.relief(own, True)[:, None] * u
    setco(o, M.unpose(p, fine / fine.sum(1, keepdims=True)))
    o.vertex_groups.clear()
    return lo


def leg(M, e) -> None:
    """A foreleg left on the skin: it comes over the collarbone and hangs down on the chest, the hoof still on it. `x` how far from the middle,
    `high`, `low` its ends, `wide` metres at the shoulder."""
    from extras import grid, merge
    P, u, side = M.P, M.u, e["side"]
    sg = 1 if side == "l" else -1
    worn = [g["name"] for g in M.rec["garments"]]
    dress = next(g["name"] for g in M.rec["garments"] if g["kind"] == "dress")
    z1, z0, wide = P.z(e.get("high", 1.49)), P.z(e.get("low", 1.12)), e.get("wide", .070) * u
    with M.arms_down(worn) as hang:
        trees = [tree(co(M.lo[n]), [q.vertices[:] for q in M.lo[n].data.polygons]) for n in worn]
        zs = np.linspace(z1, z0, 40)
        xs = sg * u * (e.get("x", .105) + .030 * ss(.25, 0, np.linspace(0, 1, 40)) + .006 * np.sin(np.linspace(0, 5, 40) + sg))
        ys = []
        for x, z in zip(xs, zs):
            hit = [q for q in (t.ray_cast(Vector((x + a, -.8, z)), Vector((0, 1, 0)))[0] for t in trees for a in (-.02, 0, .02)) if q is not None]
            y = min(q.y for q in hit) - .010 * u
            ys.append(min(y, ys[-1] + .25 * (zs[0] - zs[1])) if ys else y)      # below the chest it hangs free
        c = np.stack([xs, lap(np.array(ys)[:, None], np.array([[i, i + 1] for i in range(39)]), 6)[:, 0], zs], 1)

        def strip(n, m, fine):
            v = []
            for t in np.linspace(0, 1, n):
                at = np.array([np.interp(t, np.linspace(0, 1, 40), c[:, k]) for k in range(3)])
                w = wide * np.interp(t, [0, .25, .55, .80, .90, 1], [1.0, .80, .50, .40, .44, .34]) / 2
                for a in np.linspace(0, 2 * np.pi, m, endpoint=False):
                    q = 1 + (.10 * math.sin(5 * a + 9 * t) + .05 * math.sin(17 * a + 40 * t)) * fine
                    x, y = w * math.copysign(abs(math.cos(a)) ** .8, math.cos(a)), .0075 * u * math.sin(a) * q
                    v.append(at + [x, y + .35 * x * x / wide + .004 * u * math.sin(3 * a + 6 * t) * fine, 0])
            return v, grid(n, m) + [tuple(range(m))[::-1], tuple((n - 1) * m + i for i in range(m))]

        def hoof(n, m):
            out, e0 = [], c[-1]
            for s in (-1, 1):
                v = []
                for t in np.linspace(0, 1, n):
                    w, d = (np.interp(t, [0, .3, .85, 1], q) * u for q in ([.0070, .0085, .0080, .0050], [.0080, .0100, .0125, .0080]))
                    for a in np.linspace(0, 2 * np.pi, m, endpoint=False):
                        v.append(e0 + [s * .0088 * u + w * math.cos(a), d * math.sin(a) - .003 * u * t, .004 * u - .034 * u * t])
                out.append((v, grid(n, m) + [tuple(range(m))[::-1], tuple((n - 1) * m + i for i in range(m))]))
            return merge(out)
        for name, lo, hi, mat in ((f"gear_leg_{side}", strip(13, 7, False), strip(160, 60, True), "hide"), (f"gear_hoof_{side}", hoof(4, 6), hoof(40, 40), "horn")):
            a, b = obj(name, *lo), obj(name + "_hi", *hi)
            M.bind(a, 3, dress)
            M.put(name, a, b, mat)
            a["bone"] = "spine_03"
            hang(name, [dress])


def thong(M, e) -> None:
    """The cord that ties the mantle across the chest, from one leg of the skin to the other."""
    from extras import pipe
    u, z = M.u, M.P.z(e.get("at", 1.40))
    ends = []
    for s in "lr":
        v = co(M.lo["gear_leg_" + s])
        q = v[abs(v[:, 2] - z) < .03 * u]
        ends.append([q[:, 0].mean(), q[:, 1].min() - .002 * u, z])
    a, b = np.array(ends)
    t = tree(co(M.lo[M.rec["garments"][0]["name"]]), [q.vertices[:] for q in M.lo[M.rec["garments"][0]["name"]].data.polygons])
    path = []
    for k in np.linspace(0, 1, 40):
        q = a * (1 - k) + b * k - [0, 0, .035 * u * math.sin(math.pi * k)]
        hit = t.ray_cast(Vector((q[0], -.8, q[2])), Vector((0, 1, 0)))[0]
        path.append(q if hit is None else [q[0], min(q[1], hit.y - .005 * u), q[2]])
    path = lap(np.array(path), np.array([[i, i + 1] for i in range(39)]), 4)
    knots = [[p + np.array([.007 * u * math.cos(x), -.002 * u, .007 * u * math.sin(x)]) for x in np.linspace(0, 2 * np.pi, 20, endpoint=False)] for p in (path[1], path[-2])]
    from extras import merge
    lo, hi = obj("gear_thong", *merge([pipe(path[::3], .0032 * u, 4)] + [pipe(q[::3], .0030 * u, 4, True) for q in knots])), \
        obj("gear_thong_hi", *merge([pipe(path, .0032 * u, 12)] + [pipe(q, .0030 * u, 12, True) for q in knots]))
    M.bind(lo, 3, M.rec["garments"][0]["name"])
    M.put("gear_thong", lo, hi, "rope")
    lo["bone"] = "spine_03"


def bench(k: int) -> np.ndarray:
    """Where find `k` is made, far from the body: head.py knots it into the beard or hair."""
    return np.array([-1.2 + .15 * k, -1.5, 1.0])


def find(M, e) -> None:
    """What he picks up and knots into beard and hair. `what`: bark (a curl of birch), bone (a bird's), thread. `lock` and `at` say where (head.py)."""
    from extras import grid, merge, pipe
    n = sum(k.startswith("gear_find") for k in M.lo)
    s, u, R = e.get("size", 1.0) * M.u, M.u, np.random.default_rng(71 + n)
    place = lambda q: (np.asarray(q[0]) * s + bench(M.rec["gear"].index(e)), q[1])

    def coil(turns, r, wire, step, m, long):
        a = np.linspace(0, turns * 2 * np.pi, int(turns * step))
        return pipe(np.stack([r * np.cos(a), r * np.sin(a), (a / a[-1] - .5) * long], 1), wire, m)
    if e["what"] == "bark":
        def curl(nz, na):
            v = []
            for side in (0, 1):
                for z in np.linspace(-1, 1, nz):
                    for a in np.linspace(0, 1, na):
                        r = .0060 + .0034 * a - side * .0011 + .0006 * math.sin(3 * z + 5 * a)
                        q = 2 * math.pi * 1.35 * a + .25 * z
                        v.append((r * math.cos(q), r * math.sin(q), z * (.0180 + .0025 * math.sin(4 * a + n))))
            k = nz * na
            rim = [*range(na - 1), *(na * j + na - 1 for j in range(nz - 1)), *(k - 1 - j for j in range(na - 1)), *(na * (nz - 1 - j) for j in range(nz - 1))]
            f = grid(nz, na, False) + [tuple(x + k for x in q[::-1]) for q in grid(nz, na, False)]
            return v, f + [(a, b, b + k, a + k) for a, b in zip(rim, rim[1:] + rim[:1])]
        parts = [("bark", curl(2, 13), curl(60, 160), "bark")]
    elif e["what"] == "bone":
        t = lambda n_: np.linspace(0, 1, n_)
        path = lambda n_: np.stack([.027 * (2 * t(n_) - 1), -.0062 + .003 * (2 * t(n_) - 1) ** 2, .010 * (2 * t(n_) - 1) + .002 * np.sin(5 * t(n_))], 1)
        thick = lambda n_: np.interp(t(n_), [0, .03, .09, .18, .5, .84, .92, .97, 1], [.0014, .0033, .0036, .0019, .0016, .0018, .0031, .0029, .0012])
        cord = [coil(3, .0046, .0009, 24, 8, .006)]
        parts = [("bone", pipe(path(9), np.interp(t(9), t(9), thick(200)[np.linspace(0, 199, 9).astype(int)]), 6), pipe(path(200), thick(200), 24), "bone"),
                 ("tie", coil(1, .0052, .0022, 8, 4, .002), merge(cord), "rope")]
    else:
        ends = [np.array([[.004, 0, -.008], [.007 + .003 * k, -.003, -.020], [.004 + .008 * k, -.002 - .002 * k, -.036 - .008 * k]]) for k in (0, 1)]
        tube = lambda m, k: (np.array([(.0056 * math.cos(a), .0056 * math.sin(a), z) for z in np.linspace(.009, -.009, k) for a in np.linspace(0, 2 * np.pi, m, endpoint=False)]), grid(k, m))
        parts = [("thread", merge([tube(8, 2), *(pipe(q, .0012, 3) for q in ends)]), merge([coil(8, .0050, .0012, 40, 10, .018), *(pipe(q, .0011, 8) for q in ends)]), "thread")]
    for kind, lo, hi, mat in parts:
        name = f"gear_find_{kind}{M.rec['gear'].index(e)}"
        a, b = obj(name, *place(lo)), obj(name + "_hi", *place(hi))
        W = np.zeros((len(a.data.vertices), len(M.P.names)))
        W[:, M.ix["spine_03"]] = 1.0
        weights(a, M.P.names, W)
        M.put(name, a, b, mat)
        a["bone"], a["find"] = "spine_03", M.rec["gear"].index(e)


# ---- strips.py
def strips(p, card) -> None:
    """The cards of the fleece, painted into the arrays of the Painter `p`; `card` paints one lock (strips.py)."""
    S = p.S
    x = int(.902 * S)
    p.A[:int(.88 * S), x:] = (62, 58, 51)
    p.M[:int(.88 * S), x:] = (51, 0, 0, 128)
    p.R[:int(.88 * S), x:] = 225
    wool, dark = ("#67635b", "#8b867b"), ("#47433c", "#625d55")
    for k in range(7):
        card(cell("wool", k), [84, 70, 62, 78, 72, 60, 50][k], [4, 3, 5, 4, 3, 4, 3][k], (1.6, 3.4), .040, [.45, .3, .2, .4, .35, .25, .15][k], .45, .85,
             tones=wool if k < 4 else dark, root=.30, point=[.35, .5, .15, .3, .45, .2, .3][k])
    for k in range(6):
        card(cell("goat", k), [120, 100, 85, 110, 90, 70][k], [6, 5, 4, 5, 4, 3][k], (.5, 1.3), .06, [.5, .4, .3, .5, .4, .3][k], .35, .55,
             tones=(("#2c2721", "#5d564b") if k < 3 else ("#413a31", "#7a7264")), root=.36)
    for k in range(3):
        card(cell("deer", k), 130, 9, (.3, .8), .03, .35, .4, .5, tones=("#4b4237", "#7a6f5f"), root=.45)
    for k in range(3):
        card(cell("moss", k), 150, 8, (1.5, 4), .2, .2, .5, .8, tones=("#2b2e20", "#4d513a"), root=.5)
    for k in range(4):
        fern(p, cell("fern", k), k)


def fern(p, rect, k) -> None:
    """A dry frond: the stalk along u, pairs of toothed leaflets, some lost."""
    S, R = p.S, np.random.default_rng(p.seed + 40 + k)
    x0, x1, y0, y1 = [int(round(q * S)) for q in rect]
    W, H = x1 - x0, y1 - y0
    yy, xx = np.mgrid[0:H, 0:W]
    u, v = xx / (W - 1), (yy / (H - 1) - .5) * H / W                                   # in lengths of the frond
    a, col = np.zeros((H, W), np.float32), np.zeros((H, W, 3), np.float32)
    bow = lambda t: .012 * np.sin(3.1 * t + k)
    tones = [np.array([int(c[i:i + 2], 16) for i in (1, 3, 5)], np.float32) for c in ("#4c4431", "#6d6146", "#3a3426")]
    col[:] = tones[0]
    for i, t in enumerate(np.linspace(.12, .985, 25)):
        long = .46 * H / W * (np.sin(np.pi * min(1, .16 + .84 * (1 - t)) ** .8) * .9 + .1) * R.uniform(.8, 1.05)
        for side in (-1, 1):
            if R.random() < .10 + .10 * (k == 3):
                continue
            tone = tones[R.integers(0, 3)] * R.uniform(.8, 1.15)
            lean = R.uniform(.45, .62)                                                 # towards the tip
            du, dv = u - t, (v - bow(t)) * side
            s = dv / long                                                              # 0 at the stalk, 1 at the leaflet's end
            off = du - dv * lean
            wide = .0135 * np.clip(1 - s, 0, 1) ** .7 * (1 + .45 * np.sin(s * 40 + i)) + .001
            on = (s > 0) & (s < 1) & (abs(off) < wide)
            a[on] = 1
            col[on] = (tone * (.72 + .5 * np.clip(1 - abs(off) / wide, 0, 1))[..., None])[on]
    stalk = (abs(v - bow(u)) < .0045 * (1.25 - u)) & (u < .985)
    a[stalk], col[stalk] = 1, tones[2] * 1.1
    s = np.s_[y0:y1, x0:x1]
    p.alpha[s] = a * 255
    p.A[s] = (col * (.55 + .45 * ss(0, .2, u))[..., None]).clip(0, 255)
    p.Nm[s], p.R[s], p.O[s], p.M[s] = (128, 128, 255), 215, (.55 + .45 * ss(0, .25, u)) * 255, (89, 0, 0, 128)


# ---- paint.py
def paint(p, t, name) -> None:
    """Colour and fine relief of the skins."""
    g = has(p.rec)
    S = Skins(g, p.seed)
    hexa = lambda c: np.array([int(c[i:i + 2], 16) for i in (1, 3, 5)], np.float32) / 255
    if name in p.garment:
        Q = S.flat(t.P)
        k, d, along = S.find(Q)
        kind, tone = S.kind[k], S.tone[k]
        down = t.P[:, 0]
    else:                                                  # a leg of a skin, on its own: hair, and the bare edge
        Q = np.stack([t.P[:, 0], -t.P[:, 2], t.P[:, 1]], 1).astype(np.float32) * t.stature
        d, along, down = np.full(t.n, 1.0, np.float32), np.zeros(t.n, np.float32), np.full(t.n, .5, np.float32)
        kind, tone = np.full(t.n, KINDS.index(p.extra(name).get("skin", "goat"))), np.full(t.n, p.extra(name).get("tone", .5), np.float32)
    big, mid, fib = fbm(Q, 7, 3, 5), fbm(Q, 38, 3, 9), fbm(Q, [1100, 500, 1], 2, 31)
    parts = {0: ("#46423a", "#7d776b"), 1: ("#26211c", "#5a5247"), 2: ("#4a4136", "#776b5a"), 3: ("#40362b", "#6a5b48")}
    for i, (c0, c1) in parts.items():
        m = np.nonzero(kind == i)[0]
        if not len(m):
            continue
        q, e = Q[m], d[m]
        if i == 0:                                         # locks: light on their crowns, curled, greasy and dark between them
            F, G = cells(q, np.array([44, 26, 1.]), 71)
            curl = .5 + .5 * np.sin(6.283 * (q[:, 1] * 210 + q[:, 0] * 60 * np.sign(value(q, 30, 72) - .5) + 1.6 * value(q, 90, 73)))
            f = np.clip(.95 - .95 * F + .30 * curl - .15, 0, 1) * (.55 + .6 * mid[m])
            t.h[m] += .0011 * curl * (1 - np.minimum(F, 1)) - .0012 * ss(.12, 0, G - F)
            t.rough[m] = .95
        elif i == 1:
            hair = fbm(q, [520, 15, 1], 4, 74)
            f = np.clip(1.7 * (hair - .5) + .42 + .35 * (big[m] - .5), 0, 1)
            f = np.maximum(f, 1.15 * ss(.66, .80, fbm(q, [950, 20, 1], 2, 75)))       # guard hairs gone grey
            t.h[m] += .0011 * (hair - .5)
            t.rough[m] = .80
        elif i == 2:
            hair = fbm(q, [820, 62, 1], 3, 76)
            back = np.exp(-((q[:, 0] - S.at_[k[m], 0]) / .035) ** 2) if name in p.garment else 0      # the dark line along its spine
            f = np.clip(1.2 * (hair - .5) + .5 + .5 * (big[m] - .5), 0, 1) * (1 - .55 * back)
            t.h[m] += .0005 * (hair - .5)
            t.rough[m] = .86
        else:                                              # scraped, stained, cracked where it folds
            a, b = cells(q, np.array([210, 150, 1.]), 77)
            crack = ss(.10, 0, b - a) * ss(.45, .7, mid[m])
            scrape = lines_(q[:, 0] * 38 + q[:, 1] * 9 + 3 * value(q, 14, 78), .12) * ss(.5, .75, fbm(q, 17, 2, 79))
            f = np.clip(.55 * big[m] + .45 * mid[m] + .22 * scrape - .35 * crack - .4 * ss(.03, 0, e), 0, 1)
            t.h[m] += -.0004 * crack + .0003 * scrape
            t.rough[m] = .72 + .12 * mid[m]
        t.col[m] = hexa(c0) + (hexa(c1) - hexa(c0)) * f[:, None]
    t.mul((.74 + .52 * tone) * (.86 + .28 * fib) * (.55 + .5 * ss(.15, .9, t.ao)))
    t.mul(1 - .30 * ss(.45, .75, fbm(Q, 9, 4, 60, .62)))                                # rain, smoke, grease
    if name in p.garment:                                  # the seams: a gap, and sinew drawn across it in long stitches
        t.mul(1 - .62 * np.exp(-(d / .0032) ** 2) * (kind != 0) - .35 * np.exp(-(d / .006) ** 2) * (kind == 0))
        n = along / .021 + .35 * value(Q, 30, 80)
        stitch = ss(.0021, .0012, abs(n - np.floor(n) - .5) * .021) * ss(.0105, .0085, d + .004 * value(Q, 45, 81)) * (kind != 0)
        t.mix(hexa("#8d836e"), stitch * .85)
        t.h += .0011 * stitch
        moss = g.get("moss", 0.0)
        if moss:
            where = np.maximum(ss(.42, .10, down), ss(.80, 1.0, down) * .8)
            m = ss(.60 - .10 * moss, .72 - .10 * moss, fbm(Q, 8, 4, 82, .6) + .10 * where) * where
            grain = fbm(Q, 330, 2, 83)
            t.mix(hexa("#262a1c") + (hexa("#565a42") - hexa("#262a1c")) * grain[:, None], .92 * m)
            t.h += .0032 * m * grain
        wet = ss(.74, 1.02, down + .16 * (fbm(Q, 12, 4, 84) - .5))
        t.mix(hexa("#29231b"), .62 * wet)
        t.h += .0006 * wet * fbm(Q, 120, 3, 85)
    lum = (t.col ** 2.2 * [0.04, 0.56, 0.40]).sum(1).mean()
    t.mask[:, 0] = np.clip(0.135 * g.get("tone", .95) / lum / 6, .03, 1)
    t.mask[:, 3] = np.clip(.5 * (.55 + .5 * ss(.1, .9, t.ao)) * (.8 + .4 * fib), 0, 1)


def lines_(q, width):
    return np.clip(1 - abs(q - np.floor(q) - .5) * 2 / width, 0, 1)


# ---- head.py
class Fleece:
    """Locks, hair, fern and moss on the mantle as it hangs. Reads the light parts of the Head `H`, adds the part `fleece` in the hanging pose."""

    def __init__(self, H) -> None:
        self.H, self.P, self.rec, self.g = H, H.P, H.rec, has(H.rec)
        self.u = 1.0 / H.P.stature
        self.R = np.random.default_rng(self.rec.get("seed", 3) + 21)
        self.S = Skins(self.g, self.rec.get("seed", 3))
        mats = np.load(WORK / self.rec["id"] / "cloth.npz")["mats"]
        self.V, self.F, self.UV, self.N, self.card, self.row, self.n = [], [], [], [], [], [], 0
        for n in [self.g["name"], *(k for k in H.lo if k.startswith("gear_leg"))]:
            o = H.lo[n]
            W = read_weights(o, self.P.names)
            v = np.einsum("vb,bij,vj->vi", W / W.sum(1, keepdims=True), mats, np.c_[co(o), np.ones(len(W))])[:, :3]
            own = np.stack([np.array([x.value for x in o.data.attributes["own%d" % k].data]) for k in range(3)], 1)
            o.data.calc_loop_triangles()
            self.dress(n, v, np.array([t.vertices[:] for t in o.data.loop_triangles]), own, o)

    def dress(self, name, v, tri, own, o) -> None:
        """All the locks of one part."""
        A, B, C = v[tri[:, 0]], v[tri[:, 1]], v[tri[:, 2]]
        fn = np.cross(B - A, C - A)
        area = np.linalg.norm(fn, axis=1) / 2
        mantle = name == self.g["name"]
        fall = own[:, 0] * LONG if mantle else -v[:, 2]
        # downhill on the cloth: the gradient of the way down
        e1, e2 = B - A, C - A
        g1, g2 = fall[tri[:, 1]] - fall[tri[:, 0]], fall[tri[:, 2]] - fall[tri[:, 0]]
        nn = fn / (2 * area[:, None] + 1e-15)
        grad = (np.cross(e2, nn) * g1[:, None] + np.cross(nn, e1) * g2[:, None]) / (2 * area[:, None] + 1e-15)
        N, D = np.zeros_like(v), np.zeros_like(v)
        for k in range(3):
            np.add.at(N, tri[:, k], fn)
            np.add.at(D, tri[:, k], grad * area[:, None])
        unit = lambda x: x / (np.linalg.norm(x, axis=-1, keepdims=True) + 1e-12)
        N = unit(lap(unit(N), edges(o), 2))
        D = unit(lap(unit(D), edges(o), 3))
        kindof = lambda i, w: self.S.find(self.S.flat((own[i] * w[:, None]).sum(0)[None])) if mantle else (None, np.array([1.0]), None)
        u = self.u
        # over the whole of it, each kind as dense as it lies
        kinds = self.S.kind[self.S.find(self.S.flat(own[tri].mean(1)))[0]] if mantle else np.zeros(len(tri), int) + 1
        plan = {0: ("wool", .0266, (.040, .098), (.022, .046), .46), 1: ("goat", .0245, (.080, .125), (.028, .040), .22), 2: ("deer", .040, (.036, .055), (.028, .038), .18)}
        for k, (kind, apart, long, wide, lift) in plan.items():
            on = np.nonzero(kinds == k)[0]
            for p, i, w in self.scatter(A, B, C, tri, on, area, apart * u):
                kk, far, _ = kindof(i, w)
                n, d = unit((N[i] * w[:, None]).sum(0)), unit((D[i] * w[:, None]).sum(0))
                s = np.cross(n, d)
                whorl = 1.9 * (float(value(np.array([p], np.float32), 8.0, 5)[0]) - .5) if kind == "wool" else 0.0      # it lies in tufts, not in rows
                d = unit(d + s * (self.R.normal(0, .35) + whorl) + np.array([0, 0, -.25]))
                q = 7 if kind == "wool" else 0
                shade = int(self.R.integers(0, 4) if (self.S.tone[kk[0]] if mantle else .5) > .42 else self.R.integers(4, 7)) if q else int(self.R.integers(0, 6))
                self.lock(p, n, d, self.R.uniform(*long) * u, self.R.uniform(*wide) * u, lift * self.R.uniform(.5, 1.4), cell(kind, shade), segs=2 if kind == "wool" else 3)
        # the rims: collar, front edges and hem
        cnt = {}
        for t in tri:
            for a, b in ((t[0], t[1]), (t[1], t[2]), (t[2], t[0])):
                cnt[(min(a, b), max(a, b))] = cnt.get((min(a, b), max(a, b)), []) + [(a, b, int(t.sum() - a - b))]
        if mantle or True:
            for (a, b), q in cnt.items():
                if len(q) > 1:
                    continue
                length = np.linalg.norm(v[a] - v[b])
                for _ in range(self.R.poisson(length / (.0108 * u))):
                    f = self.R.random()
                    p, i, w = v[a] * f + v[b] * (1 - f), np.array([a, b]), np.array([f, 1 - f])
                    n = unit((N[i] * w[:, None]).sum(0))
                    along = unit(v[a] - v[b])
                    out = p - v[q[0][2]]
                    out = unit(out - along * (out @ along))
                    k = int(self.S.kind[kindof(i, w)[0][0]]) if mantle else 1
                    top = mantle and (own[i, 0] * w).sum() < .03
                    if top:
                        d, long, kind, lift = unit(out * .8 + n * .55 + along * self.R.normal(0, .3)), self.R.uniform(.040, .070), "wool", .25
                    elif k == 3:
                        if self.R.random() < .75:
                            continue
                        d, long, kind, lift = unit(out + [0, 0, -.6]), self.R.uniform(.03, .05), "deer", .1
                    else:
                        kind = KINDS[k]
                        d, long, lift = unit(out * .7 + along * self.R.normal(0, .35) + [0, 0, -.55]), self.R.uniform(*plan[k][2]) * 1.05, plan[k][4] * .5
                    self.lock(p - out * .012 * u, n, d, long * u, self.R.uniform(.022, .034) * u, lift, cell(kind, int(self.R.integers(0, 7))))
        if not mantle:
            return
        # what the forest left in it
        at = np.stack([(own[:, 1] - math.pi) * ROUND, own[:, 0] * LONG], 1)
        for deg, down, long, turn in self.g.get("fern", []):
            i = int(np.argmin(np.linalg.norm(at - [(math.radians(deg) - math.pi) * ROUND, down * LONG], axis=1)))
            n, d = N[i], D[i]
            a = math.radians(turn)
            d = unit(d * math.cos(a) + np.cross(n, d) * math.sin(a))
            self.lock(v[i] + n * .010 * u, n, d, long * u, long * .30 * u, .22, cell("fern", int(self.R.integers(0, 4))), segs=5, sag=.35, twist=.2)
        if self.g.get("moss"):
            for p, i, w in self.scatter(A, B, C, tri, np.nonzero(own[tri][:, :, 0].mean(1) < .36)[0], area, .040 * u):
                if self.R.random() < .55:
                    n, d = unit((N[i] * w[:, None]).sum(0)), unit((D[i] * w[:, None]).sum(0))
                    for _ in range(2):
                        q = p + np.cross(n, d) * self.R.normal(0, .012) * u + n * .008 * u
                        self.lock(q, n, unit(d + np.cross(n, d) * self.R.normal(0, .8)), self.R.uniform(.022, .036) * u, .030 * u, .55, cell("moss", int(self.R.integers(0, 3))), segs=2)

    def scatter(self, A, B, C, tri, on, area, apart):
        """Points on the triangles `on`, `apart` from each other: (place, corners, their shares)."""
        if not len(on):
            return
        want = int(area[on].sum() / apart ** 2 * 4)
        pick = self.R.choice(on, want, p=area[on] / area[on].sum())
        r = self.R.random((want, 2))
        r = np.where((r.sum(1) > 1)[:, None], 1 - r, r)
        w = np.c_[1 - r.sum(1), r]
        P = A[pick] * w[:, :1] + B[pick] * w[:, 1:2] + C[pick] * w[:, 2:]
        taken = {}
        for p, t, q in zip(P, pick, w):
            c = tuple(np.floor(p / apart).astype(int))
            near = [x for i in (-1, 0, 1) for j in (-1, 0, 1) for k in (-1, 0, 1) for x in taken.get((c[0] + i, c[1] + j, c[2] + k), [])]
            if any(((p - x) ** 2).sum() < apart ** 2 for x in near):
                continue
            taken.setdefault(c, []).append(p)
            yield p, tri[t], q

    def lock(self, p, n, d, long, wide, lift, rect, segs=3, sag=.55, twist=.35) -> None:
        """One stiff card from its root `p`: out by `lift`, then down again along the cloth."""
        unit = lambda x: x / (np.linalg.norm(x) + 1e-12)
        d = unit(d - n * (d @ n))
        way, q, path = unit(d + n * lift * 1.6), p - n * .002 * self.u, [p - n * .002 * self.u]
        for k in range(segs):
            q = q + way * long / segs
            low = (q - p) @ n
            q = q + n * max(0.0, .0035 * self.u - low)
            path.append(q)
            way = unit(way * (1 - sag) + (d - n * lift * .8 + np.array([0, 0, -.35])) * sag)
        u0, u1, v0, v1 = rect
        if self.R.random() < .5:
            v0, v1 = v1, v0
        a = self.R.normal(0, twist)
        base = len(self.V)
        self.n += 1
        for k, q in enumerate(path):
            t = unit(path[min(k + 1, segs)] - path[max(k - 1, 0)])
            s = unit(np.cross(t, n))
            o = unit(np.cross(s, t))
            s = unit(s * math.cos(a) + o * math.sin(a))
            f = k / segs
            hw = wide / 2 * (.75 + .35 * min(1, f * 2.5)) * (1 - .30 * f ** 2)
            for e in (-1, 1):
                self.V.append(q + s * e * hw)
                self.UV.append((u0 + (u1 - u0) * f, v0 if e < 0 else v1))
                self.N.append(unit(n * .85 + o * .35 + s * e * .45))
                self.card.append(self.n)
                self.row.append(k)
        for k in range(segs):
            i = base + 2 * k
            f = (i, i + 1, i + 3, i + 2)
            x = [self.V[j] for j in f]
            self.F.append(f if np.cross(x[1] - x[0], x[3] - x[0]) @ n > 0 else f[::-1])

    def add(self):
        o = obj("fleece", self.V, self.F)
        uv = o.data.uv_layers.new(name="uv")
        li = np.empty(len(o.data.loops), int)
        o.data.loops.foreach_get("vertex_index", li)
        uv.data.foreach_set("uv", np.array(self.UV)[li].ravel().astype(np.float32))
        o.data.normals_split_custom_set_from_vertices([tuple(n) for n in self.N])
        for n, a in (("card", self.card), ("row", self.row)):
            o.data.attributes.new(n, "INT", "POINT").data.foreach_set("value", a)
        o["part"], o["hi"], o["mat"], o["tint_a"], o["tint_b"] = "fleece", 0, "hair", 0, 0
        print("fleece:", self.n, "cards,", 2 * len(self.F), "triangles")
        return o


# ---- export.py
def thin(o, share: float) -> None:
    """For the light body: only every so-many-th lock, and that wider."""
    import bmesh
    step = max(1, round(1 / share))
    bm = bmesh.new()
    bm.from_mesh(o.data)
    c, r = bm.verts.layers.int["card"], bm.verts.layers.int["row"]
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if v[c] % step], context="VERTS")
    # of the three pieces of a lock one or two are left
    for v in bm.verts:
        for e in v.link_edges:
            w = e.other_vert(v)
            if w[r] == v[r] and v.index < w.index:
                mid, half = (v.co + w.co) / 2, (v.co - w.co) / 2 * min(2.0, step ** .55)
                v.co, w.co = mid + half, mid - half
    last = max((v[r] for v in bm.verts), default=0)
    bmesh.ops.dissolve_verts(bm, verts=[v for v in bm.verts if v[r] == 1 and last > 2])
    bm.to_mesh(o.data)
    bm.free()


def carry(E, B) -> None:
    """Every lock takes the weights of the mantle at its root and goes with it, stiff, into the T-pose and into each blend shape."""
    P, names, me = E.P, list(E.lo), B.data
    part = np.array([x.value for x in me.attributes["part"].data])
    mine = np.nonzero(part == names.index("fleece"))[0]
    under = np.nonzero(np.isin(part, [k for k, n in enumerate(names) if n.startswith("gear_leg") or n == has(E.rec)["name"]]))[0]
    d = WORK / E.wearer
    sewn = np.load(d / "cloth.npz")["mats"]
    ix = {n: i for i, n in enumerate(P.names)}
    back = {k.index: ix[k.name] for k in B.vertex_groups}
    W = np.zeros((len(under), len(P.names)))
    for k, i in enumerate(under):
        for q in me.vertices[int(i)].groups:
            W[k, back[q.group]] = q.weight
    W /= W.sum(1, keepdims=True)
    skin = lambda M, w, x: np.einsum("vb,bij,vj->vi", w, M, np.c_[x, np.ones(len(x))])[:, :3]
    v = co(B)
    hang, X = skin(sewn, W, v[under]), v[mine]             # both as they hang
    card, row = (np.array([x.value for x in me.attributes[n].data])[mine] for n in ("card", "row"))
    ids, which = np.unique(card, return_inverse=True)
    root = np.zeros((len(ids), 3))
    np.add.at(root, which[row == 0], X[row == 0])
    root /= np.bincount(which[row == 0], minlength=len(ids))[:, None]
    from scipy.spatial import cKDTree
    far, near = cKDTree(hang).query(root, 10)
    s = 1 / (far + 2e-3) ** 2
    s /= s.sum(1, keepdims=True)
    own = top4((W[near] * s[..., None]).sum(1))
    was = (hang[near] * s[..., None]).sum(1)
    keys = me.shape_keys.key_blocks if me.shape_keys else []

    def into(M, x):
        """The locks where the mantle is `x` under the bones `M`, taken back to the T-pose."""
        now = (x[near] * s[..., None]).sum(1)
        a, b = (hang[near] - was[:, None]) * s[..., None], x[near] - now[:, None]
        U, _, V = np.linalg.svd(np.einsum("cki,ckj->cij", a, b))
        flip = np.linalg.det(np.einsum("cij,cjk->cik", U, V))
        V[:, 2] *= flip[:, None]
        turn = np.einsum("cij,cjk->cki", U, V)
        at = now[which] + np.einsum("vij,vj->vi", turn[which], X - was[which])
        T = np.einsum("vb,bij->vij", own, M)[which]
        return np.linalg.solve(T[:, :3, :3], (at - T[:, :3, 3])[..., None])[..., 0]
    rest = into(sewn, hang)
    for key in keys:
        c = np.zeros(len(part) * 3, np.float32)
        key.data.foreach_get("co", c)
        c = c.reshape(-1, 3)
        f = d / f"bend_{key.name}.npz"
        c[mine] = into(np.load(f)["mats"], skin(np.load(f)["mats"], W, c[under])) if f.exists() else rest
        key.data.foreach_set("co", c.ravel())
    v[mine] = rest
    setco(B, v)
    for k, i in enumerate(mine):
        for b in np.nonzero(own[which[k]])[0]:
            g = B.vertex_groups.get(P.names[b]) or B.vertex_groups.new(name=P.names[b])
            g.add([int(i)], float(own[which[k]][b]), "REPLACE")
    for n in ("card", "row"):
        me.attributes.remove(me.attributes[n])
    print("carried", len(ids), "locks by", len(under), "vertices")
