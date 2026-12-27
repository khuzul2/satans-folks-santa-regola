"""A straw man: a body of sackcloth stuffed with straw, a dead face where the sack has torn. What the recipe has for him alone:

  skin.sack  {colour [dark, light], twine, tear [x, height, half width, half height], hands (from where on the arms are twigs), rot 0..1}: all skin is
             sackcloth but for the place of the tear, in the first villager's coordinates. base.py draws the body tight (`stuff()`), paint.py calls `sack()`
  straw      {colour [three tones], neck, wrists, ankles, hem (how many cards each), rips [[x, height, back 0/1, cards], ...], eye, mouth}: stiff cards of
             stalks, one part `straw` (head.py calls `tufts()`), each card on one bone
  gear       `cowl`: the sack's two corners on the crown, the cord round the neck and the frill below it. `stake`: a piece of the pole still
             bound to the back

Strips: with `straw` the six long cells of the hair hold stalks (`strips()`).
"""
from base import *

from scipy.ndimage import gaussian_filter1d
from scipy.spatial import cKDTree

from noise3 import fbm, lerp, value

SEGMENT = {"Head": 1, "neck_01": 1, "spine_03": 0, "spine_02": 0, "spine_01": 0, "pelvis": 2, "thigh_l": 9, "calf_l": 10, "foot_l": 10, "thigh_r": 11, "calf_r": 12, "foot_r": 12,
           "upperarm_l": 3, "lowerarm_l": 4, "hand_l": 5, "upperarm_r": 6, "lowerarm_r": 7, "hand_r": 8, "clavicle_l": 0, "clavicle_r": 0}
EYE_AT = (0.031, 1.671)                       # the hole for the covered eye (his left)


def rgb(c) -> np.ndarray:
    return np.array([int(c[i:i + 2], 16) for i in (1, 3, 5)], np.float32) / 255


def sm(a, b, x):
    return ss(a, b, x).astype(np.float32)


def tear(own, e, rag=0.0):
    """> 0 where the sack has torn off the face, 1 in the middle."""
    x, y, z = np.asarray(own).T
    cx, cz, rx, rz = e["tear"]
    a = math.radians(e.get("tear_turn", 14))
    u, w = (x - cx) * math.cos(a) + (z - cz) * math.sin(a), -(x - cx) * math.sin(a) + (z - cz) * math.cos(a)
    return np.where(y < 0.0, 1 - np.hypot(u / rx, w / rz) + rag, -1.0)


# ---- base.py
def stuff(P, e) -> None:
    """The cloth is drawn over head and body: ears, lids, lips, navel and toes are smoothed under it; the torn place keeps the face."""
    own = canon()
    used = np.zeros(len(P.v), bool)
    used[P.used] = True
    pairs = np.unique(np.sort(np.concatenate([np.stack([q, np.roll(q, 1)], 1) for q in P.f]), axis=1), axis=0)
    x, y, z = own.T
    ax = abs(x)
    free = np.clip(tear(own, e) * 4 + 0.5, 0, 1)
    ear = used & (ax > 0.064) & (ax < 0.13) & (y > -0.03) & (y < 0.07) & (z > 1.60) & (z < 1.725)
    P.v = lap(P.v, pairs, 160, lock=~ear)
    head = (z > 1.50) & (ax < 0.2)
    k = np.where(head, 0.85, np.where(ax > e.get("hands", 0.735), 0.0, 0.6)) * used * (1 - free)
    for _ in range(9):
        P.v = P.v + (lap(P.v, pairs, 1) - P.v) * k[:, None]
    o = obj("stuff", P.v, P.f)
    n = normals(o)
    bpy.data.objects.remove(o)
    u = 1 / P.stature
    lumps = 0.0045 * (fbm((P.v / u).astype(np.float32), 13, 2, 61) - 0.5) * (ax < 0.7)
    # a bag is wider than the head in it: it hangs out over the jaw and round the nape, and is drawn together in pleats where the cord sits
    low = head * ss(1.665, 1.600, z) * ss(1.538, 1.572, z)
    turn = np.arctan2(y - 0.01, x)
    bag = low * (0.0125 - 0.0065 * ss(-0.03, -0.09, y)) + 0.0035 * head * ss(1.60, 1.70, z) * ss(-0.05, 0.03, y)
    pleat = 0.0032 * head * ss(1.625, 1.580, z) * ss(1.530, 1.555, z) * np.sin(turn * 15 + 1.5 * np.sin(turn * 3 + 1))
    P.v = P.v + n * ((0.0030 * head + bag + pleat + lumps * (1 - 0.7 * head)) * used * (1 - free) * u)[:, None]


# ---- gear.py
def cowl(M, e) -> None:
    from extras import merge
    from gear import Smith, taut, twisted
    S, P, u = Smith(M), M.P, M.u
    rng = np.random.default_rng(M.rec.get("seed", 3) + 60)
    C = np.array([0.0, P.head["Head"][1] + 0.012 * u, P.top - 0.105 * u])
    for s, side in ((1, "l"), (-1, "r")):                                     # a bag's two corners
        way = np.array([0.72 * s, 0.24, 0.64])
        way /= np.linalg.norm(way)
        at = C + way * (S.reach(C, way, 0.3 * u) - 0.020 * u)
        long, droop = e.get("corner", [0.088, 0.066])[s < 0] * u, e.get("droop", [1.15, 0.85])[s < 0]
        wide = np.cross(way, [0, 1.0, 0])
        wide /= np.linalg.norm(wide)
        deep = np.cross(way, wide)
        ph = rng.uniform(0, 6, 4)

        def fn(a, b, fine):
            q = 2 * np.pi * b
            t = a * (long + 0.020 * u)
            g = t / (long + 0.020 * u)
            bend = droop * np.clip(g - 0.35, 0, 1) ** 2 * long * 1.9
            p = at + way * (t - 0.55 * bend)[:, None] + np.array([s * 0.8, 0.25, -0.75]) * bend[:, None]
            w = (0.046 * (1 - g) ** 0.85 + 0.010 * (1 - g ** 6)) * u
            d = (0.030 * (1 - g) ** 1.1 + 0.0055 * (1 - g ** 6)) * u
            if fine:                                                              # it is gathered at the root and wrung towards the tip
                f = 0.13 * np.sin(7 * q + 3.2 * g + ph[0]) * ss(0.0, 0.3, g) + 0.07 * np.sin(13 * q - 4 * g + ph[1])
                f = f + 0.35 * (fbm((p / u).astype(np.float32), 45, 3, 8) - 0.5)
                w, d = w * (1 + f), d * (1 + 1.3 * f)
            return p + wide * (w * np.cos(q))[:, None] + deep * (d * np.sin(q))[:, None]

        def cone(n, m, fine):
            a, b = np.meshgrid(np.linspace(0, 1, n), np.linspace(0, 1, m, endpoint=False), indexing="ij")
            v = fn(a.ravel(), b.ravel(), fine)
            from extras import grid
            return v, grid(n, m) + [tuple((n - 1) * m + i for i in range(m))]
        S.put("cowl_" + side, cone(9, 14, False), cone(90, 160, True), "linen", "Head")
    # the cord, and what hangs of the sack below it
    c = np.array([0.0, P.head["neck_01"][1] + 0.004 * u, P.z(e.get("at", 1.556))])
    tilt = lambda q: 0.034 * u * np.clip(-np.sin(q), 0, 1) ** 1.5                 # it runs below the chin
    a = np.linspace(0, 2 * np.pi, 72, endpoint=False)
    r = taut(np.array([S.reach(c - [0, 0, tilt(q)], (math.cos(q), math.sin(q), 0), 0.25 * u) for q in a]))
    r = gaussian_filter1d(np.minimum(r, np.median(r) * 1.35), 2, mode="wrap")
    radius = lambda q: np.interp(np.mod(q, 2 * np.pi), np.r_[a, 2 * np.pi], np.r_[r, r[0]])
    ph = rng.uniform(0, 6, 5)

    def lies(x, y, z):
        """The height of the clothes there, seen from above."""
        best = -9.0
        for t in S.trees:
            hit = t.ray_cast(Vector((x, y, z)), Vector((0, 0, -1)), 0.30 * u)[0]
            best = max(best, hit[2]) if hit is not None else best
        return best
    G = 96
    ang, out = np.linspace(0, 2 * np.pi, G, endpoint=False), np.linspace(0, 1, 9)
    top = np.array([[lies(c[0] + math.cos(q) * (radius(q) + f * 0.115 * u), c[1] + math.sin(q) * (radius(q) + f * 0.115 * u), c[2] + 0.02 * u) for q in ang] for f in out])
    top = np.where(top < -8, c[2] - 0.12 * u, top)
    for _ in range(3):
        top = np.maximum(top, (np.roll(top, 1, 1) + np.roll(top, -1, 1)) / 2)

    def frill(f, b):
        q = 2 * np.pi * b
        long = (0.074 + 0.016 * np.sin(3 * q + ph[0]) + 0.014 * np.sin(7 * q + ph[1]) + 0.010 * np.sin(19 * q + ph[2])) * u
        R = radius(q) + 0.003 * u + f * long
        wave = (0.010 * np.sin(11 * q + ph[3]) + 0.006 * np.sin(17 * q + ph[4])) * u * ss(0, 0.6, f)
        from scipy.ndimage import map_coordinates
        low = map_coordinates(np.c_[top, top[:, :1]], [np.clip(f * long / (0.115 * u), 0, 1) * 8, np.mod(b, 1) * G], order=1, mode="nearest")
        z = np.maximum(c[2] - tilt(q) - 0.006 * u - f * 0.050 * u + wave, low + 0.006 * u + 0.4 * abs(wave))
        return np.stack([c[0] + np.cos(q) * R, c[1] + np.sin(q) * R, z], 1)
    inside = lambda p: np.broadcast_to(c - [0, 0, 0.25 * u], p.shape)
    S.put("cowl_frill", S.sheet(frill, 5, 60, 0.0022 * u, inside, True)[0], S.sheet(frill, 40, 640, 0.0022 * u, inside, True)[0], "linen", "spine_03")

    def cord(n, m, lay, thick=0.0058):
        turns = []
        for k in range(3):
            q = np.linspace(0, 2 * np.pi, n) + k
            R = radius(q) + (0.004 + 0.0022 * (k == 1)) * u
            z = c[2] - tilt(q) + ((k - 1) * 0.0098 + 0.003 * np.sin(q * 2 + k)) * u
            turns.append(twisted(np.stack([c[0] + np.cos(q) * R, c[1] + np.sin(q) * R, z], 1), thick * u, m, lay))
        for j, (x, long) in enumerate(((0.012, 0.13), (0.028, 0.085))):          # its two ends
            t = np.linspace(0, 1, max(4, n // 6))
            z0 = c[2] - tilt(-np.pi / 2) - 0.008 * u
            y = np.array([-S.reach([x * u + 0.01 * j * u, c[1], z0 - k * long * u], (0, -1, 0), 0.4 * u) for k in t]) + c[1] - 0.012 * u
            y[0] = c[1] - radius(-np.pi / 2) - 0.004 * u
            y = np.minimum.accumulate(y)
            turns.append(twisted(np.stack([x * u + 0.008 * u * np.sin(3 * t + j), y, z0 - t * long * u], 1), thick * 0.85 * u, m, lay))
        return merge(turns)
    S.put("cowl_cord", cord(19, 5, 0), cord(300, 14, 0.026 * u), "rope", "neck_01")


def stake(M, e) -> None:
    """The pole he stood on, broken off below the shoulders' blades and above the head, tied to the back."""
    from extras import merge
    from gear import Smith, timber, twisted
    S, P, u = Smith(M), M.P, M.u
    w, d = e.get("wide", 0.052) * u, e.get("deep", 0.046) * u
    lo_, hi_ = np.array([e.get("foot", 0.03) * u, 0, P.z(1.06)]), np.array([e.get("head", -0.035) * u, 0, P.top + e.get("above", 0.11) * u])
    mid = P.head["spine_03"][1]
    z = np.linspace(lo_[2], hi_[2], 22)
    k = (z - lo_[2]) / (hi_[2] - lo_[2])
    at = np.array([max(S.reach([lo_[0] + (hi_[0] - lo_[0]) * t + x * u, mid, h], (0, 1, 0), 0.4 * u) for x in (-0.03, 0, 0.03)) for t, h in zip(k, z)]) + mid
    lean = e.get("lean", 0.012) * u
    y0 = float((at + d / 2 + 0.003 * u - lean * k).max())
    lo_[1], hi_[1] = y0, y0 + lean

    def pole(fine):
        v, f = timber(lo_, hi_, (1, 0, 0), w, d, e.get("seed", 5), fine)
        t = (hi_ - lo_) / np.linalg.norm(hi_ - lo_)
        s = (v - lo_) @ t / np.linalg.norm(hi_ - lo_)
        side = v - lo_ - np.outer((v - lo_) @ t, t)
        for end, sign, far in ((ss(0.90, 1.0, s), 1, 0.095), (ss(0.10, 0.0, s), -1, 0.05)):      # both ends split along the grain
            split = value((side / u * [1, 1, 0]).astype(np.float32), [95, 60, 1], 7 + sign)
            v = v + np.outer(sign * end * (split - 0.55) * far * u, t) - side * (0.35 * end * split)[:, None]
        return v, f
    S.put("stake", pole(False), pole(True), "wood", "spine_03")

    def hold(n, m, lay):
        out = []
        for h in e.get("tied", (1.30, 1.40)):
            for j in range(4):
                g = (P.z(h) + j * 0.011 * u - lo_[2]) / (hi_[2] - lo_[2])
                c = lo_ + (hi_ - lo_) * g
                q = np.linspace(0, 2 * np.pi, n) + j
                sq = lambda a: np.sign(a) * np.abs(a) ** 0.6
                out.append(twisted(c + np.stack([sq(np.cos(q)) * (w / 2 + 0.005 * u), sq(np.sin(q)) * (d / 2 + 0.005 * u), 0.008 * u * np.sin(q + j)], 1), 0.0055 * u, m, lay))
        return merge(out)
    S.put("stake_hold", hold(13, 5, 0), hold(200, 12, 0.022 * u), "rope", "spine_03")


# ---- strips.py
def strips(p, cells) -> None:
    """Stalks of threshed straw along u, painted into the arrays of the Painter `p`: flat gold gone grey, with their knots, some broken."""
    S = p.S
    tones = [rgb(c) for c in p.rec["straw"].get("colour", ["#7d7050", "#5f5540", "#958a6a"])]
    R = np.random.default_rng(p.seed + 77)
    for k, rect in enumerate(cells):
        x0, x1, y0, y1 = [int(round(q * S)) for q in rect]
        W, H = x1 - x0, y1 - y0
        x, yy = np.arange(W) / (W - 1), np.arange(H)[:, None]
        a, D = np.zeros((H, W), np.float32), np.full((H, W), -1, np.float32)
        T, ny = np.zeros((H, W, 3), np.float32), np.zeros((H, W), np.float32)
        T[:] = tones[1] * 0.6
        for i in range((17, 15, 13, 12, 10, 8)[k]):
            r0, r1 = R.uniform(0.08, 0.92), R.uniform(-0.10, 0.10)
            path = np.clip(r0 + r1 * (x - 0.2) + R.uniform(-0.05, 0.05) * np.sin(3 * x + i), 0.05, 0.95) * H
            L, root = R.uniform(0.55, 1.0), R.uniform(0, 0.05)
            thin = H * R.uniform(0.026, 0.048)
            if R.random() < 0.25:                                                # a leaf blade: wide, and it narrows to the end
                w = thin * 1.7 * np.clip((L - x) / 0.5, 0, 1) ** 0.6
            else:
                w = thin * np.where(x < L, 1.0, 0.0)
            z = R.random()
            d = (yy - path[None]) / np.maximum(w, 1e-3)[None]
            on = (abs(d) < 1) & (x < L) & (x > root) & (z > D)
            c = tones[R.integers(0, 3)] * R.uniform(0.75, 1.2)
            grain = 0.86 + 0.28 * value(np.stack(np.broadcast_arrays(x * 9 + i, d * 1.3, 0 * d + i), -1).reshape(-1, 3).astype(np.float32), 1.0, 4).reshape(H, W)
            for at in np.arange(R.uniform(0.1, 0.4), L, R.uniform(0.28, 0.42)):    # knots
                grain = grain * (1 - 0.45 * np.exp(-((x - at) / 0.006) ** 2)[None])
            T[on] = (c[None, None] * (0.55 + 0.5 * np.sqrt(np.clip(1 - d ** 2, 0, 1)) - 0.10 * d)[..., None] * grain[..., None])[on]
            ny[on], D[on], a[on] = d[on] * 0.8, z, 1
        n = np.stack([0 * ny, ny, np.sqrt(1 - ny ** 2)], -1)
        s = np.s_[y0:y1, x0:x1]
        p.alpha[s] = a * 255
        p.A[s] = (T * (0.42 + 0.58 * ss(0, 0.30, x))[None, :, None] * 255).clip(0, 255)
        p.Nm[s], p.R[s] = (n * 0.5 + 0.5) * 255, 190
        p.O[s] = (0.45 + 0.55 * ss(0, 0.30, x))[None, :] * (0.55 + 0.45 * np.clip(D, 0, 1)) * 255
        p.M[s] = [int(255 * 1.5 / 6), 0, 0, 128]


# ---- head.py
def tufts(H) -> None:
    """The straw that comes out of him: at the neck, the wrists, the ankles, the hem, the rips, the eye and the mouth."""
    from strips import cell
    P, u, e, R = H.P, 1 / H.P.stature, H.rec["straw"], np.random.default_rng(H.rec.get("seed", 3) + 31)
    V, F, UV, N, card, row, W, seg = [], [], [], [], [], [], [], []
    unit = lambda q: q / (np.linalg.norm(q) + 1e-12)
    skin = tree(H.v, H.polys)

    def stalk(p, d, n, long, wide, bone, sag=0.10, segs=3, k=None) -> None:
        d, n = unit(np.asarray(d, float)), np.asarray(n, float)
        n = unit(n - d * (n @ d))
        a = R.normal(0, 0.5)
        s = unit(np.cross(d, n))
        s, n = unit(s * math.cos(a) + n * math.sin(a)), unit(n * math.cos(a) - s * math.sin(a))
        bow = R.normal(0, 0.10)
        u0, u1, v0, v1 = cell("hair", int(R.integers(0, 6)) if k is None else k)
        if R.random() < 0.5:
            v0, v1 = v1, v0
        base, c = len(V), len(set(card)) if card else 0
        c = card[-1] + 1 if card else 0
        for i in range(segs + 1):
            f = i / segs
            q = np.asarray(p) + d * long * f + (n * bow + np.array([0, 0, -sag])) * long * f * f
            for t in (-1, 1):
                V.append(q + s * t * wide / 2 * (0.75 + 0.5 * f))
                UV.append((u0 + (u1 - u0) * f, v0 if t < 0 else v1))
                N.append(unit(n * 0.8 + s * t * 0.45 + d * 0.2))
                card.append(c)
                row.append(i)
                W.append(bone)
                seg.append(SEGMENT[max(bone, key=bone.get)])
        for i in range(segs):
            j = base + 2 * i
            f = (j, j + 1, j + 3, j + 2)
            F.append(f if np.cross(V[j + 1] - V[j], V[j + 2] - V[j]) @ n > 0 else f[::-1])

    def ring(c, ax, r, count, long, wide, bone, spread, sag, lean=(0, 0, 0), more=lambda q: 1.0) -> None:
        """`count` cards round the axis `ax` at `c`, their roots `r` from it, pointing along it and `spread` outwards."""
        ax = unit(np.asarray(ax, float))
        e1 = unit(np.cross(ax, [0.13, 0.97, 0.2]))
        e2 = np.cross(ax, e1)
        for i in range(count):
            q = 2 * np.pi * (i + R.uniform(-0.4, 0.4)) / count * 1.0
            o = e1 * math.cos(q) + e2 * math.sin(q)
            k = more(o)
            if R.random() > k:
                continue
            f = R.uniform(0.4, 1.0)
            stalk(np.asarray(c) + o * r * f - ax * 0.012 * u, ax + o * spread * f * R.uniform(0.5, 1.5) + np.asarray(lean) + R.normal(0, 0.10, 3), o, R.uniform(*long) * u, R.uniform(*wide) * u, bone, sag)

    wide = (0.022, 0.034)
    dress = next(g for g in H.rec["garments"] if g["kind"] == "dress")
    for s, x in (("l", 1), ("r", -1)):
        end = P.x(dress.get("sleeve_end", 0.7))
        h, el = P.head["hand_" + s], P.head["lowerarm_" + s]
        c = el + (h - el) * ((end - abs(el[0])) / (abs(h[0]) - abs(el[0])))
        ring(c, h - el, 0.030 * u, e.get("wrists", 26), (0.075, 0.150), wide, {"lowerarm_" + s: 0.65, "hand_" + s: 0.35}, 0.42, 0.05)
        ring(c - unit(h - el) * 0.01 * u, h - el, 0.040 * u, e.get("wrists", 26) // 2, (0.05, 0.09), wide, {"lowerarm_" + s: 1.0}, 1.5, 0.1)
        ft, kn = P.head["foot_" + s], P.head["calf_" + s]
        at = ft + (kn - ft) * e.get("ankle_at", 0.13)
        ring(at, ft - kn, 0.046 * u, e.get("ankles", 22), (0.06, 0.115), wide, {"calf_" + s: 1.0}, 0.55, 0.0)
        ring(at, kn - ft, 0.046 * u, e.get("ankles", 22) // 2, (0.05, 0.11), wide, {"calf_" + s: 1.0}, 0.45, 0.25)
    c = np.array([0.0, P.head["neck_01"][1] + 0.004 * u, P.z(1.540)])
    ring(c, (0, 0.05, -0.55), 0.064 * u, e.get("neck", 40), (0.095, 0.170), (0.024, 0.036), {"spine_03": 1.0}, 1.45, 0.30, more=lambda o: 1.0 if o[1] > -0.5 else 0.85)
    ring(c + [0, 0, 0.012 * u], (0, 0.1, 0.4), 0.062 * u, e.get("neck", 40) // 3, (0.05, 0.085), wide, {"spine_03": 0.5, "neck_01": 0.5}, 1.2, 0.15, more=lambda o: 0.9 if o[1] > 0 else 0.35)
    # below the hem, from inside the coat
    o = H.lo[dress["name"]]
    v, Wd = co(o), read_weights(o, P.names)
    low = float(np.load(WORK / wearer(H.rec) / "cloth.npz")["hem"])
    rim = np.nonzero((v[:, 2] < np.percentile(v[:, 2], 12)) & (abs(v[:, 0]) < 0.4))[0]
    mid = v[rim].mean(0)
    for i in R.choice(rim, min(e.get("hem", 26), len(rim)), replace=False):
        out = unit((v[i] - mid) * [1, 1, 0])
        b = {P.names[k]: float(Wd[i, k]) for k in np.nonzero(Wd[i])[0]}
        stalk(v[i] - out * 0.008 * u + [0, 0, 0.045 * u], -np.array([0, 0, 1.0]) + out * R.uniform(-0.1, 0.35) + R.normal(0, 0.10, 3), out, R.uniform(0.08, 0.15) * u, R.uniform(*wide) * u, b, 0.0)
    # rips
    D = tree(v, [q.vertices[:] for q in o.data.polygons])
    near = cKDTree(v)
    for x, z, back, count in e.get("rips", []):
        a, d = Vector((P.x(abs(x)) * np.sign(x), 0.6 if back else -0.6, P.z(z))), Vector((0, -1 if back else 1, 0))
        hits = [(t.ray_cast(a, d), t is D) for t in (D, skin)]
        hits = [q for q in hits if q[0][0] is not None]
        if not hits:
            continue
        (p, n, _, _), cloth = min(hits, key=lambda q: q[0][3])
        n = np.array(n) * (-1 if Vector(n).dot(d) > 0 else 1)
        if cloth:
            j = int(near.query(np.array(p))[1])
            b = {P.names[k]: float(Wd[j, k]) for k in np.nonzero(Wd[j])[0]}
        else:
            w = nearest_weights(np.array([p]), H.v, H.polys, read_weights(H.lo["body"], P.names))[0]
            b = {P.names[k]: float(w[k]) for k in np.nonzero(w)[0]}
        for _ in range(count):
            q = np.array(p) + R.normal(0, 0.012, 3) * u * [1, 0.2, 1.4] - n * 0.010 * u
            stalk(q, n * R.uniform(0.35, 1.0) + [R.normal(0, 0.45), 0, R.normal(-0.55, 0.35)], n, R.uniform(0.045, 0.10) * u, R.uniform(0.018, 0.028) * u, b, 0.25)
    # single stalks out of the covered eye and between the stitches of the mouth
    for count, xs, zs, long in ((e.get("eye", 5), EYE_AT[0], EYE_AT[1], (0.022, 0.048)), (e.get("mouth", 6), None, None, (0.018, 0.050))):
        for i in range(count):
            x = xs + R.normal(0, 0.004) if xs else R.uniform(-0.040, 0.055)
            z = zs + R.normal(0, 0.004) if zs else float(mouth_line(x))
            p, n = H.on_face(x, z)
            if p is None:
                continue
            stalk(np.array(p) - np.array(n) * 0.006 * u, np.array(n) + [R.normal(0, 0.5), 0, R.uniform(-0.9, 0.25)], n, R.uniform(*long) * u, 0.010 * u, {"Head": 1.0}, 0.2, 2, k=5)
    o = obj("straw", V, F)
    uv = o.data.uv_layers.new(name="uv")
    li = np.empty(len(o.data.loops), int)
    o.data.loops.foreach_get("vertex_index", li)
    uv.data.foreach_set("uv", np.array(UV)[li].ravel().astype(np.float32))
    o.data.normals_split_custom_set_from_vertices([tuple(n) for n in N])
    for name, a in (("card", card), ("row", row), ("seg", seg)):
        o.data.attributes.new(name, "INT", "POINT").data.foreach_set("value", a)
    M = np.zeros((len(V), len(P.names)))
    for i, w in enumerate(W):
        for b, x in w.items():
            M[i, P.names.index(b)] += x
    weights(o, P.names, top4(M))
    o["part"], o["hi"], o["mat"], o["tint_a"], o["tint_b"] = "straw", 0, "hair", 0, 0
    print("straw:", card[-1] + 1, "cards,", 2 * len(F), "triangles")


# ---- paint.py
def mouth_line(x):
    """The height of the sewn mouth: a crooked line, higher at his left."""
    x = np.asarray(x, np.float32)
    return 1.5975 + 0.0035 * np.sin(x * 55 + 0.6) + np.where(x > 0, 0.016 * (x / 0.055) ** 2, 0.004 * (x / 0.045) ** 2)


def sack(p, t, e) -> None:
    """Sackcloth over everything the Painter `p` has just painted as skin on the Texels `t`, except in the tear."""
    P, Q, N, ao, n, st = t.P, t.Q, t.N, t.ao, t.n, t.stature
    x, y, z = P.T
    ax, px, pz = abs(x), t.pos[:, 0], t.pos[:, 2]
    head = (z > 1.45) & (ax < 0.2)
    skin = (t.col.copy(), t.h.copy(), t.rough.copy(), t.mask.copy())
    # how far into the tear: threads hang into it
    torn = np.where(head, tear(P, e, 0.42 * (fbm(Q, 75, 4, 201, 0.6) - 0.5)), -1.0).astype(np.float32)
    c = e.get("colour", ["#3f3729", "#61563f"])
    twine = rgb(e.get("twine", "#85785a"))
    big, mid, fib = fbm(Q, 8, 4, 202), fbm(Q, 45, 3, 203), fbm(Q, 1300, 2, 204)
    t.col[:] = lerp(rgb(c[0]), rgb(c[1]), (0.55 * big + 0.45 * mid)[:, None])
    per = max(e.get("thread", 0.0025) * p.dense["body"] * p.S, 3.0)
    uu, vv = t.xx + per * 0.45 * (value(Q, 70, 1) - 0.5) * 2, t.yy + per * 0.45 * (value(Q, 70, 2) - 0.5) * 2
    flat = lambda a, b, s: value(np.stack([a, b, 0 * a], 1).astype(np.float32), 1, s)
    warp, weft = flat(uu / per * 0.10, np.floor(vv / per) * 3.7, 5), flat(np.floor(uu / per) * 3.7, vv / per * 0.10 + 40, 6)      # no thread is as thick as the next
    a, b = 0.5 + 0.5 * np.cos(2 * np.pi * uu / per), 0.5 + 0.5 * np.cos(2 * np.pi * vv / per)
    over = (np.floor(uu / per) + np.floor(vv / per)) % 2
    weave = np.where(over > 0, np.maximum(a * (0.55 + 0.6 * weft), 0.75 * b), np.maximum(b * (0.55 + 0.6 * warp), 0.75 * a)).astype(np.float32)
    t.mul((0.48 + 0.62 * weave) * (0.80 + 0.40 * fib) * (0.82 + 0.36 * np.where(over > 0, weft, warp)))
    t.h[:] = 0.00042 * weave + 0.00015 * (fib - 0.5) + 0.0010 * (mid - 0.5)
    # sun, rain and mould
    rot = e.get("rot", 0.7)
    t.mix("#7d7258", 0.30 * sm(0.45, 0.72, fbm(Q, 13, 4, 205)) * sm(0.1, 0.8, N[:, 2]))
    t.mix("#1d1c15", rot * 0.72 * sm(0.50, 0.68, fbm(Q, [16, 16, 7], 5, 206, 0.6)))
    t.mix("#262a1c", rot * 0.45 * sm(0.56, 0.70, fbm(Q, 34, 5, 207, 0.62)))
    t.mul(1 - 0.30 * rot * sm(0.52, 0.72, fbm(Q, [70, 70, 6], 3, 208)) * sm(0.6, 0.0, abs(N[:, 2])))
    zr = pz * st
    mud = sm(0.42, 0.05, zr + 0.22 * (fbm(Q, 15, 4, 209) - 0.5))
    t.mix("#2a2219", 0.85 * mud)
    t.h += 0.0006 * mud * fbm(Q, 130, 3, 210)
    # where it is worn through, the straw shows
    worn = sm(0.700, 0.735, fbm(Q, 21, 5, 211, 0.6) + 0.06 * (1 - ao)) * ~head * (ax < 0.70)
    st_ = 0.5 * fbm(Q, [40, 420, 420], 2, 212) + 0.5 * fbm(Q, [420, 420, 34], 2, 213)
    stuff_ = lerp(rgb("#4c422b"), rgb("#8d7f59"), sm(0.35, 0.65, st_)[:, None]) * (0.35 + 0.65 * sm(0.38, 0.55, st_))[:, None]
    t.mix(stuff_, worn)
    t.h += worn * (0.0016 * (st_ - 0.5) - 0.0012)
    t.mul(1 - 0.55 * np.exp(-((worn - 0.35) / 0.25) ** 2) * (worn > 0.02))

    def seam(d, on, along, every=0.0085, thick=0.00095, reach=0.0055, strong=1.0) -> None:
        """Two edges sewn together: a ridge, the slit between them, slanting stitches. `d`, `along` in real metres."""
        on = on.astype(np.float32) * strong
        t.h += 0.0014 * on * np.exp(-(d / 0.0042) ** 2)
        t.h -= 0.0016 * on * np.exp(-(d / 0.0008) ** 2)
        t.mul(1 - on * (0.70 * np.exp(-(d / 0.0009) ** 2) + 0.30 * np.exp(-((abs(d) - 0.0060) / 0.0022) ** 2)))
        q = (along + 0.35 * d) / every + 0.25 * (value(np.stack([along * 40, 0 * d, 0 * d], 1).astype(np.float32), 1, 9) - 0.5)
        s = on * sm(thick / every * 1.25, thick / every * 0.75, abs(q - np.floor(q) - 0.5)) * sm(reach, reach * 0.8, abs(d))
        t.mix(twine * (0.7 + 0.5 * fib[:, None]), 0.92 * s)
        t.h += 0.0011 * s
        t.h -= 0.0007 * on * np.exp(-((abs(d) - reach) / 0.0014) ** 2) * sm(0.25, 0.05, abs(q - np.floor(q) - 0.5))      # the holes pull
    H = p.P.head
    side = np.sign(x)
    front = head & (y < 0.02)
    # the head: one seam over crown and brow down to the nose, another behind each ear
    run = 0.013 + 0.005 * np.sin(z * 38 + 1) + 0.0025 * np.sin(z * 131)
    seam((x - run) * st, head & (z > 1.648) & (front | (N[:, 2] > 0.3) | (y > 0)), (z + 1.4 * (y + 0.05) * (N[:, 2] > 0.7)) * st)
    seam((y - 0.030 - 0.006 * np.sin(z * 40 + side)) * st, head & (ax > 0.055) & (abs(N[:, 0]) > 0.45), z * st, strong=0.9)
    limb = ~head & (ax < e.get("hands", 0.735))
    arm = limb & (ax > 0.215) & (z > 1.2)
    seam((y - H["upperarm_l"][1] - 0.004 * np.sin(x * 22)) * st, arm & (N[:, 2] < -0.35), x * st, 0.011)
    leg = limb & (z < 0.95)
    seam((t.pos[:, 1] - H["calf_l"][1] - 0.006 * np.sin(pz * 15)) * st, leg & (N[:, 0] * np.sign(px) > 0.5), pz * st, 0.011)
    # the covered eye: a hole burnt through, wept brown
    ey, r = EYE_AT, 0.0118
    dx, dz = x - ey[0], (z - ey[1]) * 1.12
    rr = np.hypot(dx, dz)
    d = rr + 0.0050 * (fbm(Q, 150, 3, 214) - 0.5) + 0.0012 * np.sin(np.arctan2(dz, dx) * 5 + 1)
    t.mix("#17120d", 0.75 * front * sm(r + 0.012, r + 0.001, d))
    hole = front * sm(r + 0.0006, r - 0.0010, d)
    t.mix("#060504", hole)
    t.h += front * (0.0014 * np.exp(-((d - r - 0.0022) / 0.0018) ** 2)) - 0.0040 * hole
    run = np.exp(-((x - ey[0] - 0.003 * np.sin(z * 90)) / (0.0045 + 0.006 * value(Q, [160, 160, 25], 215))) ** 2) * front * sm(1.560, 1.655, z) * (z < ey[1])
    t.mix("#1a130d", 0.72 * run * (0.5 + 0.7 * fbm(Q, [240, 240, 26], 3, 216)))
    # the mouth, sewn shut from corner to corner
    m = (z - mouth_line(x)) * st
    on = front * sm(-0.050, -0.046, x) * sm(0.062, 0.058, x) * (y < -0.02)
    gape = 0.0013 + 0.0024 * value(np.stack([x * 130, 0 * x, 0 * x], 1).astype(np.float32), 1, 217)
    t.mix("#15100b", 0.60 * on * np.exp(-(m / 0.0075) ** 2))
    slit = on * sm(gape + 0.0004, gape - 0.0005, abs(m))
    t.mix("#070504", slit)
    t.h -= 0.0030 * slit
    q = (x * st + 0.22 * m) / 0.0098 + 0.32 * (value(np.stack([x * 60, 0 * x, 0 * x], 1).astype(np.float32), 1, 218) - 0.5)
    k = np.floor(q)
    reach = 0.0085 + 0.0060 * np.modf(np.sin(k * 12.9898) * 43758.5)[0].__abs__()
    s = on * sm(0.17, 0.11, abs(q - k - 0.5)) * sm(reach, reach - 0.0008, abs(m))
    t.mix(twine * (0.65 + 0.6 * fib[:, None]), 0.95 * s)
    t.h += 0.0016 * s
    t.h -= on * 0.0011 * np.exp(-((abs(m) - reach) / 0.0016) ** 2) * sm(0.35, 0.1, abs(q - k - 0.5))
    t.h += on * 0.0010 * np.cos(2 * np.pi * q) * np.exp(-(m / 0.016) ** 2) * (1 - slit)      # drawn together between the stitches
    # gathered at the neck
    neck = head * sm(1.590, 1.535, z)
    t.h += 0.0016 * neck * np.sin(np.arctan2(y - 0.01, x) * 26 + 2.5 * np.sin(z * 50))
    # hands of hazel twigs
    hand = sm(e.get("hands", 0.735) - 0.012, e.get("hands", 0.735) + 0.004, ax) * ~head
    if (hand > 0).any():
        g, k2 = fbm(Q, [26, 420, 420], 3, 219), fbm(Q, 40, 3, 220)
        bark = lerp(rgb("#1d1812"), rgb("#4b4235"), (0.6 * g + 0.4 * k2)[:, None]) * (0.65 + 0.7 * sm(0.3, 0.7, g))[:, None]
        rib = np.zeros(n, np.float32)
        for f in FINGERS:
            for j in ("01", "02", "03"):
                q0 = p.P.library[f"{f}_{j}_l"]
                rib += np.exp(-(((ax - q0[0]) / 0.0045) ** 2 + ((y - q0[1]) / 0.013) ** 2))
        rib = np.clip(rib, 0, 1)
        lent = sm(0.70, 0.76, value(Q, [260, 90, 90], 221))
        t.mix(bark, hand)
        t.mix("#6c6655", hand * 0.55 * lent)
        t.h = t.h * (1 - hand) + hand * (0.0011 * (g - 0.5) + 0.0016 * rib + 0.0004 * lent)
        t.mul(1 - 0.35 * hand * np.exp(-((rib - 0.45) / 0.2) ** 2))
    t.mul(0.42 + 0.62 * sm(0.12, 0.88, ao))
    lum = (t.col[~(torn > 0)] ** 2.2 * [0.04, 0.56, 0.40]).sum(1).mean()
    t.mask[:] = [np.clip(0.135 * e.get("tone", 1.0) / lum / 6, 0.03, 1), 0, 0, 0.5]
    t.mask[:, 3] = np.clip(0.5 * (0.55 + 0.5 * sm(0.1, 0.9, ao)) * (0.84 + 0.30 * weave), 0, 1)
    t.rough[:] = 0.95
    # the tear: dead skin, the shadow of the edge on it, loose threads across
    if (torn > 0).any():
        k = sm(0.0, 0.035, torn)
        loose = sm(0.30, 0.06, torn) * np.maximum(sm(0.80, 0.90, flat(uu / per * 0.06, np.floor(vv / per * 0.5) * 5.1, 222)), sm(0.82, 0.92, flat(np.floor(uu / per * 0.5) * 5.1, vv / per * 0.06, 223)))
        k = k * (1 - loose)
        t.h += 0.0018 * sm(-0.25, -0.02, torn) * (torn <= 0.02)
        t.mul(1 + 0.35 * np.exp(-((torn + 0.05) / 0.05) ** 2))                        # pale, frayed edge
        dark = 1 - 0.65 * sm(0.20, 0.02, torn)
        t.col += (skin[0] * dark[:, None] - t.col) * k[:, None]
        t.h += (skin[1] - 0.0012 - t.h) * k
        t.rough += (skin[2] - t.rough) * k
        t.mask += (skin[3] - t.mask) * k[:, None]
