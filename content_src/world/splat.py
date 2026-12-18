"""Ground weights for the valley (architecture.md 8.2).

Writes content_src/world/out/splat.png, RGBA 8-bit, 1024 x 1024, pixel (px, py)
centred at x = -512 + px + 0.5, z = -512 + py + 0.5.
Channels: R mud, G forest floor, B rock, A cobble. The four weights sum to 255.

Run:  python content_src/world/splat.py
"""
import math
from pathlib import Path

import numpy as np
from PIL import Image

import height_base as hb

VILLAGE_RADIUS = 125.0
ROCK_SLOPE_LOW = 32.0   # degrees where rock starts to show
ROCK_SLOPE_HIGH = 46.0  # degrees where the ground is fully rock
SQUARE_COBBLE_RADIUS = 18.0
CHURCHYARD_CENTRE = (0.0, -34.0)
CHURCHYARD_RADIUS = 13.0


def disc(cx, cz, radius, fade):
    d = np.hypot(hb.XX - cx, hb.ZZ - cz)
    return 1.0 - hb.smoothstep(radius, radius + fade, d)


def weights(res):
    h = res["height"].astype(np.float64)
    masks = res["masks"]
    gz, gx = np.gradient(h)
    slope = np.degrees(np.arctan(np.hypot(gx, gz)))
    r = np.hypot(hb.XX, hb.ZZ)

    village = 1.0 - hb.smoothstep(VILLAGE_RADIUS - 15.0, VILLAGE_RADIUS + 15.0, r)
    mud = np.maximum.reduce([village * 0.85, masks["road"], masks["poi"] * 0.7])
    forest = 1.0 - mud
    rock = hb.smoothstep(ROCK_SLOPE_LOW, ROCK_SLOPE_HIGH, slope)
    rock = np.maximum(rock, hb.smoothstep(60.0, 120.0, h) * 0.6)
    mud *= 1.0 - rock
    forest *= 1.0 - rock
    cobble = np.maximum(disc(0.0, 0.0, SQUARE_COBBLE_RADIUS, 3.0),
                        disc(CHURCHYARD_CENTRE[0], CHURCHYARD_CENTRE[1], CHURCHYARD_RADIUS, 3.0))
    mud *= 1.0 - cobble
    forest *= 1.0 - cobble
    rock *= 1.0 - cobble
    return np.stack([mud, forest, rock, cobble], axis=-1)  # N x N x 4, sums to 1


def to_pixels(w):
    # Vertices (1025) to pixel centres (1024): average the four corners.
    p = 0.25 * (w[:-1, :-1] + w[1:, :-1] + w[:-1, 1:] + w[1:, 1:])
    p /= p.sum(axis=-1, keepdims=True)
    q = np.floor(p * 255.0 + 0.5).astype(np.int32)
    diff = 255 - q.sum(axis=-1)
    big = np.argmax(q, axis=-1)
    rows, cols = np.indices(big.shape)
    q[rows, cols, big] += diff
    return q.astype(np.uint8)


def write_preview(px, path):
    colours = np.array([[78, 56, 38], [40, 52, 26], [118, 112, 104], [128, 122, 112]], dtype=np.float64)
    img = (px.astype(np.float64) / 255.0) @ colours
    Image.fromarray(img.astype(np.uint8)).save(path)


def main():
    hb.OUT.mkdir(exist_ok=True)
    res = hb.generate()
    px = to_pixels(weights(res))
    Image.fromarray(px, "RGBA").save(hb.OUT / "splat.png")
    write_preview(px, hb.OUT / "preview_splat.png")
    print("splat means (mud, forest, rock, cobble):", (px.reshape(-1, 4).mean(axis=0) / 255.0).round(3))


if __name__ == "__main__":
    main()
