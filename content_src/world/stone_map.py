"""The stones of the cobble texture, one by one (MOOD-6), so that mud stops at joints: a whole stone shows or none.

Reads assets/forged/textures/tex_cobble/ao.png (joints are dark) and writes assets/forged/world/cobble_stones.png,
which repeats with that texture tile for tile. 512 x 512, RGB, to be read nearest and without mipmaps:
  R, G  from this pixel to the centre of its stone, as a share of the tile: offset / OFFSET_SPAN + 0.5
  B     the stone's own random number, 1 to 255; 0 in a joint
Run: python content_src/world/stone_map.py
"""
import sys
from collections import deque
from pathlib import Path

import numpy as np
from PIL import Image, ImageFilter

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools/forge"))
from stored import stored  # noqa: E402
SOURCE = ROOT / "assets/forged/textures/tex_cobble/ao.png"
OUT = ROOT / "assets/forged/world/cobble_stones.png"
SIZE = 512
OFFSET_SPAN = 0.5          # the offsets reach a quarter of the tile either way: more than any stone's half width
SMALLEST_PX = 250          # a lighter speck in the joints is no stone
SEED = 6
EDGE_CLEAR_PX = 3.0


def components(mask):
    """Labels of the connected stone pixels on a surface that wraps at its edges; 0 is joint."""
    size = mask.shape[0]
    labels = np.zeros(mask.shape, dtype=np.int32)
    found = []
    for start in zip(*np.nonzero(mask)):
        if labels[start]:
            continue
        label = len(found) + 1
        labels[start] = label
        queue, pixels = deque([(int(start[0]), int(start[1]), 0, 0)]), []
        while queue:
            y, x, wy, wx = queue.popleft()           # wy, wx: whole tiles crossed, so a stone on the edge stays whole
            pixels.append((y + wy * size, x + wx * size))
            for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                ny, nx = y + dy, x + dx
                ty, tx = ny % size, nx % size
                if mask[ty, tx] and not labels[ty, tx]:
                    labels[ty, tx] = label
                    queue.append((ty, tx, wy + ny // size, wx + nx // size))
        found.append(np.array(pixels))
    return labels, found


def bake(ao, threshold=None):
    soft = ao.resize((SIZE, SIZE), Image.LANCZOS).filter(ImageFilter.BoxBlur(1.5))
    a = np.asarray(soft, dtype=np.float64)
    if threshold is None:
        threshold = np.percentile(a, 38.0)
    labels, found = components(a > threshold)
    rng = np.random.default_rng(SEED)
    out = np.zeros((SIZE, SIZE, 3), dtype=np.uint8)
    out[..., :2] = 128
    stones = 0
    for index, pixels in enumerate(found):
        if len(pixels) < SMALLEST_PX:
            continue
        stones += 1
        centre = pixels.mean(axis=0)
        # a centre on the tile's edge would be read now in one copy of the tile, now in the next, and split the stone
        for axis in (0, 1):
            at = centre[axis] % SIZE
            centre[axis] += max(0.0, EDGE_CLEAR_PX - at) - max(0.0, at - (SIZE - EDGE_CLEAR_PX))
        ys, xs = pixels[:, 0] % SIZE, pixels[:, 1] % SIZE
        for axis, channel in ((1, 0), (0, 1)):      # R from x, G from y
            share = (centre[axis] - pixels[:, axis]) / SIZE
            out[ys, xs, channel] = np.clip(np.floor((share / OFFSET_SPAN + 0.5) * 255.0 + 0.5), 0, 255)
        out[ys, xs, 2] = rng.integers(1, 256)
    return out, stones, found


if __name__ == "__main__":
    px, count, parts = bake(Image.open(stored(SOURCE)).convert("L"))
    Image.fromarray(px, "RGB").save(OUT)
    sizes = sorted(len(p) for p in parts if len(p) >= SMALLEST_PX)
    print("stones %d, pixels %d to %d, stone share %.2f" % (count, sizes[0], sizes[-1], (px[..., 2] > 0).mean()))
