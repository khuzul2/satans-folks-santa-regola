"""The shade of the two hands on the open pages while they hold the book: held things cast no shadows in the game, and a thumb without one floats. Red is the left page
under the left hand, green the right page under the right one; each as the page is read (u from left to right, v from the head down)."""
import sys
from pathlib import Path

import numpy as np

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import book  # noqa: E402

SIZE = (280, 400)
RAYS, REACH = 128, 0.055
OUT = HERE.parents[2] / "assets/forged/textures/tex_held_page/press.webp"


def around(n: int) -> np.ndarray:
    """Ways up from the page, thicker where more light comes from."""
    k = np.arange(n) + 0.5
    r, a = np.sqrt(k / n), k * np.pi * (3 - np.sqrt(5))
    return np.stack([r * np.cos(a), np.sqrt(1 - r * r), r * np.sin(a)], 1)


def page(skin: np.ndarray, tris: np.ndarray, side: int) -> np.ndarray:
    from mathutils import Vector
    from mathutils.bvhtree import BVHTree
    tree = BVHTree.FromPolygons(skin.tolist(), tris.tolist())
    w, h = SIZE[0] // 2, SIZE[1] // 2
    u, v = np.meshgrid((np.arange(w) + 0.5) / w, (np.arange(h) + 0.5) / h)
    s, z = (u if side > 0 else 1 - u) * book.W, (v - 0.5) * book.H
    p = book.leaf_place(1.0, s, z, side)
    a = book.slope(s) * side
    out = np.ones((h, w))
    near = skin[(skin[:, 1] > -0.01)]
    lo, hi = near.min(0) - REACH, near.max(0) + REACH
    ways = around(RAYS)
    for j, i in np.argwhere(((p > lo) & (p < hi)).all(-1)):
        c, t = np.cos(a[j, i]), np.sin(a[j, i])
        at = Vector(p[j, i] + np.array([-t, c, 0]) * 0.0006)
        shut = 0.0
        for d in ways:
            hit = tree.ray_cast(at, Vector((c * d[0] - t * d[1], t * d[0] + c * d[1], d[2])), REACH)[3]
            if hit is not None:
                shut += (1 - hit / REACH) ** 0.7
        out[j, i] = 1 - shut / RAYS
    return out


def bake(arms, fits: dict) -> None:
    from PIL import Image
    from scipy.ndimage import gaussian_filter
    rows = []
    for s, side in (("l", -1), ("r", 1)):
        r = fits[f"hold_{s}"]
        rows.append(gaussian_filter(page(r["place"].of_skeleton(arms, r["v"]), arms.hands[s].f, side), 0.8))
    a = np.stack([rows[0], rows[1], np.ones_like(rows[0])], -1)
    Image.fromarray((a.clip(0, 1) * 255).round().astype(np.uint8)).resize(SIZE, Image.BICUBIC).save(OUT, lossless=True, method=6)
