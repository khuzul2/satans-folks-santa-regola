"""Cloth that hangs: a square net of threads pulled down by its weight, held at a few places, pushed a little by the wind. Small and plain on purpose
(position based, numpy alone); the washing on the line and whatever else hangs by its corners is worked out here."""
import numpy as np


def groups(pairs):
    """The pairs sorted into lots in which no point occurs twice, so that each lot can be drawn together at once."""
    lots, busy = [], []
    for a, b, long, stiff in pairs:
        for lot, used in zip(lots, busy):
            if a not in used and b not in used:
                lot.append((a, b, long, stiff))
                used.update((a, b))
                break
        else:
            lots.append([(a, b, long, stiff)])
            busy.append({a, b})
    return [(np.array([[q[0], q[1]] for q in lot]), np.array([q[2] for q in lot]), np.array([q[3] for q in lot])) for lot in lots]


def settle(p, pairs, pins, wind, floor=None, steps=260, rounds=14, damp=0.965, dt=1 / 60, apart=None, seed=0):
    """Lets the points `p` fall until they hang. `pairs`: (a, b, length, 0..1 how firmly), `pins`: point -> place, `wind`: acceleration, `apart`: (front, back) points, front stays
    before back along Z."""
    rng = np.random.default_rng(seed)
    lots = groups(pairs)
    p = p.copy()
    was = p.copy()
    held = np.array(list(pins))
    at = np.array([pins[k] for k in pins], float)
    weight = np.ones(len(p))
    weight[held] = 0
    pull = np.array([0, -9.81, 0]) + np.asarray(wind, float)
    phase = rng.uniform(0, 6, 3)
    for step in range(steps):
        gust = 1 + 0.6 * np.sin(step * 0.05 + phase[0] + p[:, :1] * 3) + 0.3 * np.sin(step * 0.13 + phase[1] + p[:, 1:2] * 4)
        calm = min(1.0, max(0.0, (steps - step) / (0.5 * steps)))
        speed = (p - was) * damp
        was = p.copy()
        p = p + weight[:, None] * (speed + (np.array([0, -9.81, 0]) + (pull - [0, -9.81, 0]) * (1 - calm + calm * gust)) * dt * dt)
        for _ in range(rounds):
            for ab, long, stiff in lots:
                a, b = ab[:, 0], ab[:, 1]
                d = p[b] - p[a]
                far = np.maximum(np.linalg.norm(d, axis=1), 1e-9)
                w = weight[a] + weight[b]
                move = np.where(w > 0, (far - long) / np.maximum(w, 1e-9), 0) * stiff * np.where((far < long) & (stiff < 0.5), 0.6, 1.0)
                p[a] += d / far[:, None] * (move * weight[a])[:, None]
                p[b] -= d / far[:, None] * (move * weight[b])[:, None]
            if apart is not None:
                f, b = apart
                lack = np.clip(0.006 - (p[f, 2] - p[b, 2]), 0, None)
                p[f, 2] += 0.5 * lack * weight[f]
                p[b, 2] -= 0.5 * lack * weight[b]
            p[held] = at
    return p


def net(mask, step):
    """Numbers of the points of a net where `mask` (rows, across) is set, and its threads: along, across, slanting, and longer ones against sharp bends."""
    index = np.full(mask.shape, -1)
    index[mask] = np.arange(mask.sum())
    pairs = []
    for (di, dj), long, stiff in (((1, 0), 1, 1.0), ((0, 1), 1, 1.0), ((1, 1), 2 ** 0.5, 0.35), ((1, -1), 2 ** 0.5, 0.35), ((2, 0), 2, 0.10), ((0, 2), 2, 0.10)):
        for i in range(mask.shape[0] - di):
            for j in range(max(0, -dj), mask.shape[1] - max(0, dj)):
                a, b = index[i, j], index[i + di, j + dj]
                if a >= 0 and b >= 0 and (di + abs(dj) < 3 and (abs(di) < 2 and abs(dj) < 2 or index[i + di // 2, j + dj // 2] >= 0)):
                    pairs.append((a, b, long * step, stiff))
    return index, pairs


def faces(index):
    """Triangles of the net's cells whose four corners are there."""
    a, b, c, d = index[:-1, :-1], index[1:, :-1], index[1:, 1:], index[:-1, 1:]
    whole = (a >= 0) & (b >= 0) & (c >= 0) & (d >= 0)
    odd = (np.indices(a.shape).sum(0) % 2 == 0)
    one = np.concatenate([np.stack([a, b, c], -1)[whole & odd], np.stack([a, c, d], -1)[whole & odd], np.stack([a, b, d], -1)[whole & ~odd], np.stack([b, c, d], -1)[whole & ~odd]])
    return one


def normals(p, tri):
    n = np.zeros_like(p)
    f = np.cross(p[tri[:, 1]] - p[tri[:, 0]], p[tri[:, 2]] - p[tri[:, 0]])
    for k in range(3):
        np.add.at(n, tri[:, k], f)
    return n / np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-12)
