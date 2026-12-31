"""How far a point is from the book (metres in the book's frame, negative inside): a grid of distances, read by interpolation. The book counts as what lies between
its lowest and its highest skin seen from straight below and above; the ties do not count."""
import sys
from pathlib import Path

import numpy as np
from scipy.ndimage import map_coordinates
from scipy.spatial import cKDTree

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
STEP, FINE = 0.0015, 0.00105             # of the grid; between the rays that look for the skin
LO, HI = np.array([-0.215, -0.075, -0.165]), np.array([0.215, 0.185, 0.175])


def skinned(d, k: str, moves: np.ndarray | None = None, shut: float = 0.0) -> np.ndarray:
    v = d[k + ".v"].astype(float) + (shut * d[k + ".shape"] if shut and k + ".shape" in d else 0.0)
    if moves is None:
        return v
    p = np.einsum("njab,nb->nja", moves[d[k + ".joints"]], np.c_[v, np.ones(len(v))])[..., :3]
    return (p * d[k + ".weights"][..., None]).sum(1)


class Solid:
    def __init__(self, parts: list, fine: float = FINE, step: float = STEP) -> None:
        """`parts`: [(vertices, triangles)] of the book in any state."""
        self.fine, self.step = fine, step
        from mathutils import Vector
        from mathutils.bvhtree import BVHTree
        v = np.concatenate([p for p, _ in parts])
        t = np.concatenate([f + n for (_, f), n in zip(parts, np.cumsum([0] + [len(p) for p, _ in parts[:-1]]))])
        tree = BVHTree.FromPolygons(v.tolist(), t.tolist())
        lo, hi = v[np.unique(t)].min(0), v[np.unique(t)].max(0)
        xs, zs = np.arange(lo[0] - fine, hi[0] + fine, self.fine), np.arange(lo[2] - fine, hi[2] + fine, self.fine)
        up, down = np.full((len(xs), len(zs)), np.nan), np.full((len(xs), len(zs)), np.nan)
        for i, x in enumerate(xs):
            for j, z in enumerate(zs):
                a = tree.ray_cast(Vector((x, 1.0, z)), Vector((0, -1, 0)))[0]
                if a is not None:
                    up[i, j], down[i, j] = a.y, tree.ray_cast(Vector((x, -1.0, z)), Vector((0, 1, 0)))[0].y
        self.xs, self.zs, self.up, self.down = xs, zs, up, down
        shell = []
        full = ~np.isnan(up)
        rim = np.zeros_like(full)
        for ax in (0, 1):
            for k in (1, -1):
                rim |= full & ~np.roll(full, k, ax)
        for i, j in zip(*np.nonzero(full)):
            shell += [(xs[i], up[i, j], zs[j]), (xs[i], down[i, j], zs[j])]
            if rim[i, j]:
                shell += [(xs[i], y, zs[j]) for y in np.arange(down[i, j], up[i, j], self.fine)]
        for A in (up, down):                                                                       # steep places: fill between neighbours
            for ax in (0, 1):
                B = np.roll(A, -1, ax)
                for i, j in zip(*np.nonzero(np.abs(np.nan_to_num(B - A)) > fine * 1.5)):
                    if i + 1 < len(xs) and j + 1 < len(zs):
                        shell += [(xs[i], y, zs[j]) for y in np.arange(min(A[i, j], B[i, j]), max(A[i, j], B[i, j]), self.fine)]
        n = np.ceil((HI - LO) / step).astype(int) + 1
        g = np.stack(np.meshgrid(*[LO[k] + step * np.arange(n[k]) for k in range(3)], indexing="ij"), -1)
        d = cKDTree(np.array(shell)).query(g.reshape(-1, 3), workers=-1)[0].reshape(n)
        ix = np.clip(np.round((g[..., 0] - xs[0]) / (self.fine)).astype(int), 0, len(xs) - 1)
        iz = np.clip(np.round((g[..., 2] - zs[0]) / (self.fine)).astype(int), 0, len(zs) - 1)
        within = (g[..., 0] >= xs[0]) & (g[..., 0] <= xs[-1]) & (g[..., 2] >= zs[0]) & (g[..., 2] <= zs[-1])
        inside = within & full[ix, iz] & (g[..., 1] < np.nan_to_num(up[ix, iz], nan=-9)) & (g[..., 1] > np.nan_to_num(down[ix, iz], nan=9))
        self.grid = np.where(inside, -d, d).astype(np.float32)

    def __call__(self, p: np.ndarray) -> np.ndarray:
        q = (np.asarray(p, float) - LO) / self.step
        return map_coordinates(self.grid, q.reshape(-1, 3).T, order=1, mode="nearest").reshape(q.shape[:-1])

    def top(self, x, z) -> np.ndarray:
        return self.up[np.clip(np.round((np.asarray(x) - self.xs[0]) / (self.fine)).astype(int), 0, len(self.xs) - 1),
                       np.clip(np.round((np.asarray(z) - self.zs[0]) / (self.fine)).astype(int), 0, len(self.zs) - 1)]


    def floor(self, x, z) -> np.ndarray:
        return self.down[np.clip(np.round((np.asarray(x) - self.xs[0]) / (self.fine)).astype(int), 0, len(self.xs) - 1),
                         np.clip(np.round((np.asarray(z) - self.zs[0]) / (self.fine)).astype(int), 0, len(self.zs) - 1)]


def pose(turns: dict) -> np.ndarray:
    """4 x 4 matrices, by book.BONES, of the book with its bones turned about z by `turns` (radians)."""
    import book
    J, G = book.joints(), {}
    for b in book.BONES:
        a = turns.get(b, 0.0)
        c, s = np.cos(a), np.sin(a)
        m = np.eye(4)
        m[:2, :2] = [[c, -s], [s, c]]
        m[:3, 3] = J[b] - m[:3, :3] @ J[b]
        up = book.parent(b)
        G[b] = G[up] @ m if up else m
    return np.stack([G[b] for b in book.BONES])


def of_state(shut: float, fine: float = FINE, step: float = STEP, path: str = "/tmp/journal/book.npz") -> Solid:
    """The book `shut` (0 open, 1 closed) without its ties, in its own frame; the open and the closed one are kept in /tmp/journal."""
    import pickle
    import book
    keep = Path(f"/tmp/journal/solid_{shut:.3f}_{fine * 1e5:.0f}_{step * 1e5:.0f}.pkl")
    if keep.exists() and keep.stat().st_mtime > max(Path(path).stat().st_mtime, Path(__file__).stat().st_mtime):
        got = Solid.__new__(Solid)
        got.__dict__ = pickle.loads(keep.read_bytes())
        return got
    d = np.load(path)
    ties = [i for i, b in enumerate(book.BONES) if b.startswith("tie")]
    a = (book.SHUT - book.OPEN) * shut
    moves = pose({"board_l": -a, "board_r": a})
    parts = []
    for k in ("cover", "page_left", "page_right"):
        f = d[k + ".f"].reshape(-1, 3).astype(int)
        lead = np.take_along_axis(d[k + ".joints"], d[k + ".weights"].argmax(1)[:, None], 1)[:, 0]
        parts.append((skinned(d, k, moves, shut), f[~np.isin(lead[f], ties).any(1)]))
    got = Solid(parts, fine, step)
    keep.write_bytes(pickle.dumps(got.__dict__))
    return got
