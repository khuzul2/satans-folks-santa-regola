"""Quick grey pictures of a fitted hand and its thing from four sides (grips.py --look): skin that is inside the thing is red."""
import numpy as np
from PIL import Image

VIEWS = {"back": ((0, 0, 1), (0, 1, 0)), "palm": ((0, 0, -1), (0, 1, 0)), "tips": ((1, 0, 0), (0, 1, 0)), "thumb": ((0, 1, 0.25), (0, 0, 1))}


def shade(parts: list, way, up, size: int = 420, half: float = 0.10) -> np.ndarray:
    """`parts`: (points, triangles, colour per point); seen along -`way`."""
    way, up = np.asarray(way, float), np.asarray(up, float)
    way /= np.linalg.norm(way)
    right = np.cross(up, way)
    right /= np.linalg.norm(right)
    up = np.cross(way, right)
    pic, deep = np.full((size, size, 3), 0.16), np.full((size, size), -9.0)
    light = way * 0.6 + up * 0.6 + right * 0.45
    light /= np.linalg.norm(light)
    for v, f, col in parts:
        q = np.stack([(v @ right / half + 1) * size / 2, (1 - v @ up / half) * size / 2, v @ way], 1)
        n = np.cross(v[f[:, 1]] - v[f[:, 0]], v[f[:, 2]] - v[f[:, 0]])
        n /= np.linalg.norm(n, axis=1, keepdims=True) + 1e-12
        lit = 0.25 + 0.75 * np.abs(n @ light) ** 1.0
        for t, k in zip(f, lit):
            a, b, c = q[t]
            x0, x1 = int(max(np.floor(min(a[0], b[0], c[0])), 0)), int(min(np.ceil(max(a[0], b[0], c[0])) + 1, size))
            y0, y1 = int(max(np.floor(min(a[1], b[1], c[1])), 0)), int(min(np.ceil(max(a[1], b[1], c[1])) + 1, size))
            if x0 >= x1 or y0 >= y1:
                continue
            area = (b[0] - a[0]) * (c[1] - a[1]) - (c[0] - a[0]) * (b[1] - a[1])
            if abs(area) < 1e-9:
                continue
            x, y = np.meshgrid(np.arange(x0, x1) + 0.5, np.arange(y0, y1) + 0.5)
            u = ((x - a[0]) * (c[1] - a[1]) - (c[0] - a[0]) * (y - a[1])) / area
            w = ((b[0] - a[0]) * (y - a[1]) - (x - a[0]) * (b[1] - a[1])) / area
            z = a[2] + u * (b[2] - a[2]) + w * (c[2] - a[2])
            hit = (u >= -0.01) & (w >= -0.01) & (u + w <= 1.01) & (z > deep[y0:y1, x0:x1])
            deep[y0:y1, x0:x1][hit] = z[hit]
            pic[y0:y1, x0:x1][hit] = (col[t].mean(0) * k)
    return pic


def rod(r: float, down: float, up: float) -> tuple:
    a = np.linspace(0, 2 * np.pi, 25)
    v = np.concatenate([np.stack([np.cos(a) * r, np.full(25, y), np.sin(a) * r], 1) for y in (down, up)])
    i = np.arange(24)
    return v, np.concatenate([np.stack([i, i + 25, i + 1], 1), np.stack([i + 1, i + 25, i + 26], 1)])


def sheet(path, arms, seen: dict, solid) -> None:
    rows = []
    for s, got in seen.items():
        h = arms.hands[s]
        f = h.f[~np.isin(h.main[h.f], ("upperarm", "clavicle", "lowerarm")).any(1)]
        d = np.full(len(got["v"]), 1.0) if solid is None else solid(got["v"])
        col = np.where((d < -0.001)[:, None], (1.0, 0.1, 0.1), (0.85, 0.66, 0.54))
        parts = [(got["v"], f, col)]
        if solid is not None:
            v, tri = (solid.v, solid.f) if hasattr(solid, "v") else rod(solid.r * (0.25 if solid.r > 0.02 else 1.0), solid.down, solid.up)
            keep = (np.abs(v[tri]).max(1) < 0.12).all(1)
            parts.append((v, tri[keep], np.tile((0.45, 0.5, 0.6), (len(v), 1))))
        rows.append(np.concatenate([shade(parts, *VIEWS[k]) for k in VIEWS], 1))
    Image.fromarray((np.concatenate(rows, 0).clip(0, 1) * 255).astype(np.uint8)).save(path, quality=88)
