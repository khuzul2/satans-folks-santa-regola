"""How the dressed stones of a rubble wall lie: long and short ones in turn at the corners and round the openings, wedges in the arches."""
import numpy as np
from shapely.geometry import Polygon, box
from shapely.ops import unary_union

def _parts(shape):
    if shape.is_empty:
        return []
    return [g for g in (shape.geoms if hasattr(shape, "geoms") else [shape]) if g.geom_type == "Polygon"]


def corner_courses(v0, v1, rng, low=0.2, high=0.36):
    """The heights at which a corner's stones meet."""
    at = [v0]
    while at[-1] < v1 - 1.3 * low:
        at.append(at[-1] + rng.uniform(low, high))
    at[-1] = v1
    return at


def surround(outline, spring, rng, sill=None, arch=(0.2, 0.3), jamb=(0.18, 0.4)):
    """Stones round an opening: `outline` its ring, `spring` the height where its head begins; returns polygons."""
    ring = np.asarray(outline)
    out = []
    lo = ring[:, 1].min()
    left, right = ring[:, 0].min(), ring[:, 0].max()
    head = np.array([p for p in ring if p[1] >= spring - 0.02])
    head = head[np.argsort(-np.arctan2(head[:, 1] - spring + 0.35, head[:, 0] - 0.5 * (left + right)))]
    if len(head) > 2:                                          # an arch: wedges
        d = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(head, axis=0), axis=1))])
        n = int(d[-1] / 0.2) | 1
        cuts = np.linspace(0, 1, n + 1)
        cuts[1:-1] += rng.normal(0, 0.12 / n, n - 1)
        cuts *= d[-1]
        at = lambda s: np.stack([np.interp(s, d, head[:, 0]), np.interp(s, d, head[:, 1])], -1)
        centre = np.array([0.5 * (left + right), spring - 0.12])
        for i in range(n):
            s = np.linspace(cuts[i], cuts[i + 1], 3)
            inner = at(s)
            t = rng.uniform(*arch) * (1.15 if i == n // 2 else 1.0)
            way = inner - centre
            outer = inner + way / np.linalg.norm(way, axis=1, keepdims=True) * t
            out.append(Polygon(np.concatenate([inner, outer[::-1]])).buffer(-0.006, join_style="mitre"))
    else:
        t = rng.uniform(0.2, 0.26)
        out.append(Polygon([(left - 0.2, spring), (right + 0.2, spring), (right + 0.17, spring + t), (left - 0.18, spring + t)]))
    if sill is not None:
        out.append(Polygon([(left - 0.13, lo - sill), (right + 0.13, lo - sill), (right + 0.14, lo), (left - 0.12, lo)]))
    for x, way in ((left, -1), (right, 1)):
        at = corner_courses(lo, spring, rng, 0.17, 0.32)
        longer = rng.random() < 0.5
        for a, b in zip(at[:-1], at[1:]):
            w = (jamb[1] if longer else jamb[0]) * rng.uniform(0.85, 1.2)
            longer = not longer
            out.append(Polygon([(x, a), (x + way * w, a + rng.normal(0, 0.01)), (x + way * w, b + rng.normal(0, 0.01)), (x, b)]).buffer(-0.007, join_style="mitre"))
    return out


def clean(shape, thin=0.022):
    """The largest whole piece of `shape` without its thin spikes, None where nothing worth a stone is left."""
    best = max(_parts(shape), key=lambda g: g.area, default=None)
    if best is None:
        return None
    best = max(_parts(best.buffer(-thin, join_style="mitre").buffer(thin, join_style="mitre", mitre_limit=1.6)), key=lambda g: g.area, default=None)
    return None if best is None or best.area < 0.006 else Polygon(best.exterior).simplify(0.006)


def fit(polygons, taken):
    """Each stone cut back to what the ones before it left free. `taken`: stones that lie already."""
    out, held = [], cover(taken)
    for p in polygons:
        q = clean(p.difference(held))
        if q is not None:
            out.append(q)
            held = held.union(q.buffer(0.008, join_style="mitre"))
    return out


def cover(polygons, grow=0.008):
    return unary_union([p.buffer(grow, join_style="mitre") for p in polygons]) if polygons else Polygon()


def rect(u0, v0, u1, v1):
    return box(u0, v0, u1, v1)
