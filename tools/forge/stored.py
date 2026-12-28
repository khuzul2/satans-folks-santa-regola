"""A forged picture under whichever ending it has now: tools/import/lossless_webp.py stores many of the .png as lossless .webp.

Scripts read through `stored`, and keep writing .png; a freshly written .png is found first. Works inside Blender's Python.
"""
from __future__ import annotations

import os
from pathlib import Path
from typing import TypeVar

PathLike = TypeVar("PathLike", str, Path)
SWAPS = ((".png", ".webp"), (".webp", ".png"), (".png.import", ".webp.import"), (".webp.import", ".png.import"))


def stored(path: PathLike) -> PathLike:
    """`path` if it exists, else its .webp (or .png) twin if that exists, else `path`. The same for the .import beside it."""
    name = os.fspath(path)
    if not os.path.exists(name):
        for end, other in SWAPS:
            if name.endswith(end) and os.path.exists(name[:-len(end)] + other):
                return type(path)(name[:-len(end)] + other)
    return path


def stored_res(root: Path, res_path: str) -> str:
    """`stored` for a res:// path."""
    return "res://" + stored(root / res_path.removeprefix("res://")).relative_to(root).as_posix()


def picture(path: str | Path):
    """PIL image of `stored(path)`. A grey map comes back with one channel: WebP holds it as three equal ones."""
    from PIL import Image, ImageChops

    im = Image.open(stored(path))
    if im.format == "WEBP" and im.mode == "RGB":
        r, g, b = im.split()
        if ImageChops.difference(r, g).getbbox() is None and ImageChops.difference(r, b).getbbox() is None:
            return r
    return im
