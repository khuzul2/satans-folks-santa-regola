"""Rust with ragged rims on bodies that are finished: python3 tools/forge/people/rust_rims.py <id> ...
Until 2026-12-29 paint.py painted rust from noise whose cells lie along the axes, and it stood on helmets and plates as small squares.
This moves the paint of the iron (rough.g) to and fro by a few pixels, so that the straight sides break up; paint.py does it itself since.
Not twice on one body: the picture is saved with a little loss each time."""
import os
import sys

import numpy as np
import scipy.ndimage as nd
from PIL import Image

BODIES = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../../assets/forged/characters")
WAVES = ((9.0, 60, 0), (4.0, 18, 100), (2.6, 6, 200), (2.4, 2, 300))       # pixels to and fro, pixels from wave to wave, seed
RIM = 14.0                                                                 # so near its edge a patch of the sheet keeps still


def noise(shape, cell, seed):
    rng = np.random.default_rng(seed)
    grid = rng.random([s // cell + 4 for s in shape]).astype(np.float32)
    return (nd.zoom(grid, cell, order=3)[:shape[0], :shape[1]] - 0.5) * 2


def moved(picture, inside, at):
    """`picture` read at the places `at`; beyond the patch it goes on as at its edge, so nothing of the neighbours comes in."""
    near = tuple(nd.distance_transform_edt(~nd.binary_erosion(inside, iterations=3), return_distances=False, return_indices=True))
    out = picture.copy()
    for k in range(3):
        one = np.where(inside, picture[..., k], picture[..., k][near]).astype(np.float32)
        out[..., k][inside] = np.clip(nd.map_coordinates(one, at, order=1, mode="nearest") + 0.5, 0, 255).astype(np.uint8)[inside]
    return out


def ragged(body):
    path = os.path.join(BODIES, body, body)
    colour, rough = np.array(Image.open(path + "_albedo.webp")), np.array(Image.open(path + "_rough.webp").convert("RGB"))
    big = len(colour)
    iron = np.asarray(Image.fromarray(rough[..., 1]).resize((big, big), Image.BILINEAR)) > 40
    patches, _ = nd.label(nd.binary_closing(iron, iterations=3))
    for k, box in enumerate(nd.find_objects(patches)):
        box = tuple(slice(b.start // 2 * 2, min(b.stop + b.stop % 2, big)) for b in box)
        inside = patches[box] == k + 1
        if inside.sum() < 900:
            continue
        free = np.clip((nd.distance_transform_edt(np.pad(inside, 1))[1:-1, 1:-1] - 2) / RIM, 0, 1)
        at = [np.mgrid[:inside.shape[0], :inside.shape[1]][axis] + free * sum(far * noise(inside.shape, cell, k * 7 + axis + seed) for far, cell, seed in WAVES)
              for axis in (0, 1)]
        colour[box] = moved(colour[box], inside, at)
        half = tuple(slice(b.start // 2, b.stop // 2) for b in box)
        rough[half] = moved(rough[half], inside[::2, ::2], [a[::2, ::2] / 2 for a in at])
    Image.fromarray(colour).save(path + "_albedo.webp", quality=96, method=4, exact=True)
    Image.fromarray(rough).save(path + "_rough.webp", quality=96, method=4)
    print(body, int(iron.sum()), "pixels of iron")


if __name__ == "__main__":
    for name in sys.argv[1:]:
        ragged(name)
