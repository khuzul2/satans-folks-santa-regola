"""The hands at the brewing bench and at the rite: the poses `pestle`, `pan_handle`, `vial_hold`, `pinch`, `cup_flame`, `dig`, `pull` and `mortar_hold` of
assets/forged/fp_arms/fp_arms_poses.json, fitted by least squares to the things craft.py and root.py forged: the skin touches the thing's own mesh and is not in it.
Run after them: `python3 tools/forge/craft/grips.py [pose ...] [--look DIR]`. The other poses of the table (fp_arms_poses.py) stay as they are.

The frame of a pose is that of every handle: Y along it towards the thumb, Z out of the back of the hand, X = Y x Z. Its origin:
  pestle       `Grip` of the pestle            pan_handle   `Handle` of the pan          pull         `Grip` of the root, or as high on a bunch of stalks
  vial_hold    the vial's axis, 0.044 up       mortar_hold  `Hold` of the mortar's rim   pinch        between the pads, Y along the stem
  cup_flame    the middle of the flame, Y up   dig          between the four fingertips, where they go into the earth
"""
import json
import sys
from pathlib import Path

import bpy  # noqa: F401  (mathutils comes with it)
import numpy as np
from scipy.ndimage import map_coordinates
from scipy.optimize import least_squares

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
sys.path[:0] = [str(HERE.parent), str(HERE.parent / "journal")]
import rig  # noqa: E402
from glb_edit import Glb  # noqa: E402

TABLE = ROOT / "assets/forged/fp_arms/fp_arms_poses.json"
REPORT = ROOT / "assets/forged/craft/grips.json"
K = rig.ARMS_SCALE                       # the arms are drawn 1.25 times their model: things are fitted in world metres
REST_TIP = 0.6
VIAL = [(0.0150, 0.0), (0.0188, 0.003), (0.0196, 0.020), (0.0193, 0.045), (0.0184, 0.057), (0.0142, 0.0668), (0.0098, 0.0722), (0.0085, 0.0790), (0.0094, 0.0880), (0.0120, 0.0928), (0.0112, 0.0964)]


# ---------------------------------------------------------------------------------------------------------------- the things
class Mesh:
    """The distance to a mesh of a forged .glb (metres, negative inside) in the frame of a pose, from a grid of `step` over `half` round its origin."""

    def __init__(self, name: str, node: str, at, axes, half=(0.075, 0.075, 0.075), step: float = 0.0021) -> None:
        from mathutils import Vector
        from mathutils.bvhtree import BVHTree
        g = Glb(ROOT / f"assets/forged/craft/{name}.glb")
        n = next(x for x in g.doc["nodes"] if x.get("name") == node)
        self.v, self.f = [], []
        for prim in g.doc["meshes"][n["mesh"]]["primitives"]:
            self.f.append(g.view(prim["indices"]).reshape(-1, 3).astype(int) + sum(map(len, self.v)))
            self.v.append((g.view(prim["attributes"]["POSITION"]).astype(float) - np.asarray(at)) @ np.asarray(axes, float))
        self.v, self.f = np.concatenate(self.v), np.concatenate(self.f)
        near = (np.abs(self.v[self.f]).min(1) < np.asarray(half) + 0.03).all(1)
        tree = BVHTree.FromPolygons(self.v.tolist(), self.f[near].tolist() if near.sum() > 200 else self.f.tolist())
        whole = BVHTree.FromPolygons(self.v.tolist(), self.f.tolist())
        half = np.asarray(half)
        self.lo, self.step = -half, step
        size = np.ceil(2 * half / step).astype(int) + 1
        grid = np.stack(np.meshgrid(*[np.arange(s) * step for s in size], indexing="ij"), -1) - half
        d = np.zeros(size)
        for i in np.ndindex(*size):
            p = Vector(grid[i])
            hit = tree.find_nearest(p)[3]
            d[i] = 0.3 if hit is None else hit
        ways = [Vector(w).normalized() for w in ((1.0, 0.013, 0.021), (-0.017, 1.0, 0.011), (0.019, -0.023, 1.0))]
        for i in np.argwhere(d < 0.03):
            i = tuple(i)
            votes = 0
            for w in ways:
                p, hits = Vector(grid[i]), 0
                while hits < 12:
                    at_, _n, _f, far = whole.ray_cast(p, w)
                    if at_ is None:
                        break
                    hits, p = hits + 1, at_ + w * 1e-5
                votes += hits % 2
            if votes >= 2:
                d[i] = -d[i]
        self.d = d

    def __call__(self, p: np.ndarray) -> np.ndarray:
        at = ((p - self.lo) / self.step).T
        return map_coordinates(self.d, at, order=1, mode="nearest")


class Turned:
    """A thing turned on the wheel, full to its axis: `prof` (radius, height) from the foot to the top; `y0`: the height of the frame's origin."""

    def __init__(self, prof, y0: float) -> None:
        p = np.asarray(prof, float) - (0, y0)
        self.p = np.concatenate([[(0, p[0, 1])], p, [(0, p[-1, 1])]])
        a = np.linspace(0, 2 * np.pi, 33)
        self.v = np.concatenate([np.stack([np.cos(a) * r, np.full(33, y), np.sin(a) * r], 1) for r, y in self.p])
        i = (np.arange(len(self.p) - 1)[:, None] * 33 + np.arange(32)).ravel()
        self.f = np.concatenate([np.stack([i, i + 33, i + 1], 1), np.stack([i + 1, i + 33, i + 34], 1)])

    def __call__(self, q: np.ndarray) -> np.ndarray:
        r, y = np.hypot(q[..., 0], q[..., 2]), q[..., 1]
        a, b = self.p[:-1], self.p[1:]
        ab = b - a
        rel = np.stack([r, y], -1)[..., None, :] - a
        t = np.clip((rel * ab).sum(-1) / ((ab * ab).sum(-1) + 1e-15), 0, 1)
        d = np.linalg.norm(rel - t[..., None] * ab, axis=-1).min(-1)
        yy, rr = y[..., None], r[..., None]
        cross = (a[:, 1] > yy) != (b[:, 1] > yy)
        with np.errstate(divide="ignore", invalid="ignore"):
            at = a[:, 0] + (yy - a[:, 1]) / (b[:, 1] - a[:, 1]) * (b[:, 0] - a[:, 0])
        return np.where((cross & (rr < at)).sum(-1) % 2 == 1, -d, d)


class Rod:
    """A rod along Y: a stem between two fingertips, the air round a flame."""

    def __init__(self, r: float, down: float, up: float) -> None:
        self.r, self.down, self.up = r, down, up

    def __call__(self, p: np.ndarray) -> np.ndarray:
        a = np.hypot(p[..., 0], p[..., 2]) - self.r
        b = np.maximum(p[..., 1] - self.up, self.down - p[..., 1])
        return np.minimum(np.maximum(a, b), 0) + np.hypot(np.maximum(a, 0), np.maximum(b, 0))


def node_frame(name: str, node: str) -> tuple:
    """(origin, axes as columns) of a node that lies at the top of a forged .glb."""
    n = next(x for x in Glb(ROOT / f"assets/forged/craft/{name}.glb").doc["nodes"] if x.get("name") == node)
    if "matrix" in n:
        m = np.array(n["matrix"], float).reshape(4, 4).T
        return m[:3, 3], m[:3, :3]
    return np.array(n.get("translation", (0, 0, 0)), float), rig.matrix(n.get("rotation", (0, 0, 0, 1)))


def axes(y, z) -> np.ndarray:
    y = rig.unit(y)
    z = np.asarray(z, float)
    z = rig.unit(z - y * (z @ y))
    return np.stack([np.cross(y, z), y, z], 1)


def thing(name: str):
    if name == "pestle":
        return Mesh("mortar", "Pestle", *[(0, 0.118, 0), np.eye(3)])
    if name == "pan_handle":
        return Mesh("brew_pan", "Pan", *node_frame("brew_pan", "Handle"))
    if name == "vial_hold":
        return Turned(VIAL, 0.044)
    if name == "pull":
        return Rod(0.0128, -0.052, 0.070)
    if name == "mortar_hold":
        at, turn = node_frame("mortar", "Hold")
        return Mesh("mortar", "Mortar", at, turn, (0.10, 0.085, 0.10), 0.0026)
    if name == "pinch":
        return Rod(0.0016, -0.03, 0.06)
    if name == "cup_flame":
        return Rod(0.0435, -0.055, 0.055)
    return None


# ---------------------------------------------------------------------------------------------------------------- the hand
def pad(h: rig.Hand, c: str) -> np.ndarray:
    """The points of the pad of a fingertip."""
    leaf = h.rest[c + "_04_leaf"] - h.rest[c + "_03"]
    away = h.nail() if c == "thumb" else -h.palm
    i = np.nonzero(h.main == c + "_03")[0]
    along, out = (h.v[i] - h.rest[c + "_03"]) @ leaf / (leaf @ leaf), (h.v[i] - h.rest[c + "_03"]) @ away
    return i[(along > 0.35) & (along < 0.85) & (out < np.quantile(out, 0.25))]


ALL = (1.0, 1.0, 1.0, 1.0)
# bend: knuckle and middle joint of each finger, degrees, where the search starts; abd: the fingers' spread; skew: the handle against the knuckles; off: the handle's axis off
# the palm and along the hand (metres of the world); touch: how much each finger's (tip, middle, root) wants the thing; thumb: where its pad goes (frame of the pose) or a finger to lie on
SPECS = {
    "pestle": {"like": "fist_23", "bend": [(52, 78), (56, 80), (60, 80), (64, 78)], "abd": (3, 1, -1, -3), "skew": 24, "off": (0.017, 0.004), "touch": ALL, "seg": (1, 0.8, 0.5), "palm": 1.0, "over": "index", "keep": 0.7},
    "pan_handle": {"like": "fist_23", "bend": [(46, 70), (54, 80), (60, 82), (64, 80)], "abd": (2, 0, -1, -3), "skew": 30, "off": (0.018, 0.004), "touch": ALL, "seg": (1, 0.8, 0.5), "palm": 1.0,
                   "over": "index", "hold": 1500.0, "still": 20.0, "keep": 0.7},
    "vial_hold": {"like": "fist_52", "bend": [(26, 62), (30, 62), (32, 62), (36, 66)], "abd": (2, 0, -2, -4), "skew": 8, "off": (0.034, -0.036), "lift": 0.004, "touch": (1.0, 1.0, 1.0, 0.8),
                  "seg": (1.0, 0.8, 0.2), "palm": 0.0, "own_thumb": True, "thumb_at": (-0.0120, 0.022, -0.0150), "thumb_w": 0.3, "press": True, "hold": 700.0, "still": 14.0, "keep": 0.7},
    "pinch": {"bend": [(42, 46), (46, 50), (40, 44), (42, 46)], "abd": (0, -1, 1, 3), "skew": 6, "off": (0.060, -0.052), "touch": (1.0, 0.6, 0.0, 0.0), "seg": (1, 0, 0), "palm": 0.0,
              "thumb_at": (-0.0018, 0.0, -0.001), "thumb_w": 0.5, "finger_at": {"index": (0.0018, 0.003, 0.001), "middle": (0.004, -0.017, 0.002)}, "press": True, "keep": 1.2},
    "cup_flame": {"bend": [(20, 28), (22, 30), (25, 32), (29, 34)], "abd": (4, 1, -2, -5), "skew": 4, "off": (0.055, -0.030), "touch": (0.6, 0.6, 0.6, 0.6), "seg": (0.7, 0.7, 0.4), "palm": 0.4,
                  "thumb_at": None, "thumb_w": 0.0, "keep": 2.0},
    "pull": {"like": "fist_23", "bend": [(50, 76), (55, 80), (60, 82), (64, 80)], "abd": (3, 1, -1, -3), "skew": 20, "off": (0.022, 0.004), "touch": ALL, "seg": (1, 0.8, 0.5), "palm": 1.0, "over": "index", "keep": 0.7},
    "mortar_hold": {"bend": [(14, 22), (15, 24), (18, 26), (22, 30)], "abd": (4, 1, -2, -6), "skew": 0, "off": (0.030, -0.040), "touch": ALL, "seg": (1, 0.6, 0.4), "palm": 0.8,
                    "thumb_at": (0.0, 0.004, -0.030), "thumb_w": 0.12, "press": True, "keep": 1.0},
}
DIG = {"bend": [(24, 40), (28, 44), (30, 46), (34, 48)], "tip": (26, 28, 30, 30), "abd": (-7, -1, 4, 11)}


class Fit:
    def __init__(self, h: rig.Hand, solid, spec: dict, name: str) -> None:
        flip = np.array([1.0 if h.s == "r" else -1.0, 1, 1])                                               # X turns round with the hand
        spec = spec | {k: np.array(spec[k], float) * flip for k in ("thumb_at", "thumb_dir") if spec.get(k) is not None}
        self.flip = flip
        self.h, self.solid, self.spec, self.name = h, solid, spec, name
        rng = np.random.default_rng(5)
        bones = [b for b in h.w if b[:3] not in ("upp", "low", "cla", "spi")]
        self.near = np.sort(np.concatenate([rng.permutation(np.nonzero(h.main == b)[0])[:110 if b not in ("hand", "palm") else 260] for b in bones]))
        self.pad = pad(h, "thumb")
        self.pads = {c: pad(h, c) for c in rig.FINGERS}
        r = h.rest
        a = np.radians(spec["skew"])
        y = np.cos(a) * h.thumbward + np.sin(a) * h.fwd
        self.turn = axes(y, -h.palm)
        mid = r["middle_01"]
        skin = h.v[np.nonzero(np.isin(h.main, ("hand", "palm")))[0]] - mid
        flat = float(((skin @ h.palm)[np.abs(skin @ h.fwd) < 0.012]).max())
        off, along = spec["off"]
        self.org = mid + h.palm * (flat + off / K) - h.fwd * (along / K)
        # the search: where the thing is in the hand (6), two bends and a tip per finger (12), spread (4), thumb root (3) and hinges (2)
        curl = np.array([[np.arctan2(self.way(c, 1) @ h.palm, self.way(c, 1) @ h.fwd), np.arccos(np.clip(self.way(c, 1) @ self.way(c, 2), -1, 1)), np.arccos(np.clip(self.way(c, 2) @ self.way(c, 3), -1, 1))]
                         for c in rig.FINGERS])
        self.curl = curl
        bend = np.array([(p, q, q * REST_TIP) for p, q in np.radians(np.array(spec["bend"], float))]) - curl * (1, 1, 1)
        self.x0 = np.r_[np.zeros(6), bend.ravel(), np.radians(-np.array(spec["abd"], float)), np.radians(spec.get("thumb0", (0, 0, 0))), np.radians(spec.get("hinge0", (12, 14)))]
        if "like" in spec:
            self.start_from(rig.named(rig.poses(), spec["like"], h.s), rig.poses()[spec["like"]][h.s]["socket"])
            self.org = self.org + h.palm * (spec.get("lift", 0.0) / K)
        lo = np.r_[np.full(3, -0.7), np.full(3, -0.03), (-curl - 0.03).ravel(), np.radians([-22] * 4), np.radians([-70] * 3), np.radians([-12, -10])]
        hi = np.r_[np.full(3, 0.7), np.full(3, 0.03), (np.radians([[92, 108, 78]] * 4) - curl).ravel(), np.radians([22] * 4), np.radians([70] * 3), np.radians([58, 66])]
        self.span = lo, hi
        self.hard = 2.0
        self.rho = {c: self.thick(c) for c in ("index", "middle", "ring")}

    def start_from(self, D: list, socket: dict) -> None:
        """Starts from a pose of the table: its handle frame, its fingers, its thumb."""
        h = self.h
        self.org, self.turn = np.array(socket["origin"], float), np.array(socket["basis"], float).T
        s = 1 if h.s == "r" else -1
        for i, c in enumerate(rig.FINGERS):
            to = D[3 * i] @ h.thumbward
            abd = np.arctan2(np.cross(h.thumbward, to) @ h.palm, h.thumbward @ to) * s
            for k in range(3):
                left = D[3 * i + k] @ h.finger(c, (0, 0, 0), abd)[0].T
                sign = 1 if (h.finger(c, (0.1, 0, 0), 0.0)[0] @ h.fwd) @ h.palm > 0 else -1
                probe = rig.rot(to, 0.1) @ h.fwd @ h.palm > 0
                q = rig.quat(left)
                a = 2 * np.arctan2(q[:3] @ to, q[3]) * (1 if probe else -1) * sign
                self.x0[6 + 3 * i + k] = (a + np.pi) % (2 * np.pi) - np.pi
            self.x0[18 + i] = abd
        for i in range(4):
            a = self.x0[6 + 3 * i: 9 + 3 * i]
            self.x0[6 + 3 * i: 9 + 3 * i] = np.diff(np.r_[0.0, np.unwrap(a)])
        if self.spec.get("own_thumb"):
            return
        self.x0[22:27] = least_squares(lambda t: np.concatenate([(a - b).ravel() for a, b in zip(h.thumb(t[:3], t[3:]), D[12:15])]), np.zeros(5)).x

    def way(self, c: str, k: int) -> np.ndarray:
        r = self.h.rest
        return rig.unit(r[f"{c}_04_leaf" if k == 3 else f"{c}_0{k + 1}"] - r[f"{c}_0{k}"])

    def thick(self, c: str) -> float:
        h = self.h
        a, b = h.rest[c + "_02"], h.rest[c + "_03"]
        rel = h.v[h.main == c + "_02"] - a
        ax = rig.unit(b - a)
        return float(np.median(np.linalg.norm(rel - (rel @ ax)[:, None] * ax, axis=1)))

    def unpack(self, x: np.ndarray) -> tuple:
        D = []
        for i, c in enumerate(rig.FINGERS):
            D += self.h.finger(c, x[6 + 3 * i: 9 + 3 * i], x[18 + i])
        return self.org + x[3:6], self.turn @ rig.rot_vec(x[:3]), D + self.h.thumb(x[22:25], x[25:27])

    def place(self, v, org, turn) -> np.ndarray:
        """Skeleton space (the hand at rest) -> the frame of the pose, world metres."""
        return (v - org) @ turn * K

    def bones_at(self, D: list) -> dict:
        m = self.h.moves(D)
        out = {}
        for c in rig.CHAINS:
            p = [m[f"{c}_0{k}"][1] for k in (1, 2, 3)]
            out[c] = p + [p[2] + m[f"{c}_03"][0] @ (self.h.rest[c + "_04_leaf"] - self.h.rest[c + "_03"]) * 0.8]
        return out

    def residual(self, x: np.ndarray) -> np.ndarray:
        org, turn, D = self.unpack(x)
        sp, h = self.spec, self.h
        skin = h.fist(D, self.near)
        lead = self.lead
        d = self.solid(self.place(skin, org, turn)) * 1000
        out = [np.minimum(d + 0.25, 0) * self.hard]
        for i, c in enumerate(rig.FINGERS):
            for k, w in zip((3, 2, 1), sp["seg"]):
                if w * sp["touch"][i] > 0:
                    out.append([w * sp["touch"][i] * np.clip(np.sort(d[self.of[f"{c}_0{k}"]])[:5].mean(), -4, 30)])
        if sp["palm"]:
            out.append([sp["palm"] * np.clip(np.sort(d[self.of["palm_all"]])[:14].mean(), -4, 30)])
        at = self.bones_at(D)
        tpad = h.fist(D, self.pad)
        tm = tpad.mean(0)
        if "over" in sp:                                                                                  # the thumb lies on the middle of that finger, outside the handle
            a, b = at[sp["over"]][1], at[sp["over"]][2]
            mid = a * 0.45 + b * 0.55
            away = mid - org
            y = turn[:, 1]
            away = rig.unit(away - y * (away @ y))
            goal = mid + away * (self.rho["index"] + 0.0003)
            out.append((tm - goal) * K * 1000 * 0.45)
        elif sp.get("thumb_at") is not None:
            out.append((self.place(tm, org, turn) - sp["thumb_at"]) * 1000 * sp["thumb_w"])
        for c, to in sp.get("finger_at", {}).items():
            out.append((self.place(h.fist(D, self.pads[c]).mean(0), org, turn) - to * self.flip) * 1000 * 0.5)
        if "thumb_dir" in sp:
            out.append((turn.T @ D[14] @ self.way("thumb", 3) - rig.unit(sp["thumb_dir"])) * 5)
        if sp.get("press"):
            out.append(1.5 * (self.solid(self.place(tpad, org, turn)) * 1000) / np.sqrt(len(tpad)))
        if sp["thumb_w"] == 0.0 if "thumb_w" in sp else False:                                            # the thumb lies along the first finger, no light between them
            a, b = at["index"][0], at["index"][1]
            goal = a * 0.35 + b * 0.65 + h.thumbward * (self.rho["index"] * 1.7)
            out.append((at["thumb"][3] - goal) * K * 1000 * 0.18)
        t = skin[self.of["thumb_all"]]
        for c in ("index", "middle", "ring"):
            for k in range(3):
                a, b = at[c][k], at[c][k + 1]
                ab = b - a
                s = np.clip((t - a) @ ab / (ab @ ab), 0, 1)
                dist = np.linalg.norm(t - a - s[:, None] * ab, axis=1)
                thin = self.rho[c] * (1.0 if k < 2 else 0.88)
                out.append(np.minimum(np.sort(dist)[:6] - thin + 0.0006, 0) * K * 1000 * 1.5)
        w = np.r_[np.full(3, sp.get("still", 10.0)), np.full(3, sp.get("hold", 220.0)), np.tile([1.6, 1.4, 3.2], 4), np.full(4, 9.0), np.full(3, 1.6), np.full(2, 1.2)] * sp["keep"]
        out.append((x - self.x0) * w)
        b = x[6:18].reshape(4, 3) + self.curl
        out.append((b[:, 2] - REST_TIP * b[:, 1]) * 3.0)                                                 # the last joint follows the middle one
        out.append((np.diff(b[:, 0]) - np.radians(3)) * 3.0)                                               # neighbours bend alike
        out.append((np.diff(b[:, 1]) - 0.0) * 2.0)
        out.append(np.maximum(-np.diff(x[18:22]) * 0 + np.maximum(np.radians(-4) - np.diff(x[18:22]), 0), 0) * 40)
        return np.concatenate([np.ravel(v) for v in out])

    def index(self) -> None:
        self.lead = self.h.main[self.near]
        self.of = {f"{c}_0{k}": np.nonzero(self.lead == f"{c}_0{k}")[0] for c in rig.CHAINS for k in (1, 2, 3)}
        self.of["palm_all"] = np.nonzero(np.isin(self.lead, ("hand", "palm")))[0]
        self.of["thumb_all"] = np.nonzero(np.isin(self.lead, ("thumb_02", "thumb_03")))[0]

    def solve(self, rounds: int = 70) -> dict:
        self.index()
        scale = np.r_[np.full(3, 0.1), np.full(3, 0.004), np.full(21, 0.15)]
        x = least_squares(self.residual, np.clip(self.x0, *self.span), bounds=self.span, max_nfev=rounds, x_scale=scale).x
        org, turn, D = self.unpack(x)
        mine = np.nonzero(~np.isin(self.h.main, ("lowerarm", "upperarm", "clavicle")))[0]
        d = self.solid(self.place(self.h.fist(D, mine), org, turn))
        self.near = np.unique(np.r_[self.near, mine[np.argsort(d)[:900]]])
        self.index()
        self.hard = 4.0
        got = least_squares(self.residual, x, bounds=self.span, max_nfev=rounds // 2, x_scale=scale)
        return self.report(got.x, got.cost)

    def report(self, x: np.ndarray, cost: float = 0.0) -> dict:
        org, turn, D = self.unpack(x)
        v = self.place(self.h.fist(D), org, turn)
        d = self.solid(v) * 1000
        d[np.isin(self.h.main, ("lowerarm", "upperarm", "clavicle"))] = 99
        b = np.degrees(x[6:18].reshape(4, 3) + self.curl).round(0).tolist()
        return {"D": D, "org": org, "turn": turn, "v": v, "x": x, "cost": round(float(cost), 1), "deepest_mm": round(float(-d.min()), 2), "deep_points": int((d < -1.0).sum()),
                "touch_mm": {c: [round(float(np.sort(d[self.h.main == f"{c}_0{k}"])[:5].mean()), 1) for k in (1, 2, 3)] for c in rig.CHAINS}, "bend_deg": b,
                "spread_deg": np.degrees(x[18:22]).round(0).tolist(), "thumb_deg": np.degrees(x[22:27]).round(0).tolist(), "moved_mm": (x[3:6] * K * 1000).round(1).tolist(), "turned_deg": np.degrees(x[:3]).round(0).tolist()}


def dig(h: rig.Hand) -> dict:
    """The fingers stand apart like the teeth of a rake, bent at the middle; the thumb beside them."""
    D = []
    r = h.rest
    for i, c in enumerate(rig.FINGERS):
        way = [rig.unit(r[f"{c}_04_leaf" if k == 3 else f"{c}_0{k + 1}"] - r[f"{c}_0{k}"]) for k in (1, 2, 3)]
        curl = np.array([np.arctan2(way[0] @ h.palm, way[0] @ h.fwd), np.arccos(way[0] @ way[1]), np.arccos(np.clip(way[1] @ way[2], -1, 1))])
        bend = np.radians([*DIG["bend"][i], DIG["tip"][i]]) - curl
        D += h.finger(c, bend, np.radians(DIG["abd"][i]))
    D += h.thumb(np.radians((6, 8, -10)), np.radians((16, 22)))
    tips = np.mean([h.fist(D, pad(h, c)).mean(0) for c in rig.FINGERS], 0)
    turn = axes(h.thumbward, -h.palm)
    return {"D": D, "org": tips, "turn": turn, "v": (h.fist(D) - tips) @ turn * K}


def entry(h: rig.Hand, got: dict, radius: float) -> dict:
    """A row of fp_arms_poses.json."""
    s, m = h.s, h.moves(got["D"])
    bones = {f"{c}_0{k + 1}_{s}": [round(float(q), 6) for q in rig.quat(got["D"][3 * i + k])] for i, c in enumerate(rig.CHAINS) for k in range(3)}
    pads = {c: [round(float(q), 5) for q in m[c + "_03"][1] + m[c + "_03"][0] @ (h.rest[c + "_04_leaf"] - h.rest[c + "_03"]) * 0.69] for c in rig.CHAINS}
    return {"bones": bones, "pads": pads, "socket": {"origin": [round(float(q), 6) for q in got["org"]], "basis": [[round(float(q), 6) for q in got["turn"][:, j]] for j in range(3)]},
            "radius": round(radius / K, 6)}


RADII = {"pestle": 0.0120, "pan_handle": 0.0125, "vial_hold": 0.0190, "pinch": 0.0016, "cup_flame": 0.0, "dig": 0.0, "pull": 0.0, "mortar_hold": 0.0}


def main() -> None:
    args = sys.argv[1:]
    look = args[args.index("--look") + 1] if "--look" in args else None
    names = [a for a in args if a in RADII] or list(RADII)
    arms = rig.Arms()
    table = json.loads(TABLE.read_text(encoding="utf-8"))
    tell = json.loads(REPORT.read_text()) if REPORT.exists() else {}
    for name in names:
        solid = thing(name)
        row, seen = {}, {}
        for s in "rl":
            h = arms.hands[s]
            if name == "dig":
                got = dig(h)
            else:
                fit = Fit(h, solid, SPECS[name], name)
                got = fit.report(fit.x0) if "--start" in args else fit.solve()
            row[s], seen[s] = entry(h, got, RADII[name]), got
            tell.setdefault(name, {})[s] = {k: v for k, v in got.items() if k not in ("D", "org", "turn", "v", "x")}
            print(name, s, {k: v for k, v in tell[name][s].items()}, flush=True)
        table["poses"][name] = row
        if look:
            import look_hand
            look_hand.sheet(Path(look) / f"{name}.jpg", arms, seen, solid)
    TABLE.write_text(json.dumps(table, indent=1))
    REPORT.write_text(json.dumps(tell, indent=1, sort_keys=True) + "\n")


if __name__ == "__main__":
    main()
