"""The hair of a hide: the picture its locks and its under-fur are drawn into, and the locks themselves as cards that lie on the
draped sheet the way the hair runs. Godot's axes, metres."""
from __future__ import annotations

import sys
from pathlib import Path

import numpy as np
from scipy.ndimage import gaussian_filter
from scipy.spatial import cKDTree

sys.path.append(str(Path(__file__).resolve().parents[1] / "people"))
from noise3 import fbm  # noqa: E402

HIGH, WIDE = 1024, 2048                    # the picture: under-fur on the left half, locks on the right, two columns of eight
ROWS, COLUMNS = 8, 2
TILE = 0.30                                # metres of hide that the under-fur's square covers


def unit(a):
    return a / (np.linalg.norm(a, axis=-1, keepdims=True) + 1e-12)


def cell(k: int) -> tuple:
    """u0, u1, v0, v1 of a lock; its hairs run from u0 (root) to u1 (tip)."""
    c, r = k % COLUMNS, k // COLUMNS
    return .5 + (c + .004) * .5 / COLUMNS, .5 + (c + .996) * .5 / COLUMNS, (r + .03) / ROWS, (r + .97) / ROWS


def under_fur(rng) -> tuple:
    """Value (0..1) and height of the short dense wool below the locks; its square repeats."""
    n = HIGH
    a = 0
    for along, across, part in ((70, 1.1, .45), (40, 3.2, .35), (55, 9, .5)):
        g = gaussian_filter(rng.normal(size=(n, n)).astype(np.float32), (along, across), mode="wrap")
        a = a + part * g / g.std()
    y, x = np.mgrid[0:n, 0:n].astype(np.float32)
    w = [gaussian_filter(rng.normal(size=(n, n)).astype(np.float32), 38, mode="wrap") for _ in range(2)]
    x = (x + w[0] / w[0].std() * 13).astype(int) % n
    y = (y + w[1] / w[1].std() * 9).astype(int) % n
    a = a[y, x]
    return np.clip(.5 + a * .24, 0, 1), a * 1.3


def lock(rng, w: int, h: int) -> tuple:
    """One lock, drawn hair by hair: value, cover and height. Its hairs cling together in wisps, darker between them, or from two
    steps away the lock would look like a leaf; the wisps gather in a few wavy points."""
    x, yy = np.linspace(0, 1, w, dtype=np.float32), np.arange(h, dtype=np.float32)[:, None]
    points = rng.integers(2, 5)
    ends = (np.arange(points) + .5) / points * .66 + .17 + rng.normal(0, .05, points)
    turns, phase, swing = rng.uniform(.6, 1.5, points), rng.uniform(0, 6.28, points), rng.uniform(.05, .13, points)
    deep = np.full((h, w), -1, np.float32)
    value, cover, high = np.zeros((h, w), np.float32), np.zeros((h, w), np.float32), np.zeros((h, w), np.float32)
    wisps = 11
    layer = rng.permutation(wisps) / wisps                                          # which wisp lies on which
    for i in rng.permutation(wisps):
        root = (i + .5) / wisps * .90 + .05 + rng.normal(0, .02)
        c = int(np.argmin(abs(ends - root) + rng.normal(0, .06, points)))
        far = 1.0 if i == int(ends[0] * wisps) else rng.uniform(.48, 1.0)
        come = np.clip(x * 1.1, 0, 1) ** .9
        middle = root * (1 - come) + (ends[c] + (root - ends[c]) * .28) * come + swing[c] * np.sin(6.283 * turns[c] * x + phase[c]) * x
        middle = middle + rng.normal(0, .018) * np.sin(6.283 * rng.uniform(.5, 1.6) * x + rng.uniform(0, 6.28)) * x ** .5
        half = .062 * rng.uniform(.8, 1.25) * np.clip((far - x) / (far * .85), 0, 1) ** .55
        shade = rng.uniform(.62, 1.18)
        for _ in range(15):
            e = rng.uniform(-1, 1)
            path = (middle + half * e + rng.normal(0, .004) * np.sin(6.283 * rng.uniform(1, 3) * x + rng.uniform(0, 6.28))).clip(.012, .988) * h
            end = far * rng.uniform(.72, 1.0)
            thick = h * .0105 * rng.uniform(.7, 1.4) * np.clip((end - x) / .30, 0, 1) ** .6 + .35
            off = abs(yy - path)
            on = np.clip(thick + .5 - off, 0, 1) * (x < end)
            z = layer[i] + rng.random() / wisps
            m = (on > .3) & (z > deep)
            crown = np.clip(1 - off / (thick + .5), 0, 1)
            v = (rng.beta(2, 2) * .34 + .42 + .06 * x) * shade
            lit = (.74 + .34 * crown) * (1 - .52 * e * e) * (.60 + .40 * np.clip(x / .35, 0, 1)) * (.74 + .32 * layer[i])
            deep[m], value[m], high[m] = z, (v * lit)[m], (z * 3 + 2.4 * (1 - e * e) + .5 * crown)[m]
            cover = np.maximum(cover, on)
    for _ in range(10):                                                             # colour under the clear parts
        for q in (1, -1):
            d = np.roll(deep, q, 0)
            m = (deep < 0) & (d >= 0)
            value[m], deep[m] = np.roll(value, q, 0)[m], 0
    value[deep < 0] = value[deep >= 0].mean()
    return value, cover, high


def picture(seed: int = 4) -> tuple:
    """The whole picture: colour with its cover (RGBA) and the normal map, 8 bit."""
    rng = np.random.default_rng(seed)
    val, cov, nor = np.zeros((HIGH, WIDE), np.float32), np.ones((HIGH, WIDE), np.float32), np.zeros((HIGH, WIDE, 3), np.float32)
    nor[..., 2] = 1

    def lean(height, wrap: bool):
        pad = np.pad(height, 1, mode="wrap" if wrap else "edge")
        gx, gy = (pad[1:-1, 2:] - pad[1:-1, :-2]) / 2, (pad[2:, 1:-1] - pad[:-2, 1:-1]) / 2
        return unit(np.stack([-gx * .9, gy * .9, np.ones_like(gx)], -1))            # green upwards, as Godot wants it
    v, h = under_fur(rng)
    val[:, :HIGH], nor[:, :HIGH] = .16 + .52 * v, lean(h, True)
    cov[:, HIGH:] = 0
    for k in range(ROWS * COLUMNS):
        u0, u1, v0, v1 = cell(k)
        s = np.s_[int(v0 * HIGH):int(v1 * HIGH), int(u0 * WIDE):int(u1 * WIDE)]
        a, c, h = lock(rng, s[1].stop - s[1].start, s[0].stop - s[0].start)
        val[s], cov[s], nor[s] = a, c, lean(h, False)
    warm = np.stack([val ** .94, val, val ** 1.10], -1)                              # deep hair is warmer than its pale tips
    rgba = np.concatenate([warm / .80, cov[..., None]], -1)
    return (rgba.clip(0, 1) * 255 + .5).astype(np.uint8), ((nor * .5 + .5).clip(0, 1) * 255 + .5).astype(np.uint8)


class Coat:
    """The locks of one draped hide."""

    def __init__(self, flat: np.ndarray, tris: np.ndarray, lying: np.ndarray, size: float, seed: int) -> None:
        self.p, self.t, self.v, self.size = flat, tris, lying, size
        self.rng = np.random.default_rng(100 + seed)
        a = lying[tris]
        face = np.cross(a[:, 1] - a[:, 0], a[:, 2] - a[:, 0])
        self.area = np.linalg.norm(face, axis=1) / 2
        n = np.zeros_like(lying)
        for k in range(3):
            np.add.at(n, tris[:, k], face)
        self.n = unit(n)
        self.face = unit(face)

    def scatter(self, spacing: float) -> tuple:
        """Roots about `spacing` apart: their triangle and their place in it."""
        want = int(self.area.sum() / (spacing * spacing * .80))
        rng = self.rng
        pick = rng.choice(len(self.t), want * 5, p=self.area / self.area.sum())
        b = rng.dirichlet((1, 1, 1), len(pick))
        flat = (self.p[self.t[pick]] * b[..., None]).sum(1) * self.size
        keep, near = np.ones(len(pick), bool), cKDTree(flat)
        for i, found in enumerate(near.query_ball_point(flat, spacing * .80)):
            if keep[i]:
                keep[[j for j in found if j > i]] = False
        return pick[keep], b[keep]

    def grow(self, spacing: float, long: tuple, wide: tuple, lie, segments: int = 3, lift: float = .42, sag: float = .30) -> dict:
        """Cards from the roots along `lie` (a direction on the flat hide for each flat place), rising and falling back."""
        rng = self.rng
        tri, b = self.scatter(spacing)
        m = len(tri)
        put = lambda a: (a[self.t[tri]] * b[..., None]).sum(1)
        flat, at, n = put(self.p), put(self.v), unit(put(self.n))
        # the way of the hair, carried from the flat triangle to the lying one
        e, f = self.p[self.t[tri]], self.v[self.t[tri]]
        m2 = np.stack([e[:, 1] - e[:, 0], e[:, 2] - e[:, 0]], -1)
        w = np.linalg.solve(m2, lie(flat)[..., None])[..., 0]
        d = unit(w[:, :1] * (f[:, 1] - f[:, 0]) + w[:, 1:] * (f[:, 2] - f[:, 0]))
        steep = np.clip(1 - abs(n[:, 1]), 0, 1)[:, None]
        d = d + np.array([0, -1., 0]) * steep * .8                                   # on hanging parts it turns downward
        d = unit(d - n * (d * n).sum(1, keepdims=True))
        s = unit(np.cross(n, d) + n * rng.normal(0, .25, (m, 1)))
        q = np.c_[flat * 6, np.zeros(m)].astype(np.float32)
        tuft = fbm(q, 1.0, 2, 77)                                                    # long and short, high and flat in patches
        length = (long[0] + (long[1] - long[0]) * np.clip(tuft * 1.5 - .25 + rng.normal(0, .18, m), 0, 1))
        width = rng.uniform(*wide, m)
        up = lift * rng.uniform(.45, 1.35, m) * (.6 + .8 * tuft)
        go = unit(d + n * up[:, None])
        rows, ups, spot = [at - n * .002], [n], at
        near = cKDTree(self.v)
        for k in range(1, segments + 1):
            x = k / segments
            go = unit(go + (d - n * .5 * up[:, None]) * .45 + np.array([0, -sag, 0]) * x)
            spot = spot + go * (length / segments)[:, None]
            i = near.query(spot)[1]                                                  # never under the skin beside it
            gap = ((spot - self.v[i]) * self.n[i]).sum(1)
            reach = np.linalg.norm(spot - self.v[i], axis=1) < .05
            low = .004 + .010 * x * rng.uniform(.4, 1.6, m)
            spot = spot + self.n[i] * (np.clip(low - gap, 0, .04) * reach)[:, None]
            rows.append(spot)
            ups.append(unit(self.n[i] * reach[:, None] * .6 + n * .5 + np.array([0, .15, 0])))
        cells = np.array([cell(k) for k in range(ROWS * COLUMNS)])[rng.integers(0, ROWS * COLUMNS, m)]
        flip = rng.random(m) < .5
        V, N, UV, along = [], [], [], []
        for k in range(segments + 1):
            x = k / segments
            for side in (-1, 1):
                V.append(rows[k] + s * (side * width * (.5 + .08 * np.sin(3.14 * x)))[:, None])
                N.append(unit(ups[k] + s * side * .38))
                UV.append(np.stack([cells[:, 0] + (cells[:, 1] - cells[:, 0]) * x, np.where((side < 0) ^ flip, cells[:, 2], cells[:, 3])], 1))
                along.append(np.full(m, x))
        i = np.arange(m)
        T = [np.stack([np.stack([a, c, g], 1), np.stack([a, g, h], 1)], 1).reshape(-1, 3)
             for a, c, h, g in (((2 * k) * m + i, (2 * k + 1) * m + i, (2 * k + 2) * m + i, (2 * k + 3) * m + i) for k in range(segments))]
        V, N, T = np.concatenate(V), np.concatenate(N), np.concatenate(T)
        face = np.cross(V[T[:, 1]] - V[T[:, 0]], V[T[:, 2]] - V[T[:, 0]])
        turn = (face * N[T].sum(1)).sum(1).reshape(segments, m, 2).transpose(1, 0, 2).reshape(m, -1) < 0
        over = turn.mean(1) > .5                                                    # the whole lock wound the other way round
        whole = np.tile(np.repeat(over, 2), segments)
        T[whole] = T[whole][:, ::-1]
        kept = np.where(over[:, None], ~turn, turn).sum(1) == 0                     # a lock twisted in a tight fold is left out
        T = T[np.tile(np.repeat(kept, 2), segments)]
        return {"v": V, "n": N, "uv": np.concatenate(UV), "t": T, "flat": np.tile(flat, (2 * segments + 2, 1)), "along": np.concatenate(along),
                "own": np.tile(rng.random(m), 2 * segments + 2)}
