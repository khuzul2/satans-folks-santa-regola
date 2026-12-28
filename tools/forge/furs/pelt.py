"""One pelt, flat: its outline (trunk, four legs, neck, tail), the lie of its hair, and its colours by place. Metres on the hide,
x across, y from the tail (-) to the neck (+)."""
from __future__ import annotations

import sys
from pathlib import Path

import numpy as np
from scipy.spatial import Delaunay
from skimage.measure import find_contours

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "people"))
from noise3 import fbm  # noqa: E402

LONG, WIDE = 1.30, 0.92                    # the trunk of the pelt at size 1
REACH = 1.0                                # half of the square the whole pelt lies in, legs and neck too
BONES = (                                  # from, to, how wide at either end (half)
    ((0, -.42), (0, .40), .40, .36),
    ((.27, .36), (.66, .60), .17, .075), ((-.27, .36), (-.66, .60), .17, .075),        # fore legs
    ((.27, -.42), (.60, -.80), .19, .075), ((-.27, -.42), (-.60, -.80), .19, .075),    # hind legs
    ((0, .40), (0, .84), .24, .15),                                                    # neck
    ((0, -.72), (.03, -.96), .07, .035),                                               # tail
)


def deep(p: np.ndarray, seed: int = 0) -> np.ndarray:
    """How far inside the outline (metres), negative outside; the rim is torn a little."""
    out = np.full(len(p), -9.)
    for a, b, ra, rb in BONES:
        a, b = np.array(a, float), np.array(b, float)
        t = np.clip(((p - a) @ (b - a)) / ((b - a) @ (b - a)), 0, 1)
        d = ra + (rb - ra) * t - np.linalg.norm(p - a - t[:, None] * (b - a), axis=1)
        k = .10                                                       # the limbs melt into the trunk
        h = np.clip(.5 + .5 * (d - out) / k, 0, 1)
        out = out + (d - out) * h + k * h * (1 - h)
    q = np.c_[p, np.full(len(p), seed * 3.7)].astype(np.float32)
    return out + (fbm(q, 9, 3, 40 + seed) - .5) * .075 + (fbm(q, 45, 2, 50 + seed) - .5) * .02


def lie(p: np.ndarray) -> np.ndarray:
    """Which way the hair runs: from the neck to the tail, off the spine to the sides, and down the legs."""
    out = np.stack([p[:, 0] * 1.9, np.full(len(p), -.62)], 1)
    for a, b, ra, _ in BONES[1:5]:
        a, b = np.array(a, float), np.array(b, float)
        near = np.exp(-(np.linalg.norm(p - (a + b) / 2, axis=1) / .30) ** 2)[:, None]
        out = out * (1 - near) + (b - a) / np.linalg.norm(b - a) * near
    q = np.c_[p, np.zeros(len(p))].astype(np.float32)
    turn = (fbm(q, 5, 2, 7) - .5) * 1.5 + (fbm(q, 14, 2, 8) - .5) * .9
    c, s = np.cos(turn), np.sin(turn)
    out = np.stack([out[:, 0] * c - out[:, 1] * s, out[:, 0] * s + out[:, 1] * c], 1)
    return out / np.linalg.norm(out, axis=1, keepdims=True)


def dark(p: np.ndarray) -> np.ndarray:
    """0 at the pale belly rims and legs, 1 along the dark back, in blotches."""
    q = np.c_[p, np.zeros(len(p))].astype(np.float32)
    back = np.exp(-(p[:, 0] / .20) ** 2)
    return np.clip(.38 + .5 * back + (fbm(q, 4, 3, 21) - .5) * 1.1 - .22 * np.clip(abs(p[:, 0]) / .5 - .5, 0, 1), 0, 1)


def sheet(size: float, step: float = .028, seed: int = 0) -> tuple:
    """Corners (n, 2) and triangles of the flat hide; `size` makes the animal smaller or bigger, the mesh stays as fine."""
    n = int(2.2 * REACH * size / .01)
    ax = np.linspace(-1.1 * REACH, 1.1 * REACH, n)
    g = np.stack(np.meshgrid(ax, ax, indexing="ij"), -1).reshape(-1, 2)
    field = deep(g, seed).reshape(n, n)
    rim = max(find_contours(field, 0.0), key=len)
    rim = -1.1 * REACH + rim / (n - 1) * 2.2 * REACH
    far = np.r_[0, np.cumsum(np.linalg.norm(np.diff(rim, axis=0), axis=1))]
    s = step / size
    k = int(far[-1] / s)
    rim = np.stack([np.interp(np.linspace(0, far[-1], k, endpoint=False), far, rim[:, i]) for i in (0, 1)], 1)
    rows = np.arange(-1.1, 1.1, s * .866)
    inner = np.concatenate([np.stack([np.arange(-1.1, 1.1, s) + (i % 2) * s / 2, np.full(len(np.arange(-1.1, 1.1, s)), y)], 1) for i, y in enumerate(rows)])
    inner = inner[deep(inner, seed) > s * .6]
    p = np.concatenate([rim, inner])
    t = Delaunay(p).simplices
    t = t[deep(p[t].mean(1), seed) > 0]
    a = p[t]
    u, v = a[:, 1] - a[:, 0], a[:, 2] - a[:, 0]
    turn = u[:, 0] * v[:, 1] - u[:, 1] * v[:, 0] < 0
    t[turn] = t[turn][:, ::-1]
    return p, t, len(rim)
