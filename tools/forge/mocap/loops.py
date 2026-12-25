"""Finds the stretch of a recording that repeats best and closes it into a seamless in-place loop."""
import numpy as np

import quat
from sources import FPS

KEY_BONES = ("Head", "hand_l", "hand_r", "calf_l", "calf_r", "foot_l", "foot_r", "ball_l", "ball_r", "lowerarm_l", "lowerarm_r")


def cut_loop(sk, local: np.ndarray, pelvis: np.ndarray, tmin: float, tmax: float, vmin: float):
    """(local, pelvis, speed, (error, start frame, period)). The loop walks towards +Z on the spot; the last frame
    equals the first. `tmin`/`tmax`: loop length in seconds; loops slower than `vmin` m/s are penalised."""
    rot, pos = sk.fk(local, sk.to_root(pelvis))
    key = [sk.index[b] for b in KEY_BONES]
    forward = rot[:, 1] @ sk.rest_rot[1].T @ np.array([0, 0, 1.0])
    heading = np.arctan2(forward[:, 0], forward[:, 2])
    x = pos[:, key] - pelvis[:, None] * [1, 0, 1]
    x = np.einsum("tij,tkj->tki", quat.axis_rotation("Y", -heading), x)
    v = np.gradient(x, axis=0) * FPS * 0.12
    features = np.concatenate([x, v], 1).reshape(len(x), -1)
    unwrapped = np.unwrap(heading)
    total = len(local)
    best = (9e9,)
    for period in range(int(tmin * FPS), int(tmax * FPS)):
        if period >= total:
            break
        a = np.arange(0, total - period, 2)
        err = np.sqrt(((features[a + period] - features[a]) ** 2).mean(1)) + 0.25 * np.abs(unwrapped[a + period] - unwrapped[a])
        moved = pelvis[a + period] - pelvis[a]
        err = err + 9 * (np.hypot(moved[:, 0], moved[:, 2]) / period * FPS < vmin)
        k = err.argmin()
        if err[k] < best[0]:
            best = (err[k], a[k], period)
    _err, start, period = best
    local = local[start:start + period + 1].copy()
    p = pelvis[start:start + period + 1].copy()
    d = p[-1] - p[0]
    turn = quat.axis_rotation("Y", np.array(-np.arctan2(d[0], d[2])))     # walk towards +Z
    p = (p - p[0] * [1, 0, 1]) @ turn.T
    root = sk.rest_local[0]
    local[:, 1] = root.T @ turn @ root @ local[:, 1]
    speed = np.hypot(d[0], d[2]) / period * FPS
    u = np.linspace(0, 1, period + 1)
    p[:, 2] -= u * np.hypot(d[0], d[2])                                    # on the spot
    p[:, 0] -= u * p[-1, 0]
    p[:, 1] += u * (p[0, 1] - p[-1, 1])
    p[:, [0, 2]] -= p[:-1, [0, 2]].mean(0)
    for i in range(local.shape[1]):                                        # spread what is left of the seam
        q = quat.from_matrix(local[-1, i].T @ local[0, i])
        q = q * np.sign(q[0] + 1e-12)
        angle = 2 * np.arccos(np.clip(q[0], -1, 1))
        if angle > 1e-4:
            local[:, i] = local[:, i] @ quat.angle_axis(np.tile(q[1:], (period + 1, 1)), u * angle)
    return local, p, speed, best
