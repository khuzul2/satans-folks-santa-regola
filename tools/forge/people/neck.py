"""After `face`, for whoever shows a bare neck: neck.py <id>. Two triangles of skin at the sides of the neck lie in the atlas as islands of a few
texels, so they look like plain patches. They move into the gap they left at the edge of the head's island, where the skin around them is
carried on in all maps. Works on the finished files in assets: the two .glb of <id> and the maps of the one whose clothes it wears.
"""
import json
import struct
import sys

import numpy as np
from PIL import Image, ImageDraw
from scipy.ndimage import binary_dilation, distance_transform_edt, gaussian_filter
from scipy.sparse import coo_matrix, lil_matrix
from scipy.sparse.csgraph import connected_components
from scipy.sparse.linalg import lsqr

from base import ROOT, recipe, wearer
from packed import loose
sys.path.insert(0, str(ROOT / "tools/forge"))
from stored import picture  # noqa: E402

ASSETS = ROOT / "assets/forged/characters"


class Skin:
    """Places, texture places and triangles of a .glb; the texture places can be written back."""

    def __init__(self, path) -> None:
        self.path, self.raw = path, bytearray(loose(path.read_bytes()))
        n = struct.unpack("<I", self.raw[12:16])[0]
        self.j, self.at = json.loads(self.raw[20:20 + n]), 28 + n
        p = self.j["meshes"][0]["primitives"][0]
        self.V, self.F = self.read(p["attributes"]["POSITION"]), self.read(p["indices"]).reshape(-1, 3).astype(int)
        self.uv = p["attributes"]["TEXCOORD_0"]
        self.U = self.read(self.uv).astype(float)
        e = np.concatenate([self.F[:, :2], self.F[:, 1:]])
        self.L = connected_components(coo_matrix((np.ones(len(e)), (e[:, 0], e[:, 1])), (len(self.V),) * 2), False)[1]

    def place(self, i):
        a = self.j["accessors"][i]
        b = self.j["bufferViews"][a["bufferView"]]
        return a, self.at + b.get("byteOffset", 0) + a.get("byteOffset", 0), {5126: "<f4", 5125: "<u4", 5123: "<u2"}[a["componentType"]]

    def read(self, i):
        a, o, t = self.place(i)
        k = {"SCALAR": 1, "VEC2": 2, "VEC3": 3}[a["type"]]
        return np.frombuffer(bytes(self.raw), t, a["count"] * k, o).reshape(-1, k)

    def write(self) -> None:
        a, o, t = self.place(self.uv)
        b = self.U.astype(t).tobytes()
        self.raw[o:o + len(b)] = b
        for k, f in (("min", self.U.min(0)), ("max", self.U.max(0))):
            assert k not in a or np.allclose(a[k], f, atol=1e-5), "the texture places left the range the file names"
        self.path.write_bytes(self.raw)

    def darts(self):
        """The head's island, and each patch at the neck with the vertices it shares with it, from back to front."""
        top = self.V[:, 1].max()
        size = np.bincount(self.L)
        reach = [(np.prod(np.ptp(self.U[self.L == l], 0)), l) for l in np.nonzero(size > size.max() * .2)[0] if self.V[self.L == l][:, 1].min() > top - .35]
        head = max(reach)[1]
        known = {}
        for i in np.nonzero(self.L == head)[0]:
            known.setdefault(tuple(np.round(self.V[i], 5)), []).append(i)
        out = []
        for l in np.nonzero((size > 12) & (size < 400))[0]:
            k = np.nonzero(self.L == l)[0]
            pairs = [(i, known[q]) for i in k if (q := tuple(np.round(self.V[i], 5))) in known]
            low, high = self.V[k][:, 1].min(), self.V[k][:, 1].max()
            if pairs:                           # at the middle of the back the island has two edges: the one on this side
                side = np.median([self.U[h[0]] for _, h in pairs], 0)
                pairs = [(i, min(h, key=lambda q: abs(self.U[q] - side).sum())) for i, h in pairs]
            z = [self.V[i, 2] for i, _ in pairs] or [0]
            if len(pairs) > 5 and top - .26 < low and high < top - .14 and min(z) < -.02 and max(z) > .03:
                out.append((k, sorted(pairs, key=lambda p: self.V[p[0], 2])))
        return head, out


def spread(s: Skin, k, pairs) -> np.ndarray:
    """Lays a patch into the gap: what it shares with the head's island lies on its edge, the rest keeps its angles (least squares).
    Behind the lowest point of the edge, under the hair, it is folded back over the edge instead. Gives the triangles that lie in the gap."""
    edge = np.array([p[0] for p in pairs])
    tip = max(range(len(pairs)), key=lambda i: s.V[edge[i], 1] if s.V[edge[i], 2] > -.005 else -9)
    low = min(range(tip), key=lambda i: s.V[edge[i], 1])
    for i, h in pairs:
        s.U[i] = s.U[h]
    z0 = s.V[edge[low], 2]
    rest = [i for i in k if i not in set(edge)]
    front = [i for i in rest if s.V[i, 2] >= z0]
    tri = s.F[np.isin(s.F[:, 0], k)]
    lies = tri[np.isin(tri, front + list(edge[low:])).all(1)]
    no = {v: n for n, v in enumerate(front)}
    A, b = lil_matrix((2 * len(lies), 2 * len(front))), np.zeros(2 * len(lies))
    d = s.U[s.F[s.L[s.F[:, 0]] == s.L[pairs[0][1]]]]
    d = d[:, 1:] - d[:, :1]
    turn = np.sign((d[:, 0, 0] * d[:, 1, 1] - d[:, 0, 1] * d[:, 1, 0]).sum())            # which way round the atlas shows the skin
    for r, t in enumerate(lies):
        p = s.V[t]
        x = (p[1] - p[0]) / np.linalg.norm(p[1] - p[0])
        n = np.cross(p[1] - p[0], p[2] - p[0])
        area = np.linalg.norm(n)
        y = np.cross(n / area, x) * turn
        q = np.stack([(p - p[0]) @ x, (p - p[0]) @ y], 1)
        for c in range(3):                      # conformal: the gradient of v is that of u turned by a right angle
            g = q[(c + 2) % 3] - q[(c + 1) % 3]
            for row, (cu, cv) in enumerate(((g[0], -g[1]), (g[1], g[0]))):
                for f, comp in ((cu, 0), (cv, 1)):
                    f = f / np.sqrt(area)
                    if t[c] in no:
                        A[2 * r + row, 2 * no[t[c]] + comp] += f
                    else:
                        b[2 * r + row] -= f * s.U[t[c], comp]
    s.U[front] = lsqr(A.tocsr(), b, atol=1e-12, btol=1e-12, iter_lim=20000)[0].reshape(-1, 2)
    back = edge[:low + 1]
    inner = s.U[s.L == s.L[pairs[0][1]]].mean(0)
    for i in set(rest) - set(front):
        d = np.linalg.norm(s.V[back] - s.V[i], axis=1)
        n = int(d.argmin())
        a, c = s.U[back[max(n - 1, 0)]], s.U[back[min(n + 1, len(back) - 1)]]
        way = np.array([-(c - a)[1], (c - a)[0]]) / np.linalg.norm(c - a)
        size = np.linalg.norm(c - a) / np.linalg.norm(s.V[back[max(n - 1, 0)]] - s.V[back[min(n + 1, len(back) - 1)]])
        s.U[i] = s.U[back[n]] + way * np.sign(way @ (inner - s.U[back[n]])) * d[n] * size
    return lies


def carry_on(a: np.ndarray, hole, skin) -> np.ndarray:
    """Fills `hole` from the skin around it: its colour runs evenly from edge to edge, its grain is that of the skin mirrored at the edge."""
    y0, x0 = np.maximum(np.argwhere(hole).min(0) - 80, 0)
    y1, x1 = np.argwhere(hole).max(0) + 80
    w = (slice(y0, y1), slice(x0, x1))
    a, hole, skin = a.copy(), hole[w], skin[w] & ~hole[w]
    c = a[w].astype(float).reshape(*hole.shape, -1)
    near = gaussian_filter(skin.astype(float), 4)[..., None]
    smooth = np.stack([gaussian_filter(c[..., i] * skin, 4) for i in range(c.shape[-1])], -1) / np.maximum(near, 1e-6)
    _, (iy, ix) = distance_transform_edt(~skin, return_indices=True)
    y, x = np.nonzero(hole)
    my, mx = iy[y, x], ix[y, x]
    ry, rx = np.clip(2 * my - y, 0, hole.shape[0] - 1), np.clip(2 * mx - x, 0, hole.shape[1] - 1)
    ok = skin[ry, rx]
    ry, rx = np.where(ok, ry, my), np.where(ok, rx, mx)
    even = np.where(skin[..., None], smooth, smooth[iy, ix])
    for _ in range(1500):                       # heat that runs in from the skin; no skin on the far side: no change across it
        new = (np.roll(even, 1, 0) + np.roll(even, -1, 0) + np.roll(even, 1, 1) + np.roll(even, -1, 1)) / 4
        even[hole] = new[hole]
    c[y, x] = even[y, x] + (c[ry, rx] - smooth[ry, rx])
    a[w] = np.clip(c + .5, 0, 255).astype(np.uint8).reshape(a[w].shape)
    return a


def main(pid: str) -> None:
    own = ASSETS / pid
    maps = ASSETS / wearer(recipe(pid))
    gaps, files = [], []
    for f in (own / f"{pid}.glb", own / f"{pid}_light.glb"):
        s = Skin(f)
        head, darts = s.darts()
        files.append((s, [head] + [s.L[k[0]] for k, _ in darts]))
        lie = [spread(s, k, pairs) for k, pairs in darts]
        gaps += [(s.U.copy(), t) for t in lie]
        rest = polygons(s.U * 2048, s.F[~np.isin(s.L[s.F[:, 0]], files[-1][1])], 2048)
        taken = [round(float(rest[polygons(s.U * 2048, t, 2048)].mean()), 2) for t in lie]
        if len(darts) == 2 and max(taken) > .25:  # something else lies in one gap: that patch takes the skin of the other side
            assert min(taken) <= .25, f"both gaps are taken: {taken}"
            (k, a), (_, b) = darts if taken[0] > .25 else darts[::-1]
            n = min(len(a), len(b)) - 1
            x, y = s.U[[p[0] for p in a[:n]]], s.U[[p[0] for p in b[:n]]]
            s.U[k] = np.c_[s.U[k], np.ones(len(k))] @ np.linalg.lstsq(np.c_[x, np.ones(n)], y, rcond=None)[0]
        s.write()
        print(f.name, "patches moved:", len(darts), "taken by something else:", taken)
    for name in ("albedo.webp", "normal.webp", "rough.png", "ao.png", "mask.png"):
        path = maps / f"{maps.name}_{name}"
        im = picture(path)                            # saved as the .png it names, also where it was read from a .webp
        a = np.asarray(im)
        S = a.shape[0]
        draw = lambda s, tri: polygons(s.U * S, tri, S)
        s, neck = files[0]
        # the maps have faults along the edge of the island: skin is taken from farther in
        skin = distance_transform_edt(draw(s, s.F[s.L[s.F[:, 0]] == neck[0]])) > 16 * S / 2048
        rest = np.zeros((S, S), bool)            # what else lies there keeps its rim
        for t, neck in files:
            rest |= draw(t, t.F[~np.isin(t.L[t.F[:, 0]], neck)])
        rest = binary_dilation(rest, iterations=4 * S // 2048)
        for n in range(2):
            hole = np.zeros((S, S), bool)
            for u, lies in gaps[n::2]:
                hole |= polygons(u * S, lies, S)
            hole = binary_dilation(hole, iterations=20 * S // 2048)
            a = carry_on(a, hole & ~skin & ~rest, skin)
        Image.fromarray(a, im.mode).save(path, **({"quality": 97, "method": 6} if name.endswith("webp") else {"optimize": True}))
        print(path.name, path.stat().st_size)


def polygons(p, tri, S) -> np.ndarray:
    m = Image.new("L", (S, S))
    d = ImageDraw.Draw(m)
    for t in tri:
        d.polygon([tuple(q) for q in p[t]], fill=1)
    return np.asarray(m).astype(bool)


if __name__ == "__main__":
    for q in sys.argv[1:]:
        main(q)
