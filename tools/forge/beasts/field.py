"""Bodies as distance fields: soft unions of tapered bars and ellipsoids on a grid, for animals that no base mesh exists for.

Blender axes in metres: X to the animal's left is negative (the rigs of assets/forged/creatures look along +Y), Z up. Only the half x >= 0 is
worked out and mirrored; what is told apart left and right comes later, as displacement or paint.
"""
from __future__ import annotations

import numpy as np
from scipy.ndimage import map_coordinates

FAR = 0.25


class Field:
    """Distances on the half x >= 0."""

    def __init__(self, low, high, step: float) -> None:
        """A grid from `low` to `high` (x starts at 0) with cells of `step` metres."""
        self.step = step
        self.low = np.array([-step / 2, low[1], low[2]], float)              # half a cell over the middle: the mirrored half meets it
        self.n = np.ceil((np.array(high) - self.low) / step).astype(int) + 1
        self.d = np.full(self.n, FAR, np.float32)

    def _part(self, low, high):
        a = np.clip(np.floor((np.asarray(low) - self.low) / self.step).astype(int), 0, self.n - 1)
        b = np.clip(np.ceil((np.asarray(high) - self.low) / self.step).astype(int) + 1, 1, self.n)
        s = tuple(slice(i, j) for i, j in zip(a, b))
        ax = [(self.low[k] + np.arange(a[k], b[k]) * self.step).astype(np.float32) for k in range(3)]
        return s, ax[0][:, None, None], ax[1][None, :, None], ax[2][None, None, :]

    def _join(self, s, d, k: float, cut: bool) -> None:
        a = self.d[s]
        if cut:                                                              # taken away softly
            d = -d
            h = np.clip(0.5 - 0.5 * (a - d) / k, 0, 1)
            self.d[s] = a + (d - a) * h + k * h * (1 - h)
        else:
            h = np.clip(0.5 + 0.5 * (a - d) / k, 0, 1)
            self.d[s] = a + (d - a) * h - k * h * (1 - h)

    def bar(self, p, r, q, s, k: float = 0.03, cut: bool = False, flat=(1.0, 1.0, 1.0)) -> None:
        """From `p` (radius r) to `q` (radius s); `flat` squeezes the axes."""
        p, q, f = np.array(p, float), np.array(q, float), np.array(flat, float)
        pad = (max(r, s) + k * f.max()) / f.min() + 0.01
        at, x, y, z = self._part(np.minimum(p, q) - pad, np.maximum(p, q) + pad)
        ba = (q - p) * f
        X, Y, Z = (x - p[0]) * f[0], (y - p[1]) * f[1], (z - p[2]) * f[2]
        t = np.clip((X * ba[0] + Y * ba[1] + Z * ba[2]) / (ba @ ba), 0, 1)
        d = np.sqrt((X - t * ba[0]) ** 2 + (Y - t * ba[1]) ** 2 + (Z - t * ba[2]) ** 2) - (r + (s - r) * t)
        self._join(at, (d / f.max()).astype(np.float32), k, cut)

    def chain(self, points, k: float = 0.03, cut: bool = False, flat=(1.0, 1.0, 1.0), parts: int = 5) -> None:
        """One smooth limb through [x, y, z, radius]."""
        P, f = np.array(points, float), np.array(flat, float)
        if len(P) > 2:                                                       # Catmull-Rom between them
            Q = np.concatenate([2 * P[:1] - P[1:2], P, 2 * P[-1:] - P[-2:-1]])
            t = (np.arange(parts) / parts)[:, None]
            P = np.concatenate([0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - e) * t ** 2 + (3 * b - a - 3 * c + e) * t ** 3)
                                for a, b, c, e in zip(Q[:-3], Q[1:-2], Q[2:-1], Q[3:])] + [P[-1:]])
        pad = (P[:, 3].max() + k * f.max()) / f.min() + 0.01
        at, x, y, z = self._part(P[:, :3].min(0) - pad, P[:, :3].max(0) + pad)
        d = np.full(self.d[at].shape, 9.0, np.float32)
        for a, b in zip(P[:-1], P[1:]):
            ba = (b[:3] - a[:3]) * f
            X, Y, Z = (x - a[0]) * f[0], (y - a[1]) * f[1], (z - a[2]) * f[2]
            t = np.clip((X * ba[0] + Y * ba[1] + Z * ba[2]) / (ba @ ba + 1e-12), 0, 1)
            np.minimum(d, np.sqrt((X - t * ba[0]) ** 2 + (Y - t * ba[1]) ** 2 + (Z - t * ba[2]) ** 2) - (a[3] + (b[3] - a[3]) * t), out=d)
        self._join(at, (d / f.max()).astype(np.float32), k, cut)

    def egg(self, c, r, k: float = 0.03, turn=(0.0, 0.0, 0.0), cut: bool = False, lean: float = 0.0) -> None:
        """An ellipsoid with the radii `r`, turned by `turn` degrees about X, Y, Z; `lean`: its long side X rises outwards first."""
        c, r = np.array(c, float), np.array(r, float)
        a, b, g = np.radians(turn)
        rx = np.array([[1, 0, 0], [0, np.cos(a), -np.sin(a)], [0, np.sin(a), np.cos(a)]])
        ry = np.array([[np.cos(b), 0, np.sin(b)], [0, 1, 0], [-np.sin(b), 0, np.cos(b)]])
        rz = np.array([[np.cos(g), -np.sin(g), 0], [np.sin(g), np.cos(g), 0], [0, 0, 1]])
        q = np.radians(-lean)
        R = (rz @ ry @ rx @ np.array([[np.cos(q), 0, np.sin(q)], [0, 1, 0], [-np.sin(q), 0, np.cos(q)]])).T
        pad = r.max() + k + 0.02
        at, x, y, z = self._part(c - pad, c + pad)
        x, y, z = x - c[0], y - c[1], z - c[2]
        q = [R[i, 0] * x + R[i, 1] * y + R[i, 2] * z for i in range(3)]
        k0 = np.sqrt((q[0] / r[0]) ** 2 + (q[1] / r[1]) ** 2 + (q[2] / r[2]) ** 2)
        k1 = np.sqrt((q[0] / r[0] ** 2) ** 2 + (q[1] / r[1] ** 2) ** 2 + (q[2] / r[2] ** 2) ** 2) + 1e-9
        self._join(at, (k0 * (k0 - 1) / k1).astype(np.float32), k, cut)

    # ---- reading it
    def side(self, y: float, z: float) -> float:
        """How far out the body reaches at this height, 0 if it is not there."""
        j, k = np.rint((np.array([y, z]) - self.low[1:]) / self.step).astype(int)
        if not (0 <= j < self.n[1] and 0 <= k < self.n[2]):
            return 0.0
        i = np.nonzero(self.d[:, j, k] < 0)[0]
        return 0.0 if not len(i) else float(self.low[0] + i[-1] * self.step + min(self.step, -self.d[i[-1], j, k]))

    def at(self, p, order: int = 1) -> np.ndarray:
        """Distance at the points `p` (both halves)."""
        q = (np.abs(p * [1, 0, 0]) + p * [0, 1, 1] - self.low) / self.step
        return map_coordinates(self.d, q.T, order=order, mode="nearest")

    def slope(self, p, h: float | None = None) -> np.ndarray:
        h = h or self.step
        g = np.stack([self.at(p + h * e) - self.at(p - h * e) for e in np.eye(3)], 1)
        return g / (np.linalg.norm(g, axis=1, keepdims=True) + 1e-9)

    def open(self, p, n, far: float = 0.12, steps: int = 7) -> np.ndarray:
        """How open the place is, 0 to 1: how fast the distance grows on the way out."""
        o, w = np.zeros(len(p)), 0.0
        for i in range(1, steps + 1):
            t = far * (i / steps) ** 1.6
            o += np.clip(self.at(p + n * t) / t, 0, 1) / i ** 0.5
            w += 1 / i ** 0.5
        return np.clip(o / w * 1.25, 0, 1)

    def surface(self):
        """Points and triangles of the whole body, both halves."""
        from skimage.measure import marching_cubes
        whole = np.concatenate([self.d[:0:-1], self.d[1:]], 0)               # cell 0 lies at -step/2 and mirrors cell 1
        v, f, _, _ = marching_cubes(whole, 0.0, spacing=(self.step,) * 3)
        return v + [-(self.n[0] - 1.5) * self.step, self.low[1], self.low[2]], f

    def onto(self, p, turns: int = 3) -> np.ndarray:
        """The points moved to the surface."""
        for _ in range(turns):
            p = p - self.slope(p) * self.at(p)[:, None].clip(-0.01, 0.01)
        return p
