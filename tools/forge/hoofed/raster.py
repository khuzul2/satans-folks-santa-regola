"""A small z-buffer painter for filmstrips of the moving animal (for the maker's eyes; the game never sees it)."""
import numpy as np
from numba import njit


@njit(cache=True, fastmath=True)
def draw(img, zb, P, F, C, L):
    h, w = zb.shape
    for f in range(len(F)):
        a, b, c = F[f]
        x0, y0, z0 = P[a]
        x1, y1, z1 = P[b]
        x2, y2, z2 = P[c]
        d = (y1 - y2) * (x0 - x2) + (x2 - x1) * (y0 - y2)
        if abs(d) < 1e-9:
            continue
        for j in range(max(int(min(y0, y1, y2)), 0), min(int(max(y0, y1, y2)) + 2, h)):
            for i in range(max(int(min(x0, x1, x2)), 0), min(int(max(x0, x1, x2)) + 2, w)):
                u = ((y1 - y2) * (i - x2) + (x2 - x1) * (j - y2)) / d
                v = ((y2 - y0) * (i - x2) + (x0 - x2) * (j - y2)) / d
                t = 1 - u - v
                if u < -1e-4 or v < -1e-4 or t < -1e-4:
                    continue
                z = u * z0 + v * z1 + t * z2
                if z > zb[j, i]:
                    zb[j, i] = z
                    s = L[f]
                    img[j, i, 0] = C[f, 0] * s
                    img[j, i, 1] = C[f, 1] * s
                    img[j, i, 2] = C[f, 2] * s


def shot(parts, size, scale, centre, yaw=90.0, pitch=0.0, bg=(118, 122, 124), ground=True):
    """parts: [(V, F, colour per face)]; yaw 90 = the animal seen from its left, looking right in the picture is backwards."""
    w, h = size
    ss = 2
    img = np.empty((h * ss, w * ss, 3), np.float32)
    img[:] = bg
    zb = np.full((h * ss, w * ss), -1e9, np.float32)
    a, p = np.radians(yaw), np.radians(pitch)
    view = np.array((np.sin(a) * np.cos(p), np.cos(a) * np.cos(p), np.sin(p)))      # towards the eye
    right = np.array((np.cos(a), -np.sin(a), 0.0)) * -1
    up = np.cross(view, right) * -1
    if up[2] < 0:
        up = -up
    sun = np.array((.45, .35, .82))
    sun /= np.linalg.norm(sun)
    k = scale * ss
    if ground:
        gy = int(h * ss / 2 + centre[2] * k)
        if pitch == 0:
            img[max(gy, 0):] = np.array(bg) * .72
    for V, F, C in parts:
        q = V - np.asarray(centre)
        X = np.stack((q @ right * k + w * ss / 2, -(q @ up) * k + h * ss / 2, q @ view), 1).astype(np.float32)
        n = np.cross(V[F[:, 1]] - V[F[:, 0]], V[F[:, 2]] - V[F[:, 0]])
        n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-12)
        L = .42 + .55 * np.clip(n @ sun, 0, 1) + .18 * np.clip(n @ view, 0, 1)
        draw(img, zb, X, F.astype(np.int64), C.astype(np.float32), L.astype(np.float32))
    img = img.reshape(h, ss, w, ss, 3).mean((1, 3))
    return np.clip(img, 0, 255).astype(np.uint8)
