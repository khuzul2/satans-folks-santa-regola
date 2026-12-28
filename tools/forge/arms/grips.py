"""Puts the arms into a grip of assets/forged/fp_arms/fp_arms_carried.json, in the game's camera space (x right, y up, -z ahead)."""
import json
import sys
from pathlib import Path

import numpy as np

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
sys.path.insert(0, str(HERE.parent))
FINGERS = ("index", "middle", "ring", "pinky", "thumb")
B2G = np.array([[1.0, 0, 0], [0, 0, 1.0], [0, -1.0, 0]])              # Blender's axes -> Godot's
TURN = np.diag([-1.0, 1.0, -1.0])                                        # the arms face the camera's way
TABLE = json.loads((ROOT / "assets/forged/fp_arms/fp_arms_carried.json").read_text(encoding="utf-8"))
SCALE = TABLE["arms_scale"]


def matrix(q) -> np.ndarray:
    x, y, z, w = np.array(q) / np.linalg.norm(q)
    return np.array([[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)], [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
                     [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]])


def joints(pose: dict, H: dict, s: str) -> dict:
    """Per bone its turn and place in skeleton space (Godot axes). `H`: the joints at rest (Blender axes)."""
    out = {n[:-2]: (matrix(a["rotation"]), np.array(a["origin"])) for n, a in pose["arm"].items() if n.endswith(s)}
    R, o = out["hand"]
    rest = {n: B2G @ h for n, h in H.items()}
    out["palm"] = (R, o + R @ (rest[f"palm_{s}"] - rest[f"hand_{s}"]))
    for f in FINGERS:
        at = o + R @ (rest[f"{f}_01_{s}"] - rest[f"hand_{s}"])
        for k in (1, 2, 3):
            D = R @ matrix(pose["bones"][f"{f}_0{k}_{s}"])
            out[f"{f}_0{k}"] = (D, at)
            if k < 3:
                at = at + D @ (rest[f"{f}_0{k + 1}_{s}"] - rest[f"{f}_0{k}_{s}"])
    return out


def posed(v: np.ndarray, w: dict, pose: dict, H: dict, s: str) -> np.ndarray:
    """The skin `v` (Blender axes, weights `w` by bone without its side) in camera space."""
    v = v @ B2G.T
    out, used = np.zeros_like(v), np.zeros(len(v))
    for b, (R, o) in joints(pose, H, s).items():
        if b in w:
            out += w[b][:, None] * ((v - B2G @ H[f"{b}_{s}"]) @ R.T + o)
            used += w[b]
    out /= np.maximum(used, 1e-6)[:, None]
    middle = 0.5 * B2G @ (H["upperarm_l"] + H["upperarm_r"])
    return np.array(pose.get("shoulder_mid", TABLE["shoulder_mid"])) + ((out - middle) * SCALE) @ TURN.T
