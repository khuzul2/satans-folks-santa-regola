"""Where a body wears iron, and how rough it is there: written into its <id>_rough.png, the map master_skin reads anyway.

Run: python tools/forge/iron_map.py [en_brigand_b ...] [--check]        (no id: every body with iron; --check: exit 1 when a map would change)
bake_body_albedo.py calls paint() after every bake. Needs bpy only to read a PNG. Running it again gives the same file.

  R  roughness, as before; on iron 0.42 to 0.62 on worn metal, up to 0.82 on rust
  G  iron: 0 on everything else, 1 on worn metal, about 0.35 on rust (read only by a material with iron_amount, skin_materials.json)
  B  as R was in the grey map
Iron is known by the recipe's colour of the vertices: iron, iron_dark, chain, shieldr (a rim). (A buckle shares its texels with the pouch and stays as it is.) The
painted albedo is not touched: the metal takes its darker, harder look from the shader.
"""
from __future__ import annotations

import json
import sys
from pathlib import Path

import bpy  # noqa: F401  first: it provides bmesh
import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
import forge_common as fc  # noqa: E402
from glb_edit import Glb  # noqa: E402

KEYS = ("iron", "iron_dark", "chain", "shieldr")
SAME_COLOUR = 0.003
SPREAD = 3                  # texels past the edge of a piece, so a mipmap does not bring wool back in
WORN = (0.42, 0.62)         # roughness of bare iron, by the fine grain
RUST_ROUGH = 0.82
RUST_IRON = 0.35


def linear(hexs: str) -> np.ndarray:
    c = np.array([int(hexs.lstrip("#")[i:i + 2], 16) / 255.0 for i in (0, 2, 4)])
    return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)


def colours(rec: dict) -> list[np.ndarray]:
    return [linear(rec["colours"][k]) for k in KEYS if k in rec["colours"]]


def texels(glb: Glb, cols: list[np.ndarray], size: int) -> np.ndarray:
    """The texels of all triangles whose three vertices are iron, but none that another triangle uses; row 0 is v 0 of glTF, the top of the image."""
    prim = glb.doc["meshes"][0]["primitives"][0]
    att = prim["attributes"]
    raw = glb.view(att["COLOR_0"])
    colour = raw[:, :3].astype(float) / (1.0 if raw.dtype.kind == "f" else np.iinfo(raw.dtype).max)
    iron = np.zeros(len(colour), dtype=bool)
    for c in cols:
        iron |= np.abs(colour - c).max(axis=1) < SAME_COLOUR
    iron &= glb.view(att["TEXCOORD_1"])[:, 1] < 0.95                    # not the caps of a cut
    uv = glb.view(att["TEXCOORD_0"]).astype(float) * size
    tris = glb.view(prim["indices"]).reshape(-1, 3).astype(int)
    metal = iron[tris].all(axis=1)
    out = _fill(uv[tris[metal]], size)
    for _ in range(SPREAD if out.any() else 0):
        out = out | np.roll(out, 1, 0) | np.roll(out, -1, 0) | np.roll(out, 1, 1) | np.roll(out, -1, 1)
    return out & ~_fill(uv[tris[~metal]], size) if out.any() else out


def _fill(shapes: np.ndarray, size: int) -> np.ndarray:
    out = np.zeros((size, size), dtype=bool)
    for t in shapes:
        x0, y0 = np.maximum(np.floor(t.min(axis=0)).astype(int), 0)
        x1, y1 = np.minimum(np.ceil(t.max(axis=0)).astype(int), size - 1)
        d = (t[1, 1] - t[2, 1]) * (t[0, 0] - t[2, 0]) + (t[2, 0] - t[1, 0]) * (t[0, 1] - t[2, 1])
        if abs(d) < 1e-9:
            continue
        x, y = np.meshgrid(np.arange(x0, x1 + 1) + 0.5, np.arange(y0, y1 + 1) + 0.5)
        a = ((t[1, 1] - t[2, 1]) * (x - t[2, 0]) + (t[2, 0] - t[1, 0]) * (y - t[2, 1])) / d
        b = ((t[2, 1] - t[0, 1]) * (x - t[2, 0]) + (t[0, 0] - t[2, 0]) * (y - t[2, 1])) / d
        out[y0:y1 + 1, x0:x1 + 1] |= (a >= -0.02) & (b >= -0.02) & (1.0 - a - b >= -0.02)
    return out


def noise(rng: np.random.Generator, size: int, cell: int) -> np.ndarray:
    """Smooth noise 0 to 1 with cells of `cell` texels."""
    n = size // cell + 2
    g = rng.random((n, n))
    p = np.arange(size) / cell
    i = p.astype(int)
    f = p - i
    f = f * f * (3.0 - 2.0 * f)
    rows = g[i] * (1.0 - f)[:, None] + g[i + 1] * f[:, None]
    return rows[:, i] * (1.0 - f) + rows[:, i + 1] * f


def paint(cid: str, check: bool = False) -> bool:
    folder = fc.ROOT / "assets/forged/characters" / cid
    cols = colours(json.loads((fc.ROOT / f"content_src/characters/{cid}.json").read_text(encoding="utf-8")))
    if not cols:
        return False
    path = folder / f"{cid}_rough.png"
    was = np.round(fc._read_png(path)[::-1, :, :3] * 255.0).astype(np.uint8)
    size = was.shape[0]
    here = texels(Glb(folder / f"{cid}.glb"), cols, size)
    if not here.any():                                  # the recipe has the colour, the body wears none of it
        return False
    rng = np.random.default_rng(sum(ord(ch) * (i + 1) for i, ch in enumerate(cid)))
    fine = 0.5 * noise(rng, size, 3) + 0.5 * noise(rng, size, 7)
    spots = 0.55 * noise(rng, size, 17) + 0.30 * noise(rng, size, 8) + 0.15 * noise(rng, size, 3)
    rust = np.clip((spots - 0.50) / 0.12, 0.0, 1.0)
    rust = rust * rust * (3.0 - 2.0 * rust)
    rough = (WORN[0] + (WORN[1] - WORN[0]) * fine) * (1.0 - rust) + RUST_ROUGH * rust
    now = np.stack([was[..., 2], np.zeros_like(was[..., 2]), was[..., 2]], axis=2)
    now[here, 0] = np.round(rough[here] * 255.0)
    now[here, 1] = np.round((1.0 + (RUST_IRON - 1.0) * rust[here]) * 255.0)
    changed = bool((now != was).any())
    if changed and not check:
        fc._write_png(path, now)
    r = rough[here]
    fc.log(f"{cid}: {int(here.sum())} texels of iron, roughness {np.median(r):.2f} ({np.percentile(r, 5):.2f} to {np.percentile(r, 95):.2f}), "
           f"was {np.median(was[here, 2]) / 255.0:.2f}{'' if changed else ', no change'}")
    return changed


def main() -> int:
    ids = [a for a in sys.argv[1:] if a.startswith("en_")] or sorted(p.parent.name for p in (fc.ROOT / "assets/forged/characters").glob("en_*/en_*.glb"))
    check = "--check" in sys.argv
    changed = [paint(cid, check) for cid in ids]
    return 1 if check and any(changed) else 0


if __name__ == "__main__":
    sys.exit(main())
