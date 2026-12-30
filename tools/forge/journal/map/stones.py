"""The named stones, drawn after their models (assets/forged/props/named_stones): the outline is traced from the finished mesh seen from
the side that shows best what gave it its name, and the hatching lies where the mesh turns away from the light."""
from __future__ import annotations

import json
import math
import struct
from pathlib import Path

import numpy as np

import quill

ROOT = Path(__file__).resolve().parents[4]
FOLDER = ROOT / "assets" / "forged" / "props" / "named_stones"
SIDE = {"stone_zampa_da_gal": 2, "stone_manarot": 0, "stone_schena_da_mul": 4, "stone_calcarot": 0, "stone_pontirol": 3}      # times 45 degrees: 0 from the south, then by the east
PPM = 60.0


def triangles(path: Path) -> np.ndarray:
    data = path.read_bytes()
    size = struct.unpack("<I", data[12:16])[0]
    doc = json.loads(data[20:20 + size])
    blob = data[28 + size:]

    def read(i: int) -> np.ndarray:
        a = doc["accessors"][i]
        v = doc["bufferViews"][a["bufferView"]]
        kind = {5123: "<u2", 5125: "<u4", 5126: "<f4", 5121: "u1"}[a["componentType"]]
        wide = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}[a["type"]]
        return np.frombuffer(blob, kind, a["count"] * wide, v.get("byteOffset", 0) + a.get("byteOffset", 0)).reshape(-1, wide)

    out = []
    for mesh in doc["meshes"]:
        for p in mesh["primitives"]:
            out.append(read(p["attributes"]["POSITION"])[read(p["indices"])[:, 0].astype(int)].reshape(-1, 3, 3))
    return np.concatenate(out).astype(np.float64)


def seen(tri: np.ndarray, side: int) -> tuple:
    """(mask, normal x, normal y) as one sees the stone from that side; row 0 is the top, the last row the ground."""
    a = math.tau * side / 8.0
    x = tri[..., 0] * math.cos(a) - tri[..., 2] * math.sin(a)
    z = tri[..., 0] * math.sin(a) + tri[..., 2] * math.cos(a)
    y = tri[..., 1]
    x0, top = x.min(), y.max()
    w, h = int((x.max() - x0) * PPM) + 3, int(top * PPM) + 3
    depth = np.full((h, w), -1e9)
    nx, ny = np.zeros((h, w)), np.zeros((h, w))
    px, py = (x - x0) * PPM + 1, (top - y) * PPM + 1
    e1 = np.stack([x[:, 1] - x[:, 0], y[:, 1] - y[:, 0], z[:, 1] - z[:, 0]], 1)
    e2 = np.stack([x[:, 2] - x[:, 0], y[:, 2] - y[:, 0], z[:, 2] - z[:, 0]], 1)
    n = np.cross(e1, e2)
    n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-12)
    for t in range(len(tri)):
        ax, bx, cx = px[t]
        ay, by, cy = py[t]
        den = (by - cy) * (ax - cx) + (cx - bx) * (ay - cy)
        if abs(den) < 1e-9:
            continue
        i0, i1 = max(0, int(min(ax, bx, cx))), min(w - 1, int(max(ax, bx, cx)) + 1)
        j0, j1 = max(0, int(min(ay, by, cy))), min(h - 1, int(max(ay, by, cy)) + 1)
        if i0 > i1 or j0 > j1:
            continue
        gx, gy = np.meshgrid(np.arange(i0, i1 + 1), np.arange(j0, j1 + 1))
        u = ((by - cy) * (gx - cx) + (cx - bx) * (gy - cy)) / den
        v = ((cy - ay) * (gx - cx) + (ax - cx) * (gy - cy)) / den
        ok = (u >= -0.01) & (v >= -0.01) & (u + v <= 1.01)
        if not ok.any():
            continue
        zz = u * z[t, 0] + v * z[t, 1] + (1 - u - v) * z[t, 2]
        sub = depth[j0:j1 + 1, i0:i1 + 1]
        near = ok & (zz > sub)
        sub[near] = zz[near]
        s = 1.0 if n[t, 2] >= 0 else -1.0
        nx[j0:j1 + 1, i0:i1 + 1][near] = n[t, 0] * s
        ny[j0:j1 + 1, i0:i1 + 1][near] = n[t, 1] * s
    return depth > -1e8, nx, ny


def largest(mask: np.ndarray) -> np.ndarray:
    left = mask.copy()
    best = np.zeros_like(mask)
    while left.any():
        j, i = np.argwhere(left)[0]
        blob = np.zeros_like(mask)
        blob[j, i] = True
        while True:
            g = blob.copy()
            g[1:] |= blob[:-1]
            g[:-1] |= blob[1:]
            g[:, 1:] |= blob[:, :-1]
            g[:, :-1] |= blob[:, 1:]
            g &= left
            if g.sum() == blob.sum():
                break
            blob = g
        if blob.sum() > best.sum():
            best = blob
        left &= ~blob
    return best


def soft(v: np.ndarray, r: int) -> np.ndarray:
    k = np.ones(2 * r + 1) / (2 * r + 1)
    for ax in (0, 1):
        v = np.apply_along_axis(lambda c: np.convolve(np.pad(c, r, mode="edge"), k, "valid"), ax, v)
    return v


def border(mask: np.ndarray) -> np.ndarray:
    """The outline of one blob, walked round once (x, y)."""
    m = np.pad(mask, 1)
    j, i = np.argwhere(m)[0]
    ring = [(0, -1), (-1, -1), (-1, 0), (-1, 1), (0, 1), (1, 1), (1, 0), (1, -1)]
    start, out, back = (j, i), [(i - 1, j - 1)], 0
    here = start
    for _ in range(40000):
        for k in range(8):
            d = ring[(back + k) % 8]
            q = (here[0] + d[0], here[1] + d[1])
            if m[q]:
                back = (ring.index(d) + 5) % 8
                here = q
                break
        if here == start:
            break
        out.append((here[1] - 1, here[0] - 1))
    return np.array(out, float)


def thin_out(p: np.ndarray, eps: float) -> list:
    """Douglas-Peucker: the corners a hand would pick."""
    if len(p) < 3:
        return p.tolist()
    a, b = p[0], p[-1]
    d = b - a
    L = np.hypot(*d)
    off = np.hypot(*(p - a).T) if L < 1e-9 else np.abs(d[0] * (p[:, 1] - a[1]) - d[1] * (p[:, 0] - a[0])) / L
    k = int(off.argmax())
    if off[k] < eps:
        return [a.tolist(), b.tolist()]
    return thin_out(p[:k + 1], eps)[:-1] + thin_out(p[k:], eps)


def model(stone: str) -> dict:
    mask, nx, ny = seen(triangles(FOLDER / (stone + ".glb")), SIDE[stone])
    r = 2
    big = largest(soft(mask.astype(float), r) > 0.5)
    return {"mask": big, "nx": soft(np.where(mask, nx, 0.0), 4), "ny": soft(np.where(mask, ny, 0.0), 4)}


def runs(mask: np.ndarray, origin, way, reach: float) -> list:
    n = int(reach)
    t = np.arange(-n, n + 1)
    x = np.round(origin[0] + way[0] * t).astype(int)
    y = np.round(origin[1] + way[1] * t).astype(int)
    ok = (x >= 0) & (y >= 0) & (x < mask.shape[1]) & (y < mask.shape[0])
    v = np.zeros(len(t), bool)
    v[ok] = mask[y[ok], x[ok]]
    e = np.diff(np.concatenate([[0], v.astype(int), [0]]))
    return [(t[a], t[b - 1]) for a, b in zip(np.nonzero(e == 1)[0], np.nonzero(e == -1)[0])]


def draw(q: quill.Quill, stone: str, x: float, y: float, h: float, told: bool = False) -> None:
    """The stone `h` cm high with the middle of its foot at (x, y)."""
    r = q.r
    m = model(stone)
    mask = m["mask"]
    s = h / mask.shape[0]
    foot = np.nonzero(mask[-6:].any(0))[0]
    mid = (foot.min() + foot.max()) / 2.0

    def page(p) -> np.ndarray:
        p = np.asarray(p, float)
        return np.stack([x + (p[..., 0] - mid) * s, y - (mask.shape[0] - p[..., 1]) * s], -1)

    b = border(mask)
    k = int(np.argmax(b[:, 1] * 10 - b[:, 0]))                       # begin at the left end of the foot
    b = np.roll(b, -k, 0)
    pts = np.array(thin_out(np.vstack([b, b[:1]]), 0.030 / s))
    whole = page(pts)
    q.s.wipe([(a + q.shift[0], c + q.shift[1]) for a, c in whole])
    # open at the foot: the outline without the ground line
    low = mask.shape[0] - 0.05 * mask.shape[0]
    keep, cur = [], []
    for i in range(len(pts) - 1):
        a, c = pts[i], pts[i + 1]
        if a[1] > low and c[1] > low:
            if len(cur) > 1:
                keep.append(cur)
            cur = []
            continue
        if not cur:
            cur = [a]
        cur.append(c)
    if len(cur) > 1:
        keep.append(cur)
    for chain in keep:                                               # in pulls: a new one at every hard corner
        part = [chain[0]]
        for i in range(1, len(chain)):
            part.append(chain[i])
            hard = False
            if i < len(chain) - 1:
                u, v = np.array(chain[i]) - chain[i - 1], np.array(chain[i + 1]) - chain[i]
                hard = (u @ v) / max(np.hypot(*u) * np.hypot(*v), 1e-9) < 0.55
            if hard or i == len(chain) - 1:
                q_pts = page(np.array(part))
                side = 0.052 if q_pts[-1][1] > q_pts[0][1] else 0.038
                q.line(q_pts, side, (0.85, 1.05, 0.75), shake=0.35)
                part = [chain[i]]
    if told:
        return
    # the dark: where the mesh turns to the right or down
    dark = mask & ((m["nx"] - 0.35 * m["ny"]) > 0.06)
    deep = mask & ((m["nx"] - 0.55 * m["ny"]) > 0.42)
    span = float(np.hypot(*mask.shape))
    c = np.array([mask.shape[1] / 2.0, mask.shape[0] / 2.0])
    for area, ang, gap, w in ((dark, 74.0, 0.072, 0.026), (deep, 112.0, 0.080, 0.024)):
        a = math.radians(ang)
        way, across = np.array([math.cos(a), math.sin(a)]), np.array([-math.sin(a), math.cos(a)])
        at = -span / 2.0
        while at < span / 2.0:
            for t0, t1 in runs(area, c + across * at, way, span):
                if (t1 - t0) * s < 0.06:
                    continue
                t1 = t0 + (t1 - t0) * r.uniform(0.7, 1.0)
                p0, p1 = c + across * at + way * t0, c + across * at + way * t1
                q.line(page(np.array([p0, (p0 + p1) / 2.0 + across * r.gauss(0.0, 0.006 / s), p1])), w, (0.95, 1.0, 0.45), shake=0.4, blob=0.04)
            at += gap / s * r.uniform(0.75, 1.3)
    fw = (foot.max() - foot.min()) * s
    q.line([(x - fw * 0.62, y + 0.01), (x, y + 0.03), (x + fw * 0.75, y + 0.005)], 0.030, (0.35, 1.0, 0.3), shake=0.8)
    for _ in range(3):
        gx = x + r.uniform(-0.6, 0.75) * fw
        q.tick(gx, y + 0.02, -90.0 + r.uniform(-30, 30), 0.07, 0.022)
