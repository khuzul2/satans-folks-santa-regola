"""Flat black outlines of the named stones from eight sides, as large as they stand 60 m away on a 1080p picture of 70 degrees, and
the contact sheet: one day picture and the outlines per stone (LORE-1). Reads the finished .glb files, no Blender.

    python tools/forge/named_stones_sheet.py <out.png>                      outlines only: large, and below at their size at 60 m
    python tools/forge/named_stones_sheet.py <out.png> <folder> <pattern>   with the pictures <folder>/<pattern>, {id} in it, on the left
"""
from __future__ import annotations

import json
import math
import struct
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[2]
STONES = ROOT / "assets" / "forged" / "props" / "named_stones"
SIDES = 8
PX_AT_60 = 540.0 / math.tan(math.radians(35.0)) / 60.0      # pixels per metre
FOG, STONE, GROUND = 205, 24, 110


def triangles(path: Path) -> np.ndarray:
    """All triangles of a .glb as (n, 3, 3), Godot axes."""
    data = path.read_bytes()
    size = struct.unpack("<I", data[12:16])[0]
    doc = json.loads(data[20:20 + size])
    blob = data[28 + size:]

    def read(i: int) -> np.ndarray:
        a = doc["accessors"][i]
        v = doc["bufferViews"][a["bufferView"]]
        kind = {5123: "<u2", 5125: "<u4", 5126: "<f4", 5121: "u1"}[a["componentType"]]
        wide = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}[a["type"]]
        return np.frombuffer(blob, kind, a["count"] * wide, v.get("byteOffset", 0) + a.get("byteOffset", 0)).reshape(-1, wide)

    out = []
    for mesh in doc["meshes"]:
        for p in mesh["primitives"]:
            out.append(read(p["attributes"]["POSITION"])[read(p["indices"])[:, 0].astype(int)].reshape(-1, 3, 3))
    return np.concatenate(out)


def outline(tri: np.ndarray, side: int, scale: float, w: int, h: int, fine: int = 4) -> Image.Image:
    """side 0: seen from the south, then on round by way of the east (45 degrees each)."""
    a = math.tau * side / SIDES
    x = (tri[..., 0] * math.cos(a) - tri[..., 2] * math.sin(a)) * scale + w / 2.0
    ground = h - max(4.0, 0.25 * scale)
    y = ground - tri[..., 1] * scale
    im = Image.new("L", (w * fine, h * fine), FOG)
    d = ImageDraw.Draw(im)
    for t in np.stack((x, y), axis=-1) * fine:
        d.polygon([tuple(p) for p in t], fill=STONE)
    d.rectangle((0, ground * fine, w * fine, h * fine), fill=GROUND)
    return im.resize((w, h), Image.Resampling.BOX)


def strip(tri: np.ndarray, cell: int = 180, scale: float = 36.0) -> Image.Image:
    im = Image.new("L", (cell * SIDES, 150 + 62), FOG)
    for s in range(SIDES):
        im.paste(outline(tri, s, scale, cell, 150), (cell * s, 0))
        im.paste(outline(tri, s, PX_AT_60, 80, 62), (cell * s + cell // 2 - 40, 150))
    return im


def main() -> None:
    out = Path(sys.argv[1])
    rows = []
    for glb in sorted(STONES.glob("*.glb")):
        rep = json.loads(glb.with_suffix(".json").read_text(encoding="utf-8"))
        right = strip(triangles(glb))
        row = right.convert("RGB")
        if len(sys.argv) > 3:
            shot = Image.open(Path(sys.argv[2]) / sys.argv[3].format(id=glb.stem)).convert("RGB")
            tall = 405
            shot = shot.resize((round(shot.width * tall / shot.height), tall), Image.Resampling.LANCZOS)
            row = Image.new("RGB", (shot.width + right.width + 10, tall), (32, 32, 32))
            row.paste(shot, (0, 0))
            row.paste(right, (shot.width + 10, 60))
            text = "%s   %.1f m high, foot %.1f m round its middle, %d triangles.   Outlines from the south, then by the east; below: as large as at 60 m, 1080p" % (
                rep["name"], rep["height_m"], rep["footprint_radius_m"], rep["triangles"])
            ImageDraw.Draw(row).text((shot.width + 20, 24), text, fill=(230, 230, 230), font_size=18)
        rows.append(row)
    sheet = Image.new("RGB", (max(r.width for r in rows), sum(r.height + 8 for r in rows)), (32, 32, 32))
    y = 0
    for r in rows:
        sheet.paste(r, (0, y))
        y += r.height + 8
    sheet.save(out)


if __name__ == "__main__":
    main()
