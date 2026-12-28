#!/usr/bin/env python3
"""The floor of the woods as the terrain wears it: needles, twigs, moss and old leaves, 8 m to the tile.

    python -I tools/forge/ground/woods.py <folder of the scans> [--out <folder>] [--size 4096]

The folder holds four Poly Haven scans (CC0) at 2K, as <id>_<Map>_2k.jpg with the maps Diffuse, nor_gl, Displacement, AO and Rough, of
forrest_ground_03, forest_leaves_04, forrest_ground_01 and dry_decay_leaves; they are not part of the repository.
Writes <out>/tex_ground_woods/{albedo,normal,relief}.webp (relief: r occlusion, g height, b roughness); <out> is assets/forged/textures
unless said otherwise. The colour is grey but for the moss, which is green: shaders/master_world.gdshader gives the rest the tint of the
ground there. Put together like the mud (mud.py), its brightness that of tex_forest_floor, the painted floor it lies over.
"""
from __future__ import annotations

import argparse
import sys
from pathlib import Path

import numpy as np
from PIL import Image
from scipy import ndimage as nd

sys.path.insert(0, str(Path(__file__).resolve().parent))
import mud  # noqa: E402

SCANS = (("forest_leaves_04", 1.5), ("forrest_ground_03", 2.0), ("forrest_ground_01", 2.0), ("dry_decay_leaves", 1.7))
SHARES = (0.44, 0.68, 0.88)
RAGGED = 1.3
LUMPS_M = 0.035                                        # between the hollows and the humps that lie under the litter
MOSS = np.array([.74, 1.12, .62], np.float32)          # its colour at brightness 1


def lumps(z: dict[str, np.ndarray], n: int) -> np.ndarray:
    """Raises humps of 0.2 to 0.7 m under the litter, in height and normal; returns them, 0 to 1."""
    hump = mud.fbm(n, 12, 3, 21)
    hump = np.clip((hump - np.percentile(hump, 1)) / np.ptp(np.percentile(hump, (1, 99))), 0, 1)
    h = hump * LUMPS_M
    z["h"] += h
    k = n / mud.TILE_M / 2
    z["n"][..., 0] -= (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * k * z["n"][..., 2]
    z["n"][..., 1] += (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * k * z["n"][..., 2]
    return hump


def grade(z: dict[str, np.ndarray], hump: np.ndarray, flat: np.ndarray, mean: float) -> np.ndarray:
    """Colour of the tile, linear: the scans' light and dark, wider; moss on some of the humps, under the twigs and leaves."""
    n = hump.shape[0]
    l = z["d"] @ mud.LUMA
    r = l / l.mean()
    r = np.clip(1 + (r - 1) * 1.35, .18, 3.0)
    lg = np.log(r)
    r = r * np.exp(np.clip((lg - nd.gaussian_filter(lg, 6, mode="wrap")) * .5, -.6, .6))
    r *= .72 + .56 * hump                                                 # the hollows keep the dark, rotten leaves
    twig = np.clip((flat - nd.gaussian_filter(flat, 5, mode="wrap")) / .0025, 0, 1)
    grown = mud.fbm(n, 5, 2, 33) * .9 + hump * .22 + (mud.fbm(n, 96, 3, 34) - .5) * .5
    edge = np.percentile(grown, 78)
    moss = np.clip((grown - edge) / .035, 0, 1) * (1 - twig)
    r = r * (1 - moss) + np.clip(r, .45, 1.5) * .8 * moss
    d = r[..., None] * (1 + moss[..., None] * (MOSS / (MOSS @ mud.LUMA) - 1))
    return d * mean / (d @ mud.LUMA).mean()


def main() -> None:
    args = argparse.ArgumentParser(description="The floor of the woods.")
    args.add_argument("scans", type=Path, help="folder of the Poly Haven scans")
    args.add_argument("--out", type=Path, default=mud.TEXTURES, help="folder of the texture sets")
    args.add_argument("--size", type=int, default=4096, help="pixels across the colour and normal, 2048 or more")
    a = args.parse_args()
    out = a.out / "tex_ground_woods"
    out.mkdir(parents=True, exist_ok=True)
    old = mud.linear(np.asarray(Image.open(mud.TEXTURES / "tex_forest_floor/albedo.png").convert("RGB"), np.float32) / 255)
    z = mud.compose(a.scans, a.size, SCANS, SHARES, RAGGED, True)
    flat = z["h"].copy()
    hump = lumps(z, a.size)
    mean = float((old @ mud.LUMA).mean())
    Image.fromarray(mud.bytes_of(np.clip(mud.srgb(grade(z, hump, flat, mean)), 0, 1))).save(out / "albedo.webp", quality=76, method=4)
    mud.export_relief(z, out, 1.5, "brightness %.3f" % mean, (78, 86))      # litter hides more than mud: 14 instead of 20 MB


if __name__ == "__main__":
    main()
