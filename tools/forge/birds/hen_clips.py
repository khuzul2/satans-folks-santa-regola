"""How hens move: the nodding walk, pecking, scratching with both feet in turn, running from a fright with beating wings, and sitting for the night."""
from __future__ import annotations

import math

import numpy as np

from clips import V, breathing, bump, looks, sin, step
from pose import Pose, Skeleton, blend, ease


def of(r: dict, sk: Skeleton) -> dict:
    m = r["gait"]
    low = r["neck"]["head"][2]

    def stand() -> Pose:
        return Pose()

    def idle(t):
        P = breathing(stand(), t, 4)
        P.look += looks(t, [(.07, 34, 2, 0), (.19, 62, -4, 12), (.31, -16, 6, 0), (.44, -50, 0, -14), (.58, -20, -14, 0), (.70, 24, 10, 0), (.84, 6, 0, 18), (.93, 0, 0, 0)], .014)
        P.head += V((.010 * math.sin(math.radians(P.look[0])), -.010 * bump(t, .30, .33, .58), .016 * bump(t, .30, .33, .58)))
        P.tail += 5 * bump(t, .58, .60, .66)
        P.droop = [3 * bump(t, .70, .73, .80)] * 2
        return P

    def nod(P, t, k=1.0):
        """The head stands still in the world while the body walks under it, then jumps forward."""
        u = (t * 2 + m.get("nod_at", .1)) % 1.0
        back = -m["nod"] * (u / .72 - .5) if u < .72 else m["nod"] * (ease(.72, 1.0, u) - .5)
        P.head += V((0, back * k, .006 * bump(u, .72, .86, 1.0) * k))
        P.look += V((0, -5 * bump(u, .72, .86, 1.0) * k, 0))

    def gait(t, stride, up, stand_share, sway=1.0):
        P = stand()
        for i in (0, 1):
            u = (t + .5 * i) % 1.0
            if u < stand_share:
                step(P, sk, i, stride * (.5 - u / stand_share), 0, 0)
            else:
                v = (u - stand_share) / (1 - stand_share)
                step(P, sk, i, stride * (-.5 + ease(0, 1, v)), up * math.sin(math.pi * v), -58 * math.sin(math.pi * min(v * 1.15, 1)))
        P.at += V((-.008 * sin(t) * sway, 0, .004 * sin(t, 2, .1)))
        P.roll, P.yaw = 4 * sin(t) * sway, 3 * sin(t, 1, .25) * sway
        return P

    def walk(t):
        P = gait(t, m["walk"], .046, .60)
        nod(P, t)
        P.tail_yaw = -4 * sin(t)
        return P

    def run(t):
        P = gait(t, m["run"], .070, .42, 1.6)
        P.pitch -= 10
        P.at += V((0, 0, -.012 + .010 * sin(t, 2, .2)))
        P.head += V((0, .030, -.022))
        nod(P, t, .45)
        P.droop, P.fold = [6 + 4 * sin(t, 2), 6 + 4 * sin(t, 2, .5)], [.93, .93]
        P.fan = .3
        return P

    def flutter(t):
        """Running on the toes with the wings going: one loop is one stride and two and a half beats of the wings would jar, so it is two."""
        P = run(t)
        for i in (0, 1):
            a = 2 * math.pi * (2 * t + .03 * i)
            P.flap[i] = 30 + 46 * math.cos(a)
            P.fold[i] = .14 + .30 * max(-math.sin(a), 0)
            P.hand[i] = -18 * max(-math.sin(a), 0) + 10 * max(math.sin(a), 0)
            P.droop[i] = 0
        P.at += V((0, 0, .016))
        P.pitch += 12
        P.fan = .8
        P.jaw = 15
        return P

    def down(P, q, stab=0.0):
        P.pitch -= 34 * q
        P.at += V((0, -.004 * q, -.016 * q))
        P.look += V((0, -64 * q, 0))
        P.head += V((0, (.040 + .006 * stab) * q, -(low - .200) * .98 * q - .022 * stab))
        P.tail += 6 * q
        return P

    def peck(t):
        """Down, five quick stabs in two places, up with a look round."""
        P = breathing(stand(), t, 1)
        q = ease(.03, .15, t) * (1 - ease(.76, .88, t))
        stab = sum(bump(t, a, a + .018, a + .050) for a in (.16, .24, .31, .50, .58, .66))
        down(P, q, stab)
        side = bump(t, .38, .44, .74)
        P.head += V((.034 * side, 0, 0))
        P.look += V((14 * side, 0, 0))
        P.jaw = 12 * stab
        P.look += V((22 * bump(t, .88, .91, 1.0), 0, 0))
        return P

    def scratch(t):
        """Left, right, left through the leaves, a step back, and a look at what came up."""
        P = stand()
        q = .52 * ease(.02, .12, t) * (1 - ease(.86, .98, t)) + .48 * ease(.60, .68, t) * (1 - ease(.86, .96, t))
        down(P, q, bump(t, .70, .72, .76) + bump(t, .79, .81, .85))
        for i, a in ((0, .12), (1, .27), (0, .42)):
            u = float(np.clip((t - a) / .15, 0, 1))
            if 0 < u < 1:
                fwd = .055 * bump(u, .0, .30, .52) - .080 * bump(u, .40, .72, 1.0)
                step(P, sk, i, fwd, .044 * bump(u, .0, .22, .42) + .010 * bump(u, .5, .74, 1.0), -30 * bump(u, .30, .62, 1.0))
                P.roll += (7 if i == 0 else -7) * math.sin(math.pi * u)
                P.at += V(((-.014 if i == 0 else .014) * math.sin(math.pi * u), 0, 0))
        P.fan = .25 * q
        return P

    def preen(t):
        P = stand()
        q = ease(.03, .16, t) * (1 - ease(.84, .96, t))
        n = sin(t, 12) * bump(t, .2, .3, .8)
        P.look += V((118 * q + 6 * n, -34 * q + 6 * n, 22 * q))
        P.head += V((.070 * q, (-.060 + .006 * n) * q, (-.080 - .006 * n) * q))
        P.fold, P.droop = [1 - .08 * q, 1.0], [8 * q, 0.0]
        P.roll = -5 * q
        P.jaw = 8 * max(n, 0)
        return P

    def roost(t):
        """Sat down on her legs, the head drawn in, feathers full: how she spends the night."""
        P = stand()
        P.at = V((0, 0, -m["sit"] + .0016 * sin(t)))
        P.pitch = -8 + .8 * sin(t, 1, .1)
        P.head = V((0, -.030, -.052 - .0012 * sin(t)))
        P.look = V((4 * sin(t, 1, .3), -16, 0))
        P.droop = [2.5, 2.5]
        P.tail = -10
        return P

    def settle(t):
        return blend(stand(), roost(0.0), ease(.1, .9, t))

    return {"Idle": (165, True, idle), "Walk": (m.get("walk_frames", 20), True, walk), "Run": (m.get("run_frames", 11), True, run), "Flutter": (10, True, flutter),
            "Peck": (62, False, peck), "Scratch": (66, False, scratch), "Preen": (84, False, preen), "Roost": (110, True, roost), "Settle": (30, False, settle)}
