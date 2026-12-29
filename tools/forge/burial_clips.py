"""Clips of villagers who dig and fill a grave and bury their dead in pairs. Authored, plain numpy and scipy, deterministic.

Run: python3 tools/forge/burial_clips.py [clip...]                                       (writes assets/forged/characters/clips/villager_burial.json)
     godot --headless --path . res://tools/import/enemy_clip_libraries.tscn -- --burial    (puts the clips into villager_clips.res, the tables into
                                                                                         villager_burial_tracks.res)

The spade leads: its way is keyed (edge, yaw, tilt, roll), the hands are solved to its shaft and cross grip, the feet to the ground and the blade's
shoulder, and hips and trunk give what both need (burial_rig.py). In the pairs the wrapped dead leads in the same way. `tables` in the json is what the
game needs so that hands of other bodies hold too (scenes/props/burial/burial_hands.gd):
  spade          the spade in the skeleton's space, 7 numbers a key: x y z of the cross grip's middle, turn as a quaternion x y z w
  dead           the wrapped dead in the pair's frame, the same, and how far it hangs through (sag)
  hand_r/hand_l  the hand's bone against the spade (or the dead), the same, and how firmly it holds (0..1)
  lag            how far left foot, right foot and the spade (pairs: the feet) stand behind the body since they were put down, three numbers each
  root           how far the whole body has moved from where the clip began (x y z, turned left by so many degrees), in the skeleton's space
  place          where a bearer stands when the act begins, in the pair's frame: x z, and his yaw (0 looks along +Z)
  rope           in a lowering: whether his rope's ends are in his hands (0..1), and how far it is drawn up (0..1)
"""
from __future__ import annotations

import json
import math
import sys
from pathlib import Path
from types import SimpleNamespace

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
import burial_pairs  # noqa: E402
from burial_rig import BALL, FIST, FLAT, HOOK, HZ, LOOSE, SOLE, MIRROR, Keys, Man, against, even, lag, mirrored, on_ball, rigid, spade_at  # noqa: E402
from seat_clips import X, Y, Z, about, frame, soft, unit  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "assets/forged/characters/clips/villager_burial.json"
SHOULDER, EDGE = .80, 1.14                                 # of the spade, from its cross grip (content_src/models/burial/burial_tools.json)


def bell(t: float, a: float, b: float) -> float:
    """0 .. 1 .. 0 between a and b."""
    return float(np.sin(np.pi * np.clip((t - a) / (b - a), 0, 1)))


def breath(t: float, every: float) -> float:
    u = (t / every) % 1.0
    return float(soft(u / .42) if u < .42 else 1 - soft((u - .42) / .58))


class Spade:
    """A pose of the spade and both fists on it: the right on the cross grip, the left on the shaft `down` metres below."""

    def __init__(self, k: Keys, t: float) -> None:
        self.R = spade_at((0, 0, 0), k("yaw", t), k("tilt", t), k("roll", t))[1]
        self.grip, self.down = k("grip", t), k("down", t)

    def at(self, down: float) -> np.ndarray:
        return self.grip - self.R[:, 1] * down

    def holds(self) -> dict:
        return {"rod": (self.grip, self.at(.8)), "hold_r": (self.grip, self.R[:, 0], 1, FIST, self.R[:, 1]), "hold_l": (self.at(self.down), self.R[:, 1], 1, FIST, self.R[:, 0])}

    def tread(self) -> np.ndarray:
        """The blade's shoulder, on his right."""
        return self.at(SHOULDER + .012) - self.R[:, 0] * .058


def way(*rows) -> dict:
    """The spade's keys: (t, its edge "e" or its grip "g", x, y, z, yaw, tilt, roll, how far down the left hand is)."""
    out = {n: [] for n in ("grip", "yaw", "tilt", "roll", "down")}
    for t, what, *at, yaw, tilt, roll, down in rows:
        out["grip"].append((t, spade_at(at, yaw, tilt, roll)[0] if what == "e" else at))
        for n, v in (("yaw", yaw), ("tilt", tilt), ("roll", roll), ("down", down)):
            out[n].append((t, v))
    return out


def body(k: Keys, t: float) -> dict:
    return {"hips": k("hips", t), "pelvis": k("pelvis", t), "chest": k("chest", t), "head": k("head", t),
            "foot_l": (k("foot_l", t)[:3], k("foot_l", t)[3], k("foot_l", t)[4], k("foot_l", t)[5] if len(k("foot_l", t)) > 5 else 0),
            "foot_r": (k("foot_r", t)[:3], k("foot_r", t)[3], k("foot_r", t)[4], k("foot_r", t)[5] if len(k("foot_r", t)) > 5 else 0)}


# ------------------------------------------------------------------------------------------------------------ with the spade
DIG_S = 3.2
# from when to when there is earth on the blade (seconds), where it falls (before a film man; on the heap, or into the pit) and how long it flies
EARTH = {"Dig": ([1.35, 2.32], [1.45, .40, 1.35, .42]), "Dig_In_Pit": ([1.25, 2.38], [1.40, 1.95, .55, .52]), "Fill_In": ([.78, 1.62], [1.20, -.25, 1.60, .52])}


def dig_keys() -> Keys:
    T, x, z = DIG_S, -.04, .67
    return Keys(T, True, **way(
        (0, "e", x, .13, z - .01, 0, 10, 0, .20), (.11, "e", x, -.045, z, 0, 8, 0, .20), (.44, "e", x, -.05, z, 0, 8, 0, .20), (.56, "e", x, -.085, z, 0, 10, 0, .20), (.68, "e", x, -.125, z, 0, 12, 0, .20),
        (.76, "e", x, -.13, z, 0, 12, 0, .20), (.94, "e", x, -.245, z + .01, 0, 15, 0, .20), (1.08, "e", x, -.25, z + .015, 0, 17, 0, .20), (1.24, "e", x, -.24, z + .05, 0, 27, 0, .24), (1.40, "g", -.05, .74, .19, 0, 38, 0, .28),
        (1.54, "g", -.07, .77, .19, 0, 45, 0, .36), (1.74, "g", -.13, .80, .19, 4, 56, 0, .42), (1.96, "g", -.20, .90, .15, 9, 69, 0, .48), (2.14, "g", -.21, .95, .12, 4, 74, 4, .48), (2.30, "g", -.16, .99, .20, 28, 78, -8, .48),
        (2.41, "g", -.08, 1.02, .25, 58, 81, -38, .47), (2.52, "g", -.01, 1.04, .28, 80, 81, -60, .46), (2.66, "g", .0, 1.03, .28, 84, 76, -56, .46), (2.90, "g", -.06, 1.06, .34, 42, 48, -22, .38), (3.10, "g", -.04, 1.20, .44, 6, 18, -2, .22)),
             hips=[(0, (.00, .895, .00)), (.11, (.00, .865, .04)), (.30, (.055, .885, .04)), (.44, (.05, .905, .08)), (.56, (.035, .905, .12)), (.68, (.03, .885, .125)), (.76, (.03, .89, .12)), (.94, (.02, .83, .11)),
                   (1.10, (.02, .82, .05)), (1.26, (.00, .79, -.08)), (1.44, (-.01, .735, -.20)), (1.56, (-.01, .725, -.20)), (1.74, (.01, .755, -.15)), (1.96, (.02, .855, -.09)), (2.14, (.0, .88, -.07)), (2.41, (.05, .885, .0)), (2.60, (.06, .885, .01)), (2.90, (.02, .90, .0))],
             pelvis=[(0, (10, 0, 0)), (.11, (14, 0, 0)), (.44, (10, 3, -3)), (.68, (13, 0, 0)), (.94, (18, 0, 1)), (1.10, (18, 0, 0)), (1.44, (30, -2, 0)), (1.60, (36, 0, 0)), (1.74, (32, 0, 0)), (1.96, (18, -4, 0)), (2.14, (12, -8, 0)), (2.41, (10, 14, 1)), (2.60, (10, 20, 1)), (2.90, (10, 8, 0))],
             chest=[(0, (20, -2, 0)), (.11, (30, -2, 0)), (.44, (24, 0, -2)), (.68, (28, -2, 0)), (.76, (27, -2, 0)), (.94, (36, -2, 0)), (1.10, (35, 0, 0)), (1.28, (38, -4, 0)), (1.44, (44, -4, 0)), (1.60, (52, 0, 0)), (1.74, (48, 2, 0)), (1.96, (30, -6, 0)), (2.14, (22, -16, 0)), (2.41, (20, 22, 3)), (2.60, (20, 32, 4)), (2.90, (20, 14, 0))],
             head=[(0, (30, -2, 0)), (.11, (36, -2, 0)), (.44, (38, -2, 0)), (.94, (44, -2, 0)), (1.44, (42, 0, 0)), (1.74, (46, 2, 0)), (2.10, (34, 2, 0)), (2.36, (24, 40, 2)), (2.62, (24, 54, 2)), (2.86, (30, 26, 0))],
             foot_l=[(0, (.15, SOLE, .10, 14, 0))], foot_r=[(0, (-.14, SOLE, -.17, 16, 0))])


def dig() -> tuple[list, list, float, dict]:
    """Above ground. The edge goes in at BITE before him; the foot drives the blade down in two shoves, he hangs back on the grip until the sod breaks
    loose, slides the left hand down, lifts from the knees and throws to his left."""
    T, k = DIG_S, dig_keys()
    poses, spades = [], []
    for i in range(round(T * HZ)):
        t = i / HZ
        s, p = Spade(k, t), body(k, t)
        on = float(soft((t - .14) / .28) * (1 - soft((t - .98) / .28)))        # the right foot: to the blade's shoulder, down with it, and back
        home, up = np.array([-.14, SOLE, -.17]), s.tread() + [-.012, SOLE + .004, -.075]
        lift = .10 * bell(t, .14, .42) + .12 * bell(t, .98, 1.26)
        at = home + (up - home) * on + [0, lift, 0]
        p["foot_r"] = (at, 16 - 10 * on, 10 * on + 34 * bell(t, .12, .40) + 16 * bell(t, .98, 1.26) + 9 * bell(t, 2.2, 2.95), 0)
        if on < .001:
            p["foot_r"] = (home + [0, .018 * bell(t, 2.2, 2.95), .012 * bell(t, 2.2, 2.95)], 16, 9 * bell(t, 2.2, 2.95), 0)
        p |= s.holds()
        p["elbow_r"], p["elbow_l"] = (-.8, -.5, -.6), (.8, -.6, -.3)
        poses.append(p)
        spades.append(s)
    return poses, spades, T, {"bite": .50, "throw": EARTH["Dig"][0][1]}


PIT_S = 3.4


def pit_keys() -> Keys:
    T, x, z = PIT_S, -.05, .58
    return Keys(T, True, **way(
        (0, "e", x, .10, z, 0, 6, 0, .18), (.12, "e", x, -.04, z, 0, 5, 0, .18), (.42, "e", x, -.045, z, 0, 5, 0, .18), (.54, "e", x, -.08, z, 0, 6, 0, .18), (.64, "e", x, -.095, z, 0, 7, 0, .18), (.80, "e", x, -.18, z, 0, 10, 0, .18),
        (.94, "e", x, -.185, z + .01, 0, 13, 0, .18), (1.10, "e", x, -.17, z + .04, 0, 26, 0, .24), (1.24, "g", x, .76, .19, 0, 37, 0, .30), (1.42, "g", -.07, .78, .19, 0, 45, 0, .37), (1.60, "g", -.12, .82, .19, 3, 56, 0, .44),
        (1.84, "g", -.18, .92, .16, 6, 69, 0, .48), (2.02, "g", -.19, .94, .14, 2, 73, 0, .50), (2.16, "g", -.15, .98, .19, 14, 92, 0, .50), (2.30, "g", -.09, 1.04, .24, 26, 116, -6, .50), (2.46, "g", -.04, 1.12, .27, 52, 134, -24, .50),
        (2.58, "g", -.01, 1.16, .27, 68, 138, -46, .50), (2.72, "g", -.01, 1.15, .27, 66, 134, -42, .50), (2.86, "g", -.06, 1.10, .28, 24, 116, -12, .48), (3.02, "g", -.06, 1.08, .34, 8, 70, 0, .40), (3.20, "g", x, 1.18, .44, 1, 26, 0, .24)),
             hips=[(0, (.0, .895, -.02)), (.12, (.0, .86, .02)), (.28, (.05, .885, .02)), (.42, (.045, .905, .04)), (.54, (.03, .905, .07)), (.64, (.03, .885, .07)), (.80, (.02, .835, .06)), (.96, (.02, .82, .02)), (1.12, (.0, .79, -.09)), (1.28, (-.01, .735, -.19)),
                   (1.44, (-.01, .725, -.19)), (1.62, (.01, .755, -.15)), (1.86, (.02, .85, -.09)), (2.04, (.0, .855, -.08)), (2.18, (.01, .875, -.05)), (2.32, (.03, .905, -.02)), (2.46, (.05, .925, .0)), (2.62, (.06, .92, .0)), (2.92, (.03, .90, -.02))],
             pelvis=[(0, (10, 0, 0)), (.12, (14, 0, 0)), (.42, (10, 3, -3)), (.80, (17, 0, 0)), (.96, (18, 0, 0)), (1.28, (30, 0, 0)), (1.44, (35, 0, 0)), (1.62, (31, 0, 0)), (1.86, (18, -4, 0)), (2.04, (13, -8, 0)), (2.32, (5, 6, 0)), (2.46, (1, 14, 0)), (2.62, (1, 18, 0)), (2.92, (6, 8, 0))],
             chest=[(0, (20, 0, 0)), (.12, (28, 0, 0)), (.42, (24, 0, -2)), (.64, (27, 0, 0)), (.80, (35, 0, 0)), (.96, (35, 0, 0)), (1.28, (43, -2, 0)), (1.44, (51, 0, 0)), (1.62, (46, 0, 0)), (1.86, (30, -8, 0)), (2.04, (21, -14, 0)), (2.32, (10, 10, 3)), (2.46, (2, 24, 6)), (2.62, (1, 30, 6)), (2.92, (10, 14, 2))],
             head=[(0, (30, 0, 0)), (.42, (38, 0, 0)), (.80, (44, 0, 0)), (1.44, (46, 0, 0)), (1.86, (34, 0, 0)), (2.10, (20, 14, 0)), (2.40, (-8, 40, 0)), (2.62, (-10, 48, 0)), (2.92, (14, 24, 0))],
             foot_l=[(0, (.16, SOLE, .06, 16, 0))], foot_r=[(0, (-.15, SOLE, -.18, 18, 0))])


def dig_in_pit() -> tuple[list, list, float, dict]:
    """Down in the pit, which is a metre wide: short stabs close before his feet, and the earth goes up over the rim on his left, both arms high. The
    edge stays inside x .42 until it is over 1.6 m."""
    T, k = PIT_S, pit_keys()
    poses, spades = [], []
    home = np.array([-.15, SOLE, -.18])
    for i in range(round(T * HZ)):
        t = i / HZ
        s, p = Spade(k, t), body(k, t)
        on = float(soft((t - .14) / .26) * (1 - soft((t - .84) / .26)))
        at = home + (s.tread() + [-.012, SOLE + .004, -.075] - home) * on + [0, .10 * bell(t, .14, .40) + .10 * bell(t, .84, 1.10), 0]
        p["foot_r"] = (at, 18 - 12 * on, 10 * on + 34 * bell(t, .12, .38) + 16 * bell(t, .84, 1.10), 0)
        if on < .001:
            p["foot_r"] = (home + [0, .05 * bell(t, 2.12, 2.95), .03 * bell(t, 2.12, 2.95)], 18, 24 * bell(t, 2.12, 2.95), 0)       # up on its toes as he throws
        p |= s.holds()
        p["elbow_r"], p["elbow_l"] = (-.8, -.5, -.6), (.8, -.6, -.2)
        poses.append(p)
        spades.append(s)
    return poses, spades, T, {"bite": .48, "throw": EARTH["Dig_In_Pit"][0][1]}


LEAN_S = 9.0


def dig_lean() -> tuple[list, list, float, dict]:
    """He rests: the spade stands in the earth, both hands lie one over the other on its grip, his weight hangs on them. He breathes hard, looks into
    the pit and over the graves."""
    T = LEAN_S
    w = lambda t, n, at=0.0: float(np.sin(2 * np.pi * (n * t / T + at)))
    poses, spades = [], []
    k = Keys(T, True, **way((0, "e", -.02, -.10, .40, 4, -3, 0, 0)),
             head=[(0, (34, 0, 2)), (1.6, (36, -4, 2)), (2.6, (12, 18, 0)), (4.0, (8, 28, 0)), (4.9, (10, 6, 0)), (5.8, (14, -20, -2)), (6.9, (30, -6, 0)), (8.0, (36, 0, 2))],
             weight=[(0, 0.0), (4.4, 0.0), (5.4, 1.0), (7.6, 1.0), (8.6, 0.0)])
    for i in range(round(T * HZ)):
        t = i / HZ
        b, side = breath(t, T / 4), k("weight", t)
        s = Spade(k, t)
        s.grip = s.grip + [.004 * w(t, 1), -.004 * (1 - b), .004 * w(t, 2, .2)]
        p = {"hips": (.050 - .030 * side + .004 * w(t, 2), .905 + .005 * side - .004 * (1 - b), -.075 + .006 * side), "pelvis": (13, 3 - 2 * side, 3.5 - 4.0 * side), "chest": (27 - 2.6 * b, 1 - 2 * side, -2 + 2 * side + .5 * w(t, 2)),
             "head": k("head", t) + [-1.5 * b, 0, 0], "foot_l": ((.12, SOLE, .02), 16, 0), "foot_r": ((-.17, SOLE + .012 * (1 - side), .10), 22, 5 * (1 - side)), "shoulder_l": (8 + 3.5 * b, 14), "shoulder_r": (8 + 3.5 * b, 16),
             "hold_r": (s.grip, s.R[:, 0], 1, HOOK, s.R[:, 1]), "hold_l": (s.grip + s.R @ np.array([.022, .040, .012]), unit(s.R @ np.array([1, 0, .35])), -1, HOOK, s.R[:, 1]), "elbow_r": (-1, -.35, -.25), "elbow_l": (1, -.35, -.25)}
        poses.append(p)
        spades.append(s)
    return poses, spades, T, {}


FILL_S = 2.8


def fill_in() -> tuple[list, list, float, dict]:
    """At the end of the heap, the pit on his left: he drives the spade level into the heap before him and throws over into the pit."""
    T = FILL_S
    k = Keys(T, True, **way(
        (0, "g", -.06, 1.00, .28, -6, 48, 0, .40), (.16, "g", -.05, .90, .28, -12, 55, 0, .38), (.40, "g", -.05, .78, .44, -14, 57, 0, .34), (.54, "g", -.05, .77, .49, -14, 58, 0, .34), (.62, "g", -.05, .77, .50, -14, 59, 0, .34),
        (.86, "g", -.10, .79, .36, -10, 66, 0, .38), (1.12, "g", -.17, .87, .24, -6, 72, 0, .44), (1.32, "g", -.19, .93, .20, -6, 75, 0, .46), (1.52, "g", -.15, .96, .23, 10, 77, 0, .46), (1.68, "g", -.08, .99, .27, 32, 78, -10, .46),
        (1.80, "g", -.02, 1.01, .30, 52, 80, -32, .46), (1.92, "g", .02, 1.03, .30, 70, 81, -48, .46), (2.04, "g", .02, 1.02, .29, 73, 77, -44, .46), (2.30, "g", -.03, 1.01, .31, 40, 62, -18, .44), (2.58, "g", -.06, 1.01, .30, 6, 50, -2, .42)),
             hips=[(0, (-.01, .88, -.05)), (.16, (.02, .845, .0)), (.40, (.05, .80, .10)), (.56, (.055, .785, .14)), (.70, (.05, .76, .11)), (.90, (.03, .765, .03)), (1.14, (.0, .83, -.06)), (1.32, (-.01, .86, -.06)), (1.56, (.0, .885, -.02)), (1.80, (.04, .885, .02)), (2.04, (.06, .88, .02)), (2.40, (.02, .885, -.03))],
             pelvis=[(0, (15, 0, 0)), (.40, (24, -4, 0)), (.62, (28, -5, 0)), (.90, (30, -4, 0)), (1.20, (17, -6, 0)), (1.40, (13, -6, 0)), (1.68, (11, 6, 0)), (1.92, (10, 18, 0)), (2.10, (10, 20, 0)), (2.45, (12, 8, 0))],
             chest=[(0, (28, 0, 0)), (.40, (40, -6, 0)), (.62, (46, -7, 0)), (.90, (47, -6, 0)), (1.20, (29, -10, 0)), (1.40, (24, -12, 0)), (1.68, (21, 10, 0)), (1.92, (18, 30, 3)), (2.10, (18, 34, 3)), (2.45, (23, 12, 0))],
             head=[(0, (34, -4, 0)), (.62, (42, -10, 0)), (1.20, (34, -8, 0)), (1.60, (28, 20, 0)), (1.92, (26, 46, 0)), (2.15, (28, 46, 0)), (2.50, (32, 10, 0))],
             foot_l=[(0, (.17, SOLE, .20, 14, 0))], foot_r=[(0, (-.16, SOLE, -.20, 24, 0))])
    poses, spades = [], []
    for i in range(round(T * HZ)):
        t = i / HZ
        s, p = Spade(k, t), body(k, t)
        up = bell(t, .14, .95)                              # the heel of the hind foot, as he leans into it
        p["foot_r"] = ((-.16, SOLE + .055 * up, -.20 + .035 * up), 24, 26 * up, 0)
        p |= s.holds()
        p["elbow_r"], p["elbow_l"] = (-.8, -.4, -.7), (.8, -.7, -.2)
        poses.append(p)
        spades.append(s)
    return poses, spades, T, {"bite": .40, "throw": EARTH["Fill_In"][0][1]}


CLIMB_S, CLIMB_M, CLIMB_ON = 4.4, 1.5, 1.05


def pit_climb_out() -> tuple[list, list, float, dict, np.ndarray]:
    """He lays the spade over the edge before him, crouches, springs and presses himself up on it, brings a knee and a foot over the rim, and stands up
    CLIMB_ON metres ahead, CLIMB_M higher. All of it is keyed where it is; `root` says where the body has got to."""
    T, G = CLIMB_S, CLIMB_M
    lying = np.stack([np.cross([-1, 0, 0], [0, 1.0, 0]), [-1, 0, 0], [0, 1.0, 0]], 1).astype(float)      # the shaft across, the blade on his left
    k = Keys(T, False, down=[(0, .20), (.50, .62), (2.60, .62), (3.60, .20), (T, .20)],
             hips=[(0, (0, .90, -.06)), (.45, (0, .92, -.05)), (.80, (0, .90, -.02)), (1.15, (0, .73, .00)), (1.32, (0, .84, .04)), (1.52, (0, 1.22, .13)), (1.72, (.01, 1.60, .20)), (1.90, (.03, 1.70, .23)), (2.20, (.05, 1.80, .30)), (2.48, (.03, 1.92, .42)),
                   (2.80, (-.03, 2.02, .62)), (3.10, (-.04, 2.10, .80)), (3.40, (-.01, 2.16, .94)), (3.80, (0, 2.36, 1.00)), (4.1, (0, 2.41, 1.00)), (T, (0, 2.41, .99))],
             pelvis=[(0, (6, 0, 0)), (.80, (8, 0, 0)), (1.15, (18, 0, 0)), (1.52, (14, 0, 0)), (1.80, (28, 0, 0)), (2.20, (52, -4, 10)), (2.48, (56, -4, 8)), (2.90, (50, 0, 0)), (3.40, (40, 0, 0)), (3.85, (16, 0, 0)), (T, (8, 0, 0))],
             chest=[(0, (12, 0, 0)), (.45, (2, 0, 0)), (.80, (4, 0, 0)), (1.15, (14, 0, 0)), (1.52, (16, 0, 0)), (1.80, (36, 0, 0)), (2.20, (62, 0, 0)), (2.48, (66, 0, 0)), (2.90, (62, 0, 0)), (3.40, (56, 0, 0)), (3.85, (28, 0, 0)), (T, (14, 0, 0))],
             head=[(0, (14, 0, 0)), (.45, (-14, 0, 0)), (1.15, (-12, 0, 0)), (1.80, (14, 0, 0)), (2.48, (34, 0, 0)), (3.40, (30, 0, 0)), (T, (12, 0, 0))],
             foot_l=[(0, (.13, SOLE, .02, 10, 0, 0)), (1.20, (.13, SOLE, .02, 10, 0, 0)), (1.34, (.13, SOLE + .08, .03, 10, 36, 0)), (1.56, (.14, .46, .10, 8, 40, 0)), (1.72, (.14, .74, .20, 6, 10, 0)), (2.30, (.14, .80, .20, 6, 16, 0)), (2.52, (.15, 1.02, .16, 8, 50, 0)),
                     (2.80, (.17, 1.52, .26, 10, 62, 0)), (3.05, (.16, G + .20, .70, 12, 24, 0)), (3.22, (.14, G + SOLE, 1.08, 12, 0, 0)), (T, (.14, G + SOLE, 1.08, 12, 0, 0))],
             foot_r=[(0, (-.14, SOLE, -.10, 12, 0, 0)), (1.24, (-.14, SOLE, -.10, 12, 0, 0)), (1.40, (-.14, SOLE + .12, -.06, 12, 40, 0)), (1.72, (-.15, .82, .02, 12, 46, 0)), (1.96, (-.22, 1.22, .06, 18, 40, 0)), (2.18, (-.27, G + .20, .30, 24, 26, 0)), (2.36, (-.26, G + SOLE + .02, .54, 22, 4, 0)), (2.44, (-.26, G + SOLE, .55, 22, 0, 0)),
                     (3.30, (-.26, G + SOLE, .55, 22, 0, 0)), (3.44, (-.21, G + SOLE + .07, .72, 18, 24, 0)), (3.62, (-.14, G + SOLE, .92, 14, 0, 0)), (T, (-.14, G + SOLE, .92, 14, 0, 0))])
    risen = Keys(T, False, up=[(0, 0.0), (1.15, 0.0), (1.45, .30), (1.80, .80), (2.40, 1.18), (2.90, G), (T, G)], on=[(0, 0.0), (1.2, 0.0), (1.8, .22), (2.4, .44), (3.0, .82), (3.5, CLIMB_ON), (T, CLIMB_ON)])
    first = SimpleNamespace(**dict(zip(("grip", "R"), spade_at((-.05, .10, .58), 0, 6, 0))))
    stand = spade_at((-.04, G + .13, CLIMB_ON + .66), 0, 10, 0)
    laid = np.array([-.37, G + .085, .68])
    poses, spades, root = [], [], []
    from scipy.spatial.transform import Rotation, Slerp
    turn = Slerp([0, 1, 2], Rotation.from_matrix([first.R, lying, stand[1]]))
    for i in range(round(T * HZ) + 1):
        t = i / HZ
        a, b = float(soft((t - .05) / .60)), float(soft((t - 2.65) / 1.15))
        s = Spade.__new__(Spade)
        s.R, s.down = turn(a + b).as_matrix(), k("down", t)
        s.grip = (first.grip + (laid - first.grip) * a + [0, .16 * bell(t, .05, .65), -.05 * bell(t, .05, .65)]) if b == 0 else laid + (stand[0] - laid) * b + [0, .05 * bell(t, 2.65, 3.8), .30 * bell(t, 2.65, 3.8)]
        p = body(k, t)
        p["hold_r"], p["hold_l"] = (s.at(.05 + .09 * a * (1 - b)), s.R[:, 1], -1, FIST, s.R[:, 0]), (s.at(s.down), s.R[:, 1], 1, FIST, s.R[:, 0])
        p["elbow_r"], p["elbow_l"] = (-.8, -.3, -.7), (.8, -.3, -.7)
        poses.append(p)
        spades.append(s)
        root.append([0, risen("up", t), risen("on", t)])
    return poses, spades, T, {"out": 2.44}, np.array(root)


STEP_S, STEP_M, STEP_ON, RIM_M = 3.6, .50, 1.34, .10       # how long, how deep, how far on; the crumbs he stands on at the edge, which is .62 m ahead of him
LANDS, STANDS = 1.86, 2.50                                 # the right foot is on the floor, the left one too


def pit_step_down(M: Man) -> tuple[list, list, float, dict, np.ndarray, list]:
    """From the end of the pit down into it, STEP_M deep and STEP_ON metres on: he treads on the rim with the left foot, lets the spade down before him,
    sinks on the left knee until the blade and then the right foot are on the floor, drops the last hand's breadth into both and brings the other
    leg after. Begins as Dig does and ends as Dig_In_Pit begins. All of it is keyed where it is; `root` says where the body has got to."""
    T, D, on, sole = STEP_S, STEP_M, STEP_ON, SOLE + BALL[1]
    first, last = (M.settle(make()[0], True, name)[0] for name, make in (("Dig", dig), ("Dig_In_Pit", dig_in_pit)))
    down = lambda q: np.asarray(q, float) + [0, -D, on]
    ball = lambda foot, m: np.array(foot[0]) + about(Y, m * foot[1]) @ BALL
    a, b = Spade(dig_keys(), 0), Spade(pit_keys(), 0)
    tip = lambda s: s.at(EDGE)
    k = Keys(T, False, **way(
        (0, "e", *tip(a), 0, 10, 0, .20), (.24, "e", -.03, .21, .76, 0, 8, 0, .19), (.48, "e", -.01, .21, .92, 0, 6, 0, .16), (.74, "e", .02, .10, 1.10, 0, 9, 0, .13), (1.04, "e", .03, -.06, 1.24, 0, 13, 0, .12),
        (1.32, "e", .04, -.27, 1.35, 0, 16, 0, .12), (1.58, "e", .04, -D - .01, 1.41, 0, 17, 0, .12), (1.70, "e", .04, -D - .05, 1.415, 0, 16, 0, .12), (LANDS, "e", .04, -D - .06, 1.42, 0, 13, 0, .12), (2.10, "e", .04, -D - .06, 1.42, 0, 8, 0, .12),
        (2.26, "e", .035, -D + .02, 1.45, 0, 6, 0, .13), (2.52, "e", .01, -.33, 1.68, 0, 8, 0, .16), (2.86, "e", -.04, -.36, 1.88, 0, 8, 0, .18), (3.20, "e", -.05, -D + .10, 1.915, 0, 6.5, 0, .18), (T, "e", *down(tip(b)), 0, 6, 0, .18)),
             hips=[(0, first["hips"]), (.28, (-.055, .885, .04)), (.54, (-.005, .925, .15)), (.80, (.065, .965, .30)), (.98, (.088, .955, .39)), (1.16, (.085, .895, .48)), (1.36, (.065, .775, .61)), (1.56, (.045, .640, .735)), (1.72, (.025, .550, .815)),
                   (LANDS, (.005, .455, .865)), (1.99, (-.035, .360, .905)), (2.08, (-.050, .338, .94)), (2.28, (-.045, .355, 1.05)), (STANDS, (.00, .365, 1.17)), (2.76, (.05, .375, 1.26)), (3.02, (.035, .385, 1.31)), (T, down(last["hips"]))],
             pelvis=[(0, first["pelvis"]), (.30, (9, -3, 2)), (.80, (14, -5, -2)), (1.16, (22, 4, -4)), (1.56, (30, 10, -8)), (1.76, (31, 9, -8)), (2.02, (30, 2, 1)), (2.30, (20, -6, 3)), (2.60, (12, -8, 0)), (3.0, (10, -2, 0)), (T, last["pelvis"])],
             chest=[(0, first["chest"]), (.30, (24, -3, 1)), (.80, (36, -4, 0)), (1.16, (46, 0, 0)), (1.56, (52, 0, 0)), (1.76, (48, -2, 0)), (2.05, (50, -2, 0)), (2.34, (38, 2, 0)), (2.70, (27, 4, 0)), (3.1, (21, 0, 0)), (T, last["chest"])],
             head=[(0, first["head"]), (.35, (44, 0, 0)), (.95, (56, -3, 0)), (1.56, (58, -3, 0)), (2.00, (48, 0, 0)), (2.4, (36, 4, 0)), (3.0, (30, 0, 0)), (T, last["head"])],
             # balls of the feet: x y z, toes out, heel up, toes bent down
             foot_l=[(0, (*ball(first["foot_l"], 1), 14, 0, 0)), (.06, (*ball(first["foot_l"], 1), 14, 4, 0)), (.16, (.15, sole + .05, .29, 13, 20, 12)), (.32, (.14, sole + .20, .42, 12, 8, 0)), (.44, (.13, sole + RIM_M + .04, .515, 12, -3, 0)), (.50, (.13, sole + RIM_M, .525, 12, 0, 0)),
                     (1.02, (.13, sole + RIM_M, .525, 12, 0, 0)), (1.20, (.13, sole + RIM_M, .525, 12, 14, 0)), (1.42, (.13, sole + RIM_M, .525, 12, 40, 0)), (1.60, (.13, sole + RIM_M, .53, 12, 64, 6)), (1.68, (.13, sole + RIM_M + .01, .545, 12, 72, 24)),
                     (1.76, (.13, .115, .60, 11, 77, 52)), (1.84, (.135, .02, .672, 11, 79, 66)), (1.96, (.14, -.15, .75, 12, 74, 60)), (2.10, (.15, -.29, .89, 13, 62, 46)), (2.24, (.155, -.385, 1.11, 14, 42, 24)), (2.38, (.16, -.435, 1.36, 16, 12, -4)),
                     (STANDS, (*down(ball(last["foot_l"], 1)), 16, 0, 0)), (T, (*down(ball(last["foot_l"], 1)), 16, 0, 0))],
             foot_r=[(0, (*ball(first["foot_r"], -1), 16, 0, 0)), (.54, (*ball(first["foot_r"], -1), 16, 0, 0)), (.72, (*ball(first["foot_r"], -1), 16, 24, 0)), (.88, (-.17, sole + .015, -.01, 15, 50, 18)), (1.02, (-.15, .19, .16, 12, 48, 30)), (1.16, (-.13, .28, .45, 10, 24, 8)),
                     (1.30, (-.13, .24, .73, 10, 6, -6)), (1.46, (-.13, .05, .95, 10, 8, 0)), (1.64, (-.13, -.21, 1.065, 10, 18, 14)), (LANDS, (-.13, -D + sole, 1.09, 11, 22, 0)), (1.97, (-.13, -D + sole, 1.09, 11, 3, 0)), (2.04, (-.13, -D + sole, 1.09, 11, 0, 0)), (2.52, (-.13, -D + sole, 1.09, 11, 0, 0)),
                     (2.70, (-.13, -D + sole, 1.09, 11, 30, 0)), (2.76, (-.13, -D + sole + .01, 1.10, 12, 36, 10)), (2.90, (-.14, -D + sole + .055, 1.23, 15, 22, 8)), (3.04, (*down(ball(last["foot_r"], -1)), 18, 0, 0)), (T, (*down(ball(last["foot_r"], -1)), 18, 0, 0))])
    risen = Keys(T, False, up=[(0, 0.0), (.95, 0.0), (1.30, -.17), (1.60, -.38), (LANDS, -D), (T, -D)], on=[(0, 0.0), (.30, .05), (.80, .27), (1.16, .47), (1.56, .73), (LANDS, .87), (2.28, 1.07), (STANDS, 1.19), (2.8, 1.29), (3.2, on), (T, on)])
    share = Keys(T, False, l=[(0, 0.0), (1.60, 0.0), (1.80, .15), (2.10, .75), (2.36, 1.0), (T, 1.0)], r=[(0, 0.0), (1.12, 0.0), (1.34, .28), (LANDS, 1.0), (T, 1.0)], s=[(0, 0.0), (.62, 0.0), (1.10, .40), (1.56, 1.0), (T, 1.0)])      # of the pit's depth, that foot or blade is down
    poses, spades, root, lags = [], [], [], []
    for i in range(round(T * HZ) + 1):
        t = i / HZ
        s, p = Spade(k, t), {"hips": k("hips", t), "pelvis": k("pelvis", t), "chest": k("chest", t), "head": k("head", t)}
        for side, m in (("l", 1), ("r", -1)):
            *at, out, heel, toe = k("foot_" + side, t)
            p["foot_" + side] = (on_ball(at, m * out, heel), out, heel, toe)
        p |= s.holds()
        p["elbow_r"], p["elbow_l"] = (-.8, -.5, -.6), (.8, -.6, -.3 + .1 * float(soft(t / T)))
        for q, w in ((first, 1 - float(soft(t / .30))), (last, float(soft((t - T + .35) / .35)))):
            for n in ("shoulder_l", "shoulder_r"):         # what the clips before and after gave way by
                p[n] = np.array(p.get(n, (0, 0)), float) + np.array(q.get(n, (0, 0)), float) * w
        poses.append(p)
        spades.append(s)
        root.append([0, risen("up", t), risen("on", t)])
        lags.append(lag(np.array([0, -D, on]) * share(n, t) - root[-1] for n in "lrs"))
    return poses, spades, T, {"foot_down": LANDS, "in": STANDS}, np.array(root), lags, (first, last)


def pinned(poses: list, ends: tuple) -> list:
    """The same poses, brought in the first and the last fifth of a second to what the clips before and after are."""
    first, last = ends
    for i, p in enumerate(poses):
        for q, w, o in ((first, 1 - float(soft(i / 6)), np.zeros(3)), (last, float(soft((i - len(poses) + 7) / 6)), np.array([0, -STEP_M, STEP_ON]))):
            if w > 0:
                for n in ("hips", "pelvis", "chest", "head", "shoulder_l", "shoulder_r"):
                    p[n] = np.array(p[n], float) * (1 - w) + (np.array(q.get(n, (0, 0)), float) + (o if n == "hips" else 0)) * w
                for n in ("phi_l", "phi_r"):
                    p[n] += w * float((q[n] - p[n] + np.pi) % (2 * np.pi) - np.pi)
    return poses


def shouldered(M: Man) -> dict:
    """How he carries it from place to place: on the right shoulder, the blade behind him, the hand on the shaft before his breast. Against the chest."""
    p = {"hips": (0, .93, -.02), "pelvis": (0, 0, 0), "chest": (2, 0, 0), "head": (0, 0, 0), "foot_l": ((.11, SOLE, -.02), 8, 0), "foot_r": ((-.11, SOLE, -.02), 8, 0)}
    D, at = M.trunk_of(p)
    u = unit([.10, -.62, .80])                              # from the blade to the grip: down before him
    R = np.stack([unit(np.cross(u, [0, 1, 0])), u, np.cross(unit(np.cross(u, [0, 1, 0])), u)], 1)
    over = at["upperarm_r"] + [.055, .105, -.01]            # where the shaft lies, near the neck
    grip = over + u * .47
    p["hold_r"], p["elbow_r"] = (grip - u * .16, u, -1, FIST, X), (-.55, -.8, -.1)
    M.grips([p], False)
    D, at, _ = M.pose(p)
    chest = (at["spine_03"], D["spine_03"])
    hand = against(at["hand_r"], D["hand_r"], grip, R).tolist()
    return {"spade": even([against(grip, R, *chest)]), "hand_r": [hand + [1.0]], "hand_l": [[0, -.2, 0, 0, 0, 0, 1, 0.0]]}


def made_with_spade(M: Man, name: str, made: tuple) -> list[tuple]:
    """(name, clip, tables), and the same thrown to the other side where that is asked for."""
    poses, spades, T, marks, *way = made                   # `way`: root, lag, the poses before and after
    loops, root = not way, way[0] if way else None
    poses = M.settle(poses, loops, name)
    frames = M.frames(pinned(poses, way[2]) if len(way) > 2 else poses, loops)
    held = [(s.grip, s.R) for s in (spades + spades[:1] if loops else spades)]
    out = []
    for n in (name, name + "_R") if name in OTHER_SIDE else (name,):
        if n != name:
            frames, held = mirrored(frames), [(MIRROR @ g, MIRROR @ R @ MIRROR) for g, R in held]
        table = {"spade": even([rigid(g - (0 if root is None else root[i]), R) for i, (g, R) in enumerate(held)])}
        for side in "rl":
            table["hand_" + side] = [r + [1.0] for r in even([against(at["hand_" + side], D["hand_" + side], g, R) for (D, at), (g, R) in zip(frames, held)])]
        if name in EARTH:
            on, (x, y, z, flies) = EARTH[name]
            table["earth"], table["lands"] = [on], [[x if n == name else -x, y, z, flies]]
        if len(way) > 1:
            table["lag"] = way[1] if n == name else [[*r[3:6], *r[:3], *r[6:]] for r in way[1]]
        if root is not None:
            table["root"] = [[*np.round(r, 4).tolist(), 0.0] for r in root]
        out.append((n, M.clip(frames, T, loops, marks, root), table))
    return out


OTHER_SIDE = ("Dig", "Dig_In_Pit", "Fill_In", "Pit_Step_Down")               # also made as <clip>_R, thrown to his right: for the man at the other end
SOLO = {"Dig": dig, "Dig_In_Pit": dig_in_pit, "Dig_Lean": dig_lean, "Fill_In": fill_in, "Pit_Climb_Out": pit_climb_out, "Pit_Step_Down": pit_step_down}


def pair_facts(act: str, clips: dict, tables: dict) -> dict:
    """What a reader wants to know of a pair without its tables: where the two begin (x, z, turn in degrees; the middle of the dead is 0, 0, or the middle of the
    grave in Lower), how far apart they are, and, for the walk, how fast it goes."""
    head, feet = (tables[f"{act}_{end}"]["place"][0] for end in ("Head", "Feet"))
    out = {"head": head, "feet": feet, "distance": round(math.hypot(head[0] - feet[0], head[1] - feet[1]), 3), "length": clips[f"{act}_Head"]["length"]}
    out.update(clips[f"{act}_Head"].get("markers", {}))
    if act == "Carry":
        out["speed"] = burial_pairs.CARRY_MPS
    return out


def main() -> None:
    M = Man()
    asked = [a for a in sys.argv[1:] if not a.startswith("--")]
    data = json.loads(OUT.read_text(encoding="utf-8")) if OUT.exists() else {"clips": {}}
    data.pop("stand_in", None)
    clips, tables = data["clips"], data.setdefault("tables", {})
    for name, make in SOLO.items():
        if not asked or name in asked:
            for n, clip, table in made_with_spade(M, name, make(M) if name == "Pit_Step_Down" else make()):
                clips[n], tables[n] = clip, table
    for name, act in burial_pairs.ACTS.items():
        if not asked or name in asked:
            for n, clip, table in act(M):
                clips[n], tables[n] = clip, table
    tables["Spade_Shouldered"] = shouldered(M)
    data["pairs"] = {act: pair_facts(act, clips, tables) for act in burial_pairs.ACTS}
    with open(OUT, "w", encoding="utf-8", newline="\n") as f:
        json.dump(data, f, separators=(",", ":"))
        f.write("\n")
    print("wrote", OUT.name, OUT.stat().st_size, "bytes")


if __name__ == "__main__":
    main()
