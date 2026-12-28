"""What the mare wears: her coat painted hair by hair, mane, forelock, tail and feather as cards of long hair, and the rope halter.
Everything here is in metres, in the forge's axes (X her left, Y forward, Z up). The cards and the way they are drawn come from
tools/forge/beasts/coat.py, which made the wolf's fur.
"""
from __future__ import annotations

import math
import sys
from pathlib import Path

import numpy as np
from scipy.ndimage import distance_transform_edt
from scipy.spatial import cKDTree

import groom
import mesh
import sdf

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "beasts"))
import coat  # noqa: E402
from animal import raster  # noqa: E402
from coat import rgb, sm, unit  # noqa: E402
from noise3 import fbm, value  # noqa: E402

BODY_TOP = 0.790                                              # v up to which the body lies; then small things, then the cards
ROPE, EYE_L, EYE_R, LID, BIND = (0.02, 0.800, 0.30, 0.012), (0.36, 0.796, 0.056, 0.056), (0.44, 0.796, 0.056, 0.056), (0.52, 0.800, 0.06, 0.030), (0.62, 0.800, 0.20, 0.020)
CARDS = [("#161617", "#343333"), ("#242324", "#524e49"), ("#3a3835", "#767169"), ("#55514a", "#948d80")]      # mane and tail: an old grey's mixed hair


class Field:
    """The body as other parts of the forge ask for it: distance, way out, shade."""

    def __init__(self, A) -> None:
        self.A, self.u = A, A.unit
        self.nd, self.pr = A.B.field()

    def at(self, p):
        return sdf.evaluate(np.ascontiguousarray(p, np.float64) / self.u, self.nd, self.pr).astype(float) * self.u

    def slope(self, p, h=.004):
        return sdf.gradient(np.ascontiguousarray(p, np.float64) / self.u, self.nd, self.pr, h / self.u).astype(float)

    def shade(self, p, n):
        ao = np.ones(len(p))
        for d in (.008, .02, .05, .10, .18):
            ao *= np.clip(.55 + .45 * self.at(p + n * d) / d, .25, 1.0) ** .8
        return np.clip(ao, 0, 1)


# ---------------------------------------------------------------------------------------------- long hair
class Hair:
    """Rows of cards that start under the skin, bend with their weight and lie on the body."""

    def __init__(self, F: Field, seed: int = 3) -> None:
        self.F, self.rng = F, np.random.default_rng(seed)
        self.V, self.N, self.UV, self.T, self.t, self.root, self.kind, self.n = [], [], [], [], [], [], [], 0

    def fall(self, p, d, up, long, wide, tone, kind: str, segs: int, heavy: float, clear, stiff: float = .55, wave: float = .012, taper: float = .55, root: float = .55, bunch: float = 1.0) -> None:
        """p: roots; d: first way; up: the side the card shows; clear: how far off the body it lies; root, taper: the share of its width
        at either end; bunch: over 1, the first segments are the shorter ones, for hair that turns over soon after its root."""
        m, rng, F = len(p), self.rng, self.F
        long, wide, clear = (np.broadcast_to(np.asarray(q, float), (m,)) for q in (long, wide, clear))
        d, at = unit(np.asarray(d, float)), np.asarray(p, float).copy()
        ph, fr = rng.uniform(0, 6.28, m), rng.uniform(.6, 1.7, m)
        C, U = [at], [unit(np.asarray(up, float))]
        s_ = np.linspace(0, 1, segs + 1) ** bunch
        for k in range(1, segs + 1):
            f = s_[k]
            step = (s_[k] - s_[k - 1]) * segs
            d = unit(d + np.array((0, 0, -heavy)) * (.4 + f) * step ** .5)
            new = at + d * (long * step / segs)[:, None]
            for _ in range(3):
                gap, g = F.at(new), F.slope(new)
                new = new + g * np.clip(clear * min(1.0, f * 2.5) - gap, 0, .05)[:, None]
            near = sm(.09, .02, F.at(new))[:, None]
            way = unit(new - at)
            d = unit(d * stiff + way * (1 - stiff))
            U.append(unit(F.slope(new) * near + U[-1] * (1 - near) + U[0] * .15))
            C.append(new)
            at = new
        C, U = np.stack(C, 1), np.stack(U, 1)
        if segs > 3:                                                               # hair has no corners
            for _ in range(3):
                C[:, 1:-1] = .25 * C[:, :-2] + .5 * C[:, 1:-1] + .25 * C[:, 2:]
                U[:, 1:-1] = unit(.25 * U[:, :-2] + .5 * U[:, 1:-1] + .25 * U[:, 2:])
            for k in range(1, segs + 1):
                C[:, k] += F.slope(C[:, k]) * np.clip(clear * .5 * min(1.0, s_[k] * 2.5) - F.at(C[:, k]), 0, .05)[:, None]
        go = unit(np.gradient(C, axis=1))
        S = unit(np.cross(U, go))
        C = C + S * (np.sin(ph[:, None] + 6.28 * fr[:, None] * s_[None]) * s_[None] ** 1.2 * wave)[..., None]
        tilt = rng.normal(0, .30, (m, 1, 1))
        S = unit(S + U * tilt)
        W = wide[:, None] * np.interp(s_, [0, .12, .6, 1], [root, 1, .9, taper])[None] / 2
        cells = np.array([[coat.cell(t, k) for k in range(coat.SHAPES)] for t in range(coat.TONES)])
        c = cells[tone, rng.integers(0, coat.SHAPES, m)]
        flip = rng.random(m) < .5
        i0 = self.n
        for k in range(segs + 1):
            for e in (-1, 1):
                self.V.append(C[:, k] + S[:, k] * (e * W[:, k])[:, None])
                self.N.append(unit(U[:, k] + S[:, k] * e * .45))
                self.UV.append(np.stack([c[:, 0] + (c[:, 1] - c[:, 0]) * s_[k], np.where((e < 0) ^ flip, c[:, 2], c[:, 3])], 1))
                self.t.append(np.full(m, s_[k]))
                self.root.append(p)
                self.kind.append(np.full(m, kind, "U8"))
        i = np.arange(m)
        for k in range(segs):
            a, b, e, g = (i0 + q * m + i for q in (2 * k, 2 * k + 1, 2 * k + 2, 2 * k + 3))
            self.T.append(np.stack([np.stack([a, b, g], 1), np.stack([a, g, e], 1)], 1).reshape(-1, 3))
        self.n += 2 * (segs + 1) * m

    def done(self) -> dict:
        V, N, T = np.concatenate(self.V), np.concatenate(self.N), np.concatenate(self.T)
        g = np.cross(V[T[:, 1]] - V[T[:, 0]], V[T[:, 2]] - V[T[:, 0]])
        turn = (g * N[T].mean(1)).sum(1) < 0
        T[turn] = T[turn][:, ::-1]
        return {"P": V, "N": N, "T": T, "uv": np.concatenate(self.UV), "t": np.concatenate(self.t), "root": np.concatenate(self.root), "kind": np.concatenate(self.kind)}


def grow(A, F: Field, share: float, wide: float, few: float = 1.0, seed: int = 3) -> dict:
    """All the long hair; share: of the number of cards; few: of their segments."""
    H, rng = Hair(F, seed), np.random.default_rng(seed + 40)
    segs = lambda n: max(2, int(round(n * few)))
    num = lambda n: max(4, int(n * share))
    # ---- mane: parted untidily, most of it to her right
    line = A.crest()
    for count, thick, up, stick in ((350, (.016, .034), (.05, .55), 0.0), (150, (.009, .018), (.15, 1.0), .3), (170, (.012, .024), (1.2, 2.6), 1.0)):      # locks; loose strands; short new hair that stands
        m = num(count)
        s = np.sort(np.r_[rng.uniform(.13, .995, m - m // 6), rng.uniform(.80, 1.0, m // 6)])
        p = np.stack([np.interp(s, np.linspace(0, 1, 60), line[:, k]) for k in range(3)], 1)
        side = np.where(rng.random(m) < (.84 if stick < 1 else .6), -1.0, 1.0)
        p[:, 0] = side * rng.uniform(-.006 if stick < 1 else 0, .017, m)
        for _ in range(4):
            p = p - F.slope(p) * (F.at(p) + .010)[:, None]
        back = unit(np.gradient(line, axis=0))[np.clip((s * 59).astype(int), 0, 59)]
        d = np.stack((side * rng.uniform(.5, 1.1, m), 0 * s, rng.uniform(*up, m)), 1) - back * rng.uniform(-.25, .55, m)[:, None]
        long = np.interp(s, [.13, .30, .60, .85, 1.0], [.15, .27, .37, .34, .24]) * rng.uniform(.55, 1.18, m)
        if stick == 1.0:
            long = rng.uniform(.030, .075, m)
        tone = np.clip(np.round(rng.normal(1.15 - .5 * (stick == 1.0), .85, m)), 0, 3).astype(int)
        H.fall(p, d, np.stack((side, 0 * s, .6 + 0 * s), 1), long, rng.uniform(*thick, m) * wide, tone, "mane", segs(10 if stick == 0 else 7 if stick < 1 else 3), .55 if stick < 1 else .25, rng.uniform(.004, .026, m), .5, .014 if stick < 1 else .004,
               .5, .30, 1.5 if stick < 1 else 1.0)
    # ---- forelock, over the brow and half over the eyes
    fr, m = A.HM, num(52)
    a, b = rng.uniform(-.030, .030, m), rng.uniform(-.015, .045, m)
    p = np.stack([fr(q, r, .095) for q, r in zip(b, a)])
    for _ in range(5):
        p = p - F.slope(p) * (F.at(p) + .004)[:, None]
    d = np.stack([fr.way(1.0, r * 14 + e, .55) for r, e in zip(a, rng.normal(0, .25, m))])
    H.fall(p, d, np.tile(fr.way(0, 0, 1), (m, 1)), rng.uniform(.15, .31, m), rng.uniform(.012, .034, m) * wide, np.clip(np.round(rng.normal(1.2, .8, m)), 0, 3).astype(int), "fore", segs(6), .30,
           rng.uniform(.005, .022, m), .6, .010, .5, .30, 1.3)
    # ---- tail
    dock = np.array([(0, q[0], q[1]) for q in A.m["tail_body"]])
    rad = np.array([q[2] for q in A.m["tail_body"]])
    m = num(230)
    s = rng.uniform(.10, 1.0, m) ** .85
    c = np.stack([np.interp(s, np.linspace(0, 1, 4), dock[:, k]) for k in range(3)], 1)
    way = unit(np.stack([np.interp(s, np.linspace(0, 1, 4), np.gradient(dock, axis=0)[:, k]) for k in range(3)], 1))
    an = rng.uniform(-math.pi, math.pi, m)
    out = np.stack((np.sin(an), 0 * an, 0 * an), 1) + np.cross(way, (1.0, 0, 0)) * np.where(np.cross(way, (1.0, 0, 0))[:, 1:2] < 0, 1, -1) * np.cos(an)[:, None]
    p = c + out * (np.interp(s, np.linspace(0, 1, 4), rad) * .7)[:, None]
    long = np.interp(s, [.1, .5, 1], [.62, .74, .66]) * rng.uniform(.55, 1.12, m)
    H.fall(p, way * 1.0 + out * .32 * rng.uniform(.4, 1.3, (m, 1)), out + np.array((0, -.25, 0)), long, rng.uniform(.026, .062, m) * wide, np.clip(np.round(rng.normal(1.0, .85, m)), 0, 3).astype(int), "tail", segs(9), .20,
           rng.uniform(.006, .03, m), .75, .022, .35, .35)
    # ---- feather behind the fetlocks, and long winter hair under jaw and belly
    for leg, k in (("fetlock_f", "pastern_f"), ("fetlock_h", "pastern_h")):
        fe, pa = A.M[leg], A.M[k]
        m = num(120)
        z = rng.uniform(-.055, .15, m)
        cen = np.stack([fe + (pa - fe) * np.clip(-q / .08, 0, 1) + np.array((0, 0, max(q, 0))) for q in z])
        an = rng.normal(0, .95, m)                                              # round the back of the leg
        way = np.stack((np.sin(an), -np.cos(an), 0 * an), 1)
        p = cen + way * .09
        for _ in range(8):
            p = p - F.slope(p) * (F.at(p) + .003)[:, None]
        out = F.slope(p)
        ok = (p[:, 2] > .088) & (out[:, 1] < .35) & (np.abs(F.at(p) + .003) < .004)                              # none on the hoof or in front
        p, out, z, m = p[ok], out[ok], z[ok], int(ok.sum())
        flip = np.where((rng.random(m) < .5)[:, None], 1.0, np.array((-1.0, 1.0, 1.0)))
        p, out = p * flip, out * flip
        long = np.interp(z, [-.055, 0, .06, .15], [.055, .085, .080, .045]) * rng.uniform(.7, 1.3, m)
        H.fall(p, out * .55 + np.array((0, -.25, -.8)), out, long, rng.uniform(.018, .032, m) * wide, np.clip(np.round(rng.normal(.7, .7, m)), 0, 3).astype(int), "body", segs(3), .5, .003, .6, .004)
    m = num(150)
    q = rng.uniform(.10, .50, m)
    p = np.stack([fr(a, b, -.30) for a, b in zip(q, rng.uniform(-.045, .045, m))])
    for _ in range(12):
        p = p - F.slope(p) * (F.at(p) + .002)[:, None] * .9
    H.fall(p, F.slope(p) * .5 - fr.s * .9, F.slope(p), rng.uniform(.022, .052, m), rng.uniform(.014, .024, m) * wide, rng.integers(1, 4, m), "body", 2, .35, .002, .6, .002)
    m = num(300)
    y = rng.uniform(-.40, .70, m)
    p = np.stack((rng.normal(0, .10, m), y, .55 + 0 * y), 1)
    for _ in range(16):
        p = p - F.slope(p) * (F.at(p) + .002)[:, None] * .9
    n = F.slope(p)
    ok = (p[:, 2] > .66) & (n[:, 2] < -.25) & (np.abs(F.at(p) + .002) < .004)
    p, n, m = p[ok], n[ok], int(ok.sum())
    H.fall(p, n * rng.uniform(.05, .32, (m, 1)) + np.array((0, -1.0, -.1)) + rng.normal(0, .22, (m, 3)), n, rng.uniform(.018, .058, m), rng.uniform(.008, .020, m) * wide, rng.integers(2, 4, m), "body", 2, .25, .003, .6, .003, .6, .5)
    return H.done()


# ---------------------------------------------------------------------------------------------- the halter
def ropes(A, F: Field, sides: int = 6, step: float = .016) -> dict:
    """A knotted rope halter: noseband, cheek pieces, headpiece behind the ears and a hanging end."""
    fr = A.HM
    r = .0085

    def on_skin(q):
        q = np.asarray(q, float).copy()
        for _ in range(14):
            q = q - F.slope(q) * (F.at(q) - r * .75)[:, None] * .9
        return q

    def ring(s0, tilt, v0, wide, high):
        a = np.linspace(0, 2 * math.pi, 40, endpoint=False)
        return np.array([fr(s0 + tilt * math.sin(q), wide * math.cos(q), v0 + high * math.sin(q)) for q in a])

    lines = [(on_skin(ring(.385, .010, -.035, .12, .14)), True, r)]
    half = np.array([(.385, .10, -.050), (.30, .11, -.078), (.20, .13, -.090), (.11, .13, -.060), (.045, .12, .00), (.005, .10, .060), (-.020, .05, .105), (-.025, 0, .120)])
    over = np.concatenate((half, half[-2::-1] * np.array((1, -1, 1))))
    over = on_skin(_even(np.array([fr(*q) for q in over]), step))                    # up one cheek, behind the ears and down the other
    for _ in range(60):                                                              # drawn tight, but never into the skin
        over[1:-1] += .5 * ((over[:-2] + over[2:]) / 2 - over[1:-1])
        over[1:-1] += F.slope(over[1:-1]) * np.clip(r * .7 - F.at(over[1:-1]), 0, .02)[:, None]
    lines.append((_even(over, step), False, r))
    for s in (1, -1):
        knot = on_skin(np.array([fr(.385, .10 * s, -.050)]))[0]
        lines.append((knot + np.array([(0, .012, .012), (.008 * s, -.010, .008), (.004 * s, -.012, -.010), (.010 * s, .010, -.012), (0, .012, .010)]), False, r * 1.05))
    chin = on_skin(np.array([fr(.392, 0, -.20)]))[0]
    lead = chin + np.array([(0, 0, 0), (.004, .004, -.05), (.010, .002, -.14), (.006, -.006, -.25), (.012, .004, -.36), (.004, .010, -.46), (.010, .006, -.54)])
    lines.append((_even(lead, step * 1.6), False, r))
    lines.append((chin + np.array([(.012, 0, -.004), (0, .012, -.012), (-.012, 0, -.018), (0, -.012, -.024), (.010, 0, -.030)]), False, r * 1.1))
    P, N, UV, T, hang, k0 = [], [], [], [], [], 0
    for i, (q, closed, rad) in enumerate(lines):
        n = len(q)
        go = unit(np.roll(q, -1, 0) - np.roll(q, 1, 0)) if closed else unit(np.gradient(q, axis=0))
        out = F.slope(q)
        a = unit(out - go * (out * go).sum(1, keepdims=True))
        b = np.cross(go, a)
        along = np.r_[0, np.cumsum(np.linalg.norm(np.diff(q, axis=0), axis=1))]
        rows = n + 1 if closed else n
        for j in range(rows):
            at = j % n
            s = along[j] if j < n else along[-1] + np.linalg.norm(q[0] - q[-1])
            for c in range(sides + 1):
                w = 2 * math.pi * c / sides
                way = a[at] * math.cos(w) + b[at] * math.sin(w)
                fray = 1.0 + (.5 if i == len(lines) - 2 and j == rows - 1 else 0)
                P.append(q[at] + way * rad * fray)
                N.append(way)
                UV.append((ROPE[0] + ROPE[2] * ((s / .30) % 1.0 if False else min(s / 1.3, 1.0)), ROPE[1] + ROPE[3] * c / sides))
                hang.append(np.clip((s - .01) / .25, 0, 1) if i == len(lines) - 2 else 0.0)
        for j in range(rows - 1):
            for c in range(sides):
                e, g = k0 + j * (sides + 1) + c, k0 + (j + 1) * (sides + 1) + c
                T += [(e, e + 1, g + 1), (e, g + 1, g)]
        k0 += rows * (sides + 1)
    P, N, T = np.array(P), np.array(N), np.array(T)
    g = np.cross(P[T[:, 1]] - P[T[:, 0]], P[T[:, 2]] - P[T[:, 0]])
    turn = (g * N[T].mean(1)).sum(1) < 0
    T[turn] = T[turn][:, ::-1]
    return {"P": P, "N": N, "T": T, "uv": np.array(UV), "hang": np.array(hang)}


def _even(q, step):
    """A smooth line through the points with even steps."""
    from scipy.interpolate import CubicSpline
    s = np.r_[0, np.cumsum(np.linalg.norm(np.diff(q, axis=0), axis=1))]
    n = max(int(s[-1] / step), 3)
    return CubicSpline(s, q)(np.linspace(0, s[-1], n))


# ---------------------------------------------------------------------------------------------- paint
class Paint:
    """The mare's maps: albedo with the cards' alpha, normal, roughness, shade and class (film_skin.gdshader)."""

    def __init__(self, A, F: Field, fine: tuple, seed: int = 21) -> None:
        self.A, self.F = A, F
        self.P, T = fine
        self.Nf, self.tree = mesh.normals(self.P, T), cKDTree(self.P)
        self.line = A.crest()
        self.line = self.line[self.line[:, 1] > self.line[6, 1]]
        self.near = cKDTree(self.line)
        rng = np.random.default_rng(seed)
        q = self.P[rng.choice(len(self.P), 60000)]
        keep, grid = [], cKDTree(q)
        alive = np.ones(len(q), bool)
        for i in range(len(q)):                                                    # middles of the dapples
            if alive[i]:
                keep.append(i)
                alive[grid.query_ball_point(q[i], .040 * rng.uniform(.75, 1.45))] = False
        self.dots, self.size = cKDTree(q[keep]), rng.uniform(.75, 1.25, len(keep))

    def normal(self, p):
        d, i = self.tree.query(p, 4, workers=-1)
        w = 1 / (d + 1e-4) ** 1.5
        return unit((self.Nf[i] * w[..., None]).sum(1))

    def skin(self, p, n):
        A, u = self.A, self.A.unit
        R = groom.Regions(A, p / u)
        H = R.H * groom_head(A)                                                    # along the head in metres: s, side, up
        d = groom.lie(A, p / u, n, R)
        x, y, z = np.abs(p[:, 0]), p[:, 1], p[:, 2]
        q, n4, d4 = p.astype(np.float32), n.astype(np.float32), d.astype(np.float32)
        leg = np.clip(R.fore + R.hind, 0, 1)
        face = R.head
        short = np.clip(face + leg, 0, 1)
        big, hair, slope, side = (np.zeros(len(p), np.float32) for _ in range(3)), None, None, np.zeros((len(p), 3), np.float32)
        big, hair, slope = big
        for coarse, seed, much, share in ((.95, 11, .55, 1 - short), (.60, 31, .45, short)):
            on = share > .01
            if on.any():
                a, b, c, side[on] = coat.strands(q[on], n4[on], d4[on], coarse, seed)
                for to, v in ((big, a), (hair, b), (slope, c * much)):
                    to[on] += v * share[on]
        wide, mid = fbm(q, 5.5, 3, 3), fbm(q, 24, 3, 5)
        # ---- grey, dappled on rump, flank and shoulder; dark points
        far, k = self.dots.query(p + (np.stack([value(q, 34, s) for s in (1, 2, 3)], 1) - .5) * .030, workers=-1)
        spot = sm(.034, .006, far / self.size[k] + .016 * (hair - .5)) * sm(.18, .62, fbm(q, 8.5, 2, 51) + .25 * wide)        # round, soft, and gone in places
        where = np.clip(R.trunk * sm(1.02, .75, R.h) * (.35 + 1.1 * wide) + .5 * R.neck * sm(.7, .2, R.neck_t), 0, 1) * (1 - leg) * (1 - face)
        t = 1.72 + .75 * (wide - .5) + .35 * (mid - .5)
        t = t + where * (.95 * spot - .52)
        t = t - 1.5 * sm(.055, .018, np.linalg.norm(p - self.line[self.near.query(p, workers=-1)[1]], axis=1) - .5 * .02 * mid)          # the mane's roots
        t = t - .55 * R.neck * sm(.0, .05, R.neck_v) - .35 * R.trunk * sm(.86, 1.0, R.h)              # darker crest and back
        t = t + .30 * R.trunk * sm(.30, .05, R.h)
        low = sm(.78, .36, z) * leg
        t = t * (1 - low) + low * (.45 + .5 * (mid - .5) + .35 * sm(.30, .12, z) * 0)
        t = t * (1 - face) + face * (1.95 + .5 * (wide - .5) - .55 * sm(.12, .02, H[:, 0]) - .55 * sm(.16, .24, np.abs(H[:, 0] - .30)) * 0 - .35 * sm(.0, -.05, H[:, 2]) * sm(.34, .12, H[:, 0]))
        t = t + (big - .5) * .85 + (hair - .5) * .75
        ramp = np.stack([rgb(c) for c in ("#232325", "#48484a", "#76746f", "#a09c94")])
        i = np.clip(np.floor(t), 0, 2).astype(int)
        f = np.clip(t - i, 0, 1)[:, None]
        col = ramp[i] * (1 - f) + ramp[i + 1] * f
        col = col * (.70 + .32 * big + .22 * hair)[:, None]
        fleck = sm(.80, .86, value(q, 165, 9)) * sm(.35, .62, fbm(q, 9, 2, 14)) * (1 - low) * (.6 + .4 * face)           # flea-bitten with age
        col = col + (rgb("#3b3029") - col) * (.75 * fleck)[:, None]
        ao = .30 + .70 * self.F.shade(p, n)
        rough = np.full(len(p), .88, np.float32) - .06 * hair
        bump = np.zeros(len(p), np.float32)
        # ---- worn places: collar, girth, withers, hips; scabs in them, white hairs round them, whip marks on the rump
        bald = np.zeros(len(p))
        for c, r in (((.215, .575, 1.19), .060), ((.205, .610, 1.09), .040), ((.03, .47, 1.505), .055), ((.255, -.345, 1.372), .034), ((.175, -.735, 1.215), .030), ((.245, .20, .86), .036)):
            e = np.sqrt((x - c[0]) ** 2 + ((y - c[1]) * .8) ** 2 + ((z - c[2]) * .7) ** 2) / r + 1.0 * (fbm(q, 42, 3, 7) - .5)
            bald = np.maximum(bald, sm(1.10, .78, e))
            white = sm(1.75, 1.15, e) * (1 - sm(1.10, .85, e)) * sm(.45, .60, value(q, 120, 17) * .5 + hair * .5)
            col = col + (rgb("#b3aea4") * (.8 + .3 * hair)[:, None] - col) * (.55 * white)[:, None]
        for a, b, w in (((.20, -.30, 1.40), (.255, -.58, 1.20), .0042), ((.16, -.38, 1.45), (.25, -.66, 1.13), .0034), ((-.20, -.42, 1.41), (-.25, -.60, 1.15), .0040)):
            a, b = np.array(a), np.array(b)
            k = np.clip((p - a) @ (b - a) / ((b - a) @ (b - a)), 0, 1)
            e = np.linalg.norm(p - (a + k[:, None] * (b - a)) + (fbm(q, 14, 2, 19) - .5)[:, None] * .03, axis=1)
            mark = np.exp(-(e / w / 1.6) ** 2) * sm(0, .08, k) * sm(1, .9, k) * R.trunk
            col = col + (rgb("#8d857b") - col) * (.65 * mark)[:, None]
            slope = slope * (1 - .8 * mark)
        hide = rgb("#4c4644") * (.8 + .4 * fbm(q, 300, 2, 4))[:, None]
        hide = hide + (rgb("#2b1f1c") - hide) * (.85 * sm(.56, .68, fbm(q, 110, 2, 13)))[:, None]
        col, slope, rough = col + (hide - col) * bald[:, None], slope * (1 - .85 * bald), rough - .22 * bald
        # ---- bare skin: muzzle, lips, round the eyes, in the ears, under the tail
        e = np.linalg.norm(R.q - A.eye_c, axis=1) / A.eye_r
        lids = sm(1.95, 1.35, e + .5 * (mid - .5)) * face
        muzzle = sm(.470, .560, H[:, 0] + .10 * (mid - .5) + .05 * (wide - .5)) * face
        mouth = np.exp(-((H[:, 2] - np.interp(H[:, 0], [.46, .50, .545, .58, .612], [-.076, -.079, -.082, -.083, -.082])) / .0052) ** 2) * sm(.450, .475, H[:, 0]) * face
        in_nose = np.clip(-self.F.at(p + n * .010) / .008, 0, 1) * face * sm(.44, .49, H[:, 0])
        ear = np.array(A.ear_path)
        ea = ear[-1] - ear[0]
        de = np.min(np.linalg.norm(R.q[:, None] - ear[None], axis=2), 1) * u
        along = (R.q - ear[0]) @ ea / (ea @ ea)
        ear_ = sm(.062, .048, de) * sm(.02, .12, along)
        nn = n * np.stack((np.where(p[:, 0] >= 0, 1.0, -1.0), np.ones(len(p)), np.ones(len(p))), 1)
        cup = ear_ * sm(.10, .50, nn @ A.ear_open)
        col = col * (1 - .35 * ear_ * sm(.75, 1.0, along))[:, None]
        dark = rgb("#2b2827") * (.75 + .5 * fbm(q, 260, 2, 5))[:, None]
        pink = rgb("#6b5350") * (.8 + .4 * fbm(q, 200, 2, 6))[:, None]
        soft = dark + (pink - dark) * (sm(.60, .72, fbm(q, 22, 3, 8)) * .8 * (H[:, 0] > .4))[:, None]          # an old muzzle loses its black in blots
        bare = np.clip(np.maximum.reduce([lids, muzzle * .92, mouth, in_nose]), 0, 1)
        col = col + (soft - col) * bare[:, None]
        col = col * (1 - .85 * np.maximum(in_nose, mouth * .8))[:, None]
        col = col + (rgb("#37302d") * (.5 + .7 * hair)[:, None] - col) * (.75 * cup)[:, None]
        slope = slope * (1 - .72 * bare)
        rough = rough + (.52 + .2 * mid - rough) * bare
        # ---- hooves: split, ringed, dull
        top = A.M["pastern_f"][2] - .006
        hoof = sm(top + .004, top - .006, z + (mid - .5) * .010)
        grain, on = np.zeros(len(q), np.float32), hoof > 0
        if on.any():
            grain[on] = np.clip(.5 + (coat.drawn(q[on], np.tile(np.array((0, .5, -.85), np.float32), (int(on.sum()), 1)), 420, .05, 17) - .5) * 3, 0, 1)
        rings = .5 + .5 * np.sin(z * 520 + 5 * (value(q, 18, 23) - .5))
        horn = rgb("#3b3630") * (.55 + .55 * grain + .20 * rings)[:, None]
        horn = horn * (1 - .55 * sm(.70, .80, value(q * np.array((1, 1, .12), np.float32), 95, 29)) * sm(.06, .01, z))[:, None]
        col, rough, slope = col + (horn - col) * hoof[:, None], rough + (.70 - rough) * hoof, slope * (1 - hoof)
        # ---- road mud: caked to the knees, splashed up belly and thighs in drops; dung on hocks and buttocks
        rag = .5 * fbm(q, 13, 4, 33) + .3 * fbm(q, 70, 3, 34) + .2 * hair                                       # the hair breaks its edge
        cake = sm(.44, .62, rag + .62 * sm(.62, .05, z) - .30) * sm(.95, .55, z)
        drops = np.zeros(len(p), np.float32)
        for f, seed, much in ((46, 35, .040), (95, 36, .020), (190, 37, .0)):                                     # each finer than the last and more of them
            v = value(q + (np.stack([value(q, f * 1.7, 60 + c) for c in range(3)], 1) - .5) * (.9 / f), f, seed)
            drops = np.maximum(drops, sm(.815, .87, v + .20 * sm(1.0, .45, z) - .06 - much))
        splash = drops * sm(1.30, .80, z) * (1 - face) * sm(.25, .55, fbm(q, 6, 2, 38) + .35 * sm(1.0, .5, z))
        mud = np.clip(np.maximum(cake * (.72 + .28 * mid), splash * .62), 0, 1) * (1 - .3 * hoof)
        wet = rgb("#332c25") * (.72 + .55 * fbm(q, 210, 3, 37))[:, None]
        wet = wet + (rgb("#554c43") * (.8 + .3 * hair)[:, None] - wet) * (.7 * sm(.42, .66, fbm(q, 38, 4, 39)))[:, None]                 # dried paler in places
        col, rough, slope = col + (wet - col) * mud[:, None], rough + (.93 - rough) * mud, slope * (1 - .55 * mud)
        run = q * np.array((1, 1, .40), np.float32)                                                        # it dries in runs down the hair
        clot = .52 * fbm(run, 17, 4, 43) + .26 * fbm(run, 85, 3, 44) + .24 * hair
        dung = sm(.555, .625, clot + .06 * sm(1.25, .95, z)) * np.clip(R.breech + R.hind * sm(.45, .60, z) * sm(.80, .68, z), 0, 1) * sm(-.52, -.60, y)
        muck = rgb("#2f281d") * (.65 + .5 * hair + .35 * fbm(q, 120, 2, 46))[:, None]
        col, rough, slope = col + (muck - col) * (.80 * dung)[:, None], rough + (.95 - rough) * dung, slope * (1 - .4 * dung)
        e = .003                                                                    # the cakes stand out a little
        g = np.stack([fbm(q + np.eye(3, dtype=np.float32)[k] * e, 60, 2, 45) - fbm(q - np.eye(3, dtype=np.float32)[k] * e, 60, 2, 45) for k in range(3)], 1) / (2 * e)
        g = g - n * (g * n).sum(1, keepdims=True)
        out = unit(n + side * (-slope)[:, None].clip(-1.0, 1.0) - g * (.0045 * np.maximum(mud, dung))[:, None])
        del bump
        kls = np.zeros((len(p), 4), np.float32)
        kls[:, 0], kls[:, 3] = .35, .5
        return col, rough, ao * (.82 + .18 * big), kls, out

    def maps(self, body: dict, S: int, log) -> dict:
        """body: P, N, T, uv (per corner) and tan (per corner, with its sign) of the finest hide."""
        A = np.zeros((S, S, 3), np.uint8)
        A[:] = 60
        AL, N = np.full((S, S), 255, np.uint8), np.zeros((S, S, 3), np.uint8)
        N[:] = (128, 128, 255)
        R, O, K = np.full((S, S), 220, np.uint8), np.full((S, S), 255, np.uint8), np.zeros((S, S, 4), np.uint8)
        done = np.zeros((S, S), bool)
        T = body["T"]
        y, x, v = raster(body["uv"], np.concatenate([body["P"][T], body["N"][T], body["tan"]], 2), S)
        log(f"{len(y)} texels")
        for c in np.array_split(np.argsort((x // 64) * 100000 + y // 64), max(1, len(y) // 500000)):
            yy, xx, w = y[c], x[c], v[c]
            p, n, t = w[:, :3].astype(np.float64), unit(w[:, 3:6].astype(np.float64)), unit(w[:, 6:9].astype(np.float64))
            b = np.cross(n, t) * np.sign(w[:, 9:])
            col, rough, ao, kls, out = self.skin(p, self.normal(p))
            A[yy, xx], R[yy, xx], O[yy, xx], K[yy, xx] = (col * 255).clip(0, 255), (rough * 255).clip(0, 255), (ao * 255).clip(0, 255), (kls * 255).clip(0, 255)
            f = np.stack([(out * t).sum(1), (out * b).sum(1), (out * n).sum(1).clip(.15)], 1)
            N[yy, xx] = (unit(f) * .5 + .5) * 255
        done[y, x] = True
        far, (iy, ix) = distance_transform_edt(~done, return_indices=True)
        y, x = np.nonzero((far > 0) & (far < 9 * S / 2048))
        for a in (A, N, R, O, K):
            a[y, x] = a[iy[y, x], ix[y, x]]
        self._small(A, N, R, K, S)
        K[int(coat.STRIP * S):] = (89, 0, 0, 128)
        coat.paint_cards(A, AL, N, O, R, CARDS, full=.66, split=2.6)
        return {"A": A, "AL": AL, "N": N, "R": R, "O": O, "K": K}

    def _small(self, A, N, R, K, S) -> None:
        """Rope, eyes and lids in their own corners of the sheet."""
        def box(at, pad=3):
            x0, y0, x1, y1 = int(at[0] * S) - pad, int(at[1] * S) - pad, int((at[0] + at[2]) * S) + pad, int((at[1] + at[3]) * S) + pad
            yy, xx = np.mgrid[y0:y1, x0:x1]
            return np.s_[y0:y1, x0:x1], ((xx + .5) / S - at[0]) / at[2], ((yy + .5) / S - at[1]) / at[3]

        s, a, b = box(ROPE)
        lay = (a * 1.3 / .030 + b * 1.0) % 1.0                                       # three strands laid round each other
        f = np.stack([a.ravel() * 1.3, b.ravel() * .05, 0 * a.ravel()], 1).astype(np.float32)
        fibre = value(f, np.array((900, 3500, 1), np.float32), 3).reshape(a.shape)
        dirt = fbm(f, 14, 3, 5).reshape(a.shape)
        h = np.sin(lay * math.pi)
        A[s] = (rgb("#5b5040") * (.30 + .60 * h + .35 * (fibre - .5))[..., None] * (.55 + .9 * dirt)[..., None] * 255).clip(0, 255)
        N[s] = (unit(np.stack([-np.cos(lay * math.pi) * .8, -np.cos(lay * math.pi) * .5, np.ones_like(h)], -1) * .5) * .5 + .5) * 255
        R[s], K[s] = 235, (89, 0, 0, 128)
        for at, blind in ((EYE_L, False), (EYE_R, True)):
            s, a, b = box(at)
            u, v = (a - .5) * 2, (b - .5) * 2
            r, an = np.hypot(u, v), np.arctan2(v, u)
            f = np.stack([an.ravel() * 9, r.ravel() * 3, 0 * r.ravel()], 1).astype(np.float32)
            fib = value(f, 1.0, 7).reshape(a.shape)
            iris = rgb("#2f2117") * (.6 + .8 * fib)[..., None]
            pup = sm(1.12, .90, ((np.abs(u) / .36) ** 3 + (np.abs(v) / .15) ** 3) ** (1 / 3))
            col = iris * (1 - pup)[..., None] + rgb("#050506") * pup[..., None]
            col = col + (rgb("#3a2f2a") - col) * sm(.58, .66, r)[..., None]
            col = col * (1 - .8 * np.exp(-((r - .60) / .05) ** 2))[..., None]
            if blind:                                                              # clouded over: grey milk with a scar across
                g = np.stack([u.ravel(), v.ravel(), 0 * u.ravel()], 1).astype(np.float32)
                cloud = fbm(g, 2.6, 4, 9).reshape(a.shape)
                milk = rgb("#73787a") * (.50 + .72 * cloud)[..., None] * (1 - .38 * pup)[..., None]         # the pupil still shows through
                milk = milk + (rgb("#9a9c97") - milk) * (sm(.10, .03, np.abs(v + .10 + .22 * u + .05 * np.sin(u * 7))) * sm(.75, .45, r) * .7)[..., None]
                col = col + (milk - col) * (sm(.78, .55, r) * (.80 + .20 * (1 - pup)))[..., None]
            A[s], R[s], K[s] = (col * 255).clip(0, 255), 60 if not blind else 88, (0, 0, 0, 0)
            N[s] = (128, 128, 255)
        s, a, b = box(LID)
        f = np.stack([a.ravel() * .06, b.ravel() * .04, 0 * a.ravel()], 1).astype(np.float32)
        A[s] = (rgb("#2b2726") * (.6 + .8 * value(f, 700, 3).reshape(a.shape))[..., None] * 255).clip(0, 255)
        R[s], K[s] = 150, (89, 0, 0, 128)


def groom_head(A) -> float:
    """`Regions.H` measures a head in heads of a goat: metres for one of them."""
    return A.hs * A.unit
