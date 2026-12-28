"""The clips of the carter's mare: an old horse that mostly stands, one hind leg resting, and does as little as she can."""
from __future__ import annotations

import math

import numpy as np

import motion
from clips import Clips, flick, pulse
from motion import Gait, Pose, bell, ease, mix

FPS = 30


class HorseClips(Clips):
    swing = {"Mane1": (6.0, .16, .30), "Mane2": (6.0, .16, .34), "Mane3": (6.5, .16, .34), "Forelock": (7.0, .18, .30),
             "TailHair1": (5.0, .16, .34), "TailHair2": (5.0, .15, .30), "TailHair3": (5.5, .15, .30)}
    hangs = {"Mane1": .55, "Mane2": .55, "Mane3": .55, "Forelock": .45}

    def __init__(self, A, solver: motion.Solver) -> None:
        self.A, self.S, self.r = A, solver, A.r
        self.m, self.k = A.r["motion"], A.r["motion"].get("size", 1.0)
        self.stand = self._stand()
        g, w = self.m["graze"], self.m["gaits"]["Walk"]
        self.graze = {0.0: self.S.mouth_to(self._low(), (g["at"], g["height"]), g["face"])}
        self.miss = self.S.last_miss
        self.list = {
            "Idle": (300, True, 0.0, self.idle), "Idle_Look": (180, True, 0.0, self.look), "Eat": (210, True, 0.0, self.eat),
            "Walk": (w["frames"], True, w["speed"], self.walk), "Snort": (54, False, 0.0, self.snort), "Hit": (30, False, 0.0, self.hit),
        }

    def _stand(self) -> Pose:
        """Square enough, one forefoot a little ahead."""
        P = Pose()
        P.leg["LF"].toe[:] = (0, .012, 0)
        P.leg["RF"].toe[:] = (0, -.020, 0)
        P.leg["LH"].toe[:] = (0, -.018, 0)
        P.leg["RH"].toe[:] = (0, .020, 0)
        for s in "LR":
            P.leg[s + "F"].blade = 40 * P.leg[s + "F"].toe[1]
        P.hip[2], P.chest[2] = -.004, -.003
        P.neck[:] = self.m["stand_neck"]
        P.head[0] = self.m["stand_head"]
        return P

    def _rest_leg(self, P: Pose, q: float) -> None:
        """The right hind leg off duty: the hoof on its tip, the hip on that side sunk."""
        L = P.leg["RH"]
        L.toe += np.array((.004, .036, 0)) * q
        L.hoof += 34 * q
        L.pastern += 13 * q
        P.hip += np.array((.013, 0, -.0065)) * q
        P.hip_roll += 4.2 * q
        P.hip_yaw += 1.2 * q

    def idle(self, t):
        """Half asleep: ten seconds of breath, an ear, the tail, the head sinking and caught again."""
        P, w = self.stand.copy(), 2 * math.pi / 10.0
        self._rest_leg(P, 1.0 + .05 * math.sin(w * t))
        P.hip[0] += .0022 * math.sin(w * t)
        P.chest[0] += .0030 * math.sin(w * t + .7)
        self._breathe(P, t, 3.3333, 2.2)
        P.chest[2] += .0008 * math.sin(2 * math.pi * t / 3.3333)
        doze = .5 - .5 * math.cos(w * t)                                       # deepest at five seconds
        caught = bell(t, 6.1, 6.5, 7.8)
        P.neck += np.array((-9 - 7 * doze, -4 - 3 * doze, 0)) + np.array((5, 3, 0)) * caught
        P.head[0] += 3 + 5 * doze - 5 * caught
        P.neck_yaw += 3.0 * math.sin(w * t - .6)
        P.head[2] += 2.0 * math.sin(w * t - 1.2)
        P.head[1] += 1.5 * math.sin(w * t + .5)
        P.jaw += 1.2 + 1.8 * doze + 1.0 * bell(t, 6.2, 6.7, 7.4) + .8 * math.sin(3 * w * t) * bell(t, 7.0, 8.0, 9.4)
        P.jaw_side += 3.0 * math.sin(2 * math.pi * (t - 7.0) / .8) * bell(t, 7.0, 7.8, 8.7)            # chews on nothing
        P.ear["L"] += np.array((-20 - 6 * doze + 22 * flick(t, 2.1) + 18 * flick(t, 2.5), -26 + 10 * caught + 18 * flick(t, 2.1)))
        P.ear["R"] += np.array((-14 - 8 * doze + 24 * flick(t, 8.2), -40 + 26 * caught + 20 * flick(t, 8.2)))
        P.tail += np.array((-3 + 9 * bell(t, 3.4, 3.7, 5.2), 15 * math.sin(2 * math.pi * (t - 3.4) / 1.1) * bell(t, 3.4, 3.9, 5.4) + 1.5 * math.sin(w * t)))
        P.lid = min(1.0, max(.34 + .30 * doze - .30 * caught, pulse(t, 1.2, .22), pulse(t, 4.6, .35), pulse(t, 7.9, .2)))
        return P

    def look(self, t):
        """Awake: something is there."""
        P, w = self.stand.copy(), 2 * math.pi / 6.0
        a = self.m["alert"]
        P.neck += np.array(a["neck"], float) + np.array((1.0 * math.sin(w * t), 0, 0))
        P.head[0] += a["head"] + 1.0 * math.sin(2 * w * t)
        P.chest[2] += .003
        yaw = 13 * ease(.5, 1.15, t) - 30 * ease(2.5, 3.3, t) + 17 * ease(4.9, 5.7, t)
        P.neck_yaw += yaw * .60
        P.head[2] += yaw * .55
        P.head[1] += yaw * .10
        for s, k in (("L", 0.0), ("R", .8)):
            P.ear[s] += np.array((a["ear_up"] + 2 * math.sin(w * t + k), a["ear_fwd"] + 4 * math.sin(2 * w * t + k)))
        P.ear["R"] += np.array((-4, -52)) * (ease(1.5, 1.7, t) - ease(2.6, 2.9, t))                    # one ear listens behind
        P.ear["L"] += np.array((-4, -48)) * (ease(4.0, 4.2, t) - ease(5.0, 5.3, t))
        self._breathe(P, t, 2.0, 2.0)
        P.tail += np.array((5 + 2 * math.sin(w * t), 12 * math.sin(2 * math.pi * (t - 3.6) / 1.0) * bell(t, 3.6, 4.0, 5.2)))
        P.lid = max(.04, pulse(t, 2.6, .15), pulse(t, 5.2, .15))
        return P

    def _low(self) -> Pose:
        P, g = self.stand.copy(), self.m["graze"]
        P.chest[2] -= g["sink"]
        P.leg["LF"].toe[1] += .085
        P.leg["RF"].toe[1] -= .040
        for s in "LR":
            L = P.leg[s + "F"]
            L.blade, L.slide = 50 * L.toe[1], .008
        return P

    def eat(self, t):
        """Hay from the ground: the lips sort it, the teeth close, then she grinds for a while."""
        P, w = self.graze[0.0].copy(), 2 * math.pi / 7.0
        side = math.sin(w * t)
        P.neck_yaw += 7 * side
        P.head[2] += 6 * side
        take = bell(t, 0, .35, .8) + bell(t, .9, 1.2, 1.6) + bell(t, 4.2, 4.6, 5.0)
        grind = (ease(1.6, 2.0, t) - ease(3.9, 4.2, t)) + (ease(5.0, 5.4, t) - ease(6.7, 7.0, t))
        a = 2 * math.pi * t / .70
        P.jaw += 5.5 * take + grind * 4.2 * max(0.0, math.sin(a)) ** 1.3
        P.jaw_side += grind * 6.5 * math.sin(a - .9)
        P.head[0] += -3.0 * take + .5 * grind * math.sin(a)
        up = ease(1.7, 2.6, t) - ease(3.5, 4.2, t)                             # lifts the nose out of it while she chews
        P.neck += np.array((5, 5, 1)) * up
        P.head[0] += 1.5 * up
        P.hip[0] += .003 * side
        self._breathe(P, t, 3.5, 2.0)
        P.ear["L"] += np.array((-10 + 24 * flick(t, 3.0), -24 + 6 * math.sin(w * t)))
        P.ear["R"] += np.array((-10 + 22 * flick(t, 5.7) + 18 * flick(t, 6.0), -20 + 6 * math.sin(w * t + 1)))
        P.tail += np.array((-2, 15 * math.sin(2 * math.pi * (t - 2.2) / 1.05) * bell(t, 2.2, 2.7, 4.1)))
        P.lid = max(.18, pulse(t, 1.5, .18), pulse(t, 5.2, .18))
        return P

    def walk(self, t):
        G = Gait(self.m["gaits"]["Walk"], FPS)
        P = G.pose(t / G.T)
        P.lid = .12
        return P

    def snort(self, t):
        """Wakes, blows through the nose, shakes the head and sinks back."""
        P = self.idle(0.0)
        up = ease(0, .35, t) - ease(1.15, 1.75, t)
        P.neck += np.array((12, 6, 2)) * up
        P.head[0] += 6 * bell(t, .05, .30, .55) - 9 * bell(t, .35, .55, .95)
        q = bell(t, .55, .85, 1.35) * math.sin((t - .55) * 31)
        P.head[1] += 9 * q
        P.neck_roll += 5 * q
        P.jaw += 2.5 * bell(t, .35, .55, .9) + 2.0 * abs(q)
        P.breath += 2.5 * bell(t, .05, .32, .5) - 2.5 * bell(t, .38, .6, 1.0)
        for s, sg in (("L", 1), ("R", -1)):
            P.ear[s] += np.array((8 * up + 24 * q * sg, 26 * up))
        P.lid = max(P.lid * (1 - up), .9 * bell(t, .5, .8, 1.2))
        return P

    def hit(self, t):
        """Struck: she throws up her head and steps away from it, ears flat."""
        P = mix(self.idle(0.0), self.stand, ease(0, .12, t) - ease(.62, 1.0, t))
        a = ease(0, .14, t) - ease(.35, .95, t)
        P.hip += np.array((.020 * a, 0, -.022 * a))
        P.chest += np.array((.026 * a, 0, -.012 * a))
        P.bend += 6 * a
        P.roll += 2.5 * a
        P.neck += np.array((24, 10, 2)) * a
        P.head += np.array((12 * a, 6 * a, -5 * a))
        P.neck_yaw += -10 * a
        P.jaw += 7 * bell(t, .02, .16, .55)
        P.tail += np.array((-14 * a, 9 * math.sin(t * 14) * a))
        for q in "LR":
            P.ear[q] += np.array((-34 * a, -44 * a))
        P.lid = max(P.lid * (1 - a), .5 * bell(t, 0, .08, .25))
        for leg, at in (("LF", .03), ("LH", .12)):
            q, b = bell(t, at, at + .13, at + .28), bell(t, at + .48, at + .60, at + .76)
            m = ease(at, at + .26, t) - ease(at + .48, at + .76, t)
            L = P.leg[leg]
            L.toe += np.array((.040 * m, .0, .026 * q + .014 * b))
            L.hoof += 14 * (q + b)
            if leg[1] == "F":
                L.knee += 30 * (q + b)
        return P
