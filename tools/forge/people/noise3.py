"""Seeded value noise and cells on points in space (numpy only), in threads for many points."""
from concurrent.futures import ThreadPoolExecutor

import numpy as np

CHUNK = 250000


def _threads(fn):
    def run(P, *a):
        if len(P) <= CHUNK:
            return fn(P, *a)
        with ThreadPoolExecutor(4) as pool:
            out = list(pool.map(lambda k: fn(P[k:k + CHUNK], *a), range(0, len(P), CHUNK)))
        return tuple(np.concatenate(x) for x in zip(*out)) if isinstance(out[0], tuple) else np.concatenate(out)
    return run


A, B, C = (np.uint32(k) for k in (374761393, 668265263, 2147483647))


def _mix(n):
    n = (n ^ (n >> np.uint32(13))) * np.uint32(1274126177)
    return ((n ^ (n >> np.uint32(16))) & np.uint32(0xffffff)).astype(np.float32) / np.float32(16777215.)


def _axes(i, s, steps):
    """The hash's share of each axis for the cells i + step; whole numbers wrap at 32 bits as they should."""
    u = i.astype(np.int32).view(np.uint32)
    seed = np.uint32(s * 974634777 & 0xffffffff)
    return [[(u[:, k] + np.uint32(d & 0xffffffff)) * m + (seed if k == 0 else np.uint32(0)) for d in steps] for k, m in enumerate((A, B, C))]


@_threads
def value(P, f, s=0):
    """Value noise 0..1, P (n,3) metres, f cells per metre (scalar or 3)."""
    q = P * np.asarray(f, np.float32)
    i = np.floor(q)
    t = (q - i).astype(np.float32)
    t = t * t * t * (t * (t * 6 - 15) + 10)
    x, y, z = _axes(i, s, (0, 1))
    r = 0
    for a in (0, 1):
        for b in (0, 1):
            w, h = (t[:, 0] if a else 1 - t[:, 0]) * (t[:, 1] if b else 1 - t[:, 1]), x[a] + y[b]
            lo, hi = _mix(h + z[0]), _mix(h + z[1])
            r = r + w * (lo + (hi - lo) * t[:, 2])
    return r


def fbm(P,f,o=3,s=0,g=.5):
    r=0;a=1;t=0
    for k in range(o): r=r+a*value(P,np.asarray(f)*2.03**k,s+k*17); t+=a; a*=g
    return r/t
@_threads
def cells(P,f,s=0):
    """distance to the nearest of jittered points: F1, F2 in cell units"""
    q = P * np.asarray(f, np.float32)
    i = np.floor(q)
    r = (i - q).astype(np.float32)
    F1 = np.full(len(P), 9., np.float32)
    F2 = F1.copy()
    x, y, z = _axes(i, s, (-1, 0, 1))
    for a in range(3):
        for b in range(3):
            for c in range(3):
                h, d = x[a] + y[b] + z[c], 0
                for k, step in enumerate((a - 1, b - 1, c - 1)):
                    d = d + (r[:, k] + np.float32(step) + _mix(h + np.uint32(k * 974634777 & 0xffffffff))) ** 2
                F2 = np.minimum(F2, np.maximum(F1, d))
                F1 = np.minimum(F1, d)
    return np.sqrt(F1),np.sqrt(F2)
def ss(a,b,x): t=np.clip((x-a)/(b-a),0,1); return t*t*(3-2*t)
def lerp(a,b,t): return a+(b-a)*t


SKULL = np.array([0.0, 0.020, 1.660], np.float32)       # its middle, in the first villager's metres


def combed(P: np.ndarray, seed: float = 0.0) -> np.ndarray:
    """Hair at its roots: 0 between and 1 on the strands that run from the parting (x = 0) down both sides, at the places `P` (first villager's metres)."""
    d = P - SKULL
    along = np.arctan2(d[:, 1], np.maximum(d[:, 2], -.02) + .03) * .095                    # metres on the skull from brow to nape
    side = np.sign(d[:, 0])
    out = abs(d[:, 0])
    q = np.c_[along + .10 * out * value(np.c_[along * 40, side * 3, out * 14] + seed, 1, 5), side * .2, out * .030].astype(np.float32)
    fine = value(q + seed, 1300, 41) * .55 + value(q + seed, 520, 42) * .45
    return np.clip((fine - .30) / .42, 0, 1).astype(np.float32)
