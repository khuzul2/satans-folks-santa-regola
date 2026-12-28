#!/usr/bin/env python3
"""The bark of the bare trees (P3-155) from Poly Haven's bark_brown_02 (CC0, polyhaven.com/a/bark_brown_02): assets/forged/textures/tex_bark_old.

    python -I tools/forge/bark_source.py <folder with Diffuse.jpg, nor_gl.jpg and arm.jpg at 1K>

A light filter only (art-direction.md 4.3): the smallest photo noise goes, the furrows stay; moss and rust stains are drawn most of the way to the
bark's own grey brown, because bare wood carries no green in this valley. The baked shade is lifted, or the crevice ink blackens every furrow.
"""
from __future__ import annotations

import sys
from pathlib import Path

import numpy as np
from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parent))
import paint_textures as P  # noqa: E402

COLOUR, SHADE_FLOOR = 0.35, 0.50                 # share of the stains' own colour that stays; the darkest baked shade
GREY = np.array([0.299, 0.587, 0.114], np.float32)


def main() -> None:
    folder, out = Path(sys.argv[1]), Path(P.OUT) / "tex_bark_old"
    raw = {k: np.asarray(Image.open(folder / (k + ".jpg")).convert("RGB")) for k in ("Diffuse", "nor_gl", "arm")}
    img = P.kuwahara(raw["Diffuse"].astype(np.float32) / 255, 1)
    lum = (img @ GREY)[..., None]
    broad = P.gauss(lum, 60.0)
    lum = lum * (broad.mean() / broad) ** 0.5                                    # half of the large pale and dark streaks: they repeat every metre
    hue = img.mean((0, 1)) / (img.mean((0, 1)) @ GREY)
    own = img / np.maximum((img @ GREY)[..., None], 1e-3)
    img = np.clip(lum * (hue * (1 - COLOUR) + own * COLOUR), 0, 1)
    arm = raw["arm"].astype(np.float32) / 255
    P.save_png((img * 255 + 0.5).astype(np.uint8), str(out / "albedo.png"))
    P.save_png(raw["nor_gl"], str(out / "normal.png"))
    P.save_png((arm[..., 1] * 255 + 0.5).astype(np.uint8), str(out / "roughness.png"))
    P.save_png(((SHADE_FLOOR + (1 - SHADE_FLOOR) * np.clip(arm[..., 0] / 0.75, 0, 1)) * 255 + 0.5).astype(np.uint8), str(out / "ao.png"))
    print("tex_bark_old: mean", (img.mean((0, 1)) * 255).round(1))


if __name__ == "__main__":
    main()
