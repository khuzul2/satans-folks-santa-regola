"""Writes the recipes of the village homes (recipes/home_<id>.json) from the baked houses: the box within the walls of the InsideVolume, one
grid for all storeys, the flame of the ground floor as the hearth and those above as the lamps. Run it when a house changes its size.

python3 tools/forge/rooms/home_recipes.py
"""
import glob
import json
import os
import re

HERE = os.path.dirname(os.path.abspath(__file__))
HOUSES = os.path.join(HERE, "..", "..", "..", "scenes", "world", "buildings")
FLOOR, UNDER_JOISTS, FROM_WALL, CELL = 0.23, 0.26, 0.15, 0.52


def main():
    for path in sorted(glob.glob(os.path.join(HOUSES, "poi_*.tscn"))):
        text = open(path, encoding="utf-8").read()
        rooms = re.findall(r'\[node name="(HouseRoom\d)".*?\](.*?)(?=\n\[)', text, re.S)
        if not rooms:
            continue
        inside = re.search(r'\[node name="InsideVolume".*?\](.*?)(?=\n\[)', text, re.S).group(1)
        size = [float(v) for v in re.search(r"size = Vector3\((.*?)\)", inside).group(1).split(",")]
        at = [float(v) for v in re.search(r"Transform3D\((.*?)\)", inside).group(1).split(",")[9:]]
        lo = [at[0] - size[0] / 2 + FROM_WALL, FLOOR, at[2] - size[2] / 2 + FROM_WALL]
        hi = [at[0] + size[0] / 2 - FROM_WALL, at[1] + size[1] / 2 - UNDER_JOISTS, at[2] + size[2] / 2 - FROM_WALL]
        burning = [name for name, body in rooms if "flame = " in body]
        name = os.path.basename(path)[4:-5]
        recipe = {
            "scene": "res://scenes/world/buildings/poi_%s.tscn" % name,
            "box": [[round(v, 2) for v in lo], [round(v, 2) for v in hi]],
            "ground": 0.05,
            "grid": [round((hi[i] - lo[i]) / CELL) + 1 for i in range(3)],
            "hearth": "HouseRoom0" if "HouseRoom0" in burning else "",
            "lamps": [n for n in burning if n != "HouseRoom0"],
            "fire": 2.5,
            "sky": 8.0,
            "ambient": 1.3,
            "yields": 3.0,
        }
        if not burning:                              # closed shutters: one sees this room only through its open door
            recipe["skip"], recipe["sky"], recipe["ambient"] = ["/Leaf"], 24.0, 7.0
        with open(os.path.join(HERE, "recipes", "home_%s.json" % name), "w", encoding="utf-8", newline="\n") as f:
            json.dump(recipe, f, indent=1)
            f.write("\n")
        print(name, recipe["box"], recipe["grid"], recipe["hearth"], recipe["lamps"])


main()
