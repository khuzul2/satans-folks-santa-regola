"""Cloaks lie over the legs behind them: corrects the leg shapes (bend.py) of a finished person's wraps and fleeces in the poses of the clips.

bend.py lets the cloak fall over the legs of eleven poses with the trunk upright; quick legs slip through it there, and in the game the trunk
stoops too. Here the finished file stands in every listed pose of its own clips, as the game would draw it. Where a leg, a shoe or the skirt
stands farther out than the cloak, the cloak goes out over it: a push on a grid around the hips, hanging straight down from the calf and
running out above and beside it. The least change of the shapes that does this in all poses at once is added to them. Kneeling and sitting
keep theirs. Fighters have no shape for standing and walking: for them the cloak's own places change too.
`python3 drape.py <id> [...]` works on the files as export.py or face.py leaves them, before sway.py.
"""
import sys

from base import *
from mathutils.bvhtree import BVHTree
from scipy.ndimage import gaussian_filter

import poses
import sway

VILLAGE = ("Idle", "Villager_", "Walk_Carry", "Sitting_", "Fixing_", "Farm_", "Interact", "PickUp_Table", "Chest_Open", "Kneel_Pray", "Mourn", "Watchman_", "Cower")
FIGHT = ("Brigand_", "Idle", "Villager_Strafe", "Villager_Back")
OFTEN = {"Idle": 4, "Idle_FoldArms": 3, "Villager_Walk_Rec": 3, "Brigand_Idle": 4, "Brigand_Walk_Rec": 3, "Brigand_Guard": 3}
LEGS = ("pelvis", "thigh", "calf", "foot", "ball")
GAP = 0.022                               # metres between leg and cloak
MOST, OUT = 0.26, 0.42                    # metres: the cloak goes out so far at most; a leg that stands out by more comes out below the hem
KNEELS = (.6, .72)                        # hips lower than this share of their height: shins lie behind on the ground, and the cloak stays before them
TURNS, STEP = 144, 0.02                   # the grid around the hips: columns, metres of a row
WIDE, ABOVE = 0.22, 0.50                  # metres the push runs out in beside and above the leg
FRONT = (60, 105)                         # degrees from straight ahead: nothing is pushed before the first, all of it behind the second
FOLD = 0.7                                # share of a fold's depth that is pressed flat over the leg
TOO_LITTLE, NOTHING, KEEP = 6.0, 0.25, 4.0  # how much a place counts that still shows the leg, one that needs nothing, and one of a kneeling person
LIKE = 0.02                               # of the change itself: keeps shapes calm that no pose asks for


def own_poses(rec: dict) -> list:
    """The clips this person is seen in."""
    if "stands" in rec:
        first = rec["stands"].split("_")[0] + "_"
        want = FIGHT if first == "Brigand_" else (first,)
    else:
        want = VILLAGE
    return [q for q in poses.clip_poses() if q["clip"].startswith(want)]


def under(h: sway.Hang) -> np.ndarray:
    """The triangles of legs, shoes, skirt and hips: what the cloak has to lie over. Arms may come out of it."""
    f = h.G["f"]
    legs = np.array([b.startswith(LEGS) or b == "spine_01" for b in h.G["bones"]])
    low = (h.G["w"] * legs[h.G["j"]]).sum(1) > .5
    return f[(low & np.isin(h.kind, ("stiff", "dress", "apron")))[f].all(1)]


class Pose:
    """The person in one pose, as the game draws it."""

    def __init__(self, h: sway.Hang, q: dict, skirt: list, P, C) -> None:
        G = h.G
        M = poses.fk(G, q["m"])
        head = poses.rest_heads(G)
        self.name, self.often = "%s %.2f" % (q["clip"], q["t"]), OFTEN.get(q["clip"], 1)
        self.w = np.zeros(len(skirt))
        self.w[:] = poses.weights(poses.angles7(M, head), P, C)
        self.T = np.einsum("vk,vkij->vij", G["w"], np.stack([M[b] for b in G["bones"]])[G["j"]])
        x = G["v"] + np.tensordot(self.w, np.stack([G["shapes"][n] for n in skirt]), 1)
        self.y = np.einsum("vij,vj->vi", self.T, np.c_[x, np.ones(len(x))])
        at = {b: M[b][:, :3] @ head[b] + M[b][:, 3] for b in ("pelvis", "spine_03", "upperarm_l", "upperarm_r")}
        ahead = M["pelvis"][:3, :3] @ np.array([0, 0, 1.0])
        self.ahead = np.arctan2(ahead[0], ahead[2])
        self.low, self.high = at["pelvis"], at["spine_03"]
        self.hold = min(at["upperarm_l"][1], at["upperarm_r"][1]) - .06
        self.up = float(ss(*KNEELS, at["pelvis"][1] / head["pelvis"][1]))

    def axis(self, height: np.ndarray) -> np.ndarray:
        """x and z of the line the cloak hangs around: straight down from the hips, along the back above them."""
        k = np.clip((height - self.low[1]) / max(self.high[1] - self.low[1], .1), 0, 1)[..., None]
        return self.low[[0, 2]] * (1 - k) + self.high[[0, 2]] * k

    def round(self, p: np.ndarray) -> tuple:
        """Angle from straight ahead, distance and outward way of places."""
        d = p[:, [0, 2]] - self.axis(p[:, 1])
        r = np.linalg.norm(d, axis=1)
        return (np.arctan2(d[:, 0], d[:, 1]) - self.ahead + np.pi) % (2 * np.pi) - np.pi, r, np.c_[d[:, 0], np.zeros(len(d)), d[:, 1]] / np.maximum(r, 1e-6)[:, None]


def push(h: sway.Hang, s: Pose, on: np.ndarray, below: np.ndarray, e: np.ndarray, back: np.ndarray) -> tuple:
    """How far each place `on` of the cloak has to go out in this pose, and how far it would go at least."""
    p = s.y[on]
    turn, r, way = s.round(p)
    lo, hi = p[:, 1].min() - STEP, s.hold
    rows = np.arange(lo, hi + STEP, STEP)
    cols = (np.arange(TURNS) + .5) / TURNS * 2 * np.pi - np.pi
    t = BVHTree.FromPolygons(s.y.tolist(), below.tolist())
    out = np.zeros((len(rows), TURNS))                       # how far out legs and skirt stand
    mid = s.axis(rows)
    for i, y in enumerate(rows):
        for k, a in enumerate(cols + s.ahead):
            d = Vector((np.sin(a), 0, np.cos(a)))
            hit = t.ray_cast(Vector((mid[i, 0], y, mid[i, 1])) + d * 1.2, -d, 1.2)
            if hit[0] is not None:
                out[i, k] = 1.2 - hit[3]
    wide = np.zeros_like(out)
    for i in (-1, 0, 1):                                     # the cloak's triangles are wider than a column
        for k in (-1, 0, 1):
            m = np.roll(out, k, 1)
            m = m if i == 0 else np.vstack([m[1:], m[-1:]]) if i > 0 else np.vstack([m[:1], m[:-1]])
            wide = np.maximum(wide, m)
    row = np.clip(np.round((p[:, 1] - rows[0]) / STEP).astype(int), 0, len(rows) - 1)
    col = np.floor((turn + np.pi) / (2 * np.pi) * TURNS).astype(int) % TURNS
    inner = np.full_like(out, 9.0)                           # the innermost of the cloak's folds and walls there
    np.minimum.at(inner, (row, col), r)
    depth = np.maximum(r - inner[row, col], 0)
    sides = ss(*np.radians(FRONT), np.abs(turn)) * ss(0, .22, s.hold - p[:, 1])
    need = np.maximum(np.where(wide[row, col] > .02, wide[row, col] + GAP + np.minimum(.4 * depth, .02) - r, 0), 0)
    need = np.minimum(need, MOST) * (1 - ss(MOST, OUT, need)) * sides * s.up
    grid = np.zeros_like(out)
    np.maximum.at(grid, (row, col), need)
    # hanging: straight down from the place that is pushed most, running out above and beside it
    full = np.zeros_like(out)
    for i, k in zip(*np.nonzero(grid > .003)):
        beside = np.abs((cols - cols[k] + np.pi) % (2 * np.pi) - np.pi) * max(out[i, k], .15)
        up = rows - rows[i]
        full = np.maximum(full, grid[i, k] * np.outer(np.where(up > 0, 1 - ss(0, ABOVE, up), 1), 1 - ss(.03, WIDE, beside)))
    full = gaussian_filter(full, (1.5, 1.5), mode=("nearest", "wrap"))
    go = np.maximum(full[row, col] - FOLD * depth, 0) * sides
    go, least = one(back, np.maximum(go, need)), one(back, need)
    for _ in range(6):
        go = np.maximum(lap(go[:, None], e, 1)[:, 0], least)
    go, least = go[back], least[back]
    rise = .6 * go ** 2 / ABOVE
    return way * go[:, None] + np.outer(rise, [0, 1, 0]), least, go


def one(back: np.ndarray, x: np.ndarray) -> np.ndarray:
    """The most of what is asked at places the texture's seams split."""
    r = np.zeros(back.max() + 1)
    np.maximum.at(r, back, x)
    return r


def fit(W: np.ndarray, D: np.ndarray, least: np.ndarray, go: np.ndarray, often: np.ndarray, calm: np.ndarray) -> np.ndarray:
    """Per shape and place the change that comes nearest to what every pose asks: K x V x 3 from Q x V x 3. A leg that still shows counts more
    than cloth that hangs too far out. `calm`: per pose how much a place counts that needs nothing."""
    K = W.shape[1]
    unit = D / np.maximum(np.linalg.norm(D, axis=2, keepdims=True), 1e-9)
    m = often[:, None] * np.where(go > .002, 1.0, calm[:, None])
    for _ in range(6):
        A = np.einsum("qk,qv,ql->vkl", W, m, W) + LIKE * np.eye(K)
        S = np.linalg.solve(A, np.einsum("qk,qv,qvc->vkc", W, m, D))
        got = np.einsum("qvc,qvc->qv", np.einsum("qk,vkc->qvc", W, S), unit)
        m = often[:, None] * np.where(go > .002, np.where(got < least - .003, TOO_LITTLE, 1.0), calm[:, None])
    return S.transpose(1, 0, 2)


def drape(h: sway.Hang, rec: dict, show: bool = True) -> dict:
    """Per leg shape its new change of places and normals, all of the body; under "" the body's own new places and normals."""
    G = h.G
    skirt = [n for n in G["shapes"] if n in LEG_SHAPES]
    P, C = poses.rbf(skirt)
    cloak = np.isin(h.kind, ("wrap", "fleece"))
    below = under(h)
    on = np.flatnonzero(cloak)
    same, back = np.unique(h.same[on], return_inverse=True)
    to = np.full(h.same.max() + 1, -1)
    to[same] = np.arange(len(same))
    e = to[h.e]
    e = e[(e >= 0).all(1)]
    every = [Pose(h, q, skirt, P, C) for q in own_poses(rec)]
    D, least, go = [], [], []
    for s in every:
        d, a, b = push(h, s, on, below, e, back)
        D.append(np.einsum("vij,vj->vi", np.linalg.inv(s.T[on][:, :, :3]), d))
        least.append(a)
        go.append(b)
    W = np.stack([s.w for s in every])
    # the shapes of who sits or kneels stay as they are; a fighter's stand has no shape of its own: there the cloak itself gives way as well
    use = [k for k in range(len(skirt)) if every[W[:, k].argmax()].up > .5]
    W = np.c_[W[:, use], np.ones((len(every), int("stand" not in skirt)))]
    D, least, go = np.stack(D), np.stack(least), np.stack(go)
    S = fit(W, D, least, go, np.array([s.often for s in every], float), np.array([KEEP + (NOTHING - KEEP) * s.up for s in every]))
    if show:
        given = np.linalg.norm(np.einsum("qk,kvc->qvc", W, S), axis=2)
        print("  %d poses, places pushed at most %.3f m; asked %.4f m on average, given %.4f" % (len(every), go.max(), go.mean(), given.mean()))
    out = {}
    if len(use) < W.shape[1]:
        G = dict(G, v=G["v"].copy(), n=G["n"].copy())
        G["v"][on] += S[-1]
        s = every[0]
        G["n"][on] += lit(G, s.T, np.tensordot(s.w, np.stack([G["shapes"][n] for n in skirt]), 1))[on]
        out[""] = (G["v"], G["n"])
    for j, k in enumerate(use):
        n = skirt[k]
        d, turned = G["shapes"][n].copy(), G["shape_normals"][n].copy()
        d[on] += S[j]
        turned[on] = lit(G, every[W[:, j].argmax()].T, d)[on]          # in the pose this shape is seen in most
        out[n] = (d, turned)
    return out


def lit(G: dict, T: np.ndarray, d: np.ndarray) -> np.ndarray:
    """The change of the normals: out of the cloth in the pose, turned back by each vertex's own bones (see bent_normals.py)."""
    f, y = G["f"], np.einsum("vij,vj->vi", T, np.c_[G["v"] + d, np.ones(len(d))])
    whole = np.unique(np.c_[(G["v"] * 1e5).round(), (G["n"] * 50).round()], axis=0, return_inverse=True)[1].ravel()
    face = np.cross(y[f[:, 1]] - y[f[:, 0]], y[f[:, 2]] - y[f[:, 0]])
    n = np.zeros((whole.max() + 1, 3))
    for k in range(3):
        np.add.at(n, whole[f[:, k]], face)
    n = np.einsum("vij,vj->vi", np.linalg.inv(T[:, :, :3]), n[whole])
    long = np.linalg.norm(n, axis=1, keepdims=True)
    return np.where(long > 1e-12, n / np.maximum(long, 1e-12) - G["n"], 0)


LEG_SHAPES = json.loads(poses.LEG_POSES.read_text(encoding="utf-8"))


def run(pid: str) -> None:
    rec = recipe(pid)
    names, uv, part = sway.places(rec)
    for light in (False, True):
        path = poses.glb_path(pid, light)
        h = sway.Hang(rec, path, names, uv, part)
        if not np.isin(h.kind, ("wrap", "fleece")).any():
            print(pid, "wears no cloak")
            return
        old = path.stat().st_size
        shapes = drape(h, rec)
        if "" in shapes:
            sway.move(path, *shapes.pop(""))
        sway.write(path, shapes)
        print("%s %.2f MB, was %.2f" % (path.name, path.stat().st_size / 1e6, old / 1e6))


if __name__ == "__main__":
    for one_person in sys.argv[1:]:
        run(one_person)
