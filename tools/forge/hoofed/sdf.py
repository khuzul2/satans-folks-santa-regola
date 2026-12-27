"""Implicit bodies for the hoofed animals: every bone, muscle and skin fold is a swept or round form, joined with soft seams.

One primitive is a row of nodes. A node has a centre, a frame (across u, up v) and radii (across, up, down) with a roundness
exponent for the upper and the lower half (2 = ellipse, below 2 = roof-shaped, above 2 = boxy). A single node is an ellipsoid.
Everything is evaluated at |x|: the bodies are modelled as a left half and mirrored.
"""
from __future__ import annotations

import math

import numpy as np
from numba import njit, prange

UNION, CARVE = 0, 1


def _norm(v):
    v = np.asarray(v, float)
    n = np.linalg.norm(v)
    return v / n if n > 1e-12 else v


class Body:
    """Collects primitives; `field()` gives the packed arrays for `evaluate`."""

    def __init__(self) -> None:
        self.nodes: list[list[float]] = []
        self.prims: list[tuple] = []

    def sweep(self, path, rad, k=0.02, op=UNION, across=(1.0, 0.0, 0.0), caps=(None, None), name="") -> None:
        """path: centres; rad: per centre (ru, rv) or (ru, rv_up, rv_down) or (ru, up, down, n_up, n_down)."""
        path = [np.asarray(p, float) for p in path]
        n = len(path)
        start = len(self.nodes)
        last = None
        for i, p in enumerate(path):
            a = path[max(i - 1, 0)]
            b = path[min(i + 1, n - 1)]
            t = _norm(b - a) if n > 1 else np.array((0.0, 1.0, 0.0))
            u = np.asarray(across, float)
            u = _norm(u - t * np.dot(u, t))
            v = np.cross(u, t)
            if i and np.dot(v, last) < 0:                                     # never turn over between two nodes: half way it would be flat
                v = -v
            elif not i and v[2] < 0 and abs(v[2]) > 1e-6:
                v = -v
            last = v
            r = list(rad[i])
            if len(r) == 1:
                r = [r[0], r[0], r[0], 2.0, 2.0]
            elif len(r) == 2:
                r = [r[0], r[1], r[1], 2.0, 2.0]
            elif len(r) == 3:
                r = r + [2.0, 2.0]
            cap = caps[0] if i == 0 else (caps[1] if i == n - 1 else None)
            re = cap if cap is not None else min(r[0], 0.5 * (r[1] + r[2]))
            self.nodes.append([*p, *u, *v, *r, re])
        self._close(start, k, op)

    def blob(self, c, r, k=0.02, op=UNION, along=(0.0, 1.0, 0.0), across=(1.0, 0.0, 0.0), n=2.0) -> None:
        """Ellipsoid: r = (across, along, up)."""
        t = _norm(along)
        u = np.asarray(across, float)
        u = _norm(u - t * np.dot(u, t))
        v = np.cross(u, t)
        start = len(self.nodes)
        # a row of one node: the tangent is u x v
        self.nodes.append([*c, *u, *v, r[0], r[2], r[2], n, n, r[1]])
        self._close(start, k, op)

    def _close(self, start: int, k: float, op: int) -> None:
        nd = np.array(self.nodes[start:])
        lo = (nd[:, :3] - nd[:, 9:12].max(1, keepdims=True).clip(nd[:, 14:15])).min(0)
        hi = (nd[:, :3] + nd[:, 9:12].max(1, keepdims=True).clip(nd[:, 14:15])).max(0)
        self.prims.append((start, len(self.nodes) - start, op, k, *lo, *hi))

    def field(self):
        return np.array(self.nodes, np.float64), np.array(self.prims, np.float64)


@njit(cache=True, fastmath=True)
def _node_dist(px, py, pz, nd, i, count):
    best = 1e9
    segs = max(count - 1, 1)
    for s in range(segs):
        a = i + s
        b = a + 1 if count > 1 else a
        dx, dy, dz = px - nd[a, 0], py - nd[a, 1], pz - nd[a, 2]
        e = 0.0
        inner = False                                    # beyond a joint inside the row: the neighbour takes over, this end is round
        if count > 1:
            tx, ty, tz = nd[b, 0] - nd[a, 0], nd[b, 1] - nd[a, 1], nd[b, 2] - nd[a, 2]
            L2 = tx * tx + ty * ty + tz * tz
            h = (dx * tx + dy * ty + dz * tz) / L2
            hc = min(max(h, 0.0), 1.0)
            L = math.sqrt(L2)
            if h < 0.0:
                e = -h * L
                inner = s > 0
            elif h > 1.0:
                e = (h - 1.0) * L
                inner = s < segs - 1
            dx -= tx * hc
            dy -= ty * hc
            dz -= tz * hc
        else:
            hc = 0.0
            tx = nd[a, 4] * nd[a, 8] - nd[a, 5] * nd[a, 7]
            ty = nd[a, 5] * nd[a, 6] - nd[a, 3] * nd[a, 8]
            tz = nd[a, 3] * nd[a, 7] - nd[a, 4] * nd[a, 6]
            e = abs(dx * tx + dy * ty + dz * tz)
        g = 1.0 - hc
        ux, uy, uz = nd[a, 3] * g + nd[b, 3] * hc, nd[a, 4] * g + nd[b, 4] * hc, nd[a, 5] * g + nd[b, 5] * hc
        vx, vy, vz = nd[a, 6] * g + nd[b, 6] * hc, nd[a, 7] * g + nd[b, 7] * hc, nd[a, 8] * g + nd[b, 8] * hc
        du = abs(dx * ux + dy * uy + dz * uz)
        dv = dx * vx + dy * vy + dz * vz
        ru = nd[a, 9] * g + nd[b, 9] * hc
        if dv >= 0:
            rv = nd[a, 10] * g + nd[b, 10] * hc
            n = nd[a, 12] * g + nd[b, 12] * hc
        else:
            rv = nd[a, 11] * g + nd[b, 11] * hc
            n = nd[a, 13] * g + nd[b, 13] * hc
        dv = abs(dv)
        re = nd[a, 14] if hc < 0.5 else nd[b, 14]
        if inner:
            re = min(ru, rv)
        q0, q1, q2 = du / ru, dv / rv, e / re
        s0 = q0 ** n + q1 ** n + q2 ** n
        if s0 < 1e-9:
            d = -min(ru, rv)
        else:
            k0 = s0 ** (1.0 / n)
            g0, g1, g2 = q0 ** (n - 1.0) / ru, q1 ** (n - 1.0) / rv, q2 ** (n - 1.0) / re
            gm = math.sqrt(g0 * g0 + g1 * g1 + g2 * g2) / k0 ** (n - 1.0)
            d = (k0 - 1.0) / max(gm, 1e-6)
            d = max(d, -max(ru, rv))
        if d < best:
            best = d
    return best


@njit(cache=True, fastmath=True)
def eval_point(px, py, pz, nd, pr):
    px = abs(px)
    d = 0.5
    for j in range(pr.shape[0]):
        k = pr[j, 3]
        ex = max(pr[j, 4] - px, 0.0, px - pr[j, 7])
        ey = max(pr[j, 5] - py, 0.0, py - pr[j, 8])
        ez = max(pr[j, 6] - pz, 0.0, pz - pr[j, 9])
        far = math.sqrt(ex * ex + ey * ey + ez * ez)
        if pr[j, 2] < 0.5:
            if far > d + k:
                continue
            di = _node_dist(px, py, pz, nd, int(pr[j, 0]), int(pr[j, 1]))
            h = max(k - abs(d - di), 0.0) / max(k, 1e-6)
            d = min(d, di) - h * h * k * 0.25
        else:
            if -far < d - k:
                continue
            di = -_node_dist(px, py, pz, nd, int(pr[j, 0]), int(pr[j, 1]))
            h = max(k - abs(d - di), 0.0) / max(k, 1e-6)
            d = max(d, di) + h * h * k * 0.25
    return d


@njit(parallel=True, cache=True, fastmath=True)
def evaluate(P, nd, pr):
    out = np.empty(P.shape[0], np.float32)
    for i in prange(P.shape[0]):
        out[i] = eval_point(P[i, 0], P[i, 1], P[i, 2], nd, pr)
    return out


@njit(parallel=True, cache=True, fastmath=True)
def _grid(ox, oy, oz, h, nx, ny, nz, nd, pr, coarse, cs, band):
    out = np.empty((nx, ny, nz), np.float32)
    for i in prange(nx):
        for j in range(ny):
            for m in range(nz):
                c = coarse[i // cs, j // cs, m // cs]
                if abs(c) > band:
                    out[i, j, m] = c
                else:
                    out[i, j, m] = eval_point(ox + i * h, oy + j * h, oz + m * h, nd, pr)
    return out


def grid(body: Body, lo, hi, h: float):
    """Left half (x from -2h) as a dense field, exact only near the surface."""
    nd, pr = body.field()
    lo = np.array((-2 * h, lo[1], lo[2]))
    n = np.ceil((np.asarray(hi) - lo) / h).astype(int) + 1
    cs = 8
    nc = n // cs + 1
    ax = [lo[a] + (np.arange(nc[a]) * cs + (cs - 1) / 2) * h for a in range(3)]
    P = np.stack(np.meshgrid(*ax, indexing="ij"), -1).reshape(-1, 3)
    coarse = evaluate(P, nd, pr).reshape(nc)
    return _grid(lo[0], lo[1], lo[2], h, *n, nd, pr, coarse, cs, cs * h * 1.6), lo


@njit(parallel=True, cache=True, fastmath=True)
def gradient(P, nd, pr, h):
    out = np.empty((P.shape[0], 3), np.float32)
    for i in prange(P.shape[0]):
        x, y, z = P[i, 0], P[i, 1], P[i, 2]
        gx = eval_point(x + h, y, z, nd, pr) - eval_point(x - h, y, z, nd, pr)
        gy = eval_point(x, y + h, z, nd, pr) - eval_point(x, y - h, z, nd, pr)
        gz = eval_point(x, y, z + h, nd, pr) - eval_point(x, y, z - h, nd, pr)
        n = math.sqrt(gx * gx + gy * gy + gz * gz) + 1e-12
        out[i, 0], out[i, 1], out[i, 2] = gx / n, gy / n, gz / n
    return out
