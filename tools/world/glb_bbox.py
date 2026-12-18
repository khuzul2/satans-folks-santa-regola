"""Axis-aligned bounds (metres) of a .glb from its POSITION accessors: python glb_bbox.py <pack>/<piece> ..."""
import glob, json, struct, sys, os
LIB = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "assets", "library")
PACKS = {"mk": "quaternius-medieval-village-megakit", "mv": "quaternius-medieval-village", "fp": "quaternius-fantasy-props-megakit",
         "ru": "quaternius-modular-ruins", "gy": "kenney-graveyard-kit", "sn": "quaternius-stylized-nature-megakit"}
def path_of(key):
    alias, piece = key.split("/")
    pack = PACKS[alias]
    hits = glob.glob(os.path.join(LIB, pack, "models", "*", pack, "*_%s_%s_unrigged.glb" % (pack, piece)))
    return hits[0] if hits else None
def bbox(path):
    b = open(path, "rb").read()
    n = struct.unpack("<I", b[12:16])[0]
    j = json.loads(b[20:20 + n])
    lo = [1e9] * 3; hi = [-1e9] * 3
    for m in j["meshes"]:
        for p in m["primitives"]:
            a = j["accessors"][p["attributes"]["POSITION"]]
            for i in range(3):
                lo[i] = min(lo[i], a["min"][i]); hi[i] = max(hi[i], a["max"][i])
    return lo, hi
if __name__ == "__main__":
    for k in sys.argv[1:]:
        p = path_of(k)
        if not p: print(k, "MISSING"); continue
        lo, hi = bbox(p)
        print("%-34s size %.2f x %.2f x %.2f  y0 %.2f  cx %.2f cz %.2f" % (k, hi[0]-lo[0], hi[1]-lo[1], hi[2]-lo[2], lo[1], (hi[0]+lo[0])/2, (hi[2]+lo[2])/2))
