"""The clips of goat and sheep: name -> frames, loop, speed over the ground and a pose for every moment."""
from __future__ import annotations

import math

import numpy as np

import motion
from motion import Gait, Pose, bell, ease, mix

FPS = 30


def pulse(t, at, wide):
    """A quick there-and-back around `at` (seconds)."""
    x = (t - at) / wide
    return math.exp(-x * x * 4) if abs(x) < 1.6 else 0.0


def flick(t, at):
    """An ear or tail flick: out fast, back in two small swings."""
    x = t - at
    if x < 0 or x > .55:
        return 0.0
    return math.exp(-x * 7) * math.sin(x * 26) * 1.6


class Clips:
    swing: dict = {}                                                       # more loose parts: bone -> (stiffness, damping, gain)
    hangs: dict = {}                                                       # ... and how far each keeps hanging down when what carries it pitches

    def __init__(self, A, solver: motion.Solver) -> None:
        self.A, self.S, self.r = A, solver, A.r
        self.m = A.r["motion"]
        self.k = A.r["motion"].get("size", 1.0)                         # lengths against the goat
        self.stand = self._stand()
        # the mouth on the ground: a bite in the middle, one to each side
        g = self.m["graze"]
        self.graze = {s: self.S.mouth_to(self._low(), (g["at"], g["height"]), g["face"], s) for s in (0.0,)}
        self.miss = self.S.last_miss
        self.list = {
            "Idle": (180, True, 0.0, self.idle), "Idle_Look": (150, True, 0.0, self.look), "Eat": (180, True, 0.0, self.eat),
            "Eat_Walk": (self.m["gaits"]["Eat_Walk"]["frames"], True, self.m["gaits"]["Eat_Walk"]["speed"], self.eat_walk),
            "Walk": (self.m["gaits"]["Walk"]["frames"], True, self.m["gaits"]["Walk"]["speed"], self.walk),
            "Trot": (self.m["gaits"]["Trot"]["frames"], True, self.m["gaits"]["Trot"]["speed"], self.trot),
            "Run": (self.m["gaits"]["Run"]["frames"], True, self.m["gaits"]["Run"]["speed"], self.run),
            "LieDown": (99, False, 0.0, self.lie_down), "Lie": (180, True, 0.0, self.lie), "GetUp": (81, False, 0.0, self.get_up),
            "Bleat": (48, False, 0.0, self.bleat), "Hit": (21, False, 0.0, self.hit), "Death": (66, False, 0.0, self.death),
        }

    # ---------------------------------------------------------------- standing
    def _stand(self) -> Pose:
        P, k = Pose(), self.k
        P.leg["LF"].toe[:] = (0, .018 * k, 0)
        P.leg["RF"].toe[:] = (0, -.022 * k, 0)
        P.leg["LH"].toe[:] = (0, -.045 * k, 0)
        P.leg["RH"].toe[:] = (0, .025 * k, 0)
        for s in "LR":
            P.leg[s + "F"].blade = 40 * P.leg[s + "F"].toe[1] / k
        P.hip[2], P.chest[2] = -.004 * k, -.003 * k
        P.neck[:] = self.m["stand_neck"]
        P.head[0] = self.m["stand_head"]
        return P

    def _chew(self, P: Pose, t, period, open_=4.0, side=6.0):
        """Cud: the lower jaw goes down, out to one side, up and grinds back across."""
        a = 2 * math.pi * t / period
        P.jaw += open_ * max(0.0, math.sin(a)) ** 1.4 + self.shut
        P.jaw_side += side * math.sin(a - .9) * (.4 + .6 * max(0.0, math.sin(a)))

    @property
    def shut(self):
        return -self.m.get("mouth_shut", 1.6)                            # the cut of the mouth is modelled a little open

    def _breathe(self, P: Pose, t, period, amount=1.0):
        P.breath += amount * (.5 - .5 * math.cos(2 * math.pi * t / period))

    def idle(self, t):
        P, w = self.stand.copy(), 2 * math.pi / 6.0
        s = math.sin(w * t)
        P.hip[0] += .006 * self.k * s
        P.chest[0] += .004 * self.k * math.sin(w * t + .5)
        P.hip_roll += 1.2 * s
        P.neck += np.array((1.6 * math.sin(w * t + 1), -1.2 * math.sin(w * t + 1), 1.0 * math.sin(2 * w * t)))
        P.neck_yaw += 7 * math.sin(w * t - .6) + 3 * math.sin(2 * w * t)
        P.head[2] += 4 * math.sin(w * t - 1.2)
        P.head[0] += 1.4 * math.sin(2 * w * t + .4)
        self._chew(P, t, .6667)
        self._breathe(P, t, 3.0)
        P.ear["L"] += np.array((-4 + 26 * flick(t, 1.1) + 18 * flick(t, 1.45), -6 + 16 * flick(t, 1.1)))
        P.ear["R"] += np.array((-6 + 24 * flick(t, 4.0), -10 + 8 * math.sin(w * t) + 14 * flick(t, 4.0)))
        P.tail += np.array((-4 + 10 * bell(t, 2.6, 2.8, 3.9), 26 * flick(t, 2.8) + 22 * flick(t, 3.1) - 18 * flick(t, 3.35)))
        P.lid = max(pulse(t, .9, .13), pulse(t, 3.4, .13), pulse(t, 5.1, .13))
        return P

    def look(self, t):
        P, w = self.stand.copy(), 2 * math.pi / 5.0
        a = self.m["alert"]
        P.neck += np.array(a["neck"], float)
        P.head[0] += a["head"]
        P.chest[2] += .006 * self.k
        yaw = 16 * ease(.5, .95, t) - 34 * ease(2.3, 2.8, t) + 18 * ease(4.2, 4.75, t)
        P.neck_yaw += yaw * .55
        P.head[2] += yaw * .55
        P.head[1] += yaw * .10
        for s, k in (("L", 0.0), ("R", .8)):
            P.ear[s] += np.array((a["ear_up"] + 2 * math.sin(w * t + k), a["ear_fwd"] + 3 * math.sin(2 * w * t + k)))
        P.ear["R"] += np.array((20 * flick(t, 1.7), -18 * flick(t, 1.7)))
        self._breathe(P, t, 1.6667, .8)
        P.jaw = self.shut
        P.tail += np.array((12 + 3 * math.sin(w * t), 14 * flick(t, 3.3)))
        P.lid = pulse(t, 2.45, .12)
        return P

    # ---------------------------------------------------------------- grazing
    def _low(self) -> Pose:
        P, g = self.stand.copy(), self.m["graze"]
        P.chest[2] += -g["sink"]
        P.chest[1] += 0
        P.leg["LF"].toe[1] += .055 * self.k
        P.leg["RF"].toe[1] -= .035 * self.k
        for s in "LR":
            L = P.leg[s + "F"]
            L.blade = 60 * L.toe[1] / self.k
            L.slide = .012 * self.k
        return P

    def _bites(self, P: Pose, t, period, n, side):
        """n bites in `period`: the lips gather, the jaw shuts, the head jerks up and forward to tear."""
        u = (t / period * n) % 1.0
        k = int(t / period * n) % n
        a = side * math.sin(2 * math.pi * (t / period))
        P.neck_yaw += a * .55
        P.head[2] += a * .5
        open_ = 9 * bell(u, .02, .22, .42)
        P.jaw += open_ + self.shut + 3.0 * bell(u, .55, .7, .95)
        P.jaw_side += 4 * math.sin(4 * math.pi * u) * (u > .5)
        jerk = bell(u, .42, .52, .78)
        P.head[0] += -5.5 * jerk * (1 if k % 3 != 2 else .6)
        P.neck[0] += 1.3 * jerk
        P.neck[1] += 1.6 * jerk

    def eat(self, t):
        P = self.graze[0.0].copy()
        # one forefoot is set forward, the weight follows; later it comes back
        go = ease(2.05, 2.45, t) - ease(4.95, 5.35, t)
        L = P.leg["RF"]
        L.toe[1] += .075 * self.k * go
        for a in (2.05, 4.95):
            q = bell(t, a, a + .2, a + .42)
            L.toe[2] += .022 * self.k * q
            L.knee += 26 * q
            L.hoof += 16 * q
            L.pastern += 14 * q
        L.blade = 60 * L.toe[1] / self.k
        f = go * .014 * self.k
        P.hip[0] += .004 * self.k * math.sin(2 * math.pi * t / 6)
        P.neck[2] -= f * 40
        self._bites(P, t, 6.0, 9, 9)
        self._breathe(P, t, 3.0)
        w = 2 * math.pi / 6
        P.ear["L"] += np.array((-8 + 24 * flick(t, .8), -14 + 5 * math.sin(w * t) + 16 * flick(t, .8)))
        P.ear["R"] += np.array((-8 + 24 * flick(t, 3.9) + 20 * flick(t, 4.2), -14 + 5 * math.sin(w * t + 1)))
        P.tail += np.array((-6, 28 * flick(t, 1.5) - 24 * flick(t, 1.75) + 26 * flick(t, 4.4)))
        P.lid = max(.12, pulse(t, 2.9, .14), pulse(t, 5.6, .14))
        return P

    def eat_walk(self, t):
        g = self.m["gaits"]["Eat_Walk"]
        G = Gait(g, FPS)
        W = G.pose(t / G.T)
        P = self.graze[0.0].copy()
        for k in motion.LEGS:
            P.leg[k] = W.leg[k]
            if k[1] == "F":
                P.leg[k].slide += .012 * self.k
        P.hip += W.hip
        P.chest += W.chest
        P.hip_yaw, P.hip_roll, P.bend, P.roll = W.hip_yaw, W.hip_roll, W.bend, W.roll
        self._bites(P, t, G.T, 4, 7)
        P.tail = np.array((-6, 20 * flick(t, .7)))
        for s, k in (("L", 0), ("R", 1)):
            P.ear[s] += np.array((-8, -14 + 5 * math.sin(2 * math.pi * t / G.T + k)))
        P.ear["R"] += np.array((22 * flick(t, 1.3), 10 * flick(t, 1.3)))
        P.lid = .1
        return P

    # ---------------------------------------------------------------- gaits
    def _gait(self, name, t):
        G = Gait(self.m["gaits"][name], FPS)
        P = G.pose(t / G.T)
        P.jaw = self.shut
        return P

    def walk(self, t):
        return self._gait("Walk", t)

    def trot(self, t):
        return self._gait("Trot", t)

    def run(self, t):
        P = self._gait("Run", t)
        P.jaw += 3.0
        return P

    # ---------------------------------------------------------------- lying
    def down(self, kl, kr, fd, hd, settle) -> Pose:
        """kl, kr: the left and right knee on the ground; fd: the chest from kneeling to lying; hd: the hind quarter down."""
        k, d = self.k, self.m["lie"]
        P = self.stand.copy()
        kn = .5 * (kl + kr)
        P.chest[2] += -(d["kneel"] * kn + (d["chest"] - d["kneel"]) * fd)
        P.hip[2] += -d["hip"] * hd
        P.hip[1] = 0
        for s, q in (("L", kl), ("R", kr)):
            L = P.leg[s + "F"]
            sg = 1 if s == "L" else -1
            b = bell(q, 0, .5, 1)
            L.toe[1] += -.10 * k * q
            L.toe[2] += .05 * k * b + .02 * k * q
            L.knee = 80 * ease(0, .8, q)
            L.hoof = 45 * q
            L.pastern = 30 * q
            L.kneel = ease(.25, .95, q)
            f = fd
            L.shank = 82 + (d["shank"] - 82) * f
            L.rest_at = np.array((sg * .004 * k * f, (.020 + d["knee_fwd"] * f) * k, -self.A.J["carpus"][2] + d["knee_z"] + .05 * k * (1 - ease(.5, 1, q))))
            L.blade = -14 * f
            L.slide = .030 * k * f
        g = ease(.05, .55, hd)
        h = ease(.45, 1.0, hd)
        lean = d.get("lean", 13.0) * h
        P.hip_roll += lean
        P.roll += lean * .45
        for s in "LR":
            L = P.leg[s + "H"]
            sg = 1 if s == "L" else -1
            L.toe[1] = L.toe[1] * (1 - g) + (d["toe_fwd"] + (.03 if s == "R" else .0)) * k * h + .05 * k * g * (1 - h)
            L.toe[0] = (-d["toe_in"] if s == "L" else -d["toe_out"]) * k * h
            L.toe[2] = d["toe_z"] * h
            L.pastern = -d["pastern"] * h
            L.hoof = -d["hoof"] * h
            del sg
        P.neck += np.array(d["neck"], float) * max(fd, hd * .5)
        P.head[0] += d["head"] * max(fd, hd * .5)
        P.breath += .3 * settle
        P.tail += np.array((-14 * hd, 0))
        P.jaw = self.shut
        for s in "LR":
            P.ear[s] += np.array((-6.0, -12.0))
        return P

    def lie_down(self, t):
        kl, kr = ease(.45, 1.0, t), ease(.80, 1.35, t)
        hd = ease(1.35, 2.35, t)
        fd = ease(1.95, 2.75, t)
        P = self.down(kl, kr, fd, hd, ease(2.6, 3.2, t))
        sniff = bell(t, .0, .55, 1.5)
        P.neck += np.array((-34, -12, 0)) * sniff
        P.head[0] += -6 * sniff
        P.chest[2] -= .006 * bell(t, 2.6, 2.8, 3.1) * self.k
        # the hind feet are gathered under the body before the rump goes down
        for s, a in (("L", .95), ("R", 1.15)):
            q = bell(t, a, a + .14, a + .3)
            m = ease(a, a + .3, t) * (1 - ease(1.55, 1.95, t))
            P.leg[s + "H"].toe += np.array((0, .05 * m, .02 * q)) * self.k
        P.neck_yaw += 6 * bell(t, 1.6, 2.2, 3.2)
        P.lid = max(pulse(t, 1.2, .14), .5 * pulse(t, 2.7, .3))
        P.tail[1] += 20 * flick(t, 2.5)
        end = self.lie(0.0)
        return mix(P, end, ease(2.5, 3.3, t))

    def lie(self, t):
        P, w = self.down(1, 1, 1, 1, 1), 2 * math.pi / 6
        self._chew(P, t, .75, 4.0, 7.0)
        P.jaw -= self.shut
        self._breathe(P, t, 3.0, 1.2)
        P.neck += np.array((1.2 * math.sin(w * t), 1.0 * math.sin(w * t + 1), 1.2 * math.sin(2 * w * t)))
        P.neck_yaw += 6 * math.sin(w * t + .8) - 6 * math.sin(.8)
        P.head[2] += 3 * math.sin(w * t)
        P.ear["L"] += np.array((24 * flick(t, 2.0), 14 * flick(t, 2.0)))
        P.ear["R"] += np.array((24 * flick(t, 4.6) + 20 * flick(t, 4.9), 10 * flick(t, 4.6)))
        P.tail[1] += 18 * flick(t, 3.3)
        P.lid = max(.28 + .14 * math.sin(w * t) , pulse(t, 1.5, .16), pulse(t, 3.9, .2))
        return P

    def get_up(self, t):
        # the rump first, over the knees; then one forefoot, then the other
        hd = 1 - ease(.35, 1.15, t)
        fd = 1 - ease(.20, .85, t)
        kl, kr = 1 - ease(1.10, 1.62, t), 1 - ease(1.42, 1.95, t)
        P = self.down(kl, kr, fd, hd, 0)
        P.neck += np.array((-22, 4, 6)) * bell(t, .15, .75, 1.5) + np.array((8, 2, 0)) * bell(t, 1.3, 1.8, 2.5)
        P.head[0] += 10 * bell(t, .15, .75, 1.5)
        P.arch += 6 * bell(t, .3, .8, 1.5)
        # a shake at the end
        q = bell(t, 2.0, 2.25, 2.7) * math.sin(t * 34)
        P.roll += 2.2 * q
        P.head[1] += 9 * q
        P.neck_roll += 7 * q
        P.ear["L"] += np.array((26 * q, 0))
        P.ear["R"] += np.array((-26 * q, 0))
        P.lid = max(pulse(t, .3, .14), pulse(t, 2.3, .3))
        P = mix(self.lie(0.0), P, ease(0, .45, t))
        return mix(P, self.idle(0.0), ease(2.05, 2.7, t))

    # ---------------------------------------------------------------- voice, blow, death
    def bleat(self, t):
        P = self.idle(0.0)
        P.jaw, P.jaw_side = self.shut, 0.0
        a = ease(.12, .42, t) - ease(1.05, 1.45, t)
        b = self.m["bleat"]
        P.neck += np.array(b["neck"], float) * a
        P.head[0] += b["head"] * a
        trem = math.sin(2 * math.pi * b["tremolo"] * t) * ease(.35, .5, t) * (1 - ease(.95, 1.1, t))
        P.jaw = self.shut + b["jaw"] * (ease(.25, .42, t) - ease(.95, 1.2, t)) + 1.6 * trem
        P.head[0] += .5 * trem
        P.breath += 1.4 * bell(t, 0, .3, .55) - 1.2 * (ease(.35, .6, t) - ease(1.05, 1.45, t))
        P.tail += np.array((12 * a, 24 * flick(t, .35)))
        for s in "LR":
            P.ear[s] += np.array((-10 * a, -14 * a))
        P.lid = max(P.lid, .25 * a)
        return mix(P, self.idle(0.0), ease(1.35, 1.6, t))

    def hit(self, t):
        """Struck from its right: the body jumps away from the blow, drops and catches itself."""
        k, P = self.k, self.idle(0.0)
        P.jaw = self.shut
        a = ease(0, .12, t) - ease(.25, .68, t)
        s = math.sin(min(t / .7, 1) * math.pi * 2) * math.exp(-t * 4)
        P.hip += np.array((.030 * a, 0, -.055 * a)) * k
        P.chest += np.array((.040 * a, 0, -.045 * a)) * k
        P.bend += 11 * a
        P.roll += 6 * a
        P.arch += 9 * a
        P.neck += np.array((16 * a, 6 * a, 0))
        P.neck_yaw += -20 * a + 6 * s
        P.head += np.array((-8 * a, 12 * a, -8 * a))
        P.jaw += 8 * bell(t, .02, .12, .4)
        P.tail += np.array((-20 * a, 10 * s))
        for q in "LR":
            P.ear[q] += np.array((-26 * a, -26 * a))
        P.lid = .85 * a
        # the feet away from the blow are set aside, one after the other
        for leg, at in (("LF", .02), ("LH", .06)):
            q = bell(t, at, at + .10, at + .22)
            b = bell(t, at + .32, at + .42, at + .56)
            m = ease(at, at + .2, t) - ease(at + .32, at + .56, t)
            L = P.leg[leg]
            L.toe += np.array((.045 * m, .0, .030 * q + .018 * b)) * k
            L.hoof += 14 * (q + b)
            if leg[1] == "F":
                L.knee += 34 * (q + b)
        return P

    def death(self, t):
        """The forelegs give, it goes down on the knees, rolls onto its left side, stretches and lies still."""
        k, d = self.k, self.m["dead"]
        P = self.idle(0.0)
        P.jaw = self.shut
        j = bell(t, 0, .10, .35)
        kn = ease(.10, .50, t)
        buck = ease(.22, .62, t)
        P.neck += np.array((14, 6, 0)) * j
        P.jaw += 10 * j
        P.chest[2] -= d["kneel"] * kn
        P.hip[2] -= .10 * k * buck
        P.hip[0] += .04 * k * buck
        for s, a in (("L", .10), ("R", .16)):
            L = P.leg[s + "F"]
            q = ease(a, a + .36, t)
            L.kneel = ease(.2, .95, q)
            L.shank = 84
            L.knee = 70 * q
            L.toe += np.array((0, -.07 * q, .06 * bell(q, 0, .45, 1) + .03 * q)) * k
            L.hoof, L.pastern = 40 * q, 26 * q
            L.rest_at = np.array((0, .015 * k, -self.A.J["carpus"][2] + d["knee_z"]))
        P.neck += np.array((-26, -10, 0)) * kn
        # over to the left
        D = Pose()
        D.roll = d["roll"]
        D.hip = np.array(d["hip_at"], float)
        D.chest = np.array(d["chest_at"], float)
        D.hip_yaw = 0
        D.bend = d.get("bend", -4.0)
        D.arch = d.get("arch", 5.0)
        D.neck = np.array(d["neck"], float)
        D.neck_yaw = d["neck_yaw"]
        D.head = np.array(d["head"], float)
        D.jaw = 5.0
        D.lid = .45
        D.tail = np.array((-16.0, -10.0))
        D.eye = 0.0
        for s in "LR":
            D.ear[s] = np.array(d["ear_" + s], float)
        for n, L in D.leg.items():
            q = d["legs"][n]
            L.body = 1.0
            L.toe = np.array(q[:3], float)
            L.hoof, L.pastern, L.knee = q[3], q[4], q[5]
        r = ease(.42, .98, t) ** 1.15
        P = mix(P, D, r)
        # it hits the ground, gives a little and settles; the legs stiffen once and let go
        b = bell(t, .92, 1.02, 1.25)
        P.hip[2] += .010 * k * b
        P.chest[2] += .013 * k * b
        P.roll -= 3.0 * b
        P.neck_yaw -= 9 * bell(t, .80, 1.0, 1.3)
        kick = bell(t, 1.15, 1.35, 1.8)
        for n, sgn in (("RF", 1), ("RH", -1)):
            P.leg[n].toe += np.array((.0, .05 * sgn, .025)) * k * kick
        P.head[0] += 7 * bell(t, 1.1, 1.35, 1.9)
        P.breath += 1.4 * bell(t, 1.2, 1.5, 2.1)
        return P

    def _above_ground(self, P: Pose) -> Pose:
        """A folding leg may ask for a place under the ground while the body tips over: lift it until its toe is not."""
        P = P.copy()
        for _ in range(8):
            R, X = self.S.solve(P)
            deep = 0.0
            for n, L in P.leg.items():
                c = self.S.chain[n]
                z = self.S.point(R, X, c["n"][4], c["toe"])[2]
                if z < -.004:
                    up = np.array((0.0, 0.0, -z))
                    L.toe = L.toe + (1 - L.body) * up + L.body * (R["Torso"].T @ up)
                    deep = min(deep, z)
            if deep == 0.0:
                break
        return P

    # ---------------------------------------------------------------- what swings behind: ears, beard, hair, tail
    def sample(self, name):
        """Per frame (R, X) with everything loose swinging behind the body's movement."""
        n, loop, speed, fn = self.list[name]
        self.S.clamped = 0.0
        poses = [fn((i % n if loop else i) / FPS) for i in range(n + 1)]
        if name in ("Death", "GetUp"):
            poses = [self._above_ground(p) for p in poses]
        base = [self.S.solve(p) for p in poses]
        sub, rounds = 4, (3 if loop else 1)
        dt = 1 / FPS / sub
        spec = {"Beard": (7.0, .22, 1.0), "Skirt.L": (9.0, .20, .55), "Skirt.R": (9.0, .20, .55), "Ear1.L": (13.0, .25, .22), "Ear1.R": (13.0, .25, .22),
                "Tail2": (9.0, .25, .30), **self.swing}
        spec = {b: v for b, v in spec.items() if b in self.S.t}                               # not every animal has them all
        extra = [dict() for _ in range(n + 1)]
        for b, (w, z, gain) in spec.items():
            tip = self.S.t[b]
            p = np.array([self.S.point(R, X, b, tip) for R, X in base])
            if loop:
                p = np.concatenate([p[:-1]] * rounds + [p[:1]])
                k = np.arange(len(p))
                p[:, 1] += 0.0
                acc = np.gradient(np.gradient(p, axis=0), axis=0) * FPS * FPS
                m = n
                acc = np.concatenate([acc[m:2 * m]] * rounds + [acc[m:m + 1]])
                del k
            else:
                acc = np.gradient(np.gradient(p, axis=0), axis=0) * FPS * FPS
            q, v = np.zeros(2), np.zeros(2)
            out = np.zeros((len(p), 2))
            wn = 2 * math.pi * w / 2.2
            for i in range(len(p)):
                out[i] = q
                a1 = acc[min(i + 1, len(p) - 1)]
                for j in range(sub):
                    a = acc[i] + (a1 - acc[i]) * j / sub
                    f = np.array((-a[1], -a[0])) * gain * 9.0 - wn * wn * q - 2 * z * wn * v      # behind (pitch) and aside (roll), degrees
                    v = v + f * dt
                    q = q + v * dt
            if loop:
                out = np.concatenate((out[n:2 * n], out[n:n + 1]))
            lim = 26.0 if b == "Beard" else 16.0 if b.startswith("Skirt") else 12.0
            out = lim * np.tanh(out / lim)
            for i in range(n + 1):
                sg = 1.0
                if b.startswith("Skirt"):                                                    # hair can lift off the flank, not go into it
                    sg = 1.0 if b.endswith("L") else -1.0
                    out[i, 1] = sg * max(sg * out[i, 1] + .0, -1.5)
                M = motion.rx(out[i, 0]) @ motion.ry(-out[i, 1])
                R = base[i][0][b]
                if b == "Beard":                                                              # hangs, whatever the head does
                    jaw = R
                    lag = _slerp_to_world(jaw, self.m.get("beard_hang", .72))
                    extra[i][b] = R.T @ lag @ M
                else:
                    extra[i][b] = R.T @ (M @ R)
                    if b in self.hangs:
                        extra[i][b] = extra[i][b] @ motion.rx(-self.hangs[b] * math.degrees(math.atan2(R[2, 1], R[1, 1])))
        frames = [self.S.solve(p, extra[i]) for i, p in enumerate(poses)]
        if loop:
            frames[-1] = frames[0]
        return frames, self.S.clamped


def _slerp_to_world(R, k):
    return motion._slerp(R, np.eye(3), k)
