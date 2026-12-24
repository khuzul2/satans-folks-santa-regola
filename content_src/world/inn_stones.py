"""The inn yard's mud rule, worked out once (MOOD-6): the ground read it from noise five times a pixel.

Reads assets/forged/world/splat.png and shaders/inc/noise_lattice.png, with the yard's numbers from
shaders/inc/puddle.gdshaderinc, and writes assets/forged/world/inn_stones.png: a square round the yard's middle,
INN_BAKE_HALF m each way (the include's inn_bake_half), RGB, read linear:
  R  how much the place is paving (field below), for the joints and far off
  G  what a whole stone whose centre lies here is: paving, or (0) left to the mud; a single covered stone among
     paving stays paving
Run again after any change of the yard's numbers or of splat.png: python content_src/world/inn_stones.py
(tests/unit/render/test_inn_yard.gd holds the picture to the rule). The yard's numbers it was made with are written
beside it, to assets/forged/world/inn_stones.json: the test compares them with the include's.
"""
import json
import re
from pathlib import Path

import numpy as np
from PIL import Image

from splat import fix_alpha_border

ROOT = Path(__file__).resolve().parents[2]
INCLUDE = ROOT / "shaders/inc/puddle.gdshaderinc"
OUT = ROOT / "assets/forged/world/inn_stones.png"
USED = ("inn_yard", "inn_door", "inn_stone_step", "inn_bake_half")
SIZE = 512
WORLD_HALF = 512.0


def uniform(name):
    text = INCLUDE.read_text(encoding="utf-8")
    found = re.search(r"uniform (?:float|vec\d) %s = (?:vec\d\()?([^;)]*)\)?;" % name, text)
    return [float(v) for v in found.group(1).split(",")]


def smoothstep(a, b, x):
    t = np.clip((x - a) / (b - a), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def bilinear(image, x, y):
    """Texel positions (x, y), wrapping."""
    x0, y0 = np.floor(x).astype(int), np.floor(y).astype(int)
    fx, fy = x - x0, y - y0
    h, w = image.shape[:2]
    if image.ndim == 3:
        fx, fy = fx[..., None], fy[..., None]
    at = lambda dy, dx: image[(y0 + dy) % h, (x0 + dx) % w]
    top = at(0, 0) * (1.0 - fx) + at(0, 1) * fx
    return top * (1.0 - fy) + (at(1, 0) * (1.0 - fx) + at(1, 1) * fx) * fy


class Yard:
    def __init__(self):
        self.yard = uniform("inn_yard")
        self.door = uniform("inn_door")
        self.step = uniform("inn_stone_step")[0]
        self.half = uniform("inn_bake_half")[0]
        self.lattice = np.asarray(Image.open(ROOT / "shaders/inc/noise_lattice.png").convert("RGBA"), np.float64)[..., 0] / 255.0
        splat = fix_alpha_border(np.asarray(Image.open(ROOT / "assets/forged/world/splat.png").convert("RGBA")))
        self.splat = splat.astype(np.float64) / 255.0

    def noise(self, x, y):
        ix, iy = np.floor(x), np.floor(y)
        fx, fy = x - ix, y - iy
        return bilinear(self.lattice, ix + fx * fx * (3.0 - 2.0 * fx), iy + fy * fy * (3.0 - 2.0 * fy))

    def field(self, x, z):
        """How much the place is paving: the path's bare earth, ragged, inside the yard judged at the place."""
        cx, cz, core, outer = self.yard
        d = np.hypot(x - cx, z - cz)
        yard = np.where(d < outer + 2.0, 1.0 - smoothstep(core, outer, d + (self.noise(x * 0.7, z * 0.7) - 0.5) * 3.0), 0.0)
        w = bilinear(self.splat, x + WORLD_HALF - 0.5, z + WORLD_HALF - 0.5)
        bare = w[..., 0] / np.maximum(w.sum(axis=-1), 0.0001)
        ragged = (self.noise(x * 1.7 + 3.0, z * 1.7 + 3.0) - 0.5) * 0.22 + (self.noise(x * 5.0, z * 5.0) - 0.5) * 0.08
        at_door = 1.0 - smoothstep(1.5, self.door[2], np.hypot(x - self.door[0], z - self.door[1]))
        return smoothstep(0.35, 0.7, yard + (self.noise(x * 3.1 + 11.0, z * 3.1 + 11.0) - 0.5) * 0.55) \
            * smoothstep(0.67, 0.86, bare + ragged - 0.14 * at_door)

    def whole(self, x, z):
        s = self.step
        beside = np.minimum(np.minimum(self.field(x + s, z), self.field(x - s, z)),
                            np.minimum(self.field(x, z + s), self.field(x, z - s)))
        return np.where((self.field(x, z) >= 0.5) | (beside >= 0.5), 1.0, 0.0)


def bake():
    rule = Yard()
    axis = ((np.arange(SIZE) + 0.5) / SIZE * 2.0 - 1.0) * rule.half
    x, z = np.meshgrid(rule.yard[0] + axis, rule.yard[1] + axis)
    out = np.zeros((SIZE, SIZE, 3), dtype=np.uint8)
    out[..., 0] = np.floor(rule.field(x, z) * 255.0 + 0.5)
    out[..., 1] = np.floor(rule.whole(x, z) * 255.0 + 0.5)
    return out


if __name__ == "__main__":
    px = bake()
    Image.fromarray(px, "RGB").save(OUT)
    OUT.with_suffix(".json").write_text(json.dumps({name: uniform(name) for name in USED}) + "\n", encoding="utf-8", newline="\n")
    print("paving share %.3f, stones' %.3f, edge %d" % (px[..., 0].mean() / 255.0, px[..., 1].mean() / 255.0,
          max(px[0].max(), px[-1].max(), px[:, 0].max(), px[:, -1].max())))
