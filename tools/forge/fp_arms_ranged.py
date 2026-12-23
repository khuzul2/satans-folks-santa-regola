"""P3-Z: the ranged weapons' arms in motion: crossbow (raise, shot, crank), bow (raise), throwing knife (throw). Blender 5.3 only.

The game blended the WEAPON between two poses and hung the hands on it, so what was left over landed in the wrists (ulnar 163 at the crank). Here the ARM is blended: the place of the
wrist, the elbow, the shoulder and the three wrist angles. Two poses inside the wrist's range then have nothing but poses inside it between them, and the weapon goes where the hand
that carries it holds it. The carried poses and the bow's drawn states are those of fp_arms_carried.json, untouched.

Run (repeatable, fixed seeds):
  blender --background --factory-startup --python tools/forge/fp_arms_ranged.py -- [--state crossbow_raise,knife_throw] [--strips DIR] [--quick] [--write]
--write puts assets/forged/fp_arms/fp_arms_ranged.json together, only when every state passes every check. --quick leaves the skin tests out (then nothing is written).

fp_arms_ranged.json (metres, degrees, quaternions x, y, z, w; camera space as Godot has it: x right, y up, -z ahead):
  crank     centre: the crank's axle in the weapon frame, to be RangedTuning.crank_hand_centre (the winding nut the forged stock has on its left side); radius, turns_per_s as in RangedTuning
  poses     <name>.<l|r>: `socket`, `bones`, `pads` exactly as in fp_arms_poses.json (the socket of the weapon's own frame)
  moves     <state>.forward: the shape of fp_arms_swings.json, so SwingTrack.from_data() reads it:
    seconds     how long the state lasts; loop: true = begin again at the end
    hands       which hand is the main one (`main`: it carries the weapon) and which the other (`off`)
    track       columns of one length:
      u               0..1 over the state
      origin, rotation   the weapon's grip frame
      pole_camera, shoulder_offset           elbow direction and shoulder offset of the main hand, used as they are (no swivel search on top)
      pole_camera_off, shoulder_offset_off   the same for the other hand, where the state moves it
      socket_main, socket_off                {"origin": [...], "rotation": [...]}: the weapon frame seen from that hand, the meaning of `socket` in fp_arms_poses.json, for every row; only
                                             where the hand moves against the weapon. hand bone = weapon frame x (rest_hand^-1 x socket)^-1. It takes the place of the pose's own socket
      crank_turn      crossbow crank only: turns of the handle, 0 = knob straight over the axle (angle = crank_turn x TAU in PlayerRanged._drive_crank_hand)
    fingers     per hand: `poses` [a list of names] and the column `w`, a place on that list: 0 = the first, 1 = the second, 1.5 = half way from the second to the third; each finger
                joint is slerped between the two neighbours (FpArms.mix_pose without its own path for the hand).
                Names: those of `poses` here, carried_wpn_* / carried2_wpn_* / the bow states of FpPoseTable, or fp_arms_poses.json
    measures    worst values over the state (wrist per hand, stretch, skin inside, nearest to the eye, change of speed between frames)
  States: crossbow_raise (carried -> aimed; lowering is it backwards), crossbow_shot (the aimed pose: recoil and sway are laid over it by the game, and stay in range),
  crossbow_crank_in (the first 0.17 s of CRANK), crossbow_crank_turn (one turn, looped: row = fract(1.6 t), t since CRANK began), crossbow_crank_out (from the end of the 3.0 s),
  bow_raise (lowering backwards; the free right hand as it is), knife_throw (the knife leaves at u = 0.14 / 0.44 and is back in the hand at 62 % of the recovery).
  A crank broken off at another moment: blend BOTH arms (place of the wrist, elbow, shoulder, three wrist angles) from where they are to the carried pose, as FpRig.blend_arm does for
  one. The wrists are checked here for 32 moments of the turn (`broken_off_at_any_turn`); the skin is not: the hand may brush the stock in those 0.17 s.
"""
from __future__ import annotations

import json
import math
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import fp_arms_swings as Q  # noqa: E402
import fp_arms_carried as C  # noqa: E402
import fp_arms_poses as P  # noqa: E402
import numpy as np  # noqa: E402
from fp_arms_poses import rot, unit  # noqa: E402

OUT_JSON = C.ROOT / "assets/forged/fp_arms/fp_arms_ranged.json"
M = C.MIRROR
STEP_S = 1.0 / 120.0
ROOM_DEG = 1.0                        # every state stays this far inside the wrist's range
EYE_M = 0.12                          # nothing nearer the camera
JUMP = {"hand_mps": 4.7, "elbow_mps": 4.7, "tip_mps": 11.0, "turn_dps": 1500.0, "upper_dps": 1500.0}      # content/moves/motion_rules.tres
BOW_TIP_M = 0.065                     # tests/integration/combat/test_fp_grip.gd MAX_TIP_M

# ---- the crossbow ---------------------------------------------------------------------------------------------------------------------------------
# aimed: the crossbow (camera space; its direction is RangedTuning.crossbow_aim's), the elbows, the shoulders (nobody sees them). The left hand cradles the stock from below.
AIM = {"shift": (0.0148, -0.095, 0.0158), "roll": 3.0, "pole_r": (-2.2, -1.96, -1.16), "shoulder_r": (0.041, 0.016, 0.024), "pole_l": (-0.04, -0.73, 0.33), "shoulder_l": (-0.104, -0.069, -0.065)}
AIM_HAND = {"alpha": 64, "roll": 212, "at": (0.01, 0.107, -0.19), "palm_gap": 0.0012, "flattest": (-12, 6, 3), "most_bent": (55, 70, 50), "want_w": 250.0,       # the fingers lie along the wood, not round it
            "want": {"index": (0, 15, 8), "middle": (8, 18, 10), "ring": (15, 20, 10), "pinky": (22, 24, 12)}}
# what the game lays over the aimed pose (CombatFeel.recoil_*, PlayerRanged sway): pitch, yaw, roll in degrees, metres back
LAID_OVER = ((11, 0, 0, 0.07), (6, 0, 0, 0.04), (5, 0, 0, 0), (-5, 0, 0, 0), (0, 5, 0, 0), (0, -5, 0, 0))
# cranked: the handle sits on the nut of the stock; `grip` of the crossbow; the left elbow and the turn of the fist about the knob, each a + b cos + c sin of the handle's angle
CRANK_CENTRE, CRANK_RADIUS, CRANK_OUT = (-0.125, 0.125, 0.10), 0.045, 0.011                    # CRANK_OUT: the fist this far out along the knob, clear of the crank's arm
CRANK = {"grip": (0.0108, -0.3481, -0.6182, 7.1146, 6.7413, 22.4304), "pole_r": (-0.4989, -1.4502, 1.1628), "shoulder_r": (0.0023, -0.0515, -0.0386),
         "pole_l": ((0.2027, -3.4764, 0.8627), (0.0639, -0.3745, 0.6446), (0.0268, -0.2603, 0.5576)), "shoulder_l": (0.0436, -0.0081, 0.0041), "turn": (3.2186, 0.1172, 0.0549)}
ROCK_DEG, ROCK_M = 2.0, 0.006                                                                 # the crossbow gives a little under the winding hand, once a turn
KNOB_HAND = {"axis": (-1.0, 0.0, 0.0), "alpha": 20, "q": 0.010, "g": 0.006, "at": (0.0, 0.0, 0.0), "roll": 0, "palm_gap": 0.0009, **C.FIST}
CRANK_S, BLEND_S, TURNS = 3.0, 0.17, 1.6
CRANK_LEAVE, CRANK_ARRIVE = (0.0062, -0.093, -0.0913), (0.078, 0.0449, 0.0309)      # and leaves the wood, and comes on to the knob, from this side (weapon frame): nothing is in the way there
# the open hand, degrees; for the knob the thumb stands well to the side, or it would close through it
FLAT = {"abd": {"index": 8, "middle": 9, "ring": 10, "pinky": 11}, "bend": {"index": (-4, 6, 3), "middle": (-4, 6, 3), "ring": (-6, 6, 3), "pinky": (-14, 5, 2)}, "thumb": {"beside": (-14, 10, 0, 0), "wide": (20.4096, -33.9522, 38.9133, 0)}}
CRANK_GO_S, CRANK_SPREAD = 0.0181, (0.0138, 0.2267)      # the hand starts this much later than the crossbow, and is there this much earlier; the thumb goes wide from here on, over this much of the way
CRANK_WAY = (0.4386, 0.5552)      # it is furthest off at the first share of the way, and back on the straight line after the second
CRANK_OPEN_S = 0.0377      # the fingers open in this time, and close in it (seconds)
CRANK_ARC = (-0.2922, -0.0668, 0.0916)      # the left wrist bows out by this on its way between fore-end and knob (camera space)


def nq(M_: np.ndarray) -> list[float]:
    q = Q.mat_quat(M_)
    return [round(float(x), 6) for x in q]


def euler(p: float, y: float, r: float) -> np.ndarray:
    p, y, r = (math.radians(v) for v in (p, y, r))
    return rot(np.array([0.0, 1.0, 0.0]), y) @ rot(np.array([1.0, 0.0, 0.0]), p) @ rot(np.array([0.0, 0.0, 1.0]), r)


def slerp(A: np.ndarray, B: np.ndarray, w: float) -> np.ndarray:
    from mathutils import Matrix
    return np.array(Matrix(A.tolist()).to_quaternion().slerp(Matrix(B.tolist()).to_quaternion(), w).to_matrix())


def by_way_of(a: np.ndarray, m: np.ndarray, b: np.ndarray, w: float) -> np.ndarray:
    """A direction turned from a to b past m, at an even rate over both parts."""
    a, m, b = unit(a), unit(m), unit(b)
    p, q = (math.acos(float(np.clip(x @ y, -1.0, 1.0))) for x, y in ((a, m), (m, b)))
    t = w * (p + q)
    u, v, ang, t = (a, m, p, t) if t <= p else (m, b, q, t - p)
    return unit((math.sin(ang - t) * u + math.sin(t) * v) / math.sin(ang))


BOW_STATIONS, AIM_STATIONS = 14, 6      # where a sliding hand is fitted to the weapon on its way
SLIDE_GAP, SLIDE_CLEAR = {True: 0.0018, False: 0.0035}, 0.0018      # its palm (closed round it, or laid along it) and its fingers stay this far off it
SLIDE_BULGE = {True: 0.0, False: 0.0006}      # and it stands this much further off between two stations


def smooth(x: float) -> float:
    x = min(max(x, 0.0), 1.0)
    return x * x * (3.0 - 2.0 * x)


# ---- an arm -----------------------------------------------------------------------------------------------------------------------------------------

class Side:
    """One arm. A left one is worked on in the mirror (x negated), like everywhere in these scripts: every place and direction in here is already mirrored."""

    def __init__(self, hand: P.Hand, entry: dict):
        g, self.fingers = Q.carried_grip(entry)
        self.rig, self.hand, self.left = Q.Rig(hand, g, 0.3), hand, hand.side == "l"
        r = self.rig
        self.axes = np.stack([g.B @ v for v in (r.hx, r.hg, r.hp)], 1)                         # finger axis, thumb side, palm: skeleton axes
        self.m = M if self.left else np.ones(3)

    def with_grip(self, g: C.Grip) -> Q.Rig:
        r = Q.Rig.__new__(Q.Rig)
        r.__dict__.update(self.rig.__dict__)
        r.grip, r.wrist = g, g.B.T @ (r.arm.o["hand"] - g.org) * C.SCALE
        r.hx, r.hg, r.hp = (g.B.T @ v for v in self.axes.T)
        r.fist = r.wrist + 0.09 * C.SCALE * r.hx
        return r

    def frame(self, o: np.ndarray, B: np.ndarray) -> tuple[np.ndarray, np.ndarray]:
        return o * self.m, B * self.m[:, None] * self.m

    def state(self, g: C.Grip, o: np.ndarray, B: np.ndarray, pole, sh) -> dict:
        """The arm whose hand holds the weapon frame (real camera space) by grip g."""
        o, B = self.frame(o, B)
        r = self.with_grip(g).solve(o, B, Q.uv(np.asarray(pole, float) * self.m), np.asarray(sh, float) * self.m)
        line = Q.uv(r["W"] - r["S"])
        bend = r["E"] - r["S"]
        return {"W": r["W"], "ang": np.array([float(r[k]) for k in ("flex", "dev", "twist")]), "pole": unit(bend - line * (bend @ line)), "sh": np.asarray(sh, float) * self.m, "r": r}

    def hand_of(self, s: dict) -> np.ndarray:
        """FpWrist.hand_basis: the hand (turn from its rest, camera axes) whose wrist reads s["ang"]."""
        rg = self.rig
        S = rg.S0 + s["sh"]
        v = s["W"] - S
        d = min(float(np.linalg.norm(v)), (rg.lu + rg.ll) * C.REACH_MARGIN)
        u = unit(v)
        along = (rg.lu ** 2 - rg.ll ** 2 + d * d) / (2 * d)
        E = S + u * along + unit(s["pole"] - u * (s["pole"] @ u)) * math.sqrt(max(rg.lu ** 2 - along ** 2, 1e-10))
        s["W"] = S + u * d
        F = unit(s["W"] - E)
        up = np.array([0.0, 1.0, 0.0])
        fl, dv, tw = (math.radians(float(x)) for x in s["ang"])
        r0 = rot(F, tw) @ unit(up - F * F[1])
        p0 = np.cross(F, r0) * np.sign(np.cross(self.axes[:, 0], self.axes[:, 1]) @ self.axes[:, 2])
        h = unit(F + p0 * math.tan(fl) + r0 * math.tan(dv))
        T = Q.turn_to(F, h)
        return np.stack([h, T @ r0, T @ p0], 1) @ self.axes.T

    def weapon_of(self, s: dict, g: C.Grip) -> tuple[np.ndarray, np.ndarray]:
        """Where the weapon is (real camera space) when this arm holds it by grip g."""
        D = self.hand_of(s)
        B = D @ g.B
        return self.frame(s["W"] - B @ (g.B.T @ (self.rig.arm.o["hand"] - g.org) * C.SCALE), B)

    def grip_on(self, s: dict, o: np.ndarray, B: np.ndarray) -> C.Grip:
        """The grip by which this arm, as it stands, would hold a weapon frame (real camera space)."""
        D = self.hand_of(s)
        o, B = self.frame(o, B)
        gB = D.T @ B
        return C.Grip(self.rig.arm.o["hand"] - gB @ (B.T @ (s["W"] - o)) / C.SCALE, gB)

    def between(self, a: dict, b: dict, w: float, arc=(0.0, 0.0, 0.0)) -> dict:
        """FpRig.blend_arm: `w` of the way from arm a to arm b; the wrist bows out by `arc` (real camera space) half way."""
        return {"W": (1 - w) * a["W"] + w * b["W"] + np.asarray(arc) * self.m * math.sin(math.pi * w), "ang": (1 - w) * a["ang"] + w * b["ang"], "pole": unit((1 - w) * a["pole"] + w * b["pole"]),
                "sh": (1 - w) * a["sh"] + w * b["sh"]}


def grip_between(side: Side, a: C.Grip, b: C.Grip, w: float) -> C.Grip:
    """Place and turn of the hand in the weapon frame, blended from grip a to grip b."""
    h = side.rig.arm.o["hand"]
    pa, pb = (g.B.T @ (h - g.org) for g in (a, b))
    R = slerp(a.B.T, b.B.T, w)
    return C.Grip(h - R.T @ ((1 - w) * pa + w * pb), R.T)


def finger_mix(a: dict, b: dict, w: float) -> dict:
    return {c: [slerp(np.array(x), np.array(y), w) for x, y in zip(a[c], b[c])] for c in a}


def fingers_at(poses: tuple, f: float) -> dict:
    """The fingers `f` along a list of (name, joints): 0 is the first pose, 1 the second, 1.5 half way from the second to the third."""
    i = min(int(f), len(poses) - 2)
    return finger_mix(poses[i][1], poses[i + 1][1], f - i)


def open_hand(s: Side) -> dict:
    """The "relaxed" pose of fp_arms_poses.json, in the side's own space."""
    h, G = s.hand.side, P.BLENDER_TO_GODOT
    q = json.loads((C.ROOT / "assets/forged/fp_arms/fp_arms_poses.json").read_text(encoding="utf8"))["poses"]["relaxed"][h]["bones"]
    return {c: [G.T @ Q.quat_mat(np.array(q[f"{c}_0{k}_{h}"])) @ G * s.m[:, None] * s.m for k in (1, 2, 3)] for c in P.CHAIN}


def flat_hand(s: Side, thumb: str) -> dict:
    """The hand held open, to come off a handle or to go round one."""
    f = {c: list(C.batch_deltas(s.hand, c, np.radians([FLAT["abd"][c], *FLAT["bend"][c]])[None])[0]) for c in P.FINGERS}
    return f | {"thumb": P.bend_thumb(s.hand, FLAT["thumb"][thumb])}


def fit_hand(hand: P.Hand, w: C.Weapon, g: C.Grip, spec: dict) -> dict:
    rng, out = np.random.default_rng(11), {}
    for c in P.FINGERS:
        out[c], _r = C.fit_finger(hand, w, g, c, spec, rng, dict(out))
    out["thumb"], _r = C.fit_thumb(hand, w, g, out, spec, rng)
    return out


class Slide:
    """A hand that slides on its weapon from one grip to another. Each grip has a recipe (C.CARRIED: the angle and the roll of the palm on the wood, the place it holds); at stations on
    the way the recipe half way between them is laid on the real mesh and the fingers are fitted there or opened until they clear it, so the hand rolls round the wood and not through it."""

    def __init__(self, side: Side, w: C.Weapon, a: tuple, b: tuple, specs: tuple, n: int, fit: bool):
        h, self.side, self.n, self.bulge = side.hand, side, n, SLIDE_BULGE[fit]
        mix = lambda x, y, k: tuple(float(v) for v in (1 - k) * np.array(x, float) + k * np.array(y, float))
        self.grips, self.fingers = [a[0]], [a[1]]
        for i in range(1, n):
            k, (p, q) = i / n, specs
            q = {**q, "roll": p["roll"] + (q["roll"] - p["roll"] + 180.0) % 360.0 - 180.0}
            spec = {**p, **{x: mix([p[x]], [q[x]], k)[0] for x in ("alpha", "roll", "q", "g")}, "at": mix(p["at"], q["at"], k), "palm_gap": SLIDE_GAP[fit]}
            self.grips.append(C.place(h, w, spec))
            if fit:                                                                           # closed round a thin grip
                spec |= {"abd": {c: mix([p["abd"][c]], [q["abd"][c]], k)[0] for c in P.FINGERS}, "want": {c: mix(p["want"][c], q["want"][c], k) for c in P.FINGERS}, "clear": SLIDE_CLEAR}
                self.fingers.append(fit_hand(h, w, self.grips[-1], spec))
            else:                                                                             # laid along a stock
                self.fingers.append(self.opened(w, self.grips[-1], finger_mix(a[1], b[1], k), flat_hand(side, "beside")))
        self.grips.append(b[0])
        self.fingers.append(b[1])

    def opened(self, w: C.Weapon, g: C.Grip, f: dict, flat: dict) -> dict:
        """Every finger opened from `f` towards the flat hand, just as far as it takes to clear the weapon by SLIDE_CLEAR (the clearest it gets, when it never does)."""
        out: dict = {}
        us = np.linspace(0.0, 1.0, 41)
        for c in P.CHAIN:
            D = np.array([[slerp(np.array(x), np.array(y), float(u)) for x, y in zip(f[c], flat[c])] for u in us])
            room = w.sdf(g.to_weapon(C.ChainSkin(self.side.hand, c, dict(out))(D)[1])).min(axis=1)
            free = np.nonzero(room > SLIDE_CLEAR * C.SCALE)[0]
            out[c] = list(D[int(free[0]) if len(free) else int(room.argmax())])
        return out

    def grip(self, x: float) -> C.Grip:
        i = min(int(x * self.n), self.n - 1)
        g = grip_between(self.side, self.grips[i], self.grips[i + 1], x * self.n - i)
        return C.Grip(g.org + self.side.hand.n * self.bulge * math.sin(math.pi * (x * self.n - i)) ** 2, g.B)      # a hair off the wood between two stations


def rods_only(rods: tuple, box: tuple) -> C.Weapon:
    """A weapon that is nothing but round rods (the crank's knob), closed ones of sixteen sides."""
    from mathutils.bvhtree import BVHTree
    V, T, n = [], [], 16
    for a, b, r in rods:
        a, b = np.array(a, float), np.array(b, float)
        z = unit(b - a)
        x = unit(np.cross(z, [0.3, 0.5, 0.8]))
        ring = np.array([r * (math.cos(t) * x + math.sin(t) * np.cross(z, x)) for t in np.arange(n) * 2 * math.pi / n])
        k0 = sum(len(v) for v in V)
        V.append(np.concatenate([a + ring, b + ring]))
        T += [[k0 + i for i in t] for k in range(n) for t in ((k, (k + 1) % n, k + n), ((k + 1) % n, (k + 1) % n + n, k + n))]
        T += [[k0 + i for i in t] for k in range(1, n - 1) for t in ((0, k + 1, k), (n, n + k, n + k + 1))]
    w = C.Weapon.__new__(C.Weapon)
    w.objs, w.V, w.T, w.rods = [], np.concatenate(V), np.array(T), len(rods)
    w.bvh = BVHTree.FromPolygons(w.V.tolist(), w.T.tolist())
    w.lo, w.step = np.array(box[0], float), 0.002
    m = np.ceil((np.array(box[1]) - w.lo) / w.step).astype(int) + 1
    q, w.grid = np.stack(np.meshgrid(*[w.lo[k] + w.step * np.arange(m[k]) for k in range(3)], indexing="ij"), axis=-1), np.full(tuple(m), 1.0)
    for a, b, r in rods:                                                                       # a round rod's distance is known: nothing to sample
        a, b = np.array(a, float), np.array(b, float)
        z, c = unit(b - a), q - 0.5 * (a + b)
        x = np.abs(c @ z) - 0.5 * np.linalg.norm(b - a)
        y = np.linalg.norm(c - (c @ z)[..., None] * z, axis=-1) - r
        w.grid = np.minimum(w.grid, np.minimum(np.maximum(x, y), 0.0) + np.hypot(np.maximum(x, 0.0), np.maximum(y, 0.0)))
    return w


def joined(w: C.Weapon, rods: C.Weapon) -> C.Weapon:
    """The weapon with rods on it, for the exact test and the pictures (its sampled distance stays the bare weapon's)."""
    from mathutils.bvhtree import BVHTree
    out = C.Weapon.__new__(C.Weapon)
    out.__dict__.update(w.__dict__)
    out.V, out.T, out.rods = np.concatenate([w.V, rods.V]), np.concatenate([w.T, rods.T + len(w.V)]), rods.rods
    out.bvh = BVHTree.FromPolygons(out.V.tolist(), out.T.tolist())
    out.mir = out.mirrored()
    return out


def crank_rods(turn: float) -> tuple:
    """FpRig._update_crank_prop: axle, arm and knob in the weapon frame."""
    a = 2 * math.pi * turn
    c = np.array(CRANK_CENTRE)
    k = c + CRANK_RADIUS * np.array([0.0, math.cos(a), math.sin(a)])
    x = c[0] + 0.05
    return (((-0.02, c[1], c[2]), (x, c[1], c[2]), 0.011), ((x, c[1], c[2]), (x, k[1], k[2]), 0.009), ((x, k[1], k[2]), (x - 0.10, k[1], k[2]), 0.019))


def bare(key: str, rods: tuple = ()) -> C.Weapon:
    s = C.CARRIED[key]
    w = C.Weapon(s["model"], *s["box"], step=s.get("step", 0.002), mount=s.get("mount"), rods=rods)
    for o in w.objs:
        o[0].hide_render = True
    w.mir = w.mirrored()
    return w


# ---- the states: each a list of rows ----------------------------------------------------------------------------------------------------------------
# a row: t, o, B (weapon), main / off: dict(pole, sh, grip, w) in the side's own (mirrored) space, turn (crank)

class Book:
    def __init__(self, hands: dict[str, P.Hand], table: dict):
        self.h, self.t, self.poses, self.moves = hands, table, {}, {}

    def slid(self, name: str, sl: Slide, first: str, last: str) -> tuple:
        """The list of finger poses of a slide; the ones on the way are written to the file as well."""
        names = [first, *(f"{name}_{i}" for i in range(1, sl.n)), last]
        self.poses |= {names[i]: (sl.side, sl.grip(i / sl.n), sl.fingers[i]) for i in range(1, sl.n)}
        return tuple(zip(names, sl.fingers))

    # -- crossbow
    def crossbow(self) -> None:
        e = self.t["wpn_crossbow"]
        R, L = Side(self.h["r"], e), Side(self.h["l"], e["second"])
        gr, gl = R.rig.grip, L.rig.grip
        w = bare("wpn_crossbow")
        v = e["idle_pose"]
        o0, B0 = np.array(v[:3]), euler(*v[3:])
        r0, l0 = R.state(gr, o0, B0, e["pole_camera"], np.zeros(3)), L.state(gl, o0, B0, e["second"]["pole_camera"], np.zeros(3))
        # aimed
        a = C.game_number("crossbow_aim")
        oa, Ba = np.array(a[:3]) + AIM["shift"], euler(a[3], a[4], a[5] + AIM["roll"])
        spec = {**C.CARRIED["wpn_crossbow"]["second"], **AIM_HAND}
        ga = C.place(L.hand, w.mir, spec)
        fa = fit_hand(L.hand, w.mir, ga, spec)
        ra, la = R.state(gr, oa, Ba, AIM["pole_r"], AIM["shoulder_r"]), L.state(ga, oa, Ba, AIM["pole_l"], AIM["shoulder_l"])
        self.poses["crossbow_aim"] = (L, ga, fa)
        sl = Slide(L, w.mir, (gl, L.fingers), (ga, fa), (C.CARRIED["wpn_crossbow"]["second"], spec), AIM_STATIONS, False)
        rows = []
        for t in np.linspace(0.0, 0.16, 21):
            x = smooth(t / 0.16)
            s = R.between(r0, ra, x)
            o, B = R.weapon_of(s, gr)
            rows.append({"t": t, "o": o, "B": B, "main": {**s, "grip": gr, "f": 0.0}, "off": {"pole": unit((1 - x) * l0["pole"] + x * la["pole"]), "sh": x * la["sh"], "grip": sl.grip(x), "f": AIM_STATIONS * x}})
        f_off = self.slid("crossbow_raise", sl, "carried2_wpn_crossbow", "crossbow_aim")
        f_main = (("carried_wpn_crossbow", R.fingers), ("carried_wpn_crossbow", R.fingers))
        self.moves["crossbow_raise"] = {"sides": (R, L), "rows": rows, "fingers": (f_main, f_off), "weapon": lambda r: w}
        end = rows[-1]
        self.moves["crossbow_shot"] = {"sides": (R, L), "rows": [{**end, "t": 0.0}, {**end, "t": 0.55}], "fingers": (f_main, f_off), "weapon": lambda r: w, "laid": LAID_OVER}
        # cranked
        knob = rods_only((((0.05, 0.0, 0.0), (-0.05, 0.0, 0.0), 0.019),), ((-0.06, -0.06, -0.06), (0.06, 0.06, 0.06)))
        gk = C.place(L.hand, knob.mirrored(), KNOB_HAND)
        fk = fit_hand(L.hand, knob.mirrored(), gk, KNOB_HAND)
        self.poses["crank_knob"] = (L, gk, fk)

        def fist(turn: float) -> float:
            return math.degrees(CRANK["turn"][0] + CRANK["turn"][1] * math.cos(2 * math.pi * turn) + CRANK["turn"][2] * math.sin(2 * math.pi * turn))

        def crank(turn: float) -> tuple:
            """Both arms and the crossbow with the handle at `turn`."""
            c, s = math.cos(2 * math.pi * turn), math.sin(2 * math.pi * turn)
            g = CRANK["grip"]
            o, B = np.array(g[:3]) + [0.0, 0.5 * ROCK_M * c, 0.0], euler(g[3], g[4], g[5] + ROCK_DEG * s)
            k = np.array(CRANK_CENTRE) + CRANK_RADIUS * np.array([0.0, c, s])
            p = CRANK["pole_l"]
            ls = L.state(gk, o + B @ k - B[:, 0] * CRANK_OUT, B @ euler(fist(turn), 0, 0), np.array(p[0]) + c * np.array(p[1]) + s * np.array(p[2]), CRANK["shoulder_l"])
            return o, B, R.state(gr, o, B, CRANK["pole_r"], CRANK["shoulder_r"]), ls

        def with_crank(r: dict) -> C.Weapon:
            return joined(w, rods_only(crank_rods(r["turn"]), ((0.0, 0.0, 0.0), (0.002, 0.002, 0.002)))) if r["f_crank"] > 0.02 else w

        def blend(turn: float, d: float, t: float) -> dict:
            """`d` seconds of the BLEND_S are done. The crossbow goes with the right hand; the left one opens while it still rides on the fore-end, crosses over, and closes once it is on the knob."""
            x, y = smooth(d / BLEND_S), smooth((d - CRANK_GO_S) / (BLEND_S - 2.0 * CRANK_GO_S))
            _o, _B, rs, ls = crank(turn)
            s = R.between(r0, rs, x)
            o, B = R.weapon_of(s, gr)
            pole, sh = unit((1 - x) * l0["pole"] + x * ls["pole"]) * L.m, x * ls["sh"] * L.m
            fore = L.state(gl, o, B, pole, sh)
            k = np.array(CRANK_CENTRE) + CRANK_RADIUS * np.array([0.0, math.cos(2 * math.pi * turn), math.sin(2 * math.pi * turn)])
            q = L.between(fore, L.state(gk, o + B @ k - B[:, 0] * CRANK_OUT, B @ euler(fist(turn), 0, 0), pole, sh), y, CRANK_ARC)
            q["ang"][1] = max(q["ang"][1], -C.LIMITS["ulnar"] + 4.0)                              # a free hand need not bend as far as the two grips would have it
            way = lambda z: smooth(z / CRANK_WAY[0]) * (1.0 - smooth((z - CRANK_WAY[0]) / CRANK_WAY[1]))
            q["W"] = q["W"] + (B @ (np.array(CRANK_LEAVE) * way(y) + np.array(CRANK_ARRIVE) * way(1.0 - y))) * L.m
            return {"t": t, "o": o, "B": B, "turn": turn, "f_crank": x, "main": {**s, "grip": gr, "f": 0.0},
                    "off": {**q, "grip": L.grip_on(q, o, B), "f": smooth(d / CRANK_OPEN_S) + smooth((y - CRANK_SPREAD[0]) / CRANK_SPREAD[1]) + smooth((d - BLEND_S + CRANK_OPEN_S) / CRANK_OPEN_S)}}

        self.crank_blend = blend
        flat, wide = flat_hand(L, "beside"), flat_hand(L, "wide")
        self.poses |= {"open": (L, gl, flat), "open_wide": (L, gk, wide)}
        f_crank = (("carried2_wpn_crossbow", L.fingers), ("open", flat), ("open_wide", wide), ("crank_knob", fk))
        base = {"sides": (R, L), "fingers": (f_main, f_crank), "weapon": with_crank}
        ts = np.linspace(0.0, BLEND_S, 43)
        self.moves["crossbow_crank_in"] = {**base, "rows": [blend(TURNS * t, t, t) for t in ts]}
        self.moves["crossbow_crank_turn"] = {**base, "loop": True, "rows": [blend(t * TURNS, BLEND_S, t) for t in np.linspace(0.0, 1.0 / TURNS, 76)]}
        self.moves["crossbow_crank_out"] = {**base, "rows": [blend(TURNS * CRANK_S, BLEND_S - t, t) for t in ts]}

        def broken(turn: float, x: float) -> dict:
            _o, _B, rs, ls = crank(turn)
            m, q = R.between(r0, rs, x), L.between(l0, ls, x)
            o, B = R.weapon_of(m, gr)
            return {"t": 0.0, "o": o, "B": B, "turn": turn, "f_crank": x, "main": {**m, "grip": gr, "f": 0.0}, "off": {**q, "grip": L.grip_on(q, o, B), "f": 3.0 * x}}

        self.moves["_broken_off"] = {**base, "rows": [broken(k / 32.0, x) for k in range(32) for x in np.linspace(0.0, 1.0, 11)], "hidden": True}

    # -- bow
    def bow(self) -> None:
        e = self.t["wpn_bow"]
        n = e["states"]["nocked"]
        L = Side(self.h["l"], e)
        gn, fn = Q.carried_grip(n)
        gc, w = L.rig.grip, bare("wpn_bow", C.CARRIED["wpn_bow"]["rods"])
        at = lambda x: (np.array(x["idle_pose"][:3]), euler(*x["idle_pose"][3:]))
        sl = Slide(L, w.mir, (gc, L.fingers), (gn, fn), (C.CARRIED["wpn_bow"], C.BOW_HAND), BOW_STATIONS, True)
        a, b = L.state(gc, *at(e), e["pole_camera"], np.zeros(3)), L.state(gn, *at(n), n["pole_camera"], np.zeros(3))
        rows = []
        for t in np.linspace(0.0, 0.16, 21):
            x = smooth(t / 0.16)
            s, g = L.between(a, b, x), sl.grip(x)
            s["pole"] = by_way_of(a["pole"], np.array(BOW_MID["pole"]) * M, b["pole"], x)
            o, B = L.weapon_of(s, g)
            rows.append({"t": t, "o": o, "B": B, "main": {**s, "grip": g, "f": BOW_STATIONS * x}})
        f = self.slid("bow_raise", sl, "carried_wpn_bow", "bow_nocked")
        self.moves["bow_raise"] = {"sides": (L,), "rows": rows, "fingers": (f,), "weapon": lambda r: w, "tips": True}

    # -- throwing knife
    def knife(self) -> None:
        e = self.t["wpn_throwing_knife"]
        R = Side(self.h["r"], e)
        g, w = R.rig.grip, bare("wpn_throwing_knife")
        v = e["idle_pose"]
        s0 = R.state(g, np.array(v[:3]), euler(*v[3:]), e["pole_camera"], np.zeros(3))
        keys = [s0] + [{"W": np.array(k["wrist"]), "ang": np.array(k["wrist_deg"], float), "pole": unit(np.array(k["pole"])), "sh": np.array(k["shoulder"])} for k in KNIFE] + [s0]
        tk = np.array([0.0] + [k["t"] for k in KNIFE] + [0.44])
        fo = open_hand(R)
        rows = []
        for t in np.linspace(0.0, 0.44, 54):
            Mx = Q.spline(tk, np.array([t]))[0]
            s = {k: Mx @ np.array([x[k] for x in keys]) for k in ("W", "ang", "pole", "sh")}
            s["pole"] = unit(s["pole"])
            o, B = R.weapon_of(s, g)
            f = smooth((t - 0.14) / 0.05) * (1.0 - smooth((t - 0.24) / 0.08))                      # the hand lets go, and is closed again before the next knife is in it (0.326 s)
            rows.append({"t": t, "o": o, "B": B, "main": {**s, "grip": g, "f": f}, "gone": 0.1401 < t < 0.14 + 0.62 * 0.30})
        self.moves["knife_throw"] = {"sides": (R,), "rows": rows, "fingers": ((("carried_wpn_throwing_knife", R.fingers), ("relaxed", fo)),), "weapon": lambda r: w}


# the bow half way up: the elbow swings from beside the body to under the bow by way of down (blending the two directions, which are nearly opposite, would flip it over)
BOW_MID = {"pole": (0.1, -1.0, 0.45)}
# wrist (camera space), its three angles, elbow direction, shoulder offset: cocked over the shoulder, the knife leaves, the arm thrown out, on its way home
KNIFE = (
    {"t": 0.070, "wrist": (0.325, -0.085, -0.095), "wrist_deg": (-28.0, 2.0, 5.0), "pole": (0.75, -0.55, 0.10), "shoulder": (0.0, 0.02, 0.0)},
    {"t": 0.140, "wrist": (0.275, -0.075, -0.235), "wrist_deg": (-8.0, 0.0, -10.0), "pole": (0.80, -0.55, 0.10), "shoulder": (0.0, 0.03, -0.03)},
    {"t": 0.215, "wrist": (0.150, -0.185, -0.500), "wrist_deg": (22.0, -6.0, -35.0), "pole": (0.70, -0.70, 0.10), "shoulder": (0.0, 0.0, -0.05)},
    {"t": 0.330, "wrist": (0.300, -0.260, -0.210), "wrist_deg": (10.0, -10.0, 0.0), "pole": (0.60, -0.55, 0.50), "shoulder": (0.0, 0.0, -0.01)},
)


# ---- the checks -------------------------------------------------------------------------------------------------------------------------------------

def over_limits(ang: np.ndarray, room: float) -> float:
    f, d, t = ang
    L = C.LIMITS
    return max(f - L["flexion"] + room, -f - L["extension"] + room, d - L["radial"] + room, -d - L["ulnar"] + room, abs(t) - L["twist"] + room)


def arms_of(mv: dict, r: dict) -> list:
    return [(s, r[k]) for s, k in zip(mv["sides"], ("main", "off")) if k in r]


def solved(s: Side, a: dict, o: np.ndarray, B: np.ndarray) -> dict:
    return s.with_grip(a["grip"]).solve(*s.frame(o, B), Q.uv(a["pole"]), a["sh"])


def check(name: str, mv: dict, quick: bool) -> dict:
    out: dict = {"wrist": {}, "problems": []}
    series: dict[str, list] = {}
    for r in mv["rows"]:
        for k, (s, a) in enumerate(arms_of(mv, r)):
            for n, (p, y, z, back) in enumerate(((0, 0, 0, 0.0), *mv.get("laid", ()))):
                T = euler(p, y, z)
                q = solved(s, a, T @ r["o"] + [0.0, 0.0, back], T @ r["B"])
                ang = np.array([float(q[x]) for x in ("flex", "dev", "twist")])
                w = out["wrist"].setdefault(s.hand.side + ("" if n == 0 else "_with_recoil_and_sway"), {"flexion": 0.0, "extension": 0.0, "radial": 0.0, "ulnar": 0.0, "twist": 0.0, "arm_used": 0.0})
                for key, v in (("flexion", ang[0]), ("extension", -ang[0]), ("radial", ang[1]), ("ulnar", -ang[1]), ("twist", abs(ang[2]))):
                    w[key] = round(max(w[key], float(v)), 1)
                w["arm_used"] = round(max(w["arm_used"], float(q["dist"]) / (s.rig.lu + s.rig.ll)), 3)
                if over_limits(ang, ROOM_DEG if n == 0 else 0.0) > 0:
                    out["problems"].append(f"wrist {s.hand.side} at {r['t']:.3f} s{'' if n == 0 else ' laid over ' + str((p, y, z, back))}: {np.round(ang, 1).tolist()}")
                if q["dist"] > (s.rig.lu + s.rig.ll) * C.REACH_MARGIN + 1e-6:
                    out["problems"].append(f"arm {s.hand.side} does not reach at {r['t']:.3f} s")
                if n == 0:
                    for key, v in (("hand", q["W"]), ("elbow", q["E"]), ("turn", s.frame(r["o"], r["B"])[1] @ a["grip"].B.T), ("upper", q["upper"])):
                        series.setdefault(f"{k}_{key}", []).append(v)
        series.setdefault("0_tip", []).append(r["o"] + r["B"] @ np.array(mv.get("tip", (0.0, 0.12, -0.7) if "crossbow" in name else (0.0, 0.35, 0.0))))
    if len(mv["rows"]) > 2 and not mv.get("hidden"):
        out["change_of_speed"] = jumps(np.array([r["t"] for r in mv["rows"]]), series, mv.get("loop", False))
        out["problems"] += [f"{k} {v} over {JUMP[k]}" for k, v in out["change_of_speed"].items() if v > JUMP[k]]
    if quick or mv.get("hidden"):
        return out
    eye, inside, deep, st, tips = 9.0, 0, 0.0, 0.0, 0.0
    rows = mv["rows"][::1 if len(mv["rows"]) < 60 else 4]
    for r in rows:
        w = mv["weapon"](r)
        hs = pose(mv, r, w)
        for h in hs:
            v = h["cam"][h["mask"]]
            eye, st = min(eye, float(np.linalg.norm(v, axis=1).min())), max(st, h["stretch"])
            if not r.get("gone"):
                n = h["inside"][0] + h["inside"][2]
                inside, deep = max(inside, n), max(deep, h["inside"][1], h["inside"][3])
                if n:
                    out["problems"].append(f"skin {h['side']} inside the weapon at {r['t']:.3f} s (turn {r.get('turn', 0):.2f}, w {r.get('f_crank', 0):.2f}): {n}, {max(h['inside'][1], h['inside'][3]):.2f} mm")
        if len(hs) > 1:
            d = arms_apart(hs)
            out["hands_apart_mm"] = min(out.get("hands_apart_mm", 1e9), round(d * 1000, 1))
        if not r.get("gone"):
            eye = min(eye, float(np.linalg.norm(w.V @ r["B"].T + r["o"], axis=1).min()))
        if mv.get("tips"):
            s, a = arms_of(mv, r)[0]
            f = fingers_at(mv["fingers"][0], a["f"])
            tips = max(tips, max(float(np.hypot(*a["grip"].to_weapon(s.hand.tip(c, f[c], 0.69))[[0, 2]])) for c in P.FINGERS))
    out |= {"nearest_eye_m": round(eye, 3), "skin_inside": inside, "deepest_mm": round(deep, 2), "stretch": round(st, 2)}
    if tips:
        out["fingertip_to_grip_axis_m"] = round(tips, 4)
        if tips > BOW_TIP_M - 0.001:
            out["problems"].append(f"a fingertip {tips * 100:.2f} cm from the grip's axis")
    if eye < EYE_M:
        out["problems"].append(f"{eye:.3f} m from the eye")
    if st > C.MAX_STRETCH:
        out["problems"].append(f"stretch {st:.2f}")
    return out


def arms_apart(hs: list) -> float:
    """The smallest distance between the skins of the two arms (metres)."""
    from mathutils.kdtree import KDTree
    a, b = (h["cam"][h["mask"]] for h in hs)
    t = KDTree(len(a))
    for i, p in enumerate(a):
        t.insert(p, i)
    t.balance()
    return min(t.find(p)[2] for p in b)


def jumps(t: np.ndarray, series: dict, loop: bool) -> dict:
    """The largest change of speed between two frames at 60 a second, wherever the frames fall; the arm rests before and after (a loop goes on)."""
    out = {k: 0.0 for k in JUMP}
    for ph in np.arange(4) / 240.0:
        x = np.arange(-3 if not loop else 0, int(t[-1] * 60) + 4) / 60.0 + ph
        x = x % t[-1] if loop else np.clip(x, 0.0, t[-1])
        i = np.clip(np.searchsorted(t, x, side="right") - 1, 0, len(t) - 2)
        f = (x - t[i]) / (t[i + 1] - t[i])
        for k, v in series.items():
            key, v = k.split("_")[1], np.array(v)
            if v.ndim == 2:
                p = v[i] * (1 - f)[:, None] + v[i + 1] * f[:, None]
                out[f"{key}_mps"] = max(out[f"{key}_mps"], round(float(np.linalg.norm(np.diff(p, 2, axis=0), axis=1).max()) * 60.0, 2))
            else:
                p = np.array([slerp(v[a], v[a + 1], float(b)) for a, b in zip(i, f)])
                out[f"{key}_dps"] = max(out[f"{key}_dps"], round(float(np.linalg.norm(np.diff(Q.spin(p), axis=0), axis=1).max()), 0))
    return out


def pose(mv: dict, r: dict, w: C.Weapon, exact: bool = True) -> list:
    out = []
    for k, (s, a) in enumerate(arms_of(mv, r)):
        f = fingers_at(mv["fingers"][k], a["f"])
        o, B = s.frame(r["o"], r["B"])
        out.append(Q.posed_arm(s.with_grip(a["grip"]), o, B, Q.uv(a["pole"]), a["sh"], w.mir if s.left else w, f, exact, True, s.m))
    return out


# ---- the file ----------------------------------------------------------------------------------------------------------------------------------------

def f5(v) -> list[float]:
    return [round(float(x), 5) + 0.0 for x in v]


def socket(s: Side, g: C.Grip) -> tuple[list[float], np.ndarray]:
    return f5(P.BLENDER_TO_GODOT @ (g.org * s.m)), P.BLENDER_TO_GODOT @ (g.B * s.m[:, None] * s.m)


def pose_json(s: Side, g: C.Grip, f: dict) -> dict:
    o, B = socket(s, g)
    m3 = lambda D: D * s.m[:, None] * s.m
    return {s.hand.side: {"socket": {"origin": o, "basis": [f5(B[:, j]) for j in range(3)]},
                          "bones": {f"{c}_0{k + 1}_{s.hand.side}": P.to_godot_quat(m3(np.array(f[c][k]))) for c in P.CHAIN for k in range(3)},
                          "pads": {c: f5(P.BLENDER_TO_GODOT @ (s.hand.tip(c, f[c], 0.69) * s.m)) for c in P.CHAIN}}}


def to_json(mv: dict, m: dict) -> dict:
    rows, total = mv["rows"], mv["rows"][-1]["t"]
    tr: dict = {"u": [round(r["t"] / total, 6) for r in rows], "origin": [f5(r["o"]) for r in rows], "rotation": [nq(r["B"]) for r in rows]}
    out: dict = {"seconds": round(total, 4), "hands": {"main": mv["sides"][0].hand.side}, "track": tr, "fingers": {}, "measures": {k: v for k, v in m.items() if k != "problems"}}
    if mv.get("loop"):
        out["loop"] = True
    for k, (s, key) in enumerate(zip(mv["sides"], ("main", "off"))):
        tail = "" if k == 0 else "_off"
        tr["pole_camera" + tail] = [f5(r[key]["pole"] * s.m) for r in rows]
        tr["shoulder_offset" + tail] = [f5(r[key]["sh"] * s.m) for r in rows]
        g0 = rows[0][key]["grip"]
        if any(r[key]["grip"] is not g0 for r in rows):
            so = [socket(s, r[key]["grip"]) for r in rows]
            tr["socket_" + key] = {"origin": [x[0] for x in so], "rotation": [nq(x[1]) for x in so]}
        out["fingers"][s.hand.side] = {"poses": [x[0] for x in mv["fingers"][k]], "w": [round(float(r[key]["f"]), 4) for r in rows]}
        if k:
            out["hands"]["off"] = s.hand.side
    if "turn" in rows[0]:
        tr["crank_turn"] = [round(float(r["turn"]), 5) for r in rows]
    for key in ("rotation",):
        q = tr[key]
        for i in range(1, len(q)):                                                             # the short way round between two rows
            if sum(x * y for x, y in zip(q[i - 1], q[i])) < 0:
                q[i] = [-x for x in q[i]]
    return {"forward": out}


def strip(name: str, mv: dict, obj, out: Path) -> None:
    out.mkdir(parents=True, exist_ok=True)
    rows = mv["rows"]
    for n, i in enumerate(np.linspace(0, len(rows) - 1, 6).round().astype(int) if len(rows) > 2 else [0]):
        r = rows[i]
        w = mv["weapon"](r)
        hs = pose(mv, r, w, False)
        C.put_scene({"hands": hs, "weapon": w, "weapon_cam": (r["o"] + (0 if not r.get("gone") else 50.0), r["B"])}, obj)
        C.render(out / f"{name}_{n}_game.png", size=(960, 540))
        c = np.array([0.0, -0.22, -0.35])
        C.render(out / f"{name}_{n}_side.png", eye=c + np.array([1.5 if name == "knife_throw" else -1.5, 0.15, 0.0]), at=c, tan_half=0.36, size=(960, 540))


def main() -> None:
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    opt = lambda k: argv[argv.index(k) + 1] if k in argv else None
    quick, only = "--quick" in argv, set((opt("--state") or "").split(",")) - {""}
    arm_o, obj = C.lab.build_rig(C.lab.load_forge())
    obj.hide_render = True
    book = Book(C.make_hands(arm_o, obj), json.loads(C.OUT_JSON.read_text(encoding="utf8"))["weapons"])
    for part, names in ((book.crossbow, "crossbow"), (book.bow, "bow"), (book.knife, "knife")):
        if not only or any(names in o.split("_")[0:1] for o in only):
            part()
    C.render_setup()
    out, bad = {}, 0
    for name, mv in book.moves.items():
        if only and name not in only and not (name == "_broken_off" and "crossbow_crank_out" in only):
            continue
        m = check(name, mv, quick)
        bad += bool(m["problems"])
        print(f"STATE {name}: {'FAIL' if m['problems'] else 'PASS'} { {k: v for k, v in m.items() if k != 'problems'} }", flush=True)
        for p in m["problems"][:8]:
            print("   PROBLEM", p, flush=True)
        if not mv.get("hidden"):
            out[name] = to_json(mv, m)
            if opt("--strips"):
                strip(name, mv, obj, Path(opt("--strips")))
        elif not quick:
            broken = {k: v for k, v in m.items() if k != "problems"}
            out.get("crossbow_crank_out", {"forward": {}})["forward"]["broken_off_at_any_turn"] = broken
    if "--write" in argv and not bad and not quick and not only:
        head = {"version": 1, "arms_scale": C.SCALE, "crank": {"centre": list(CRANK_CENTRE), "radius": CRANK_RADIUS, "turns_per_s": TURNS},
                "poses": {k: pose_json(*v) for k, v in book.poses.items()}, "moves": out}
        OUT_JSON.write_text(json.dumps(head, separators=(",", ":")) + "\n", encoding="utf8", newline="\n")
        print("written", OUT_JSON.relative_to(C.ROOT).as_posix())


if __name__ == "__main__":
    main()
