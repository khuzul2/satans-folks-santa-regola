"""The two recording libraries (BVH files) and the retarget of a recording onto a game skeleton.

`cmu:<subject_take>`  the CMU Motion Capture Database as BVH (folder that holds 001/01_01.bvh ...), 120 fps.
`100style:<Style_MV>` 100STYLE (folder that holds Frame_Cuts.csv and one folder per style), 60 fps.
Both come out at 60 fps. The files are downloaded data: they are only parsed as numbers.
"""
import csv
from pathlib import Path

import numpy as np

import quat

FPS = 60


def _bone_map(pelvis: str, spine: list[str], sides: list[str]) -> dict[str, str]:
    out = {"pelvis": pelvis, "spine_01": spine[0], "spine_02": spine[1], "spine_03": spine[2], "neck_01": spine[3], "Head": spine[4]}
    for game, name in zip(("l", "r"), ("Left", "Right")):
        for bone, source in zip(("clavicle", "upperarm", "lowerarm", "hand", "thigh", "calf", "foot", "ball"), sides):
            out[f"{bone}_{game}"] = name + source
    return out


# game bone -> recording joint. Only these bones are driven by a recording.
CMU_MAP = _bone_map("Hips", ["LowerBack", "Spine", "Spine1", "Neck", "Head"],
                    ["Shoulder", "Arm", "ForeArm", "Hand", "UpLeg", "Leg", "Foot", "ToeBase"])
STYLE100_MAP = _bone_map("Hips", ["Chest", "Chest2", "Chest4", "Neck", "Head"],
                         ["Collar", "Shoulder", "Elbow", "Wrist", "Hip", "Knee", "Ankle", "Toe"])
# Limbs are aimed along the recording's bone direction before its rotation is applied (the two rest poses differ).
NEXT = {"upperarm": "lowerarm", "lowerarm": "hand", "thigh": "calf", "calf": "foot"}


def _parse(path: Path) -> tuple[list, list[str], int]:
    """(joints as [name, parent, offset, channels], all lines, index of the MOTION line)."""
    lines = path.read_text(encoding="utf-8", errors="replace").split("\n")
    joints: list[list] = []
    stack: list[int] = []
    i = 0
    while not lines[i].startswith("MOTION"):
        w = lines[i].split()
        if w and w[0] in ("ROOT", "JOINT"):
            joints.append([w[1], stack[-1] if stack else -1, None, None])
            stack.append(len(joints) - 1)
        elif w and w[0] == "End":
            stack.append(-2)
        elif w and w[0] == "OFFSET" and stack[-1] >= 0:
            joints[stack[-1]][2] = np.array(w[1:], float)
        elif w and w[0] == "CHANNELS":
            joints[stack[-1]][3] = w[2:]
        elif w and w[0] == "}":
            stack.pop()
        i += 1
    return joints, lines, i


def _solve(joints: list, motion: np.ndarray) -> tuple[list[str], np.ndarray, np.ndarray]:
    """Names, global rotations (frames, joints, 3, 3) and positions (frames, joints, 3)."""
    channel = 0
    rot: list[np.ndarray] = []
    pos: list[np.ndarray] = []
    for _name, parent, offset, channels in joints:
        r = np.tile(np.eye(3), (len(motion), 1, 1))
        t = np.tile(offset, (len(motion), 1))
        for h in channels:
            v = motion[:, channel]
            channel += 1
            if "pos" in h:
                t[:, "XYZ".index(h[0])] = v
            else:
                r = r @ quat.axis_rotation(h[0], np.radians(v))
        if parent < 0:
            pos.append(t)
            rot.append(r)
        else:
            pos.append(pos[parent] + np.einsum("tij,tj->ti", rot[parent], t))
            rot.append(rot[parent] @ r)
    return [j[0] for j in joints], np.stack(rot, 1), np.stack(pos, 1)


class Libraries:
    def __init__(self, cmu_dir: str, style100_dir: str):
        self.cmu = Path(cmu_dir)
        self.style100 = Path(style100_dir)
        with open(self.style100 / "Frame_Cuts.csv", encoding="utf-8", newline="") as f:
            self.cuts = {r["STYLE_NAME"]: r for r in csv.DictReader(f)}

    def load(self, library: str, take: str) -> tuple[list[str], np.ndarray, np.ndarray, dict[str, str]]:
        """Joint names, rotations, positions and the bone map. Frame 0 is the rest pose, the recording follows."""
        if library == "cmu":
            joints, lines, i = _parse(self.cmu / ("%03d" % int(take.split("_")[0])) / f"{take}.bvh")
            motion = np.array([ln.split() for ln in lines[i + 3:] if ln.strip()], float)
            motion = np.concatenate([motion[:1], motion[1::2]])           # the first frame is the T pose; 120 -> 60 fps
            return (*_solve(joints, motion), CMU_MAP)
        if library == "100style":
            style, move = take.rsplit("_", 1)
            joints, lines, i = _parse(self.style100 / style / f"{take}.bvh")
            start, stop = int(self.cuts[style][move + "_START"]), int(self.cuts[style][move + "_STOP"])
            motion = np.array([ln.split() for ln in lines[i + 3:] if ln.strip()], float)[start:stop]
            motion = np.concatenate([np.zeros((1, motion.shape[1])), motion])   # an all-zero frame is its rest pose
            return (*_solve(joints, motion), STYLE100_MAP)
        raise ValueError(f"unknown library {library!r}")


def retarget(sk, libs: Libraries, library: str, take: str) -> tuple[np.ndarray, np.ndarray]:
    """The whole recording on skeleton `sk`: (local, pelvis)."""
    names, rot, pos, bone_map = libs.load(library, take)
    ix = {n: i for i, n in enumerate(names)}
    turned = rot[1:] @ np.swapaxes(rot[:1], -1, -2)                   # each joint's change from the rest pose
    hip, knee, ankle = ix[bone_map["thigh_l"]], ix[bone_map["calf_l"]], ix[bone_map["foot_l"]]
    leg = np.linalg.norm(pos[0, hip] - pos[0, knee]) + np.linalg.norm(pos[0, knee] - pos[0, ankle])
    size = (sk.rest_pos[sk.index["thigh_l"], 1] - sk.rest_pos[sk.index["foot_l"], 1]) / leg
    frames = len(turned)
    glob = np.zeros((frames, len(sk.names), 3, 3))
    local = np.zeros_like(glob)
    for i, bone in enumerate(sk.names):
        p = sk.parents[i]
        if bone in bone_map:
            aim = np.eye(3)
            part = bone.split("_")[0]
            if part in NEXT:
                child = NEXT[part] + bone[-2:]
                aim = quat.between(sk.rest_pos[sk.index[child]] - sk.rest_pos[i], pos[0, ix[bone_map[child]]] - pos[0, ix[bone_map[bone]]])
            glob[:, i] = turned[:, ix[bone_map[bone]]] @ aim @ sk.rest_rot[i]
        elif p < 0:
            glob[:, i] = sk.rest_local[i]
        else:
            glob[:, i] = glob[:, p] @ sk.rest_local[i]
        local[:, i] = glob[:, i] if p < 0 else np.swapaxes(glob[:, p], -1, -2) @ glob[:, i]
    hips = (pos[1:, ix[bone_map["thigh_l"]]] + pos[1:, ix[bone_map["thigh_r"]]]) / 2 * size
    mid = (sk.rest_pos[sk.index["thigh_l"]] + sk.rest_pos[sk.index["thigh_r"]]) / 2 - sk.rest_pos[1]
    pelvis = hips - np.einsum("tij,j->ti", turned[:, ix["Hips"]], mid)
    return local, pelvis
