"""Gives a finished body the weights of gear_moves.py without forging it again: shoulder plates, breastplates, buckles, pouches and scabbards move
as one stiff piece each, a chain over the shoulders goes with the trunk, and the shoulder keeps its volume when the arm crosses the chest or goes
up. Faces, silhouette in the rest pose, UVs, vertex order and count, and the baked textures stay. The forge
uses the same rules, so a body forged anew needs no run.

Run: python tools/forge/stiffen_gear.py [en_brigand ...] [--check]      (no id: every body; --check changes nothing, exit 1 when a body would)
A body that is done says so in the glb (asset.extras) and is left alone. Needs numpy. Writes assets/forged/characters/<id>/<id>.glb; import the project afterwards.
A piece is a set of triangles joined by position; it is known by the recipe's colour of its vertices, its place and its size.
"""
from __future__ import annotations

import json
import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
import gear_moves as gv  # noqa: E402
from glb_edit import Glb  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
CHARS = ROOT / "assets/forged/characters"
SAME_COLOUR = 0.003
PLATE_VERTS, SPIKE_VERTS, CHEST_VERTS, BOX_VERTS, STRAP_VERTS = 42, 30, 52, 24, 30     # what the forge builds, seams counted
PLATE_REACH_M = 0.25        # a plate or its spike lies this near the shoulder joint, at body scale 1
PLATE_OUT = 0.6             # ... and at least this far out, of the joint's own distance from the middle (tusks lie closer)
BOX_M = {"buckle": 0.07, "pouch": 0.14}         # and no longer than this: rags of the same colour have as many vertices
CAP_MARK = 0.95
MARK = "gear_moves"      # asset.extras of the glb: done; a second pass would move the rim of the shoulder and the chain again


def linear(hexs: str) -> np.ndarray:
    c = np.array([int(hexs.lstrip("#")[i:i + 2], 16) / 255.0 for i in (0, 2, 4)])
    return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)


def pieces(at: np.ndarray, tris: np.ndarray) -> np.ndarray:
    """Per vertex the id of its connected piece, joined by position; -1 for a vertex of no given triangle."""
    _, weld = np.unique(np.round(at, 4), axis=0, return_inverse=True)
    weld = weld.ravel()
    root = np.arange(weld.max() + 1)
    edges = np.concatenate([weld[tris[:, [0, 1]]], weld[tris[:, [1, 2]]]])
    while True:
        low = np.minimum(root[edges[:, 0]], root[edges[:, 1]])
        new = root.copy()
        np.minimum.at(new, edges[:, 0], low)
        np.minimum.at(new, edges[:, 1], low)
        new = new[new]
        if (new == root).all():
            break
        root = new
    out = np.full(len(at), -1)
    used = np.unique(tris)
    out[used] = root[weld[used]]
    return out


class Body:
    def __init__(self, cid: str) -> None:
        self.cid = cid
        self.rec = json.loads((ROOT / f"content_src/characters/{cid}.json").read_text(encoding="utf-8"))
        self.path = CHARS / cid / f"{cid}.glb"
        self.glb = Glb(self.path)
        prim = self.glb.doc["meshes"][0]["primitives"][0]           # a second primitive is only the glowing eyes
        att = prim["attributes"]
        self.at = self.glb.view(att["POSITION"]).astype(float)
        self.colour = self.glb.view(att["COLOR_0"])[:, :3].astype(float)
        if self.glb.doc["accessors"][att["COLOR_0"]]["componentType"] != 5126:
            self.colour /= np.iinfo(self.glb.view(att["COLOR_0"]).dtype).max
        self.joints = self.glb.view(att["JOINTS_0"])
        self.share = self.glb.view(att["WEIGHTS_0"])
        skin = self.glb.doc["skins"][0]
        self.names = [self.glb.doc["nodes"][n]["name"] for n in skin["joints"]]
        bind = self.glb.view(skin["inverseBindMatrices"]).reshape(-1, 4, 4).transpose(0, 2, 1).astype(float)
        self.rest = np.linalg.inv(bind)[:, :3, 3]
        self.k = float(np.linalg.norm(np.linalg.inv(bind)[0, :3, 0]))
        self.have = np.zeros((len(self.at), len(self.names)))
        for j in range(4):
            np.add.at(self.have, (np.arange(len(self.at)), self.joints[:, j].astype(int)), self.share[:, j])
        self.now = self.have.copy()
        cap = self.glb.view(att["TEXCOORD_1"])[:, 1] > CAP_MARK
        tris = self.glb.view(prim["indices"]).reshape(-1, 3).astype(int)
        ids = pieces(self.at, tris[~cap[tris].any(axis=1)])
        self.found = [np.flatnonzero(ids == i) for i in np.unique(ids[ids >= 0])]

    def bone(self, name: str) -> int:
        return self.names.index(name)

    def row(self, weights: dict[str, float]) -> np.ndarray:
        out = np.zeros(len(self.names))
        for name, w in weights.items():
            out[self.bone(name)] = w
        return out

    def of(self, keys: set, count: int) -> list[np.ndarray]:
        cols = [linear(self.rec["colours"][k]) for k in keys if k in self.rec["colours"]]
        return [v for v in self.found if len(v) == count and any(np.abs(np.median(self.colour[v], axis=0) - c).max() < SAME_COLOUR for c in cols)]


def shoulders(b: Body) -> int:
    n = 0
    for side, sign in (("l", 1.0), ("r", -1.0)):
        slot = [b.bone("spine_03"), b.bone("clavicle_" + side), b.bone("upperarm_" + side)]
        new = gv.shoulder(b.now[:, slot], b.at, b.rest[slot[2]], sign, b.k)
        n += int((np.abs(new - b.now[:, slot]).max(axis=1) > 0.01).sum())
        b.now[:, slot] = new
    return n


def gear(b: Body) -> list[str]:
    said: list[str] = []
    worn = b.rec.get("pieces") or []
    for it in worn:
        if it["type"] == "pauldron":
            side = str(it.get("side", "l"))
            joint = b.rest[b.bone("upperarm_" + side)]
            for keys, count in (({it["key"]}, PLATE_VERTS), ({it.get("spike_key"), it["key"]}, SPIKE_VERTS)):
                for v in b.of(keys, count):
                    mid = b.at[v].mean(axis=0)
                    if np.linalg.norm(mid - joint) < PLATE_REACH_M * b.k and mid[0] * joint[0] > PLATE_OUT * joint[0] ** 2:
                        b.now[v] = b.row({gv.plate_bone(b.rec, side): 1.0})
                        said.append(("plate " if count == PLATE_VERTS else "spike ") + side)
        elif it["type"] == "chest":
            for v in b.of({it["key"]}, CHEST_VERTS):
                b.now[v] = b.row(gv.CHEST)
                said.append("breastplate")
        elif it["type"] == "band" and it["key"] == "iron":
            for v in b.of({"iron"}, STRAP_VERTS):
                if abs(b.at[v].mean(axis=0)[0]) < 0.05:
                    for i in v:
                        b.now[i] = b.row(gv.on_trunk({b.names[j]: float(b.have[i, j]) for j in np.flatnonzero(b.have[i])}))
                    said.append("chain")
    hung = [v for v in b.of({"scabbard"}, BOX_VERTS)]
    if hung and b.rec.get("belt", {}).get("scabbard"):
        rows = b.have[np.concatenate(hung)]
        keep = np.isin(np.arange(len(b.names)), [b.bone(n) for n in gv.SCABBARD_BONES])
        b.now[np.concatenate(hung)] = gv.mean_weights(rows * keep)
        said.append("scabbard")
    for key, longest in BOX_M.items():
        for v in b.of({key}, BOX_VERTS):
            if np.ptp(b.at[v], axis=0).max() < longest * b.k:
                b.now[v] = gv.mean_weights(b.have[v])
                said.append(key)
    return said


def stiffen(cid: str, check: bool) -> bool:
    b = Body(cid)
    extras = b.glb.doc["asset"].setdefault("extras", {})
    if extras.get(MARK):
        print(f"{cid}: done already")
        return False
    folds = shoulders(b) if gv.wants_shoulder(b.rec) else 0
    said = gear(b)
    extras[MARK] = True
    order = np.argsort(-b.now, axis=1, kind="stable")[:, :4]
    top = np.take_along_axis(b.now, order, 1)
    top /= top.sum(axis=1)[:, None]
    now = np.zeros_like(b.now)
    np.put_along_axis(now, order, top, 1)
    moved = np.abs(now - b.have).max(axis=1) > 1e-4
    if moved.any() and not check:
        b.joints[moved] = np.where(top > 0.0, order, 0)[moved]
        b.share[moved] = top[moved]
        b.glb.save(b.path)
    print(f"{cid}: {int(moved.sum())} vertices {'would change' if check else 'weighted again'}; shoulder {folds}; {', '.join(said) or 'no gear'}")
    return bool(moved.any())


def main() -> int:
    ids = [a for a in sys.argv[1:] if a.startswith("en_")] or sorted(p.parent.name for p in CHARS.glob("en_*/en_*.glb"))
    check = "--check" in sys.argv
    changed = [stiffen(cid, check) for cid in ids]
    return 1 if check and any(changed) else 0


if __name__ == "__main__":
    sys.exit(main())
