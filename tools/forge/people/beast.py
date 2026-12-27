"""What makes a demon of a body: legs that bend backwards and end in hooves, horns, a face that is none, hide like burnt wood with fire in its
cracks. What the recipe has for it:

  skin.beast {face: "none" (smooth, with one slit) | "skull" (a dead goat's, drawn over the head) | absent (the person's own), legs: "goat" | absent,
             char 0..1, colour [dark, light], glow [edge, core] of the cracks, crust (colour of what dried round them), cracks (how much), slit,
             fur (colour of the hide under the hair of the legs)}: base.py calls `shape()`, paint.py `hide()`
  fur        {legs, mane, colour}: how many cards of hair on the legs and down the neck (head.py calls `fur()`; one part `straw`, stiff cards)
  gear       `horns` {line [[out, back, up], ...] in metres from the root, at, thick, rings, twist, cut [l, r]}, `spikes` (horn that broke out of a skull),
             `hooves`

Places are in the first villager's coordinates (base.canon), lengths in real metres. Fire is kept in the blue channel of the roughness map.
"""
from base import *

from scipy.interpolate import PchipInterpolator

from noise3 import cells, fbm, lerp, value

HOCK = 0.275                                  # height of the heel that stands off the ground


def rgb(c) -> np.ndarray:
    return np.array([int(c[i:i + 2], 16) for i in (1, 3, 5)], np.float32) / 255


def sm(a, b, x):
    return ss(a, b, x).astype(np.float32)


# ---- base.py
def shape(P, e) -> None:
    own, u = canon(), 1 / P.stature
    used = np.zeros(len(P.v), bool)
    used[P.used] = True
    pairs = np.unique(np.sort(np.concatenate([np.stack([q, np.roll(q, 1)], 1) for q in P.f]), axis=1), axis=0)
    ox, oy, oz = own.T
    if e.get("legs") == "goat":
        for s, side in ((1, "l"), (-1, "r")):
            x, y, z = P.v.T
            on = used & (x * s > 0) & (abs(x) < 0.32) & (z < 0.80)
            knee, heel = P.head["calf_" + side], P.head["foot_" + side]
            cx = knee[0]
            cy = PchipInterpolator([0, 0.09, 0.30, 0.54, 0.80], [0.055, 0.062, 0.075, 0.045, 0.03])(np.clip(z, 0, 0.8))
            back = PchipInterpolator([0, 0.08, 0.12, 0.19, HOCK, 0.36, 0.46, 0.56, 0.68, 0.80], [-0.03, -0.022, -0.004, 0.045, 0.098, 0.072, 0.012, -0.034, -0.018, 0])(np.clip(z, 0, 0.8))
            thin = PchipInterpolator([0, 0.08, 0.13, 0.20, HOCK, 0.36, 0.47, 0.56, 0.66, 0.80], [0.50, 0.66, 0.60, 0.62, 0.86, 0.80, 0.95, 1.08, 1.10, 1.0])(np.clip(z, 0, 0.8))
            px, py = cx + (x - cx) * thin, cy + (y - cy) * thin
            foot = ss(0.115, 0.07, z)                                          # drawn into the hoof
            px, py = px + (cx + (x - cx) * 0.42 - px) * foot, py + (cy + np.clip(y - cy, -0.09, 0.06) * 0.40 - py) * foot
            py = py + back + 0.026 * np.exp(-((z - HOCK) / 0.038) ** 2) * ss(-0.005, 0.03, y - cy)
            P.v[on, 0], P.v[on, 1] = px[on], py[on]
            P.v[on, 2] = np.where(z[on] < 0.05, 0.05 + (z[on] - 0.05) * 0.3, z[on])
        x, y, z = P.v.T
        P.v = lap(P.v, pairs, 4, lock=~(used & (abs(x) < 0.32) & (z < 0.70)))
    face = used & (oz > 1.535) & (oz < 1.742) & (abs(ox) < 0.078) & (oy < 0.005)
    if e.get("face") in ("none", "skull"):
        _mask(P, own, used, u, e["face"] == "none")
        P.v = lap(P.v, pairs, 4, lock=~face)
    g = lambda x0, z0, rx, rz: np.exp(-(((abs(ox) - x0) / rx) ** 2 + ((oz - z0) / rz) ** 2)) * (oy < 0) * used
    if e.get("face") == "none":
        d = -0.0085 * g(0.033, 1.668, 0.019, 0.014) - 0.0045 * g(0.0, 1.600, 0.030, 0.011) + 0.0050 * g(0.0, 1.645, 0.010, 0.030) - 0.0045 * g(0.056, 1.612, 0.018, 0.03) + 0.003 * g(0.030, 1.692, 0.026, 0.008)
        P.v[:, 1] -= d * u
    elif e.get("face") == "skull":
        # the snout: long, narrow, blunt, and it hangs
        long = ss(-0.030, -0.078, oy) * ss(1.690, 1.640, oz) * ss(1.530, 1.572, oz) * ss(0.058, 0.026, abs(ox)) * used
        P.v[:, 1] -= 0.098 * long * u
        P.v[:, 2] -= (0.046 - 0.35 * np.clip(oz - 1.60, -0.03, 0.05)) * long * u
        P.v[:, 0] *= 1 - 0.26 * long
        P.v = lap(P.v, pairs, 5, lock=~(face & (long > 0.02)))
        ear = used & (abs(ox) > 0.0690) & (oy > -0.035) & (oy < 0.075) & (oz > 1.585) & (oz < 1.735)       # none: hair covers the place
        P.v[ear, 0] -= np.sign(ox[ear]) * (abs(ox[ear]) - 0.0690) * u
        P.v = lap(P.v, pairs, 6, lock=~ear)
        d = -0.019 * g(0.041, 1.678, 0.0155, 0.0145) + 0.008 * g(0.040, 1.702, 0.024, 0.008) + 0.005 * g(0.062, 1.660, 0.014, 0.012) - 0.010 * g(0.054, 1.622, 0.018, 0.026)
        P.v[:, 1] -= d * u


def _mask(P, own, used, u, egg) -> None:
    """Skin drawn over eyes, nose and mouth: the front of the face as one smooth depth over breadth and height, laid through brow, cheeks and chin."""
    from scipy.interpolate import RBFInterpolator
    ox, oy, oz = own.T
    ax = abs(ox)
    near = used & (oy < -0.018) & (oz > 1.530) & (oz < 1.755) & (ax < 0.080)
    hole = (np.hypot((ax - 0.033) / 0.032, (oz - 1.668) / 0.027) < 1) | ((ax < 0.036) & (oz > 1.572) & (oz < 1.622)) | ((ax < 0.024) & (oz > 1.610) & (oz < 1.690))
    if egg:                                                                            # nothing of a face is left between brow, cheekbones and chin
        hole = (ax < 0.060 - 0.25 * np.clip(1.62 - oz, 0, 0.06)) & (oz > 1.572) & (oz < 1.704)
    k = near & ~hole
    q = P.v / u
    if egg:                                                                            # from brow to chin in one curve, round from cheek to cheek
        rows = np.linspace(1.535, 1.75, 44)

        def mean(on, a, z0, wide_=0.011):
            w = np.exp(-((oz[on] - z0) / wide_) ** 2) + 1e-12
            return float((w * a[on]).sum() / w.sum())
        flank, middle = near & (ax > 0.050) & (ax < 0.076), near & (ax < 0.022) & (oy < -0.062)
        high = np.array([mean(near, q[:, 2], z0) for z0 in rows])
        side = np.array([mean(flank, q[:, 1], z0) for z0 in rows])
        wide = np.array([mean(flank, abs(q[:, 0]), z0) for z0 in rows])
        brow, chin = (mean(middle, q[:, 1], z0, 0.007) for z0 in (1.712, 1.562))
        chin += 0.009
        mid = brow + (chin - brow) * (1.712 - rows) / 0.150 - 0.013 * np.sin(np.pi * np.clip((1.712 - rows) / 0.150, 0, 1))
        by = np.argsort(high)
        at = lambda a, z: np.interp(z, high[by], a[by])
        f = lambda xz: at(mid, xz[:, 1]) + (at(side, xz[:, 1]) - at(mid, xz[:, 1])) * (abs(xz[:, 0]) / at(wide, xz[:, 1])) ** 2.1
    else:
        f = RBFInterpolator(P.v[k][:, [0, 2]] / u, P.v[k][:, 1] / u, kernel="thin_plate_spline", smoothing=1e-3, neighbors=None)
    y = P.v[:, 1] / u
    to = y.copy()
    to[near] = f(P.v[near][:, [0, 2]] / u)
    inside = np.where(near & hole, np.clip(0.35 * (y - to), 0.0, 0.007), 0.0)          # lids, gums and tongue stay behind it, in their order
    much = ss(-0.018, -0.045, oy) * near * ss(1.755, 1.735, oz) * ss(1.530, 1.548, oz)
    much = np.where(near & hole, 1.0, much)
    P.v[:, 1] = (y + (to + inside - y) * much) * u


# ---- gear.py
def _tube(path, r, m, deep=1.0, more=None):
    """A bar along `path` whose section does not turn; `more(g, a)` scales it by the place along and round it."""
    p = np.asarray(path, float)
    t = np.gradient(p, axis=0)
    t /= np.linalg.norm(t, axis=1)[:, None]
    n = np.zeros_like(p)
    a = np.cross(t[0], [1.0, 0, 0])
    for i in range(len(p)):
        a = a - t[i] * (a @ t[i])
        a /= np.linalg.norm(a)
        n[i] = a
    b = np.cross(t, n)
    q = np.linspace(0, 2 * np.pi, m, endpoint=False)
    g = np.linspace(0, 1, len(p))
    R = np.asarray(r).reshape(-1, 1) * np.ones((1, m))
    if more is not None:
        R = R * more(g[:, None] * np.ones((1, m)), q[None] * np.ones((len(p), 1)))
    v = p[:, None] + n[:, None] * (np.cos(q)[None] * R * deep)[..., None] + b[:, None] * (np.sin(q)[None] * R)[..., None]
    from extras import grid
    return v.reshape(-1, 3), grid(len(p), m) + [tuple(range(m))[::-1], tuple((len(p) - 1) * m + i for i in range(m))]


def horns(M, e) -> None:
    from gear import Smith
    S, P, u, rng = Smith(M), M.P, M.u, np.random.default_rng(e.get("seed", 5))
    C = np.array([0.0, P.head["Head"][1] + 0.012 * u, P.top - 0.105 * u])
    line = np.array(e["line"], float)
    for k, (s, side) in enumerate(((1, "l"), (-1, "r"))):
        way = np.array(e.get("at", [0.40, -0.42, 0.80]), float) * [s, 1, 1]
        way /= np.linalg.norm(way)
        root = C + way * (S.reach(C, way, 0.3 * u) - 0.022 * u)
        at = np.linspace(0, 1, len(line))
        curve = PchipInterpolator(at, line * (1 + 0.05 * rng.normal(size=line.shape)))
        cut = e.get("cut", [1.0, 1.0])[k]
        thick, rings, ph = e.get("thick", 0.024) * u, e.get("rings", 16), rng.uniform(0, 6, 3)
        twist = e.get("twist", 0.0)

        def one(n, m, fine):
            g = np.linspace(0, cut, n)
            p = root + curve(g) * [s, 1, 1] * u
            r = thick * ((1 - g) ** e.get("taper", 0.72) + 0.035)

            def more(a, q):
                a = a * cut
                keel = 1 + 0.16 * np.cos(q + twist * a) + 0.05 * np.cos(2 * q + 1)
                if not fine:
                    return keel
                w = a ** 0.80 * rings + 0.18 * np.sin(q + ph[0]) + 0.10 * np.sin(3 * q + ph[1])
                f = w - np.floor(w)
                ridge = (0.5 + 0.5 * np.cos(2 * np.pi * (f ** 0.75))) * ss(0.92, 0.55, a)
                size = 0.7 + 0.6 * np.modf(np.abs(np.sin(np.floor(w) * 12.99 + k) * 437.5))[0]
                pos = np.stack([np.cos(q), np.sin(q), a * 14], -1).reshape(-1, 3).astype(np.float32)
                grain = value(pos, [7, 7, 0.7], 3 + k).reshape(a.shape) - 0.5
                chips = np.clip(value(pos, [1.6, 1.6, 1.4], 9 + k).reshape(a.shape) - 0.72, 0, 1)
                end = ss(cut - 0.03, cut, a) * (cut < 1)
                return keel * (1 + 0.085 * ridge * size + 0.05 * grain - 0.35 * chips - 0.35 * end * value(pos, [3, 3, 3], 21).reshape(a.shape))
            return _tube(p, r, m, e.get("deep", 1.25), more)
        S.put("horns_" + side, one(e.get("rows", 15), 8, False), one(420, 72, True), "horn", "Head")


def spikes(M, e) -> None:
    """Horn that grew through the bone wherever it liked: `count` crooked spikes round the crown."""
    from extras import merge
    from gear import Smith
    S, P, u, rng = Smith(M), M.P, M.u, np.random.default_rng(e.get("seed", 7))
    C = np.array([0.0, P.head["Head"][1] + 0.012 * u, P.top - 0.105 * u])
    lo, hi = [], []
    for a, up, long, thick in e["places"]:
        a = math.radians(a)
        way = np.array([math.sin(a), -math.cos(a), up])
        way /= np.linalg.norm(way)
        root = C + way * (S.reach(C, way, 0.3 * u) - 0.014 * u)
        bend, ph, sway = rng.normal(0, 0.35, 3) + [0, 0, 0.7], rng.uniform(0, 6, 3), rng.normal(0, 0.10, 3)

        def one(n, m, fine):
            g = np.linspace(0, 1, n)[:, None]
            p = root + (way * g + bend * g ** 2 * 0.55 + sway * np.sin(5 * g + ph)) * long * u
            r = thick * u * ((1 - g[:, 0]) ** 0.8 + 0.05)

            def more(a_, q):
                pos = np.stack([np.cos(q), np.sin(q), a_ * long * 40], -1).reshape(-1, 3).astype(np.float32)
                rough = value(pos, [6, 6, 0.6], 5).reshape(a_.shape) - 0.5 + 0.8 * (value(pos, [2, 2, 1.2], 6).reshape(a_.shape) - 0.5)
                return 1 + (0.30 * rough + 0.5 * ss(0.12, 0.0, a_) if fine else 0.10 * np.cos(2 * q))
            return _tube(p, r, m, 1.0, more)
        lo.append(one(6, 5, False))
        hi.append(one(140, 40, True))
    S.put("spikes", merge(lo), merge(hi), "horn", "Head")


def hooves(M, e) -> None:
    from extras import grid, merge
    from gear import Smith
    S, P, u = Smith(M), M.P, M.u
    for s, side in ((1, "l"), (-1, "r")):
        cx, cy = P.head["calf_" + side][0], 0.040
        high, rng = 0.092, np.random.default_rng(31 + s)

        def toe(t, n, m, fine):
            """One half of the cloven hoof, t = -1 / 1 beside the split."""
            g, q = np.meshgrid(np.linspace(0, 1, n), np.linspace(0, 2 * np.pi, m, endpoint=False), indexing="ij")
            ex = 2 / 2.7
            c, d = np.sign(np.cos(q)) * abs(np.cos(q)) ** ex, np.sign(np.sin(q)) * abs(np.sin(q)) ** ex
            w = 0.0265 - 0.0055 * g                                               # half width, half length: it widens to the ground
            l = 0.068 - 0.024 * g
            x = t * (0.0275 - 0.007 * g) + c * w * (1 - 0.25 * np.clip(-d, 0, 1))
            x = np.where(t * x < 0.0022 + 0.004 * np.clip(-d, 0, 1) * (1 - g), t * (0.0022 + 0.004 * np.clip(-d, 0, 1) * (1 - g)), x)      # flat towards the split
            y = -0.026 + 0.030 * g + d * l
            z = 0.002 + g * high * (1 - 0.18 * np.clip(d, 0, 1))
            if fine:
                pos = np.stack([x + 5 * s + t, y, z], -1).reshape(-1, 3).astype(np.float32)
                rough = (value(pos, [30, 30, 420], 4) - 0.5).reshape(x.shape) * 0.0022 + (value(pos, [160, 160, 14], 5) - 0.5).reshape(x.shape) * 0.0012
                chip = np.clip(value(pos, [70, 70, 30], 6).reshape(x.shape) - 0.62, 0, 1) * ss(0.35, 0.0, g) * 0.020
                k = 1 + (rough - chip) / 0.030
                x, y = t * 0.024 + (x - t * 0.024) * k, -0.02 + (y + 0.02) * k
            v = np.stack([cx + x * u, cy + y * u, z * u], -1).reshape(-1, 3)
            return v, grid(n, m) + [tuple(range(m))[::-1], tuple((n - 1) * m + i for i in range(m))]
        S.put("hooves_" + side, merge([toe(-1, 4, 10, False), toe(1, 4, 10, False)]), merge([toe(-1, 110, 160, True), toe(1, 110, 160, True)]), "horn", "foot_" + side)


# ---- head.py
def fur(H) -> None:
    """Coarse hair on the legs, longest at the hock and over the hooves, and a mane down neck and back."""
    from straw import SEGMENT
    from strips import cell
    P, u, e, R = H.P, 1 / H.P.stature, H.rec["fur"], np.random.default_rng(H.rec.get("seed", 3) + 33)
    body = H.lo["body"]
    W = read_weights(body, P.names)
    v = H.v
    mid = np.array([v[list(q)].mean(0) for q in H.polys])
    nrm = np.array([np.cross(v[q[1]] - v[q[0]], v[q[2]] - v[q[0]]) for q in H.polys])
    area = np.linalg.norm(nrm, axis=1)
    nrm = nrm / (area[:, None] + 1e-12)
    V, F, UV, N, card, row, Wt, seg = [], [], [], [], [], [], [], []
    unit = lambda q: q / (np.linalg.norm(q) + 1e-12)

    def lock(i, d, long, wide, sag, segs=2, lift=0.25) -> None:
        q = H.polys[i]
        a = R.dirichlet(np.ones(len(q)))
        p, n = (v[list(q)] * a[:, None]).sum(0), nrm[i]
        d = unit(d - n * (d @ n) + n * lift)
        s = unit(np.cross(d, n))
        n2 = np.cross(s, d) * (1 if np.cross(s, d) @ n > 0 else -1)
        u0, u1, v0, v1 = cell("hair", int(R.integers(0, 6)))
        if R.random() < 0.5:
            v0, v1 = v1, v0
        c, base = (card[-1] + 1 if card else 0), len(V)
        w = (W[list(q)] * a[:, None]).sum(0)
        b = P.names[int(np.argmax(w))]
        for k in range(segs + 1):
            f = k / segs
            at = p - n * 0.003 * u + d * long * f + np.array([0, 0, -sag]) * long * f * f - n * (lift * 0.55) * long * f * f
            for t in (-1, 1):
                V.append(at + s * t * wide / 2 * (1 - 0.25 * f))
                UV.append((u0 + (u1 - u0) * f, v0 if t < 0 else v1))
                N.append(unit(n * 0.9 + s * t * 0.4))
                card.append(c)
                row.append(k)
                Wt.append(w)
                seg.append(SEGMENT.get(b, 0))
        for k in range(segs):
            j = base + 2 * k
            f = (j, j + 1, j + 3, j + 2)
            F.append(f if np.cross(V[j + 1] - V[j], V[j + 2] - V[j]) @ n2 > 0 else f[::-1])
    x, y, z = mid.T
    top = e.get("top", 0.92)
    leg = (abs(x) < 0.32) & (z < top) & (z > 0.075)
    if e.get("legs"):
        dens = area * leg * (0.7 + 1.1 * np.exp(-((z - 0.12) / 0.04) ** 2) + 0.7 * np.exp(-((z - HOCK) / 0.06) ** 2)) * ss(top, top - 0.15, z)
        for i in R.choice(len(mid), e["legs"], p=dens / dens.sum()):
            h = mid[i, 2]
            long = (0.062 + 0.030 * math.exp(-((h - 0.13) / 0.05) ** 2) + 0.045 * math.exp(-((h - HOCK - 0.03) / 0.06) ** 2) * (nrm[i, 1] > 0.2) + 0.030 * float(ss(0.5, 0.8, h))) * R.uniform(0.7, 1.3) * u
            lock(i, np.array([R.normal(0, 0.18), 0.30 * (h > 0.2), -1.0]), min(long, (h - 0.012) * 0.95), 0.030 * R.uniform(0.7, 1.3) * u, 0.1, 2, R.uniform(0.12, 0.42))
    if e.get("mane"):
        own = canon()[P.used]
        o = np.array([own[list(q)].mean(0) for q in H.polys]) if max(max(q) for q in H.polys) < len(own) and len(own) == len(v) else mid / [1, 1, P.top / 1.83]
        k = (o[:, 1] > 0.03 - 0.045 * ss(1.56, 1.62, o[:, 2])) & (abs(o[:, 0]) < 0.085 + 0.9 * np.clip(1.5 - o[:, 2], 0, 0.06)) & (o[:, 2] > 1.12) & (o[:, 2] < e.get("mane_top", 1.74))
        dens = area * k
        for i in R.choice(len(mid), e["mane"], p=dens / dens.sum()):
            up = float(ss(1.52, 1.66, o[i, 2]))                                     # shorter and flatter on the head
            lock(i, np.array([R.normal(0, 0.35), 0.55, -0.8]), R.uniform(0.09, 0.19) * (1 - 0.45 * up) * u, 0.034 * R.uniform(0.7, 1.2) * u, 0.35, 3, R.uniform(0.3, 0.8) * (1 - 0.5 * up))
    o = obj("straw", V, F)
    uv = o.data.uv_layers.new(name="uv")
    li = np.empty(len(o.data.loops), int)
    o.data.loops.foreach_get("vertex_index", li)
    uv.data.foreach_set("uv", np.array(UV)[li].ravel().astype(np.float32))
    o.data.normals_split_custom_set_from_vertices([tuple(n) for n in N])
    for name, a in (("card", card), ("row", row), ("seg", seg)):
        o.data.attributes.new(name, "INT", "POINT").data.foreach_set("value", a)
    weights(o, P.names, top4(np.array(Wt)))
    o["part"], o["hi"], o["mat"], o["tint_a"], o["tint_b"] = "straw", 0, "hair", 0, 0
    print("fur:", card[-1] + 1, "cards,", 2 * len(F), "triangles")


# ---- paint.py
def hide(p, t, e) -> None:
    """Over the skin that the Painter `p` has just painted on the Texels `t`: burnt hide with fire in its cracks, hairy legs, the slit or the skull."""
    P, Q, N, ao, st = t.P, t.Q, t.N, t.ao, t.stature
    x, y, z = P.T
    ax, pz = abs(x), t.pos[:, 2]
    head = (z > 1.45) & (ax < 0.2)
    front = head & (y < 0.0)
    if e.get("face") in ("none", "skull"):                                           # the lips and lids below the drawn-over skin leave no dark line
        over = np.clip(np.exp(-((z - 1.598) / 0.020) ** 4) * (ax < 0.052) + np.exp(-(((ax - 0.033) / 0.031) ** 4 + ((z - 1.668) / 0.022) ** 4)), 0, 1) * front
        ao = t.ao = ao + np.maximum(0.94 - ao, 0) * over
        t.B[:, :2] *= (1 - 0.85 * over)[:, None]
        t.B /= np.linalg.norm(t.B, axis=1)[:, None]
    char = e.get("char", 1.0)
    c = [rgb(q) for q in e.get("colour", ["#131110", "#2f2a27"])]
    big, mid, fine = fbm(Q, 7, 4, 301), fbm(Q, 42, 4, 302, 0.6), fbm(Q, 420, 3, 303)
    coal = lerp(c[0], c[1], np.clip(0.9 * mid + 0.5 * big - 0.25, 0, 1)[:, None]) * (0.75 + 0.5 * fine)[:, None]
    much = np.clip(char * (0.72 + 0.7 * big), 0, 1)
    t.col += (coal - t.col) * much[:, None]
    # burnt wood breaks into plates; the plates lift at their edges
    W = Q + 0.024 * np.stack([fbm(Q, 26, 3, s) - 0.5 for s in (304, 305, 306)], 1) + 0.075 * np.stack([fbm(Q, 8, 2, s) - 0.5 for s in (320, 321, 322)], 1)
    plate = np.full(3, e.get("plates", 30.0)) * [1.0, 1.0, 0.62]
    a, b = cells(W, plate, 307)
    a2, b2 = cells(W, plate * 3.1, 308)
    gap, gap2 = b - a, b2 - a2
    t.h += 0.0011 * char * sm(0.02, 0.22, gap) + 0.00045 * char * sm(0.0, 0.25, gap2) + 0.00025 * (fine - 0.5)
    t.mul(1 - 0.45 * char * sm(0.16, 0.0, gap2))
    ash = sm(0.56, 0.74, fbm(Q, 17, 5, 309, 0.6)) * sm(-0.2, 0.7, N[:, 2] + 0.6 * (mid - 0.5))
    t.mix(e.get("ash", "#5b5752"), 0.45 * char * ash)
    if e.get("ribs"):                                                                # the hide hides the skin's shading, so they are drawn again
        p.ribs(t, (z < 1.55) & (ax < 0.3), e["ribs"])
    ridge = np.exp(-((ax - 0.055 - 0.02 * np.sin(z * 9)) / 0.016) ** 2) * sm(1.0, 1.06, z) * sm(1.22, 1.14, z) * (y < 0.0)      # the belly's cords
    t.mul(1 - 0.22 * ridge * char)
    # where there is fire under it
    where = e.get("cracks", 1.0) * (0.55 * np.exp(-((z - 1.33) / 0.16) ** 2) * (ax < 0.24) * sm(0.06, -0.03, y) + 0.42 * (ax > 0.24) * sm(0.86, 0.35, ax) + 0.38 * np.exp(-((z - 1.52) / 0.06) ** 2)
                                    + 0.30 * np.exp(-((z - 1.02) / 0.14) ** 2) * (ax < 0.24) + 0.34 * (z < 0.9) * (ax < 0.24) + e.get("head_fire", 0.25) * head)
    where = np.clip(where + 2.3 * (fbm(Q, 7, 4, 310, 0.6) - 0.56), 0, 1)              # in fields of its own, with cold hide between them
    burst = np.clip(1.9 * fbm(Q, 13, 3, 323) - 0.45, 0.08, 1.3) ** 1.6                   # a hair here, torn open there: no net of even lines
    wide = (0.030 + 0.085 * where) * e.get("wide", 1.0) * (0.3 + 1.9 * burst)
    where = where * sm(0.06, 0.24, burst) * min(1.0, 4.0 * e.get("cracks", 1.0))
    core = sm(wide * 0.55, wide * 0.10, gap) * sm(0.22, 0.42, where)
    warm = sm(wide * 2.6, wide * 0.4, gap) * sm(0.18, 0.45, where)
    glow = core * (0.45 + 0.55 * value(Q, 34, 311)) + 0.10 * warm
    crust = np.exp(-((gap - wide * 1.25) / 0.030) ** 2) * sm(0.2, 0.5, where)
    if e.get("legs") == "goat":                                                      # hair grows there: no plates, no fire
        hairy = sm(0.80, 0.66, pz + 0.10 * (big - 0.5)) * (ax < 0.3)
        strand = fbm(Q, [330, 330, 24], 3, 312)
        t.mix(rgb(e.get("fur", "#1a1714")) * (0.45 + 1.1 * strand)[:, None], 0.96 * hairy)
        t.h = t.h * (1 - hairy) + hairy * 0.0010 * strand
        glow, crust = glow * (1 - hairy), crust * (1 - hairy)
    fire = [rgb(q) for q in e.get("glow", ["#7a1c06", "#ff8a24"])]
    if e.get("mouth"):                                                               # an open mouth with embers down the throat
        deep = e["mouth"] * (ax < 0.034) * np.exp(-((z - 1.596) / 0.030) ** 4) * sm(-0.084, -0.048, y) * (y < 0.03)
        t.mix("#050302", np.clip(deep * 1.4, 0, 1))
        glow = np.maximum(glow * (1 - np.clip(deep * 1.4, 0, 1)), deep * sm(0.46, 0.72, fbm(Q, 60, 4, 318, 0.6)))
        warm = np.maximum(warm * (1 - deep), 0.25 * deep)
    if e.get("face") == "none":
        s = e.get("slit", [1.722, 1.548])
        off = 0.0016 * np.sin(z * 170) + 0.0035 * (value(np.stack([0 * z, 0 * z, z], 1).astype(np.float32), 60, 313) - 0.5)
        run = sm(s[1], s[1] + 0.03, z) * sm(s[0], s[0] - 0.025, z)
        w = (0.0010 + 0.0038 * np.exp(-((z - 1.605) / 0.032) ** 2) + 0.0018 * np.exp(-((z - 1.668) / 0.018) ** 2)) * run
        d = abs(x - off)
        cut = front * sm(w + 0.0007, w - 0.0005, d) * (run > 0.05)
        lip = front * np.exp(-((d - w - 0.0026) / 0.0020) ** 2) * run
        glow, crust = glow * (1 - front * sm(0.022, 0.010, d)), crust * (1 - 0.6 * front * sm(0.03, 0.01, d))
        t.mix("#050403", cut)
        t.h += 0.0016 * lip - 0.0060 * cut
        glow = np.maximum(glow, cut * (0.35 + 0.65 * sm(w, w * 0.2, d)) * (0.5 + 0.5 * value(Q, 90, 314)))
        warm = np.maximum(warm, front * sm(w + 0.010, w, d) * run)
        crust = np.maximum(crust, 0.8 * lip)
        threads = np.zeros_like(z)                                                  # skin that still holds across it
        for q in (1.700, 1.683, 1.650, 1.628, 1.590, 1.572, 1.561):
            threads = np.maximum(threads, sm(0.0013, 0.0006, abs(z - q - 0.25 * (x - off) - 0.0015 * np.sin(q * 900))))
        threads = threads * front * (d < w + 0.0035)
        t.mix(c[1] * 0.9, threads)
        t.h += 0.0045 * threads * cut
        glow = glow * (1 - threads)
    if e.get("face") == "skull":
        skull = front * sm(1.545, 1.575, z + 0.02 * (mid - 0.5)) * sm(0.078, 0.066, ax + 0.02 * (big - 0.5)) * sm(1.752, 1.728, z + 0.02 * (mid - 0.5)) * sm(0.004, -0.022, y)
        bone = lerp(rgb("#6b6352"), rgb("#a89d85"), np.clip(0.4 * big + 0.9 * mid - 0.2, 0, 1)[:, None])
        crack = sm(0.022, 0.0, abs(value(W, 30, 315) - 0.5)) * sm(0.45, 0.6, value(Q, 19, 316)) + sm(0.0012, 0.0003, abs(x - 0.002 * np.sin(z * 260)))
        bone = bone * (1 - 0.65 * np.clip(crack, 0, 1))[:, None] * (0.85 + 0.3 * fine)[:, None]
        g = lambda x0, z0, rx, rz: np.exp(-(((ax - x0) / rx) ** 2 + ((z - z0) / rz) ** 2) ** 2)
        holes = np.clip(g(0.040, 1.673, 0.0165, 0.0150) + g(0.027, 1.6695, 0.0125, 0.0100) + g(0.0095, 1.622, 0.0065, 0.016), 0, 1)
        teeth = sm(1.6015, 1.5985, z) * sm(1.583, 1.586, z) * (ax < 0.046)
        q = ax / 0.0068
        t.col += (bone - t.col) * skull[:, None]
        t.mix("#2a241c", skull * 0.6 * sm(0.45, 0.7, fbm(Q, 24, 4, 317)))
        t.mix("#040303", skull * sm(0.30, 0.62, holes))
        t.ao = t.ao * (1 - 0.9 * skull * sm(0.30, 0.62, holes))                      # and no light finds its way in
        t.mix("#b0a488", skull * teeth * 0.6)
        t.mix("#0c0906", skull * teeth * np.clip(sm(0.16, 0.04, abs(q - np.round(q))) + sm(0.0010, 0.0003, abs(z - 1.5935)), 0, 1))
        t.h += skull * (-0.0008 * np.clip(crack, 0, 1) + 0.0012 * teeth * sm(0.0, 0.3, abs(q - np.round(q))) - 0.004 * sm(0.3, 0.7, holes))
        glow, crust, warm = [k * (1 - skull) for k in (glow, crust, warm)]
        eye = skull * np.exp(-(((ax - 0.040) / 0.0045) ** 2 + ((z - 1.6725) / 0.0045) ** 2))
        glow = np.maximum(glow, eye * e.get("eyes", 0.0))
    t.mix(e.get("crust", "#6d665c"), 0.75 * crust * (0.5 + 0.6 * mid))
    t.h += 0.0006 * crust
    t.mix(fire[0], 0.85 * warm * (1 - core) * sm(0.05, 0.5, warm))
    t.mix(fire[1], np.clip(glow * 1.6, 0, 1))
    t.h -= 0.0022 * core * (glow > 0)
    t.glow[:] = np.clip(glow + 0.10 * warm * (glow > 0.02), 0, 1)
    t.mul(0.55 + 0.45 * np.maximum(sm(0.1, 0.85, ao), t.glow))
    t.mask[:, 1] = 0
    lum = (t.col[t.glow < 0.05] ** 2.2 * [0.04, 0.56, 0.40]).sum(1).mean()
    t.mask[:, 0] = np.clip(0.135 * e.get("tone", 0.55) / max(lum, 1e-4) / 6, 0.03, 1)
    t.rough = np.clip(np.where(t.glow > 0.1, 0.9, t.rough + 0.12), 0.45, 0.96).astype(np.float32)
