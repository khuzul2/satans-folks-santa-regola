"""Light on a bent skirt. Blender gives a blend shape the normals of the T-pose mesh with the shape on it, but a skirt shape is no cloth that
ever hangs there: it is what each vertex lacks in a bent pose, turned back by that vertex's own bones. Where the weights change from one
leg to the other such normals point into the cloth, and the game draws black blotches on the front of skirts.
So here they come from the cloth in the very pose the shape was made for (bend_<shape>.npz), turned back the same way.
`python3 bent_normals.py <id> [...]` repairs the finished .glb and _light.glb; export.py calls it on its own files."""
import sys

import numpy as np

from base import WORK, Person, recipe, wearer
from poses import glb, glb_path
from slim import slim


def bent_normals(P, folder, G: dict) -> dict:
    """The change of the normals for each blend shape, by vertex of the glb."""
    turn = np.array([[1, 0, 0], [0, 0, -1], [0, 1, 0]], float)       # glTF's y up to Blender's z up
    v, n, f = G["v"] @ turn.T / P.stature, G["n"] @ turn.T, G["f"]
    W = np.zeros((len(v), len(P.names)))
    to = np.array([P.names.index(b) if b in P.names else -1 for b in G["bones"]])
    for k in range(4):
        b = to[G["j"][:, k]]
        if (G["w"][b < 0, k] > 0).any():
            raise SystemExit(f"weights on bones without a pose: {set(np.array(G['bones'])[G['j'][b < 0, k]])}")
        np.add.at(W, (np.arange(len(v)), b), G["w"][:, k])
    # a seam of the texture parts vertices that are one in the cloth: same place, same normal
    same = np.unique(np.c_[(v * 1e5).round(), (n * 50).round()], axis=0, return_inverse=True)[1].ravel()
    out = {}
    for name, d in G["shapes"].items():
        M = np.einsum("vb,bij->vij", W, np.load(folder / f"bend_{name}.npz")["mats"])
        x = v + d @ turn.T / P.stature
        y = np.einsum("vij,vj->vi", M, np.c_[x, np.ones(len(x))])[:, :3]
        p = y[f]
        face = np.cross(p[:, 1] - p[:, 0], p[:, 2] - p[:, 0])            # as long as twice the area
        N = np.zeros((same.max() + 1, 3))
        for k in range(3):
            np.add.at(N, same[f[:, k]], face)
        N = np.einsum("vij,vj->vi", np.linalg.inv(M[:, :3, :3]), N[same])
        long = np.linalg.norm(N, axis=1)[:, None]
        moved = np.linalg.norm(d, axis=1) > 1e-4
        near = np.zeros(same.max() + 1, bool)
        near[same[f[moved[f].any(1)].ravel()]] = True                    # a triangle that moves turns all its corners
        ok = near[same][:, None] & (long > 1e-12)
        out[name] = np.where(ok, N / np.maximum(long, 1e-12) - n, 0) @ turn
    return out


def repair(pid: str, light: bool) -> None:
    path, R = glb_path(pid, light), recipe(pid)
    G = glb(path)
    if G["shapes"]:
        print(path.name, *slim(path, bent_normals(Person(R), WORK / wearer(R), G)))


if __name__ == "__main__":
    for pid in sys.argv[1:]:
        repair(pid, False)
        repair(pid, True)
