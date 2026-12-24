"""Bakes shaders/inc/noise_lattice.png: the hash lattice behind nz_value (shaders/inc/noise.gdshaderinc), so the ground
reads a value-noise cell in one texture tap instead of hashing its four corners (MOOD-6 cost). Texel (x, y) is the
hash of lattice point (x, y), wrapped to -128..127: only inside that range is the baked noise the computed noise (to
within one 255th; +-55 m at 2.3 cells a metre, +-12 m at 11); further out it repeats every 256 cells. Run: python tools/world/make_noise_lattice.py
"""
from pathlib import Path

import numpy as np
from PIL import Image

SIZE = 256


def fract(a: np.ndarray) -> np.ndarray:
    return a - np.floor(a)


def main() -> None:
    f = np.float32
    i = np.arange(SIZE, dtype=np.float32)
    i[SIZE // 2:] -= f(SIZE)
    x, y = np.meshgrid(i, i)
    px, py, pz = fract(x * f(0.1031)), fract(y * f(0.1031)), fract(x * f(0.1031))
    d = px * (py + f(33.33)) + py * (pz + f(33.33)) + pz * (px + f(33.33))
    px, py, pz = px + d, py + d, pz + d
    h = fract((px + py) * pz)
    out = Path(__file__).resolve().parents[2] / "shaders" / "inc" / "noise_lattice.png"
    Image.fromarray(np.round(h * 255.0).astype(np.uint8), mode="L").save(out, optimize=True)
    print(out.name, out.stat().st_size, "bytes")


if __name__ == "__main__":
    main()
