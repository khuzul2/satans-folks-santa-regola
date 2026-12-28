"""The heavy cloud cover over the valley by day: a photographed overcast sky as a picture of light and dark.

    python3 -I tools/forge/sky/clouds.py          (needs numpy, Pillow; a few seconds)

Fetches the Poly Haven sky overcast_soil_puresky (CC0) and writes assets/forged/textures/tex_sky_clouds/clouds.webp: once round the sky, from
the zenith at the top down to the horizon, in grey. A pixel is the square root of how much brighter the sky is there than the mean at its height,
over CLOUD_MAX, so that the light in the valley stays what it was; shaders/valley_sky.gdshader lays it over the hour's own colours.
"""
import os
import sys

import numpy as np
from PIL import Image

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), *[".."] * 3))
sys.path.insert(0, os.path.join(ROOT, "tools", "forge", "props"))
import scans  # noqa: E402

SOURCE = "https://dl.polyhaven.org/file/ph-assets/HDRIs/hdr/4k/overcast_soil_puresky_4k.hdr"
OUT = os.path.join(ROOT, "assets", "forged", "textures", "tex_sky_clouds", "clouds.webp")
CLOUD_MAX = 4.0                    # as in shaders/valley_sky.gdshader
SMOOTH_ROWS = 24.0                 # the mean at a height is taken over about so many rows


def radiance(data):
    """The picture of a Radiance .hdr file, linear, as grey."""
    at = data.index(b"\n\n") + 2
    end = data.index(b"\n", at)
    size = data[at:end].split()
    high, wide = int(size[1]), int(size[3])
    at = end + 1
    rows = np.zeros((high, 4, wide), np.uint8)
    for y in range(high):
        assert data[at] == 2 and data[at + 1] == 2, "only run length coded pictures"
        at += 4
        for part in range(4):
            x = 0
            while x < wide:
                n = data[at]
                if n > 128:
                    rows[y, part, x:x + n - 128] = data[at + 1]
                    at, x = at + 2, x + n - 128
                else:
                    rows[y, part, x:x + n] = np.frombuffer(data, np.uint8, n, at + 1)
                    at, x = at + 1 + n, x + n
    light = np.tensordot(np.array([0.2126, 0.7152, 0.0722]), rows[:, :3].astype(np.float64), (0, 1))
    return light * np.ldexp(1.0, rows[:, 3].astype(np.int32) - 136)


def smooth(rows):
    reach = np.arange(-60, 61)
    k = np.exp(-0.5 * (reach / SMOOTH_ROWS) ** 2)
    return np.convolve(np.pad(rows, 60, mode="edge"), k / k.sum(), "valid")


def main():
    path = os.path.join(scans.CACHE, "hdris", os.path.basename(SOURCE))
    if not os.path.exists(path):
        os.makedirs(os.path.dirname(path), exist_ok=True)
        with open(path, "wb") as f:
            f.write(scans.fetch(SOURCE))
    with open(path, "rb") as f:
        sky = radiance(f.read())
    sky = sky[:len(sky) // 2]
    shade = sky / smooth(sky.mean(1))[:, None]
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    Image.fromarray(np.round(np.sqrt(np.clip(shade / CLOUD_MAX, 0, 1)) * 255).astype(np.uint8)).save(OUT, lossless=True, method=6)
    print("clouds.webp %d x %d, %d kB, brightest %.2f of %.1f" % (sky.shape[1], sky.shape[0], os.path.getsize(OUT) // 1024, shade.max(), CLOUD_MAX))


if __name__ == "__main__":
    main()
