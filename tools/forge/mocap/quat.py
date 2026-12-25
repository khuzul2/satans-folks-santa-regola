"""Small rotation toolbox on stacks of 3x3 matrices and (w, x, y, z) quaternions."""
import numpy as np


def axis_rotation(axis: str, angle: np.ndarray) -> np.ndarray:
    """Matrices (angle.shape + (3, 3)) that turn by `angle` (radians) about the X, Y or Z axis."""
    c, s = np.cos(angle), np.sin(angle)
    o, z = np.ones_like(angle), np.zeros_like(angle)
    m = {"X": [o, z, z, z, c, -s, z, s, c], "Y": [c, z, s, z, o, z, -s, z, c], "Z": [c, -s, z, s, c, z, z, z, o]}[axis]
    return np.stack(m, -1).reshape(angle.shape + (3, 3))


def from_matrix(m: np.ndarray) -> np.ndarray:
    """(w, x, y, z) quaternions of rotation matrices."""
    m = np.asarray(m)
    t = m[..., 0, 0] + m[..., 1, 1] + m[..., 2, 2]
    c = np.stack([t, m[..., 0, 0], m[..., 1, 1], m[..., 2, 2]], -1).argmax(-1)
    w = np.stack([1 + t, m[..., 2, 1] - m[..., 1, 2], m[..., 0, 2] - m[..., 2, 0], m[..., 1, 0] - m[..., 0, 1]], -1)
    x = np.stack([m[..., 2, 1] - m[..., 1, 2], 1 + 2 * m[..., 0, 0] - t, m[..., 0, 1] + m[..., 1, 0], m[..., 0, 2] + m[..., 2, 0]], -1)
    y = np.stack([m[..., 0, 2] - m[..., 2, 0], m[..., 0, 1] + m[..., 1, 0], 1 + 2 * m[..., 1, 1] - t, m[..., 1, 2] + m[..., 2, 1]], -1)
    z = np.stack([m[..., 1, 0] - m[..., 0, 1], m[..., 0, 2] + m[..., 2, 0], m[..., 1, 2] + m[..., 2, 1], 1 + 2 * m[..., 2, 2] - t], -1)
    a = np.stack([w, x, y, z], -2)
    q = np.take_along_axis(a, c[..., None, None], -2)[..., 0, :]
    return q / np.linalg.norm(q, axis=-1, keepdims=True)


def to_matrix(q: np.ndarray) -> np.ndarray:
    q = np.asarray(q, float)
    w, x, y, z = np.moveaxis(q / np.linalg.norm(q, axis=-1, keepdims=True), -1, 0)
    return np.stack([1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w),
                     2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w),
                     2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)], -1).reshape(q.shape[:-1] + (3, 3))


def angle_axis(axis: np.ndarray, angle: np.ndarray) -> np.ndarray:
    axis = axis / (np.linalg.norm(axis, axis=-1, keepdims=True) + 1e-12)
    half = np.asarray(angle)[..., None] / 2
    return to_matrix(np.concatenate([np.cos(half), np.sin(half) * axis], -1))


def between(a: np.ndarray, b: np.ndarray) -> np.ndarray:
    """The shortest rotation that turns direction `a` into direction `b`."""
    a = a / np.linalg.norm(a, axis=-1, keepdims=True)
    b = b / np.linalg.norm(b, axis=-1, keepdims=True)
    return angle_axis(np.cross(a, b) + 1e-9, np.arccos(np.clip((a * b).sum(-1), -1, 1)))


def mean_matrix(q: np.ndarray) -> np.ndarray:
    """The average rotation of quaternions that lie close together."""
    q = q * np.where((q * q[:1]).sum(-1, keepdims=True) < 0, -1, 1)
    return to_matrix(q.mean(0))


def continuous(q: np.ndarray) -> np.ndarray:
    """The same rotations with no sign flips between neighbouring frames (frames on axis 0)."""
    q = q.copy()
    for i in range(1, len(q)):
        q[i] *= np.where((q[i] * q[i - 1]).sum(-1, keepdims=True) < 0, -1, 1)
    return q
