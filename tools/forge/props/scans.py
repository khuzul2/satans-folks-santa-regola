"""Fetches the Poly Haven scans (CC0) that pieces.py starts from, into a cache outside the repository.
    python3 tools/forge/props/scans.py          ($PROPS_CACHE, else ~/.cache/santa-regola-props)"""
import json
import os
import urllib.request
from concurrent.futures import ThreadPoolExecutor

CACHE = os.environ.get("PROPS_CACHE", os.path.expanduser("~/.cache/santa-regola-props"))
MODELS = ("wine_barrel_01", "wooden_bucket_01", "wooden_bucket_02", "wicker_basket_01", "wooden_stool_02", "ceramic_vase_02", "ceramic_pot",
          "rusted_spade_01", "food_apple_01", "sweet_potato", "wooden_bowl_02")
SURFACES = {"pine_bark": "2k", "rough_wood": "2k", "hessian_230": "2k", "rusty_metal_02": "1k", "rock_boulder_dry": "1k"}
MAPS = {"diff": "Diffuse", "nor": "nor_gl", "arm": "arm"}


def fetch(url):
    return urllib.request.urlopen(urllib.request.Request(url, headers={"User-Agent": "game-asset-fetch/1.0"}), timeout=60).read()


def _keep(path, url):
    if not os.path.exists(path):
        os.makedirs(os.path.dirname(path), exist_ok=True)
        with open(path, "wb") as out:
            out.write(fetch(url))


def model(name):
    entry = json.loads(fetch("https://api.polyhaven.com/files/" + name))["gltf"]["2k"]["gltf"]
    home = os.path.join(CACHE, "models", name)
    for part, source in [(name + ".gltf", entry), *entry["include"].items()]:
        path = os.path.normpath(os.path.join(home, part))
        if not path.startswith(home + os.sep):
            raise ValueError("a file of %s wants to lie outside its folder: %s" % (name, part))
        _keep(path, source["url"])


def surface(item):
    name, size = item
    files = json.loads(fetch("https://api.polyhaven.com/files/" + name))
    for ours, theirs in MAPS.items():
        _keep(os.path.join(CACHE, "surfaces", name, ours + ".jpg"), files[theirs][size]["jpg"]["url"])


if __name__ == "__main__":
    with ThreadPoolExecutor(6) as pool:
        list(pool.map(model, MODELS))
        list(pool.map(surface, SURFACES.items()))
    print("scans in", CACHE)
