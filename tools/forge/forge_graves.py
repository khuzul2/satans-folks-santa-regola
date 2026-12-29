"""The earth of the graves that are dug while one looks: a man's grave and the common one. Also where the dead of the common grave come to rest.

    python tools/gd.py forge tools/forge/forge_graves.py content_src/models/burial/graves.json
    (or, with bpy from pip: python3 tools/forge/forge_graves.py -- content_src/models/burial/graves.json [ids...])

Writes assets/forged/props/burial/<id>.glb and <id>.json. A grave has four meshes, which scenes/props/burial/grave_pit.gd and common_grave.gd move:
Walls  the cut earth at its full depth, with stones and torn roots; whatever is not dug yet hides below the floor
Floor  from wall to wall and a little into them, level 0; it is moved down as they dig and up as they fill. Shapes: `slope` (earth comes in from
       the heap's side) and, for a man's grave, `mound` (what stays)
Rim    crumbled and thrown earth round the edge, over the cut in the ground
Heap   the spoil, level with the ground when nothing is dug. Shapes `s0`.. : it at the shares `heap_steps` of its earth
Space: Godot's, metres, the ground at y 0. A man's grave runs along z, its head at -z, the heap on +x; the common grave runs along x, its heap on -z.
Tone (vertex colour): what the sky reaches of each point of the walls, and the strata.
"""
from __future__ import annotations

import sys
from pathlib import Path

import numpy as np

import bpy

sys.path.insert(0, str(Path(__file__).resolve().parent))
import forge_common as fc  # noqa: E402
from burial_mesh import Parts, export, fbm, grid_faces, noise, unit  # noqa: E402

OUT = fc.ROOT / "assets/forged/props/burial"
EARTH, STONE = "burial_earth", "burial_stone"
_G = (1 + 5 ** .5) / 2
ICO = np.array([[-1, _G, 0], [1, _G, 0], [-1, -_G, 0], [1, -_G, 0], [0, -1, _G], [0, 1, _G], [0, -1, -_G], [0, 1, -_G], [_G, 0, -1], [_G, 0, 1], [-_G, 0, -1], [-_G, 0, 1]]) / np.hypot(1, _G)
ICO_F = [(0, 11, 5), (0, 5, 1), (0, 1, 7), (0, 7, 10), (0, 10, 11), (1, 5, 9), (5, 11, 4), (11, 10, 2), (10, 7, 6), (7, 1, 8), (3, 9, 4), (3, 4, 2), (3, 2, 6), (3, 6, 8), (3, 8, 9), (4, 9, 5), (2, 4, 11), (6, 2, 10), (8, 6, 7), (9, 8, 1)]


class Outline:
    """The edge of the pit: a rectangle with round corners. Its points and the way out of the pit at each, by metres along it."""

    def __init__(self, half, corner: float) -> None:
        hx, hz = half
        p = []
        for cx, cz, a0 in ((hx - corner, hz - corner, 0), (-(hx - corner), hz - corner, 90), (-(hx - corner), -(hz - corner), 180), (hx - corner, -(hz - corner), 270)):
            for a in np.radians(np.linspace(a0, a0 + 90, 9)):
                p.append((cx + corner * np.cos(a), cz + corner * np.sin(a), np.cos(a), np.sin(a)))
        self.p = np.array(p + p[:1])
        self.far = np.r_[0, np.cumsum(np.linalg.norm(np.diff(self.p[:, :2], axis=0), axis=1))]
        self.long = self.far[-1]

    def at(self, s) -> tuple[np.ndarray, np.ndarray]:
        s = np.asarray(s) % self.long
        q = np.stack([np.interp(s, self.far, self.p[:, k]) for k in range(4)], -1)
        return q[..., :2], q[..., 2:] / np.linalg.norm(q[..., 2:], axis=-1, keepdims=True)


def sky(p: np.ndarray, n: np.ndarray, half, rays: int = 160) -> np.ndarray:
    """What the opening leaves of the sky for points down in the pit, as a share of what the same face has in the open."""
    k = np.arange(rays) + .5
    up, a = np.sqrt(1 - k / rays), np.pi * (1 + 5 ** .5) * k
    d = np.stack([np.sqrt(1 - up * up) * np.cos(a), up, np.sqrt(1 - up * up) * np.sin(a)], 1)          # more of them near the zenith
    weigh = np.maximum(n @ d.T, 0)
    t = np.maximum(-p[:, 1:2], 0) / d[None, :, 1]
    out = (np.abs(p[:, 0:1] + t * d[None, :, 0]) < half[0]) & (np.abs(p[:, 2:3] + t * d[None, :, 2]) < half[1])
    return (weigh * out).sum(1) / np.maximum(weigh.sum(1), 1e-6)


def lump(rng, size: float, flat: float = .75) -> np.ndarray:
    v = ICO * rng.uniform(.76, 1.12, (12, 1)) * size * np.array([rng.uniform(.8, 1.3), flat, rng.uniform(.8, 1.2)])
    a, b = rng.uniform(0, 2 * np.pi), rng.uniform(-.5, .5)
    ry = np.array([[np.cos(a), 0, np.sin(a)], [0, 1, 0], [-np.sin(a), 0, np.cos(a)]])
    rx = np.array([[1, 0, 0], [0, np.cos(b), -np.sin(b)], [0, np.sin(b), np.cos(b)]])
    return v @ (ry @ rx).T


def grain(rng, small: float, big: float) -> float:
    """How large a clod is: many crumbs, few lumps."""
    return small * (big / small) ** (rng.random() ** 1.7)


def clod(rng, size: float, flat: float = .8) -> tuple[np.ndarray, list]:
    """A broken lump of earth, near enough to be looked at: `lump` cut once finer."""
    v, f, mid = [q for q in ICO], [], {}
    def between(a: int, b: int) -> int:
        k = (min(a, b), max(a, b))
        if k not in mid:
            mid[k] = len(v)
            v.append(unit(v[a] + v[b]))
        return mid[k]
    for a, b, c in ICO_F:
        x, y, z = between(a, b), between(b, c), between(c, a)
        f += [(a, x, z), (x, b, y), (z, y, c), (x, y, z)]
    q = np.array(v)
    k = rng.uniform(0, 50, 3)
    q = q * (1 + .22 * noise(q * 1.3 + k, 3) + .16 * noise(q * 3.1 + k, 4))[:, None]
    return q * size * np.array([rng.uniform(.85, 1.25), flat, rng.uniform(.85, 1.2)]), f


def normals(v: np.ndarray, faces) -> np.ndarray:
    f = np.array(faces)
    q = np.cross(v[f[:, 2]] - v[f[:, 0]], v[f[:, 3]] - v[f[:, 1]])
    n = np.zeros_like(v)
    for k in range(4):
        np.add.at(n, f[:, k], q)
    return n / np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9)


def spots(rng, n: int, lo, hi, apart: float) -> np.ndarray:
    """Places that keep a distance from each other."""
    out = []
    for _ in range(n * 40):
        q = rng.uniform(lo, hi)
        if all(np.linalg.norm(q - o) > apart for o in out):
            out.append(q)
            if len(out) == n:
                break
    return np.array(out)


# -------------------------------------------------------------------------------------------------------------- the walls
def walls(p: dict, rng) -> Parts:
    o, half, deep = Outline(p["half"], .10), np.array(p["half"]), p["deep"] + .14
    cols, rows = int(o.long / p["wall_step"]), int(deep / p["wall_step"]) + 2
    s = np.arange(cols) * o.long / cols
    y = -np.linspace(0, 1, rows) ** 1.06 * deep + .015
    S, Y = np.meshgrid(s, y)
    at, out = o.at(S)
    seed = p["seed"]
    lift = np.floor(-Y / .27 + .35 * noise(np.stack([S / .5, 0 * S], -1), seed + 5))                   # as deep as a spade goes at once
    cell = S / .19 + 7.31 * lift + .25 * noise(np.stack([S / .3, lift], -1), seed + 6)
    side = np.floor(cell)
    h = lambda k: (np.sin(side * 12.9898 + lift * 78.233 + k) * 43758.5453) % 1
    facet = (h(1) - .5) * .030 + (cell - side - .5) * (h(2) - .5) * .055 + ((-Y / .27) % 1 - .5) * .020      # flat cuts, each at its own slant
    ring = np.stack([at[..., 0], Y, at[..., 1]], -1)
    rough = fbm(ring / .16, seed, 3) * .016 + fbm(ring / .55, seed + 9, 2) * .018
    crumble = np.clip(-Y / .5, .0, 1) * .4 + .6
    off = -.045 * np.clip(-Y / deep, 0, 1) + .055 * np.exp(np.minimum(Y, 0) / .05) + (facet + rough) * crumble
    v = np.stack([at[..., 0] + out[..., 0] * off, Y + .012 * noise(ring / .1, seed + 3), at[..., 1] + out[..., 1] * off], -1)
    faces = [f[::-1] for f in grid_faces(rows, cols, True)]
    V = v.reshape(-1, 3)
    n = normals(V, faces)
    if (n * np.stack([out[..., 0], 0 * Y, out[..., 1]], -1).reshape(-1, 3)).sum() > 0:
        faces, n = [f[::-1] for f in faces], -n
    open_ = sky(np.c_[V[:, 0], np.minimum(V[:, 1], -.005), V[:, 2]] - np.c_[out.reshape(-1, 2)[:, 0], 0 * V[:, 0], out.reshape(-1, 2)[:, 1]] * .03, n, half)
    d = -Y.ravel()
    strata = np.interp(d + .05 * noise(ring.reshape(-1, 3)[:, [0, 2]] / .4, seed + 1), [0, .16, .24, .55, .8, 1.1, 1.6], [.62, .66, .95, 1.12, .96, 1.15, 1.0])
    tone = .5 * strata * (.20 + .80 * open_) * (1 + .16 * fbm(ring.reshape(-1, 3) / .07, seed + 2, 2)) * (1 + 6 * np.clip(-off.ravel() * 0 + rough.ravel(), -.02, .02))
    m = Parts()
    m.add(V, tone, faces, None, EARTH)
    held = lambda d_, s_: (lambda a, b: (np.array([a[0], -d_, a[1]]), np.array([b[0], 0, b[1]])))(*o.at(s_))
    vis = lambda q, nn: float(sky(q[None], nn[None], half)[0])
    for d_, s_ in spots(rng, p["stones"], (.22, 0), (p["deep"] - .05, o.long), .16):                       # stones the spade went round
        q, w = held(d_, s_)
        size = rng.uniform(.03, .085)
        inward = -.045 * d_ / deep
        c = q + w * (inward + size * rng.uniform(-.05, .35))
        g = lump(rng, size, rng.uniform(.6, .9)) + c
        m.add(g, .5 * rng.uniform(.6, 1.0) * (.22 + .78 * vis(q - w * .05, -w)), ICO_F, None, STONE)
    for _ in range(p["roots"]):                                 # torn and cut roots hang out of the upper earth
        d_, s_ = .05 + rng.beta(1.3, 3) * .6, rng.uniform(0, o.long)
        q, w = held(d_, s_)
        r = rng.uniform(.0022, .0065)
        long = rng.uniform(.06, .24) * (.6 + r / .006)
        slip = rng.uniform(-1, 1)
        t = np.linspace(0, 1, 6)[:, None]
        side_ = np.array([-w[2], 0, w[0]])
        path = q + w * .03 - w * (t * long * .55) + side_ * slip * long * .5 * t + np.array([0, -1, 0]) * long * .7 * t ** 1.8 + rng.normal(0, .006, (6, 3)) * t
        m.tube(path, r, 3, .5 * rng.uniform(.9, 1.5) * (.25 + .75 * vis(q - w * .05, -w)), EARTH, False)
    return m


# ------------------------------------------------------------------------------------------------------- floor, rim, heap
def sheet(lo, hi, step: float):
    nx, nz = int(round((hi[0] - lo[0]) / step)) + 1, int(round((hi[1] - lo[1]) / step)) + 1
    Z, X = np.meshgrid(np.linspace(lo[1], hi[1], nz), np.linspace(lo[0], hi[0], nx), indexing="ij")
    f = [q[::-1] for q in grid_faces(nz, nx)]
    return X, Z, f


def lumpy(X, Z, seed: int, big: float, small: float) -> np.ndarray:
    """Turned earth: crumbs lie on crumbs, the hollows between them are sharp."""
    q = np.stack([X, Z], -1)
    return big * (np.abs(noise(q / .17, seed)) * 1.6 - .55 + np.abs(noise(q / .10 + 5.2, seed + 1)) * .9 - .3) + small * noise(q / .055, seed + 2) + big * .7 * noise(q / .45, seed + 3)


def crumbs(m: Parts, rng, at: np.ndarray, heights: list, names: list, sizes, flat: float = .75, stones: float = .06) -> None:
    """Clods that lie on a surface and go with it. `heights(q)`: its height in the basis and then in each shape."""
    for q in at:
        size = grain(rng, *sizes)
        g = lump(rng, size, flat)
        y = [h(q) + size * .28 for h in heights]
        spot = lambda level: g + np.array([q[0], level, q[1]])
        stone = rng.random() < stones
        m.add(spot(y[0]), .5 * rng.uniform(.72, 1.25), ICO_F, None, STONE if stone else EARTH, {k: spot(v) for k, v in zip(names, y[1:])}, broken=size > .028)


def over(X, Z, h):
    """Height of a sheet's surface at any place on it."""
    from scipy.interpolate import RegularGridInterpolator
    f = RegularGridInterpolator((Z[:, 0], X[0]), h, bounds_error=False, fill_value=None)
    return lambda q: float(f([[q[1], q[0]]])[0])


def floor(p: dict, rng) -> Parts:
    half, step, seed = np.array(p["half"]), p["floor_step"], p["seed"] + 100
    e = p["floor_over"]
    X, Z, f = sheet(-half - e, half + e, step)
    edge = np.minimum(half[0] - np.abs(X), half[1] - np.abs(Z))                         # to the nearest wall
    bare = lumpy(X, Z, seed, .017, .007) + .055 * np.exp(-np.maximum(edge, 0) / .06)
    names, shapes = ["slope"], []
    toward = X / half[0] if p["heap_side"] == "x" else -Z / half[1]                     # 1 at the heap's side
    lean = np.where(toward > 0, .30 * np.clip(toward, 0, 1.1) ** 1.3, .13 * toward)
    along = Z / half[1] if p["heap_side"] == "x" else X / half[0]
    fresh = lumpy(X, Z, seed + 20, .034, .010)
    shapes.append(lean * (1 + .35 * noise(np.stack([along * 2.3, 0 * X], -1), seed + 7)) + fresh)
    if p.get("mound"):                                          # as grave_mound_a of forge_mood.py: 0.95 x 2.15 x 0.24
        names.append("mound")
        u, w = np.abs(X) / (half[0] + .065), np.abs(Z) / (half[1] + .075)
        d = np.maximum(0, 1 - (u ** 2.4 + w ** 3.0))
        shapes.append(np.where(d > 0, (p["mound"] + .05) * d ** .6 + (fresh + .01) * np.minimum(d * 3, 1), 0) - .05 - .10 * np.clip(np.maximum(u, w) - 1, 0, 1) / .1)
    dark = np.clip(.72 + .28 * np.clip(edge / .16, 0, 1), 0, 1)
    tone = .5 * dark * (1 + .16 * fbm(np.stack([X, Z], -1) / .08, seed + 4, 2)) * (1 + np.clip(bare / .05, -.3, .3))
    m = Parts()
    grid = lambda h: np.stack([X, h, Z], -1).reshape(-1, 3)
    m.add(grid(bare), tone.ravel(), f, None, EARTH, {k: grid(h) for k, h in zip(names, shapes)})
    crumbs(m, rng, spots(rng, p["floor_clods"], -half + .05, half - .05, .10), [over(X, Z, h) for h in [bare] + shapes], names, (.012, .05))
    return m


def rim(p: dict, rng) -> Parts:
    o, seed = Outline(p["half"], .10), p["seed"] + 200
    cols = int(o.long / p["rim_step"])
    s = np.arange(cols) * o.long / cols
    prof = np.array([[-.030, -.10], [-.022, -.035], [.000, .030], [.035, .085], [.085, .118], [.150, .120], [.215, .085], [.285, .040], [.350, -.010], [.430, -.080], [.480, -.17]])
    S, K = np.meshgrid(s, np.arange(len(prof)))
    at, out = o.at(S)
    t = S / o.long * 2 * np.pi                                  # noise along the edge closes on itself
    loop = lambda size, k: noise(np.stack([np.cos(t), np.sin(t)], -1) * o.long / (2 * np.pi * size) + 31.7 * k, seed + k)
    wide = np.clip(.95 + .55 * loop(.7, 0) + .25 * loop(.24, 1), .35, 1.6)              # thrown out unevenly
    high = np.clip(.80 + .75 * loop(.55, 2) + .40 * loop(.17, 3), .42, 1.75)
    d, y = prof[K, 0], prof[K, 1]
    d = np.where(d > .05, d * wide, d + .012 * noise(np.stack([S / .11, K * .7], -1), seed + 3))
    y = np.where(y > 0, y * high, y)
    P = at + out * d[..., None]
    y = y + np.where((K > 1) & (K < 9), lumpy(P[..., 0], P[..., 1], seed + 5, .024, .010), 0)
    v = np.stack([P[..., 0], y, P[..., 1]], -1).reshape(-1, 3)
    faces = grid_faces(len(prof), cols, True)
    if normals(v, faces)[cols * 5, 1] < 0:
        faces = [q[::-1] for q in faces]
    tone = .5 * (.92 + .10 * np.clip(y / .1, -1, 1)) * (1 + .18 * fbm(P / .09, seed + 4, 2))
    m = Parts()
    m.add(v, tone.ravel(), faces, None, EARTH)
    for _ in range(p["rim_clods"]):
        k, a = rng.uniform(.02, .40), rng.uniform(0, o.long)
        q, w = o.at(a)
        c = int(a / o.long * cols) % cols
        q = q + w * k
        level = float(np.interp(k, d[:, c], y[:, c]))
        size = grain(rng, .014, .075)
        g = lump(rng, size) + [q[0], max(level, 0) + size * .2, q[1]]
        m.add(g, .5 * rng.uniform(.75, 1.2), ICO_F, None, STONE if rng.random() < .08 else EARTH, broken=size > .028)
    return m


def heap(p: dict, rng) -> tuple[Parts, dict]:
    """Its earth lies as steep as earth does, whatever there is of it: a ridge along the pit that grows in all three directions."""
    q, seed, step = p["heap"], p["seed"] + 300, p["heap_step"]
    lo, hi = np.array(q["rect"][:2]), np.array(q["rect"][:2]) + np.array(q["rect"][2:])
    X, Z, f = sheet(lo, hi, step)
    ax = 0 if p["heap_side"] == "x" else 1                      # across the ridge
    A, B = (X, Z) if ax == 0 else (Z, X)
    ca, cb = np.array(q["middle"])[[ax, 1 - ax]]
    near = q["near"]                                            # the pit's side of it: there it stays, and it grows away from the pit
    names, shapes, sizes = [], [], []
    flat = np.full(X.shape, -.16)
    skin = lumpy(X, Z, seed, .034, .014) + .055 * noise(np.stack([X, Z], -1) / .33, seed + 11) + .06 * noise(np.stack([X, Z], -1) / .62, seed + 12)
    bend = .16 * noise(np.stack([B / .9, 0 * B], -1), seed + 8)
    for i, share in enumerate(p["heap_steps"]):
        k = share ** (1 / 3)
        w, high, ridge = q["half_wide"] * k, q["high"] * k, q["ridge"] * (.45 + .55 * k)
        mid = near + np.sign(ca - near) * w
        da, db = np.abs(A - mid - bend * k) / w, np.maximum(np.abs(B - cb) - ridge, 0) / w
        d = np.sqrt(da ** 2 + db ** 2)
        top = 1 + .16 * noise(np.stack([B / .7, 0 * B + i * .35], -1), seed + 9)        # its crest goes up and down
        soft = lambda q: np.sqrt(q * q + .07) - .07 ** .5       # its back is round
        h = high * top * (1 - soft(d) / soft(1.0))
        h = h + skin * np.clip((1.1 - d) * 4, 0, 1) * min(1, .5 + k * .5)
        shapes.append(np.maximum(h, -.16))
        names.append("s%d" % i)
        sizes.append(round(float(np.maximum(shapes[-1], 0).sum() * (X[0, 1] - X[0, 0]) * (Z[1, 0] - Z[0, 0])), 3))
    tone = .5 * (1 + .20 * fbm(np.stack([X, Z], -1) / .10, seed + 4, 2)) * (1 + np.clip(skin / .05, -.35, .22))
    m = Parts()
    grid = lambda h: np.stack([X, h, Z], -1).reshape(-1, 3)
    m.add(grid(flat), tone.ravel(), f, None, EARTH, {k: grid(h) for k, h in zip(names, shapes)})
    fns = [over(X, Z, h) for h in [flat] + shapes]
    where = spots(rng, p["heap_clods"], lo + .10, hi - .10, .07)
    where = np.array([w for w in where if fns[-1](w) > -.02])
    crumbs(m, rng, where, fns, names, (.016, .10), .8, .08)
    for w in spots(rng, 60, lo + .22, hi - .22, .30):           # turf, cut first and thrown farthest: it lies at the foot of the far side
        a, b = w[ax], w[1 - ax]
        if (a - near) * np.sign(ca - near) < q["half_wide"] * 1.55 or fns[-1](w) < .02 or abs(b - cb) > q["ridge"] + .25:
            continue
        slab(m, rng, w, fns, names)
    return m, {"earth_m3": dict(zip(names, sizes)), "high": round(float(shapes[-1].max()), 3)}


def slab(m: Parts, rng, q, heights, names) -> None:
    """A sod: a spade's breadth of turf, a hand thick, upside down or not."""
    n = 4
    u = np.linspace(-1, 1, n)
    a, b = np.meshgrid(u, u, indexing="ij")
    wide, thick = rng.uniform(.12, .17, 2), rng.uniform(.035, .05)
    bow = .02 * rng.uniform(-1, 1)
    edge = 1 - .10 * rng.random((n, n)) * (np.maximum(np.abs(a), np.abs(b)) > .9)
    top = np.stack([a * wide[0] * edge, thick + bow * (a * a + b * b) + rng.normal(0, .006, (n, n)), b * wide[1] * edge], -1).reshape(-1, 3)
    low = np.stack([a * wide[0] * .9 * edge, -thick + bow * (a * a + b * b) + rng.normal(0, .006, (n, n)), b * wide[1] * .9 * edge], -1).reshape(-1, 3)
    f = [t[::-1] for t in grid_faces(n, n)]
    faces = [t[::-1] for t in f] + [tuple(n * n + i for i in t) for t in f]
    ring = [i for i in range(n)] + [i * n + n - 1 for i in range(1, n)] + [(n - 1) * n + i for i in range(n - 2, -1, -1)] + [i * n for i in range(n - 2, 0, -1)]
    faces += [(ring[i], ring[(i + 1) % len(ring)], n * n + ring[(i + 1) % len(ring)], n * n + ring[i]) for i in range(len(ring))]
    v = np.r_[top, low]
    c = v[list(faces[0])].mean(0)
    p0 = v[list(faces[0])]
    if np.cross(p0[1] - p0[0], p0[2] - p0[0])[1] < 0:
        faces = [t[::-1] for t in faces]
    yaw, tilt, roll = rng.uniform(0, np.pi), rng.uniform(.1, .6), rng.uniform(-.3, .3)
    ry = np.array([[np.cos(yaw), 0, np.sin(yaw)], [0, 1, 0], [-np.sin(yaw), 0, np.cos(yaw)]])
    rx = np.array([[1, 0, 0], [0, np.cos(tilt), -np.sin(tilt)], [0, np.sin(tilt), np.cos(tilt)]])
    rz = np.array([[np.cos(roll), -np.sin(roll), 0], [np.sin(roll), np.cos(roll), 0], [0, 0, 1]])
    v = v @ (ry @ rx @ rz).T
    spot = lambda level: v + np.array([q[0], level + thick * .6, q[1]])
    y = [h(q) for h in heights]
    tone = np.r_[np.full(n * n, .30), np.full(n * n, .42)] * rng.uniform(.85, 1.15)
    m.add(spot(y[0]), tone, faces, None, EARTH, {k: spot(t) for k, t in zip(names, y[1:])})


# ---------------------------------------------------------------------------------------- how the dead of the common grave lie
def body_form(path: Path) -> dict:
    """A wrapped body as slices along z: half its width, its underside and its top, the seam up."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(path))
    v = np.concatenate([np.array([(o.matrix_world @ q.co)[:] for q in o.data.vertices]) for o in bpy.data.objects if o.type == "MESH"])
    v = np.stack([v[:, 0], v[:, 2], -v[:, 1]], 1)
    z = np.linspace(v[:, 2].min() + .05, v[:, 2].max() - .05, 13)
    near = [v[np.abs(v[:, 2] - q) < .06] for q in z]
    return {"z": z, "half": np.array([np.abs(q[:, 0]).max() for q in near]), "low": np.array([q[:, 1].min() for q in near]), "top": np.array([q[:, 1].max() for q in near])}


def turned(yaw: float, pitch: float, roll: float) -> np.ndarray:
    cy, sy, cp, sp, cr, sr = np.cos(yaw), np.sin(yaw), np.cos(pitch), np.sin(pitch), np.cos(roll), np.sin(roll)
    return np.array([[cy, 0, sy], [0, 1, 0], [-sy, 0, cy]]) @ np.array([[1, 0, 0], [0, cp, -sp], [0, sp, cp]]) @ np.array([[cr, -sr, 0], [sr, cr, 0], [0, 0, 1]])


def height_of(form: dict, R: np.ndarray, o: np.ndarray, X: np.ndarray, Z: np.ndarray) -> np.ndarray:
    """The top of a lying body over the places X, Z; -9 beside it."""
    a, b = R[:, 2], R[:, 0]
    d = np.stack([X - o[0], Z - o[2]], -1)
    det = a[0] * b[2] - a[2] * b[0]
    along = (d[..., 0] * b[2] - d[..., 1] * b[0]) / det
    side = (d[..., 1] * a[0] - d[..., 0] * a[2]) / det
    half, top = np.interp(along, form["z"], form["half"]), np.interp(along, form["z"], form["top"])
    inside = (np.abs(side) < half) & (along > form["z"][0] - .05) & (along < form["z"][-1] + .05)
    round_ = np.sqrt(np.maximum(1 - (side / half) ** 2, 0))
    return np.where(inside, o[1] + a[1] * along + b[1] * side + top * round_, -9.0)


def lying(p: dict, out: Path) -> dict:
    """Where the dead come to rest, one after the other, thrown from the +z edge: each slides and turns, no farther than a thrown body does, to
    where its middle lies lowest on the floor and on those before it.
    Once a dozen more have been thrown on one he lies under lime and earth; how high that stands is `levels`, one for each number of covered dead."""
    form = body_form(OUT / "wrapped_dead_a.glb")
    rng = np.random.default_rng(p["seed"] + 7)
    hx, hz, deep, k = *p["half"], p["deep"], p["lying"]
    step = .06
    Z, X = np.meshgrid(np.arange(-hz - .1, hz + .11, step), np.arange(-hx - .1, hx + .11, step), indexing="ij")
    uneven = .015 * noise(np.stack([X, Z], -1) / .3, 77)
    pts = np.array([(s * h * .95, lo * (.35 + .65 * np.sqrt(max(1 - s * s * .9, 0))), z) for z, h, lo in zip(form["z"], form["half"], form["low"]) for s in (-1, -.5, 0, .5, 1)])
    done, rows, tops_, levels = [], [], [], []

    def level(n: int) -> float:
        """Lime and earth between the first n: up to `buried` of the ground they take."""
        if n == 0:
            return -deep
        pile = np.maximum.reduce([-deep + uneven] + tops_[:n])
        return max(levels[-1] if levels else -deep, float(np.quantile(pile[(np.abs(X) < hx) & (np.abs(Z) < hz)], k["buried"])) - .03)

    far = np.array([.55, .45, .45, .40, .55])
    for i in range(k["most"]):
        under = max(0, i - k["single"])                         # so many are covered already
        levels.append(level(under))
        H = np.maximum(-deep + uneven, levels[-1] + uneven)
        for R, o in done:
            H = np.maximum(H, height_of(form, R, o, X, Z))
        found = []
        for a in range(k["aims"] if i > 2 else 1):              # the two swing it to where there is room
            slot = i * 2 + i // 3 + a
            aim = np.array([[-1.22, .02, 1.24][slot % 3] + rng.normal(0, .16), [.30, -.34, -.02][(i // 2 + i + a // 3) % 3] + rng.normal(0, .14)])
            x = np.array([*aim, (np.pi / 2 if rng.random() < .55 else -np.pi / 2) + rng.normal(0, .30), 0.0, rng.normal(0, .25)])

            def cost(q) -> tuple[float, float]:
                R = turned(q[2], q[3], q[4])
                w = pts @ R.T
                xx, zz = w[:, 0] + q[0], w[:, 2] + q[1]
                out_ = np.maximum(np.abs(xx) - hx + .05, 0).max() + np.maximum(np.abs(zz) - hz + .05, 0).max()
                r = np.clip(((zz + hz + .1) / step).round().astype(int), 0, X.shape[0] - 1)
                c = np.clip(((xx + hx + .1) / step).round().astype(int), 0, X.shape[1] - 1)
                y = np.sort(H[r, c] - w[:, 1])[-k["soft"]]      # flesh and earth give way a little
                return y + 4 * out_ + .02 * np.sum(((q - x) / far) ** 2), y

            best, y = cost(x)
            at, size = x.copy(), 1.0
            for _ in range(400):
                q = at + rng.normal(0, 1, 5) * far * .35 * size
                if (np.abs(q - x) > far * 1.6).any():
                    continue
                c, h = cost(q)
                if c < best:
                    best, y, at = c, h, q
                size = max(.05, size * .99)
            found.append((best + rng.uniform(0, .05), y, at))
        _, y, at = min(found, key=lambda q: q[0])
        R = turned(at[2], at[3], at[4])
        o = np.array([at[0], y, at[1]])
        done.append((R, o))
        tops_.append(height_of(form, R, o, X, Z))
        t = np.sqrt(max(1 + np.trace(R), 1e-9)) / 2
        quat = [(R[2, 1] - R[1, 2]) / (4 * t), (R[0, 2] - R[2, 0]) / (4 * t), (R[1, 0] - R[0, 1]) / (4 * t), t]
        rows.append([*o, *quat])
    levels = levels[k["single"]:] + [level(n) for n in range(k["most"] - k["single"], k["most"] + 1)]
    tops = [float((o + form_top(form, R)).max()) for R, o in done]
    ints = lambda v: ", ".join("%.4f" % q for q in np.ravel(v))
    text = ('[gd_resource type="Resource" script_class="LyingDead" load_steps=2 format=3]\n\n[ext_resource type="Script" path="res://scenes/props/burial/lying_dead.gd" id="1"]\n\n[resource]\n'
            'script = ExtResource("1")\nat = PackedFloat32Array(%s)\nslice_z = PackedFloat32Array(%s)\nslice_half = PackedFloat32Array(%s)\nslice_top = PackedFloat32Array(%s)\nsingle = %d\nlevels = PackedFloat32Array(%s)\n'
            % (ints(rows), ints(form["z"]), ints(form["half"]), ints(form["top"]), k["single"], ints(levels)))
    out.write_text(text, encoding="utf-8", newline="\n")
    return {"dead": len(rows), "tops_m": [round(q, 2) for q in tops], "highest_m": round(max(tops), 3), "levels_m": [round(q, 2) for q in levels]}


def form_top(form: dict, R: np.ndarray) -> np.ndarray:
    v = np.stack([0 * form["z"], form["top"], form["z"]], 1) @ R.T
    return np.array([0, v[:, 1].max(), 0]) - np.array([9, 0, 9])


# ------------------------------------------------------------------------------------------------------------ and the rest
RIM_FLAT = .35                                             # how high it stands when only the turf is cut (BurialEarth.RIM_FLAT)


def build(rec: dict) -> dict:
    p = rec["params"]
    bpy.ops.wm.read_factory_settings(use_empty=True)
    rng = np.random.default_rng(p["seed"])
    made, about = {}, {}
    made["Walls"] = walls(p, rng)
    made["Floor"] = floor(p, rng)
    made["Rim"] = rim(p, rng)
    made["Rim"].shapes["flat"] = [(0, np.array(made["Rim"].v) * [1, RIM_FLAT, 1])]          # a shape, not a scale: a scale turns the normals the wrong way, and with them the texture
    made["Heap"], about = heap(p, rng)
    objs, parts = [], {}
    for name, m in made.items():
        ob = m.to_object(name)
        objs.append(ob)
        parts[name] = {"triangles": sum(len(f) - 2 for f in m.f), "vertices": len(m.v), "low": np.round(np.min(m.v, 0), 3).tolist(), "high": np.round(np.max(m.v, 0), 3).tolist(), "shapes": list(m.shapes)}
    path = OUT / (rec["id"] + ".glb")
    export(path, objs)
    tris = sum(q["triangles"] for q in parts.values())
    fc.log("%s: %d triangles, %d bytes, heap %s" % (rec["id"], tris, path.stat().st_size, about))
    if tris > rec["budget_triangles"]:
        raise RuntimeError("%s has %d triangles, budget %d" % (rec["id"], tris, rec["budget_triangles"]))
    rep = {"id": rec["id"], "kind": "made", "units": "metres, Y up (Godot); origin: the middle of the pit, on the ground", "triangles": tris, "budget_triangles": rec["budget_triangles"],
           "parts": parts, "heap": about, "params": p, "bytes": path.stat().st_size}
    if "lying" in p:
        rep["lying"] = lying(p, OUT / (rec["id"] + "_lying.tres"))
        fc.log("the dead: highest %s" % rep["lying"]["highest_m"])
    fc.write_report(OUT / (rec["id"] + ".json"), rep)
    return rep


def main() -> None:
    args = [a for a in fc.recipe_args() if not a.startswith("--")]
    path = Path(args[0]) if Path(args[0]).is_absolute() else fc.ROOT / args[0]
    for rec in fc.load_json(path)["items"]:
        if not args[1:] or rec["id"] in args[1:]:
            build(rec)


if __name__ == "__main__":
    main()
