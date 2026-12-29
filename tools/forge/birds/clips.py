"""How the birds move: standing and flying, clip by clip. Every clip is a function of its share 0..1 that gives a `Pose`.

Birds do not glide from one look to the next: the head jumps and then stands still, and the eye stays where it is while the body moves under it.
"""
from __future__ import annotations

import math

import numpy as np

from pose import Pose, Skeleton, blend, ease

V = np.array


def sin(t, k=1.0, p=0.0):
    return math.sin(2 * math.pi * (k * t + p))


def looks(t, keys, quick=.035):
    """Head turns that jump: keys (share, yaw, pitch, roll); each reached within `quick`, the last one leads back into the first."""
    out = V(keys[-1][1:], float)
    for k in keys:
        out = out + (V(k[1:], float) - out) * ease(k[0], k[0] + quick, t)
    return out


def bump(t, a, m, b):
    return ease(a, m, t) * (1 - ease(m, b, t))


def breathing(P: Pose, t, n=2) -> Pose:
    P.at = P.at + V((0, 0, .0012 * sin(t, n)))
    P.head = P.head - V((0, 0, .0012 * sin(t, n)))
    P.pitch += .7 * sin(t, n, .1)
    P.tail += .8 * sin(t, n, .3)
    return P


def stand(z) -> Pose:
    P = Pose()
    P.look = V((0.0, -4.0, 0.0))
    return P


def step(P: Pose, sk: Skeleton, i: int, forward: float, up: float, curl: float) -> None:
    f = V(sk.r["leg"]["foot"], float) * (1 if i == 0 else -1, 1, 1)
    P.foot[i] = f + (0, forward, up)
    P.foot_pitch[i] = curl
    P.curl[i] = -curl * .8


def flight(r, t, power=1.0) -> Pose:
    """One wing beat: down with the wing open, up with it half drawn in, the hand trailing."""
    P = Pose()
    f = r.get("fly", {})
    a = 2 * math.pi * t
    P.pitch = f.get("pitch", -21) + 2.0 * math.cos(a)
    P.tuck = 1.0
    down = .5 + .5 * math.cos(a)                                                   # 1 the top, 0 the bottom
    beat = f.get("beat", (46, -30))
    lift = (beat[0] - beat[1]) * down + beat[1]
    rising = max(math.sin(a + math.pi), 0)                                         # the way up
    fold = .10 + .42 * rising ** 1.2
    P.flap, P.fold = [lift * power] * 2, [fold * power + .06 * (1 - power)] * 2
    P.hand = [-26 * rising * power + 12 * max(math.sin(a), 0) * power] * 2
    P.twist = [-7 * max(math.sin(a), 0) + 12 * rising] * 2
    P.at = V((0, 0, -.012 * math.cos(a - .5) * power))
    P.head = V((0, .010, .012 * math.cos(a - .5) * power - .030))
    P.look = V((0, -8.0, 0))
    P.fan, P.tail = .28, 2 + 3 * math.sin(a)
    return P


def glide(r, t) -> Pose:
    P = flight(r, .25, 0.0)
    P.flap = [9 + 2.0 * sin(t), 9 + 2.0 * sin(t, 1, .12)]
    P.fold = [.05 + .03 * sin(t, 1, .3)] * 2
    P.hand = [6 + 2 * sin(t, 2, .2), 6 + 2 * sin(t, 2, .45)]
    P.roll = 2.5 * sin(t)
    P.fan = .45 + .15 * sin(t, 1, .4)
    P.tail_yaw = 5 * sin(t, 1, .5)
    P.at = V((0, 0, .004 * sin(t)))
    P.look = V((4 * sin(t, 1, .2), -12.0, 0))
    return P


def of(r: dict, sk: Skeleton) -> dict:
    """name -> (frames, loop, share -> Pose)"""
    k = r["centre_z"] / .205                                                       # all lengths grow with the bird
    out = {}

    def idle(t):
        P = breathing(stand(k), t, 3)
        P.look += looks(t, [(.10, 42, 4, 6), (.27, -12, -2, -10), (.40, -58, 6, 0), (.58, 10, -22, 14), (.70, 20, 8, 0), (.90, 0, 0, 0)], .018)
        P.head += V((.004 * math.sin(math.radians(P.look[0])), .004 * bump(t, .56, .6, .72), -.010 * bump(t, .56, .6, .72))) * k
        P.tail -= 9 * bump(t, .43, .445, .475)
        return P

    def ruffle(t):
        P = breathing(stand(k), t, 1)
        q = bump(t, .10, .25, .85)
        s = sin(t, 11) * q
        P.look += V((9 * s, 4 * q, 16 * s))
        P.roll, P.yaw = 5 * s, 3 * s
        P.droop = [7 * q + 3 * s, 7 * q - 3 * s]
        P.fold = [1 - .07 * q * (1 + s), 1 - .07 * q * (1 - s)]
        P.fan, P.tail_yaw = .5 * q, 12 * s
        P.at += V((0, 0, .006 * q)) * k
        return P

    def preen(t):
        P = stand(k)
        q = ease(.02, .14, t) * (1 - ease(.84, .97, t))
        n = sin(t, 14) * bump(t, .2, .3, .8)
        P.look += V((128 * q + 6 * n, -38 * q + 7 * n, 24 * q))
        P.head += V((.052 * q, (-.078 + .006 * n) * q, (-.022 - .006 * n) * q)) * k
        P.fold, P.droop = [1 - .10 * q, 1.0], [9 * q, 0.0]
        P.roll = -6 * q
        P.pitch = 4 * q
        P.jaw = 7 * max(n, 0)
        return P

    def eat(t):
        """Down to the ground, three stabs, a tug, up to swallow."""
        P = stand(k)
        q = ease(.03, .17, t) * (1 - ease(.70, .84, t))
        stab = sum(bump(t, a, a + .025, a + .06) for a in (.20, .30, .41))
        tug = bump(t, .50, .58, .68)
        up = bump(t, .80, .88, .98)
        low = r["neck"]["head"][2]
        P.pitch = -44 * q + 9 * tug + 5 * up
        P.at = V((0, -.006 * q - .016 * tug, -.018 * q)) * k
        P.look += V((9 * tug, -56 * q + 16 * tug + 30 * up, 12 * tug))
        P.head += V((0, (.022 * q - .02 * tug), (-low / k * .30 * q - .022 * stab + .030 * tug + .012 * up))) * k
        P.jaw = 14 * bump(t, .47, .49, .60) + 11 * bump(t, .85, .89, .95) + 8 * stab
        P.tail = 8 * q
        P.droop = [3 * tug, 3 * tug]
        P.fold = [1 - .06 * tug] * 2
        return P

    def call(t):
        """Bowed forward, throat out, two cries."""
        P = stand(k)
        q = ease(.0, .16, t) * (1 - ease(.84, 1.0, t))
        c = bump(t, .16, .24, .42) + bump(t, .48, .56, .76)
        P.pitch = -13 * q - 7 * c
        P.head += V((0, .016 * q + .014 * c, -.010 * q)) * k
        P.look += V((0, 3 * q + 9 * c, 0))
        P.jaw = 27 * c
        P.tail, P.fan = -9 * c, .35 * q
        P.droop, P.fold = [5 * q + 4 * c] * 2, [1 - .05 * q - .05 * c] * 2
        return P

    def walk(t):
        """A swagger, the head held still between two nods."""
        P = breathing(stand(k), t, 1)
        stride = r.get("walk", {}).get("stride", .16)
        for i in (0, 1):
            u = (t + .5 * i) % 1.0
            if u < .58:
                step(P, sk, i, stride * (.29 - u) / .58, 0, 0)
            else:
                v = (u - .58) / .42
                step(P, sk, i, stride * (-.5 + ease(0, 1, v)), .034 * k * math.sin(math.pi * v), -34 * math.sin(math.pi * v) * (1 - v * .4))
        P.at += V((-.0065 * sin(t), 0, .0035 * sin(t, 2, .1))) * k
        P.roll, P.yaw = 5.5 * sin(t), 4 * sin(t, 1, .25)
        nod = ((t * 2 + .1) % 1.0) - .5
        P.head += V((0, (-.020 * nod if nod < .30 else -.006 + .08 * (nod - .30)), 0)) * k * r.get("walk", {}).get("nod", 1.0)
        P.tail_yaw = -5 * sin(t)
        return P

    def hop(t):
        P = stand(k)
        air = max(math.sin(math.pi * np.clip((t - .25) / .45, 0, 1)), 0)
        duck = bump(t, .0, .14, .30) + .8 * bump(t, .66, .76, 1.0)
        P.at = V((0, 0, .055 * air - .020 * duck)) * k
        P.pitch = -8 * duck + 5 * air
        for i in (0, 1):
            step(P, sk, i, .012 * air * k, .050 * air * k, -24 * air)
        P.fold = [1 - .20 * air] * 2
        P.droop = [6 * air] * 2
        P.head -= V((0, 0, .02 * air)) * k
        return P

    def takeoff(t):
        """Crouch, leap, and the wings open into the first beat."""
        a = stand(k)
        q = bump(t, .0, .20, .34)
        a.at = V((0, .006 * q, -.030 * q)) * k
        a.pitch = -10 * q + 16 * ease(.24, .36, t)
        a.fold = [1 - .28 * q - .72 * ease(.22, .38, t)] * 2
        a.flap = [18 * q + 62 * ease(.24, .40, t)] * 2
        rise = ease(.28, .42, t)
        for i in (0, 1):
            step(a, sk, i, -.012 * rise * k, .02 * rise * k, 30 * rise)
        a.fan = .7 * rise
        b = flight(r, (t - .42) / .58 if t > .42 else 0.0, 1.0)
        b.pitch += 24 * (1 - ease(.42, 1.0, t))
        b.fan = .28 + .5 * (1 - ease(.5, 1.0, t))
        return blend(a, b, ease(.30, .46, t))

    def land(t):
        """Braking with the wings high and the tail wide, legs out in front, then folding."""
        a = flight(r, (t * 2.6) % 1.0, 1.0)
        up = 1 - ease(.50, .72, t)
        a.pitch = -21 + 52 * ease(.0, .30, t)
        a.fan, a.tail = 1.0, -14
        a.tuck = 1 - ease(.05, .35, t)
        for i in (0, 1):
            step(a, sk, i, .030 * up * k, -.004 * up * k, 22 * up)
        b = stand(k)
        d = bump(t, .56, .66, .90)
        b.at = V((0, .008 * d, -.022 * d)) * k
        b.pitch = -12 * d
        b.fold = [1 - .55 * (1 - ease(.60, .84, t))] * 2
        b.flap = [38 * (1 - ease(.56, .80, t))] * 2
        b.fan = .8 * (1 - ease(.6, .9, t))
        return blend(a, b, ease(.50, .66, t))

    if r["species"] == "hen":
        import hen_clips
        return hen_clips.of(r, sk)
    out["Idle"] = (150, True, idle)
    out["Ruffle"] = (42, False, ruffle)
    out["Preen"] = (84, False, preen)
    out["Eat"] = (78, False, eat)
    out["Call"] = (48, False, call)
    out["Walk"] = (24, True, walk)
    out["Hop"] = (16, False, hop)
    if "fly" in r:
        n = r["fly"].get("frames", 8)
        out["Fly"] = (n, True, lambda t: flight(r, t))
        out["Glide"] = (72, True, lambda t: glide(r, t))
        out["TakeOff"] = (20, False, takeoff)
        out["Land"] = (24, False, land)
    return out
