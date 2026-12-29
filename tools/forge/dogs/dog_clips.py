"""The village dog's clips: it stands about, trots its rounds with the nose low, lies by the door, sleeps, and barks at what it does not know.
Lengths are those of dog_form.py; dog.py scales them with the body."""
from __future__ import annotations

import math

import numpy as np

import dog_form as form
from clips import Clips, flick, pulse
from dog_rig import DogPose, Solver
from motion import LEGS, Gait, bell, ease, mix

FPS = 30
WALK = {"frames": 21, "speed": 1.28, "duty": .62, "phase": {"LH": 0.0, "LF": .25, "RH": .5, "RF": .75}, "middle": {"F": .0, "H": .015}, "heel": {"F": 30, "H": 34}, "heel_off": .74,
        "toe_up": 2, "sink": 0, "roll_off": 10, "lift": {"F": .050, "H": .040}, "fold": {"F": 46, "H": 38}, "knee": 62, "blade": 13, "slide": .010, "narrow": -.030,
        "body": {"drop": -.018, "bob": .007, "hip_at": -.62, "chest_at": -.12, "sway": .010, "sway_at": -.43, "yaw": 4.0, "yaw_at": 0.0, "roll": 2.6, "roll_at": -.81,
                 "neck": [-14, -4, 2], "head": 10, "nod": 2.2, "nod_at": -.05, "ear": -4, "ear_fwd": -6, "ear_bob": 3}}
TROT = {"frames": 14, "speed": 2.85, "duty": .42, "phase": {"LH": 0.0, "RF": 0.0, "RH": .5, "LF": .5}, "middle": {"F": .010, "H": .015}, "heel": {"F": 36, "H": 40}, "heel_off": .66,
        "toe_up": 3, "sink": 0, "roll_off": 14, "lift": {"F": .085, "H": .070}, "fold": {"F": 60, "H": 52}, "knee": 88, "blade": 15, "slide": .012, "narrow": -.045,
        "body": {"drop": -.022, "bob": .015, "hip_at": -.95, "chest_at": -.95, "sway": .004, "sway_at": -.21, "yaw": 3.0, "yaw_at": 0.0, "roll": 2.0, "roll_at": -.75,
                 "neck": [-10, -2, 2], "head": 8, "nod": 1.5, "nod_at": -.05, "ear": -8, "ear_fwd": -8, "ear_bob": 7}}
RUN = {"frames": 12, "speed": 6.8, "duty": .215, "phase": {"RH": 0.0, "LH": .10, "RF": .46, "LF": .57}, "middle": {"F": .02, "H": .05}, "heel": {"F": 44, "H": 48}, "heel_off": .55,
       "toe_up": 4, "sink": 0, "roll_off": 20, "lift": {"F": .14, "H": .13}, "fold": {"F": 74, "H": 64}, "knee": 112, "blade": 22, "slide": .016, "narrow": -.050,
       "body": {"drop": -.050, "bob": .030, "beats": 1, "hip_at": -.66, "chest_at": -.16, "sway": 0.0, "sway_at": 0, "yaw": 2.0, "yaw_at": 0.0, "roll": 1.5, "roll_at": -.5,
                "arch0": 4, "arch": 26, "arch_at": -.93, "neck": [-18, -4, 4], "head": 14, "nod": 7.0, "nod_at": -.16, "nod_twice": False, "ear": -16, "ear_fwd": -20, "ear_bob": 8}}
SNIFF = {**WALK, "frames": 25, "speed": .95, "lift": {"F": .036, "H": .032}, "body": {**WALK["body"], "neck": [0, 0, 0], "head": 0, "nod": 0}}


class DogClips(Clips):
    swing = {"Ear2.L": (11.0, .22, .50), "Ear2.R": (11.0, .22, .50), "Tail3": (8.0, .22, .30), "Tail4": (7.0, .20, .34), "Tail5": (6.5, .18, .36)}

    def __init__(self, A, solver: Solver) -> None:
        self.A, self.S, self.r, self.m, self.k = A, solver, A.r, {}, 1.0
        self.miss = 0.0
        self.stand = self._stand()
        self.nose_down = self._to_ground(self._low(), (.565, .042), 60)
        self.lying = self._down(1.0, 1.0)
        self._tail_on_ground(self.lying, (0, 24, 30, 26, 18))
        self.asleep = self._to_ground(self._flat(self._down(1.0, 1.0, lean=16)), (.818, .042), 3)
        self._tail_on_ground(self.asleep, (0, 34, 40, 34, 26))
        self.asleep.lid = 1.0
        self.sitting = self._sitting()
        self.list = {
            "Idle": (240, True, 0.0, self.idle), "Idle_Look": (150, True, 0.0, self.look), "Walk": (WALK["frames"], True, WALK["speed"], self.walk),
            "Trot": (TROT["frames"], True, TROT["speed"], self.trot), "Run": (RUN["frames"], True, RUN["speed"], self.run),
            "Sniff": (150, True, 0.0, self.sniff), "Sniff_Walk": (SNIFF["frames"], True, SNIFF["speed"], self.sniff_walk),
            "LieDown": (54, False, 0.0, self.lie_down), "Lie": (240, True, 0.0, self.lie), "Sleep": (240, True, 0.0, self.sleep), "GetUp": (72, False, 0.0, self.get_up),
            "SitDown": (30, False, 0.0, self.sit_down), "Sit": (210, True, 0.0, self.sit), "SitUp": (27, False, 0.0, self.sit_up),
            "Bark": (48, True, 0.0, self.bark), "Growl": (90, True, 0.0, self.growl), "Shake": (45, False, 0.0, self.shake),
        }

    # ---------------------------------------------------------------- places
    def _stand(self) -> DogPose:
        P = DogPose()
        for leg, y in (("LF", .014), ("RF", -.020), ("LH", -.050), ("RH", .022)):
            P.leg[leg].toe[:] = (0, y, 0)
            if leg[1] == "F":
                P.leg[leg].blade = 40 * y
        P.hip[2], P.chest[2] = -.010, -.008
        P.neck[:] = (4, 6, 4)
        P.head[0] = -4
        P.tails[:, 0] = (-10, -6, 0, 4, 4)
        return P

    def _level(self, P: DogPose, pitch: float) -> DogPose:
        """Turns the head until its face looks `pitch` degrees above level."""
        R, _ = self.S.solve(P)
        P.head[0] += pitch - math.degrees(math.atan2(R["Head"][2, 1], R["Head"][1, 1]))
        return P

    def _to_ground(self, P: DogPose, at, face: float) -> DogPose:
        P = self.S.mouth_to(P, at, face)
        self.miss = max(self.miss, self.S.last_miss)
        return P

    @staticmethod
    def _flat(P: DogPose) -> DogPose:
        P.arch -= 16
        P.chest[2] -= .004
        return P

    def _low(self) -> DogPose:
        P = self.stand.copy()
        P.chest[2] -= .135
        P.hip[2] -= .012
        P.arch += 8
        P.leg["LF"].toe[1] += .085
        P.leg["RF"].toe[1] -= .055
        for s in "LR":
            P.leg[s + "F"].blade, P.leg[s + "F"].slide = 60 * P.leg[s + "F"].toe[1], .014
        return P

    def _tail_on_ground(self, P: DogPose, side) -> None:
        """Lays the tail down bone by bone, `side` degrees round to the left."""
        for i in range(5):
            P.tails[i][1] = side[i]
            low, high = -80.0, 80.0
            for _ in range(24):
                P.tails[i][0] = .5 * (low + high)
                R, X = self.S.solve(P)
                n = f"Tail{i + 1}"
                z = self.S.point(R, X, n, self.S.t[n])[2]
                goal = max(.026, X[n][2] - .13)
                low, high = (low, P.tails[i][0]) if z > goal else (P.tails[i][0], high)

    def _lay(self, L, y, z, shank, out, q) -> None:
        """A leg from standing (0) to lying (1), its lower joint placed on the ground."""
        L.kneel = ease(.10, 1.0, q)
        L.rest_at = np.array((out, y, z))
        L.shank, L.pastern, L.hoof = -shank, shank * q, 0.0

    def _down(self, fd: float, hd: float, lean: float = 7.0) -> DogPose:
        """fd, hd: chest and hips, from standing to lying."""
        P = self.stand.copy()
        P.chest[2] -= .422 * fd
        P.hip[2] -= .468 * hd
        P.hip[1] += .030 * hd
        P.hip_roll += lean * hd
        P.arch += 6 * hd
        for s, sg in (("L", 1), ("R", -1)):
            L = P.leg[s + "F"]
            L.toe = L.toe + np.array((0, (.215 + .02 * sg) * ease(0, .8, fd), .03 * bell(fd, 0, .35, .8)))
            L.knee = 30 * bell(fd, 0, .35, .8)
            self._lay(L, .235 + .022 * sg, -.104, 70, .004 * sg, ease(.35, 1, fd))
            L.blade, L.slide = 8 * fd, .035 * fd
            L = P.leg[s + "H"]
            L.toe = L.toe + np.array((0, .22 * ease(0, .8, hd), .014 * bell(hd, .1, .4, .8)))
            self._lay(L, .085 + .03 * sg, -.266, 75, (.030 + (.02 if sg > 0 else 0)) * sg, ease(.30, 1, hd))
        P.neck[:] = np.array((4, 6, 4)) + np.array((14, 4, -4)) * fd
        P.lid = .10 * fd
        return self._level(P, -4 - 2 * fd)

    def _sitting(self) -> DogPose:
        return self._sit(1.0)

    def _sit(self, q: float) -> DogPose:
        P = self.stand.copy()
        P.hip += np.array((0, .165, -.440)) * q
        P.chest += np.array((0, 0, -.050)) * q
        P.arch += 20 * q
        for s, sg in (("L", 1), ("R", -1)):
            L = P.leg[s + "F"]
            L.toe[1] = L.toe[1] * (1 - q) + (.012 * sg - .035) * q
            L.blade = L.blade * (1 - q) - 26 * q
            L = P.leg[s + "H"]
            L.toe = L.toe + np.array((0, .27 * ease(0, .8, q), .014 * bell(q, .1, .4, .8)))
            self._lay(L, .215 + .015 * sg, -.266, 75, .034 * sg, ease(.30, 1, q))
        P.neck[:] = np.array((4, 6, 4)) + np.array((-26, -8, -4)) * q
        self._level(P, -5)
        if q > .99:
            self._tail_on_ground(P, (0, 12, 22, 24, 18))
        return P

    # ---------------------------------------------------------------- standing
    def _wag(self, P: DogPose, a, much) -> None:
        for i in range(5):
            P.tails[i][1] += much * (.6 + .25 * i) * math.sin(a - .55 * i)

    def idle(self, t):
        P, w = self.stand.copy(), 2 * math.pi / 8
        s = math.sin(w * t)
        P.hip[0] += .008 * s
        P.chest[0] += .006 * math.sin(w * t + .6)
        P.hip_roll += 1.6 * s
        P.chest[2] += .0025 * math.sin(2 * math.pi * t / 2.0)
        air = bell(t, 2.0, 2.6, 3.9)                                                          # tests the wind
        P.neck += np.array((1.5 * math.sin(w * t + 1), -1.0 * math.sin(w * t + 1), 0)) + np.array((5, 4, 2)) * air
        P.neck_yaw += 9 * math.sin(w * t - .7) + 4 * math.sin(2 * w * t)
        P.head[2] += 6 * math.sin(w * t - 1.3)
        P.head[0] += 11 * air + 1.2 * math.sin(2 * math.pi * 3.0 * t) * air - 5 * bell(t, 5.0, 5.8, 7.4)
        P.neck[0] -= 12 * bell(t, 5.0, 5.8, 7.4)
        P.ear["L"] += np.array((14 * flick(t, 1.2) + 12 * flick(t, 4.6), 10 * flick(t, 1.2)))
        P.ear["R"] += np.array((12 * flick(t, 4.8), 8 * flick(t, 4.8) + 6 * math.sin(w * t)))
        P.jaw = .8 * air
        self._wag(P, 2 * w * t, 5)
        self._wag(P, 2 * math.pi * 1.5 * t, 6 * bell(t, 6.0, 6.6, 7.9))
        P.lid = max(pulse(t, .8, .13), pulse(t, 3.1, .13), pulse(t, 5.6, .15), pulse(t, 7.3, .13))
        return P

    def _alert(self) -> DogPose:
        P = self.stand.copy()
        P.neck += np.array((16, 8, 2))
        P.chest[2] += .008
        P.tails[:, 0] += (38, 16, 10, 10, 8)
        for s in "LR":
            P.ear[s] = np.array((16.0, 22.0))
        return self._level(P, -2)

    def look(self, t):
        P, w = self._alert(), 2 * math.pi / 5
        yaw = 20 * ease(.4, .75, t) - 42 * ease(2.2, 2.6, t) + 22 * ease(4.2, 4.7, t)
        P.neck_yaw += yaw * .6
        P.head[2] += yaw * .5
        P.head[1] += yaw * .12 + 9 * bell(t, 1.1, 1.4, 2.1)                                  # the head tilted to listen
        for s, k in (("L", 0.0), ("R", .8)):
            P.ear[s] += np.array((2 * math.sin(w * t + k), 4 * math.sin(2 * w * t + k)))
        P.chest[2] += .002 * math.sin(2 * math.pi * t / 1.667)
        self._wag(P, 3 * w * t, 3)
        P.lid = max(pulse(t, 2.4, .12), pulse(t, 4.4, .12))
        return P

    def sniff(self, t):
        P, w = self.nose_down.copy(), 2 * math.pi / 5
        side = math.sin(w * t)
        P.neck_yaw += 15 * side
        P.head[2] += 9 * math.sin(w * t + .5)
        P.head[1] += 5 * math.sin(2 * w * t)
        P.neck[0] += 1.8 * math.sin(2 * w * t) + .5 * math.sin(2 * math.pi * 3.6 * t)
        P.head[0] += 2.0 + 1.1 * math.sin(2 * math.pi * 3.6 * t)                             # the quick breaths of a nose at work
        P.hip[0] += .006 * math.sin(w * t + 1)
        for s, k in (("L", 0.0), ("R", 1.2)):
            P.ear[s] += np.array((-6 + 2 * math.sin(w * t + k), 12))
        P.tails[:, 0] += (10, 6, 4, 4, 4)
        self._wag(P, 4 * w * t, 7)
        P.lid = max(.20, pulse(t, 1.7, .14))
        return P

    # ---------------------------------------------------------------- gaits
    def _pace(self, g, t, tail, wag) -> DogPose:
        G = Gait(g, FPS)
        Q, P = G.pose(t / G.T), DogPose()
        for k, v in vars(Q).items():
            setattr(P, k, v)
        P.tails[:, 0] = tail
        self._wag(P, 2 * math.pi * t / G.T, wag)
        P.lid = .05
        return P

    def walk(self, t):
        return self._pace(WALK, t, (-6, -4, 2, 6, 6), 6)

    def trot(self, t):
        P = self._pace(TROT, t, (16, 8, 6, 6, 6), 5)
        P.jaw = 3.0
        return P

    def run(self, t):
        P = self._pace(RUN, t, (26, 4, -2, -4, -4), 3)
        P.jaw = 9.0 + 3.0 * math.sin(2 * math.pi * t * FPS / RUN["frames"])
        return P

    def sniff_walk(self, t):
        W, P = self._pace(SNIFF, t, (6, 4, 6, 8, 8), 9), self.nose_down.copy()
        T = SNIFF["frames"] / FPS
        for k in LEGS:
            P.leg[k] = W.leg[k]
            if k[1] == "F":
                P.leg[k].slide += .014
        P.hip, P.chest = P.hip + W.hip, P.chest + W.chest
        P.hip_yaw, P.hip_roll, P.bend, P.roll, P.tails = W.hip_yaw, W.hip_roll, W.bend, W.roll, W.tails
        P.neck[0] += 1.0 + 1.4 * math.sin(4 * math.pi * t / T)
        P.head[0] += 2.0 + 1.0 * math.sin(8 * math.pi * t / T)
        P.neck_yaw += 8 * math.sin(2 * math.pi * t / T)
        for s in "LR":
            P.ear[s] = np.array((-6 + 4 * math.sin(4 * math.pi * t / T), 12.0))
        P.lid = .15
        return P

    # ---------------------------------------------------------------- lying, sleeping, sitting
    def lie(self, t):
        P, w = self.lying.copy(), 2 * math.pi / 8
        breath = math.sin(2 * math.pi * t / 2.667)
        P.chest[2] += .0035 * breath
        P.arch += .8 * breath
        turn = 24 * bell(t, 1.4, 2.0, 3.6) - 18 * bell(t, 4.6, 5.3, 7.0)
        P.neck_yaw += turn * .6 + 3 * math.sin(w * t)
        P.head[2] += turn * .5
        P.neck[0] += 1.4 * math.sin(w * t + 1)
        P.head[0] -= .8 * math.sin(w * t + 1)
        P.ear["L"] += np.array((14 * flick(t, 3.8), 10 * bell(t, 1.4, 1.8, 3.4) + 10 * flick(t, 3.8)))
        P.ear["R"] += np.array((14 * flick(t, 6.4), 10 * bell(t, 4.6, 5.0, 6.8)))
        P.tails[3][1] += 12 * bell(t, 5.2, 5.5, 6.0)
        P.tails[4][1] += 16 * bell(t, 5.3, 5.6, 6.2)
        P.lid = max(.12 + .10 * math.sin(w * t), pulse(t, 1.4, .16), pulse(t, 3.7, .16), pulse(t, 6.9, .18))
        return P

    def sleep(self, t):
        P = self.asleep.copy()
        breath = math.sin(2 * math.pi * t / 4.0)
        P.chest[2] += .0045 * breath
        P.arch += 1.5 * breath
        P.neck[0] -= .9 * breath
        P.head[0] += .8 * breath
        P.ear["R"] += np.array((12 * flick(t, 2.3), 0))
        dream = bell(t, 5.4, 5.7, 7.2)
        for leg, k in (("LH", 0.0), ("RF", 1.3)):                                           # runs in its sleep
            P.leg[leg].rest_at = P.leg[leg].rest_at + np.array((0, .010 * dream * math.sin(2 * math.pi * 4.5 * t + k), 0))
            P.leg[leg].shank += 3 * dream * math.sin(2 * math.pi * 4.5 * t + k)
        P.jaw = 1.5 * dream
        return P

    def lie_down(self, t):
        """Sinks into the haunches, then slides the forelegs out."""
        sniff = bell(t, 0, .30, .8)
        P = self._down(ease(.45, 1.35, t), ease(.10, .95, t))
        P.neck[0] -= 20 * sniff
        P.chest[2] -= .008 * bell(t, 1.2, 1.4, 1.7)
        P.tails[:, 0] += np.array((34, 10, 8, 4, 0)) * bell(t, .05, .8, 1.8)
        P.lid = max(.1, pulse(t, .6, .14))
        return mix(P, self.lie(0.0), ease(1.05, 1.75, t))

    def get_up(self, t):
        """The rump goes up, the forelegs stay stretched out before it: a long bow, then it steps up out of it."""
        fd, hd = 1 - ease(1.05, 1.75, t), 1 - ease(.15, .80, t)
        P = self._down(fd, hd)
        bow = bell(t, .35, .95, 1.55)
        P.chest[2] += .105 * bow
        for s in "LR":
            P.leg[s + "F"].blade += 10 * bow
        P.neck += np.array((12, 6, 4)) * bow
        P.arch -= 14 * bow
        P.jaw = 15 * bell(t, .55, .95, 1.35)                                                 # and yawns
        P.tails[:, 0] += np.array((26, 14, 8, 8, 8)) * bow
        P.lid = max(.8 * bell(t, .5, .9, 1.4), .1)
        for s in "LR":
            P.ear[s] += np.array((-10 * bow, -14 * bow))
        P = mix(self.lie(0.0), P, ease(0, .35, t))
        return mix(P, self.idle(0.0), ease(1.6, 2.3, t))

    def sit_down(self, t):
        P = self._sit(ease(.05, .80, t))
        P.tails[:, 0] += np.array((44, 12, 8, 4, 0)) * bell(t, .0, .55, 1.0)
        return mix(mix(self.idle(0.0), P, ease(0, .25, t)), self.sit(0.0), ease(.55, 1.0, t))

    def sit_up(self, t):
        P = self._sit(1 - ease(.05, .70, t))
        P.tails[:, 0] += np.array((44, 12, 8, 4, 0)) * bell(t, .0, .30, .8)
        return mix(mix(self.sit(0.0), P, ease(0, .25, t)), self.idle(0.0), ease(.45, .9, t))

    def sit(self, t):
        P, w = self.sitting.copy(), 2 * math.pi / 7
        breath = math.sin(2 * math.pi * t / 2.333)
        P.chest[2] += .003 * breath
        turn = 26 * bell(t, .8, 1.4, 3.0) - 24 * bell(t, 3.8, 4.4, 6.2)
        P.neck_yaw += turn * .6 + 2 * math.sin(w * t)
        P.head[2] += turn * .5
        P.head[1] += .10 * turn
        P.neck[0] += 1.2 * math.sin(w * t + 1)
        P.ear["L"] += np.array((14 * flick(t, 3.4), 12 * bell(t, .8, 1.2, 2.8)))
        P.ear["R"] += np.array((12 * flick(t, 6.0), 12 * bell(t, 3.8, 4.2, 6.0)))
        for i in (2, 3, 4):
            P.tails[i][1] += 9 * math.sin(2 * math.pi * 1.1 * (t - 1.0) - .5 * i) * bell(t, 1.0, 1.7, 2.9)
        P.lid = max(.06, pulse(t, .7, .14), pulse(t, 3.7, .14), pulse(t, 6.3, .14))
        return P

    # ---------------------------------------------------------------- at strangers
    def bark(self, t):
        P = self._alert()
        for s in "LR":
            P.leg[s + "F"].toe[1] += .020
            P.ear[s] = np.array((4.0, 4.0))
        P.hip[2] -= .020
        P.hip[1] -= .012
        for at, k in ((.20, 1.0), (.72, .85)):
            draw, out = bell(t, at - .16, at - .05, at + .05), bell(t, at - .04, at + .05, at + .26)
            P.neck += np.array((-5, -2, 0)) * draw + np.array((9, 5, 2)) * out * k
            P.head[0] += -4 * draw + 15 * out * k
            P.jaw += 27 * out * k
            P.chest += np.array((0, 0, -.010 * draw + .020 * out * k))
            P.arch += 5 * draw - 4 * out * k
            P.tails[0][0] += 6 * out * k
            for s in "LR":
                P.ear[s] += np.array((-12, -10)) * out * k
        P.neck_yaw += 3 * math.sin(2 * math.pi * t / 1.6)
        self._wag(P, 2 * math.pi * t / .8, 4)
        return P

    def growl(self, t):
        P, w = self.stand.copy(), 2 * math.pi / 3
        P.chest[2] -= .050
        P.hip[2] -= .012
        for s, y in (("L", .05), ("R", -.015)):
            P.leg[s + "F"].toe[1] += y
            P.leg[s + "F"].slide = .020
            P.ear[s] = np.array((-14.0, -26.0))
        P.neck[:] = (-24, 6, 12)
        P.tails[:, 0] = (6, 4, 0, 0, 0)
        self._level(P, -9)
        P.arch += 5
        shiver = math.sin(2 * math.pi * 14 * t)
        P.neck[0] += 1.2 * math.sin(w * t) + .12 * shiver
        P.head[0] += .25 * shiver
        P.jaw = 5.5 + 1.2 * math.sin(2 * w * t) + .35 * shiver
        P.neck_yaw += 2.5 * math.sin(w * t + 1)
        return P

    def shake(self, t):
        """The rain out of the coat: it runs from the head to the tail."""
        P = self.idle(0.0)
        a = lambda late: bell(t, .10 + late, .45 + late, 1.05 + late) * math.sin(2 * math.pi * 5.2 * (t - late))
        P.head[1] += 26 * a(0)
        P.neck_roll += 20 * a(.03)
        P.roll += 7 * a(.10)
        P.hip_roll += 10 * a(.18)
        on = bell(t, .05, .4, 1.3)
        P.chest[2] -= .018 * on
        P.hip[2] -= .014 * on
        P.neck[0] -= 10 * on
        for s, sg in (("L", 1), ("R", -1)):
            P.ear[s] += np.array((55 * a(.02) * sg, 0))
        for i in range(5):
            P.tails[i][1] += 13 * a(.26 + .02 * i)
        P.lid = min(1.0, 1.4 * on)
        return P
