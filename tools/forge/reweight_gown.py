"""Gives a finished body the gown weights and drawn-in thighs of its recipe without forging it again (VIS-35, P3-71): faces, hems, UVs and the
baked textures stay as they were approved. A new forge of the same recipe yields the same movement.

Run: python tools/forge/reweight_gown.py en_villager [en_villager_b ...] [--old=HEAD]
`--old` is the git revision whose recipe the body was forged with: what moves by that recipe's gown weights is gown, everything else is left.
Needs numpy and bpy (hair_forms lays the dress block over the recipe). Writes assets/forged/characters/<id>/<id>.glb.
"""
from __future__ import annotations

import json
import struct
import subprocess
import sys
from pathlib import Path

import bpy  # noqa: F401  first: it provides bmesh and mathutils
import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
import forge_common as fc  # noqa: E402
import garment_kit as gk  # noqa: E402
import gown_moves as gm  # noqa: E402
import hair_forms as hf  # noqa: E402

BONES = ("pelvis", "thigh_l", "calf_l", "thigh_r", "calf_r")
SAME = 0.02             # a vertex is gown when its weights are those of the old recipe to this much
MIDDLE_BAND_M = 0.03
STRIP = 1.0 - gk.STRIP_V0 + 0.001       # glTF counts v from the top: the extras lie in the strip above this
TYPES = {5121: np.uint8, 5123: np.uint16, 5126: np.float32}
WIDTH = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}


class Glb:
    def __init__(self, path: Path) -> None:
        raw = path.read_bytes()
        size = struct.unpack_from("<I", raw, 12)[0]
        self.head = raw[:20 + size]
        self.doc = json.loads(raw[20:20 + size])
        self.data = bytearray(raw[20 + size:])      # with its own 8 byte chunk header

    def view(self, accessor: int) -> np.ndarray:
        a = self.doc["accessors"][accessor]
        b = self.doc["bufferViews"][a["bufferView"]]
        n = WIDTH[a["type"]]
        if b.get("byteStride", 0) not in (0, n * TYPES[a["componentType"]]().itemsize):
            raise RuntimeError("interleaved vertex data")
        return np.frombuffer(self.data, TYPES[a["componentType"]], a["count"] * n, 8 + b.get("byteOffset", 0) + a.get("byteOffset", 0)).reshape(-1, n)

    def save(self, path: Path) -> None:
        text = json.dumps(self.doc, separators=(",", ":")).encode()
        text += b" " * (-len(text) % 4)
        path.write_bytes(self.head[:8] + struct.pack("<III", 20 + len(text) + len(self.data), len(text), 0x4E4F534A) + text + bytes(self.data))


def gown_matrix(at: np.ndarray, middle: np.ndarray, top: float, knee: float, tn: dict) -> np.ndarray:
    out = np.zeros((len(at), 5))
    for i, p in enumerate(at):
        w = gm.weights(tuple(p), float(middle[i]), top, float(tn["hem_z"]), knee, tn)
        row = np.array([w[b] if w[b] > 1e-4 else 0.0 for b in BONES])
        if (row > 0.0).all():                       # four bones a vertex: the forge drops the lightest
            row[row.argmin()] = 0.0
        out[i] = row / row.sum()
    return out


def reweight(cid: str, old_rev: str) -> None:
    folder = fc.ROOT / "assets/forged/characters" / cid
    name = f"content_src/characters/{cid}.json"
    new = hf.dressed(json.loads((fc.ROOT / name).read_text(encoding="utf-8")))
    old = hf.dressed(json.loads(subprocess.run(["git", "show", f"{old_rev}:{name}"], cwd=fc.ROOT, check=True, capture_output=True).stdout))
    planes = json.loads((folder / f"{cid}.json").read_text(encoding="utf-8"))["planes"]
    glb = Glb(folder / f"{cid}.glb")
    skin = glb.doc["skins"][0]
    names = [glb.doc["nodes"][n]["name"] for n in skin["joints"]]
    slot = np.array([names.index(b) for b in BONES])
    att = glb.doc["meshes"][0]["primitives"][0]["attributes"]
    pos = glb.view(att["POSITION"])
    at = np.c_[pos[:, 0], -pos[:, 2], pos[:, 1]].astype(float)
    extra = glb.view(att["TEXCOORD_0"])[:, 1] < STRIP
    body = at[~extra]
    crotch = planes["crotch_z"]
    middle = np.zeros(len(at))
    for i, z in enumerate(np.maximum(at[:, 2], crotch)):
        near = body[(np.abs(body[:, 2] - z) < MIDDLE_BAND_M) & (np.abs(body[:, 0]) < 0.30), 1]
        middle[i] = 0.5 * (near.max() + near.min()) if len(near) else 0.0
    top = float(new["tunic"]["belt_z"]) + 0.02 if new["style"] != "kirtle" else planes["z_waist"] - 0.02
    joints = glb.view(att["JOINTS_0"])
    share = glb.view(att["WEIGHTS_0"])
    have = np.zeros((len(at), len(names)))
    for k in range(4):
        np.add.at(have, (np.arange(len(at)), joints[:, k].astype(int)), share[:, k])
    was = gown_matrix(at, middle, top, planes["z_knee"], old["tunic"])
    want = np.zeros_like(have)
    want[:, slot] = was
    u = glb.view(att["TEXCOORD_0"])[:, 0]
    segment = np.floor(glb.view(att["TEXCOORD_1"])[:, 0] * 16.0).astype(int)
    skirt = extra & (u < gk.LANES["skirt"][1]) & (segment == 2)
    gown = (skirt | (extra & (np.abs(have - want).max(1) < SAME))) & ~(~skirt & (was[:, 0] > 0.999))
    if not gown.any():
        raise RuntimeError(f"{cid}: no vertex moves like the gown of {old_rev}")
    now = gown_matrix(at, middle, top, planes["z_knee"], new["tunic"])
    order = np.argsort(-now, axis=1, kind="stable")[:, :4]
    joints, share = joints.copy(), share.copy()
    joints[gown] = slot[order][gown]
    share[gown] = np.take_along_axis(now, order, 1)[gown]
    glb.view(att["JOINTS_0"])[:] = joints
    glb.view(att["WEIGHTS_0"])[:] = share
    thin = float(new["tunic"].get("thigh_in", 0.0)) - float(old["tunic"].get("thigh_in", 0.0))
    moved = np.array(gm.drawn_in([tuple(p) for p in body], crotch, float(new["tunic"]["hem_z"]), thin))
    drawn = pos.copy()
    drawn[~extra] = np.c_[moved[:, 0], moved[:, 2], -moved[:, 1]]
    glb.view(att["POSITION"])[:] = drawn
    glb.save(folder / f"{cid}.glb")
    fc.log(f"{cid}: {int(gown.sum())} gown vertices weighted again, {int((np.abs(moved - body).max(1) > 1e-4).sum())} leg vertices drawn in by up to {thin:.0%}")


def main() -> None:
    old = next((a[6:] for a in sys.argv[1:] if a.startswith("--old=")), "HEAD")
    for cid in [a for a in sys.argv[1:] if a.startswith("en_")]:
        reweight(cid, old)


main()
