"""The last touch on a recorded loop: what no body does is taken out of it. The takes carry single-frame leaps (a slipped marker, the seam of the
loop) and the leg solver lets a knee run into its straight end at full speed. Seen in play both look like a jerk of the arms and a snap of the knee.

Biomechanics filters recorded walking at 6 to 10 Hz for the same reason; the windows here cut at about 8 Hz.
"""
import numpy as np

import quat
from skeleton import Skeleton

ARMS_AND_TRUNK = 3        # keys (about a sixtieth of a second each) looked at on either side: trunk, head and arms...
FEET = 2                  # ...the turn of a foot in space...
TOES = 3                  # ...its toes...
KNEES = 2                 # ...and the bend of a knee
LEGS = ("thigh", "calf", "foot", "ball")


def window(half: int) -> np.ndarray:
    w = np.hanning(2 * half + 3)[1:-1]
    return w / w.sum()


def loop_mean(x: np.ndarray, half: int) -> np.ndarray:
    """A looping track (the last key equals the first), each key the mean of its neighbours (Hann weights)."""
    loop = x[:-1]
    out = sum(w * np.roll(loop, k, axis=0) for k, w in zip(range(-half, half + 1), window(half)))
    return np.concatenate([out, out[:1]])


def loop_mean_turn(m: np.ndarray, half: int) -> np.ndarray:
    """The same for a track of rotations (keys, 3, 3)."""
    q = quat.from_matrix(m[:-1])
    out = np.zeros_like(q)
    for k, w in zip(range(-half, half + 1), window(half)):
        other = np.roll(q, k, axis=0)
        out += w * np.where((other * q).sum(-1, keepdims=True) < 0, -other, other)
    out = quat.to_matrix(out / np.linalg.norm(out, axis=-1, keepdims=True))
    return np.concatenate([out, out[:1]])


def unit(v: np.ndarray) -> np.ndarray:
    return v / np.maximum(np.linalg.norm(v, axis=-1, keepdims=True), 1e-9)


def settle(sk: Skeleton, local: np.ndarray, pelvis: np.ndarray) -> np.ndarray:
    """`local` (keys, bones, 3, 3) of a loop without its leaps. `pelvis`: as sk.fk takes it. The feet stay where they were: the legs are solved again
    under the calmer hips, and only the bend of the knee gives (a few millimetres at the foot)."""
    was_r, was_p = sk.fk(local, pelvis)
    out = local.copy()
    for i, bone in enumerate(sk.names):
        if bone == "root" or bone.startswith(LEGS):
            continue
        if np.ptp(local[:, i], axis=0).max() > 1e-6:
            out[:, i] = loop_mean_turn(local[:, i], ARMS_AND_TRUNK)
    r, p = sk.fk(out, pelvis)
    for side in "lr":
        thigh, calf, foot, ball = (sk.index[f"{n}_{side}"] for n in LEGS)
        upper, lower = np.linalg.norm(sk.rest_offset[calf]), np.linalg.norm(sk.rest_offset[foot])
        hip = p[:, thigh]
        turned_foot = loop_mean_turn(was_r[:, foot], FEET)
        ankle = was_p[:, ball] - np.einsum("tij,j->ti", turned_foot, sk.rest_offset[ball])          # the ball of the foot is what stands
        way = ankle - hip
        far = np.linalg.norm(way, axis=1)
        # the bend of the knee (0: straight) that this distance asks for, calmed, and the distance it then gives
        cos = (upper * upper + lower * lower - np.clip(far, 0.1, upper + lower) ** 2) / (2 * upper * lower)
        bend = loop_mean(np.pi - np.arccos(np.clip(cos, -1, 1)), KNEES)
        far = np.sqrt(upper * upper + lower * lower + 2 * upper * lower * np.cos(bend))
        along = unit(way)
        knee = was_p[:, calf] - was_p[:, thigh]
        pole = loop_mean(unit(knee - along * (knee * along).sum(1, keepdims=True)), 1)
        pole = unit(pole - along * (pole * along).sum(1, keepdims=True))
        x = (upper * upper - lower * lower + far * far) / (2 * far)
        mid = hip + along * x[:, None] + pole * np.sqrt(np.maximum(upper * upper - x * x, 0))[:, None]
        end = hip + along * far[:, None]
        rt = quat.between(was_p[:, calf] - was_p[:, thigh], mid - hip) @ was_r[:, thigh]
        rc = quat.between(was_p[:, foot] - was_p[:, calf], end - mid) @ was_r[:, calf]
        up = r[:, sk.parents[thigh]]
        out[:, thigh] = np.swapaxes(up, -1, -2) @ rt
        out[:, calf] = np.swapaxes(rt, -1, -2) @ rc
        out[:, foot] = np.swapaxes(rc, -1, -2) @ turned_foot
        out[:, ball] = loop_mean_turn(local[:, ball], TOES)
    out[-1] = out[0]
    return out


def settle_clip(sk: Skeleton, clip: dict) -> dict:
    """A finished clip (as convert.py writes it) settled, once."""
    if clip.get("settled"):
        return clip
    pelvis = np.array(clip["pelvis"])
    local = np.tile(sk.rest_local, (len(pelvis), 1, 1, 1))
    for bone, q in clip["rot"].items():
        local[:, sk.index[bone]] = quat.to_matrix(np.array(q))
    whole = quat.continuous(quat.from_matrix(settle(sk, local, pelvis)))
    rot = {}
    for bone in clip["rot"]:
        q = whole[:, sk.index[bone]]
        q[-1] = q[0] if q[0] @ q[-2] >= 0 else -q[0]
        rot[bone] = np.round(q, 5).tolist()
    return {**clip, "settled": True, "rot": rot}
