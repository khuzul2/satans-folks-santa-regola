"""Recordings as plain joint positions, whatever skeleton they were made on, for tools/forge/enemy_blows.py and stance.py.

`accad:<take>`  ACCAD Open Motion Project, Ohio State University (Male2 martial arts, folder of Male2_<take>.bvh), 30 fps, CC BY 3.0
`bath:<take>`   Touche, sword fighting, University of Bath (folder of mf_crz_swd_static_<take>.CSV), 30 fps, CC BY 4.0
`cmu:<take>`    CMU Motion Capture Database, 120 fps
All come out at 60 fps, metres, y up, the fighter facing +z at the start of the part that is asked for, +x to his left. The files are downloaded
data: they are only parsed as numbers and never go into the repository.
"""
from __future__ import annotations

import csv
from pathlib import Path

import numpy as np

import quat
from sources import CMU_MAP, _parse, _solve

FPS = 60
SIDES = ("l", "r")
ACCAD = {"pelvis": "Hips", "spine": "ToSpine", "chest": "Spine1", "neck": "Neck", "head": "Head",
         **{f"{j}_{s}": side + n for s, side in zip(SIDES, ("Left", "Right"))
            for j, n in (("shoulder", "Arm"), ("elbow", "ForeArm"), ("wrist", "Hand"), ("hip", "UpLeg"), ("knee", "Leg"), ("ankle", "Foot"), ("ball", "ToeBase"))}}
BATH = {"pelvis": "COG", "spine": "spine_01", "chest": "spine_03", "neck": "neck", "head": "head",
        **{f"{j}_{s}": f"{s}_{n}" for s in SIDES
           for j, n in (("shoulder", "arm"), ("elbow", "elbow"), ("wrist", "wrist"), ("hip", "leg"), ("knee", "knee"), ("ankle", "ankle"), ("ball", "ball"))}}

CMU = {"pelvis": "pelvis", "spine": "spine_01", "chest": "spine_03", "neck": "neck_01", "head": "Head",
       **{f"{j}_{s}": f"{n}_{s}" for s in SIDES
          for j, n in (("shoulder", "upperarm"), ("elbow", "lowerarm"), ("wrist", "hand"), ("hip", "thigh"), ("knee", "calf"), ("ankle", "foot"), ("ball", "ball"))}}
CMU_UNIT = 0.056444           # metres in one of its units (inches / 0.45)


class Take:
    """`p`: joint -> (frames, 3); `r`: joint -> (frames, 3, 3), the recording's own axes (only their change over time means something);
    `sword`: (frames, 3) unit vector along the blade, or None."""

    def __init__(self, p: dict, r: dict, sword: np.ndarray | None):
        self.p, self.r, self.sword = p, r, sword
        self.frames = len(p["neck"])

    def part(self, start: int, stop: int) -> "Take":
        s = slice(start, stop + 1)
        out = Take({k: v[s].copy() for k, v in self.p.items()}, {k: v[s].copy() for k, v in self.r.items()}, None if self.sword is None else self.sword[s].copy())
        return out

    def turned(self, m: np.ndarray, shift: np.ndarray) -> "Take":
        return Take({k: (v - shift) @ m.T for k, v in self.p.items()}, {k: m @ v for k, v in self.r.items()}, None if self.sword is None else self.sword @ m.T)

    def mirrored(self) -> "Take":
        """Left and right change places."""
        flip = np.array([-1.0, 1, 1])
        f = np.diag(flip)
        other = lambda k: k[:-1] + ("l" if k.endswith("_r") else "r") if k[-2:] in ("_l", "_r") else k      # noqa: E731
        return Take({other(k): v * flip for k, v in self.p.items()}, {other(k): f @ v @ f for k, v in self.r.items()}, None if self.sword is None else self.sword * flip)


def _finer(x: np.ndarray, rate: float) -> np.ndarray:
    """A track of numbers at `rate` frames a second, at FPS (Catmull-Rom: smooth speed)."""
    n = int(np.floor((len(x) - 1) * FPS / rate)) + 1
    at = np.arange(n) * rate / FPS
    i = np.clip(at.astype(int), 0, len(x) - 2)
    u = (at - i).reshape(-1, *([1] * (x.ndim - 1)))
    a, b, c, d = (x[np.clip(i + k, 0, len(x) - 1)] for k in (-1, 0, 1, 2))
    return b + 0.5 * u * (c - a + u * (2 * a - 5 * b + 4 * c - d + u * (3 * (b - c) + d - a)))


def _finer_rot(r: np.ndarray, rate: float) -> np.ndarray:
    q = _finer(quat.continuous(quat.from_matrix(r)), rate)
    return quat.to_matrix(q / np.linalg.norm(q, axis=1, keepdims=True))


def _accad(path: Path) -> Take:
    joints, lines, i = _parse(path)
    motion = np.array([ln.split() for ln in lines[i + 3:] if ln.strip()], float)
    names, rot, pos = _solve(joints, motion)
    ix = {n: k for k, n in enumerate(names)}
    p = {k: _finer(pos[:, ix[n]] / 100, 30) for k, n in ACCAD.items()}
    r = {k: _finer_rot(rot[:, ix[n]], 30) for k, n in ACCAD.items()}
    return Take(p, r, None)


def _bath(path: Path) -> Take:
    with open(path, encoding="utf-8", newline="") as f:
        rows = csv.reader(f)
        head = next(rows)
        want = [n for n in (*BATH.values(), "r_weapon_01")]
        cols = [[head.index(f"{n}:cs:position:{a}") for a in "xyz"] + [head.index(f"{n}:cs:quaternion:{a}") for a in "wxyz"] for n in want]
        data = np.array([[row[c] for cc in cols for c in cc] for row in rows], float).reshape(-1, len(want), 7)
    # centimetres, left-handed axes, z up -> metres, right-handed, y up
    to = np.array([[1.0, 0, 0], [0, 0, 1], [0, 1, 0]])
    pos = data[..., :3] @ to.T / 100
    rot = quat.to_matrix(data[..., 3:].reshape(-1, 4)).reshape(len(data), len(want), 3, 3)
    rot = to @ rot @ to.T
    k = {n: i for i, n in enumerate(want)}
    p = {j: _finer(pos[:, k[n]], 30) for j, n in BATH.items()}
    r = {j: _finer_rot(rot[:, k[n]], 30) for j, n in BATH.items()}
    blade = _finer(pos[:, k["r_weapon_01"]] - pos[:, k["r_wrist"]], 30)      # the sword's marker lies on the blade
    return Take(p, r, blade / np.linalg.norm(blade, axis=1, keepdims=True))


def _cmu(path: Path) -> Take:
    joints, lines, i = _parse(path)
    motion = np.array([ln.split() for ln in lines[i + 3:] if ln.strip()], float)[1::2]      # the first frame is the T pose
    names, rot, pos = _solve(joints, motion)
    ix = {n: k for k, n in enumerate(names)}
    at = {k: ix[CMU_MAP[n]] for k, n in CMU.items() if n in CMU_MAP}
    return Take({k: pos[:, i] * CMU_UNIT for k, i in at.items()}, {k: rot[:, i] for k, i in at.items()}, None)


def facing(t: Take, around: slice = slice(None)) -> float:
    """Which way the hips and the shoulders look on average (radians about y, 0 is +z)."""
    across = sum(t.p[j + "_l"][around] - t.p[j + "_r"][around] for j in ("hip", "shoulder")).mean(0)
    return float(np.arctan2(-across[2], across[0]))


def load(folders: dict, name: str) -> Take:
    """`folders`: library name -> folder of its files."""
    library, take = name.split(":", 1)
    if library == "accad":
        out = _accad(Path(folders["accad"]) / f"Male2_{take}.bvh")
    elif library == "bath":
        found = sorted(Path(folders["bath"]).rglob(f"mf_crz_swd_static_{take}.CSV"))
        out = _bath(found[0])
    elif library == "cmu":
        out = _cmu(Path(folders["cmu"]) / ("%03d" % int(take.split("_")[0])) / f"{take}.bvh")
    else:
        raise ValueError(f"unknown library {library!r}")
    yaw = facing(out, slice(0, 10))
    mid = (out.p["hip_l"][0] + out.p["hip_r"][0]) / 2 * [1, 0, 1]
    return out.turned(quat.axis_rotation("Y", np.array(-yaw)), mid)


def girdle(p: dict, i: int) -> np.ndarray:
    """The frame of the chest at frame i: x across the shoulders to the left, y up to the neck, z forward."""
    across = p["shoulder_l"][i] - p["shoulder_r"][i]
    up = p["neck"][i] - p["chest"][i]
    x = across / np.linalg.norm(across)
    y = up - x * (up @ x)
    y /= np.linalg.norm(y)
    return np.stack([x, y, np.cross(x, y)], 1)


def bend_lean_turn(m: np.ndarray) -> np.ndarray:
    """Rotations (n, 3, 3) as [bend forward, lean left, turn left] in degrees: the inverse of enemy_blows.turn()."""
    lean = -np.arcsin(np.clip(m[:, 1, 0], -1, 1))
    bend = np.arctan2(-m[:, 1, 2], m[:, 1, 1])
    turned = np.unwrap(np.arctan2(-m[:, 2, 0], m[:, 0, 0]))
    return np.degrees(np.stack([bend, lean, turned], 1))


class Fighter:
    """What the body of a recorded fighter does from one guard to the next, on the time of a blow.

    `marks`: [(second of the blow, frame of the take)], rising; the first is his guard, the last one his guard again; a first mark before second 0 lets the clip begin in the middle of it. `line`: degrees his opponent
    stands to the left of the way he faces at the first frame of the take. `stays`: the last mark is no guard. All turns come out as changes from the first mark, against that line."""

    def __init__(self, folders: dict, take: str, marks: list, line: float = 0.0, mirror: bool = False, stays: bool = False):
        t = load(folders, take)
        t = t.mirrored() if mirror else t
        self.take = t.turned(quat.axis_rotation("Y", np.array(np.radians(-line))), np.zeros(3))
        self.marks = marks
        self.stays = stays

    def frames(self, at: np.ndarray, ease) -> np.ndarray:
        t, f = (np.array(v, float) for v in zip(*self.marks))
        return ease(t, f[:, None], np.clip(at, t[0], t[-1]))[:, 0]

    def _at(self, track: np.ndarray, f: np.ndarray) -> np.ndarray:
        i = np.clip(f.astype(int), 0, len(track) - 2)
        u = (f - i).reshape(-1, *([1] * (track.ndim - 1)))
        return track[i] * (1 - u) + track[i + 1] * u

    def turns(self, joint: str, f: np.ndarray, gain: float = 1.0) -> np.ndarray:
        """[bend, lean, turn] of a joint against the first mark; what is left of it at the last one is let go on the way there."""
        r = self.take.r[joint]
        out = bend_lean_turn(self._ortho(self._at(r, f)) @ self._ortho(self._at(r, self.guard()))[0].T)
        return self.closed(out, f) * gain

    def guard(self) -> np.ndarray:
        """The frame of the first mark: his guard, also where the clip begins later than that."""
        return np.array([self.marks[0][1]], float)

    def closed(self, out: np.ndarray, f: np.ndarray) -> np.ndarray:
        if self.stays:
            return out
        peak = self.marks[-2][1]                                     # from the mark before the last one on
        u = np.clip((f - peak) / max(self.marks[-1][1] - peak, 1e-6), 0, 1)
        return out - out[-1:] * (u * u * (3 - 2 * u)).reshape(-1, *([1] * (out.ndim - 1)))

    @staticmethod
    def _ortho(m: np.ndarray) -> np.ndarray:
        u, _s, v = np.linalg.svd(m)
        return u @ v

    def free_arm(self, f: np.ndarray, side: str = "l") -> tuple[np.ndarray, np.ndarray, float]:
        """(wrist seen from the shoulder, way the elbow points, length of the arm), in the frame of the chest, which carries the shoulder as it was in guard."""
        p, r = self.take.p, self.take.r["chest"]
        i0 = int(round(self.marks[0][1]))
        frame = girdle(p, i0)
        turned = self._ortho(self._at(r, f)) @ self._ortho(self._at(r, self.guard()))[0].T
        now = turned @ frame
        chest = self._at(p["chest"], f)
        home = chest + np.einsum("tij,j->ti", turned, p[f"shoulder_{side}"][i0] - p["chest"][i0])
        wrist, elbow, joint = (self._at(p[f"{j}_{side}"], f) for j in ("wrist", "elbow", "shoulder"))
        along = wrist - joint
        along /= np.linalg.norm(along, axis=1, keepdims=True)
        pole = elbow - joint
        pole -= along * (pole * along).sum(1, keepdims=True)
        length = float(np.linalg.norm(p[f"elbow_{side}"][i0] - p[f"shoulder_{side}"][i0]) + np.linalg.norm(p[f"wrist_{side}"][i0] - p[f"elbow_{side}"][i0]))
        see = lambda v: np.einsum("tji,tj->ti", now, v)              # noqa: E731
        pole = see(pole)
        return see(wrist - home), pole / np.maximum(np.linalg.norm(pole, axis=1, keepdims=True), 1e-6), length
