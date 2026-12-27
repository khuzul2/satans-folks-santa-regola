"""How bare wood grows (P3-155): branches reach for free room, thicken by what they carry, and wander. numpy only, deterministic.

`grow` is space colonisation (Runions 2007): every point of free room pulls the nearest twig end towards it until something has grown there.
Used for whole trees by tools/forge/build_bare_trees.py and for the twig pictures by tools/forge/bare_source.py.
"""
from __future__ import annotations

import numpy as np


def unit(v: np.ndarray) -> np.ndarray:
    return v / (np.linalg.norm(v, axis=-1, keepdims=True) + 1e-12)


class Noise:
    """Smooth vector noise in space: a few sine waves in random directions."""

    def __init__(self, rng: np.random.Generator, waves: int = 14) -> None:
        self.way = unit(rng.normal(size=(waves, 3))) * rng.uniform(0.6, 1.7, (waves, 1))
        self.push = unit(rng.normal(size=(waves, 3)))
        self.phase = rng.uniform(0, 2 * np.pi, waves)

    def __call__(self, p: np.ndarray, size: float) -> np.ndarray:
        return np.sin(p @ self.way.T * (2 * np.pi / size) + self.phase) @ self.push / np.sqrt(len(self.phase) / 2)


def grow(stem: np.ndarray, room: np.ndarray, step: float, reach: float, full: float, rng: np.random.Generator, wander: float = 0.25,
         pull: np.ndarray | None = None, most: int = 6000) -> tuple[np.ndarray, np.ndarray]:
    """Nodes and the parent of each. `stem` is there from the start; `room` are the points to reach; within `full` one is reached.
    `pull` is added to every step (up, or away from the wind)."""
    pos = [p for p in stem]
    parent = [-1] + list(range(len(stem) - 1))
    d = np.linalg.norm(room[:, None] - stem[None], axis=2)
    near, far = d.argmin(1), d.min(1)
    alive = far > full
    way = unit(np.diff(stem, axis=0, prepend=stem[:1] - np.array([[0, step, 0]])))
    head = [w for w in way]
    pull = np.zeros(3) if pull is None else pull
    while len(pos) < most:
        on = alive & (far < reach)
        if not on.any():
            break
        ends, inv = np.unique(near[on], return_inverse=True)
        want = np.zeros((len(ends), 3))
        np.add.at(want, inv, unit(room[on] - np.array(pos)[near[on]]))
        new = unit(unit(want) + 0.35 * np.array(head)[ends] + pull + rng.normal(size=want.shape) * wander)
        at = np.array(pos)[ends] + new * step
        first = len(pos)
        pos.extend(at)
        head.extend(new)
        parent.extend(int(e) for e in ends)
        d = np.linalg.norm(room[:, None] - at[None], axis=2)
        i, m = d.argmin(1), d.min(1)
        closer = m < far
        near[closer], far[closer] = first + i[closer], m[closer]
        stuck = ~closer & on                                    # two pulls that cancel each other would add nodes for ever
        alive &= (far > full) & ~(stuck & (rng.random(len(room)) < 0.3))
    return np.array(pos), np.array(parent)


def radii(parent: np.ndarray, tip: float, power: float) -> np.ndarray:
    """Every branch is as thick as its twigs together (r ** power adds up)."""
    r = np.zeros(len(parent))
    kids = np.bincount(parent[1:], minlength=len(parent))
    r[kids == 0] = tip ** power
    for i in range(len(parent) - 1, 0, -1):
        r[parent[i]] += r[i]
    return r ** (1 / power)


def chains(parent: np.ndarray, r: np.ndarray) -> list[list[int]]:
    """The wood as unbroken branches, thickest child first; each starts at the node it leaves."""
    kids: list[list[int]] = [[] for _ in parent]
    for i in range(1, len(parent)):
        kids[parent[i]].append(i)
    out, todo = [], [[0]]
    while todo:
        run = todo.pop()
        while kids[run[-1]]:
            order = sorted(kids[run[-1]], key=lambda k: (-r[k], k))
            todo.extend([run[-1], k] for k in order[1:])
            run.append(order[0])
        out.append(run)
    return out


def thin_out(line: np.ndarray, slack: float) -> np.ndarray:
    """Indices of the points a line needs so that nothing is farther off than `slack` (Douglas-Peucker)."""
    keep = {0, len(line) - 1}
    todo = [(0, len(line) - 1)]
    while todo:
        a, b = todo.pop()
        if b - a < 2:
            continue
        ab = line[b] - line[a]
        t = np.clip(((line[a + 1:b] - line[a]) @ ab) / (ab @ ab + 1e-12), 0, 1)
        off = np.linalg.norm(line[a + 1:b] - line[a] - t[:, None] * ab, axis=1)
        k = int(off.argmax())
        if off[k] > slack:
            keep.add(a + 1 + k)
            todo += [(a, a + 1 + k), (a + 1 + k, b)]
    return np.array(sorted(keep))
