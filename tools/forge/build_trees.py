#!/usr/bin/env python3
"""build_trees.py (M0-13): tree LODs + billboard atlas for the forged firs pine-1..5, dead firs dead-tree-1..5 and pine-tall-1..3. Deterministic.

  1. writes content_src/models/trees.json (recipe; tints come from build_kit_materials.py, one source of truth)
  2. runs tools/forge/forge_trees.py in Blender through tools/gd.py forge: LOD1/LOD2 glbs, side renders, crossed-card glbs
     -> assets/forged/nature/<tree>_{lod1,lod2,bb}.glb
  3. packs the renders into assets/forged/textures/billboards/tree_atlas.webp (colour bleed into transparent texels,
     a soft vertical gradient for volume), writes assets/forged/materials/mat_billboard_tree.tres
  4. assets/forged/nature/report.json: triangles per level, card size
Usage: python tools/forge/build_trees.py [--skip-blender] [--only=PREFIX]
--only builds the trees whose id starts so and puts them into the atlas and the report that are there: the other cells stay
as they are, texel by texel. Use it: a full run paints every cell anew and drifts from the approved ones, because the shared
tints and textures have moved on since they were made. The forged trees come from tools/forge/forge_mood.py content_src/models/mood.json pine-tall.
Then: python tools/gd.py import ; python tools/gd.py tool res://tools/import/build_tree_scenes.tscn
"""
from __future__ import annotations

import json
import subprocess
import sys
from pathlib import Path

import numpy as np
from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parent))
import build_kit_materials as K  # noqa: E402
from stored import stored  # noqa: E402

ROOT = K.ROOT
FIRS = ["pine-%d" % i for i in range(1, 6)]                           # from tools/forge/build_firs.py, with their levels
SNAGS = ["dead-tree-%d" % i for i in range(1, 6)]                     # from tools/forge/build_bare_trees.py, with their levels
TREES = FIRS + SNAGS
FORGED_TREES = ["pine-tall-%d" % i for i in range(1, 4)]            # their cells follow the others
FORGED_SRC = "assets/forged/nature/%s.glb"
# what the forged trees wear: slot, image, tint on their cards (the bark is a picture too: its pale side shows from afar)
FORGED_MATS = [("Needles_Tall", "assets/forged/textures/tex_pine_needles/albedo.webp", [0.55, 0.62, 0.52]),
               ("Needles_Fir", "assets/forged/textures/tex_fir_boughs/albedo.webp", [0.42, 0.66, 0.25]),
               ("Bark_Tall", "assets/forged/textures/tex_pine_bark/albedo.webp", [0.40, 0.33, 0.27]),
               ("Bark_Snag", "assets/forged/textures/tex_bark_old/albedo.webp", [0.364, 0.398, 0.615]),
               ("Twigs_Bare", "assets/forged/textures/tex_bare_twigs/albedo.webp", [0.32, 0.32, 0.32])]
CELL = (256, 512)
ATLAS = (2048, 2048)
LOD_RATIOS = [0.55, 0.28]
RAW = "captures/m0-13/raw"
OUT_DIR = "assets/forged/nature"
ATLAS_PATH = ROOT / "assets/forged/textures/billboards/tree_atlas.webp"


def recipe() -> dict:
    timber = np.asarray(Image.open(stored(ROOT / "assets/forged/textures/tex_timber/albedo.webp")).convert("RGB"), dtype=np.float32).mean(axis=(0, 1)) / 255.0

    def bark(tint):
        # sRGB mean x tint = what the textured shared material shows on average
        return [float(timber[i] * tint[i]) * 0.5 for i in range(3)]

    mats = {}
    for d in K.FOLIAGE_MATS.values():
        if d["src"] in ("Leaves_Pine", "Leaves", "Leaves_NormalTree", "Leaves_TwistedTree"):
            mats[d["src"]] = {"type": "foliage", "image": "assets/forged/textures/foliage/%s.png" % d["src"], "tint": list(d["tint"])}
    for src, name in (("Bark_NormalTree", "mat_bark"), ("Bark_TwistedTree", "mat_bark"), ("Bark_DeadTree", "mat_bark_dead")):
        t = K.TILED[name]["tint"]
        mats[src] = {"type": "flat", "tint": list(t), "color": bark(t)}
    for slot, image, tint in FORGED_MATS:
        mats[slot] = {"type": "foliage", "image": image, "tint": tint}
    trees = [{"id": t, "src": FORGED_SRC % t, "cell_a": 2 * i, "cell_b": 2 * i + 1, "own_lods": True}
             for i, t in enumerate(TREES + FORGED_TREES)]
    return {"raw_dir": RAW, "out_dir": OUT_DIR, "cell": list(CELL), "atlas": list(ATLAS), "lod_ratios": LOD_RATIOS,
            "materials": mats, "trees": trees}


def dilate(rgb: np.ndarray, a: np.ndarray, iters: int = 6) -> np.ndarray:
    out = rgb.copy()
    known = a > 0.02
    for _ in range(iters):
        acc = np.zeros_like(out)
        cnt = np.zeros(known.shape, dtype=np.float32)
        for dy in (-1, 0, 1):
            for dx in (-1, 0, 1):
                k = np.roll(np.roll(known, dy, 0), dx, 1)
                v = np.roll(np.roll(out, dy, 0), dx, 1)
                acc += v * k[..., None]
                cnt += k
        fill = (~known) & (cnt > 0)
        out[fill] = acc[fill] / cnt[fill][..., None]
        known = known | fill
    return out


def pack(rec: dict, keep: bool = False) -> None:
    """keep: only the cells of the recipe's trees are written, into the atlas that is there."""
    cw, ch = CELL
    whole = np.asarray(Image.open(stored(ATLAS_PATH)).convert("RGBA")) if keep else np.zeros((ATLAS[1], ATLAS[0], 4), dtype=np.uint8)
    whole = whole.copy()
    cols = ATLAS[0] // cw
    for t in rec["trees"]:
        for key, cell in (("a", t["cell_a"]), ("b", t["cell_b"])):
            im = np.asarray(Image.open(ROOT / RAW / ("%s_%s.png" % (t["id"], key))).convert("RGBA"), dtype=np.float32) / 255.0
            rgb, a = im[..., :3], im[..., 3]
            if t.get("own_lods"):
                a = np.clip(a * 1.7, 0, 1)                       # thin boughs must not fall under the alpha cut
            rgb = dilate(rgb, a)
            grad = np.linspace(1.0, 0.72, ch, dtype=np.float32)[:, None, None]  # top -> bottom: darker towards the ground
            rgb = np.clip(rgb * grad, 0, 1)
            x0, y0 = (cell % cols) * cw, (cell // cols) * ch
            whole[y0:y0 + ch, x0:x0 + cw] = (np.dstack([rgb, a]) * 255 + 0.5).astype(np.uint8)
    ATLAS_PATH.parent.mkdir(parents=True, exist_ok=True)
    Image.fromarray(whole, "RGBA").save(ATLAS_PATH.with_suffix(".png"))
    if keep:
        return
    tres = ('[gd_resource type="StandardMaterial3D" load_steps=2 format=3]\n\n'
            '[ext_resource type="Texture2D" path="res://assets/forged/textures/billboards/tree_atlas.webp" id="1_a"]\n\n[resource]\n'
            'resource_name = "mat_billboard_tree"\ntransparency = 2\nalpha_scissor_threshold = 0.5\ncull_mode = 2\n'
            'albedo_texture = ExtResource("1_a")\nroughness = 1.0\ntexture_filter = 5\n')
    (ROOT / "assets/forged/materials/mat_billboard_tree.tres").write_text(tres, newline="\n")


def main() -> None:
    rec = recipe()
    p = ROOT / "content_src/models/trees.json"
    p.parent.mkdir(parents=True, exist_ok=True)
    only = next((a.split("=", 1)[1] for a in sys.argv if a.startswith("--only=")), "")
    if only:                                             # new trees get the colours the others in the atlas were made with
        rec["materials"] = {**rec["materials"], **{k: v for k, v in json.loads(p.read_text())["materials"].items() if k not in {m[0] for m in FORGED_MATS}}}
    p.write_text(json.dumps(rec, indent=1) + "\n", newline="\n")
    if only:
        rec["trees"] = [t for t in rec["trees"] if t["id"].startswith(only)]
        p = ROOT / RAW / "only.json"
        p.parent.mkdir(parents=True, exist_ok=True)
        p.write_text(json.dumps(rec, indent=1) + "\n")
    if "--skip-blender" not in sys.argv:
        r = subprocess.run([sys.executable, str(ROOT / "tools/gd.py"), "forge", "tools/forge/forge_trees.py", p.relative_to(ROOT).as_posix()], cwd=ROOT)
        if r.returncode != 0:
            raise SystemExit("forge failed")
    pack(rec, keep=bool(only))
    rep = json.loads((ROOT / RAW / "report.json").read_text())
    if only:
        rep = {**json.loads((ROOT / OUT_DIR / "report.json").read_text()), **{t["id"]: rep[t["id"]] for t in rec["trees"]}}
    (ROOT / OUT_DIR / "report.json").write_text(json.dumps(rep, indent=1, sort_keys=True) + "\n", newline="\n")
    print("trees:", {k: v["lod_tris"] for k, v in rep.items()})


if __name__ == "__main__":
    main()
