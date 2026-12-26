"""How rigid gear and the shoulder move with the skeleton. Pure Python and numpy, used by the forge (garment_kit, enemy_forms, forge_segment_body)
and by stiffen_gear.py on a finished body.

A plate, a buckle or a pouch is one stiff thing, but the forge gives each vertex of it the weights of the nearest vertex of the body, so iron bent
like wool when an arm was lifted. Here every such piece has one set of weights for all its vertices. A shoulder plate has a single bone: two bones
that turn apart by 90 degrees and more shrink the whole plate to half its size, however equally they are shared out.

The shoulder: the library body blends clavicle and upper arm from well inside the joint, so the flesh that lies on the trunk was drawn through the
joint when the arm crosses the chest or goes up. The blend now starts at the joint and ends on the arm.
"""
from __future__ import annotations

import numpy as np

PLATE_BONE = "upperarm"                 # a man's shoulder plate goes with the arm
PLATE_BONE_HORNED = "clavicle"          # a demon lifts both arms straight up: on the arm the plate turned to its back
CHEST = {"spine_02": 0.5, "spine_03": 0.5}      # both halves of a breastplate, so front and back stay together
SCABBARD_BONES = ("pelvis", "thigh_l", "thigh_r")      # it hangs from the belt: never the shin, which kicked it away at every step
SHOULDER_FROM_M, SHOULDER_TO_M = 0.0, 0.14      # along the arm, from the shoulder joint, at body scale 1
SHOULDER_NEAR_M, SHOULDER_REACH_M = 0.22, 0.32  # whole change up to here, none beyond


# Bodies whose blows cross the chest or whose plates cover the joint. The others were looked at and left: on bare or hooded shoulders with both
# arms straight up (penitents, the Revived, the hooded brigand) the later blend folds the armpit, and the Struck kept their volume already.
SHOULDER_BODIES = {"en_brigand", "en_brigand_b", "en_elite_brigand", "en_watchman", "en_villager", "en_villager_b", "en_villager_c", "en_villager_f",
                   "en_villager_f_b", "en_demon", "en_demon_b"}


def plate_bone(rec: dict, side: str) -> str:
    return (PLATE_BONE_HORNED if rec.get("horns") else PLATE_BONE) + "_" + side


def wants_shoulder(rec: dict) -> bool:
    return rec["id"] in SHOULDER_BODIES


def on_trunk(w: dict[str, float]) -> dict[str, float]:
    """A chain over the shoulders lies on the chest: nothing of the arms and the neck, and half of what the collar bones had."""
    out = {b: x for b, x in w.items() if b[:9] not in ("upperarm_", "clavicle_") and b not in ("neck_01", "Head")}
    for side in "lr":
        out["clavicle_" + side] = 0.5 * (w.get("clavicle_" + side, 0.0) + w.get("upperarm_" + side, 0.0))
    out["spine_03"] = out.get("spine_03", 0.0) + sum(w.values()) - sum(out.values())
    return {b: x for b, x in out.items() if x > 0.0}


def mean_weights(rows: np.ndarray) -> np.ndarray:
    """One row for the whole piece: the mean of its vertices, the four strongest bones, summing to 1."""
    row = rows.mean(axis=0)
    row[np.argsort(-row, kind="stable")[4:]] = 0.0
    return row / row.sum()


def _ease(x: np.ndarray) -> np.ndarray:
    x = np.clip(x, 0.0, 1.0)
    return x * x * (3.0 - 2.0 * x)


def shoulder(share: np.ndarray, at: np.ndarray, joint: np.ndarray, side: float, k: float) -> np.ndarray:
    """share: per vertex the weights of (spine_03, clavicle, upperarm); at and joint: positions with x to the body's left; side +1 left, -1 right;
    k: the body's scale. Returns the new shares with the same sum: the arm's part by the way along the arm, the rest as it was between the other two."""
    total = share.sum(axis=1)
    along = (at[:, 0] - joint[0]) * side / k
    arm = _ease((along - SHOULDER_FROM_M) / (SHOULDER_TO_M - SHOULDER_FROM_M))
    rest = share[:, :2] + 1e-6 * (total[:, None] > 0.0)
    rest = rest / np.maximum(rest.sum(axis=1), 1e-12)[:, None]
    want = np.c_[rest * (1.0 - arm)[:, None], arm] * total[:, None]
    far = np.linalg.norm(at - joint, axis=1) / k
    mix = 1.0 - _ease((far - SHOULDER_NEAR_M) / (SHOULDER_REACH_M - SHOULDER_NEAR_M))
    mix = mix * (total > 0.5)
    return share + (want - share) * mix[:, None]
