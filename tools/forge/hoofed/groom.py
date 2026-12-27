"""Coats: long hair and fleece as solid locks. master_skin has no see-through surface, so every lock is a real, tapering, slightly
arched strip that starts under the hide, follows the lie of the coat, sinks with its weight and is held off the body.

The recipe's `coat` block gives length, width and number by region; the lie of the coat is `lie()`.
"""
from __future__ import annotations

import math

import numpy as np
from numba import njit, prange
from scipy.spatial import cKDTree

import sdf
from anatomy import Animal

SEGS = 4


def _ss(a, b, x):
    t = np.clip((np.asarray(x, float) - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


class Regions:
    """Soft masks 0..1 over the body for points P (both halves)."""

    def __init__(self, A: Animal, P) -> None:
        self.A = A
        r, J = A.r, A.J
        q = np.stack((np.abs(P[:, 0]), P[:, 1], P[:, 2]), 1)
        self.q, self.P = q, P
        x, y, z = q.T
        tr = np.array(r["trunk"], float)
        top, bot = np.interp(y, tr[:, 0], tr[:, 1]), np.interp(y, tr[:, 0], tr[:, 2])
        self.h = (z - bot) / np.maximum(top - bot, .02)                           # 0 belly line .. 1 back
        n = np.array(r["neck"], float)
        seg = _along(q, np.stack((np.zeros(len(n)), n[:, 0], n[:, 1]), 1))
        self.neck_t, neck_d, self.neck_v = seg                                     # 0 chest .. 1 poll; distance; height across it
        H = A.H.inv(q) / A.hs
        self.H = H
        self.head = _ss(-.005, .025, H[:, 0] - .75 * np.maximum(0, -(H[:, 2] + .045))) * (H[:, 2] > -.14) * (y > n[-1, 0] - .06) * ((z > n[1, 1]) | (H[:, 0] > .06))
        self.neck = _ss(.18, .38, self.neck_t) * (1 - self.head) * (z > n[0, 1] - .16) * (y > n[0, 0] + .01)
        el, st = J["elbow"], J["stifle"]
        fore_x = _leg(q, (J["shoulder"], el, J["carpus"], J["fetlock_f"], J["hoof_f"]), .062, .046) * (x > .012)
        hind_x = _leg(q, (J["hip"], st, J["hock"], J["fetlock_h"], J["hoof_h"]), .072, .054) * (x > .012)
        self.fore = _ss(el[2] + .06, el[2] - .03, z) * fore_x * (y > -.02)           # the free foreleg
        self.hind = _ss(st[2] + .03, st[2] - .05, z) * hind_x * (y < -.02) * (y < J["stifle"][1] + .075)
        self.thigh = _ss(J["stifle"][1] + .06, J["stifle"][1] - .02, y) * (y < 0) * (1 - self.hind)
        self.breech = _ss(J["hip"][1] - .01, J["pin"][1] + .02, y) * (y < 0) * (z > J["hock"][2] + .05)
        self.shoulder = _ss(.10, .17, y) * (1 - self.neck) * (1 - self.head) * (1 - self.fore)
        t = np.array(r["tail_body"], float)
        tt, td, _ = _along(q, np.stack((np.zeros(len(t)), t[:, 0], t[:, 1]), 1))
        self.tail = ((td < .035) & (tt > .06) & (y < t[0, 0])).astype(float)
        self.tail_t = tt
        self.leg_z = z
        self.trunk = np.clip(1 - self.neck - self.head - self.fore - self.hind - self.tail, 0, 1)


def _leg(q, joints, far, near):
    """1 close to the line of a leg at the height of each point, 0 beside it: a belly that hangs low is no leg."""
    z = np.array([j[2] for j in joints])[::-1]
    cx, cy = (np.interp(q[:, 2], z, np.array([j[a] for j in joints])[::-1]) for a in (0, 1))
    return np.maximum(_ss(far, near, np.hypot((q[:, 0] - cx) * .8, q[:, 1] - cy)), q[:, 2] < joints[2][2] + .03)


def _along(q, path):
    best = np.full(len(q), 1e9)
    t_out, v_out = np.zeros(len(q)), np.zeros(len(q))
    L = np.r_[0, np.cumsum(np.linalg.norm(np.diff(path, axis=0), axis=1))]
    for i in range(len(path) - 1):
        a, b = path[i], path[i + 1]
        d = b - a
        h = np.clip((q - a) @ d / (d @ d), 0, 1)
        c = a + h[:, None] * d
        dist = np.linalg.norm(q - c, axis=1)
        m = dist < best
        best = np.where(m, dist, best)
        t_out = np.where(m, (L[i] + h * np.linalg.norm(d)) / L[-1], t_out)
        up = np.array((0, -d[2], d[1])) / np.linalg.norm(d)
        v_out = np.where(m, (q - c) @ up, v_out)
    return t_out, best, v_out


def lie(A: Animal, P, N, R: Regions):
    """The lie of the coat as unit vectors in the surface."""
    sg = np.where(P[:, 0] >= 0, 1.0, -1.0)
    D = np.zeros_like(P)
    o = np.ones(len(P))
    part = _ss(.05, .0, np.abs(P[:, 0])) * _ss(.75, .95, R.h)
    D += R.trunk[:, None] * np.stack((sg * (.10 + .9 * part), -.24 * o - .12 * _ss(.5, 1, R.h), -1.0 * o + .4 * part), 1)
    ax = A.H.s
    n = np.array(A.r["neck"], float)
    way = np.array((0, n[0, 0] - n[-1, 0], n[0, 1] - n[-1, 1]))
    way /= np.linalg.norm(way)
    np_part = _ss(.03, .0, np.abs(P[:, 0])) * (R.neck_v > 0)
    D += R.neck[:, None] * (way * 1.3 + np.stack((sg * (.22 + .8 * np_part), 0 * o, -.22 * o), 1))
    D += R.fore[:, None] * np.array((0, -.12, -1.0)) + R.hind[:, None] * np.array((0, -.10, -1.0))
    D += (R.breech * .8 * R.trunk)[:, None] * np.array((0, .25, -.6))
    D += (R.trunk * _ss(-.55, -.9, N[:, 2]))[:, None] * np.stack((sg * .30, -.45 * o, -.2 * o), 1)
    # the face: from the nose backwards, round the eye; the brow falls forward from the poll
    q = R.q
    e = q - A.eye_c
    de = np.linalg.norm(e, axis=1, keepdims=True)
    face = -ax[None] * 1.0 + np.stack((sg * .25, 0 * o, -.15 * o), 1)
    round_eye = e / np.maximum(de, 1e-6) * np.stack((sg, o, o), 1)
    w = np.exp(-(de / (.020 * A.hs)) ** 2)
    face = face * (1 - w) + round_eye * w
    brow = _ss(.055, .035, R.H[:, 0]) * _ss(.02, .035, R.H[:, 2])
    face = face * (1 - brow[:, None]) + (ax * .8 + np.stack((sg * .35, 0 * o, 0 * o), 1)) * brow[:, None]
    D += R.head[:, None] * face
    ear0, ear1 = np.asarray(A.ear_path[0]), np.asarray(A.ear_path[-1])
    ea = (ear1 - ear0) / np.linalg.norm(ear1 - ear0)
    de = np.min(np.linalg.norm(q[:, None] - np.array(A.ear_path)[None], axis=2), 1)
    ew = _ss(.032, .022, de) * ((q - ear0) @ ea > .012)
    D = D * (1 - ew[:, None]) + np.stack((sg * ea[0], ea[1] * o, ea[2] * o), 1) * ew[:, None]
    t = np.array(A.r["tail_body"], float)
    tw = np.array((0, t[-1, 0] - t[0, 0], t[-1, 1] - t[0, 1]))
    D = D * (1 - R.tail[:, None]) + (tw / np.linalg.norm(tw)) * R.tail[:, None]
    D -= N * (D * N).sum(1, keepdims=True)
    return D / np.maximum(np.linalg.norm(D, axis=1, keepdims=True), 1e-9)


def field(c: dict, R: Regions, key: str):
    """A value per point from the region table of the recipe: {"trunk": [[h, value], ...], "neck": [[t, v]...], "breech": v ...}."""
    t = c[key]
    val = np.zeros(len(R.P))

    def lut(q, x):
        q = np.array(q, float)
        return np.interp(x, q[:, 0], q[:, 1])

    val += R.trunk * lut(t["trunk"], R.h)
    val += R.neck * (lut(t["neck"], R.neck_t) * np.where(R.neck_v > 0, 1.0, t.get("throat", 1.0)))
    y = R.q[:, 1]
    if "along" in t:                                                              # front to back along the trunk
        val *= np.where(R.trunk > 0.01, 1 + R.trunk * (lut(t["along"], y) - 1), 1.0)
    val = val * (1 - R.breech) + R.breech * t.get("breech", 0.0)
    val += R.fore * lut(t["fore"], R.leg_z) + R.hind * lut(t["hind"], R.leg_z)
    val = val * (1 - R.tail) + R.tail * t.get("tail", 0.0)
    H = R.H
    face = np.zeros(len(val))
    if "poll" in t:                                                               # the tuft between horns and ears
        w = _ss(.062, .040, H[:, 0]) * _ss(.010, .026, H[:, 2]) * (H[:, 1] < .036)
        face = np.maximum(face, w * t["poll"])
    if "cheek" in t:
        w = _ss(.075, .050, H[:, 0]) * _ss(.0, -.03, H[:, 2]) 
        face = np.maximum(face, w * t["cheek"])
    if "beard" in t:
        w = (H[:, 0] > .150) * (H[:, 0] < .205) * (H[:, 2] < -.036) * (H[:, 1] < .013)
        face = np.maximum(face, w * t["beard"])
    ear = np.array(R.A.ear_path)
    on_ear = np.min(np.linalg.norm(R.q[:, None] - ear[None, 2:], axis=2), 1) < .030
    bald = _ss(.085, .115, H[:, 0]) * (H[:, 2] > -.16) if "beard" not in t else 0.0       # the muzzle, whatever the masks beside it say
    return np.where(on_ear, 0.0, (val * (1 - R.head) + R.head * face) * (1 - bald))


@njit(cache=True)
def _march(p, d, n0, L, nd, pr, clear, grav, wave, phase, stiff, out, nout, segs):
    """One lock: its middle line out[segs + 1] and the surface normal along it."""
    step = L / segs
    x, y, z = p[0] - n0[0] * .003, p[1] - n0[1] * .003, p[2] - n0[2] * .003
    out[0, 0], out[0, 1], out[0, 2] = x, y, z
    nout[0] = n0
    dx, dy, dz = d[0], d[1], d[2]
    h = .003
    for i in range(1, segs + 1):
        t = i / segs
        dz -= grav * (.35 + t)
        q = 1.0 / math.sqrt(dx * dx + dy * dy + dz * dz)
        dx, dy, dz = dx * q, dy * q, dz * q
        x += dx * step
        y += dy * step
        z += dz * step
        # sideways wave
        want = clear * min(1.0, t * 2.2)
        gx = gy = gz = 0.0
        for _ in range(4):
            s = sdf.eval_point(x, y, z, nd, pr)
            gx = sdf.eval_point(x + h, y, z, nd, pr) - sdf.eval_point(x - h, y, z, nd, pr)
            gy = sdf.eval_point(x, y + h, z, nd, pr) - sdf.eval_point(x, y - h, z, nd, pr)
            gz = sdf.eval_point(x, y, z + h, nd, pr) - sdf.eval_point(x, y, z - h, nd, pr)
            m = math.sqrt(gx * gx + gy * gy + gz * gz) + 1e-12
            gx, gy, gz = gx / m, gy / m, gz / m
            if s >= want:
                break
            k = (want - s)
            x += gx * k
            y += gy * k
            z += gz * k
        ddx, ddy, ddz = x - out[i - 1, 0], y - out[i - 1, 1], z - out[i - 1, 2]
        m = math.sqrt(ddx * ddx + ddy * ddy + ddz * ddz) + 1e-12
        dx = dx * stiff + (1 - stiff) * ddx / m
        dy = dy * stiff + (1 - stiff) * ddy / m
        dz = dz * stiff + (1 - stiff) * ddz / m
        out[i, 0], out[i, 1], out[i, 2] = x, y, z
        nout[i, 0], nout[i, 1], nout[i, 2] = gx, gy, gz


@njit(parallel=True, cache=True)
def march_all(P, D, N, L, nd, pr, clear, grav, wave, phase, stiff, segs):
    out = np.empty((len(P), segs + 1, 3))
    nout = np.empty((len(P), segs + 1, 3))
    for i in prange(len(P)):
        _march(P[i], D[i], N[i], L[i], nd, pr, clear[i], grav[i], wave[i], phase[i], stiff[i], out[i], nout[i], segs)
    return out, nout


def scatter(P, F, weight, n, rng):
    """n points on the mesh, spread evenly for their weight (dart throwing over a dense draw)."""
    a = np.linalg.norm(np.cross(P[F[:, 1]] - P[F[:, 0]], P[F[:, 2]] - P[F[:, 0]]), axis=1) * .5
    w = weight[F].mean(1) * a
    if w.sum() <= 0:
        return np.zeros((0, 3)), np.zeros(0, int), np.zeros((0, 3))
    m = n * 14
    f = rng.choice(len(F), m, p=w / w.sum())
    u = rng.random((m, 2))
    u = np.where(u.sum(1, keepdims=True) > 1, 1 - u, u)
    b = np.stack((1 - u.sum(1), u[:, 0], u[:, 1]), 1)
    p = (P[F[f]] * b[:, :, None]).sum(1)
    dens = (weight[F[f]] * b).sum(1)
    rad = 1.0 / np.sqrt(np.maximum(dens, 1e-6))
    lo, hi = 0.0, 1.0
    total = w.sum()
    tree = cKDTree(p)
    best = None
    scale = math.sqrt(total / n) * .80
    for _ in range(12):
        r = rad * scale
        alive = np.ones(m, bool)
        pick = []
        for i in range(m):
            if not alive[i]:
                continue
            pick.append(i)
            if len(pick) > n * 1.3:
                break
            alive[tree.query_ball_point(p[i], r[i])] = False
        if len(pick) < n * .97:
            scale *= .95
        elif len(pick) > n * 1.03:
            scale *= 1.05
        else:
            best = pick
            break
        best = pick
    best = np.array(best[:n])
    return p[best], f[best], b[best]


class Locks:
    """Strips as one triangle list with uv, a tint, a shading normal and the body point each one hangs on."""

    def __init__(self) -> None:
        self.v, self.f, self.uv, self.col, self.n, self.root, self.t, self.kind = [], [], [], [], [], [], [], []
        self.count = 0

    def add(self, C, Nn, w, tile, tone, root, arch, split, both, kind, root_dark, bulge=.28):
        """C: middle line; Nn: normals; w: half width along it; tile: (u0, u1, v0, v1) with v0 at the root."""
        k = len(C)
        base = self.count
        u0, u1, v0, v1 = tile
        T = np.gradient(C, axis=0)
        T /= np.maximum(np.linalg.norm(T, axis=1, keepdims=True), 1e-9)
        S = np.cross(T, Nn)
        S /= np.maximum(np.linalg.norm(S, axis=1, keepdims=True), 1e-9)
        Up = np.cross(S, T)
        rows = []
        for i in range(k - 1):
            t = i / (k - 1)
            for j, a in enumerate((-1.0, 0.0, 1.0)):
                p = C[i] + S[i] * w[i] * a + Up[i] * arch * w[i] * (1.0 if a == 0 else -.25)
                nn = Nn[i] * .85 + Up[i] * .35 + S[i] * a * bulge
                self._push(p, nn, (u0 + (u1 - u0) * (a * .5 + .5), v0 + (v1 - v0) * t), tone * (root_dark + (1 - root_dark) * min(1, t * 2.0 + .1)), root, t, kind)
        for i in range(k - 2):
            a = base + i * 3
            for j in (0, 1):
                self.f += [(a + j, a + j + 1, a + j + 4), (a + j, a + j + 4, a + j + 3)]
        a = base + (k - 2) * 3
        if split > 0:
            for s, e in ((-1.0, 0), (1.0, 1)):
                ln = 1.0 - (.28 if (s > 0) == (split > 1) else 0.0)
                p = C[k - 2] + (C[-1] - C[k - 2]) * ln + S[-1] * s * w[k - 2] * .72
                self._push(p, Nn[-1], (u0 + (u1 - u0) * (.25 + .5 * e), v1), tone, root, 1.0, kind)
                self.f.append((a + e, a + e + 1, self.count - 1))
        else:
            self._push(C[-1], Nn[-1], ((u0 + u1) * .5, v1), tone, root, 1.0, kind)
            self.f += [(a, a + 1, self.count - 1), (a + 1, a + 2, self.count - 1)]
        if both:
            m = self.count - base
            off = m
            fs = [q for q in self.f if q[0] >= base]
            for i in range(m):
                self._push(self.v[base + i], -np.asarray(self.n[base + i]), self.uv[base + i], np.asarray(self.col[base + i]) * .55, root, self.t[base + i], kind)
            self.f += [(q[2] + off, q[1] + off, q[0] + off) for q in fs]

    def _push(self, p, n, uv, col, root, t, kind):
        self.v.append(p)
        self.n.append(n / max(np.linalg.norm(n), 1e-9))
        self.uv.append(uv)
        self.col.append(col)
        self.root.append(root)
        self.t.append(t)
        self.kind.append(kind)
        self.count += 1

    def arrays(self):
        return {k: np.array(getattr(self, k)) for k in ("v", "f", "uv", "col", "n", "root", "t", "kind")}


def face_out(L: dict):
    """Turn every strip triangle to the side its shading normal shows."""
    v, f, n = L["v"], L["f"], L["n"]
    g = np.cross(v[f[:, 1]] - v[f[:, 0]], v[f[:, 2]] - v[f[:, 0]])
    flip = (g * n[f].mean(1)).sum(1) < 0
    L["f"] = f.copy()
    L["f"][flip] = f[flip][:, ::-1]
    return L


HAIR, SKIRT, BEARD, TAIL, HEAD = 0, 1, 2, 3, 4


def grow(A: Animal, P, F, N, count: int, segs: int, wide: float, seed: int, tiles, cls_of, off: float = 0.0):
    """The coat of one level of detail: `count` locks, `wide` times the recipe's width, `segs` pieces each."""
    c = A.r["coat"]
    rng = np.random.default_rng(seed)
    nd, pr = A.B.field()
    R = Regions(A, P)
    length = field(c, R, "length")
    dens = np.where(length > .012, field(c, R, "density"), 0.0)
    p, f, b = scatter(P, F, dens, count, rng)
    n = (N[F[f]] * b[:, :, None]).sum(1)
    n /= np.linalg.norm(n, axis=1, keepdims=True)
    # upper rows lie over lower ones: sort does not matter for solid strips, only the distance to the hide does
    R2 = Regions(A, p)
    L = field(c, R2, "length") * rng.normal(1.0, c.get("uneven", .18), len(p)).clip(.55, 1.6)
    D = lie(A, p, n, R2)
    side = np.cross(D, n)
    H = R2.H
    beard = (R2.head > .5) & (H[:, 2] < -.034) & (H[:, 0] > .13)
    down = np.stack((rng.normal(0, .10, len(p)), rng.normal(-.12, .12, len(p)), -np.ones(len(p))), 1)
    D = np.where(beard[:, None], down, D)
    D = D + side * rng.normal(0, c.get("stray", .22), len(p))[:, None] + n * (rng.uniform(*c.get("lift", (.05, .35)), len(p)) * ~beard)[:, None]
    D /= np.linalg.norm(D, axis=1, keepdims=True)
    clear = rng.uniform(*c["clear"], len(p)) * np.clip(L / .07, .35, 1.3) + off
    grav = np.full(len(p), c.get("gravity", .35)) * (1 - R2.tail * .8) * (1 - R2.neck * .7)    # along the neck it stays combed when the head goes down
    clear = np.where(beard, .001, clear)
    zero = np.zeros(len(p))
    C, Nn = march_all(p, D, n, L, nd, pr, clear, grav, zero, zero, np.full(len(p), c.get("stiff", .45)), segs)
    if c.get("wave"):
        amp, freq = c["wave"]
        t = np.linspace(0, 1, segs + 1)
        T = np.gradient(C, axis=1)
        S = np.cross(T, Nn)
        S /= np.maximum(np.linalg.norm(S, axis=2, keepdims=True), 1e-9)
        ph = rng.uniform(0, 2 * math.pi, len(p))
        C = C + S * (np.sin(ph[:, None] + 2 * math.pi * freq * t[None] * (L / .08)[:, None]) * t[None] ** .7 * amp)[:, :, None]
    W = field(c, R2, "width") * wide * rng.uniform(.75, 1.25, len(p)) * .5
    shape = np.interp(np.linspace(0, 1, segs + 1), *np.array(c["taper"], float).T)
    cls = cls_of(R2, p, rng)
    tone = np.clip(rng.normal(1.0, c.get("tone", .13), len(p)), .6, 1.0 / .72) * .72
    # soil: low locks, the breech and here and there a whole patch are caked with mud; it greys towards the tips
    from paint import fbm
    s = c.get("soil", {"amount": 0.0})
    low = _ss(s.get("from", .45), s.get("to", .05), R2.h) * R2.trunk + (R2.fore + R2.hind) * .8 + R2.breech * _ss(.75, .35, R2.h) * .7
    dirt = np.clip(low * .75 + _ss(.50, .72, fbm(p, 7.0, 51, 3)) * .8 + rng.normal(0, .14, len(p)), 0, 1) * s["amount"] * (1 - R2.head)
    tint = 1 - dirt[:, None] * (1 - np.array(s.get("tint", (.50, .42, .34))))
    out = Locks()
    for i in range(len(p)):
        tile = tiles(int(cls[i]), int(rng.integers(0, 1 << 30)))
        kind = BEARD if beard[i] else TAIL if R2.tail[i] > .5 else HEAD if R2.head[i] > .5 else HAIR
        tip_free = sdf.eval_point(*C[i, -1], nd, pr) > .022
        low = R2.trunk[i] > .5 and R2.h[i] < .45 and abs(p[i, 1] - .0) < .30
        if kind == HAIR and low:
            kind = SKIRT
        both = kind in (BEARD, TAIL) or (kind == SKIRT and C[i, -1, 2] < C[i, 0, 2] - .02 and R2.h[i] < .28) or (tip_free and R2.breech[i] > .4)
        sp = rng.random()
        out.add(C[i], Nn[i], W[i] * shape, tile, tone[i] * tint[i], i, c.get("arch", .35), 1 + int(sp < .3) if sp < c.get("split", .55) else 0,
                both and c.get("both", True), kind, c.get("root_dark", .55), c.get("bulge", .28))
    a = out.arrays()
    a["p"], a["pf"], a["pb"] = p, f, b
    return face_out(a)
