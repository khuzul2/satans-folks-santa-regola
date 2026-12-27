"""Textures of the hoofed animals, all computed here (no photo, no picture from anywhere): the hide (short hair combed along the lie of
the coat, bare skin, horn, hoof, eye, mud) and the sheet of hair or wool strands the locks are cut from."""
from __future__ import annotations

import math

import numpy as np
from numba import njit, prange
from scipy.ndimage import distance_transform_edt, gaussian_filter, map_coordinates

import sdf
from groom import Regions, _ss, lie

HIDE_SCALE = 0.895                                            # the body's islands; the rest of the sheet holds horn, eye and lid
HORN_AT, EYE_AT, LID_AT = (0.905, 0.12, 0.09, 0.86), (0.905, 0.005, 0.09, 0.09), (0.80, 0.005, 0.09, 0.05)
HAIR_COLS, HAIR_ROWS = 8, 4


# ---------------------------------------------------------------------------------------------- noise
@njit(cache=True, fastmath=True)
def _h(x, y, z, s):
    n = (x * 374761393 + y * 668265263 + z * 2147483647 + s * 1274126177) & 0xFFFFFFFF
    n = ((n ^ (n >> 13)) * 1274126177) & 0xFFFFFFFF
    n = ((n ^ (n >> 16)) * 2246822519) & 0xFFFFFFFF
    return ((n ^ (n >> 15)) & 0xFFFFFF) / 16777215.0


@njit(cache=True, fastmath=True)
def _noise(x, y, z, s):
    xi, yi, zi = math.floor(x), math.floor(y), math.floor(z)
    fx, fy, fz = x - xi, y - yi, z - zi
    fx, fy, fz = fx * fx * (3 - 2 * fx), fy * fy * (3 - 2 * fy), fz * fz * (3 - 2 * fz)
    X, Y, Z = int(xi), int(yi), int(zi)
    v = 0.0
    for a in range(2):
        wa = fx if a else 1 - fx
        for b in range(2):
            wb = fy if b else 1 - fy
            for c in range(2):
                v += wa * wb * (fz if c else 1 - fz) * _h(X + a, Y + b, Z + c, s)
    return v


@njit(parallel=True, cache=True, fastmath=True)
def noise(P, freq, seed):
    out = np.empty(len(P), np.float32)
    for i in prange(len(P)):
        out[i] = _noise(P[i, 0] * freq + 37.0, P[i, 1] * freq + 91.0, P[i, 2] * freq + 53.0, seed)
    return out


def fbm(P, freq, seed, octaves=4):
    v, a, t = 0.0, 1.0, 0.0
    for k in range(octaves):
        v = v + a * noise(P, freq * 2 ** k, seed + k * 7)
        t += a
        a *= .5
    return v / t


@njit(parallel=True, cache=True, fastmath=True)
def combed(P, D, freq, length, steps, seed):
    """Noise drawn out along D: fine hairs lying in the coat."""
    out = np.empty(len(P), np.float32)
    for i in prange(len(P)):
        s = w = 0.0
        L = length[i]
        for k in range(steps):
            t = (k + .5) / steps - .5
            g = 1.0 - abs(t) * 1.2
            x, y, z = P[i, 0] + D[i, 0] * t * L, P[i, 1] + D[i, 1] * t * L, P[i, 2] + D[i, 2] * t * L
            s += g * _noise(x * freq + 11.0, y * freq + 5.0, z * freq + 3.0, seed)
            w += g
        out[i] = s / w
    return out


# ---------------------------------------------------------------------------------------------- the coat painted on the hide
@njit(parallel=True, cache=True, fastmath=True)
def _staples(P, N, near, root, way, side, up, L, W, rnd, crimp, waves, blunt, thick):
    """The topmost lock over every point: (height 0..1, place along it 0..1, its number, place across it)."""
    n = len(P)
    hgt, al, num, acr = np.zeros(n, np.float32), np.zeros(n, np.float32), np.full(n, -1, np.int64), np.zeros(n, np.float32)
    for i in prange(n):
        best = 0.0
        for q in range(near.shape[1]):
            s = near[i, q]
            dx, dy, dz = P[i, 0] - root[s, 0], P[i, 1] - root[s, 1], P[i, 2] - root[s, 2]
            if N[i, 0] * up[s, 0] + N[i, 1] * up[s, 1] + N[i, 2] * up[s, 2] < .25:
                continue
            a = (dx * way[s, 0] + dy * way[s, 1] + dz * way[s, 2]) / L[s] + .5
            if a <= 0 or a >= 1:
                continue
            if abs(dx * up[s, 0] + dy * up[s, 1] + dz * up[s, 2]) > thick:
                continue
            b = dx * side[s, 0] + dy * side[s, 1] + dz * side[s, 2]
            b -= crimp * W[s] * math.sin(6.2832 * (a * waves + rnd[s])) * min(1.0, a * 3)
            w = W[s] * min(1.0, .45 + a * 3) * (1 - a ** blunt) ** .5
            if abs(b) >= w or w < 1e-6:
                continue
            c = math.sqrt(1 - (b / w) ** 2)
            h = .50 * a + .30 * rnd[s] + .20 * c * min(1.0, a * 4) + .02
            h *= min(1.0, .4 + c * 1.5)
            if h > best:
                best = h
                hgt[i], al[i], num[i], acr[i] = h, a, s, b / w
    return hgt, al, num, acr


def staples(A, S, D, R, spec: dict):
    """Overlapping locks painted on the hide wherever the coat is long, so that what shows between the solid locks is hair too."""
    from scipy.spatial import cKDTree
    rng = np.random.default_rng(spec.get("seed", 23))
    n = int(spec["count"])
    w = S.mpt ** 2
    pick = rng.choice(len(S.P), n * 5, p=w / w.sum(), replace=False)
    root = S.P[pick]
    tree = cKDTree(root)
    area = w.sum()
    rad = math.sqrt(area / n) * .74
    alive, keep = np.ones(len(root), bool), []
    for i, nb in enumerate(tree.query_ball_point(root, rad)):
        if alive[i]:
            keep.append(i)
            alive[nb] = False
    pick = pick[np.array(keep)]
    root, up = S.P[pick], S.N[pick]
    way = D[pick]
    side = np.cross(way, up)
    way = way + side * rng.normal(0, spec.get("stray", .15), len(pick))[:, None]
    way -= up * (way * up).sum(1, keepdims=True)
    way /= np.linalg.norm(way, axis=1, keepdims=True)
    side = np.cross(way, up)
    L = spec["length"] * rng.uniform(.7, 1.3, len(pick))
    W = spec["width"] * .5 * rng.uniform(.7, 1.3, len(pick))
    near = cKDTree(root).query(S.P, k=spec.get("near", 28), workers=-1)[1]
    h, a, s, b = _staples(S.P, S.N, near, root, way, side, up, L, W, rng.random(len(pick)), spec.get("crimp", .3), spec.get("waves", 2.0), spec.get("blunt", 5.0), spec.get("thick", .02))
    tone = np.where(s >= 0, rng.normal(1.0, spec.get("tone", .12), len(pick)).clip(.6, 1.4)[s], .6)
    return h, a, tone, b


# ---------------------------------------------------------------------------------------------- the hide sheet
@njit(cache=True)
def _raster(uv, size):
    tri = np.full((size, size), -1, np.int32)
    ba = np.zeros((size, size, 3), np.float32)
    for f in range(len(uv)):
        x, y = uv[f, :, 0] * size - .5, uv[f, :, 1] * size - .5
        den = (y[1] - y[2]) * (x[0] - x[2]) + (x[2] - x[1]) * (y[0] - y[2])
        if abs(den) < 1e-12:
            continue
        for j in range(max(int(y.min()) - 1, 0), min(int(y.max()) + 2, size)):
            for i in range(max(int(x.min()) - 1, 0), min(int(x.max()) + 2, size)):
                a = ((y[1] - y[2]) * (i - x[2]) + (x[2] - x[1]) * (j - y[2])) / den
                b = ((y[2] - y[0]) * (i - x[2]) + (x[0] - x[2]) * (j - y[2])) / den
                c = 1 - a - b
                e = -.02
                if a >= e and b >= e and c >= e and (tri[j, i] < 0 or min(a, b, c) > ba[j, i].min()):
                    tri[j, i] = f
                    ba[j, i, 0], ba[j, i, 1], ba[j, i, 2] = a, b, c
    return tri, ba


class Sheet:
    """Where every texel of the hide lies on the animal. Row 0 is the bottom (v = 0)."""

    def __init__(self, A, Q, T, uv, N, Tan, sign, size) -> None:
        self.A, self.size = A, size
        self.tri, ba = _raster(uv.astype(np.float64), size)
        self.on = self.tri >= 0
        t, b = self.tri[self.on], ba[self.on][:, :, None].astype(float)
        self.P = (Q[T[t]] * b).sum(1)
        n = (N[T[t]] * b).sum(1)
        self.N = n / np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9)
        tt = (Tan[t] * b).sum(1)
        tt -= self.N * (tt * self.N).sum(1, keepdims=True)
        self.T = tt / np.maximum(np.linalg.norm(tt, axis=1, keepdims=True), 1e-9)
        self.B = np.cross(self.N, self.T) * sign[t][:, None]
        # metres per texel, for turning heights into slopes
        e1, e2 = Q[T[:, 1]] - Q[T[:, 0]], Q[T[:, 2]] - Q[T[:, 0]]
        a3 = np.linalg.norm(np.cross(e1, e2), axis=1)
        d1, d2 = uv[:, 1] - uv[:, 0], uv[:, 2] - uv[:, 0]
        a2 = np.abs(d1[:, 0] * d2[:, 1] - d1[:, 1] * d2[:, 0]) * size * size
        self.mpt = np.sqrt(a3 / np.maximum(a2, 1e-9))[t]
        _, self.fill = distance_transform_edt(~self.on, return_indices=True)

    def image(self, v, bg=0.0):
        v = np.asarray(v)
        im = np.full((self.size, self.size) + v.shape[1:], bg, np.float32)
        im[self.on] = v
        return im[self.fill[0], self.fill[1]]

    def slopes(self, height):
        """Tangent-space slopes of a height in metres."""
        im = self.image(height)
        gy, gx = np.gradient(im)
        return gx[self.on] / self.mpt, gy[self.on] / self.mpt


def hx(h):
    h = h.lstrip("#")
    c = np.array([int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4)])
    return np.where(c <= .04045, c / 12.92, ((c + .055) / 1.055) ** 2.4)


def srgb(c):
    c = np.clip(c, 0, 1)
    return np.where(c <= .0031308, c * 12.92, 1.055 * c ** (1 / 2.4) - .055)


def _mix(a, b, w):
    w = np.asarray(w)[:, None]
    return a * (1 - w) + b * w


def hide(A, S: Sheet, coat: dict, common: dict | None):
    """(albedo linear, normal, rough, ao, height parts) for one coat; `common` carries what every coat shares."""
    nd, pr = A.B.field()
    P, N = S.P, S.N
    if common is None:
        common = _shared(A, S, nd, pr)
    c = common
    R, H = c["R"], c["R"].H
    x = R.q[:, 0]
    big, mid, fur = c["big"], c["mid"], c["fur"]
    col = {k: hx(v) for k, v in coat["colours"].items()}
    o = np.ones((len(P), 1))
    # the coat: back, flank, pale, legs; borders broken by the noise so that no line is drawn
    j = (mid - .5) * .30 + (big - .5) * .35
    base = col["flank"] * o
    base = _mix(base, col["back"], _ss(.82, 1.0, R.h + j * .6) * R.trunk)
    base = _mix(base, col["back"], R.neck * _ss(.0, .04, R.neck_v + j * .05))
    base = _mix(base, col["pale"], _ss(.22, .02, R.h + j) * R.trunk)
    base = _mix(base, col["pale"], R.breech * coat.get("breech_pale", .5) * _ss(.35, .6, mid + .1))
    leg = np.clip(R.fore + R.hind, 0, 1)
    base = _mix(base, col["leg"], leg * _ss(-.1, .5, (1 - _ss(.20, .44, R.leg_z)) + j))
    base = _mix(base, col["leg_front"], leg * _ss(.2, .8, c["front"] + j) * coat.get("leg_stripe", 0.0))
    base = _mix(base, col["tail"], R.tail)
    face = col["face"] * o
    # a pale stripe from the horn past the eye to the corner of the mouth, pale muzzle: the marks of the Alpine breeds
    line = np.interp(H[:, 0], [.02, .06, .10, .15, .19], [.030, .030, .012, -.008, -.020])
    st = np.exp(-((H[:, 2] - line - (mid - .5) * .010) / .0105) ** 2) * _ss(.030, .055, H[:, 0]) * _ss(.012, .022, H[:, 1])
    face = _mix(face, col["pale"], np.clip(st * 1.25, 0, 1) * coat.get("stripe", 0.0))
    face = _mix(face, col["pale"], _ss(.155, .190, H[:, 0] + j * .06) * coat.get("muzzle_pale", 0.0))
    face = _mix(face, col["back"], _ss(.010, .030, H[:, 2] + j * .03) * _ss(.017, .005, H[:, 1]) * coat.get("nose_bridge", .4))
    face = _mix(face, face * .55, c["eye_near"] * .8)
    base = _mix(base, face, R.head)
    base = _mix(base, col["ear"], c["ear"])
    # hair by hair
    v = .52 + .96 * (fur - .5) * 1.9 + .48
    v *= .82 + .36 * mid
    v *= .80 + .40 * c["locks"]
    alb = base * v[:, None]
    if "st" in c:                                                                       # locks where the coat is long
        h, a, tone, _b = c["st"]
        hr = {k: (hx(q[0]), hx(q[1])) for k, q in coat["hair"].items()}
        t = np.clip(a * 1.15 + (mid - .5) * .5, 0, 1)[:, None]
        lay = [hr[k][0] * (1 - t) + hr[k][1] * t for k in ("back", "flank", "pale")]
        cb = A.r["coat"]
        wb = np.maximum(_ss(cb.get("back_from", .9) - .08, cb.get("back_from", .9) + .08, R.h + j * .3) * R.trunk, R.neck * _ss(0, .03, R.neck_v + j * .03))
        wp = _ss(cb.get("pale_to", .08) + .10, cb.get("pale_to", .08) - .04, R.h + j * .3) * R.trunk
        lk = lay[1] * (1 - wb - wp).clip(0, 1)[:, None] + lay[0] * wb[:, None] + lay[2] * wp[:, None]
        lk = lk * (tone * (.34 + .78 * np.clip(h, 0, 1)) * (.70 + .60 * fur) * cb.get("under_shade", .8))[:, None]
        dirt = _ss(.56, .74, c["mudn"] + .10 * a) * coat.get("hair_mud", .35)
        lk = _mix(lk, hx(coat.get("mud_colour", "#3a3128")) * (.6 + .6 * fur)[:, None], dirt)
        alb = _mix(alb, lk, c["under"])
    else:
        alb = _mix(alb, col["flank"] * .20 * o, c["under"] * .72)                       # in the shade of the long hair
    # bare skin
    skin = hx(coat["skin"]) * (.75 + .5 * mid)[:, None]
    alb = _mix(alb, skin, c["bare"])
    alb *= (1 - .9 * c["nostril"])[:, None]
    alb = _mix(alb, hx(coat["ear_in"]) * (.7 + .6 * fur)[:, None], c["ear_in"] * .75)
    alb = _mix(alb, hx(coat["hoof"]) * (.55 + .9 * c["horny"])[:, None], c["hoof"])
    # mud: splashes that thin out up the leg, clots on the hocks and knees, a dirty belly
    mud = hx(coat.get("mud_colour", "#3a3128")) * (.7 + .6 * mid)[:, None]
    m = _ss(.40, .70, c["mudn"] + _ss(.30, .0, P[:, 2]) * .45 + _ss(.13, .02, P[:, 2]) * .30 - .10) * _ss(.42, .20, P[:, 2]) * coat.get("mud", .8)
    alb = _mix(alb, mud, np.clip(m, 0, .9))
    alb *= (.35 + .65 * c["ao"])[:, None]
    rough = np.full(len(P), .86) - .10 * (fur - .5)
    rough = rough * (1 - c["bare"]) + c["bare"] * (.42 + .25 * mid)
    rough = rough * (1 - c["hoof"]) + c["hoof"] * (.62 + .2 * mid)
    rough = np.maximum(rough, m * .95)
    rough = np.where(c["nose"] > .5, .38 + .2 * fur, rough)
    return alb, rough, common


def _shared(A, S, nd, pr):
    P, N = S.P, S.N
    # the fine surface under every texel
    q = P.copy()
    G = sdf.gradient(q, nd, pr, .0010)
    for _ in range(2):
        d = np.clip(sdf.evaluate(q, nd, pr), -.004, .004)
        q = q - G * d[:, None] * .9
        G = sdf.gradient(q, nd, pr, .0010)
    G = G * np.stack((np.ones(len(P)),) * 3, 1)
    G = np.where(((G * N).sum(1) < .15)[:, None], N, G)
    R = Regions(A, P)
    H = R.H
    D = lie(A, P, N, R)
    c = {"R": R}
    c["big"], c["mid"] = fbm(P, 9.0, 3), fbm(P, 38.0, 5)
    ln = np.clip(.012 + .020 * R.trunk + .016 * R.neck - .004 * R.head, .008, .034)
    a = combed(P, D, 1050.0, ln, 18, 11)
    b = .5 + (combed(P, D, 1900.0, ln * .8, 14, 12) - .5) * .8
    a = np.where(R.head > .5, b, a)
    c["fur"] = np.clip(.5 + (a - .5) * 3.0, 0, 1)
    c["locks"] = np.clip(.5 + (combed(P, D, 210.0, ln * 2.2, 14, 13) - .5) * 2.2, 0, 1)
    c["mudn"] = fbm(P, 26.0, 31, 5)
    e = np.linalg.norm(R.q - A.eye_c, axis=1) / A.eye_r
    c["eye_near"] = _ss(1.75, 1.15, e)
    ear = np.array(A.ear_path)
    de = np.min(np.linalg.norm(R.q[:, None] - ear[None], axis=2), 1)
    ea = ear[-1] - ear[0]
    along = (R.q - ear[0]) @ (ea / np.linalg.norm(ea))
    c["ear"] = _ss(.034, .026, de) * _ss(.010, .022, along)
    nn = N * np.stack((np.where(P[:, 0] >= 0, 1.0, -1.0), np.ones(len(P)), np.ones(len(P))), 1)
    c["ear_in"] = c["ear"] * _ss(.15, .55, nn @ A.ear_open) * _ss(1.0, .72, along / np.linalg.norm(ea))
    s = A.r["head"]["sections"][-1][0] / A.hs
    lips = np.exp(-((H[:, 2] - np.interp(H[:, 0], [.15, .20, .23], [-.027, -.0325, -.031])) / .0028) ** 2) * _ss(.145, .165, H[:, 0])
    nose = _ss(.0195, .0145, np.linalg.norm((H - np.array((s - .004, .004, -.012))) * (1.0, 1.0, 1.25), axis=1)) * A.r["head"].get("nose_bare", 1.0)
    c["nose"] = nose
    nl = [f for f in A.r["head"]["forms"] if f.get("note") == "nostril"]
    c["nostril"] = np.zeros(len(P))
    if nl:                                                                              # deep black in the slit, whatever the mesh keeps of it
        a, b = (np.array(q) / A.hs for q in nl[0]["at"])
        t = np.clip(((H - a) @ (b - a)) / ((b - a) @ (b - a)), -.15, 1.25)
        c["nostril"] = _ss(.0046, .0022, np.linalg.norm(H - (a + t[:, None] * (b - a)), axis=1)) * (R.head > .5)
    rim = _ss(1.22, 1.06, e) * (R.head > .5)
    udder = np.zeros(len(P))
    if A.r.get("udder"):
        u = A.r["udder"]
        udder = _ss(1.25, 1.0, np.linalg.norm((R.q - (u[2] * .5, u[0], u[1] - .01)) / (u[2], u[3], u[4]), axis=1)) * (P[:, 2] < u[1])
    inside = np.clip(-sdf.evaluate(P + N * .004, nd, pr) / .003, 0, 1) * (R.head > .5) * _ss(.12, .15, H[:, 0])
    c["bare"] = np.clip(np.maximum.reduce([lips, nose, rim, udder * .8, inside]), 0, 1)
    J = A.J
    hoof = np.maximum(_ss(J["pastern_f"][2] * .86, J["pastern_f"][2] * .70, P[:, 2] + (c["mid"] - .5) * .006), 0)
    c["hoof"] = hoof
    c["horny"] = np.clip(.5 + (combed(P, np.broadcast_to(np.array((0.0, .55, -.8)), P.shape).copy(), 700.0, np.full(len(P), .012), 10, 17) - .5) * 2.2, 0, 1) * .7 + .3 * noise(P * (1, 1, 6.0), 90.0, 19)
    dc = _ss(.010, .004, np.abs(P[:, 2] - J["fetlock_f"][2] + .008)) * (nn[:, 1] < -.3) * _ss(-.013, -.018, np.where(P[:, 1] > 0, P[:, 1] - J["fetlock_f"][1], P[:, 1] - J["fetlock_h"][1]))
    c["hoof"] = np.maximum(c["hoof"], dc)
    c["front"] = _ss(-.2, .7, nn[:, 1])
    ao = np.ones(len(P))
    for d in (.004, .010, .022, .045, .08):
        ao *= np.clip(.55 + .45 * sdf.evaluate(P + N * d, nd, pr) / d, .25, 1.0) ** .8
    c["ao"] = np.clip(ao, 0, 1)
    from groom import field
    cover = field(A.r["coat"], R, "length")
    c["under"] = _ss(*A.r["coat"].get("under_from", (.035, .085)), cover)
    st = A.r["coat"].get("staples")
    if st:
        c["st"] = staples(A, S, D, R, st)
        G = _mix(G, N, c["under"])                                                       # the pads of the fleece are in the mesh, not in the body beneath
        G /= np.linalg.norm(G, axis=1, keepdims=True)
    # heights in metres: hair, clumps, folds of the skin at the throat and above the joints, rings of the hoof
    fold = combed(P, np.cross(N, D), 330.0, np.full(len(P), .03), 10, 23)
    hgt = (c["fur"] - .5) * .0011 * (1 - c["bare"]) * (1 - c["hoof"]) + (c["locks"] - .5) * .0032 * (1 - c["hoof"]) * (1 - c["bare"]) * (1 - .55 * R.head)
    if st:
        hgt = hgt * (1 - .45 * c["under"]) + c["st"][0] * st.get("relief", .004) * c["under"]
    hgt += (fold - .5) * .0026 * (R.neck + .35 * R.head * (H[:, 0] > .1)) + c["hoof"] * (noise(P * (.3, .3, 1.0), 420.0, 29) - .5) * .0011
    hgt += c["bare"] * (fbm(P, 700.0, 41, 2) - .5) * .0008
    gx, gy = S.slopes(hgt)
    n = np.stack(((G * S.T).sum(1), (G * S.B).sum(1), np.maximum((G * N).sum(1), .2)), 1)
    n[:, 0] -= np.clip(gx, -1.2, 1.2)
    n[:, 1] -= np.clip(gy, -1.2, 1.2)
    c["normal"] = n / np.linalg.norm(n, axis=1, keepdims=True)
    return c


def compose(A, S: Sheet, coat: dict, common):
    """The full sheets of one coat as 8-bit images, row 0 at the top: albedo (sRGB), and once for all coats normal, rough, ao."""
    alb, rough, common = hide(A, S, coat, common)
    z = S.size
    im = S.image(alb).astype(np.float32)
    rg = S.image(rough)
    nm = S.image(common["normal"])
    ao = S.image(common["ao"])
    for at, fn in ((HORN_AT, horn_sheet), (EYE_AT, eye_sheet), (LID_AT, lid_sheet)):
        x0, y0, w, h = (int(round(v * z)) for v in at)
        a, r, n = fn(A, coat, h, w)
        pad = 4
        sl = (slice(y0, y0 + h), slice(x0, x0 + w))
        im[sl], rg[sl], nm[sl], ao[sl] = a, r, n, 1.0
        del pad
    out8 = lambda v: (np.clip(v, 0, 1) * 255 + .5).astype(np.uint8)[::-1]
    return {"albedo": out8(srgb(im)), "rough": out8(rg), "normal": out8(nm * .5 + .5), "ao": out8(ao)}, common


def _uvgrid(h, w):
    y, x = np.mgrid[0:h, 0:w]
    return (x + .5) / w, (y + .5) / h


def _slopes(hgt, du, dv):
    gy, gx = np.gradient(hgt)
    n = np.stack((-gx / du, -gy / dv, np.ones_like(hgt)), -1)
    return n / np.linalg.norm(n, axis=-1, keepdims=True)


def horn_sheet(A, coat, h, w):
    u, v = _uvgrid(h, w)
    a = u * 2 * math.pi
    P = np.stack((np.cos(a) * .55, np.sin(a) * .55, v * 6.0), -1).reshape(-1, 3)
    along = combed(P * (1, 1, .10), np.broadcast_to(np.array((0., 0., 1.)), P.shape).copy(), 14.0, np.full(len(P), .10), 8, 3).reshape(h, w)
    n1 = fbm(P, 3.0, 5).reshape(h, w)
    k = A.r.get("horn", {}).get("rings", 9)
    warp = v + (n1 - .5) * .035
    ring = .5 + .5 * np.sin(warp * k * 2 * math.pi + 1.0)
    ring2 = noise(np.stack((warp.ravel() * 95, u.ravel() * 2, u.ravel() * 0), 1), 1.0, 9).reshape(h, w)
    fade = (1 - v ** 2)
    hgt = (ring ** 2 * .0016 + (ring2 - .5) * .0011) * fade + (along - .5) * .0012
    col = hx(coat["horn"]) * (.55 + .5 * _ss(0, .7, v))[..., None]
    col = col * (.62 + .55 * n1 + .35 * (along - .5) + .22 * (ring - .5) * fade)[..., None]
    chips = _ss(.62, .72, fbm(P, 9.0, 21).reshape(h, w)) * .35
    col = col * (1 + chips)[..., None]
    base = _ss(.09, .0, v + (n1 - .5) * .08)[..., None]
    col = col * (1 - base * .6)
    return col, .62 + .22 * n1 - .12 * _ss(.6, 1, v), _slopes(hgt, .10 / w, .36 / h)


def eye_sheet(A, coat, h, w):
    u, v = _uvgrid(h, w)
    x, y = (u - .5) * 2, (v - .5) * 2                                                       # 1 = 62 per cent of a half turn
    r = np.hypot(x, y)
    a = np.arctan2(y, x)
    iris_r = .50
    fib = noise(np.stack(((a * 26).ravel(), (r * 5).ravel(), 0 * r.ravel()), 1), 1.0, 7).reshape(h, w)
    e = coat["eye"]
    iris = hx(e["iris"]) * (.55 + .8 * fib)[..., None] * (1.0 - .45 * _ss(.30, .50, r))[..., None]
    pw, ph = .34, .105
    pup = _ss(1.12, .92, ((np.abs(x) / pw) ** 4 + (np.abs(y) / (ph * (1 - .18 * (x / pw) ** 2))) ** 4) ** .25)
    col = iris * (1 - pup)[..., None] + np.array((.002, .002, .003)) * pup[..., None]
    white = hx(e["white"]) * (.7 + .5 * noise(np.stack((x.ravel() * 9, y.ravel() * 9, 0 * x.ravel()), 1), 1.0, 5).reshape(h, w))[..., None]
    k = _ss(iris_r - .02, iris_r + .03, r)[..., None]
    col = col * (1 - k) + white * k
    col = col * (1 - .75 * np.exp(-((r - iris_r) / .035) ** 2))[..., None]
    n = np.zeros((h, w, 3))
    n[..., 2] = 1
    return col, np.full((h, w), .10), n


def lid_sheet(A, coat, h, w):
    u, v = _uvgrid(h, w)
    P = np.stack((u * .03, v * .02, 0 * u), -1).reshape(-1, 3)
    f = noise(P, 900.0, 3).reshape(h, w)
    c = hx(coat["colours"]["face"]) * (.35 + .45 * f + .35 * v)[..., None]
    fold = np.sin(v * 26) * .5 + .5
    return c, np.full((h, w), .7), _slopes(fold * .0004 + f * .0003, .03 / w, .02 / h)


# ---------------------------------------------------------------------------------------------- the strand sheet
def tile(cls: int, pick: int):
    """(u0, u1, v0, v1) of a strand tile, v0 at the root. Blender's v runs up: row 0 is the top of the picture."""
    c, m = pick % HAIR_COLS, .10 / HAIR_COLS
    if (pick >> 5) & 1:
        u0, u1 = (c + 1) / HAIR_COLS - m, c / HAIR_COLS + m
    else:
        u0, u1 = c / HAIR_COLS + m, (c + 1) / HAIR_COLS - m
    return u0, u1, 1 - (cls + .02) / HAIR_ROWS, 1 - (cls + .98) / HAIR_ROWS


def strands(kind: dict, size: int, seed: int):
    """Height, tone and root-to-tip place of every texel for one row of tiles: hairs side by side, gathered in wisps."""
    rng = np.random.default_rng(seed)
    w, h = size // HAIR_COLS, size // HAIR_ROWS
    ss = 2
    W, Hh = w * ss, h * ss
    t = (np.arange(Hh) + .5) / Hh
    X = np.arange(W) + .5
    hs, ts = [], []
    for c in range(HAIR_COLS):
        z = np.full((Hh, W), -1.0, np.float32)
        tone = np.zeros((Hh, W), np.float32)
        wisps = kind["wisps"]
        cen = (np.arange(wisps) + .5 + rng.normal(0, .18, wisps)) / wisps * W
        ph = rng.uniform(0, 2 * math.pi, wisps)
        wt = rng.uniform(.72, 1.18, wisps)
        for k in range(kind["hairs"]):
            q = int(rng.integers(wisps))
            x0 = cen[q] + rng.normal(0, W / wisps * kind.get("spread", .46))
            pull = kind["gather"] * (t ** 1.4)
            x = x0 * (1 - pull) + (cen[q] + rng.normal(0, W * .006)) * pull
            x = x + kind["crimp"][0] * W * np.sin(ph[q] + 2 * math.pi * kind["crimp"][1] * t + rng.normal(0, .35)) * np.minimum(1, t * 3)
            x = x + W * .015 * np.sin(rng.uniform(0, 6.28) + t * rng.uniform(2, 7)) + rng.normal(0, W * .01)
            r = rng.uniform(*kind["thick"]) * ss
            depth = rng.uniform(0, 1)
            end = 1.0 if rng.random() < .7 else rng.uniform(.55, .98)
            br = wt[q] * rng.uniform(.70, 1.25) * (.55 + .45 * depth)
            lo, hi = max(int(x.min() - r - 1), 0), min(int(x.max() + r + 2), W)
            if lo >= hi:
                continue
            d = np.abs(X[None, lo:hi] - x[:, None]) / (r * (1 - .35 * t))[:, None]
            zz = depth + np.sqrt(np.clip(1 - d * d, 0, 1)) * .22
            hit = (d < 1) & (t[:, None] < end) & (zz > z[:, lo:hi])
            z[:, lo:hi] = np.where(hit, zz, z[:, lo:hi])
            tone[:, lo:hi] = np.where(hit, br, tone[:, lo:hi])
        gap = z < 0
        z[gap] = -.15
        tone[gap] = .16
        edge = np.minimum(X, W - X) / W
        z = z - (.35 * np.clip(1 - edge / .16, 0, 1) ** 2)[None]
        occ = np.clip((z - gaussian_filter(z, (6 * ss, 3 * ss))) * .9 + .82, .30, 1.12)
        hs.append(z.reshape(h, ss, w, ss).mean((1, 3)))
        ts.append((tone * occ).reshape(h, ss, w, ss).mean((1, 3)))
    return np.concatenate(hs, 1), np.concatenate(ts, 1), np.repeat(((np.arange(h) + .5) / h)[:, None], w * HAIR_COLS, 1)


def hair_sheets(A, size: int, coats: dict):
    kinds = A.r["strands"]
    rows = [strands(kinds[min(i, len(kinds) - 1)], size, 100 + i) for i in range(HAIR_ROWS)]
    z = np.concatenate([r[0] for r in rows], 0)
    tone = np.concatenate([r[1] for r in rows], 0)
    along = np.concatenate([r[2] for r in rows], 0)
    gy, gx = np.gradient(gaussian_filter(z, .6))
    k = A.r.get("strand_relief", 3.2)
    n = np.stack((-gx * k, gy * k, np.ones_like(z)), -1)
    n /= np.linalg.norm(n, axis=-1, keepdims=True)
    ao = np.clip(.45 + .75 * (z + .15), .30, 1)
    out8 = lambda v: (np.clip(v, 0, 1) * 255 + .5).astype(np.uint8)
    res = {"normal": out8(n * .5 + .5), "ao": out8(ao)}
    h = size // HAIR_ROWS
    yy, xx = np.mgrid[0:size, 0:size]
    blot = fbm(np.stack((xx.ravel() / 40.0, yy.ravel() / 90.0, 0.0 * xx.ravel()), 1), 1.0, 71, 3).reshape(size, size)
    for name, coat in coats.items():
        im = np.zeros((size, size, 3))
        for i, key in enumerate(("back", "flank", "pale", "beard")):
            c = coat["hair"][key]
            root, tip = hx(c[0]), hx(c[1])
            sl = slice(i * h, (i + 1) * h)
            a = np.clip(along[sl] + (blot[sl] - .5) * .5, 0, 1)[..., None]
            im[sl] = (root * (1 - a) + tip * a) * (tone[sl] * (.8 + .4 * blot[sl]))[..., None]
            d = _ss(.60, .78, blot[sl] + .22 * (a[..., 0] - .5)) * coat.get("hair_mud", .35)
            im[sl] = im[sl] * (1 - d[..., None]) + hx(coat.get("mud_colour", "#3a3128")) * d[..., None] * (.6 + .5 * tone[sl])[..., None]
        res["albedo_" + name] = out8(srgb(im / A.r["coat"].get("tone_mid", .72)))
    return res
