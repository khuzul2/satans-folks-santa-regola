"""Fur for the bodies of field.py: painted strands that follow the lie of the coat, and locks as cards that stand out from it."""
from __future__ import annotations

import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "people"))
from noise3 import fbm, value  # noqa: E402

TONES, SHAPES = 4, 3                                          # rows and columns of the cards' strip
STRIP = 0.86                                                  # v from which the cards lie


def unit(a):
    return a / (np.linalg.norm(a, axis=-1, keepdims=True) + 1e-12)


def sm(a, b, x):
    t = np.clip((np.asarray(x, np.float32) - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def rgb(c) -> np.ndarray:
    return np.array([int(c[i:i + 2], 16) for i in (1, 3, 5)], np.float32) / 255 if isinstance(c, str) else np.asarray(c, np.float32)


def cell(tone: int, shape: int) -> tuple:
    """Rectangle (u0, u1, v0, v1) of a card; strands run along u."""
    h, w = (1 - STRIP) / TONES, 1 / SHAPES
    return shape * w + .003, (shape + 1) * w - .003, STRIP + tone * h + .0015, STRIP + (tone + 1) * h - .0015


def drawn(p, d, per_m: float, long: float, seed: int) -> np.ndarray:
    """Noise smeared along `d`: strands of `long` metres."""
    r, n = 0, int(min(np.ceil(long * per_m * 1.15), 24))                         # steps under a cell, or bands show across the strands
    for s in np.linspace(-1, 1, n):
        r = r + value((p + d * (s * long / 2)).astype(np.float32), per_m, seed)
    return r / n


def strands(p, n, d, coarse: float, seed: int = 11) -> tuple:
    """Relief of the painted coat: its height 0..1 in clumps and in hairs, and the slope of the relief across the strands."""
    s = unit(np.cross(n, d))
    bend = (0.0045 * (fbm(p, 60, 2, seed + 5) - .5))[:, None]                    # clumps wander
    d = unit(d + s * bend * 60)
    out, slope = [], 0
    for per_m, long, e, deep in ((250 / coarse, 0.048 * coarse, 0.0012 * coarse, 0.0040 * coarse), (900 / coarse, 0.020 * coarse, 0.0004 * coarse, 0.0009 * coarse)):
        a, b = drawn(p + s * e, d, per_m, long, seed), drawn(p - s * e, d, per_m, long, seed)
        out.append(np.clip(.5 + ((a + b) / 2 - .5) * 3.4, 0, 1))
        slope = slope + (a - b) * 3.4 * deep / (2 * e)
    return out[0], out[1], slope, s


def paint_cards(A, AL, N, O, R, tones: list, seed: int = 5, full: float = 1.0, split: float = 1.25) -> None:
    """Draws the cards of every tone into the strip: `tones` are pairs (dark, light); full: share of the strands; split: how soon a card
    parts into its locks (over 1.25: nearer the root, as long loose hair does)."""
    S = A.shape[0]
    rng = np.random.default_rng(seed)
    top = int(STRIP * S)
    AL[top:] = 0
    for t, (dark, light) in enumerate(tones):
        for k in range(SHAPES):
            u0, u1, v0, v1 = cell(t, k)
            x0, x1, y0, y1 = int(u0 * S), int(u1 * S), int(v0 * S), int(v1 * S)
            W, H = x1 - x0, y1 - y0
            x, yy = np.arange(W, dtype=np.float32) / (W - 1), np.arange(H, dtype=np.float32)[:, None]
            D, C = np.full((H, W), -1, np.float32), np.zeros((H, W, 3), np.float32)
            a, h = np.zeros((H, W), np.float32), np.zeros((H, W), np.float32)
            tips = (np.arange(3 + k) + .5) / (3 + k) + rng.normal(0, .05, 3 + k)       # locks end in points
            ends = rng.uniform(.58, 1.0, 3 + k)
            wave, phase = rng.uniform(.6, 1.6, 3 + k), rng.uniform(0, 6.28, 3 + k)
            for _ in range(int(150 * full * (H / 70) ** .5)):
                c = rng.integers(3 + k)
                r0 = np.clip(tips[c] + rng.normal(0, .17), .03, .97)
                come = np.clip(x * split, 0, 1) ** 1.3
                path = r0 * (1 - come) + (tips[c] + (r0 - tips[c]) * .12) * come + .07 * np.sin(6.283 * wave[c] * x + phase[c]) * x + rng.normal(0, .010) * np.sin(6.283 * rng.uniform(1, 4) * x)
                path = np.clip(path, .02, .98) * H
                L = ends[c] * rng.uniform(.55, 1)
                w = H * .011 * rng.uniform(.6, 1.3) * np.clip((L - x) / .3, 0, 1) ** .7 + .25
                cov = np.clip(w + .5 - abs(yy - path), 0, 1) * (x < L)
                z = rng.random()
                m = (cov > .3) & (z > D)
                col = rgb(dark) + (rgb(light) - rgb(dark)) * rng.beta(1.6, 1.6)
                lit = (.62 + .5 * np.clip(1 - abs(yy - path) / (w + .5), 0, 1)) * (.80 + .20 * sm(0, .35, x)) * (.84 + .28 * z)
                D[m], C[m] = z, (col * lit[..., None])[m]
                h[m] = (z + .5 * np.clip(1 - abs(yy - path) / (w + .5), 0, 1))[m]
                a = np.maximum(a, cov)
            for _ in range(8):                                                    # colour under the clear parts
                for q in (1, -1):
                    dq = np.roll(D, q, 0)
                    m = (D < 0) & (dq >= 0)
                    C[m], D[m] = np.roll(C, q, 0)[m], 0
            C[D < 0] = rgb(dark) * .6
            g = (np.gradient(h, axis=0) * .4).clip(-.9, .9)
            n = unit(np.stack([0 * g, -g, np.ones_like(g)], -1))
            s = np.s_[y0:y1, x0:x1]
            A[s], AL[s], N[s] = (C * 255).clip(0, 255), a * 255, (n * .5 + .5) * 255
            O[s] = ((.74 + .26 * sm(0, .3, x))[None] * (.8 + .2 * np.clip(D, 0, 1)) * 255).astype(np.uint8)
            R[s] = 190


class Locks:
    """Cards rooted on a body."""

    def __init__(self, F, seed: int = 9) -> None:
        self.F, self.rng = F, np.random.default_rng(seed)
        self.V, self.N, self.UV, self.T, self.root, self.count = [], [], [], [], [], 0

    def grow(self, p, n, d, long, wide, lift, tone, segs: int = 3, sag: float = .35) -> None:
        """One lock per row of `p`: along `d`, rising by `lift` (0..1) and falling back on the coat."""
        m, rng, F = len(p), self.rng, self.F
        d = unit(d - n * (d * n).sum(1, keepdims=True))
        s = unit(np.cross(n, d))
        tilt = rng.normal(0, .22, (m, 1))
        s = unit(s + n * tilt)
        go = unit(d + n * lift[:, None])
        at = p - n * .0025
        rows, ups = [at], [n]
        for k in range(1, segs + 1):
            f = k / segs
            go = unit(go + (d - n * .55 * lift[:, None]) * .45 + np.array([0, 0, -sag]) * f)
            at = at + go * (long / segs)[:, None]
            low = .0035 + .010 * f * lift                                         # never into the body
            gap = F.at(at)
            at = at + F.slope(at) * np.clip(low - gap, 0, .02)[:, None]
            rows.append(at)
            ups.append(unit(F.slope(at) * .8 + n * .5))
        cells = np.array([cell(t, k) for t in range(TONES) for k in range(SHAPES)])
        c = cells[tone * SHAPES + rng.integers(0, SHAPES, m)]
        flip = rng.random(m) < .5
        base = self.count
        for k in range(segs + 1):
            f = k / segs
            w = (wide * (1 - .35 * f) / 2)[:, None]
            for e in (-1, 1):
                self.V.append(rows[k] + s * e * w)
                self.N.append(unit(ups[k] + s * e * .35))
                self.UV.append(np.stack([c[:, 0] + (c[:, 1] - c[:, 0]) * f, np.where((e < 0) ^ flip, c[:, 2], c[:, 3])], 1))
                self.root.append(np.arange(m) + sum(len(r) for r in self.roots) if hasattr(self, "roots") else np.arange(m))
        i = np.arange(m)
        for k in range(segs):
            a, b = base + (2 * k) * m + i, base + (2 * k + 1) * m + i
            e, g = base + (2 * k + 2) * m + i, base + (2 * k + 3) * m + i
            t = np.stack([np.stack([a, b, g], 1), np.stack([a, g, e], 1)], 1).reshape(-1, 3)
            self.T.append(t)
        self.count += (segs + 1) * 2 * m
        self.roots = getattr(self, "roots", []) + [p]

    def done(self) -> tuple:
        V, N, UV, T = np.concatenate(self.V), np.concatenate(self.N), np.concatenate(self.UV), np.concatenate(self.T)
        face = np.cross(V[T[:, 1]] - V[T[:, 0]], V[T[:, 2]] - V[T[:, 0]])
        turn = (face * N[T[:, 0]]).sum(1) < 0
        T[turn] = T[turn][:, ::-1]
        return V, N, UV, T, np.concatenate(self.root), np.concatenate(self.roots)
