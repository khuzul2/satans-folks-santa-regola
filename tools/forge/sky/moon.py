"""The moon's face for the night sky: NASA's photographed mosaic of the near side, small and grey.

    python3 -I tools/forge/sky/moon.py          (needs numpy, Pillow; a second)

Fetches the picture by NASA/GSFC/Arizona State University (public domain) and writes assets/forged/textures/tex_sky_moon/moon.webp: the disc
fills the picture, its brightest parts near white, everything beside it as bright as its rim, so that no dark line shows round the moon.
"""
import io
import os
import sys

import numpy as np
from PIL import Image

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), *[".."] * 3))
sys.path.insert(0, os.path.join(ROOT, "tools", "forge", "props"))
import scans  # noqa: E402

SOURCE = "https://upload.wikimedia.org/wikipedia/commons/c/c9/Moon_nearside_LRO.jpg"
OUT = os.path.join(ROOT, "assets", "forged", "textures", "tex_sky_moon", "moon.webp")
SIDE = 256
BRIGHT = 99.0                      # this share of the disc stays below white, per cent


def main():
    path = os.path.join(scans.CACHE, "sky", os.path.basename(SOURCE))
    if not os.path.exists(path):
        os.makedirs(os.path.dirname(path), exist_ok=True)
        with open(path, "wb") as f:
            f.write(scans.fetch(SOURCE))
    with open(path, "rb") as f:
        face = Image.open(io.BytesIO(f.read())).convert("L")
    high = face.height
    y, x = np.mgrid[0:high, 0:high]
    away = np.hypot(x - (high - 1) / 2, y - (high - 1) / 2) / (high / 2)
    grey = np.asarray(face, np.float32).copy()
    grey[away > 0.985] = grey[(away > 0.93) & (away < 0.985)].mean()
    grey = np.clip(grey / np.percentile(grey[away < 0.985], BRIGHT), 0, 1)
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    Image.fromarray(np.round(grey * 255).astype(np.uint8)).resize((SIDE, SIDE), Image.LANCZOS).save(OUT, lossless=True, method=6)
    print("moon.webp %d x %d, %d kB" % (SIDE, SIDE, os.path.getsize(OUT) // 1024))


if __name__ == "__main__":
    main()
