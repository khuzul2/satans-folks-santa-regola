"""Deterministic numpy 3D noise for the wayside-cross forge (no Blender, no PIL). Hash value noise, fbm, worley."""
from __future__ import annotations

import numpy as np

_M = np.uint64(0xFFFFFFFF)


def _hash(ix: np.ndarray, iy: np.ndarray, iz: np.ndarray, seed: int) -> np.ndarray:
    h = (ix.astype(np.int64) * 73856093) ^ (iy.astype(np.int64) * 19349663) ^ (iz.astype(np.int64) * 83492791) ^ (seed * 2654435761)
    h = h.astype(np.uint64) & _M
    h = ((h ^ (h >> np.uint64(13))) * np.uint64(1274126177)) & _M
    h = h ^ (h >> np.uint64(16))
    return (h & np.uint64(0xFFFFFF)).astype(np.float32) / np.float32(16777215.0)


def value3(p: np.ndarray, seed: int = 0) -> np.ndarray:
    """p: (N,3) float -> (N,) in 0..1, trilinear smooth value noise."""
    f = np.floor(p)
    t = (p - f).astype(np.float32)
    t = t * t * (3.0 - 2.0 * t)
    i = f.astype(np.int64)
    out = np.zeros(len(p), dtype=np.float32)
    for dx in (0, 1):
        for dy in (0, 1):
            for dz in (0, 1):
                w = (t[:, 0] if dx else 1 - t[:, 0]) * (t[:, 1] if dy else 1 - t[:, 1]) * (t[:, 2] if dz else 1 - t[:, 2])
                out += w * _hash(i[:, 0] + dx, i[:, 1] + dy, i[:, 2] + dz, seed)
    return out


def fbm3(p: np.ndarray, octaves: int = 4, seed: int = 0, lac: float = 2.03, gain: float = 0.5) -> np.ndarray:
    amp, tot, out = 1.0, 0.0, np.zeros(len(p), dtype=np.float32)
    q = p.astype(np.float32)
    for o in range(octaves):
        out += amp * value3(q, seed + o * 17)
        tot += amp
        q = q * lac + 3.17
        amp *= gain
    return out / tot


def worley3(p: np.ndarray, seed: int = 0, chunk: int = 400000) -> tuple[np.ndarray, np.ndarray]:
    """F1 and F2 distances (cell size 1)."""
    f1 = np.empty(len(p), dtype=np.float32)
    f2 = np.empty(len(p), dtype=np.float32)
    for s in range(0, len(p), chunk):
        q = p[s:s + chunk]
        i = np.floor(q).astype(np.int64)
        d1 = np.full(len(q), 9.0, dtype=np.float32)
        d2 = np.full(len(q), 9.0, dtype=np.float32)
        for dx in (-1, 0, 1):
            for dy in (-1, 0, 1):
                for dz in (-1, 0, 1):
                    cx, cy, cz = i[:, 0] + dx, i[:, 1] + dy, i[:, 2] + dz
                    jx = _hash(cx, cy, cz, seed + 1) + cx
                    jy = _hash(cx, cy, cz, seed + 2) + cy
                    jz = _hash(cx, cy, cz, seed + 3) + cz
                    d = np.sqrt((q[:, 0] - jx) ** 2 + (q[:, 1] - jy) ** 2 + (q[:, 2] - jz) ** 2).astype(np.float32)
                    m1 = d < d1
                    d2 = np.where(m1, d1, np.minimum(d2, d))
                    d1 = np.where(m1, d, d1)
        f1[s:s + chunk] = d1
        f2[s:s + chunk] = d2
    return f1, f2
