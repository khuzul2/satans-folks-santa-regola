"""VIS-8: the two numbers of the woodcut pictures (needs numpy and Pillow).

  python tools/capture/hatch_metrics.py mean BEFORE_DIR AFTER_DIR
      mean brightness of every picture both folders hold, and the change in percent (limit: 5).
  python tools/capture/hatch_metrics.py crawl [--box=x0,y0,x1,y1] DIR [DIR ...]      (--box: shares of the picture)
      for each numbered strip (<shot>_f00.png ...) of a sideways move: the share of each picture that the next one does not
      explain by sliding. Each block of 32 px is matched at its best sideways and vertical shift (to a fraction of a
      pixel); what is left is the number, in grey levels. Run it on the folder before and after: lines that crawl or
      shimmer raise it, lines glued to their surfaces do not. Film grain and flicker are in both alike.
"""
import collections
import glob
import os
import re
import sys

import numpy as np
from PIL import Image

BLOCK = 32
REACH_X = 24
REACH_Y = 4
PAIRS = 6


BOX = None


def grey(path):
    a = np.asarray(Image.open(path).convert("L"), dtype=np.float32)
    if BOX is None:
        return a
    h, w = a.shape
    return a[int(BOX[1] * h):int(BOX[3] * h), int(BOX[0] * w):int(BOX[2] * w)]


def blocks(a):
    h, w = a.shape[0] // BLOCK, a.shape[1] // BLOCK
    return a[:h * BLOCK, :w * BLOCK].reshape(h, BLOCK, w, BLOCK).mean((1, 3))


def shifted(b, dx, dy):
    return np.roll(b, (dy, dx), (0, 1))


def residual(a, b):
    """Mean grey difference left after every block of `a` found its best shift in `b`."""
    best = None
    best_shift = None
    for dy in range(-REACH_Y, REACH_Y + 1):
        for dx in range(-REACH_X, REACH_X + 1):
            err = blocks(np.abs(a - shifted(b, dx, dy)))
            if best is None:
                best, best_shift = err, np.zeros(err.shape + (2,), dtype=np.int32)
                best_shift[..., 0], best_shift[..., 1] = dx, dy
                continue
            won = err < best
            best = np.where(won, err, best)
            best_shift[won] = (dx, dy)
    # to a fraction of a pixel: quarter steps round the best whole shift of each block
    for dx, dy in {tuple(s) for s in best_shift.reshape(-1, 2)}:
        here = (best_shift[..., 0] == dx) & (best_shift[..., 1] == dy)
        for fx in (-0.5, -0.25, 0.25, 0.5):
            ox = 1 if fx > 0 else -1
            mix = shifted(b, dx, dy) * (1 - abs(fx)) + shifted(b, dx + ox, dy) * abs(fx)
            err = blocks(np.abs(a - mix))
            best = np.where(here & (err < best), err, best)
    # the frame's rim holds what the shift rolled round, leave it out
    return float(best[1:-1, 1:-1].mean())


def crawl(folder):
    strips = collections.defaultdict(list)
    for path in sorted(glob.glob(os.path.join(folder, "*_f[0-9]*.png"))):
        strips[re.sub(r"_f\d+\.png$", "", os.path.basename(path))].append(path)
    for name, frames in strips.items():
        starts = np.linspace(0, len(frames) - 2, min(PAIRS, len(frames) - 1)).astype(int)
        values = [residual(grey(frames[i]), grey(frames[i + 1])) for i in starts]
        print("%s %s frames=%d residual mean=%.3f worst=%.3f" % (folder, name, len(frames), np.mean(values), np.max(values)))


def means(before, after):
    for path in sorted(glob.glob(os.path.join(before, "*.png"))):
        other = os.path.join(after, os.path.basename(path))
        if not os.path.exists(other) or re.search(r"_f\d+\.png$", path):
            continue
        a, b = grey(path).mean(), grey(other).mean()
        change = 100.0 * (b - a) / max(a, 1e-6)
        print("%-24s before=%7.2f after=%7.2f change=%+5.1f%%%s" % (os.path.basename(path), a, b, change,
                                                                    "  OVER" if abs(change) > 5.0 else ""))


if __name__ == "__main__":
    if len(sys.argv) >= 4 and sys.argv[1] == "mean":
        means(sys.argv[2], sys.argv[3])
    elif len(sys.argv) >= 3 and sys.argv[1] == "crawl":
        for d in sys.argv[2:]:
            if d.startswith("--box="):
                BOX = [float(v) for v in d[6:].split(",")]
            else:
                crawl(d)
    else:
        sys.exit(__doc__)
