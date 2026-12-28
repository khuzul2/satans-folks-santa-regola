"""Presses the skin of the hands against what they hold: in every grip of fp_arms_carried.json, and while the bow is raised (fp_arms_ranged.json) and
drawn, no vertex may lie inside the weapon. A living hand gives way there; ours gives way once, at rest, by what the deepest of all its grips asks for (1 to 4 mm on the pads of palm and fingers)."""
import json
import sys
from pathlib import Path

import bpy
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent))
import grips  # noqa: E402

CLEAR = 0.0005               # metres between skin and weapon
ARROW_FROM = 0.42            # share of the way up


class Solid:
    """One closed piece of a weapon in camera space."""

    def __init__(self, v: np.ndarray, t: np.ndarray) -> None:
        self.lo, self.hi = v[np.unique(t)].min(0) - 0.002, v[np.unique(t)].max(0) + 0.002
        self.tree = BVHTree.FromPolygons(v.tolist(), t.tolist())

    def inside(self, p: Vector) -> bool:
        """Counted along two ways, for a ray may run along an edge."""
        odd = 0
        for d in (Vector((0.5773, 0.5211, 0.6286)), Vector((-0.3714, 0.7430, -0.5571))):
            at, n = p.copy(), 0
            while n < 40:
                hit = self.tree.ray_cast(at, d)
                if hit[0] is None:
                    break
                at = hit[0] + d * 1e-6
                n += 1
            odd += n % 2
        return odd == 2

    def push(self, p: np.ndarray) -> np.ndarray:
        """The way each point has to go to stand CLEAR of it."""
        out = np.zeros_like(p)
        for i in np.nonzero(((p > self.lo) & (p < self.hi)).all(1))[0]:
            q = Vector(p[i])
            near, _, _, d = self.tree.find_nearest(q, 0.03)
            if near is None:
                continue
            deep = self.inside(q)
            if not deep and d >= CLEAR:
                continue
            way = np.array(near - q if deep else q - near)
            out[i] = way / max(d, 1e-9) * (d + CLEAR if deep else CLEAR - d)
        return out


def solids(v: np.ndarray, t: np.ndarray) -> list:
    _, same = np.unique(np.round(v, 6), axis=0, return_inverse=True)
    q = same.reshape(-1)[t]
    n = same.max() + 1
    part = connected_components(coo_matrix((np.ones(2 * len(q)), (np.r_[q[:, 0], q[:, 1]], np.r_[q[:, 1], q[:, 2]])), (n, n)), directed=False)[1][q[:, 0]]
    return [Solid(v, t[part == k]) for k in np.unique(part)]


def turned(qa, qb, k: float) -> np.ndarray:
    qa, qb = np.array(qa), np.array(qb)
    q = (1 - k) * qa + k * qb * (1 if qa @ qb >= 0 else -1)
    return q / np.linalg.norm(q)


def between(a: dict, b: dict, k: float) -> dict:
    """The string hand `k` of the way from one authored state of the draw to the next: its fingers stay, the hand moves (fp_arms_carried.py, "Between the states")."""
    arm = {}
    for n in a["arm"]:
        arm[n] = {"rotation": turned(a["arm"][n]["rotation"], b["arm"][n]["rotation"], k), "origin": (1 - k) * np.array(a["arm"][n]["origin"]) + k * np.array(b["arm"][n]["origin"])}
    return a | {"arm": arm}


def drawn(C, top: dict) -> list:
    """[(name, spec, the bow's pose, the string hand's)] of the raised bow, over the whole draw: string and arrow are solid in it."""
    states = sorted(top["states"].values(), key=lambda s: s["draw"])
    out = []
    for a, b in zip(states, states[1:]):
        for k in (0.0, 0.17, 0.33, 0.5, 0.67, 0.83):
            draw = (1 - k) * a["draw"] + k * b["draw"]
            out.append((f"wpn_bow:{draw:.2f}", C.bow_state(draw), a, between(a["second"], b["second"], k)))
    last = states[-1]
    return out + [("wpn_bow:1.00", C.bow_state(1.0), last, last["second"])]


def raised(C, H: dict, top: dict) -> list:
    """[(name, spec, the bow's pose)] along the authored way from the carried to the raised bow. The hand stands still here and the bow turns in it.
    The nocked arrow counts from ARROW_FROM on: before that it is still passing the first knuckle."""
    with_arrow = C.bow_state(0.0)
    ranged = json.loads((grips.ROOT / "assets/forged/fp_arms/fp_arms_ranged.json").read_text(encoding="utf-8"))
    move = ranged["moves"]["bow_raise"]["forward"]
    own = {"carried_wpn_bow": top["bones"], "bow_nocked": top["states"]["nocked"]["bones"]} | {n: p["l"]["bones"] for n, p in ranged["poses"].items() if "l" in p}
    row = move["fingers"]["l"]
    at = move["track"]["socket_main"]
    rest = {b: grips.B2G @ H[f"{b}_l"] for b in ("upperarm", "lowerarm", "hand")}
    middle = 0.5 * grips.B2G @ (H["upperarm_l"] + H["upperarm_r"])
    out = []
    for i, w in enumerate(row["w"]):
        j = min(int(w), len(row["poses"]) - 2)
        a, b = own[row["poses"][j]], own[row["poses"][j + 1]]
        turn, place = grips.matrix(at["rotation"][i]), np.array(at["origin"][i])
        out.append((f"bow_raise:{i}", with_arrow if move["track"]["u"][i] >= ARROW_FROM else {"model": "bow", "hand": "l"}, {
            "hand": "l", "bones": {n: turned(a[n], b[n], w - j) for n in a},
            "arm": {f"{n}_l": {"rotation": (0, 0, 0, 1), "origin": o} for n, o in rest.items()},
            "weapon_camera": {"basis": (turn.T @ grips.TURN), "origin": np.array(grips.TABLE["shoulder_mid"]) + ((place - middle) * grips.SCALE) @ grips.TURN}}, None))
    return out


def held(C, H: dict) -> list:
    """[(name, side, pose, its solids)] of every grip and of the bow raised and drawn."""
    out = []
    for key, top in grips.TABLE["weapons"].items():
        spec = C.CARRIED[key]
        grip = [(key, spec, top, top.get("second") if key != "wpn_bow" else None)]             # the bow's second hand is free until it draws
        for name, spec_, W, second in grip + (raised(C, H, top) + drawn(C, top) if "states" in top else []):
            weapon = C.Weapon(spec_["model"], *spec["box"], step=0.02, mount=spec_.get("mount"), rods=spec_.get("rods", ()), place=spec_.get("place"))
            v = weapon.V @ np.array(W["weapon_camera"]["basis"]) + np.array(W["weapon_camera"]["origin"])
            all_ = solids(v, weapon.T)
            out.append((name, W.get("hand") or spec_.get("hand", "r"), W, all_))
            if second:
                out.append((name + "+", second.get("hand") or spec_["second"]["hand"], second, all_))
            for o, _, _ in weapon.objs:
                bpy.data.objects.remove(o)
    return out


def press(v: np.ndarray, w: dict, edges: np.ndarray, side: str, H: dict, grip_list: list, rounds: int = 7) -> np.ndarray:
    """`v`: the arm at rest (Blender's axes); `w`: weights by bone; `edges`: pairs of neighbours. Returns where the skin gives way to."""
    v0 = v.copy()
    n = len(v)
    A = coo_matrix((np.ones(2 * len(edges)), (np.r_[edges[:, 0], edges[:, 1]], np.r_[edges[:, 1], edges[:, 0]])), (n, n)).tocsr()
    deg = np.maximum(np.asarray(A.sum(1)).ravel(), 1)
    for r in range(rounds):
        worst = 0.0
        for name, s, pose, parts in grip_list:
            if s != side:
                continue
            p = grips.posed(v, w, pose, H, side)
            q = p.copy()
            for _ in range(3):
                for part in parts:
                    q += part.push(q)
            d = q - p
            hit = np.nonzero(np.abs(d).max(1) > 1e-7)[0]
            if not len(hit):
                continue
            deep = np.linalg.norm(d[hit], axis=1)
            worst = max(worst, deep.max())
            if r == 0:
                print(f"{name} {side}: {len(hit)} vertices, {1000 * deep.max():.1f} mm")
            M = np.zeros((len(hit), 3, 3))
            for b, (R, _o) in grips.joints(pose, H, side).items():
                if b in w:
                    M += w[b][hit][:, None, None] * R
            back = np.linalg.solve(M, (d[hit] @ grips.TURN / grips.SCALE)[..., None])[..., 0]
            v[hit] += back @ grips.B2G
        print("round", r, side, f"{1000 * worst:.2f} mm")
        if worst < CLEAR * 0.5 or r == rounds - 1:
            break
        # the skin beside a pressed place gives way too, less with every step
        D = v - v0
        size = np.linalg.norm(D, axis=1)
        keep = size > 1e-6
        S = D.copy()
        for _ in range(8):
            mean = (A @ S) / deg[:, None]
            S = np.where(keep[:, None], (0.75 * S + 0.25 * mean) if r < 2 else S, 0.92 * mean)
        v = v0 + S
    return v


def outside(sides: dict, H: dict) -> dict:
    """`sides`: {"l"/"r": (places, weights by bone, edges)}. Returns the places after pressing."""
    import fp_arms_carried as C
    grip_list = held(C, H)
    return {s: press(v, w, e, s, H, grip_list) for s, (v, w, e) in sides.items()}
