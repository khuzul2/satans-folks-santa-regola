"""The surfaces of the houses' shells, from Poly Haven scans (CC0) as they are: no paint filter (art-direction 4.3, loosened 2026-12-27).
A rubble wall with the height picture that bends its geometry (build.py); granite without joints, lime plaster and one old board, whose joints, edges and
gaps are modelled, so none may be in the picture.
    python3 tools/forge/houses/surfaces.py [tex_house_rubble ...]     (needs the network; writes assets/forged/textures/tex_house_*)"""
import io
import json
import os
import re
import sys
import urllib.request

import numpy as np
from PIL import Image

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
from stored import stored  # noqa: E402

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "../../.."))
OUT = os.path.join(ROOT, "assets/forged/textures")
LIKE = os.path.join(OUT, "tex_timber")          # whose import settings they take
SCANS = {"tex_house_rubble": "broken_wall", "tex_house_stone": "rock_boulder_dry", "tex_house_plaster": "worn_mossy_plasterwall", "tex_house_wood": "rough_wood"}
SIZE = {"tex_house_rubble": "2k"}
RELIEF = os.path.join(ROOT, "content_src/houses/rubble_height.png")
MAPS = {"albedo": "Diffuse", "normal": "nor_gl", "roughness": "Rough", "ao": "AO"}


def fetch(url):
    return urllib.request.urlopen(urllib.request.Request(url, headers={"User-Agent": "game-asset-fetch/1.0"}), timeout=60).read()


def grey(picture):
    a = np.asarray(picture).astype(float)
    a = a if a.ndim == 2 else a[..., 0]
    return Image.fromarray((a / (65535 if a.max() > 255 else 255) * 255).round().astype("u1"), "L")


def centred(picture):
    """A normal map whose picture was saved with the curve of colours (broken_wall's is): without this every stone leans up and to the right,
    away from the lamps."""
    a = np.asarray(picture).astype(float) / 255
    if np.abs(a[..., :2].mean((0, 1)) - 0.5).max() < 0.1:
        return picture
    n = np.where(a <= 0.04045, a / 12.92, ((a + 0.055) / 1.055) ** 2.4) * 2 - 1
    n /= np.maximum(np.linalg.norm(n, axis=2, keepdims=True), 1e-6)
    return Image.fromarray(((n + 1) * 127.5).round().astype("u1"), "RGB")


def main(names):
    for name, scan in SCANS.items():
        if names and name not in names:
            continue
        files = json.loads(fetch("https://api.polyhaven.com/files/" + scan))
        os.makedirs(os.path.join(OUT, name), exist_ok=True)
        for ours, theirs in MAPS.items():
            picture = Image.open(io.BytesIO(fetch(files[theirs][SIZE.get(name, "1k")]["png"]["url"])))
            if ours in ("roughness", "ao"):
                picture = grey(picture)
            else:
                picture = picture.convert("RGB")
            if ours == "normal":
                picture = centred(picture)
            path = os.path.join(OUT, name, ours + ".png")
            picture.save(path)
            if not os.path.exists(stored(path + ".import")):
                like = open(stored(os.path.join(LIKE, ours + ".png.import")), encoding="utf-8").read()
                like = re.sub(r'^(uid|path[.\w]*|dest_files)=.*\n', "", like, flags=re.M).replace("tex_timber", name).replace(ours + ".webp", ours + ".png")
                open(path + ".import", "w", encoding="utf-8", newline="\n").write(like)
        if name == "tex_house_rubble":
            os.makedirs(os.path.dirname(RELIEF), exist_ok=True)
            grey(Image.open(io.BytesIO(fetch(files["Displacement"]["1k"]["png"]["url"])))).save(RELIEF)
        print(name, scan)


if __name__ == "__main__":
    main(sys.argv[1:])
