"""A body's skeleton (from tools/import/mocap_dump.tscn), forward kinematics and today's keyframed clips on it.

Poses are `local` rotations (frames, bones, 3, 3) plus the pelvis position (frames, 3) in skeleton space (+Y up,
the body faces +Z). Skeleton units: the world size of a body is these times `scale` (the glb's armature scale).
"""
import json

import numpy as np

import quat


class Skeleton:
    def __init__(self, path: str):
        with open(path, encoding="utf-8") as f:
            data = json.load(f)
        self.scale = float(data["scale"])
        bones = data["bones"]
        self.names = [b["n"] for b in bones]
        self.parents = [b["p"] for b in bones]
        self.rest_local = quat.to_matrix([b["q"] for b in bones])
        self.rest_offset = np.array([b["t"] for b in bones])
        self.index = {n: i for i, n in enumerate(self.names)}
        assert self.index["pelvis"] == 1, "the pelvis is expected to be bone 1"
        rot, pos = self.fk(self.rest_local[None], self.rest_offset[1][None])
        self.rest_rot = rot[0]
        self.rest_pos = pos[0]

    def fk(self, local: np.ndarray, pelvis_local: np.ndarray) -> tuple[np.ndarray, np.ndarray]:
        """Global rotations and positions. `pelvis_local`: the pelvis relative to the root bone."""
        rot: list[np.ndarray] = []
        pos: list[np.ndarray] = []
        frames = len(local)
        for i, p in enumerate(self.parents):
            if p < 0:
                rot.append(local[:, i])
                pos.append(np.tile(self.rest_offset[i], (frames, 1)))
            else:
                rot.append(rot[p] @ local[:, i])
                offset = pelvis_local if i == 1 else np.tile(self.rest_offset[i], (frames, 1))
                pos.append(pos[p] + np.einsum("tij,tj->ti", rot[p], offset))
        return np.stack(rot, 1), np.stack(pos, 1)

    def to_root(self, pelvis: np.ndarray) -> np.ndarray:
        """Pelvis positions from skeleton space into the root bone's space (what an animation track holds)."""
        return (pelvis - self.rest_offset[0]) @ self.rest_local[0]

    def pose_of(self, clip: dict) -> tuple[np.ndarray, np.ndarray]:
        """(local, pelvis) of a dumped clip: tracks "r:<bone>" (w, x, y, z) and "p:pelvis", sampled at 60 Hz."""
        tracks = clip["tracks"]
        frames = len(tracks["p:pelvis"])
        local = np.tile(self.rest_local, (frames, 1, 1, 1))
        for key, values in tracks.items():
            if key[0] == "r" and key[2:] in self.index:
                local[:, self.index[key[2:]]] = quat.to_matrix(values)
        return local, np.array(tracks["p:pelvis"]) @ self.rest_local[0].T + self.rest_offset[0]
